# 搜索（RediSearch） · `SearchCommand`

RediSearch 模块的 `FT.*` 命令：索引创建/别名、`FT.SEARCH`/`FT.AGGREGATE` 查询、`FT.CURSOR` 游标、`FT.PROFILE` 诊断、`FT._LIST` 等。

- Redis 命令组：`search`, `suggestion`
- 返回类型：已定 **0** 条 / 待核定 **39** 条（`T`）
- 命令数：**39**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `FT.AGGREGATE` | `ftAggregate` | `FT.AGGREGATE index query VERBATIM [LOAD count field ...] [TIMEOUT timeout] LOAD * [GROUPBY nargs property ... [REDUCE COUNT \| COUNT_DISTINCT \| COUNT_DISTINCTISH \| SUM \| MIN \| MAX \| AVG \| STDDEV \| QUANTILE \| TOLIST \| FIRST_VALUE \| RANDOM_SAMPLE nargs arg ... \| COLLECT nargs FIELDS num_fields field ... \| FIELDS * [SORTBY nargs field [ASC \| DESC] ...] [LIMIT offset count] DISTINCT [AS name] ...] ...] [SORTBY nargs [property ASC \| DESC ...] [MAX num]] [APPLY exists  log  abs  ceil  floor  log2  exp  sqrt  upper  lower  startswith  contains  strlen  substr  format  matched_terms  split  timefmt  parsetime  day  hour  minute  month  dayofweek  dayofmonth  dayofyear  year  monthofyear  geodistance  AS name ...] [LIMIT offset num] [FILTER filter] [WITHCURSOR [COUNT read_size] [MAXIDLE idle_time]] [PARAMS nargs name value ...] [DIALECT dialect]` | O(1) | `R · —` | `T`（待核定） | 1.1.0 |
| `FT.ALIASADD` | `ftAliasadd` | `FT.ALIASADD alias index` | O(1) | `W · —` | `T`（待核定） | 1.0.0 |
| `FT.ALIASDEL` | `ftAliasdel` | `FT.ALIASDEL alias` | O(1) | `W · —` | `T`（待核定） | 1.0.0 |
| `FT.ALIASLIST` | `ftAliaslist` | `FT.ALIASLIST index` | O(N) where N is the number of aliases | `R · —` | `T`（待核定） | 8.10.0 |
| `FT.ALIASUPDATE` | `ftAliasupdate` | `FT.ALIASUPDATE alias index` | O(1) | `W · —` | `T`（待核定） | 1.0.0 |
| `FT.ALTER` | `ftAlter` | `FT.ALTER index SKIPINITIALSCAN SCHEMA ADD field options` | O(N) where N is the number of keys in the ke… | `W · —` | `T`（待核定） | 1.0.0 |
| `FT.CONFIG GET` | `ftConfigGet` | `FT.CONFIG GET option` | O(1) | `R · —` | `T`（待核定） | 1.0.0 |
| `FT.CONFIG HELP` | `ftConfigHelp` | `FT.CONFIG HELP option` | O(1) | `R · —` | `T`（待核定） | 1.0.0 |
| `FT.CONFIG SET` | `ftConfigSet` | `FT.CONFIG SET option value` | O(1) | `W · —` | `T`（待核定） | 1.0.0 |
| `FT.CREATE` | `ftCreate` | `FT.CREATE index [ON HASH \| JSON] [INDEXALL ENABLE \| DISABLE] [PREFIX count prefix ...] [FILTER filter] [LANGUAGE default_lang] [LANGUAGE_FIELD lang_attribute] [SCORE default_score] [SCORE_FIELD score_attribute] [PAYLOAD_FIELD payload_attribute] MAXTEXTFIELDS [TEMPORARY seconds] NOOFFSETS NOHL NOFIELDS NOFREQS [STOPWORDS count [stopword ...]] SKIPINITIALSCAN SCHEMA field_name [AS alias] TEXT \| TAG \| NUMERIC \| GEO \| GEOSHAPE \| VECTOR WITHSUFFIXTRIE INDEXEMPTY INDEXMISSING [SORTABLE UNF] NOINDEX ...` | O(K) at creation where K is the number of fi… | `W · —` | `T`（待核定） | 1.0.0 |
| `FT.CURSOR DEL` | `ftCursorDel` | `FT.CURSOR DEL index cursor_id` | O(1) | `R · —` | `T`（待核定） | 1.1.0 |
| `FT.CURSOR READ` | `ftCursorRead` | `FT.CURSOR READ index cursor_id [COUNT read size]` | O(1) | `R · —` | `T`（待核定） | 1.1.0 |
| `FT.DICTADD` | `ftDictadd` | `FT.DICTADD dict term ...` | O(1) | `W · —` | `T`（待核定） | 1.4.0 |
| `FT.DICTDEL` | `ftDictdel` | `FT.DICTDEL dict term ...` | O(1) | `W · —` | `T`（待核定） | 1.4.0 |
| `FT.DICTDUMP` | `ftDictdump` | `FT.DICTDUMP dict` | O(N) , where N is the size of the dictionary | `R · —` | `T`（待核定） | 1.4.0 |
| `FT.DROPINDEX` | `ftDropindex` | `FT.DROPINDEX index [DD]` | O(1) or O(N) if documents are deleted, where… | `W · —` | `T`（待核定） | 2.0.0 |
| `FT.EXPLAIN` | `ftExplain` | `FT.EXPLAIN index query [DIALECT dialect]` | O(1) | `R · —` | `T`（待核定） | 1.0.0 |
| `FT.EXPLAINCLI` | `ftExplaincli` | `FT.EXPLAINCLI index query [DIALECT dialect]` | O(1) | `R · —` | `T`（待核定） | 1.0.0 |
| `FT.HYBRID` | `ftHybrid` | `FT.HYBRID index SEARCH query [SCORER scorer] [YIELD_SCORE_AS yield_score_as] VSIM field vector [KNN count K k [EF_RUNTIME ef_runtime] [RERANK rerank] [SHARD_K_RATIO shard_k_ratio] [YIELD_SCORE_AS yield_score_as] \| RANGE count RADIUS radius [EPSILON epsilon] [RERANK rerank] [YIELD_SCORE_AS yield_score_as]] [FILTER count filter_expression [POLICY ADHOC \| BATCHES [BATCH_SIZE batch_size_value]]] [COMBINE RRF count [CONSTANT constant] [WINDOW window] \| LINEAR count [ALPHA alpha BETA beta] [WINDOW window] [YIELD_SCORE_AS yield_score_as]] [LIMIT offset num] [SORTBY sortby [ASC \| DESC] \| NOSORT] EXPLAINSCORE [PARAMS nargs name value ...] [TIMEOUT timeout] [FORMAT format] [LOAD count field ...] LOAD * [GROUPBY nproperties property ... [REDUCE COUNT \| COUNT_DISTINCT \| COUNT_DISTINCTISH \| SUM \| MIN \| MAX \| AVG \| STDDEV \| QUANTILE \| TOLIST \| FIRST_VALUE \| RANDOM_SAMPLE nargs arg ... \| COLLECT nargs FIELDS num_fields field ... \| FIELDS * [SORTBY nargs field [ASC \| DESC] ...] [LIMIT offset count] DISTINCT [AS name] ...]] [APPLY exists  log  abs  ceil  floor  log2  exp  sqrt  upper  lower  startswith  contains  strlen  substr  format  matched_terms  split  timefmt  parsetime  day  hour  minute  month  dayofweek  dayofmonth  dayofyear  year  monthofyear  geodistance  AS name ...] [FILTER filter]` | O(N+M) where N is the complexity of the text… | `R · —` | `T`（待核定） | 8.4.0 |
| `FT.INFO` | `ftInfo` | `FT.INFO index` | O(1) | `R · —` | `T`（待核定） | 1.0.0 |
| `FT.PROFILE` | `ftProfile` | `FT.PROFILE index SEARCH \| AGGREGATE \| HYBRID LIMITED QUERY query` | O(N) | `R · —` | `T`（待核定） | 2.2.0 |
| `FT.SEARCH` | `ftSearch` | `FT.SEARCH index query NOCONTENT VERBATIM NOSTOPWORDS WITHSCORES WITHPAYLOADS WITHSORTKEYS [FILTER numeric_field min max ...] [GEOFILTER geo_field lon lat radius m \| km \| mi \| ft ...] [INKEYS count key ...] [INFIELDS count field ...] [RETURN count identifier [AS property] ...] [SUMMARIZE [FIELDS count field ...] [FRAGS num] [LEN fragsize] [SEPARATOR separator]] [HIGHLIGHT [FIELDS count field ...] [TAGS open close]] [SLOP slop] [TIMEOUT timeout] INORDER [LANGUAGE language] [EXPANDER expander] [SCORER scorer] EXPLAINSCORE [PAYLOAD payload] [SORTBY sortby [ASC \| DESC]] [LIMIT offset num] [PARAMS nargs name value ...] [DIALECT dialect]` | O(N) | `R · —` | `T`（待核定） | 1.0.0 |
| `FT.SPELLCHECK` | `ftSpellcheck` | `FT.SPELLCHECK index query [DISTANCE distance] [TERMS INCLUDE \| EXCLUDE dictionary [terms ...]] [DIALECT dialect]` | O(1) | `R · —` | `T`（待核定） | 1.4.0 |
| `FT.SUGADD` | `ftSugadd` | `FT.SUGADD key string score [INCR] [PAYLOAD payload]` | O(1) | `W · 1` | `T`（待核定） | 1.0.0 |
| `FT.SUGDEL` | `ftSugdel` | `FT.SUGDEL key string` | O(1) | `W · 1` | `T`（待核定） | 1.0.0 |
| `FT.SUGGET` | `ftSugget` | `FT.SUGGET key prefix FUZZY WITHSCORES WITHPAYLOADS [MAX max]` | O(1) | `R · 1` | `T`（待核定） | 1.0.0 |
| `FT.SUGLEN` | `ftSuglen` | `FT.SUGLEN key` | O(1) | `R · 1` | `T`（待核定） | 1.0.0 |
| `FT.SYNDUMP` | `ftSyndump` | `FT.SYNDUMP index` | O(1) | `R · —` | `T`（待核定） | 1.2.0 |
| `FT.SYNUPDATE` | `ftSynupdate` | `FT.SYNUPDATE index synonym_group_id SKIPINITIALSCAN term ...` | O(1) | `W · —` | `T`（待核定） | 1.2.0 |
| `FT.TAGVALS` | `ftTagvals` | `FT.TAGVALS index field_name` | O(N) | `R · —` | `T`（待核定） | 1.0.0 |
| `FT._ALIASADDIFNX` | `ftAliasaddifnx` | `FT._ALIASADDIFNX alias index` | O(1) | `W · —` | `T`（待核定） | 1.0.0 |
| `FT._ALIASDELIFX` | `ftAliasdelifx` | `FT._ALIASDELIFX alias` | O(1) | `W · —` | `T`（待核定） | 1.0.0 |
| `FT._ALTERIFNX` | `ftAlterifnx` | `FT._ALTERIFNX index SKIPINITIALSCAN SCHEMA ADD field options` | O(N) where N is the number of keys in the ke… | `W · —` | `T`（待核定） | 1.0.0 |
| `FT._CREATEIFNX` | `ftCreateifnx` | `FT._CREATEIFNX index [ON HASH \| JSON] [INDEXALL ENABLE \| DISABLE] [PREFIX count prefix ...] [FILTER filter] [LANGUAGE default_lang] [LANGUAGE_FIELD lang_attribute] [SCORE default_score] [SCORE_FIELD score_attribute] [PAYLOAD_FIELD payload_attribute] MAXTEXTFIELDS [TEMPORARY seconds] NOOFFSETS NOHL NOFIELDS NOFREQS [STOPWORDS count [stopword ...]] SKIPINITIALSCAN SCHEMA field_name [AS alias] TEXT \| TAG \| NUMERIC \| GEO \| GEOSHAPE \| VECTOR WITHSUFFIXTRIE INDEXEMPTY INDEXMISSING [SORTABLE UNF] NOINDEX ...` | O(K) at creation where K is the number of fi… | `W · —` | `T`（待核定） | 1.0.0 |
| `FT._DROPINDEXIFX` | `ftDropindexifx` | `FT._DROPINDEXIFX index [DD]` | O(1) or O(N) if documents are deleted, where… | `W · —` | `T`（待核定） | 2.0.0 |
| `FT._LIST` | `ftList` | `FT._LIST WITHCLUSTERSTATE` | Without WITHCLUSTERSTATE: O(N), where N is t… | `R · —` | `T`（待核定） | 2.0.0 |
| `_FT.CONFIG GET` | `ftConfigGetLegacy` | `_FT.CONFIG GET option` | O(1) | `R · —` | `T`（待核定） | 1.0.0 |
| `_FT.CONFIG HELP` | `ftConfigHelpLegacy` | `_FT.CONFIG HELP option` | O(1) | `R · —` | `T`（待核定） | 1.0.0 |
| `_FT.CONFIG SET` | `ftConfigSetLegacy` | `_FT.CONFIG SET option value` | O(1) | `W · —` | `T`（待核定） | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface SearchCommand {
    func ftAggregate(args: Array<String>): T  // 返回类型待核定
    func ftAliasadd(args: Array<String>): T  // 返回类型待核定
    func ftAliasdel(args: Array<String>): T  // 返回类型待核定
    func ftAliaslist(args: Array<String>): T  // 返回类型待核定
    func ftAliasupdate(args: Array<String>): T  // 返回类型待核定
    func ftAlter(args: Array<String>): T  // 返回类型待核定
    func ftConfigGet(args: Array<String>): T  // 返回类型待核定
    func ftConfigHelp(args: Array<String>): T  // 返回类型待核定
    func ftConfigSet(args: Array<String>): T  // 返回类型待核定
    func ftCreate(args: Array<String>): T  // 返回类型待核定
    func ftCursorDel(args: Array<String>): T  // 返回类型待核定
    func ftCursorRead(args: Array<String>): T  // 返回类型待核定
    func ftDictadd(args: Array<String>): T  // 返回类型待核定
    func ftDictdel(args: Array<String>): T  // 返回类型待核定
    func ftDictdump(args: Array<String>): T  // 返回类型待核定
    func ftDropindex(args: Array<String>): T  // 返回类型待核定
    func ftExplain(args: Array<String>): T  // 返回类型待核定
    func ftExplaincli(args: Array<String>): T  // 返回类型待核定
    func ftHybrid(args: Array<String>): T  // 返回类型待核定
    func ftInfo(args: Array<String>): T  // 返回类型待核定
    func ftProfile(args: Array<String>): T  // 返回类型待核定
    func ftSearch(args: Array<String>): T  // 返回类型待核定
    func ftSpellcheck(args: Array<String>): T  // 返回类型待核定
    func ftSugadd(args: Array<String>): T  // 返回类型待核定
    func ftSugdel(args: Array<String>): T  // 返回类型待核定
    func ftSugget(args: Array<String>): T  // 返回类型待核定
    func ftSuglen(args: Array<String>): T  // 返回类型待核定
    func ftSyndump(args: Array<String>): T  // 返回类型待核定
    func ftSynupdate(args: Array<String>): T  // 返回类型待核定
    func ftTagvals(args: Array<String>): T  // 返回类型待核定
    func ftAliasaddifnx(args: Array<String>): T  // 返回类型待核定
    func ftAliasdelifx(args: Array<String>): T  // 返回类型待核定
    func ftAlterifnx(args: Array<String>): T  // 返回类型待核定
    func ftCreateifnx(args: Array<String>): T  // 返回类型待核定
    func ftDropindexifx(args: Array<String>): T  // 返回类型待核定
    func ftList(args: Array<String>): T  // 返回类型待核定
    func ftConfigGetLegacy(args: Array<String>): T  // 返回类型待核定
    func ftConfigHelpLegacy(args: Array<String>): T  // 返回类型待核定
    func ftConfigSetLegacy(args: Array<String>): T  // 返回类型待核定
}
```

> 骨架统一用 `args: Array<String>` 形态保证全量覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
