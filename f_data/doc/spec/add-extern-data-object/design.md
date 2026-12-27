# Design

## 1. 背景与技术依据

`f_data` 的 `DataObject<T>` 依赖 `T <: ObjectData<T> & DataFields<T>`：字段读写由 `@DataAssist[fields]` 生成的 `ObjectFields` / `ReadableField` / `MutableField` 与直接字段访问闭包完成。未实现 `DataFields<T>` 的类没有这套静态元数据，但 SDK 1.3.0 的 `std.core.Extern<T>` 提供了另一条动态通道：

```cangjie
public struct Extern<T> where T <: ForeignRuntime<T>
public interface ForeignRuntime<T> where T <: ForeignRuntime<T> {
    static func memberAccess(e: Extern<T>, field: String): Extern<T>
    static func indexedAccess(e: Extern<T>, index: Any): Extern<T>
    static func memberUpdate(e: Extern<T>, field: String, value: Any): Unit
    static func indexedUpdate(e: Extern<T>, index: Any, value: Any): Unit
    static func functionCall(e: Extern<T>, args: Array<Any>): Extern<T>
    static func fromExtern<R>(h: Extern<T>): R
    static func toExtern<R>(v: R): Extern<T>
}
```

（源码：`cangjie_runtime/stdlib/libs/std/core/extern_runtime.cj`；编译器消糖：`cangjie_compiler/src/Sema/Desugar/AfterTypeCheck/ExternDesugaring.cpp`）

### 探针实测（WSL，`Cangjie Compiler: 1.3.0-alpha.20261226001009`，cjc 单文件探针）

| 探针 | 结论 |
| --- | --- |
| `class RT <: ForeignRuntime<RT>` + `let e: Extern<RT> = obj` | 编译通过；隐式转换调用 `RT.toExtern<Plain>(obj)` |
| `e.a` / `e.b` / `e.a = 42` / `e["hello"]` / `e["k"] = 1` | 分别消糖为 `memberAccess` / `memberUpdate` / `indexedAccess` / `indexedUpdate` |
| `RT.fromExtern<R>(e)` | 可按 `R` 取回 payload；不匹配抛 `ExternConversionException` |
| `TypeInfo.of(obj)` / `ClassTypeInfo.instanceVariables` / `instanceProperties` | 只暴露 public 实例成员；`getValue`/`setValue` 可读写；`getInstanceVariable("a")` 返回非 Option（缺失抛异常）；`getInstanceProperty("b")` 同理 |
| `ClassTypeInfo.constructors` | 可枚举 public 构造；`ctor.apply([])` 可创建无参构造实例 |
| 自定义跨类型泛型扩展接口：`extend<T> ArrayList<T> <: CF` | `Any` 值可在运行时转换为该接口（`if (let c: CF <- anyVal)` 成功）；`ToData` 同理，`Any → Data` 的运行时判定可行 |
| 反射静态函数：`TypeInfo.of<Cls>().getStaticFunctions("x")` | 可找到类自身声明（含实现接口要求）的 `public static func` 并 `apply` 调用 |
| 反射调用全局泛型函数：`PackageInfo.get("default").getFunction("bridge", [TypeInfo.of<Int64>()]).apply([TypeInfo.of<Int64>()], [10])` | 成功；泛型约束（`where T <: Foo`）按 `genericTypeArgs` 做运行时检查；对由 `extend` 实现的接口（`Int64 <: Foo`）也成立 |
| 同上但函数为非 public（`internal`/默认） | `PackageInfo.functions` 只列出 public 函数，找不到隐藏函数 |
| 反射调用返回 `?T` 的泛型函数后动态解包 | `TypeInfo.of(result)` 给出 `Option<Int64>`；`getInstanceFunction("getOrThrow", [])` / `"isSome"` 可用（一参 enum 方法 `Some` / `None` 在 `EnumTypeInfo.constructors` 可见） |
| 继承成员反射访问（probe7）：`open class Base { public var x }`，`class Sub <: Base`，用 `Base` 的 `InstanceVariableInfo.getValue(sub)` | **失败**：`IllegalTypeException: Invalid instance type: expected 'default.Base', got 'default.Sub'`；且 `ClassTypeInfo.instanceVariables` 不包含继承成员（只含本类声明） |
| 实包探针（f_data 已编译）：`PackageInfo.get('fountain::f_data.base').getFunction('convert', [TypeInfo.of<Data>(), TypeInfo.of<UInt64>()])` | 定位成功；以 `genericTypeArgs=[Int64/String/Array<Int64>/ArrayList<Int64>/HashMap<String,Int64>/Option<Int64>]` 反射调用返回 `Option<T>`，`isSome` / `getOrThrow` 动态解包成功（含失败时 `isSome=false`） |
| `ClassTypeInfo` 作为 `ConcurrentHashMap` 键 | 编译失败：`ClassTypeInfo` 不满足 `Equatable<ClassTypeInfo>`；改用 `ConcurrentHashMap<TypeInfo, ExternFields>`（同 `ObjectFields.allFields`） |

