# RESP 层设计（`fountain::f_redis.resp`）

## 1. 定位

`fountain::f_redis.resp` 是**协议实现包**：负责 RESP2/RESP3 的编解码、连接建立（`AUTH` + `HELLO` 协商）、命令收发、pipeline 与推送帧分发。

协议实现类（`Resp`/`Reply`/编解码器）不对模块外暴露：模块外（其他 fountain 模块、业务代码）看不到这些类型；模块内其他包（`client`/`pool`/`cluster`/`sentinel`）通过 `protected` 级别的 API 使用它们。唯一对外可见的类型是推送帧载荷 `PushFrame`，供公开回调 `(PushFrame) -> Unit` 使用。

## 2. 可见性模型

| 级别 | 成员 | 理由 |
| --- | --- | --- |
| `public` | `class PushFrame` | 公开推送回调 `onPush(handler: (PushFrame) -> Unit)` 的载荷类型，模块外可引用；`SingleClient` 的 `onPush`/`droppedPushCount`、`rawExecute`/`rawExecuteBytes`（返回 `PendingReply`）同属公开 API |
| `protected` | `class Resp`、`enum RespProtocol`、`class Reply` | 模块内跨包可用（`protected` 的语义正是"仅当前模块内可见"），模块外一律不可见；`Reply` 不出现在任何公开签名里 |
| `internal` | 具体编解码器 `Resp2Decoder` / `Resp3Decoder` / `Encoder` | 只在 `resp` 包内部使用，其他包不应知道实现分了几层 |
| `private` | 缓冲区、游标、状态机细节 | 文件级实现细节 |

```cangjie
package fountain::f_redis.resp

/** 协议版本：连接建立时协商出的结果。 */
protected enum RespProtocol {
    | Resp2
    | Resp3
}

/** 模块内唯一的协议入口。持有 TcpSocket 与解码器状态。 */
protected class Resp <: Resource {
    protected init(config: EndpointConfig)
    protected prop protocol: RespProtocol
    protected prop peer: String                      // 'host:port'，用于异常消息

    /** 单条命令。args 不含命令名时由调用方拼好；timeout 覆盖 socket 读超时。 */
    protected func execute(command: String, args: Array<String>, timeout!: ?Duration = None): Reply
    protected func executeBytes(command: String, args: Array<Array<Byte>>, timeout!: ?Duration = None): Reply

    /** 一次发出多条、按序收齐；用于 MULTI/EXEC、批量装载、pipeline 优化。 */
    protected func pipeline(commands: Array<(String, Array<String>)>, timeout!: ?Duration = None): Array<Reply>

    /** RESP3 的 `>` 推送帧（pub/sub、client tracking）分发。RESP2 连接调用即抛异常。 */
    protected func onPush(handler: (PushFrame) -> Unit): Unit

    protected func isClosed(): Bool
    protected func close(): Unit
}
```

**为什么只有 `Resp` 一个类对模块内开放**：连接的状态（半包游标、未读推送、协议版本）必须与 socket 严格一对一。暴露多个协作对象会让"谁负责读"变成隐式约定，早晚出现两个包同时从一个 socket 读的竞态。一条连接 = 一个 `Resp` = 一个所有者。

## 3. 连接建立与协议协商

```
Resp.init(config) 依次执行：
  1. TcpSocket 连接 host:port（连接超时 connectTimeout，默认 3s）
  2. HELLO 3 [AUTH user pass] [SETNAME clientName]
       ├─ 成功 → protocol = Resp3，记下 server/version/id
       └─ 失败：
            ├─ -ERR unknown command 'HELLO' / -NOPROTO → 回落 RESP2
            └─ -WRONGPASS / -NOAUTH               → 抛 RedisErrorException（凭据错误不重试）
  3. RESP2 回落路径：AUTH user pass（若配置了凭据）
  4. SELECT db（db != 0 时；RESP3 下同样需要，`HELLO` 不带 db 参数）
  5. 校验：发 PING，必须收到 PONG（RESP3 为 +PONG）
```

要点：

- **协商结果只取决于服务端**：`HELLO 3` 成功即 RESP3，否则 RESP2；不做"配置强制 RESP3 但服务端只支持 RESP2"的静默降级失败。
- **认证顺序**：RESP3 用 `HELLO` 内联 `AUTH`；RESP2 先 `AUTH` 再 `SELECT`。两条路径都只做一次，失败即关连接（不在握手阶段重试，避免锁死账号）。
- **不支持 TLS**：只有明文 `redis://`；`rediss://` 在 `EndpointConfig` 校验阶段就抛 `ConnectionException`（见 01 文档 §2）。
- **不自动重连**：`Resp` 是一次连接的生命周期对象，断开即死；重建由池的 `creator` 负责（04 文档 §7.3）。

