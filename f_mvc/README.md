# f_mvc


## STDX依赖

配置环境变量：`export CANGJIE_STDX_DYNAMIC_PATH=/path/to/dynamic_stdx`


## 配置

```bash
    export mvc_port=8080 # 这一行可以没有，默认就是8080
    export mvc_overallElapsedSwitch=true # 生产环境建议改为false，默认是false
    export mvc_internalServerErrorMessageKind=BEAN # 业务逻辑出异常时的响应消息来源
    export mvc_internalServerErrorMessage=NameOf500Handler # 业务逻辑出异常时的消息
    
    # 以下配置如果不指定都按照stdx.net.http的默认值
    export mvc_readTimeout=500ms # 按照Duration toString()的格式指定请求读超时
    export mvc_readHeaderTimeout=500ms # 按照Duration toString()的格式指定请求头读超时
    export mvc_writeTimeout=500ms # 按照Duration toString()的格式指定响应写超时
    export mvc_keepAliveTimeout=500s # 按照Duration toString()的格式指定keepalive超时
    export mvc_maxRequestHeaderSize=102400 # 请求头最大字节数
    export mvc_maxRequestBodySize=67108864 # 请求体最大字节数，不指定就是stdx.net.http的默认值2MB

    # 以下配置stdx.net.http没有默认值，不过MVC指定了默认值
    export mvc_downloadBufferSize=4096 # 下载文件缓冲区大小，默认是4096
    export mvc_accessControlAllowOrigin='*' # 指定响应头Access-Control-Allow-Origin，默认就是* 
    export mvc_accessControlAllowHeaders='*' # 指定响应头Access-Control-Allow-Headers，默认就是*
    export mvc_accessControlMaxAge=0 # 指定响应头Access-Control-Max-Age，默认是0

    # 监听地址与调试开关
    export mvc_host=0.0.0.0 # 监听地址，默认是0.0.0.0
    export mvc_debugging=false # 调试开关，默认false
    
    # HTTP/2 参数，不指定都按stdx.net.http的默认值
    export mvc_headerTableSize=4096
    export mvc_maxConcurrentSteams=100 # 注意：键名里的Steams是源码拼写
    export mvc_initialWindowSize=65535
    export mvc_maxFrameSize=16384
    export mvc_maxHeaderListSize=16384
    
    # 静态资源根目录
    export mvc_staticResourceRoot=/path/to/static
    
    # 业务线程池：三个键必须同时指定才会生效
    export mvc_servicePoolCapacity=64
    export mvc_servicePoolQueueCapacity=1024
    export mvc_servicePoolPreheat=8
    
    # TLS：mvc_tlsPath 是「证书文件|私钥文件」，两段用|分隔
    export mvc_tlsPath=/path/to/cert.pem|/path/to/key.pem
    export mvc_tlsVerifyMode=trustAll # trustAll（也接受trust_all/trust-all）| 其它取值走stdx的默认校验 | customCA | customVerify
    export mvc_tlsVerifyPem=/path/to/ca.pem # 仅verifyMode=customCA时使用
    export mvc_tlsVerifyBean=myVerifier # 仅verifyMode=customVerify时使用，值是实现CertificateVerifier的bean名
    export mvc_tlsSupportedAlpnProtocols=h2|http/1.1 # 多个协议用|分隔
```

### mvc_internalServerErrorMessageKind 的取值
- BEAN 表示错误响应来自`fountain::f_bean`管理的bean，此时mvc_internalServerErrorMessage的值是bean的名称。这个bean的类型需要实现以下接口
```cj
package fountain::f_mvc
public interface ErrorHttpRequestHandler {
    /**
     * @param ctx 当前http访问的stdx.net.http.HttpContext实例
     * @param e 处理当前http访问时发生的异常
     * @return HttpStatus是本次异常响应的http status，
     *         HttpStatus类型是fountain::f_mvc.HttpStatus，默认是HttpStatus.INTERNAL_SERVER_ERROR
     *         Any是本次异常响应体，实际返回的类型有以下可选项
     *           - String 响应体就是这个字符串
     *           - ToString 响应体是这个对象调用toString()返回的字符串
     *           - InputStream 响应体是从这个输入流读到的数据
     *           - Array<Byte> 响应体是这个字节数组
     *           - fountain::f_data.ToData 响应体会按照Accept请求头指定的类型将对象转换成字节数组，将转换结果作为响应体。
     *                 如果Accept指定了多个响应体格式，会按照Accept每个数据格式的q值以在Accept中出现的顺序排序，取第一个格式作为响应体格式 
     */
    func handle(ctx: HttpContext, e: ?Exception): (HttpStatus, Any)
}
```
- TEXT mvc_internalServerErrorMessage的值就是响应体的数据
- BASE64BINARY mvc_internalServerErrorMessage的值应该是一段BASE64文本，将这段文本转换成的字节数组作为响应体数据


## 声明controller

```cj
import fountain::f_mvc.*
import fountain::f_mvc.macros.*

//@Controller宏除了将controller公共实例函数函数注册到mvc，还会执行IOC @Bean宏展开，同时支持属性宏和非属性宏。
//@Controller属性宏的属性可以作为@Bean宏的属性
//如果需要为controller函数织入切面，可以使用@WeavedController修饰controller类
//@WeavedController除了拥有@Controller的完整功能，还会执行切点宏@Pointcut展开，织入规则由切面开发者自己定义
@Controller
public class HelloworldController {
    //只有被Mapping结尾的注解修饰的公共实例函数才会注册到MVC
    //path 是http请求路径
    //produces 是响应体格式
    //consumes 是请求体格式
    @GetMapping[path:"/helloworld", produces:'text/plain', consumes:'application/x-www-form-urlencoded']
    public func helloworld(): String {
        return "helloworld"
    }
}
```

### `@Controller` 宏

`@Controller` 把一个 **class** 声明为控制器，展开结果 = `@Bean`（IOC 注册）+ 为每个"Mapping 结尾注解修饰的公共实例函数"生成注册代码：

- **只能修饰 class**；控制器类里**只允许**出现 Mapping 结尾注解修饰的公共实例函数——出现其它公共函数、或请求处理函数用了宏不支持的参数类型，都会在宏展开时**编译报错**。
- 两种写法都支持：`@Controller` 与 `@Controller[名字]`；后者会把属性原样传给展开出来的 `@Bean`（即 `@Bean[名字]`），属性含义见 `f_bean` 的 `@Bean`。
- 请求处理函数的参数只能是：实现了 `fountain.data.DataFields<T>` 的类型（`String` / `Duration` / `DateTime` 等基本类型已实现，`@DataAssist[fields]` 标注的类也算），以及 `HttpContext` / `HttpHeaders` / `HttpRequest` / `HttpResponseBuilder`。
- 每个注册函数生成的处理流程：按**参数名**从请求里提取参数（取不到时用函数默认值，没有默认值则是 `None<类型>`）→ 登录状态 / 权限检查（`RequestMeta.checkAuth`，见「安全注解」与「登录状态与权限检查」）→ 调用控制器函数 → 按返回类型写响应（`JsonValue` / `InputStream` / `Array<Byte>` / `ToData` / `Redirect` / `FileDownloadMeta` 各有对应写法，`Unit` 表示函数已自行响应，其余类型回 `406`（`MultiRequestMethodHandler.NOT_ACCEPTABLE`））→ 记访问日志（含本次耗时）。
- 需要给控制器函数织入切面时用 **`@WeavedController`**：除拥有 `@Controller` 的完整功能外，还会展开切点宏 `@Pointcut`（织入规则由切面开发者定义），同样支持属性写法。

### controller函数注解
此类注解名称都是Mapping结尾，并且都有一样的初始化参数，初始化参数定义如下：
- path 请求路径，支持{}包含的路径参数，比如/api/user/{id}这个路径就定义了一个名为id的路径参数
- produces 响应体格式，可以用|分割多个响应体格式，默认是application/json
- consumes 请求体格式，可以用|分割多个请求体格式，默认是application/json
- params 表单参数符合本参数指定的规则可用本函数处理相应的http访问
- headers 请求头符合本参数指定的规则可用本函数处理相应的http访问

