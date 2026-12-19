#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成 f_redis 命令覆盖清单文档（docs/03-命令覆盖清单/*.md）。

数据源：redis/docs 的 commands.json（Redis 8.12 命令库）。
"""
import json, os, re, collections

HERE = os.path.dirname(os.path.abspath(__file__))
MODULE = os.path.dirname(HERE)
OUT = os.path.join(MODULE, 'docs', '03-命令覆盖清单')
DATA = os.path.join(HERE, 'commands.json')
BASELINE = os.path.join(HERE, 'signatures.baseline.txt')

GROUP_RETURN = {'json': 'JsonValue'}

CANGJIE_KEYWORDS = {
    'as', 'break', 'case', 'catch', 'class', 'const', 'continue', 'convergent', 'do', 'else',
    'enum', 'extend', 'finally', 'for', 'foreign', 'func', 'if', 'import', 'in', 'init',
    'interface', 'is', 'let', 'macro', 'main', 'match', 'mut', 'new', 'open', 'operator',
    'override', 'package', 'private', 'protected', 'public', 'quote', 'redef', 'return',
    'sealed', 'spawn', 'static', 'struct', 'super', 'synchronized', 'this', 'throw', 'trailing',
    'try', 'type', 'typealias', 'unsafe', 'var', 'where', 'while', 'abstract', 'sealed',
}

GROUPS = [
    # (json group, 输出文件, 接口名, 中文标题, 说明)
    ('string', 'string.md', 'StringCommand', '字符串（String）',
     '键值均为字符串的命令，含 `SET` 家族的全部条件/过期选项、`GETEX`/`GETDEL`、`LCS`、位无关的原子增减。'),
    ('hash', 'hash.md', 'HashCommand', '哈希（Hash）',
     '哈希表命令，含 8.0 起的字段级 TTL（`HEXPIRE`/`HPEXPIRE`/`HPERSIST`）与 `HGETEX`/`HGETDEL`，以及 8.12 的 `HIMPORT` 家族（跨实例导入）。'),
    ('list', 'list.md', 'ListCommand', '列表（List）',
     '列表命令，含阻塞版 `BLPOP`/`BRPOP`/`BLMOVE`/`BLMPOP`/`BLMOVEM`。阻塞命令依赖连接级超时，连接池借还语义见 04 文档。'),
    ('set', 'set.md', 'SetCommand', '集合（Set）',
     '集合命令，含 8.12 新增的成员级 TTL（`SADDEX`/`SEXPIRE`/`SPTTL`/`SPERSIST` 等）与集合运算的基数/存储两种形态。'),
    ('sorted-set', 'sorted-set.md', 'SortedSetCommand', '有序集合（Sorted set）',
     '有序集合命令，含按排名/分数/字典序三套区间接口、`ZADD` 的全部条件选项，以及 8.12 的跨集合移动（`ZMOVE`/`BZMOVE`/`ZMOVEMEMBER`）。'),
    ('stream', 'stream.md', 'StreamCommand', '流（Stream）',
     '流命令，含消费者组管理（`XGROUP`）、组内读取（`XREADGROUP`）、认领（`XCLAIM`/`XAUTOCLAIM`）、8.2 起的删除确认（`XACKDEL`/`XDELEX`）。'),
    ('bitmap', 'bitmap.md', 'BitmapCommand', '位图（Bitmap）',
     '位图命令，含 `BITFIELD`/`BITFIELD_RO` 的位域读写与 8.12 的 Roaring 压缩位图内部命令（`BITCONVERT`/`BITROAROP`，仅复制/AOF 回放可用）。'),
    ('array', 'array.md', 'ArrayCommand', '数组（Array）',
     '数组类型（Redis 8.8 引入的 `AR*` 命令族）：按索引读写、区间读取、批量操作与游标扫描。'),
    ('hyperloglog', 'hyperloglog.md', 'HyperLogLogCommand', 'HyperLogLog',
     '基数估算命令（`PF*`），`PFDEBUG`/`PFSELFTEST` 为调试与自检入口，生产环境通常禁用。'),
    ('geo', 'geospatial.md', 'GeospatialCommand', '地理空间（Geospatial）',
     '基于有序集合的地理命令：`GEOADD`/`GEOPOS`/`GEODIST`/`GEOSEARCH` 与已弃用的 `GEORADIUS` 家族（保留以兼容旧服务端）。'),
    ('json', 'json.md', 'JsonCommand', 'JSON（RedisJSON）',
     'RedisJSON 模块的 `JSON.*` 命令：路径语法、多文档读取（`JSON.MGET`/`JSON.MSET`）、数组/数值原地修改、`JSON.DEBUG` 子命令。'),
    ('search', 'search.md', 'SearchCommand', '搜索（RediSearch）',
     'RediSearch 模块的 `FT.*` 命令：索引创建/别名、`FT.SEARCH`/`FT.AGGREGATE` 查询、`FT.CURSOR` 游标、`FT.PROFILE` 诊断、`FT._LIST` 等。'),
    ('timeseries', 'timeseries.md', 'TimeSeriesCommand', '时间序列（RedisTimeSeries）',
     'RedisTimeSeries 模块的 `TS.*` 命令：建规则（`TS.CREATERULE`）、`TS.MADD`/`TS.RANGE`/`TS.MRANGE` 读写、压缩与保留策略。'),
    ('vector_set', 'vector-set.md', 'VectorSetCommand', '向量集（Vector set）',
     '向量集（Redis 8.0 引入的 `V*` 命令族）：向量与属性的增删改查、相似度检索（`VSIM`）、秩查询与量化信息。'),
    ('pubsub', 'pubsub.md', 'PubSubCommand', '发布订阅（Pub/Sub）',
     '发布订阅命令。订阅类命令会独占连接并切换为推送模式，与连接池「借出—归还」模型冲突，约束见 04 文档。'),
    ('transactions', 'transactions.md', 'TransactionCommand', '事务（Transactions）',
     '`MULTI`/`EXEC`/`DISCARD`/`WATCH`/`UNWATCH`。事务绑定单条连接，跨节点事务在哈希环/集群下不成立，约束见 04、06 文档。'),
    ('scripting', 'scripting.md', 'ScriptingCommand', '脚本（Scripting）',
     'Lua 脚本与函数（`EVAL` 家族、`SCRIPT`、`FUNCTION`、`FCALL`）。集群下脚本的所有键必须同槽/同环节点。'),
    ('connection', 'connection.md', 'ConnectionCommand', '连接（Connection）',
     '连接级命令：认证（`AUTH`/`HELLO`）、选择库（`SELECT`）、客户端管理（`CLIENT` 子命令）、复位（`RESET`）、协议协商。'),
    ('server', 'server.md', 'ServerCommand', '服务器（Server）',
     '实例管理命令：持久化（`BGSAVE`/`SAVE`/`BGREWRITEAOF`）、复制（`REPLICAOF`/`FAILOVER`）、配置（`CONFIG`）、ACL、`INFO`/`MONITOR`/`SLOWLOG` 等。多数命令无键、需管理员权限。'),
    ('cluster', 'cluster.md', 'ClusterCommand', '集群（Cluster）',
     '集群管理命令（`CLUSTER` 子命令、`ASKING`、`READONLY`/`READWRITE`）。客户端只需实现 `CLUSTER SLOTS`/`SHARDS`/`NODES` 读取与 `ASKING` 发送，其余属于运维面。'),
    ('generic', 'generic.md', 'GenericCommand', '通用（Generic）',
     '与类型无关的键命令：`DEL`/`EXISTS`/`EXPIRE` 家族、`TYPE`、`OBJECT`、`SCAN`/`RANDOMKEY`、`COPY`/`MOVE`/`RENAME`/`MIGRATE`、`DUMP`/`RESTORE`/`TOUCH`/`UNLINK`、8.x 的 `BLESS` 系列。'),
    ('bloom', 'bloom.md', 'BloomCommand', '概率数据结构（RedisBloom）',
     'RedisBloom 模块的五个子族合并在一个接口：布隆过滤器（`BF.*`）、布谷鸟过滤器（`CF.*`）、Count-Min Sketch（`CMS.*`）、Top-K（`TOPK.*`）、T-Digest（`TDIGEST.*`）。命令按前缀可辨族别；服务端未加载 RedisBloom 时会返回 `unknown command`。'),
]

# 数据集中缺失、需补录的命令（8.12 内部命令，应用不可直接调用）
EXTRA = {
    'bitmap': [
        dict(name='BITCONVERT', since='8.12.0', complexity='O(N)，N 为字符串长度', flags=['write'],
             keys='1', args_text='key',
             params=['key: String'],
             summary='内部命令：把字符串形态的位图转换成原生（Roaring）位图，仅用于复制与 AOF 回放。'),
        dict(name='BITROAROP', since='8.12.0', complexity='O(N)', flags=['write'],
             keys='1,2..N', args_text='AND | OR | XOR | NOT | DIFF | DIFF1 | ANDOR | ONE destkey key [key ...]',
             params=['op: String', 'destkey: String', 'keys: Array<String>'],
             summary='内部命令：按 BITOP 语义对原生位图求值并写入 destkey，仅用于复制与 AOF 回放。'),
    ]
}

GROUP_ALIAS = {'search': ('suggestion',), 'bloom': ('bf', 'cf', 'cms', 'topk', 'tdigest')}

FLAG_MAP = {'readonly': 'R', 'write': 'W', 'blocking': 'B', 'admin': 'A',
            'pubsub': 'PS', 'noscript': 'S'}


def esc(text: str) -> str:
    """表格单元格转义：竖线会截断 Markdown 表格。"""
    return str(text).replace('|', '\\|')


def short_complexity(text: str) -> str:
    if not text:
        return '—'
    m = re.match(r'^(O\([^)]*\))', text)
    head = m.group(1) if m else text
    rest = text[len(head):].strip()
    if rest:
        head += ' ' + rest.split('.')[0].strip()
    head = ' '.join(head.split())
    if len(head) > 46:
        head = head[:44].rstrip() + '…'
    return head



# ---- 返回类型（对外只用仓颉侧类型；未定者写 T，计入「待核定」）----
RET_OPT_STR = {
    'XADD',
    'GETEX', 'SUBSTR', 'BLMOVE', 'LMOVE', 'BRPOPLPUSH', 'RPOPLPUSH', 'BZMOVE', 'ZMOVE',
    'GET', 'GETDEL', 'GETSET', 'GETRANGE', 'HGET', 'LINDEX', 'LPOP', 'RPOP',
    'SPOP', 'SRANDMEMBER', 'LCS', 'RANDOMKEY', 'CLIENT GETNAME', 'OBJECT ENCODING',
}
RET_STR = {
    'BLESS GET',
    'DIGEST',
    'ECHO', 'PING', 'TYPE', 'INFO', 'LOLWUT', 'SCRIPT LOAD', 'FUNCTION LOAD',
    'CLIENT ID', 'CLUSTER MYID', 'CLUSTER KEYSLOT', 'ACL WHOAMI', 'DUMP',
}
RET_INT = {
    'EXPIRETIME', 'PEXPIRETIME', 'PTTL', 'TTL', 'OBJECT FREQ', 'OBJECT IDLETIME',
    'OBJECT REFCOUNT',
    'HSET', 'HSETEX', 'SADDEX', 'SDIFFCARD', 'SDIFFSTORE', 'SINTERCARD', 'SINTERSTORE',
    'SUNIONCARD', 'SUNIONSTORE', 'ZDIFFSTORE', 'ZINTERCARD', 'ZINTERSTORE', 'ZUNIONSTORE',
    'ZRANGESTORE',
    'APPEND', 'STRLEN', 'SETRANGE', 'DEL', 'UNLINK', 'EXISTS', 'TOUCH',
    'INCR', 'DECR', 'INCRBY', 'DECRBY', 'LLEN', 'LPUSH', 'RPUSH', 'LPUSHX', 'RPUSHX',
    'LREM', 'LINSERT', 'SCARD', 'SADD', 'SREM', 'HDEL', 'HLEN', 'HSTRLEN', 'HINCRBY',
    'ZADD', 'ZREM', 'ZCARD', 'ZCOUNT', 'ZLEXCOUNT', 'ZRANK', 'ZREVRANK',
    'ZREMRANGEBYRANK', 'ZREMRANGEBYSCORE', 'ZREMRANGEBYLEX',
    'XLEN', 'XACK', 'XDEL', 'XTRIM', 'BITCOUNT', 'BITPOS', 'SETBIT', 'GETBIT',
    'PFADD', 'PFCOUNT', 'DBSIZE', 'WAIT', 'LASTSAVE', 'MEMORY USAGE',
}
RET_BOOL = {
    'BLESS CLEAR', 'BLESS SET', 'MIGRATE', 'RESTORE',
    'DELEX', 'MSETEX', 'HEXISTS', 'HMSET', 'SISMEMBER',
    'SET', 'SETNX', 'SETEX', 'PSETEX', 'MSET', 'MSETNX', 'EXPIRE', 'PEXPIRE',
    'EXPIREAT', 'PEXPIREAT', 'PERSIST', 'RENAME', 'RENAMENX', 'MOVE', 'COPY',
    'LSET', 'LTRIM', 'SMOVE', 'HSETNX', 'FLUSHALL', 'FLUSHDB', 'SELECT', 'AUTH',
    'RESET', 'SCRIPT FLUSH', 'FUNCTION FLUSH', 'MODULE UNLOAD',
}
RET_FLOAT = {'INCRBYFLOAT', 'HINCRBYFLOAT', 'ZINCRBY', 'ZSCORE'}
RET_LIST_STR = {
    'HMGET',
    'KEYS', 'MGET', 'LRANGE', 'SINTER', 'SUNION', 'SDIFF', 'HKEYS', 'HVALS',
    'ZRANGE', 'ZREVRANGE', 'ZRANGEBYSCORE', 'ZRANGEBYLEX', 'ZREVRANGEBYSCORE',
    'ZREVRANGEBYLEX', 'ZDIFF', 'ZUNION', 'ZINTER', 'LRANGE',
}
RET_MAP_STR = {'HGETALL', 'CONFIG GET', 'XPENDING'}
RET_HELP = {'OBJECT HELP', 'CLIENT HELP', 'ACL HELP', 'BACKUP HELP', 'COMMAND HELP',
            'CONFIG HELP', 'HOTKEYS HELP', 'LATENCY HELP', 'MEMORY HELP', 'MODULE HELP',
            'SLOWLOG HELP'}
RET_STR_LIST = {'ACL CAT', 'ACL LIST', 'ACL USERS', 'COMMAND LIST', 'COMMAND GETKEYS'}
RET_SERVER_BOOL = {'ACL LOAD', 'ACL SAVE', 'ACL SETUSER', 'BGREWRITEAOF', 'BGSAVE',
                   'CONFIG RESETSTAT', 'CONFIG REWRITE', 'CONFIG SET', 'FAILOVER',
                   'HOTKEYS RESET', 'HOTKEYS START', 'HOTKEYS STOP', 'MEMORY PURGE',
                   'MODULE LOAD', 'MODULE LOADEX', 'MONITOR', 'REPLICAOF', 'SLAVEOF',
                   'RESTORE-ASKING', 'SAVE', 'SHUTDOWN', 'SWAPDB', 'TRIMSLOTS', 'SLOWLOG RESET',
                   'BACKUP ABORT', 'BACKUP CLEANUP', 'BACKUP SEAL', 'BACKUP START'}
RET_SERVER_INT = {'ACL DELUSER', 'COMMAND COUNT', 'LATENCY RESET', 'SLOWLOG LEN'}
RET_SERVER_STR = {'ACL DRYRUN', 'ACL GENPASS', 'LATENCY DOCTOR', 'LATENCY GRAPH',
                  'MEMORY DOCTOR', 'MEMORY MALLOC-STATS', 'PSYNC'}
RET_UNIT = {'SUBSCRIBE', 'PSUBSCRIBE', 'SSUBSCRIBE', 'UNSUBSCRIBE', 'PUNSUBSCRIBE',
            'SUNSUBSCRIBE'}
RET_ARRAY_INT = {'ARCOUNT', 'ARDEL', 'ARDELRANGE', 'ARGREP', 'ARINSERT', 'ARLEN', 'ARMSET',
                 'ARNEXT', 'ARRING', 'ARSEEK', 'ARSET'}
RET_ARRAY_STR = {'ARGET'}
RET_ARRAY_STR_LIST = {'ARGETRANGE', 'ARLASTITEMS'}
RET_ARRAY_OPT_LIST = {'ARMGET'}
RET_ARRAY_SCAN = {'ARSCAN'}
RET_ARRAY_MAP = {'ARINFO'}
RET_PUBSUB_INT = {'PUBLISH', 'SPUBLISH', 'PUBSUB NUMPAT'}
RET_PUBSUB_A = {'PUBSUB', 'PUBSUB NUMPAT'}
RET_PUBSUB_STR_LIST = {'PUBSUB CHANNELS', 'PUBSUB SHARDCHANNELS'}
RET_PUBSUB_PAIR_I = {'PUBSUB NUMSUB', 'PUBSUB SHARDNUMSUB'}
RET_PUBSUB_HELP = {'PUBSUB HELP'}
RET_TX_BOOL = {'MULTI', 'DISCARD', 'WATCH', 'UNWATCH'}
RET_HLL_BOOL = {'PFMERGE', 'PFSELFTEST'}
RET_BITMAP_OPT_INT_LIST = {'BITFIELD', 'BITFIELD_RO'}
RET_BITMAP_INT = {'BITOP'}
RET_GEO_INT = {'GEOADD', 'GEOSEARCHSTORE'}
RET_GEO_FLOAT = {'GEODIST'}
RET_GEO_OPT_STR_LIST = {'GEOHASH'}
RET_BF_BOOL = {'BF.LOADCHUNK', 'CF.LOADCHUNK', 'CF.COMPACT', 'CMS.MERGE', 'TDIGEST.MERGE'}
RET_BF_BOOL_LIST = {'BF.MADD', 'BF.MEXISTS', 'BF.INSERT', 'CF.INSERT', 'CF.INSERTNX',
                    'CF.MEXISTS', 'TOPK.QUERY'}
RET_BF_MAP = {'BF.INFO', 'BF.DEBUG', 'CF.INFO', 'CF.DEBUG', 'CMS.INFO', 'TOPK.INFO',
              'TDIGEST.INFO'}
RET_BF_SCANDUMP = {'BF.SCANDUMP', 'CF.SCANDUMP'}
RET_BF_OPT_STR_LIST = {'TOPK.ADD', 'TOPK.INCRBY'}
RET_BF_INT_LIST = {'TOPK.COUNT'}
RET_BF_STR_LIST = {'TOPK.LIST'}
RET_BF_FLOAT_LIST = {'TDIGEST.QUANTILE'}
RET_SP_BOOL = {'FT.ALIASADD', 'FT.ALIASDEL', 'FT.ALIASUPDATE', 'FT.ALTER', 'FT.CREATE',
               'FT.DROPINDEX', 'FT.SYNUPDATE', 'FT._ALIASADDIFNX', 'FT._ALIASDELIFX',
               'FT._ALTERIFNX', 'FT._CREATEIFNX', 'FT._DROPINDEXIFX',
               'FT.CONFIG SET', '_FT.CONFIG SET'}
RET_SP_INT = {'FT.DICTADD', 'FT.DICTDEL', 'FT.CURSOR DEL'}
RET_SP_STR = {'FT.EXPLAIN', 'FT.TAGVALS'}
RET_SP_KEYS = {'FT.ALIASLIST', 'FT.DICTDUMP', 'FT._LIST'}
RET_SP_TEXT_LIST = {'FT.EXPLAINCLI'}
RET_SP_MAP = {'FT.CONFIG GET', 'FT.CONFIG HELP', '_FT.CONFIG GET', '_FT.CONFIG HELP'}
RET_TS_BOOL = {'TS.ALTER', 'TS.CREATE', 'TS.CREATERULE', 'TS.DELETERULE'}
RET_TS_INT = {'TS.ADD', 'TS.DECRBY', 'TS.INCRBY', 'TS.DEL'}
RET_TS_INT_LIST = {'TS.MADD'}
RET_TS_PAIR = {'TS.GET'}
RET_TS_SERIES = {'TS.RANGE', 'TS.REVRANGE'}
RET_TS_KEYS = {'TS.QUERYINDEX'}
RET_TS_LABELS = {'TS.QUERYLABELS'}
RET_STREAM_BOOL = {'XCFGSET', 'XIDMPRECORD', 'XSETID', 'XGROUP CREATE', 'XGROUP DESTROY',
                   'XGROUP SETID'}
RET_STREAM_INT = {'XGROUP CREATECONSUMER', 'XGROUP DELCONSUMER'}
RET_STREAM_INT_LIST = {'XACKDEL', 'XDELEX', 'XNACK'}
RET_STREAM_HELP = {'XGROUP HELP', 'XINFO HELP'}
RET_VSET_BOOL = {'VADD', 'VISMEMBER', 'VREM', 'VSETATTR'}
RET_VSET_INT = {'VCARD', 'VDIM'}
RET_VSET_STR = {'VGETATTR'}
RET_VSET_MAP = {'VINFO'}
RET_VSET_LIST = {'VRANGE'}
RET_SCRIPTING_BOOL = {'FUNCTION DELETE', 'FUNCTION KILL', 'FUNCTION RESTORE', 'SCRIPT DEBUG',
                      'SCRIPT KILL'}
RET_SCRIPTING_LIST_BOOL = {'SCRIPT EXISTS'}
RET_BYTES = {'FUNCTION DUMP'}
RET_SCRIPTING_HELP = {'FUNCTION HELP', 'SCRIPT HELP'}
RET_CLUSTER_BOOL = {'ASKING', 'READONLY', 'READWRITE', 'CLUSTER ADDSLOTS', 'CLUSTER ADDSLOTSRANGE',
                    'CLUSTER DELSLOTS', 'CLUSTER DELSLOTSRANGE', 'CLUSTER BUMPEPOCH',
                    'CLUSTER FAILOVER', 'CLUSTER FLUSHSLOTS', 'CLUSTER FORGET', 'CLUSTER MEET',
                    'CLUSTER REPLICATE', 'CLUSTER RESET', 'CLUSTER SAVECONFIG',
                    'CLUSTER SET-CONFIG-EPOCH', 'CLUSTER SETSLOT', 'CLUSTER SYNCSLOTS'}
RET_CLUSTER_INT = {'CLUSTER COUNT-FAILURE-REPORTS', 'CLUSTER COUNTKEYSINSLOT'}
RET_CLUSTER_STR = {'CLUSTER INFO', 'CLUSTER NODES', 'CLUSTER MYSHARDID'}
RET_CLUSTER_KEYS = {'CLUSTER GETKEYSINSLOT'}
RET_CLUSTER_HELP = {'CLUSTER HELP'}
RET_PAIR_II = {'TIME'}                       # (seconds, microseconds)
RET_LIST_PAIR_II = {'LATENCY HISTORY'}       # ArrayList<(timestamp, latency)>
RET_LIST_PAIR_SI = {'HOTKEYS GET'}           # ArrayList<(key, count)>
RET_CLIENT_ID = {'CLIENT GETREDIR', 'CLIENT UNBLOCK', 'CLIENT KILL'}
RET_CLIENT_DETAIL = {'CLIENT TRACKINGINFO', 'HELLO'}
RET_CLIENT_TEXT = {'CLIENT INFO', 'CLIENT LIST'}
RET_STATUS = {'CLIENT CACHING', 'CLIENT NO-EVICT', 'CLIENT NO-TOUCH', 'CLIENT PAUSE',
              'CLIENT UNPAUSE', 'CLIENT SETINFO', 'CLIENT SETNAME', 'CLIENT TRACKING',
              'QUIT', 'CLIENT REPLY'}
RET_SET_STR = {'SMEMBERS'}
RET_OPT_INT = {'INCREX'}
RET_INT_LIST = {
    'HEXPIRE', 'HEXPIREAT', 'HPEXPIRE', 'HPEXPIREAT', 'HPERSIST', 'HPTTL', 'HTTL',
    'SEXPIRE', 'SEXPIREAT', 'SPEXPIRE', 'SPEXPIREAT', 'SPERSIST', 'SPTTL', 'STTL',
    'HEXPIRETIME', 'HPEXPIRETIME', 'SEXPIRETIME', 'SPEXPIRETIME', 'WAITAOF',
}
RET_OPT_STR_LIST = {'HGETDEL', 'HGETEX', 'BLMOVEM', 'LMOVEM', 'ZMOVEMEMBER'}
RET_BOOL_LIST = {'SMISMEMBER'}
RET_OPT_PAIR = {'BLPOP', 'BRPOP'}                     # ?(key, element)
RET_OPT_PAIR_SF = {'BZPOPMAX', 'BZPOPMIN'}            # ?(member, score)
RET_LIST_PAIR_SF = {'ZPOPMAX', 'ZPOPMIN'}             # ArrayList<(member, score)>
RET_SCAN_STR = {
    'SCAN', 'BLESS SCAN','SSCAN'}
RET_SCAN_HASH = {'HSCAN'}
RET_SCAN_ZSET = {'ZSCAN'}
RET_OPT_KEY_LIST = {'LMPOP', 'BLMPOP'}                  # ?(key, elements)
RET_OPT_KEY_PAIRS = {'ZMPOP', 'BZMPOP'}                  # ?(key, [(member, score)])
RET_OPT_FLOAT_LIST = {'ZMSCORE'}

# RedisBloom 子族：只登记回复形态确定的命令，其余走 T
RET_BOOL |= {'BF.ADD', 'BF.EXISTS', 'BF.RESERVE', 'CF.ADD', 'CF.ADDNX', 'CF.DEL', 'CF.EXISTS',
             'CF.RESERVE', 'CMS.INITBYDIM', 'CMS.INITBYPROB', 'TOPK.RESERVE', 'TDIGEST.CREATE',
             'TDIGEST.RESET'}
RET_INT |= {'BF.CARD', 'CF.COUNT', 'CMS.INCRBY', 'CMS.QUERY', 'TDIGEST.ADD', 'TDIGEST.MIN',
            'TDIGEST.MAX', 'TDIGEST.RANK', 'TDIGEST.REVRANK', 'TDIGEST.BYRANK', 'TDIGEST.BYREVRANK'}
RET_FLOAT |= {'TDIGEST.CDF', 'TDIGEST.TRIMMED_MEAN'}


def return_type(group, cmd):
    if group == 'json':
        return 'JsonValue', False
    if cmd in RET_OPT_STR:
        return '?String', False
    if cmd in RET_STR:
        return 'String', False
    if cmd in RET_INT:
        return 'Int64', False
    if cmd in RET_BOOL:
        return 'Bool', False
    if cmd in RET_FLOAT:
        return 'Float64', False
    if cmd in RET_LIST_STR:
        return 'ArrayList<String>', False
    if cmd in RET_MAP_STR:
        return 'HashMap<String, String>', False
    if cmd in RET_SET_STR:
        return 'HashSet<String>', False
    if cmd in RET_OPT_INT:
        return '?Int64', False
    if cmd in RET_INT_LIST:
        return 'ArrayList<Int64>', False
    if cmd in RET_OPT_STR_LIST:
        return 'ArrayList<?String>', False
    if cmd in RET_BOOL_LIST:
        return 'ArrayList<Bool>', False
    if cmd in RET_OPT_PAIR:
        return '?(String, String)', False
    if cmd in RET_OPT_PAIR_SF:
        return '?(String, Float64)', False
    if cmd in RET_LIST_PAIR_SF:
        return 'ArrayList<(String, Float64)>', False
    if cmd in RET_SCAN_STR:
        return '(Int64, ArrayList<String>)', False
    if cmd in RET_SCAN_HASH:
        return '(Int64, ArrayList<(String, String)>)', False
    if cmd in RET_SCAN_ZSET:
        return '(Int64, ArrayList<(String, Float64)>)', False
    if cmd in RET_OPT_KEY_LIST:
        return '?(String, ArrayList<String>)', False
    if cmd in RET_OPT_KEY_PAIRS:
        return '?(String, ArrayList<(String, Float64)>)', False
    if cmd in RET_OPT_FLOAT_LIST:
        return 'ArrayList<?Float64>', False
    if cmd in RET_HELP:
        return 'ArrayList<String>', False
    if cmd in RET_CLIENT_ID:
        return 'Int64', False
    if cmd in RET_CLIENT_DETAIL:
        return 'HashMap<String, String>', False
    if cmd in RET_STATUS:
        return 'Bool', False
    if cmd in RET_CLIENT_TEXT:
        return 'String', False
    if cmd in RET_STR_LIST:
        return 'ArrayList<String>', False
    if cmd in RET_SERVER_BOOL:
        return 'Bool', False
    if cmd in RET_SERVER_INT:
        return 'Int64', False
    if cmd in RET_SERVER_STR:
        return 'String', False
    if cmd in RET_UNIT:
        return 'Unit', False
    if cmd in RET_ARRAY_INT:
        return 'Int64', False
    if cmd in RET_ARRAY_STR:
        return '?String', False
    if cmd in RET_ARRAY_STR_LIST:
        return 'ArrayList<String>', False
    if cmd in RET_ARRAY_OPT_LIST:
        return 'ArrayList<?String>', False
    if cmd in RET_ARRAY_SCAN:
        return '(Int64, ArrayList<String>)', False
    if cmd in RET_ARRAY_MAP:
        return 'HashMap<String, String>', False
    if cmd in RET_PUBSUB_INT:
        return 'Int64', False
    if cmd in RET_PUBSUB_STR_LIST:
        return 'ArrayList<String>', False
    if cmd in RET_PUBSUB_PAIR_I:
        return 'ArrayList<(String, Int64)>', False
    if cmd in RET_PUBSUB_HELP:
        return 'ArrayList<String>', False
    if cmd in RET_TX_BOOL:
        return 'Bool', False
    if cmd in RET_HLL_BOOL:
        return 'Bool', False
    if cmd in RET_BITMAP_OPT_INT_LIST:
        return 'ArrayList<?Int64>', False
    if cmd in RET_BITMAP_INT:
        return 'Int64', False
    if cmd in RET_GEO_INT:
        return 'Int64', False
    if cmd in RET_GEO_FLOAT:
        return '?Float64', False
    if cmd in RET_GEO_OPT_STR_LIST:
        return 'ArrayList<?String>', False
    if cmd in RET_BF_BOOL:
        return 'Bool', False
    if cmd in RET_BF_BOOL_LIST:
        return 'ArrayList<Bool>', False
    if cmd in RET_BF_MAP:
        return 'HashMap<String, String>', False
    if cmd in RET_BF_SCANDUMP:
        return '(Int64, Array<Byte>)', False
    if cmd in RET_BF_OPT_STR_LIST:
        return 'ArrayList<?String>', False
    if cmd in RET_BF_INT_LIST:
        return 'ArrayList<Int64>', False
    if cmd in RET_BF_STR_LIST:
        return 'ArrayList<String>', False
    if cmd in RET_BF_FLOAT_LIST:
        return 'ArrayList<Float64>', False
    if cmd in RET_SP_BOOL:
        return 'Bool', False
    if cmd in RET_SP_INT:
        return 'Int64', False
    if cmd in RET_SP_STR:
        return 'String', False
    if cmd in RET_SP_KEYS:
        return 'ArrayList<String>', False
    if cmd in RET_SP_TEXT_LIST:
        return 'ArrayList<String>', False
    if cmd in RET_SP_MAP:
        return 'HashMap<String, String>', False
    if cmd in RET_TS_BOOL:
        return 'Bool', False
    if cmd in RET_TS_INT:
        return 'Int64', False
    if cmd in RET_TS_INT_LIST:
        return 'ArrayList<Int64>', False
    if cmd in RET_TS_PAIR:
        return '?(Int64, Float64)', False
    if cmd in RET_TS_SERIES:
        return 'ArrayList<(Int64, Float64)>', False
    if cmd in RET_TS_KEYS:
        return 'ArrayList<String>', False
    if cmd in RET_TS_LABELS:
        return 'ArrayList<String>', False
    if cmd in RET_STREAM_BOOL:
        return 'Bool', False
    if cmd in RET_STREAM_INT:
        return 'Int64', False
    if cmd in RET_STREAM_INT_LIST:
        return 'ArrayList<Int64>', False
    if cmd in RET_STREAM_HELP:
        return 'ArrayList<String>', False
    if cmd in RET_VSET_BOOL:
        return 'Bool', False
    if cmd in RET_VSET_INT:
        return 'Int64', False
    if cmd in RET_VSET_STR:
        return '?String', False
    if cmd in RET_VSET_MAP:
        return 'HashMap<String, String>', False
    if cmd in RET_VSET_LIST:
        return 'ArrayList<String>', False
    if cmd in RET_SCRIPTING_BOOL:
        return 'Bool', False
    if cmd in RET_SCRIPTING_LIST_BOOL:
        return 'ArrayList<Bool>', False
    if cmd in RET_BYTES:
        return 'Array<Byte>', False
    if cmd in RET_SCRIPTING_HELP:
        return 'ArrayList<String>', False
    if cmd in RET_CLUSTER_BOOL:
        return 'Bool', False
    if cmd in RET_CLUSTER_INT:
        return 'Int64', False
    if cmd in RET_CLUSTER_STR:
        return 'String', False
    if cmd in RET_CLUSTER_KEYS:
        return 'ArrayList<String>', False
    if cmd in RET_CLUSTER_HELP:
        return 'ArrayList<String>', False
    if cmd in RET_PAIR_II:
        return '(Int64, Int64)', False
    if cmd in RET_LIST_PAIR_II:
        return 'ArrayList<(Int64, Int64)>', False
    if cmd in RET_LIST_PAIR_SI:
        return 'ArrayList<(String, Int64)>', False
    return 'T', True


def method_name(cmd: str) -> str:
    legacy = cmd.strip().startswith('_')
    raw = re.split(r'[\s\.\-_]+', cmd.strip())
    parts = [p for p in raw if p]
    if not parts:
        return 'cmd'
    name = parts[0].lower() + ''.join(p[0].upper() + p[1:].lower() for p in parts[1:])
    name = re.sub(r'[^A-Za-z0-9]', '', name)
    if not name:
        name = 'cmd'
    if name[0].isdigit():
        name = 'cmd' + name
    if name in CANGJIE_KEYWORDS:
        name = name + 'Cmd'
    if legacy:
        name = name + 'Legacy'
    return name


def fmt_arg(a, depth=0):
    t = a.get('type', '')
    out = ''
    if 'token' in a and t not in ('pure-token',):
        out += a['token'] + ' '
    if t == 'pure-token':
        return a.get('token') or a.get('name', '')
    if t == 'oneof':
        inner = ' | '.join(fmt_arg(x, depth + 1) for x in a.get('arguments', []))
        out += inner
    elif t == 'block':
        out += ' '.join(fmt_arg(x, depth + 1) for x in a.get('arguments', []))
    else:
        out += a.get('display_text') or a.get('name', '')
    if a.get('multiple'):
        out += ' ...'
    if a.get('optional'):
        out = '[' + out + ']'
    return out


def syntax_of(entry):
    args = entry.get('arguments')
    if not args:
        return ''
    parts = []
    for a in args:
        s = fmt_arg(a)
        if s:
            parts.append(s)
    return ' '.join(parts)


def key_of(entry):
    ks = entry.get('key_specs') or []
    if not ks:
        return '—'
    labels = []
    for spec in ks:
        bs = spec.get('begin_search', {})
        fk = spec.get('find_keys', {})
        btype = bs.get('type')
        if btype == 'index':
            idx = bs.get('spec', {}).get('index')
            if fk.get('type') == 'range':
                spec = fk.get('spec', {})
                last, step, limit = spec.get('lastkey'), spec.get('keystep') or 1, spec.get('limit')
                if limit:
                    idxs = list(range(idx, idx + limit * step, step))
                elif last == -1 and step == 1:
                    idxs = None
                elif last == -1:
                    idxs = f'{idx},{idx + step},…'
                else:
                    idxs = list(range(idx, idx + (last + 1) * step, step))
                if idxs is None:
                    labels.append(f'{idx}..N')
                elif isinstance(idxs, str):
                    labels.append(idxs)
                else:
                    labels.append(','.join(str(i) for i in idxs))
            elif fk.get('type') == 'keynum':
                spec = fk.get('spec', {})
                labels.append(f"num@{idx + spec.get('keynumidx', 0)},key@{idx + spec.get('firstkey', 1)},+{spec.get('keystep', 1)}")
            else:
                labels.append(str(idx))
        elif btype == 'keyword':
            labels.append('kw:' + str(bs.get('spec', {}).get('keyword')))
        else:
            labels.append('?')
    if any(s.get('incomplete') for s in ks):
        labels.append('(incomplete)')
    return ','.join(dict.fromkeys(labels))


def flags_of(entry):
    fl = set(entry.get('command_flags') or [])
    out = []
    for k, v in FLAG_MAP.items():
        if k in fl:
            out.append(v)
    return ''.join(out) if out else '—'



CONTAINERS = {'ACL', 'BACKUP', 'BLESS', 'CLIENT', 'CLUSTER', 'COMMAND', 'CONFIG', 'DEBUG',
              'FUNCTION', 'HIMPORT', 'HOTKEYS', 'LATENCY', 'MEMORY', 'MODULE', 'OBJECT',
              'PUBSUB', 'SCRIPT', 'SLOWLOG', 'XGROUP', 'XINFO'}

PLAN_TREE = {'kind': 'root', 'children': []}
PLAN_STACK = [PLAN_TREE]
RECORDING = False

TYPE_MAP = {'key': 'String', 'string': 'String', 'pattern': 'String', 'integer': 'Int64',
            'unix-time': 'Int64', 'double': 'Float64', 'pure-token': 'Bool'}

# 参数值与类型无关、但有更贴切仓颉类型的特例
NAME_TYPE_OVERRIDE = {'timeout': 'Duration', 'block': 'Duration', 'min-idle-time': 'Int64'}


def camel(name: str) -> str:
    parts = [x for x in re.split(r'[\s\.\-_]+', name.strip()) if x]
    if not parts:
        return 'arg'
    out = parts[0][:1].lower() + parts[0][1:] + ''.join(p[:1].upper() + p[1:] for p in parts[1:])
    out = re.sub(r'[^A-Za-z0-9]', '', out)
    if not out:
        out = 'arg'
    if out[0].isdigit():
        out = 'arg' + out
    return out + 'Cmd' if out in CANGJIE_KEYWORDS else out


def _join_token(a):
    """token 与 name 合成形参名：token 已含于 name 则只用 name，否则 token+Name。"""
    name = a.get('name') or a.get('token') or 'arg'
    tok = a.get('token')
    if not tok or not re.fullmatch(r'[A-Za-z0-9_]+', tok) or len(tok) < 2:
        return name
    tok_l = tok.lower() if tok.isupper() else tok
    t, n = camel(tok_l).lower(), camel(name).lower()
    if n == t or n.startswith(t):
        return name
    return camel(tok_l) + name[:1].upper() + name[1:]


def _plural(n):
    return n if n.endswith('s') else n + 's'


COUNT_ARG_NAMES = {'numkeys', 'numfields', 'nummembers', 'numids', 'numranges',
                   'count', 'numproperties', 'nproperties'}


def _norm_arg_name(a):
    n = (a.get('name') or a.get('display_text') or '').lower()
    return n.replace('-', '').replace('_', '')


def _is_count_arg(a):
    return a.get('type') == 'integer' and _norm_arg_name(a) in COUNT_ARG_NAMES


def _expand_arg(a, out, used, prefix='', inherit_optional=False, is_keynum=False, emit_tok=None, group=None):
    """把一个命令参数展开成若干具名形参（追加到 out）。"""
    t = a.get('type', '')
    multi = a.get('multiple', False)
    optional = a.get('optional', False) or inherit_optional
    count_from = bool(a.get('_count_from'))

    def add(name, typ, opt, multi_, tok=None, kind='value', group=None):
        no_default = globals().get('SUPPRESS_DEFAULTS', False)
        if prefix and not camel(name).lower().startswith(prefix.lower()):
            name = prefix + name[:1].upper() + name[1:]
        n = camel(name)
        if multi_ and typ != 'Bool':
            n = _plural(n)
        base = n
        i = 2
        while n in used:
            n = f'{base}{i}'
            i += 1
        used.add(n)
        if multi_:
            decl = (f'{n}!: Array<{typ}>' if no_default else f'{n}!: Array<{typ}> = []') if opt else f'{n}: Array<{typ}>'
        elif typ == 'Bool':
            decl = f'{n}!: Bool' if no_default else f'{n}!: Bool = false'
        elif typ == 'Duration':
            decl = (f'{n}!: ?Duration' if no_default else f'{n}!: ?Duration = None') if opt else f'{n}: Duration'
        elif opt:
            decl = f'{n}!: ?{typ}' if no_default else f'{n}!: ?{typ} = None'
        else:
            decl = f'{n}: {typ}'
        out.append(decl)
        if globals().get('RECORDING'):
            k = kind
            if k == 'value':
                if multi_:
                    k = 'pair' if typ.startswith('(') else 'list'
            PLAN_STACK[-1]['children'].append({'kind': k, 'name': n, 'type': typ,
                                               'token': tok, 'optional': opt, 'multi': multi_})
        return n

    def insert_count_before(marker, node):
        if globals().get('RECORDING') and marker >= 0 and node is not None and node.get('name'):
            PLAN_STACK[-1]['children'].insert(marker, {'kind': 'count', 'name': node['name'],
                                                        'optional': node.get('optional', False)})

    count_marker = len(PLAN_STACK[-1]['children']) if (globals().get('RECORDING') and count_from) else -1

    if t == 'block':
        tok = a.get('token')
        kids = a.get('arguments', [])
        pre = camel(tok.lower() if tok.isupper() else tok) if (tok and len(tok) >= 2 and re.fullmatch(r'[A-Za-z0-9_]+', tok)) else ''
        # 「FIELDS numfields field ...」「MEMBERS nummembers member ...」「FIELDS numfields field value ...」：
        # 计数字段由后续集合长度推导、不生成形参；计数（必要时连同 token）在集合之前发出
        if len(kids) >= 2 and _is_count_arg(kids[0]) and kids[1].get('multiple') and not kids[0].get('multiple'):
            ck = kids[0]
            gt = tok or ck.get('token')
            cpre = pre
            if gt and len(gt) >= 2 and re.fullmatch(r'[A-Za-z0-9_]+', gt):
                cpre = camel(gt.lower() if gt.isupper() else gt)
            group_node = None
            if gt is not None and globals().get('RECORDING'):
                group_node = {'kind': 'group', 'token': gt, 'children': []}
                PLAN_STACK[-1]['children'].append(group_node)
                PLAN_STACK.append(group_node)
            marker = len(PLAN_STACK[-1]['children']) if globals().get('RECORDING') else -1
            ch = kids[1]
            if ch.get('type') == 'block':
                gk = ch.get('arguments', [])
                t1 = TYPE_MAP.get(gk[0].get('type')) if len(gk) == 2 and not gk[0].get('multiple') and not gk[1].get('multiple') else None
                t2 = TYPE_MAP.get(gk[1].get('type')) if len(gk) == 2 and not gk[0].get('multiple') and not gk[1].get('multiple') else None
                if t1 and t2 and t1 != 'Bool' and t2 != 'Bool':
                    pname = a.get('name') or ck.get('name') or 'item'
                    add(camel(pname), f'({t1}, {t2})', optional, True, kind='pair')
                else:
                    _expand_arg(ch, out, used, prefix=cpre, inherit_optional=optional)
            else:
                _expand_arg(ch, out, used, prefix=cpre, inherit_optional=optional)
            if globals().get('RECORDING') and len(PLAN_STACK[-1]['children']) > marker:
                first = PLAN_STACK[-1]['children'][marker]
                if first.get('name'):
                    PLAN_STACK[-1]['children'].insert(marker, {'kind': 'count', 'name': first['name'],
                                                               'optional': first.get('optional', False)})
            for x in kids[2:]:
                _expand_arg(x, out, used, prefix=cpre, inherit_optional=optional)
            if group_node is not None:
                PLAN_STACK.pop()
            return
        # 「score member ...」这类成对参数：合并为 Array<(T1, T2)>
        if len(kids) == 2 and (a.get('multiple') or kids[1].get('multiple')) and not kids[0].get('multiple'):
            t1, t2 = TYPE_MAP.get(kids[0].get('type'), 'String'), TYPE_MAP.get(kids[1].get('type'), 'String')
            if t1 != 'Bool' and t2 != 'Bool':
                pname = kids[0].get('name') or 'item'
                marker = len(PLAN_STACK[-1]['children']) if globals().get('RECORDING') else -1
                n = add(pname, f'({t1}, {t2})', optional, True, kind='pair')
                if globals().get('RECORDING') and count_from and marker >= 0:
                    PLAN_STACK[-1]['children'].insert(marker, {'kind': 'count', 'name': n, 'optional': optional})
                return
        # 带 token 且多子参数一律成组：整块要么一起发、要么都不发（含必填子参数的情形）
        need_group = tok is not None and len(kids) > 1
        node = None
        if need_group and globals().get('RECORDING'):
            node = {'kind': 'group', 'token': tok, 'children': []}
            PLAN_STACK[-1]['children'].append(node)
            PLAN_STACK.append(node)
        for idx, x in enumerate(kids):
            _expand_arg(x, out, used, prefix=pre, inherit_optional=optional,
                        emit_tok=(tok if (idx == 0 and not need_group) else None))
        if node is not None:
            PLAN_STACK.pop()
        return
    if t == 'oneof':
        for x in a.get('arguments', []):
            _expand_arg(x, out, used, prefix=prefix, inherit_optional=True, group=group)
        return
    typ = TYPE_MAP.get(t)
    raw_name = (a.get('name') or a.get('token') or 'arg').lower()
    if raw_name in NAME_TYPE_OVERRIDE:
        typ = NAME_TYPE_OVERRIDE[raw_name]
    if typ is None:
        n = add(_join_token(a), 'String', optional, multi)
    else:
        n = add(_join_token(a), typ, optional, multi, tok=(a.get('token') if a.get('token') is not None else emit_tok),
                kind='flag' if typ == 'Bool' else 'value', group=group)
    if count_marker >= 0:
        insert_count_before(count_marker, {'name': n, 'optional': optional})


def _drop_keynum(args):
    """计数参数（numkeys/numfields/...）+ 紧随其后的多值参数：计数不作为形参，由集合长度推导。
    保留多值参数并打上 `_count_from` 标记，供参数计划在它前面发射计数。"""
    out = []
    i = 0
    while i < len(args):
        a = args[i]
        if _is_count_arg(a) and i + 1 < len(args) and args[i + 1].get('multiple'):
            nxt = dict(args[i + 1])
            nxt['_count_from'] = True
            out.append(nxt)
            i += 2
            continue
        out.append(a)
        i += 1
    return out


def signature(entry, method, cmd, ret, todo):
    args = entry.get('arguments')
    suffix = f': {ret}' + ('  // 返回类型待核定' if todo else '')
    if not args:
        if cmd.upper() in CONTAINERS:
            return ['    // 容器命令兜底：子命令均已具名方法',
                    f'    func {method}(args: Array<String>){suffix}']
        return [f'    func {method}(){suffix}']
    out, used = [], set()
    for a in _drop_keynum(args):
        _expand_arg(a, out, used)
    head = f'    func {method}('
    one = head + ', '.join(out) + ')' + suffix
    if len(one) <= 108 and len(out) <= 3:
        return [one]
    lines = [head]
    for i, d in enumerate(out):
        comma = ',' if i < len(out) - 1 else ''
        lines.append(f'        {d}{comma}')
    lines.append('    )' + suffix)
    return lines





EXTRA_CACHE = {}
EXTRA_LOOKUP = {}



EXCLUDE_PARAMS = {
    'SORT': {'storeDestination'},
    'GEORADIUS': {'withcoord', 'withdist', 'withhash', 'storekey', 'storedistkey'},
    'GEORADIUS_RO': {'withcoord', 'withdist', 'withhash'},
    'GEORADIUSBYMEMBER': {'withcoord', 'withdist', 'withhash', 'storekey', 'storedistkey'},
    'GEORADIUSBYMEMBER_RO': {'withcoord', 'withdist', 'withhash'},
    'GEOSEARCH': {'withcoord', 'withdist', 'withhash', 'storedist'},
    # JUSTID 会把条目列表换成 id 字符串列表（形状不同）
    'XCLAIM': {'justid'},
    'XAUTOCLAIM': {'justid'},
    # 形状变体选项：RAW 换成原始字节轨迹；WITHSCORES/WITHATTRIBS 换成 map/带分其他形状；COUNT 让单值变成列表
    'VEMB': {'raw'},
    'VLINKS': {'withscores'},
    'VRANDMEMBER': {'count'},
    'VSIM': {'withscores', 'withattribs'},
    # 带 COUNT 时单值变数组（WITHVALUES/WITHSCORES 又变 pairs）
    'HRANDFIELD': {'count', 'withvalues'},
    'ZRANDMEMBER': {'count', 'withscores'},
    'LPOS': {'countNumMatches'},
    # NOVALUES 只返回字段名（不是 field/value 对）
    'HSCAN': {'novalues'},
    # 带 count 时单值变数组：base 保留无 count 单值形态，列表形态走 *Count 变体
    'LPOP': {'count'},
    'RPOP': {'count'},
    'SPOP': {'count'},
    'SRANDMEMBER': {'count'},
    # 带 WITHSCORE 时返回 (rank, score) 对：base 返回 ?Int64，带分形态走 *WithScore 变体
    'ZRANK': {'withscore'},
    'ZREVRANK': {'withscore'},
}

# 不进入 Command 接口的命令：多节点池无法用单值表达，单节点池也不需要它们
# 订阅类命令不进 Command：必须使用独立连接并返回可关闭订阅句柄（Subscription/MultiSubscription，
# 经 Redis.subscription / Redis.multiSubscription 获取），经池化连接发 SUBSCRIBE 会占死连接/阻塞等待
EXCLUDED_COMMANDS = {'DBSIZE', 'FLUSHALL', 'SUBSCRIBE', 'PSUBSCRIBE', 'SSUBSCRIBE',
                     'UNSUBSCRIBE', 'PUNSUBSCRIBE', 'SUNSUBSCRIBE'}

RETURN_OVERRIDES = {
    'XRANGE': 'ArrayList<StreamEntry>',
    'XREVRANGE': 'ArrayList<StreamEntry>',
    'TS.GET': '?TsSample',
    'TS.RANGE': 'ArrayList<TsSample>',
    'TS.REVRANGE': 'ArrayList<TsSample>',
    'TS.MRANGE': 'ArrayList<TsSample>',
    'TS.MREVRANGE': 'ArrayList<TsSample>',
    'CLUSTER SLOTS': 'ArrayList<ClusterSlot>',
    'CLUSTER REPLICAS': 'ArrayList<ClusterNode>',
    'CLUSTER SLAVES': 'ArrayList<ClusterNode>',
    'FT.SEARCH': 'SearchResult',
    'SORT': 'ArrayList<String>',
    'GEORADIUS': 'ArrayList<String>',
    'GEORADIUS_RO': 'ArrayList<String>',
    'GEORADIUSBYMEMBER': 'ArrayList<String>',
    'GEORADIUSBYMEMBER_RO': 'ArrayList<String>',
    'GEOSEARCH': 'ArrayList<String>',
    'EVAL': 'LuaValue',
    'EVALSHA': 'LuaValue',
    'EVAL_RO': 'LuaValue',
    'EVALSHA_RO': 'LuaValue',
    'FCALL': 'LuaValue',
    'FCALL_RO': 'LuaValue',
    'SLOWLOG GET': 'ArrayList<SlowlogEntry>',
    'MODULE LIST': 'ArrayList<HashMap<String, String>>',
    'REPLCONF': 'String',
    'FUNCTION LIST': 'ArrayList<HashMap<String, String>>',
    'FUNCTION STATS': 'HashMap<String, String>',
    'FT.INFO': 'HashMap<String, String>',
    'FT.AGGREGATE': 'ArrayList<HashMap<String, String>>',
    'GEOPOS': 'ArrayList<?(Float64, Float64)>',
    'MEMORY STATS': 'HashMap<String, String>',
    'ACL LOG': 'ArrayList<HashMap<String, String>>',
    'COMMAND COUNT': 'Int64',
    'XINFO GROUPS': 'ArrayList<HashMap<String, String>>',
    'XINFO CONSUMERS': 'ArrayList<HashMap<String, String>>',
    'XREAD': 'ArrayList<StreamRead>',
    'XREADGROUP': 'ArrayList<StreamRead>',
    'XINFO STREAM': 'StreamInfo',
    'XCLAIM': 'ArrayList<StreamEntry>',
    'XAUTOCLAIM': 'AutoClaimResult',
    'ACL GETUSER': '?AclUser',
    'LATENCY LATEST': 'ArrayList<LatencyEvent>',
    'SORT_RO': 'ArrayList<String>',
    'VEMB': 'ArrayList<Float64>',
    'VLINKS': 'ArrayList<ArrayList<String>>',
    'VRANDMEMBER': '?String',
    'VSIM': 'ArrayList<String>',
    'HRANDFIELD': '?String',
    'ZRANDMEMBER': '?String',
    'LPOS': '?Int64',
    # 空值语义：nil 必须是 None，不能落成 0 / 0.0；MGET/HMGET 必须保留 nil 占位
    'ZSCORE': '?Float64',
    'ZRANK': '?Int64',
    'ZREVRANK': '?Int64',
    'MGET': 'ArrayList<?String>',
    'HMGET': 'ArrayList<?String>',
}


def norm_rt(rt, entry=None, cmd=None):
    if cmd is not None and cmd in RETURN_OVERRIDES:
        return RETURN_OVERRIDES[cmd]
    """没有转换器的返回类型、或参数拼装尚不支持的命令，统一降级为 T（PendingReply）——
    接口与实现必须同时降级，否则实现端的返回类型与接口不一致无法编译。"""
    if rt in ('Unit', 'T'):
        return rt
    if entry is not None and has_block_token(entry):
        return 'T'
    return rt if rt in CONV else 'T'


def rows_of(group):
    """构造某个分类的行数据（与 main 的表行同构，供仓颉代码生成复用）。"""
    data = json.load(open(DATA, encoding='utf-8'))
    EXTRA_CACHE['data'] = data
    for g, items in EXTRA.items():
        for it in items:
            EXTRA_LOOKUP[it['name']] = it
    aliases = (group,) + GROUP_ALIAS.get(group, ())
    items = sorted([(k, v) for k, v in data.items() if v.get('group') in aliases], key=lambda kv: kv[0])
    rows = []
    for cmd, e in items:
        m = method_name(cmd)
        syn = syntax_of(e)
        rt, todo = return_type(group, cmd)
        rt = norm_rt(rt, e, cmd)
        # RETURN_OVERRIDES / CONV 能把类型定下来时，不再是"待定"：只保留真正的 T
        # （规划失败者由文件末尾的 PendingReply.error 后置校正在置回 T/True）
        if rt != 'T':
            todo = False
        # JSON 家族：原始 JSON 文本（不引入 JsonValue 依赖，调用方自行解析）
        if group == 'json' and rt == 'T':
            rt = '?JsonValue'
        rows.append((cmd, m, (cmd + ' ' + syn).strip() if syn else cmd + ' <见官方文档>',
                     short_complexity(e.get('complexity') or ''),
                     flags_of(e) + ' · ' + key_of(e), e.get('since') or '—', rt, todo,
                     signature(e, m, cmd, rt, todo)))
    for e in EXTRA.get(group, []):
        m = method_name(e['name'])
        rt, todo = return_type(group, e['name'])
        rt = 'T'
        sig_lines = ['    func ' + m + '(' + ', '.join(e['params']) + '): ' + rt]
        rows.append((e['name'], m, e['args_text'], short_complexity(e['complexity']),
                     ''.join(FLAG_MAP.get(f, f) for f in e['flags']) + ' · ' + e['keys'],
                     e['since'], rt, todo, sig_lines))
    rows.sort(key=lambda r: r[0])
    # 后置校正：凡是生成出来是 PendingReply.error 桩的命令，其接口返回类型必须是 T，
    # 否则实现端与接口的返回类型不一致，无法编译。
    for idx, r in enumerate(rows):
        if r[6] == 'T':
            continue
        body = client_method(r)
        if 'PendingReply.error' in body:
            rows[idx] = (r[0], r[1], r[2], r[3], r[4], r[5], 'T', True, r[8])
    return rows


# ---------------- 生成仓颉接口与占位实现 ----------------
CJ_SRC = os.path.join(MODULE, 'src', 'command')

CJ_HEADER = """/*
Copyright (c) 2026 WuJingrun（吴京润）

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
package fountain::f_redis.command

import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_data.json.JsonValue
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.value.*
"""

IMPORT_BLOCK = """import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_data.json.JsonValue
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.value.*"""


_rows_of_raw = rows_of


def rows_of(group):
    return [r for r in _rows_of_raw(group) if r[0].upper() not in EXCLUDED_COMMANDS]


def cj_type(ret):
    return 'PendingReply' if ret == 'T' else ret


def cj_params(sig_line, iface_mode=True):
    """从生成好的签名块里抽出形参列表（保持原样，仅按接口需要去掉默认值）。"""
    body = sig_line
    if body.startswith('    func '):
        body = body[9:]
    open_idx = body.index('(')
    close_idx = body.rindex(')')
    return body[open_idx + 1:close_idx]


def strip_defaults(params_text):
    out = []
    depth = 0
    cur = ''
    for ch in params_text:
        if ch in '( <':
            depth += 1
        elif ch in ') >':
            depth -= 1
        if ch == ',' and depth == 0:
            out.append(cur.strip())
            cur = ''
            continue
        cur += ch
    if cur.strip():
        out.append(cur.strip())
    res = []
    for p in out:
        if ' = ' in p:
            p = p.split(' = ')[0].strip()
        res.append(p)
    return ', '.join(res)


def params_for_cj(row, with_defaults=False):
    """按元数据展开形参（无默认值），供接口与占位实现共用。"""
    cmd = row[0]
    entry = EXTRA_LOOKUP.get(cmd)
    if entry is not None:
        return ', '.join(entry['params'])
    data = EXTRA_CACHE['data']
    e = data.get(cmd)
    if e is None or not e.get('arguments'):
        return 'args: Array<String>' if cmd.upper() in CONTAINERS else ''
    globals()['SUPPRESS_DEFAULTS'] = not with_defaults
    try:
        out, used = [], set()
        for a in _drop_keynum(e.get('arguments', [])):
            _expand_arg(a, out, used)
        # 仓颉要求位置参数在前、命名参数在后：按此重排（位置参数的相对顺序不变）
        excl = EXCLUDE_PARAMS.get(cmd, set())
        if excl:
            def pname(d):
                return d.split(':')[0].replace('!', '').strip()
            out = [d for d in out if pname(d) not in excl]
        positional = [d for d in out if '!:' not in d]
        named = [d for d in out if '!:' in d]
        return ', '.join(positional + named)
    finally:
        globals()['SUPPRESS_DEFAULTS'] = False


def iface_file(iface, rows, extra_lines=None):
    lines = [CJ_HEADER, '']
    lines.append('public interface ' + iface + ' {')
    for r in rows:
        ret = cj_type(r[6])
        params = params_for_cj(r)
        lines.append('    func ' + r[1] + '(' + params + '): ' + ret)
    if extra_lines:
        lines.extend(extra_lines)
    lines.append('}')
    return '\n'.join(lines) + '\n'


def command_root(groups):
    names = [g[2] for g in GROUPS]
    base = ' & '.join(['Resource'] + names)
    lines = [CJ_HEADER, '', 'public interface Command <: ' + base + ' {', '}']
    return '\n'.join(lines) + '\n'


def unavailable_class(rows):
    lines = [CJ_HEADER, '',
             'public class UnavailableNodeCommand <: Command {',
             '    private let peer: String',
             '',
             '    public init(peer: String) {',
             '        this.peer = peer',
             '    }',
             '',
             '    public func isClosed(): Bool {',
             '        return false',
             '    }',
             '',
             '    public func close(): Unit {}',
             '']
    for r in rows:
        ret = cj_type(r[6])
        params = params_for_cj(r)
        lines.append('    public func ' + r[1] + '(' + params + '): ' + ret + ' {')
        lines.append('        throw UnavailableNodeException(peer)')
        lines.append('    }')
    lines.extend(unavailable_variant_lines())
    lines.append('}')
    return '\n'.join(lines) + '\n'


def check_cj():
    """--check-cj：重新生成到临时目录并与 src/command 逐字节比对。"""
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        global CJ_SRC
        real = CJ_SRC
        CJ_SRC = os.path.join(tmp, 'command')
        os.makedirs(CJ_SRC, exist_ok=True)
        try:
            emit_cj()
            diffs = []
            for name in sorted(os.listdir(real)):
                a, b = os.path.join(real, name), os.path.join(CJ_SRC, name)
                if name == 'pending_reply.cj' or name == 'Command_test.cj':
                    continue
                if not os.path.exists(b):
                    diffs.append('missing: ' + name)
                    continue
                if open(a, encoding='utf-8').read() != open(b, encoding='utf-8').read():
                    diffs.append('differs: ' + name)
            if diffs:
                print('\n'.join(diffs))
                return 1
            print('OK: src/command 与命令库一致')
            return 0
        finally:
            CJ_SRC = real


def emit_cj():
    os.makedirs(CJ_SRC, exist_ok=True)
    extra_decls = variant_declarations_by_iface()
    all_rows = []
    for group, fn, iface, title, blurb in GROUPS:
        rows = rows_of(group)
        all_rows.extend(rows)
        open(os.path.join(CJ_SRC, iface.lower() + '.cj'), 'w', encoding='utf-8').write(
            iface_file(iface, rows, extra_decls.get(iface, [])))
        print('emitted', iface, len(rows))
    open(os.path.join(CJ_SRC, 'command.cj'), 'w', encoding='utf-8').write(command_root(GROUPS))
    open(os.path.join(CJ_SRC, 'unavailable.cj'), 'w', encoding='utf-8').write(unavailable_class(all_rows))
    # 计数守护：599 条命令 + 15 个便捷变体方法 = 614 个接口方法（command-api 规格口径），且方法名唯一
    variants = _variant_meta()
    total = len(all_rows) + len(variants)
    if len(all_rows) != 599 or len(variants) != 15 or total != 614:
        raise SystemExit(f'command method count mismatch: {len(all_rows)} + {len(variants)} = {total} (expected 599 + 15 = 614)')
    names = [r[1] for r in all_rows] + [m['name'] for m in variants]
    if len(set(names)) != len(names):
        raise SystemExit('duplicate command method names across interfaces and variants')
    print('emitted UnavailableNodeCommand', len(all_rows), '+ variants', len(variants), '= total', total)



# ---------------- 生成 SingleClient ----------------
CLIENT_SRC = os.path.join(MODULE, 'src', 'client')

CONV = {
    '?String': 'asString',
    'String': 'asStringOrEmpty',
    'Int64': 'asInt',
    'Float64': 'asFloat',
    'Bool': 'asBool',
    'ArrayList<String>': 'asStringList',
    'ArrayList<?Int64>': 'asOptIntList',
    'ArrayList<?Float64>': 'asOptFloatList',
    'ArrayList<(Int64, Int64)>': 'asIntPairList',
    '(Int64, ArrayList<(String, String)>)': 'asCursorPairs',
    '?(String, ArrayList<String>)': 'asOptKeyList',
    '?(String, ArrayList<(String, Float64)>)': 'asOptKeyScored',
    'HashMap<String, String>': 'asStringMap',
    'HashSet<String>': 'asStringSet',
    'ArrayList<(String, Float64)>': 'asScoredPairs',
    'ArrayList<Int64>': 'asIntList',
    'ArrayList<Bool>': 'asBoolList',
    'ArrayList<Float64>': 'asFloatList',
    'ArrayList<?String>': 'asOptStringList',
    '?Int64': 'asOptInt',
    '?Float64': 'asOptFloat',
    '?(Int64, Float64)': 'asOptIntFloat',
    'Array<Byte>': 'asBytes',
    '(Int64, ArrayList<String>)': 'asCursorList',
    '(Int64, ArrayList<(String, Float64)>)': 'asCursorScored',
    '(Int64, Array<Byte>)': 'asCursorBytes',
    '(Int64, Int64)': 'asIntPair',
    'ArrayList<(String, Int64)>': 'asStringIntPairs',
    'ArrayList<(Int64, Float64)>': 'asIntFloatPairs',
    '?(String, String)': 'asOptStringString',
    '?(String, Float64)': 'asOptStringFloat',
    'ArrayList<StreamEntry>': 'asStreamEntries',
    'ArrayList<StreamRead>': 'asStreamReads',
    'StreamInfo': 'asStreamInfo',
    'AutoClaimResult': 'asAutoClaim',
    '?AclUser': 'asOptAclUser',
    'ArrayList<LatencyEvent>': 'asLatencyEvents',
    'ArrayList<ArrayList<String>>': 'asStringLists',
    '?StreamEntry': 'asStreamEntryOpt',
    'ArrayList<TsSample>': 'asTsSamples',
    '?TsSample': 'asTsSampleOpt',
    '?JsonValue': 'asJson',
    'ArrayList<?(Float64, Float64)>': 'asOptGeoCoords',
    'ArrayList<ClusterSlot>': 'asClusterSlots',
    'ArrayList<ClusterNode>': 'asClusterNodes',
    'SearchResult': 'asSearchResult',
    'ArrayList<GeoResult>': 'asGeoResults',
    'LuaValue': 'asLuaValue',
    'ArrayList<SlowlogEntry>': 'asSlowlogEntries',
    'ArrayList<HashMap<String, String>>': 'asFlatMapList',
    'HashMap<String, String>': 'asFlatMap',
    'HashMap<String, Int64>': 'asStringIntMap',
}


class Unsupported(Exception):
    pass


def plan_args(entry):
    """返回 [(形参名, 类型, token 字面量或 None, 可选, 多值, 种类)]；遇到暂不支持的形状抛 Unsupported。"""
    plan = []

    def walk(a, optional_inherit, prefix_tok):
        t = a.get('type', '')
        opt = a.get('optional', False) or optional_inherit
        multi = a.get('multiple', False)
        if t == 'block':
            tok = a.get('token')
            kids = a.get('arguments', [])
            if tok:
                raise Unsupported('block token ' + tok)
            if len(kids) == 2 and (a.get('multiple') or kids[1].get('multiple')) and not kids[0].get('multiple'):
                t1 = TYPE_MAP.get(kids[0].get('type'))
                t2 = TYPE_MAP.get(kids[1].get('type'))
                if t1 and t2 and t1 != 'Bool' and t2 != 'Bool':
                    plan.append((camel(kids[0].get('name') or 'item'), f'({t1}, {t2})', None, opt, True, 'pair'))
                    return
            for x in kids:
                walk(x, opt, None)
            return
        if t == 'oneof':
            if any(x.get('token') for x in a.get('arguments', [])):
                raise Unsupported('oneof with token')
            for x in a.get('arguments', []):
                walk(x, True, None)
            return
        typ = TYPE_MAP.get(t)
        name = a.get('name') or a.get('token') or 'arg'
        tok = a.get('token')
        if typ is None:
            typ = 'String'
        if typ == 'Bool':
            if not tok:
                raise Unsupported('anonymous flag')
            plan.append((camel(name), 'Bool', tok, True, False, 'flag'))
            return
        if t == 'double' and (name.lower() in NAME_TYPE_OVERRIDE):
            typ = NAME_TYPE_OVERRIDE[name.lower()]
            plan.append((camel(name), 'Duration', tok, opt, multi, 'value'))
            return
        plan.append((camel(name), typ, tok, opt, multi, 'list' if multi else 'value'))

    for a in _drop_keynum(entry.get('arguments', [])):
        walk(a, False, None)
    return plan


def has_block_token(entry):
    # 树形发射已支持任意层级嵌套；保留函数只为兼容旧调用点
    return False


def _has_block_token_legacy(entry):
    def bad(blk):
        kids = blk.get('arguments') or []
        # 只拦「块里嵌套了另一个带 token 的块」：一层块的整块条件发射已支持
        return any(k.get('type') == 'block' and k.get('token') for k in kids)

    def walk(a):
        if a.get('type') == 'block' and a.get('token') and bad(a):
            return True
        for c in a.get('arguments', []) or []:
            if walk(c):
                return True
        return False
    for a in entry.get('arguments', []) or []:
        if walk(a):
            return True
    return False


def client_method(row):
    cmd, m, _, _, _, _, ret, todo, _sig = row
    # 内部位图命令（EXTRA 元数据）：按已知实参直接发原始命令，返回 PendingReply（与其他未定型命令同为"照发"形态）
    if cmd in ('BITCONVERT', 'BITROAROP'):
        params = params_for_cj(row, with_defaults=True)
        body = ['        let a = ArrayList<String>()']
        if cmd == 'BITCONVERT':
            body.append('        a.add(elem(key))')
        else:
            body.append('        a.add(elem(op))')
            body.append('        a.add(elem(destkey))')
            body.append('        for (x in keys) { a.add(elem(x)) }')
        return client_body(m, params, ret, todo, cmd, body, is_write=False)
    entry = EXTRA_LOOKUP.get(cmd)
    if entry is not None:
        return ('    public func ' + m + '(' + ', '.join(entry['params']) + '): ' + cj_type(ret) + ' {\n'
                + '        return PendingReply.error("参数拼装待完善（T5.1b3）：' + cmd + '")\n    }')
    data = EXTRA_CACHE['data']
    e = data.get(cmd)
    # EVAL/EVALSHA/FCALL 家族：语法是 <script|sha|func> <numkeys> key... arg...
    # 通用规划器只会按参数顺序摊平，缺 numkeys；这里手写拼装（可写作与 LuaValue 转换共用现有通道）
    if cmd in ('EVAL', 'EVALSHA', 'EVAL_RO', 'EVALSHA_RO', 'FCALL', 'FCALL_RO') and e is not None:
        params = params_for_cj(row, with_defaults=True)
        first = params.split(':')[0].strip()
        body = [
            '        let a = ArrayList<String>()',
            '        a.add(elem(' + first + '))',
            '        a.add(keys.size.toString())',
            '        for (x in keys) { a.add(elem(x)) }',
            '        for (x in args) { a.add(elem(x)) }',
        ]
        return client_body(m, params, ret, todo, cmd, body,
                           is_write=('write' in (e.get('command_flags') or [])))
    # BITFIELD 家族：子指令序列（GET/SET/INCRBY/OVERFLOW）不能按固定参数表摊平，手写拼装并做组合校验
    if cmd == 'BITFIELD_RO' and e is not None:
        params = params_for_cj(row, with_defaults=True)
        body = [
            '        let a = ArrayList<String>()',
            '        a.add(elem(key))',
            '        for (kv in encodings) {',
            '            a.add("GET")',
            '            a.add(elem(kv[0]))',
            '            a.add(elem(kv[1]))',
            '        }',
        ]
        return client_body(m, params, ret, todo, cmd, body, is_write=False)
    if cmd == 'BITFIELD' and e is not None:
        params = params_for_cj(row, with_defaults=True)
        body = [
            '        let a = ArrayList<String>()',
            '        a.add(elem(key))',
            '        let __ov = (if (wrap) { 1 } else { 0 }) + (if (sat) { 1 } else { 0 }) + (if (fail) { 1 } else { 0 })',
            '        if (__ov > 1) { throw RedisErrorException("BITFIELD OVERFLOW accepts only one of wrap/sat/fail") }',
            '        if (getEncoding.isSome() != getOffset.isSome()) { throw RedisErrorException("BITFIELD GET requires both encoding and offset") }',
            '        if (setEncoding.isSome() != setOffset.isSome() || setEncoding.isSome() != setValue.isSome()) { throw RedisErrorException("BITFIELD SET requires encoding, offset and value") }',
            '        if (incrbyEncoding.isSome() != incrbyOffset.isSome() || incrbyEncoding.isSome() != incrbyIncrement.isSome()) { throw RedisErrorException("BITFIELD INCRBY requires encoding, offset and increment") }',
            '        if (let Some(x) <- getEncoding) {',
            '            a.add("GET")',
            '            a.add(elem(x))',
            '            a.add(elem(getOffset.getOrThrow()))',
            '        }',
            '        if (wrap) { a.add("WRAP") }',
            '        if (sat) { a.add("SAT") }',
            '        if (fail) { a.add("FAIL") }',
            '        if (let Some(x) <- setEncoding) {',
            '            a.add("SET")',
            '            a.add(elem(x))',
            '            a.add(elem(setOffset.getOrThrow()))',
            '            a.add(elem(setValue.getOrThrow()))',
            '        }',
            '        if (let Some(x) <- incrbyEncoding) {',
            '            a.add("INCRBY")',
            '            a.add(elem(x))',
            '            a.add(elem(incrbyOffset.getOrThrow()))',
            '            a.add(elem(incrbyIncrement.getOrThrow()))',
            '        }',
        ]
        return client_body(m, params, ret, todo, cmd, body,
                           is_write=('write' in (e.get('command_flags') or [])))
    if e is None or not e.get('arguments'):
        if cmd.upper() in CONTAINERS:
            # 容器/分派器命令：透传调用方给出的全部参数
            params = 'args: Array<String>'
            body = ['        let a = ArrayList<String>()',
                    '        for (x in args) { a.add(x) }']
        else:
            params = ''
            body = ['        let a = ArrayList<String>()']
        return client_body(m, params, ret, todo, cmd, body, is_write=False)
    if has_block_token(e):
        params = params_for_cj(row, with_defaults=True)
        return ('    public func ' + m + '(' + params + '): PendingReply {\n'
                + '        return PendingReply.error("参数拼装待完善（T5.1b3）：' + cmd + '")\n    }')
    globals()['RECORDING'] = True
    globals()['PLAN_STACK'] = [globals()['PLAN_TREE']]
    globals()['PLAN_TREE'] = {'kind': 'root', 'children': []}
    globals()['PLAN_STACK'] = [globals()['PLAN_TREE']]
    try:
        params = params_for_cj(row, with_defaults=True)
        plan = globals()['PLAN_TREE']['children']
    except Exception:
        params = params_for_cj(row, with_defaults=True)
        plan = None
    finally:
        globals()['RECORDING'] = False
    if plan is None:
        return ('    public func ' + m + '(' + params + '): PendingReply {\n'
                + '        return PendingReply.error("参数拼装待完善（T5.1b3）：' + cmd + '")\n    }')
    params = params_for_cj(row, with_defaults=True)
    lines = ['        let a = ArrayList<String>()']
    try:
        emit_nodes(prune_plan(plan, EXCLUDE_PARAMS.get(cmd, set())), lines)
    except Unsupported:
        return ('    public func ' + m + '(' + params + '): PendingReply {\n'
                + '        return PendingReply.error("参数拼装待完善（T5.1b3）：' + cmd + '")\n    }')
    write = 'write' in (e.get('command_flags') or [])
    return client_body(m, params, ret, todo, cmd, lines, is_write=write)


def node_cond(n):
    k = n['kind']
    if k == 'flag':
        return n['name']
    if k == 'group':
        conds = [node_cond(c) for c in n['children']]
        # 只要组里有一个必填子参数，这个块就永远要发：整组条件恒真，外层 if 应省略
        if not conds or any(c == 'true' for c in conds):
            return 'true'
        inner = ' || '.join(conds)
        return '(' + inner + ')'
    if k in ('list', 'pair'):
        return n['name'] + '.size > 0'
    if k == 'count':
        return n['name'] + '.size > 0' if n.get('optional') else 'true'
    if n.get('optional'):
        return n['name'] + '.isSome()'
    return 'true'


def emit_leaf(n, lines, indent, skip_token):
    kind = n['kind']
    name = n['name']
    tok = n.get('token')
    if kind == 'flag':
        if skip_token:
            return
        if tok is None:
            raise Unsupported('anonymous flag')
        lines.append(indent + 'if (' + name + ') { a.add("' + tok + '") }')
    elif kind == 'list':
        if tok is None:
            lines.append(indent + 'for (x in ' + name + ') { a.add(elem(x)) }')
        elif n.get('optional'):
            lines.append(indent + 'if (' + name + '.size > 0) {')
            lines.append(indent + '    a.add("' + tok + '")')
            lines.append(indent + '    for (x in ' + name + ') { a.add(elem(x)) }')
            lines.append(indent + '}')
        else:
            lines.append(indent + 'a.add("' + tok + '")')
            lines.append(indent + 'for (x in ' + name + ') { a.add(elem(x)) }')
    elif kind == 'pair':
        lines.append(indent + 'for (kv in ' + name + ') {')
        lines.append(indent + '    a.add(elem(kv[0]))')
        lines.append(indent + '    a.add(elem(kv[1]))')
        lines.append(indent + '}')
    elif kind == 'count':
        lines.append(indent + 'a.add(' + name + '.size.toString())')
    else:
        if n.get('optional'):
            if tok is not None and not skip_token:
                lines.append(indent + 'if (let Some(x) <- ' + name + ') { a.add("' + tok + '"); a.add(elem(x)) }')
            else:
                lines.append(indent + 'if (let Some(x) <- ' + name + ') { a.add(elem(x)) }')
        else:
            if tok is not None and not skip_token:
                lines.append(indent + 'a.add("' + tok + '")')
            lines.append(indent + 'a.add(elem(' + name + '))')


def prune_plan(nodes, excl):
    out = []
    for n in nodes:
        if n['kind'] == 'group':
            kids = prune_plan(n['children'], excl)
            if kids:
                n = dict(n)
                n['children'] = kids
                out.append(n)
            continue
        if n.get('name') in excl:
            continue
        out.append(n)
    return out


def emit_nodes(nodes, lines, indent='        '):
    for n in nodes:
        if n['kind'] != 'group':
            emit_leaf(n, lines, indent, False)
            continue
        cond = node_cond(n)
        if cond == 'true':
            lines.append(indent + 'a.add("' + n['token'] + '")')
            emit_nodes(n['children'], lines, indent)
        else:
            lines.append(indent + 'if (' + cond + ') {')
            lines.append(indent + '    a.add("' + n['token'] + '")')
            emit_nodes(n['children'], lines, indent + '    ')
            lines.append(indent + '}')


def effective_ret(ret, todo):
    if todo or ret == 'T' or ret == 'Unit':
        return cj_type(ret)
    return ret if ret in CONV else 'PendingReply'


def client_body(method, params, ret, todo, cmd, body_lines, is_write):
    eff = effective_ret(ret, todo)
    lines = ['    public func ' + method + '(' + params + '): ' + eff + ' {']
    wire_cmd = cmd
    if ' ' in cmd:
        # 子命令命令名（MEMORY STATS / CLUSTER SLOTS …）：线协议命令名只能是单词，
        # 其余词必须作为前置实参放进 a，且顺序在最前
        words = cmd.split(' ')
        wire_cmd = words[0]
        prefix = words[1:]
        fixed = []
        init_done = False
        for bl in body_lines:
            st = bl.strip()
            if not init_done and st.startswith('let a = '):
                fixed.append('        let a = ArrayList<String>()')
                for tok in prefix:
                    fixed.append('        a.add("' + tok + '")')
                if st == 'let a = args':
                    fixed.append('        for (__arg in args) {')
                    fixed.append('            a.add(__arg)')
                    fixed.append('        }')
                init_done = True
                continue
            fixed.append(bl)
        body_lines = fixed
    lines.extend(body_lines)
    if eff == 'PendingReply':
        lines.append('        let r = this.dispatch("' + wire_cmd + '", a.toArray(), ' + ('true' if is_write else 'false') + ')')
        lines.append('        return PendingReply(r)')
        lines.append('    }')
        return '\n'.join(lines)
    lines.append('        let r = this.dispatch("' + wire_cmd + '", a.toArray(), ' + ('true' if is_write else 'false') + ')')
    if ret == 'Unit':
        lines.append('    }')
        return '\n'.join(lines)
    conv = CONV.get(ret)
    if conv is None:
        lines.append('        return PendingReply(r)')
    else:
        lines.append('        return ' + conv + '(r)')
    lines.append('    }')
    return '\n'.join(lines)


# 多态命令的"单值变体"：接口里那条签名的返回形状取决于参数（带 count 与否），
# 这里按决策 1 追加不带 count 的专用方法，名称加 One 后缀（旧方法保留，承载常用变体）。
# 子命令方法：(方法名, 基础命令, 子命令 token 列表, [(形参名, 类型)], 返回类型, 转换器)
# 基础命令是「分派器」（ACL/COMMAND/CONFIG/MEMORY/SLOWLOG/XINFO…），返回形状随子命令变化；
# 按决策 1 的做法，为常用子命令各生成一个类型确定的方法。
SUBCOMMAND_METHODS = [
    ('xinfoStream', 'XINFO', ['STREAM'], [('key', 'String')], 'HashMap<String, String>', 'asFlatMap'),
    ('xinfoGroups', 'XINFO', ['GROUPS'], [('key', 'String')], 'ArrayList<HashMap<String, String>>', 'asFlatMapList'),
    ('xinfoConsumers', 'XINFO', ['CONSUMERS'], [('key', 'String'), ('group', 'String')],
     'ArrayList<HashMap<String, String>>', 'asFlatMapList'),
    ('aclWhoami', 'ACL', ['WHOAMI'], [], 'String', 'asStringOrEmpty'),
    ('aclList', 'ACL', ['LIST'], [], 'ArrayList<String>', 'asStringList'),
    ('aclUsers', 'ACL', ['USERS'], [], 'ArrayList<String>', 'asStringList'),
    ('aclCat', 'ACL', ['CAT'], [], 'ArrayList<String>', 'asStringList'),
    ('aclGetuser', 'ACL', ['GETUSER'], [('username', 'String')], 'HashMap<String, String>', 'asFlatMap'),
    ('aclDeluser', 'ACL', ['DELUSER'], [('usernames', 'Array<String>')], 'Int64', 'asInt'),
    ('commandCount', 'COMMAND', ['COUNT'], [], 'Int64', 'asInt'),
    ('commandList', 'COMMAND', ['LIST'], [], 'ArrayList<String>', 'asStringList'),
    ('configGet', 'CONFIG', ['GET'], [('patterns', 'Array<String>')], 'HashMap<String, String>', 'asFlatMap'),
    ('configSet', 'CONFIG', ['SET'], [('params', 'Array<String>')], 'String', 'asStringOrEmpty'),
    ('configRewrite', 'CONFIG', ['REWRITE'], [], 'String', 'asStringOrEmpty'),
    ('configResetstat', 'CONFIG', ['RESETSTAT'], [], 'String', 'asStringOrEmpty'),
    ('memoryUsage', 'MEMORY', ['USAGE'], [('key', 'String')], '?Int64', 'asOptInt'),
    ('memoryDoctor', 'MEMORY', ['DOCTOR'], [], 'String', 'asStringOrEmpty'),
    ('memoryStats', 'MEMORY', ['STATS'], [], 'HashMap<String, String>', 'asFlatMap'),
    ('memoryPurge', 'MEMORY', ['PURGE'], [], 'String', 'asStringOrEmpty'),
    ('slowlogLen', 'SLOWLOG', ['LEN'], [], 'Int64', 'asInt'),
    ('slowlogReset', 'SLOWLOG', ['RESET'], [], 'String', 'asStringOrEmpty'),
    ('latencyReset', 'LATENCY', ['RESET'], [], 'Int64', 'asInt'),
    ('moduleLoad', 'MODULE', ['LOAD'], [('path', 'String')], 'String', 'asStringOrEmpty'),
    ('moduleUnload', 'MODULE', ['UNLOAD'], [('name', 'String')], 'String', 'asStringOrEmpty'),
]

MANUAL_METHODS = [
    ('bitmap', 'BitmapCommand', 'bitfieldOps', 'key: String, ops: Array<BitfieldOp>', 'ArrayList<?Int64>',
     ['        let a = ArrayList<String>()',
      '        a.add(elem(key))',
      '        for (op in ops) { op.appendTo(a) }',
      '        let r = this.dispatch("BITFIELD", a.toArray(), true)',
      '        return asOptIntList(r)'], 'key', True),
]

# 多态命令的“写库/详情”变体：(分组, 接口, 方法名, 基础命令, 额外位置形参, 额外参数行, 返回类型, 转换器, 是否写命令)
VARIANT_SPECS = [
    ('generic', 'GenericCommand', 'sortStore', 'SORT', 'destination: String',
     ['        a.add("STORE")', '        a.add(elem(destination))'], 'Int64', 'asInt', True),
    ('geo', 'GeospatialCommand', 'georadiusWithDetail', 'GEORADIUS', '',
     ['        a.add("WITHDIST")', '        a.add("WITHCOORD")'], 'ArrayList<GeoResult>', 'asGeoResults', True),
    ('geo', 'GeospatialCommand', 'geosearchWithDetail', 'GEOSEARCH', '',
     ['        a.add("WITHDIST")', '        a.add("WITHCOORD")'], 'ArrayList<GeoResult>', 'asGeoResults', False),
]

# 简单参数变体：(分组, 接口, 方法名, 线命令名, 形参, 返回类型, 转换器, 是否写命令, 键形参名, 固定尾 token)
SIMPLE_VARIANTS = [
    ('hash', 'HashCommand', 'hrandfieldOne', 'HRANDFIELD', 'key: String', '?String', 'asString', False, 'key', []),
    ('set', 'SetCommand', 'srandmemberOne', 'SRANDMEMBER', 'key: String', '?String', 'asString', False, 'key', []),
    ('sorted-set', 'SortedSetCommand', 'zrandmemberOne', 'ZRANDMEMBER', 'key: String', '?String', 'asString', False, 'key', []),
    ('list', 'ListCommand', 'lpopCount', 'LPOP', 'key: String, count: Int64', 'ArrayList<String>', 'asStringList', True, 'key', []),
    ('list', 'ListCommand', 'rpopCount', 'RPOP', 'key: String, count: Int64', 'ArrayList<String>', 'asStringList', True, 'key', []),
    ('set', 'SetCommand', 'spopCount', 'SPOP', 'key: String, count: Int64', 'ArrayList<String>', 'asStringList', True, 'key', []),
    ('set', 'SetCommand', 'srandmemberCount', 'SRANDMEMBER', 'key: String, count: Int64', 'ArrayList<String>', 'asStringList', False, 'key', []),
    ('hash', 'HashCommand', 'hrandfieldCount', 'HRANDFIELD', 'key: String, count: Int64', 'ArrayList<String>', 'asStringList', False, 'key', []),
    ('sorted-set', 'SortedSetCommand', 'zrandmemberCount', 'ZRANDMEMBER', 'key: String, count: Int64', 'ArrayList<String>', 'asStringList', False, 'key', []),
    ('sorted-set', 'SortedSetCommand', 'zrankWithScore', 'ZRANK', 'key: String, member: String', '?(Int64, Float64)', 'asOptIntFloat', False, 'key', ['WITHSCORE']),
    ('sorted-set', 'SortedSetCommand', 'zrevrankWithScore', 'ZREVRANK', 'key: String, member: String', '?(Int64, Float64)', 'asOptIntFloat', False, 'key', ['WITHSCORE']),
]


def split_params(params):
    """按顶层逗号切分形参：`Array<Int64>`、`(String, Int64)` 内部的逗号不切。"""
    out, depth, cur = [], 0, ''
    for ch in params:
        if ch in '<([':
            depth += 1
        elif ch in '>)]':
            depth -= 1
        if ch == ',' and depth == 0:
            out.append(cur)
            cur = ''
        else:
            cur += ch
    if cur.strip():
        out.append(cur)
    return [x.strip() for x in out if x.strip()]


BLOCKING_METHODS = {'blpop', 'brpop', 'brpoplpush', 'blmove', 'blmpop',
                    'bzpopmin', 'bzpopmax', 'bzmpop', 'blmovem', 'bzmove',
                    'wait', 'waitaof'}

def _variant_rows():
    rows = []
    for group, fn, iface, title, blurb in GROUPS:
        rows.extend(rows_of(group))
    return rows


def _row_by_cmd(cmd):
    for r in _variant_rows():
        if r[0] == cmd:
            return r
    return None


def _variant_spec_params(row, extra_param, with_defaults=True):
    params = params_for_cj(row, with_defaults=with_defaults)
    parts = split_params(params) if params else []
    pos = [d for d in parts if '!:' not in d]
    named = [d for d in parts if '!:' in d]
    merged = pos + ([extra_param] if extra_param else []) + named
    return ', '.join(merged)


def _call_args(params):
    out = []
    for d in (split_params(params) if params else []):
        nm = d.split(':')[0].replace('!', '').strip()
        out.append(nm if '!:' not in d else nm + ': ' + nm)
    return ', '.join(out)


def _variant_meta():
    out = []
    for (group, iface, name, base_cmd, extra_param, extra_lines, ret, cast, is_write) in VARIANT_SPECS:
        row = _row_by_cmd(base_cmd)
        if row is None:
            continue
        out.append(dict(group=group, iface=iface, name=name,
                        params=_variant_spec_params(row, extra_param, with_defaults=True),
                        params_iface=_variant_spec_params(row, extra_param, with_defaults=False),
                        ret=ret, cast=cast, is_write=is_write, key='key', tokens=[]))
    for (group, iface, name, cmd, params, ret, cast, is_write, key_param, tokens) in SIMPLE_VARIANTS:
        out.append(dict(group=group, iface=iface, name=name, params=params, params_iface=params,
                        ret=ret, cast=cast, is_write=is_write, key=key_param, tokens=tokens))
    for (group, iface, name, params, ret, body, key_param, is_write) in MANUAL_METHODS:
        out.append(dict(group=group, iface=iface, name=name, params=params, params_iface=params,
                        ret=ret, cast=None, is_write=is_write, key=key_param, tokens=[]))
    return out


def variant_declarations_by_iface():
    out = {g[2]: [] for g in GROUPS}
    for m in _variant_meta():
        out.setdefault(m['iface'], []).append('    func ' + m['name'] + '(' + m['params_iface'] + '): ' + m['ret'])
    return out


def unavailable_variant_lines():
    out = []
    for m in _variant_meta():
        out.append('    public func ' + m['name'] + '(' + m['params_iface'] + '): ' + m['ret'] + ' {')
        out.append('        throw UnavailableNodeException(peer)')
        out.append('    }')
        out.append('')
    return out


def delegate_variant_lines(kind):
    out = []
    for m in _variant_meta():
        call = m['name'] + '(' + _call_args(m['params']) + ')'
        key = m['key'] or 'key'
        out.append('    public func ' + m['name'] + '(' + m['params'] + '): ' + m['ret'] + ' {')
        if kind == 'single':
            out.append('        return doExecute({ c: SingleClient => c.' + call + ' })')
        elif kind == 'master':
            if m['is_write']:
                out.append('        return doExecuteMaster({ c: SingleClient => c.' + call + ' })')
            else:
                out.append('        return doExecuteRead(Some(' + key + '), { c: SingleClient => c.' + call + ' })')
        elif kind == 'multi':
            out.append('        return doExecuteKeyed(' + key + ', { c: SingleClient => c.' + call + ' })')
        elif kind == 'multimaster':
            out.append('        let __peer = peerOf(' + key + ')')
            if m['is_write']:
                out.append('        let __r = doExecuteOn(__peer, { c: SingleClient => c.' + call + ' })')
                out.append('        masters[__peer].markWriteKey(' + key + ')')
                out.append('        return __r')
            else:
                out.append('        return doExecuteReadOn(__peer, Some(' + key + '), { c: SingleClient => c.' + call + ' })')
        elif kind == 'cluster':
            out.append('        return doExecuteKeyed(' + key + ', { shard: Command => shard.' + call + ' })')
        elif kind in ('sentinel', 'wrapper'):
            out.append('        return doExecute({ shard: Command => shard.' + call + ' })')
        out.append('    }')
        out.append('')
    return out


def delegate_method(r, kind):
    """把一条命令生成为委派实现。multi 类：有键按哈希定位子池；无键显式不支持。"""
    cmd = r[0]
    params = params_for_cj(r, with_defaults=True)
    ret = effective_ret(r[6], r[7])
    parts = split_params(params) if params else []
    args = []
    for d in parts:
        name = d.split(':')[0].replace('!', '').strip()
        args.append(name if '!:' not in d else name + ': ' + name)
    call = r[1] + '(' + ', '.join(args) + ')'
    out = []
    out.append('    public func ' + r[1] + '(' + params + '): ' + ret + ' {')
    if kind in ('sentinel', 'wrapper'):
        out.append('        return doExecute({ shard: Command => shard.' + call + ' })')
        out.append('    }')
        return out
    if kind == 'cluster':
        pos = [d for d in parts if '!:' not in d]
        keys_arr = next((d for d in pos if d.split(':')[0].strip() == 'keys' and d.split(':')[1].strip() == 'Array<String>'), None)
        pair_arr = next((d for d in pos if d.split(':')[0].strip() == 'keys' and d.split(':')[1].strip() == 'Array<(String, String)>'), None)
        KEY_PARAM_NAMES = ('key', 'key1', 'key2', 'newkey', 'destkey', 'source', 'destination')
        key_names = [d.split(':')[0].strip() for d in pos
                     if d.split(':')[1].strip() in ('String', '?String')
                     and d.split(':')[0].strip() in KEY_PARAM_NAMES]
        has_keys = keys_arr is not None or pair_arr is not None
        if has_keys and len(key_names) == 0:
            if pair_arr is not None:
                out.append('        let __pairKeys = ArrayList<String>()')
                out.append('        for ((__k, _) in keys) { __pairKeys.add(__k) }')
                out.append('        return doExecuteSlot(slotOfKeys(__pairKeys.toArray()), { shard: Command => shard.' + call + ' })')
            else:
                out.append('        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.' + call + ' })')
        elif not has_keys and len(key_names) == 1:
            out.append('        return doExecuteKeyed(' + key_names[0] + ', { shard: Command => shard.' + call + ' })')
        elif has_keys or len(key_names) > 1:
            # 多键命令：所有键（含 destkey/destination/source/成对键首项等）必须同槽，生成完整校验
            out.append('        let __allKeys = ArrayList<String>()')
            if keys_arr is not None:
                out.append('        for (__k in keys) { __allKeys.add(__k) }')
            if pair_arr is not None:
                out.append('        for ((__k, _) in keys) { __allKeys.add(__k) }')
            for kn in key_names:
                out.append('        __allKeys.add(' + kn + ')')
            out.append('        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.' + call + ' })')
        else:
            out.append('        throw RedisErrorException("' + cmd + ' is not supported on a cluster client")')
        out.append('    }')
        return out
    blocking = r[1] in BLOCKING_METHODS
    conditional_block = cmd in ('XREAD', 'XREADGROUP')
    if kind == 'single':
        if conditional_block:
            out.append('        if (blockMilliseconds.isSome()) {')
            out.append('            return doExecuteBlocking({ c: SingleClient => c.' + call + ' })')
            out.append('        }')
            out.append('        return doExecute({ c: SingleClient => c.' + call + ' })')
        else:
            fn = 'doExecuteBlocking' if blocking else 'doExecute'
            out.append('        return ' + fn + '({ c: SingleClient => c.' + call + ' })')
    elif kind == 'master':
        if conditional_block:
            out.append('        if (blockMilliseconds.isSome()) {')
            out.append('            return doExecuteBlocking({ c: SingleClient => c.' + call + ' })')
            out.append('        }')
        if blocking:
            out.append('        return doExecuteBlocking({ c: SingleClient => c.' + call + ' })')
            out.append('    }')
            return out
        e = EXTRA_CACHE['data'].get(cmd)
        flags = (e.get('command_flags') or []) if e else []
        is_write = 'write' in flags
        is_readonly = ('readonly' in flags) and not is_write
        FIXED_MASTER = {'KEYS', 'SCAN', 'MULTI', 'EXEC', 'DISCARD', 'WATCH', 'UNWATCH', 'SELECT', 'PING'}
        pos = [d for d in parts if '!:' not in d]
        KEY_NAMES = ('key', 'key1', 'key2', 'source', 'destination')
        key_arr = next((d for d in pos if d.split(':')[0].strip() == 'keys'
                        and d.split(':')[1].strip() == 'Array<String>'), None)
        key_single = next((d for d in pos if d.split(':')[1].strip() in ('String', '?String')
                           and d.split(':')[0].strip() in KEY_NAMES), None)
        if cmd in FIXED_MASTER or not (is_write or is_readonly):
            out.append('        return doExecuteMaster({ c: SingleClient => c.' + call + ' })')
        elif is_write:
            out.append('        let __r = doExecuteMaster({ c: SingleClient => c.' + call + ' })')
            if key_single is not None:
                kn = key_single.split(':')[0].strip()
                if '?String' in key_single:
                    out.append('        if (let Some(__k) <- ' + kn + ') { markWriteKey(__k) }')
                else:
                    out.append('        markWriteKey(' + kn + ')')
            elif key_arr is not None:
                out.append('        markWriteKeys(keys)')
            out.append('        return __r')
        else:
            # readonly：读从，主读回退由池内处理
            if key_single is not None:
                kn = key_single.split(':')[0].strip()
                if '?String' in key_single:
                    out.append('        return doExecuteRead(' + kn + ', { c: SingleClient => c.' + call + ' })')
                else:
                    out.append('        return doExecuteRead(Some(' + kn + '), { c: SingleClient => c.' + call + ' })')
            elif key_arr is not None:
                out.append('        return doExecuteReadKeys(keys, { c: SingleClient => c.' + call + ' })')
            else:
                out.append('        return doExecuteRead(None, { c: SingleClient => c.' + call + ' })')
        out.append('    }')
        return out
    elif kind == 'multimaster':
        if cmd == 'KEYS':
            # 全库键遍历（一次性模式）：逐分片主节点 KEYS 并去重
            out.append('        let __out = ArrayList<String>()')
            out.append('        for ((_, __mp) in masters) {')
            out.append('            for (__k in __mp.keys(pattern)) {')
            out.append('                if (!__out.contains(__k)) { __out.add(__k) }')
            out.append('            }')
            out.append('        }')
            out.append('        return __out')
            out.append('    }')
            return out
        pos = [d for d in parts if '!:' not in d]
        keys_arr = next((d for d in pos if d.split(':')[0].strip() == 'keys' and d.split(':')[1].strip() == 'Array<String>'), None)
        KEY_PARAM_NAMES = ('key', 'key1', 'key2', 'newkey', 'destkey', 'source', 'destination')
        key_names = [d.split(':')[0].strip() for d in pos
                     if d.split(':')[1].strip() in ('String', '?String')
                     and d.split(':')[0].strip() in KEY_PARAM_NAMES]
        if keys_arr is None and len(key_names) == 0:
            out.append('        throw RedisErrorException("' + cmd + ' is not supported on a multi-node pool")')
            out.append('    }')
            return out
        if keys_arr is not None or len(key_names) > 1:
            out.append('        let __allKeys = ArrayList<String>()')
            if keys_arr is not None:
                out.append('        for (__k in keys) { __allKeys.add(__k) }')
            for kn in key_names:
                out.append('        __allKeys.add(' + kn + ')')
            out.append('        let __peer = requireSameNode(__allKeys.toArray())')
        else:
            out.append('        let __peer = peerOf(' + key_names[0] + ')')
        if blocking:
            out.append('        return doExecuteBlockingOn(__peer, { c: SingleClient => c.' + call + ' })')
            out.append('    }')
            return out
        e = EXTRA_CACHE['data'].get(cmd)
        flags = (e.get('command_flags') or []) if e else []
        is_write = 'write' in flags
        is_readonly = ('readonly' in flags) and not is_write
        FIXED_MASTER = {'KEYS', 'SCAN', 'MULTI', 'EXEC', 'DISCARD', 'WATCH', 'UNWATCH', 'SELECT', 'PING'}
        if cmd in FIXED_MASTER or not (is_write or is_readonly):
            out.append('        return doExecuteOn(__peer, { c: SingleClient => c.' + call + ' })')
        elif is_write:
            out.append('        let __r = doExecuteOn(__peer, { c: SingleClient => c.' + call + ' })')
            if keys_arr is not None:
                out.append('        masters[__peer].markWriteKeys(keys)')
            elif len(key_names) > 1:
                for kn in key_names:
                    out.append('        masters[__peer].markWriteKey(' + kn + ')')
            else:
                out.append('        masters[__peer].markWriteKey(' + key_names[0] + ')')
            out.append('        return __r')
        else:
            if keys_arr is not None:
                out.append('        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.' + call + ' })')
            elif len(key_names) == 1:
                out.append('        return doExecuteReadOn(__peer, Some(' + key_names[0] + '), { c: SingleClient => c.' + call + ' })')
            else:
                out.append('        let __readKeys: Array<String> = [' + ', '.join(key_names) + ']')
                out.append('        return doExecuteReadKeysOn(__peer, __readKeys, { c: SingleClient => c.' + call + ' })')
        out.append('    }')
        return out
    else:
        if cmd == 'KEYS' and kind in ('multi', 'multimaster'):
            # 全库键遍历（一次性模式）：逐节点 KEYS 并去重
            if kind == 'multi':
                out.append('        let __nodes = sortedNodes()')
                out.append('        let __out = ArrayList<String>()')
                out.append('        for (__n in __nodes) {')
                out.append('            for (__k in pools[__n].keys(pattern)) {')
                out.append('                if (!__out.contains(__k)) { __out.add(__k) }')
                out.append('            }')
                out.append('        }')
            else:
                out.append('        let __out = ArrayList<String>()')
                out.append('        for ((_, __mp) in masters) {')
                out.append('            for (__k in __mp.keys(pattern)) {')
                out.append('                if (!__out.contains(__k)) { __out.add(__k) }')
                out.append('            }')
                out.append('        }')
            out.append('        return __out')
            out.append('    }')
            return out
        pos = [d for d in parts if '!:' not in d]
        keys_arr = next((d for d in pos if d.split(':')[0].strip() == 'keys' and d.split(':')[1].strip() == 'Array<String>'), None)
        KEY_PARAM_NAMES = ('key', 'key1', 'key2', 'newkey', 'destkey', 'source', 'destination')
        key_names = [d.split(':')[0].strip() for d in pos
                     if d.split(':')[1].strip() in ('String', '?String')
                     and d.split(':')[0].strip() in KEY_PARAM_NAMES]
        on_fn = 'doExecuteBlockingOn' if blocking else 'doExecuteOn'
        keyed_fn = 'doExecuteBlockingKeyed' if blocking else 'doExecuteKeyed'
        if keys_arr is not None or len(key_names) > 1:
            # 多键命令：所有键必须同节点（含 destkey/destination/source 等）
            if keys_arr is not None:
                out.append('        let __allKeys = ArrayList<String>()')
                out.append('        for (__k in keys) { __allKeys.add(__k) }')
                for kn in key_names:
                    out.append('        __allKeys.add(' + kn + ')')
                expr = '__allKeys.toArray()'
            else:
                expr = '[' + ', '.join(key_names) + ']'
            out.append('        let __peer = requireSameNode(' + expr + ')')
            out.append('        return ' + on_fn + '(__peer, { c: SingleClient => c.' + call + ' })')
        elif len(key_names) == 1:
            out.append('        return ' + keyed_fn + '(' + key_names[0] + ', { c: SingleClient => c.' + call + ' })')
        else:
            out.append('        throw RedisErrorException("' + cmd + ' is not supported on a multi-node pool")')
    out.append('    }')
    return out


def delegate_helpers(kind):
    if kind == 'single':
        return ['    /** 借连接执行；成功归还、失败按判活归还（关闭坏连接）。 */',
                '    private func doExecute<T>(body: (SingleClient) -> T): T {',
                '        let client = borrowRaw()',
                '        try {',
                '            let r = body(client)',
                '            releaseClient(client)',
                '            return r',
                '        } catch (e: Exception) {',
                '            releaseClientAfterFailure(client)',
                '            throw e',
                '        }',
                '    }']
    if kind == 'sentinel':
        return ['    /** 全部命令委派给内部数据池（主从池或单节点池）。 */',
                '    private func doExecute<T>(body: (Command) -> T): T {',
                '        return body(shard())',
                '    }']
    if kind == 'wrapper':
        return ['    /** 全部命令委派给内部数据池（静态哨兵拓扑的四种池之一）。 */',
                '    private func doExecute<T>(body: (Command) -> T): T {',
                '        return body(inner)',
                '    }']
    if kind == 'cluster':
        return ['    /** 有键命令：按槽定位分片（Command），MOVED/ASK/CLUSTERDOWN 按规则处理。 */',
                '    private func doExecuteKeyed<T>(key: String, body: (Command) -> T): T {',
                '        return doExecuteSlot(slotOf(key), body)',
                '    }',
                '',
                '    /** 在给定槽的分片上执行：MOVED 刷新重路由、ASK 同连接 ASKING 一次性转向、CLUSTERDOWN 刷新重试。 */',
                '    private func doExecuteSlot<T>(slot: Int64, body: (Command) -> T): T {',
                '        var redirects: Int64 = 0',
                '        var current = slot',
                '        while (true) {',
                '            maybeRefreshSlots()',
                '            let shard = shardAt(current)',
                '            try {',
                '                return body(shard)',
                '            } catch (e: Exception) {',
                '                if (let re: RedisErrorException <- e) {',
                '                    let msg = re.message',
                '                    if (msg.startsWith("CLUSTERDOWN")) {',
                '                        redirects += 1',
                '                        if (redirects > maxRedirects) {',
                '                            throw re',
                '                        }',
                '                        refreshSlots()',
                '                        continue',
                '                    }',
                '                    match (parseRedirect(msg)) {',
                '                        case Some((moved, newSlot, node)) =>',
                '                            redirects += 1',
                '                            if (redirects > maxRedirects) {',
                '                                if (moved) {',
                '                                    throw MovedRedirectException(re.message)',
                '                                }',
                '                                throw AskRedirectException(re.message)',
                '                            }',
                '                            if (moved) {',
                '                                refreshSlots()',
                '                                current = newSlot',
                '                            } else {',
                '                                return executeAsk(node, body)',
                '                            }',
                '                        case None => throw re',
                '                    }',
                '                } else if (let ce: ConnectionException <- e) {',
                '                    refreshSlotsQuietly()',
                '                    throw ce',
                '                } else {',
                '                    throw e',
                '                }',
                '            }',
                '        }',
                '        throw RedisErrorException("unreachable")',
                '    }']
    if kind == 'multimaster':
        return ['    /** 有键命令：按 key 哈希定位到分片（MasterSlavePool）后走其 active（写/固定走主用）。 */',
                '    private func doExecuteKeyed<T>(key: String, body: (SingleClient) -> T): T {',
                '        return doExecuteOn(peerOf(key), body)',
                '    }',
                '',
                '    /** 在已定位的主从组上执行（写/固定走主）：借 active 连接，归还凭 (node, client)。 */',
                '    private func doExecuteOn<T>(peer: String, body: (SingleClient) -> T): T {',
                '        let (__node, __client) = masters[peer].borrow()',
                '        try {',
                '            let r = body(__client)',
                '            masters[peer].release(__node, __client)',
                '            return r',
                '        } catch (e: Exception) {',
                '            masters[peer].releaseAfterFailure(__node, __client)',
                '            throw e',
                '        }',
                '    }',
                '',
                '    /** 只读带键命令：委派给分片的 MasterSlavePool.doExecuteRead（读从/读己之写/主不可用降级）。 */',
                '    private func doExecuteReadOn<T>(peer: String, key: ?String, body: (SingleClient) -> T): T {',
                '        return masters[peer].doExecuteRead(key, body)',
                '    }',
                '',
                '    /** 只读多键命令：委派给分片的 MasterSlavePool.doExecuteReadKeys。 */',
                '    private func doExecuteReadKeysOn<T>(peer: String, keys: Array<String>, body: (SingleClient) -> T): T {',
                '        return masters[peer].doExecuteReadKeys(keys, body)',
                '    }']
    if kind == 'multi':
        return ['    /** 有键命令：哈希定位到子池后执行。 */',
                '    private func doExecuteKeyed<T>(key: String, body: (SingleClient) -> T): T {',
                '        return doExecuteOn(peerOf(key), body)',
                '    }',
                '',
                '    /** 在已定位的子池上执行（多键同节点命令）。 */',
                '    private func doExecuteOn<T>(peer: String, body: (SingleClient) -> T): T {',
                '        let client = pools[peer].borrowRaw()',
                '        try {',
                '            let r = body(client)',
                '            pools[peer].releaseClient(client)',
                '            return r',
                '        } catch (e: Exception) {',
                '            pools[peer].releaseClientAfterFailure(client)',
                '            throw e',
                '        }',
                '    }']
    return ['    /** 借 active 节点执行；成功归还、失败按判活归还。 */',
            '    private func doExecuteMaster<T>(body: (SingleClient) -> T): T {',
            '        let (node, client) = borrow()',
            '        try {',
            '            let r = body(client)',
            '            release(node, client)',
            '            return r',
            '        } catch (e: Exception) {',
            '            releaseAfterFailure(node, client)',
            '            throw e',
            '        }',
            '    }']


