package fountain::f_redis.facade

import fountain::f_redis.config.EndpointConfig
import std.unittest.*
import std.unittest.testmacro.*

/** T9.4a：六入口（无需真实连接的四类）接受 kickUnavailable 并构造成功；单主忽略不报错。 */
@Test
public class FacadeKickUnavailable_test {
    @TestCase
    public func entriesAcceptKickUnavailableAndSingleMasterIgnores(): Unit {
        let a = EndpointConfig("127.0.0.1", 6390)
        let b = EndpointConfig("127.0.0.1", 6395)
        // 单主：参数接受并忽略（仅提示），不改行为
        let s1 = Redis.single(a)
        let s2 = Redis.single(a, kickUnavailable: true)
        @Assert(false, s1.isClosed())
        @Assert(false, s2.isClosed())
        s1.close(); s2.close()
        let ms = Redis.masterSlave(a, replicas: [b], kickUnavailable: true)
        @Assert(false, ms.isClosed()); ms.close()
        // 多主/多主多从：参数下传到池
        let m = Redis.multi([a, b], kickUnavailable: true)
        @Assert(false, m.isClosed()); m.close()
        let mms = Redis.multiMasterSlave([MasterSlaves(a, replicas: [b])], kickUnavailable: true)
        @Assert(false, mms.isClosed()); mms.close()
    }
}
