# Spec Delta

## Purpose

定义 `f_redis` 的命令层契约：22 个按数据类型划分的接口合成唯一入口 `Command`，覆盖 Redis 8.12 的 599 条命令并附 15 个便捷变体方法（共 614 个接口方法；607 条命令清单中 8 条不在 `Command`：`DBSIZE`/`FLUSHALL` 走 `broadcast`/`rawExecute`，6 条订阅命令走 `Redis.subscription`/`Subscription`）；参数逐项展开、返回值只用仓颉侧类型；无可用节点时由占位命令统一报告。

## ADDED Requirements

### Requirement: 命令覆盖与组合根

`Command` SHALL 是唯一组合根接口，继承 `Resource` 与全部 22 个分类接口；每个分类接口 MUST 只描述一类命令，且其成员方法覆盖该类的全部 Redis 命令。

#### Scenario: 覆盖计数

- **WHEN** 统计 `Command` 的父接口与各接口方法
- **THEN** 父接口为 22 个分类接口 + `Resource`，方法总数为 614（599 条命令 + 15 个便捷变体：`sortStore`/`georadiusWithDetail`/`geosearchWithDetail`/`bitfieldOps`/`*One`/`*Count`/`*WithScore`），且无重复方法名；上述 8 条排除命令不出现在任何分类接口（替代入口：`DBSIZE`/`FLUSHALL` 经广播/`rawExecute`，`SUBSCRIBE`/`PSUBSCRIBE`/`SSUBSCRIBE`/`UNSUBSCRIBE`/`PUNSUBSCRIBE`/`SUNSUBSCRIBE` 经 `Redis.subscription`/`Redis.multiSubscription` 返回的独立连接订阅句柄）

#### Scenario: 新增分类

- **WHEN** 后续版本新增一个命令分类
- **THEN** 该分类必须同时加入 `Command` 的继承列表，且覆盖计数随之更新；缺项时构建期校验失败

#### Scenario: 反向继承

- **WHEN** 某分类接口试图继承 `Command`
- **THEN** 该设计被拒绝（会形成继承环，且使单类命令的实现无法表达）

### Requirement: 参数逐项展开

命令方法 MUST 为每个 Redis 参数提供独立形参，禁止用单一字符串数组承载全部参数；形参类型 MUST 只用仓颉类型与集合类型。

#### Scenario: 可选参数

- **WHEN** 命令含可选参数（如 `SET` 的 `EX seconds`、`NX`）
- **THEN** 形参以命名参数 + 默认值表达（可空标量默认为无、开关默认为假），调用方无需构造任何字符串数组

#### Scenario: 可重复与成对参数

- **WHEN** 命令含可重复参数（`MGET key [key …]`）或成对重复参数（`ZADD score member [score member …]`）
- **THEN** 分别表达为同类型元素集合与"键值成对"集合，仍是一个独立形参

#### Scenario: 计数前缀

- **WHEN** 命令形如 `numkeys key [key …]` 或 `FIELDS numfields field [field …]`
- **THEN** 计数字段不生成形参，个数由集合长度推导

#### Scenario: 容器命令

- **WHEN** 命令本身只是容器（`CLIENT`、`CLUSTER`、`CONFIG`、`ACL` 等 20 个），其子命令已各自具名
- **THEN** 容器命令保留一个"参数列表"入口作为兜底，子命令方法一律逐项展开

### Requirement: 返回类型只用仓颉侧类型

命令方法的返回值 MUST 使用仓颉类型与集合类型（字符串、整数、浮点、布尔、列表、映射、集合、可空值、JSON 值），不得暴露内部帧类型。

#### Scenario: 标量

- **WHEN** 命令返回整数、双精度或状态
- **THEN** 分别以整数、浮点、布尔表达；失败一律以异常表达，不以布尔假表示失败

#### Scenario: 集合类

- **WHEN** 命令返回哈希、集合或带分值的序列
- **THEN** 分别以映射、集合、"成员+分值"序列表达

#### Scenario: 扫描类

- **WHEN** 命令返回游标 + 本批元素（`SCAN`、`HSCAN` 等）
- **THEN** 以"游标 + 元素集合"表达，游标为零表示结束

#### Scenario: JSON

- **WHEN** 命令属于 `JSON.*`
- **THEN** 返回 JSON 值类型（保留整数/小数/布尔/字符串/数组/对象区分），不返回通用值容器

### Requirement: 无可用节点占位

拓扑不可用时 SHALL 由占位命令实例承载调用方请求，其全部命令方法 MUST 抛出带节点标识的"节点不可用"异常。

#### Scenario: 占位命令被调用

- **WHEN** 调用方在无可用节点期间执行任意命令
- **THEN** 抛出异常，异常消息为 `host:port` 形式的节点标识

#### Scenario: 占位命令不伪装成功

- **WHEN** 调用方执行有返回值的命令
- **THEN** 不得返回空值/零/空集合等"看似正常"的默认值，必须抛异常

#### Scenario: 占位对象生命周期

- **WHEN** 查询占位对象的关闭状态或对其调用关闭
- **THEN** 关闭状态恒为"未关闭"，关闭操作为空操作（它是替换链上的占位，不代表已销毁）

### Requirement: 异常体系统一

模块对外抛出的异常 MUST 全部以仓库统一异常基类为父类，并携带可定位的上下文。

#### Scenario: 异常捕获

- **WHEN** 调用方以统一异常基类捕获
- **THEN** 能捕获到本模块的全部异常类型（服务端错误、连接错误、池耗尽、跨槽、重定向超限、广播失败、节点不可用）

#### Scenario: 服务端错误保真

- **WHEN** 服务端返回错误回复
- **THEN** 异常中保留服务端原始错误文本，供调用方判别错误类别
