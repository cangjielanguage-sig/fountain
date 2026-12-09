# 地理空间（Geospatial） · `GeospatialCommand`

基于有序集合的地理命令：`GEOADD`/`GEOPOS`/`GEODIST`/`GEOSEARCH` 与已弃用的 `GEORADIUS` 家族（保留以兼容旧服务端）。

- Redis 命令组：`geo`
- 返回类型：已定 **0** 条 / 待核定 **10** 条（`T`）
- 命令数：**10**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `GEOADD` | `geoadd` | `GEOADD key [NX \| XX] CH longitude latitude member ...` | O(log(N) ) for each item added, where N is t… | `W · 1` | `T`（待核定） | 3.2.0 |
| `GEODIST` | `geodist` | `GEODIST key member1 member2 [M \| KM \| FT \| MI]` | O(1) | `R · 1` | `T`（待核定） | 3.2.0 |
| `GEOHASH` | `geohash` | `GEOHASH key [member ...]` | O(1) for each member requested | `R · 1` | `T`（待核定） | 3.2.0 |
| `GEOPOS` | `geopos` | `GEOPOS key [member ...]` | O(1) for each member requested | `R · 1` | `T`（待核定） | 3.2.0 |
| `GEORADIUS` | `georadius` | `GEORADIUS key longitude latitude radius M \| KM \| FT \| MI WITHCOORD WITHDIST WITHHASH [COUNT count ANY] [ASC \| DESC] [STORE key \| STOREDIST key]` | O(N+log(M) ) where N is the number of elemen… | `W · 1,kw:STORE,kw:STOREDIST,(incomplete)` | `T`（待核定） | 3.2.0 |
| `GEORADIUSBYMEMBER` | `georadiusbymember` | `GEORADIUSBYMEMBER key member radius M \| KM \| FT \| MI WITHCOORD WITHDIST WITHHASH [COUNT count ANY] [ASC \| DESC] [STORE key \| STOREDIST key]` | O(N+log(M) ) where N is the number of elemen… | `W · 1,kw:STORE,kw:STOREDIST,(incomplete)` | `T`（待核定） | 3.2.0 |
| `GEORADIUSBYMEMBER_RO` | `georadiusbymemberRo` | `GEORADIUSBYMEMBER_RO key member radius M \| KM \| FT \| MI WITHCOORD WITHDIST WITHHASH [COUNT count ANY] [ASC \| DESC]` | O(N+log(M) ) where N is the number of elemen… | `R · 1` | `T`（待核定） | 3.2.10 |
| `GEORADIUS_RO` | `georadiusRo` | `GEORADIUS_RO key longitude latitude radius M \| KM \| FT \| MI WITHCOORD WITHDIST WITHHASH [COUNT count ANY] [ASC \| DESC]` | O(N+log(M) ) where N is the number of elemen… | `R · 1` | `T`（待核定） | 3.2.10 |
| `GEOSEARCH` | `geosearch` | `GEOSEARCH key FROMMEMBER member \| FROMLONLAT longitude latitude BYRADIUS radius M \| KM \| FT \| MI \| BYBOX width height M \| KM \| FT \| MI [ASC \| DESC] [COUNT count ANY] WITHCOORD WITHDIST WITHHASH` | O(N+log(M) ) where N is the number of elemen… | `R · 1` | `T`（待核定） | 6.2.0 |
| `GEOSEARCHSTORE` | `geosearchstore` | `GEOSEARCHSTORE destination source FROMMEMBER member \| FROMLONLAT longitude latitude BYRADIUS radius M \| KM \| FT \| MI \| BYBOX width height M \| KM \| FT \| MI [ASC \| DESC] [COUNT count ANY] STOREDIST` | O(N+log(M) ) where N is the number of elemen… | `W · 1,2` | `T`（待核定） | 6.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface GeospatialCommand {
    func geoadd(args: Array<String>): T  // 返回类型待核定
    func geodist(args: Array<String>): T  // 返回类型待核定
    func geohash(args: Array<String>): T  // 返回类型待核定
    func geopos(args: Array<String>): T  // 返回类型待核定
    func georadius(args: Array<String>): T  // 返回类型待核定
    func georadiusbymember(args: Array<String>): T  // 返回类型待核定
    func georadiusbymemberRo(args: Array<String>): T  // 返回类型待核定
    func georadiusRo(args: Array<String>): T  // 返回类型待核定
    func geosearch(args: Array<String>): T  // 返回类型待核定
    func geosearchstore(args: Array<String>): T  // 返回类型待核定
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
