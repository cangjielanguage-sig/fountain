# Spec Delta

## Purpose

定义 `f_redis` 与 Redis 服务端之间的线格式契约：默认 RESP3、可回落 RESP2，两种协议的回复在客户端出口处归一到同一套语义，使上层命令接口无需感知协议差异。

## ADDED Requirements

### Requirement: 协议协商

客户端建立连接时 SHALL 发送 `HELLO 3`（携带 `AUTH` 与 `SETNAME`）完成认证与协议协商；协商结果 MUST 以服务端回复为准，而不是本地配置。

#### Scenario: RESP3 服务端

- **WHEN** 服务端支持 `HELLO 3` 并返回 `proto: 3`
- **THEN** 该连接以 RESP3 解码，且后续回复中 map/set/double/boolean 按 RESP3 类型解释

#### Scenario: 老服务端回落

- **WHEN** 服务端返回 `unknown command 'HELLO'` 或 `NOPROTO`
- **THEN** 客户端回落到 RESP2：单独执行 `AUTH`（若有凭据），再执行 `SELECT db`，连接以 RESP2 解码

#### Scenario: 凭据错误

- **WHEN** 服务端返回 `WRONGPASS` 或 `NOAUTH`
- **THEN** 客户端关闭连接并抛出凭据类异常，不在握手阶段重试

### Requirement: 回复归一

对外暴露的回复语义 MUST 与协议版本无关：RESP2 与 RESP3 下同一命令的返回值在客户端出口处保持一致。

#### Scenario: 哈希回复

- **WHEN** 执行 `HGETALL`，服务端分别以 RESP2 扁平数组与 RESP3 map 回复
- **THEN** 调用方在两种协议下都得到同一映射类型（键值对集合），元素数量与内容一致

#### Scenario: 集合回复

- **WHEN** 执行 `SMEMBERS`（或 `SINTER`/`SUNION`/`SDIFF`），RESP2 返回数组、RESP3 返回 set
- **THEN** 两种协议均归一为无序集合类型

#### Scenario: 带分值的范围查询

- **WHEN** 执行 `ZRANGE key 0 -1 WITHSCORES`，RESP2 返回扁平 `[m1,s1,m2,s2]`、RESP3 返回嵌套 `[[m1,s1],…]`
- **THEN** 两种协议均归一为"成员+分值"的成对序列，顺序不变

#### Scenario: 空值

- **WHEN** 键不存在，服务端以 `$-1`、`*-1`（RESP2）或 `_`（RESP3）回复
- **THEN** 客户端统一表达为"无值"，命令接口以可空类型承载，而非空字符串或零

### Requirement: 编码与二进制安全

请求编码 SHALL 使用 RESP 数组形式且 MUST 保持参数二进制原样，不得因 UTF-8 转换丢失字节。

#### Scenario: 二进制参数

- **WHEN** 参数包含 `0x00`、`0xFF` 等非 UTF-8 字节
- **THEN** 客户端经字节数组形参（原始逃生口 `rawExecuteBytes`）以字节数组形态编码发送，服务端收到的字节与调用方给出的一致

#### Scenario: 超长参数

- **WHEN** 单个参数长度超过服务端 `proto-max-bulk-len` 的保守上限
- **THEN** 客户端在发送前抛出参数类异常，不发出该命令

### Requirement: 流水线与遇错即止

客户端 SHALL 支持一次发送多条命令并按序收齐回复；其中某条为错误回复时 MUST 立即抛出 `RedisErrorException`（与 design §15.4 一致，遇错即止，不再继续返回后续结果）。

#### Scenario: 批量执行含错误

- **WHEN** 流水线中第 2 条命令被服务端拒绝，其余命令成功
- **THEN** 第 1 条正常、读到第 2 条错误回复时立即抛 `RedisErrorException`，不返回后续结果（`Pipeline_test` 断言）

#### Scenario: 事务回复

- **WHEN** 以流水线方式执行 `MULTI`、若干命令、`EXEC`
- **THEN** `EXEC` 的每个元素与该批命令一一对应，错误元素不丢失

### Requirement: 推送帧分发

RESP3 连接上出现的推送帧 MUST 与命令回复分离，不得污染命令返回值。

#### Scenario: 回复之间插入推送

- **WHEN** 在执行普通命令的等待期间服务端插入 `>` 推送帧（订阅消息或失效通知）
- **THEN** 该帧交给推送处理方，命令返回值仍是本条命令的回复

#### Scenario: 未注册处理方

- **WHEN** 收到推送帧而调用方未注册处理方
- **THEN** 客户端丢弃该帧并计数，不阻塞、不抛错、不影响后续命令

### Requirement: 连接级错误分类

协议层 SHALL 区分"命令未执行"与"结果未知"两类失败，供上层**路由修正（`MOVED`/`CLUSTERDOWN` 刷新槽表）与错误上报**使用；本模块不做命令重试（design §15.4）。

#### Scenario: 服务端明确拒绝

- **WHEN** 收到 `-MOVED`、`-ASK`、`-TRYAGAIN`、`-CLUSTERDOWN` 或普通错误回复
- **THEN** 该连接仍可用，错误以服务端错误语义上报

#### Scenario: 读超时或半包

- **WHEN** 读取回复超时，或读取过程中连接中断
- **THEN** 客户端标记该连接不可再用并抛出连接类异常；协议层自身不做重试
