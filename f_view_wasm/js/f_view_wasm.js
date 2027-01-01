// f_view_wasm JS 胶水模板（浏览器 Canvas 2D + DOM 事件桥）
// 与 src/WasmBridge.cj 的编码约定保持一致：
//   pointer(kind, x, y, button)  kind: 0 move / 1 down / 2 up / 3 leave
//   wheel(x, y, dx, dy)
//   key(down, key, shift, ctrl, alt, meta)   key: "Space"/"Enter"/... 或单字符
//   resize(widthPx, heightPx, dpr) / focus(focused) / close()
// 若构建产物导出了 Cangjie 侧的 fview_* 入口，把下面的 callExport 替换为对应导出调用即可。

export function attachFViewWasm(canvas, wasmExports, handlerId) {
  const ctx = canvas.getContext("2d");
  let pendingMove = null;
  let pendingWheel = null;
  let pendingResize = null;
  let scheduled = false;

  function callExport(name, ...args) {
    const fn = wasmExports && wasmExports[name];
    if (typeof fn === "function") return fn(handlerId, ...args);
  }

  function schedule() {
    if (scheduled) return;
    scheduled = true;
    const raf = typeof requestAnimationFrame === "function"
      ? requestAnimationFrame
      : (cb) => setTimeout(() => cb(Date.now()), 16);
    raf(flush);
  }

  function flush() {
    scheduled = false;
    if (pendingResize) {
      callExport("fview_resize", pendingResize.w, pendingResize.h, pendingResize.dpr);
      pendingResize = null;
    }
    if (pendingMove) {
      callExport("fview_pointer", 0, pendingMove.x, pendingMove.y, 0);
      pendingMove = null;
    }
    if (pendingWheel) {
      callExport("fview_wheel", pendingWheel.x, pendingWheel.y, pendingWheel.dx, pendingWheel.dy);
      pendingWheel = null;
    }
    callExport("fview_frame");
  }

  function physical(event) {
    const rect = canvas.getBoundingClientRect();
    const dpr = window.devicePixelRatio || 1;
    return { x: (event.clientX - rect.left) * dpr, y: (event.clientY - rect.top) * dpr };
  }

  canvas.addEventListener("pointermove", (e) => {
    pendingMove = physical(e);
    schedule();
  });
  canvas.addEventListener("pointerdown", (e) => {
    const p = physical(e);
    callExport("fview_pointer", 1, p.x, p.y, e.button || 0);
    schedule();
  });
  canvas.addEventListener("pointerup", (e) => {
    const p = physical(e);
    callExport("fview_pointer", 2, p.x, p.y, e.button || 0);
    schedule();
  });
  canvas.addEventListener("pointerleave", () => {
    callExport("fview_pointer", 3, 0, 0, 0);
    schedule();
  });
  canvas.addEventListener("wheel", (e) => {
    e.preventDefault();
    const p = physical(e);
    pendingWheel = { x: p.x, y: p.y, dx: e.deltaX || 0, dy: e.deltaY || 0 };
    schedule();
  }, { passive: false });

  window.addEventListener("keydown", (e) => {
    const key = e.key === " " ? "Space" : e.key;
    callExport("fview_key", 1, key, e.shiftKey ? 1 : 0, e.ctrlKey ? 1 : 0, e.altKey ? 1 : 0, e.metaKey ? 1 : 0);
    schedule();
  });
  window.addEventListener("keyup", (e) => {
    const key = e.key === " " ? "Space" : e.key;
    callExport("fview_key", 0, key, e.shiftKey ? 1 : 0, e.ctrlKey ? 1 : 0, e.altKey ? 1 : 0, e.metaKey ? 1 : 0);
    schedule();
  });
  window.addEventListener("resize", () => {
    const dpr = window.devicePixelRatio || 1;
    const rect = canvas.getBoundingClientRect();
    pendingResize = { w: Math.round(rect.width * dpr), h: Math.round(rect.height * dpr), dpr };
    schedule();
  });
  window.addEventListener("blur", () => { callExport("fview_focus", 0); schedule(); });
  window.addEventListener("focus", () => { callExport("fview_focus", 1); schedule(); });
  window.addEventListener("beforeunload", () => { callExport("fview_close"); });

  return {
    // 由 Cangjie 侧 present 回调：把 RGBA 像素写入 Canvas
    present(widthPx, heightPx, rgba) {
      if (canvas.width !== widthPx) canvas.width = widthPx;
      if (canvas.height !== heightPx) canvas.height = heightPx;
      const image = new ImageData(new Uint8ClampedArray(rgba), widthPx, heightPx);
      ctx.putImageData(image, 0, 0);
    },
    wakeup() { schedule(); },
    nowMs() { return Math.floor(performance.now()); },
  };
}

export async function loadFontBytes(url) {
  const res = await fetch(url);
  return new Uint8Array(await res.arrayBuffer());
}


// 输入法（IME）桥：隐藏输入框接收 composition 事件，仅上报预编辑/提交/取消，不直接改模型。
export function attachImeInput(container, emit) {
  const input = document.createElement("input");
  input.type = "text";
  input.style.position = "absolute";
  input.style.opacity = "0";
  input.style.pointerEvents = "none";
  container.appendChild(input);
  input.addEventListener("compositionstart", () => emit("imePreedit", "", 0));
  input.addEventListener("compositionupdate", (e) => emit("imePreedit", e.data || "", (e.data || "").length));
  input.addEventListener("compositionend", (e) => emit("imeCommit", e.data || ""));
  input.addEventListener("input", (e) => {
    if (e.isComposing) return;
    emit("imeCommit", input.value || "");
    input.value = "";
  });
  return {
    focus() { input.focus(); },
    blur() { input.blur(); },
    cancel() { input.value = ""; emit("imeCancel", ""); },
  };
}

// 剪贴板宿主：优先 navigator.clipboard（读回退到 execCommand / 内存缓存）。
export function createClipboardHost() {
  let fallback = null;
  return {
    async writeBytes(bytes) {
      fallback = bytes;
      try {
        if (typeof navigator !== "undefined" && navigator.clipboard && navigator.clipboard.writeText) {
          const text = new TextDecoder("utf-8").decode(new Uint8Array(bytes));
          await navigator.clipboard.writeText(text);
        }
        return true;
      } catch (e) {
        return true; // 回退到内存缓存
      }
    },
    async readBytes() {
      try {
        if (typeof navigator !== "undefined" && navigator.clipboard && navigator.clipboard.readText) {
          const text = await navigator.clipboard.readText();
          return new TextEncoder().encode(text);
        }
      } catch (e) {}
      return fallback;
    },
  };
}
