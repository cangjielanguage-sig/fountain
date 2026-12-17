# f_http


## STDX依赖

配置环境变量：`export CANGJIE_STDX_DYNAMIC_PATH=/path/to/dynamic_stdx`

### 配置
```bash
#multipart缓冲区的一半大小，默认是2048字节
export http_halfBufferSize=2048
#上传文件的临时保存路径，此例子是默认路径
export http_uploadDir=/tmp/fountain/upload
```

### `MediaType`
```cj
/**
 * 各种数据格式的父类型
 * 可以继承此类实现自定义数据格式
 */
public abstract class MediaType <: ToString & Hashable & Equatable<MediaType> {
    /**
     * @param mediaType 格式类型的名称
     */
    public MediaType(public let mediaType: String) 
    public open func toString(): String 
    public open func hashCode(): Int64 
    /**
     * 用格式名称得到一个新的MediaType实例。
     * 有些数据格式会有不同的字符集定义，比如文本格式；或有不同的参数，比如multipart/form-data，有boundary。
     * 因此需要使用此函数基于当前实例创建新的MediaType
     */
    public func make(mediaType: String): MediaType
    public open operator func ==(other: MediaType): Bool 
    /**
     * 泛型约束是fountain::f_data.DataFields<T>，此函数会将参数转为字节数组。
     * 通常做法是调用data.toData()，得到fountain::f_data.Data实例，再调用本类的fromData(data: Data)转成字节数组
     */
    public func fromDataFields<T>(data: T): Array<Byte> where T <: DataFields<T> 
    /**
     * 可从Data实例获得数据，将数据转成MediaType表示的数据格式，最后再转换成字节数组。
     * 比如JsonValue.tryFromData(data)可以将Data实例转成JsonValue。
     */
    public open func fromData(data: Data): Array<Byte>
    /**
     * 一般是将字节数组转成MediaType表示的数据格式，再转换成Data实例
     * 比如可以先按照当前MediaType指定的字符集把字节数组转成字节串，
     * 最后调用JsonValue.fromStr(jsonStr).toData()即可把json字符串转成Data实例
     */
    public open func toData(data: Array<Byte>): Data
    /**
     * 从InputStream读取字节并转成Data数据
     */
    public open func toData(input: InputStream): Data 
    /**
     * 将字符串转成MediaType表示的数据格式，再转成Data实例
     */
    public open func toData(data: String): Data 
    /**
     * 用将Data实例调用T.fromData(data)即可将data实例转成泛型类型
     */
    public func toDataFields<T>(data: Data): T where T <: DataFields<T> {
        (T.fromData(data) as T).getOrThrow{MediaTypeException(data.toString())}
    }
    public func toDataFields<T>(data: Array<Byte>): T where T <: DataFields<T> {
        toDataFields<T>(toData(data))
    }
    public func toDataFields<T>(input: InputStream): T where T <: DataFields<T> {
        toDataFields<T>(toData(input))
    }
    public func toDataFields<T>(data: String): T where T <: DataFields<T> {
        toDataFields<T>(toData(data))
    }
}
```

### `MediaTypes`
```cj
/**
 * 此类维持着所有的MediaType具体实现
 */
public class MediaTypes {
    /**
     * 注册将MediaType实例
     */
    public static func register(mediaType: MediaType): Unit
    /**
     * 用mediaType名称得到MediaType，如果参数表示的数据格式没有注册到MediaTypes会抛出异常
     */
    public static func parse(mediaType: String): MediaType 
    /**
     * 用mediaType名称得到MediaType，如果参数表示的数据格式没有注册到MediaTypes会返回None<MediaType>
     */
    public static func tryParse(mediaType: String): ?MediaType 
}
```

`MediaType` 实现类通过 `@Bean` / `@BeanMeta`（含 `scope: BeanScope.prototype`）注册到 `f_bean` 后，会被 `MediaTypes` 自动发现。`parse` / `tryParse` 每次调用都会从 `f_bean` 获得 `MediaType` 实例：singleton 每次得到同一个实例，prototype 每次得到新实例。

对于 prototype 的 `MediaType`，如果有需要释放的资源，务必确保以下两点，否则会导致资源泄漏：

