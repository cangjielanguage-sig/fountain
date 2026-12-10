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
            sleep(120 * Duration.millisecond)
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
        let t0 = DateTime.now()
        let r1 = serial.broadcast("FLUSHALL", [])
        let serialMs = (DateTime.now() - t0).toMilliseconds()
        @Assert(3, r1.succeeded.size)
        let concurrent = MultiPool(cfgs, initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second), broadcastConcurrent: true)
        let t1 = DateTime.now()
        let r2 = concurrent.broadcast("FLUSHALL", [])
        let concurrentMs = (DateTime.now() - t1).toMilliseconds()
        @Assert(3, r2.succeeded.size)
        // 串行约 3×120ms；并发应接近 120ms（留足余量避免 CI 抖动）
        @Assert(true, serialMs >= 300)
        @Assert(true, concurrentMs < serialMs / 2)
        serial.close()
        concurrent.close()
        for (f in fakes) {
            f.close()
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
        let r = mp.broadcast("FLUSHALL", [], allowPartial: true)
        @Assert(false, r.isComplete())
        @Assert(1, r.failed.size)
        @Assert(1, r.succeeded.size)
        mp.close()
        good.close()
    }
}
