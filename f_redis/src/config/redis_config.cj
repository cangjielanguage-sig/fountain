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
import fountain::f_config.Config
import fountain::f_redis.exception.RedisErrorException

/**
 * 配置驱动的 Redis 连接/池配置读取层。
 *
 * 每个属性 `get()` 都直接读取 `fountain::f_config`，不缓存结果；
 * 未配置或非法标量回落默认值，非法 `redisMode` 与 `redisHost` 项抛 `RedisErrorException`。
 */
public class RedisConfig {
    public static const redisMode = "redisMode"
    public static const redisHost = "redisHost"
    public static const redisAuth = "redisAuth"
    public static const redisUser = "redisUser"
    public static const redisMasterName = "redisMasterName"
    public static const redisDb = "redisDb"
    public static const redisClientName = "redisClientName"
    public static const redisConnectTimeout = "redisConnectTimeout"
    public static const redisKickUnavailable = "redisKickUnavailable"
    public static const redisPeriodicRefreshInterval = "redisPeriodicRefreshInterval"
    public static const redisDebounceWindow = "redisDebounceWindow"

    public static const redisRegularInitSize = "redisRegularInitSize"
    public static const redisRegularMinSize = "redisRegularMinSize"
    public static const redisRegularMaxSize = "redisRegularMaxSize"
    public static const redisRegularBorrowTimeout = "redisRegularBorrowTimeout"
    public static const redisRegularCommandTimeout = "redisRegularCommandTimeout"
    public static const redisRegularCheckOnCreation = "redisRegularCheckOnCreation"
    public static const redisRegularCheckOnBorrowing = "redisRegularCheckOnBorrowing"
    public static const redisRegularCheckOnReturning = "redisRegularCheckOnReturning"

    public static const redisBlockingInitSize = "redisBlockingInitSize"
    public static const redisBlockingMinSize = "redisBlockingMinSize"
    public static const redisBlockingMaxSize = "redisBlockingMaxSize"
    public static const redisBlockingBorrowTimeout = "redisBlockingBorrowTimeout"
    public static const redisBlockingCommandTimeout = "redisBlockingCommandTimeout"
    public static const redisBlockingCheckOnCreation = "redisBlockingCheckOnCreation"
    public static const redisBlockingCheckOnBorrowing = "redisBlockingCheckOnBorrowing"
    public static const redisBlockingCheckOnReturning = "redisBlockingCheckOnReturning"

    private static func optionalText(key: String): ?String {
        match (Config.getString(key)) {
            case Some(v) => if (v.trimAscii().isEmpty()) { None } else { Some(v) }
            case None => None
        }
    }

    private static func parseBool(key: String, default: Bool): Bool {
        match (Config.getString(key)) {
            case Some(v) =>
                match (v.trimAscii().toAsciiLower()) {
                    case "true" | "1" => true
                    case "false" | "0" => false
                    case _ => default
                }
            case None => default
        }
    }

    private static func parseDuration(key: String, default: Duration): Duration {
        match (Config.getDuration(key)) {
            case Some(d) => if (d < Duration.Zero) { default } else { d }
            case None => default
        }
    }

    private static func parseOptionalDuration(key: String, default: ?Duration): ?Duration {
        match (Config.getDuration(key)) {
            case Some(d) => if (d < Duration.Zero) { default } else { Some(d) }
            case None => default
        }
    }

    private static func parseNonNegativeCount(key: String, default: Int64): Int64 {
        match (Config.getValue<Int64>(key)) {
            case Some(v) => if (v < 0) { default } else { v }
            case None => default
        }
    }

    private static func parsePositiveCount(key: String, default: Int64): Int64 {
        match (Config.getValue<Int64>(key)) {
            case Some(v) => if (v <= 0) { default } else { v }
            case None => default
        }
    }

    public static prop mode: String {
        get() {
            match (Config.getString(redisMode)) {
                case Some(v) =>
                    let normalized = v.trimAscii().toAsciiLower()
                    match (normalized) {
                        case "single" | "multi" | "sentinel" | "cluster" => normalized
                        case _ => throw RedisErrorException(
                            "invalid redisMode '${v}': expected single|multi|sentinel|cluster")
                    }
                case None => "single"
            }
        }
    }