def blocking_helpers(kind):
    if kind in ('single', 'master'):
        return ['',
                '    /** 阻塞命令：走独立阻塞池借还（不占普通池连接）。 */',
                '    private func doExecuteBlocking<T>(body: (SingleClient) -> T): T {',
                '        let (node, client) = borrowBlocking()',
                '        try {',
                '            let r = body(client)',
                '            releaseBlocking(node, client)',
                '            return r',
                '        } catch (e: Exception) {',
                '            releaseBlockingAfterFailure(node, client)',
                '            throw e',
                '        }',
                '    }']
    if kind == 'multi':
        return ['',
                '    /** 阻塞命令（单键）：按 key 定位后走对应节点的阻塞池。 */',
                '    private func doExecuteBlockingKeyed<T>(key: String, body: (SingleClient) -> T): T {',
                '        let (node, client) = borrowBlocking(key)',
                '        try {',
                '            let r = body(client)',
                '            releaseBlocking(node, client)',
                '            return r',
                '        } catch (e: Exception) {',
                '            releaseBlockingAfterFailure(node, client)',
                '            throw e',
                '        }',
                '    }',
                '',
                '    /** 阻塞命令（已定位节点）：走该节点的阻塞池。 */',
                '    private func doExecuteBlockingOn<T>(peer: String, body: (SingleClient) -> T): T {',
                '        let (node, client) = borrowBlockingOf(peer)',
                '        try {',
                '            let r = body(client)',
                '            releaseBlocking(node, client)',
                '            return r',
                '        } catch (e: Exception) {',
                '            releaseBlockingAfterFailure(node, client)',
                '            throw e',
                '        }',
                '    }']
    if kind == 'multimaster':
        return ['',
                '    private func doExecuteBlockingKeyed<T>(key: String, body: (SingleClient) -> T): T {',
                '        return doExecuteBlockingOn(peerOf(key), body)',
                '    }',
                '',
                '    private func doExecuteBlockingOn<T>(peer: String, body: (SingleClient) -> T): T {',
                '        let (node, client) = masters[peer].borrowBlocking()',
                '        try {',
                '            let r = body(client)',
                '            masters[peer].releaseBlocking(node, client)',
                '            return r',
                '        } catch (e: Exception) {',
                '            masters[peer].releaseBlockingAfterFailure(node, client)',
                '            throw e',
                '        }',
                '    }']
    return []


