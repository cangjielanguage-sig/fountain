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

import std.unittest.*
import std.unittest.testmacro.*
import std.collection.ArrayList

internal class OnlyKeyValueHandler <: TomlEventHandler {
    let keys = ArrayList<String>()

    public func onKeyValue(key: TomlKeyPath, value: TomlValue): TomlAction {
        this.keys.add(key.toString())
        TomlAction.Continue
    }
}

internal class RecordingHandler <: TomlEventHandler {
    let events = ArrayList<String>()
    var stopAtKey: ?TomlKeyPath = None
    var skipStandardPath: ?TomlKeyPath = None
    var skipArrayPath: ?TomlKeyPath = None
    var skipArrayRemaining: Int64 = 0

    public func onStartDocument(): TomlAction {
        this.events.add(TomlEvent.StartDocument.toString())
        TomlAction.Continue
    }

    public func onStartTable(path: TomlKeyPath, kind: TomlTableKind): TomlAction {
        this.events.add(TomlEvent.StartTable(path, kind).toString())
        match (kind) {
            case TomlTableKind.Standard =>
                match (this.skipStandardPath) {
                    case Some(target) => if (target == path) {
                        return TomlAction.SkipTable
                    }
                    case None => ()
                }
            case TomlTableKind.ArrayElement =>
                match (this.skipArrayPath) {
                    case Some(target) => if (target == path && this.skipArrayRemaining > 0) {
                        this.skipArrayRemaining--
                        return TomlAction.SkipTable
                    }
                    case None => ()
                }
            case _ => ()
        }
        TomlAction.Continue
    }

    public func onKeyValue(key: TomlKeyPath, value: TomlValue): TomlAction {
        this.events.add(TomlEvent.KeyValue(key, value).toString())
        match (this.stopAtKey) {
            case Some(target) => if (target == key) {
                return TomlAction.Stop
            }
            case None => ()
        }
        TomlAction.Continue
    }

    public func onEndTable(path: TomlKeyPath): TomlAction {
        this.events.add(TomlEvent.EndTable(path).toString())
        TomlAction.Continue
    }

    public func onEndDocument(): TomlAction {
        this.events.add(TomlEvent.EndDocument.toString())
        TomlAction.Continue
    }

    func log(): String {
        joinStrings(this.events.toArray(), sep: "\n")
    }
}

internal func handlerLog(handler: RecordingHandler, text: String): String {
    TomlParser.parse(MemoryInputStream(text), handler)
    handler.log()
}

internal func lambdaLog(text: String, stopAtKey!: ?TomlKeyPath = None): String {
    let events = ArrayList<String>()
    TomlParser.parse(
        MemoryInputStream(text),
        {event: TomlEvent =>
            events.add(event.toString())
            match (event) {
                case TomlEvent.KeyValue(key, _) =>
                    match (stopAtKey) {
                        case Some(target) => if (target == key) {
                            return TomlAction.Stop
                        }
                        case None => ()
                    }
                case _ => ()
            }
            TomlAction.Continue
        }
    )
    joinStrings(events.toArray(), sep: "\n")
}

@Test
public class TomlPushSkip_test {
    @TestCase
    public func actionEqualityAndText(): Unit {
        let values = [TomlAction.Continue, TomlAction.SkipTable, TomlAction.Stop]
        let names = ["Continue", "SkipTable", "Stop"]
        for (i in 0..values.size) {
            @Assert(values[i] == values[i])
            @Assert(values[i].toString() == names[i])
            for (j in 0..values.size) {
                @Assert((values[i] == values[j]) == (i == j))
            }
        }
    }

    @TestCase
    public func handlerDefaultImplAndSingleCallback(): Unit {
        let only = OnlyKeyValueHandler()
        TomlParser.parse(MemoryInputStream("a = 1\n[t]\nb = 2"), only)
        @Assert(joinStrings(only.keys.toArray()) == "a,t.b")

        let events = ArrayList<String>()
        TomlParser.parse(
            MemoryInputStream("a = 1"),
            {event: TomlEvent =>
                events.add(event.toString())
                TomlAction.Continue
            }
        )
        @Assert(joinStrings(events.toArray(), sep: "\n") ==
            "START document\nSTART table [] Root\nVALUE [a] 1\nEND table []\nEND document")
    }

