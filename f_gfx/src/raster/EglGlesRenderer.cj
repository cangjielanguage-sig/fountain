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

import std.math.*
import std.sync.Mutex
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

@When[os == "Linux"]
foreign func dlopen(filename: CPointer<Byte>, flags: Int32): CPointer<Byte>

@When[os == "Linux"]
foreign func dlsym(handle: CPointer<Byte>, symbol: CPointer<Byte>): CPointer<Unit>

@When[os == "Linux"]
foreign func dlclose(handle: CPointer<Byte>): Int32

@When[os == "Linux"]
func cStringBytes(text: String): Array<Byte> {
    let bytes = Array<Byte>(text.size + 1, repeat: 0)
    let src = text.toArray()
    for (i in 0..src.size) {
        bytes[i] = src[i]
    }
    bytes
}

@When[os == "Linux"]
unsafe func dlOpenFirst(names: Array<String>): CPointer<Byte> {
    for (n in names) {
        let bytes = cStringBytes(n)
        let h = acquireArrayRawData<Byte>(bytes)
        let p = dlopen(h.pointer, 1)
        releaseArrayRawData(h)
        if (!p.isNull()) { return p }
    }
    CPointer<Byte>()
}

@When[os == "Linux"]
unsafe func dlSymbol(handle: CPointer<Byte>, name: String): CPointer<Unit> {
    let bytes = cStringBytes(name)
    let h = acquireArrayRawData<Byte>(bytes)
    let p = dlsym(handle, h.pointer)
    releaseArrayRawData(h)
    p
}

