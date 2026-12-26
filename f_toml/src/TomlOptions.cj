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
package fountain::f_toml

public struct TomlParserOptions {
    public let maxNestingDepth: Int64
    public let maxStringBytes: Int64

    public init(maxNestingDepth!: Int64 = 256, maxStringBytes!: Int64 = 16 * 1024 * 1024) {
        this.maxNestingDepth = maxNestingDepth
        this.maxStringBytes = maxStringBytes
    }
}

public struct TomlWriterOptions {
    public let newline: String
    public let trailingNewline: Bool
    public let spacesAroundEquals: Bool

    public init(newline!: String = "\n", trailingNewline!: Bool = true, spacesAroundEquals!: Bool = true) {
        this.newline = newline
        this.trailingNewline = trailingNewline
        this.spacesAroundEquals = spacesAroundEquals
    }
}
