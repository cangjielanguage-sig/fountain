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
package fountain::f_qwensvg

import std.collection.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class QwenSvgDocumentConcurrency_test {
    /** #19 同一文档的视图缓存并发首次访问安全。 */
    @TestCase
    public func concurrentFirstViewAccess(): Unit {
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\">" +
            "<style>@keyframes a { from { opacity: 0; } to { opacity: 1; } } .x { animation: a 1s linear; }</style>" +
            "<rect class=\"x\" width=\"5\" height=\"5\"/>" +
            "<text x=\"0\" y=\"5\">hi</text></svg>"
        for (_ in 0..20) {
            let scene = QwenSvgDocument.parse(svg)
            let futures = ArrayList<Future<Int64>>()
            for (_ in 0..8) {
                let f = spawn { =>
                    var total: Int64 = 0
                    total += scene.image().shapes().size
                    total += scene.video().keyframes().size
                    total += scene.language().texts().size
                    let summary = scene.summary()
                    total += summary.shapes + summary.texts + summary.keyframeRules
                    total
                }
                futures.add(f)
            }
            for (f in futures) {
                // shapes=1, keyframes=1, texts=1 => +3；summary 同三项各 1 => +3
                @Assert(f.get() == 6)
            }
            @Assert(scene.summary().keyframeRules == 1)
        }
    }
}
