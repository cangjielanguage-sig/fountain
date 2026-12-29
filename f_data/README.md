# f_data


## STDX依赖

配置环境变量：`export CANGJIE_STDX_DYNAMIC_PATH=/path/to/dynamic_stdx`


## 基本特性

- 数据对象的公共成员变量和公共成员属性的复制
- 可以随时获取指定名称的公共成员的值
- 可以随时为指定名称的公共成员赋值
- 可以在不同的类实例之间互相复制
- 可以为任意类的实例和JSON之间互相复制
- 未实现 `DataFields<T>` 的类可通过 `ExternDataObject<T>` 获得同样的按名读写、复制与 JSON 能力（通过 `@ExternDataFields` 注册访问器可覆盖继承成员）


## `@DataAssist` 属性

- equal 为被修饰的类实现Equatable接口
- hash 为被修饰的类实现Hashable接口
- tostring 为被修饰的类实现ToString接口
- compare 为被修饰的类实现Comparable接口（`@DataAssist[compare]`）
- props 把被修饰的类的非公共实例成员变量添加公共实例成员属性（**`var` 字段才有 setter，`let` 只生成不可变属性**）
- fields 生成 `DataFields<T>` 所需的字段描述，并自动向 `DataTypeRegistry` 登记该类型
  （跨模块解码未登记类型会失败；泛型类不登记）
- 字段**未写类型注解**时按初始值推断类型：整数字面量 → `Int64`，小数字面量 → `Float64`，字符串字面量 → `String`，
  `true` / `false` → `Bool`，符文 `r'x'` → `Rune`，带后缀的字面量按后缀取（`i8` / `u16` / `f32` 等）；
  其他表达式取首个 `(` 之前的标识符作为类型名（如 `ArrayList<String>(['a'])` → `ArrayList<String>`），
  但**只认首字母大写的标识符**：以 `{` 开头的表达式、或调用首字母非大写的标识符，宏直接报错
  `<字段名> must be with declType`，此时必须显式写出字段类型。
  推断结果供 `props` / `fields` / `equal` / `hash` / `compare` / `tostring` 的生成代码使用（2026-12-03 起）
- 属性名大小写不敏感、可混写；另有配套注解 `@DataExclude[prop|hash|equal|compare|tostring|field]`
  可把成员排除在对应能力之外
- 展开末尾会**归一化被修饰类的父接口列表**：完全重复的父接口只留一份；存在 `Comparable<T>` 时删掉冗余的
  `Equatable<T>`（`Comparable` 已隐含 `Equatable`）。因此 `class A <: Comparable<A> & Equatable<A>` 配
  `@DataAssist[equal compare]` 合法，类仍然同时实现这两个接口。原因：SDK 1.3.0 起 std 带入 local mode，
  两条到达 `Equatable<A>` 的路径会让编译器要求实现带 `@local!` 模态的 `!=`（普通模式写不出来），
  同一父接口列两遍则直接报 `duplicate interface`
- `compare` 按字段声明顺序逐个比较，第一个不等的字段决定返回的 `Ordering`（2026-11-20 之前的展开漏了给
  `result` 赋值，`compare` 恒返回 `EQ`）
  ```cj
  //假设存在类
  @DataAssist[props]
  public class A {
      private var a: String = ''
      private let b: Int64 = 0
  }
  //上面的宏展开结果为
  /*
  public class A {
      private var a_: String = ''
      private let b_: Int64 = 0
      public mut prop a: String {
          get {
              a_
          }
          value(value){
            a_ = value
          }
      }
      public prop b: Int64 {
          get {
              b_
          }
          value(value){
              b_ = value
          }
      }
  }
   */
  ```
- fields 为被修饰的类实现实例间和类实例与JSON之间的互相复制

```cj
import fountain::f_data.*
/**这一行往下单纯只是为了演示实例复制和类实例与json互相转换的功能*******************/
//@DataAssist[fields]宏修饰的类即可做到以上这些
@DataAssist[equal hash tostring props fields]
public open class TestData1 {
    private var a: Int64 = 1
    private var b: String = 'asfd'
    private var c: Bool = true
    private var d: Float64 = 3.1415926
}
@DataAssist[equal hash tostring props fields]
public class TestData2 <: TestData1 {
    private var e: DateTime = DateTime.now()
    private var f: Array<Int64> = [1, 2, 3, 4, 5]
    private var g: ArrayList<String> = ArrayList<String>(['a','b','c','d','e'])
    private var m1: HashMap<String, Int64> = HashMap<String, Int64>([('a', 1),('b',2),('c',3)])
    private var m2: HashMap<String, DataAny> = {=>
        let map = HashMap<String, DataAny>()
        map.addData('a', 1)
        map.addData('b', true)
        map.addData('c', 'asdf')
        map
    }()
}

@DataAssist[equal hash tostring props fields]
public class TestData3 {
    private var a: Int64 = 0
    private var b: ?String = ''
    private var c: Bool = false
    private var d: Float64 = 0.0
    private var e: ?DateTime = None<DateTime>
    private var f: Array<Int64> = []
    private var g: ArrayList<String> = ArrayList<String>()
    private var m1: HashMap<String, Int64> = HashMap<String, Int64>()
    private var m2: HashMap<String, DataAny> = HashMap<String, DataAny>()
}
//下面的populate、tryFromData、toJson fromJson等函数调用能够执行是因为它们都被@DataAssist[props fields] 修饰
private let _ = {=>
    try{
        var data2 = TestData2()
        var data3 = DataObject<TestData3>.populate(data2).getOrThrow()
        //忽略验证：
        // data3 = DataObject<TestData3>.populate(data2, flag: DEFAULT_DATA_FLAG | IGNORE_VALIDATION).getOrThrow()
        //忽略验证失败：
        // data3 = DataObject<TestData3>.populate(data2, flag: DEFAULT_DATA_FLAG | IGNORE_NOT_MATCHED_VALIDATION).getOrThrow()
        println('AAAAAAAAAAAAAAAAAAAAAAAAAAAAA ${data2}')
        println('BBBBBBBBBBBBBBBBBBBBBBBBBBBBB ${data3}')
        let dobj = DataObject<TestData2>(data2)
        let json = JsonValue.tryFromData(dobj)
        println('CCCCCCCCCCCCCCCCCCCCCCCCCCCCC ${json}')
        let data = json.toData()
        data3 = DataObject<TestData3>.populate(data2).getOrThrow()
        println('DDDDDDDDDDDDDDDDDDDDDDDDDDDDD ${data3}')
        data2.b=''
        data2 = DataObject<TestData2>.populate(data3).getOrThrow()
        println('EEEEEEEEEEEEEEEEEEEEEEEEEEEEE ${data2} ${data2.b}')
        let map = HashMap<String, Int64>()
        map['0'] = 0
        map['1'] = 1
        map['2'] = 2
        let data4 = map.toData()
        println('FFFFFFFFFFFFFFFFFFFFFFFFFFFFF ${JsonValue.tryFromData(data4)}')
        let s = toJson(data2)//把仓颉对象转成JSON串
        let d = fromJson<TestData2>(s)//把JSON串转成仓颉类对象
        println('GGGGGGGGGGGGGGGGGGGGGGGGGGGGG ${s}')
        println('HHHHHHHHHHHHHHHHHHHHHHHHHHHHH ${d.toData()}')
    }catch(e: Exception){
        e.printStackTrace()
        throw e
    }
}()
```


## `DataAny`：类型擦除的数据容器

`DataAny`（定义在 `fountain::f_data.base`，由 `fountain::f_data` 重导出，源文件 `src/base/DataAny.cj`）是一个 `struct`，同时实现 `Data` 与 `DataFields<DataAny>`：

```cj
// 主要成员（节选）
public struct DataAny <: DataFields<DataAny> & Data {
    public DataAny(public let data: Data)
    public static func new<T>(data: T): DataAny where T <: ToData
    public func to<T>(): ?T where T <: DataFields<T>
    public func toData(): Data
    public func toString(): String
    public static func tryFromData(data: Data): Any
}
```

裸 `Data` 只是接口，拿不到 `DataFields<...>` 的转换能力，也不能作为 `MapData` / `DataObject` 的泛型实参；`DataAny` 把「任意 `Data`」变成一个**具体类型**，于是它既能放进 `HashMap<String, DataAny>` / `ArrayList<DataAny>` 这类容器（满足 `V <: DataFields<V>` 约束），又能随时还原成具体类型。上文 `TestData2.m2` 就是这个用法。

### 构造与还原

