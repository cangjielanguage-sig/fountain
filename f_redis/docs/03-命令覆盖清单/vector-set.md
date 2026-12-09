# 向量集（Vector set） · `VectorSetCommand`

向量集（Redis 8.0 引入的 `V*` 命令族）：向量与属性的增删改查、相似度检索（`VSIM`）、秩查询与量化信息。

- Redis 命令组：`vector_set`
- 命令数：**13**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `VADD` | `vadd` | `VADD key [REDUCE dim] FP32 \| VALUES vector element CAS [NOQUANT \| BIN \| Q8] [EF build-exploration-factor] [SETATTR attributes] [M numlinks]` | — | `W · 1` | 8.0.0 |
| `VCARD` | `vcard` | `VCARD key` | — | `R · 1` | 8.0.0 |
| `VDIM` | `vdim` | `VDIM key` | — | `R · 1` | 8.0.0 |
| `VEMB` | `vemb` | `VEMB key element RAW` | — | `R · 1` | 8.0.0 |
| `VGETATTR` | `vgetattr` | `VGETATTR key element` | — | `R · 1` | 8.0.0 |
| `VINFO` | `vinfo` | `VINFO key` | — | `R · 1` | 8.0.0 |
| `VISMEMBER` | `vismember` | `VISMEMBER key element` | — | `R · 1` | 8.2.0 |
| `VLINKS` | `vlinks` | `VLINKS key element WITHSCORES` | — | `R · 1` | 8.0.0 |
| `VRANDMEMBER` | `vrandmember` | `VRANDMEMBER key [count]` | — | `R · 1` | 8.0.0 |
| `VRANGE` | `vrange` | `VRANGE key start end [count]` | — | `R · 1` | 8.4.0 |
| `VREM` | `vrem` | `VREM key element` | — | `W · 1` | 8.0.0 |
| `VSETATTR` | `vsetattr` | `VSETATTR key element json` | — | `W · 1` | 8.0.0 |
| `VSIM` | `vsim` | `VSIM key ELE \| FP32 \| VALUES vector_or_element WITHSCORES WITHATTRIBS [COUNT count] [EPSILON max_distance] [EF search-exploration-factor] [FILTER expression] [FILTER-EF max-filtering-effort] TRUTH NOTHREAD` | — | `R · 1` | 8.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface VectorSetCommand {
    func vadd(args: Array<String>): RedisValue
    func vcard(args: Array<String>): RedisValue
    func vdim(args: Array<String>): RedisValue
    func vemb(args: Array<String>): RedisValue
    func vgetattr(args: Array<String>): RedisValue
    func vinfo(args: Array<String>): RedisValue
    func vismember(args: Array<String>): RedisValue
    func vlinks(args: Array<String>): RedisValue
    func vrandmember(args: Array<String>): RedisValue
    func vrange(args: Array<String>): RedisValue
    func vrem(args: Array<String>): RedisValue
    func vsetattr(args: Array<String>): RedisValue
    func vsim(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
