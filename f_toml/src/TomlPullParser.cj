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

import std.io.InputStream

public class TomlPullParser {
    private let engine: TomlParserEngine

    public init(input: InputStream, options!: TomlParserOptions = TomlParserOptions()) {
        this.engine = TomlParserEngine(input, options: options)
    }

    internal init(text: String, options!: TomlParserOptions) {
        this.engine = TomlParserEngine(text, options: options)
    }

    public func nextEvent(): ?TomlEvent {
        this.engine.nextEvent()
    }

    public func skipTable(): Unit {
        this.engine.skipTable()
    }

    public func close(): Unit {
        this.engine.close()
    }
}
