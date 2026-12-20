/*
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
package fountain::f_redis.exception

import fountain::f_exception.BaseException

/**
 * f_redis 全部异常的基类。上层只需 `catch (e: BaseException)` 即可兜住本模块异常。
 */
public open class RedisException <: BaseException {
    public init(message: String) {
        super(message)
    }

    public init(message: String, caused: Exception) {
        super(message, caused)
    }
}

/** 服务端返回错误回复（`-ERR …` / `-WRONGTYPE …` 等），保留原始错误文本。 */
public class RedisErrorException <: RedisException {
    public init(message: String) {
        super(message)
    }

    public init(message: String, caused: Exception) {
        super(message, caused)
    }
}

/** 连接不可用：建连失败、读超时、半包、对端关闭。 */
public class ConnectionException <: RedisException {
    public init(message: String) {
        super(message)
    }

    public init(message: String, caused: Exception) {
        super(message, caused)
    }
}

/** 借出连接超时（池耗尽）。 */
public class PoolExhaustedException <: RedisException {
    public init(message: String) {
        super(message)
    }
}

/** 多键命令的键不在同一槽/节点。 */
public class CrossSlotException <: RedisException {
    public init(message: String) {
        super(message)
    }
}

/** 集群永久重定向重试次数用尽。 */
public class MovedRedirectException <: RedisException {
    public init(message: String) {
        super(message)
    }
}

/** 集群临时重定向重试失败。 */
public class AskRedirectException <: RedisException {
    public init(message: String) {
        super(message)
    }
}

/** 广播（无键命令 / KeyIterator）有节点失败。 */
public class BroadcastException <: RedisException {
    public init(message: String) {
        super(message)
    }

    public init(message: String, caused: Exception) {
        super(message, caused)
    }
}

/** 占位命令被调用：当前没有可用节点。消息固定为 `host:port`。 */
public class UnavailableNodeException <: RedisException {
    public init(message: String) {
        super(message)
    }
}