结论：

1. `ExternDataRuntime` 的 `memberAccess` 等操作是**真实的数据读写入口**，配 `std.reflect` 的 public 成员元数据即可动态读写任意类实例的**自身声明成员**。
2. `Data → 字段类型` 的动态转换不能只靠反射枚举类型表（`std.reflect` 看不到 `extend` 上的静态 `tryFromData`；已实测 `Int64` 的扩展静态函数 `getStaticFunctions` 数量为 0）。已验证可行方案是**反射调用 `f_data` 里的公共泛型函数**：`convert<T>(data: Data, flag: DataConversionFlag) -> ?T` 已存在且是 public，反射 `getFunction("convert", [TypeInfo.of<Data>(), TypeInfo.of<UInt64>()])` 后以字段声明类型 `TypeInfo` 作为 `genericTypeArgs`、`[data, flag]` 作为实参调用，再通过 `Option<T>` 的 `isSome` / `getOrThrow` 反射方法解包；**无需新增公开桥接函数**。字段类型未实现 `DataFields` 时反射 `apply` 抛 `IllegalTypeException`，据此回退到「未实现 `DataFields` 的普通类」递归处理。
3. **继承成员不可支持**（probe7）：`std.reflect` 的 `getValue/setValue`（变量与属性）都用 `checkDeclaringClassType` 做严格类型相等比较，基类成员信息无法作用于子类实例；`instanceVariables` / `instanceProperties` 也只列本类声明成员。故 `ExternDataObject` / `ExternDataRuntime` 的范围是**实例运行时类型自身声明的 public 实例成员**，继承成员不暴露（文档明示；这是与 `@DataAssist[fields]` 的主要差异）。
3. mock/local-mode 测试环境问题：`cjpm test` 在 `1.3.0-alpha.15` 下对 local-mode 模块（`f_base` / `f_data` 的 `compile-option` 含 `--experimental --enable-local-mode`）编译测试支持产物时，`cjc` 认为 `--export-for-test` 隐含 `mock=DEFAULT` 与 `--enable-local-mode` 冲突。基线 `cjpm build` 成功（118s）；`cjpm test` 需临时在相关模块 `compile-option` 追加 `--mock=off`（或等价的 cjpm profile 修复）后运行，验证完立即还原，**不提交该临时改动**。此环境约束写入交付说明。

## 2. 公开 API 草案

新增文件（均在 `fountain::f_data.base`，`fountain::f_data` 已 `public import`）：

### 2.1 `ExternDataRuntime`

```cj
// f_data/src/base/ExternDataRuntime.cj
public class ExternDataRuntime <: ForeignRuntime<ExternDataRuntime> {
    public static func memberAccess(e: Extern<ExternDataRuntime>, field: String): Extern<ExternDataRuntime>
    public static func indexedAccess(e: Extern<ExternDataRuntime>, index: Any): Extern<ExternDataRuntime>
    public static func memberUpdate(e: Extern<ExternDataRuntime>, field: String, value: Any): Unit
    public static func indexedUpdate(e: Extern<ExternDataRuntime>, index: Any, value: Any): Unit
    public static func functionCall(e: Extern<ExternDataRuntime>, args: Array<Any>): Extern<ExternDataRuntime>
    public static func fromExtern<R>(h: Extern<ExternDataRuntime>): R
    public static func toExtern<R>(v: R): Extern<ExternDataRuntime>
}
```

语义：

