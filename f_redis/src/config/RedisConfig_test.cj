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
package fountain::f_redis.config

import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_config.Config
import fountain::f_redis.exception.RedisErrorException

private let allRedisConfigKeys: Array<String> = [
    RedisConfig.redisMode, RedisConfig.redisHost, RedisConfig.redisAuth, RedisConfig.redisUser,
    RedisConfig.redisMasterName, RedisConfig.redisDb, RedisConfig.redisClientName,
    RedisConfig.redisConnectTimeout, RedisConfig.redisKickUnavailable,
    RedisConfig.redisPeriodicRefreshInterval, RedisConfig.redisDebounceWindow,
    RedisConfig.redisRegularInitSize, RedisConfig.redisRegularMinSize, RedisConfig.redisRegularMaxSize,
    RedisConfig.redisRegularBorrowTimeout, RedisConfig.redisRegularCommandTimeout,
    RedisConfig.redisRegularCheckOnCreation, RedisConfig.redisRegularCheckOnBorrowing,
    RedisConfig.redisRegularCheckOnReturning,
    RedisConfig.redisBlockingInitSize, RedisConfig.redisBlockingMinSize, RedisConfig.redisBlockingMaxSize,
    RedisConfig.redisBlockingBorrowTimeout, RedisConfig.redisBlockingCommandTimeout,
    RedisConfig.redisBlockingCheckOnCreation, RedisConfig.redisBlockingCheckOnBorrowing,
    RedisConfig.redisBlockingCheckOnReturning
]

private func withCleanConfig(body: () -> Unit): Unit {
    let saved = ArrayList<?String>()
    for (k in allRedisConfigKeys) {
        saved.add(Config.getString(k))
    }
    for (k in allRedisConfigKeys) {
        Config.remove(k)
    }
    try {
        body()
    } finally {
        for (i in 0..allRedisConfigKeys.size) {
            let k = allRedisConfigKeys[i]
            match (saved[i]) {
                case Some(v) => Config.set([(k, v)])
                case None => Config.remove(k)
            }
        }
    }
}

@Test
public class RedisConfig_test {
    @TestCase
    public func defaultsWhenUnset(): Unit {
        withCleanConfig({ =>
            @Assert("single", RedisConfig.mode)
            let hosts = RedisConfig.hosts
            @Assert(1, hosts.size)
            @Assert("127.0.0.1", hosts[0][0])
            @Assert(UInt16(6379), hosts[0][1])
            @Assert(None, RedisConfig.auth)
            @Assert(None, RedisConfig.user)
            @Assert(None, RedisConfig.masterName)
            @Assert(0, RedisConfig.db)
            @Assert(None, RedisConfig.clientName)
            @Assert(3 * Duration.second, RedisConfig.connectTimeout)
            @Assert(false, RedisConfig.kickUnavailable)
            @Assert(30 * Duration.second, RedisConfig.periodicRefreshInterval)
            @Assert(1 * Duration.second, RedisConfig.debounceWindow)

            @Assert(5, RedisConfig.regularInitSize)
            @Assert(5, RedisConfig.regularMinSize)
            @Assert(64, RedisConfig.regularMaxSize)
            @Assert(Duration.Max, RedisConfig.regularBorrowTimeout)
            @Assert(Some(30 * Duration.second), RedisConfig.regularCommandTimeout)
            @Assert(false, RedisConfig.regularCheckOnCreation)
            @Assert(true, RedisConfig.regularCheckOnBorrowing)
            @Assert(false, RedisConfig.regularCheckOnReturning)

            @Assert(0, RedisConfig.blockingInitSize)
            @Assert(0, RedisConfig.blockingMinSize)
            @Assert(4, RedisConfig.blockingMaxSize)
            @Assert(100 * Duration.millisecond, RedisConfig.blockingBorrowTimeout)
            @Assert(Some(30 * Duration.second), RedisConfig.blockingCommandTimeout)
            @Assert(false, RedisConfig.blockingCheckOnCreation)
            @Assert(true, RedisConfig.blockingCheckOnBorrowing)
            @Assert(true, RedisConfig.blockingCheckOnReturning)
        })
    }

