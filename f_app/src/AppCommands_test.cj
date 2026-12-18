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
package fountain::f_app

import std.unittest.*
import std.unittest.testmacro.*

/**
 * 内置子命令改为 SubCommand 后，全部经 SubCommandMediator 分发。
 *
 * 对会阻塞/启动进程/调用 cjpm 的命令，用「父路径是普通文件」让它在
 * confirmTargetPath / confirmBuildArgs 阶段抛 FSException，以证明分发已命中；
 * 未注册时 SubCommandMediator 会走未知命令路径并抛 BootException。
 */
@Test
public class AppCommands_test {
    @TestCase
    public func builtinCommandsAreRegisteredInMediator(): Unit {
        let tmp = Path('target/f_app_cmd_test_tmp')
        removeIfExists(tmp, recursive: true)
        Directory.create(tmp, recursive: true)
        try {
            let safe = [tmp.toString(), tmp.toString()]
            @Assert(returnsZero { SubCommandMediator.exec('help', safe) })
            @Assert(returnsZero { SubCommandMediator.exec('version', safe) })
            @Assert(returnsZero { SubCommandMediator.exec('count', safe) })

            let invalidPid = ['not-a-pid', tmp.toString()]
            @Assert(throwsIllegalArgument { SubCommandMediator.exec('shutdown', invalidPid) })
            @Assert(throwsIllegalArgument { SubCommandMediator.exec('restart', invalidPid) })

            let blocker = tmp.join('blocker')
            try (file = File.create(blocker)) {
                file.write('x'.unsafeBytes())
            }
            let blocked = [blocker.join('child').toString(), tmp.toString()]
            @Assert(throwsFSException { SubCommandMediator.exec('run', blocked) })
            @Assert(throwsFSException { SubCommandMediator.exec('module', blocked) })
            @Assert(throwsFSException { SubCommandMediator.exec('workspace', blocked) })
            @Assert(throwsFSException { SubCommandMediator.exec('cleanUpdate', blocked) })
            @Assert(throwsFSException { SubCommandMediator.exec('build', blocked) })
            @Assert(throwsFSException { SubCommandMediator.exec('test', blocked) })

            // App.boot 仅做中转：内置命令经 SubCommandMediator 同样可用
            @Assert(returnsZero { App(['help']).boot() })
            @Assert(returnsZero { App(['version']).boot() })
        } finally {
            removeIfExists(tmp, recursive: true)
        }
    }

    @TestCase
    public func unknownCommandErrorListsAllBuiltinCommands(): Unit {
        let tmp = Path('target/f_app_cmd_test_tmp_msg')
        removeIfExists(tmp, recursive: true)
        Directory.create(tmp, recursive: true)
        try {
            let message = try {
                SubCommandMediator.exec('no-such-command', [tmp.toString(), tmp.toString()])
                ''
            } catch (e: BootException) {
                e.message
            }
            for (name in ['run', 'shutdown', 'restart', 'module', 'workspace', 'cleanUpdate', 'build', 'test', 'count', 'version', 'help', 'unittest']) {
                @Assert(message.contains(name))
            }
        } finally {
            removeIfExists(tmp, recursive: true)
        }
    }
}

private func returnsZero(action: () -> Int64): Bool {
    try {
        action() == 0
    } catch (_: Exception) {
        false
    }
}

private func throwsIllegalArgument(action: () -> Int64): Bool {
    try {
        action()
        false
    } catch (_: IllegalArgumentException) {
        true
    } catch (_: Exception) {
        false
    }
}

private func throwsFSException(action: () -> Int64): Bool {
    try {
        action()
        false
    } catch (_: FSException) {
        true
    } catch (_: Exception) {
        false
    }
}