- payload 直接是原始值 `Any`（`Extern<ExternDataRuntime>(v)`；`getPayload` 即原值），不引入额外包装层。
- `toExtern<R>(v)` 返回 `Extern<ExternDataRuntime>(v)`；`fromExtern<R>(h)` 对 `getPayload(h)` 做 `as R` 成功则返回，否则抛 `ExternConversionException`。
- `memberAccess(e, name)` / `indexedAccess(e, String)` 共用 `read(e, name)`：
  - payload 非类实例（不满足 `Object` 转换）→ `ExternMemberAccessException` / `ExternIndexedAccessException`；
  - 名字不存在或不是该类型的 public 实例成员 → 对应访问异常；
  - 用反射 `InstanceVariableInfo.getValue(obj)` / `InstancePropertyInfo.getValue(obj)` 读取；反射抛出的 `IllegalTypeException` 等统一转成对应 `Extern*AccessException`。
- `memberUpdate(e, name, value)` / `indexedUpdate(e, String, value)` 共用 `write(e, name, value)`：
  - 成员不存在 / 不可写（`let`、只读属性）→ 对应访问异常；
  - `setValue` 类型不匹配（`IllegalTypeException`）→ 对应访问异常；
  - 成员可写时用反射 `setValue` 或经 `Extern` 索引写入（两条路径等价，最终都调用反射写入）。
- `indexedAccess/indexedUpdate`：`index` 为 `String` 时按字段名转发；其他类型抛 `ExternIndexedAccessException`。
- `functionCall`：抛 `ExternFunctionAccessException("ExternDataRuntime value is not callable")`。
- 不在运行时做数据格式转换（`Data` 转换由 `ExternDataObject` 负责）；运行时只负责动态成员读写。

### 2.2 `ExternDataObject<T>`

```cj
// f_data/src/base/ExternDataObject.cj
public class ExternDataObject<T> <: SimpleDataObject & Collection<(String, Data)> & NamedData {
    public ExternDataObject(public let data: T)

    public func getData(): Any
    public prop typeInfo: TypeInfo
    public prop size: Int64
    public func isEmpty(): Bool
    public func iterator(): Iterator<(String, Data)>
    public func fields(): Iterator<ReadableField>
    public func mutableFields(): Iterator<MutableField>
    public func get(name: String): ?Data
    public func get<V>(name: String, flag: DataConversionFlag): ?V where V <: DataFields<V>
    public func set(name: String, value: Data): Unit
    public func set(name: String, value: Data, flag: DataConversionFlag): Unit
    public func annotations(name: String): Collection<Annotation>
    public func annotation<A>(name: String): ?A where A <: Annotation
    public operator func [](name: String): Data
    public operator func [](name: String, value!: Data): Unit
    public func toString(): String
    public func dataCreator(): () -> SimpleDataObject

    public static func populate(src: Data, target: T, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?T
    public static func populate(src: Data, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?T
    public static func populate<S>(src: S, target: T, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?T
        where S <: ObjectData<S>
    public static func populate<S>(src: S, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?T
        where S <: ObjectData<S>
}
```

- 构造：`T` 无 `DataFields`/`ObjectData` 约束；若 `data` 运行时不是类实例（`TypeInfo.of(data)` 不是 `ClassTypeInfo`）则构造抛 `DataException`。`typeInfo` 返回实例运行时类型的 `ClassTypeInfo`（支持 `T` 是基类/接口、实际对象为子类；与 `DataObject` 用 `TypeInfo.of<T>()` 的差异在文档说明）。
- `SimpleDataObject` 的默认方法（`set<V>(name, value[, flag])`）直接复用接口缺省实现（内部调用 `value.toData()` 后走 `set(name, Data[, flag])`）。
- `get` / `set` / `get<V>` / `annotations` / `annotation` / `[]` / `toString` 的实现逐条对照 `DataObject<T>`（见 `f_data/src/base/DataObject.cj`），保持同消息风格（`DataException` 文本可沿用；若原文有 "connot" 拼写，新类使用正确拼写 "cannot"，不视为破坏兼容）。
- `dataCreator` / `populate(src)` 使用反射查找 public 无参构造（`constructors` 中 `parameters.size == 0`）；找不到时抛 `DataException('cannot create instance of ${typeInfo}: no public zero-argument constructor')`。`populate(src, target)` 不要求无参构造。
- `populate` 重载对照 `DataObject<T>`；由于 `T` 不受 `ObjectData` 约束，`DEEP` 快捷路径改为 `if ((flag & DEEP) == 0 && let d: ExternDataObject<T> <- src) { return d.data }`；`populate(src, target)` 的主体与 `DataObject` 相同（`DataAny` 解包、`Iterable<(String, Data)>` 逐字段 `set`、否则按 `IGNORE_FIELD_NOT_CONVERTABLE` 抛错或返回 target）。

