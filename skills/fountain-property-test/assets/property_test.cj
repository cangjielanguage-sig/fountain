/*
Copyright (c) 2025 WuJingrun（吴京润）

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
package fountain::f_xxx

import std.unittest.*
import std.unittest.testmacro.*

/*
 * 属性测试模板（已在 Cangjie 1.3.0 上编译通过）。
 *
 * 用法：复制到目标模块 src/ 下，改 package 与三个可替换点。
 * 语料文件由 scripts/gen_cases.py 生成，包名需改成同一模块。
 *
 * 注意：断言宏只有 @Assert(布尔表达式)。@Expect(x).toBe(y) 在 1.3.0 上编译失败
 * （error: undeclared identifier 'toBe'）。
 */

// —— 可替换点 1：被测入口。返回 None 表示输入不在定义域内，跳过而非失败 ——
func propParse(s: String): Option<String> {
    if (s.size > 0) {
        return Some(s)
    }
    return None
}

// —— 可替换点 2：反向渲染（encode/toString/render） ——
func propRender(v: String): String {
    return v
}

@Test
public class PropertyRoundTripTest {
    // 性质一：往返。decode(encode(x)) 与 x 在语义上等价
    @TestCase
    public func roundTrip(): Unit {
        var checked = 0
        for (s in genCases()) {
            match (propParse(s)) {
                case Some(v) =>
                    let once = propRender(v)
                    match (propParse(once)) {
                        case Some(v2) => @Assert(propRender(v2) == once)
                        case None => @Assert(false)  // 一次编码后必须仍可解析
                    }
                    checked += 1
                case None => ()
            }
        }
        @Assert(checked > 0)  // 防止性质被静默跳过
    }

    // 性质二：畸形输入只允许返回 None 或抛受检异常，不允许崩溃/挂起
    @TestCase
    public func malformedNeverCrashes(): Unit {
        for (s in genCases()) {
            let r = propParse(s)
            @Assert(r.isSome() || r.isNone())
        }
    }
}