1. 每次调用 `fromData(data: Data)` 或 `toData(data: Array<Byte>)` 这两个函数返回前务必释放资源。
2. 调用它们的 `make` 函数返回的新实例务必与旧实例共享相同的资源。

### `MultipartFileBuilder`
```cj
/**
 * multipart/form-data数据段的构造器，对应一个Content-Disposition和相应的数据
 */
public class MultipartFileBuilder {
    /**
     * 本段数据的名称
     */
    public func name(name: String): This 
    /**
     * 本段数据的值
     */
    public func value(content: Array<Byte>): This 
    /**
     * 本段数据的值，将参数转成UTF8字节数组
     */
    public func value<T>(content: T): This where T <: ToString 
    /**
     * 本段数据是一个文件
     */
    public func file(file: File): This 
    /**
     * 本段数据来自一个InputStream，并用其它参数构造Content-Disposition。
     * @param fileName 文件名
     * @param content 数据输入流
     * @param size 本数据段的大小
     * @param creationDate 本段数据的创建时间
     * @param modificationDate 本段数据的最后修改时间
     */
    public func file(fileName: String, content: InputStream, size!: Int64 = -1, 
                     creationDate!: ?DateTime = None<DateTime>, modificationDate!: ?DateTime = None<DateTime>): This
    /**
     * 构造一个MultipartFile实例，并返回本类内部的数据构造MultipartFormData，
     */
    public func build(): MultipartFormData 
}
```

### ``
```cj
public class MultipartFormData {
    /**
     * 当前multipart/form-data的boundary
     */
    public let boundary = 'FountainBoundary${RandomString().randomLettersNumbers(32)}'
    /**
     * 创建一个新的数据段构造器
     */
    public func newPart(): MultipartFileBuilder 
    /**
     * 将数据转换成字节序列写到参数output
     */
    public func encode(output: OutputStream): Unit
    /**
     * 返回的是MultipartFileInputStream
     */ 
    public func input(): InputStream 
}
```

### `MultipartFileInputStream`
```cj
/**
 * 从本类的实例读取multipart/form-data的数据
 */
public class MultipartFileInputStream <: InputStream {
    public func read(buf: Array<Byte>): Int64
}
```

### 实现的数据格式
- text/plain
- application/json
- multipart/form-data


### 其他公开类型

- 媒体类型实现：`PlainTextMediaType`、`JsonMediaType`（`src/TextMediaType.cj`）、`MultipartMediaType`（`src/MultipartMediaType.cj`）。
- multipart 解析：`MultipartFormDataParser`、`DataMultiparts`、`DataMultipartTuples`、`DataMultipartList`（`src/MultipartFormDataParser.cj`）。
- 头部构造：`ContentDisposition`、`ContentDispositionType`、`ContentDispositionBuilder`。
- 时间格式：`rfc1123`、`parseRfc1123`（`src/rfc.cj`）。
- 配置：`HttpConfig`（`src/HttpConfig.cj`）。

## 安全

