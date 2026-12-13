/*
Copyright (c) 2026 WuJingrun（吴京润）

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
package fountain::f_rpc.client

import fountain::f_base.StringGenerator
import std.convert.*
import fountain::f_concurrent.exception.LoadBalanceException

public class ClientConfig {
    private static const RPC_CLIENT_PREFIX = 'rpcClient'
    private static const RPC_SERVER_ADDRESS = RPC_CLIENT_PREFIX + '_serverAddress'
    private static const RPC_CLIENT_LOADBALANCE = RPC_CLIENT_PREFIX + '_loadbalance'
    private static const RPC_CLIENT_QUEUE_SIZE = RPC_CLIENT_PREFIX + '_queueSize'
    private static const RPC_CLIENT_SOCKET_COUNT = RPC_CLIENT_PREFIX + '_socketCount'
    private static const RPC_CLIENT_CHECK_DURATION = RPC_CLIENT_PREFIX + '_checkDuration'
    private static const RPC_CLIENT_BIND_TO_DEVICE = RPC_CLIENT_PREFIX + '_bindToDevice'
    private static const RPC_CLIENT_SOCKET_KEEPALIVE_COUNT = RPC_CLIENT_PREFIX + '_socketKeepaliveConfig_count'
    private static const RPC_CLIENT_SOCKET_KEEPALIVE_IDLE = RPC_CLIENT_PREFIX + '_socketKeepaliveConfig_idle'
    private static const RPC_CLIENT_SOCKET_KEEPALIVE_INTERVAL = RPC_CLIENT_PREFIX + '_socketKeepaliveConfig_interval'
    private static const RPC_CLIENT_LINGER = RPC_CLIENT_PREFIX + '_linger'
    private static const RPC_CLIENT_NO_DELAY = RPC_CLIENT_PREFIX + '_noDelay'
    private static const RPC_CLIENT_QUICK_ACKNOWLEDGE = RPC_CLIENT_PREFIX + '_acknowledge'
    private static const RPC_CLIENT_READTIMEOUT = RPC_CLIENT_PREFIX + '_readTimeout'
    private static const RPC_CLIENT_RECEIVE_BUFFER_SIZE = RPC_CLIENT_PREFIX + '_receiveBufferSize'
    private static const RPC_CLIENT_SEND_BUFFER_SIZE = RPC_CLIENT_PREFIX + '_sendBufferSize'
    private static const RPC_CLIENT_WRITE_TIMEOUT = RPC_CLIENT_PREFIX + '_writeTimeout'
    private static const RPC_CLIENT_SOCKET_OPTION_BOOL = RPC_CLIENT_PREFIX + '_socketOptionBool'
    private static const RPC_CLIENT_SOCKET_OPTION_INT = RPC_CLIENT_PREFIX + '_socketOptionInt'
    private static const RPC_CLIENT_PING_TIMEOUT = RPC_CLIENT_PREFIX + '_pingTimeout'
    private static const RPC_CLIENT_RETRY_COUNT = RPC_CLIENT_PREFIX + '_retryCount'
    private static const RPC_CLIENT_REFRESH_INTERVAL_SECONDS = RPC_CLIENT_PREFIX + '_refreshIntervalSeconds'
    private static const RPC_CLIENT_DISCOVERY_TIMEOUT = RPC_CLIENT_PREFIX + '_discoveryTimeout'
    private static const RPC_CURRENT_SKELETON = 'rpc_currentSkeleton'

    public static prop currentSkeleton: String {
        get(){
            Config.getString(RPC_CURRENT_SKELETON) ?? ''
        }
    }
    private static prop serverAddresses: Array<(Float64, String)> {
        get(){
            let array = Config.getStringArray(RPC_SERVER_ADDRESS, delim: '|')
            Array<(Float64, String)>(array.size){i => 
                let addr = array[i]
                let arr = addr.split(',')
                (Float64.parse(arr[0]), arr[1])
            }
        }
    }
    private static prop loadbalance: String {
        get(){
            Config.getString(RPC_CLIENT_LOADBALANCE)?.toAsciiLower() ?? 'random'
        }
    }
    private static prop queueSize: ?Int64 {
        get(){
            Config.getValue<Int64>(RPC_CLIENT_QUEUE_SIZE)
        }
    }
    private static prop socketCount: ?Int64 {
        get(){
            Config.getValue<Int64>(RPC_CLIENT_SOCKET_COUNT)
        }
    }
    private static prop checkDuration: Duration {
        get(){
            Config.getDuration(RPC_CLIENT_CHECK_DURATION) ?? Duration.second
        }
    }
    private static prop bindToDevice: ?String {
        get(){
            Config.getString(RPC_CLIENT_BIND_TO_DEVICE)
        }
    }
    private static prop socketKeepaliveConfig: ?SocketKeepAliveConfig {
        get(){
            let count = Config.getValue<UInt32>(RPC_CLIENT_SOCKET_KEEPALIVE_COUNT)
            let idle = Config.getDuration(RPC_CLIENT_SOCKET_KEEPALIVE_IDLE)
            let interval = Config.getDuration(RPC_CLIENT_SOCKET_KEEPALIVE_INTERVAL)
            match((count, idle, interval)){
                case (Some(c), Some(id), Some(inter)) => SocketKeepAliveConfig(count: c, idle: id, interval: inter)
                case (Some(c), Some(id), _) => SocketKeepAliveConfig(count: c, idle: id)
                case (Some(c), _, Some(inter)) => SocketKeepAliveConfig(count: c, interval: inter)
                case (_, Some(id), Some(inter)) => SocketKeepAliveConfig(idle: id, interval: inter)
                case (Some(c), _, _) => SocketKeepAliveConfig(count: c)
                case (_, Some(id), _) => SocketKeepAliveConfig(idle: id)
                case (_, _, Some(inter)) => SocketKeepAliveConfig(interval: inter)
                case _ => None
            }
        }
    }
    private static prop linger: ?Duration {
        get(){
            Config.getDuration(RPC_CLIENT_LINGER)
        }
    }
    private static prop noDelay: ?Bool {
        get(){
            Config.getValue<Bool>(RPC_CLIENT_NO_DELAY)
        }
    }
    private static prop quickAcknowledge: ?Bool {
        get(){
            Config.getValue<Bool>(RPC_CLIENT_QUICK_ACKNOWLEDGE)
        }
    }
    private static prop readTimeout: ?Duration {
        get(){
            Config.getDuration(RPC_CLIENT_READTIMEOUT)
        }
    }
    private static prop receiveBufferSize: ?Int64 {
        get(){
            Config.getValue<Int64>(RPC_CLIENT_RECEIVE_BUFFER_SIZE)
        }
    }
    private static prop sendBufferSize: ?Int64 {
        get(){
            Config.getValue<Int64>(RPC_CLIENT_SEND_BUFFER_SIZE)
        }
    }
    private static prop writeTimeout: ?Duration {
        get(){
            Config.getDuration(RPC_CLIENT_WRITE_TIMEOUT)
        }
    }
    private static prop socketOptionBool: ?(Int32, Int32, Bool) {
        get(){
            let option = Config.getString(RPC_CLIENT_SOCKET_OPTION_BOOL)
            if(let Some(opt) <- option && let arr <- opt.split(',')){
                (Int32.parse(arr[0]), Int32.parse(arr[1]), Bool.parse(arr[2]))
            }else{
                None
            }
        }
    }
    private static prop socketOptionInt: ?(Int32, Int32, IntNative) {
        get(){
            let option = Config.getString(RPC_CLIENT_SOCKET_OPTION_INT)
            if(let Some(opt) <- option && let arr <- opt.split(',')){
                (Int32.parse(arr[0]), Int32.parse(arr[1]), IntNative(Int64.parse(arr[2])))
            }else{
                None
            }
        }
    }
    private static prop pingTimeout: ?Duration {
        get(){
            Config.getDuration(RPC_CLIENT_PING_TIMEOUT)
        }
    }
    internal static prop retryCount: Int64 {
        get(){
            Config.getValue<Int64>(RPC_CLIENT_RETRY_COUNT) ?? 0
        }
    }
    internal static prop refreshIntervalSeconds: Duration {
        get(){
            Duration.second * (Config.getValue<Int64>(RPC_CLIENT_REFRESH_INTERVAL_SECONDS) ?? 1)
        }
    }
    /**
     * 等待服务发现完成的上限。后台线程按 refreshIntervalSeconds 周期刷新服务列表，
     * 首个 RPC 调用可能需要等它把服务名与地址对上。
     */
    internal static prop discoveryTimeout: Duration {
        get(){
            Config.getDuration(RPC_CLIENT_DISCOVERY_TIMEOUT) ?? Duration.second * 5
        }
    }
    internal static func createClient(addresses: Array<(Float64, String)>): MultiClient<Float64, RPCMessage>{
        func checker(): ?Message {
            Message.ping()
        }
        let builder = if(let (Some(qs), Some(sc)) <- (queueSize, socketCount)){
            MultiClient<Float64, RPCMessage>.builder(queueSize: qs, socketCount: sc, checkDuration: checkDuration, checker: checker)
        }else if(let (Some(qs), _) <- (queueSize, socketCount)){
            MultiClient<Float64, RPCMessage>.builder(queueSize: qs, checkDuration: checkDuration, checker: checker)
        }else if(let (_, Some(sc)) <- (queueSize, socketCount)){
            MultiClient<Float64, RPCMessage>.builder(socketCount: sc, checkDuration: checkDuration, checker: checker)
        }else{
            MultiClient<Float64, RPCMessage>.builder(checkDuration: checkDuration, checker: checker)
        }
        builder.bindToDevice(bindToDevice)
        builder.keepAlive(socketKeepaliveConfig)
        builder.linger(linger)
        if(let Some(nd) <- noDelay){
            builder.noDelay(nd)
        }
        if(let Some(qack) <- quickAcknowledge){
            builder.quickAcknowledge(qack)
        }
        builder.readTimeout(readTimeout)
        if(let Some(s) <- receiveBufferSize){
            builder.receiveBufferSize(s)
        }
        if(let Some(s) <- sendBufferSize){
            builder.sendBufferSize(s)
        }
        builder.writeTimeout(writeTimeout)
        if(let Some((l, o, v)) <- socketOptionBool){
            builder.socketOptionBool(l, o, v)
        }
        if(let Some((l, o, v)) <- socketOptionInt){
            builder.socketOptionIntNative(l, o, v)
        }
        if(let Some(pt) <- pingTimeout){
            builder.pingTimeout(pt)
        }
        // 传给算法的取值区间不是「权重的范围」，而是「累计权重的区间」：
        // LoadBalance 的 TreeMap 以各节点的累计权重为键（K_i = w_1 + ... + w_i），
        // 取节点 = 第一个键 >= v ⇒ 节点 i 的桶是 (K_{i-1}, K_i]，v 落在桶内的概率就是权重占比。
        // 原来传的是权重最小值/最大值 ⇒ 等权 [1.0,1.0] 时区间是 [0,1]，两个节点都只会命中前一个
        //（实测 A=100/B=0，见 .autocode/bugs/bug-archived-20261004-2.md）。
        var sum = 0.0f64
        for((w, _) in addresses){
            sum += w
        }
        match(loadbalance){
            // 随机：在 (0, Σw) 上均匀取值，落进各桶的概率与权重成正比
            case 'random' => builder.random(0.0f64, sum)
            // 轮询：step 固定 1.0，从「桶中点」0.5 起步（起点落在桶边界上会永远归前一个节点）；
            // 累计键原点必须是 0（= origin），不能与取值起点 0.5 混用 ——
            // 否则桶边界变成 1.5/2.5，取值 0.5/1.5/2.5 正好踩在边界上，永远命中第一个节点
            // （实测 A=100/B=0，见 .autocode/bugs/bug-archived-20261004-2.md）。整数权重下比例精确。
            case 'roundrobin' => builder.roundRobin(1.0f64, 0.5f64, sum, origin: 0.0f64)
            case x => throw LoadBalanceException("unsupported loadbalance algorithm: ${x}")
        }
        builder.add(addresses)
        builder.build()
    }
    internal static func createClient(hosts: Array<String>): MultiClient<Float64, RPCMessage> {
        createClient(Array<(Float64, String)>(hosts.size){i => (1.0f64, hosts[i])})
    }
    internal static func createClient(): MultiClient<Float64, RPCMessage> {
        createClient(requireServerAddresses())
    }
    /**
     * 取客户端要连接的服务节点地址。未配置 rpcClient_serverAddress 时记录 ERROR 说明原因并结束进程：
     * 空地址表继续往下走只会得到难以诊断的 NoneValueException（键不存在、下标越界），
     * 若发生在包初始化阶段，还会把“配置缺失”升级成“包加载失败 + 段错误”。
     */
    private static func requireServerAddresses(): Array<(Float64, String)> {
        let addresses = serverAddresses
        if (addresses.isEmpty()) {
            rpclog.error('未配置 ${RPC_SERVER_ADDRESS}：RPC 客户端不知道要连接哪个服务节点，无法完成服务发现。' +
                StringGenerator('请设置该配置项，格式为“权重,主机:端口”，多个地址用 | 分隔，')
                    .append('例如 ${RPC_SERVER_ADDRESS}=1.0,127.0.0.1:1203。进程将退出。')
                    .toString())
            // 异步日志由后台线程落盘，立刻 exit 会丢掉这条 ERROR，先给它一点时间
            sleep(Duration.millisecond * 200)
            exit(1)
        }
        addresses
    }
}