| 成员 | 说明 |
| --- | --- |
| `DataAny(data)` | 直接包一个 `Data` |
| `DataAny.new(v)` | `v` 已是 `DataAny` 则原样返回，否则 `DataAny(v.toData())`；`v` 只要求 `ToData` |
| `.data` | 底层 `Data` |
| `.to<T>()` | 用 `T.tryFromData` 还原；`T` 要求 `DataFields<T>`（基础类型、`DateTime`、由 `@DataAssist[fields]` 修饰的类都满足） |
| `.toData()` | 返回底层 `Data`（`DataAny` 自身也是 `Data`） |
| `.toString()` | 委托底层 `Data.toString()`，所以 `${dataAny}` 打印的就是数据本身 |

```cj
let any = DataAny.new(1234)              // Int64 → DataReal
let n: ?Int64 = any.to<Int64>()           // Some(1234)
let s: ?String = any.to<String>()         // Some('1234')：非 DataNone 的值都能 toString
let empty = DataAny(DataNone.INSTANCE)
let x: ?String = empty.to<String>()       // None
```

`to<T>()` 走的是默认 `DEFAULT_DATA_FLAG`（即 `SILENCE`），因此**转换宽严由各类型自己的 `tryFromData` 决定**：数字与数字字符串互通、任何非 `DataNone` 的值都能 `to<String>()`、`DataNone` 一律给 `None`；越界或不可转换按 `SILENCE` 落 `None` 而不抛。需要严格语义（抛错、回绕、饱和）时直接调 `T.tryFromData(d, flag)` / `convert<T>(d, flag!)`，或走下面的 `DataConverter`。

### 解码路径会自动解包 `DataAny`

所有内置 `DataFields` 的 `tryFromData`（`NumberData` / `DataString` / `DataBool` / `DataDateTime` / `DataDuration` / `CollectionData` / `MapData` / `ConcurrentMapData` / `OptionData` / `DataUnit`）与 `DataObject.populate` 都有 `case x: DataAny => tryFromData(x.data, flag)` 这样的分支：

```cj
// src/base/DataObject.cj
public static func populate(src: Data, target: T, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?T {
    match (src) {
        case x: DataAny => populate(x.data, target, flag: flag)
        ...
```

因此 `DataAny` 可以透明地传给 `DataObject<T>.populate(...)`、`convert<T>(...)` 或任意 `T.tryFromData(...)`，不必先手动取 `.data`。

### 作为 `@DataAssist[fields]` 的字段类型

`HashMap<String, DataAny>` 满足 `MapData` 的 `V <: DataFields<V>` 约束，可以直接作为字段，参与实例复制与 JSON 往返：

```cj
@DataAssist[props fields]     // props 才会为私有字段生成公共读写属性
public class Loose {
    private var attributes: HashMap<String, DataAny> = HashMap<String, DataAny>()
}

let loose = Loose()
loose.attributes['page'] = DataAny.new(2)
loose.attributes['keyword'] = DataAny.new('cache')
let back = fromJson<Loose>(toJson(loose)).getOrThrow()
```

### 容器便捷读写：`DataAnyMap` / `DataAnyList`

```cj
public interface DataAnyMap<K> where K <: DataFields<K> {
    func add(key: K, value: DataAny): ?DataAny
    func get(key: K): ?DataAny
    public func addData<V>(key: K, value: V): ?V where V <: DataFields<V>
    func getData<V>(key: K): ?V where V <: DataFields<V>
}
public interface DataAnyList {
    func getData<T>(index: Int64): T where T <: DataFields<T>
    func addData<T>(value: T): Unit where T <: DataFields<T>
}
```

已内置实现：`HashMap` / `LinkedHashMap` / `TreeMap` / `ConcurrentHashMap` → `DataAnyMap`；`ArrayList<DataAny>` → `DataAnyList`。

```cj
let map = HashMap<String, DataAny>()
map.addData('count', 3)                  // Int64
map.addData('name', 'alice')             // String
let count: ?Int64 = map.getData<Int64>('count')
let name: ?String = map.getData<String>('name')
let missing: ?String = map.getData<String>('nope')   // None

let list = ArrayList<DataAny>()
list.addData(1)
list.addData('x')
let first: Int64 = list.getData<Int64>(0)
```

语义要点：

- `addData` 返回**被覆盖的旧值**（转成 `?V`），首次写入返回 `None`；`getData` 在键不存在或还原失败时都返回 `None`（内部 `convertForMap` 吞掉失败，不抛异常）。
- `ArrayList<DataAny>.getData<T>(index)` 是唯一**非可选**返回的入口：还原失败抛 `DataException`（`T.fromData` 给出 `None<T>` 时是 `NoneValueException`）。
- `K <: DataFields<K>` 意味着键类型本身也要能转 `Data`（`String`、各整数类型等都满足）。
- 这两个接口只扩展在具体容器类型上，**不是** `Map` / `List` 接口的方法：静态类型写成 `Map<String, DataAny>` 时用不了 `getData`（`f_orm` 的 `firstToDataMap` 即如此，见该模块 README）。

### 注意

- `DataAny` 没有实现 `Equatable` / `Comparable` / `Hashable`：`@DataAssist[equal]` 对它走「不可比较」兜底（按引用相等），`hashCode` 的哈希快筛在算不出哈希时也只会给出「不构成否证」的结果。需要按内容比较时先 `to<T>()` 还原成具体类型再比（见上文「判等语义（2026-10-15 起）」）。
- 源码现状：`DataAny.fromData(data)` 与 `DataAny.fromData(data, flag)` 实际返回的都是 `Unit`（包一层就丢弃），要拿 `DataAny` 请用构造器或 `tryFromData`。
- `parse` / `tryParse` 名字叫 parse，但**不做任何解析**：直接把入参字符串当数据（`s.toData()`），等价于 `DataString(s)`。
- `tryFromData(data, flag)` 对**任何** `Data` 都成功（不是 `DataAny` 就包一层），因此 `DataAny` 作为 `V` 参与 Map 解码时永不返回 `None`。
- `DataAny` 在 JSON 输出里就是它包着的那个值：`JsonValue` 家族中凡收 `data: Data` 的入口（如 `JsonValue.from`）都可以直接收 `DataAny`，结果与传内层 `Data` 相同。


## `ExternDataObject`：未实现 `DataFields<T>` 的类的数据对象

`ExternDataObject<T>`（定义在 `fountain::f_data.base`，由 `fountain::f_data` 重导出）为**没有实现 `DataFields<T>` 的类**提供与 `DataObject<T>` 等价的数据能力：按名读写公共实例成员、字段枚举、注解、复制与 JSON 互转；同时能与实现了 `DataFields<T>` 的类双向复制。它不要求 `T` 实现 `DataFields<T>` / `ObjectData<T>`，也不修改 `DataObject`、`DataFields` 或 `@DataAssist`。

底层通过 SDK 1.3.0 的 `std.core.Extern<T>` 机制实现动态成员访问：

- `ExternDataRuntime <: ForeignRuntime<ExternDataRuntime>` 是配套运行时类型；`Extern<ExternDataRuntime>` 以任意值为 payload；
- 成员读写由 `@ExternDataFields` 展开时注册到 `ExternDataRegistry` 的 `ExternFieldAccessor` 闭包直接访问实例成员，**不再调用 `std.reflect` 的 `getValue` / `setValue` 兜底**；未注册的类型没有可访问字段（`size == 0`，`get` 返回 `None`，直接 `Extern` 成员访问报成员不存在）；
- `memberAccess` / `indexedAccess`（`index` 为 `String` 字段名）/ `memberUpdate` / `indexedUpdate` 查询已注册访问器，`fromExtern` / `toExtern` 负责包装与还原，`functionCall` 不支持（抛 `ExternFunctionAccessException`）；
- `ExternDataObject<T>` 的字段读写、转换均走这条通道；`Data` ↔ 字段类型转换使用 `DataFields<T>` 的转换语义，并在普通类 / `Option` / 集合字段上递归转换（`src/base/ExternDataContainer.cj`）。

### 基本用法

```cj
import fountain::f_data.*
import fountain::f_data.macros.ExternDataFields

class Plain {
    public var name: String = 'alice'
    public var age: Int64 = 30
    public let id: String = 'fixed'          // 只读字段：可读不可写
    private var secret: Int64 = 1            // 不暴露
    public static var counter: Int64 = 0     // 不暴露
}

// 假设当前模块为 org::mod（模式也可写为无组织模块 pkg.Class 或带完整包路径 org::mod.pkg.Class）
@ExternDataFields(org::mod.Plain)

let p = Plain()
let eo = ExternDataObject<Plain>(p)
let name: ?String = eo.get<String>('name', DEFAULT_DATA_FLAG)
eo.set('age', 31.toData())                    // DataString('31') 也可按数值规则转换
let json = toJson(eo)                         // {"name":"alice","age":31,"id":"fixed"}
let p2 = ExternDataObject<Plain>.populate(JsonValue.fromStr(json).toData()).getOrThrow()
```

直接使用 Extern 动态访问（字段名以字面量出现时可用成员访问语法）：