    @TestCase
    public func pullPushLambdaParity(): Unit {
        let text = "root = 1\n[s]\na = \"x\"\n[[items]]\nid = 1\nmeta = { ok = true }\n[[items]]\nid = 2\n"
        let viaPull = eventLogText(text)
        let handler = RecordingHandler()
        let viaHandler = handlerLog(handler, text)
        let viaLambda = lambdaLog(text)
        @Assert(viaPull == viaHandler)
        @Assert(viaPull == viaLambda)
        @Assert(viaPull.contains("VALUE [items.meta] { ok = true }"))
    }

    @TestCase
    public func stopImmediately(): Unit {
        let handler = RecordingHandler()
        handler.stopAtKey = Some(TomlKeyPath(["a"]))
        let log = handlerLog(handler, "a = 1\nb = 2\n[t]\nc = 3\n")
        @Assert(log == "START document\nSTART table [] Root\nVALUE [a] 1")
        @Assert(lambdaLog("a = 1\nb = 2\n", stopAtKey: Some(TomlKeyPath(["a"]))) ==
            "START document\nSTART table [] Root\nVALUE [a] 1")
    }

    @TestCase
    public func skipStandardTableSubtree(): Unit {
        let text = "root = 1\n[a]\nx = 1\n[a.b]\ny = 2\n[c]\nz = 3\n"
        let handler = RecordingHandler()
        handler.skipStandardPath = Some(TomlKeyPath(["a"]))
        let actual = handlerLog(handler, text)
        let expected = [
            "START document",
            "START table [] Root",
            "VALUE [root] 1",
            "START table [a] Standard",
            "END table [a]",
            "START table [c] Standard",
            "VALUE [c.z] 3",
            "END table [c]",
            "END table []",
            "END document"
        ]
        @Assert(actual == joinStrings(expected, sep: "\n"))
    }

    @TestCase
    public func skipArrayTableCurrentElement(): Unit {
        let handler = RecordingHandler()
        handler.skipArrayPath = Some(TomlKeyPath(["a"]))
        handler.skipArrayRemaining = 1
        let actual = handlerLog(handler, "[[a]]\nx = 1\n[[a]]\nx = 2\n")
        let expected = [
            "START document",
            "START table [] Root",
            "START table [a] ArrayElement",
            "END table [a]",
            "START table [a] ArrayElement",
            "VALUE [a.x] 2",
            "END table [a]",
            "END table []",
            "END document"
        ]
        @Assert(actual == joinStrings(expected, sep: "\n"))
    }

    @TestCase
    public func pushSkipMatchesPullSkipAndClose(): Unit {
        let text = "root = 1\n[a]\nx = 1\n[a.b]\ny = 2\n[c]\nz = 3\n"
        let handler = RecordingHandler()
        handler.skipStandardPath = Some(TomlKeyPath(["a"]))
        let viaPush = handlerLog(handler, text)

        let parser = TomlPullParser(MemoryInputStream(text))
        let events = ArrayList<String>()
        var skipped = false
        while (let Some(event) <- parser.nextEvent()) {
            events.add(event.toString())
            match (event) {
                case TomlEvent.StartTable(path, _) =>
                    if (!skipped && path == TomlKeyPath(["a"])) {
                        skipped = true
                        parser.skipTable()
                    }
                case _ => ()
            }
        }
        parser.close()
        @Assert(joinStrings(events.toArray(), sep: "\n") == viaPush)

        let input = TrackingInputStream("a = 1")
        let closing = TomlPullParser(input)
        closing.close()
        @Assert(input.closeCount == 1)
    }

    @TestCase
    public func rootSkipAndIllegalSkip(): Unit {
        let parser = TomlPullParser(MemoryInputStream("a = 1\n[t]\nb = 2\n"))
        @Assert(parser.nextEvent().getOrThrow().toString() == "START document")
        @Assert(parser.nextEvent().getOrThrow().toString() == "START table [] Root")
        parser.skipTable()
        let rest = ArrayList<String>()
        while (let Some(event) <- parser.nextEvent()) {
            rest.add(event.toString())
        }
        @Assert(joinStrings(rest.toArray(), sep: "\n") == "END table []\nEND document")

        let illegalBeforeStart = TomlPullParser(MemoryInputStream("a = 1"))
        @Assert(illegalBeforeStart.nextEvent().getOrThrow().toString() == "START document")
        assertTomlError({=> illegalBeforeStart.skipTable()}, kind: TomlErrorKind.Syntax)

        let illegalAfterKey = TomlPullParser(MemoryInputStream("a = 1"))
        let _first = illegalAfterKey.nextEvent()
        let _root = illegalAfterKey.nextEvent()
        let _key = illegalAfterKey.nextEvent()
        assertTomlError({=> illegalAfterKey.skipTable()}, kind: TomlErrorKind.Syntax)
    }
}
