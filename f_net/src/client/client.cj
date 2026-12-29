/*
Copyright (c) 2025 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
 */
package fountain::f_net.client

import std.env
import std.collection.HashMap
import std.convert.Parsable
import std.net.IPAddress
import fountain::f_protocol.*
import fountain::f_protocol.exception.InputClosedException
import fountain::f_random.*
internal import std.net.IPSocketAddress
internal import std.sync.{Timer, CatchupStyle, AtomicInt64, Mutex, AtomicReference}
internal import fountain::f_data.*
internal import fountain::f_log.*
internal import fountain::f_protocol.default.*
internal import fountain::f_net.*
public import fountain::f_net.*

// 每个物理连接有独立的等待集合；重连后不会接管旧连接的请求。
internal class PendingRequests {
    private let mutex = Mutex()
    private let requests = HashMap<MessageID, MessageFuture<Message>>()
    private var failure: ?Exception = None

    func isClosed(): Bool { synchronized(mutex) { failure.isSome() } }
    func add(id: MessageID): MessageFuture<Message> {
        synchronized(mutex) {
            if (let Some(error) <- failure) { throw error }
            if (requests.contains(id)) { throw ClientException("Duplicate pending message ID") }
            let future = MessageFuture<Message>()
            requests[id] = future
            future
        }
    }
    func take(id: MessageID): ?MessageFuture<Message> {
        synchronized(mutex) { requests.remove(id) }
    }
    func forget(id: MessageID, future: MessageFuture<Message>): Unit {
        synchronized(mutex) {
            if (let Some(current) <- requests.get(id) && refEq(current, future)) {
                requests.remove(id)
            }
        }
    }
    func close(error: Exception): Unit {
        synchronized(mutex) {
            if (failure.isSome()) { return }
            failure = Some(error)
            for ((_, future) in requests) { future.fail(error) }
            requests.clear()
        }
    }
}

private class ClientConnection {
    let pending = PendingRequests()
    let reconnectLock = Mutex()
    ClientConnection(let buffer: SocketBuffer) {}
    func close(error: Exception): Unit {
        pending.close(error)
        buffer.close()
    }
    func isClosed(): Bool { pending.isClosed() || buffer.isClosed() }
}

public class Client<T> <: Resource where T <: DataFields<T> {
    private static let log = LoggerFactory.getLogger('fountain::f_net.client.Client')
    private var buffers = Array<ClientConnection>()
    private var checkTimer: Timer = unsafeZeroValue<Timer>()
    private let closed = AtomicInt64(0)
    private let closeLock = Mutex()
    /** 连续心跳失败容忍次数：达到后才拆链重建（对齐服务端 unavailableChecked 的语义）。 */
    private static let CHECK_FAILURE_TOLERANCE = 3
    private var checkFailures = Array<Int64>()
    
    private static func readResponses(connection: ClientConnection){
        let buffer = connection.buffer
        while (!buffer.isClosed()) {
            var mid = None<MessageID>
            var cmd = None<Command>
            try {
                // 用 DataAny 中性解码：客户端的响应载荷类型是多样的（Array<String>、Array<ServiceMeta>…），
                // 若按 T（RPCMessage）解码，会把这类载荷“宽松转换”成字段为空的 RPCMessage，
                // 调用方随后据其转换会在 f_data 里段错误（见 .autocode/bugs/bug-archived-on-20261004.md 7.10）。原始 Data 交给调用方自行转换。
                let message: Message = Message.decode<DataAny>(buffer)
                let id = message.id
                mid = id
                cmd = message.command
                if(let Command.PING(_) <- message.command){
                    buffer.transfer(Message.ack(id))
                }else if (let Some(fut) <- connection.pending.take(id)) {
                    var f = fut
                    f.set(message)
                }else{
                    // 响应到了但该id上没有等待者（id不匹配/已被超时移除）：此前完全静默，是排查时的盲区
                    log.debug{'Client reader: no future for id ${id}, command ${message.command}'}
                }
            } catch(e: InputClosedException){
                log.warn('Client reader closed', e)
                connection.pending.close(e)
                if(!buffer.isClosed()){
                    try{ buffer.close() }catch(_){}
                }
                break
            } catch (e: Exception) {
                let mid = mid
                let cmd = cmd
                if (buffer.isClosed()) {
                    // 连接是我们自己关的（发现循环每轮重建、checkTimer 拆链、close()），读到“socket 已关闭”
                    // 属于正常收尾；记 ERROR 会在每次正常关闭时刷一整条栈（实测一次 70s 运行 138 条），
                    // 把真正的读取失败淹没在噪音里（见 .autocode/bugs/bug-archived-on-20261004.md 7.5）。
                    log.debug{'Client reader closed ${cmd}:${mid}'}
                } else {
                    log.error(e){'Client reader error ${cmd}:${mid} ${buffer.isClosed()}'}
                }
                // 解码失败 = 字节流已错位，必须断链（不能继续在错位的流上解析）
                connection.pending.close(e)
                if(!buffer.isClosed()){
                    try{ buffer.close() }catch(_){}
                }
                break
            }
        }
        connection.pending.close(ClientException("Connection closed before response"))
    }