```cj
let e: Extern<ExternDataRuntime> = Plain()
let current = ExternDataRuntime.fromExtern<String>(e.name)
e.name = 'bob'
let age = ExternDataRuntime.fromExtern<Int64>(e['age'])
e['age'] = 31
```

### 与 `DataObject<T>` 双向复制

```cj
import fountain::f_data.*
import fountain::f_data.macros.ExternDataFields

@DataAssist[props fields]
public class Modern {
    private var name: String = ''
    private var age: Int64 = 0
}

@ExternDataFields(org::mod.Plain org::mod.PlainOther)

let plain = Plain()
let outer = ExternDataObject<Plain>(plain)
// 未实现 DataFields -> 已实现
let modern = DataObject<Modern>.populate(outer).getOrThrow()
let targetModern = Modern()
DataObject<Modern>.populate(outer, targetModern)
// 已实现 DataFields -> 未实现（新实例 / 已有实例 / 经 DataObject 数据）
let p3 = ExternDataObject<Plain>.populate(modern).getOrThrow()
let p4 = ExternDataObject<Plain>.populate(DataObject<Modern>(modern)).getOrThrow()
let targetPlain = Plain()
ExternDataObject<Plain>.populate(modern, targetPlain)
// 未实现 -> 未实现
let p5 = ExternDataObject<PlainOther>.populate(outer).getOrThrow()
```

`populate` 与 `DataObject<T>` 保持同一套 flag 语义：`DEFAULT_DATA_FLAG`（`SILENCE`）、`IGNORE_FIELD_NOT_FOUND`、
`IGNORE_FIELD_NOT_CONVERTABLE`、`IGNORE_NONE`、`DEEP`、数值溢出策略（`WRAPPING` / `THROWING` / `SATURATING_ON_INT_OVERFLOW`）、
`IGNORE_VALIDATION` / `IGNORE_NOT_MATCHED_VALIDATION`；缺失字段、只读字段、转换失败与 `DataObject` 走相同的 `DataException` / 忽略规则。
`DEEP` 未设置且来源是同类型 `ExternDataObject<T>` 时 `populate(src)` 直接复用来源实例；设置 `DEEP` 或缺省无参构造时创建新实例。

### 字段规则与限制

- **可访问成员范围由 `@ExternDataFields` 注册的访问器决定**：注册 `Class` 后，其 public 实例成员变量 / 成员属性（含 `public mut prop`）以及从父类继承的 public 成员都可读写；私有、`internal`、受保护与静态成员不可见；`let` 与只读属性可读不可写（写入按「缺失字段」规则处理：`IGNORE_FIELD_NOT_FOUND`）。
  - `ExternDataObject` / `ExternDataRuntime` 不再使用 `std.reflect` 的 `getValue` / `setValue` 兜底：未注册的类型没有可访问字段；字段类型中的普通类会由 `@ExternDataFields` 自动入队注册，也可显式列出。
- 支持 `@FieldAlias` 别名读写；`@Validator` 注解与 `IGNORE_VALIDATION` / `IGNORE_NOT_MATCHED_VALIDATION` 生效（与 `MutableField.set` 相同）。
- 字段类型需满足其一：实现 `DataFields<字段类型>`（数值、`String`、`Bool`、`DateTime`、`Duration`、`Unit`、`Option<T>`、`Array<T>` / `ArrayList<T>` / `HashMap` 等容器、`@DataAssist[fields]` 类等）；或是未实现 `DataFields` 但已由 `@ExternDataFields` 注册（或作为字段类型被自动入队注册）的普通类（递归处理：读方向转 `DataDict`，写方向优先原地填充现有字段实例，否则用 public 无参构造创建后写入）；或上述普通类出现在 `Option` / `Array` / `ArrayList` / `LinkedList` / `HashSet` / `TreeSet` / `LinkedHashSet` / `HashMap` / `LinkedHashMap` / `TreeMap` / `ConcurrentHashMap` 及其任意嵌套组合中（`ExternDataObject` 动态递归转换，不要求元素实现 `DataFields`）。
- `ExternDataObject<T>` 提供 `Option` 重载：`optionToData(Option<T>)`、`populateOption(Data, flag)`、`populate(Data, Option<T>, flag)`；`DataNone` 在未设置 `IGNORE_NONE` 时写回 `None`，设置时按既有语义忽略。
- 自动创建新实例（`populate(src)` / `dataCreator()`）要求目标类有 **public 无参构造函数**，否则抛 `DataException`；`populate(src, target)` 可作用于已有实例。目标不是类实例时构造/`populate` 抛 `DataException`。
- `ExternDataObject<T>` 自身实现 `SimpleDataObject & Collection<(String, Data)> & NamedData`（含 `Data` / `ToData`）：`toData()` 返回自身（与 `DataObject<T>` 相同），`toJson(eo)` / `JsonValue.from(eo.toData())` 均可直接生成 JSON 对象；`populate` 的 `src` 支持 `Data`（`DataObject` / `ExternDataObject` / `DataDict` / `DataJsonObject` / `DataAny` 等）与 `S <: ObjectData<S>`（`@DataAssist[fields]` 类实例）。
- 不支持：未注册类型（无访问器时没有可访问字段）、循环引用对象图、`tryParse` / `parse`（依赖 `Parsable<T>`）、`populate(src, map)` 的 Map 导出重载；`@DataAssist` 的 `DataTypeRegistry` 自动登记同样不覆盖 `ExternDataObject`（跨模块解码请转换为 `DataFields` 类型或自行处理）。
- 源码：`src/base/ExternDataRuntime.cj`、`src/base/ExternDataObject.cj`、`src/base/ExternDataContainer.cj`；测试：`src/test/ExternDataObject_test.cj`、`src/test/ExternDataFields_test.cj`。


## `@ExternDataFields`：为依赖类生成 Extern 字段访问器

用于**在项目里为依赖包中的类**（含没有使用 f_data 的第三方/中心仓/git/路径依赖）生成 Extern 数据访问能力；不修改依赖源码，也不对依赖类做接口 `extend`（Cangjie 禁止孤儿接口扩展）。`@ExternDataFields` 是**非属性宏**，不修饰任何声明，在文件顶层展开为 `ExternDataRegistry.register(...)` 注册语句。

### 调用方式与模式语法

在被 `f_data` 使用的项目源码中先 `import` 目标类型及字段涉及的嵌套类型/泛型实参，再在文件顶层调用：

```cj
import fountain::f_data.*
import fountain::f_data.macros.ExternDataFields
import org::mod.pkg.ClassName
import org::mod.pkg.PlainLeaf
import org::mod.pkg.PlainGeneric

@ExternDataFields(
    org::mod.pkg.ClassName                         // 单个类
    org::mod.pkg.*                                 // 通配：只匹配非泛型类（泛型类被跳过）
    org::mod.pkg.{ClassName1, Class2}              // 同包多个类
    org::mod.pkg.Box<Int64>                        // 泛型具体实例
    org::mod.pkg.Pair<String, PlainLeaf>           // 多类型实参，实参可引用普通类/其它泛型
    org::mod.pkg.Outer<org::mod.pkg.Inner<Int64>>  // 任意层嵌套泛型
    mod.pkg.ClassName                              // 无组织模块（cjpm.toml 依赖键无 `::`）
    mod.pkg.KeyPool<String, PlainLeaf>             // 无组织泛型模块
)
```

- 模式之间用换行或顶层逗号分隔；`{a, b}` 内层用逗号分隔；`<...>` 按尖括号深度解析，类型实参中的逗号/包限定名不会截断模式。
- 泛型类必须给出**具体类型实参**：不带类型实参的泛型模式、非泛型类带类型实参、类型实参个数不匹配都会 `diagReport(ERROR)` 并抛 `DataException`；`pkg.*` 跳过泛型类（需要时显式写具体实例）。
- `org::mod` 是模块（对应 `cjpm.toml` 的 `[dependencies]` 键 `"org::mod"`）；无组织模块对应依赖键 `"mod"`，模式写成 `mod.pkg.Class`。被匹配的类型必须是模块源码中的类声明，目标不是类时展开期 `diagReport(ERROR)` 并抛异常。
- 生成代码使用**简单类名**（类型实参自动去掉包前缀），调用文件需导入目标类以及所有嵌套类型/泛型实参涉及的类。

### 自动入队与继承字段

宏用 `std.ast` 解析当前模块和依赖模块源码，把模式命中的类放入 `ArrayQueue`，然后递归处理：

