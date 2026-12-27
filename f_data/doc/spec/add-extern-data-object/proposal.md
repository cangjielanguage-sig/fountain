# Proposal

## Why

`f_data` 的数据对象能力目前只对**实现了 `DataFields<T>` 的类**开放：类必须写 `@DataAssist[props fields]`（或手写接口实现），才能获得 `DataObject<T>` 的按名读写、实例复制、与 `Data` / JSON 互转。现实里有大量类不能或不想改：

- 第三方库、标准库或历史代码里的类（如已有 DTO、配置载体），不能加 `@DataAssist` 宏；
- 仅作为数据载体但并不准备对外暴露 `DataFields<T>` 接口的类；
- 字段类型已支持 `DataFields<T>`，但类本身没有实现该接口的类。

SDK 1.3.0 的 `std.core` 提供 `Extern<T>` / `ForeignRuntime<T>` 机制（WSL `Cangjie Compiler: 1.3.0-alpha.20261226001009` 探针验证）：把任意值包装成 `Extern<T>` 后，`e.f`、`e.f = v`、`e[i]`、`e[i] = v`、`e(args)` 与隐式 `toExtern` / 显式 `fromExtern` 都由运行时类型 `T` 的静态函数实现。它正好可以给**未实现 `DataFields<T>` 的类**提供一条动态成员访问通道，配合 `std.reflect` 的 public 成员元数据实现与 `DataObject<T>` 等价的读写/复制能力。

新能力作为**独立的新类 `ExternDataObject<T>`** 提供，不把任何成员塞进 `DataObject<T>`；`DataObject<T>` 的类约束（`T <: ObjectData<T> & DataFields<T>`）与既有语义保持原样，两侧通过 `Data` / `populate` 双向复制。

## What Changes

在 `fountain::f_data.base` 新增（由 `fountain::f_data` 重导出）：

1. **`ExternDataRuntime <: ForeignRuntime<ExternDataRuntime>`**：`f_data` 的 Extern 运行时类型。`Extern<ExternDataRuntime>` 以任意 Cangjie 值为 payload，通过 `toExtern` / `fromExtern` 包装与还原；`memberAccess` / `memberUpdate` / `indexedAccess` / `indexedUpdate` 用 `std.reflect` 对实例的 public 实例成员做动态读写；`functionCall` 不支持（抛 `ExternFunctionAccessException`）；String 索引视为字段名。
2. **`ExternDataObject<T>`**：新类，`T` 不做 `DataFields<T>` / `ObjectData<T>` 约束。实现 `SimpleDataObject & Collection<(String, Data)> & NamedData`（与 `DataObject<T>` 相同的一组接口），提供：
   - `ExternDataObject(data: T)`（校验必须是类实例）、`getData()`、`typeInfo`、`dataCreator()`；
   - `size` / `isEmpty()` / `iterator()` / `fields()` / `mutableFields()`；
   - `get(name)` / `get<V>(name, flag)` / `set(name, value[, flag])` / `set<V>(...)` / `[]` / `[]=`；
   - `annotations(name)` / `annotation<A>(name)` / `toString()`；
   - 静态 `populate(src[, target][, flag])`：`src` 支持 `Data`（含 `DataObject<DF>`、`ExternDataObject<U>`、`DataAny`、JSON 的 `DataJson*`、`DataDict` 等）与 `S <: ObjectData<S>`（`@DataAssist[fields]` 类实例），返回 `?T`。
3. **双向复制**（不改 `DataObject` 的既有成员声明）：
   - 未实现 `DataFields<T>` → 已实现：`DataObject<Modern>.populate(ExternDataObject<Plain>(plain))`（`ExternDataObject<T>` 自身是 `Data`/`ToData` 且可迭代 `(String, Data)`）。
   - 已实现 `DataFields<T>` → 未实现：`ExternDataObject<Plain>.populate(DataObject<Modern>(modern))`、`ExternDataObject<Plain>.populate(modern)`（`modern: Modern <: ObjectData<Modern>`）、以及带 `target: Plain` 的重载。
   - 未实现 → 未实现：`ExternDataObject<B>.populate(ExternDataObject<A>(a))` 或带 target 的重载（来源均为 `Data`）。
4. **字段规则**：
   - 只读写**实例运行时类型自身声明的 public 实例成员变量 / public 实例成员属性**（含 `public mut prop`）；忽略 `private` / `internal` / `protected` 与静态成员；
   - **不支持继承成员**：`std.reflect` 的 `InstanceVariableInfo.getValue/setValue`、`InstancePropertyInfo.getValue/setValue` 严格要求实例运行时类型等于声明类型（WSL 探针实测：`expect 'Base', got 'Sub'` 抛 `IllegalTypeException`），基类成员信息无法作用于子类实例；子类实例仅暴露本类声明的 public 成员。这与 `@DataAssist[fields]` 的合并父字段行为不同，文档必须说明；
   - 只读成员（`let` / 只有 getter 的属性）可读、不可写；写入按「缺失字段」规则（`IGNORE_FIELD_NOT_FOUND`）处理，与 `DataObject.set` 对只读字段（不在 `mutableFields` 中）的行为一致；
   - 保留 `@FieldAlias`、`@Validator` 注解语义（验证规则与 `MutableField.set` 相同，遵守 `IGNORE_VALIDATION` / `IGNORE_NOT_MATCHED_VALIDATION`）；
   - 字段读写经 `Extern<ExternDataRuntime>` 通道完成；`Data` ↔ 字段值转换沿用 `DataObject` 的 flag 语义（`SILENCE`/`DEFAULT`、`IGNORE_*`、溢出策略等）。