#### params和headers的规则定义
- rule1 & rule2 左右两个规则需要都满足，整个规则才满足
- rule1 | rule2 左右两个规则满足一个，整个规则就能满足
- !rule 对右面的规则取反
- (rules) 将规则包含起来，通常用它改变& | ! 规则的计算顺序
- contains('a', 'b', 'c',...) 表示表单参数或请求头名称需要包含括号内指定的参数名或请求头名
- subset('a', 'b', 'c',...)表示表单参数或请求头名是括号内指定字符串的子集
- eg. 对于表单参数，a.contains('1', '2') & (b.subset('s', 'd') | 'orderTime' | goodsId) 这个规则表示当前访问的表单参数a的值需要同时包含'1'和'2'，而且要么表单参数b的值必须是('s', 'd')的子集，要么表单参数包含参数名orderTime，要么包含表单参数名goodsId
- eg. 对于请求头也适用一样的规则 

#### Mapping的声明
只能修饰controller类的公共实例函数，修饰其它函数无效
- `@GetMapping` 请求方法GET
- `@PostMapping` 请求方法POST
- `@PutMapping` 请求方法PUT
- `@DeleteMapping` 请求方法DELETE
- `@PatchMapping` 请求方法PATCH


## 数据格式（`MediaType`）

`f_mvc` 复用 `f_http` 的 `MediaType` / `MediaTypes`：controller 的 `produces` / `consumes`、`@RequestBody` 请求体解析、`ToData` 响应体格式协商以及 WebSocket 帧数据转换都通过 `MediaTypes.parse` / `tryParse` 获取 `MediaType`。

`MediaTypes` 每次调用都会从 `f_bean` 获得 `MediaType` 实例。对于 prototype 的 `MediaType`，如果有需要释放的资源，务必确保以下两点，否则会导致资源泄漏：

1. 每次调用 `fromData(data: Data)` 或 `toData(data: Array<Byte>)` 这两个函数返回前务必释放资源。
2. 调用它们的 `make` 函数返回的新实例务必与旧实例共享相同的资源。

完整说明见 `f_http` 的 README。


## 安全注解

只能修饰controller类的公共实例函数，修饰其它函数无效
- `@IgnoreAuth` 忽略登录状态检查
- `@IgnorePrivilege` 忽略权限检查
- `@IgnoreSecurity` 同时忽略登录状态和权限检查


## 登录状态与权限检查（`AuthHandler`）

实现 `AuthHandler` 并用 `fountain::f_bean` 的 `@Bean` 注册，MVC 就会在每个请求**调用控制器函数之前**做登录状态 / 权限检查：`OK` 才继续调用，其它取值直接写响应、**不再调用**控制器函数。

```cj
/**
 * 登录状态与权限检查接口：实现类用 @Bean 修饰即可生效。
 * 登录状态与权限都要检查时，最好在同一个类里一次做完（一次调用即可）。
 */
public interface AuthHandler {
    /**
     * 检查当前用户登录状态及权限
     * @param param 请求上下文、命中的控制器映射路径、已提取的参数、两个忽略标记
     * @return 检查结果
     */
    func check(param: AuthParam): AuthStatus
}
/** 只做登录检查的接口（<: AuthHandler，登录状态和权限分别实现时用它） */
public interface UserSessionHandler <: AuthHandler {}
/** 只做权限检查的接口（<: AuthHandler，登录状态和权限分别实现时用它） */
public interface PrivilegeHandler <: AuthHandler {}

/** 检查入参 */
public struct AuthParam {
    public AuthParam(
        public let ctx: HttpContext,        // 当前请求上下文
        public let path: String,            // 命中的 controller 映射路径（控制器函数上定义的路径，不是请求 URL）
        public let args: ArrayList<Any>,    // 本次调用已提取出的参数
        public let ignoreAuth: Bool,        // 是否忽略登录检查（@IgnoreAuth / @IgnoreSecurity）
        public let ignorePrivilege: Bool    // 是否忽略权限检查（@IgnorePrivilege / @IgnoreSecurity）
    ){}
}
```

**注册了多个实现类时的选择规则**：存在**直接**实现 `AuthHandler` 的实现类时只用它（一切判断交给它，两个忽略标记从 `AuthParam` 里读）；否则分别取一个 `UserSessionHandler` 与一个 `PrivilegeHandler`，先做登录检查、通过后再做权限检查。两个忽略标记会原样传给实现类，由实现类决定如何对待。

### `AuthStatus`

检查结果，共 6 类取值；`prop isOK: Bool` 仅在 `OK` 时为 `true`：

| 取值 | 含义 |
|---|---|
| `OK` | 当前用户登录状态有效且权限正确 |
| `SessionNotFound(HttpStatus, Any)` / `SessionNotFound(Any)` | 未找到当前用户的登录状态（未登录，或登录状态已过期） |
| `InvalidSession(HttpStatus, Any)` / `InvalidSession(Any)` | 找到了登录状态，但本次访问携带的登录信息无效 |
| `SessionError(HttpStatus, Any)` / `SessionError(Any)` | 检查登录状态时发生错误（可能是服务器内部错误） |
| `PrivilegeError(HttpStatus, Any)` / `PrivilegeError(Any)` | 检查权限时发生错误（可能是服务器内部错误） |
| `NoPrivilege(HttpStatus, Any)` / `NoPrivilege(Any)` | 当前用户没有权限访问该资源 |

- **状态码**：带 `HttpStatus` 的构造器用它作为响应状态码；不带 `HttpStatus` 的构造器表示状态码 **200**。
- **响应体**：取第二个参数（`Any`），实际只支持 `String` / `ToString` / `InputStream` / `Array<Byte>` / `f_data.ToData` 这几种类型；其它类型会被忽略，改用上述 `HttpStatus` 的 `reasonPhrase` 作为响应体。

## 获取当前请求上下文（`CurrentHttpContext`）

```cj
public struct CurrentHttpContext {
    //服务器处理 http 访问时，返回当前线程正在处理的 HttpContext；不在请求处理线程里取值会抛异常
    public static prop instance: HttpContext
}
```

- **时机**：MVC 在进入控制器函数之前把它设到当前线程上；请求出口统一清理——HTTP 闭包、404/静态资源的轻量 handler、WebSocket 闭包三条出口共用同一段清理代码，不会把请求级状态留给同线程的下一个请求。
- **线程口径**：它存在**当前线程**上，控制器函数及其同步调用链里可以取用；自己 `spawn` 出来的线程里取不到（会抛异常），这种情况要把 `HttpContext` 当参数传过去。
- **例子**：`fountain::f_mvc.FileDownload` 就在构造时取 `CurrentHttpContext.instance`，再用 `ctx.responseBuilder` 写响应。

## 重定向

```cj
/**
 * controller函数返回Redirect实例，MVC会按照Redirect的实例执行重定向
 */
public struct Redirect {
    private Redirect(
        public let status: HttpStatus,
        public let location: String
    ) {}
    /**
     * 302
     */
    public static func found(location: String): Redirect
    /**
     * retain是false，301；否则是308
     */
    public static func permanently(location: String, retain!: Bool = false): Redirect
    /**
     * retain是false, 302; 否则是307
     */
    public static func temporarily(location: String, retain!: Bool = false): Redirect
}
```


## `HttpStatus`

