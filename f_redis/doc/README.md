# f_redis 设计文档

纯仓颉实现的 Redis 客户端。本目录是**编码前的设计基线**：先定接口与拓扑语义，再写代码。

- 状态：草案 v0.1（2026-12-09）
- 目标服务端：Redis **8.12**（命令覆盖 607 条）
- 硬依赖：`fountain::f_pool`（连接池）、`fountain::f_base`、`fountain::f_util`（CRC16-XMODEM 等哈希工具）

## 阅读顺序

| # | 文档 | 何时读 |
| --- | --- | --- |
| 1 | [01-总体设计](./01-总体设计.md) | 先看：形态矩阵、分层、包结构、值模型、错误模型 |
| 2 | [02-命令接口规范](./02-命令接口规范.md) | 写命令层之前：22 个接口（含 `BloomCommand`）、命名规则、`UnavailableNodeCommand` |
| 3 | [04-连接池设计](./04-连接池设计.md) | 写池/路由之前：一致性哈希环、无键命令、借还协议 |
| 4 | [05-Sentinel设计](./05-Sentinel设计.md) | 写 Sentinel 之前：CREATION 策略表、状态迁移表 |
| 5 | [06-Cluster设计](./06-Cluster设计.md) | 写集群之前：槽位、MOVED/ASK、四种拓扑 |
| 6 | [03-命令覆盖清单](./03-命令覆盖清单/00-索引.md) | 对照实现进度：逐命令语法/复杂度/标志/键位/接口骨架 |
| 7 | [08-RESP层设计](./08-RESP层设计.md) | 写协议层之前：`Resp`（protected）、握手与协议协商、帧归一、pipeline/推送 |
| 8 | [09-门面API设计](./09-门面API设计.md) | 业务接入前：`Redis` 工厂与 `MasterSlaves`，一条语句建出任意拓扑 |
| 9 | [07-待确认清单](./07-待确认清单.md) | **每轮评审先看**：22 项决策记录（P1~P22 已定 / 约束 C1~C22，含已废止例外） |

## 一句话架构

```
业务 ──> Command 接口（22 个分类接口 + Resource）
           ▲
           ├─ SingleClient / ClientPool / MasterSlavePool / MultiPool / MultiMasterSlavePool
           ├─ SentinelClient / StaticSentinelClient / ClusterClient
           └─ UnavailableNodeCommand（拓扑不可用时的占位）
                       │
                    f_pool.Pool<SingleClient> ── Resp（protected）── TcpSocket ── RESP2/RESP3
```

## 术语

| 术语 | 含义 |
| --- | --- |
| 单节点 | 一个主节点，无从 |
| 主从 | 一个主 + N 个从（N≥1），主写从读 |
| 哈希环 | 多个主节点按 `murmurHash(key)`（128 位）落在 160×N 个虚拟节点上选主，**不是分片**（节点丢失即数据丢失） |
| 伪集群 | 只有一个主节点的 Redis Cluster 部署，槽位全部指向它 |
| CREATION | Sentinel 初次/重新构造 `Command` 实例的过程（05 文档 5） |
| 键位元数据 | 03 文档「标志·键」列，供路由层解析命令的键参数 |

## 重新生成命令清单

`03-命令覆盖清单/` 全部内容由脚本从 Redis 命令库生成，**不要手工编辑**：

```
python3 scripts/gen_commands.py     # 数据源：commands.json（redis/docs）
```

生成器内置校验：22 个分类、607 条命令、方法名无重复。Redis 升级时更新 `commands.json` 后重跑，接口只增不改。

> 脚本与 `commands.json` 尚未入库，待确认放置位置后提交到 `f_redis/scripts/`。