    @TestCase
    public func customPoolValuesAreParsed(): Unit {
        withCleanConfig({ =>
            Config.set([
                (RedisConfig.redisRegularInitSize, "6"),
                (RedisConfig.redisRegularMinSize, "7"),
                (RedisConfig.redisRegularMaxSize, "32"),
                (RedisConfig.redisRegularBorrowTimeout, "5s"),
                (RedisConfig.redisRegularCommandTimeout, "7s"),
                (RedisConfig.redisRegularCheckOnCreation, "true"),
                (RedisConfig.redisRegularCheckOnBorrowing, "false"),
                (RedisConfig.redisRegularCheckOnReturning, "true"),
                (RedisConfig.redisBlockingInitSize, "1"),
                (RedisConfig.redisBlockingMinSize, "2"),
                (RedisConfig.redisBlockingMaxSize, "8"),
                (RedisConfig.redisBlockingBorrowTimeout, "250ms"),
                (RedisConfig.redisBlockingCommandTimeout, "9s"),
                (RedisConfig.redisBlockingCheckOnCreation, "1"),
                (RedisConfig.redisBlockingCheckOnBorrowing, "0"),
                (RedisConfig.redisBlockingCheckOnReturning, "false")
            ])
            @Assert(6, RedisConfig.regularInitSize)
            @Assert(7, RedisConfig.regularMinSize)
            @Assert(32, RedisConfig.regularMaxSize)
            @Assert(5 * Duration.second, RedisConfig.regularBorrowTimeout)
            @Assert(Some(7 * Duration.second), RedisConfig.regularCommandTimeout)
            @Assert(true, RedisConfig.regularCheckOnCreation)
            @Assert(false, RedisConfig.regularCheckOnBorrowing)
            @Assert(true, RedisConfig.regularCheckOnReturning)

            @Assert(1, RedisConfig.blockingInitSize)
            @Assert(2, RedisConfig.blockingMinSize)
            @Assert(8, RedisConfig.blockingMaxSize)
            @Assert(250 * Duration.millisecond, RedisConfig.blockingBorrowTimeout)
            @Assert(Some(9 * Duration.second), RedisConfig.blockingCommandTimeout)
            @Assert(true, RedisConfig.blockingCheckOnCreation)
            @Assert(false, RedisConfig.blockingCheckOnBorrowing)
            @Assert(false, RedisConfig.blockingCheckOnReturning)
        })
    }

    @TestCase
    public func durationAndBooleanParsing(): Unit {
        withCleanConfig({ =>
            Config.set([
                (RedisConfig.redisConnectTimeout, "250ms"),
                (RedisConfig.redisPeriodicRefreshInterval, "1m"),
                (RedisConfig.redisDebounceWindow, "0s"),
                (RedisConfig.redisKickUnavailable, " TRUE ")
            ])
            @Assert(250 * Duration.millisecond, RedisConfig.connectTimeout)
            @Assert(1 * Duration.minute, RedisConfig.periodicRefreshInterval)
            @Assert(Duration.Zero, RedisConfig.debounceWindow)
            @Assert(true, RedisConfig.kickUnavailable)

            Config.set([
                (RedisConfig.redisConnectTimeout, "not-a-duration"),
                (RedisConfig.redisPeriodicRefreshInterval, "1s2x"),
                (RedisConfig.redisDebounceWindow, "-5ms"),
                (RedisConfig.redisKickUnavailable, "maybe")
            ])
            @Assert(3 * Duration.second, RedisConfig.connectTimeout)
            @Assert(30 * Duration.second, RedisConfig.periodicRefreshInterval)
            @Assert(1 * Duration.second, RedisConfig.debounceWindow)
            @Assert(false, RedisConfig.kickUnavailable)
        })
    }

    @TestCase
    public func hostsSupportMultipleAddressesAndIpv6(): Unit {
        withCleanConfig({ =>
            Config.set([(RedisConfig.redisHost, "127.0.0.1:6379, [::1]:6380, [2001:db8::1]:6381")])
            let hosts = RedisConfig.hosts
            @Assert(3, hosts.size)
            @Assert("127.0.0.1", hosts[0][0])
            @Assert(UInt16(6379), hosts[0][1])
            @Assert("::1", hosts[1][0])
            @Assert(UInt16(6380), hosts[1][1])
            @Assert("2001:db8::1", hosts[2][0])
            @Assert(UInt16(6381), hosts[2][1])

            Config.set([(RedisConfig.redisHost, " , ")])
            let fallback = RedisConfig.hosts
            @Assert(1, fallback.size)
            @Assert("127.0.0.1", fallback[0][0])
            @Assert(UInt16(6379), fallback[0][1])
        })
    }