### 2.3 互操作矩阵（验收示例）

```cj
// 未实现 DataFields 的类
class Plain {
    public var name: String = ''
    public var age: Int64 = 0
    public let code: String = 'x'          // 只读字段
    private var secret: Int64 = 1          // 不暴露
    public prop label: String { get() { name } } // 只读属性
}

@DataAssist[props fields]
class Modern { private var name: String = ''; private var age: Int64 = 0 }

let p = Plain(); p.name = 'a'; p.age = 1
let m = Modern()
let eo = ExternDataObject<Plain>(p)
let one: Data = eo.toData()                                  // Data 形态
let js = toJson(eo)                                          // JSON 字符串
let p2 = ExternDataObject<Plain>.populate(one).getOrThrow()  // 新 Plain
let p3 = ExternDataObject<Plain>.populate(js |> JsonValue.fromStr |> _.toData()).getOrThrow()

// plain -> DataFields
let m2 = DataObject<Modern>.populate(eo).getOrThrow()
let m3 = DataObject<Modern>.populate(ExternDataObject<Plain>(p)).getOrThrow()

// DataFields -> plain
let p4 = ExternDataObject<Plain>.populate(DataObject<Modern>(m)).getOrThrow()
let p5 = ExternDataObject<Plain>.populate(m).getOrThrow()
let target = Plain()
ExternDataObject<Plain>.populate(m, target)
```

## 3. 内部实现

### 3.1 元数据缓存（`ExternFieldMeta` / `ExternFields`，internal）

按 `TypeInfo`（`ClassTypeInfo` 作为值传入/取出）缓存于 `ConcurrentHashMap<TypeInfo, ExternFields>`（`ClassTypeInfo` 不满足 `Equatable<ClassTypeInfo>`，不能直接作键）：

```
internal class ExternFieldInfo {           // 单个成员的动态访问描述
    name: String; classTypeInfo: ClassTypeInfo; typeInfo: TypeInfo; mutable: Bool
    getter: (Any) -> Any; setter: ?(Any, Any) -> Unit
}

internal class ExternFields {
    classTypeInfo: ClassTypeInfo
    readables: HashMap<String, ReadableField>   // 规范字段名 + @FieldAlias 别名
    mutables: HashMap<String, MutableField>
    infos: HashMap<String, ExternFieldInfo>     // 仅规范字段名
    ordered: ArrayList<ExternFieldInfo>         // 规范字段顺序；对外返回 Array 快照
}
```

构建流程（首次访问某 `ClassTypeInfo` 时，`computeIfAbsent`）：

1. 只扫描**实例运行时类型自身声明的** public 成员（不沿 `superClass` 上溯；原因见 §1 probe7）：
   - `cti.instanceVariables`（`isMutable()` 区分可写/只读）；
   - `cti.instanceProperties`（`isMutable()` 区分可写/只读）。
   同名报 `DataException('duplicate field ${name}')`（与 `ObjectFields` 一致）。
2. 每个字段取 `InstanceVariableInfo.typeInfo` / `InstancePropertyInfo.typeInfo`；可写字段构造 `MutableField(name, classTypeInfo, fieldTypeInfo, getter, setter)`，只读字段构造 `ReadonlyField(name, classTypeInfo, fieldTypeInfo, getter)`（两者均有 public 构造）。
   - `ExternFieldInfo.get/set` 闭包直接调用反射 `getValue/setValue`（构造时捕获 `InstanceVariableInfo` / `InstancePropertyInfo`，实例类型检查由反射保证）。
   - `ExternDataObject` 侧 `ReadableField` 的 `getter: (Any) -> Data`：经 `ExternDataSupport.readViaExtern(instance, name)`（隐式 `toExtern` → `e[name]` → `fromExtern<Any>`）取值，再 `valueToData` 转换。
   - `MutableField` 的 `setter: (Any, Data, UInt64) -> Bool`：`ExternDataSupport.setFieldValue(info, instance, data, flag)`（DataNone 判定 → 反射调用 `convert<T>` 或嵌套普通类处理 → `writeViaExtern(instance, name, v)`，即 `e[name] = v`）。
   - `MutableField.set` 自身负责 `@Validator` 校验与 `IGNORE_VALIDATION` / `IGNORE_NOT_MATCHED_VALIDATION` 语义（`tryGetAnnotation<Validator>(classTypeInfo, name)` 走 `TypeMemberInfos`）。
