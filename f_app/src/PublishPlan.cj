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

/**
 * 本次发布规划：`toPublish` 为需要打包发布的模块，`skipped` 为中心仓已有且自上一发布版本未变更、本次跳过的模块。
 */
internal class PublishPlan {
    let toPublish = HashSet<String>()
    let skipped = HashSet<String>()
}

/**
 * 在 tags 中按 version 定位发布 tag：优先 `release-x.y.z`，其次 `.alpha`、`.beta`；找不到返回 None。
 */
internal func findReleaseTag(tags: Array<String>, version: String): Option<String> {
    for (candidate in ['release-${version}', 'release-${version}.alpha', 'release-${version}.beta']) {
        if (tags.contains(candidate)) {
            return Some(candidate)
        }
    }
    None<String>
}

/**
 * 该行是否只是版本号声明：`version = "..."`、`cjc-version = "..."` 或 `Version = "..."` 常量。
 */
internal func isVersionOnlyLine(line: String): Bool {
    let text = line.trimAscii()
    Regex(#'^(version|cjc-version)\s*=\s*"[^"]*"$'#).matches(text) ||
        Regex(#'^(public\s+)?(const\s+)?Version(\s*:\s*String)?\s*=\s*"[^"]*"$'#).matches(text)
}

/**
 * `git diff -U0` 输出是否只包含版本号声明行的改动（即没有实质变更）。
 */
internal func isVersionOnlyDiff(diff: String): Bool {
    for (raw in diff.lines()) {
        let line = raw.trimAscii()
        if (line.isEmpty() || line.startsWith('@@') || line.startsWith('diff ') || line.startsWith('index ') ||
            line.startsWith('---') || line.startsWith('+++') || line.startsWith('new file') ||
            line.startsWith('deleted file') || line.startsWith('similarity') || line.startsWith('rename ')) {
            continue
        }
        if (line.startsWith('+') || line.startsWith('-')) {
            if (!isVersionOnlyLine(line[1..])) {
                return false
            }
        }
    }
    true
}

/**
 * 把 `git diff --name-only` 的仓库相对路径映射到所属模块名：
 * - 路径首段是模块目录名（且不是根模块）→ 该模块；
 * - `src/...` 与根目录的 `cjpm.toml` → 根模块（根包 include 为 `src`）；
 * - 其余（docs / skills / CHANGELOG 等）不算任何模块的变更。
 */
internal func modulesOfChangedFiles(files: Array<String>, moduleNames: HashSet<String>, rootModule: String): HashSet<String> {
    let changed = HashSet<String>()
    for (file in files) {
        let parts = file.replace('\\', '/').split('/')
        if (parts.size >= 2) {
            let head = parts[0]
            if (head != rootModule && moduleNames.contains(head)) {
                changed.add(head)
            } else if (head == 'src' && moduleNames.contains(rootModule)) {
                changed.add(rootModule)
            }
        } else if (parts.size == 1 && parts[0] == 'cjpm.toml' && moduleNames.contains(rootModule)) {
            changed.add(rootModule)
        }
    }
    changed
}

/**
 * 规划本次候选集 includes 中哪些模块需要打包发布：
 * - `latestPublished(m)`：中心仓已有 m 时返回其最新已发布版本号，没有返回 None；
 * - `changed(m, lastVersion)`：m 自 lastVersion 发布以来是否有实质变更；
 * - `dependencies`：includes 内每个模块的内部依赖（模块名 → 依赖模块列表）。
 *
 * 候选集均匀入队 q，逐个出队 m（已判定的忽略）：
 * 1. 中心仓没有 m → 打包发布 m；
 * 2. 中心仓已有 m → 自上一发布版本有变更才发布，未变更跳过；
 * 3. 发布 m 时，依赖 m 的模块必须以同一发布版本一起重新发布（级联：即使它们未变更，
 *    也强制发布，并继续级联到它们的依赖方）。
 *
 * 未变更且未被级联的模块不会产生当前发布版本；发布模块的 cjpm.toml 里依赖版本由
 * `resolveDependencyVersions` 给出（本次发布的依赖写当前发布版本，跳过的依赖写它在中心仓的最新已发布版本）。
 */
internal func planPublish(
    includes: HashSet<String>,
    dependencies: HashMap<String, ArrayList<String>>,
    latestPublished: (String) -> Option<String>,
    changed: (String, String) -> Bool
): PublishPlan {
    let dependents = HashMap<String, ArrayList<String>>()
    for ((module, deps) in dependencies) {
        for (dep in deps) {
            if (!includes.contains(dep)) {
                continue
            }
            let list = if (let Some(existing) <- dependents.get(dep)) {
                existing
            } else {
                let created = ArrayList<String>()
                dependents[dep] = created
                created
            }
            list.add(module)
        }
    }
    let plan = PublishPlan()
    let settled = HashSet<String>()
    let required = HashSet<String>()
    let centerCache = HashMap<String, Option<String>>()
    let q = ArrayQueue<String>()
    for (m in includes) {
        q.add(m)
    }
    while (let Some(m) <- q.remove()) {
        if (settled.contains(m) || !includes.contains(m)) {
            continue
        }
        settled.add(m)
        let lastVersion = if (let Some(cached) <- centerCache.get(m)) {
            cached
        } else {
            let queried = latestPublished(m)
            centerCache[m] = queried
            queried
        }
        let toPublish = if (let Some(version) <- lastVersion) {
            required.contains(m) || changed(m, version)
        } else {
            true
        }
        if (!toPublish) {
            plan.skipped.add(m)
            continue
        }
        plan.toPublish.add(m)
        plan.skipped.remove(m)
        // 依赖 m 的模块必须与 m 使用同一发布版本重新发布（级联，未变更也强制发布）
        if (let Some(list) <- dependents.get(m)) {
            for (dependent in list) {
                if (dependent == m || !includes.contains(dependent) || plan.toPublish.contains(dependent)) {
                    continue
                }
                required.add(dependent)
                if (settled.contains(dependent)) {
                    settled.remove(dependent)
                }
                q.add(dependent)
            }
        }
    }
    plan
}

/**
 * 计算本次发布模块 `cjpm.toml` 中每个内部依赖应写入的版本号：
 * - 本次要发布的模块（`toPublish`）→ 当前发布版本 `publishVersion`；
 * - 本次跳过的模块 → 它在中心仓的最新已发布版本（本次不会产生它的新版本）；
 * - 中心仓查不到时回退到 `publishVersion`。
 */
internal func resolveDependencyVersions(
    includes: HashSet<String>,
    toPublish: HashSet<String>,
    latestPublished: (String) -> Option<String>,
    publishVersion: String
): HashMap<String, String> {
    let versions = HashMap<String, String>()
    for (m in includes) {
        let version = if (toPublish.contains(m)) {
            publishVersion
        } else {
            match (latestPublished(m)) {
                case Some(latest) => latest
                case None => publishVersion
            }
        }
        versions[m] = version
    }
    versions
}

/**
 * 取一条依赖声明行应改写成的版本号：从 `key = {path/git = ...}` 的 key 解析模块名
 * （去掉首尾引号与 `organization::` 前缀），在 `versions` 中查找，查不到回退 `fallback`。
 */
internal func dependencyTargetVersion(line: String, versions: HashMap<String, String>, fallback: String): String {
    var dep = line.split('=')[0].trimAscii()
    if (dep.size >= 2 && dep.startsWith('"') && dep.endsWith('"')) {
        dep = dep[1 .. dep.size - 1]
    }
    if (let Some(index) <- dep.indexOf('::')) {
        dep = dep[index + 2 ..]
    }
    versions.get(dep) ?? fallback
}

/** 在 root 下执行 git 命令并取标准输出；命令失败或 git 不可用时返回 None。 */
internal func gitOutput(root: Path, args: Array<String>): Option<String> {
    try {
        let (code, out, _) = executeWithOutput('git', args, workingDirectory: root)
        if (code == 0) {
            Some(String.fromUtf8(out))
        } else {
            None<String>
        }
    } catch (e: Exception) {
        None<String>
    }
}

/** 仓库的全部本地 tag；git 不可用时返回空数组。 */
internal func gitTags(root: Path): Array<String> {
    let tags = ArrayList<String>()
    if (let Some(out) <- gitOutput(root, ['tag'])) {
        for (raw in out.lines()) {
            let tag = raw.trimAscii()
            if (!tag.isEmpty()) {
                tags.add(tag)
            }
        }
    }
    tags.toArray()
}

/**
 * 计算自 baseTag 以来有实质变更的模块集合；git 不可用或 tag 不存在时返回 None。
 * 纯版本号改动（各 cjpm.toml 的 version / cjc-version、FountainVersion.cj 的 Version 常量）不算变更。
 */
internal func gitChangedModules(root: Path, baseTag: String, moduleNames: HashSet<String>, rootModule: String): Option<HashSet<String>> {
    match (gitOutput(root, ['diff', '--name-only', baseTag])) {
        case Some(out) =>
            let files = ArrayList<String>()
            for (raw in out.lines()) {
                let file = raw.trimAscii()
                if (file.isEmpty()) {
                    continue
                }
                let parts = file.replace('\\', '/').split('/')
                let name = parts[parts.size - 1]
                if (name == 'cjpm.toml' || name == 'FountainVersion.cj') {
                    let diff = gitOutput(root, ['diff', '-U0', baseTag, '--', file]) ?? ''
                    if (isVersionOnlyDiff(diff)) {
                        continue
                    }
                }
                files.add(file)
            }
            Some(modulesOfChangedFiles(files.toArray(), moduleNames, rootModule))
        case None => None<HashSet<String>>
    }
}
