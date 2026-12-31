/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/
package fountain::f_mvc

import std.unittest.*
import std.unittest.testmacro.*
import std.net.*
import fountain::f_data.macros.DataAssist
import fountain::f_mvc.macros.*

/** 只含成员注解的请求对象：参数无注解时应默认走 GeneralRequest，从各来源填充成员 */
@DataAssist[fields]
public class GeneralHeaderReq {
    @RequestHeader public var token: String = ''
    @RequestHeader public var userId: Int64 = 0
}

/** 类级别 @RequestBody：请求体走 JSON 反序列化，成员 @RequestHeader 另行填充 */
@RequestBody
@DataAssist[fields]
public class GeneralBodyReq {
    public var name: String = ''
    @RequestHeader public var token: String = ''
}

/** 类级别 @RequestParamObject：表单字段填充全部成员 */
@RequestParamObject
@DataAssist[fields]
public class GeneralFormReq {
    public var username: String = ''
    @RequestHeader public var token: String = ''
}

/** 成员 @PathVariable / @RequestParam / @RequestHeader 混合 */
@DataAssist[fields]
public class GeneralMixedReq {
    @PathVariable public var id: String = ''
    @RequestParam[default: ''] public var q: String = ''
    @RequestHeader public var token: String = ''
}

/** 成员 @RequestHeader 带默认值：缺头时应使用注解声明的默认值 */
@DataAssist[fields]
public class GeneralDefaultReq {
    @RequestHeader[default: 'fallback'] public var token: String = ''
}

/** 仅用来验证 RequestMeta.generate 的注解校验分支（不注册路由） */
public class GeneralGenerateProbe {
    public init() {}

    @PostMapping[path: '/test/general/probe', consumes: 'application/json', produces: 'application/json']
    public func ok(req: GeneralHeaderReq): GeneralHeaderReq {
        req
    }

    @PostMapping[path: '/test/general/probe-bad', consumes: 'application/json', produces: 'application/json']
    public func bad(x: Int64): Int64 {
        x
    }
}

@Controller
public class GeneralRequestTestController {
    @PostMapping[path: '/test/general/header', consumes: 'application/json', produces: 'application/json',
        ignoreAuth: true, ignorePrivilege: true]
    public func header(req: GeneralHeaderReq): GeneralHeaderReq {
        req
    }

    @PostMapping[path: '/test/general/body', consumes: 'application/json', produces: 'application/json',
        ignoreAuth: true, ignorePrivilege: true]
    public func body(req: GeneralBodyReq): GeneralBodyReq {
        req
    }

    @PostMapping[path: '/test/general/form', consumes: 'application/x-www-form-urlencoded', produces: 'application/json',
        ignoreAuth: true, ignorePrivilege: true]
    public func form(req: GeneralFormReq): GeneralFormReq {
        req
    }

    @GetMapping[path: '/test/general/mixed/{id}', consumes: '', produces: 'application/json',
        ignoreAuth: true, ignorePrivilege: true]
    public func mixed(req: GeneralMixedReq): GeneralMixedReq {
        req
    }

    @PostMapping[path: '/test/general/default', consumes: 'application/json', produces: 'application/json',
        ignoreAuth: true, ignorePrivilege: true]
    public func defaultHeader(req: GeneralDefaultReq): GeneralDefaultReq {
        req
    }
}

@Test
class GeneralRequest_test {
    private static let PORT: UInt16 = 18101

    private func startServer(): Server {
        let server = ServerBuilder()
            .addr('127.0.0.1')
            .port(PORT)
            .distributor(HttpRequestDistributorImpl.instance)
            .build()
        spawn {server.serve()}
        for (_ in 0..50) {
            try {
                let probe = TcpSocket('127.0.0.1', PORT)
                probe.connect()
                probe.close()
                return server
            } catch (_: Exception) {
                sleep(Duration.millisecond * 100)
            }
        }
        server
    }

    private func send(method: String, path: String, headers: String, body: String): String {
        let sock = TcpSocket('127.0.0.1', PORT)
        sock.connect()
        let len = body.unsafeBytes().size
        let req = '${method} ${path} HTTP/1.1\r\nHost: 127.0.0.1:${PORT}\r\nConnection: close\r\n' + headers +
            'Content-Length: ${len}\r\n\r\n' + body
        sock.write(req.unsafeBytes())
        let buf = Array<Byte>(4096, repeat: 0)
        let gen = StringGenerator()
        while (true) {
            let n = try {
                sock.read(buf)
            } catch (_: Exception) {
                0
            }
            if (n <= 0) {
                break
            }
            gen.append(String.fromUtf8(buf[0..n]))
        }
        sock.close()
        gen.toString()
    }

