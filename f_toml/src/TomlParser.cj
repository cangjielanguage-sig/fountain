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
import std.fs.{File, OpenMode, Path}

internal class TomlBytesInputStream <: InputStream {
    private let data: Array<Byte>
    private var pos: Int64 = 0

    init(data: Array<Byte>) {
        this.data = data
    }

    public func read(buffer: Array<Byte>): Int64 {
        if (this.pos >= this.data.size) {
            return 0
        }
        var count = this.data.size - this.pos
        if (count > buffer.size) {
            count = buffer.size
        }
        this.data.copyTo(buffer, this.pos, 0, count)
        this.pos += count
        count
    }
}

internal class LambdaTomlEventHandler <: TomlEventHandler {
    private let callback: (TomlEvent) -> TomlAction

    init(callback: (TomlEvent) -> TomlAction) {
        this.callback = callback
    }

    public func onStartDocument(): TomlAction {
        this.callback(TomlEvent.StartDocument)
    }

    public func onStartTable(path: TomlKeyPath, kind: TomlTableKind): TomlAction {
        this.callback(TomlEvent.StartTable(path, kind))
    }

    public func onKeyValue(key: TomlKeyPath, value: TomlValue): TomlAction {
        this.callback(TomlEvent.KeyValue(key, value))
    }

    public func onEndTable(path: TomlKeyPath): TomlAction {
        this.callback(TomlEvent.EndTable(path))
    }

    public func onEndDocument(): TomlAction {
        this.callback(TomlEvent.EndDocument)
    }
}

internal func dispatchTomlEvent(handler: TomlEventHandler, event: TomlEvent): TomlAction {
    match (event) {
        case TomlEvent.StartDocument => handler.onStartDocument()
        case TomlEvent.StartTable(path, kind) => handler.onStartTable(path, kind)
        case TomlEvent.KeyValue(key, value) => handler.onKeyValue(key, value)
        case TomlEvent.EndTable(path) => handler.onEndTable(path)
        case TomlEvent.EndDocument => handler.onEndDocument()
    }
}

internal func parseTomlWithHandler(
    input: InputStream,
    handler: TomlEventHandler,
    options: TomlParserOptions
): Unit {
    let parser = TomlPullParser(input, options: options)
    var running = true
    while (running) {
        match (parser.nextEvent()) {
            case Some(event) =>
                let action = dispatchTomlEvent(handler, event)
                if (action == TomlAction.Stop) {
                    running = false
                } else if (action == TomlAction.SkipTable) {
                    match (event) {
                        case TomlEvent.StartTable(_, _) => parser.skipTable()
                        case _ => ()
                    }
                }
            case None => running = false
        }
    }
}

internal func parseTomlToDocument(parser: TomlPullParser): TomlDocument {
    let builder = TomlDomBuilder()
    var running = true
    while (running) {
        match (parser.nextEvent()) {
            case Some(event) => builder.handle(event)
            case None => running = false
        }
    }
    builder.document()
}

public class TomlParser {
    public static func parse(input: InputStream, options!: TomlParserOptions = TomlParserOptions()): TomlDocument {
        let parser = TomlPullParser(input, options: options)
        parseTomlToDocument(parser)
    }

    public static func parse(bytes: Array<Byte>, options!: TomlParserOptions = TomlParserOptions()): TomlDocument {
        let input = TomlBytesInputStream(bytes)
        let parser = TomlPullParser(input, options: options)
        parseTomlToDocument(parser)
    }

    public static func parse(text: String, options!: TomlParserOptions = TomlParserOptions()): TomlDocument {
        let parser = TomlPullParser(text, options: options)
        parseTomlToDocument(parser)
    }

    public static func parse(path: Path, options!: TomlParserOptions = TomlParserOptions()): TomlDocument {
        let file = File(path.toString(), OpenMode.Read)
        try {
            let parser = TomlPullParser(file, options: options)
            parseTomlToDocument(parser)
        } finally {
            file.close()
        }
    }

    public static func parse(
        input: InputStream,
        onEvent: (TomlEvent) -> TomlAction,
        options!: TomlParserOptions = TomlParserOptions()
    ): Unit {
        parseTomlWithHandler(input, LambdaTomlEventHandler(onEvent), options)
    }

    public static func parse(
        input: InputStream,
        handler: TomlEventHandler,
        options!: TomlParserOptions = TomlParserOptions()
    ): Unit {
        parseTomlWithHandler(input, handler, options)
    }
}
