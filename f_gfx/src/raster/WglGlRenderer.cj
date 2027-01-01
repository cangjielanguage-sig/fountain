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
package fountain::f_gfx.raster

@When[os == "Windows"]
import std.math.*
@When[os == "Windows"]
import std.convert.*
@When[os == "Windows"]
import std.sync.Mutex
@When[os == "Windows"]
import fountain::f_gfx.base.*
@When[os == "Windows"]
import fountain::f_gfx.geom.*

@When[os == "Windows"]
foreign func LoadLibraryA(lpLibFileName: CPointer<Byte>): CPointer<Byte>

@When[os == "Windows"]
foreign func GetProcAddress(hModule: CPointer<Byte>, lpProcName: CPointer<Byte>): CPointer<Unit>

@When[os == "Windows"]
foreign func FreeLibrary(hModule: CPointer<Byte>): Int32

@When[os == "Windows"]
func winCString(text: String): Array<Byte> {
    let bytes = Array<Byte>(text.size + 1, repeat: 0)
    let src = text.toArray()
    for (i in 0..src.size) {
        bytes[i] = src[i]
    }
    bytes
}

@When[os == "Windows"]
unsafe func winLoadLibrary(name: String): CPointer<Byte> {
    let bytes = winCString(name)
    let h = acquireArrayRawData<Byte>(bytes)
    let p = LoadLibraryA(h.pointer)
    releaseArrayRawData(h)
    p
}

@When[os == "Windows"]
unsafe func winProcAddress(lib: CPointer<Byte>, name: String): CPointer<Unit> {
    if (lib.isNull()) { return CPointer<Unit>() }
    let bytes = winCString(name)
    let h = acquireArrayRawData<Byte>(bytes)
    let p = GetProcAddress(lib, h.pointer)
    releaseArrayRawData(h)
    p
}

