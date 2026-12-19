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
package fountain::f_qwensvg.base

import std.unittest.*
import std.unittest.testmacro.*

@Test
public class QwenSvgException_test {
    /** 异常保留类别与路径。 */
    @TestCase
    public func keepsKindAndPath(): Unit {
        let error = QwenSvgException("bins 非法", kind: QwenSvgErrorKind.InvalidAudio, path: "audio.cosine[0]")
        @Assert(error.kind == QwenSvgErrorKind.InvalidAudio)
        @Assert(error.path == "audio.cosine[0]")
        @Assert(error.message.contains("audio.cosine[0]"))
        @Assert(error.message.contains("bins 非法"))
    }

    /** 无路径时不添加前缀。 */
    @TestCase
    public func keepsMessageWithoutPath(): Unit {
        let error = QwenSvgException("未知错误")
        @Assert(error.kind == QwenSvgErrorKind.InvalidArgument)
        @Assert(error.path == "")
        @Assert(error.message == "未知错误")
    }

    /** 枚举字符串名。 */
    @TestCase
    public func enumNames(): Unit {
        @Assert(QwenSvgErrorKind.ParseError.toString() == "ParseError")
        @Assert(QwenSvgErrorKind.InvalidAudio.toString() == "InvalidAudio")
    }
}
