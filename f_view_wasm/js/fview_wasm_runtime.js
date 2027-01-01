// f_view_wasm 浏览器运行时：直接实例化构建出的 wasm（WASI 预览 1 最小垫片 + env 宿主回调），
// 把 @C 导出的 fview_* 包装为 JS 入口，并与 attachFViewWasm 胶水对接。
// 用法：
//   const app = await loadFViewWasm("./f_view_wasm@fountain.wasm", { canvas });
//   app.init(400, 300, window.devicePixelRatio || 1);
//   app.frame();
import { attachFViewWasm } from "./f_view_wasm.js";

const textDecoder = new TextDecoder("utf-8");
const textEncoder = new TextEncoder();

/** 将 wasm 编译/实例化/加载失败转换为可读提示（CSP 阻止 WebAssembly 时指出需要 wasm-unsafe-eval）。 */
export function cspHint(error) {
  const msg = String((error && error.message) || error || "");
  if (/Content Security Policy|CSP|wasm-unsafe-eval|unsafe-eval|CompileError|WebAssembly|LinkError/i.test(msg)) {
    return "WebAssembly 加载被阻止：页面 CSP 需要包含 'wasm-unsafe-eval'（或 'unsafe-eval'）并允许当前脚本/资源源。原始错误：" + msg;
  }
  return msg;
}

/** 当前浏览器安全环境摘要：安全上下文、剪贴板 API、跨源隔离与来源。 */
export function describeEnvironment() {
  let secure = false;
  if (typeof globalThis !== "undefined" && typeof globalThis.isSecureContext === "boolean") {
    secure = globalThis.isSecureContext;
  }
  let crossed = false;
  if (typeof globalThis !== "undefined" && typeof globalThis.crossOriginIsolated === "boolean") {
    crossed = globalThis.crossOriginIsolated;
  }
  let origin = "";
  if (typeof location !== "undefined" && location.origin) origin = String(location.origin);
  let hasNav = false;
  let hasClip = false;
  let hasFetch = false;
  try {
    hasNav = typeof navigator !== "undefined";
    hasClip = !!(hasNav && navigator.clipboard);
    hasFetch = typeof fetch === "function";
  } catch (e) {}
  return {
    secureContext: secure,
    hasClipboard: hasClip,
    crossOriginIsolated: crossed,
    hasFetch: hasFetch,
    origin,
  };
}

/** 剪贴板失败原因的可读解释（权限拒绝 / 非安全上下文 / 浏览器不支持）。 */
export function explainClipboardError(message) {
  const msg = String(message || "");
  if (/not allowed|denied|permission|NotAllowedError/i.test(msg)) {
    return "剪贴板权限被拒绝（需要用户授权且页面处于安全上下文）。原始错误：" + msg;
  }
  if (/secure|insecure|unavailable|undefined|not supported/i.test(msg)) {
    return "剪贴板不可用：需要 HTTPS 或 localhost 安全上下文并支持 navigator.clipboard。原始错误：" + msg;
  }
  if (msg === "") return "剪贴板不可用：浏览器未提供 navigator.clipboard（需要 HTTPS/localhost 安全上下文）。";
  return msg;
}

function toBytes(data) {
  if (data == null) return null;
  if (typeof data === "string") return textEncoder.encode(data);
  if (data instanceof ArrayBuffer) return new Uint8Array(data.slice(0));
  if (ArrayBuffer.isView(data)) return new Uint8Array(data.buffer, data.byteOffset, data.byteLength).slice();
  if (Array.isArray(data)) return Uint8Array.from(data);
  return null;
}