    /** 默认注解：无注解的 @DataAssist 参数生成 RequestMeta 不报错，且能注册出路由 */
    @TestCase
    public func testDefaultAnnotationIsGeneralRequest(): Unit {
        let metas = RequestMeta.generate<GeneralGenerateProbe>('ok', [TypeInfo.of<GeneralHeaderReq>()])
        @Assert(1, metas.size)
    }

    /** 非 @DataAssist 类型且无注解：仍按原规则抛 MVCException（错误信息指向新文案） */
    @TestCase
    public func testNonDataAssistParamStillRejected(): Unit {
        var thrown = false
        var msg = ''
        try {
            RequestMeta.generate<GeneralGenerateProbe>('bad', [TypeInfo.of<Int64>()])
        } catch (e: MVCException) {
            thrown = true
            msg = e.message
        }
        @Assert(true, thrown)
        @Assert(true, msg.contains('must be with one of annotation'))
    }

    /** 成员 @RequestHeader：默认 GeneralRequest 从请求头填充成员 */
    @TestCase
    public func testMemberRequestHeader(): Unit {
        let server = startServer()
        try {
            let resp = send('POST', '/test/general/header', 'Accept: application/json\r\nContent-Type: application/json\r\ntoken: t-header\r\nuserId: 42\r\n', '{}')
            println('GeneralRequest header resp: ${resp}')
            @Assert(true, resp.startsWith('HTTP/1.1 200') || resp.contains(' 200 '))
            @Assert(true, resp.contains('t-header'))
            @Assert(true, resp.contains('42'))
        } finally {
            server.closeGracefully()
        }
    }

    /** 类级别 @RequestBody + 成员 @RequestHeader */
    @TestCase
    public func testClassRequestBodyPlusMemberHeader(): Unit {
        let server = startServer()
        try {
            let resp = send('POST', '/test/general/body', 'Accept: application/json\r\nContent-Type: application/json\r\ntoken: t-body\r\n', '{"name":"bob"}')
            println('GeneralRequest body resp: ${resp}')
            @Assert(true, resp.contains(' 200 '))
            @Assert(true, resp.contains('bob'))
            @Assert(true, resp.contains('t-body'))
        } finally {
            server.closeGracefully()
        }
    }

    /** 类级别 @RequestParamObject + 成员 @RequestHeader */
    @TestCase
    public func testClassRequestParamObjectPlusMemberHeader(): Unit {
        let server = startServer()
        try {
            let resp = send('POST', '/test/general/form', 'Accept: application/json\r\nContent-Type: application/x-www-form-urlencoded\r\ntoken: t-form\r\n', 'username=alice')
            println('GeneralRequest form resp: ${resp}')
            @Assert(true, resp.contains(' 200 '))
            @Assert(true, resp.contains('alice'))
            @Assert(true, resp.contains('t-form'))
        } finally {
            server.closeGracefully()
        }
    }

    /** 成员 @RequestHeader 的 default 应生效 */
    @TestCase
    public func testMemberHeaderDefault(): Unit {
        let server = startServer()
        try {
            let resp = send('POST', '/test/general/default', 'Accept: application/json\r\nContent-Type: application/json\r\n', '{}')
            println('GeneralRequest default resp: ${resp}')
            @Assert(true, resp.contains(' 200 '))
            @Assert(true, resp.contains('fallback'))
        } finally {
            server.closeGracefully()
        }
    }

    /** 成员 @PathVariable / @RequestParam / @RequestHeader 同时生效（提交说明的承诺） */
    @TestCase
    public func testMemberPathAndRequestParam(): Unit {
        let server = startServer()
        try {
            let resp = send('GET', '/test/general/mixed/7?q=hello', 'Accept: application/json\r\ntoken: t-mixed\r\n', '')
            println('GeneralRequest mixed resp: ${resp}')
            @Assert(true, resp.contains(' 200 '))
            @Assert(true, resp.contains('"id":"7"') || resp.contains('7'))
            @Assert(true, resp.contains('hello'))
            @Assert(true, resp.contains('t-mixed'))
        } finally {
            server.closeGracefully()
        }
    }
}
