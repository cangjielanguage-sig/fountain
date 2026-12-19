# 搜索（RediSearch） · `SearchCommand`

RediSearch 模块的 `FT.*` 命令：索引创建/别名、`FT.SEARCH`/`FT.AGGREGATE` 查询、`FT.CURSOR` 游标、`FT.PROFILE` 诊断、`FT._LIST` 等。

- Redis 命令组：`search`, `suggestion`
- 返回类型：已定 **27** 条 / 待核定 **12** 条（`T`）
- 命令数：**39**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `FT.AGGREGATE` | `ftAggregate` | `FT.AGGREGATE index query VERBATIM [LOAD count field ...] [TIMEOUT timeout] LOAD * [GROUPBY nargs property ... [REDUCE COUNT \| COUNT_DISTINCT \| COUNT_DISTINCTISH \| SUM \| MIN \| MAX \| AVG \| STDDEV \| QUANTILE \| TOLIST \| FIRST_VALUE \| RANDOM_SAMPLE nargs arg ... \| COLLECT nargs FIELDS num_fields field ... \| FIELDS * [SORTBY nargs field [ASC \| DESC] ...] [LIMIT offset count] DISTINCT [AS name] ...] ...] [SORTBY nargs [property ASC \| DESC ...] [MAX num]] [APPLY exists  log  abs  ceil  floor  log2  exp  sqrt  upper  lower  startswith  contains  strlen  substr  format  matched_terms  split  timefmt  parsetime  day  hour  minute  month  dayofweek  dayofmonth  dayofyear  year  monthofyear  geodistance  AS name ...] [LIMIT offset num] [FILTER filter] [WITHCURSOR [COUNT read_size] [MAXIDLE idle_time]] [PARAMS nargs name value ...] [DIALECT dialect]` | O(1) | `R · —` | `ArrayList<HashMap<String, String>>`（待核定） | 1.1.0 |
| `FT.ALIASADD` | `ftAliasadd` | `FT.ALIASADD alias index` | O(1) | `W · —` | `Bool` | 1.0.0 |
| `FT.ALIASDEL` | `ftAliasdel` | `FT.ALIASDEL alias` | O(1) | `W · —` | `Bool` | 1.0.0 |
| `FT.ALIASLIST` | `ftAliaslist` | `FT.ALIASLIST index` | O(N) where N is the number of aliases | `R · —` | `ArrayList<String>` | 8.10.0 |
| `FT.ALIASUPDATE` | `ftAliasupdate` | `FT.ALIASUPDATE alias index` | O(1) | `W · —` | `Bool` | 1.0.0 |
| `FT.ALTER` | `ftAlter` | `FT.ALTER index SKIPINITIALSCAN SCHEMA ADD field options` | O(N) where N is the number of keys in the ke… | `W · —` | `Bool` | 1.0.0 |
| `FT.CONFIG GET` | `ftConfigGet` | `FT.CONFIG GET option` | O(1) | `R · —` | `HashMap<String, String>` | 1.0.0 |
| `FT.CONFIG HELP` | `ftConfigHelp` | `FT.CONFIG HELP option` | O(1) | `R · —` | `HashMap<String, String>` | 1.0.0 |
| `FT.CONFIG SET` | `ftConfigSet` | `FT.CONFIG SET option value` | O(1) | `W · —` | `Bool` | 1.0.0 |
| `FT.CREATE` | `ftCreate` | `FT.CREATE index [ON HASH \| JSON] [INDEXALL ENABLE \| DISABLE] [PREFIX count prefix ...] [FILTER filter] [LANGUAGE default_lang] [LANGUAGE_FIELD lang_attribute] [SCORE default_score] [SCORE_FIELD score_attribute] [PAYLOAD_FIELD payload_attribute] MAXTEXTFIELDS [TEMPORARY seconds] NOOFFSETS NOHL NOFIELDS NOFREQS [STOPWORDS count [stopword ...]] SKIPINITIALSCAN SCHEMA field_name [AS alias] TEXT \| TAG \| NUMERIC \| GEO \| GEOSHAPE \| VECTOR WITHSUFFIXTRIE INDEXEMPTY INDEXMISSING [SORTABLE UNF] NOINDEX ...` | O(K) at creation where K is the number of fi… | `W · —` | `Bool` | 1.0.0 |
| `FT.CURSOR DEL` | `ftCursorDel` | `FT.CURSOR DEL index cursor_id` | O(1) | `R · —` | `Int64` | 1.1.0 |
| `FT.CURSOR READ` | `ftCursorRead` | `FT.CURSOR READ index cursor_id [COUNT read size]` | O(1) | `R · —` | `T`（待核定） | 1.1.0 |
| `FT.DICTADD` | `ftDictadd` | `FT.DICTADD dict term ...` | O(1) | `W · —` | `Int64` | 1.4.0 |
| `FT.DICTDEL` | `ftDictdel` | `FT.DICTDEL dict term ...` | O(1) | `W · —` | `Int64` | 1.4.0 |
| `FT.DICTDUMP` | `ftDictdump` | `FT.DICTDUMP dict` | O(N) , where N is the size of the dictionary | `R · —` | `ArrayList<String>` | 1.4.0 |
| `FT.DROPINDEX` | `ftDropindex` | `FT.DROPINDEX index [DD]` | O(1) or O(N) if documents are deleted, where… | `W · —` | `Bool` | 2.0.0 |
| `FT.EXPLAIN` | `ftExplain` | `FT.EXPLAIN index query [DIALECT dialect]` | O(1) | `R · —` | `String` | 1.0.0 |
| `FT.EXPLAINCLI` | `ftExplaincli` | `FT.EXPLAINCLI index query [DIALECT dialect]` | O(1) | `R · —` | `ArrayList<String>` | 1.0.0 |
| `FT.HYBRID` | `ftHybrid` | `FT.HYBRID index SEARCH query [SCORER scorer] [YIELD_SCORE_AS yield_score_as] VSIM field vector [KNN count K k [EF_RUNTIME ef_runtime] [RERANK rerank] [SHARD_K_RATIO shard_k_ratio] [YIELD_SCORE_AS yield_score_as] \| RANGE count RADIUS radius [EPSILON epsilon] [RERANK rerank] [YIELD_SCORE_AS yield_score_as]] [FILTER count filter_expression [POLICY ADHOC \| BATCHES [BATCH_SIZE batch_size_value]]] [COMBINE RRF count [CONSTANT constant] [WINDOW window] \| LINEAR count [ALPHA alpha BETA beta] [WINDOW window] [YIELD_SCORE_AS yield_score_as]] [LIMIT offset num] [SORTBY sortby [ASC \| DESC] \| NOSORT] EXPLAINSCORE [PARAMS nargs name value ...] [TIMEOUT timeout] [FORMAT format] [LOAD count field ...] LOAD * [GROUPBY nproperties property ... [REDUCE COUNT \| COUNT_DISTINCT \| COUNT_DISTINCTISH \| SUM \| MIN \| MAX \| AVG \| STDDEV \| QUANTILE \| TOLIST \| FIRST_VALUE \| RANDOM_SAMPLE nargs arg ... \| COLLECT nargs FIELDS num_fields field ... \| FIELDS * [SORTBY nargs field [ASC \| DESC] ...] [LIMIT offset count] DISTINCT [AS name] ...]] [APPLY exists  log  abs  ceil  floor  log2  exp  sqrt  upper  lower  startswith  contains  strlen  substr  format  matched_terms  split  timefmt  parsetime  day  hour  minute  month  dayofweek  dayofmonth  dayofyear  year  monthofyear  geodistance  AS name ...] [FILTER filter]` | O(N+M) where N is the complexity of the text… | `R · —` | `T`（待核定） | 8.4.0 |
| `FT.INFO` | `ftInfo` | `FT.INFO index` | O(1) | `R · —` | `HashMap<String, String>`（待核定） | 1.0.0 |
| `FT.PROFILE` | `ftProfile` | `FT.PROFILE index SEARCH \| AGGREGATE \| HYBRID LIMITED QUERY query` | O(N) | `R · —` | `T`（待核定） | 2.2.0 |
| `FT.SEARCH` | `ftSearch` | `FT.SEARCH index query NOCONTENT VERBATIM NOSTOPWORDS WITHSCORES WITHPAYLOADS WITHSORTKEYS [FILTER numeric_field min max ...] [GEOFILTER geo_field lon lat radius m \| km \| mi \| ft ...] [INKEYS count key ...] [INFIELDS count field ...] [RETURN count identifier [AS property] ...] [SUMMARIZE [FIELDS count field ...] [FRAGS num] [LEN fragsize] [SEPARATOR separator]] [HIGHLIGHT [FIELDS count field ...] [TAGS open close]] [SLOP slop] [TIMEOUT timeout] INORDER [LANGUAGE language] [EXPANDER expander] [SCORER scorer] EXPLAINSCORE [PAYLOAD payload] [SORTBY sortby [ASC \| DESC]] [LIMIT offset num] [PARAMS nargs name value ...] [DIALECT dialect]` | O(N) | `R · —` | `SearchResult`（待核定） | 1.0.0 |
| `FT.SPELLCHECK` | `ftSpellcheck` | `FT.SPELLCHECK index query [DISTANCE distance] [TERMS INCLUDE \| EXCLUDE dictionary [terms ...]] [DIALECT dialect]` | O(1) | `R · —` | `T`（待核定） | 1.4.0 |
| `FT.SUGADD` | `ftSugadd` | `FT.SUGADD key string score [INCR] [PAYLOAD payload]` | O(1) | `W · 1` | `T`（待核定） | 1.0.0 |
| `FT.SUGDEL` | `ftSugdel` | `FT.SUGDEL key string` | O(1) | `W · 1` | `T`（待核定） | 1.0.0 |
| `FT.SUGGET` | `ftSugget` | `FT.SUGGET key prefix FUZZY WITHSCORES WITHPAYLOADS [MAX max]` | O(1) | `R · 1` | `T`（待核定） | 1.0.0 |
| `FT.SUGLEN` | `ftSuglen` | `FT.SUGLEN key` | O(1) | `R · 1` | `T`（待核定） | 1.0.0 |
| `FT.SYNDUMP` | `ftSyndump` | `FT.SYNDUMP index` | O(1) | `R · —` | `T`（待核定） | 1.2.0 |
| `FT.SYNUPDATE` | `ftSynupdate` | `FT.SYNUPDATE index synonym_group_id SKIPINITIALSCAN term ...` | O(1) | `W · —` | `Bool` | 1.2.0 |
| `FT.TAGVALS` | `ftTagvals` | `FT.TAGVALS index field_name` | O(N) | `R · —` | `String` | 1.0.0 |
| `FT._ALIASADDIFNX` | `ftAliasaddifnx` | `FT._ALIASADDIFNX alias index` | O(1) | `W · —` | `Bool` | 1.0.0 |
| `FT._ALIASDELIFX` | `ftAliasdelifx` | `FT._ALIASDELIFX alias` | O(1) | `W · —` | `Bool` | 1.0.0 |
| `FT._ALTERIFNX` | `ftAlterifnx` | `FT._ALTERIFNX index SKIPINITIALSCAN SCHEMA ADD field options` | O(N) where N is the number of keys in the ke… | `W · —` | `Bool` | 1.0.0 |
| `FT._CREATEIFNX` | `ftCreateifnx` | `FT._CREATEIFNX index [ON HASH \| JSON] [INDEXALL ENABLE \| DISABLE] [PREFIX count prefix ...] [FILTER filter] [LANGUAGE default_lang] [LANGUAGE_FIELD lang_attribute] [SCORE default_score] [SCORE_FIELD score_attribute] [PAYLOAD_FIELD payload_attribute] MAXTEXTFIELDS [TEMPORARY seconds] NOOFFSETS NOHL NOFIELDS NOFREQS [STOPWORDS count [stopword ...]] SKIPINITIALSCAN SCHEMA field_name [AS alias] TEXT \| TAG \| NUMERIC \| GEO \| GEOSHAPE \| VECTOR WITHSUFFIXTRIE INDEXEMPTY INDEXMISSING [SORTABLE UNF] NOINDEX ...` | O(K) at creation where K is the number of fi… | `W · —` | `Bool` | 1.0.0 |
| `FT._DROPINDEXIFX` | `ftDropindexifx` | `FT._DROPINDEXIFX index [DD]` | O(1) or O(N) if documents are deleted, where… | `W · —` | `Bool` | 2.0.0 |
| `FT._LIST` | `ftList` | `FT._LIST WITHCLUSTERSTATE` | Without WITHCLUSTERSTATE: O(N), where N is t… | `R · —` | `ArrayList<String>` | 2.0.0 |
| `_FT.CONFIG GET` | `ftConfigGetLegacy` | `_FT.CONFIG GET option` | O(1) | `R · —` | `HashMap<String, String>` | 1.0.0 |
| `_FT.CONFIG HELP` | `ftConfigHelpLegacy` | `_FT.CONFIG HELP option` | O(1) | `R · —` | `HashMap<String, String>` | 1.0.0 |
| `_FT.CONFIG SET` | `ftConfigSetLegacy` | `_FT.CONFIG SET option value` | O(1) | `W · —` | `Bool` | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface SearchCommand {
    func ftAggregate(
        index: String,
        query: String,
        verbatim!: Bool = false,
        counts!: Array<(String, String)> = [],
        timeout!: ?Duration = None,
        loadall!: Bool = false,
        groupbyNargs!: ?Int64 = None,
        propertys!: Array<String> = [],
        reduceToken!: Bool = false,
        count!: Bool = false,
        countDistinct!: Bool = false,
        countDistinctish!: Bool = false,
        sum!: Bool = false,
        min!: Bool = false,
        max!: Bool = false,
        avg!: Bool = false,
        stddev!: Bool = false,
        quantile!: Bool = false,
        tolist!: Bool = false,
        firstValue!: Bool = false,
        randomSample!: Bool = false,
        nargs!: ?Int64 = None,
        args!: Array<String> = [],
        collectToken!: Bool = false,
        nargs2!: ?Int64 = None,
        fieldsFields!: Array<String> = [],
        fieldsall!: Bool = false,
        sortbyToken!: Bool = false,
        nargs3!: ?Int64 = None,
        fields!: Array<(String, String)> = [],
        limitToken!: Bool = false,
        offset!: ?Int64 = None,
        count2!: ?Int64 = None,
        distinct!: Bool = false,
        asCmdName!: ?String = None,
        sortbyNargs!: ?Int64 = None,
        propertys2!: Array<(String, String)> = [],
        maxNum!: ?Int64 = None,
        expressions!: Array<(String, String)> = [],
        limit!: Bool = false,
        offset2!: ?Int64 = None,
        num!: ?Int64 = None,
        filter!: ?String = None,
        withcursor!: Bool = false,
        countReadSize!: ?Int64 = None,
        maxidleIdleTime!: ?Int64 = None,
        params!: Bool = false,
        nargs4!: ?Int64 = None,
        names!: Array<(String, String)> = [],
        dialect!: ?Int64 = None
    ): ArrayList<HashMap<String, String>>  // 返回类型待核定
    func ftAliasadd(alias: String, index: String): Bool
    func ftAliasdel(alias: String): Bool
    func ftAliaslist(index: String): ArrayList<String>
    func ftAliasupdate(alias: String, index: String): Bool
    func ftAlter(
        index: String,
        skipinitialscan!: Bool = false,
        schema!: Bool = false,
        add!: Bool = false,
        field: String,
        options: String
    ): Bool
    func ftConfigGet(option: String): HashMap<String, String>
    func ftConfigHelp(option: String): HashMap<String, String>
    func ftConfigSet(option: String, value: String): Bool
    func ftCreate(
        index: String,
        hash!: Bool = false,
        json!: Bool = false,
        enable!: Bool = false,
        disable!: Bool = false,
        prefixs!: Array<String> = [],
        filter!: ?String = None,
        languageDefaultLang!: ?String = None,
        languageFieldLangAttribute!: ?String = None,
        scoreDefaultScore!: ?Float64 = None,
        scoreFieldScoreAttribute!: ?String = None,
        payloadFieldPayloadAttribute!: ?String = None,
        maxtextfields!: Bool = false,
        temporarySeconds!: ?Float64 = None,
        nooffsets!: Bool = false,
        nohl!: Bool = false,
        nofields!: Bool = false,
        nofreqs!: Bool = false,
        stopwordsStopwords!: Array<String> = [],
        skipinitialscan!: Bool = false,
        schema!: Bool = false,
        fieldName: String,
        asCmdAlias!: ?String = None,
        text!: Bool = false,
        tag!: Bool = false,
        numeric!: Bool = false,
        geo!: Bool = false,
        geoshape!: Bool = false,
        vector!: Bool = false,
        withsuffixtrie!: Bool = false,
        iNDEXEMPTY!: Bool = false,
        indexmissing!: Bool = false,
        sortable!: Bool = false,
        uNF!: Bool = false,
        noindex!: Bool = false
    ): Bool
    func ftCursorDel(index: String, cursorId: Int64): Int64
    func ftCursorRead(index: String, cursorId: Int64, countReadSize!: ?Int64 = None): T  // 返回类型待核定
    func ftDictadd(dict: String, terms: Array<String>): Int64
    func ftDictdel(dict: String, terms: Array<String>): Int64
    func ftDictdump(dict: String): ArrayList<String>
    func ftDropindex(index: String, ddDeleteDocs!: Bool = false): Bool
    func ftExplain(index: String, query: String, dialect!: ?Int64 = None): String
    func ftExplaincli(index: String, query: String, dialect!: ?Int64 = None): ArrayList<String>
    func ftHybrid(
        index: String,
        search!: Bool = false,
        query: String,
        scorer!: ?String = None,
        yieldScoreAs!: ?String = None,
        vsim!: Bool = false,
        field: String,
        vector: String,
        knn!: Bool = false,
        count!: ?Int64 = None,
        k!: ?Int64 = None,
        efRuntime!: ?Int64 = None,
        rerank!: ?String = None,
        shardKRatio!: ?Float64 = None,
        yieldScoreAs2!: ?String = None,
        range!: Bool = false,
        count2!: ?Int64 = None,
        radius!: ?Float64 = None,
        epsilon!: ?Float64 = None,
        rerank2!: ?String = None,
        yieldScoreAs3!: ?String = None,
        filterCount!: ?Int64 = None,
        filterExpression!: ?String = None,
        filterAdhoc!: Bool = false,
        batches!: Bool = false,
        batchSizeValue!: ?Int64 = None,
        combine!: Bool = false,
        rrf!: Bool = false,
        count3!: ?Int64 = None,
        constant!: ?Float64 = None,
        window!: ?Int64 = None,
        linear!: Bool = false,
        count4!: ?Int64 = None,
        alpha!: ?Float64 = None,
        beta!: ?Float64 = None,
        window2!: ?Int64 = None,
        yieldScoreAs4!: ?String = None,
        limit!: Bool = false,
        offset!: ?Int64 = None,
        num!: ?Int64 = None,
        sortby!: ?String = None,
        asc!: Bool = false,
        desc!: Bool = false,
        nosort!: Bool = false,
        explainscore!: Bool = false,
        params!: Bool = false,
        nargs!: ?Int64 = None,
        names!: Array<(String, String)> = [],
        timeout!: ?Duration = None,
        format!: ?String = None,
        counts!: Array<(String, String)> = [],
        loadall!: Bool = false,
        groupby!: Bool = false,
        nproperties!: ?Int64 = None,
        propertys!: Array<String> = [],
        reduceToken!: Bool = false,
        count5!: Bool = false,
        countDistinct!: Bool = false,
        countDistinctish!: Bool = false,
        sum!: Bool = false,
        min!: Bool = false,
        max!: Bool = false,
        avg!: Bool = false,
        stddev!: Bool = false,
        quantile!: Bool = false,
        tolist!: Bool = false,
        firstValue!: Bool = false,
        randomSample!: Bool = false,
        nargs2!: ?Int64 = None,
        args!: Array<String> = [],
        collectToken!: Bool = false,
        nargs3!: ?Int64 = None,
        fieldsFields!: Array<String> = [],
        fieldsall!: Bool = false,
        sortbyToken!: Bool = false,
        nargs4!: ?Int64 = None,
        fields!: Array<(String, String)> = [],
        limitToken!: Bool = false,
        offset2!: ?Int64 = None,
        count6!: ?Int64 = None,
        distinct!: Bool = false,
        asCmdName!: ?String = None,
        expressions!: Array<(String, String)> = [],
        filter!: ?String = None
    ): T  // 返回类型待核定
    func ftInfo(index: String): HashMap<String, String>  // 返回类型待核定
    func ftProfile(
        index: String,
        search!: Bool = false,
        aggregate!: Bool = false,
        hybrid!: Bool = false,
        limited!: Bool = false,
        queryword!: Bool = false,
        query: String
    ): T  // 返回类型待核定
    func ftSearch(
        index: String,
        query: String,
        nocontent!: Bool = false,
        verbatim!: Bool = false,
        nostopwords!: Bool = false,
        withscores!: Bool = false,
        withpayloads!: Bool = false,
        withsortkeys!: Bool = false,
        filterNumericField!: ?String = None,
        min!: ?Float64 = None,
        max!: ?Float64 = None,
        geofilterGeoField!: ?String = None,
        lon!: ?Float64 = None,
        lat!: ?Float64 = None,
        radius!: ?Float64 = None,
        m!: Bool = false,
        km!: Bool = false,
        mi!: Bool = false,
        ft!: Bool = false,
        counts!: Array<(String, String)> = [],
        counts2!: Array<(String, String)> = [],
        counts3!: Array<(String, String)> = [],
        summarize!: Bool = false,
        counts4!: Array<(String, String)> = [],
        fragsNum!: ?Int64 = None,
        lenFragsize!: ?Int64 = None,
        separator!: ?String = None,
        highlight!: Bool = false,
        counts5!: Array<(String, String)> = [],
        tags!: Bool = false,
        openCmd!: ?String = None,
        close!: ?String = None,
        slop!: ?Int64 = None,
        timeout!: ?Duration = None,
        inorder!: Bool = false,
        language!: ?String = None,
        expander!: ?String = None,
        scorer!: ?String = None,
        explainscore!: Bool = false,
        payload!: ?String = None,
        sortby!: ?String = None,
        asc!: Bool = false,
        desc!: Bool = false,
        limit!: Bool = false,
        offset!: ?Int64 = None,
        num!: ?Int64 = None,
        params!: Bool = false,
        nargs!: ?Int64 = None,
        names!: Array<(String, String)> = [],
        dialect!: ?Int64 = None
    ): SearchResult  // 返回类型待核定
    func ftSpellcheck(
        index: String,
        query: String,
        distance!: ?Int64 = None,
        termsInclude!: Bool = false,
        termsExclude!: Bool = false,
        termsDictionary!: ?String = None,
        terms!: Array<String> = [],
        dialect!: ?Int64 = None
    ): T  // 返回类型待核定
    func ftSugadd(
        key: String,
        string: String,
        score: Float64,
        incr!: Bool = false,
        payload!: ?String = None
    ): T  // 返回类型待核定
    func ftSugdel(key: String, string: String): T  // 返回类型待核定
    func ftSugget(
        key: String,
        prefix: String,
        fuzzy!: Bool = false,
        withscores!: Bool = false,
        withpayloads!: Bool = false,
        max!: ?Int64 = None
    ): T  // 返回类型待核定
    func ftSuglen(key: String): T  // 返回类型待核定
    func ftSyndump(index: String): T  // 返回类型待核定
    func ftSynupdate(
        index: String,
        synonymGroupId: String,
        skipinitialscan!: Bool = false,
        terms: Array<String>
    ): Bool
    func ftTagvals(index: String, fieldName: String): String
    func ftAliasaddifnx(alias: String, index: String): Bool
    func ftAliasdelifx(alias: String): Bool
    func ftAlterifnx(
        index: String,
        skipinitialscan!: Bool = false,
        schema!: Bool = false,
        add!: Bool = false,
        field: String,
        options: String
    ): Bool
    func ftCreateifnx(
        index: String,
        hash!: Bool = false,
        json!: Bool = false,
        enable!: Bool = false,
        disable!: Bool = false,
        prefixs!: Array<String> = [],
        filter!: ?String = None,
        languageDefaultLang!: ?String = None,
        languageFieldLangAttribute!: ?String = None,
        scoreDefaultScore!: ?Float64 = None,
        scoreFieldScoreAttribute!: ?String = None,
        payloadFieldPayloadAttribute!: ?String = None,
        maxtextfields!: Bool = false,
        temporarySeconds!: ?Float64 = None,
        nooffsets!: Bool = false,
        nohl!: Bool = false,
        nofields!: Bool = false,
        nofreqs!: Bool = false,
        stopwordsStopwords!: Array<String> = [],
        skipinitialscan!: Bool = false,
        schema!: Bool = false,
        fieldName: String,
        asCmdAlias!: ?String = None,
        text!: Bool = false,
        tag!: Bool = false,
        numeric!: Bool = false,
        geo!: Bool = false,
        geoshape!: Bool = false,
        vector!: Bool = false,
        withsuffixtrie!: Bool = false,
        iNDEXEMPTY!: Bool = false,
        indexmissing!: Bool = false,
        sortable!: Bool = false,
        uNF!: Bool = false,
        noindex!: Bool = false
    ): Bool
    func ftDropindexifx(index: String, ddDeleteDocs!: Bool = false): Bool
    func ftList(withclusterstate!: Bool = false): ArrayList<String>
    func ftConfigGetLegacy(option: String): HashMap<String, String>
    func ftConfigHelpLegacy(option: String): HashMap<String, String>
    func ftConfigSetLegacy(option: String, value: String): Bool
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
