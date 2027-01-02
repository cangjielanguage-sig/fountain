#!/usr/bin/env python3
"""Repackage an unsigned HarmonyOS HAP for the Fountain showcase host.

Steps:
1. inject extra native libs (libc++.so) from hap/entry/extra-libs/<abi>;
2. self-sign every stripped `.so` under libs/<abi>/ (hvigor strips the ELF
   code signature; cjpm cross-built libs also carry stale signatures);
3. sign the HAP with the local debug certificate/profile via hap-sign-tool.

Usage: pack_ohos_hap.py <unsigned.hap> <output-signed.hap>
"""
import os
import struct
import subprocess
import sys
import tempfile
import zipfile

HOME = os.environ.get("HOME", "/storage/Users/currentUser")
TOOL_DIR = f"{HOME}/harmonyos/command-line-tools/sdk/default/openharmony/toolchains/lib"
SIGN_TOOL = f"{TOOL_DIR}/binary-sign-tool"
HAP_SIGN = f"{TOOL_DIR}/hap-sign-tool"
OBJCOPY = f"{HOME}/harmonyos/command-line-tools/sdk/default/openharmony/native/llvm/bin/llvm-objcopy"
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
EXTRA_DIR = os.path.join(REPO, "f_gui_showcase_ohos", "hap", "entry", "extra-libs", "arm64-v8a")
ABI = "arm64-v8a"


def codesign_valid(data):
    """True when .codesign exists with a 4KB payload recording the exact file size."""
    try:
        shoff = struct.unpack_from("<Q", data, 0x28)[0]
        shentsize = struct.unpack_from("<H", data, 0x3A)[0]
        shnum = struct.unpack_from("<H", data, 0x3C)[0]
        shstrndx = struct.unpack_from("<H", data, 0x3E)[0]

        def sh(i):
            return struct.unpack_from("<IIQQQQ", data, shoff + i * shentsize)

        str_off = sh(shstrndx)[4]
        for i in range(shnum):
            name, _typ, _flags, _addr, off, size = sh(i)
            end = data.index(b"\0", str_off + name)
            if data[str_off + name:end].decode(errors="replace") == ".codesign":
                return size == 4096 and struct.unpack_from("<Q", data, off + 16)[0] == len(data)
    except Exception:
        pass
    return False


def sign_lib(data, tmpdir):
    inp = os.path.join(tmpdir, "in.so")
    outp = os.path.join(tmpdir, "out.so")
    if os.path.exists(outp):
        os.remove(outp)
    open(inp, "wb").write(data)
    if b".codesign" in data:
        stripped = os.path.join(tmpdir, "stripped.so")
        subprocess.run([OBJCOPY, "--remove-section=.codesign", inp, stripped], check=True, capture_output=True)
        inp = stripped
    r = subprocess.run([SIGN_TOOL, "sign", "-inFile", inp, "-outFile", outp, "-selfSign", "1"],
                       capture_output=True, text=True)
    if r.returncode != 0 or not os.path.exists(outp):
        raise RuntimeError(f"sign failed: {r.stdout[-300:]} {r.stderr[-300:]}")
    return open(outp, "rb").read()


def main():
    if len(sys.argv) < 3:
        sys.exit("usage: pack_ohos_hap.py <unsigned.hap> <output-signed.hap>")
    src, dst = sys.argv[1], sys.argv[2]
    tmpdir = tempfile.mkdtemp(prefix="fountain_sign_")
    tmp_hap = os.path.join(tmpdir, "resigned_libs.hap")
    zin = zipfile.ZipFile(src)
    entries = [(info, zin.read(info.filename)) for info in zin.infolist()]
    names = {info.filename for info, _ in entries}
    if os.path.isdir(EXTRA_DIR):
        for fn in sorted(os.listdir(EXTRA_DIR)):
            entry = f"libs/{ABI}/{fn}"
            if fn.endswith(".so") and entry not in names:
                data = open(os.path.join(EXTRA_DIR, fn), "rb").read()
                zi = zipfile.ZipInfo(entry, date_time=(2027, 1, 1, 0, 0, 0))
                zi.compress_type = zipfile.ZIP_DEFLATED
                zi.external_attr = 0o644 << 16
                entries.append((zi, data))
                names.add(entry)
    zout = zipfile.ZipFile(tmp_hap, "w", zipfile.ZIP_DEFLATED)
    signed = 0
    kept = 0
    for info, data in entries:
        if info.filename.startswith("libs/") and info.filename.endswith(".so"):
            if codesign_valid(data):
                kept += 1
            else:
                data = sign_lib(data, tmpdir)
                signed += 1
        zi = zipfile.ZipInfo(info.filename, date_time=info.date_time)
        zi.compress_type = zipfile.ZIP_DEFLATED
        zi.external_attr = info.external_attr
        zout.writestr(zi, data)
    zout.close()
    print(f"libs signed={signed} kept={kept}")
    r = subprocess.run([
        HAP_SIGN, "sign-app", "-mode", "localSign", "-signAlg", "SHA256withECDSA",
        "-keyAlias", "fountainDebug", "-keyPwd", "Fountain@2026",
        "-keystoreFile", f"{HOME}/sign/fountain.p12", "-keystorePwd", "Fountain@2026",
        "-appCertFile", f"{HOME}/sign/debug.cer", "-profileFile", f"{HOME}/sign/debug.p7b",
        "-inFile", tmp_hap, "-outFile", dst, "-compatibleVersion", "26",
    ], capture_output=True, text=True)
    print((r.stdout.strip().splitlines() or [r.stderr[-300:]])[-1])
    if r.returncode != 0:
        sys.exit(1)
    os.chmod(dst, 0o644)


if __name__ == "__main__":
    main()