    private static func startReader(queueSize: Int64, socket: TcpSocket): ClientConnection {
        let connection = ClientConnection(SocketBuffer(queueSize, socket))
        spawn { readResponses(connection) }
        connection
    }

    // 首次发送与心跳重连复用同一槽位。一个断开的连接最多发布一个后继。
    private func reconnect(i: Int64, old: ClientConnection): ClientConnection {
        synchronized(old.reconnectLock) {
            let current = synchronized(closeLock) {
                if (isClosed()) { throw ClientException("Client is closed") }
                buffers[i]
            }
            if (!refEq(old, current) || !current.isClosed()) { return current }
            let socket = socketCreator()
            synchronized(closeLock) {
                if (isClosed()) {
                    socket.close()
                    throw ClientException("Client is closed")
                }
                let next = startReader(queueSize, socket)
                sockets[i] = socket
                buffers[i] = next
                next
            }
        }
    }

    Client(private let queueSize: Int64,
        let checkDuration: Duration, 
        let checker: () -> ?Message,
        private let pingTimeout: Duration,
        public let address: IPSocketAddress,
        private let socketCreator: () -> TcpSocket, 
        private let sockets: Array<TcpSocket>) {
        let buffers = Array<ClientConnection>(sockets.size) { i => startReader(queueSize, sockets[i]) }
        this.buffers = buffers
        this.checkFailures = Array<Int64>(sockets.size, repeat: 0)
        checkTimer = Timer.repeat(checkDuration, checkDuration, {
            => for (i in 0..sockets.size) {
                let buffer = synchronized(closeLock) { buffers[i] }
                func new() { reconnect(i, buffer); () }
                try {
                    if(buffer.isClosed()){
                        buffer.pending.close(ClientException("Connection closed before response"))
                        // 连接已被 reader（解码异常）或本 timer 关闭 → 必须重建，否则永久失去该连接
                        new()
                        continue
                    }else if (let Some(m) <- checker() && let Some(res) <- transfer(buffer, m, pingTimeout) && res.id == m.id && res.command == Command.ACK) {
                        checkFailures[i] = 0
                    }else{
                        // 单次心跳失败不立刻拆链：先容忍 N 次，避免把一次调度抖动放大成重连风暴
                        checkFailures[i] = checkFailures[i] + 1
                        if (checkFailures[i] < CHECK_FAILURE_TOLERANCE) {
                            log.warn('client ping timeout ${checkFailures[i]}/${CHECK_FAILURE_TOLERANCE}, keep connection')
                        } else {
                            checkFailures[i] = 0
                            log.warn('client ping failed ${CHECK_FAILURE_TOLERANCE} times in a row, rebuild connection')
                            if(!buffer.isClosed()){
                                buffer.close(ClientException("Heartbeat failed"))
                            }
                            new()
                        }
                    }
                } catch (e: Exception) {
                    checkFailures[i] = checkFailures[i] + 1
                    if (checkFailures[i] < CHECK_FAILURE_TOLERANCE) {
                        log.warn(
                            'SocketBuffer.checker error ${checkFailures[i]}/${CHECK_FAILURE_TOLERANCE}, keep connection', e)
                    } else {
                        checkFailures[i] = 0
                        log.error('SocketBuffer.checker', e)
                        try {
                            if (!buffer.isClosed()) {
                                buffer.close(ClientException("Heartbeat failed"))
                            }
                        } catch (e: Exception) {
                            log.error('SocketBuffer.close', e)
                        }
                        try{
                            new()
                        }catch(e: Exception){
                            log.error('SocketBuffer.new', e)
                        }
                    }
                }
            }
            var closed = 0
            for(b in buffers where b.isClosed()){
                closed++
            }
            if(closed == buffers.size){
                try{
                    close()
                }catch(e: Exception){
                    log.warn('Client.close', e)
                }
            }
        }, style: Burst)
    }

    public func close(): Unit {
        synchronized(closeLock) {
            closed.store(1)
            checkTimer.cancel()
            for (buf in buffers) {
                try {
                    buf.close(ClientException("Client closed before response"))
                } catch (e: Exception) {
                    log.error('SocketBuffer.close', e)
                }
            }
        }
    }

