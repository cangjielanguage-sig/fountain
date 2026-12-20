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

import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/**
 * `std.sync.SyncCounter` 高并发正确性验证。
 *
 * 用途：确认它能否替代 `AtomicInt64 + sleep 轮询` 作为"等待 N 个任务完成"的原语。
 * 断言三条：① 所有线程都能计数；② 归零后 `wait` 立即返回；③ 反复多轮不丢计数。
 */
@Test
public class SyncCounterConcurrency_test {
    @TestCase
    public func counterReachesZeroUnderHighConcurrency(): Unit {
        let rounds = 32
        let workers = 64
        for (_ in 0..rounds) {
            let counter = SyncCounter(workers)
            let started = AtomicInt64(0)
            for (_ in 0..workers) {
                spawn {
                    started.fetchAdd(1)
                    counter.dec()
                }
            }
            counter.waitUntilZero()
            @Assert(workers, started.load())
        }
    }

    @TestCase
    public func waitReturnsOnlyAfterAllWorkersFinish(): Unit {
        let counter = SyncCounter(4)
        let completed = AtomicInt64(0)
        for (_ in 0..4) {
            spawn {
                sleep(50 * Duration.millisecond)
                completed.fetchAdd(1)
                counter.dec()
            }
        }
        counter.waitUntilZero()
        // 归零时四个线程都已完成各自的增量
        @Assert(4, completed.load())
    }
}
