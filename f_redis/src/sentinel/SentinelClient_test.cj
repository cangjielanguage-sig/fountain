package fountain::f_redis.sentinel

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.pool.TestFakeRedis
import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class SentinelClient_test {
    private func handler(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            // RESP3 握手：map 只有一个键 proto
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command != "SENTINEL" || args.size < 2) {
            return "-ERR unknown\r\n"
        }
        if (args[1] == "GET-MASTER-ADDR-BY-NAME") {
            return "*2\r\n$9\r\n127.0.0.1\r\n$4\r\n7000\r\n"
        }
        if (args[1] == "REPLICAS") {
            return "*1\r\n*4\r\n$2\r\nip\r\n$9\r\n127.0.0.2\r\n$4\r\nport\r\n$4\r\n7001\r\n"
        }
        return "*0\r\n"
    }

    @TestCase
    public func masterAddressIsParsed(): Unit {
        let fake = TestFakeRedis(handler)
        let client = SentinelClient(EndpointConfig("127.0.0.1", fake.port))
        let addr = client.masterAddr("mymaster")
        @Assert("127.0.0.1", addr[0])
        @Assert(7000, addr[1])
        client.close()
        fake.close()
    }

    @TestCase
    public func replicasTakeIpAndPortFields(): Unit {
        let fake = TestFakeRedis(handler)
        let client = SentinelClient(EndpointConfig("127.0.0.1", fake.port))
        let replicas = client.replicas("mymaster")
        @Assert(1, replicas.size)
        @Assert("127.0.0.2", replicas[0][0])
        @Assert(7001, replicas[0][1])
        client.close()
        fake.close()
    }

    @TestCase
    public func emptySentinelListIsNotError(): Unit {
        let fake = TestFakeRedis(handler)
        let client = SentinelClient(EndpointConfig("127.0.0.1", fake.port))
        @Assert(0, client.sentinels("mymaster").size)
        client.close()
        fake.close()
    }
}