5. **类型与嵌套**：
   - 字段类型实现 `DataFields<T>`（基础类型、`String`、`Bool`、`DateTime`、`Duration`、`Unit`、`Option<T>`、`Array<T>` / `ArrayList<T>` / `HashMap<K,V>` 等容器、`@DataAssist[fields]` 类等）时，经反射调用泛型 `convert<T>` 按 `DataFields<T>` 静态转换语义转换（任务 1 已探针验证 `Int64` / `String` / `Array<Int64>` / `ArrayList<Int64>` / `HashMap<String, Int64>` / `Option<Int64>` 可用，含失败返回 `None`）；
   - 字段类型为未实现 `DataFields<T>` 的普通类时递归处理：读方向转 `DataDict`；写方向优先原地填充当前字段已有实例，否则用 public 无参构造创建后写入，无无参构造且无现有实例按转换失败（`IGNORE_FIELD_NOT_CONVERTABLE`）处理。
6. **构造/创建**：`populate(src)` / `dataCreator()` 通过反射查找并调用 public 无参构造成目标类型实例；不存在时抛 `DataException` 并说明原因；`populate(src, target)` 不要求无参构造。`ExternDataObject` 自身 `toData()` 返回自身（与 `DataObject<T>` 一致），可直接走 `toJson(eo)` / `JsonValue.from(eo.toData())` 输出 JSON 对象。
7. **测试与文档**：新增 `f_data/src/test/ExternDataObject_test.cj`（13 个用例，TDD 红→绿，含并发元数据缓存用例），`f_data/README.md` / `README_en.md` 成对补充章节。

### 明确不做（Non-goals）

- 不修改 `DataObject<T>`、`DataFields<T>`、`ObjectData<T>`、`@DataAssist` 的既有声明/生成规则；
- 不支持继承成员、私有 / internal / protected / 静态成员；
- 不支持 `Extern` 调用语义（`functionCall`）与函数类型字段；
- 不镜像 `DataObject` 的 `tryParse`/`parse`（依赖 `Parsable<T>`）与 `populate(src, map)` 的 Map 导出重载（与实例复制无关，后续可按需追加，属兼容的新增）；
- 不处理循环引用对象图（与现有 `DataObject` 行为一致；文档注明）。

## Capabilities

### New Capabilities

- `extern-data-object`：未实现 `DataFields<T>` 的类经 `ExternDataRuntime`（`Extern<ExternDataRuntime>`）获得与 `DataObject<T>` 等价的自身 public 成员读写、复制与 JSON/Data 互转能力，并与实现了 `DataFields<T>` 的类实例双向复制。

### Modified Capabilities

无。

## Impact

- 代码：新增 `f_data/src/base/ExternDataRuntime.cj`（公开运行时 + 内部 `ExternFields` / `ExternDataSupport`）与 `f_data/src/base/ExternDataObject.cj`；不修改 `DataObject.cj`、`ObjectFields.cj`、`DataFields.cj`、`DataAssist.cj`、`DataJson.cj`。
- 公开 API：**仅新增** `ExternDataRuntime`（public class，7 个 ForeignRuntime 静态函数）与 `ExternDataObject<T>`（public class）；无新增公开桥接函数，`DataObject` 零改动、无兼容性破坏。
- 测试：新增 `f_data/src/test/ExternDataObject_test.cj`（13 个用例，全部通过）；`f_data` 全量 `cjpm test` 结果 `TOTAL 200 / PASSED 197 / SKIPPED 2 / FAILED 1`（唯一失败为基线既有的 `testUncomparableFieldIsNotSilentlyEqual`，本变更未触碰该缺陷）；`f_codec` / `f_orm` / `f_rpc` 依赖模块 `cjpm build` 全部成功。
- 文档：`f_data/README.md` 与 `f_data/README_en.md` 同步新增 `ExternDataObject` 章节与示例；`f_data/doc/spec/add-extern-data-object/` 落盘规划产物。
- 已知环境约束：本机 SDK `1.3.0-alpha.20261226001009` + cjpm `1.3.0-alpha.15` 下，local-mode 模块的 `cjpm test` 因 `cjc` 的 `--enable-local-mode` 与测试构建默认 `--export-for-test`/mock 默认值冲突而报错（基线复现）；测试验证时临时在 `f_base/cjpm.toml`、`f_data/cjpm.toml` 的 `compile-option` 追加 `--mock=off`，验证后还原、不提交。
