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
package fountain::f_redis.pool

/**
 * 手动节点可用性开关：把某个节点标记不可用/恢复（design §18.1）。
 * `ClientPool`（单节点）、`MasterSlavePool`、`MultiPool`、`MultiMasterSlavePool`
 * 与静态哨兵包装均实现本接口，便于调用方以统一视图控制主/节点可用性。
 */
public interface UnavailableSwitch {
    func markUnavailable(peer: String, unavailable!: Bool): Unit
    func isUnavailable(peer: String): Bool
}
