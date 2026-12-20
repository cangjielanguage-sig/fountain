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
        try {
            @Assert(true, ClientPool.probe(cfg, timeout: Some(1 * Duration.second)))
            let p = fake.port
            fake.close()
            sleep(80 * Duration.millisecond)
            let dead = EndpointConfig("127.0.0.1", p, connectTimeout: 300 * Duration.millisecond)
            @Assert(false, ClientPool.probe(dead, timeout: Some(300 * Duration.millisecond)))
        } finally {
            fake.close()
        }
    }
}
