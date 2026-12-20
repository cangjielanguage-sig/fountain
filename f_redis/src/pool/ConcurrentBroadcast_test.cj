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

import fountain::f_redis.config.EndpointConfig
import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** 并发广播：用可编程假服务端按命令名应答，并以「人为延迟」证明真正并发。 */
@Test
public class ConcurrentBroadcast_test {
    private func slowHandler(command: String, args: ArrayList<String>): String {
        if (command == "FLUSHALL") {
            sleep(200 * Duration.millisecond)
            return "+OK\r\n"
        }
        return "+PONG\r\n"
    }

    private func fastHandler(command: String, args: ArrayList<String>): String {
        return "+PONG\r\n"
    }

    private func nodes(count: Int64, handler: (String, ArrayList<String>) -> String): (ArrayList<EndpointConfig>, ArrayList<TestFakeRedis>) {
        let cfgs = ArrayList<EndpointConfig>()
        let fakes = ArrayList<TestFakeRedis>()
        for (_ in 0..count) {
            let fake = TestFakeRedis(handler)
            fakes.add(fake)
            cfgs.add(EndpointConfig("127.0.0.1", fake.port))
        }
        return (cfgs, fakes)
    }

    @TestCase
    public func concurrentIsFasterThanSerial(): Unit {
        let (cfgs, fakes) = nodes(3, slowHandler)
        let serial = MultiPool(cfgs, initSize: 1, minSize: 1, maxSize: 2,
                               commandTimeout: Some(2 * Duration.second), broadcastConcurrent: false)
        let concurrent = MultiPool(cfgs, initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second), broadcastConcurrent: true)
        try {
            let t0 = DateTime.now()
            let r1 = serial.broadcast("FLUSHALL", [])
            let serialMs = (DateTime.now() - t0).toMilliseconds()
            @Assert(3, r1.succeeded.size)
            let t1 = DateTime.now()
            let r2 = concurrent.broadcast("FLUSHALL", [])
            let concurrentMs = (DateTime.now() - t1).toMilliseconds()
            @Assert(3, r2.succeeded.size)
            // 串行约 3×200ms；并发应接近 200ms（阈值放宽以避开 CI 抖动）
            @Assert(true, serialMs >= 500)
            @Assert(true, concurrentMs < 400)
        } finally {
            serial.close()
            concurrent.close()
            for (f in fakes) {
                f.close()
            }
        }
    }

    @TestCase
    public func concurrentReportsPartialFailure(): Unit {
        let good = TestFakeRedis(fastHandler)
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(EndpointConfig("127.0.0.1", good.port))
        cfgs.add(EndpointConfig("127.0.0.1", 1))   // 无人监听
        let mp = MultiPool(cfgs, initSize: 0, minSize: 0, maxSize: 1,
                           commandTimeout: Some(300 * Duration.millisecond), broadcastConcurrent: true)
        try {
            let r = mp.broadcast("FLUSHALL", [], allowPartial: true)
            @Assert(false, r.isComplete())
            @Assert(1, r.failed.size)
            @Assert(1, r.succeeded.size)
        } finally {
            mp.close()
            good.close()
        }
    }
}