- 目标类自身及**所有父类**的 public 实例成员变量、`mut prop`、只读 `prop` / `let`（只读成员生成只读访问器，不可写）。
- 字段类型中引用的类：排除内置/基本类型、`String`、`DateTime`、`Duration`、`Data*` 等；依赖模块中的类及与目标类同模块的类入队。
- `Option<T>`、`Array`/`ArrayList`/`LinkedList`/`HashSet`/`TreeSet`/`LinkedHashSet`/`HashMap`/`LinkedHashMap`/`TreeMap`/`ConcurrentHashMap` 等集合字段的类型实参递归扫描并入队；泛型类成员字段在替换类型形参后继续递归（如 `PlainGeneric<PlainLeaf>` 的 `ArrayList<T>` 变为 `ArrayList<PlainLeaf>`）。
- 普通类作为 `Option<T>` 内层类型、集合元素或泛型实参时同样入队并注册：如字段 `var maybe: ?PlainLeaf`、`var map: HashMap<String, ArrayList<PlainLeaf>>`、`var box: PlainGeneric<PlainLeaf>`，只需列出外层类 `PlainCollection`，`PlainLeaf` 与 `PlainGeneric<PlainLeaf>` 会自动发现，且其父类（如 `PlainLeafBase`）字段一并注册。
- 也可在 `@ExternDataFields(...)` 中显式列出这些普通类/泛型实例；显式列出与自动入队取并集（`visited` 去重）。
- 字段中的简单类名在目标模块和已解析模块中找不到时，会尝试解析 `cjpm.toml` 其余依赖模块查找该类。
- 仅经 `@ExternDataFields` 注册访问器的类才可访问成员（含父类字段）；`ExternDataObject` / `ExternDataRuntime` 不使用反射 `getValue` / `setValue` 兜底，未注册的类型没有可访问字段。

### 依赖源码定位规则

展开时从当前目录向上找 `cjpm.toml`，读取 `[dependencies]`：

- 路径依赖 `{ path = ... }` 直接定位；
- git 依赖 `{ git = ..., branch/tag/commitId = ... }`：复用已有检出目录（`${cache}/git/<name>@<org>` / 无组织 `${cache}/git/<name>`，或 cjpm 自身的 `${cache}/git/<name>/<commit>/cjpm.toml`），缺失时 `git clone` 并按需 checkout `commitId`；
- 中心仓依赖（版本字符串或 `{ version = ... }`）：先查 `${cache}/repository/home-<hash>/source/<org>/<name>-<version>`，缺失时通过 `f_cjrepo.client.CentralRepoClient` 下载索引与制品、校验 SHA-256 并用 `stdx.compress.tar.TarGzip` 解压到缓存；
- 源码根目录取依赖 `cjpm.toml` 的 `[package]`（`name` / `organization` / `src-dir`）。

缓存位置、registry 与 token 从 `~/.cjpm/cangjie-repo.toml` 的 `[repository.cache].path`、`[repository.home].registry` / `token` 读取（缺省 `~/.cjpm`）。删除上述下载/克隆/解压缓存后，下次展开会重新下载。

### 使用示例

跨模块与三方库依赖（路径 / 中心仓 / git）：

```cj
// cjpm.toml:
// "crosstest::mod_a" = { path = "../mod_a" }
// "ystyle::dlopen" = "0.1.0"
// "pool24cj" = { git = "https://gitcode.com/cangjie-fountain/pool4cj.git" }
import fountain::f_data.*
import fountain::f_data.macros.ExternDataFields
import crosstest::mod_a.model.*
import ystyle::dlopen.DynamicLibraryException
import pool24cj.*

@ExternDataFields(
    crosstest::mod_a.model.Person
    crosstest::mod_a.model.WrapItem<Int64>
    crosstest::mod_a.model.WrapItem<String>
    ystyle::dlopen.DynamicLibraryException
    pool24cj.KeyPoolBuilder<String, crosstest::mod_a.model.Person>
)

let eo = ExternDataObject<Person>(person)
eo.set("age", 31.toData())
let age: ?Int64 = eo.get<Int64>("age", DEFAULT_DATA_FLAG)
```

未使用 f_data 的普通类作为字段（含 `Option` / 集合 / 嵌套泛型）：

```cj
// PlainLeaf <: PlainLeafBase；PlainGeneric<T> 含 ArrayList<T>；
// PlainCollection 含 ?PlainLeaf / ArrayList<PlainLeaf> / Array<PlainLeaf> /
// HashMap<String, PlainLeaf> / ArrayList<ArrayList<PlainLeaf>> /
// ?ArrayList<PlainLeaf> / PlainGeneric<PlainLeaf> / ?PlainGeneric<PlainLeaf>
@ExternDataFields(
    fountain::f_data.test.enclavefixture.PlainCollection
)

let holder = PlainCollection()
let eo = ExternDataObject<PlainCollection>(holder)
let json = toJson(eo)
let copy = ExternDataObject<PlainCollection>.populate(JsonValue.fromStr(json).toData()).getOrThrow()
// PlainLeaf、PlainGeneric<PlainLeaf> 由字段类型自动入队注册，PlainLeafBase 字段一并复制
```

字段读写与 `Option` 重载：

- 字段 `?T`：`None` 读为 `DataNone`，`Some(v)` 读为 `v` 的数据表示（`v` 为普通类时递归为 `DataDict`）；写方向 `DataNone` 在未设置 `IGNORE_NONE` 时写回 `None`，设置时忽略。普通对象、`Option`、集合及嵌套泛型可任意组合递归转换。
- 集合读为 `Iterable<Data>`（`DataList` 或既有 `DataCollection`），映射读为 `Iterable<(Data, Data)>`（`DataTuples` 或 `DataMap`），可与 JSON 数组/对象互转。
- `ExternDataObject<T>` 提供 Option 重载：

```cj
let od: Data = ExternDataObject<PlainLeaf>.optionToData(Some<PlainLeaf>(leaf))
let back: Option<PlainLeaf> = ExternDataObject<PlainLeaf>.populateOption(od).getOrThrow()
let target = PlainLeaf()
ExternDataObject<PlainLeaf>.populate(od, Some<PlainLeaf>(target))   // 原地填充 Some 实例
```

### 限制

- 调用文件需先导入目标类型及所有嵌套类型/泛型实参名；
- 泛型类须以具体类型实参形式传入（如 `Box<Int64>`），`pkg.*` 只匹配非泛型类；
- 仅 public 实例成员；自动创建实例（`populate(src)`、`dataCreator()`、写容器/`Option` 新元素）要求该类有 public 无参构造，`populate(src, target)` / `populate(src, Option<T>)` 可复用已有实例；
- 不支持循环引用对象图；不生成接口 `extend`，不提供 `tryParse` / `parse`；
- 父类闭包中引用的字段类型需在调用文件作用域可导入；
- 依赖源码缓存可直接删除以重新下载。

## 数据验证

```cj
package fountain::f_data.validation
public abstract class Validator {
    /**messageIfNotMatch是数据不符合时返回的消息*/
    public const Validator(public let messageIfNotMatch!: String = '') {}
    /**验证数据是否符合规则*/
    public func validate(value: ?String): Bool
    /**两个Validator 都满足才返回true*/
    public const operator func &(right: Validator): Validator 
    /**两个Validator 任意一个满足就返回true*/
    public const operator func |(right: Validator): Validator 
    /**Validator 不满足时返回true*/
    public const operator func !(): Validator
    /**
     * 对当前验证器的行为描述
     */
    public prop description: String
}
/**
 * messageIfNotMatch是数据不符合时返回的消息
 * 将多个& | ! 组合起来的验证器作为此验证器的初始化参数
 */
@Annotation[target: [MemberVariable, MemberProperty, Parameter]]
public class CombinedValidator <: Validator {
    public const CombinedValidator(messageIfNotMatch: String, public let validator: Validator)
}
```

### 以下注解都是`fountain::f_data.base.Validator`的子类（注解本身定义在`fountain::f_data.validation`包）
#### @IsNotEmpty 
数据必须非空

#### @IsNotBlank
数据必须非空且不能是空白字符

#### @StringSize
```cj
/**
 * messageIfNotMatch是数据不符合时返回的消息
 * min 字符串长度最小值
 * max 字符串长度最大值
 */
@StringSize[messageIfNotMatch: 'not match message', min: 0, max: 10]
```

#### @IsInteger
数据必须是整数

#### @IsDecimal
数据必须是实数，包括整数和小数

#### @IsEmail
数据必须是电邮

#### IsChineseCellPhone
数据必须是中国手机号

#### IsIntegerRange
```cj
/**
 * 验证数据是否是整数且在指定范围
 * min: 整数最小值
 * max: 整数最大值
 * minInclusive: 数据是否可以是最小值
 * maxInclusive: 数据是否可以是最大值
 */
@IsIntegerRange[messageIfNotMatch: 'not match message', 
                min: 0, max: 1000, minInclusive: true, maxInclusive: false]
```

#### @IsBool
数据必须是true或false

#### IsDateTime
```cj
/**
 * format 数据必须满足指定格式
 */
@IsDateTime[messageIfNotMatch: 'not match message', format: 'yyyy-MM-dd HH:mm:ss']
```

