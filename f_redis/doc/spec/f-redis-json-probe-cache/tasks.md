# Tasks

> 执行顺序即依赖顺序；每组按其所属工作同步落地测试与文档。测试在 `f_redis` 目录下执行 `cjpm test`，新测试文件带 Apache 2.0 版权头（年份 2026）。

## 1. 核心状态机、生成器与文档

- [x] 1.1 新增 `f_redis/src/client/SingleClient_jsonprobe_test.cj`（`package fountain::f_redis.client`，复用同包 `MiniFakeRedis`，含版权头）：先用失败用例覆盖 `0 → 1`（首次 `JSON.GET` 成功后后续直走 JSON 路径、不再回退 `GET`）、`0 → 2`（首次 unknown 后后续读取只发 `GET`/`GETEX`、带 `supplier` 写入只发 `SET` 且不出现 `JSON.*`）、未判定时 `WRONGTYPE` 原样抛出且下一次仍重新探测、状态 `1` 普通错误不改变状态、复位入口可把状态归零后重新探测；运行 `cjpm test` 确认因缺少状态/复位入口而失败（RED 证据）
- [x] 1.2 修改 `f_redis/scripts/gen_commands.py` 的 `command_root` 与 `OBJECT_JSON_HELPERS`：在生成物导入 `std.sync.AtomicInt8`，定义 `private let hasJsonCmd = AtomicInt8(0)` 与 `protected func resetHasJsonCmdForTest(): Unit`；重写 `readObjectFromJson` / `writeObjectFromJson` 三分支（0 原位探测 + 成功 `compareAndSwap(0, 1)` / unknown `compareAndSwap(0, 2)` / 其他错误原样抛出且不改状态；1 直走 `jsonGet`/`jsonSet` 及 TTL；2 直走 `get`/`getex`/`set` 跳过异常探测），抽取私有辅助保持 TTL/解码/supplier 语义不变；运行 `python3 scripts/gen_commands.py --emit-cj` 确认除 `src/command/command.cj` 外无其它生成物变化，执行 `--check`、`--check-cj`、`--check-snapshot` 通过，并确认 1.1 用例转绿
- [x] 1.3 同步文档：更新 `f_redis/README.md`、`f_redis/README_en.md` 能力表「对象 JSON」与命令层语义条目（进程级 0/1/2 状态、成功/unknown 转换、普通错误不改状态、已判定后不再探测、状态 2 不再发送 `JSON.*`）；更新 `f_redis/doc/02-命令接口规范.md` §4.4、`f_redis/doc/04-连接池设计.md` §5.6.2、`f_redis/doc/05-Sentinel设计.md` 与 `f_redis/doc/06-Cluster设计.md` 的 `getObjectFromJson` 补充说明、`f_redis/scripts/README.md` 的 `command_root` 输出说明；核对文档与源码/生成器口径一致且公开 API 列表未新增入口

## 2. 并发安全与既有测试兼容

- [x] 2.1 在 `SingleClient_jsonprobe_test.cj` 增加并发首次探测用例：多个工作线程各自独立客户端同时访问同一假服务端，使用 `SyncCounter` 等待全部完成、`AtomicInt64` 统计命令；分别验证全成功场景所有线程成功且后续稳定走 JSON 路径、全 unknown 场景所有线程经字符串路径成功且后续不再发送 `JSON.*` 命令，并每个用例前后复位状态；运行对应测试类通过
- [x] 2.2 更新既有测试兼容与隔离：`f_redis/src/client/SingleClient_objectjson_test.cj`、`f_redis/src/pool/ClientPool_objectjson_test.cj`、`f_redis/src/cluster/ClusterClient_objectjson_test.cj` 每个用例开头/finally 调用复位入口，并把回退供应商用例的日志断言更新为「unknown 置 2 后写入直接 `SET`、无第二次 `JSON.SET`」；`f_redis/src/command/Command_test.cj` 占位命令用例与 `f_redis/src/integration/RealRedisSmoke_test.cj` 对象 JSON 用例前后复位；运行 `cjpm test` 确认既有 411 条基线及当前全部用例（含新增）全绿
- [x] 2.3 同步补充文档中与既有测试兼容相关的说明（`f_redis/README.md`/`README_en.md` 测试段与 `f_redis/doc/04-连接池设计.md` 测试/复位说明）：记录既有对象 JSON 用例逐用例复位、回退供应商断言变化与非公开复位入口用途；核对中英文与源码一致

- [x] 2.4 补齐 verify 指出的两条场景用例：1) 未判定状态下 `JSON.GET`/`JSON.SET` 成功置 1 后，后续 `fromJson` 解码失败或 `EXPIRE` 失败时异常传播且状态保持 1、后续调用仍直走 JSON 路径不回退 `GET`/`SET`；2) 未判定状态下 `JSON.SET` 返回 `WRONGTYPE` 等非 unknown 错误时原样抛出、不回退 `SET`、状态保持 0 且下一次调用仍探测 `JSON.SET`/`JSON.GET`。运行对应测试并确认全量 `cjpm test` 通过

## 3. 全量验证与规格同步

- [x] 3.1 在 `f_redis` 运行生成器三项校验 `python3 scripts/gen_commands.py --check`、`--check-cj`、`--check-snapshot` 与全量 `cjpm test`，统计实际通过用例数并更新 `f_redis/README.md`、`README_en.md` 测试段数量；若本机有 `redis-server`/`redis-cli`/`redis-sentinel`，运行 `bash scripts/smoke_real_redis.sh` 确认真实 Redis 回退路径冒烟通过（无环境则如实记录未执行原因，不伪造结果）
- [x] 3.2 把本变更的 `proposal.md`、`specs/**`、`design.md`、`tasks.md` 完整同步到 `f_redis/doc/spec/f-redis-json-probe-cache/`，用 `diff -r` 确认与 `openspec/changes/f-redis-json-probe-cache/` 除 `.openspec.yaml` 外无差异；运行 `/mnt/linux_share/storage/Users/currentUser/.local/bin/openspec validate f-redis-json-probe-cache --strict` 通过

## Workflow follow-up

- 用户评审本规划后，以 apply 流程按 tasks 逐项实施并勾选；测试先 RED 后转绿，跑绿才勾选。
- 评审反馈用 `openspec-update-change` 折回 proposal/specs/design/tasks 并同步 `f_redis/doc/spec/f-redis-json-probe-cache/`。
- 实施完成后按仓库流程提交；默认不改版本号，不新增依赖/配置项，不变更公开 API 与 614 命令签名基线。
