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
package fountain::f_dbd.multid

import fountain::f_base.UnsafeData
import std.collection.ArrayList
import std.database.sql.*
import std.time.MonoTime
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_config.Config
import fountain::f_dbd.common.DbdErrorCode

/** Step 4.4 `MultiDatasource`（设计 §6.4）：权重分布、池的生命周期与错误映射。 */
@Test
public class MultiDatasourceTest {

    /** 轮询 2:1：100 次借还严格 67/33（步长 1、累计权重桶 [1,3]）。 */
    @TestCase
    public func roundRobinFollowsWeights(): Unit {
        useConfig('roundrobin,2,1')
        let first = MultiStub()
        let second = MultiStub()
        let datasource = MultiDatasource(twoNodeUrl(first, second))
        try {
            let counts = borrowAndCount(datasource, 100, [first, second])
            @Assert(counts[0], 67)
            @Assert(counts[1], 33)
        } finally {
            datasource.close()
            first.close()
            second.close()
        }
    }

    /** 只有 node1 有权重（`1,0`）→ 100 次全部落 node1（钉死"零权重节点不得覆盖前一桶"）。 */
    @TestCase
    public func zeroWeightNodeIsNeverChosen(): Unit {
        useConfig('roundrobin,1,0')
        let first = MultiStub()
        let second = MultiStub()
        let datasource = MultiDatasource(twoNodeUrl(first, second))
        try {
            let counts = borrowAndCount(datasource, 100, [first, second])
            @Assert(counts[0], 100)
            @Assert(counts[1], 0)
        } finally {
            datasource.close()
            first.close()
            second.close()
        }
    }

    /** 随机权重 2:1：统计上接近（容差宽，只防"永远命中一个节点"）。 */
    @TestCase
    public func randomFollowsWeights(): Unit {
        useConfig('random,2,1')
        let first = MultiStub()
        let second = MultiStub()
        let datasource = MultiDatasource(twoNodeUrl(first, second))
        try {
            let counts = borrowAndCount(datasource, 100, [first, second])
            @Assert(counts[0] >= 45 && counts[0] <= 85, true)
            @Assert(counts[1] >= 15 && counts[1] <= 55, true)
        } finally {
            datasource.close()
            first.close()
            second.close()
        }
    }

    /** 权重个数与节点数不符 / 全 0 / 未知算法 → 构造即 `CONFIG`。 */
    @TestCase
    public func invalidWeightsOrAlgorithmAreConfigErrors(): Unit {
        let first = MultiStub()
        let second = MultiStub()
        let url = twoNodeUrl(first, second)
        try {
            useConfig('1,2,3')
            @Assert(codeOf { MultiDatasource(url) }, DbdErrorCode.CONFIG)
            useConfig('0,0')
            @Assert(codeOf { MultiDatasource(url) }, DbdErrorCode.CONFIG)
            useConfig('bogus')
            @Assert(codeOf { MultiDatasource(url) }, DbdErrorCode.CONFIG)
        } finally {
            first.close()
            second.close()
        }
    }

    /** 池耗尽 → `TIMEOUT`；归还后可再借；`close()` 幂等且之后 `connect()` → `CONFIG`。 */
    @TestCase
    public func poolExhaustionAndClose(): Unit {
        useConfig('roundrobin,1', maxWaiting: '200')
        let stub = MultiStub()
        let datasource = MultiDatasource('multidbm://127.0.0.1:${stub.port}/db0')
        try {
            let borrowed = datasource.connect()
            @Assert(codeOf { datasource.connect() }, DbdErrorCode.TIMEOUT)
            borrowed.close()

            let again = datasource.connect()
            @Assert(again.prepareStatement('update t set a = 1').update().rowCount, 1)
            again.close()

            datasource.close()
            @Assert(datasource.isClosed(), true)
            datasource.close() // 幂等
            @Assert(codeOf { datasource.connect() }, DbdErrorCode.CONFIG)
        } finally {
            datasource.close()
            stub.close()
        }
    }

    /** `setOption` 转发到节点：`query_timeout` 在按需建连后生效（桩静默 → `TIMEOUT`）。 */
    @TestCase
    public func setOptionReachesNodeDatasources(): Unit {
        useConfig('roundrobin,1', maxWaiting: '500')
        let stub = MultiStub(respond: false)
        let datasource = MultiDatasource('multidbm://127.0.0.1:${stub.port}/db0')
        try {
            datasource.setOption(SqlOption.QueryTimeout, '300')
            let connection = datasource.connect()
            try {
                @Assert(codeOf { connection.prepareStatement('select 1').query() }, DbdErrorCode.TIMEOUT)
            } finally {
                connection.close()
            }
        } finally {
            datasource.close()
            stub.close()
        }
    }
}

