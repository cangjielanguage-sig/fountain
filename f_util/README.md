# f_util


## STDX依赖

配置环境变量：`export CANGJIE_STDX_DYNAMIC_PATH=/path/to/dynamic_stdx`

## CaseFormat 转换
PascalCase camelCase lower_case_with_underscores UPPER_CASE_WITH_UNDERSCORES lower-case-with-hyphens UPPER-CASE-WITH-HYPHENS 六种风格互相转换
```cj
@Assert(CaseFormat.Pascal.convert("CaseFormat", to: CaseFormat.Camel), "caseFormat")
@Assert(CaseFormat.Pascal.convert("CaseFormat", to: CaseFormat.LowerUnderScore), "case_format")
@Assert(CaseFormat.Pascal.convert("CaseFormat", to: CaseFormat.UpperUnderScore), "CASE_FORMAT")
@Assert(CaseFormat.Pascal.convert("CaseFormat", to: CaseFormat.LowerHyphen), "case-format")
@Assert(CaseFormat.Pascal.convert("CaseFormat", to: CaseFormat.UpperHyphen), "CASE-FORMAT")

@Assert(CaseFormat.Camel.convert("caseFormat", to: CaseFormat.Pascal), "CaseFormat")
@Assert(CaseFormat.Camel.convert("caseFormat", to: CaseFormat.LowerUnderScore), "case_format")
@Assert(CaseFormat.Camel.convert("caseFormat", to: CaseFormat.UpperUnderScore), "CASE_FORMAT")
@Assert(CaseFormat.Camel.convert("caseFormat", to: CaseFormat.LowerHyphen), "case-format")
@Assert(CaseFormat.Camel.convert("caseFormat", to: CaseFormat.UpperHyphen), "CASE-FORMAT")

@Assert(CaseFormat.LowerUnderScore.convert("case_format", to: CaseFormat.Camel), "caseFormat")
@Assert(CaseFormat.LowerUnderScore.convert("case_format", to: CaseFormat.Pascal), "CaseFormat")
@Assert(CaseFormat.LowerUnderScore.convert("case_format", to: CaseFormat.UpperUnderScore), "CASE_FORMAT")
@Assert(CaseFormat.LowerUnderScore.convert("case_format", to: CaseFormat.LowerHyphen), "case-format")
@Assert(CaseFormat.LowerUnderScore.convert("case_format", to: CaseFormat.UpperHyphen), "CASE-FORMAT")

@Assert(CaseFormat.UpperUnderScore.convert("CASE_FORMAT", to: CaseFormat.Camel), "caseFormat")
@Assert(CaseFormat.UpperUnderScore.convert("CASE_FORMAT", to: CaseFormat.Pascal), "CaseFormat")
@Assert(CaseFormat.UpperUnderScore.convert("CASE_FORMAT", to: CaseFormat.LowerUnderScore), "case_format")
@Assert(CaseFormat.UpperUnderScore.convert("CASE_FORMAT", to: CaseFormat.LowerHyphen), "case-format")
@Assert(CaseFormat.UpperUnderScore.convert("CASE_FORMAT", to: CaseFormat.UpperHyphen), "CASE-FORMAT")

@Assert(CaseFormat.LowerHyphen.convert("case-format", to: CaseFormat.Camel), "caseFormat")
@Assert(CaseFormat.LowerHyphen.convert("case-format", to: CaseFormat.Pascal), "CaseFormat")
@Assert(CaseFormat.LowerHyphen.convert("case-format", to: CaseFormat.LowerUnderScore), "case_format")
@Assert(CaseFormat.LowerHyphen.convert("case-format", to: CaseFormat.UpperUnderScore), "CASE_FORMAT")
@Assert(CaseFormat.LowerHyphen.convert("case-format", to: CaseFormat.UpperHyphen), "CASE-FORMAT")

@Assert(CaseFormat.UpperHyphen.convert("CASE-FORMAT", to: CaseFormat.Camel), "caseFormat")
@Assert(CaseFormat.UpperHyphen.convert("CASE-FORMAT", to: CaseFormat.Pascal), "CaseFormat")
@Assert(CaseFormat.UpperHyphen.convert("CASE-FORMAT", to: CaseFormat.LowerUnderScore), "case_format")
@Assert(CaseFormat.UpperHyphen.convert("CASE-FORMAT", to: CaseFormat.UpperUnderScore), "CASE_FORMAT")
@Assert(CaseFormat.UpperHyphen.convert("CASE-FORMAT", to: CaseFormat.LowerHyphen), "case-format")
```

## crc16
```cj
@Frozen
public func crc16(bytes: Array<Byte>): UInt16 
@Frozen
public func crc16(s: String): UInt16 
@Frozen
public func crc16<T>(s: T): UInt16 where T <: ToString 
```

