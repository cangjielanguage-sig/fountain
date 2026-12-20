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
package fountain::f_redis.resp

import std.unittest.*
import std.unittest.testmacro.*

/** RESP3 null（`_\r\n`）必须连同 CRLF 一起消费，否则下一帧从 `\r`(13) 开始解析报错。 */
@Test
public class Resp3Null_test {
    @TestCase
    public func nullInsideMapThenNextFrameParses(): Unit {
        // 真实 XINFO GROUPS 形如：*1 %6 ... entries-read 为 nil(_) ... 后续正常帧
        let text = "*1\r\n%3\r\n$4\r\nname\r\n$1\r\ng\r\n$12\r\nentries-read\r\n_\r\n$3\r\nlag\r\n:0\r\n:5\r\n"
        let d = Resp3Decoder()
        d.feed(text.toArray())
        let first = d.next()
        @Assert(true, first.isSome())
        let second = d.next()
        @Assert(true, second.isSome())
        if (let v: ReplyInteger <- second.getOrThrow()) {
            @Assert(5, v.value)
        } else {
            @Fail("expected integer after null-containing map")
        }
    }
}