#### IsDuration
数据必须是Duration字符串（与 `Duration.tryParse` 同一套规则：单位严格递减、每个单位至多一次，`1s1s`/`9h10d` 不通过）

#### IsIntegers
```cj
/**
 * seperator 数据的分割符（按字面量处理，正则元字符会被转义），
 * 用seperator分割数据且分割每一部分都必须是整数
 */
@IsIntegers[messageIfNotMatch: 'not match message', separator: ',']
```

#### @DoesMatchRegex
```cj
/**
 * regex 数据必须符合指定的正则表达式
 */
@DoesMatchRegex[messageIfNotMatch: 'not match message', regex: '<REGEXP>']
```


## 数据转换

有些情况无法完成默认转换，比较把字符串格式的时间转成`std.time.DateTime`类型。
```cj
/**
 * T是转换的目标类型
 */
public abstract class DataConverter<T> {
    public const init(){}
    /**
     * @param data 待转换的数据
     */
    public func convert(data: Data, flag!: DataConversionFlag): ?T 
}
/**
 * 抽象时间转换器，有些实现不一定能够立即确定时间格式，所以需要提供抽象类供这种情况实现
 */
public open class AbstractDateTimeConverter <: DataConverter<DateTime> {
    public const init(){}
    protected func doConvert(data: Data, flag: DataConversionFlag, format: String)
}
public class DateTimeConverter <: AbstractDateTimeConverter {
    /**
     * @param format 把convert函数的data按照这个格式转成DateTime
     */
    public const DateTimeConverter(private let format: String){}
    /**
     * 把data转成字符串，再把字符串串按照format转成DateTime
     */
    public func convert(data: Data, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?DateTime 
}
```


## JSON SCHEMA

```cj
package fountain::f_data.json

public interface ToJsonSchema {
    static func toJsonSchema<T>(): String where T <: ObjectData<T>
}

extend JsonObject <: ToJsonSchema

public sealed abstract class JsonSchema {
    public const init(){}
}

@Annotation[target: [MemberVariable, MemberProperty]]
public class JsonBoolSchema <: JsonSchema {
    public const JsonBoolSchema(
        public let default!: ?Bool = None,
        public let title!: ?String = None,
        public let description!: ?String = None){}
}

@Annotation[target: [MemberVariable, MemberProperty]]
public class JsonIntSchema <: JsonSchema {
    public const JsonIntSchema(
        public let minimum!: ?Int64 = None,
        public let maximum!: ?Int64 = None,
        public let multipleOf!: ?Int64 = None,
        public let exclusiveMinimum!: Bool = false,
        public let exclusiveMaximum!: Bool = false,
        public let default!: ?Int64 = None,
        public let enumeration!: ?String = None,
        public let title!: ?String = None,
        public let description!: ?String = None){}
}

@Annotation[target: [MemberVariable, MemberProperty]]
public class JsonFloatSchema <: JsonSchema {
    public const JsonFloatSchema(
        public let minimum!: ?Float64 = None,
        public let maximum!: ?Float64 = None,
        public let multipleOf!: ?Float64 = None,
        public let exclusiveMinimum!: Bool = false,
        public let exclusiveMaximum!: Bool = false,
        public let default!: ?Float64 = None,
        public let enumeration!: ?String = None,
        public let title!: ?String = None,
        public let description!: ?String = None){}
}
@Annotation[target: [MemberVariable, MemberProperty]]
public class JsonStringSchema <: JsonSchema {
    public const JsonStringSchema(
        public let minLength!: ?Int64 = None,
        public let maxLength!: ?Int64 = None,
        public let pattern!: ?String = None,
        public let format!: ?String = None,
        public let enumeration!: ?String = None,
        public let default!: ?String = None,
        public let title!: ?String = None,
        public let description!: ?String = None){}
}
@Annotation[target: [MemberVariable, MemberProperty]]
public class JsonArraySchema <: JsonSchema {
    public const JsonArraySchema(
        public let items!: ?JsonSchema = None,
        public let minItems!: ?Int64 = None,
        public let maxItems!: ?Int64 = None,
        public let uniqueItems!: ?Bool = None,
        public let title!: ?String = None,
        public let description!: ?String = None){}
}
@Annotation[target: [MemberVariable, MemberProperty]]
public class JsonObjectSchema <: JsonSchema {
    public const JsonObjectSchema(
        public let required!: ?String = None,
        public let additionalProperties!: ?Bool = None,
        public let title!: ?String = None,
        public let description!: ?String = None){}
}
```


## JSONPath 查询

## 概述

`fountain::f_data.path` 提供基于 RFC 9535 (JSONPath) 的查询能力，支持从 `fountain::f_data.base.Data` 树中按路径表达式选取节点。

```cj
import fountain::f_data.base.*
import fountain::f_data.path.*

let data: Data = buildMyData()
let path = DataPath.cache("$.store.books[?(@.price > 9)].title")
for (title in path.get(data)) {
    println(title)  // 输出所有符合条件的书名
}
```

---

## 核心 API：`DataPath`

`DataPath` 是路径编译和求值的唯一入口。声明为 `abstract sealed class DataPath <: DataPathNode`，通过两个静态工厂方法获取实例：

### `DataPath.cache(path: String): DataPath`
编译路径字符串，结果暂存在 `HeapCache`（`maxLife: Duration.day`，`maxSize: 10000`），适合动态/用户输入的路径。

### `DataPath.solid(path: String): DataPath`
编译路径字符串，结果永久缓存（`ConcurrentHashMap`），适合进程中不变的固定路径。

### `DataPath.get(data: Data): Iterator<Data>`
对 `Data` 树求值，返回匹配所有节点的迭代器。使用方法：

```cj
let matches = path.get(someData)
for (m in matches) {
    // 处理匹配的 Data 节点
}
```

---

## 路径语法参考

### 标识符

| 语法 | 说明 | 例子 |
|------|------|------|
| `$` | 根节点 | `$.name` |
| `@` | 当前节点（仅 filter 内可用） | `@.age > 25` |

### 子段选择器 (Child Segments)

| 语法 | 说明 | 例子 |
|------|------|------|
| `.name` | 点号名称 | `$.store.name` |
| `.*` | 通配所有子成员 | `$.store.*` |
| `['name']` | 方括号名称 | `$['store']['name']` |
| `[*]` | 方括号通配 | `$[*]` |
| `[N]` | 数组索引（非负整数） | `$.books[0]` |
| `[A,B,C]` | 多索引 | `$.books[0,2]` |
| `['a','b']` | 多名称 | `$.store['name','owner']` |
| `[start:end:step]` | 切片 | `$.books[0:5:2]` |
| `[:N]` / `[N:]` / `[:]` | 缺省起止 | `$.books[:3]` |
| `[-N:]` | 从倒数第 N 取到末尾 | `$.books[-1:]` |

> **注意**：`[-1]` 作为索引已被禁用，请使用切片语法 `[-1:]`。

### 递归段 (Descendant Segments)

| 语法 | 说明 | 例子 |
|------|------|------|
| `..name` | 递归查找名称 | `$..title` |
| `..*` | 递归通配 | `$..*` |
| `..['name']` | 递归方括号名称 | `$..['title']` |
| `..[N]` | 递归索引 | `$..[0]` |
| `..[s:e]` | 递归切片 | `$..[0:1]` |
| `..[?(expr)]` | 递归 filter | `$..[?(@.price > 0)]` |

> **注意**：裸的 `$..`（无选择器）已被禁用，`..` 后必须跟选择器。

### 路径级函数

| 函数 | 说明 | 例子 |
|------|------|------|
| `min()` | 数组最小值 | `$.min()` |
| `max()` | 数组最大值 | `$.max()` |
| `avg()` | 数组平均值 | `$.avg()` |
| `length()` | 数组长度 | `$.length()` |
| `count()` | 节点数计数 | `$.count()` |
| `value()` | 首节点值 | `$.value()` |

---

## Filter 表达式语法

### 比较运算符

| 运算符 | 说明 | 例子 |
|--------|------|------|
| `==` | 相等 | `@.name == 'Alice'` |
| `!=` | 不等 | `@.age != 30` |
| `<` | 小于 | `@.age < 30` |
| `<=` | 小于等于 | `@.age <= 30` |
| `>` | 大于 | `@.age > 30` |
| `>=` | 大于等于 | `@.age >= 30` |
| `@.x == @.y` | 路径间比较 | `@.price == $.defaultPrice` |

支持的类型：`String`, `Int64`, `Float64`, `Bool`, `null`。

### 逻辑运算符

| 运算符 | 说明 | 例子 |
|--------|------|------|
| `&&` | 逻辑与 | `@.age > 25 && @.age < 35` |
| `\|\|` | 逻辑或 | `@.age == 25 \|\| @.age == 35` |
| `!` | 逻辑非 | `!(@.age == 25)` |
| `(...)` | 分组 | `(@.age > 25 && @.age < 35)` |