## crc32
```cj
// 2.4 核心计算函数：计算字节数组的CRC32值
// 参数 data: 需要计算校验和的字节数组
// 返回值: 计算得到的32位CRC校验值（UInt32类型）
@Frozen
public func crc32(data: Array<Byte>): UInt32 
@Frozen
public func crc32(data: String): UInt32 
@Frozen
public func crc32<T>(s: T): UInt16 where T <: ToString 
```

**硬件加速（Linux x86_64 / aarch64）**：`Crc32.crc32c` 在 x86_64 用 SSE4.2 `crc32`、在 aarch64 用 `crc32c*`；`Crc32.isoHdlc` / `jamcrc` 在 x86_64 用 PCLMULQDQ 折叠、在 aarch64 用 `crc32*`。首次使用时生成机器码（`mmap` RW → `mprotect` RX，`CFunc` 调用），结果与纯软件逐位一致。CPU 不支持、`mprotect` 被策略拦截或设置 `F_UTIL_CRC_HW=0` 时自动回退纯软件；其它 OS/架构始终纯软件。**无第三方运行时依赖、无 C 垫片**（生成器只依赖 libc 的 `mmap/mprotect` 与 aarch64 的 `getauxval`）。

## crc64
```cj

// --- 4. 核心计算函数 ---
// 功能：计算字节数组的 CRC64 值
// 参数 data：需要计算校验和的字节数组
// 返回值：计算得到的 64 位 CRC 校验值
@Frozen
public func crc64(data: Array<Byte>): UInt64 
@Frozen
public func crc64(data: String): UInt64 
@Frozen
public func crc64<T>(s: T): UInt16 where T <: ToString 
```

**硬件加速（Linux x86_64 / aarch64）**：`Crc64` 的 6 个内置变体（`ecma182` / `we` / `xz` / `iso` / `redis` / `jones`）在数据量 ≥ 256 字节时自动走生成式折叠核（x86_64 用 `PCLMULQDQ`、aarch64 用 `PMULL`），结果与纯软件逐位一致；顶层 `crc64()` 指向的 `redis` 同样受益。表路径本身已升级为 64 位 slicing-by-8 与 16 位 slicing-by-2（`UInt16` 表项）。`F_UTIL_CRC_HW=off`（或 `0`）强制回退、`on`（或 `1`）强制尝试、不设或 `auto` 自动判定；其它 OS/架构始终纯软件。无 C 垫片、无第三方运行时依赖。

**实测（aarch64，`cjpm test` 默认构建，1 MiB）**：CRC-64/XZ 表路径 98 MB/s、硬件路径 7450 MB/s；4 KiB 单次 777 ns；CRC-16/MODBUS 表路径 52 MB/s。

**实测（x86_64，WSL Ubuntu 24.04，`-O2`，1 MiB）**：CRC-64/XZ 硬件路径 11.7 GB/s、4 KiB 单次 475 ns；六个变体 11.1~12.6 GB/s、4 KiB 429~483 ns。

## wyhash

```cj
@Frozen
public func wyrand(seed: Int64): UInt64 
@Frozen
@OverflowWrapping
public func wyrand(seed: UInt64): UInt64 
@Frozen
public func wyhash(s: String, start!: Int64 = 0, size!: Int64 = s.size, see!: UInt64 = 0): UInt64 
@Frozen
public func wyhash<T>(s: T, start!: Int64 = 0, see!: UInt64 = 0): UInt64 where T <: ToString 
@Frozen
@OverflowWrapping
public func wyhash(arr: Array<UInt8>, start!: Int64 = 0, size!: Int64 = arr.size, see!: UInt64 = 0): UInt64
```

## cityhash

```cj
@Frozen
public func cityHash(data: String): UInt128 
@Frozen
public func cityHash<T>(data: T): UInt128 where T <: ToString 
@Frozen
public func cityHash(data: Array<UInt8>): UInt128
```

## UInt128

```cj
//不提供四则运算能力，只有字符串<->UInt128、Array<Byte> <-> UInt128和UInt128的比较能力
public struct UInt128 <: ToString & Hashable & Comparable<UInt128> & DataParsable<UInt128> & Parsable<UInt128> {
    UInt128(
        public let left: UInt64,
        public let right: UInt64
    ) {}
    public func toString(): String 
    public static func tryParse(s: String): ?UInt128 
    public static func parse(s: String): UInt128 
    public func hashCode(): Int64 
    public func compare(other: UInt128): Ordering 
    public func toBytes(): Array<Byte> 
    public static func fromBytes(bytes: Array<Byte>): UInt128 
}
```

## 工厂模式
```cj
public interface Producer<A, O> {
    /**创建类型是O的实例，默认实现是抛出IllegalAccessException*/
    func produce(): O 
    /**用参数A创建类型是O的实例，默认实现是抛出IllegalAccessException*/
    func produce(arg: A): O 
}
/**
 * 对象工厂
 * assemble 函数是注册对象生产实例
 * produce 是按照注册的生产实例制造指定类型的对象
 */
public class Factory<A, O> {
    public func assemble<T>(producer: Producer<A, O>): Unit
    public func assemble<T>(producers: Iterable<Producer<A, O>>): Unit
    public func produce<T>(): T
    public func produce<T>(arg: A): T
}
```

