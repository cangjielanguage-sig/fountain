#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成 f_redis 命令覆盖清单文档（doc/03-命令覆盖清单/*.md）。

数据源：redis/docs 的 commands.json（Redis 8.12 命令库）。
"""
import json, os, re, collections

HERE = os.path.dirname(os.path.abspath(__file__))
MODULE = os.path.dirname(HERE)
OUT = os.path.join(MODULE, 'doc', '03-命令覆盖清单')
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
    'CLUSTER MYID', 'ACL WHOAMI', 'DUMP',
}
RET_INT = {
    'CLIENT ID', 'CLUSTER KEYSLOT',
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
    'ZRANGEBYLEX', 'ZREVRANGEBYLEX', 'ZDIFF', 'ZUNION', 'ZINTER', 'LRANGE',
}
RET_MAP_STR = {'HGETALL', 'CONFIG GET'}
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
RET_PUBSUB_PAIR_I = set()
RET_PUBSUB_MAP_I = {'PUBSUB NUMSUB', 'PUBSUB SHARDNUMSUB'}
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
RET_BF_FLOAT_LIST = {'TDIGEST.QUANTILE', 'TDIGEST.BYRANK', 'TDIGEST.BYREVRANK', 'TDIGEST.CDF'}
RET_SP_BOOL = {'FT.ALIASADD', 'FT.ALIASDEL', 'FT.ALIASUPDATE', 'FT.ALTER', 'FT.CREATE',
               'FT.DROPINDEX', 'FT.SYNUPDATE', 'FT._ALIASADDIFNX', 'FT._ALIASDELIFX',
               'FT._ALTERIFNX', 'FT._CREATEIFNX', 'FT._DROPINDEXIFX',
               'FT.CONFIG SET', '_FT.CONFIG SET'}
RET_SP_INT = {'FT.DICTADD', 'FT.DICTDEL', 'FT.CURSOR DEL'}
RET_SP_STR = {'FT.EXPLAIN'}
RET_SP_KEYS = {'FT.ALIASLIST', 'FT.DICTDUMP', 'FT._LIST', 'FT.TAGVALS'}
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
                    'CLUSTER DELSLOTS', 'CLUSTER DELSLOTSRANGE',
                    'CLUSTER FAILOVER', 'CLUSTER FLUSHSLOTS', 'CLUSTER FORGET', 'CLUSTER MEET',
                    'CLUSTER REPLICATE', 'CLUSTER RESET', 'CLUSTER SAVECONFIG',
                    'CLUSTER SET-CONFIG-EPOCH', 'CLUSTER SETSLOT', 'CLUSTER SYNCSLOTS'}
RET_CLUSTER_INT = {'CLUSTER COUNT-FAILURE-REPORTS', 'CLUSTER COUNTKEYSINSLOT'}
RET_CLUSTER_STR = {'CLUSTER INFO', 'CLUSTER NODES', 'CLUSTER MYSHARDID', 'CLUSTER BUMPEPOCH'}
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
# ZRANGE* WITHSCORES 统一成对（无分值分支由 asZRange 兼容）
RET_ZRANGE_SCORED = {'ZRANGE', 'ZREVRANGE', 'ZRANGEBYSCORE', 'ZREVRANGEBYSCORE'}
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
RET_INT |= {'BF.CARD', 'CF.COUNT', 'TDIGEST.ADD'}
RET_INT_LIST |= {'CMS.INCRBY', 'CMS.QUERY', 'TDIGEST.RANK', 'TDIGEST.REVRANK'}
RET_FLOAT |= {'TDIGEST.TRIMMED_MEAN', 'TDIGEST.MIN', 'TDIGEST.MAX'}


def return_type(group, cmd):
    if group == 'json':
        return 'JsonValue', False
    if cmd == 'LCS':
        return 'T', True
    if cmd == 'XPENDING':
        return 'XPendingResult', False
    if cmd in RET_ZRANGE_SCORED:
        return 'ArrayList<(String, Float64)>', False
    if cmd in RET_PUBSUB_MAP_I:
        return 'HashMap<String, Int64>', False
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

# 协议要求毫秒编码的 timeout 字段所属命令；阻塞命令（BLPOP 等）仍按秒编码。
MILLIS_COMMANDS = {'CLIENT PAUSE', 'MIGRATE', 'WAIT', 'WAITAOF', 'FT.AGGREGATE', 'FT.HYBRID', 'FT.SEARCH'}

TOKEN_NAME_SPECIAL = {'+': 'plus', '-': 'minus', '~': 'tilde', '': 'emptyString'}


def camel(name: str) -> str:
    raw = name.strip()
    if raw in TOKEN_NAME_SPECIAL:
        return TOKEN_NAME_SPECIAL[raw]
    parts = [x for x in re.split(r'[\s\.\-_]+', raw) if x]
    if not parts:
        return 'arg'
    norm = []
    for p in parts:
        norm.append(p.lower() if p.isupper() else p)
    out = norm[0][:1].lower() + norm[0][1:] + ''.join(p[:1].upper() + p[1:] for p in norm[1:])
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
    """把一个命令参数展开成若干具名形参（追加到 out），并在 RECORDING 时记录发射计划树。"""
    t = a.get('type', '')
    multi = a.get('multiple', False)
    optional = a.get('optional', False) or inherit_optional
    count_from = bool(a.get('_count_from'))
    recording = globals().get('RECORDING')
    stack = PLAN_STACK if recording else None

    def record(node, count_name=None, count_optional=False):
        if not recording:
            return
        cur = stack[-1]['children']
        if count_name is not None:
            cur.append({'kind': 'count', 'name': count_name, 'optional': count_optional})
        cur.append(node)

    def add(name, typ, opt, multi_, tok=None, kind='value', per_item=False, count_name=None, arity=2):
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
        if recording:
            k = kind
            if k == 'value':
                if multi_:
                    k = 'pair' if typ.startswith('(') else 'list'
            node = {'kind': k, 'name': n, 'type': typ, 'token': tok,
                    'optional': opt, 'multi': multi_, 'per_item': per_item, 'arity': arity}
            record(node, count_name=(n if count_name else None), count_optional=opt)
        return n

    if t == 'pure-token':
        tok = a.get('token')
        if tok is None:
            tok = a.get('name') or ''
        add(_join_token(a), 'Bool', optional, False, tok=tok, kind='flag')
        return

    if t == 'oneof':
        tok = a.get('token')
        kids = a.get('arguments') or []
        group_node = None
        if recording:
            group_node = {'kind': 'group', 'token': tok, 'children': [],
                          'oneof': not a.get('multiple', False), 'multiple': bool(a.get('multiple', False))}
            record(group_node)
            stack.append(group_node)
        for x in kids:
            _expand_arg(x, out, used, prefix=prefix, inherit_optional=True, group=group_node)
        if recording and group_node is not None:
            stack.pop()
        return

    if t == 'block':
        tok = a.get('token')
        kids = list(a.get('arguments') or [])
        # 无 token 块若首子项是纯 token 关键字（CAPACITY/EXACT/REDUCE...），把它提升为组引导 token
        if tok is None and kids and kids[0].get('type') == 'pure-token' and kids[0].get('token'):
            tok = kids[0].get('token')
            kids = kids[1:]

        # 计数字段由后续集合长度推导：FIELDS numfields field ...
        if len(kids) >= 2 and _is_count_arg(kids[0]) and kids[1].get('multiple') and not kids[0].get('multiple'):
            gt = tok or kids[0].get('token')
            pfx = prefix
            if gt and len(gt) >= 2 and re.fullmatch(r'[A-Za-z0-9_]+', gt):
                pfx = camel(gt.lower() if gt.isupper() else gt)
            group_node = None
            if recording and gt is not None:
                group_node = {'kind': 'group', 'token': gt, 'children': [], 'oneof': False}
                record(group_node)
                stack.append(group_node)
            marker = len(stack[-1]['children']) if recording else -1
            ch = kids[1]
            if ch.get('type') == 'block':
                gk = ch.get('arguments', [])
                t1 = TYPE_MAP.get(gk[0].get('type')) if len(gk) == 2 and not gk[0].get('multiple') and not gk[1].get('multiple') else None
                t2 = TYPE_MAP.get(gk[1].get('type')) if len(gk) == 2 and not gk[0].get('multiple') and not gk[1].get('multiple') else None
                if t1 and t2 and t1 != 'Bool' and t2 != 'Bool':
                    pname = a.get('name') or kids[0].get('name') or 'item'
                    add(camel(pname), f'({t1}, {t2})', optional, True, kind='pair')
                else:
                    _expand_arg(ch, out, used, prefix=pfx, inherit_optional=optional)
            else:
                _expand_arg(ch, out, used, prefix=pfx, inherit_optional=optional)
            if recording and len(stack[-1]['children']) > marker:
                first = stack[-1]['children'][marker]
                if first.get('name'):
                    stack[-1]['children'].insert(marker, {'kind': 'count', 'name': first['name'],
                                                           'optional': first.get('optional', False)})
            for x in kids[2:]:
                _expand_arg(x, out, used, prefix=pfx, inherit_optional=optional)
            if group_node is not None:
                stack.pop()
            return

        # 「score member ...」这类成对/三元参数：合并为 Array<(T1, T2)>（或由调用方特殊处理）
        if len(kids) >= 2:
            scalar_kids = all(k.get('type') not in ('block', 'oneof', 'pure-token') for k in kids)
            pairish = (multi or a.get('multiple_token') or (len(kids) == 2 and kids[1].get('multiple'))) and not kids[0].get('multiple')
            if scalar_kids and pairish and not any(k.get('multiple') for k in kids[:-1]):
                types = [TYPE_MAP.get(k.get('type'), 'String') for k in kids]
                if all(t != 'Bool' for t in types):
                    pname = a.get('name') or kids[0].get('name') or 'item'
                    if len(kids) == 2:
                        pname = kids[0].get('name') or a.get('name') or 'item'
                    typ_text = '(' + ', '.join(types) + ')' if len(kids) > 1 else types[0]
                    per_item = bool(multi or a.get('multiple_token'))
                    add(pname, typ_text, optional, True, tok=tok,
                        kind='pair', per_item=per_item, count_name=(True if count_from else None),
                        arity=len(kids))
                    return

        # 无 token 块（纯分组）直接展开子项
        if tok is None:
            for x in kids:
                _expand_arg(x, out, used, prefix=prefix, inherit_optional=optional)
            return

        # 有 token 块：整块成组，条件满足时先发 token 再发子项
        pfx = prefix
        if len(tok) >= 2 and re.fullmatch(r'[A-Za-z0-9_]+', tok):
            pfx = camel(tok.lower() if tok.isupper() else tok)
        group_node = None
        if recording:
            group_node = {'kind': 'group', 'token': tok, 'children': [], 'oneof': False}
            record(group_node)
            stack.append(group_node)
        for x in kids:
            _expand_arg(x, out, used, prefix=pfx, inherit_optional=optional, group=group_node)
        if recording and group_node is not None:
            stack.pop()
        return

    typ = TYPE_MAP.get(t)
    raw_name = (a.get('name') or a.get('token') or 'arg').lower()
    if typ != 'Bool' and t != 'pure-token' and raw_name in NAME_TYPE_OVERRIDE:
        typ = NAME_TYPE_OVERRIDE[raw_name]
    if globals().get('CURRENT_CMD') == 'ZINCRBY' and raw_name == 'increment':
        typ = 'Float64'
    tok = a.get('token')
    if typ is None:
        add(_join_token(a), 'String', optional, multi, tok=tok,
            kind='value', count_name=(True if count_from else None))
        return
    if typ == 'Bool':
        if tok is None:
            tok = a.get('name') or ''
        add(_join_token(a), 'Bool', optional, False, tok=tok, kind='flag')
        return
    n = _join_token(a)
    add(n, typ, optional, multi, tok=tok, kind='value',
        count_name=(True if count_from else None))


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
    globals()['CURRENT_CMD'] = cmd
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
    'XREAD': '?ArrayList<StreamRead>',
    'XREADGROUP': '?ArrayList<StreamRead>',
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
    globals()['CURRENT_CMD'] = cmd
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


OBJECT_JSON_HELPERS = r'''private let hasJsonCmd = AtomicInt8(0)

protected func resetHasJsonCmdForTest(): Unit {
    hasJsonCmd.store(0)
}

private func unixSeconds(time: DateTime): Int64 {
    return time.toUnixTimeStamp().toSeconds()
}

private func isUnknownJsonCommand(e: RedisErrorException, command: String): Bool {
    let message = e.message.toAsciiLower()
    return message.contains("unknown command") && message.contains(command.toAsciiLower())
}

private func refreshExpire(cmd: Command, key: String, expireSeconds: ?Int64, expireAtUnixSeconds: ?Int64): Unit {
    if (let Some(seconds) <- expireSeconds) {
        cmd.expire(key, seconds, nx: false, xx: false, gt: false, lt: false)
    } else if (let Some(unix) <- expireAtUnixSeconds) {
        cmd.expireat(key, unix, nx: false, xx: false, gt: false, lt: false)
    }
}

private func decodeObject<T>(text: String, key: String): ?T where T <: DataFields<T> {
    let value: ?T = fromJson<T>(text, flag: THROWING_ON_INT_OVERFLOW)
    match (value) {
        case Some(obj) => return Some<T>(obj)
        case None => throw RedisErrorException("stored JSON for key '" + key + "' cannot be converted")
    }
}

private func readStringObject<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                                 expireAtUnixSeconds: ?Int64): ?T where T <: DataFields<T> {
    let text: ?String = if (expireSeconds.isSome() || expireAtUnixSeconds.isSome()) {
        cmd.getex(key, exSeconds: expireSeconds, pxMilliseconds: None,
                  exatUnixTimeSeconds: expireAtUnixSeconds, pxatUnixTimeMilliseconds: None, persist: false)
    } else {
        cmd.get(key)
    }
    match (text) {
        case Some(value) => return decodeObject<T>(value, key)
        case None => return None<T>
    }
}

private func finishJsonRead<T>(cmd: Command, key: String, jsonValue: ?JsonValue,
                               expireSeconds: ?Int64,
                               expireAtUnixSeconds: ?Int64): ?T where T <: DataFields<T> {
    match (jsonValue) {
        case Some(value) =>
            refreshExpire(cmd, key, expireSeconds, expireAtUnixSeconds)
            return decodeObject<T>(value.toJsonString(false), key)
        case None => return None<T>
    }
}

private func readJsonObject<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                               expireAtUnixSeconds: ?Int64): ?T where T <: DataFields<T> {
    let jsonValue = cmd.jsonGet(key, indent: None, newline: None, space: None,
                                formatSTRING: false, formatEXPAND1: false, formatEXPAND: false, paths: [])
    return finishJsonRead<T>(cmd, key, jsonValue, expireSeconds, expireAtUnixSeconds)
}

private func readObjectFromJson<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                                   expireAtUnixSeconds: ?Int64): ?T where T <: DataFields<T> {
    let state = hasJsonCmd.load()
    if (state == 2) {
        return readStringObject<T>(cmd, key, expireSeconds, expireAtUnixSeconds)
    }
    if (state == 1) {
        return readJsonObject<T>(cmd, key, expireSeconds, expireAtUnixSeconds)
    }
    var jsonValue: ?JsonValue = None<JsonValue>
    try {
        jsonValue = cmd.jsonGet(key, indent: None, newline: None, space: None,
                                formatSTRING: false, formatEXPAND1: false, formatEXPAND: false, paths: [])
    } catch (e: RedisErrorException) {
        if (!isUnknownJsonCommand(e, "JSON.GET")) {
            throw e
        }
        let _ = hasJsonCmd.compareAndSwap(0, 2)
        return readStringObject<T>(cmd, key, expireSeconds, expireAtUnixSeconds)
    }
    let _ = hasJsonCmd.compareAndSwap(0, 1)
    return finishJsonRead<T>(cmd, key, jsonValue, expireSeconds, expireAtUnixSeconds)
}

private func jsonSetValue(cmd: Command, key: String, text: String): Unit {
    cmd.jsonSet(key, "$", text, nx: false, xx: false,
                fphaBF16: false, fphaFP16: false, fphaFP32: false, fphaFP64: false,
                formatSTRING: false, formatJSON: false, formatBSON: false)
}

private func writeJsonObject(cmd: Command, key: String, text: String,
                             expireSeconds: ?Int64, expireAtUnixSeconds: ?Int64): Unit {
    jsonSetValue(cmd, key, text)
    refreshExpire(cmd, key, expireSeconds, expireAtUnixSeconds)
}

private func writeStringObject(cmd: Command, key: String, text: String,
                               expireSeconds: ?Int64, expireAtUnixSeconds: ?Int64): Unit {
    cmd.set(key, text, nx: false, xx: false, ifeqValue: None, ifneValue: None,
            ifdeqDigest: None, ifdneDigest: None, get: false,
            exSeconds: expireSeconds, pxMilliseconds: None,
            exatUnixTimeSeconds: expireAtUnixSeconds, pxatUnixTimeMilliseconds: None,
            keepttl: false)
}

private func writeObjectFromJson<T>(cmd: Command, key: String, value: T, expireSeconds: ?Int64,
                                    expireAtUnixSeconds: ?Int64): Unit where T <: DataFields<T> {
    let text = toJson<T>(value)
    let state = hasJsonCmd.load()
    if (state == 2) {
        writeStringObject(cmd, key, text, expireSeconds, expireAtUnixSeconds)
        return
    }
    if (state == 1) {
        writeJsonObject(cmd, key, text, expireSeconds, expireAtUnixSeconds)
        return
    }
    try {
        jsonSetValue(cmd, key, text)
    } catch (e: RedisErrorException) {
        if (!isUnknownJsonCommand(e, "JSON.SET")) {
            throw e
        }
        let _ = hasJsonCmd.compareAndSwap(0, 2)
        writeStringObject(cmd, key, text, expireSeconds, expireAtUnixSeconds)
        return
    }
    let _ = hasJsonCmd.compareAndSwap(0, 1)
    refreshExpire(cmd, key, expireSeconds, expireAtUnixSeconds)
}

private func getOrCreateObjectFromJson<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                                          expireAtUnixSeconds: ?Int64, supplier: () -> T): T where T <: DataFields<T> {
    match (readObjectFromJson<T>(cmd, key, expireSeconds, expireAtUnixSeconds)) {
        case Some(value) => return value
        case None =>
            let value = supplier()
            writeObjectFromJson<T>(cmd, key, value, expireSeconds, expireAtUnixSeconds)
            return value
    }
}'''


def command_root(groups):
    names = [g[2] for g in GROUPS]
    base = ' & '.join(['Resource'] + names)
    lines = [CJ_HEADER,
             'import std.time.DateTime',
             'import std.sync.AtomicInt8',
             'import fountain::f_data.base.{DataFields, THROWING_ON_INT_OVERFLOW}',
             'import fountain::f_data.json.{fromJson, toJson}',
             'import fountain::f_redis.exception.RedisErrorException',
             '',
             'public interface Command <: ' + base + ' {',
             '    /** 按 pattern 扫描并分批删除匹配键，返回实际删除键数。 */',
             '    func delKeys(scanSize: Int64, pattern: String): Int64',
             '',
             '    /** 等价于 delKeys(100000, pattern)。 */',
             '    func delKeys(pattern: String): Int64 {',
             '        delKeys(100000, pattern)',
             '    }',
             '',
             '    /** 读取 JSON 对象；键不存在或无法还原时分别返回 None / 抛异常。 */',
             '    func getObjectFromJson<T>(key: String): ?T where T <: DataFields<T> {',
             '        return readObjectFromJson<T>(this, key, None<Int64>, None<Int64>)',
             '    }',
             '',
             '    /** 读取 JSON 对象并把键的过期时间刷新为 expire 秒。 */',
             '    func getObjectFromJson<T>(key: String, expire: Int64): ?T where T <: DataFields<T> {',
             '        return readObjectFromJson<T>(this, key, Some(expire), None<Int64>)',
             '    }',
             '',
             '    /** 读取 JSON 对象并把键的过期时间刷新为 expireAt 对应的 Unix 秒。 */',
             '    func getObjectFromJson<T>(key: String, expireAt: DateTime): ?T where T <: DataFields<T> {',
             '        return readObjectFromJson<T>(this, key, None<Int64>, Some(unixSeconds(expireAt)))',
             '    }',
             '',
             '    /** 读取 JSON 对象；未命中时调用 supplier 写入并返回其结果。 */',
             '    func getObjectFromJson<T>(key: String, supplier: () -> T): T where T <: DataFields<T> {',
             '        return getOrCreateObjectFromJson<T>(this, key, None<Int64>, None<Int64>, supplier)',
             '    }',
             '',
             '    /** 读取 JSON 对象并刷新 expire 秒 TTL；未命中时调用 supplier 并以该 TTL 写入。 */',
             '    func getObjectFromJson<T>(key: String, expire: Int64, supplier: () -> T): T where T <: DataFields<T> {',
             '        return getOrCreateObjectFromJson<T>(this, key, Some(expire), None<Int64>, supplier)',
             '    }',
             '',
             '    /** 读取 JSON 对象并刷新 expireAt 对应 TTL；未命中时调用 supplier 并以该 TTL 写入。 */',
             '    func getObjectFromJson<T>(key: String, expireAt: DateTime, supplier: () -> T): T where T <: DataFields<T> {',
             '        return getOrCreateObjectFromJson<T>(this, key, None<Int64>, Some(unixSeconds(expireAt)), supplier)',
             '    }',
             '}',
             '',
             OBJECT_JSON_HELPERS]
    return '\n'.join(lines) + '\n'


def unavailable_class(rows):
    lines = [CJ_HEADER, '',
             'public class UnavailableNodeCommand <: Command {',
             '    private let peer: String',
             '',
             '    protected init(host: String, port: UInt16) {',
             '        this.peer = host + ":" + port.toString()',
             '    }',
             '',
             '    public func isClosed(): Bool {',
             '        return false',
             '    }',
             '',
             '    public func close(): Unit {}',
             '',
             '    public func delKeys(scanSize: Int64, pattern: String): Int64 {',
             '        throw UnavailableNodeException(peer)',
             '    }',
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
    '?ArrayList<StreamRead>': 'asStreamReads',
    'ArrayList<StreamRead>': 'asStreamReads',
    'XPendingResult': 'asXPending',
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


CMD_CONV_OVERRIDE = {
    'CLIENT KILL': 'asClientKill',
    'SET': 'asSetResult',
    **{c: 'asZRange' for c in RET_ZRANGE_SCORED},
}
JSON_STRICT_CONV = {'JSON.GET', 'JSON.MGET', 'JSON.NUMINCRBY', 'JSON.NUMMULTBY', 'JSON.NUMPOWBY'}
JSON_FLEX_CONV = {'JSON.ARRPOP'}
for _c in [k for k, v in json.load(open(DATA, encoding='utf-8')).items() if v.get('group') == 'json'] if os.path.exists(DATA) else []:
    CMD_CONV_OVERRIDE[_c] = 'asJsonStrict' if _c in JSON_STRICT_CONV else ('asJsonFlexible' if _c in JSON_FLEX_CONV else 'asJsonText')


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
        emit_nodes(prune_plan(plan, EXCLUDE_PARAMS.get(cmd, set())), lines, ctx=[0, cmd])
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
        conds = [node_cond(c) for c in n.get('children', []) if c['kind'] != 'count']
        conds = [c for c in conds if c != 'false']
        if not conds:
            return 'false'
        if any(c == 'true' for c in conds):
            return 'true'
        uniq = []
        for c in conds:
            if c not in uniq:
                uniq.append(c)
        return '(' + ' || '.join(uniq) + ')'
    if k in ('list', 'pair'):
        return n['name'] + '.size > 0'
    if k == 'count':
        return 'false'
    if n.get('optional'):
        return n['name'] + '.isSome()'
    return 'true'


def _emit_oneof_validation(n, lines, indent, ctx):
    if n.get('multiple'):
        return
    choices = [c for c in n.get('children', []) if c['kind'] != 'count']
    if len(choices) <= 1:
        return
    conds = []
    for c in choices:
        cond = node_cond(c)
        if cond not in ('false', 'true') and cond not in conds:
            conds.append(cond)
    if len(conds) <= 1:
        return
    ctx[0] += 1
    var = '__sel' + str(ctx[0])
    lines.append(indent + 'var ' + var + ' = 0')
    for cond in conds:
        lines.append(indent + 'if (' + cond + ') { ' + var + ' += 1 }')
    lines.append(indent + 'if (' + var + ' > 1) { throw RedisErrorException("mutually exclusive options cannot be combined") }')


def emit_leaf(n, lines, indent, skip_token, ctx=None):
    if ctx is None:
        ctx = [0, '']
    kind = n['kind']
    name = n['name']
    tok = n.get('token')
    use_millis = n.get('type') == 'Duration' and ctx[1] in MILLIS_COMMANDS
    ev = 'elemMillis' if use_millis else 'elem'
    if kind == 'flag':
        if skip_token:
            return
        if tok is None:
            raise Unsupported('anonymous flag')
        lines.append(indent + 'if (' + name + ') { a.add("' + tok + '") }')
    elif kind == 'list':
        if tok is None:
            lines.append(indent + 'for (x in ' + name + ') { a.add(elem(x)) }')
        elif n.get('per_item'):
            lines.append(indent + 'for (x in ' + name + ') {')
            lines.append(indent + '    a.add("' + tok + '")')
            lines.append(indent + '    a.add(elem(x))')
            lines.append(indent + '}')
        elif n.get('optional'):
            lines.append(indent + 'if (' + name + '.size > 0) {')
            lines.append(indent + '    a.add("' + tok + '")')
            lines.append(indent + '    for (x in ' + name + ') { a.add(elem(x)) }')
            lines.append(indent + '}')
        else:
            lines.append(indent + 'a.add("' + tok + '")')
            lines.append(indent + 'for (x in ' + name + ') { a.add(elem(x)) }')
    elif kind == 'pair':
        arity = n.get('arity', 2)
        body = []
        for j in range(arity):
            body.append('a.add(elem(kv[' + str(j) + ']))')
        if tok is not None and n.get('per_item'):
            lines.append(indent + 'for (kv in ' + name + ') {')
            lines.append(indent + '    a.add("' + tok + '")')
            for st in body:
                lines.append(indent + '    ' + st)
            lines.append(indent + '}')
        else:
            if tok is not None:
                if n.get('optional'):
                    lines.append(indent + 'if (' + name + '.size > 0) {')
                    lines.append(indent + '    a.add("' + tok + '")')
                    lines.append(indent + '    for (kv in ' + name + ') {')
                    for st in body:
                        lines.append(indent + '        ' + st)
                    lines.append(indent + '    }')
                    lines.append(indent + '}')
                else:
                    lines.append(indent + 'a.add("' + tok + '")')
                    lines.append(indent + 'for (kv in ' + name + ') {')
                    for st in body:
                        lines.append(indent + '    ' + st)
                    lines.append(indent + '}')
            else:
                lines.append(indent + 'for (kv in ' + name + ') {')
                for st in body:
                    lines.append(indent + '    ' + st)
                lines.append(indent + '}')
    elif kind == 'count':
        if n.get('optional'):
            lines.append(indent + 'if (' + name + '.size > 0) { a.add(' + name + '.size.toString()) }')
        else:
            lines.append(indent + 'a.add(' + name + '.size.toString())')
    else:
        if n.get('optional'):
            if tok is not None and not skip_token:
                lines.append(indent + 'if (let Some(x) <- ' + name + ') { a.add("' + tok + '"); a.add(' + ev + '(x)) }')
            else:
                lines.append(indent + 'if (let Some(x) <- ' + name + ') { a.add(' + ev + '(x)) }')
        else:
            if tok is not None and not skip_token:
                lines.append(indent + 'a.add("' + tok + '")')
            lines.append(indent + 'a.add(' + ev + '(' + name + '))')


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


def emit_nodes(nodes, lines, indent='        ', ctx=None):
    if ctx is None:
        ctx = [0, '']
    for n in nodes:
        if n['kind'] != 'group':
            emit_leaf(n, lines, indent, False, ctx)
            continue
        if n.get('oneof'):
            _emit_oneof_validation(n, lines, indent, ctx)
        cond = node_cond(n)
        tok = n.get('token')
        if tok is None:
            emit_nodes(n['children'], lines, indent, ctx)
        elif cond == 'true':
            lines.append(indent + 'a.add("' + tok + '")')
            emit_nodes(n['children'], lines, indent, ctx)
        elif cond == 'false':
            pass
        else:
            lines.append(indent + 'if (' + cond + ') {')
            lines.append(indent + '    a.add("' + tok + '")')
            emit_nodes(n['children'], lines, indent + '    ', ctx)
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
        lines.append('        let r = this.dispatch("' + wire_cmd + '", a.toArray())')
        lines.append('        return PendingReply(r)')
        lines.append('    }')
        return '\n'.join(lines)
    lines.append('        let r = this.dispatch("' + wire_cmd + '", a.toArray())')
    if ret == 'Unit':
        lines.append('    }')
        return '\n'.join(lines)
    conv = CMD_CONV_OVERRIDE.get(cmd, CONV.get(ret))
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
      '        let r = this.dispatch("BITFIELD", a.toArray())',
      '        return asOptIntList(r)'], 'key', True),
]

# 多态命令的“写库/详情”变体：(分组, 接口, 方法名, 基础命令, 额外位置形参, 额外参数行, 返回类型, 转换器, 是否写命令)
VARIANT_SPECS = [
    ('generic', 'GenericCommand', 'sortStore', 'SORT', 'destination: String',
     ['        a.add("STORE")', '        a.add(elem(destination))'], 'Int64', 'asInt', True),
    ('geo', 'GeospatialCommand', 'georadiusWithDetail', 'GEORADIUS', '',
     ['        a.add("WITHDIST")', '        a.add("WITHCOORD")'], 'ArrayList<GeoResult>', 'asGeoResults', False),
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


def _sort_store_key_lines(parts):
    """SORT ... STORE 路由键：key + destination + BY/GET 模式中的外部键。"""
    lines = []
    lines.append('        let __allKeys = ArrayList<String>()')
    lines.append('        __allKeys.add(key)')
    lines.append('        __allKeys.add(destination)')
    lines.append('        if (let Some(__p) <- byPattern) {')
    lines.append('            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }')
    lines.append('        }')
    lines.append('        for (__p in getPatterns) {')
    lines.append('            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }')
    lines.append('        }')
    return lines


def delegate_variant_lines(kind):
    out = []
    for m in _variant_meta():
        call = m['name'] + '(' + _call_args(m['params']) + ')'
        key = m['key'] or 'key'
        parts = split_params(m['params']) if m['params'] else []
        write_key = 'destination' if m['name'] == 'sortStore' else key
        out.append('    public func ' + m['name'] + '(' + m['params'] + '): ' + m['ret'] + ' {')
        if kind == 'single':
            out.append('        return doExecute({ c: SingleClient => c.' + call + ' })')
        elif kind == 'master':
            if m['is_write']:
                out.append('        let __r = doExecuteMaster({ c: SingleClient => c.' + call + ' })')
                out.append('        markWriteKey(' + write_key + ')')
                out.append('        return __r')
            else:
                out.append('        return doExecuteRead(Some(' + key + '), { c: SingleClient => c.' + call + ' })')
        elif kind == 'multi':
            if m['name'] == 'sortStore':
                out.extend(_sort_store_key_lines(parts))
                out.append('        let __peer = requireSameNode(__allKeys.toArray())')
                out.append('        return doExecuteOn(__peer, { c: SingleClient => c.' + call + ' })')
            else:
                out.append('        return doExecuteKeyed(' + key + ', { c: SingleClient => c.' + call + ' })')
        elif kind == 'multimaster':
            if m['name'] == 'sortStore':
                out.extend(_sort_store_key_lines(parts))
                out.append('        let __peer = requireSameNode(__allKeys.toArray())')
            else:
                out.append('        let __peer = peerOf(' + key + ')')
            if m['is_write']:
                out.append('        let __r = doExecuteOn(__peer, { c: SingleClient => c.' + call + ' })')
                out.append('        markWriteKeyOn(__peer, ' + write_key + ')')
                out.append('        return __r')
            else:
                out.append('        return doExecuteReadOn(__peer, Some(' + key + '), { c: SingleClient => c.' + call + ' })')
        elif kind == 'cluster':
            if m['name'] == 'sortStore':
                out.extend(_sort_store_key_lines(parts))
                out.append('        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.' + call + ' })')
            else:
                out.append('        return doExecuteKeyed(' + key + ', { shard: Command => shard.' + call + ' })')
        elif kind in ('sentinel', 'wrapper'):
            out.append('        return doExecute({ shard: Command => shard.' + call + ' })')
        out.append('    }')
        out.append('')
    return out


KEY_PARAM_NAMES = ('key', 'key1', 'key2', 'newkey', 'destkey', 'dst', 'src', 'source', 'destination',
                   'sourceKey', 'destKey', 'destinationKey')
KEY_ARRAY_NAMES = ('keys', 'streamsKeys', 'sources', 'sourcekeys', 'sourceKeys')
FORCE_READ_COMMANDS = {'SORT', 'GEORADIUS', 'GEORADIUSBYMEMBER', 'GEORADIUS_RO', 'GEORADIUSBYMEMBER_RO'}
WRITE_KEY_OVERRIDES = {
    'BITOP': ['destkey'],
    'BITROAROP': ['destkey'],
    'BITCONVERT': ['key'],
    'CMS.MERGE': ['key'],
    'COPY': ['destination'],
    'GEOSEARCHSTORE': ['destination'],
    'PFMERGE': ['destkey'],
    'TDIGEST.MERGE': ['destinationKey'],
    'TS.CREATERULE': ['destKey'],
    'TS.DELETERULE': ['destKey'],
    'SDIFFSTORE': ['destination'],
    'SINTERSTORE': ['destination'],
    'SUNIONSTORE': ['destination'],
    'ZDIFFSTORE': ['destination'],
    'ZINTERSTORE': ['destination'],
    'ZUNIONSTORE': ['destination'],
    'ZRANGESTORE': ['dst'],
    'SORT': [],
}
STATEFUL_METHODS = {
    'multi', 'exec', 'discard', 'watch', 'unwatch', 'select', 'auth', 'hello',
    'clientReply', 'clientTracking', 'clientCaching', 'clientNoEvict', 'clientNoTouch',
    'clientSetname', 'readonly', 'readwrite', 'asking', 'monitor', 'psync', 'sync',
    'quit', 'reset',
}


def _key_params(parts):
    singles = []
    arrs = []
    pairs = []
    for d in parts:
        head, _, typ = d.partition(':')
        name = head.replace('!', '').strip()
        typ = typ.strip()
        if ' = ' in typ:
            typ = typ.split(' = ', 1)[0].strip()
        if name in KEY_PARAM_NAMES and typ in ('String', '?String'):
            singles.append((name, typ.startswith('?')))
        elif name in KEY_ARRAY_NAMES and typ == 'Array<String>':
            arrs.append(name)
        elif name in KEY_ARRAY_NAMES and typ == 'Array<(String, String)>':
            pairs.append(name)
    return singles, arrs, pairs


def _sort_extra_key_lines(parts, indent='        '):
    names = []
    for d in parts:
        name = d.split(':')[0].replace('!', '').strip()
        if name in ('byPattern', 'getPatterns'):
            names.append((name, '?String' if name == 'byPattern' else 'Array<String>'))
    return names


def _route_key_info(parts):
    """路由用键参数：非可选单键、数组键、成对键；可选单键单独返回用于标记。"""
    singles, arrs, pairs = _key_params(parts)
    req = [x[0] for x in singles if not x[1]]
    opt = [x[0] for x in singles if x[1]]
    return req, opt, arrs, pairs


def _mark_lines(kind, cmd, parts, indent='        '):
    """生成写后读己之写标记代码。kind: master / multimaster; multimaster 使用 __peer。"""
    singles, arrs, pairs = _key_params(parts)
    override = WRITE_KEY_OVERRIDES.get(cmd)
    if override is not None:
        wanted = set(override)
        singles = [x for x in singles if x[0] in wanted]
        arrs = [x for x in arrs if x in wanted]
        pairs = [x for x in pairs if x in wanted]
    lines = []
    if cmd == 'JSON.MSET':
        if kind == 'master':
            lines.append(indent + 'for ((__k, _, _) in triplets) { markWriteKey(__k) }')
        else:
            lines.append(indent + 'let __wkeys = ArrayList<String>()')
            lines.append(indent + 'for ((__k, _, _) in triplets) { __wkeys.add(__k) }')
            lines.append(indent + 'markWriteKeysOn(__peer, __wkeys.toArray())')
        return lines
    if kind == 'master':
        for p in pairs:
            lines.append(indent + 'for ((__k, _) in ' + p + ') { markWriteKey(__k) }')
        for a in arrs:
            lines.append(indent + 'markWriteKeys(' + a + ')')
        for (n, opt) in singles:
            if opt:
                lines.append(indent + 'if (let Some(__k) <- ' + n + ') { markWriteKey(__k) }')
            else:
                lines.append(indent + 'markWriteKey(' + n + ')')
    else:
        for p in pairs:
            lines.append(indent + 'let __wkeys_' + p + ' = ArrayList<String>()')
            lines.append(indent + 'for ((__k, _) in ' + p + ') { __wkeys_' + p + '.add(__k) }')
            lines.append(indent + 'markWriteKeysOn(__peer, __wkeys_' + p + '.toArray())')
        for a in arrs:
            lines.append(indent + 'markWriteKeysOn(__peer, ' + a + ')')
        for (n, opt) in singles:
            if opt:
                lines.append(indent + 'if (let Some(__k) <- ' + n + ') { markWriteKeyOn(__peer, __k) }')
            else:
                lines.append(indent + 'markWriteKeyOn(__peer, ' + n + ')')
    return lines


def _read_key_setup(cmd, parts):
    """返回 (lines, expr, has_keys) 用于构造读键数组（master/multimaster 多键只读）。"""
    singles, arrs, pairs = _key_params(parts)
    lines = []
    expr = '[]'
    if len(singles) == 1 and not arrs and not pairs:
        name, opt = singles[0]
        return ([], name if opt else 'Some(' + name + ')', True, True)
    if len(singles) == 0 and len(arrs) == 1 and not pairs:
        return ([], arrs[0], True, False)
    if not singles and not arrs and not pairs:
        return ([], 'None', False, False)
    lines.append('        let __readKeys = ArrayList<String>()')
    for a in arrs:
        lines.append('        for (__k in ' + a + ') { __readKeys.add(__k) }')
    for p in pairs:
        lines.append('        for ((__k, _) in ' + p + ') { __readKeys.add(__k) }')
    for (n, opt) in singles:
        if opt:
            lines.append('        if (let Some(__k) <- ' + n + ') { __readKeys.add(__k) }')
        else:
            lines.append('        __readKeys.add(' + n + ')')
    return (lines, '__readKeys.toArray()', True, False)


def delegate_method(r, kind):
    """把一条命令生成为委派实现；共享池拒绝连接级有状态命令并修正读写标记。"""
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
    if kind in ('single', 'master', 'multi', 'multimaster', 'sentinel') and r[1] in STATEFUL_METHODS:
        out.append('        throw RedisErrorException("' + cmd + ' is a connection-stateful command and cannot run on a shared pool")')
        out.append('    }')
        return out
    if kind in ('sentinel', 'wrapper'):
        out.append('        return doExecute({ shard: Command => shard.' + call + ' })')
        out.append('    }')
        return out
    if kind == 'cluster':
        pos = [d for d in parts if '!:' not in d]
        singles, arrs, pairs = _key_params(parts)
        key_names = [x[0] for x in singles if not x[1]]
        opt_keys = [x[0] for x in singles if x[1]]
        has_keys = len(arrs) > 0 or len(pairs) > 0 or len(opt_keys) > 0
        sort_extras = _sort_extra_key_lines(parts) if cmd in ('SORT', 'SORT_RO') else []
        if sort_extras:
            has_keys = True
        if has_keys and len(key_names) == 0 and len(opt_keys) == 0 and not sort_extras:
            if len(pairs) > 0:
                pname = pairs[0]
                out.append('        let __pairKeys = ArrayList<String>()')
                out.append('        for ((__k, _) in ' + pname + ') { __pairKeys.add(__k) }')
                out.append('        return doExecuteSlot(slotOfKeys(__pairKeys.toArray()), { shard: Command => shard.' + call + ' })')
            else:
                out.append('        return doExecuteSlot(slotOfKeys(' + arrs[0] + '), { shard: Command => shard.' + call + ' })')
        elif len(arrs) == 0 and len(pairs) == 0 and len(opt_keys) == 0 and len(sort_extras) == 0 and len(key_names) == 1:
            out.append('        return doExecuteKeyed(' + key_names[0] + ', { shard: Command => shard.' + call + ' })')
        elif has_keys or len(key_names) > 1 or len(sort_extras) > 0:
            out.append('        let __allKeys = ArrayList<String>()')
            for a in arrs:
                out.append('        for (__k in ' + a + ') { __allKeys.add(__k) }')
            for p in pairs:
                out.append('        for ((__k, _) in ' + p + ') { __allKeys.add(__k) }')
            for kn in key_names:
                out.append('        __allKeys.add(' + kn + ')')
            for kn in opt_keys:
                out.append('        if (let Some(__k) <- ' + kn + ') { __allKeys.add(__k) }')
            for (nm, typ) in sort_extras:
                if typ == '?String':
                    out.append('        if (let Some(__p) <- ' + nm + ') {')
                    out.append('            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }')
                    out.append('        }')
                else:
                    out.append('        for (__p in ' + nm + ') {')
                    out.append('            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }')
                    out.append('        }')
            out.append('        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.' + call + ' })')
        else:
            out.append('        throw RedisErrorException("' + cmd + ' is not supported on a cluster client")')
        out.append('    }')
        return out
    blocking = r[1] in BLOCKING_METHODS
    conditional_block = cmd in ('XREAD', 'XREADGROUP', 'TS.READ')
    pos = [d for d in parts if '!:' not in d]
    if kind == 'single':
        if conditional_block:
            out.append('        if (blockMilliseconds.isSome()) {')
            out.append('            return doExecuteBlocking({ c: SingleClient => c.' + call + ' })')
            out.append('        }')
            out.append('        return doExecute({ c: SingleClient => c.' + call + ' })')
        else:
            fn = 'doExecuteBlocking' if blocking else 'doExecute'
            out.append('        return ' + fn + '({ c: SingleClient => c.' + call + ' })')
        out.append('    }')
        return out
    e = EXTRA_CACHE['data'].get(cmd)
    flags = (e.get('command_flags') or []) if e else []
    is_write = (('write' in flags) or cmd in ('BITCONVERT', 'BITROAROP')) and cmd not in FORCE_READ_COMMANDS
    is_readonly = (('readonly' in flags) and not ('write' in flags) and cmd not in ('BITCONVERT', 'BITROAROP')) or cmd in FORCE_READ_COMMANDS
    FIXED_MASTER = {'KEYS', 'SCAN', 'MULTI', 'EXEC', 'DISCARD', 'WATCH', 'UNWATCH', 'SELECT', 'PING'}
    if kind == 'master':
        if conditional_block:
            if is_write:
                out.append('        if (blockMilliseconds.isSome()) {')
                out.append('            let __r = doExecuteBlocking({ c: SingleClient => c.' + call + ' })')
                out.extend(_mark_lines('master', cmd, parts, '            '))
                out.append('            return __r')
                out.append('        }')
            else:
                out.append('        if (blockMilliseconds.isSome()) {')
                out.append('            return doExecuteBlocking({ c: SingleClient => c.' + call + ' })')
                out.append('        }')
        if blocking:
            if is_write:
                out.append('        let __r = doExecuteBlocking({ c: SingleClient => c.' + call + ' })')
                out.extend(_mark_lines('master', cmd, parts))
                out.append('        return __r')
            else:
                out.append('        return doExecuteBlocking({ c: SingleClient => c.' + call + ' })')
            out.append('    }')
            return out
        if cmd in FIXED_MASTER or (not is_write and not is_readonly):
            out.append('        return doExecuteMaster({ c: SingleClient => c.' + call + ' })')
        elif is_write:
            out.append('        let __r = doExecuteMaster({ c: SingleClient => c.' + call + ' })')
            out.extend(_mark_lines('master', cmd, parts))
            out.append('        return __r')
        else:
            setup, expr, has_keys, single = _read_key_setup(cmd, parts)
            out.extend(setup)
            if not has_keys:
                out.append('        return doExecuteRead(None, { c: SingleClient => c.' + call + ' })')
            elif single:
                out.append('        return doExecuteRead(' + expr + ', { c: SingleClient => c.' + call + ' })')
            else:
                out.append('        return doExecuteReadKeys(' + expr + ', { c: SingleClient => c.' + call + ' })')
        out.append('    }')
        return out
    if kind == 'multimaster':
        if cmd == 'KEYS':
            out.append('        let __out = ArrayList<String>()')
            out.append('        let __it = keyIteratorByKeys(pattern)')
            out.append('        while (true) {')
            out.append('            match (__it.next()) {')
            out.append('                case Some(__k) => __out.add(__k)')
            out.append('                case None => break')
            out.append('            }')
            out.append('        }')
            out.append('        return __out')
            out.append('    }')
            return out
        key_names, opt_keys, arrs, pairs = _route_key_info(parts)
        sort_extras = _sort_extra_key_lines(parts) if cmd in ('SORT', 'SORT_RO') else []
        if len(arrs) == 0 and len(pairs) == 0 and len(key_names) == 0 and len(sort_extras) == 0:
            out.append('        throw RedisErrorException("' + cmd + ' is not supported on a multi-node pool")')
            out.append('    }')
            return out
        if len(arrs) > 0 or len(pairs) > 0 or len(key_names) > 1 or len(opt_keys) > 0 or len(sort_extras) > 0:
            out.append('        let __allKeys = ArrayList<String>()')
            for a in arrs:
                out.append('        for (__k in ' + a + ') { __allKeys.add(__k) }')
            for p in pairs:
                out.append('        for ((__k, _) in ' + p + ') { __allKeys.add(__k) }')
            for kn in key_names:
                out.append('        __allKeys.add(' + kn + ')')
            for kn in opt_keys:
                out.append('        if (let Some(__k) <- ' + kn + ') { __allKeys.add(__k) }')
            for (nm, typ) in sort_extras:
                if typ == '?String':
                    out.append('        if (let Some(__p) <- ' + nm + ') {')
                    out.append('            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }')
                    out.append('        }')
                else:
                    out.append('        for (__p in ' + nm + ') {')
                    out.append('            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }')
                    out.append('        }')
            out.append('        let __peer = requireSameNode(__allKeys.toArray())')
        else:
            out.append('        let __peer = peerOf(' + key_names[0] + ')')
        if conditional_block:
            if is_write:
                out.append('        if (blockMilliseconds.isSome()) {')
                out.append('            let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.' + call + ' })')
                out.extend(_mark_lines('multimaster', cmd, parts, '            '))
                out.append('            return __r')
                out.append('        }')
            else:
                out.append('        if (blockMilliseconds.isSome()) {')
                out.append('            return doExecuteBlockingOn(__peer, { c: SingleClient => c.' + call + ' })')
                out.append('        }')
        if blocking:
            if is_write:
                out.append('        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.' + call + ' })')
                out.extend(_mark_lines('multimaster', cmd, parts))
                out.append('        return __r')
            else:
                out.append('        return doExecuteBlockingOn(__peer, { c: SingleClient => c.' + call + ' })')
            out.append('    }')
            return out
        if cmd in FIXED_MASTER or (not is_write and not is_readonly):
            out.append('        return doExecuteOn(__peer, { c: SingleClient => c.' + call + ' })')
        elif is_write:
            out.append('        let __r = doExecuteOn(__peer, { c: SingleClient => c.' + call + ' })')
            out.extend(_mark_lines('multimaster', cmd, parts))
            out.append('        return __r')
        else:
            setup, expr, has_keys, single = _read_key_setup(cmd, parts)
            out.extend(setup)
            if not has_keys:
                out.append('        return doExecuteReadOn(__peer, None, { c: SingleClient => c.' + call + ' })')
            elif single:
                out.append('        return doExecuteReadOn(__peer, ' + expr + ', { c: SingleClient => c.' + call + ' })')
            else:
                out.append('        return doExecuteReadKeysOn(__peer, ' + expr + ', { c: SingleClient => c.' + call + ' })')
        out.append('    }')
        return out
    # multi / wrapper kinds
    if kind == 'multi' and cmd in ('MGET', 'DEL', 'UNLINK', 'TOUCH', 'EXISTS'):
        mode = 'MergeMode.ConcatOrdered' if cmd == 'MGET' else 'MergeMode.Sum'
        conv = 'asOptStringList' if cmd == 'MGET' else 'asInt'
        out.append('        let __merged = executeMultiKey("' + cmd + '", keys, ' + mode + ')')
        out.append('        return ' + conv + '(__merged)')
        out.append('    }')
        return out
    if cmd == 'KEYS':
        out.append('        let __out = ArrayList<String>()')
        out.append('        let __it = keyIteratorByKeys(pattern)')
        out.append('        while (true) {')
        out.append('            match (__it.next()) {')
        out.append('                case Some(__k) => __out.add(__k)')
        out.append('                case None => break')
        out.append('            }')
        out.append('        }')
        out.append('        return __out')
        out.append('    }')
        return out
    key_names, opt_keys, arrs, pairs = _route_key_info(parts)
    sort_extras = _sort_extra_key_lines(parts) if cmd in ('SORT', 'SORT_RO') else []
    on_fn = 'doExecuteBlockingOn' if blocking else 'doExecuteOn'
    keyed_fn = 'doExecuteBlockingKeyed' if blocking else 'doExecuteKeyed'
    if len(arrs) > 0 or len(pairs) > 0 or len(key_names) > 1 or len(opt_keys) > 0 or len(sort_extras) > 0:
        out.append('        let __allKeys = ArrayList<String>()')
        for a in arrs:
            out.append('        for (__k in ' + a + ') { __allKeys.add(__k) }')
        for p in pairs:
            out.append('        for ((__k, _) in ' + p + ') { __allKeys.add(__k) }')
        for kn in key_names:
            out.append('        __allKeys.add(' + kn + ')')
        for kn in opt_keys:
            out.append('        if (let Some(__k) <- ' + kn + ') { __allKeys.add(__k) }')
        for (nm, typ) in sort_extras:
            if typ == '?String':
                out.append('        if (let Some(__p) <- ' + nm + ') {')
                out.append('            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }')
                out.append('        }')
            else:
                out.append('        for (__p in ' + nm + ') {')
                out.append('            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }')
                out.append('        }')
        out.append('        let __peer = requireSameNode(__allKeys.toArray())')
        if conditional_block:
            out.append('        if (blockMilliseconds.isSome()) {')
            out.append('            return doExecuteBlockingOn(__peer, { c: SingleClient => c.' + call + ' })')
            out.append('        }')
        out.append('        return ' + on_fn + '(__peer, { c: SingleClient => c.' + call + ' })')
    elif len(key_names) == 1:
        if conditional_block:
            out.append('        if (blockMilliseconds.isSome()) {')
            out.append('            return doExecuteBlockingKeyed(' + key_names[0] + ', { c: SingleClient => c.' + call + ' })')
            out.append('        }')
            out.append('        return doExecuteKeyed(' + key_names[0] + ', { c: SingleClient => c.' + call + ' })')
        else:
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
                '    /** 在给定槽的分片上执行：MOVED 用 withRange 更新单槽重路由、ASK 一次性转向、CLUSTERDOWN 刷新重试。 */',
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
                '                                updateSlot(newSlot, node)',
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
        return ['    /** 有键命令：按 key 哈希定位到分片后执行；分片在借出前快照一次，归还不再查表。 */',
                '    private func doExecuteKeyed<T>(key: String, body: (SingleClient) -> T): T {',
                '        return doExecuteOn(peerOf(key), body)',
                '    }',
                '',
                '    private func doExecuteOn<T>(peer: String, body: (SingleClient) -> T): T {',
                '        let __mp = shardOf(peer)',
                '        let (__node, __client) = __mp.borrow()',
                '        var ok = false',
                '        try {',
                '            let r = body(__client)',
                '            ok = true',
                '            return r',
                '        } finally {',
                '            if (ok) {',
                '                try { __mp.release(__node, __client) } catch (e: Exception) { __client.close() }',
                '            } else {',
                '                try { __mp.releaseAfterFailure(__node, __client) } catch (e: Exception) { __client.close() }',
                '            }',
                '        }',
                '        throw RedisErrorException("unreachable")',
                '    }',
                '',
                '    private func doExecuteReadOn<T>(peer: String, key: ?String, body: (SingleClient) -> T): T {',
                '        return shardOf(peer).doExecuteRead(key, body)',
                '    }',
                '',
                '    private func doExecuteReadKeysOn<T>(peer: String, keys: Array<String>, body: (SingleClient) -> T): T {',
                '        return shardOf(peer).doExecuteReadKeys(keys, body)',
                '    }']
    if kind == 'multi':
        return ['    /** 有键命令：哈希定位到子池后执行（池引用快照一次，节点被摘除也能安全归还）。 */',
                '    private func doExecuteKeyed<T>(key: String, body: (SingleClient) -> T): T {',
                '        return doExecuteOn(peerOf(key), body)',
                '    }',
                '',
                '    private func doExecuteOn<T>(peer: String, body: (SingleClient) -> T): T {',
                '        let __p = poolOf(peer)',
                '        let client = __p.borrowRaw()',
                '        var ok = false',
                '        try {',
                '            let r = body(client)',
                '            ok = true',
                '            return r',
                '        } finally {',
                '            try {',
                '                if (ok) { __p.releaseClient(client) } else { __p.releaseClientAfterFailure(client) }',
                '            } catch (e: Exception) {',
                '                client.close()',
                '            }',
                '        }',
                '        throw RedisErrorException("unreachable")',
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
                '    private func doExecuteBlockingKeyed<T>(key: String, body: (SingleClient) -> T): T {',
                '        return doExecuteBlockingOn(peerOf(key), body)',
                '    }',
                '',
                '    private func doExecuteBlockingOn<T>(peer: String, body: (SingleClient) -> T): T {',
                '        let __p = poolOf(peer)',
                '        let (node, client) = __p.borrowBlocking()',
                '        var ok = false',
                '        try {',
                '            let r = body(client)',
                '            ok = true',
                '            return r',
                '        } finally {',
                '            try {',
                '                if (ok) { __p.releaseBlocking(node, client) } else { __p.releaseBlockingAfterFailure(node, client) }',
                '            } catch (e: Exception) {',
                '                client.close()',
                '            }',
                '        }',
                '        throw RedisErrorException("unreachable")',
                '    }']
    if kind == 'multimaster':
        return ['',
                '    private func doExecuteBlockingKeyed<T>(key: String, body: (SingleClient) -> T): T {',
                '        return doExecuteBlockingOn(peerOf(key), body)',
                '    }',
                '',
                '    private func doExecuteBlockingOn<T>(peer: String, body: (SingleClient) -> T): T {',
                '        let __mp = shardOf(peer)',
                '        let (node, client) = __mp.borrowBlocking()',
                '        var ok = false',
                '        try {',
                '            let r = body(client)',
                '            ok = true',
                '            return r',
                '        } finally {',
                '            try {',
                '                if (ok) { __mp.releaseBlocking(node, client) } else { __mp.releaseBlockingAfterFailure(node, client) }',
                '            } catch (e: Exception) {',
                '                client.close()',
                '            }',
                '        }',
                '        throw RedisErrorException("unreachable")',
                '    }']
    return []


def cluster_del_keys_lines():
    """集群 delKeys：逐主扫描，页内按槽分组并经 doExecuteSlot 删除（避免多键 DEL 跨槽 CROSSSLOT）。"""
    return '''    /**
     * 按 pattern 遍历槽表全部主节点删除：每个主节点用节点级 SCAN 扫本节点键，
     * 页内键按槽分组（组内按 1000 键/批）经 doExecuteSlot 删除，避免集群多键 DEL 跨槽报 CROSSSLOT；
     * 单节点失败不中断其余节点，全部尝试后以 BroadcastException 汇总失败。
     */
    public func delKeys(scanSize: Int64, pattern: String): Int64 {
        if (scanSize <= 0) {
            throw RedisErrorException("scanSize must be positive")
        }
        if (isClosed()) {
            throw ConnectionException("cluster client is closed")
        }
        let order = masterNodes()
        var deleted: Int64 = 0
        let failed = ArrayList<(String, String)>()
        for (node in order) {
            try {
                deleted += delKeysOnNode(node, scanSize, pattern)
            } catch (e: Exception) {
                failed.add((node, e.message))
            }
        }
        if (failed.size > 0) {
            let parts = ArrayList<String>()
            for ((node, msg) in failed) {
                parts.add(node + "=" + msg)
            }
            throw BroadcastException("delKeys failed on ${failed.size} node(s): " +
                String.join(parts.toArray(), delimiter: "; "))
        }
        return deleted
    }

    private func delKeysOnNode(node: String, scanSize: Int64, pattern: String): Int64 {
        let batchLimit: Int64 = 1000
        let shard = poolForNode(node)
        var deleted: Int64 = 0
        var cursor: Int64 = 0
        while (true) {
            let (next, keys) = shard.scan(cursor, matchCmdPattern: Some(pattern), count: Some(scanSize), typeCmd: None)
            let rawKeys = keys.unsafeData()
            if (rawKeys.size > 0) {
                let bySlot = HashMap<Int64, ArrayList<String>>()
                for (k in rawKeys) {
                    let slot = slotOf(k)
                    match (bySlot.get(slot)) {
                        case Some(list) => list.add(k)
                        case None =>
                            let list = ArrayList<String>()
                            list.add(k)
                            bySlot[slot] = list
                    }
                }
                for ((slot, list) in bySlot) {
                    let slotKeys = list.unsafeData()
                    var offset: Int64 = 0
                    while (offset < slotKeys.size) {
                        let end = if (offset + batchLimit < slotKeys.size) {
                            offset + batchLimit
                        } else {
                            slotKeys.size
                        }
                        let batch = slotKeys[offset..end]
                        deleted += doExecuteSlot(slot, { s: Command => s.del(batch) })
                        offset = end
                    }
                }
            }
            cursor = next
            if (cursor == 0) {
                break
            }
        }
        return deleted
    }'''.split('\n')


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
    if kind == 'cluster':
        body.extend(cluster_del_keys_lines())
        body.append('')
    body.append('}')
    target_dir = {'cluster': 'cluster', 'sentinel': 'sentinel', 'wrapper': 'sentinel'}.get(kind, 'pool')
    target = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'src', target_dir, filename)
    with open(target, 'w', encoding='utf-8') as f:
        f.write('\n'.join(body) + '\n')
    print('emitted', cls, len(rows))


def emit_all_delegates():
    """重新生成全部池/集群/哨兵命令委派类。"""
    emit_delegate_class('ClientPool', 'single', 'client_pool_command.cj', [
        '',
        'import fountain::f_redis.command.*',
        'import fountain::f_redis.client.SingleClient',
        'import fountain::f_redis.exception.RedisErrorException'])
    emit_delegate_class('MasterSlavePool', 'master', 'master_slave_pool_command.cj', [
        '',
        'import fountain::f_redis.command.*',
        'import fountain::f_redis.client.SingleClient',
        'import fountain::f_redis.exception.RedisErrorException'])
    emit_delegate_class('MultiPool', 'multi', 'multi_pool_command.cj', [
        '',
        'import fountain::f_redis.command.*',
        'import fountain::f_redis.client.SingleClient',
        'import fountain::f_redis.exception.RedisErrorException',
        'import fountain::f_redis.convert.*',
        'import fountain::f_redis.ring.{MergeMode, externalKeyOfPattern}'])
    emit_delegate_class('MultiMasterSlavePool', 'multimaster', 'multi_master_slave_pool_command.cj', [
        '',
        'import fountain::f_redis.command.*',
        'import fountain::f_redis.client.SingleClient',
        'import fountain::f_redis.exception.RedisErrorException',
        'import fountain::f_redis.ring.externalKeyOfPattern'])
    emit_delegate_class('ClusterClient', 'cluster', 'cluster_client_command.cj', [
        '',
        'import fountain::f_base.UnsafeData',
        'import fountain::f_redis.command.*',
        'import fountain::f_redis.exception.{AskRedirectException, BroadcastException, ConnectionException, MovedRedirectException, RedisErrorException}',
        'import fountain::f_redis.ring.externalKeyOfPattern'])
    emit_delegate_class('SentinelClient', 'sentinel', 'sentinel_client_command.cj', [
        '',
        'import fountain::f_redis.command.*',
        'import fountain::f_redis.exception.RedisErrorException'])
    emit_static_sentinel()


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
    body.append('        throw RedisErrorException("static sentinel topology does not support isUnavailable")')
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
    body.append('    /** 按 pattern 批量删除：委派给内部拓扑池（单节点扫描循环或逐主汇总）。 */')
    body.append('    public func delKeys(scanSize: Int64, pattern: String): Int64 {')
    body.append('        return doExecute({ shard: Command => shard.delKeys(scanSize, pattern) })')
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
    body.append('import fountain::f_base.UnsafeData')
    body.append('import std.time.*')
    body.append('import fountain::f_redis.command.*')
    body.append('import fountain::f_redis.convert.*')
    body.append('import fountain::f_redis.exception.RedisErrorException')
    body.append('import fountain::f_redis.value.*')
    body.append('import fountain::f_redis.resp.{PushFrame, Reply, Resp}')
    body.append('')
    body.append('public class SingleClient <: Command {')
    body.append('    private let resp: Resp')
    body.append('    private let timeout: ?Duration')
    body.append('    private static let DEL_KEYS_BATCH_SIZE: Int64 = 1000')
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
    body.append('    /** 按 pattern 扫描并分批删除匹配键：SCAN 游标循环，页内键按上限再分批 DEL；返回实际删除键数。 */')
    body.append('    public func delKeys(scanSize: Int64, pattern: String): Int64 {')
    body.append('        if (scanSize <= 0) {')
    body.append('            throw RedisErrorException("scanSize must be positive")')
    body.append('        }')
    body.append('        var deleted: Int64 = 0')
    body.append('        var cursor: Int64 = 0')
    body.append('        while (true) {')
    body.append('            let (next, keys) = this.scan(cursor, matchCmdPattern: Some(pattern), count: Some(scanSize))')
    body.append('            let rawKeys = keys.unsafeData()')
    body.append('            var offset: Int64 = 0')
    body.append('            while (offset < rawKeys.size) {')
    body.append('                let end = if (offset + DEL_KEYS_BATCH_SIZE < rawKeys.size) { offset + DEL_KEYS_BATCH_SIZE } else { rawKeys.size }')
    body.append('                deleted += this.del(rawKeys[offset..end])')
    body.append('                offset = end')
    body.append('            }')
    body.append('            cursor = next')
    body.append('            if (cursor == 0) {')
    body.append('                break')
    body.append('            }')
    body.append('        }')
    body.append('        return deleted')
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
    body.extend([
        '    /** 毫秒字段（CLIENT PAUSE/WAIT/MIGRATE/FT.* TIMEOUT 等）：按整数毫秒编码。 */',
        '    private func elemMillis(value: Duration): String {',
        '        return millis(value).toString()',
        '    }',
        '',
    ])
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
    body.append('    /** 原始回复逃生口（模块内部/测试用）：不做类型转换。 */')
    body.append('    protected func rawExecuteReply(command: String, args: Array<String>): Reply {')
    body.append('        return this.dispatch(command, args)')
    body.append('    }')
    body.append('')
    body.append('    protected func rawExecuteBytesReply(command: String, args: Array<Array<Byte>>): Reply {')
    body.append('        return resp.executeBytes(command, args, timeout: timeout)')
    body.append('    }')
    body.append('')
    body.append('    /** 原样执行一条命令（外部逃生口，返回 PendingReply 不暴露内部 Reply 类型）。 */')
    body.append('    public func rawExecute(command: String, args: Array<String>): PendingReply {')
    body.append('        return PendingReply(this.rawExecuteReply(command, args))')
    body.append('    }')
    body.append('')
    body.append('    /** 二进制安全逃生口：参数按原始字节编码发送（不做 UTF-8 转换）。 */')
    body.append('    public func rawExecuteBytes(command: String, args: Array<Array<Byte>>): PendingReply {')
    body.append('        return PendingReply(this.rawExecuteBytesReply(command, args))')
    body.append('    }')
    body.append('')
    body.append('    /** 注册 RESP3 推送回调（如 CLIENT TRACKING 失效通知）；推送帧不进入命令回复流。 */')
    body.append('    public func onPush(handler: (PushFrame) -> Unit): Unit {')
    body.append('        resp.onPush(handler)')
    body.append('    }')
    body.append('')
    body.append('    public func droppedPushCount(): Int64 {')
    body.append('        return resp.droppedPushCount()')
    body.append('    }')
    body.append('')
    body.append('    private func dispatch(command: String, args: Array<String>): Reply {')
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
        body.append('        let r = this.dispatch("' + cmd_text + '", a.toArray())')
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
        emit_nodes(prune_plan(plan, EXCLUDE_PARAMS.get(base_cmd, set())), body, ctx=[0, base_cmd])
        body.extend(extra_lines)
        body.append('        let r = this.dispatch("' + base_cmd + '", a.toArray())')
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
        body.append('        return ' + cast + '(this.dispatch("' + cmd + '", a.toArray()))')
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
            # 与 rows_of 双路径对齐：JSON 家族统一返回 ?JsonValue，不再标待核定
            if group == 'json' and rt == 'T':
                rt = '?JsonValue'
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
    """--check：重新生成到临时目录，与 doc/ 逐字节比对；不一致即失败。"""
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
            print('OK: doc/03 与命令库一致（%d 个文件）' % len(os.listdir(real_out)))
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
    if cmd == '--emit-delegates':
        emit_all_delegates()
        sys.exit(0)
    if cmd == '--emit-all':
        emit_cj()
        emit_client()
        emit_all_delegates()
        main()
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
        print('用法：\n  gen_commands.py          生成 doc/03-命令覆盖清单\n'
              '  --check                   校验 docs 与命令库一致（CI 用）\n'
              '  --snapshot                写签名基线 scripts/signatures.baseline.txt\n'
              '  --check-snapshot          校验签名未漂移')
        sys.exit(0)
    main()