```cj
public class HttpStatus <: ToString & Equatable<HttpStatus> {
    // 1xx Informational

    /**
     * 100 Continue.
     * https://tools.ietf.org/html/rfc7231#section-6.2.1
     * HTTP/1.1: Semantics and Content, section 6.2.1
     */
    public static let CONTINUE = HttpStatus(
        HttpStatusCode.STATUS_CONTINUE,
        Series.INFORMATIONAL,
        "Continue"
    )

    /**
     * 101 Switching Protocols.
     * https://tools.ietf.org/html/rfc7231#section-6.2.2
     * HTTP/1.1: Semantics and Content, section 6.2.2
     */
    public static let SWITCHING_PROTOCOLS = HttpStatus(
        HttpStatusCode.STATUS_SWITCHING_PROTOCOLS,
        Series.INFORMATIONAL,
        "Switching Protocols"
    )

    /**
     * 102 Processing.
     * https://tools.ietf.org/html/rfc2518#section-10.1
     * WebDAV
     */
    public static let PROCESSING = HttpStatus(
        HttpStatusCode.STATUS_PROCESSING,
        Series.INFORMATIONAL,
        "Processing"
    )

    /**
     * 103 Checkpoint.
     * https://code.google.com/p/gears/wiki/ResumableHttpRequestsProposal
     * A proposal for supporting
     * resumable POST/PUT HTTP requests in HTTP/1.0
     */
    public static let CHECKPOINT = HttpStatus(
        HttpStatusCode.STATUS_EARLY_HINTS,
        Series.INFORMATIONAL,
        "Checkpoint"
    )
    public static let EARLY_HINTS = HttpStatus(
        HttpStatusCode.STATUS_EARLY_HINTS,
        Series.INFORMATIONAL,
        "Early Hints"
    )

    // 2xx Success

    /**
     * 200 OK.
     * https://tools.ietf.org/html/rfc7231#section-6.3.1
     * HTTP/1.1: Semantics and Content, section 6.3.1
     */
    public static let OK = HttpStatus(
        HttpStatusCode.STATUS_OK,
        Series.SUCCESSFUL,
        "OK"
    )

    /**
     * 201 Created.
     * https://tools.ietf.org/html/rfc7231#section-6.3.2
     * HTTP/1.1: Semantics and Content, section 6.3.2
     */
    public static let CREATED = HttpStatus(
        HttpStatusCode.STATUS_CREATED,
        Series.SUCCESSFUL,
        "Created"
    )

    /**
     * 202 Accepted.
     * https://tools.ietf.org/html/rfc7231#section-6.3.3
     * HTTP/1.1: Semantics and Content, section 6.3.3
     */
    public static let ACCEPTED = HttpStatus(
        HttpStatusCode.STATUS_ACCEPTED,
        Series.SUCCESSFUL,
        "Accepted"
    )

    /**
     * 203 Non-Authoritative Information.
     * https://tools.ietf.org/html/rfc7231#section-6.3.4
     * HTTP/1.1: Semantics and Content, section 6.3.4
     */
    public static let NON_AUTHORITATIVE_INFORMATION = HttpStatus(
        HttpStatusCode.STATUS_NON_AUTHORITATIVE_INFO,
        Series.SUCCESSFUL,
        "Non-Authoritative Information"
    )

    /**
     * 204 No Content.
     * https://tools.ietf.org/html/rfc7231#section-6.3.5
     * HTTP/1.1: Semantics and Content, section 6.3.5
     */
    public static let NO_CONTENT = HttpStatus(
        HttpStatusCode.STATUS_NO_CONTENT,
        Series.SUCCESSFUL,
        "No Content"
    )

    /**
     * 205 Reset Content.
     * https://tools.ietf.org/html/rfc7231#section-6.3.6
     * HTTP/1.1: Semantics and Content, section 6.3.6
     */
    public static let RESET_CONTENT = HttpStatus(
        HttpStatusCode.STATUS_RESET_CONTENT,
        Series.SUCCESSFUL,
        "Reset Content"
    )

    /**
     * 206 Partial Content.
     * https://tools.ietf.org/html/rfc7233#section-4.1
     * HTTP/1.1: Range Requests, section 4.1
     */
    public static let PARTIAL_CONTENT = HttpStatus(
        HttpStatusCode.STATUS_PARTIAL_CONTENT,
        Series.SUCCESSFUL,
        "Partial Content"
    )

    /**
     * 207 Multi-Status.
     * https://tools.ietf.org/html/rfc4918#section-13
     * WebDAV
     */
    public static let MULTI_STATUS = HttpStatus(
        HttpStatusCode.STATUS_MULTI_STATUS,
        Series.SUCCESSFUL,
        "Multi-Status"
    )

    /**
     * 208 Already Reported.
     * https://tools.ietf.org/html/rfc5842#section-7.1
     * WebDAV Binding Extensions
     */
    public static let ALREADY_REPORTED = HttpStatus(
        HttpStatusCode.STATUS_ALREADY_REPORTED,
        Series.SUCCESSFUL,
        "Already Reported"
    )

    /**
     * 226 IM Used.
     * https://tools.ietf.org/html/rfc3229#section-10.4.1
     * Delta encoding in HTTP
     */
    public static let IM_USED = HttpStatus(
        HttpStatusCode.STATUS_IM_USED,
        Series.SUCCESSFUL,
        "IM Used"
    )

    // 3xx Redirection

    /**
     * 300 Multiple Choices.
     * https://tools.ietf.org/html/rfc7231#section-6.4.1
     * HTTP/1.1: Semantics and Content, section 6.4.1
     */
    public static let MULTIPLE_CHOICES = HttpStatus(
        HttpStatusCode.STATUS_MULTIPLE_CHOICES,
        Series.REDIRECTION,
        "Multiple Choices"
    )

    /**
     * 301 Moved Permanently.
     * https://tools.ietf.org/html/rfc7231#section-6.4.2
     * HTTP/1.1: Semantics and Content, section 6.4.2
     */
    public static let MOVED_PERMANENTLY = HttpStatus(
        HttpStatusCode.STATUS_MOVED_PERMANENTLY,
        Series.REDIRECTION,
        "Moved Permanently"
    )

    /**
     * 302 Found.
     * https://tools.ietf.org/html/rfc7231#section-6.4.3
     * HTTP/1.1: Semantics and Content, section 6.4.3
     */
    public static let FOUND = HttpStatus(
        HttpStatusCode.STATUS_FOUND,
        Series.REDIRECTION,
        "Found"
    )

    /**
     * 302 Moved Temporarily.
     * https://tools.ietf.org/html/rfc1945#section-9.3
     * HTTP/1.0, section 9.3
     * deprecated in favor of FOUND which will be returned from HttpStatus.valueOf = HttpStatus(302)
     */
    public static let MOVED_TEMPORARILY = HttpStatus(
        HttpStatusCode.STATUS_FOUND,
        Series.REDIRECTION,
        "Moved Temporarily"
    )

    /**
     * 303 See Other.
     * https://tools.ietf.org/html/rfc7231#section-6.4.4
     * HTTP/1.1: Semantics and Content, section 6.4.4
     */
    public static let SEE_OTHER = HttpStatus(
        HttpStatusCode.STATUS_SEE_OTHER,
        Series.REDIRECTION,
        "See Other"
    )

    /**
     * 304 Not Modified.
     * https://tools.ietf.org/html/rfc7232#section-4.1
     * HTTP/1.1: Conditional Requests, section 4.1
     */
    public static let NOT_MODIFIED = HttpStatus(
        HttpStatusCode.STATUS_NOT_MODIFIED,
        Series.REDIRECTION,
        "Not Modified"
    )

    /**
     * 305 Use Proxy.
     * https://tools.ietf.org/html/rfc7231#section-6.4.5
     * HTTP/1.1: Semantics and Content, section 6.4.5
     * deprecated due to security concerns regarding in-band configuration of a proxy
     */
    public static let USE_PROXY = HttpStatus(
        HttpStatusCode.STATUS_USE_PROXY,
        Series.REDIRECTION,
        "Use Proxy"
    )

    /**
     * 307 Temporary Redirect.
     * https://tools.ietf.org/html/rfc7231#section-6.4.7
     * HTTP/1.1: Semantics and Content, section 6.4.7
     */
    public static let TEMPORARY_REDIRECT = HttpStatus(
        HttpStatusCode.STATUS_TEMPORARY_REDIRECT,
        Series.REDIRECTION,
        "Temporary Redirect"
    )

    /**
     * 308 Permanent Redirect.
     * https://tools.ietf.org/html/rfc7238
     * RFC 7238
     */
    public static let PERMANENT_REDIRECT = HttpStatus(
        HttpStatusCode.STATUS_PERMANENT_REDIRECT,
        Series.REDIRECTION,
        "Permanent Redirect"
    )

    // --- 4xx Client Error ---

    /**
     * 400 Bad Request.
     * https://tools.ietf.org/html/rfc7231#section-6.5.1
     * HTTP/1.1: Semantics and Content, section 6.5.1
     */
    public static let BAD_REQUEST = HttpStatus(
        HttpStatusCode.STATUS_BAD_REQUEST,
        Series.CLIENT_ERROR,
        "Bad Request"
    )

    /**
     * 401 Unauthorized.
     * https://tools.ietf.org/html/rfc7235#section-3.1
     * HTTP/1.1: Authentication, section 3.1
     */
    public static let UNAUTHORIZED = HttpStatus(
        HttpStatusCode.STATUS_UNAUTHORIZED,
        Series.CLIENT_ERROR,
        "Unauthorized"
    )

    /**
     * 402 Payment Required.
     * https://tools.ietf.org/html/rfc7231#section-6.5.2
     * HTTP/1.1: Semantics and Content, section 6.5.2
     */
    public static let PAYMENT_REQUIRED = HttpStatus(
        HttpStatusCode.STATUS_PAYMENT_REQUIRED,
        Series.CLIENT_ERROR,
        "Payment Required"
    )

    /**
     * 403 Forbidden.
     * https://tools.ietf.org/html/rfc7231#section-6.5.3
     * HTTP/1.1: Semantics and Content, section 6.5.3
     */
    public static let FORBIDDEN = HttpStatus(
        HttpStatusCode.STATUS_FORBIDDEN,
        Series.CLIENT_ERROR,
        "Forbidden"
    )

    /**
     * 404 Not Found.
     * https://tools.ietf.org/html/rfc7231#section-6.5.4
     * HTTP/1.1: Semantics and Content, section 6.5.4
     */
    public static let NOT_FOUND = HttpStatus(
        HttpStatusCode.STATUS_NOT_FOUND,
        Series.CLIENT_ERROR,
        "Not Found"
    )

    /**
     * 405 Method Not Allowed.
     * https://tools.ietf.org/html/rfc7231#section-6.5.5
     * HTTP/1.1: Semantics and Content, section 6.5.5
     */
    public static let METHOD_NOT_ALLOWED = HttpStatus(
        HttpStatusCode.STATUS_METHOD_NOT_ALLOWED,
        Series.CLIENT_ERROR,
        "Method Not Allowed"
    )

    /**
     * 406 Not Acceptable.
     * https://tools.ietf.org/html/rfc7231#section-6.5.6
     * HTTP/1.1: Semantics and Content, section 6.5.6
     */
    public static let NOT_ACCEPTABLE = HttpStatus(
        HttpStatusCode.STATUS_NOT_ACCEPTABLE,
        Series.CLIENT_ERROR,
        "Not Acceptable"
    )

    /**
     * 407 Proxy Authentication Required.
     * https://tools.ietf.org/html/rfc7235#section-3.2
     * HTTP/1.1: Authentication, section 3.2
     */
    public static let PROXY_AUTHENTICATION_REQUIRED = HttpStatus(
        HttpStatusCode.STATUS_PROXY_AUTH_REQUIRED,
        Series.CLIENT_ERROR,
        "Proxy Authentication Required"
    )

    /**
     * 408 Request Timeout.
     * https://tools.ietf.org/html/rfc7231#section-6.5.7
     * HTTP/1.1: Semantics and Content, section 6.5.7
     */
    public static let REQUEST_TIMEOUT = HttpStatus(
        HttpStatusCode.STATUS_REQUEST_TIMEOUT,
        Series.CLIENT_ERROR,
        "Request Timeout"
    )

    /**
     * 409 Conflict.
     * https://tools.ietf.org/html/rfc7231#section-6.5.8
     * HTTP/1.1: Semantics and Content, section 6.5.8
     */
    public static let CONFLICT = HttpStatus(
        HttpStatusCode.STATUS_CONFLICT,
        Series.CLIENT_ERROR,
        "Conflict"
    )

    /**
     * 410 Gone.
     * https://tools.ietf.org/html/rfc7231#section-6.5.9
     *
     *     HTTP/1.1: Semantics and Content, section 6.5.9
     */
    public static let GONE = HttpStatus(
        HttpStatusCode.STATUS_GONE,
        Series.CLIENT_ERROR,
        "Gone"
    )

    /**
     * 411 Length Required.
     * https://tools.ietf.org/html/rfc7231#section-6.5.10
     *
     *     HTTP/1.1: Semantics and Content, section 6.5.10
     */
    public static let LENGTH_REQUIRED = HttpStatus(
        HttpStatusCode.STATUS_LENGTH_REQUIRED,
        Series.CLIENT_ERROR,
        "Length Required"
    )

    /**
     * 412 Precondition failed.
     * https://tools.ietf.org/html/rfc7232#section-4.2
     *
     *     HTTP/1.1: Conditional Requests, section 4.2
     */
    public static let PRECONDITION_FAILED = HttpStatus(
        HttpStatusCode.STATUS_PRECONDITION_FAILED,
        Series.CLIENT_ERROR,
        "Precondition Failed"
    )

    /**
     * 413 Payload Too Large.
     * https://tools.ietf.org/html/rfc7231#section-6.5.11
     *
     *     HTTP/1.1: Semantics and Content, section 6.5.11
     */
    public static let PAYLOAD_TOO_LARGE = HttpStatus(
        HttpStatusCode.STATUS_REQUEST_CONTENT_TOO_LARGE,
        Series.CLIENT_ERROR,
        "Payload Too Large"
    )

    /**
     * 413 Request Entity Too Large.
     * https://tools.ietf.org/html/rfc2616#section-10.4.14
     * HTTP/1.1, section 10.4.14
     * deprecated in favor of PAYLOAD_TOO_LARGE which will be
     * returned from HttpStatus.valueOf = HttpStatus(413)
     */
    public static let REQUEST_ENTITY_TOO_LARGE = HttpStatus(
        HttpStatusCode.STATUS_REQUEST_CONTENT_TOO_LARGE,
        Series.CLIENT_ERROR,
        "Request Entity Too Large"
    )

    /*
     * 414 URI Too Long.
     * https://tools.ietf.org/html/rfc7231#section-6.5.12
     * HTTP/1.1: Semantics and Content, section 6.5.12
     */
    public static let URI_TOO_LONG = HttpStatus(
        HttpStatusCode.STATUS_REQUEST_URI_TOO_LONG,
        Series.CLIENT_ERROR,
        "URI Too Long"
    )

    /**
     * 414 Request-URI Too Long.
     * https://tools.ietf.org/html/rfc2616#section-10.4.15
     * HTTP/1.1, section 10.4.15
     * deprecated in favor of URI_TOO_LONG which will be returned from HttpStatus.valueOf = HttpStatus(414)
     */
    public static let REQUEST_URI_TOO_LONG = HttpStatus(
        HttpStatusCode.STATUS_REQUEST_URI_TOO_LONG,
        Series.CLIENT_ERROR,
        "Request-URI Too Long"
    )

    /**
     * 415 Unsupported Media Type.
     * https://tools.ietf.org/html/rfc7231#section-6.5.13
     * HTTP/1.1: Semantics and Content, section 6.5.13
     */
    public static let UNSUPPORTED_MEDIA_TYPE = HttpStatus(
        HttpStatusCode.STATUS_UNSUPPORTED_MEDIA_TYPE,
        Series.CLIENT_ERROR,
        "Unsupported Media Type"
    )

    /**
     * 416 Requested Range Not Satisfiable.
     * https://tools.ietf.org/html/rfc7233#section-4.4
     * HTTP/1.1: Range Requests, section 4.4
     */
    public static let REQUESTED_RANGE_NOT_SATISFIABLE = HttpStatus(
        HttpStatusCode.STATUS_REQUESTED_RANGE_NOT_SATISFIABLE,
        Series.CLIENT_ERROR,
        "Requested range not satisfiable"
    )

    /**
     * 417 Expectation Failed.
     * https://tools.ietf.org/html/rfc7231#section-6.5.14
     * HTTP/1.1: Semantics and Content, section 6.5.14
     */
    public static let EXPECTATION_FAILED = HttpStatus(
        HttpStatusCode.STATUS_EXPECTATION_FAILED,
        Series.CLIENT_ERROR,
        "Expectation Failed"
    )

    /**
     * 418 I'm a teapot.
     * https://tools.ietf.org/html/rfc2324#section-2.3.2
     * HTCPCP/1.0
     */
    public static let I_AM_A_TEAPOT = HttpStatus(
        HttpStatusCode.STATUS_TEAPOT,
        Series.CLIENT_ERROR,
        "I'm a teapot"
    )

    /**
     * deprecated See
     * https://tools.ietf.org/rfcdiff?difftype=--hwdiff&ampurl2=draft-ietf-webdav-protocol-06.txt
     * WebDAV Draft Changes
     */
    public static let INSUFFICIENT_SPACE_ON_RESOURCE = HttpStatus(
        419,
        Series.CLIENT_ERROR,
        "Insufficient Space On Resource"
    )

    /**
     * deprecated See
     * https://tools.ietf.org/rfcdiff?difftype=--hwdiff&ampurl2=draft-ietf-webdav-protocol-06.txt
     * WebDAV Draft Changes
     */
    public static let METHOD_FAILURE = HttpStatus(
        420,
        Series.CLIENT_ERROR,
        "Method Failure"
    )

    /**
     * deprecated
     * https://tools.ietf.org/rfcdiff?difftype=--hwdiff&ampurl2=draft-ietf-webdav-protocol-06.txt
     * WebDAV Draft Changes
     */
    public static let DESTINATION_LOCKED = HttpStatus(
        HttpStatusCode.STATUS_MISDIRECTED_REQUEST,
        Series.CLIENT_ERROR,
        "Destination Locked"
    )
    public static let MISDIRECTED_REQUEST = HttpStatus(
        HttpStatusCode.STATUS_MISDIRECTED_REQUEST,
        Series.CLIENT_ERROR,
        "Misdirected Request"
    )

    /**
     * 422 Unprocessable Entity.
     * https://tools.ietf.org/html/rfc4918#section-11.2
     * WebDAV
     */
    public static let UNPROCESSABLE_ENTITY = HttpStatus(
        HttpStatusCode.STATUS_UNPROCESSABLE_ENTITY,
        Series.CLIENT_ERROR,
        "Unprocessable Entity"
    )

    /**
     * 423 Locked.
     * https://tools.ietf.org/html/rfc4918#section-11.3
     * WebDAV
     */
    public static let LOCKED = HttpStatus(
        HttpStatusCode.STATUS_LOCKED,
        Series.CLIENT_ERROR,
        "Locked"
    )

    /**
     * 424 Failed Dependency.
     * https://tools.ietf.org/html/rfc4918#section-11.4
     * WebDAV
     */
    public static let FAILED_DEPENDENCY = HttpStatus(
        HttpStatusCode.STATUS_FAILED_DEPENDENCY,
        Series.CLIENT_ERROR,
        "Failed Dependency"
    )

    /**
     * 425 Too Early.
     * https://tools.ietf.org/html/rfc8470
     * RFC 8470
     */
    public static let TOO_EARLY = HttpStatus(
        HttpStatusCode.STATUS_TOO_EARLY,
        Series.CLIENT_ERROR,
        "Too Early"
    )

    /**
     * 426 Upgrade Required.
     * https://tools.ietf.org/html/rfc2817#section-6
     * Upgrading to TLS Within HTTP/1.1
     */
    public static let UPGRADE_REQUIRED = HttpStatus(
        HttpStatusCode.STATUS_UPGRADE_REQUIRED,
        Series.CLIENT_ERROR,
        "Upgrade Required"
    )

    /**
     * 428 Precondition Required.
     * https://tools.ietf.org/html/rfc6585#section-3
     * Additional HTTP Status Codes
     */
    public static let PRECONDITION_REQUIRED = HttpStatus(
        HttpStatusCode.STATUS_PRECONDITION_REQUIRED,
        Series.CLIENT_ERROR,
        "Precondition Required"
    )

    /**
     * 429 Too Many Requests.
     * https://tools.ietf.org/html/rfc6585#section-4
     * Additional HTTP Status Codes
     */
    public static let TOO_MANY_REQUESTS = HttpStatus(
        HttpStatusCode.STATUS_TOO_MANY_REQUESTS,
        Series.CLIENT_ERROR,
        "Too Many Requests"
    )

    /**
     * 431 Request Header Fields Too Large.
     * https://tools.ietf.org/html/rfc6585#section-5
     * Additional HTTP Status Codes
     */
    public static let REQUEST_HEADER_FIELDS_TOO_LARGE = HttpStatus(
        HttpStatusCode.STATUS_REQUEST_HEADER_FIELDS_TOO_LARGE,
        Series.CLIENT_ERROR,
        "Request Header Fields Too Large"
    )

    /**
     * 451 Unavailable For Legal Reasons.
     * https://tools.ietf.org/html/draft-ietf-httpbis-legally-restricted-status-04
     * An HTTP Status Code to Report Legal Obstacles
     */
    public static let UNAVAILABLE_FOR_LEGAL_REASONS = HttpStatus(
        HttpStatusCode.STATUS_UNAVAILABLE_FOR_LEGAL_REASONS,
        Series.CLIENT_ERROR,
        "Unavailable For Legal Reasons"
    )

    // --- 5xx Server Error ---

    /**
     * 500 Internal Server Error.
     * https://tools.ietf.org/html/rfc7231#section-6.6.1
     * HTTP/1.1: Semantics and Content, section 6.6.1
     */
    public static let INTERNAL_SERVER_ERROR = HttpStatus(
        HttpStatusCode.STATUS_INTERNAL_SERVER_ERROR,
        Series.SERVER_ERROR,
        "Internal Server Error"
    )

    /**
     * 501 Not Implemented.
     * https://tools.ietf.org/html/rfc7231#section-6.6.2
     * HTTP/1.1: Semantics and Content, section 6.6.2
     */
    public static let NOT_IMPLEMENTED = HttpStatus(
        HttpStatusCode.STATUS_NOT_IMPLEMENTED,
        Series.SERVER_ERROR,
        "Not Implemented"
    )

    /**
     * 502 Bad Gateway.
     * https://tools.ietf.org/html/rfc7231#section-6.6.3
     * HTTP/1.1: Semantics and Content, section 6.6.3
     */
    public static let BAD_GATEWAY = HttpStatus(
        HttpStatusCode.STATUS_BAD_GATEWAY,
        Series.SERVER_ERROR,
        "Bad Gateway"
    )

    /**
     * 503 Service Unavailable.
     * https://tools.ietf.org/html/rfc7231#section-6.6.4
     * HTTP/1.1: Semantics and Content, section 6.6.4
     */
    public static let SERVICE_UNAVAILABLE = HttpStatus(
        HttpStatusCode.STATUS_SERVICE_UNAVAILABLE,
        Series.SERVER_ERROR,
        "Service Unavailable"
    )

    /**
     * 504 Gateway Timeout.
     * https://tools.ietf.org/html/rfc7231#section-6.6.5
     * HTTP/1.1: Semantics and Content, section 6.6.5
     */
    public static let GATEWAY_TIMEOUT = HttpStatus(
        HttpStatusCode.STATUS_GATEWAY_TIMEOUT,
        Series.SERVER_ERROR,
        "Gateway Timeout"
    )

    /**
     * 505 HTTP Version Not Supported.
     * https://tools.ietf.org/html/rfc7231#section-6.6.6
     * HTTP/1.1: Semantics and Content, section 6.6.6
     */
    public static let HTTP_VERSION_NOT_SUPPORTED = HttpStatus(
        HttpStatusCode.STATUS_HTTP_VERSION_NOT_SUPPORTED,
        Series.SERVER_ERROR,
        "HTTP Version not supported"
    )

    /**
     * 506 Variant Also Negotiates
     * https://tools.ietf.org/html/rfc2295#section-8.1
     * Transparent Content Negotiation
     */
    public static let VARIANT_ALSO_NEGOTIATES = HttpStatus(
        HttpStatusCode.STATUS_VARIANT_ALSO_NEGOTIATES,
        Series.SERVER_ERROR,
        "Variant Also Negotiates"
    )

    /**
     * 507 Insufficient Storage
     * https://tools.ietf.org/html/rfc4918#section-11.5
     * WebDAV
     */
    public static let INSUFFICIENT_STORAGE = HttpStatus(
        HttpStatusCode.STATUS_INSUFFICIENT_STORAGE,
        Series.SERVER_ERROR,
        "Insufficient Storage"
    )

    /**
     * 508 Loop Detected
     * https://tools.ietf.org/html/rfc5842#section-7.2
     * WebDAV Binding Extensions
     */
    public static let LOOP_DETECTED = HttpStatus(
        HttpStatusCode.STATUS_LOOP_DETECTED,
        Series.SERVER_ERROR,
        "Loop Detected"
    )

    /**
     * 509 Bandwidth Limit Exceeded
     */
    public static let BANDWIDTH_LIMIT_EXCEEDED = HttpStatus(
        509,
        Series.SERVER_ERROR,
        "Bandwidth Limit Exceeded"
    )

    /**
     * 510 Not Extended
     * https://tools.ietf.org/html/rfc2774#section-7
     * HTTP Extension Framework
     */
    public static let NOT_EXTENDED = HttpStatus(
        HttpStatusCode.STATUS_NOT_EXTENDED,
        Series.SERVER_ERROR,
        "Not Extended"
    )

    /**
     * 511 Network Authentication Required.
     * https://tools.ietf.org/html/rfc6585#section-6
     * Additional HTTP Status Codes
     */
    public static let NETWORK_AUTHENTICATION_REQUIRED = HttpStatus(
        HttpStatusCode.STATUS_NETWORK_AUTHENTICATION_REQUIRED,
        Series.SERVER_ERROR,
        "Network Authentication Required"
    )

    private HttpStatus(
        public let value: UInt16,
        public let series: Series,
        public let reasonPhrase: String
    ) {}

    /**
     * 返回全部HttpStatus
     */
    public static prop values: Array<HttpStatus> 

    /**
     * 是否属于 HTTP 状态码1xx系列。这是检查 series 值的快捷方式。
     */
    public prop is1xxInformational: Bool 

    /**
     * 是否属于 HTTP 状态码2xx系列。这是检查 series 值的快捷方式。
     */
    public prop is2xxSuccessful: Bool 

    /**
     * 是否属于 HTTP 状态码3xx系列。这是检查 series 值的快捷方式。
     */
    public prop is3xxRedirection: Bool 

    /**
     * 是否属于 HTTP 状态码4xx系列。这是检查 series 值的快捷方式。
     */
    public prop is4xxClientError: Bool 

    /**
     * 是否属于 HTTP 状态码5xx系列。这是检查 series 值的快捷方式。
     */
    public prop is5xxServerError: Bool 

    /**
     * 是否属于 HTTP 错误状态码系列。这是检查 series 值的快捷方式。
     * is4xxClientError()
     * is5xxServerError()
     */
    public prop isError: Bool 

    /**
     * 返回该状态码的字符串表示形式。
     */
    public func toString(): String 

    public operator func ==(other: HttpStatus): Bool 

    /**
     * 返回与指定数值对应的 HttpStatus 枚举常量。
     *
     * @param：status - 要返回的枚举常量对应的数值。
     * @return：具有指定数值的枚举常量。
     * @throws：IllegalArgumentException - 如果该类中没有与指定数值对应的常量。
     */
    public static func valueOf(status: UInt16): HttpStatus 

    /**
     * 尝试将给定的状态码解析为对应的 HttpStatus 枚举实例。
     * 
     * @param status  HTTP 状态码（可能为非标准代码）
     * @return        对应的 HttpStatus 实例，如果未找到则返回 None
     */
    public static func resolve(status: UInt16): ?HttpStatus 
}
```

