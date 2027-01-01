#!/usr/bin/env python3
"""Minimal Chrome DevTools Protocol evaluator used by the browser self-test.

Launches headless Chromium with SwiftShader WebGPU flags, opens a URL, polls a JS
expression until it is non-null, and prints the returned value.
"""
import base64, json, os, shutil, socket, struct, subprocess, sys, tempfile, time, urllib.request


def http_json(url):
    with urllib.request.urlopen(url, timeout=5) as r:
        return json.loads(r.read().decode("utf-8"))


class WS:
    def __init__(self, host, port, path):
        self.sock = socket.create_connection((host, port), timeout=10)
        key = base64.b64encode(os.urandom(16)).decode()
        req = (f"GET {path} HTTP/1.1\r\nHost: {host}:{port}\r\nUpgrade: websocket\r\n"
               f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n")
        self.sock.sendall(req.encode())
        buf = b""
        while b"\r\n\r\n" not in buf:
            buf += self.sock.recv(4096)
        self.buf = buf.split(b"\r\n\r\n", 1)[1]
        self.next_id = 1

    def _send_frame(self, payload: bytes):
        mask = os.urandom(4)
        header = bytearray([0x81])
        n = len(payload)
        if n < 126:
            header.append(0x80 | n)
        elif n < 65536:
            header.append(0x80 | 126)
            header += struct.pack(">H", n)
        else:
            header.append(0x80 | 127)
            header += struct.pack(">Q", n)
        header += mask
        masked = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
        self.sock.sendall(bytes(header) + masked)

    def _recv_exact(self, n):
        while len(self.buf) < n:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise EOFError("socket closed")
            self.buf += chunk
        out, self.buf = self.buf[:n], self.buf[n:]
        return out

    def _recv_frame(self):
        b1, b2 = self._recv_exact(2)
        opcode = b1 & 0x0f
        masked = b2 & 0x80
        n = b2 & 0x7f
        if n == 126:
            n = struct.unpack(">H", self._recv_exact(2))[0]
        elif n == 127:
            n = struct.unpack(">Q", self._recv_exact(8))[0]
        mask = self._recv_exact(4) if masked else None
        payload = self._recv_exact(n)
        if mask:
            payload = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
        return opcode, payload

    def call(self, method, params=None, timeout=30):
        mid = self.next_id
        self.next_id += 1
        self._send_frame(json.dumps({"id": mid, "method": method, "params": params or {}}).encode())
        end = time.time() + timeout
        while time.time() < end:
            opcode, payload = self._recv_frame()
            if opcode == 9:
                mask = os.urandom(4)
                self.sock.sendall(bytes([0x8a, 0x80 | len(payload)]) + mask +
                                  bytes(b ^ mask[i % 4] for i, b in enumerate(payload)))
                continue
            if opcode == 8:
                raise EOFError("ws closed")
            if opcode not in (1, 2):
                continue
            msg = json.loads(payload.decode("utf-8"))
            if msg.get("id") == mid:
                return msg
        raise TimeoutError(method)


def run(url, expr, timeout=25, port=9223):
    chrome = os.environ.get("CDP_CHROME", "chromium")
    gpu_flags = os.environ.get(
        "CDP_GPU_FLAGS",
        "--enable-unsafe-webgpu --enable-features=Vulkan --use-vulkan=swiftshader "
        "--use-angle=swiftshader --disable-gpu-sandbox").split()
    profile = tempfile.mkdtemp(prefix="cdp-selftest-profile-")
    args = [chrome, "--headless=new", "--no-sandbox", "--disable-dev-shm-usage"] + gpu_flags + [
        f"--remote-debugging-port={port}", f"--user-data-dir={profile}", "about:blank"]
    proc = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(60):
            try:
                http_json(f"http://127.0.0.1:{port}/json/version")
                break
            except Exception:
                time.sleep(0.2)
        else:
            print("TIMEOUT devtools not ready")
            return 1
        ver = http_json(f"http://127.0.0.1:{port}/json/version")
        ws = WS("127.0.0.1", port, ver["webSocketDebuggerUrl"].split(f":{port}", 1)[1])
        ws.call("Target.createTarget", {"url": url})
        pages = []
        for _ in range(25):
            pages = [t for t in http_json(f"http://127.0.0.1:{port}/json")
                     if t.get("type") == "page" and t.get("url", "").startswith("http")]
            if pages:
                break
            time.sleep(0.2)
        if not pages:
            print("TIMEOUT no page target")
            return 1
        page_ws = WS("127.0.0.1", port, pages[0]["webSocketDebuggerUrl"].split(f":{port}", 1)[1])
        page_ws.call("Runtime.enable")
        end = time.time() + timeout
        last = None
        while time.time() < end:
            r = page_ws.call("Runtime.evaluate",
                             {"expression": expr, "returnByValue": True, "awaitPromise": True})
            res = r.get("result", {}).get("result", {})
            val = res.get("value")
            if val not in (None, "", "null"):
                print(val)
                return 0
            exc = r.get("result", {}).get("exceptionDetails")
            if exc:
                last = json.dumps(exc)[:500]
            time.sleep(0.3)
        print("TIMEOUT", last or "")
        return 1
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except Exception:
            proc.kill()
        shutil.rmtree(profile, ignore_errors=True)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("usage: cdp_eval.py URL [TIMEOUT] [EXPRESSION]")
        sys.exit(2)
    expr = sys.argv[3] if len(sys.argv) > 3 else \
        "window.__SELFTEST__ || window.__WASMTEST__ ? JSON.stringify(window.__SELFTEST__ || window.__WASMTEST__) : null"
    sys.exit(run(sys.argv[1], expr, timeout=int(sys.argv[2]) if len(sys.argv) > 2 else 25))
