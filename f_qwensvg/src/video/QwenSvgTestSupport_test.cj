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
package fountain::f_qwensvg.video

import std.math.*
import fountain::f_qwensvg.base.*

internal func qwenTestNear(actual: Float64, expected: Float64, tolerance!: Float64 = 1.0e-9): Bool {
    abs(actual - expected) <= tolerance
}

internal func qwenTestPNG(bytes: Array<Byte>): Bool {
    bytes.size >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47
}

internal func qwenTestExpectKind(action: () -> Unit, expected: QwenSvgErrorKind): Bool {
    try {
        action()
        false
    } catch (error: QwenSvgException) {
        error.kind == expected
    }
}