### `Series`
```cj
/**
 * HTTP 状态码系列。
 * 可通过 HttpStatus.series 获取。
 */
public struct Series <: Equatable<Series> {
    /**
     * 1xx - 信息
     */
    public static let INFORMATIONAL = Series(1)
    /**
     * 2xx - 成功
     */
    public static let SUCCESSFUL = Series(2)
    /**
     * 3xx - 重定向
     */
    public static let REDIRECTION = Series(3)
    /**
     * 4xx - 客户端错误
     */
    public static let CLIENT_ERROR = Series(4)
    /**
     * 5xx - 服务器错误
     */
    public static let SERVER_ERROR = Series(5)

    private Series(public let value: Int64) {}

    /**
     * 获取全部HttpStatus系列
     */
    public static prop values: Array<Series> 
    public operator func ==(series: Series) 
    /**
     * 获取HttpStatus系列
     * @param status HttpStatus
     * @return HttpStatus系列
     */
    public static func valueOf(status: HttpStatus): Series 
    /**
     * 尝试将给定的状态码解析为对应的Series。
     * @param status 状态码
     * @return Series 实例
     * @throws IllegalArgumentException 如果无法解析给定的状态码
     */
    public static func valueOf(status: Int64): Series 
    /**
     * 尝试将给定的状态码解析为对应的Series。
     * @param status 状态码
     * @return Series 实例，如果没有找到就返回None<Series>
     */
    public static func resolve(status: Int64): Option<Series> {
        let code = status / 100
        series.get(code)
    }
}
```