3. 处理 `@FieldAlias`：从构造成员的 `variable.annotations` / `property.annotations` 取注解，`if (let alias: FieldAlias <- annotation)` 拆 `alias.name.split(',')` 注册别名映射（与 `ObjectFields.populateFields` 一致；同名冲突抛 `DataException('duplicate field ...')`）。
4. 不改 `ObjectFields`：`ExternFields` 内保持与 `ObjectFields` 相同的 `HashMap`/重复检查语义；实际实现未改动 `ObjectFields.cj`。

线程安全：`ExternFields` 构建完成后只读（`orderedInfos()` 返回 `Array` 快照）；缓存用 `ConcurrentHashMap.computeIfAbsent`；`ExternDataObject` 本身除 `data` 引用外无可变状态。

### 3.2 值转换

**`externValueToData(value: Any): Data`（internal）**

1. 若 `let td: ToData <- value` → `td.toData()`。这覆盖：所有 `DataFields` 扩展类型（数值、`String`、`Bool`、`DateTime`、`Duration`、`Unit`、`Option<T>`、`Array<T>` / `ArrayList<T>` / `HashMap` / 并发 Map 等容器，已实测扩展接口运行时转换可用）、`@DataAssist` 类、`DataObject` / `ExternDataObject` / `DataAny` / `DataJson*` 等。
2. 否则若 `let obj: Object <- value`：未实现 `ToData` 的普通类实例 → 视为嵌套动态对象，递归构建 `DataDict`：遍历其动态字段，`dict.add(fieldName, externValueToData(fieldValue))`，返回 `DataDict`（`Data`，`Iterable<(String,Data)>`，JSON 输出自然为嵌套对象）。注意：`DataDict` 自身是 `Data` 且实现 `Collection<(String, Data)>`。
3. 否则抛 `DataException('value of type ${TypeInfo.of(value)} is not convertible to Data')`。

注意：`DataDict.add` 的形参是 `where V <: ToData`，`Data` 满足 ToData；`DataDict` 的 `toString` 为 `[...]` 形态，不用于顶层 `ExternDataObject.toString`（顶层 `toString` 对照 `DataObject` 在 `data is ToString` 时委托对象自身，否则按迭代器拼 `{...}`）。

**`convertDataToValue(fieldType: TypeInfo, data: Data, flag: DataConversionFlag): ?Any`（internal）**

经反射调用现有 public 泛型函数（已在 `f_data` 实包探针与新增用例中验证，**未新增公开桥接函数**）：

```
static let convertFunction = PackageInfo.get('fountain::f_data.base')
    .getFunction('convert', [TypeInfo.of<Data>(), TypeInfo.of<UInt64>()])
let raw: Any = convertFunction.apply([fieldType], [data, flag])   // raw 是 Option<FieldType>
let optionType = TypeInfo.of(raw)
let some = (optionType.getInstanceFunction('isSome', []).apply(raw, []) as Bool).getOrThrow()
if (some) {
    let value: Any = optionType.getInstanceFunction('getOrThrow', []).apply(raw, []) // 字段类型运行时值
    Some<Any>(value)
} else {
    None<Any>
}
```