    @TestCase
    public func invalidModeThrowsWithKeyAndValue(): Unit {
        withCleanConfig({ =>
            Config.set([(RedisConfig.redisMode, "standalone")])
            var message = ""
            var rejected = false
            try {
                let _mode = RedisConfig.mode
            } catch (e: RedisErrorException) {
                rejected = true
                message = e.message
            }
            @Assert(true, rejected)
            @Assert(true, message.contains("redisMode"))
            @Assert(true, message.contains("standalone"))

            Config.set([(RedisConfig.redisMode, "  Sentinel  ")])
            @Assert("sentinel", RedisConfig.mode)
        })
    }

    @TestCase
    public func invalidHostThrowsWithKeyAndItem(): Unit {
        withCleanConfig({ =>
            Config.set([(RedisConfig.redisHost, "127.0.0.1:6379,127.0.0.1:99999")])
            var message = ""
            var rejected = false
            try {
                let _hosts = RedisConfig.hosts
            } catch (e: RedisErrorException) {
                rejected = true
                message = e.message
            }
            @Assert(true, rejected)
            @Assert(true, message.contains("redisHost"))
            @Assert(true, message.contains("127.0.0.1:99999"))
        })
    }

    @TestCase
    public func emptyOptionalTextIsNone(): Unit {
        withCleanConfig({ =>
            Config.set([
                (RedisConfig.redisAuth, ""),
                (RedisConfig.redisUser, ""),
                (RedisConfig.redisMasterName, ""),
                (RedisConfig.redisClientName, "")
            ])
            @Assert(None, RedisConfig.auth)
            @Assert(None, RedisConfig.user)
            @Assert(None, RedisConfig.masterName)
            @Assert(None, RedisConfig.clientName)

            Config.set([
                (RedisConfig.redisAuth, "secret"),
                (RedisConfig.redisUser, "admin"),
                (RedisConfig.redisMasterName, "mymaster"),
                (RedisConfig.redisClientName, "app")
            ])
            @Assert(Some("secret"), RedisConfig.auth)
            @Assert(Some("admin"), RedisConfig.user)
            @Assert(Some("mymaster"), RedisConfig.masterName)
            @Assert(Some("app"), RedisConfig.clientName)
        })
    }

    @TestCase
    public func invalidScalarValuesFallBackToDefaults(): Unit {
        withCleanConfig({ =>
            Config.set([
                (RedisConfig.redisDb, "-3"),
                (RedisConfig.redisRegularInitSize, "-1"),
                (RedisConfig.redisRegularMinSize, "oops"),
                (RedisConfig.redisRegularMaxSize, "0"),
                (RedisConfig.redisRegularBorrowTimeout, "-2s"),
                (RedisConfig.redisRegularCommandTimeout, "bad"),
                (RedisConfig.redisRegularCheckOnBorrowing, "maybe"),
                (RedisConfig.redisBlockingMinSize, "-1"),
                (RedisConfig.redisBlockingMaxSize, "-5"),
                (RedisConfig.redisBlockingBorrowTimeout, "not-a-duration"),
                (RedisConfig.redisBlockingCommandTimeout, "-1s"),
                (RedisConfig.redisBlockingCheckOnReturning, "nope")
            ])
            @Assert(0, RedisConfig.db)
            @Assert(5, RedisConfig.regularInitSize)
            @Assert(5, RedisConfig.regularMinSize)
            @Assert(64, RedisConfig.regularMaxSize)
            @Assert(Duration.Max, RedisConfig.regularBorrowTimeout)
            @Assert(Some(30 * Duration.second), RedisConfig.regularCommandTimeout)
            @Assert(true, RedisConfig.regularCheckOnBorrowing)
            @Assert(0, RedisConfig.blockingMinSize)
            @Assert(4, RedisConfig.blockingMaxSize)
            @Assert(100 * Duration.millisecond, RedisConfig.blockingBorrowTimeout)
            @Assert(Some(30 * Duration.second), RedisConfig.blockingCommandTimeout)
            @Assert(true, RedisConfig.blockingCheckOnReturning)
        })
    }

    @TestCase
    public func changesTakeEffectImmediately(): Unit {
        withCleanConfig({ =>
            @Assert("single", RedisConfig.mode)
            Config.set([(RedisConfig.redisMode, "cluster")])
            @Assert("cluster", RedisConfig.mode)
            Config.remove(RedisConfig.redisMode)
            @Assert("single", RedisConfig.mode)
        })
    }
}
