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

/*
 * stdx.fuzz 目标模板（已在 Cangjie 1.3.0 + stdx 1.3.0 + WSL 上编译并运行通过）。
 * 独立可执行文件，不需要 cjpm：用 cjc 直接编译，命令见 SKILL.md。
 */

import stdx.fuzz.*

// 被测入口：接不可信字节。普通错误 return 0，只有确认是缺陷才抛异常。
func target(data: Array<UInt8>): Int32 {
    if (data.size == 0) {
        return 0
    }
    // 换成真实调用，例如：
    // let text = String.fromUtf8(data)
    // let _ = tryParse(text)
    if (data.size >= 4 && data[0] == b'C' && data[1] == b'n') {
        throw Exception("TRAP")   // 一旦命中即落 crash artifact
    }
    return 0
}

main() {
    Fuzzer(target).startFuzz()
    return 0
}