    public static prop hosts: Array<(String, UInt16)> {
        get() {
            let items = Config.getStringArray(redisHost)
            if (items.size == 0) {
                return [("127.0.0.1", UInt16(6379))]
            }
            let parsed = ArrayList<(String, UInt16)>()
            for (item in items) {
                let text = item.trimAscii()
                if (text.isEmpty()) {
                    continue
                }
                try {
                    parsed.add(parseNodeAddress(text))
                } catch (e: Exception) {
                    throw RedisErrorException("invalid redisHost item '${text}': ${e.message}")
                }
            }
            if (parsed.size == 0) {
                return [("127.0.0.1", UInt16(6379))]
            }
            return parsed.toArray()
        }
    }

    public static prop auth: ?String {
        get() { optionalText(redisAuth) }
    }

    public static prop user: ?String {
        get() { optionalText(redisUser) }
    }

    public static prop masterName: ?String {
        get() { optionalText(redisMasterName) }
    }

    public static prop db: Int64 {
        get() {
            match (Config.getValue<Int64>(redisDb)) {
                case Some(v) => if (v < 0) { 0 } else { v }
                case None => 0
            }
        }
    }

    public static prop clientName: ?String {
        get() { optionalText(redisClientName) }
    }

    public static prop connectTimeout: Duration {
        get() { parseDuration(redisConnectTimeout, 3 * Duration.second) }
    }

    public static prop kickUnavailable: Bool {
        get() { parseBool(redisKickUnavailable, false) }
    }

    public static prop periodicRefreshInterval: Duration {
        get() { parseDuration(redisPeriodicRefreshInterval, 30 * Duration.second) }
    }

    public static prop debounceWindow: Duration {
        get() { parseDuration(redisDebounceWindow, 1 * Duration.second) }
    }

    public static prop regularInitSize: Int64 {
        get() { parseNonNegativeCount(redisRegularInitSize, 5) }
    }

    public static prop regularMinSize: Int64 {
        get() { parseNonNegativeCount(redisRegularMinSize, 5) }
    }

    public static prop regularMaxSize: Int64 {
        get() { parsePositiveCount(redisRegularMaxSize, 64) }
    }

    public static prop regularBorrowTimeout: Duration {
        get() { parseDuration(redisRegularBorrowTimeout, Duration.Max) }
    }

    public static prop regularCommandTimeout: ?Duration {
        get() { parseOptionalDuration(redisRegularCommandTimeout, Some(30 * Duration.second)) }
    }

    public static prop regularCheckOnCreation: Bool {
        get() { parseBool(redisRegularCheckOnCreation, false) }
    }

    public static prop regularCheckOnBorrowing: Bool {
        get() { parseBool(redisRegularCheckOnBorrowing, true) }
    }

    public static prop regularCheckOnReturning: Bool {
        get() { parseBool(redisRegularCheckOnReturning, false) }
    }

    public static prop blockingInitSize: Int64 {
        get() { parseNonNegativeCount(redisBlockingInitSize, 0) }
    }

    public static prop blockingMinSize: Int64 {
        get() { parseNonNegativeCount(redisBlockingMinSize, 0) }
    }

    public static prop blockingMaxSize: Int64 {
        get() { parsePositiveCount(redisBlockingMaxSize, 4) }
    }

    public static prop blockingBorrowTimeout: Duration {
        get() { parseDuration(redisBlockingBorrowTimeout, 100 * Duration.millisecond) }
    }

    public static prop blockingCommandTimeout: ?Duration {
        get() { parseOptionalDuration(redisBlockingCommandTimeout, Some(30 * Duration.second)) }
    }

    public static prop blockingCheckOnCreation: Bool {
        get() { parseBool(redisBlockingCheckOnCreation, false) }
    }

    public static prop blockingCheckOnBorrowing: Bool {
        get() { parseBool(redisBlockingCheckOnBorrowing, true) }
    }

    public static prop blockingCheckOnReturning: Bool {
        get() { parseBool(redisBlockingCheckOnReturning, true) }
    }
}