    public func isClosed(): Bool {
        closed.load() == 1
    }
    /**
     * @param queueSize 写数据任务队列大小
     * @param socketCount 连接数
     * @param host      待连接的主机名、域名、IP
     * @param port      待连接的服务端号号
     * @param idGetter  从DE获得消息ID的函数
     * @param checkDuration 连接有效性的检查周期
     * @param checker   连接有效性检查函数，务必使用client.transfer(socketBuffer, id, message, timeout)传检查包
     */
    public static func builder(queueSize!: Int64 = 1024, socketCount!: Int64 = 1, host!: String, port!: UInt16,
        checkDuration!: Duration, checker!: () -> ?Message): ClientBuilder<T> {
        ClientBuilder<T>(queueSize: queueSize, socketCount: socketCount, host: host, port: port,
            checkDuration: checkDuration, checker: checker)
    }
    /**
     * @param queueSize 写数据任务队列大小
     * @param socketCount 连接数
     * @param address     String是待连接的主机名、域名、IP，UInt16是端口号
     * @param idGetter  从DE获得消息ID的函数
     * @param checkDuration 连接有效性的检查周期
     * @param checker   连接有效性检查函数，务必使用client.transfer(socketBuffer, id, message, timeout)传检查包
     */
    public static func builder(queueSize!: Int64 = 1024, socketCount!: Int64 = 1, address!: (String, UInt16),
        checkDuration!: Duration, checker!: () -> ?Message): ClientBuilder<T> {
        ClientBuilder<T>(queueSize: queueSize, socketCount: socketCount, address: '${address[0]}:${address[1]}',
            checkDuration: checkDuration, checker: checker)
    }
    /**
     * @param queueSize 写数据任务队列大小
     * @param socketCount 连接数
     * @param address     <host>:<port>，<host>是主机名、域名、IP
     * @param idGetter  从DE获得消息ID的函数
     * @param checkDuration 连接有效性的检查周期
     * @param checker   连接有效性检查函数，务必使用client.transfer(socketBuffer, id, message, timeout)传检查包
     */
    public static func builder(queueSize!: Int64 = 1024, socketCount!: Int64 = 1, address!: String,
        checkDuration!: Duration, checker!: () -> ?Message): ClientBuilder<T> {
        ClientBuilder<T>(queueSize: queueSize, socketCount: socketCount, address: address,
            checkDuration: checkDuration, checker: checker)
    }
    /**
     * @param queueSize 写数据任务队列大小
     * @param socketCount 连接数
     * @param address    IPSocketAddress
     * @param idGetter  从DE获得消息ID的函数
     * @param checkDuration 连接有效性的检查周期
     * @param checker   连接有效性检查函数，务必使用client.transfer(socketBuffer, id, message, timeout)传检查包
     */
    public static func builder(queueSize!: Int64 = 1024, socketCount!: Int64 = 1, address!: IPSocketAddress,
        checkDuration!: Duration, checker!: () -> ?Message): ClientBuilder<T> {
        ClientBuilder<T>(queueSize: queueSize, socketCount: socketCount, address: address,
            checkDuration: checkDuration, checker: checker)
    }
    private prop index: Int64 {
        get(){
            ThreadLocalRandom.current.nextInt64(0, sockets.size, closed: false)
        }
    }
    private func readyConnection(i: Int64): ClientConnection {
        let current = synchronized(closeLock) {
            if (isClosed()) { throw ClientException("Client is closed") }
            buffers[i]
        }
        if (current.isClosed()) { reconnect(i, current) } else { current }
    }
    public func transfer(message: Message): MessageFuture<Message> {
        transfer(readyConnection(index), message)
    }
    public func transfer(message: Message, timeout: Duration): ?Message {
        let connection = try { readyConnection(index) }
            catch (e: ClientException) { if (isClosed()) { return None }; throw e }
        transfer(connection, message, timeout)
    }
    private func transfer(connection: ClientConnection, message: Message, timeout: Duration): ?Message {
        let future = transfer(connection, message)
        try { future.tryGet(timeout) }
        finally { connection.pending.forget(message.id, future) }
    }
    private func transfer(connection: ClientConnection, message: Message): MessageFuture<Message> {
        let future = connection.pending.add(message.id)
        try {
            connection.buffer.transfer(message)
            future
        } catch (error: Exception) {
            connection.pending.forget(message.id, future)
            future.fail(error)
            throw error
        }
    }

    public func transfer<T>(message: Message, executor: (Message) -> Unit): ListeningClient<T> where T <: DataFields<T> {
        ListeningClient<T>(readyConnection(0).buffer.clone(), message, executor)
    }
}