def emit_delegate_class(cls, kind, filename, header_imports):
    rows = []
    for group, fn, iface, title, blurb in GROUPS:
        rows.extend(rows_of(group))
    rows.sort(key=lambda r: r[0])
    _pkg = 'package fountain::f_redis.cluster' if kind == 'cluster' else ('package fountain::f_redis.sentinel' if kind in ('sentinel', 'wrapper') else 'package fountain::f_redis.pool')
    body = [CJ_HEADER.replace('package fountain::f_redis.command', _pkg), '']
    body.extend(header_imports)
    body.append('')
    conformance = 'StaticSentinelHandle' if kind == 'wrapper' else 'Command'
    body.append('extend ' + cls + ' <: ' + conformance + ' {')
    body.extend(delegate_helpers(kind))
    body.extend(blocking_helpers(kind))
    body.append('')
    for r in rows:
        body.extend(delegate_method(r, kind))
        body.append('')
    body.extend(delegate_variant_lines(kind))
    body.append('}')
    target_dir = {'cluster': 'cluster', 'sentinel': 'sentinel', 'wrapper': 'sentinel'}.get(kind, 'pool')
    target = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'src', target_dir, filename)
    with open(target, 'w', encoding='utf-8') as f:
        f.write('\n'.join(body) + '\n')
    print('emitted', cls, len(rows))


