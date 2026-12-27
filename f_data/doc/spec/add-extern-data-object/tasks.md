# Tasks

## 1. 环境与探针（实现前）

- [x] 1.1 确认 WSL 使用 1.3.0 官方工具链（`/mnt/d/docs/work/cangjie/cangjie-linux-bin/sdk/1.3.0/cangjie`，`cjc 1.3.0-alpha.20261226001009` / `cjpm 1.3.0-alpha.15`），不使用 cjcj；`f_data` 基线 `cjpm build` 成功。
- [x] 1.2 探针验证并确认：`PackageInfo.get('fountain::f_data.base').getFunction('convert', [TypeInfo.of<Data>(), TypeInfo.of<UInt64>()])` 可用，以 `genericTypeArgs=[TypeInfo]` 反射调用并动态解包 `Option<T>`；`Int64`/`String`/`Array<Int64>`/`ArrayList<String>`/`HashMap<String,Int64>`/`Option<Int64>` 转换成功、非法转换 `DataString('bad')` 返回 `isSome=false`；无需新增公开桥接函数。
- [x] 1.3 探针发现并实测：`std.reflect` 对继承成员严格校验运行时类型（`expect 'default.Base', got 'default.Sub'` → `IllegalTypeException`），`ClassTypeInfo.instanceVariables/instanceProperties` 不含继承成员；据此把继承成员降级为明确限制并同步 spec/design/README（不修改 DataObject/DataAssist）。
- [x] 1.4 确认 local-mode 模块 `cjpm test` mock 冲突范围：临时在 `f_base`、`f_data` 的 `compile-option` 追加 `--mock=off` 后可运行（验证后已还原、不提交）。

## 2. Red：先写失败测试

- [x] 2.1 新增 `f_data/src/test/ExternDataObject_test.cj`：夹具 `PlainBase`(open)、`PlainPerson <: PlainBase`（public var/let/只读 prop/mut prop/nested/Option/容器/`@StringSize`/private/static）、`AliasPlain`（`@FieldAlias`）、`NestedPlain`、`NoCtorPlain`、`PlainOther`、`@DataAssist[props fields] ModernData`。
- [x] 2.2 运行时用例：`Extern<ExternDataRuntime>` 的 `toExtern`/`fromExtern`、`e.f`/`e["f"]` 读写、嵌套链、只读/缺失/非类/非 String 索引错误、`functionCall` 抛 `ExternFunctionAccessException`。
- [x] 2.3 `ExternDataObject` 用例：字段枚举（本类 12 个 public 成员，排除继承/private/static）、类型断言、`get`/`get<V>`/`set`/`[]`、`@FieldAlias`、`@StringSize` 校验 flags、只读/缺失/转换失败 flag 语义。
- [x] 2.4 复制用例：plain→plain、plain→`DataFields`（`DataObject<ModernData>`）、`DataFields`→plain（新建/已有 target/经 `DataObject`）、`DataAny` 来源、`DEEP`、`NoCtor`、嵌套 plain；JSON 往返；`dataCreator`。
- [x] 2.5 观察 RED：初版缺类型编译失败（12 个核心用例）；加入抛 `UnsupportedException` 的声明骨架后 12 个用例运行期全部失败（`ExternDataRuntime.* not implemented` / `ExternDataObject.* not implemented`），确认失败源于功能缺失而非测试错误。

## 3. Green：`ExternDataRuntime` 与字段元数据

- [x] 3.1 新增 `f_data/src/base/ExternDataRuntime.cj`：`ExternDataRuntime <: ForeignRuntime<ExternDataRuntime>` 的 7 个静态函数；`memberAccess`/`indexedAccess`（String 字段名）/`memberUpdate`/`indexedUpdate` 基于 `std.reflect` public 成员元数据；错误映射 `ExternMemberAccessException`/`ExternIndexedAccessException`/`ExternConversionException`/`ExternFunctionAccessException`。
- [x] 3.2 实现内部 `ExternFields`（`ConcurrentHashMap<TypeInfo, ExternFields>` 缓存；构建完成后只读、`orderedInfos()` 返回 `Array` 快照）；只扫描本类 `instanceVariables`/`instanceProperties`，构造 `MutableField`/`ReadonlyField`（getter/setter 经 Extern 句柄 `e[name]` / `e[name] = v`，读取走 `readViaExtern`，写入走 `writeViaExtern`）；`@FieldAlias` 别名；重复字段报错。
- [x] 3.3 实现 `ExternDataSupport` 转换：`valueToData`（`ToData` 运行时转换 + 嵌套普通类递归 `DataDict`）；`convertDataFields`（反射调用 `convert<T>` + `Option<T>` 解包）；`setFieldValue`（`DataNone`/`IGNORE_NONE`、`IllegalTypeException` 回退嵌套普通类、`DataAny` 解包）；`setPlainFieldValue`（现有实例原地填充 / public 无参构造创建 / 失败按 `IGNORE_FIELD_NOT_CONVERTABLE`）；`populatePlain`/`setPlainField`。
- [x] 3.4 运行时与元数据相关用例（`ExternDataRuntimeTest` 3 个、字段枚举/别名/flag/校验等）通过。

