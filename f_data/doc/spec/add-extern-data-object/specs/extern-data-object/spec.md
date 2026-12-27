# Spec Delta

## ADDED Requirements

### Requirement: `ExternDataRuntime` 提供 `Extern<T>` 动态成员访问

`fountain::f_data.base.ExternDataRuntime` MUST 实现 `std.core.ForeignRuntime<ExternDataRuntime>`，使任意 Cangjie 值可作为 `Extern<ExternDataRuntime>` 的 payload 被包装/还原，并按成员/索引进行动态读写。

#### Scenario: `toExtern` / `fromExtern` 往返

- **WHEN** 对任意值 `v` 执行 `toExtern<ExternDataRuntime>(v)`（或隐式转换 `let e: Extern<ExternDataRuntime> = v`），再调用 `fromExtern<T>(e)` 且 `v` 的运行时类型是 `T` 的子类型
- **THEN** 返回与 `v` 相等的值；类型不匹配时抛出 `ExternConversionException`

#### Scenario: 成员与索引读写

- **WHEN** `e` 包装一个类实例 `obj`，且 `field` 是 `obj` 运行时类型自身声明的 public 实例成员变量或 public 实例属性
- **THEN** `e.field` 与 `e["field"]` 都经 `memberAccess` / `indexedAccess` 返回该成员当前值（包装为 `Extern<ExternDataRuntime>`）
- **AND** `e.field = x` 与 `e["field"] = x` 都经 `memberUpdate` / `indexedUpdate` 写入该成员，之后读取可见新值
- **AND** 当成员值本身是类实例时，可继续链式访问其 public 成员（如 `e.nested.city`）

#### Scenario: 访问错误

- **WHEN** 访问不存在或不可读的成员、写入不存在/只读成员、或 `index` 不是 `String`
- **THEN** 抛出 `ExternMemberAccessException`（成员访问/写）或 `ExternIndexedAccessException`（索引访问/写）

#### Scenario: 调用不支持

- **WHEN** 对 `Extern<ExternDataRuntime>` 执行函数调用 `e(args)`
- **THEN** 抛出 `ExternFunctionAccessException`

#### Scenario: 非类对象成员访问

- **WHEN** 对包装非类实例（如 `Int64`、`String` 等）的 Extern 值访问成员
- **THEN** 抛出 `ExternMemberAccessException` / `ExternIndexedAccessException`（不崩溃、不返回垃圾值）

#### Scenario: 继承成员的限制

- **WHEN** 访问成员名属于基类声明、而非实例运行时类型自身声明的 public 成员
- **THEN** 视为成员不存在（抛出访问异常）；`ExternDataObject` 同样不暴露继承成员（`std.reflect` 要求实例运行时类型严格等于声明类型，已探针实测）

### Requirement: `ExternDataObject<T>` 提供与 `DataObject<T>` 等价的数据对象能力

`fountain::f_data.base.ExternDataObject<T>` MUST 实现 `SimpleDataObject & Collection<(String, Data)> & NamedData`（与 `DataObject<T>` 相同接口集合），对未实现 `DataFields<T>` 的类 `T` 提供与 `DataObject<T>` 等价的公共成员读写能力。`T` MUST NOT 被要求实现 `DataFields<T>` 或 `ObjectData<T>`。

#### Scenario: 字段枚举与访问

- **WHEN** `T` 的实例 `a` 有其运行时类型自身声明的 public 实例成员变量、public 实例属性（含 `public mut prop`）、只读成员（`let` 或只读属性），以及 private/internal/protected/静态成员和基类成员
- **THEN** `ExternDataObject<T>(a)` 的 `size`、`isEmpty()`、`iterator()`、`fields()`、`mutableFields()`、`get(name)`、`get<V>(name, flag)`、`annotations(name)`、`annotation<A>(name)`、`toString()` 与 `[]` 与 `DataObject<T>` 的对应语义一致
- **AND** private/internal/protected、静态成员与继承成员 MUST 不出现在字段枚举中，也不能通过 `get`/`set` 访问
- **AND** 只读字段 MUST 不出现在 `mutableFields()` 中

#### Scenario: 按名 set 与 flag 语义

- **WHEN** 调用 `set(name, value, flag)` 写入字段
- **THEN** 缺失字段按 `IGNORE_FIELD_NOT_FOUND` 决定抛 `DataException` 还是忽略；转换失败按 `IGNORE_FIELD_NOT_CONVERTABLE` 决定抛 `DataException` 还是忽略；`DataNone` 按 `IGNORE_NONE` 处理；数值溢出策略（`WRAPPING_ON_INT_OVERFLOW` / `THROWING_ON_INT_OVERFLOW` / `SATURATING_ON_INT_OVERFLOW`）与 `DataObject` 一致
- **AND** 写入只读字段时与 `DataObject` 对只读字段（不在 `mutableFields` 中）的处理一致：按 `IGNORE_FIELD_NOT_FOUND` 决定抛错或忽略，不写入
- **AND** 带 `@Validator` 的成员按 `MutableField.set` 相同的验证规则处理（`IGNORE_VALIDATION` / `IGNORE_NOT_MATCHED_VALIDATION` 生效）

#### Scenario: 注解与别名