### 存在性测试

| 语法 | 说明 | 例子 |
|------|------|------|
| `?(@.name)` | 字段存在 | `$[?(@.name)]` |
| `?(!(@.name))` | 字段不存在 | `$[?(!(@.name))]` |

### 字面量

| 类型 | 语法 | 例子 |
|------|------|------|
| 字符串 | `'...'` 或 `"..."` | `@.name == 'Alice'` |
| 整数 | `123` | `@.age == 30` |
| 浮点数 | `3.14` | `@.price < 10.99` |
| 布尔 | `true` / `false` | `@.active == true` |
| null | `null` | `@.name == null` |

### 函数扩展

| 函数 | 说明 | 语法 | 例子 |
|------|------|------|------|
| `match(path, regex)` | 全串正则匹配 | `match(@.name, "A.*")` | `$[?(match(@.name, 'A.*'))]` |
| `search(path, regex)` | 子串正则搜索 | `search(@.name, "lice")` | `$[?(search(@.name, 'lice'))]` |
| `count(path)` | 节点计数比较 | `count(@.*) > 2` | `$[?(count(@.*) == 3)]` |
| `value(path)` | 首节点值比较 | `value(@.name) == "Alice"` | `$[?(value(@.name) == 'Alice')]` |
| `length(path)` | 长度比较 | `length(@.name) > 3` | `$[?(length(@.name) > 5)]` |
| `count(match(...))` | 嵌套计数 | `count(match(@.name, 'A')) > 0` | `$[?(count(match(@.name, 'Alice')) > 0)]` |
| `value(search(...))` | 嵌套取值 | `value(search(...)) == "X"` | — |
| `match(path, @.path)` | 动态正则路径 | `match(@.name, @.pattern)` | `$[?(match(@.name, @.pattern))]` |
| `match(match(...))` | 深层嵌套 match | 任意层深 | `$[?(match(match(@.name, 'A.*'), 'Alice'))]` |
| `count(match(search(...)))` | 3 层嵌套 | 任意层深 | `$[?(count(match(search(@.name, 'lice'), 'Alice')) > 0)]` |
| `match(...match(...)...)` | 30 层压力测试 | 已验证深度 30 | `testArbitraryDepthNesting` |

---

### 深层嵌套的形式化验证

深层嵌套函数表达式的支持基于 **归纳验证 (Inductive Verification)**，而非穷举测试。

#### 归纳证明框架

**基例 (depth = 1)：** `match(@.name, 'Alice')` — 标准 `MatchFilter`，由 `testFilterMatch` 验证正确。

**归纳步骤：** 假设编译器能正确处理 `depth = k` 的表达式，则 `depth = k+1` 也必然正确。原因如下：

编译器对函数表达式的处理是**结构递归**的。核心函数 `compileSubFilter` 的实现：

```
compileSubFilter(tokens: Tokens): String {
    let inner = parseFilterTokens(tokens, solid)  // 递归解析
    let expr = parseExpr(inner)                    // 解析为 AST
    let filter = compileFilter(expr)               // 编译为 DataFilter
    let idx = subFilters.size
    subFilters.add(filter)
    idx.toString()
}
```

这个函数**没有深度参数、没有递归计数器、没有最大深度限制**。每次调用都是原子的——编译器不知道也不关心这是第几层嵌套。当外层函数（如 `count()`、`match()`）检测到参数是函数调用时，调用 `compileSubFilter`，结果通过 `subFilters[idx]` 引用。

**递归不变性：** 无论嵌套多少层，`compileSubFilter` 的调用结构完全相同，唯一的区别是调用栈深度。编译器的递归没有隐藏上限——层数仅受 Cangjie 运行时栈深度限制。

#### 运行时执行链

```
count(match(search(@.name, 'lice'), 'Alice')):
  CountFilterResult.check(data)
    └─ 遍历 data 子节点 child
       └─ FnMatchFilter.check(child)
          └─ 遍历 child 子节点 grandchild
             └─ SearchFilter.check(grandchild)
                └─ 检查 @.name 是否包含 'lice'
             └─ 取匹配值 → regex.matches("Alice") → true
          └─ 返回 true
       └─ count++
    └─ count > 0 → true/false
```

每次外层函数调用 `filter.check(child)`，这个 `DataFilter` 可能本身就是一个包装了内层 filter 的函数。调用链长度等于嵌套深度——没有人工限制。

#### 验证方法

`testArbitraryDepthNesting` 使用递归生成器构造表达式：

```
depth=1: match(@.name, 'Alice')
depth=2: match(match(@.name, 'Alice'), 'Alice')
depth=n: match(...match(@.name, 'Alice')..., 'Alice')
```

测试验证了深度 2..15 的编译和执行正确性，以及**深度 30 的压力测试**。由于编译器没有深度计数器，如果深度 15 正确，深度 30 在结构上完全等价——生成的调用链只是更长的同一模式。这符合数学归纳法的精神：基例已验证，归纳步骤已验证，结论对任意 `n` 成立。

---

### 自定义扩展

| 运算符 | 说明 | 例子 |
|--------|------|------|
| `=~ /regex/` | 正则匹配 | `@.name =~ /A.*/` |
| `in [...]` | 集合成员 | `@.age in [25, 35]` |
| `nin [...]` | 非成员 | `@.age nin [25, 35]` |
| `anyof [...]` | 交集 > 0 | `@.age anyof [25, 35]` |
| `subsetof [...]` | 子集 | `@.age subsetof [20, 25, 30]` |
| `nooneof [...]` | 交集 = 0 | `@.age nooneof [40, 50]` |
| `size N` | 长度匹配 | `@.name size 5` |

### 数组/对象结构相等

| 语法 | 说明 | 例子 |
|------|------|------|
| `@.* == [v1, v2]` | 数组字面量比较 | `@.* == [1, 2, 3]` |
| `@ == {"k": v}` | 对象字面量比较 | `@ == {"name": "Alice", "age": 30}` |

---

## 数据类型 (`fountain::f_data.base`)

| 类型 | 说明 | 关键用法 |
|------|------|---------|
| `Data` | 所有数据值的根接口 | 路径查询的操作对象 |
| `DataReal(data: Decimal)` | 数值 | `DataReal(42)`, `DataReal("3.14")` |
| `DataString(data: String)` | 字符串 | `DataString("hello")` |
| `DataBool` | 布尔 | `DataBool.TRUE`, `DataBool.FALSE` |
| `DataNone` | 空值 | `DataNone.INSTANCE` |
| `DataList` | 有序列表 | `add<T>(item)`, `iterator()` |
| `DataDict` | 键值映射 | `add(key, value)`, `iterator()` |
| `DataDateTime` | 日期时间 | — |
| `DataDuration` | 时间间隔 | — |
| `DataAny` | 类型擦除容器（`struct`，同时是 `Data` 与 `DataFields<DataAny>`） | `DataAny.new(x)`、`to<T>()`，放进 `HashMap<String, DataAny>` |

`NamedData` 接口提供 `get(name: String): ?Data` 和 `operator [](name: String): Data`，路径 `.name` 选择器依赖此接口。

---

## 异常

| 异常 | 说明 |
|------|------|
| `DataException` | 路径语法错误、filter 解析失败、I-JSON 范围违规、负索引拒绝等 |

所有异常都继承自 `fountain::f_base.BaseException`。

---

## RFC 9535 特性支持表

### 标识符

| 语法 | RFC | 实现 | 测试 |
|------|-----|------|------|
| `$` 根节点 | §2.1 | `RootPathNode` | `testRootPath` |
| `@` 当前节点 (filter 内) | §2.1 | `CurrentPathNode` | filter tests |

### 子段选择器

| 语法 | RFC | 实现 | 测试 |
|------|-----|------|------|
| `.name` 点号名称 | §2.2 | `SubPathNode` | `testSubPath` |
| `.*` 点号通配 | §2.2 | `AnySubPathNode` | `testWildcard` |
| `['name']` 方括号名称 | §2.4 | `SubPathNode` | `testMultiSubPath` |
| `[*]` 方括号通配 | §2.4 | `AnySubPathNode` | `testWildcard` |
| `[0]` 索引 | §2.4 | `IndexPathNode` | `testIndex` |
| `[0,2]` 多索引 | §2.4 | `MultiIndexPathNode` | `testMultiIndex` |
| `['a','b']` 多名称 | §2.4 | `MultiSubPathNode` | `testMultiSubPath` |
| `[start:end]` 切片 | §2.4 | `RangePathNode` | `testRange` |
| `[start:end:step]` 带步长切片 | §2.4 | `RangePathNode` | `testRangeWithStep` |
| `[:5]` 缺省 start | §2.4 | `RangePathNode(UNSET,5,1)` | `testSliceDefaultStart` |
| `[3:]` 缺省 end | §2.4 | `RangePathNode(3,UNSET,1)` | `testSliceDefaultEnd` |
| `[:]` 缺省全部 | §2.4 | `RangePathNode(UNSET,UNSET,1)` | `testSliceDefaultAll` |
| `[::-1]` 负步长缺省 | §2.4 | `RangePathNode(UNSET,UNSET,-1)` | `testSliceReverse` |
| `[0:3:0]` 步长=0 | §2.4 | 空结果 | `testSliceStepZero` |
| `[5:10]` 空区间 | §2.4 | 空结果(不报错) | `testRangeEmptyStartBeyondEnd` |

