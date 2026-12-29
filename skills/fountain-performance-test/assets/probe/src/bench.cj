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
package probe

import std.time.*

func nowNs(): Int64 {
    DateTime.now().toUnixTimeStamp().toNanoseconds()
}

/** 预热 iters/10 次，正式测 iters 次，f 的返回值累积到 sink 防 DCE */
func bench(name: String, iters: Int64, f: (Int64) -> Int64): Int64 {
    var sink = 0
    for (i in 0..(iters / 10)) {
        sink += f(i)
    }
    let t0 = nowNs()
    for (i in 0..iters) {
        sink += f(i)
    }
    let dt = nowNs() - t0
    println('${name}: ${dt / iters} ns/op (sink=${sink})')
    dt
}

main(): Int64 {
    let a = Array<Byte>(64, repeat: 1u8)
    let b = Array<Byte>(64, repeat: 2u8)
    let iters = 200_000
    // 下标随迭代变化，避免结果被提到循环外 / 整段优化掉
    bench('baseline', iters) {
        i => Int64(b[i & 63])
    }
    bench('candidate', iters) {
        i =>
        let r = Array<Byte>(a.size + b.size, repeat: 0u8)
        a.copyTo(r, 0, 0, a.size)
        b.copyTo(r, 0, a.size, b.size)
        Int64(r[i & 127])
    }
    0
}