- `convert<T>` 自身遵守 `flag`（`IGNORE_FIELD_NOT_CONVERTABLE` 等）并抛出 `DataException`，与 `DataObject` 字段转换一致；超过 `Option<Option<T>>` 嵌套时外层 `isSome` 表示转换成功、`getOrThrow()` 返回 `Option<T>` 字段值本身（`Some(x)` 或 `None<T>` 都可能作为合法字段值），`isSome=false` 才表示转换失败（`IGNORE_FIELD_NOT_CONVERTABLE` 已置位时的 `None`）；
- 验证覆盖：`Int64`、`String`、`Array<Int64>`、`ArrayList<String>`、`HashMap<String, Int64>`、`Option<Int64>`；`DataString('bad')` 转 `Int64` 在 `DEFAULT_DATA_FLAG` 下 `isSome=false`，flag=0 时抛出 `DataException`；
- 若 `fn.apply` 抛 `IllegalTypeException`（字段类型未实现 `DataFields<FieldType>`，即泛型约束不满足）：
  - 若 `fieldType` 是 `ClassTypeInfo` → 走**嵌套普通类**路径（见下）；
  - 否则视为不可转换：`IGNORE_FIELD_NOT_CONVERTABLE` 已置位时返回 `None`，否则抛 `DataException`；
- 转换成功且值为 `DataAny` 时先解包为 `DataAny.data` 再写入（`unwrapDataAnyValue`）。
- 实现在 `ExternDataSupport.convertDataFields` 中；`DataNone` 在 `setFieldValue` 入口按 `IGNORE_NONE` 前置处理（不满足则抛 `DataException('data none for field ...')`，满足则返回 false，与 `MutableField.new` 一致）。

**嵌套普通类（字段类型 `U` 未实现 `DataFields<U>`）**：

- 读：`externValueToData` 规则 2，得到 `DataDict`。
- 写：`data` 需为 `Iterable<(String, Data)>` 或 `DataAny`/`DataNone` 兼容形态（与顶层 `populate` 相同的 `src` 归一化）；目标实例获取顺序：
  1. 当前字段值已是 `U` 的类实例（非 None、非空）→ 原地用 `ExternDataObject` 递归填充；
  2. 否则用 `U` 的 `ClassTypeInfo` 反射 public 无参构造创建新实例并递归填充后写入字段；
  3. 都不可行：按转换失败处理（`IGNORE_FIELD_NOT_CONVERTABLE` 控制抛错/跳过）。
- 嵌套读写会复用同一 `ExternFields` 缓存与转换器；不做循环引用检测（与现有 `DataObject` 一致，文档注明）。

### 3.3 `ExternDataObject` 细节

- **字段取值**：`get(name)` 用 `ExternFields.readableField(name)?.get(data)`；`FieldIterator` 同 `DataObject`（`for (f in fields)` 迭代 `(f.name, f.get(data))`）。
- **`set(name, value, flag)`**：完全对照 `DataObject.set`：
  ```
  match (fields.mutableField(name)) {
      case Some(f) where f.set(data, value, flag: flag) => ()
      case Some(_) where (flag & IGNORE_FIELD_NOT_CONVERTABLE) == 0 => throw DataException(...)
      case Some(_) => ()
      case _ where (flag & IGNORE_FIELD_NOT_FOUND) == 0 => throw DataException(...)
      case _ => ()
  }
  ```
  注意：`DataObject` 的 `mutableField` 不含只读字段，因此只读字段写入走 `case _`（`IGNORE_FIELD_NOT_FOUND` 控制），本类保持一致。
