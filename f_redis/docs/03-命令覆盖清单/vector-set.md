# 向量集（Vector set） · `VectorSetCommand`

向量集（Redis 8.0 引入的 `V*` 命令族）：向量与属性的增删改查、相似度检索（`VSIM`）、秩查询与量化信息。

- Redis 命令组：`vector_set`
- 返回类型：已定 **0** 条 / 待核定 **13** 条（`T`）
- 命令数：**13**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `VADD` | `vadd` | `VADD key [REDUCE dim] FP32 \| VALUES vector element CAS [NOQUANT \| BIN \| Q8] [EF build-exploration-factor] [SETATTR attributes] [M numlinks]` | — | `W · 1` | `T`（待核定） | 8.0.0 |
| `VCARD` | `vcard` | `VCARD key` | — | `R · 1` | `T`（待核定） | 8.0.0 |
| `VDIM` | `vdim` | `VDIM key` | — | `R · 1` | `T`（待核定） | 8.0.0 |
| `VEMB` | `vemb` | `VEMB key element RAW` | — | `R · 1` | `T`（待核定） | 8.0.0 |
| `VGETATTR` | `vgetattr` | `VGETATTR key element` | — | `R · 1` | `T`（待核定） | 8.0.0 |
| `VINFO` | `vinfo` | `VINFO key` | — | `R · 1` | `T`（待核定） | 8.0.0 |
| `VISMEMBER` | `vismember` | `VISMEMBER key element` | — | `R · 1` | `T`（待核定） | 8.2.0 |
| `VLINKS` | `vlinks` | `VLINKS key element WITHSCORES` | — | `R · 1` | `T`（待核定） | 8.0.0 |
| `VRANDMEMBER` | `vrandmember` | `VRANDMEMBER key [count]` | — | `R · 1` | `T`（待核定） | 8.0.0 |
| `VRANGE` | `vrange` | `VRANGE key start end [count]` | — | `R · 1` | `T`（待核定） | 8.4.0 |
| `VREM` | `vrem` | `VREM key element` | — | `W · 1` | `T`（待核定） | 8.0.0 |
| `VSETATTR` | `vsetattr` | `VSETATTR key element json` | — | `W · 1` | `T`（待核定） | 8.0.0 |
| `VSIM` | `vsim` | `VSIM key ELE \| FP32 \| VALUES vector_or_element WITHSCORES WITHATTRIBS [COUNT count] [EPSILON max_distance] [EF search-exploration-factor] [FILTER expression] [FILTER-EF max-filtering-effort] TRUTH NOTHREAD` | — | `R · 1` | `T`（待核定） | 8.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface VectorSetCommand {
    func vadd(args: Array<String>): T  // 返回类型待核定
    func vcard(args: Array<String>): T  // 返回类型待核定
    func vdim(args: Array<String>): T  // 返回类型待核定
    func vemb(args: Array<String>): T  // 返回类型待核定
    func vgetattr(args: Array<String>): T  // 返回类型待核定
    func vinfo(args: Array<String>): T  // 返回类型待核定
    func vismember(args: Array<String>): T  // 返回类型待核定
    func vlinks(args: Array<String>): T  // 返回类型待核定
    func vrandmember(args: Array<String>): T  // 返回类型待核定
    func vrange(args: Array<String>): T  // 返回类型待核定
    func vrem(args: Array<String>): T  // 返回类型待核定
    func vsetattr(args: Array<String>): T  // 返回类型待核定
    func vsim(args: Array<String>): T  // 返回类型待核定
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
