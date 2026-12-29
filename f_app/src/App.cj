/*
Copyright (c) 2025 WuJingrun（吴京润）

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

/**
 * App不会发生传参赋值，用命令行参数实例化后只调用boot函数。所以用struct比较合适，不会占用堆空间。
 */
public struct App {
    // SubCommand 由 static init 注册为单例，App 的 dynamic/name 通过静态配置传给 RunCommand。
    internal static var dynamicLibraries = true
    internal static var applicationName = ''

    public App(private let args: Array<String>,
               private let appHomeIsWorkingPath!: Bool = true,
               private let dynamic!: Bool = true,
               private let name!: String = '') {
        App.dynamicLibraries = dynamic
        App.applicationName = name
    }

    public func boot(): Int64 {
        SubCommandMediator.exec(args[0], args[1 ..])
    }
    public static func start(args: Array<String>): Int64 {
        let newargs = Array<String>(args.size + 1, repeat: '')
        newargs[0] = 'run'
        args.copyTo(newargs, 0, 1, args.size)
        App(newargs).boot()
    }
}