- **`get<V>(name, flag)`**：对照 `DataObject.get<V>` 的 match 分支与 flag 判定。
- **`annotations(name)` / `annotation<A>(name)`**：对运行时 `ClassTypeInfo` 调 `TypeMemberInfos.instanceProperty(cti, name)` / `instanceVariable(cti, name)`，取 `.annotations` / `.findAnnotation<A>()`；与 `typeInfo` 一致只覆盖本类声明成员（不查询父类）。
- **`[](name: String)` / `[](name: String, value!: Data)`**：与 `DataObject` 一致（`get(name).getOrThrow { DataException('field ${name} is not found in ${typeInfo}') }`；`set(name, value)`）。
- **`toString()`**：与 `DataObject` 一致：`data` 实现 `ToString` 时返回 `data.toString()`，否则按迭代器拼 `{"k":v,...}`。
- **`getData()`**：返回 `data`（与 `DataObject` 一致，类型为 `Any`）。
- **`ExternDataObject` 实现 `Data`**：`SimpleDataObject <: Data`；`Data.toData()` 默认返回 `this`；`DataFields` 的 `toData` 不需要；`ExternDataObject` 作为 `ToData`，`toJson(ExternDataObject<T>(obj))` 经 `JsonValue.from(data: Data)` 的 `Iterable<(String, Data)>` 分支生成 JSON 对象。`JsonValue.fromStr(s).toData()` 得到 `DataJsonObject`（`Iterable<(String, Data)>`），可直接喂给 `ExternDataObject<T>.populate(data)`。
- **`typeInfo`**：返回 `data` 的运行时 `ClassTypeInfo`（以 `TypeInfo.of(data)` 取得的 `ClassTypeInfo`）；`populate` 的报错信息用该 typeInfo。
- **`dataCreator()`**：返回 `{ => ExternDataObject<T>(ExternDataSupport.createTyped<T>(cti)) }`；`createTyped<T>` 通过 `createInstance(cti)`（枚举 `constructors` 中 `parameters.size == 0` 的 public 构造并 `apply([])`）创建实例再 `as T` 校验，无无参构造抛 `DataException('cannot create instance of ${cti}: no public zero-argument constructor')`；`populate(src)` 的创建走同一逻辑，`populate(src)` 在 `DEEP` 未设置且 `src` 可转为同类型 `ExternDataObject<T>` 时直接返回 `d.data`（与 `DataObject.populate` 的快捷路径一致）。
- 构造校验：`ExternDataObject(data: T)` 构造体立即访问 `classInfo`，`data as Object` 失败则抛 `DataException('ExternDataObject requires a class instance, got ${TypeInfo.of<T>()}')`。

## 4. 文件与模块影响

- 新增：
  - `f_data/src/base/ExternDataRuntime.cj`：`ExternDataRuntime` + 内部字段元数据/反射工具（或拆 `ExternFields.cj`，以实际实现清晰为准；design 允许多一个 internal 文件，均 `package fountain::f_data.base`）。
  - `f_data/src/base/ExternDataObject.cj`：`ExternDataObject<T>`。
  - `f_data/src/test/ExternDataObject_test.cj`：行为测试。
  - `f_data/doc/spec/add-extern-data-object/`：本变更四件套副本。
- 修改：
  - 无（实际实现未改动 `DataObject.cj`、`DataFields.cj`、`ObjectFields.cj`、`DataExclude.cj`、`DataAssist.cj`、`DataJson.cj`；`toJson(eo)` 经 `JsonValue.from(data: Data)` 的 `Iterable<(String, Data)>` 分支自然成立，无需补 `ToJsonString` 扩展）。
  - `f_data/README.md`、`f_data/README_en.md`：新增 `ExternDataObject` / `ExternDataRuntime` 章节、限制与示例；同步 `README` 的「数据对象扩展点」与基本特性列表。
- 版本/发布登记：不新建模块、不改 `.modules`、不改根 `cjpm.toml`；四件套副本同步到 `f_data/doc/spec/add-extern-data-object/`。

## 5. 测试策略与结果（TDD）

按 `test-driven-development` 与仓库严格 RED 规则：

- 先写测试文件 `f_data/src/test/ExternDataObject_test.cj`（`package fountain::f_data.test`），运行 `cjpm test --filter '*ExternData*'` 得到 RED#1（缺少 `ExternDataRuntime` / `ExternDataObject` 类型，13 个用例编译失败）。
- 为观测行为级 RED，加入仅抛 `UnsupportedException` 的声明骨架后再跑：13 个用例全部运行失败（`ExternDataRuntime.toExtern not implemented`、`ExternDataObject.size/get/set/iterator/populate/dataCreator not implemented` 等），确认失败原因是功能缺失而非测试错误。
- 实现后目标用例 13/13 通过（`ExternDataRuntimeTest` 3 个 + `ExternDataObjectTest` 10 个；其中含并发元数据缓存用例 `testConcurrentMetadataCache`，8 线程 × 200 轮独立实例读写）。

实际夹具与覆盖：