/** 节点健康监听：失效排除、持续监听、恢复重入与不重建连接池（全部经后台定时探活驱动）。 */
@Test
public class MultiDatasourceHealthTest {

    /** 节点失效后被排除，恢复后重新加入并继续按权重分担业务请求。 */
    @TestCase
    public func excludesDeadNodeAndRejoinsAfterRecovery(): Unit {
        useConfig('roundrobin,1,1', maxWaiting: '100', nodeInterval: '30', nodeTimeout: '80')
        let first = MultiStub()
        let second = MultiStub()
        let secondPort = second.port
        let datasource = MultiDatasource(twoNodeUrl(first, second))
        var revived: ?MultiStub = None
        try {
            second.close()
            @Assert(waitFor(Duration.second * 3) { => allUpdatesSucceed(datasource, 6) }, true)

            let firstBefore = first.received()
            borrowAndUpdate(datasource, 20)
            @Assert(first.received() - firstBefore, 20)

            let back = MultiStub(port: Some(secondPort))
            revived = Some(back)
            @Assert(waitFor(Duration.second * 3) { => stepUntilRevived(datasource, back) }, true)

            let firstBefore2 = first.received()
            let backBefore = back.received()
            borrowAndUpdate(datasource, 20)
            let firstGain = first.received() - firstBefore2
            let backGain = back.received() - backBefore
            @Assert(firstGain > 0 && backGain > 0, true)
            @Assert(firstGain + backGain, 20)
        } finally {
            datasource.close()
            first.close()
            second.close()
            if (let Some(value) <- revived) {
                value.close()
            }
        }
    }

    /** 排除与恢复只替换选择表：在线节点的池化连接对象跨状态切换保持同一个实例。 */
    @TestCase
    public func exclusionAndRecoveryDoNotRebuildPools(): Unit {
        useConfig('roundrobin,1,1', maxWaiting: '100', nodeInterval: '30', nodeTimeout: '80')
        let first = MultiStub()
        let second = MultiStub()
        let secondPort = second.port
        let datasource = MultiDatasource(twoNodeUrl(first, second))
        var revived: ?MultiStub = None
        try {
            // 首轮轮询从节点 1 取连接；归还后连接留在节点 1 的池中。
            let firstLease = datasource.connect()
            firstLease.close()

            second.close()
            @Assert(waitFor(Duration.second * 3) { => allUpdatesSucceed(datasource, 6) }, true)
            let afterExclude = datasource.connect()
            let reusedAfterExclude = sameConnection(firstLease, afterExclude)
            afterExclude.close()
            @Assert(reusedAfterExclude, true)

            let back = MultiStub(port: Some(secondPort))
            revived = Some(back)
            @Assert(waitFor(Duration.second * 3) { => stepUntilRevived(datasource, back) }, true)

            var reusedAfterRecovery = false
            for (_ in 0..6) {
                let connection = datasource.connect()
                if (sameConnection(firstLease, connection)) {
                    reusedAfterRecovery = true
                }
                connection.close()
            }
            @Assert(reusedAfterRecovery, true)
        } finally {
            datasource.close()
            first.close()
            second.close()
            if (let Some(value) <- revived) {
                value.close()
            }
        }
    }

    /** 全部节点离线：`connect()` 抛 `DbdException(TIMEOUT)`。 */
    @TestCase
    public func allNodesOfflineConnectsWithTimeout(): Unit {
        useConfig('roundrobin,1,1', maxWaiting: '100', nodeInterval: '30', nodeTimeout: '80')
        let first = MultiStub()
        let second = MultiStub()
        let port1 = first.port
        let port2 = second.port
        first.close()
        second.close()
        let datasource = MultiDatasource('multidbm://127.0.0.1:${port1},127.0.0.1:${port2}/db0')
        try {
            sleep(Duration.millisecond * 200)
            @Assert(codeOf { datasource.connect() }, DbdErrorCode.TIMEOUT)
        } finally {
            datasource.close()
        }
    }

    /** 零权重节点即使恢复也永不被选择。 */
    @TestCase
    public func zeroWeightNodeIsNeverChosenAfterRecovery(): Unit {
        useConfig('roundrobin,1,0', maxWaiting: '100', nodeInterval: '30', nodeTimeout: '80')
        let first = MultiStub()
        let second = MultiStub()
        let secondPort = second.port
        let datasource = MultiDatasource(twoNodeUrl(first, second))
        second.close()
        var revived: ?MultiStub = None
        try {
            let back = MultiStub(port: Some(secondPort))
            revived = Some(back)
            sleep(Duration.millisecond * 200)
            let before = first.received()
            borrowAndUpdate(datasource, 10)
            @Assert(first.received() - before, 10)
            @Assert(back.received(), 0)
        } finally {
            datasource.close()
            first.close()
            second.close()
            if (let Some(value) <- revived) {
                value.close()
            }
        }
    }