## 当前数据不足以完成业务要求时

当前数据不足以完成业务时可以执行`perform MVCBreakingCommand(...)`跳出当前业务线程栈立即到达栈底。
本次perform会被mvc框架处理，但是不会有resume。
不必担心业务逻辑有未释放的资源，运行时会按照函数调用倒序执行整个线程栈中出现的finally块。
status是希望本次响应的HTTP状态码，data是希望返回的数据，Data是`fountain::f_data.Data`。
所有基本类型、字符串、Duration、DateTime的实例，以及所有使用`fountain::f_data.macros.DataAssist`修饰的类的实例都可以调用`toData()`函数转换成`Data`实例。
```cj
public class MVCBreakingCommand <: BreakingCommand {
    public MVCBreakingCommand(data: Data, public let status: HttpStatus)
    public init(status: HttpStatus)
    public init(data: Data)
    public init()

    public static func new<T>(data: T): MVCBreakingCommand where T <: ToData 
    public static func new<T>(data: T, status: HttpStatus): MVCBreakingCommand where T <: ToData 
}
```
不带status的通用基类`BreakingCommand`定义在`fountain::f_data.base`，业务/框架可以继承它来表达「跳出当前栈」的语义；`MVCBreakingCommand`在此之上增加了`status`，由mvc框架负责把它转成HTTP响应。