@When[os == "Windows"]
unsafe func winPointerToCString(p: CPointer<Byte>): String {
    if (p.isNull()) { return "" }
    var len = 0
    while (len < 4096) {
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

@When[os == "Windows"]
func winSetU16(arr: Array<Byte>, off: Int64, v: Int64): Unit {
    arr[off] = UInt8(v & 0xFF)
    arr[off + 1] = UInt8((v >> 8) & 0xFF)
}

@When[os == "Windows"]
func winSetU32(arr: Array<Byte>, off: Int64, v: Int64): Unit {
    arr[off] = UInt8(v & 0xFF)
    arr[off + 1] = UInt8((v >> 8) & 0xFF)
    arr[off + 2] = UInt8((v >> 16) & 0xFF)
    arr[off + 3] = UInt8((v >> 24) & 0xFF)
}

/** Windows 原生 OpenGL 后端（WGL 隐藏窗口 + 兼容上下文 + FBO 离屏渲染），与 EGL 实现同语义。 */
@When[os == "Windows"]
public class EglGlesRenderer <: Painter {
    let lock = Mutex()
    var user32Lib: CPointer<Byte> = CPointer<Byte>()
    var gdi32Lib: CPointer<Byte> = CPointer<Byte>()
    var openGlLib: CPointer<Byte> = CPointer<Byte>()
    var hwnd: CPointer<Byte> = CPointer<Byte>()
    var hdc: CPointer<Byte> = CPointer<Byte>()
    var hglrc: CPointer<Byte> = CPointer<Byte>()
    var wglGetProcRaw: CPointer<Unit> = CPointer<Unit>()
    var program: UInt32 = 0
    var locViewport: Int32 = -1
    var locTex: Int32 = -1
    var locOpacity: Int32 = -1
    var initialized: Bool = false
    var failed: Bool = false
    var failureReason: String = ""
    var glVersion: String = ""

    public init() {}

    public static func isAvailable(): Bool {
        unsafe {
            let lib = winLoadLibrary("opengl32.dll")
            if (lib.isNull()) { return false }
            let _ = FreeLibrary(lib)
            true
        }
    }

    public func backendName(): String {
        "opengl-wgl"
    }

    public func versionString(): String {
        this.glVersion
    }

    public func failureText(): String {
        this.failureReason
    }

    unsafe func markFailure(reason: String): Bool {
        this.failed = true
        this.failureReason = reason
        false
    }

    unsafe func glProc(name: String): CPointer<Unit> {
        if (!this.wglGetProcRaw.isNull()) {
            let bytes = winCString(name)
            let h = acquireArrayRawData<Byte>(bytes)
            let wglGet = CFunc<(CPointer<Byte>) -> CPointer<Unit>>(this.wglGetProcRaw)
            let p = wglGet(h.pointer)
            releaseArrayRawData(h)
            if (!p.isNull()) { return p }
        }
        winProcAddress(this.openGlLib, name)
    }

    unsafe func compileShader(shaderType: UInt32, source: String): UInt32 {
        let create = CFunc<(UInt32) -> UInt32>(this.glProc("glCreateShader"))
        let shader = create(shaderType)
        let srcBytes = winCString(source)
        let sh = acquireArrayRawData<Byte>(srcBytes)
        let ptrs = Array<CPointer<Byte>>(1, repeat: sh.pointer)
        let ph = acquireArrayRawData<CPointer<Byte>>(ptrs)
        let shaderSource = CFunc<(UInt32, Int32, CPointer<CPointer<Byte>>, CPointer<Int32>) -> Unit>(
            this.glProc("glShaderSource"))
        shaderSource(shader, 1, ph.pointer, CPointer<Int32>())
        releaseArrayRawData(ph)
        releaseArrayRawData(sh)
        let compile = CFunc<(UInt32) -> Unit>(this.glProc("glCompileShader"))
        compile(shader)
        let getiv = CFunc<(UInt32, UInt32, CPointer<Int32>) -> Unit>(this.glProc("glGetShaderiv"))
        let status = Array<Int32>(1, repeat: 0)
        let st = acquireArrayRawData<Int32>(status)
        getiv(shader, 0x8B81u32, st.pointer)
        releaseArrayRawData(st)
        if (status[0] == 0) {
            let getLog = CFunc<(UInt32, Int32, CPointer<Int32>, CPointer<Byte>) -> Unit>(
                this.glProc("glGetShaderInfoLog"))
            let log = Array<Byte>(1024, repeat: 0)
            let len = Array<Int32>(1, repeat: 0)
            let lh = acquireArrayRawData<Byte>(log)
            let nl = acquireArrayRawData<Int32>(len)
            getLog(shader, 1024, nl.pointer, lh.pointer)
            releaseArrayRawData(nl)
            releaseArrayRawData(lh)
            let n: Int64 = if (len[0] > 0 && len[0] < 1024) { Int64(len[0]) } else { 0 }
            let msg = if (n > 0) { String.fromUtf8(log[0..n]) } else { "" }
            this.failureReason = "OpenGL 着色器编译失败：" + msg
            return 0u32
        }
        shader
    }

    unsafe func ensureInit(): Bool {
        if (this.initialized) { return true }
        if (this.failed) { return false }
        this.user32Lib = winLoadLibrary("user32.dll")
        this.gdi32Lib = winLoadLibrary("gdi32.dll")
        this.openGlLib = winLoadLibrary("opengl32.dll")
        if (this.openGlLib.isNull()) { return this.markFailure("opengl32.dll 不可用") }
        if (this.user32Lib.isNull() || this.gdi32Lib.isNull()) { return this.markFailure("user32/gdi32 不可用") }
        let createWindow = CFunc<(UInt32, CPointer<Byte>, CPointer<Byte>, UInt32, Int32, Int32, Int32, Int32,
            CPointer<Byte>, CPointer<Byte>, CPointer<Byte>, CPointer<Byte>) -> CPointer<Byte>>(
            winProcAddress(this.user32Lib, "CreateWindowExA"))
        let clsBytes = winCString("STATIC")
        let titleBytes = winCString("fountain-wgl")
        let clsH = acquireArrayRawData<Byte>(clsBytes)
        let titleH = acquireArrayRawData<Byte>(titleBytes)
        let hwnd = createWindow(0u32, clsH.pointer, titleH.pointer, 0x00CF0000u32, 0, 0, 1, 1, CPointer<Byte>(),
            CPointer<Byte>(), CPointer<Byte>(), CPointer<Byte>())
        releaseArrayRawData(titleH)
        releaseArrayRawData(clsH)
        if (hwnd.isNull()) { return this.markFailure("CreateWindowExA 失败") }
        this.hwnd = hwnd
        let getDC = CFunc<(CPointer<Byte>) -> CPointer<Byte>>(winProcAddress(this.user32Lib, "GetDC"))
        let hdc = getDC(hwnd)
        if (hdc.isNull()) { return this.markFailure("GetDC 失败") }
        this.hdc = hdc
        let pfd = Array<Byte>(40, repeat: 0)
        winSetU16(pfd, 0, 40)
        winSetU16(pfd, 2, 1)
        // PFD_DRAW_TO_WINDOW(0x4) | PFD_SUPPORT_OPENGL(0x20)
        winSetU32(pfd, 4, 0x24)
        pfd[8] = 0
        pfd[9] = 32
        pfd[16] = 8
        let choosePF = CFunc<(CPointer<Byte>, CPointer<Byte>) -> Int32>(winProcAddress(this.gdi32Lib, "ChoosePixelFormat"))
        let setPF = CFunc<(CPointer<Byte>, Int32, CPointer<Byte>) -> Int32>(
            winProcAddress(this.gdi32Lib, "SetPixelFormat"))
        let pfdH = acquireArrayRawData<Byte>(pfd)
        let fmt = choosePF(hdc, pfdH.pointer)
        if (fmt == 0) {
            releaseArrayRawData(pfdH)
            return this.markFailure("ChoosePixelFormat 失败")
        }
        if (setPF(hdc, fmt, pfdH.pointer) == 0) {
            releaseArrayRawData(pfdH)
            return this.markFailure("SetPixelFormat 失败")
        }
        releaseArrayRawData(pfdH)
        let wglCreateContext = CFunc<(CPointer<Byte>) -> CPointer<Byte>>(
            winProcAddress(this.openGlLib, "wglCreateContext"))
        let hglrc = wglCreateContext(hdc)
        if (hglrc.isNull()) { return this.markFailure("wglCreateContext 失败") }
        let wglMakeCurrent = CFunc<(CPointer<Byte>, CPointer<Byte>) -> Int32>(
            winProcAddress(this.openGlLib, "wglMakeCurrent"))
        if (wglMakeCurrent(hdc, hglrc) == 0) { return this.markFailure("wglMakeCurrent 失败") }
        this.hglrc = hglrc
        let getWglProc = winProcAddress(this.openGlLib, "wglGetProcAddress")
        if (!getWglProc.isNull()) {
            this.wglGetProcRaw = getWglProc
        }
        let getStringPtr = this.glProc("glGetString")
        if (getStringPtr.isNull()) { return this.markFailure("glGetString 不可用") }
        let getString = CFunc<(UInt32) -> CPointer<Byte>>(getStringPtr)
        this.glVersion = winPointerToCString(getString(0x1F02u32))
        if (!this.glVersionSupported()) {
            return this.markFailure("需要 OpenGL 3.0+：${this.glVersion}")
        }
        let vertexSrc = """
#version 130
in vec2 aPos;
in vec2 aUV;
in vec4 aColor;
uniform vec2 uViewport;
out vec2 vUV;
out vec4 vColor;
void main() {
    vec2 p = aPos / uViewport;
    gl_Position = vec4(p.x * 2.0 - 1.0, 1.0 - p.y * 2.0, 0.0, 1.0);
    vUV = aUV;
    vColor = aColor;
}
"""
        let fragmentSrc = """
#version 130
in vec2 vUV;
in vec4 vColor;
uniform sampler2D uTex;
uniform float uOpacity;
out vec4 fragColor;
void main() {
    vec4 c = vColor * texture(uTex, vUV);
    float a = c.a * uOpacity;
    fragColor = vec4(c.rgb * a, a);
}
"""
        let vs = this.compileShader(0x8B31u32, vertexSrc)
        if (vs == 0u32) { return false }
        let fs = this.compileShader(0x8B30u32, fragmentSrc)
        if (fs == 0u32) { return false }
        let createProgram = CFunc<() -> UInt32>(this.glProc("glCreateProgram"))
        let prog = createProgram()
        let attach = CFunc<(UInt32, UInt32) -> Unit>(this.glProc("glAttachShader"))
        attach(prog, vs)
        attach(prog, fs)
        let bindAttrib = this.glProc("glBindAttribLocation")
        if (!bindAttrib.isNull()) {
            let fn = CFunc<(UInt32, UInt32, CPointer<Byte>) -> Unit>(bindAttrib)
            let attribNames = ["aPos", "aUV", "aColor"]
            for (i in 0..3) {
                let nb = winCString(attribNames[i])
                let nh = acquireArrayRawData<Byte>(nb)
                fn(prog, UInt32(i), nh.pointer)
                releaseArrayRawData(nh)
            }
        }
        let bindFrag = this.glProc("glBindFragDataLocation")
        if (!bindFrag.isNull()) {
            let fn = CFunc<(UInt32, UInt32, CPointer<Byte>) -> Unit>(bindFrag)
            let nb = winCString("fragColor")
            let nh = acquireArrayRawData<Byte>(nb)
            fn(prog, 0u32, nh.pointer)
            releaseArrayRawData(nh)
        }
        let link = CFunc<(UInt32) -> Unit>(this.glProc("glLinkProgram"))
        link(prog)
        let getProgramiv = CFunc<(UInt32, UInt32, CPointer<Int32>) -> Unit>(this.glProc("glGetProgramiv"))
        let linked = Array<Int32>(1, repeat: 0)
        let lh = acquireArrayRawData<Int32>(linked)
        getProgramiv(prog, 0x8B82u32, lh.pointer)
        releaseArrayRawData(lh)
        if (linked[0] == 0) { return this.markFailure("OpenGL 程序链接失败") }
        let getUniform = CFunc<(UInt32, CPointer<Byte>) -> Int32>(this.glProc("glGetUniformLocation"))
        let names = [winCString("uViewport"), winCString("uTex"), winCString("uOpacity")]
        let locs = Array<Int32>(3, repeat: -1)
        for (i in 0..3) {
            let nb = acquireArrayRawData<Byte>(names[i])
            locs[i] = getUniform(prog, nb.pointer)
            releaseArrayRawData(nb)
        }
        this.program = prog
        this.locViewport = locs[0]
        this.locTex = locs[1]
        this.locOpacity = locs[2]
        this.initialized = true
        true
    }

    func glVersionSupported(): Bool {
        var v = this.glVersion.trimAscii()
        var major: Int64 = 0
        match (v.indexOf(' ')) {
            case Some(sp) =>
                if (sp > 0) { v = v[0..sp] }
            case None => ()
        }
        match (v.indexOf('.')) {
            case Some(dot) =>
                try { major = Int64.parse(v[0..dot]) } catch (e: Exception) { major = 0 }
            case None => major = 0
        }
        major >= 3
    }

    unsafe func renderGl(scene: DrawScene, target: Bitmap): RenderStats {
        let encoded = GpuCommandEncoder().encode(scene)
        let stats = RenderStats()
        stats.commands = encoded.batches.size
        let wglMakeCurrent = CFunc<(CPointer<Byte>, CPointer<Byte>) -> Int32>(
            winProcAddress(this.openGlLib, "wglMakeCurrent"))
        if (wglMakeCurrent(this.hdc, this.hglrc) == 0) {
            let fallback = GpuBatchRasterizer().render(scene, target)
            fallback.markDegraded("wgl-make-current-failed")
            return fallback
        }
        let w = Int32(target.width)
        let h = Int32(target.height)
        let viewport = CFunc<(Int32, Int32, Int32, Int32) -> Unit>(this.glProc("glViewport"))
        let genTextures = CFunc<(Int32, CPointer<UInt32>) -> Unit>(this.glProc("glGenTextures"))
        let bindTexture = CFunc<(UInt32, UInt32) -> Unit>(this.glProc("glBindTexture"))
        let texImage = CFunc<(UInt32, Int32, Int32, Int32, Int32, Int32, UInt32, UInt32, CPointer<Byte>) -> Unit>(
            this.glProc("glTexImage2D"))
        let texParam = CFunc<(UInt32, UInt32, Int32) -> Unit>(this.glProc("glTexParameteri"))
        let deleteTextures = CFunc<(Int32, CPointer<UInt32>) -> Unit>(this.glProc("glDeleteTextures"))
        let genFramebuffers = CFunc<(Int32, CPointer<UInt32>) -> Unit>(this.glProc("glGenFramebuffers"))
        let bindFramebuffer = CFunc<(UInt32, UInt32) -> Unit>(this.glProc("glBindFramebuffer"))
        let fboTexture = CFunc<(UInt32, UInt32, UInt32, UInt32, Int32) -> Unit>(this.glProc("glFramebufferTexture2D"))
        let checkFbo = CFunc<(UInt32) -> UInt32>(this.glProc("glCheckFramebufferStatus"))
        let deleteFramebuffers = CFunc<(Int32, CPointer<UInt32>) -> Unit>(this.glProc("glDeleteFramebuffers"))
        let disable = CFunc<(UInt32) -> Unit>(this.glProc("glDisable"))
        let enable = CFunc<(UInt32) -> Unit>(this.glProc("glEnable"))
        let scissor = CFunc<(Int32, Int32, Int32, Int32) -> Unit>(this.glProc("glScissor"))
        let clearColor = CFunc<(Float32, Float32, Float32, Float32) -> Unit>(this.glProc("glClearColor"))
        let clear = CFunc<(UInt32) -> Unit>(this.glProc("glClear"))
        let blendFunc = CFunc<(UInt32, UInt32, UInt32, UInt32) -> Unit>(this.glProc("glBlendFuncSeparate"))
        let genBuffers = CFunc<(Int32, CPointer<UInt32>) -> Unit>(this.glProc("glGenBuffers"))
        let bindBuffer = CFunc<(UInt32, UInt32) -> Unit>(this.glProc("glBindBuffer"))
        let bufferData = CFunc<(UInt32, IntNative, CPointer<Byte>, UInt32) -> Unit>(this.glProc("glBufferData"))
        let deleteBuffers = CFunc<(Int32, CPointer<UInt32>) -> Unit>(this.glProc("glDeleteBuffers"))
        let useProgram = CFunc<(UInt32) -> Unit>(this.glProc("glUseProgram"))
        let uniform1i = CFunc<(Int32, Int32) -> Unit>(this.glProc("glUniform1i"))
        let uniform1f = CFunc<(Int32, Float32) -> Unit>(this.glProc("glUniform1f"))
        let uniform2f = CFunc<(Int32, Float32, Float32) -> Unit>(this.glProc("glUniform2f"))
        let enableAttrib = CFunc<(UInt32) -> Unit>(this.glProc("glEnableVertexAttribArray"))
        let disableAttrib = CFunc<(UInt32) -> Unit>(this.glProc("glDisableVertexAttribArray"))
        let attribPointer = CFunc<(UInt32, Int32, UInt32, UInt8, Int32, CPointer<Byte>) -> Unit>(
            this.glProc("glVertexAttribPointer"))
        let drawElements = CFunc<(UInt32, Int32, UInt32, CPointer<Byte>) -> Unit>(this.glProc("glDrawElements"))
        let pixelStore = CFunc<(UInt32, Int32) -> Unit>(this.glProc("glPixelStorei"))
        let readPixels = CFunc<(Int32, Int32, Int32, Int32, UInt32, UInt32, CPointer<Byte>) -> Unit>(
            this.glProc("glReadPixels"))
        let finish = CFunc<() -> Unit>(this.glProc("glFinish"))
        let colorTexArr = Array<UInt32>(1, repeat: 0)
        let ctHandle = acquireArrayRawData<UInt32>(colorTexArr)
        genTextures(1, ctHandle.pointer)
        releaseArrayRawData(ctHandle)
        let colorTexture = colorTexArr[0]
        let fboArr = Array<UInt32>(1, repeat: 0)
        let fboHandle = acquireArrayRawData<UInt32>(fboArr)
        genFramebuffers(1, fboHandle.pointer)
        releaseArrayRawData(fboHandle)
        let fbo = fboArr[0]
        bindTexture(0x0DE1u32, colorTexture)
        texImage(0x0DE1u32, 0, 0x1908, w, h, 0, 0x1908u32, 0x1401u32, CPointer<Byte>())
        bindFramebuffer(0x8D40u32, fbo)
        fboTexture(0x8D40u32, 0x8CE0u32, 0x0DE1u32, colorTexture, 0)
        if (checkFbo(0x8D40u32) != 0x8CD5u32) {
            bindFramebuffer(0x8D40u32, 0)
            let d1 = acquireArrayRawData<UInt32>(fboArr)
            deleteFramebuffers(1, d1.pointer)
            releaseArrayRawData(d1)
            let d2 = acquireArrayRawData<UInt32>(colorTexArr)
            deleteTextures(1, d2.pointer)
            releaseArrayRawData(d2)
            let fallback = GpuBatchRasterizer().render(scene, target)
            fallback.markDegraded("fbo-incomplete")
            return fallback
        }
        // 1x1 白色默认纹理
        let whiteArr = Array<UInt32>(1, repeat: 0)
        let whiteH = acquireArrayRawData<UInt32>(whiteArr)
        genTextures(1, whiteH.pointer)
        releaseArrayRawData(whiteH)
        let whiteTex = whiteArr[0]
        let whitePix: Array<Byte> = [255u8, 255u8, 255u8, 255u8]
        bindTexture(0x0DE1u32, whiteTex)
        texParam(0x0DE1u32, 0x2801u32, 0x2601)
        texParam(0x0DE1u32, 0x2800u32, 0x2601)
        texParam(0x0DE1u32, 0x2802u32, 0x812F)
        texParam(0x0DE1u32, 0x2803u32, 0x812F)
        let whitePH = acquireArrayRawData<Byte>(whitePix)
        texImage(0x0DE1u32, 0, 0x1908, 1, 1, 0, 0x1908u32, 0x1401u32, whitePH.pointer)
        releaseArrayRawData(whitePH)
        viewport(0, 0, w, h)
        disable(0x0B71u32)
        disable(0x0B44u32)
        enable(0x0BE2u32)
        blendFunc(1u32, 0x0303u32, 1u32, 0x0303u32)
        clearColor(Float32(0.0), Float32(0.0), Float32(0.0), Float32(0.0))
        clear(0x4000u32)
        useProgram(this.program)
        uniform2f(this.locViewport, Float32(w), Float32(h))
        uniform1i(this.locTex, 0)
        for (batch in encoded.batches) {
            let v = batch.vertices
            if (v.size < 3 || batch.indices.size < 3) { continue }
            let n = v.size
            let pos = Array<Float32>(n * 2, repeat: Float32(0.0))
            let uv = Array<Float32>(n * 2, repeat: Float32(0.0))
            let col = Array<Float32>(n * 4, repeat: Float32(0.0))
            for (i in 0..n) {
                let p = v[i]
                pos[i * 2] = Float32(p.x)
                pos[i * 2 + 1] = Float32(p.y)
                uv[i * 2] = Float32(p.u)
                uv[i * 2 + 1] = Float32(p.v)
                col[i * 4] = Float32(p.r)
                col[i * 4 + 1] = Float32(p.g)
                col[i * 4 + 2] = Float32(p.b)
                col[i * 4 + 3] = Float32(p.a)
            }
            let idx = Array<UInt32>(batch.indices.size, { i => UInt32(batch.indices[i]) })
            let bufs = Array<UInt32>(4, repeat: 0)
            let bh = acquireArrayRawData<UInt32>(bufs)
            genBuffers(4, bh.pointer)
            releaseArrayRawData(bh)
            let ph = acquireArrayRawData<Float32>(pos)
            bindBuffer(0x8892u32, bufs[0])
            bufferData(0x8892u32, IntNative(pos.size * 4), CPointer<Byte>(ph.pointer), 0x88E8u32)
            releaseArrayRawData(ph)
            let uh = acquireArrayRawData<Float32>(uv)
            bindBuffer(0x8892u32, bufs[1])
            bufferData(0x8892u32, IntNative(uv.size * 4), CPointer<Byte>(uh.pointer), 0x88E8u32)
            releaseArrayRawData(uh)
            let ch = acquireArrayRawData<Float32>(col)
            bindBuffer(0x8892u32, bufs[2])
            bufferData(0x8892u32, IntNative(col.size * 4), CPointer<Byte>(ch.pointer), 0x88E8u32)
            releaseArrayRawData(ch)
            let ih = acquireArrayRawData<UInt32>(idx)
            bindBuffer(0x8893u32, bufs[3])
            bufferData(0x8893u32, IntNative(idx.size * 4), CPointer<Byte>(ih.pointer), 0x88E8u32)
            releaseArrayRawData(ih)
            enableAttrib(0u32)
            bindBuffer(0x8892u32, bufs[0])
            attribPointer(0u32, 2, 0x1406u32, 0u8, 8, CPointer<Byte>())
            enableAttrib(1u32)
            bindBuffer(0x8892u32, bufs[1])
            attribPointer(1u32, 2, 0x1406u32, 0u8, 8, CPointer<Byte>())
            enableAttrib(2u32)
            bindBuffer(0x8892u32, bufs[2])
            attribPointer(2u32, 4, 0x1406u32, 0u8, 16, CPointer<Byte>())
            bindBuffer(0x8893u32, bufs[3])
            match (batch.clip) {
                case Some(c) =>
                    let sx = Int32(max(0.0, floor(c.x)))
                    let sy = Int32(max(0.0, floor(c.y)))
                    let sw = Int32(min(Float64(w), ceil(c.x + c.width)) - Float64(sx))
                    let sh = Int32(min(Float64(h), ceil(c.y + c.height)) - Float64(sy))
                    enable(0x0C11u32)
                    scissor(sx, h - sy - sh, max(0, sw), max(0, sh))
                case None =>
                    disable(0x0C11u32)
            }
            var texId: UInt32 = 0
            match (batch.texture) {
                case Some(tex) =>
                    let tb = Array<UInt32>(1, repeat: 0)
                    let th = acquireArrayRawData<UInt32>(tb)
                    genTextures(1, th.pointer)
                    releaseArrayRawData(th)
                    texId = tb[0]
                    let th2 = acquireArrayRawData<Byte>(tex.pixels)
                    bindTexture(0x0DE1u32, texId)
                    texParam(0x0DE1u32, 0x2801u32, 0x2601)
                    texParam(0x0DE1u32, 0x2800u32, 0x2601)
                    texParam(0x0DE1u32, 0x2802u32, 0x812F)
                    texParam(0x0DE1u32, 0x2803u32, 0x812F)
                    texImage(0x0DE1u32, 0, 0x1908, Int32(tex.width), Int32(tex.height), 0, 0x1908u32,
                        0x1401u32, th2.pointer)
                    releaseArrayRawData(th2)
                case None =>
                    bindTexture(0x0DE1u32, whiteTex)
            }
            uniform1f(this.locOpacity, Float32(batch.opacity))
            drawElements(0x0004u32, Int32(batch.indices.size), 0x1405u32, CPointer<Byte>())
            disableAttrib(0u32)
            disableAttrib(1u32)
            disableAttrib(2u32)
            if (texId != 0u32) {
                let delArr = Array<UInt32>(1, repeat: texId)
                let dth = acquireArrayRawData<UInt32>(delArr)
                deleteTextures(1, dth.pointer)
                releaseArrayRawData(dth)
            }
            let dbh = acquireArrayRawData<UInt32>(bufs)
            deleteBuffers(4, dbh.pointer)
            releaseArrayRawData(dbh)
        }
        let raw = Array<Byte>(Int64(w) * Int64(h) * 4, repeat: 0)
        pixelStore(0x0D05u32, 1)
        let rh = acquireArrayRawData<Byte>(raw)
        readPixels(0, 0, w, h, 0x1908u32, 0x1401u32, rh.pointer)
        releaseArrayRawData(rh)
        finish()
        bindBuffer(0x8892u32, 0)
        bindBuffer(0x8893u32, 0)
        bindTexture(0x0DE1u32, 0)
        bindFramebuffer(0x8D40u32, 0)
        let dth2 = acquireArrayRawData<UInt32>(colorTexArr)
        deleteTextures(1, dth2.pointer)
        releaseArrayRawData(dth2)
        let fh2 = acquireArrayRawData<UInt32>(fboArr)
        deleteFramebuffers(1, fh2.pointer)
        releaseArrayRawData(fh2)
        let wh2 = acquireArrayRawData<UInt32>(whiteArr)
        deleteTextures(1, wh2.pointer)
        releaseArrayRawData(wh2)
        var nonZero: Int64 = 0
        for (y in 0..target.height) {
            let srcRow = target.height - 1 - y
            for (x in 0..target.width) {
                let di = (y * target.width + x) * 4
                let si = (srcRow * target.width + x) * 4
                let a = raw[si + 3]
                if (a == 0u8) {
                    target.pixels[di] = 0
                    target.pixels[di + 1] = 0
                    target.pixels[di + 2] = 0
                    target.pixels[di + 3] = 0
                } else {
                    let af = Float64(a) / 255.0
                    let r = Float64(raw[si]) / 255.0 / af
                    let g = Float64(raw[si + 1]) / 255.0 / af
                    let b = Float64(raw[si + 2]) / 255.0 / af
                    target.pixels[di] = UInt8(min(255.0, max(0.0, round(r * 255.0))))
                    target.pixels[di + 1] = UInt8(min(255.0, max(0.0, round(g * 255.0))))
                    target.pixels[di + 2] = UInt8(min(255.0, max(0.0, round(b * 255.0))))
                    target.pixels[di + 3] = a
                    nonZero += 1
                }
            }
        }
        stats.pixelsDrawn = nonZero
        stats
    }

    public func render(scene: DrawScene, target: Bitmap): RenderStats {
        if (target.width <= 0 || target.height <= 0) { return RenderStats() }
        this.lock.lock()
        let ready = unsafe { this.ensureInit() }
        if (!ready) {
            let reason = if (this.failureReason != "") { this.failureReason } else { "wgl-unavailable" }
            this.lock.unlock()
            let stats = GpuBatchRasterizer().render(scene, target)
            stats.markDegraded(reason)
            return stats
        }
        let stats = unsafe { this.renderGl(scene, target) }
        this.lock.unlock()
        stats
    }

    public func renderDirty(scene: DrawScene, target: Bitmap, dirty: Rect): RenderStats {
        let stats = this.render(scene, target)
        stats.dirtyArea = Int64(max(0.0, dirty.width) * max(0.0, dirty.height))
        stats
    }

    unsafe func closeGl(): Unit {
        let wglMakeCurrent = CFunc<(CPointer<Byte>, CPointer<Byte>) -> Int32>(
            winProcAddress(this.openGlLib, "wglMakeCurrent"))
        let wglDeleteContext = CFunc<(CPointer<Byte>) -> Int32>(
            winProcAddress(this.openGlLib, "wglDeleteContext"))
        if (!this.hglrc.isNull()) {
            let _ = wglMakeCurrent(CPointer<Byte>(), CPointer<Byte>())
            let _ = wglDeleteContext(this.hglrc)
        }
        if (!this.hdc.isNull() && !this.hwnd.isNull()) {
            let releaseDC = CFunc<(CPointer<Byte>, CPointer<Byte>) -> Int32>(winProcAddress(this.user32Lib, "ReleaseDC"))
            let _ = releaseDC(this.hwnd, this.hdc)
        }
        if (!this.hwnd.isNull()) {
            let destroyWindow = CFunc<(CPointer<Byte>) -> Int32>(winProcAddress(this.user32Lib, "DestroyWindow"))
            let _ = destroyWindow(this.hwnd)
        }
        this.hwnd = CPointer<Byte>()
        this.hdc = CPointer<Byte>()
        this.hglrc = CPointer<Byte>()
        if (!this.openGlLib.isNull()) { let _ = FreeLibrary(this.openGlLib) }
        if (!this.gdi32Lib.isNull()) { let _ = FreeLibrary(this.gdi32Lib) }
        if (!this.user32Lib.isNull()) { let _ = FreeLibrary(this.user32Lib) }
        this.user32Lib = CPointer<Byte>()
        this.gdi32Lib = CPointer<Byte>()
        this.openGlLib = CPointer<Byte>()
        this.wglGetProcRaw = CPointer<Unit>()
    }

    public func close(): Unit {
        this.lock.lock()
        if (this.initialized || !this.hglrc.isNull() || !this.hwnd.isNull()) {
            unsafe { this.closeGl() }
            this.initialized = false
        }
        this.lock.unlock()
    }
}