## 4. Green：`ExternDataObject<T>`

- [x] 4.1 新增 `f_data/src/base/ExternDataObject.cj`：`ExternDataObject<T> <: SimpleDataObject & Collection<(String, Data)> & NamedData`，构造校验类实例；`getData`/`typeInfo`（运行时 `ClassTypeInfo`）/`size`/`isEmpty`/`iterator`/`fields`/`mutableFields`/`get`/`set`/`get<V>`/`annotations`/`annotation`/`[]`/`toString`。
- [x] 4.2 实现 `dataCreator()` 与 `createInstance`/`createTyped`（public 无参构造；缺失抛 `DataException`）；`populate` 四个重载（`Data` / `ObjectData` × 带/不带 `target`）与 `DEEP` 复用捷径、`DataAny` 解包。
- [x] 4.3 目标用例全部通过：`ExternDataObjectTest` 10 个（含并发元数据缓存 8 线程 × 200 轮）+ `ExternDataRuntimeTest` 3 个 = 13/13。

## 5. Green：互操作与 JSON

- [x] 5.1 plain→`DataFields`：`DataObject<ModernData>.populate(ExternDataObject<PlainPerson>(p))`（`Data` 来源分支）通过，字段值断言一致。
- [x] 5.2 `DataFields`→plain：`ExternDataObject<PlainPerson>.populate(modern)`、`.populate(DataObject<ModernData>(modern))`、带 target 均通过。
- [x] 5.3 JSON 往返：`toJson(ExternDataObject<PlainPerson>(p))`、`JsonValue.from(eo.toData())`、`ExternDataObject<PlainPerson>.populate(JsonValue.fromStr(json).toData())` 通过（含容器/Option/嵌套 plain），无需补 `ToJsonString` 扩展。
- [x] 5.4 边界补充：空/缺失/多余字段、非类实例、`NoCtor` 自动创建失败、`DEEP` 复用与深拷贝、只读字段、别名、校验 flags；测试全绿。

## 6. 文档与回归

- [x] 6.1 更新 `f_data/README.md` 与 `f_data/README_en.md`（成对）：基本特性、新增 `ExternDataObject` 章节（用法、Extern 直接访问、双向复制示例、字段规则与限制/继承限制/不支持项、源码测试路径）、扩展点说明。
- [x] 6.2 `f_data` `cjpm build` 成功（仅 `functionCall` 未使用形参警告）；全量 `cjpm test`：`TOTAL 200 / PASSED 197 / SKIPPED 2 / FAILED 1`，唯一失败为基线既有 `testUncomparableFieldIsNotSilentlyEqual`，新增 13 个用例全部通过；测试临时 `--mock=off` 已还原，`git diff` 无残留。
- [x] 6.3 回归构建依赖模块：`f_codec`、`f_orm`、`f_rpc` 的 `cjpm build` 全部 `cjpm build success`（日志见 `.autocode/tmp/dep_*.log`）。
- [x] 6.4 复核 design/proposal/spec 与实现一致（含继承限制与实测结果），确认未修改 `DataObject`/`DataAssist`/`DataFields`/`ObjectFields`；四件套同步到 `f_data/doc/spec/add-extern-data-object/`。

## 7. 归档（按流程门禁）

- [x] 7.1 `openspec validate add-extern-data-object` 通过；人工按 `opsx-verify` 口径核对 spec 场景与 13 个用例/实现一一对应（无 CRITICAL）。
- [x] 7.2 已提交到 worktree 分支 `feature/f_data-extern`（`e3f070a65`）并执行 `openspec archive add-extern-data-object --yes`（归档为 `2026-12-27-add-extern-data-object`，同步主 spec）；本文件为最终版覆盖更新 `f_data/doc/spec/add-extern-data-object/` 四件套（含继承限制与 `toData()` 语义）；未清理其他会话的 worktree/分支。
