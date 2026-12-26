# Tasks: f_redis 在 Command 增加对象 JSON 读取方法

> 执行顺序即依赖顺序。每组按 `test-driven-development`：先补失败用例（确认失败原因）→ 最小实现 → 回归，跑绿才勾选。测试在 WSL 中执行：`wsl -d Ubuntu-24.04 bash -lc 'source /mnt/d/docs/work/cangjie/cangjie.sh && cd /mnt/d/docs/work/cangjie/projects/fountain/f_redis && cjpm test'`。用例放语义所属包，新建测试文件带完整 Apache 2.0 版权头（年份 2026）。

## 1. 契约声明与生成器同步

- [x] 1.1 先在 `f_redis/src/command/Command_test.cj` 增加失败用例：`UnavailableNodeCommand` 上六个 `getObjectFromJson` 重载均抛带 `host:port` 的 `UnavailableNodeException`，带 `supplier` 的重载断言闭包未被调用；运行 `cjpm test` 确认因缺少 `getObjectFromJson` 编译失败（RED 证据）
- [x] 1.2 更新 `f_redis/scripts/gen_commands.py` 的 `command_root`：为 `command.cj` 追加 `std.time.DateTime`、`fountain::f_data.base.DataFields`、`fountain::f_data.json.{fromJson, toJson}`、`fountain::f_redis.exception.RedisErrorException` 导入；在 `Command` 接口输出六个 `getObjectFromJson` 默认方法（签名与约束遵循需求）并输出 `unixSeconds`、`isUnknownJsonCommand`、`readObjectFromJson`、`readStringObject`、`refreshExpire`、`getOrCreateObjectFromJson`、`writeObjectFromJson` 私有辅助；运行 `python scripts/gen_commands.py --check-cj`、`--check`、`--check-snapshot` 均通过，并确认 1.1 用例转绿
- [x] 1.3 同步文档：`f_redis/doc/02-命令接口规范.md` §4.4 补充对象 JSON 便利方法与命令覆盖计数口径（614 不变、六个方法不入签名基线），`f_redis/scripts/README.md` 记录 `command_root` 新增输出；核对文档与源码签名一致

## 2. SingleClient 对象 JSON 行为（JSON 插件优先 + 字符串回退 + TTL + supplier）

- [x] 2.1 新增 `f_redis/src/client/SingleClient_objectjson_test.cj`（`package fountain::f_redis.client`，自带/复用最小可编程假服务端与 `@DataAssist` 测试对象）：JSON 插件可用路径（`JSON.GET` 还原对象、`JSON.SET key $ <json>` 写入、`EXPIRE`/`EXPIREAT` 设置/刷新 TTL，且不出现 `GET`/`SET`）；先确认测试失败（RED），再使 2.1 相关断言转绿
- [x] 2.2 在同一测试文件补充字符串回退路径：`JSON.GET`/`JSON.SET` 返回 `ERR unknown command` 时改用 `GET`/`GETEX`/`SET`，断言 `GETEX EX`、`GETEX EXAT`、`SET` 带 `EX`/`EXAT` 的参数与结果；断言 `WRONGTYPE` 等非 unknown command 错误原样抛出且不发送 `GET`/`SET` 回退；确认 RED 后转绿
- [x] 2.3 在同一测试文件补充 supplier 与失败语义：未命中调用一次并写入、命中不调用、`supplier` 抛异常时原样抛出且不写入、无 supplier 未命中返回 `None` 且无写入/过期、无过期参数不发过期命令、`expireAt` 的 Unix 秒值精确断言、非法 JSON / 字段不匹配抛异常且不静默降级（带 supplier 不覆盖）；确认 RED 后转绿
- [x] 2.4 同步 `f_redis/README.md`、`f_redis/README_en.md`：能力表/API 段与可编译示例补充六个签名、JSON 插件优先与回退、TTL 刷新/写入、supplier 命中/未命中、解析失败与占位命令异常说明；核对中英与源码一致

## 3. 池与委派拓扑继承默认实现

- [x] 3.1 新增 `f_redis/src/pool/ClientPool_objectjson_test.cj`（`package fountain::f_redis.pool`，用 `TestFakeRedis`）：验证 `ClientPool` 通过 `extend <: Command` 继承默认实现，覆盖 JSON 插件不可用回退读/写与 `supplier` 结果；先确认 RED（若默认实现尚未覆盖）后转绿
- [x] 3.2 新增 `f_redis/src/cluster/ClusterClient_objectjson_test.cj`（用现有 `NodeScript`/`TestFakeRedis` 集群假服务端）：验证 `ClusterClient` 通过默认实现按槽路由 `JSON.GET`/`JSON.SET` 或回退 `GET`/`SET`，并覆盖带 `expire` 的读取；先确认 RED 后转绿
- [x] 3.3 同步 `f_redis/doc/04-连接池设计.md`、`f_redis/doc/05-Sentinel设计.md`、`f_redis/doc/06-Cluster设计.md`：补充对象 JSON 默认方法在各拓扑（含静态哨兵委派、集群按键路由）复用同一语义的说明；核对文档与实现一致

## 4. 回归、冒烟与验收

- [x] 4.1 运行生成器三项校验 `python scripts/gen_commands.py --check`、`--check-cj`、`--check-snapshot` 全部通过，确认未运行 `--emit-all` 覆盖既有手改
- [x] 4.2 在 WSL Ubuntu-24.04 运行 `f_redis` 全量 `cjpm test` 全绿（含既有用例）；记录实际执行结果，既有失败也如实报告
- [x] 4.3 真实 Redis 冒烟：在 `f_redis/src/integration/RealRedisSmoke_test.cj` 的单节点真实用例补充 `getObjectFromJson` 字符串回退路径往返、supplier 写入与带过期读取（`PTTL > 0`）；在 WSL 跑 `bash scripts/smoke_real_redis.sh`（若本机无 redis-server/redis-sentinel 则记录未执行原因，不伪造结果）
- [x] 4.4 运行 `openspec validate json --strict`，并把 `openspec/changes/json/` 的 proposal/design/tasks/specs delta 同步为 `f_redis/doc/spec/json/` 副本

## Workflow follow-up

- 用户评审 design.md 与 tasks.md（评审门禁）；反馈用 `openspec-update-change` 折回产物并保持一致。本次按用户「走 openspec 全流程」指令连续执行后续步骤。
- 步骤 4 按本 tasks 逐任务 TDD 实施并勾选；跑绿才勾。
- 步骤 5 运行 `openspec-verify-change`（或回退 `openspec validate json --strict` + 三对齐）并完成全量回归/冒烟门禁，CRITICAL 清零。
- 步骤 6 `openspec-archive-change` 后，以最终版覆盖更新 `f_redis/doc/spec/json/`（proposal/design/tasks 与 specs delta）。
- 交付：按仓库流程提交/推送/建 tag（若用户要求）；本变更默认不改版本号，升版按发布流程另行处理。