def emit_static_sentinel():
    """生成静态拓扑哨兵包装类（整类输出，方法为类成员而非跨包扩展，保证外部可调用）。"""
    rows = []
    for group, fn, iface, title, blurb in GROUPS:
        rows.extend(rows_of(group))
    rows.sort(key=lambda r: r[0])
    body = [CJ_HEADER.replace('package fountain::f_redis.command', 'package fountain::f_redis.sentinel'), '']
    body.append('import fountain::f_redis.command.*')
    body.append('import fountain::f_redis.exception.RedisErrorException')
    body.append('import fountain::f_redis.pool.UnavailableSwitch')
    body.append('')
    body.append('/**')
    body.append(' * 静态拓扑哨兵客户端：不建立 Sentinel 控制连接，仅按调用方给定拓扑持有数据池')
    body.append(' * （ClientPool / MasterSlavePool / MultiPool / MultiMasterSlavePool 之一）。')
    body.append(' *')
    body.append(' * 全部命令委派给内部池；同时对外暴露手动可用性开关（markUnavailable/isUnavailable），')
    body.append(' * 单主、主从、多主与多主多从四种静态拓扑均有意义。')
    body.append(' */')
    body.append('public class StaticSentinelClient <: Command & UnavailableSwitch {')
    body.append('    private let inner: Command')
    body.append('')
    body.append('    public init(inner: Command) {')
    body.append('        this.inner = inner')
    body.append('    }')
    body.append('')
    body.append('    /** 内部数据池（供广播等组合入口解包）。 */')
    body.append('    public func innerCommand(): Command {')
    body.append('        return inner')
    body.append('    }')
    body.append('')
    body.append('    /** 全部命令委派给内部数据池。 */')
    body.append('    private func doExecute<T>(body: (Command) -> T): T {')
    body.append('        return body(inner)')
    body.append('    }')
    body.append('')
    body.append('    public func markUnavailable(peer: String, unavailable!: Bool = true): Unit {')
    body.append('        if (let sw: UnavailableSwitch <- inner) {')
    body.append('            sw.markUnavailable(peer, unavailable: unavailable)')
    body.append('            return')
    body.append('        }')
    body.append('        throw RedisErrorException("static sentinel topology does not support markUnavailable")')
    body.append('    }')
    body.append('')
    body.append('    public func isUnavailable(peer: String): Bool {')
    body.append('        if (let sw: UnavailableSwitch <- inner) {')
    body.append('            return sw.isUnavailable(peer)')
    body.append('        }')
    body.append('        return false')
    body.append('    }')
    body.append('')
    body.append('    public func isClosed(): Bool {')
    body.append('        if (let r: Resource <- inner) {')
    body.append('            return r.isClosed()')
    body.append('        }')
    body.append('        return false')
    body.append('    }')
    body.append('')
    body.append('    public func close(): Unit {')
    body.append('        if (let r: Resource <- inner) {')
    body.append('            r.close()')
    body.append('        }')
    body.append('    }')
    body.append('')
    for r in rows:
        body.extend(delegate_method(r, 'wrapper'))
        body.append('')
    body.extend(delegate_variant_lines('wrapper'))
    body.append('}')
    target = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'src', 'sentinel', 'static_sentinel_client.cj')
    with open(target, 'w', encoding='utf-8') as f:
        f.write('\n'.join(body) + '\n')
    print('emitted StaticSentinelClient', len(rows))