internal func resolveClientSocketAddress(host: String, port: UInt16): IPSocketAddress {
    let trimmed = host.trimAscii()
    if (trimmed.isEmpty()) {
        throw ClientException('invalid empty host in socket address')
    }
    if (let Some(ip) <- IPAddress.tryParse(trimmed)) {
        return IPSocketAddress(ip, port)
    }
    let resolved = IPAddress.resolve(trimmed)
    if (resolved.isEmpty()) {
        throw ClientException('failed to resolve host: ${trimmed}')
    }
    for (addr in resolved) {
        if (addr.isIPv4()) {
            return IPSocketAddress(addr, port)
        }
    }
    IPSocketAddress(resolved[0], port)
}

internal func resolveClientSocketAddress(address: String): IPSocketAddress {
    let trimmed = address.trimAscii()
    if (let Some(parsed) <- IPSocketAddress.tryParse(trimmed)) {
        return parsed
    }
    let colon = trimmed.lastIndexOf(b':')
    match (colon) {
        case Some(idx) =>
            var host = trimmed[0..idx].trimAscii()
            if (host.startsWith('[') && host.endsWith(']') && host.size >= 2) {
                host = host[1..host.size - 1]
            }
            let portText = trimmed[idx + 1..].trimAscii()
            let port = match (UInt16.tryParse(portText)) {
                case Some(p) => p
                case None => throw ClientException('invalid port in socket address: ${address}')
            }
            resolveClientSocketAddress(host, port)
        case None =>
            throw ClientException('invalid socket address (expected host:port): ${address}')
    }
}

public class ClientBuilder<T> where T <: DataFields<T>{
    // 10ms 对一次 PING 往返（4 次线程唤醒 + 2 次编解码）过紧：调度稍有抖动即超时 → 拆链重连风暴。
    // 这里放宽到 1s（可用 ClientBuilder.pingTimeout 覆盖）。
    private var pingTimeout_ = Duration.second
    ClientBuilder(let queueSize!: Int64 = 1024, private let socketCount!: Int64 = 1, private let address!: IPSocketAddress, 
                  private let checkDuration!: Duration, private let checker!: () -> ?Message){}
    init(queueSize!: Int64 = 1024, socketCount!: Int64 = 1, 
        host!: String, port!: UInt16, 
        checkDuration!: Duration, checker!: () -> ?Message) {
            this(queueSize: queueSize, 
                 socketCount: socketCount,
                 address: resolveClientSocketAddress(host, port),
                 checkDuration: checkDuration, checker: checker)
    }
    init(queueSize!: Int64 = 1024, socketCount!: Int64 = 1, address!: String, 
        checkDuration!: Duration, checker!: () -> ?Message){
        this(queueSize: queueSize, 
            socketCount: socketCount,
            address: resolveClientSocketAddress(address),
            checkDuration: checkDuration, checker: checker)
    }
    private let params = SocketParams()

    public func bindToDevice(bindToDevice: ?String): This {
        params.bindToDevice(bindToDevice)
        this
    }
    public func keepAlive(keepAlive: ?SocketKeepAliveConfig): This {
        params.keepAlive(keepAlive)
        this
    }
    public func linger(linger: ?Duration): This {
        params.linger(linger)
        this
    }
    public func noDelay(noDelay: Bool): This {
        params.noDelay(noDelay)
        this
    }
    public func quickAcknowledge(quickAcknowledge: Bool): This {
        params.quickAcknowledge(quickAcknowledge)
        this
    }
    public func readTimeout(readTimeout: ?Duration): This {
        params.readTimeout(readTimeout)
        this
    }
    public func receiveBufferSize(receiveBufferSize: Int64): This {
        params.receiveBufferSize(receiveBufferSize)
        this
    }
    public func sendBufferSize(sendBufferSize: Int64): This {
        params.sendBufferSize(sendBufferSize)
        this
    }
    public func writeTimeout(writeTimeout: ?Duration): This {
        params.writeTimeout(writeTimeout)
        this
    }
    public func socketOption(level: Int32, option: Int32, value: CPointer<Unit>, valueLength: UIntNative): This {
        params.socketOption(level, option, value, valueLength)
        this
    }
    public func socketOptionBool(level: Int32, option: Int32, value: Bool): This {
        params.socketOptionBool(level, option, value)
        this
    }
    public func socketOptionIntNative(level: Int32, option: Int32, value: IntNative): This {
        params.socketOptionIntNative(level, option, value)
        this
    }
    public func pingTimeout(timeout: Duration): This {
        pingTimeout_ = timeout
        this
    }
    public func build(): Client<T> {
        Client<T>(queueSize, checkDuration, checker,  pingTimeout_, address, this.newSocket,
            Array<TcpSocket>(socketCount) {_ => newSocket()})
    }
    func newSocket() {
        let s = TcpSocket(address)
        params.populate(s)
        s.connect()
        s
    }
}
