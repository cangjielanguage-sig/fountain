# f_redis 命令层生成器

`docs/03-命令覆盖清单/` 与 `Command` 的 614 个接口方法（599 条命令 + 15 个便捷变体；607 条命令清单中 8 条不进 `Command`）由本目录的脚本从 `commands.json` 机械生成，**不手工编辑**。`Command` 根接口另由 `command_root` 输出 2 个批量删除重载（`delKeys(scanSize: Int64, pattern: String): Int64` 与默认实现 `delKeys(pattern: String): Int64`）以及 6 个对象 JSON 读取默认实现（`getObjectFromJson<T>` 的 `key`/`expire`/`expireAt`/`supplier` 组合），随后输出同文件私有辅助函数与 JSON 命令能力探测状态（`AtomicInt8` 三态 `hasJsonCmd`、`protected func resetHasJsonCmdForTest()`），均不计入 614 命令方法/签名基线。

## 数据来源

`commands.json` 是 Redis 官方命令库（`redis/docs`）在 **8.12** 时点的快照，随仓库固定，保证离线可重复生成。升级 Redis 时替换该文件并重跑生成。

## 用法

```bash
python3 scripts/gen_commands.py                 # 生成/刷新 docs/03-命令覆盖清单
python3 scripts/gen_commands.py --check         # 校验 docs 与命令库一致（CI 用，不一致退出码 1）
python3 scripts/gen_commands.py --snapshot      # 写签名基线 signatures.baseline.txt
python3 scripts/gen_commands.py --check-snapshot # 校验签名未漂移（方法名/形参/返回类型）
python3 scripts/gen_commands.py --emit-cj       # 生成 src/command 下的 22 个接口 + Command + UnavailableNodeCommand
python3 scripts/gen_commands.py --check-cj      # 校验 src/command 与命令库一致（CI 用）
python3 scripts/gen_commands.py --emit-client   # 重新生成 SingleClient
python3 scripts/gen_commands.py --emit-delegates # 重新生成各池/集群/哨兵的委派实现
python3 scripts/gen_commands.py --emit-all      # 一次性同步接口、SingleClient、委派与 03 清单
```

## 生成规则（与 `docs/02-命令接口规范.md` 4.1/4.2 对应）

- 命令按 `group` 归入 22 个分类接口；`suggestion` 并入 `SearchCommand`，`bf/cf/cms/topk/tdigest` 合并为 `BloomCommand`。
- 参数**逐项展开**为具名形参：键/字符串 → `String`，整数/时间 → `Int64`，双精度 → `Float64`，阻塞时长 → `Duration`，token → `Bool = false`，可选 → `?T = None`，可重复 → `Array<T>`，成对重复 → `Array<(K, V)>`；`numkeys`/`numfields` 计数不生成形参。
- 返回类型只用仓颉侧类型；尚未核定的标 `T`（接口中为 `PendingReply`）并计入「待核定」（当前 57/607，含容器/分派器命令）。
- 20 个容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等）保留 `args: Array<String>` 兜底。
- `Command` 额外的 `delKeys` 两个重载、`getObjectFromJson<T>` 六个对象 JSON 默认方法与私有辅助（`JSON.GET`/`JSON.SET` 优先、unknown command 回退 `GET`/`GETEX`/`SET`、`EXPIRE`/`EXPIREAT` 或 `EX`/`EXAT`、`toJson`/`fromJson` 转换）、JSON 命令能力探测缓存（文件级 `private let hasJsonCmd = AtomicInt8(0)` 的 `0/1/2` 三态、成功 `compareAndSwap(0, 1)`、unknown command `compareAndSwap(0, 2)`、状态 `1`/`2` 直走不探测、模块内 `protected func resetHasJsonCmdForTest()` 测试复位入口，以及 `std.sync.AtomicInt8` 导入）、`UnavailableNodeCommand` 的 2 参占位实现、`SingleClient.delKeys`（单连接 SCAN 循环 + 每页按键数上限 1000 分批 DEL）、`StaticSentinelClient.delKeys`（委派内部 `Command`）与 `ClusterClient.delKeys`（逐主 `SCAN` 后按槽分组经 `doExecuteSlot` 删除，避免集群跨槽 `DEL` 触发 `CROSSSLOT`）由 `--emit-cj` / `--emit-client` / `--emit-delegates` 一并生成；`--check-cj` 校验 `src/command` 含这些内容。

## 内置校验

- 方法名在接口内唯一；
- 形参名满足 `^[a-z][A-Za-z0-9]*$` 且方法内唯一；
- 命令清单总数 607、`Command` 基础方法 599 + 变体 15 = 614（`emit_cj` 内置计数与唯一性守护）、分类接口 22、`Command` 继承列表与分类表逐项一致；`delKeys` 2 个重载、`getObjectFromJson<T>` 6 个默认方法、JSON 能力探测缓存符号（`hasJsonCmd`/`resetHasJsonCmdForTest`）不参与上述 614 计数与签名基线；
- `--check` 全量比对已生成文件，任何漂移都会暴露。