def emit_client():
    os.makedirs(CLIENT_SRC, exist_ok=True)
    rows = []
    for group, fn, iface, title, blurb in GROUPS:
        rows.extend(rows_of(group))
    rows.sort(key=lambda r: r[0])
    body = [CJ_HEADER.replace('package fountain::f_redis.command', 'package fountain::f_redis.client'), '']
    body.append('import std.collection.{ArrayList, HashMap, HashSet}')
    body.append('import std.time.*')
    body.append('import fountain::f_redis.command.*')
    body.append('import fountain::f_redis.convert.*')
    body.append('import fountain::f_redis.exception.RedisErrorException')
    body.append('import fountain::f_redis.value.*')
    body.append('import fountain::f_redis.resp.{Reply, Resp}')
    body.append('')
    body.append('public class SingleClient <: Command {')
    body.append('    private let resp: Resp')
    body.append('    private let timeout: ?Duration')
    body.append('')
    body.append('    protected init(resp: Resp, timeout!: ?Duration = None) {')
    body.append('        this.resp = resp')
    body.append('        this.timeout = timeout')
    body.append('    }')
    body.append('')
    body.append('    public func isClosed(): Bool {')
    body.append('        return resp.isClosed()')
    body.append('    }')
    body.append('')
    body.append('    public func close(): Unit {')
    body.append('        resp.close()')
    body.append('    }')
    body.append('')
    body.append('    /**')
    body.append('     * 连接是否仍可复用：先看是否已关闭，再发一次 `PING` 要求回 `PONG`；')
    body.append('     * 任何异常都视为不可用（超时/断连/残留响应都会走到这里）。')
    body.append('     */')
    body.append('    public func isAlive(): Bool {')
    body.append('        if (isClosed()) {')
    body.append('            return false')
    body.append('        }')
    body.append('        try {')
    body.append('            return ping() == "PONG"')
    body.append('        } catch (e: Exception) {')
    body.append('            return false')
    body.append('        }')
    body.append('    }')
    body.append('')
    body.append('    private func elem(value: String): String { return value }')
    body.append('')
    body.append('    private func elem(value: Int64): String { return value.toString() }')
    body.append('')
    body.append('    private func elem(value: Float64): String { return value.toString() }')
    body.append('')
    # 阻塞命令（BLPOP/BZPOPMIN 等）的 timeout 单位是**秒**（可为小数），不是毫秒
    body.extend([
        '    private func elem(value: Duration): String {',
        '        let totalMs = millis(value)',
        '        let whole = totalMs / 1000',
        '        let frac = totalMs % 1000',
        '        if (frac == 0) { return whole.toString() }',
        '        var f = frac.toString()',
        '        while (f.size < 3) { f = "0" + f }',
        '        return whole.toString() + "." + f',
        '    }',
    ])
    body.append('')
    body.append('    /** 原样执行一条命令（内部用：多键聚合、裸命令、脚本调用）。 */')
    body.append('    public func rawExecute(command: String, args: Array<String>): Reply {')
    body.append('        return this.dispatch(command, args, false)')
    body.append('    }')
    body.append('')
    body.append('    /** 二进制安全逃生口：参数按原始字节编码发送（不做 UTF-8 转换）。 */')
    body.append('    public func rawExecuteBytes(command: String, args: Array<Array<Byte>>): Reply {')
    body.append('        return resp.executeBytes(command, args, timeout: timeout)')
    body.append('    }')
    body.append('')
    body.append('    private func dispatch(command: String, args: Array<String>, isWrite: Bool): Reply {')
    body.append('        return resp.execute(command, args, timeout: timeout)')
    body.append('    }')
    body.append('')
    for r in rows:
        body.append(client_method(r))
        body.append('')
    _existing_methods = {r[1] for r in rows}
    for (name, base_cmd, tokens, params, ret, cast) in SUBCOMMAND_METHODS:
        if name in _existing_methods:
            continue
        sig_parts = []
        for (pname, ptype) in params:
            sig_parts.append(pname + ': ' + ptype)
        body.append('    public func ' + name + '(' + ', '.join(sig_parts) + '): ' + ret + ' {')
        body.append('        let a = ArrayList<String>()')
        for t in tokens:
            body.append('        a.add("' + t + '")')
        for (pname, ptype) in params:
            if ptype.endswith('>') and ptype.startswith('Array'):
                body.append('        for (x in ' + pname + ') { a.add(elem(x)) }')
            else:
                body.append('        a.add(elem(' + pname + '))')
        cmd_text = base_cmd + (' ' + ' '.join(tokens) if tokens else '')
        body.append('        let r = this.dispatch("' + cmd_text + '", a.toArray(), false)')
        body.append('        return ' + cast + '(r)')
        body.append('    }')
        body.append('')
    for (group, iface, name, params, ret, body_lines, key_param, is_write) in MANUAL_METHODS:
        body.append('    public func ' + name + '(' + params + '): ' + ret + ' {')
        body.extend(body_lines)
        body.append('    }')
        body.append('')
    for (group, iface, name, base_cmd, extra_param, extra_lines, ret, cast, is_write) in VARIANT_SPECS:
        row = next((r for r in rows if r[0] == base_cmd), None)
        if row is None:
            continue
        globals()['RECORDING'] = True
        globals()['PLAN_TREE'] = {'kind': 'root', 'children': []}
        globals()['PLAN_STACK'] = [globals()['PLAN_TREE']]
        merged = _variant_spec_params(row, extra_param, with_defaults=True)
        plan = globals()['PLAN_TREE']['children']
        globals()['RECORDING'] = False
        body.append('    public func ' + name + '(' + merged + '): ' + ret + ' {')
        body.append('        let a = ArrayList<String>()')
        emit_nodes(prune_plan(plan, EXCLUDE_PARAMS.get(base_cmd, set())), body)
        body.extend(extra_lines)
        body.append('        let r = this.dispatch("' + base_cmd + '", a.toArray(), ' + ('true' if is_write else 'false') + ')')
        body.append('        return ' + cast + '(r)')
        body.append('    }')
        body.append('')
    for (group, iface, name, cmd, params, ret, cast, is_write, key_param, tokens) in SIMPLE_VARIANTS:
        body.append('    public func ' + name + '(' + params + '): ' + ret + ' {')
        body.append('        let a = ArrayList<String>()')
        for p in split_params(params):
            pname = p.split(':')[0].replace('!', '').strip()
            body.append('        a.add(elem(' + pname + '))')
        for tok in tokens:
            body.append('        a.add("' + tok + '")')
        body.append('        return ' + cast + '(this.dispatch("' + cmd + '", a.toArray(), ' + ('true' if is_write else 'false') + '))')
        body.append('    }')
        body.append('')
    body.append('}')
    open(os.path.join(CLIENT_SRC, 'single_client.cj'), 'w', encoding='utf-8').write('\n'.join(body) + '\n')
    print('emitted SingleClient', len(rows))


