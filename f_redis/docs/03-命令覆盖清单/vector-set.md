# 向量集（Vector set） · `VectorSetCommand`

向量集（Redis 8.0 引入的 `V*` 命令族）：向量与属性的增删改查、相似度检索（`VSIM`）、秩查询与量化信息。

- Redis 命令组：`vector_set`
- 返回类型：已定 **9** 条 / 待核定 **4** 条（`T`）
- 命令数：**13**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `VADD` | `vadd` | `VADD key [REDUCE dim] FP32 \| VALUES vector element CAS [NOQUANT \| BIN \| Q8] [EF build-exploration-factor] [SETATTR attributes] [M numlinks]` | — | `W · 1` | `Bool` | 8.0.0 |
| `VCARD` | `vcard` | `VCARD key` | — | `R · 1` | `Int64` | 8.0.0 |
| `VDIM` | `vdim` | `VDIM key` | — | `R · 1` | `Int64` | 8.0.0 |
| `VEMB` | `vemb` | `VEMB key element RAW` | — | `R · 1` | `ArrayList<Float64>`（待核定） | 8.0.0 |
| `VGETATTR` | `vgetattr` | `VGETATTR key element` | — | `R · 1` | `?String` | 8.0.0 |
| `VINFO` | `vinfo` | `VINFO key` | — | `R · 1` | `HashMap<String, String>` | 8.0.0 |
| `VISMEMBER` | `vismember` | `VISMEMBER key element` | — | `R · 1` | `Bool` | 8.2.0 |
| `VLINKS` | `vlinks` | `VLINKS key element WITHSCORES` | — | `R · 1` | `ArrayList<ArrayList<String>>`（待核定） | 8.0.0 |
| `VRANDMEMBER` | `vrandmember` | `VRANDMEMBER key [count]` | — | `R · 1` | `?String`（待核定） | 8.0.0 |
| `VRANGE` | `vrange` | `VRANGE key start end [count]` | — | `R · 1` | `ArrayList<String>` | 8.4.0 |
| `VREM` | `vrem` | `VREM key element` | — | `W · 1` | `Bool` | 8.0.0 |
| `VSETATTR` | `vsetattr` | `VSETATTR key element json` | — | `W · 1` | `Bool` | 8.0.0 |
| `VSIM` | `vsim` | `VSIM key ELE \| FP32 \| VALUES vector_or_element WITHSCORES WITHATTRIBS [COUNT count] [EPSILON max_distance] [EF search-exploration-factor] [FILTER expression] [FILTER-EF max-filtering-effort] TRUTH NOTHREAD` | — | `R · 1` | `ArrayList<String>`（待核定） | 8.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface VectorSetCommand {
    func vadd(
        key: String,
        reduceDim!: ?Int64 = None,
        fp32!: Bool = false,
        values!: Bool = false,
        vector: String,
        element: String,
        cas!: Bool = false,
        noquant!: Bool = false,
        bin!: Bool = false,
        q8!: Bool = false,
        efBuildExplorationFactor!: ?Int64 = None,
        setattrAttributes!: ?String = None,
        numlinks!: ?Int64 = None
    ): Bool
    func vcard(key: String): Int64
    func vdim(key: String): Int64
    func vemb(key: String, element: String, raw!: Bool = false): ArrayList<Float64>  // 返回类型待核定
    func vgetattr(key: String, element: String): ?String
    func vinfo(key: String): HashMap<String, String>
    func vismember(key: String, element: String): Bool
    func vlinks(
        key: String,
        element: String,
        withscores!: Bool = false
    ): ArrayList<ArrayList<String>>  // 返回类型待核定
    func vrandmember(key: String, count!: ?Int64 = None): ?String  // 返回类型待核定
    func vrange(
        key: String,
        start: String,
        end: String,
        count!: ?Int64 = None
    ): ArrayList<String>
    func vrem(key: String, element: String): Bool
    func vsetattr(key: String, element: String, json: String): Bool
    func vsim(
        key: String,
        ele!: Bool = false,
        fp32!: Bool = false,
        values!: Bool = false,
        vectorOrElement: String,
        withscores!: Bool = false,
        withattribs!: Bool = false,
        count!: ?Int64 = None,
        epsilonMaxDistance!: ?Float64 = None,
        efSearchExplorationFactor!: ?Int64 = None,
        filterExpression!: ?String = None,
        maxFilteringEffort!: ?Int64 = None,
        truth!: Bool = false,
        nothread!: Bool = false
    ): ArrayList<String>  // 返回类型待核定
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
