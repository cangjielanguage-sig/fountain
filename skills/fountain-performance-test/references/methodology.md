# 性能探针方法（fountain 库）

## 1. 构建：为什么必须 -O2

仓颉 `cjpm build` / `cjpm test` 默认 `-O0`（未优化）。同一段代码在 `-O0` 与 `-O2` 下可差一个数量级以上（本仓库实测过 40 倍级别的差异），所以：

- **基线只能用 `-O2` 产物**；
- 报告里必须写清实际编译命令；`-O0` 只可用于「行为对不对」之外的粗筛；
- 编译选项不要提交进 `cjpm.toml`（库是给下游用的，别把优化开关写死）；临时测完还原。

单文件（只依赖 std）：

```bash
source ~/cangjie/cangjie.sh
cjc -O2 -Woff unused probe.cj -o probe
./probe
```

`-O2` 不是 `cjpm build` 的选项，需用 `cjc` 直接编译；若必须走 `cjpm`，临时把目标模块/探针的 `override-compile-option` 加上 `-O2` 测完还原（`cjpm` 默认 `-O0` 与 `-O2` 的取舍以实际命令输出为准，不要凭猜）。

## 2. 单文件探针模板（比较两种写法）

```cangjie
import std.time.*

func nowNs(): Int64 {
    DateTime.now().toUnixTimeStamp().toNanoseconds()
}

func bench(name: String, iters: Int64, f: () -> Int64): Int64 {
    var sink = 0
    for (_ in 0..(iters / 10)) {          // 预热
        sink += f()
    }
    let t0 = nowNs()
    for (_ in 0..iters) {
        sink += f()
    }
    let dt = nowNs() - t0
    println('${name}: ${dt / iters} ns/op (sink=${sink})')
    dt
}

main(): Int64 {
    let a = Array<Byte>(64, repeat: 1u8)
    let b = Array<Byte>(64, repeat: 2u8)
    // 注意：f 里必须用返回值（sink），否则 -O2 可能删掉整个循环
    bench('lambda concat', 200_000) {
        Int64(Array<Byte>(a.size + b.size) { i =>
            if (i < a.size) { a[i] } else { b[i - a.size] }
        }[0])
    }
    bench('repeat + copyTo', 200_000) {
        let r = Array<Byte>(a.size + b.size, repeat: 0u8)
        a.copyTo(r, 0, 0, a.size)
        b.copyTo(r, 0, a.size, b.size)
        Int64(r[0])
    }
    0
}
```

要点：

- `iters` 取 10^5 ~ 10^6（按单次耗时调，总时长 0.1~1 s 量级最稳）；
- 每种写法至少 3 组输入规模（如 64B / 1KB）或开关对照；
- 结果封装到普通数组/局部值再返回（如 `Int64(r[0])`），避免 `Array` 是引用类型导致「返回数组」被优化掉；
- 计时用 `DateTime.now().toUnixTimeStamp().toNanoseconds()`（`f_cache` / `f_io` 已在用），或在 `f_base` 提供的计时设施上封装。
- **读数低到 1~2 ns 要警惕**：结果不依赖迭代、只被读取到本地量时，-O2 可能把分配/循环提升或消除；让输入随下标变化（`b[i & 63]`）并把结果计入 sink，必要时把 sink 写到输出文件后再核对量级是否合理。

## 3. 模块级探针（调真实 API）

目标模块在 workspace 内（`{path = "../f_xxx"}`）。在 `.autocode/perf/<name>/` 建临时 cjpm 模块：

```toml
[dependencies]
  "fountain::f_xxx" = {path = "../../../f_xxx"}
[package]
  cjc-version = "1.2.0"
  name = "f_xxx_perf"
  output-type = "executable"
  src-dir = "src"
```

`cjpm run` 同样默认 `-O0`。要 `-O2`，直接 `cjc -O2 --package f_xxx_perf src/bench.cj -o bench`（确认依赖库路径可被加载；模块多时把 `.so` 所在 `target/release/bin` 加进 `LD_LIBRARY_PATH`），或临时改临时模块的 `compile-option = "--dy-std -O2"` 后用 `cjpm run`（**探针模块在 `.autocode/`，不碰目标模块的 cjpm.toml**）。

多模块探针需要注意：

- `cjpm` 首次构建会把依赖链编一遍（分钟级），增量构建快，改探针后不必重建依赖；
- 依赖是动态库时，`LD_LIBRARY_PATH` 要带上各 `f_*/target/release/bin`（按仓库既有运行脚本的搜索顺序）；
- 随机数/时间相关输入：测吞吐时用固定种子与固定输入，避免把随机波动当性能差异。

## 4. 统计口径

- 至少跑 3 次取中位数（机器噪声 / 调度导致单次偏差）；
- 报告里给绝对值（ns/op 或 MB/s）+ 倍数 + 每次运行的数字，而不只给倍数；
- 测量前固定 CPU 频率、关闭其它重负载时说明；差异 < 10% 且方差大时写「无显著差异」；
- 内存看 `getAllocatedHeapSize()` / RSS（见 `fountain-review/references/memory-optimization.md`），不要只看耗时。

## 5. 已建立的基线案例（本仓库实测，可作对照）

| 场景 | 写法 | -O2 结果 |
| --- | --- | --- |
| Byte 拼接 64B | `Array<T>(n){i => if(i<a.size){a[i]}else{b[i-a.size]}}` | 159 ns/op |
| Byte 拼接 64B | `Array<Byte>(n, repeat: 0u8)` + 两段 `copyTo` | 60 ns/op |
| Byte 拼接 1KB | lambda 写法 | 1575 ns/op |
| Byte 拼接 1KB | `repeat` + `copyTo` | 909 ns/op |
| 枚举拼接 32 | lambda 写法 | 257 ns/op |
| 枚举拼接 32 | `repeat` + `copyTo` | 118 ns/op |

结论：`copyTo` 在所有场景不劣，字符串/数组拼接类收益 1.7~2.6 倍——这是「数组复制用 `copyTo`/`clone`」规则的实测依据。

## 6. 瓶颈定位手段

- 先分段计时（把函数按阶段插桩），再决定是否上采样剖析；
- 关注分配：热点里每次调用新分配 `Array` / `String` / `ArrayList` 往往是主因（`clone()`、`toArray()`、插值串、`Array(n){...}`）；
- 锁竞争：记录等锁时间与临界区耗时占比；临界区内做 I/O / 解析 / 回调优先移出；
- 对「改成更底层写法」的直觉：先用探针做 A/B，数据不支持的方案只写进「待验证假设」。
