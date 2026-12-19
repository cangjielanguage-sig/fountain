package fountain::f_redis.pool

import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_redis.config.EndpointConfig

/** T9.4d：建池前的节点可达性探测 `ClientPool.probe`。 */
@Test
public class ClientPoolProbe_test {
    @TestCase
    public func reachableServerProbesTrueAndClosedServerProbesFalse(): Unit {
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let cfg = EndpointConfig("127.0.0.1", fake.port, connectTimeout: 500 * Duration.millisecond)
        @Assert(true, ClientPool.probe(cfg, timeout: Some(1 * Duration.second)))
        let p = fake.port
        fake.close()
        sleep(80 * Duration.millisecond)
        let dead = EndpointConfig("127.0.0.1", p, connectTimeout: 300 * Duration.millisecond)
        @Assert(false, ClientPool.probe(dead, timeout: Some(300 * Duration.millisecond)))
    }
}