## WebSocket

`@WSEndPoint`修饰的类会自动注册为bean，并把「`GET` + `Upgrade: websocket`」的请求升级为WebSocket连接（响应`101 Switching Protocols`）。

### `@WSEndPoint` 的可选项

```cj
@WSEndPoint['/ws/echo', subProtocols: ['chat'], origins: ['example.com'], userFunc: {req => HttpHeaders()}]
public class EchoEndPoint {
    // 只能声明被 @OnWS* 或 @WSPing 修饰的公共实例成员函数，且函数名在当前类中唯一
}
```

- `'.....'`：URL路径，必须指定且必须是attr开头第一个，必须是字符串类型
- `subProtocols: [....]`
- `origins: [....]`
- `userFunc: ...`：任意正确的闭包，或者使用本宏的当前作用域内可见的函数标识，函数类型是`(HttpRequest) -> HttpHeaders`

本宏修饰的类型必须是类。被修饰类中**有且只有**被`@OnWS*`开头的注解修饰的函数和被`@WSPing`修饰的函数才是公共实例成员函数，且函数名在当前类中唯一。

### 注解清单

| 注解 | 目标 | 说明 |
|---|---|---|
| `@OnWSOpen` | 实例函数 | 连接建立。需要主动向客户端写时应声明WebSocket参数并设法保持此WebSocket实例（`WSMeta`提供了若干静态写函数辅助） |
| `@OnWSText` | 实例函数 | 收到文本帧 |
| `@OnWSBinary` | 实例函数 | 收到二进制帧 |
| `@OnWSClose` | 实例函数 | 连接关闭 |
| `@OnWSPing` / `@OnWSPong` | 实例函数 | 收到ping帧 / pong帧 |
| `@WSPing(duration!: String = '30s', mediaType!: String = '')` | 实例函数 | 由服务端按周期主动发ping |
| `@WSTextFrame` / `@WSBinaryFrame` | 函数参数 | 把帧数据注入该参数 |

### 元数据与参数提取

`fountain::f_mvc.WSMeta<T>`描述端点的各个处理函数（`openMeta`/`closeMeta`/`textMeta`/`binaryMeta`/`pingMeta`/`pongMeta`/`pingFunc`），并提供参数提取帮助函数：`extractOpenArg`、`extractCloseArg`、`extractTextArg`、`extractBinaryArg`、`extractPingArg`、`extractPongArg`（每个都有「带默认值」重载）。

帧类型`WSCloseFrame`表示关闭帧；异常类是`WSException`。

### 最小示例

```cj
import fountain::f_mvc.*
import fountain::f_mvc.macros.*

// 只升级、不声明任何@OnWS*处理器（合法：等价于一个空meta，可用于验证握手路由）
@WSEndPoint['/ws/smoke']
public class SmokeWSEndPoint {}
```

## FileDownload 


### 导入
```cj
import fountain::f_mvc.FileDownload
```