```cj
/**
 * 枚举的Any类型实际只能处理String ToString InputStream Array<Byte> f_data.ToData这几种类型，
 * 如果是其它类型将会忽略，转而使用HttpStatus的reasonPhrase作为响应体。
 * OK：当前用户登录状态有效且权限正确。
 * SessionNotFound：未找到当前用户的登录状态，可能是用户未登录，也可能是登录状态已过期。
 * InvalidSession：找到了当前用户的登录状态，但是本次访问传递的登录信息无效。
 * SessionError：检查当前用户登录状态时发生错误，可能是服务器内部错误。
 * PrivilegeError：检查当前用户权限时发生错误，可能是服务器内部错误。
 * NoPrivilege：当前用户没有权限访问该资源。
 * 没有HttpStatus参数的构造器表示响应状态码是200
 */
public enum AuthStatus {
    | OK
    | SessionNotFound(HttpStatus, Any)
    | SessionNotFound(Any)
    | InvalidSession(HttpStatus, Any)
    | InvalidSession(Any)
    | SessionError(HttpStatus, Any)
    | SessionError(Any)
    | PrivilegeError(HttpStatus, Any)
    | PrivilegeError(Any)
    | NoPrivilege(HttpStatus, Any)
    | NoPrivilege(Any)

    public prop isOK: Bool {
        get(){
            match(this){
                case OK => true
                case _ => false
            }
        }
    }
}
/**
 * 这个接口的实现类用fountain.bean.macros.@Bean修饰可以实现登录状态与权限检查。
 * 如果应用项目，登录状态和权限都需要检查，务必在一个类中实现，一次调用就都检查了。
 */
public interface AuthHandler {
    /**
     * 检查当前用户登录状态及权限
     * @param ctx 当前请求上下文
     * @param args 处理当前请求的函数参数
     * @return 当前用户登录状态及权限的检查结果
     */
    func check(param: AuthParam): AuthStatus
}
/**
 * ctx: 当前请求上下文
 * path: 当前请求的controller映射路径，不是请求的路径，是controller函数定义的路径
 * args: 当前请求的参数
 * ignoreAuth: 是否忽略登录检查
 * ignorePrivilege: 是否忽略权限检查
 */
public struct AuthParam {
    public AuthParam(
        public let ctx: HttpContext,
        public let path: String,
        public let args: ArrayList<Any>,
        public let ignoreAuth: Bool,
        public let ignorePrivilege: Bool
    ){}
}
/**
 * 登录检查
 */
public interface UserSessionHandler <: AuthHandler {}
/**
 * 权限检查
 */
public interface PrivilegeHandler <: AuthHandler {}
```



---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`HttpRequestHeaderException`（class）、`MultipartException`（class）、`MultipartFile`（class）、`MultipartMedia`（class）
- `ContentDisposition`：`attachment`（prop）、`empty`（prop）、`formData`（prop）、`getCharset`（func）、`func getCreationDate()`、`getFilename`（func）、`getModificationDate`（func）、`getName`（func）、`func getReadDate()`、`getSize`（func）、`getType`（func）、`inline`（prop）、`isAttachment`（prop）、`isFormData`（prop）、`isInline`（prop）、`func setCharset(charset: Charset): ContentDisposition`、`func setCreationDate(creationDate: DateTime)`、`func setFilename(filename: String): ContentDisposition`、`func setModificationDate(modificationDate: String)`、`func setName(name: String): ContentDisposition`、`func setReadDate(readDate: String)`、`func setSize(size: Int64): ContentDisposition`、`func setType(`type`: ContentDispositionType): ContentDisposition`
- `ContentDispositionBuilder`：`attachment`（prop）、`func creationDate(value: DateTime): ContentDispositionBuilder`、`func filename(value: String): ContentDispositionBuilder`、`prop formData: ContentDispositionBuilder`、`prop inline: ContentDispositionBuilder`、`func modificationDate(value: String): ContentDispositionBuilder`、`func readDate(value: String): ContentDispositionBuilder`、`func size(value: Int64): ContentDispositionBuilder`
- `ContentDispositionType`：`prop isAttachment: Bool`、`prop isFormData: Bool`、`prop isInline: Bool`、`prop isNone: Bool`
- `DataMultipartList`：`add`（func）、`func iterator(): Iterator<Data>`
- `DataMultipartTuples`：`add`（func）、`func iterator(): Iterator<(String, Data)>`
- `JsonMediaType`：`static let instance = JsonMediaType()`
- `MultipartFile`：`func bytes(): Array<Byte>`、`func close(): Unit`、`func copyTo(output: OutputStream): Unit`、`prop empty: Bool`、`prop filename: String`、`func getType(): ContentDispositionType`、`prop isAttachment: Bool`、`func isClosed(): Bool`、`prop isFormData: Bool`、`prop isInline: Bool`、`prop reader: TextReader`、`prop size: Int64`
- `MultipartFormDataParser`：`static func new(ctx: HttpContext)`
- `MultipartMedia`：`let bytes: Array<Byte>`
- `MultipartMediaType`：`static let formData = MultipartMediaType(FORM_DATA)`、`static let mixed = MultipartMediaType(MIXED)`
- `PlainTextMediaType`：`static let instance = PlainTextMediaType()`
- `TextMediaType`：`let charset!: Charset = Charsets.UTF8`
