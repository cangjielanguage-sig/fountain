#!/usr/bin/env python3
"""CDP screenshot helper: open URL, wait for global ready expression, capture clip PNG."""
import base64, json, os, sys, time, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cdp_eval as cdp


def run(url, ready_expr, out_path, clip=None, port=9227, timeout=30):
    chrome = os.environ.get("CDP_CHROME", "chromium")
    gpu_flags = os.environ.get("CDP_GPU_FLAGS",
        "--enable-unsafe-webgpu --enable-features=Vulkan --use-vulkan=swiftshader --use-angle=swiftshader --disable-gpu-sandbox").split()
    profile = cdp.tempfile.mkdtemp(prefix="cdp-shot-profile-")
    args = [chrome, "--headless=new", "--no-sandbox", "--disable-dev-shm-usage", "--force-device-scale-factor=1"] + gpu_flags + [
        f"--remote-debugging-port={port}", f"--user-data-dir={profile}", "about:blank"]
    proc = cdp.subprocess.Popen(args, stdout=cdp.subprocess.DEVNULL, stderr=cdp.subprocess.DEVNULL)
    try:
        for _ in range(60):
            try:
                cdp.http_json(f"http://127.0.0.1:{port}/json/version")
                break
            except Exception:
                time.sleep(0.2)
        ver = cdp.http_json(f"http://127.0.0.1:{port}/json/version")
        ws = cdp.WS("127.0.0.1", port, ver["webSocketDebuggerUrl"].split(f":{port}", 1)[1])
        ws.call("Target.createTarget", {"url": url})
        pages = []
        for _ in range(25):
            pages = [t for t in cdp.http_json(f"http://127.0.0.1:{port}/json")
                     if t.get("type") == "page" and t.get("url", "").startswith("http")]
            if pages:
                break
            time.sleep(0.2)
        if not pages:
            raise RuntimeError("no page target")
        page = cdp.WS("127.0.0.1", port, pages[0]["webSocketDebuggerUrl"].split(f":{port}", 1)[1])
        page.call("Runtime.enable")
        end = time.time() + timeout
        ready = None
        while time.time() < end:
            r = page.call("Runtime.evaluate", {"expression": ready_expr, "returnByValue": True, "awaitPromise": True})
            val = r.get("result", {}).get("result", {}).get("value")
            if val and str(val) not in ("null", "false", ""):
                ready = val
                break
            time.sleep(0.25)
        if ready is None:
            raise RuntimeError("ready expression timed out")
        time.sleep(0.4)
        params = {"format": "png", "captureBeyondViewport": False}
        if clip:
            params["clip"] = {"x": clip[0], "y": clip[1], "width": clip[2], "height": clip[3], "scale": 1}
        shot = page.call("Page.captureScreenshot", params)
        data = shot.get("result", {}).get("data")
        if not data:
            raise RuntimeError("no screenshot data: " + json.dumps(shot)[:300])
        with open(out_path, "wb") as f:
            f.write(base64.b64decode(data))
        print(json.dumps({"ready": ready, "png": out_path, "bytes": os.path.getsize(out_path)}))
        return 0
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except Exception:
            proc.kill()
        cdp.shutil.rmtree(profile, ignore_errors=True)


if __name__ == "__main__":
    url, ready_expr, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
    clip = None
    if len(sys.argv) >= 8:
        clip = [float(x) for x in sys.argv[4:8]]
    sys.exit(run(url, ready_expr, out_path, clip=clip))