### API
```cj
public class FileDownload {
    /**
     * multi: 是否下载多个文件
     * contentType: 响应头ContentType，默认值 application/octet-stream。如果要下载多个文件，这个参数值是第一个文件的Content-Type
     */
    public FileDownload(private let multi!: Bool = false,
        private let contentType!: String = "application/octet-stream") 
    /**
     * 如果没有可以下载的文件，请仅调用此函数。
     */
    public func noContent(): Unit 
    /**
     * 把一个文件写到http 输入流，当只下载一个文件，且文件内容来自一个磁盘文件时，请调用此函数
     */
    public func write(file: File): Unit 
    /**
     * 把一个InputStream写到http 输入流，当只下载一个文件，且文件内容来自一个InputStream时，请调用此函数。
     * @param filename: 下载的文件名
     * @param input: 输入流
     * @param length: 输入流的长度，默认值 -1，表示未知长度
     */
    public func write(filename: String, input: InputStream, length!: Int64 = -1) 
    /**
     * 把一个字节数组写到http 输入流，当需要下载多个文件或文件特别大时，请调用此函数。
     * @param bytes: 字节数组
     */
    public func write(bytes: Array<Byte>): Unit 
    /**
     * 务必在本函数实参内部调用其它函数
     */
    public func exec(fn: (FileDownload) -> Unit): Unit
    /**
     * 创建一个文件下载对象，当需要下载多个文件时，请调用此函数表示开始下载。
     * 如果只下载一个文件，且文件特别大，请调用此函数表示开始下载。
     * 本函数在每次http访问时最多只调用一次。
     * 调用本函数就不要再调用write(file: File): Unit和write(filename: String, input: InputStream, length!: Int64 = -1): Unit
     * @param filename: 下载的文件名
     * @param length: 文件长度，默认值 -1，表示未知长度
     */
    public func start(filename: String, length!: Int64 = -1): FileDownload 
    /**
     * 下一个待下载文件的元数据，写入第二个及以后的文件时再调用本函数，或者需要写下一个文件内容之前调用本函数。
     * @param filename: 待下载的文件名
     * @param contentType: 待下载文件的Content-Type
     * @param length: 待下载文件的长度，默认值 -1，表示未知长度
     */
    public func next(filename: String, contentType: String, length!: Int64 = -1): Unit
    /**
     * 所有文件都下载完成调用此函数。本函数只调用一次。
     * 如果已调用write(file: File): Unit和write(filename: String, input: InputStream, length!: Int64 = -1): Unit，就不必再调用本函数，它们会自动调用本函数。
     */
    public func end() 
}
```

### FileDownloadMeta 
作为controller函数的返回类型
multi 表示本次下载是否下载多个文件，默认是false

contentType表示下载的第一个文件的响应头ContentType，默认是application/octet-stream。
如果下载多个文件contentType将作为响应体Content-Disposition的Content-Type，而响应头Content-Type是multipart/x-mixed-replace; boundary=${boundary}

exec将作为FileDownload的exec函数实参
```cj
public struct FileDownloadMeta {
    public FileDownloadMeta(
        let multi!: Bool = false,
        let contentType!: String = "application/octet-stream",
        let exec!: (FileDownload) -> Unit
    ){}
}
```

#### 快捷函数
```cj
public func download(data: File): Unit 

public func download(data: InputStream, filename: String, length!: Int64 = -1): Unit 

public func download(data: Array<Byte>, filename: String): Unit 

public func download<C>(data: C): Unit where C <: Iterable<(InputStream, String)> 

public func download(data: Array<File>): Unit
```

---

## 性能

### 测试环境

本机 WSL2 Ubuntu 24.04.4 LTS（Noble Numbat）环境信息：

| 项目 | 信息 |
| :--- | :--- |
| 操作系统 | Ubuntu 24.04.4 LTS（Noble Numbat），内核 `6.18.58.1-microsoft-standard-WSL2`（x86_64） |
| CPU | Intel(R) Core(TM) Ultra 7 155H，1 插槽 11 核 22 线程（22 vCPU） |
| 内存 | 15 GiB RAM（`MemTotal` 16,094,624 kB），4 GiB Swap |
| 缓存 | L1d 528 KiB / L1i 704 KiB / L2 22 MiB / L3 24 MiB |

以下结果为 2026-12-28 的最新实测数据（完整报告见 `docs/perf/2026-12-28/fdemo-f_mvc-helloworld-sdk-benchmark.md`）。测试对象为临时 worktree 中移除全部 f_log 日志 API 调用的 f_mvc：删除 `cjpm.toml` 的 `fountain::f_log` 依赖与 `imports.cj` 的公共导入，移除 `AcceptQueue`、`MVCStarter`、`OverallStopwatch`、`FileDownload`、`MultiRequestMethodHandler`、`WSMeta`、`RequestMeta` 中的日志字段与日志调用（`RequestMeta.accessLog` 保留异常响应处理而不再输出日志；`MVCStarter` 不再注入 `stdx.net.http` logger），测试完成后该 worktree 与分支已删除，**该改动未包含在本仓库中**。应用为 fdemo 的 `GET /helloworld`（日志级别 OFF，无事务/业务调用），返回 200、`text/plain` 的 `helloworld`。环境：WSL2 Ubuntu 24.04.4，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM；官方 SDK `Cangjie 1.3.0-alpha.20261228001010` / `cjpm 1.3.0-alpha.16`，cjcj SDK `cjcj 0.0.8` / `cjpm 1.3.0-alpha.08`；构建 `-O2 --lto=full --dy-std -Woff unused`；统一运行参数 `cjHeapSize=8GB`、`cjSoftMaxHeapSize=8GB`；`wrk 4.1.0`，`-t<min(N,8)> -c<N> -d10s --timeout 10s --latency -H "Accept: text/plain" -H "Content-Type: application/x-www-form-urlencoded"`，服务端与压测客户端同机 `127.0.0.1`；每档 2s 预热 + 3 轮 × 10s 取中位数，串行测量；全档位 0 non-2xx。

### 官方 SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 15,483 | 15,427–16,846 | 0.052 | 0.220 | 1.03 |
| 2 | 32,262 | 31,377–35,352 | 0.052 | 0.206 | 1.99 |
| 4 | 42,097 | 39,717–46,986 | 0.076 | 0.295 | 3.44 |
| 8 | 59,013 | 58,840–65,029 | 0.130 | 0.332 | 6.54 |
| 16 | 104,537 | 94,791–105,209 | 0.147 | 0.462 | 9.73 |
| 32 | 138,947 | 136,594–144,472 | 0.202 | 0.796 | 10.95 |
| 64 | 177,602 | 174,517–193,534 | 0.309 | 1.460 | 12.25 |
| 128 | 204,347 | 200,797–221,118 | 0.541 | 2.930 | 13.34 |

### cjcj SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 15,790 | 15,731–17,431 | 0.052 | 78.710 | 0.64 |
| 2 | 29,403 | 28,134–32,112 | 0.057 | 91.140 | 1.28 |
| 4 | 43,140 | 41,550–46,526 | 0.074 | 84.200 | 2.62 |
| 8 | 61,423 | 60,237–65,320 | 0.112 | 81.790 | 5.27 |
| 16 | 99,342 | 96,367–106,522 | 0.122 | 95.820 | 7.56 |
| 32 | 138,749 | 136,045–147,971 | 0.163 | 94.930 | 8.66 |
| 64 | 168,927 | 164,487–191,808 | 0.233 | 97.310 | 9.33 |
| 128 | 166,980 | 162,207–200,765 | 0.408 | 100.910 | 9.40 |

- 与 fdemo 日志 OFF（保留 f_mvc 日志调用，官方 SDK）的中位 RPS 对比：1/2/4/8/16/32/64/128 并发为 11,360 / 22,793 / 33,018 / 45,136 / 68,452 / 82,882 / 81,789 / 80,372；移除调用后分别提升 1.36× / 1.42× / 1.28× / 1.31× / 1.53× / 1.68× / 2.17× / 2.54×，128 并发达到 204,347 req/s。
- cjcj 0.0.8 在统一 8GB 堆下 RPS 与官方 SDK 同量级，但 p99 存在约 80–100ms 的周期性停顿（当前分代 GC 的 minor STW 停顿），CPU 核数约 9.4 核封顶；默认 256MB 堆下高并发会出现吞吐骤降或段错误。
- 结论：移除 f_mvc 的每请求日志调用可在官方 SDK 下显著提升吞吐并消除日志相关开销；cjcj 侧受当前运行时 GC 停顿影响，RPS 接近官方但尾延迟明显更高。

### Spring Boot 4.2.1（JDK 27）参照数据

以下为同一台主机上的 Spring Boot 4.2.1（Amazon Corretto 27.0.1.1.4）`GET /helloworld` 实测数据（完整报告见 `docs/perf/2026-12-26/springboot-vs-fdemo-helloworld.md` §4.1）。环境：WSL2 Ubuntu 24.04.4，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM；`start.spring.io` 默认 `spring-boot-starter-webmvc` 工程，Maven 3.10.0，默认 JVM 参数，端口 8081；控制器只做 `return "helloworld"`，返回 200、`text/plain`。压测规程与上文一致：`wrk -t<min(N,8)> -c<N> -d10s --timeout 10s --latency`，服务端与客户端同机 `127.0.0.1`，每档 2s 预热 + 3 轮 × 10s 取中位数，全档位 0 non-2xx、0 socket error。

