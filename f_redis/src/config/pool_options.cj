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

import std.time.*

/**
 * 阻塞命令独立连接池的参数值对象。
 *
 * 默认值与既有硬编码完全一致：`0/0/4/100ms/false/true/true`。
 * `commandTimeout = None` 表示继承所属普通连接池的命令超时，保持直接构造池时的现有行为。
 */
public class BlockingPoolOptions {
    public let initSize: Int64
    public let minSize: Int64
    public let maxSize: Int64
    public let borrowTimeout: Duration
    public let commandTimeout: ?Duration
    public let checkOnCreation: Bool
    public let checkOnBorrowing: Bool
    public let checkOnReturning: Bool

    public init(initSize!: Int64 = 0, minSize!: Int64 = 0, maxSize!: Int64 = 4,
                borrowTimeout!: Duration = 100 * Duration.millisecond,
                commandTimeout!: ?Duration = None,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = true) {
        this.initSize = initSize
        this.minSize = minSize
        this.maxSize = maxSize
        this.borrowTimeout = borrowTimeout
        this.commandTimeout = commandTimeout
        this.checkOnCreation = checkOnCreation
        this.checkOnBorrowing = checkOnBorrowing
        this.checkOnReturning = checkOnReturning
    }
}