### 递归段

| 语法 | RFC | 实现 | 测试 |
|------|-----|------|------|
| `..*` 递归通配 | §2.3 | 自动消费 MUL | `testRecursiveDescendStar` |
| `..name` 递归名称 | §2.3 | IDENTIFIER + RANGEOP | `testRecursiveDescendSubPath` |
| `..['name']` 递归方括号 | §2.3 | RANGEOP+DOT→LSQUARE | `testRecursiveBracketName` |

### 过滤选择器

| 语法 | RFC | 实现 | 测试 |
|------|-----|------|------|
| `?<expr>` | §2.4 | `DataFilterPathNode` | all filter tests |

### 比较运算符

| 运算符 | RFC | 实现 | 测试 |
|--------|-----|------|------|
| `==` | §3.1 | `EqFilter` | `testFilterEqString` |
| `!=` | §3.1 | `NotEqFilter` | `testFilterNotEq` |
| `<` | §3.1 | `CmpFilter(LT,false)` | `testFilterLessThan` |
| `<=` | §3.1 | `CmpFilter(LT,true)` | `testFilterLessThanOrEqual` |
| `>` | §3.1 | `CmpFilter(GT,false)` | `testFilterGreaterThan` |
| `>=` | §3.1 | `CmpFilter(GT,true)` | `testFilterGreaterThanOrEqual` |
| `@.x == @.y` 路径比较 | §3.1 | `EqPathFilter` | `testPathEq` |

### 逻辑运算符

| 运算符 | RFC | 实现 | 测试 |
|--------|-----|------|------|
| `&&` | §3.1 | `AndFilter` | `testFilterAnd` |
| `\|\|` | §3.1 | `OrFilter` | `testFilterOr` |
| `!` | §3.1 | `NotFilter` | `testFilterNot` |
| `(...)` 分组 | §3.1 | `ParenExpr` | `testFilterNot` |

### 字面量

| 类型 | RFC | 实现 | 测试 |
|------|-----|------|------|
| 字符串 `'...'` / `"..."` | §5 | 引号剥离 | `testFilterEqString` |
| 整数 `25` | §5 | `Int64.parse` | `testFilterEqInt` |
| 浮点数 `3.14` | §5 | `Float64.parse` | `testFilterEqFloat` |
| `true` / `false` | §5 | `Bool` | `testFilterEqBool` |
| `null` | §5 | `NullFilter` + `DataNone` | `testFilterNullEq` |

### 存在性测试

| 语法 | RFC | 实现 | 测试 |
|------|-----|------|------|
| `?(@.name)` | §3.3 | `ExistsFilter` | `testFilterExists` |
| `?(!(@.name))` | §3.3 | `NotFilter(ExistsFilter)` | `testFilterNotExists` |

### 函数扩展

| 函数 | RFC | 实现 | 测试 |
|------|-----|------|------|
| `length()` 路径级 | §4.2 | `LengthPathNode` | `testFunctionLength` |
| `length()` filter 比较 | §4.2 | `LengthCmpFilter` | `testFilterLengthGt` |
| `count()` 路径级 | §4.3 | `CountPathNode` | `testFunctionCount` |
| `count()` filter 比较 | §4.3 | `CountCmpFilter` | `testFilterCountEq` |
| `count(match(...))` 嵌套 | §4.3 | `CountFilterResult` | `testCountMatch` |
| `match()` | §4.4 | `MatchFilter` | `testFilterMatch` |
| `match()` 路径参数 | §4.4 | `DeferredMatchFilter` | `testDeferredMatchField` |
| `search()` | §4.5 | `SearchFilter` | `testFilterSearch` |
| `search()` 路径参数 | §4.5 | `DeferredSearchFilter` | `testDeferredSearchField` |
| `value()` 路径级 | §4.6 | `ValuePathNode` | `testFunctionValue` |
| `value()` filter 比较 | §4.6 | `ValueCmpFilter`/`ValueFilterResult` | `testFilterValueEq` |
| `match(match(...))` 任意层深 | §2.4 | `FnMatchFilter` + `compileSubFilter` | `testArbitraryDepthNesting` |
| `match(search(...))` 跨类型嵌套 | §2.4 | `FnMatchFilter`/`FnSearchFilter` | `testDeepNestedCountMatchSearch` |
| `count(match(search(...)))` 3 层 | §2.4 | `CountFilterResult` + `FnMatchFilter` | `testDeepNestedCountMatchSearch` |
| 深度 30 压力测试 | §2.4 | 归纳验证（无深度上限） | `testArbitraryDepthNesting` |

### 结构相等

| 语法 | 实现 | 测试 |
|------|------|------|
| `@.* == [1, 2, 3]` | `StructEqFilter` | `testFilterArrayEq` |
| `@ == {"a": 1}` | `ObjectEqFilter` | `testFilterObjectEq` |
| 对象含嵌套数组值 | `ObjectEqFilter` | `testFilterObjectEqNestedArray` |
| 对象含嵌套对象值 | `ObjectEqFilter` | `testFilterObjectEqNestedObject` |
| 对象含 bool/null 值 | `ObjectEqFilter` | `testFilterObjectEqBoolAndNull` |

### 自定义扩展

| 语法 | 实现 | 测试 |
|------|------|------|
| `=~ /regex/` 正则 | `RegexFilter` | `testFilterRegex` |
| `in` 集合 | `InFilter` | `testFilterIn` |
| `nin` 非集合 | `NinFilter` | `testFilterNin` |
| `in [null]` 含 null 集合 | `InFilter(hasNull)` | `testFilterInNull` |
| `anyof` | `AnyOfFilter` | `testFilterAnyOf` |
| `subsetof` | `SubSetOfFilter` | `testFilterSubSetOf` |
| `nooneof` | `NoOneOfFilter` | `testFilterNoOneOf` |
| `size` | `SizeFilter` | `testFilterSize` |

### 边界行为

| 行为 | RFC | 实现 |
|------|-----|------|
| 重复节点保留 `$[0,0]` | §6.3 | 通过 lazy flatMap 链保留 |
| 空 nodelist → 空结果 | §6.1 | 默认行为 |
| 类型不匹配 → false | §6.2 | `case _ => false` |
| `@` filter 内为当前节点；顶层 `@`/`@.`/`@[` 也被接受（内部子 filter 编译用） | §2.1 | `doCompile` 校验前缀 |
| 结构失配 → 空结果 | §6.1 | `case _ => OptionIterator<Data>()` |
| I-JSON 数字范围 | §6.5 | `validateIJSON()` |
| `..` 必须有选择器 | §2.5.2 | 抛 `DataException` |
| `[-1]` 必须用切片语法 | §2.3.3 | 抛 `DataException` |
| 尾随 `.` | §2.2 | 抛 `DataException` |

---

## 尚不支持的特性

| 特性 | RFC 节 | 说明 |
|------|--------|------|
| **标准化路径 (Normalized Paths)** | §2.7 | `DataPath.get()` 返回 `Iterator<Data>` 不含路径元数据。需新增 `NodeList` 类型 + `getWithPaths()` 方法 + 各节点类型的归一化逻辑（架构级改动，当前无计划） |

---

## 参考