@When[os == "Linux"]
unsafe func pointerToCString(p: CPointer<Byte>): String {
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

/** OpenGL ES 3 硬件后端（Linux/Android 经 EGL 离屏上下文）：消费批次，在 FBO 上执行真实 GL 绘制并回读位图。 */
@When[os == "Linux"]
public class EglGlesRenderer <: Painter {
    let lock = Mutex()
    var eglLib: CPointer<Byte> = CPointer<Byte>()
    var glLib: CPointer<Byte> = CPointer<Byte>()
    var context: CPointer<Byte> = CPointer<Byte>()
    var surface: CPointer<Byte> = CPointer<Byte>()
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
            let egl = dlOpenFirst(["libEGL.so.1", "libEGL.so"])
            if (egl.isNull()) { return false }
            let gl = dlOpenFirst(["libGLESv2.so.2", "libGLESv2.so"])
            let _ = dlclose(egl)
            if (!gl.isNull()) {
                let _ = dlclose(gl)
                return true
            }
            false
        }
    }

    public func backendName(): String {
        "opengl-es-3"
    }

    public func versionString(): String {
        this.glVersion
    }

    public func failureText(): String {
        this.failureReason
    }

    unsafe func compileShader(gl: CPointer<Byte>, shaderType: UInt32, source: String): UInt32 {
        let create = CFunc<(UInt32) -> UInt32>(dlSymbol(gl, "glCreateShader"))
        let shader = create(shaderType)
        let srcBytes = cStringBytes(source)
        let sh = acquireArrayRawData<Byte>(srcBytes)
        let ptrs = Array<CPointer<Byte>>(1, repeat: sh.pointer)
        let ph = acquireArrayRawData<CPointer<Byte>>(ptrs)
        let shaderSource = CFunc<(UInt32, Int32, CPointer<CPointer<Byte>>, CPointer<Int32>) -> Unit>(
            dlSymbol(gl, "glShaderSource"))
        shaderSource(shader, 1, ph.pointer, CPointer<Int32>())
        releaseArrayRawData(ph)
        releaseArrayRawData(sh)
        let compile = CFunc<(UInt32) -> Unit>(dlSymbol(gl, "glCompileShader"))
        compile(shader)
        let getiv = CFunc<(UInt32, UInt32, CPointer<Int32>) -> Unit>(dlSymbol(gl, "glGetShaderiv"))
        let status = Array<Int32>(1, repeat: 0)
        let st = acquireArrayRawData<Int32>(status)
        getiv(shader, 0x8B81u32, st.pointer)
        releaseArrayRawData(st)
        if (status[0] == 0) {
            let getLog = CFunc<(UInt32, Int32, CPointer<Int32>, CPointer<Byte>) -> Unit>(
                dlSymbol(gl, "glGetShaderInfoLog"))
            let log = Array<Byte>(1024, repeat: 0)
            let len = Array<Int32>(1, repeat: 0)
            let lh = acquireArrayRawData<Byte>(log)
            let nl = acquireArrayRawData<Int32>(len)
            getLog(shader, 1024, nl.pointer, lh.pointer)
            releaseArrayRawData(nl)
            releaseArrayRawData(lh)
            let n: Int64 = if (len[0] > 0 && len[0] < 1024) { Int64(len[0]) } else { 0 }
            let msg = if (n > 0) { String.fromUtf8(log[0..n]) } else { "" }
            this.failureReason = "shader 编译失败：" + msg
            return 0u32
        }
        shader
    }

    unsafe func markFailure(reason: String): Bool {
        this.failed = true
        this.failureReason = reason
        false
    }

    unsafe func ensureInit(): Bool {
        if (this.initialized) { return true }
        if (this.failed) { return false }
        this.eglLib = dlOpenFirst(["libEGL.so.1", "libEGL.so"])
        if (this.eglLib.isNull()) { return this.markFailure("libEGL 不可用") }
        this.glLib = dlOpenFirst(["libGLESv2.so.2", "libGLESv2.so"])
        if (this.glLib.isNull()) { return this.markFailure("libGLESv2 不可用") }
        let getDisplay = CFunc<(CPointer<Byte>) -> CPointer<Byte>>(dlSymbol(this.eglLib, "eglGetDisplay"))
        let dpy = getDisplay(CPointer<Byte>())
        if (dpy.isNull()) { return this.markFailure("eglGetDisplay 失败") }
        let initialize = CFunc<(CPointer<Byte>, CPointer<Int32>, CPointer<Int32>) -> UInt32>(
            dlSymbol(this.eglLib, "eglInitialize"))
        let major = Array<Int32>(1, repeat: 0)
        let minor = Array<Int32>(1, repeat: 0)
        let mh = acquireArrayRawData<Int32>(major)
        let nh = acquireArrayRawData<Int32>(minor)
        let okInit = initialize(dpy, mh.pointer, nh.pointer) != 0u32
        releaseArrayRawData(nh)
        releaseArrayRawData(mh)
        if (!okInit) { return this.markFailure("eglInitialize 失败") }
        let bindApi = CFunc<(UInt32) -> UInt32>(dlSymbol(this.eglLib, "eglBindAPI"))
        if (bindApi(0x30A0u32) == 0u32) { return this.markFailure("eglBindAPI(OpenGL ES) 失败") }
        let chooseConfig = CFunc<(CPointer<Byte>, CPointer<Int32>, CPointer<CPointer<Byte>>, Int32, CPointer<Int32>) -> UInt32>(
            dlSymbol(this.eglLib, "eglChooseConfig"))
        let attribs: Array<Int32> = [0x3033, 0x0001, 0x3040, 0x0040, 0x3024, 8, 0x3023, 8, 0x3022, 8, 0x3021, 8, 0x3038]
        let cfgPtr = LibC.malloc<CPointer<Byte>>(count: 1)
        cfgPtr.write(CPointer<Byte>())
        let num = Array<Int32>(1, repeat: 0)
        let ah = acquireArrayRawData<Int32>(attribs)
        let numh = acquireArrayRawData<Int32>(num)
        let chooseRes = chooseConfig(dpy, ah.pointer, cfgPtr, 1, numh.pointer)
        releaseArrayRawData(numh)
        releaseArrayRawData(ah)
        let chosen = if (chooseRes != 0u32 && num[0] > 0) { cfgPtr.read() } else { CPointer<Byte>() }
        LibC.free<CPointer<Byte>>(cfgPtr)
        if (chosen.isNull()) { return this.markFailure("eglChooseConfig 找不到 GLES3 配置") }
        let createContext = CFunc<(CPointer<Byte>, CPointer<Byte>, CPointer<Byte>, CPointer<Int32>) -> CPointer<Byte>>(
            dlSymbol(this.eglLib, "eglCreateContext"))
        let ctxAttribs: Array<Int32> = [0x3098, 3, 0x3038]
        let cAh = acquireArrayRawData<Int32>(ctxAttribs)
        let ctx = createContext(dpy, chosen, CPointer<Byte>(), cAh.pointer)
        releaseArrayRawData(cAh)
        if (ctx.isNull()) { return this.markFailure("eglCreateContext 失败") }
        let createPbuffer = CFunc<(CPointer<Byte>, CPointer<Byte>, CPointer<Int32>) -> CPointer<Byte>>(
            dlSymbol(this.eglLib, "eglCreatePbufferSurface"))
        let pbAttribs: Array<Int32> = [0x3057, 1, 0x3056, 1, 0x3038]
        let pAh = acquireArrayRawData<Int32>(pbAttribs)
        var surf = createPbuffer(dpy, chosen, pAh.pointer)
        releaseArrayRawData(pAh)
        let makeCurrent = CFunc<(CPointer<Byte>, CPointer<Byte>, CPointer<Byte>, CPointer<Byte>) -> UInt32>(
            dlSymbol(this.eglLib, "eglMakeCurrent"))
        var currentOk = false
        if (!surf.isNull()) {
            currentOk = makeCurrent(dpy, surf, surf, ctx) != 0u32
        }
        if (!currentOk) {
            surf = CPointer<Byte>()
            currentOk = makeCurrent(dpy, CPointer<Byte>(), CPointer<Byte>(), ctx) != 0u32
        }
        if (!currentOk) { return this.markFailure("eglMakeCurrent 失败") }
        this.context = ctx
        this.surface = surf
        let getString = CFunc<(UInt32) -> CPointer<Byte>>(dlSymbol(this.glLib, "glGetString"))
        this.glVersion = pointerToCString(getString(0x1F02u32))
        let vertexSrc = """
#version 300 es
precision highp float;
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec2 aUV;
layout(location = 2) in vec4 aColor;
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
#version 300 es
precision highp float;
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
        let vs = this.compileShader(this.glLib, 0x8B31u32, vertexSrc)
        if (vs == 0u32) { return false }
        let fs = this.compileShader(this.glLib, 0x8B30u32, fragmentSrc)
        if (fs == 0u32) { return false }
        let createProgram = CFunc<() -> UInt32>(dlSymbol(this.glLib, "glCreateProgram"))
        let prog = createProgram()
        let attach = CFunc<(UInt32, UInt32) -> Unit>(dlSymbol(this.glLib, "glAttachShader"))
        attach(prog, vs)
        attach(prog, fs)
        let link = CFunc<(UInt32) -> Unit>(dlSymbol(this.glLib, "glLinkProgram"))
        link(prog)
        let getProgramiv = CFunc<(UInt32, UInt32, CPointer<Int32>) -> Unit>(dlSymbol(this.glLib, "glGetProgramiv"))
        let linked = Array<Int32>(1, repeat: 0)
        let lh = acquireArrayRawData<Int32>(linked)
        getProgramiv(prog, 0x8B82u32, lh.pointer)
        releaseArrayRawData(lh)
        if (linked[0] == 0) { return this.markFailure("GLES 程序链接失败") }
        let getUniform = CFunc<(UInt32, CPointer<Byte>) -> Int32>(dlSymbol(this.glLib, "glGetUniformLocation"))
        let names = [cStringBytes("uViewport"), cStringBytes("uTex"), cStringBytes("uOpacity")]
        let locs = Array<Int32>(3, repeat: -1)
        for (i in 0..3) {
            let nh2 = acquireArrayRawData<Byte>(names[i])
            locs[i] = getUniform(prog, nh2.pointer)
            releaseArrayRawData(nh2)
        }
        this.program = prog
        this.locViewport = locs[0]
        this.locTex = locs[1]
        this.locOpacity = locs[2]
        this.initialized = true
        true
    }

    unsafe func renderGl(scene: DrawScene, target: Bitmap): RenderStats {
        let encoded = GpuCommandEncoder().encode(scene)
        let stats = RenderStats()
        stats.commands = encoded.batches.size
        let gl = this.glLib
        let w = Int32(target.width)
        let h = Int32(target.height)
        let viewport = CFunc<(Int32, Int32, Int32, Int32) -> Unit>(dlSymbol(gl, "glViewport"))
        let genTextures = CFunc<(Int32, CPointer<UInt32>) -> Unit>(dlSymbol(gl, "glGenTextures"))
        let bindTexture = CFunc<(UInt32, UInt32) -> Unit>(dlSymbol(gl, "glBindTexture"))
        let texImage = CFunc<(UInt32, Int32, Int32, Int32, Int32, Int32, UInt32, UInt32, CPointer<Byte>) -> Unit>(
            dlSymbol(gl, "glTexImage2D"))
        let texParam = CFunc<(UInt32, UInt32, Int32) -> Unit>(dlSymbol(gl, "glTexParameteri"))
        let deleteTextures = CFunc<(Int32, CPointer<UInt32>) -> Unit>(dlSymbol(gl, "glDeleteTextures"))
        let genFramebuffers = CFunc<(Int32, CPointer<UInt32>) -> Unit>(dlSymbol(gl, "glGenFramebuffers"))
        let bindFramebuffer = CFunc<(UInt32, UInt32) -> Unit>(dlSymbol(gl, "glBindFramebuffer"))
        let fboTexture = CFunc<(UInt32, UInt32, UInt32, UInt32, Int32) -> Unit>(dlSymbol(gl, "glFramebufferTexture2D"))
        let checkFbo = CFunc<(UInt32) -> UInt32>(dlSymbol(gl, "glCheckFramebufferStatus"))
        let deleteFramebuffers = CFunc<(Int32, CPointer<UInt32>) -> Unit>(dlSymbol(gl, "glDeleteFramebuffers"))
        let disable = CFunc<(UInt32) -> Unit>(dlSymbol(gl, "glDisable"))
        let enable = CFunc<(UInt32) -> Unit>(dlSymbol(gl, "glEnable"))
        let scissor = CFunc<(Int32, Int32, Int32, Int32) -> Unit>(dlSymbol(gl, "glScissor"))
        let clearColor = CFunc<(Float32, Float32, Float32, Float32) -> Unit>(dlSymbol(gl, "glClearColor"))
        let clear = CFunc<(UInt32) -> Unit>(dlSymbol(gl, "glClear"))
        let blendFunc = CFunc<(UInt32, UInt32, UInt32, UInt32) -> Unit>(dlSymbol(gl, "glBlendFuncSeparate"))
        let genVertexArrays = CFunc<(Int32, CPointer<UInt32>) -> Unit>(dlSymbol(gl, "glGenVertexArrays"))
        let bindVertexArray = CFunc<(UInt32) -> Unit>(dlSymbol(gl, "glBindVertexArray"))
        let deleteVertexArrays = CFunc<(Int32, CPointer<UInt32>) -> Unit>(dlSymbol(gl, "glDeleteVertexArrays"))
        let genBuffers = CFunc<(Int32, CPointer<UInt32>) -> Unit>(dlSymbol(gl, "glGenBuffers"))
        let bindBuffer = CFunc<(UInt32, UInt32) -> Unit>(dlSymbol(gl, "glBindBuffer"))
        let bufferData = CFunc<(UInt32, IntNative, CPointer<Byte>, UInt32) -> Unit>(dlSymbol(gl, "glBufferData"))
        let deleteBuffers = CFunc<(Int32, CPointer<UInt32>) -> Unit>(dlSymbol(gl, "glDeleteBuffers"))
        let useProgram = CFunc<(UInt32) -> Unit>(dlSymbol(gl, "glUseProgram"))
        let uniform1i = CFunc<(Int32, Int32) -> Unit>(dlSymbol(gl, "glUniform1i"))
        let uniform1f = CFunc<(Int32, Float32) -> Unit>(dlSymbol(gl, "glUniform1f"))
        let uniform2f = CFunc<(Int32, Float32, Float32) -> Unit>(dlSymbol(gl, "glUniform2f"))
        let enableAttrib = CFunc<(UInt32) -> Unit>(dlSymbol(gl, "glEnableVertexAttribArray"))
        let attribPointer = CFunc<(UInt32, Int32, UInt32, UInt8, Int32, CPointer<Byte>) -> Unit>(
            dlSymbol(gl, "glVertexAttribPointer"))
        let drawElements = CFunc<(UInt32, Int32, UInt32, CPointer<Byte>) -> Unit>(dlSymbol(gl, "glDrawElements"))
        let pixelStore = CFunc<(UInt32, Int32) -> Unit>(dlSymbol(gl, "glPixelStorei"))
        let readPixels = CFunc<(Int32, Int32, Int32, Int32, UInt32, UInt32, CPointer<Byte>) -> Unit>(
            dlSymbol(gl, "glReadPixels"))
        let finish = CFunc<() -> Unit>(dlSymbol(gl, "glFinish"))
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
        let vaoArr = Array<UInt32>(1, repeat: 0)
        let vaoHandle = acquireArrayRawData<UInt32>(vaoArr)
        genVertexArrays(1, vaoHandle.pointer)
        releaseArrayRawData(vaoHandle)
        let vao = vaoArr[0]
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
            let d3 = acquireArrayRawData<UInt32>(vaoArr)
            deleteVertexArrays(1, d3.pointer)
            releaseArrayRawData(d3)
            let fallback = GpuBatchRasterizer().render(scene, target)
            fallback.markDegraded("fbo-incomplete")
            return fallback
        }
        // 1x1 白色默认纹理：无纹理批次统一采样白色，避免依赖额外 uniform 分支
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
        let texUnitLoc = this.locTex
        uniform1i(texUnitLoc, 0)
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
        bindVertexArray(vao)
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
        bindVertexArray(0)
        bindFramebuffer(0x8D40u32, 0)
        let dth2 = acquireArrayRawData<UInt32>(colorTexArr)
        deleteTextures(1, dth2.pointer)
        releaseArrayRawData(dth2)
        let vh2 = acquireArrayRawData<UInt32>(vaoArr)
        deleteVertexArrays(1, vh2.pointer)
        releaseArrayRawData(vh2)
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
            let reason = if (this.failureReason != "") { this.failureReason } else { "egl-unavailable" }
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
        let makeCurrent = CFunc<(CPointer<Byte>, CPointer<Byte>, CPointer<Byte>, CPointer<Byte>) -> UInt32>(
            dlSymbol(this.eglLib, "eglMakeCurrent"))
        let destroyContext = CFunc<(CPointer<Byte>, CPointer<Byte>) -> UInt32>(
            dlSymbol(this.eglLib, "eglDestroyContext"))
        let destroySurface = CFunc<(CPointer<Byte>, CPointer<Byte>) -> UInt32>(
            dlSymbol(this.eglLib, "eglDestroySurface"))
        let getDisplay = CFunc<(CPointer<Byte>) -> CPointer<Byte>>(dlSymbol(this.eglLib, "eglGetDisplay"))
        let dpy = getDisplay(CPointer<Byte>())
        let _ = makeCurrent(dpy, CPointer<Byte>(), CPointer<Byte>(), CPointer<Byte>())
        if (!this.surface.isNull()) { let _ = destroySurface(dpy, this.surface) }
        if (!this.context.isNull()) { let _ = destroyContext(dpy, this.context) }
        this.surface = CPointer<Byte>()
        this.context = CPointer<Byte>()
        if (!this.eglLib.isNull()) { let _ = dlclose(this.eglLib) }
        if (!this.glLib.isNull()) { let _ = dlclose(this.glLib) }
        this.eglLib = CPointer<Byte>()
        this.glLib = CPointer<Byte>()
    }

    public func close(): Unit {
        this.lock.lock()
        if (this.initialized || !this.context.isNull()) {
            unsafe { this.closeGl() }
            this.initialized = false
        }
        this.lock.unlock()
    }
}