## 4. 解码：两种协议归一到同一套帧

`Reply` 是**协议无关**的中间表示，`Resp2Decoder` 与 `Resp3Decoder` 都产出它：

| 语义 | RESP2 线格式 | RESP3 线格式 | `Reply` 变体 |
| --- | --- | --- | --- |
| 简单串 | `+OK` | `+OK` | `Simple(String)` |
| 错误 | `-ERR …` | `-ERR …` / `!` blob error | `Error(String)` |
| 整数 | `:1` | `:1` | `Integer(Int64)` |
| 批量串 | `$5\r\nhello\r\n` | 同 | `Bulk(Array<Byte>)` |
| 数组 | `*2 …` | `*2 …` | `Array(ArrayList<Reply>)` |
| null | `$-1` / `*-1` | `_` | `Null` |
| map | 扁平数组（需按命令语义重排） | `%2 …` | `Map(ArrayList<(Reply, Reply)>)` |
| set | 数组 | `~2 …` | `Set(ArrayList<Reply>)` |
| double | 字符串 | `,1.5` | `Double(Float64)` |
| boolean | `:1` / `:0` | `#t` / `#f` | `Bool(Bool)` |
| big number | 字符串 | `(123…` | `BigNumber(String)` |
| 原样串 | 批量串 | `=` | `Verbatim(String)` |
| 推送 | 无（pub/sub 用数组） | `>` | `Push(ArrayList<Reply>)` |
| 属性 | 无 | `|` | `Attributes(...)`（挂在下一个帧上） |

**归一的难点只有一处**：RESP2 下 map 与"扁平数组"同形，解码器单看字节无法区分 `HGETALL` 的映射与 `LRANGE` 的列表。处理方式是在 `Resp` 内维护**命令上下文**（由 `execute` 传入的命令名决定后处理规则），而不是让解码器猜：

| 命令族 | RESP2 处理 | RESP3 处理 |
| --- | --- | --- |
| `HGETALL`、`CONFIG GET` | 两两配对 → `Map` | 直接 `Map` |
| `SMEMBERS`、`SINTER`、`SUNION`、`SDIFF` | 数组 → `Set` | 直接 `Set` |
| `ZRANGE … WITHSCORES`、`ZPOPMIN/MAX`、`ZRANDMEMBER … WITHSCORES` | 扁平 `[m,s,m,s]` → `[(m,s),…]` | 已是嵌套数组 |
| `XPENDING`、`XINFO` | 按位置解析 | 直接 `Map` |
| `EXEC` | 数组内每项的形态由队列内命令决定 | 同上 |

> 这一层是**唯一**允许出现"同一命令两种形状"的地方；出口处统一成 01 文档 §5.6 的仓颉类型，`Command` 实现（`SingleClient` 等）拿到的已经是归一结果。

## 5. 编码

- 命令一律编码成 RESP 数组：`*N\r\n$len\r\nARG\r\n…`；命令名由调用方传入（大写）。
- **二进制安全**：`executeBytes` 接受 `Array<Array<Byte>>`，不做 UTF-8 转换；`execute` 内部把 `String` 转 UTF-8 字节。
- 参数长度上限取 `proto-max-bulk-len` 的保守值（默认 512 MB），超限在客户端就抛 `RedisErrorException`，不发出去。
- 空参数数组、含 `\r`/`\n` 的字符串不需转义（RESP 是长度前缀协议），但**命令名必须非空且不含空白/控制字符（ASCII <= 32 或 127）**，否则抛参数错误。

## 6. 读写与推送

```
Resp 内部：
  reader 线程模型 = 无独立线程（同步读），由调用方在自己的线程里调用 execute
  execute()：写全部命令字节 → flush → 按帧读回复，直到把 1 个顶层帧读完
  读到 '>' 开头的 push 帧 → 不返回，交给 onPush 回调，继续读
```

- **同步模型**：一条 `Resp` 同一时刻只允许一个线程使用（由池保证）。文档明确写"非线程安全"，不做内部加锁——加了锁也解决不了"两个命令交错在同一连接上"的语义问题。
- **推送**：RESP3 连接上 `>` 帧可能在任意时刻插入。`execute` 的循环里遇到就分发；无 handler 时**丢弃并计数**（不阻塞，不抛错），因为丢弃的只可能是订阅/失效通知，不影响命令结果的完整性。
- **RESP2 订阅**：`SUBSCRIBE` 后连接进入推送模式，服务端不再回普通错误帧；这种连接由 `Subscription`（04 文档 §4.2）独占，禁止再走 `execute`。
- **pipeline**：`pipeline()` 一次性写入、按顺序收齐；中途某条回复是 `Error` 时立即抛 `RedisErrorException` 并关闭连接（方向 B；未读回复不再复用连接）。`EXEC` 数组内的错误元素按值保留在 `ReplyArray` 中由上层决定语义。