def main():
    data = json.load(open(DATA, encoding='utf-8'))
    os.makedirs(OUT, exist_ok=True)
    index_rows = []
    for group, fn, iface, title, blurb in GROUPS:
        aliases = (group,) + GROUP_ALIAS.get(group, ())
        items = [(k, v) for k, v in data.items() if v.get('group') in aliases]
        items.sort(key=lambda kv: kv[0])
        rows = []
        names = []
        for cmd, e in items:
            m = method_name(cmd)
            names.append(m)
            syn = syntax_of(e)
            rt, todo = return_type(group, cmd)
            rt = norm_rt(rt, e, cmd)
            if rt != 'T':
                todo = False
            rows.append((cmd, m, (cmd + ' ' + syn).strip() if syn else cmd + ' <见官方文档>',
                         short_complexity(e.get('complexity') or ''),
                         flags_of(e) + ' · ' + key_of(e), e.get('since') or '—', rt, todo,
                         signature(e, m, cmd, rt, todo)))
        rows_for_group = rows
        for e in EXTRA.get(group, []):
            m = method_name(e['name'])
            names.append(m)
            rt, todo = return_type(group, e['name'])
            sig_lines = ['    func ' + m + '(' + ', '.join(e['params']) + '): ' + rt
                         + ('  // 返回类型待核定' if todo else '')]
            rows.append((e['name'], m, e['args_text'], short_complexity(e['complexity']),
                         ''.join(FLAG_MAP.get(f, f) for f in e['flags']) + ' · ' + e['keys'],
                         e['since'], rt, todo, sig_lines))
        rows.sort(key=lambda r: r[0])
        dup = [m for m, c in collections.Counter(names).items() if c > 1]
        lines = [f'# {title} · `{iface}`', '',
                 blurb, '',
                 f'- Redis 命令组：{", ".join("`" + g + "`" for g in aliases)}',
                 f'- 命令数：**{len(rows)}**（含容器命令与子命令）',
                 '- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更', '']
        if dup:
            lines.append(f'> 方法名重复（需人工消歧）：{", ".join("`" + d + "`" for d in dup)}')
            lines.append('')
        todo_n = sum(1 for r in rows if r[7])
        lines.insert(5, f'- 返回类型：已定 **{len(rows) - todo_n}** 条 / 待核定 **{todo_n}** 条（`T`）')
        lines += ['| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |',
                  '| --- | --- | --- | --- | --- | --- | --- |']
        for cmd, m, syn, cplx, fk, since, rt, todo, _sig in rows:
            star = ' ★' if since.startswith('8.12') else ''
            rt_cell = f'`{rt}`' + ('（待核定）' if todo else '')
            lines.append(f'| `{cmd}`{star} | `{m}` | `{esc(syn)}` | {esc(cplx)} | `{esc(fk)}` | {rt_cell} | {since} |')
        lines += ['', f'## 接口骨架（`fountain::f_redis.command`）', '', '```cangjie',
                  f'public interface {iface} {{']
        for r in rows:
            lines.extend(r[8])
        lines += ['}', '```', '',
                  '> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、',
                  '> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。',
                  '> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；',
                  '> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。', '']
        open(os.path.join(OUT, fn), 'w', encoding='utf-8').write('\n'.join(lines))
        index_rows.append((title, iface, fn, len(rows), len(rows) - todo_n, todo_n))
        print(f'{fn}: {len(rows)} commands, dup={dup}')

    idx = ['# 命令覆盖清单 · 索引', '',
           '按 Redis 8.12 官方命令分类组织，共 **%d 个分类接口**，合计 **%d 个命令**。' % (len(index_rows), sum(r[3] for r in index_rows)), '',
           '返回类型进度：**%d / %d 已定**，%d 条待逐条核定（`T`）。' % (
               sum(r[4] for r in index_rows), sum(r[3] for r in index_rows), sum(r[5] for r in index_rows)), '',
           '| 分类 | 接口 | 命令数 | 返回已定 | 待核定 | 文件 |',
           '| --- | --- | --- | --- | --- | --- |']
    for title, iface, fn, n, fixed, todo_n in index_rows:
        idx.append(f'| {title} | `{iface}` | {n} | {fixed} | {todo_n} | [{fn}](./{fn}) |')
    idx += ['', '## 标志位说明', '',
            '| 字母 | 含义 |', '| --- | --- |',
            '| `R` | readonly，只读命令，可路由到从节点 |',
            '| `W` | write，写命令，必须路由到主节点 |',
            '| `B` | blocking，阻塞命令，独占连接 |',
            '| `A` | admin，管理员命令 |',
            '| `PS` | pubsub，订阅/发布类命令 |',
            '| `S` | noscript，禁止在脚本内调用 |', '',
            '`denyoom`/`loading`/`stale` 等生命周期标志与客户端路由无关，未列出。', '',
            '键列（路由元数据）：', '',
            '| 记法 | 含义 | 例 |',
            '| --- | --- | --- |',
            '| `1` | 第 1 个参数是键 | `GET key` |',
            '| `1,2` | 第 1、2 个参数是键 | `LCS key1 key2` |',
            '| `1..N` | 第 1 个及其后全部参数是键 | `MGET key [key ...]` |',
            '| `1,3,…` | 从第 1 个起每隔 1 个是键 | `MSET key value [key value ...]` |',
            '| `num@1,key@2,+1` | 第 1 个参数是键个数 `numkeys`，键从第 2 个起连续 | `LMPOP` |',
            '| `num@1,key@2,+2` | 同上，但键间隔为 2（`key value` 成对） | `MSETEX` |',
            '| `kw:STREAMS` | 键在关键字之后 | `XREAD` |',
            '| `—` | 无键 | `INFO` |', '',
            '`(incomplete)` 表示官方 key_specs 声明"不能仅靠位置判定"（如 `XREAD` 的 `STREAMS` 可能被流名遮蔽），路由层需按该命令的专用解析函数处理。', '',
            '## 不在覆盖范围', '',
            '- `MODULE` 命令族：模块加载/卸载属于运维面，`MODULE LIST` 等仅作只读展示保留在 `ServerCommand`。',
            '- 命令库中 `group = module` 的 89 条：RediSearch 1.x 遗留（`FT.ADD`/`FT.GET`/`FT.SAFEADD` 等）、`_FT.*` 内部索引维护命令、`SEARCH.CLUSTER*` 与 `TIMESERIES.CLUSTER*` 集群内部命令；普通客户端不得调用。',
            '- 说明：RediSearch 的建议命令（`FT.SUGADD`/`FT.SUGDEL`/`FT.SUGGET`/`FT.SUGLEN`，命令库中单独归为 `suggestion` 组）已**计入** `SearchCommand`。',
            '- `SENTINEL` 命令族：属于 Sentinel 进程的运维接口，客户端内部仅在 05 文档所述的元数据探测中使用子集。', '']
    open(os.path.join(OUT, '00-索引.md'), 'w', encoding='utf-8').write('\n'.join(idx))
    print('total:', sum(r[3] for r in index_rows), 'todo:', sum(r[5] for r in index_rows))


