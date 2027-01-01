/*
Copyright (c) 2027 WuJingrun（吴京润）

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
package fountain::f_view

@When[os == "Linux" && env == "gnu"]
import std.collection.ArrayList
@When[os == "Linux" && env == "gnu"]
import std.unittest.*
@When[os == "Linux" && env == "gnu"]
import std.unittest.testmacro.*
@When[os == "Linux" && env == "gnu"]
import std.process.*
@When[os == "Linux" && env == "gnu"]
import std.sync.*
@When[os == "Linux" && env == "gnu"]
import std.time.*
@When[os == "Linux" && env == "gnu"]
import fountain::f_gfx.geom.Rect
@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.runtime.SemanticsNode
@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.layout.*

@When[os == "Linux" && env == "gnu"]
func atspiRunCmd(program: String, args: Array<String>, timeoutMs: Int64): (Int64, String) {
    try {
        let process = launch(program, args, stdIn: ProcessRedirect.Discard, stdOut: ProcessRedirect.Pipe,
            stdErr: ProcessRedirect.Pipe)
        let pending = spawn { => process.waitOutput() }
        let (code, stdout, stderr) = pending.get(timeoutMs * Duration.millisecond)
        return (code, String.fromUtf8(stdout) + String.fromUtf8(stderr))
    } catch (e: Exception) {
        return (-1, "ERR:" + e.message)
    }
}

@When[os == "Linux" && env == "gnu"]
class AtspiFlag {
    let lock = Mutex()
    var value: Int64 = 0

    func get(): Int64 {
        this.lock.lock()
        let v = this.value
        this.lock.unlock()
        v
    }

    func set(v: Int64): Unit {
        this.lock.lock()
        this.value = v
        this.lock.unlock()
    }
}

@When[os == "Linux" && env == "gnu"]
func atspiGdbus(bridge: AtspiBridge, args: Array<String>): String {
    let full = ArrayList<String>()
    full.add("call")
    let addr = bridge.connectionAddress()
    if (addr != "") {
        full.add("--address")
        full.add(addr)
    } else {
        full.add("--session")
    }
    for (a in args) { full.add(a) }
    let flag = AtspiFlag()
    let pumper = spawn { =>
        while (flag.get() == 0) { let _ = bridge.pump(15) }
    }
    let pending = spawn { => atspiRunCmd("gdbus", full.toArray(), 12000) }
    var code: Int64 = -1
    var out = ""
    try {
        let (c, o) = pending.get(15000 * Duration.millisecond)
        code = c
        out = o
    } catch (e: Exception) {
        out = "GET_ERR:" + e.message
    }
    flag.set(1)
    let _ = pumper.get(3000 * Duration.millisecond)
    if (code != 0) {
        return "DIAG code=${code} handled=${bridge.handledCallCount()} addr=${bridge.connectionAddress()} " +
            "a11y=${bridge.usingAccessibilityBus()} bus=${bridge.busNameValue()} out=${out}"
    }
    out
}

@When[os == "Linux" && env == "gnu"]
func atspiMustContain(haystack: String, needle: String): Bool {
    if (haystack.indexOf(needle).isNone()) {
        throw UiException(InvalidArgument, "expected '" + needle + "' in: " + haystack)
    }
    true
}

@When[os == "Linux" && env == "gnu"]
@Test
public class AtspiBridgeTest {
    func makeNodes(): Array<SemanticsNode> {
        [SemanticsNode("btn.logout", "button", "退出", "", true, false, Rect(10.0, 20.0, 80.0, 30.0)),
            SemanticsNode("txt.name", "textfield", "姓名", "张三", true, true, Rect(10.0, 60.0, 120.0, 24.0))]
    }

    @TestCase
    public func atspiBridgeExportsTreeAndAnswersQueries(): Unit {
        if (!AtspiBridge.isSupported()) {
            println("SKIP atspiBridgeExportsTreeAndAnswersQueries: libdbus-1 不可用")
            return
        }
        let bridge = AtspiBridge()
        if (!bridge.connect()) {
            println("SKIP atspiBridgeExportsTreeAndAnswersQueries: ${bridge.errorText()}")
            return
        }
        @Assert(bridge.isConnected())
        let bus = bridge.busNameValue()
        @Assert(bus != "" && bus.startsWith(":"))
        @Assert(bridge.rootPath() == "/org/a11y/atspi/accessible/root")
        bridge.updateSemantics(this.makeNodes())
        @Assert(bridge.updateCount() == 1)
        let node0 = bridge.nodePath(0)
        let node1 = bridge.nodePath(1)

        let children = atspiGdbus(bridge, ["--dest", bus, "--object-path", bridge.rootPath(),
            "--method", "org.a11y.atspi.Accessible.GetChildren"])
        @Assert(atspiMustContain(children, bus))
        @Assert(atspiMustContain(children, "/org/a11y/atspi/accessible/root/0"))
        @Assert(atspiMustContain(children, "/org/a11y/atspi/accessible/root/1"))
        let child1 = atspiGdbus(bridge, ["--dest", bus, "--object-path", bridge.rootPath(),
            "--method", "org.a11y.atspi.Accessible.GetChildAtIndex", "1"])
        @Assert(atspiMustContain(child1, bus))
        @Assert(atspiMustContain(child1, "/org/a11y/atspi/accessible/root/1"))
        let name0 = atspiGdbus(bridge, ["--dest", bus, "--object-path", node0, "--method",
            "org.freedesktop.DBus.Properties.Get", "org.a11y.atspi.Accessible", "Name"])
        @Assert(atspiMustContain(name0, "退出"))
        let name1 = atspiGdbus(bridge, ["--dest", bus, "--object-path", node1, "--method",
            "org.a11y.atspi.Accessible.GetName"])
        @Assert(atspiMustContain(name1, "姓名"))
        let role0 = atspiGdbus(bridge, ["--dest", bus, "--object-path", node0, "--method",
            "org.a11y.atspi.Accessible.GetRoleName"])
        @Assert(atspiMustContain(role0, "push button"))
        let role1 = atspiGdbus(bridge, ["--dest", bus, "--object-path", node1, "--method",
            "org.a11y.atspi.Accessible.GetRoleName"])
        @Assert(atspiMustContain(role1, "text"))
        let childCount0 = atspiGdbus(bridge, ["--dest", bus, "--object-path", node0, "--method",
            "org.a11y.atspi.Accessible.GetChildCount"])
        @Assert(atspiMustContain(childCount0, "0"))
        let rootCount = atspiGdbus(bridge, ["--dest", bus, "--object-path", bridge.rootPath(),
            "--method", "org.freedesktop.DBus.Properties.Get", "org.a11y.atspi.Accessible", "ChildCount"])
        @Assert(atspiMustContain(rootCount, "2"))
        let expectedState: Int64 = (1 << 8) | (1 << 9) | (1 << 19) | (1 << 21) | (1 << 22) | (1 << 27)
        let state1 = atspiGdbus(bridge, ["--dest", bus, "--object-path", node1, "--method",
            "org.a11y.atspi.Accessible.GetState"])
        @Assert(atspiMustContain(state1, "${expectedState}"))
        let expectedState0: Int64 = (1 << 21) | (1 << 22) | (1 << 27)
        let state0 = atspiGdbus(bridge, ["--dest", bus, "--object-path", node0, "--method",
            "org.a11y.atspi.Accessible.GetState"])
        @Assert(atspiMustContain(state0, "${expectedState0}"))
        let extents = atspiGdbus(bridge, ["--dest", bus, "--object-path", node0, "--method",
            "org.a11y.atspi.Component.GetExtents", "0"])
        @Assert(atspiMustContain(extents, "10") && atspiMustContain(extents, "20") &&
            atspiMustContain(extents, "80") && atspiMustContain(extents, "30"))
        let parent1 = atspiGdbus(bridge, ["--dest", bus, "--object-path", node1, "--method",
            "org.a11y.atspi.Accessible.GetParent"])
        @Assert(atspiMustContain(parent1, bus) && atspiMustContain(parent1, bridge.rootPath()))
        let ifaces = atspiGdbus(bridge, ["--dest", bus, "--object-path", node0, "--method",
            "org.a11y.atspi.Accessible.GetInterfaces"])
        @Assert(atspiMustContain(ifaces, "org.a11y.atspi.Component"))
        let attrs = atspiGdbus(bridge, ["--dest", bus, "--object-path", node0, "--method",
            "org.a11y.atspi.Accessible.GetAttributes"])
        @Assert(atspiMustContain(attrs, "toolkit") && atspiMustContain(attrs, "fountain") &&
            atspiMustContain(attrs, "btn.logout"))
        let all = atspiGdbus(bridge, ["--dest", bus, "--object-path", node0, "--method",
            "org.freedesktop.DBus.Properties.GetAll", "org.a11y.atspi.Accessible"])
        @Assert(atspiMustContain(all, "ChildCount") && atspiMustContain(all, "Name") &&
            atspiMustContain(all, "Interfaces"))
        let ping = atspiGdbus(bridge, ["--dest", bus, "--object-path", node0, "--method",
            "org.freedesktop.DBus.Peer.Ping"])
        @Assert(atspiMustContain(ping, "()"))
        let introspect = atspiGdbus(bridge, ["--dest", bus, "--object-path", node0,
            "--method", "org.freedesktop.DBus.Introspectable.Introspect"])
        @Assert(atspiMustContain(introspect, "org.a11y.atspi.Accessible") && atspiMustContain(introspect, "GetExtents"))
        @Assert(bridge.handledCallCount() >= 10)
        bridge.close()
        @Assert(!bridge.isConnected())
    }

    @TestCase
    public func atspiBridgeAnnouncementSignal(): Unit {
        if (!AtspiBridge.isSupported()) {
            println("SKIP atspiBridgeAnnouncementSignal: libdbus-1 不可用")
            return
        }
        let bridge = AtspiBridge()
        if (!bridge.connect()) {
            println("SKIP atspiBridgeAnnouncementSignal: ${bridge.errorText()}")
            return
        }
        let addr = bridge.connectionAddress()
        let args = if (addr != "") {
            ["--address", addr, "type='signal',interface='org.a11y.atspi.Event.Object'"]
        } else {
            ["--session", "type='signal',interface='org.a11y.atspi.Event.Object'"]
        }
        let monitor = launch("dbus-monitor", args, stdIn: ProcessRedirect.Discard, stdOut: ProcessRedirect.Pipe,
            stdErr: ProcessRedirect.Pipe)
        sleep(Duration.millisecond * 400)
        bridge.announce("保存成功")
        sleep(Duration.millisecond * 400)
        monitor.terminate(force: true)
        let (_, stdout, _) = monitor.waitOutput()
        let captured = String.fromUtf8(stdout)
        @Assert(bridge.announcementCount() == 1 && bridge.lastAnnouncement() == "保存成功")
        @Assert(atspiMustContain(captured, "Announcement"))
        @Assert(atspiMustContain(captured, "保存成功"))
        bridge.close()
    }
}