## 6.1 解码边界

解码器对单行长度（1 MiB）、聚合元素数（1M）、嵌套深度（128）、单帧缓冲上限（512 MiB）、RESP2 批量串长度上限（64 MiB）、浮点尾数数字位数上限（1024）施加限制；十进制解析检查 `Int64` 溢出，浮点解析统一支持指数/`inf`/`nan` 且校验尾随字符。协议错误时回滚解码 `pos` 并关闭连接，错误连接不归还池；`Resp` 通过 `socket.readTimeout` 实现读超时，不再为每条命令创建看门狗线程。

## 7. 超时与错误

| 情况 | 处理 |
| --- | --- |
| 连接超时（建连） | 抛 `ConnectionException`，连接对象不返回给池 |
| 读超时（命令） | **不重试**：连接上可能还有半个帧，状态未知 → 关连接、抛 `ConnectionException` |
| 半包 / 帧不完整 | 同上（这是"读超时"的一种具体形态） |
| 服务端错误帧 | 抛 `RedisErrorException(message)`，连接保留可用；pipeline 场景抛错并关闭连接 |
| `-MOVED` / `-ASK` | 由集群层解析（不在此层消化），`Resp` 只负责把错误原样带出 |
| socket 已关闭再调用 | 抛 `ConnectionException`（`isClosed()` 为 `true` 时快速失败，不尝试写） |

所有异常在 `fountain::f_redis.exception` 包内，基类 `f_base.BaseException`（约束 C8）。`Resp` 只做**分类**，不做重试决策——重试策略统一在 04 文档 §8.1。

## 8. SingleClient 与 Resp 的关系

```cangjie
package fountain::f_redis.client

public class SingleClient <: Command {
    private let resp: Resp              // 不再是 TcpSocket
    public init(resp: Resp, timeout!: ?Duration = None)
    // 命令方法：args → resp.execute(...) → Reply → 转成仓颉侧类型返回
}
```

- `SingleClient` **不直接持有 `TcpSocket`**，也不做任何字节级操作：连接建立、握手、编解码、推送分发全在 `Resp` 内。
- `SingleClient` 的职责只剩两件：命令名 + 参数拼装、`Reply` → 仓颉类型的转换。**不提供 `retryOnWrite` 参数、不做任何自动重试**（失败即抛，路由修正由集群层按 `MOVED`/`ASK` 处理，不属于命令重试）。
- 公开推送与原始逃生口：`SingleClient.onPush(handler: (PushFrame) -> Unit)` 注册推送回调，未注册回调时内建推送丢弃并累计到 `droppedPushCount(): Int64`；`rawExecute`/`rawExecuteBytes` 返回 `PendingReply`（`Reply` 不暴露在公开签名里）。池委派入口 `ClientPool` 提供同名 `onPush`/`droppedPushCount`：所有池化连接（主池与懒建阻塞池）通过共享 `PushState` 汇总丢弃计数，且回调对已存在连接同样生效。
- 池的 `creator` 构造 `SingleClient`（其内部构造 `Resp`）；`destroier` 调 `close()`，最终关闭 `Resp` 与其 socket。
- `Sentinel` 控制连接、`Subscription` 订阅连接同样直接持有 `Resp`，不经由池。

## 9. 测试矩阵

| 维度 | 用例 |
| --- | --- |
| 协议 | RESP2 / RESP3 各跑一遍全部解码用例 |
| 类型 | 14 种前缀 + `$-1`/`*-1`/`_` 三种 null + 属性帧 + 未知类型（必须报错而非静默跳过） |
| 归一变体 | `HGETALL`/`CONFIG GET`（map vs 扁平）、`SMEMBERS` 系（set vs 数组）、`ZRANGE WITHSCORES`（嵌套 vs 扁平） |
| 分片到达 | 把同一段字节按 1、2、3、7、13 字节切开喂解码器，结果必须一致 |
| 握手 | RESP3 成功、`unknown command` 回落、`WRONGPASS`、`NOPROTO`、带 db 与不带 db |
| 推送插入 | 命令回复之间插入 `>` 帧、插入属性帧 |
| 超时 | 服务端不回包、回半包后中断 |
| 大参数 | 接近 `proto-max-bulk-len` 的参数、超限参数 |

## 10. 与本模块其他文档的关系

| 文档 | 关系 |
| --- | --- |
| 01 §5.6 | 对外类型映射：`Reply` → `String`/`Int64`/… 的出口规则 |
| 04 §3、§7.3 | 连接持有模型、`SingleClient` 不自动重连 |
| 04 §4.1 / §4.2 | 阻塞池与订阅连接如何使用 `Resp` |
| 02 §4 | 公开 API 只用仓颉类型：`Reply` 不出现在任何公开签名里 |