- [RFC 9535: JSONPath: Query Expressions for JSON](https://www.rfc-editor.org/rfc/rfc9535)
- [RFC 9535 覆盖清单](doc/RFC9535_COVERAGE.md)


## 快速失败
`import fountain::f_data.BreakingCommand`
服务端业务执行过程中执行 `BreakingCommand.new(value)` 立即结束当前业务（快速失败），
`value` 是返回给客户端的数据（`BreakingCommand` 本体定义在 `src/base/BreakingCommand.cj`）。

## 补充：README 未逐条展开的要点（以源码为准）

- **转换 flag**（`src/base/global_objects.cj`，作为 `toData` / `fromData` / `populate` 的 `flag!` 参数）：
  `DEFAULT`、`IGNORE_FIELD_NOT_FOUND`、`IGNORE_FIELD_TYPE_NOT_MATCH`、`IGNORE_NONE`、`IGNORE_VALIDATION`、
  `IGNORE_NOT_MATCHED_VALIDATION`、`DEEP`、`WRAPPING`、`THROWING`、`SATURATING_ON_INT_OVERFLOW`。
  **优先级**：显式传入的溢出策略（`WRAPPING > THROWING > SATURATING`）优先于 `SILENCE` 里的
  `IGNORE_FIELD_NOT_CONVERTABLE`；`DEFAULT_DATA_FLAG` 等于 `SILENCE`，**越界/不可转换一律落 `None`**，
  不回绕（要回绕需显式传 `WRAPPING_ON_INT_OVERFLOW`，如 `300 → Int8 = 44`）。
- **校验生效时机**：校验器只在 `MutableField.set` 写入时执行，且**仅当值是 `DataString`** 时才跑；
  `ReadableField.validator` 可读取；失败抛 `ValidationException`。
- **异常家族**（`src/exception/`）：`DataException`、`DataParsableException`、`JsonException`、`ValidationException`。
- **数据对象扩展点**：`ObjectData<T>` / `DataFields<T>` / `ObjectFields` / `MutableField` / `ReadonlyField`；
  `DataObject<T>` 提供多个 `populate` 重载、`set/get(name, flag)` 与公共字段 `data`；
  未实现 `DataFields<T>` 的类经 `@ExternDataFields` 注册访问器后可用 `ExternDataObject<T>`（配套 `ExternDataRuntime`），同样提供 `populate` 重载与 `set/get`（字段访问不调用反射读写兜底）。
- **注解补充**：`@DataExclude[prop|hash|equal|compare|tostring|field]`、`@FieldAlias(name)`、
  `@DateTimeConverter(format)`；校验器组合 `AndValidator` / `OrValidator` / `NotValidator` / `DummyValidator`、
  `CombinedValidator(validator)`。
- **类型表补充**：`DataAny`（类型擦除容器，详见上文「`DataAny`：类型擦除的数据容器」及其配套的 `DataAnyMap` / `DataAnyList`）、`DataUnit`、`DataTuples`、`DataInputStream`；
  已内置 `DataFields` 扩展的 std 类型见 `src/base/NumberData.cj`、`DataString.cj`、`DataBool.cj`、
  `DataDuration.cj`、`DataDateTime.cj`、`CollectionData` / `MapData` / `ConcurrentMapData`、`DataInputStream`。
- **JSON 转换签名**：`toJson<T>(d, flag!)` / `fromJson<T>(s, flag!): ?T`（`src/json/JsonConverter.cj`）；
  `toJsonSchema<T>()` 返回的是 `JsonObject`（不是 `String`）。
- **`DataPath.cache` 依赖 `f_cache.HeapCache`、`DataPath.solid` 依赖 `ConcurrentHashMap`**；
  基类 `DataPathNode` 是 internal 接口 ⇒ **不能在包外自定义路径节点**。
- `src/path/` 下的 9 个测试文件随包发布（`cjpm.toml` 的 `include = ["src","doc"]`）。
- **已过期的文档**：`doc/RFC9535_GAPS.md` 里不少「Missing」项实际已实现（filter 内 `count/value` 比较、
  I-JSON 校验、对象/数组结构相等、`in [null]`），以 `doc/RFC9535_COVERAGE.md` 与源码为准。
- **判等语义（2026-10-15 起；2026-12-27 补回普通路径）**：`@DataAssist[equal]` 生成的逐字段判等，对「不可比较」的字段
  （类型既不实现 `Equatable` 也不实现 `Comparable`）按**引用相等**处理——同一实例相等、不同实例不等，
  不再静默判等；`hashCode` 的哈希快筛在无法计算哈希时仍返回 `true`（不构成否证）。
  同时带 `equal` 与 `compare` 的类，普通 `==` / `!=` 由宏重新生成的非模态路径按字段调用
  `f_data_hash_eq` 与 `f_data_eq`（不可比字段走上述 `refEq` 兜底），不再被 `LocalComparable` 的
  `compare == EQ` 误判为相等；`localEq` / `localCompare` 只服务 local 视图。
  变更背景与影响面见 `doc/REVIEW_2026-10-15.md` §5.1。
- **顶层 `@` 路径**：`DataPath` 的合法性检查也接受顶层 `@`/`@.`/`@[`（内部子 filter 编译依赖），
  不再是「仅 filter 内有效」。审查与修复清单见 `doc/REVIEW_2026-10-15.md`。

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`CollectionRawType`（interface）、`DummyDataFields`（interface）、`ExtendJsonValue`（interface）、`public class IsBool <: Validator`、`public class IsChineseCellPhone <: Validator`、`public class IsDecimal <: Validator`、`public class IsDuration <: Validator`、`public class IsEmail <: Validator`、`public class IsInteger <: Validator`、`public class IsNotBlank <: Validator`、`public class IsNotEmpty <: Validator`、`JSON_NULL`（let）、`public class JsonArray <: JsonValue & Collection<JsonValue>`、`public class JsonBool <: JsonValue`、`public class JsonDecimal <: JsonValue`、`public class JsonInt <: JsonValue`、`public enum JsonKind <: Equatable<JsonKind>`、`JsonNull`（class）、`JsonString`（class）、`JsonValue`（class）、`MapRawType`（interface）、`SimpleDataObject`（interface）、`public static func isSimple(): Bool`、`public func next(): ?Data`、`public static func tryParse(s: String): ?Data`
- `DateTime`：`static func setCurrentThreadDateFormat(format: String)`、`static func setDefaultDateFormat(format: String)`
- `Duration`：`static func tryParse(s: String): ?Duration`、`static func parse(s: String): Duration`。格式与 `Duration.toString()` 的输出一致：连写的整数片段与单位 `d/h/m/s/ms/us/ns`（`1d2h`），字符串中不允许空白；单位必须从左往右严格变小、每个单位至多出现一次（`9h10d`、`1ms1s` 这类顺序错误或重复的串会被拒绝）；开头的正负号作用于整个值（`-1m2s` 为 -62 秒，`+3s` 同 `3s`），例如 `-45s`、`-10d`、`1d1h1m1s1ms1us1ns`。`1m-2s`、`1m+2s`、`-1m 2s` 这类段间符号按四则运算拒绝，`-5`、`+3` 这类没有单位的串同样不合法。缺少数字或单位、数字段超出 `Int64`、单位乘法或逐段累加越界时，`tryParse` 返回 `None`（与 `Int64.tryParse` 对超长值的行为一致）；`parse` 直接取内部 `doTryParse` 的结果：不能解析时抛 `NoneValueException`，`Duration` 值域溢出时抛 `ArithmeticException`；不跳过中间越界去计算后续段。
- `JsonArray`：`func addNull(): Unit`、`func getItem(index: Int64): JsonValue`、`func getItems(): ArrayList<JsonValue>`、`func isEmpty(): Bool`、`func remove(index: Int64): Unit`、`func removeIf(predicate: (JsonValue) -> Bool): Unit`、`func setItem(index: Int64, value: JsonValue): Unit`
- `JsonKind`：`prop isArray: Bool`、`prop isBool: Bool`、`prop isDecimal: Bool`、`prop isInt: Bool`、`prop isNull: Bool`、`prop isObject: Bool`、`prop isString: Bool`
- `JsonObject`：`func addNull(name: String): Unit`、`func contains(name: String): Bool`、`func getFields(): HashMap<String, JsonValue>`、`func isEmpty(): Bool`、`func remove(name: String): ?JsonValue`、`func removeIf(predicate: (String, JsonValue) -> Bool): Unit`
- `JsonValue`：`static func from(data: Data, flag: DataConversionFlag): JsonValue`、`prop kind: JsonKind`、`func write(output: OutputStream): Unit`
- `ObjectFields`：`func create(): Object`、`static func getObjectFields<T>(metas: () -> (Array<ReadableField>, ()->Object)): ObjectFields`、`func isEmpty()`、`func mutableField(name: String): ?MutableField`、`func mutableFields(): Iterator<MutableField>`、`func readableField(name: String): ?ReadableField`
- `String`：`static func tryParse(s: String): ?String`
- `JsonNull`：`static let instance = JsonNull()`（JSON null 的单例，模块级的 `JSON_NULL` 就是它）
- 模块级：`CompiledSchema`（class）、`JsonSchemaValidator`（class）、`UnknownKeyword`（enum）、`ValidationError`（struct）、`ValidationOptions`（struct）、`ValidationResult`（struct）
- `CompiledSchema`：`compile`（func）、`prop patternCount`、`prop schema`
- `ValidationOptions`：`let unknownKeyword`
- `ValidationResult`：`prop isValid`、`let skipped`
- `ExternDataObject`：`prop typeInfo: TypeInfo`、`func annotations(name: String): Collection<Annotation>`、`func annotation<A>(name: String): ?A where A <: Annotation`
