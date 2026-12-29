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
package fountain::fmq.manager

import std.collection.ArrayList
import std.convert.*
import std.env.getVariable
import std.time.DateTime
import std.unittest.*
import std.unittest.testmacro.*

private func localBenchEnvInt(name: String, fallback: Int64): Int64 {
    match (getVariable(name)) {
        case Some(raw) =>
            match (Int64.tryParse(raw.trimAscii())) {
                case Some(value) => if (value > 0) { value } else { fallback }
                case None => fallback
            }
        case None => fallback
    }
}

private func localBenchWorker(iters: Int64): Int64 {
    let header: Array<String> = ["topic", "group", "queueNum", "delaying", "backlog", "lagMs", "delivered"]
    let rows: Array<Array<String>> = [
        ["/order", "g1", "3", "0", "120", "5", "1042"],
        ["/pay", "g2", "2", "0", "8", "1", "88"],
        ["/user", "g3", "4", "20", "0", "0", "0"]
    ]
    try {
        for (_ in 0..iters) {
            let text = MQManagerOutput.table(header, rows)
            if (text.size <= 0) {
                return -1
            }
        }
        iters
    } catch (_: Exception) {
        -1
    }
}

@Test
public class LocalModeBench_test {
    @TestCase
    public func benchLocalMode(): Unit {
        let iters = localBenchEnvInt("lm_iters", 200)
        let threadsList: Array<Int64> = [1, 4, 16]
        var anyFailed = false
        for (threads in threadsList) {
            let warm = localBenchWorker(if (iters > 20) { 20 } else { iters })
            let _ = warm
            let start = DateTime.now().toUnixTimeStamp().toMilliseconds()
            let futures = ArrayList<Future<Int64>>()
            for (_ in 0..threads) {
                futures.add(spawn { localBenchWorker(iters) })
            }
            var total: Int64 = 0
            var failed: Int64 = 0
            for (future in futures) {
                let done = future.get()
                if (done < 0) {
                    failed++
                } else {
                    total += done
                }
            }
            let elapsed = DateTime.now().toUnixTimeStamp().toMilliseconds() - start
            let qps = if (elapsed > 0) { total * 1000 / elapsed } else { 0 }
            let region = getVariable("cjLocalRegionMaxSize") ?? "default"
            println("LM_BENCH module=fmq workload=manager_table threads=${threads} iters=${iters} " +
                "total=${total} failed=${failed} elapsed_ms=${elapsed} qps=${qps} region=${region}")
            if (failed != 0 || total != threads * iters) {
                anyFailed = true
            }
        }
        @Assert(!anyFailed)
    }
}