### 中介者模式
```cj
//策略定义接口
public interface Colleague<N, A, R> where A <: ColleagueArgument<N>, N <: Hashable & Equatable<N> {
    prop name: N//策略名
    func execute(arg: A): R//策略函数
}
public interface ColleagueArgument<N> where N <: Hashable & Equatable<N> {
    prop name: N
}
public class Mediator<N, C, A, R> where C <: Colleague<N, A, R>, A <: ColleagueArgument<N>, N <: Hashable & Equatable<N> {
    /**注册策略*/
    public func register(colleague: Colleague<N, A, R>): Unit
    /**用参数查找策略并执行*/
    public func execute(arg: A): R 
}
```

### 责任链模式
```cj
/*
 * 责任链模式的接口，所有责任链策略都要实现此接口
 * S 是策略的具体实现，N与S需要一一对应
 * C 是执行策略的条件参数，满足条件的策略会得到执行
 * A 是执行策略的参数
 * R 是执行策略的结果
 */
public interface Responsibility<C, A, R> {
    /**
     * 检查指定条件是否满足执行当前策略的要求
     */
    func check(condition: C): Bool

    /**
     * 执行当前策略
     */
    func execute(arg: A): R
}
/**
 * 责任策略
 */
public interface ValidationResponsibility<C, A> <: Responsibility<C, A, Unit> {
    func execute(arg: A): Unit {}
}
/**
 * 责任链
 */ 
public class ResponsibilityChain<C, A, R> {
    public init() {}
    public init(resposibilities: Iterable<Responsibility<C, A, R>>)
    /**
     * 注册一个策略
     */
    public func register(resposibility: Responsibility<C, A, R>): ResponsibilityChain<C, A, R>
    /**
     * 注册一批策略
     */
    public func register<S>(resposibilities: Iterable<S>): Unit where S <: Responsibility<C, A, R>
    /**  
     * 执行一个策略，遍历策略集合，直到遇到一个Responsibility.check(condition)返回true的策略，并执行这个策略。
     * 如果没有策略满足条件，就抛出IllegalAccessException
     */
    public func execute(condition: C, arg: A): R
    /**
     * 执行所有满足条件的策略
     */
    public func executeAll(condition: C, arg: A): Unit 
}
```

### 状态模式
```cj
/**
 * 状态模式
 */
public interface State<D> {
    /**
     * 是否有后续状态
     */
    prop continues: Bool{
        get(){
            true
        }
    }
    /**
     * 执行当前状态
     */
    func exec<S>(): S where S <: State<D>
    /**
     * 当前状态的数据
     */
    prop data: D
    /**
     * 执行状态
     */
    func startup<D>(): D
}
```

### 策略模式
```cj
/**
 * 策略模式的接口，所有策略都要实现此接口
 * N 是策略的标识，需要用N找到对应的策略，
 * S 是策略的具体实现，N与S需要一一对应
 * A 是执行策略的参数
 * R 是执行策略的结果
 */
public interface Strategy<N, A, R> where N <: Hashable & Equatable<N> {
    /**
     * 返回策略标识
     */
    prop name: N

    /**
     * 执行策略
     */
    func execute(arg: A): R
}

/**策略的集合*/
public class Strategies<N, A, R> where N <: Hashable & Equatable<N> {
    public init() {}

    /** 把指定策略注册进来*/
    public func register(strategy: Strategy<N, A, R>): Strategies<N, A, R> 
    public func register<S>(strategies: Iterable<S>): Unit where S <: Strategy<N, A, R> 

    /**
     * 用指定的标识和参数执行策略，如果没有找到标识是name的策略会抛出base.IllegalAccessException
     */
    public func execute(name: N, arg: A): R 
}

```


## geohash

```cj
public struct GeoHash <: Hashable & Equatable<GeoHash> & ToString & Parsable<GeoHash> & DataParsable<GeoHash> {
    /**初始化geohash*/
    public static func encode(latitude: Float64, longitude: Float64): GeoHash
    /**
     * GeoHash.encode(coordinate[0], coordinate[1])
     */
    public static func encode(coordinate: (Float64, Float64)): GeoHash
    /**从geohash反向计算经伟度，返回的元组是(longitude, latitude)*/
    public func decode(): (Float64, Float64)
    public operator func ==(other: GeoHash): Bool
    public func hashCode(): Int64
    /**把geohash转成4进制*/
    public func toString(): String 
    /**把四进制字符串转成GeoHash*/
    public static func tryParse(hash: String): Option<GeoHash>
    /**把四进制字符串转成GeoHash*/
    public static func parse(hash: String): GeoHash
}
```