- `PlainBase`（`open` 基类，用于验证继承成员被排除）、`PlainPerson <: PlainBase`（public `var`/`let`/只读 `prop`/`mut prop`、`private` 字段、`static` 字段、`@StringSize` 校验成员）、`AliasPlain`（`@FieldAlias['displayName']`）、`NestedPlain`/嵌套字段、`NoCtorPlain`（只有带参构造）、`PlainOther`、`@DataAssist[props fields] ModernData`。
- 覆盖：Extern 运行时往返/成员与索引读写/嵌套链/只读与缺失错误/非类 payload/`functionCall`；`ExternDataObject` 字段枚举（本类 12 个 public 成员，排除继承/private/static）、类型断言（`SimpleDataObject` / `Data` / `NamedData` / `Collection<(String,Data)>`）、`get`/`get<V>`/`set`/`[]`、注解与别名、只读与缺失/转换失败 flag、校验注解 flag（`IGNORE_VALIDATION` / `IGNORE_NOT_MATCHED_VALIDATION`）、嵌套普通类读写与 `DataDict` 呈现、plain→DataFields、DataFields→plain（新实例/已有 target/经 `DataObject`）、plain→plain、`DataAny` 来源、`DEEP` 复用与新实例、JSON 往返（`toJson(eo)` + `JsonValue.fromStr(...).toData()`，含容器/Option/嵌套）、`dataCreator` 与 `NoCtor`/非类实例报错、并发元数据缓存读写。

回归结果：

- `f_data` 全量 `cjpm test`：`TOTAL: 200`，`PASSED: 197`（含新增 13），`SKIPPED: 2`，`FAILED: 1` —— 失败项是基线已存在的 `DataUnitTest.testUncomparableFieldIsNotSilentlyEqual`（清理后基线 187 项中同样失败：184 passed / 2 skipped / 1 failed；本变更未修改 `@DataAssist` / `DataObject`，不属本次范围），其余 13 个新用例全部通过。
- `f_data` `cjpm build` 成功；`f_codec`、`f_rpc`、`f_orm` 至少 `cjpm build` 通过（纯新增公开名，无链接/名冲突）。
- 环境处理：测试时临时在 `f_base/cjpm.toml`、`f_data/cjpm.toml` 的 `compile-option` 追加 `--mock=off`（local-mode 与 `--export-for-test` 默认 mock 冲突），验证后还原，不提交。

## 6. 风险与结局

| 风险 | 影响 | 结论/应对 |
| --- | --- | --- |
| 反射定位 `fountain::f_data.base` 包或 `convert` 重载失败 | Data→字段类型转换不可用 | **已验证**：实包探针与用例通过，`PackageInfo.get('fountain::f_data.base').getFunction('convert', [TypeInfo.of<Data>(), TypeInfo.of<UInt64>()])` 可用；无需新增公开桥接函数 |
| `TypeInfo` 对 `extend` 实现的 `DataFields` 约束检查不通过 | 基础类型/容器字段无法用 `convert<T>` | **已验证**：`Int64`/`String`/`Array<Int64>`/`ArrayList<String>`/`HashMap<String,Int64>`/`Option<Int64>` 均可反射转换 |
| 继承成员无法通过 `std.reflect` 访问 | 子类不继承基类 public 成员 | **已实测并降级为明确限制**：`ExternDataObject` 仅支持本类声明成员，README / spec / 本设计明示；需要继承成员时使用 `@DataAssist[fields]` |
| 嵌套普通类无无参构造且字段为空 | 写方向无法创建 | 按转换失败处理（`IGNORE_FIELD_NOT_CONVERTABLE` 控制）；已有实例时原地填充（实现于 `setPlainFieldValue`） |
| 循环引用导致递归栈溢出 | 极端数据崩溃 | 与现有 `DataObject` 相同限制；文档注明不支持循环引用 |
| `cjpm test` local-mode/mock 冲突 | 无法跑测试 | 临时 `compile-option` 追加 `--mock=off` 运行，验证后还原；交付说明记录该环境问题 |
| 公开 `ExternDataRuntime` / `ExternDataObject` 与用户类型名冲突 | 编译冲突 | 命名由需求指定 `ExternDataObject`；`ExternDataRuntime` 仅在 `fountain::f_data.base`，wildcard import 场景风险低 |

## 7. 文档与归档

- `README.md` / `README_en.md` 成对新增章节：用途、限制（仅 public 实例成员、不含静态/私有、只读语义、无参构造创建、无循环引用支持）、最小示例（plain↔plain、plain↔DataFields、JSON）、与 `@DataAssist[fields]` 的对照表。
- `doc/spec/add-extern-data-object/`：proposal、spec、design、tasks 四件套（propose 后新建、archive 后覆盖为最终版）。