function wasiStubs(getMemory, state) {
  const u32 = (view, ptr, val) => view.setUint32(Number(ptr), val >>> 0, true);
  return {
    environ_sizes_get(countPtr, sizePtr) {
      const v = new DataView(getMemory().buffer);
      u32(v, countPtr, 0);
      u32(v, sizePtr, 0);
      return 0;
    },
    environ_get() { return 0; },
    clock_time_get(clockId, precision, outPtr) {
      const v = new DataView(getMemory().buffer);
      v.setBigUint64(Number(outPtr), BigInt(Date.now()) * 1000000n, true);
      return 0;
    },
    fd_close() { return 0; },
    fd_fdstat_get(fd, buf) {
      const bytes = new Uint8Array(getMemory().buffer, Number(buf), 24);
      bytes.fill(0);
      bytes[0] = 2; // character device
      return 0;
    },
    fd_read(fd, iovs, iovsLen, nReadPtr) {
      const v = new DataView(getMemory().buffer);
      u32(v, nReadPtr, 0);
      return 0;
    },
    fd_seek(fd, offset, whence, newOffsetPtr) {
      const v = new DataView(getMemory().buffer);
      v.setBigUint64(Number(newOffsetPtr), 0n, true);
      return 0;
    },
    fd_write(fd, iovs, iovsLen, nWrittenPtr) {
      const mem = getMemory();
      const v = new DataView(mem.buffer);
      let total = 0;
      let text = "";
      for (let i = 0; i < iovsLen; i++) {
        const base = Number(iovs) + i * 8;
        const ptr = v.getUint32(base, true);
        const len = v.getUint32(base + 4, true);
        const chunk = new Uint8Array(mem.buffer, ptr, len);
        text += textDecoder.decode(chunk);
        total += len;
      }
      if (text.length > 0) {
        if (fd === 2) console.error("[wasm stderr]", text.trimEnd());
        else console.log("[wasm stdout]", text.trimEnd());
        state.output.push(text);
      }
      u32(v, nWrittenPtr, total);
      return 0;
    },
    proc_exit(code) {
      state.exitCode = Number(code);
      return 0;
    },
  };
}