## IdMaker

```cj
public class IdMaker {
    /**
     * hostSerial 主机序列号
     */
    public IdMaker(private let hostSerial!: Int64)
    /**
     * 从配置项idMakerHostSerial获取主机序列化
     */
    public init()
    /**
     * 获取下一个ID
     */
    public func nextInt64(): Int64
}
```


## @IsUUID

IsUUID注解是`fountain::f_data.validation`的子类。
受验证数据必须是UUID


## murmur hash

```cj
@Frozen
@OverflowWrapping
public func murmurHash(data: Array<Byte>, seed!: UInt64 = 0): UInt128 

// 便捷函数：直接对字符串进行哈希（静态方法）
@Frozen
public func murmurHash(text: String, seed!: UInt64 = 0): UInt128 
@Frozen
public func murmurHash<T>(text: T, seed!: UInt64 = 0): UInt128 where T <: ToString 
// 64 位循环左移（私有静态辅助函数）
@Frozen
@OverflowWrapping
private func rotl64(x: UInt64, r: Int): UInt64 
```

## fnv hash

FNV（Fowler–Noll–Vo）非加密哈希：**FNV-1 与 FNV-1a × 宽度 32 / 64 / 128 / 256**。
`fnv1a` = 逐字节 `hash = (hash XOR byte) * prime`（推荐变体）；`fnv1` = 先乘后异或。全部运算为
无符号回绕（实现函数标注 `@OverflowWrapping`）。

**非加密**：可预测、可构造碰撞——不得用于签名 / 防篡改 / 抗洪泛；作缓存键或去重键时须**命中后二次校验原字节**。

```cj
// 一次算完（8 个变体：Fnv32/Fnv64/Fnv128/Fnv256 × {fnv1, fnv1a}）
let h32  = Fnv32.fnv1a.compute(bytes)        // UInt32
let h64  = Fnv64.fnv1a.compute('text')       // UInt64（String 重载 = UTF-8 字节）
let h128 = Fnv128.fnv1a.compute(bytes)       // UInt128（f_util.UInt128）
let h256 = Fnv256.fnv1a.compute(bytes)       // Array<Byte>（32 B 大端；无 256 位整数类型）

// 定长十六进制（小写；32/64/128/256 → 8/16/32/64 位）
let hex = Fnv128.fnv1a.computeHex(bytes)

// 增量：init -> update -> finish（finish 为恒等：FNV 无末尾处理）
var h = Fnv64.fnv1a.initRegister()
h = Fnv64.fnv1a.update(h, chunk1)
h = Fnv64.fnv1a.update(h, chunk2)
h = Fnv64.fnv1a.finish(h)

// 遍历自检：每个变体携带 checkValue / checkHex（“123456789” 的黄金值）
for (v in Fnv64.all) { println(v.name + ' -> ' + v.computeHex('123456789')) }
```

参数（prime = 2^s + 2^8 + c）：

| 宽度 | offset basis | prime | “123456789” 黄金值（fnv1a） |
|---|---|---|---|
| 32 | `0x811C9DC5` | `0x01000193` | `bb86b11c` |
| 64 | `0xCBF29CE484222325` | `0x100000001B3` | `06d5573923c6cdfc` |
| 128 | `0x6C62272E07BB014262B821756295C58D` | `2^88 + 2^8 + 0x3B` | `da2d42a08d04e4585dd325117f71d504` |
| 256 | `0xDD268DBCAAC550362D98C384C4E576CCC8B1536847B6BBB31023B4C8CAEE0535` | `2^168 + 2^8 + 0x63` | `0c2033a9bfac21398d7ba2c403a80f659b80c9a5b01178b5cff0ab62e9d53c4c` |

自检见 `src/fnv_test.cj`（8 变体黄金值、空输入 = offset basis、增量 ≡ 一次算完、String ≡ 字节、FNV-1 ≠ FNV-1a）。

## 路径匹配

```cj
let patterns = PathPattern<Object>()
patterns.compileIfAbsent(path){Object()}//将path注册到PathPattern，并且添加路径对应的对象
patterns.extractVariableInPath(path, name)//从path找到名为name的路径变量，并返回path中对应的路径变量值
patterns.data<Object>(path)//从PathPattern找到路径对应的对象
```


## isPrime

```cj
/**
 * 判定素数
 * @param p
 * @return
 */
public func isPrime(p: UInt64): Bool
```


## 文本模板

