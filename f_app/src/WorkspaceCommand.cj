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
.replace('[dependencies]', workspaceDependencies(workspaceDependencyVersion, FVersion)) + '''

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

/**
 * workspace 根 cjpm.toml 的 [dependencies] 段：
 * `"fountain::f_base"` 与 `"fountain::f_verdef"` 各取中心仓最新已发布版本；
 * lookup 返回 None（模块未发布或查询失败）时回退到 fallback（fboot 自身版本）。
 */
func workspaceDependencies(lookup: (String) -> Option<String>, fallback: String): String {
    let lines = StringGenerator()
    lines.append('[dependencies]')
    lines.appendUnixNewLine()
    for (module in ['f_base', 'f_verdef']) {
        let version = match (lookup(module)) {
            case Some(v) => v
            case None => fallback
        }
        lines.append('  "fountain::${module}" = "${version}"')
        lines.appendUnixNewLine()
    }
    lines.toString()
}

/**
 * 查询 `fountain::<module>` 在中心仓的最新已发布版本；查不到或查询失败时告警并返回 None，
 * 由 workspaceDependencies 回退到 fboot 自身版本。
 */
func workspaceDependencyVersion(module: String): Option<String> {
    let organization = 'fountain'
    var attempt = 0
    while (attempt < 3) {
        match (fetchLatestPublished(organization, module)) {
            case Some(result) =>
                match (result) {
                    case Some(version) =>
                        println('central repository ${organization}::${module} latest published version: ${version}')
                        return Some(version)
                    case None =>
                        println('warning: ${organization}::${module} has no artifact in central repository; fall back to fboot version ${FVersion}')
                        return None<String>
                }
            case None =>
                attempt++
                if (attempt < 3) {
                    sleep(Duration.second)
                }
        }
    }
    println('warning: failed to query central repository for ${organization}::${module}; fall back to fboot version ${FVersion}')
    None<String>
}
