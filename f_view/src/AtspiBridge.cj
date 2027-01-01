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
import std.math.*
@When[os == "Linux" && env == "gnu"]
import std.convert.*
@When[os == "Linux" && env == "gnu"]
import std.sync.Mutex
@When[os == "Linux" && env == "gnu"]
import fountain::f_gfx.geom.Rect
@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.runtime.SemanticsNode

@When[os == "Linux" && env == "gnu"]
foreign func dlopen(filename: CPointer<Byte>, flags: Int32): CPointer<Byte>

@When[os == "Linux" && env == "gnu"]
foreign func dlsym(handle: CPointer<Byte>, symbol: CPointer<Byte>): CPointer<Unit>

@When[os == "Linux" && env == "gnu"]
foreign func dlclose(handle: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
func atspiCString(text: String): Array<Byte> {
    let bytes = Array<Byte>(text.size + 1, repeat: 0)
    let src = text.toArray()
    for (i in 0..src.size) {
        bytes[i] = src[i]
    }
    bytes
}

@When[os == "Linux" && env == "gnu"]
unsafe func atspiDlOpenFirst(names: Array<String>): CPointer<Byte> {
    for (n in names) {
        let bytes = atspiCString(n)
        let h = acquireArrayRawData<Byte>(bytes)
        let p = dlopen(h.pointer, 1)
        releaseArrayRawData(h)
        if (!p.isNull()) { return p }
    }
    CPointer<Byte>()
}

@When[os == "Linux" && env == "gnu"]
unsafe func atspiDlSymbol(handle: CPointer<Byte>, name: String): CPointer<Unit> {
    let bytes = atspiCString(name)
    let h = acquireArrayRawData<Byte>(bytes)
    let p = dlsym(handle, h.pointer)
    releaseArrayRawData(h)
    p
}

@When[os == "Linux" && env == "gnu"]
unsafe func atspiPointerToString(p: CPointer<Byte>): String {
    if (p.isNull()) { return "" }
    var len = 0
    while (len < 65536) {
        let ch = CPointer<Byte>(p + len).read()
        if (ch == 0u8) { break }
        len += 1
    }
    let out = Array<Byte>(len, repeat: 0)
    for (i in 0..len) {
        out[i] = CPointer<Byte>(p + i).read()
    }
    String.fromUtf8(out)
}

/** 语义树节点在 AT-SPI 协议中的只读快照。 */
@When[os == "Linux" && env == "gnu"]
class AtspiNodeInfo {
    let id: String
    let role: String
    let label: String
    let value: String
    let enabled: Bool
    let focused: Bool
    let bounds: Rect

    init(id: String, role: String, label: String, value: String, enabled: Bool, focused: Bool, bounds: Rect) {
        this.id = id
        this.role = role
        this.label = label
        this.value = value
        this.enabled = enabled
        this.focused = focused
        this.bounds = bounds
    }
}

@When[os == "Linux" && env == "gnu"]
let gAtspiRootPath: String = "/org/a11y/atspi/accessible/root"

@When[os == "Linux" && env == "gnu"]
func atspiRoleId(role: String): Int64 {
    if (role == "button") { return 42 }
    if (role == "textfield" || role == "textarea") { return 60 }
    if (role == "checkbox") { return 7 }
    if (role == "switch") { return 61 }
    if (role == "slider") { return 50 }
    if (role == "tree") { return 64 }
    if (role == "list") { return 30 }
    if (role == "table") { return 54 }
    if (role == "dialog") { return 15 }
    if (role == "menu") { return 32 }
    if (role == "tooltip") { return 63 }
    if (role == "canvas") { return 6 }
    if (role == "text") { return 28 }
    if (role == "root") { return 73 }
    if (role == "group") { return 38 }
    66
}

@When[os == "Linux" && env == "gnu"]
func atspiRoleName(id: Int64): String {
    if (id == 42) { return "push button" }
    if (id == 60) { return "text" }
    if (id == 7) { return "check box" }
    if (id == 61) { return "toggle button" }
    if (id == 50) { return "slider" }
    if (id == 64) { return "tree" }
    if (id == 30) { return "list" }
    if (id == 54) { return "table" }
    if (id == 15) { return "dialog" }
    if (id == 32) { return "menu" }
    if (id == 63) { return "tool tip" }
    if (id == 6) { return "canvas" }
    if (id == 28) { return "label" }
    if (id == 73) { return "application" }
    if (id == 38) { return "panel" }
    "unknown"
}

@When[os == "Linux" && env == "gnu"]
class AtspiAttr {
    let key: String
    let value: String

    init(key: String, value: String) {
        this.key = key
        this.value = value
    }
}

@When[os == "Linux" && env == "gnu"]
class AtspiArg {
    let isString: Bool
    let str: String
    let intVal: Int64

    init(isString: Bool, str: String, intVal: Int64) {
        this.isString = isString
        this.str = str
        this.intVal = intVal
    }
}

/** Linux AT-SPI D-Bus 桥：经 libdbus-1 动态绑定导出语义树对象、处理 AT-SPI 方法并发送 Announcement 信号。 */
@When[os == "Linux" && env == "gnu"]
public class AtspiBridge {
    let lock = Mutex()
    var libHandle: CPointer<Byte> = CPointer<Byte>()
    var conn: CPointer<Byte> = CPointer<Byte>()
    var connPrivate: Bool = false
    var busAddr: String = ""
    var busName: String = ""
    var connected: Bool = false
    var failReason: String = ""
    var nodes: Array<AtspiNodeInfo> = Array<AtspiNodeInfo>()
    var updateCountValue: Int64 = 0
    var announcementCountValue: Int64 = 0
    var lastAnnouncementValue: String = ""
    var handledCalls: Int64 = 0
    var embedded: Bool = false
    var usedA11yBus: Bool = false
    var lastSendOk: UInt32 = 99

    public init() {}

    public static func isSupported(): Bool {
        unsafe {
            let lib = atspiDlOpenFirst(["libdbus-1.so.3", "libdbus-1.so"])
            if (lib.isNull()) { return false }
            let _ = dlclose(lib)
            true
        }
    }

    public func isConnected(): Bool {
        this.connected
    }

    public func busNameValue(): String {
        this.busName
    }

    /** 桥所用总线的地址；空串表示会话总线（与环境 DBUS_SESSION_BUS_ADDRESS 一致）。 */
    public func connectionAddress(): String {
        this.busAddr
    }

    public func errorText(): String {
        this.failReason
    }

    public func rootPath(): String {
        gAtspiRootPath
    }

    public func nodePath(index: Int64): String {
        "${gAtspiRootPath}/${index}"
    }

    public func updateCount(): Int64 {
        this.updateCountValue
    }

    public func announcementCount(): Int64 {
        this.announcementCountValue
    }

    public func lastAnnouncement(): String {
        this.lastAnnouncementValue
    }

    public func handledCallCount(): Int64 {
        this.handledCalls
    }

    public func lastSendResult(): Int64 {
        Int64(this.lastSendOk)
    }

    public func embeddedToRegistry(): Bool {
        this.embedded
    }

    public func usingAccessibilityBus(): Bool {
        this.usedA11yBus
    }

    unsafe func sym(name: String): CPointer<Unit> {
        atspiDlSymbol(this.libHandle, name)
    }

    unsafe func newErrorBuf(): CPointer<Byte> {
        let raw = LibC.malloc<Byte>(count: 64)
        for (i in 0..64) { CPointer<Byte>(raw + i).write(0u8) }
        raw
    }

    unsafe func freeErrorBuf(ptr: CPointer<Byte>): Unit {
        let errFreePtr = this.sym("dbus_error_free")
        if (!errFreePtr.isNull()) {
            let freeFn = CFunc<(CPointer<Byte>) -> Unit>(errFreePtr)
            freeFn(ptr)
        }
        LibC.free<Byte>(ptr)
    }

    unsafe func errorName(ptr: CPointer<Byte>): String {
        // DBusError 首字段为 const char* name
        let namePtr = CPointer<CPointer<Byte>>(ptr).read()
        atspiPointerToString(namePtr)
    }

    unsafe func readArgs(msg: CPointer<Byte>): Array<AtspiArg> {
        let out = ArrayList<AtspiArg>()
        let iterRaw = LibC.malloc<Int64>(count: 16)
        let it = CPointer<Byte>(iterRaw)
        let initFn = CFunc<(CPointer<Byte>, CPointer<Byte>) -> UInt32>(this.sym("dbus_message_iter_init"))
        let getType = CFunc<(CPointer<Byte>) -> Int32>(this.sym("dbus_message_iter_get_arg_type"))
        let getBasic = CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit>(this.sym("dbus_message_iter_get_basic"))
        let nextFn = CFunc<(CPointer<Byte>) -> UInt32>(this.sym("dbus_message_iter_next"))
        if (initFn(msg, it) != 0u32) {
            let maxArgs = 8
            var count = 0
            while (count < maxArgs) {
                let t = getType(it)
                if (t == 115 || t == 111) {
                    let holder = LibC.malloc<CPointer<Byte>>(count: 1)
                    getBasic(it, CPointer<Byte>(holder))
                    let s = atspiPointerToString(holder.read())
                    LibC.free<CPointer<Byte>>(holder)
                    out.add(AtspiArg(true, s, 0))
                } else if (t == 105) {
                    let holder = LibC.malloc<Int32>(count: 1)
                    getBasic(it, CPointer<Byte>(holder))
                    let v = Int64(holder.read())
                    LibC.free<Int32>(holder)
                    out.add(AtspiArg(false, "", v))
                } else if (t == 117) {
                    let holder = LibC.malloc<UInt32>(count: 1)
                    getBasic(it, CPointer<Byte>(holder))
                    let v = Int64(holder.read())
                    LibC.free<UInt32>(holder)
                    out.add(AtspiArg(false, "", v))
                } else {
                    break
                }
                count += 1
                if (nextFn(it) == 0u32) { break }
            }
        }
        LibC.free<Int64>(iterRaw)
        out.toArray()
    }

    unsafe func addStringTo(iter: CPointer<Byte>, s: String, typeCode: Int32): Unit {
        let bytes = atspiCString(s)
        let h = acquireArrayRawData<Byte>(bytes)
        let holders = Array<CPointer<Byte>>(1, repeat: h.pointer)
        let hh = acquireArrayRawData<CPointer<Byte>>(holders)
        let fn = CFunc<(CPointer<Byte>, Int32, CPointer<Byte>) -> UInt32>(
            this.sym("dbus_message_iter_append_basic"))
        let _ = fn(iter, typeCode, CPointer<Byte>(hh.pointer))
        releaseArrayRawData(hh)
        releaseArrayRawData(h)
    }

    unsafe func addUInt32To(iter: CPointer<Byte>, v: UInt32): Unit {
        let vals = Array<UInt32>(1, repeat: v)
        let h = acquireArrayRawData<UInt32>(vals)
        let fn = CFunc<(CPointer<Byte>, Int32, CPointer<Byte>) -> UInt32>(
            this.sym("dbus_message_iter_append_basic"))
        let _ = fn(iter, 117, CPointer<Byte>(h.pointer))
        releaseArrayRawData(h)
    }

    unsafe func addInt32To(iter: CPointer<Byte>, v: Int32): Unit {
        let vals = Array<Int32>(1, repeat: v)
        let h = acquireArrayRawData<Int32>(vals)
        let fn = CFunc<(CPointer<Byte>, Int32, CPointer<Byte>) -> UInt32>(
            this.sym("dbus_message_iter_append_basic"))
        let _ = fn(iter, 105, CPointer<Byte>(h.pointer))
        releaseArrayRawData(h)
    }

    unsafe func openContainerOn(iter: CPointer<Byte>, typ: Int32, sig: String): CPointer<Byte> {
        let subRaw = LibC.malloc<Int64>(count: 16)
        let sub = CPointer<Byte>(subRaw)
        let fn = CFunc<(CPointer<Byte>, Int32, CPointer<Byte>, CPointer<Byte>) -> UInt32>(
            this.sym("dbus_message_iter_open_container"))
        if (sig == "") {
            let _ = fn(iter, typ, CPointer<Byte>(), sub)
        } else {
            let bytes = atspiCString(sig)
            let h = acquireArrayRawData<Byte>(bytes)
            let _ = fn(iter, typ, h.pointer, sub)
            releaseArrayRawData(h)
        }
        sub
    }

    unsafe func closeContainerOn(iter: CPointer<Byte>, sub: CPointer<Byte>): Unit {
        let fn = CFunc<(CPointer<Byte>, CPointer<Byte>) -> UInt32>(
            this.sym("dbus_message_iter_close_container"))
        let _ = fn(iter, sub)
        LibC.free<Int64>(CPointer<Int64>(sub))
    }

    unsafe func sendMessage(msg: CPointer<Byte>): Unit {
        let send = CFunc<(CPointer<Byte>, CPointer<Byte>, CPointer<Byte>) -> UInt32>(this.sym("dbus_connection_send"))
        let flush = CFunc<(CPointer<Byte>) -> Unit>(this.sym("dbus_connection_flush"))
        this.lastSendOk = send(this.conn, msg, CPointer<Byte>())
        flush(this.conn)
    }

    unsafe func unrefMessage(msg: CPointer<Byte>): Unit {
        let unref = CFunc<(CPointer<Byte>) -> Unit>(this.sym("dbus_message_unref"))
        unref(msg)
    }

    unsafe func newReturnFor(call: CPointer<Byte>): CPointer<Byte> {
        let fn = CFunc<(CPointer<Byte>) -> CPointer<Byte>>(this.sym("dbus_message_new_method_return"))
        fn(call)
    }

    unsafe func replyIter(reply: CPointer<Byte>): CPointer<Byte> {
        let raw = LibC.malloc<Int64>(count: 16)
        let it = CPointer<Byte>(raw)
        let initAppend = CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit>(
            this.sym("dbus_message_iter_init_append"))
        initAppend(reply, it)
        it
    }

    unsafe func commitReply(reply: CPointer<Byte>, it: CPointer<Byte>): Unit {
        LibC.free<Int64>(CPointer<Int64>(it))
        this.sendMessage(reply)
        this.unrefMessage(reply)
    }

    unsafe func sendEmpty(call: CPointer<Byte>): Unit {
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        this.sendMessage(reply)
        this.unrefMessage(reply)
    }

    unsafe func sendError(call: CPointer<Byte>, name: String, message: String): Unit {
        let newErr = CFunc<(CPointer<Byte>, CPointer<Byte>, CPointer<Byte>) -> CPointer<Byte>>(
            this.sym("dbus_message_new_error"))
        let nB = atspiCString(name)
        let mB = atspiCString(message)
        let nH = acquireArrayRawData<Byte>(nB)
        let mH = acquireArrayRawData<Byte>(mB)
        let reply = newErr(call, nH.pointer, mH.pointer)
        releaseArrayRawData(mH)
        releaseArrayRawData(nH)
        if (!reply.isNull()) {
            this.sendMessage(reply)
            this.unrefMessage(reply)
        }
    }

    unsafe func sendStringReply(call: CPointer<Byte>, value: String): Unit {
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        let it = this.replyIter(reply)
        this.addStringTo(it, value, 115)
        this.commitReply(reply, it)
    }

    unsafe func sendUInt32Reply(call: CPointer<Byte>, value: UInt32): Unit {
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        let it = this.replyIter(reply)
        this.addUInt32To(it, value)
        this.commitReply(reply, it)
    }

    unsafe func sendInt32Reply(call: CPointer<Byte>, value: Int32): Unit {
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        let it = this.replyIter(reply)
        this.addInt32To(it, value)
        this.commitReply(reply, it)
    }

    unsafe func appendStructAddress(it: CPointer<Byte>, name: String, path: String): Unit {
        let st = this.openContainerOn(it, 114, "")
        this.addStringTo(st, name, 115)
        this.addStringTo(st, path, 111)
        this.closeContainerOn(it, st)
    }

    unsafe func appendStringArray(it: CPointer<Byte>, items: Array<String>): Unit {
        let arr = this.openContainerOn(it, 97, "s")
        for (s in items) { this.addStringTo(arr, s, 115) }
        this.closeContainerOn(it, arr)
    }

    unsafe func appendStateArray(it: CPointer<Byte>, word0: UInt32, word1: UInt32): Unit {
        let arr = this.openContainerOn(it, 97, "u")
        this.addUInt32To(arr, word0)
        this.addUInt32To(arr, word1)
        this.closeContainerOn(it, arr)
    }

    unsafe func appendExtentsReply(call: CPointer<Byte>, x: Int32, y: Int32, w: Int32, h: Int32): Unit {
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        let it = this.replyIter(reply)
        let st = this.openContainerOn(it, 114, "")
        this.addInt32To(st, x)
        this.addInt32To(st, y)
        this.addInt32To(st, w)
        this.addInt32To(st, h)
        this.closeContainerOn(it, st)
        this.commitReply(reply, it)
    }

    func roleOf(target: Int64): String {
        if (target < 0) { return "root" }
        if (target >= this.nodes.size) { return "unknown" }
        this.nodes[target].role
    }

    func nameOf(target: Int64): String {
        if (target < 0) { return "fountain" }
        if (target >= this.nodes.size) { return "" }
        let n = this.nodes[target]
        if (n.label != "") { return n.label }
        n.value
    }

    func descriptionOf(target: Int64): String {
        if (target < 0) { return "fountain application" }
        if (target >= this.nodes.size) { return "" }
        this.nodes[target].value
    }

    func childCountOf(target: Int64): Int64 {
        if (target < 0) { return this.nodes.size }
        0
    }

    func interfacesOf(target: Int64): Array<String> {
        if (target < 0) {
            ["org.a11y.atspi.Accessible", "org.a11y.atspi.Application"]
        } else {
            ["org.a11y.atspi.Accessible", "org.a11y.atspi.Component"]
        }
    }

    func statesOf(target: Int64): (UInt32, UInt32) {
        let sensitive: UInt32 = 1u32 << 21
        let showing: UInt32 = 1u32 << 22
        let visible: UInt32 = 1u32 << 27
        if (target < 0) {
            return (sensitive | showing | visible, 0u32)
        }
        if (target >= this.nodes.size) { return (0u32, 0u32) }
        let n = this.nodes[target]
        var w0: UInt32 = showing | visible
        if (n.enabled) { w0 = w0 | sensitive }
        if (n.focused) { w0 = w0 | (1u32 << 9) | (1u32 << 8) | (1u32 << 19) }
        var w1: UInt32 = 0u32
        if (n.role == "textfield" || n.role == "textarea") { w1 = 1u32 << 3 }
        (w0, w1)
    }

    func attributesOf(target: Int64): Array<AtspiAttr> {
        let out = ArrayList<AtspiAttr>()
        out.add(AtspiAttr("toolkit", "fountain"))
        out.add(AtspiAttr("role", this.roleOf(target)))
        if (target >= 0 && target < this.nodes.size) {
            out.add(AtspiAttr("id", this.nodes[target].id))
        }
        out.toArray()
    }

    unsafe func appendPropertyValue(it: CPointer<Byte>, target: Int64, propName: String): Unit {
        if (propName == "Name") {
            this.addStringTo(it, this.nameOf(target), 115)
        } else if (propName == "Description") {
            this.addStringTo(it, this.descriptionOf(target), 115)
        } else if (propName == "ChildCount") {
            this.addInt32To(it, Int32(this.childCountOf(target)))
        } else if (propName == "Role") {
            this.addUInt32To(it, UInt32(atspiRoleId(this.roleOf(target))))
        } else if (propName == "Interfaces") {
            this.appendStringArray(it, this.interfacesOf(target))
        } else if (propName == "States") {
            let st = this.statesOf(target)
            this.appendStateArray(it, st[0], st[1])
        }
    }

    func propertySignature(propName: String): String {
        if (propName == "Name" || propName == "Description") { return "s" }
        if (propName == "ChildCount") { return "i" }
        if (propName == "Role") { return "u" }
        if (propName == "Interfaces") { return "as" }
        if (propName == "States") { return "au" }
        ""
    }

    unsafe func sendPropertyGet(call: CPointer<Byte>, target: Int64, propName: String): Unit {
        let sig = this.propertySignature(propName)
        if (sig == "") {
            this.sendError(call, "org.freedesktop.DBus.Error.InvalidArgs", "unknown property: ${propName}")
            return
        }
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        let it = this.replyIter(reply)
        let variant = this.openContainerOn(it, 118, sig)
        this.appendPropertyValue(variant, target, propName)
        this.closeContainerOn(it, variant)
        this.commitReply(reply, it)
    }

    unsafe func sendPropertyGetAll(call: CPointer<Byte>, target: Int64): Unit {
        let props = ["Name", "Description", "ChildCount", "Role", "Interfaces", "States"]
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        let it = this.replyIter(reply)
        let dict = this.openContainerOn(it, 97, "{sv}")
        for (propName in props) {
            let entry = this.openContainerOn(dict, 101, "")
            this.addStringTo(entry, propName, 115)
            let variant = this.openContainerOn(entry, 118, this.propertySignature(propName))
            this.appendPropertyValue(variant, target, propName)
            this.closeContainerOn(entry, variant)
            this.closeContainerOn(dict, entry)
        }
        this.closeContainerOn(it, dict)
        this.commitReply(reply, it)
    }

    unsafe func sendChildrenReply(call: CPointer<Byte>, target: Int64): Unit {
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        let it = this.replyIter(reply)
        let arr = this.openContainerOn(it, 97, "(so)")
        if (target < 0) {
            for (i in 0..this.nodes.size) {
                this.appendStructAddress(arr, this.busName, this.nodePath(i))
            }
        }
        this.closeContainerOn(it, arr)
        this.commitReply(reply, it)
    }

    unsafe func sendChildAtIndexReply(call: CPointer<Byte>, target: Int64, index: Int64): Unit {
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        let it = this.replyIter(reply)
        if (target < 0 && index >= 0 && index < this.nodes.size) {
            this.appendStructAddress(it, this.busName, this.nodePath(index))
        } else {
            this.appendStructAddress(it, "", "/")
        }
        this.commitReply(reply, it)
    }

    unsafe func sendParentReply(call: CPointer<Byte>, target: Int64): Unit {
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        let it = this.replyIter(reply)
        if (target < 0) {
            this.appendStructAddress(it, "", "/")
        } else {
            this.appendStructAddress(it, this.busName, gAtspiRootPath)
        }
        this.commitReply(reply, it)
    }

    unsafe func sendAttributesReply(call: CPointer<Byte>, target: Int64): Unit {
        let reply = this.newReturnFor(call)
        if (reply.isNull()) { return }
        let it = this.replyIter(reply)
        let dict = this.openContainerOn(it, 97, "{ss}")
        for (attr in this.attributesOf(target)) {
            let entry = this.openContainerOn(dict, 101, "")
            this.addStringTo(entry, attr.key, 115)
            this.addStringTo(entry, attr.value, 115)
            this.closeContainerOn(dict, entry)
        }
        this.closeContainerOn(it, dict)
        this.commitReply(reply, it)
    }

    unsafe func introspectXml(): String {
        "<?xml version=\"1.0\"?><node>" +
            "<interface name=\"org.a11y.atspi.Accessible\">" +
            "<method name=\"GetChildAtIndex\"><arg type=\"i\" direction=\"in\"/><arg type=\"(so)\" direction=\"out\"/></method>" +
            "<method name=\"GetChildren\"><arg type=\"a(so)\" direction=\"out\"/></method>" +
            "<method name=\"GetName\"><arg type=\"s\" direction=\"out\"/></method>" +
            "<method name=\"GetParent\"><arg type=\"(so)\" direction=\"out\"/></method>" +
            "<method name=\"GetRole\"><arg type=\"u\" direction=\"out\"/></method>" +
            "<method name=\"GetRoleName\"><arg type=\"s\" direction=\"out\"/></method>" +
            "<method name=\"GetState\"><arg type=\"au\" direction=\"out\"/></method>" +
            "<method name=\"GetInterfaces\"><arg type=\"as\" direction=\"out\"/></method>" +
            "<method name=\"GetAttributes\"><arg type=\"a{ss}\" direction=\"out\"/></method>" +
            "<method name=\"GetChildCount\"><arg type=\"i\" direction=\"out\"/></method>" +
            "<property name=\"Name\" type=\"s\" access=\"read\"/>" +
            "<property name=\"Description\" type=\"s\" access=\"read\"/>" +
            "<property name=\"ChildCount\" type=\"i\" access=\"read\"/>" +
            "<property name=\"Role\" type=\"u\" access=\"read\"/>" +
            "<property name=\"Interfaces\" type=\"as\" access=\"read\"/>" +
            "<property name=\"States\" type=\"au\" access=\"read\"/>" +
            "</interface>" +
            "<interface name=\"org.a11y.atspi.Component\">" +
            "<method name=\"GetExtents\"><arg type=\"u\" direction=\"in\"/><arg type=\"(iiii)\" direction=\"out\"/></method>" +
            "</interface>" +
            "<interface name=\"org.freedesktop.DBus.Properties\">" +
            "<method name=\"Get\"><arg type=\"s\" direction=\"in\"/><arg type=\"s\" direction=\"in\"/><arg type=\"v\" direction=\"out\"/></method>" +
            "<method name=\"GetAll\"><arg type=\"s\" direction=\"in\"/><arg type=\"a{sv}\" direction=\"out\"/></method>" +
            "</interface>" +
            "<interface name=\"org.freedesktop.DBus.Peer\"><method name=\"Ping\"/></interface>" +
            "<interface name=\"org.freedesktop.DBus.Introspectable\"><method name=\"Introspect\"><arg type=\"s\" direction=\"out\"/></method></interface>" +
            "</node>"
    }

    unsafe func handleMessageLocked(conn: CPointer<Byte>, msg: CPointer<Byte>): Int32 {
        let typeFn = CFunc<(CPointer<Byte>) -> Int32>(this.sym("dbus_message_get_type"))
        if (typeFn(msg) != 1) { return 1 }
        let getPath = CFunc<(CPointer<Byte>) -> CPointer<Byte>>(this.sym("dbus_message_get_path"))
        let getIface = CFunc<(CPointer<Byte>) -> CPointer<Byte>>(this.sym("dbus_message_get_interface"))
        let getMember = CFunc<(CPointer<Byte>) -> CPointer<Byte>>(this.sym("dbus_message_get_member"))
        let path = atspiPointerToString(getPath(msg))
        if (path != gAtspiRootPath) {
            if (!path.startsWith(gAtspiRootPath + "/")) { return 1 }
            let suffix = path[(gAtspiRootPath.size + 1)..path.size]
            var idx: Int64 = -1
            try { idx = Int64.parse(suffix) } catch (e: Exception) { idx = -1 }
            if (idx < 0) { return 1 }
            return this.dispatch(conn, msg, idx, atspiPointerToString(getIface(msg)),
                atspiPointerToString(getMember(msg)))
        }
        return this.dispatch(conn, msg, -1, atspiPointerToString(getIface(msg)), atspiPointerToString(getMember(msg)))
    }

    unsafe func dispatch(conn: CPointer<Byte>, msg: CPointer<Byte>, target: Int64, iface: String,
        member: String): Int32 {
        if (member == "Ping") {
            this.sendEmpty(msg)
            this.handledCalls += 1
            return 0
        }
        if (member == "Introspect") {
            this.sendStringReply(msg, this.introspectXml())
            this.handledCalls += 1
            return 0
        }
        if (iface == "org.freedesktop.DBus.Properties" && member == "Get") {
            let args = this.readArgs(msg)
            if (args.size >= 2 && args[1].isString) {
                this.sendPropertyGet(msg, target, args[1].str)
            } else {
                this.sendError(msg, "org.freedesktop.DBus.Error.InvalidArgs", "expected (ss)")
            }
            this.handledCalls += 1
            return 0
        }
        if (iface == "org.freedesktop.DBus.Properties" && member == "GetAll") {
            this.sendPropertyGetAll(msg, target)
            this.handledCalls += 1
            return 0
        }
        if (iface == "org.freedesktop.DBus.Properties" && member == "Set") {
            // 只读属性：接受但不修改，返回空响应避免注册表报错
            this.sendEmpty(msg)
            this.handledCalls += 1
            return 0
        }
        if (member == "GetChildren") {
            this.sendChildrenReply(msg, target)
            this.handledCalls += 1
            return 0
        }
        if (member == "GetChildAtIndex") {
            let args = this.readArgs(msg)
            var idx: Int64 = -1
            if (args.size >= 1) {
                if (args[0].isString) {
                    try { idx = Int64.parse(args[0].str) } catch (e: Exception) { idx = -1 }
                } else {
                    idx = args[0].intVal
                }
            }
            this.sendChildAtIndexReply(msg, target, idx)
            this.handledCalls += 1
            return 0
        }
        if (member == "GetName") {
            this.sendStringReply(msg, this.nameOf(target))
            this.handledCalls += 1
            return 0
        }
        if (member == "GetDescription") {
            this.sendStringReply(msg, this.descriptionOf(target))
            this.handledCalls += 1
            return 0
        }
        if (member == "GetParent") {
            this.sendParentReply(msg, target)
            this.handledCalls += 1
            return 0
        }
        if (member == "GetRole") {
            this.sendUInt32Reply(msg, UInt32(atspiRoleId(this.roleOf(target))))
            this.handledCalls += 1
            return 0
        }
        if (member == "GetRoleName") {
            this.sendStringReply(msg, atspiRoleName(atspiRoleId(this.roleOf(target))))
            this.handledCalls += 1
            return 0
        }
        if (member == "GetState") {
            let st = this.statesOf(target)
            let reply = this.newReturnFor(msg)
            if (!reply.isNull()) {
                let it = this.replyIter(reply)
                this.appendStateArray(it, st[0], st[1])
                this.commitReply(reply, it)
            }
            this.handledCalls += 1
            return 0
        }
        if (member == "GetInterfaces") {
            let reply = this.newReturnFor(msg)
            if (!reply.isNull()) {
                let it = this.replyIter(reply)
                this.appendStringArray(it, this.interfacesOf(target))
                this.commitReply(reply, it)
            }
            this.handledCalls += 1
            return 0
        }
        if (member == "GetAttributes") {
            this.sendAttributesReply(msg, target)
            this.handledCalls += 1
            return 0
        }
        if (member == "GetChildCount") {
            this.sendInt32Reply(msg, Int32(this.childCountOf(target)))
            this.handledCalls += 1
            return 0
        }
        if (member == "GetExtents") {
            if (target >= 0 && target < this.nodes.size) {
                let b = this.nodes[target].bounds
                this.appendExtentsReply(msg, Int32(round(b.x)), Int32(round(b.y)), Int32(round(b.width)),
                    Int32(round(b.height)))
            } else {
                this.appendExtentsReply(msg, 0, 0, 0, 0)
            }
            this.handledCalls += 1
            return 0
        }
        this.sendError(msg, "org.freedesktop.DBus.Error.UnknownMethod", "unsupported member: ${member}")
        0
    }

    public func connect(): Bool {
        this.lock.lock()
        if (this.connected) {
            this.lock.unlock()
            return true
        }
        let ok = unsafe { this.connectLocked() }
        this.lock.unlock()
        ok
    }

    unsafe func connectLocked(): Bool {
        if (!this.libHandle.isNull()) { return false }
        this.libHandle = atspiDlOpenFirst(["libdbus-1.so.3", "libdbus-1.so"])
        if (this.libHandle.isNull()) {
            this.failReason = "libdbus-1 不可用"
            return false
        }
        let required = ["dbus_bus_get", "dbus_connection_send_with_reply_and_block", "dbus_message_new_method_call",
            "dbus_message_new_method_return", "dbus_message_iter_init_append", "dbus_connection_read_write",
            "dbus_connection_pop_message"]
        for (name in required) {
            if (this.sym(name).isNull()) {
                this.failReason = "libdbus-1 缺少符号：${name}"
                return false
            }
        }
        let busGet = CFunc<(Int32, CPointer<Byte>) -> CPointer<Byte>>(this.sym("dbus_bus_get"))
        let err = this.newErrorBuf()
        let session = busGet(0, err)
        if (session.isNull()) {
            let en = this.errorName(err)
            this.freeErrorBuf(err)
            this.failReason = "会话总线不可用：${en}"
            return false
        }
        this.freeErrorBuf(err)
        var chosen = session
        // 尝试通过 org.a11y.Bus.GetAddress 切换到无障碍总线
        let getTypeFn = CFunc<(CPointer<Byte>) -> Int32>(this.sym("dbus_message_get_type"))
        let addrReply = this.callBlockingWith(session, "org.a11y.Bus", "/org/a11y/bus", "org.a11y.Bus",
            "GetAddress", 1500)
        if (!addrReply.isNull()) {
            let isReturn = getTypeFn(addrReply) == 2
            let args = this.readArgs(addrReply)
            this.unrefMessage(addrReply)
            if (isReturn && args.size >= 1 && args[0].isString && args[0].str != "") {
                let addr = args[0].str
                let openPrivate = CFunc<(CPointer<Byte>, CPointer<Byte>) -> CPointer<Byte>>(
                    this.sym("dbus_connection_open_private"))
                let aErr = this.newErrorBuf()
                let aB = atspiCString(addr)
                let aH = acquireArrayRawData<Byte>(aB)
                let a11yConn = openPrivate(aH.pointer, aErr)
                releaseArrayRawData(aH)
                this.freeErrorBuf(aErr)
                if (!a11yConn.isNull()) {
                    let regErr = this.newErrorBuf()
                    let register = CFunc<(CPointer<Byte>, CPointer<Byte>) -> UInt32>(this.sym("dbus_bus_register"))
                    let regOk = register(a11yConn, regErr) != 0u32
                    this.freeErrorBuf(regErr)
                    if (regOk) {
                        this.unrefConnection(session, false)
                        chosen = a11yConn
                        this.usedA11yBus = true
                        this.busAddr = addr
                        this.connPrivate = true
                    } else {
                        this.unrefConnection(a11yConn, true)
                    }
                }
            }
        }
        this.conn = chosen
        let getName = CFunc<(CPointer<Byte>) -> CPointer<Byte>>(this.sym("dbus_bus_get_unique_name"))
        this.busName = atspiPointerToString(getName(chosen))
        // 向 registry 发送 Socket.Embed（失败不致命）
        let embedReq = this.buildEmbedMessage()
        if (!embedReq.isNull()) {
            let eErr = this.newErrorBuf()
            let sendBlocking = CFunc<(CPointer<Byte>, CPointer<Byte>, Int32, CPointer<Byte>) -> CPointer<Byte>>(
                this.sym("dbus_connection_send_with_reply_and_block"))
            let eReply = sendBlocking(chosen, embedReq, 1500, eErr)
            this.freeErrorBuf(eErr)
            if (!eReply.isNull()) {
                this.unrefMessage(eReply)
                this.embedded = true
            }
            this.unrefMessage(embedReq)
        }
        this.connected = true
        true
    }

    unsafe func callBlockingWith(conn: CPointer<Byte>, dest: String, path: String, iface: String, method: String,
        timeoutMs: Int32): CPointer<Byte> {
        let newCall = CFunc<(CPointer<Byte>, CPointer<Byte>, CPointer<Byte>, CPointer<Byte>) -> CPointer<Byte>>(
            this.sym("dbus_message_new_method_call"))
        let dB = atspiCString(dest)
        let pB = atspiCString(path)
        let iB = atspiCString(iface)
        let mB = atspiCString(method)
        let dH = acquireArrayRawData<Byte>(dB)
        let pH = acquireArrayRawData<Byte>(pB)
        let iH = acquireArrayRawData<Byte>(iB)
        let mH = acquireArrayRawData<Byte>(mB)
        let msg = newCall(dH.pointer, pH.pointer, iH.pointer, mH.pointer)
        releaseArrayRawData(mH)
        releaseArrayRawData(iH)
        releaseArrayRawData(pH)
        releaseArrayRawData(dH)
        if (msg.isNull()) { return CPointer<Byte>() }
        let err = this.newErrorBuf()
        let sendBlocking = CFunc<(CPointer<Byte>, CPointer<Byte>, Int32, CPointer<Byte>) -> CPointer<Byte>>(
            this.sym("dbus_connection_send_with_reply_and_block"))
        let reply = sendBlocking(conn, msg, timeoutMs, err)
        this.freeErrorBuf(err)
        this.unrefMessage(msg)
        reply
    }

    unsafe func buildEmbedMessage(): CPointer<Byte> {
        let newCall = CFunc<(CPointer<Byte>, CPointer<Byte>, CPointer<Byte>, CPointer<Byte>) -> CPointer<Byte>>(
            this.sym("dbus_message_new_method_call"))
        let dB = atspiCString("org.a11y.atspi.Registry")
        let pB = atspiCString(gAtspiRootPath)
        let iB = atspiCString("org.a11y.atspi.Socket")
        let mB = atspiCString("Embed")
        let dH = acquireArrayRawData<Byte>(dB)
        let pH = acquireArrayRawData<Byte>(pB)
        let iH = acquireArrayRawData<Byte>(iB)
        let mH = acquireArrayRawData<Byte>(mB)
        let msg = newCall(dH.pointer, pH.pointer, iH.pointer, mH.pointer)
        releaseArrayRawData(mH)
        releaseArrayRawData(iH)
        releaseArrayRawData(pH)
        releaseArrayRawData(dH)
        if (msg.isNull()) { return msg }
        let it = this.replyIter(msg)
        let st = this.openContainerOn(it, 114, "")
        this.addStringTo(st, this.busName, 115)
        this.addStringTo(st, gAtspiRootPath, 111)
        this.closeContainerOn(it, st)
        LibC.free<Int64>(CPointer<Int64>(it))
        msg
    }

    unsafe func unrefConnection(connection: CPointer<Byte>, isPrivate: Bool): Unit {
        if (connection.isNull()) { return }
        if (isPrivate) {
            let closeRaw = this.sym("dbus_connection_close")
            if (!closeRaw.isNull()) {
                let closeFn = CFunc<(CPointer<Byte>) -> Unit>(closeRaw)
                closeFn(connection)
            }
        }
        let raw = this.sym("dbus_connection_unref")
        if (!raw.isNull()) {
            let unref = CFunc<(CPointer<Byte>) -> Unit>(raw)
            unref(connection)
        }
    }

    public func updateSemantics(nodes: Array<SemanticsNode>): Unit {
        this.lock.lock()
        let list = ArrayList<AtspiNodeInfo>()
        for (n in nodes) {
            list.add(AtspiNodeInfo(n.id, n.role, n.label, n.value, n.enabled, n.focused, n.bounds))
        }
        this.nodes = list.toArray()
        this.updateCountValue += 1
        this.lock.unlock()
    }

    public func announce(text: String): Unit {
        this.lock.lock()
        this.announcementCountValue += 1
        this.lastAnnouncementValue = text
        if (this.connected) {
            unsafe { this.emitAnnouncement(text) }
        }
        this.lock.unlock()
    }

    unsafe func emitAnnouncement(text: String): Unit {
        let newSignal = CFunc<(CPointer<Byte>, CPointer<Byte>, CPointer<Byte>) -> CPointer<Byte>>(
            this.sym("dbus_message_new_signal"))
        let pB = atspiCString(gAtspiRootPath)
        let iB = atspiCString("org.a11y.atspi.Event.Object")
        let mB = atspiCString("Announcement")
        let pH = acquireArrayRawData<Byte>(pB)
        let iH = acquireArrayRawData<Byte>(iB)
        let mH = acquireArrayRawData<Byte>(mB)
        let sig = newSignal(pH.pointer, iH.pointer, mH.pointer)
        releaseArrayRawData(mH)
        releaseArrayRawData(iH)
        releaseArrayRawData(pH)
        if (sig.isNull()) { return }
        let it = this.replyIter(sig)
        this.addStringTo(it, text, 115)
        LibC.free<Int64>(CPointer<Int64>(it))
        this.sendMessage(sig)
        this.unrefMessage(sig)
    }

    /** 驱动 libdbus 读取并分发传入的方法调用（协议级测试与事件循环轮询用）。 */
    public func pump(timeoutMs: Int64): Bool {
        if (!this.connected) { return false }
        this.lock.lock()
        unsafe {
            let readWrite = CFunc<(CPointer<Byte>, Int32) -> UInt32>(this.sym("dbus_connection_read_write"))
            let pop = CFunc<(CPointer<Byte>) -> CPointer<Byte>>(this.sym("dbus_connection_pop_message"))
            let waitMs = if (timeoutMs > 100) { 100 } else { timeoutMs }
            let _ = readWrite(this.conn, Int32(waitMs))
            var guard = 0
            while (guard < 64) {
                let incoming = pop(this.conn)
                if (incoming.isNull()) { break }
                let _ = this.handleMessageLocked(this.conn, incoming)
                this.unrefMessage(incoming)
                guard += 1
            }
        }
        this.lock.unlock()
        true
    }

    public func close(): Unit {
        this.lock.lock()
        if (this.connected) {
            unsafe {
                this.unrefConnection(this.conn, this.connPrivate)
                this.conn = CPointer<Byte>()
            }
        }
        this.connected = false
        this.busName = ""
        this.lock.unlock()
    }
}