| 并发 | RPS（中位） | RPS 范围 | 平均 ms | p50 ms | p90 ms | p99 ms | Max ms | CPU 核 | 错误 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 11,397 | 9,736–11,936 | 0.088 | 0.074 | 0.129 | 0.235 | 1.72 | 0.92 | 0 |
| 2 | 23,176 | 18,839–23,354 | 0.088 | 0.077 | 0.127 | 0.233 | 2.34 | 1.64 | 0 |
| 4 | 36,926 | 33,324–38,394 | 0.110 | 0.098 | 0.162 | 0.273 | 2.58 | 2.95 | 0 |
| 8 | 65,315 | 64,125–65,539 | 0.127 | 0.111 | 0.184 | 0.454 | 2.70 | 4.68 | 0 |
| 16 | 114,688 | 102,435–117,978 | 0.146 | 0.119 | 0.215 | 0.664 | 4.87 | 7.15 | 0 |
| 32 | 173,132 | 147,113–176,087 | 0.191 | 0.155 | 0.299 | 0.920 | 4.78 | 9.10 | 0 |
| 64 | 216,368 | 209,238–217,374 | 0.316 | 0.248 | 0.522 | 1.640 | 6.09 | 9.84 | 0 |
| 128 | 244,013 | 220,526–253,100 | 0.553 | 0.441 | 0.920 | 2.630 | 18.01 | 10.56 | 0 |

- 吞吐随并发单调上升，128 并发时服务端占约 10.56 核，延迟仍保持在亚毫秒 p50、2.63 ms p99；同轮测量中客户端与服务端共享 22 vCPU，因此 244,013 req/s 是同机压测条件下的测得值。

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`ExtendHttpResponsePusher`（interface）、`FailureMessageKind`（enum）、`HttpRequestException`（class）、`HttpResponseException`（class）、`MVCConfig`（class）、`MVCException`（class）、`public class MVCHealthController`、`MVCInitializer`（struct）、`MVCStarter`（class）、`MultiRequestMethodHandler`（class）、`public class PathVariable <: ControllerFuncParam`、`public class RequestBody <: ControllerFuncParam`、`public class RequestHeader <: ControllerFuncParam`、`RequestMapping`（class）、`RequestMeta`（class）、`RequestMetas`（class）、`RequestMethod`（enum）、`public class RequestParam <: AbstractRequestParam`、`public class RequestParamObject <: AbstractRequestParam`、`public class WSBinaryMeta<T> <: WSFuncMeta<T>`、`public class WSCloseMeta<T> <: WSFuncMeta<T>`、`public class WSOpenMeta<T> <: WSFuncMeta<T>`、`public class WSPingFunc<T> <: WSFuncMeta<T>`、`public class WSPingMeta<T> <: WSFuncMeta<T>`、`public class WSPongMeta<T> <: WSFuncMeta<T>`、`public class WSTextMeta<T> <: WSFuncMeta<T>`
- `FailureMessageKind`：`static func parse(kind: String): FailureMessageKind`、`static func tryParse(kind: String): ?FailureMessageKind`
- `HttpResponsePusher`：`func push(path: String, method: RequestMethod, header: HttpHeaders): Unit`
- `MVCConfig`：`ACCESS_CONTROL_ALLOW_HEADERS`（let）、`ACCESS_CONTROL_ALLOW_ORIGIN`（let）、`ACCESS_CONTROL_MAX_AGE`（let）、`static let DOWNLOAD_BUFFER_SIZE =`、`static let HEADER_TABLE_SIZE =`、`HOST`（let）、`static let INITITAL_WINDOW_SIZE =`、`static let INTERNAL_SERVER_ERROR_MESSAGE =`、`INTERNAL_SERVER_ERROR_MESSAGE_KIND`（let）、`static let KEEP_ALIVE_TIMEOUT =`、`static let MAX_CONCURRENT_STREAMS =`、`static let MAX_FRAME_SIZE =`、`static let MAX_HEADER_LIST_SIZE =`、`static let MAX_REQUEST_BODY_SIZE =`、`static let MAX_REQUEST_HEADER_SIZE =`、`MVC_DEBUGGING`（let）、`MVC_OVERALL_ELAPSED_SWITCH`（let）、`MVC_STATIC_RESOURCE_ROOT`（let）、`static let PORT =`、`static let READ_HEADER_TIMEOUT =`、`static let READ_TIMEOUT =`、`SERVICE_POOL_CAPACITY`（let）、`static let SERVICE_POOL_PREHEAT =`、`static let SERVICE_POOL_QUEUE_CAPACITY =`、`TLS_PATH`（let）、`static let TLS_SUPPORTED_ALPN_PROTOCOLS =`、`static let TLS_VERIFY_BEAN =`、`static let TLS_VERIFY_MODE =`、`static let TLS_VERIFY_PEM =`、`static let WRITE_TIMEOUT =`、`static prop accessControlAllowHeaders: String`、`accessControlAllowOrigin`（prop）、`static prop accessControlMaxAge: Int64`、`static prop downloadBufferSize: Int64`、`static func getInternalServerErrorMessage()`、`getInternalServerErrorMessageKind`（func）、`static prop headerTableSize: ?UInt32`、`static prop host: String`、`static prop initialWindowSize: ?UInt32`、`static prop keepAliveTimeout: ?Duration`、`static prop maxConcurrentStreams: ?UInt32`、`static prop maxFrameSize: ?UInt32`、`static prop maxHeaderListSize: ?UInt32`、`static prop maxRequestBodySize: ?Int64`、`static prop maxRequestHeaderSize: ?Int64`、`static prop mvcOverallElapsedSwitch: Bool`、`static prop mvcStaticResourceRoot: Path`、`static prop port: UInt16`、`static prop readHeaderTimeout: ?Duration`、`readTimeout`（prop）、`static prop servicePoolConfig: ?ServicePoolConfig`、`tlsConfig`（prop）、`static prop writeTimeout: ?Duration`
- `MVCHealthController`：`func health(): HealthData`
- `MVCInitializer`：`prop dependencies: Array<String>`、`func initialize(): Unit`、`prop name: String`
- `MVCStarter`：`func closeGracefully(): Unit`、`static func generateAndRegister<T>(fnName: String, argTypes: Array<TypeInfo>): ArrayList<RequestMeta> where T <: Object`、`static func generateAndRegisterWSEndPoint<T>(path: String): WSMeta<T> where T <: Object`、`static func initialize(): Unit`、`static func register(mediaType: MediaType)`
- `RequestMapping`：`let headers!: String =`、`let ignoreAuth!: Bool = false`、`let ignorePrivilege!: Bool = false`、`let method!: RequestMethod`、`let params!: String =`
- `RequestMeta`：`func accessLog<T>(start: MonoTime, ctx: HttpContext, args: ArrayList<Any>, returned: ?Any, e: ?Exception) where T <: Object`、`check`（func）、`func checkAuth(ctx: HttpContext, args: ArrayList<Any>): Bool`、`func checkProduces(ctx: HttpContext)`、`compare`（func）、`extract`（func）、`extractBytes`（func）、`static func generate<T>(fnName: String, argTypes: Array<TypeInfo>): ArrayList<RequestMeta> where T <: Object`、`prop ignoreAuth: Bool`、`prop ignorePrivilege: Bool`、`isMultipart`（func）、`let method: RequestMethod`、`func setHandle<T>(fn: (T, HttpContext, HttpRequestPathPatterns) -> Any): Unit where T <: Object`
- `RequestMetas`：`public static let instance`（全部请求元数据的单例集合）
- `RequestMethod`：`func compare(other: RequestMethod): Ordering`、`hashCode`（func）、`static func parse(value: String): RequestMethod`、`static func tryParse(value: String): ?RequestMethod`
- `WSCloseFrame`：`let reason: String`
- `WSMeta`：`static func close(ws: WebSocket, status!: ?UInt16 = None, reason!: String =   ): Unit`、`generate`（func）、`setHandle`（func）、`upgrade`（func）、`static func writeBinary<T>(ws: WebSocket, data: T, mediaType!: String): Unit where T <: DataFields<T>`、`static func writeText<T>(ws: WebSocket, data: T, mediaType!: String): Unit where T <: DataFields<T>`
- `CurrentHttpContext`：`scoped`（func）
