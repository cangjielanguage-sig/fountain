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

public class WorkspaceCommand <: SubCommand {
    static init(){
        SubCommandMediator.register(WorkspaceCommand())
    }
    private init(){}
    /**
     * 子命令名，即fboot <subcommand>
     */
    public prop command: String {
        get(){
            'workspace'
        }
    }
    /**
     * 执行
     */
    public func exec(args: Array<String>): Int64 {
        let (code, dir) = doInit(args, '--workspace')
        if(code != 0){
            return code
        }
        appendToml(dir)
        code
    }
    private func appendToml(dir: Path): Unit {
        let tomlPath = dir.join('cjpm.toml')
        let content = entireFileText(tomlPath).replace('[workspace]', '''
[workspace]
  version = "1.0.0"'''
)
.replace('compile-option = ""', 'compile-option = "--dy-std -Woff all --experimental --enable-local-mode --mock=off"')
.replace('override-compile-option = ""', 'override-compile-option = "--dy-std -Woff all --experimental --enable-local-mode --mock=off"')
.replace('[dependencies]', '''
[dependencies]
  "fountain::f_base" = "${FVersion}"
  "fountain::f_verdef" = "${FVersion}"
  "fountain::f_version" = "${FVersion}"'''
) + '''

[profile.build]
  incremental = true

[target]
[target.x86_64-unknown-linux-gnu]
  compile-option = "--dy-std -Woff all -ldl"
  override-compile-option = "--dy-std -Woff all -ldl"
[target.x86_64-unknown-linux-gnu.bin-dependencies]
  path-option = ["\${CANGJIE_STDX_DYNAMIC_PATH}", "\${CANGJIE_STDX_PATH}"]
[target.aarch64-unknown-linux-gnu]
  compile-option = "--dy-std -Woff all -ldl"
  override-compile-option = "--dy-std -Woff all -ldl"
[target.aarch64-unknown-linux-gnu.bin-dependencies]
  path-option = ["\${CANGJIE_STDX_DYNAMIC_PATH}", "\${CANGJIE_STDX_PATH}"]
[target.x86_64-w64-mingw32]
  compile-option = "--dy-std -Woff all -lcrypt32"
  override-compile-option = "--dy-std -Woff all -lcrypt32"
[target.x86_64-w64-mingw32.bin-dependencies]
  path-option = ["\${CANGJIE_STDX_DYNAMIC_PATH}", "\${CANGJIE_STDX_PATH}"]
[target.x86_64-apple-darwin]
  compile-option = "--dy-std -Woff all"
  override-compile-option = "--dy-std -Woff all"
[target.x86_64-apple-darwin.bin-dependencies]
  path-option = ["\${CANGJIE_STDX_DYNAMIC_PATH}", "\${CANGJIE_STDX_PATH}"]
[target.aarch64-apple-darwin]
  compile-option = "--dy-std -Woff all"
  override-compile-option = "--dy-std -Woff all"
[target.aarch64-apple-darwin.bin-dependencies]
  path-option = ["\${CANGJIE_STDX_DYNAMIC_PATH}", "\${CANGJIE_STDX_PATH}"]
[target.aarch64-linux-ohos]
  compile-option = "--dy-std -ldl"
  override-compile-option = "--dy-std -ldl"
[target.aarch64-linux-ohos.bin-dependencies]
  path-option = ["\${CANGJIE_STDX_DYNAMIC_PATH}", "\${CANGJIE_STDX_PATH}"]
[target.x86_64-linux-ohos]
  compile-option = "--dy-std -ldl"
  override-compile-option = "--dy-std -ldl"
[target.x86_64-linux-ohos.bin-dependencies]
  path-option = ["\${CANGJIE_STDX_DYNAMIC_PATH}", "\${CANGJIE_STDX_PATH}"]
'''
        File.writeTo(tomlPath, content.unsafeBytes())
        // var path = dir.join('run')
        // Directory.create(path, recursive: true)
        // File.writeTo(path.join('cjpm.toml'), content.unsafeBytes())
        // path = dir.join('test')
        // Directory.create(path, recursive: true)
        // File.writeTo(path.join('cjpm.toml'), content.replace('-O2', '-O0 -g').replace('--lto=full', '').unsafeBytes())
    }
}
