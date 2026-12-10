/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0
 */
package fountain::f_redis.pool

import fountain::f_redis.client.SingleClient

/**
 * "可借出连接的东西"的统一抽象：单个节点池（`ClientPool`）与主从池（`MasterSlavePool`）都满足。
 *
 * 为什么需要它：集群里同一个槽可能由**一主无从**（只需 `ClientPool`）或**一主多从**
 * （需要 `MasterSlavePool`）承载。调用方（`ClusterClient`）不该按拓扑类型分支，
 * 只按这个接口借还即可。
 *
 * `borrow()` 返回**节点标识**而不是裸客户端：借出期间可能发生主从切换，
 * 归还时必须凭节点把连接还回原池。
 */
public interface ClientSource {
    func borrow(): (String, SingleClient)

    /** 正常归还。 */
    func release(node: String, client: SingleClient): Unit

    /** 命令抛错后的归还：判活通过则复用，失败则关闭。 */
    func releaseAfterFailure(node: String, client: SingleClient): Unit

    func isClosed(): Bool

    func close(): Unit
}