    /** `close()` 幂等、停止监听并保持关闭后的 `CONFIG` 语义。 */
    @TestCase
    public func closeStopsMonitoringAndRejectsNewConnections(): Unit {
        useConfig('roundrobin,1,1', nodeInterval: '30', nodeTimeout: '80')
        let first = MultiStub()
        let second = MultiStub()
        let datasource = MultiDatasource(twoNodeUrl(first, second))
        try {
            datasource.close()
            datasource.close()
            @Assert(datasource.isClosed(), true)
            @Assert(codeOf { datasource.connect() }, DbdErrorCode.CONFIG)
            sleep(Duration.millisecond * 150)
            @Assert(datasource.isClosed(), true)
            @Assert(codeOf { datasource.connect() }, DbdErrorCode.CONFIG)
        } finally {
            first.close()
            second.close()
        }
    }
}

/** 写一组确定的池/负载均衡配置（避免用例间顺序影响）。 */
func useConfig(loadBalance: String, maxWaiting!: String = '200', nodeInterval!: String = '600000',
    nodeTimeout!: String = '100'): Unit {
    Config.set([
        ('multidbm_loadbalance', loadBalance),
        ('multidbm_databasePoolInitSize', '0'),
        ('multidbm_databasePoolMinSize', '0'),
        ('multidbm_databasePoolMaxSize', '1'),
        ('multidbm_databasePoolCheckOnCreation', 'false'),
        ('multidbm_databasePoolCheckOnBorrowing', 'false'),
        ('multidbm_databasePoolCheckOnReturning', 'false'),
        ('multidbm_databasePoolConnectTimeout', maxWaiting),
        ('multidbm_databasePoolMaxWaiting', maxWaiting),
        ('multidbm_nodeCheckInterval', nodeInterval),
        ('multidbm_nodeCheckTimeout', nodeTimeout)
    ])
}

/** 按引用比较两个连接（`Connection` 是接口，需转成 `Object` 后使用 `refEq`）。 */
func sameConnection(first: Connection, second: Connection): Bool {
    match ((first as Object, second as Object)) {
        case (Some(a), Some(b)) => refEq(a, b)
        case _ => false
    }
}

/** 轮询等待条件成立（真实时间上限，避免单次固定 sleep 造成抖动）。 */
func waitFor(timeout: Duration, condition: () -> Bool): Bool {
    let deadline = MonoTime.now() + timeout
    while (MonoTime.now() < deadline) {
        if (condition()) {
            return true
        }
        sleep(Duration.millisecond * 10)
    }
    condition()
}

/** 借一条连接执行一次更新并归还；失败返回 false（用于等待失效节点被排除）。 */
func tryBorrowUpdate(datasource: MultiDatasource): Bool {
    try {
        let connection = datasource.connect()
        try {
            connection.prepareStatement('update t set a = 1').update().rowCount
        } finally {
            connection.close()
        }
        true
    } catch (_: Exception) {
        false
    }
}

/** 连续 `rounds` 次借还更新全部成功。 */
func allUpdatesSucceed(datasource: MultiDatasource, rounds: Int64): Bool {
    for (_ in 0..rounds) {
        if (!tryBorrowUpdate(datasource)) {
            return false
        }
    }
    true
}

/** 借还更新 `rounds` 次（预期全部成功）。 */
func borrowAndUpdate(datasource: MultiDatasource, rounds: Int64): Unit {
    for (_ in 0..rounds) {
        let connection = datasource.connect()
        try {
            connection.prepareStatement('update t set a = 1').update()
        } finally {
            connection.close()
        }
    }
}

/** 持续发业务请求直到恢复节点重新收到请求（单次轮询不等待下一个定时周期）。 */
func stepUntilRevived(datasource: MultiDatasource, revived: MultiStub): Bool {
    for (_ in 0..4) {
        tryBorrowUpdate(datasource)
    }
    revived.received() > 0
}

/** 两个节点（无凭据、随机端口）的 multid URL。 */
func twoNodeUrl(first: MultiStub, second: MultiStub): String {
    'multidbm://127.0.0.1:${first.port},127.0.0.1:${second.port}/db0'
}

/** 借还 `rounds` 次，每次执行一条更新；返回各节点收到的请求数（按节点顺序）。 */
func borrowAndCount(datasource: MultiDatasource, rounds: Int64, stubs: Array<MultiStub>): Array<Int64> {
    var i: Int64 = 0
    while (i < rounds) {
        let connection = datasource.connect()
        try {
            connection.prepareStatement('update t set a = 1').update()
        } finally {
            connection.close()
        }
        i += 1
    }
    let counts = ArrayList<Int64>()
    for (stub in stubs) {
        counts.add(stub.received())
    }
    counts.unsafeData()
}
