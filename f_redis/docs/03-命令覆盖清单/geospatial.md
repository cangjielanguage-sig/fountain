# 地理空间（Geospatial） · `GeospatialCommand`

基于有序集合的地理命令：`GEOADD`/`GEOPOS`/`GEODIST`/`GEOSEARCH` 与已弃用的 `GEORADIUS` 家族（保留以兼容旧服务端）。

- Redis 命令组：`geo`
- 返回类型：已定 **4** 条 / 待核定 **6** 条（`T`）
- 命令数：**10**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `GEOADD` | `geoadd` | `GEOADD key [NX \| XX] CH longitude latitude member ...` | O(log(N) ) for each item added, where N is t… | `W · 1` | `Int64` | 3.2.0 |
| `GEODIST` | `geodist` | `GEODIST key member1 member2 [M \| KM \| FT \| MI]` | O(1) | `R · 1` | `?Float64` | 3.2.0 |
| `GEOHASH` | `geohash` | `GEOHASH key [member ...]` | O(1) for each member requested | `R · 1` | `ArrayList<?String>` | 3.2.0 |
| `GEOPOS` | `geopos` | `GEOPOS key [member ...]` | O(1) for each member requested | `R · 1` | `ArrayList<?(Float64, Float64)>`（待核定） | 3.2.0 |
| `GEORADIUS` | `georadius` | `GEORADIUS key longitude latitude radius M \| KM \| FT \| MI WITHCOORD WITHDIST WITHHASH [COUNT count ANY] [ASC \| DESC] [STORE key \| STOREDIST key]` | O(N+log(M) ) where N is the number of elemen… | `W · 1,kw:STORE,kw:STOREDIST,(incomplete)` | `ArrayList<String>`（待核定） | 3.2.0 |
| `GEORADIUSBYMEMBER` | `georadiusbymember` | `GEORADIUSBYMEMBER key member radius M \| KM \| FT \| MI WITHCOORD WITHDIST WITHHASH [COUNT count ANY] [ASC \| DESC] [STORE key \| STOREDIST key]` | O(N+log(M) ) where N is the number of elemen… | `W · 1,kw:STORE,kw:STOREDIST,(incomplete)` | `ArrayList<String>`（待核定） | 3.2.0 |
| `GEORADIUSBYMEMBER_RO` | `georadiusbymemberRo` | `GEORADIUSBYMEMBER_RO key member radius M \| KM \| FT \| MI WITHCOORD WITHDIST WITHHASH [COUNT count ANY] [ASC \| DESC]` | O(N+log(M) ) where N is the number of elemen… | `R · 1` | `ArrayList<String>`（待核定） | 3.2.10 |
| `GEORADIUS_RO` | `georadiusRo` | `GEORADIUS_RO key longitude latitude radius M \| KM \| FT \| MI WITHCOORD WITHDIST WITHHASH [COUNT count ANY] [ASC \| DESC]` | O(N+log(M) ) where N is the number of elemen… | `R · 1` | `ArrayList<String>`（待核定） | 3.2.10 |
| `GEOSEARCH` | `geosearch` | `GEOSEARCH key FROMMEMBER member \| FROMLONLAT longitude latitude BYRADIUS radius M \| KM \| FT \| MI \| BYBOX width height M \| KM \| FT \| MI [ASC \| DESC] [COUNT count ANY] WITHCOORD WITHDIST WITHHASH` | O(N+log(M) ) where N is the number of elemen… | `R · 1` | `ArrayList<String>`（待核定） | 6.2.0 |
| `GEOSEARCHSTORE` | `geosearchstore` | `GEOSEARCHSTORE destination source FROMMEMBER member \| FROMLONLAT longitude latitude BYRADIUS radius M \| KM \| FT \| MI \| BYBOX width height M \| KM \| FT \| MI [ASC \| DESC] [COUNT count ANY] STOREDIST` | O(N+log(M) ) where N is the number of elemen… | `W · 1,2` | `Int64` | 6.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface GeospatialCommand {
    func geoadd(
        key: String,
        nx!: Bool = false,
        xx!: Bool = false,
        change!: Bool = false,
        longitude: Float64,
        latitude: Float64,
        member: String
    ): Int64
    func geodist(
        key: String,
        member1: String,
        member2: String,
        m!: Bool = false,
        km!: Bool = false,
        ft!: Bool = false,
        mi!: Bool = false
    ): ?Float64
    func geohash(key: String, members!: Array<String> = []): ArrayList<?String>
    func geopos(key: String, members!: Array<String> = []): ArrayList<?(Float64, Float64)>  // 返回类型待核定
    func georadius(
        key: String,
        longitude: Float64,
        latitude: Float64,
        radius: Float64,
        m!: Bool = false,
        km!: Bool = false,
        ft!: Bool = false,
        mi!: Bool = false,
        withcoord!: Bool = false,
        withdist!: Bool = false,
        withhash!: Bool = false,
        count!: ?Int64 = None,
        any!: Bool = false,
        asc!: Bool = false,
        desc!: Bool = false,
        storekey!: ?String = None,
        storedistkey!: ?String = None
    ): ArrayList<String>  // 返回类型待核定
    func georadiusbymember(
        key: String,
        member: String,
        radius: Float64,
        m!: Bool = false,
        km!: Bool = false,
        ft!: Bool = false,
        mi!: Bool = false,
        withcoord!: Bool = false,
        withdist!: Bool = false,
        withhash!: Bool = false,
        count!: ?Int64 = None,
        any!: Bool = false,
        asc!: Bool = false,
        desc!: Bool = false,
        storekey!: ?String = None,
        storedistkey!: ?String = None
    ): ArrayList<String>  // 返回类型待核定
    func georadiusbymemberRo(
        key: String,
        member: String,
        radius: Float64,
        m!: Bool = false,
        km!: Bool = false,
        ft!: Bool = false,
        mi!: Bool = false,
        withcoord!: Bool = false,
        withdist!: Bool = false,
        withhash!: Bool = false,
        count!: ?Int64 = None,
        any!: Bool = false,
        asc!: Bool = false,
        desc!: Bool = false
    ): ArrayList<String>  // 返回类型待核定
    func georadiusRo(
        key: String,
        longitude: Float64,
        latitude: Float64,
        radius: Float64,
        m!: Bool = false,
        km!: Bool = false,
        ft!: Bool = false,
        mi!: Bool = false,
        withcoord!: Bool = false,
        withdist!: Bool = false,
        withhash!: Bool = false,
        count!: ?Int64 = None,
        any!: Bool = false,
        asc!: Bool = false,
        desc!: Bool = false
    ): ArrayList<String>  // 返回类型待核定
    func geosearch(
        key: String,
        frommemberMember!: ?String = None,
        fromlonlatLongitude!: ?Float64 = None,
        fromlonlatLatitude!: ?Float64 = None,
        byradiusRadius!: ?Float64 = None,
        m!: Bool = false,
        km!: Bool = false,
        ft!: Bool = false,
        mi!: Bool = false,
        byboxWidth!: ?Float64 = None,
        height!: ?Float64 = None,
        m2!: Bool = false,
        km2!: Bool = false,
        ft2!: Bool = false,
        mi2!: Bool = false,
        asc!: Bool = false,
        desc!: Bool = false,
        count!: ?Int64 = None,
        any!: Bool = false,
        withcoord!: Bool = false,
        withdist!: Bool = false,
        withhash!: Bool = false
    ): ArrayList<String>  // 返回类型待核定
    func geosearchstore(
        destination: String,
        source: String,
        frommemberMember!: ?String = None,
        fromlonlatLongitude!: ?Float64 = None,
        fromlonlatLatitude!: ?Float64 = None,
        byradiusRadius!: ?Float64 = None,
        m!: Bool = false,
        km!: Bool = false,
        ft!: Bool = false,
        mi!: Bool = false,
        byboxWidth!: ?Float64 = None,
        height!: ?Float64 = None,
        m2!: Bool = false,
        km2!: Bool = false,
        ft2!: Bool = false,
        mi2!: Bool = false,
        asc!: Bool = false,
        desc!: Bool = false,
        count!: ?Int64 = None,
        any!: Bool = false,
        storedist!: Bool = false
    ): Int64
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