def collect_signatures():
    """按分类收集全部方法签名（方法名 + 形参 + 返回类型），用于基线比对。"""
    import json
    data = json.load(open(DATA, encoding='utf-8'))
    sigs = []
    for group, fn, iface, title, blurb in GROUPS:
        aliases = (group,) + GROUP_ALIAS.get(group, ())
        for cmd, e in sorted((k, v) for k, v in data.items() if v.get('group') in aliases):
            if cmd.upper() in EXCLUDED_COMMANDS:
                continue
            sigs.append(f'{iface}\t{cmd}\t' + ' | '.join(signature(e, method_name(cmd), cmd, *return_type(group, cmd))))
        for e in EXTRA.get(group, []):
            rt, todo = return_type(group, e['name'])
            sigs.append(f'{iface}\t{e["name"]}\t' + f'func {method_name(e["name"])}(' + ', '.join(e['params']) + f'): {rt}')
    return sigs


def main_check():
    """--check：重新生成到临时目录，与 docs/ 逐字节比对；不一致即失败。"""
    import tempfile, difflib
    with tempfile.TemporaryDirectory() as tmp:
        global OUT
        real_out = OUT
        OUT = os.path.join(tmp, 'out')
        os.makedirs(OUT, exist_ok=True)
        try:
            main()
            diffs = []
            for name in sorted(os.listdir(real_out)):
                a, b = os.path.join(real_out, name), os.path.join(OUT, name)
                if not os.path.exists(b):
                    diffs.append(f'缺少产物：{name}')
                    continue
                if open(a, encoding='utf-8').read() != open(b, encoding='utf-8').read():
                    diffs.append(f'内容不一致：{name}')
            if diffs:
                print('\n'.join(diffs))
                return 1
            print('OK: docs/03 与命令库一致（%d 个文件）' % len(os.listdir(real_out)))
            return 0
        finally:
            OUT = real_out


