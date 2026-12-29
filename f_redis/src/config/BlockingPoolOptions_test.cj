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
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class BlockingPoolOptions_test {
    @TestCase
    public func defaultsMatchLegacyBlockingPool(): Unit {
        let options = BlockingPoolOptions()
        @Assert(0, options.initSize)
        @Assert(0, options.minSize)
        @Assert(4, options.maxSize)
        @Assert(100 * Duration.millisecond, options.borrowTimeout)
        @Assert(None, options.commandTimeout)
        @Assert(false, options.checkOnCreation)
        @Assert(true, options.checkOnBorrowing)
        @Assert(true, options.checkOnReturning)
    }

    @TestCase
    public func explicitValuesAreKept(): Unit {
        let options = BlockingPoolOptions(initSize: 1, minSize: 2, maxSize: 8,
                                          borrowTimeout: 250 * Duration.millisecond,
                                          commandTimeout: Some(5 * Duration.second),
                                          checkOnCreation: true, checkOnBorrowing: false,
                                          checkOnReturning: false)
        @Assert(1, options.initSize)
        @Assert(2, options.minSize)
        @Assert(8, options.maxSize)
        @Assert(250 * Duration.millisecond, options.borrowTimeout)
        @Assert(Some(5 * Duration.second), options.commandTimeout)
        @Assert(true, options.checkOnCreation)
        @Assert(false, options.checkOnBorrowing)
        @Assert(false, options.checkOnReturning)
    }
}
