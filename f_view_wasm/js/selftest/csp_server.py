#!/usr/bin/env python3
"""为 f_view_wasm 自测提供带 CSP 响应头的静态服务器。

用法: csp_server.py PORT ROOT
  /js/selftest/csp_blocked.html -> 不含 'wasm-unsafe-eval' 的严格 CSP
  /js/selftest/csp_ok.html      -> 含 'wasm-unsafe-eval' 的 CSP
  其余路径 -> 无 CSP 头的普通静态文件服务
"""
import http.server
import os
import sys

CSP_BLOCKED = ("default-src 'self'; script-src 'self'; connect-src 'self'; img-src 'self' data:; "
               "style-src 'self' 'unsafe-inline'; base-uri 'none'; object-src 'none'")
CSP_OK = ("default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; connect-src 'self'; "
          "img-src 'self' data:; style-src 'self' 'unsafe-inline'; base-uri 'none'; object-src 'none'")


class CspHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        path = self.path.split("?", 1)[0]
        if path.endswith("/js/selftest/csp_blocked.html"):
            self.send_header("Content-Security-Policy", CSP_BLOCKED)
        elif path.endswith("/js/selftest/csp_ok.html"):
            self.send_header("Content-Security-Policy", CSP_OK)
        if path.endswith(".wasm"):
            self.send_header("Content-Type", "application/wasm")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, format, *args):
        pass


def main():
    if len(sys.argv) < 3:
        print("usage: csp_server.py PORT ROOT")
        return 2
    port = int(sys.argv[1])
    root = sys.argv[2]
    os.chdir(root)
    http.server.ThreadingHTTPServer(("127.0.0.1", port), CspHandler).serve_forever()
    return 0


if __name__ == "__main__":
    sys.exit(main())