export async function loadFViewWasm(input, options = {}) {
  const state = {
    frames: [],
    lastFrame: null,
    a11yTree: "",
    a11yTrees: [],
    announcements: [],
    output: [],
    clipboard: toBytes(options.clipboard),
    fonts: new Map(),
    hostBufferPtr: 0,
    hostBufferCap: 0,
    lastClipboardError: null,
    lastLoadError: null,
    navigatorClipboardWrites: 0,
    exitCode: null,
    glue: null,
    onPresent: options.onPresent || null,
    onA11yTree: options.onA11yTree || null,
    onAnnounce: options.onAnnounce || null,
    onWakeup: options.onWakeup || null,
  };
  let raw = null;
  let memory = null;
  const getMemory = () => memory;
  function writeHostBuffer(bytes) {
    const need = 4 + bytes.length;
    if (state.hostBufferCap < need) {
      if (state.hostBufferPtr) raw.free(state.hostBufferPtr);
      state.hostBufferPtr = Number(raw.malloc(need));
      state.hostBufferCap = need;
    }
    const view = new DataView(memory.buffer);
    view.setUint32(state.hostBufferPtr, bytes.length, true);
    new Uint8Array(memory.buffer, state.hostBufferPtr + 4, bytes.length).set(bytes);
    return state.hostBufferPtr;
  }
  const readString = (ptr, len) => {
    const n = Number(len);
    if (n <= 0) return "";
    return textDecoder.decode(new Uint8Array(memory.buffer, Number(ptr), n));
  };
  const env = {
    fview_js_present(ptr, widthPx, heightPx, generation) {
      const width = Number(widthPx);
      const height = Number(heightPx);
      const rgba = new Uint8Array(memory.buffer, Number(ptr), width * height * 4).slice();
      const frame = { widthPx: width, heightPx: height, generation: Number(generation), rgba };
      state.frames.push(frame);
      state.lastFrame = frame;
      if (state.onPresent) state.onPresent(frame);
      else if (state.glue) state.glue.present(width, height, rgba);
    },
    fview_js_wakeup() {
      if (state.onWakeup) state.onWakeup();
    },
    fview_js_now_ms() {
      const now = (typeof performance !== "undefined" && performance.now) ? performance.now() : Date.now();
      return BigInt(Math.floor(now));
    },
    fview_js_load_font(familyPtr, familyLen) {
      const family = readString(familyPtr, familyLen);
      const bytes = state.fonts.get(family);
      if (!bytes || bytes.length === 0) return 0;
      return writeHostBuffer(bytes);
    },
    fview_js_clip_read() {
      if (!state.clipboard || state.clipboard.length === 0) return 0;
      return writeHostBuffer(state.clipboard);
    },
    fview_js_clip_write(ptr, len) {
      const bytes = new Uint8Array(memory.buffer, Number(ptr), Number(len)).slice();
      state.clipboard = bytes;
      if (options.onClipboardWrite) options.onClipboardWrite(bytes);
      if (options.syncNavigatorClipboard !== false) writeNavigatorClipboard(bytes);
      return 1;
    },
    fview_js_a11y_update(ptr, len) {
      const tree = readString(ptr, len);
      state.a11yTree = tree;
      state.a11yTrees.push(tree);
      if (state.onA11yTree) state.onA11yTree(tree);
    },
    fview_js_a11y_announce(ptr, len) {
      const text = readString(ptr, len);
      state.announcements.push(text);
      if (state.onAnnounce) state.onAnnounce(text);
    },
  };

  let bytes;
  let module;
  let instance;
  try {
    bytes = typeof input === "string" || input instanceof URL
      ? new Uint8Array(await (await fetch(input)).arrayBuffer())
      : input instanceof ArrayBuffer ? new Uint8Array(input) : input;
    module = await WebAssembly.compile(bytes);
    const imports = {
      wasi_snapshot_preview1: {},
      env,
    };
    const wasi = wasiStubs(getMemory, state);
    // 动态补全 WASI 导入，避免依赖固定清单。
    for (const imp of WebAssembly.Module.imports(module)) {
      if (imp.module === "wasi_snapshot_preview1" && !(imp.name in imports.wasi_snapshot_preview1)) {
        imports.wasi_snapshot_preview1[imp.name] = wasi[imp.name] || (() => 0);
      }
    }
    instance = await WebAssembly.instantiate(module, imports);
  } catch (e) {
    const hint = cspHint(e);
    state.lastLoadError = hint;
    const wrapped = new Error(hint);
    wrapped.cause = e;
    wrapped.cspBlocked = /wasm-unsafe-eval/.test(hint);
    throw wrapped;
  }
  raw = instance.exports;
  memory = raw.memory;
  // Cangjie wasm-js 运行时初始化序列（与 cjcj 生成 loader 一致）。
  raw.__wasm_call_ctors();
  raw.CJ_MRT_CjRuntimeInit();
  raw.CJ_MRT_PreInitializePackage(0);

  const HANDLER = 1;
  function withCString(str, action) {
    const bytes = textEncoder.encode(str || "");
    const ptr = Number(raw.malloc(Math.max(1, bytes.length)));
    if (bytes.length > 0) new Uint8Array(memory.buffer, ptr, bytes.length).set(bytes);
    try {
      return action(ptr, bytes.length);
    } finally {
      raw.free(ptr);
    }
  }

  const wrappers = {
    fview_frame: (id) => raw.fview_frame(id ?? HANDLER),
    fview_pointer: (id, kind, x, y, button) => raw.fview_pointer(id ?? HANDLER, kind | 0, x, y, button ?? 0),
    fview_wheel: (id, x, y, dx, dy) => raw.fview_wheel(id ?? HANDLER, x, y, dx, dy),
    fview_resize: (id, w, h, dpr) => raw.fview_resize(id ?? HANDLER, w | 0, h | 0, dpr),
    fview_key: (id, down, key, shift, ctrl, alt, meta) =>
      withCString(key, (p, l) => raw.fview_key(id ?? HANDLER, down ? 1 : 0, p, l,
        shift ? 1 : 0, ctrl ? 1 : 0, alt ? 1 : 0, meta ? 1 : 0)),
    fview_focus: (id, focused) => raw.fview_focus(id ?? HANDLER, focused ? 1 : 0),
    fview_close: (id) => raw.fview_close(id ?? HANDLER),
  };

  if (options.canvas) {
    state.glue = attachFViewWasm(options.canvas, wrappers, HANDLER);
  }

  function getNavigatorClipboard() {
    if (options.clipboardBridge) return options.clipboardBridge;
    try {
      return (typeof navigator !== "undefined" && navigator.clipboard) ? navigator.clipboard : null;
    } catch (e) {
      return null;
    }
  }

  async function readClipboardFromNavigator() {
    const nav = getNavigatorClipboard();
    if (!nav || typeof nav.readText !== "function") {
      state.lastClipboardError = explainClipboardError("navigator.clipboard unavailable");
      return false;
    }
    try {
      const text = await nav.readText();
      state.clipboard = textEncoder.encode(String(text ?? ""));
      state.lastClipboardError = null;
      return true;
    } catch (e) {
      state.lastClipboardError = explainClipboardError(String(e && e.message || e));
      return false;
    }
  }

  function writeNavigatorClipboard(bytes) {
    const nav = getNavigatorClipboard();
    if (!nav || typeof nav.writeText !== "function") return;
    state.navigatorClipboardWrites++;
    try {
      const pending = nav.writeText(textDecoder.decode(bytes));
      if (pending && typeof pending.catch === "function") {
        pending.catch((e) => { state.lastClipboardError = explainClipboardError(String(e && e.message || e)); });
      }
    } catch (e) {
      state.lastClipboardError = explainClipboardError(String(e && e.message || e));
    }
  }

  function registerFont(family, data) {
    const famBytes = textEncoder.encode(String(family || ""));
    const dataBytes = toBytes(data);
    if (famBytes.length === 0 || !dataBytes || dataBytes.length === 0) return 0;
    let famPtr = 0;
    let dataPtr = 0;
    try {
      famPtr = Number(raw.malloc(famBytes.length));
      new Uint8Array(memory.buffer, famPtr, famBytes.length).set(famBytes);
      dataPtr = Number(raw.malloc(dataBytes.length));
      new Uint8Array(memory.buffer, dataPtr, dataBytes.length).set(dataBytes);
      const rc = raw.fview_register_font(famPtr, famBytes.length, dataPtr, dataBytes.length);
      if (rc) state.fonts.set(String(family), dataBytes);
      return rc;
    } catch (e) {
      return 0;
    } finally {
      if (famPtr) raw.free(famPtr);
      if (dataPtr) raw.free(dataPtr);
    }
  }

  function loadFontFromHost(family) {
    const famBytes = textEncoder.encode(String(family || ""));
    if (famBytes.length === 0) return 0;
    let famPtr = 0;
    try {
      famPtr = Number(raw.malloc(famBytes.length));
      new Uint8Array(memory.buffer, famPtr, famBytes.length).set(famBytes);
      return raw.fview_load_font(famPtr, famBytes.length);
    } catch (e) {
      return 0;
    } finally {
      if (famPtr) raw.free(famPtr);
    }
  }

  async function loadFontBytesFrom(urlOrBytes, family = "Sans") {
    try {
      let bytes;
      if (typeof urlOrBytes === "string" || urlOrBytes instanceof URL) {
        const resp = await fetch(urlOrBytes);
        if (!resp.ok) return 0;
        bytes = new Uint8Array(await resp.arrayBuffer());
      } else {
        bytes = toBytes(urlOrBytes);
      }
      if (!bytes || bytes.length === 0) return 0;
      state.fonts.set(String(family), bytes);
      return loadFontFromHost(String(family));
    } catch (e) {
      return 0;
    }
  }

  const api = {
    raw,
    memory: () => memory,
    state,
    glue: state.glue,
    wrappers,
    init(widthPx, heightPx, dpr = 1) {
      const rc = raw.fview_init(widthPx | 0, heightPx | 0, dpr);
      if (rc) state.handlerId = rc;
      return rc;
    },
    frame() { return raw.fview_frame(state.handlerId || HANDLER); },
    pointer(kind, x, y, button = 0) { return raw.fview_pointer(state.handlerId || HANDLER, kind, x, y, button); },
    wheel(x, y, dx, dy) { return raw.fview_wheel(state.handlerId || HANDLER, x, y, dx, dy); },
    resize(widthPx, heightPx, dpr = 1) { return raw.fview_resize(state.handlerId || HANDLER, widthPx, heightPx, dpr); },
    key(down, key, mods = {}) {
      return withCString(key, (p, l) => raw.fview_key(state.handlerId || HANDLER, down ? 1 : 0, p, l,
        mods.shift ? 1 : 0, mods.ctrl ? 1 : 0, mods.alt ? 1 : 0, mods.meta ? 1 : 0));
    },
    imePreedit(text, caret = 0) {
      return withCString(text, (p, l) => raw.fview_ime_preedit(state.handlerId || HANDLER, p, l, caret));
    },
    imeCommit(text) {
      return withCString(text, (p, l) => raw.fview_ime_commit(state.handlerId || HANDLER, p, l));
    },
    imeCancel() { return raw.fview_ime_cancel(state.handlerId || HANDLER); },
    focus(focused) { return raw.fview_focus(state.handlerId || HANDLER, focused ? 1 : 0); },
    close() { return raw.fview_close(state.handlerId || HANDLER); },
    registerFont(family, data) { return registerFont(family, data); },
    loadFont(family) { return loadFontFromHost(family); },
    loadFontBytes(urlOrBytes, family = "Sans") { return loadFontBytesFrom(urlOrBytes, family); },
    fontCount() { return raw.fview_font_count ? raw.fview_font_count() : 0; },
    readClipboardFromNavigator() { return readClipboardFromNavigator(); },
    setClipboard(data) {
      state.clipboard = data == null ? null : toBytes(data);
      return true;
    },
    getClipboard() { return state.clipboard ? state.clipboard.slice() : null; },
    shutdown() {
      const rc = raw.fview_shutdown(state.handlerId || HANDLER);
      if (state.hostBufferPtr) {
        try { raw.free(state.hostBufferPtr); } catch (e) {}
        state.hostBufferPtr = 0;
        state.hostBufferCap = 0;
      }
      return rc;
    },
  };
  for (const font of options.fonts || []) {
    if (font && font.family) registerFont(font.family, font.bytes);
  }
  return api;
}