- **WHEN** 成员带 `@FieldAlias` 注解
- **THEN** 字段可通过别名访问与写入，语义与 `ObjectFields` 对 `@FieldAlias` 的处理一致
- **WHEN** 调用 `annotations(name)` / `annotation<A>(name)`
- **THEN** 返回成员上的注解/指定类型注解，缺失时返回空集合/`None`

#### Scenario: 与 `Data` / JSON 互转

- **WHEN** 对 `ExternDataObject<T>(a)` 调用 `toData()`、`toJson(...)` 或 `JsonValue.from(eo.toData())`
- **THEN** `toData()` 返回 `ExternDataObject` 自身（与 `DataObject<T>` 相同，`ExternDataObject` 自身是 `Data` 且可迭代 `(String, Data)`），JSON 输出为字段名与字段值转换规则一致的对象
- **WHEN** `populate(src)` 的 `src` 是 JSON 解析得到的 `Data`（如 `DataJsonObject` / `DataDict` / `DataAny`）
- **THEN** 可还原为 `T` 实例；字段类型为 `Option<T>` / 容器 / `@DataAssist[fields]` 类等已实现 `DataFields` 的类型时，转换语义与 `DataObject<T>.populate` 一致

#### Scenario: 嵌套未实现 `DataFields` 的类

- **WHEN** 字段声明类型 `U` 未实现 `DataFields<U>`（普通类）
- **THEN** 读方向递归转换为 `Data`（`DataDict` 形态，JSON 输出为嵌套对象）；写方向递归填充字段目标：字段当前值为非空实例时原地填充，否则按 `U` 的 public 无参构造创建后写入；无无参构造且无现有实例时按转换失败处理（遵循 `IGNORE_FIELD_NOT_CONVERTABLE`）
- **AND** 不支持循环引用对象图（与现有 `DataObject` 一致）

### Requirement: `ExternDataObject<T>` 与实现 `DataFields<T>` 的类实例双向复制

`ExternDataObject<T>` MUST 支持在未实现 `DataFields<T>` 的类实例与实现了 `DataFields<T>` 的类实例之间双向复制公共字段，不修改 `DataObject` / `DataFields` 的既有声明与语义。

#### Scenario: 未实现 → 已实现

- **WHEN** `Modern` 实现了 `DataFields<Modern>`（如 `@DataAssist[props fields]`），`Plain` 未实现
- **THEN** `DataObject<Modern>.populate(ExternDataObject<Plain>(plain))` 与 `DataObject<Modern>.populate(ExternDataObject<Plain>(plain), target)` 可复制公共字段（含 `DEEP`、`IGNORE_*` 等 flag 语义）

#### Scenario: 已实现 → 未实现

- **WHEN** `modern` 是 `Modern` 实例（`Modern <: ObjectData<Modern>`）
- **THEN** `ExternDataObject<Plain>.populate(modern)` 创建新 `Plain` 并复制字段；`ExternDataObject<Plain>.populate(modern, plain)` 写入已有 `Plain`；`ExternDataObject<Plain>.populate(DataObject<Modern>(modern))` 同样可用

#### Scenario: 未实现 → 未实现

- **WHEN** `A`、`B` 均未实现 `DataFields`
- **THEN** `ExternDataObject<B>.populate(ExternDataObject<A>(a))` 与带 `target` 的重载可复制同名字段，行为与 `DataObject` 的 `populate` 一致（含 `DataAny` 解包与 `DEEP` 快捷路径）

### Requirement: 实例构造与创建

`ExternDataObject<T>` MUST 支持通过反射 public 无参构造函数自动创建新实例，并在无法创建或目标不是类实例时给出明确错误。

#### Scenario: 自动创建新实例

- **WHEN** 类型 `T` 存在 public 无参构造函数
- **THEN** `ExternDataObject<T>.populate(src)` 自动创建新 `T` 实例并填充（`DEEP` 未设置且来源为同类型 `ExternDataObject<T>` 时直接复用来源实例；来源为其他 `Data`/设置 `DEEP`/不同目标类型时创建）；`dataCreator()()` 返回包装新实例的 `SimpleDataObject`
- **WHEN** 类型 `T` 不存在 public 无参构造函数且未走复用捷径
- **THEN** `populate(src)` / `dataCreator()()` 抛出 `DataException` 并给出可读错误信息；`populate(src, target)` 仍可用于已有实例

#### Scenario: 非类实例被拒绝

- **WHEN** 把非类实例（基础类型、`struct`、函数值等）传给 `ExternDataObject<T>(data)` 或 `ExternDataObject<T>.populate(src)`
- **THEN** 抛出 `DataException` 说明只支持类实例

### Requirement: 元数据缓存与并发安全

`ExternDataObject<T>` 的字段元数据 MUST 按类类型线程安全缓存且不可变，读写操作不得引入数据竞争。

#### Scenario: 缓存与并发

- **WHEN** 多线程同时对同一类类型的实例调用 `ExternDataObject` 读写
- **THEN** 字段元数据按 `TypeInfo` 缓存于 `ConcurrentHashMap`（`ClassTypeInfo` 不满足 `Equatable<ClassTypeInfo>` 约束，使用 `TypeInfo` 作键），构建完成后只读；`ExternDataObject` 实例自身不持有可变的共享状态（除目标实例本身）