def main_snapshot():
    sigs = collect_signatures()
    open(BASELINE, 'w', encoding='utf-8').write('\n'.join(sigs) + '\n')
    print('wrote %s (%d signatures)' % (BASELINE, len(sigs)))
    return 0


def main_check_snapshot():
    if not os.path.exists(BASELINE):
        print('缺少基线：%s（先跑 --snapshot）' % BASELINE)
        return 1
    old = open(BASELINE, encoding='utf-8').read().splitlines()
    new = collect_signatures()
    if old == new:
        print('OK: 签名与基线一致（%d 条）' % len(new))
        return 0
    import difflib
    print('\n'.join(list(difflib.unified_diff(old, new, 'baseline', 'current', lineterm=''))[:80]))
    return 1


if __name__ == '__main__':
    import sys
    cmd = sys.argv[1] if len(sys.argv) > 1 else ''
    if cmd == '--check':
        sys.exit(main_check())
    if cmd == '--emit-client':
        emit_client()
        sys.exit(0)
    if cmd == '--check-cj':
        sys.exit(check_cj())
    if cmd == '--emit-cj':
        emit_cj()
        sys.exit(0)
    if cmd == '--snapshot':
        sys.exit(main_snapshot())
    if cmd == '--check-snapshot':
        sys.exit(main_check_snapshot())
    if cmd in ('-h', '--help'):
        print('用法：\n  gen_commands.py          生成 docs/03-命令覆盖清单\n'
              '  --check                   校验 docs 与命令库一致（CI 用）\n'
              '  --snapshot                写签名基线 scripts/signatures.baseline.txt\n'
              '  --check-snapshot          校验签名未漂移')
        sys.exit(0)
    main()