```cj
/**
 * 简单文本模板
 * 本类依赖ThreadLocalStringBuilder，如果使用本类的方法也使用了ThreadLocalStringBuilder请不要在那个方法内构造字符串时调用本类方法。
 * 如果本类对象的返回值是构造的一个字符串的一部分，请先调用本类，然后在使用本类的方法内使用ThreadLocalStringBuilder获取StringBuilder对象。
 * 占位符方式的文本模板，prefix和suffix之间的文本是提供数据的对象属性或map的key，
 * 占位符用“regex:”开头的表示这是一个正则表达式，包含正则表达式的模板只接收map作为数据来源，用map中找到的第一个匹配这个正则表达式的key所对应的值替换这个正则表达式占位符；正则表达式用`包含
 * 占位符内包含“time:`FORMAT`”表示，FORMAT在实际使用时换成日期格式化模板；占位符名在time:前面用空格分隔，或者在`FORMAT`后面后空格分隔
 * <p>
 * 占位符内包含“number:`##.##,HALF_UP`”表示，`##.##,HALF_UP`
 * 在实际使用时换成数字格式化模板；占位符名在number:前面用空格分隔，
 * 或者在`##.##,HALF_UP`后面用空格分隔，格式模板的#数量表示数字位数，.表示小数点位置；HALF_UP是默认舍入规则，可选
 * 数字格式可以o O x X e E + (等任意一个符号开头，这几个标记不能同时出现
 * o O表示转化成8进制，x X 表示转化成16进制，转化前会自动把小数精度改为0
 * e E 表示转化为科学计数法
 * + 表示对于正数需要前置+，(表示对于负数需要去掉-，并用()包含数字串
 * <p>
 * 占位符可以是用.分割的字符串，.分割的占位符接收数组、list、po、map作参数；
 * a.0.b.c，表示参数的a属性是一个数组或list，它的索引0有一个属性b（如果是map就是key）,属性b有一个属性c，属性c的值是用来格式化的内容
 * 由于在number: regex: time:等模式中`有特殊意义
 */
public class TextTemplate {
    /**
     * 将template编译为TextTemplate，模板内由一对#包含的字符串为模板变量
     */
    public static func compile(template: String, placeholder!: String = "#"): TextTemplate 
    /**
     * 将template编译为TextTemplate，模板由prefix和suffix包含的字符串为模板变量
     */
    public static func compile(template: String, prefix!: String = #"${"#, suffix!: String = "}"): TextTemplate
    /**
     * format函数把data里的元素代替字符串模板的模板变量，如果不存在相应的模板变量则使用noneConverter
     */
    public func format<T>(data: Array<T>, noneConverter!: ?String = None<String>): String where T <: ToString 
    /**
     * format函数把data里的元素代替字符串模板的模板变量，如果不存在相应的模板变量则使用noneConverter
     */
    public func format<T>(data: ArrayList<T>, noneConverter!: ?String = None<String>): String where T <: ToString 
    /**
     * format函数把data里的元素代替字符串模板的模板变量，如果不存在相应的模板变量则使用noneConverter
     */
    public func format<V>(data: ConcurrentHashMap<String, V>, noneConverter!: ?String = None<String>): String where V <: ToString 
    /**
     * format函数把data里的元素代替字符串模板的模板变量，如果不存在相应的模板变量则使用noneConverter
     */
    public func format<V>(data: HashMap<String, V>, noneConverter!: ?String = None<String>): String where V <: ToString 
    /**
     * format函数把data里的元素代替字符串模板的模板变量，如果不存在相应的模板变量则使用noneConverter
     */
    public func format<V>(data: TreeMap<String, V>, noneConverter!: ?String = None<String>): String where V <: ToString 
    /**
     * format函数把data里的元素代替字符串模板的模板变量，如果不存在相应的模板变量则使用noneConverter
     */
    public func format<V>(data: LinkedHashMap<String, V>, noneConverter!: ?String = None<String>): String where V <: ToString 
    /**
     * format函数把data里的元素代替字符串模板的模板变量，如果不存在相应的模板变量则使用noneConverter
     */
    public func format<T>(data: T, noneConverter!: ?String = None<String>): String where T <: Object & ObjectData<T> 
}
```


## UUID

```cj
/**
 * reference https://www.ietf.org/archive/id/draft-ietf-uuidrev-rfc4122bis-00.html
 * 实现各个版本的UUID；模块开启 local mode，同时提供 local 区域内的构造、解析、时间基与命名空间函数
 */
public struct UUID <: Hashable & LocalComparable<UUID> & ToString & Parsable<UUID> & DataParsable<UUID> & DataFields<UUID> {
    /** RFC 4122bis 附录 B.2 预定义命名空间 */
    public static let NAMESPACE_DNS = parse('6ba7b810-9dad-11d1-80b4-00c04fd430c8')
    public static let NAMESPACE_URL = parse('6ba7b811-9dad-11d1-80b4-00c04fd430c8')
    public static let NAMESPACE_OID = parse('6ba7b812-9dad-11d1-80b4-00c04fd430c8')
    public static let NAMESPACE_X500 = parse('6ba7b814-9dad-11d1-80b4-00c04fd430c8')
    /** local 构造：参数与结果都在调用方 local 区域 */
    public exclave init(this @ local!, values: Array<Byte> @ local!)
    /**
     * UUID转Data实例
     */
    public func toData(): Data
    /**
     * Data转UUID
     */
    public static func tryFromData(data: Data, flag: DataConversionFlag): Any
    public func hashCode(): Int64
    /**
     * local 实例比较（f_base.LocalComparable），与普通 compare 同一语义：按 16 字节字典序
     */
    public func localCompare(this @ local?, other: UUID @ local?): Ordering
    /**
     * 空UUID
     */
    public static let Nil = UUID()
    /**
     * 最大的UUID
     */
    public static let Max = UUID(values: Array<Byte>(16, repeat: 0xff))
    public func toString(): String
    /**
     * UUID转成指定进制的字符串
     */
    public func toString(radix: Int64)
    /**
     * UUID转成指定16进制的字符串
     */
    public func toHexString(): String
    /**
     * UUID版本
     */
    public prop version: Int64
    /**
     * 自 Unix 纪元起的纳秒数；v1/v6/v7 可用，其它版本抛 UUIDException
     */
    public prop timestampNanos: Int64
    /**
     * 时间点；按版本各自纪元计算（v1/v6 减 Gregorian 偏移，v7 取毫秒），非 v1/v6/v7 抛 UUIDException
     */
    public prop timestamp: DateTime
    public prop variant: Int64
    public static func parse(uuid: String): UUID
    public static func tryParse(uuid: String): ?UUID
    /** 把普通实例转成 local 实例（16 字节搬入调用方 local 区域） */
    public exclave static func toLocal(value: UUID): UUID @local!
    /** local 版本：解析 / 失败返回 None */
    public exclave static func parse(uuid: String @local!): UUID @local!
    public exclave static func tryParse(uuid: String @local!): ?UUID @local!
    /**
     * 基于时间戳的UUID，兼容UUID version 1 2 6
     */
    public static func timeBased(timeLowFirst!: Bool = false): TimeBasedUUIDBuilder
    /** local 版本（v1/v6），timeLowFirst 默认 true */
    public exclave static func timeBasedLocal(timeLowFirst!: Bool = true): UUID @local!
    /**
     * version 3
     */
    public static func md5(value: String): UUID
    /**
     * 用随机字节数组创建基于md5的UUID
     */
    public static func randomMd5(bytes!: Int64 = 16): UUID
    /**
     * 用指定字节数组创建基于md5的UUID
     */
    public static func md5(value: Array<Byte>): UUID
    /**
     * version 3（RFC 4122bis 5.3）：MD5(nameSpace ‖ name)
     */
    public static func md5(nameSpace: UUID, name: String): UUID
    public static func md5(nameSpace: UUID, name: Array<Byte>): UUID
    /** local 版本（version 3）：命名空间与名字都在 local 区域内 */
    public exclave static func md5(nameSpace: UUID @local!, name: String @local!): UUID @local!
    public exclave static func md5Local(nameSpace: UUID @local!, name: Array<Byte> @local!): UUID @local!
    /**
     * version 4
     */
    public static func random(): UUID
    public exclave static func randomLocal(): UUID @local!
    /**
     * version 5
     */
    public static func sha1(value: String): UUID
    /**
     * 用随机字节数组创建基于sha1的UUID
     */
    public static func randomSha1(bytes!: Int64 = 20): UUID
    public exclave static func randomSha1Local(bytes!: Int64 = 20): UUID @local!
    /**
     * 用指定字节数组创建基于sha1的UUID
     */
    public static func sha1(value: Array<Byte>): UUID
    /**
     * version 5（RFC 4122bis 5.5）：SHA1(nameSpace ‖ name)，取最左 128 位
     */
    public static func sha1(nameSpace: UUID, name: String): UUID
    public static func sha1(nameSpace: UUID, name: Array<Byte>): UUID
    /** local 版本（version 5）：命名空间与名字都在 local 区域内 */
    public exclave static func sha1(nameSpace: UUID @local!, name: String @local!): UUID @local!
    public exclave static func sha1Local(nameSpace: UUID @local!, name: Array<Byte> @local!): UUID @local!
    /**
     * version 7 基于UNIX时间戳的UUID
     */
    public static func unixTimeBased(): UUID
    public exclave static func unixTimeBasedLocal(): UUID @local!
    /**
     * version 8
     */
    public static func custom(values: Array<Byte>): UUID
    public exclave static func customLocal(values: Array<Byte> @local!): UUID @local!
}

public class TimeBasedUUIDBuilder <: Resource {
    public func isClosed(): Bool
    public func close(): Unit
    /**注册序列号生成器*/
    public func registerSequenceGenerator(generator: (Int64) -> UInt16)
    /**注册文件序列号生成器*/
    public func registerFileSequenceGenerator(): This
    /**使用原子整型注册一个序列号生成器*/
    public func registerSequenceGenerator(): This
    /**随机序列号生成器*/
    public prop randomSeq: TimeBasedUUIDBuilder
    /**顺序序列号生成器*/
    public prop serialSeq: TimeBasedUUIDBuilder
    /**Linux uid */
    public func UID(uid: UInt32): TimeBasedUUIDBuilder
    /**Linux gid*/
    public func GID(gid: UInt32): TimeBasedUUIDBuilder
    /**使用eth0*/
    @When[os == 'Linux']
    public func eth0()
    /**使用指定名称的网卡地址*/
    @When[os == 'Linux']
    public func etherName(name: String): UUID
    /**使用指定的网卡地址*/
    public func ether(ether: String): UUID
    public func node(node: Int64): UUID
    public func node(node: UInt64): UUID
    public func randomNode(): UUID
    public func node(node: Array<Byte>): UUID
    /**使用高位时间戳*/
    public func timeHighFirst(timestamp: Int64): (Int64) -> Byte
}

public class TimestampSequenceBuilder <: Resource {
    public func isClosed(): Bool
    public func close(): Unit
    /**注册序列号生成器*/
    public func registerSequenceGenerator(generator: (Int64) -> UInt16)
    /**注册文件序列号生成器*/
    public func registerFileSequenceGenerator(): This
    /**使用原子整型注册一个序列号生成器*/
    public func registerSequenceGenerator(): This
}

```

说明：

- `UUID` 实现 `f_base.LocalComparable<UUID>`：`==` / `!=` / `compare` 不再由 `UUID` 显式实现，由 `LocalComparable` 的默认实现转调 `localCompare`（按 16 字节字典序）；名字带 `Local` 的函数、`toLocal`、local 构造以及 `parse` / `tryParse` / `md5` / `sha1` 的 `@local!` 重载供 local mode 上下文在 local 区域内构造结果。
- 各版本位布局与 `v3` / `v5` 命名空间算法对齐 RFC 4122bis：`md5(nameSpace, name)` 对 `nameSpace ‖ name` 取 MD5 后打版本 3 与 variant，`sha1(nameSpace, name)` 对 `nameSpace ‖ name` 取 SHA1 后取最左 128 位并打版本 5 与 variant；`NAMESPACE_DNS` / `NAMESPACE_URL` / `NAMESPACE_OID` / `NAMESPACE_X500` 是 RFC 4122bis 附录 B.2 的预定义命名空间。
- `timestamp` / `timestampNanos` 只对带时间戳的版本（v1/v6/v7）可用；v1/v6 按 1582-10-15 起的 100ns 计数减去 Gregorian 偏移再换算，v7 由 48 位 Unix 毫秒换算，避免 Int64 溢出。
- `parse` 失败抛 `IllegalArgumentException`，`tryParse` 失败返回 `None`；解析要求 variant 为 RFC 4122（高两位 `10`）。

## 单位换算

```cj
/**把"123KB"、"24M"这类带单位的字符串转成字节数；格式不匹配时抛异常（内部getOrThrow）*/
public func computeBytes(size: String): Option<Int64>
/**把数值按指定单位转成字节数；单位不识别时抛IllegalArgumentException*/
public func computeBytes(n: Int64, unit: String): Option<Int64>
```

支持的单位（不区分大小写，可带尾字母B）：`b`、`k/kb`、`m/mb`、`g/gb`、`t/tb`、`p/pb`、`e/eb`、`z/zb`、`y/yb`，按1024进制换算。

## 树结构转换

```cj
/**树节点契约：提供子节点列表与addChild*/
public interface TreeNode<ID, T> where ID <: Hashable & Equatable<ID>, T <: Object & TreeNode<ID, T> {
    prop children: ArrayList<T>
    func addChild(child: T): Unit
}
```

`TreeNode.transform`把「父ID + 自身ID」的扁平集合装配成树（`emptyId`表示根节点；`ignoreDuplicate = false`时重复ID会抛`IllegalArgumentException`），有「只传transferFn」「只传ignoreDuplicate」等多个重载。

## 配套类型与异常

- 文本模板配套：`TextTemplateKey`、`TextTemplateObject`、`ObjectTextTemplateArgs`、`SimpleDataObjectTextTemplateArgs`（`src/TextTemplate.cj`）。
- UUID配套：`SequenceResource`（`src/uuid.cj`）。
- 异常族（`src/exception/`）：`UUIDException`、`TextTemplateException`、`IdException`、`HashException`、`GeoHashException`。

## 密钥交换协议

```cj
/**
 * 1.      Alice和Bob先对p 和g达成一致，而且公开出来。Eve也就知道它们的值了。
 *
 * 2.      Alice取一个私密的整数a，不让任何人知道，发给Bob 计算结果：A=(g pow a) mod p. Eve 也看到了A的值。
 *
 * 3.      类似,Bob 取一私密的整数b,发给Alice计算结果B=(g pow b) mod p.同样Eve也会看见传递的B是什么。
 *
 * 4.      Alice 计算出S=(B pow a) mod p=((g pow b) pow a) mod p=(g pow (a*b)) mod p.
 *
 * 5.      Bob 也能计算出S=(A pow b) mod p=((g pow a) pow b) mod p=(g pow (a*b)) mod p.
 *
 * 6.      Alice 和 Bob 现在就拥有了一个共用的密钥S.
 *
 * 7.      虽然Eve看见了p,g, A and B, 但是鉴于计算离散对数的困难性，她无法知道a和b 的具体值。所以Eve就无从知晓密钥S 是什么了。
 * 永远是alice发起密钥交换请求
 * let alice = DiffieHellmanKeyExchangerClient();
 * let semi=alice.semi(16);
 * //alice将semi发送给bob
 *
 * //bob接收到请求
 * let bob = DiffieHellmanKeyExchangerServer();
 * let bobKey = bob.key(A,p);//bob保存key，不对外公开
 * let B=bob.finish(g,p);//bob将B作为响应返回给alice
 *
 * //alice接收到响应
 * let aliceKey=alice.key(B,p);//alice保存key，不对外公开
 */
public struct Semi {
    public Semi(public let g: Array<Byte>, public let p: Array<Byte>, public let A: BigInt) {}
}

public class DiffieHellmanKeyExchangerClient <: DiffieHellmanKeyExchanger {
    public func semi(gBytes!: Int32 = 16, pBytes!: Int32 = 16) 
}

public class DiffieHellmanKeyExchangerServer <: DiffieHellmanKeyExchanger {
    public func key(m: Array<Byte>, p: Array<Byte>): String 
    /**
     * Bob 必须首先执行Bob.key
     * @param g
     * @param p
     * @return B
     */
    public func finish(g: Array<Byte>, p: Array<Byte>): BigInt 
}

abstract sealed class DiffieHellmanKeyExchanger {
    public open func key(m: Array<Byte>, p: Array<Byte>): String 

    public static func randomByteLen(): Int32 
}

```

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`Crc16`（class）、`Crc32`（class）、`Crc64`（class）、`public class IsUUID <: Validator`、`public func crc32Finish(crc: UInt32): UInt32`、`public func crc32Init(): UInt32`、`public func crc32Update(crc: UInt32, data: Array<Byte>): UInt32`、`millerRabin`（func）、`qpow`（func）
- `Crc16`：`all`（let）、`arc`（let）、`buypass`（let）、`ccittFalse`（let）、`cdma2000`（let）、`checkValue`（let）、`cms`（let）、`func compute(data: Array<Byte>): UInt16`、`dectR`（let）、`dectX`（let）、`dnp`（let）、`en13757`（let）、`genibus`（let）、`gsm`（let）、`func initRegister(): UInt16`、`kermit`（let）、`maximDow`（let）、`mcrf4xx`（let）、`modbus`（let）、`profibus`（let）、`riello`（let）、`spiFujitsu`（let）、`t10Dif`（let）、`teledisk`（let）、`tms37157`（let）、`func update(crc: UInt16, data: Array<Byte>): UInt16`、`usb`（let）、`x25`（let）、`xmodem`（let）
- `Crc32`：`all`（let）、`autosar`（let）、`base91D`（let）、`bzip2`（let）、`checkValue`（let）、`func compute(data: Array<Byte>): UInt32`、`crc32c`（let）、`func initRegister(): UInt32`、`isoHdlc`（let）、`jamcrc`（let）、`koopman`（let）、`mpeg2`（let）、`posix`（let）、`q`（let）、`func update(crc: UInt32, data: Array<Byte>): UInt32`、`xfer`（let）
- `Crc64`：`all`（let）、`checkValue`（let）、`func compute(data: Array<Byte>): UInt64`、`ecma182`（let）、`func initRegister(): UInt64`、`iso`（let）、`jones`（let）、`redis`（let）、`func update(crc: UInt64, data: Array<Byte>): UInt64`、`we`（let）、`xz`（let）
- `IsUUID`：`prop description: String`、`func validate(value: ?String): Bool`
- `PathPattern`：`dataByPrefix`（func）、`func extractDataParsableVariableInPath<T>(path: String, name: String): Option<T> where T <: DataParsable<T>`、`func extractParsableVariableInPath<T>(path: String, name: String): Option<T> where T <: Parsable<T>`、`func extractTimeVariableInPath(path: String, name: String, format: String): Option<DateTime>`、`func extractVariablesInPath(path: String): Map<String, String>`、`matches`（func）、`func matchesPrefix(path: String): Bool`
- 模块级：`Fnv`（class）、`Fnv32`（class）、`Fnv64`（class）、`Fnv128`（class）、`Fnv256`（class）、`Fnv1024`（class）、`FnvHasher`（class）、`FnvVariant`（enum）、`FnvWidth`（enum）
- `FnvHasher`：`reset`（func）
- `FnvWidth`：`prop bits`、`prop words`
