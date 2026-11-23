#!/usr/bin/env python3
"""Build and verify the isolated iOS 6 Yozora fixture app."""
import argparse
import base64
from contextlib import contextmanager
import hashlib
import http.server
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import ssl
import subprocess
import sys
import threading
import time
from types import SimpleNamespace
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(ROOT / "scripts"))
from macho_verify import macho
from phone import Phone, private_json

BUNDLE = "io.ozio.chatgptx.yozoraprobe"
APP = "YozoraProbe"
PREFIX = f"Payload/{APP}.app/"
UPSTREAM = "187552e019610d05d4bc2e9eca18f2f4920d50e3"
PAGE_SCRIPT = b"document.documentElement.dataset.probeReady = 'true';"
PAGE = b"<!doctype html><meta charset=utf-8><title>Yozora local fixture</title><script>" + PAGE_SCRIPT + b"</script>"
CSP = "default-src 'none'; connect-src 'self'; script-src 'sha256-" + base64.b64encode(
    hashlib.sha256(PAGE_SCRIPT).digest()).decode() + "'"
CHECKS = [
    "tls_hostname_rejected", "https_document_js", "preparation_result",
    "cancel_rejects_stale_attempt", "reuse_after_cancel", "fresh_document", "reopened_result",
]
SOURCES = [
    HERE / "main.m", HERE / "CGXYozoraPreparation.m",
    ROOT / "ios/chat/CGXChatPreparation.m", ROOT / "ios/chat/CGXChatNativePolicy.m",
    *(ROOT / "ios/ui" / name for name in
      ["CGXFormViewController.m", "CGXTheme.m", "CGXGlyph.m", "CGXLampView.m"]),
]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def run(*argv, **kwargs):
    return subprocess.run([str(value) for value in argv], check=True, **kwargs)


def make_certificates(output, openssl):
    output.mkdir(exist_ok=True, mode=0o700)
    names = ["fixture-ca.pem", "server.pem", "server.key"]
    if all((output / name).is_file() for name in names):
        return
    if any((output / name).exists() for name in names):
        raise RuntimeError("Incomplete fixture certificates. Use a fresh build directory.")
    previous = os.umask(0o077)
    try:
        run(openssl, "req", "-x509", "-newkey", "rsa:2048", "-sha256", "-nodes",
            "-days", "90", "-subj", "/CN=Yozora Probe local CA", "-keyout", "ca.key", "-out", "fixture-ca.pem",
            "-addext", "basicConstraints=critical,CA:true,pathlen:0",
            "-addext", "keyUsage=critical,keyCertSign,cRLSign", cwd=output, capture_output=True)
        run(openssl, "req", "-newkey", "rsa:2048", "-sha256", "-nodes", "-subj", "/CN=localhost",
            "-keyout", "server.key", "-out", "server.csr", cwd=output, capture_output=True)
        (output / "server.ext").write_text(
            "subjectAltName=DNS:localhost\nbasicConstraints=critical,CA:false\n"
            "keyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n")
        run(openssl, "x509", "-req", "-in", "server.csr", "-CA", "fixture-ca.pem", "-CAkey", "ca.key",
            "-CAcreateserial", "-sha256", "-days", "90", "-extfile", "server.ext", "-out", "server.pem",
            cwd=output, capture_output=True)
    finally:
        os.umask(previous)


def build(args, compile_only):
    actual = run("git", "-C", args.upstream, "rev-parse", "HEAD", text=True, capture_output=True).stdout.strip()
    if actual != UPSTREAM:
        raise RuntimeError(f"Expected Yozora revision {UPSTREAM}, got {actual}")
    output = args.output.resolve()
    objects = output / "objects"
    objects.mkdir(parents=True, exist_ok=True)
    common = ["-target", "armv7-apple-ios6.0", "-isysroot", args.sdk,
              "-fno-objc-arc", "-fblocks", "-O2", "-Wall", "-Wextra", "-Werror"]
    compiled = []
    for source in SOURCES:
        obj = objects / f"{source.stem}.o"
        kit_warnings = ["-Wno-unused-parameter", "-Wno-cast-function-type-mismatch"] if source.parent.name == "ui" else []
        run(args.clang, *common, *kit_warnings, "-I", args.upstream / "core", "-I", args.upstream / "core/core",
            "-c", source, "-o", obj)
        compiled.append(obj)
    if compile_only:
        print("YOZORA_PROBE_OBJECTS_OK")
        return
    make_certificates(output / "tls", args.openssl)
    app = output / f"{APP}.app"
    app.mkdir(exist_ok=True)
    binary = app / APP
    run(args.clang, *common, f"--ld-path={args.ld}", "-mlinker-version=450", "-Wl,-no_data_const",
        "-Wl,-no_fixup_chains", "-Wl,-sdk_version,6.1", "-Wl,-dead_strip",
        *compiled, "@" + str(args.link), "-framework", "CoreText", "-o", binary)
    run(args.strip, "-x", binary)
    run("ldid", "-S", "-Hsha1", binary, env=dict(os.environ, CODESIGN_ALLOCATE=str(args.codesign_allocate)))
    info = {
        "CFBundleIdentifier": BUNDLE, "CFBundleName": APP, "CFBundleDisplayName": "Yozora Probe",
        "CFBundleExecutable": APP, "CFBundlePackageType": "APPL", "CFBundleInfoDictionaryVersion": "6.0",
        "CFBundleShortVersionString": "1.0", "CFBundleVersion": str(args.build_number),
        "MinimumOSVersion": "6.0", "UIDeviceFamily": [1], "CFBundleDevelopmentRegion": "en",
        "LSRequiresIPhoneOS": True, "UIRequiredDeviceCapabilities": ["armv7"],
        "CFBundleURLTypes": [{"CFBundleURLName": BUNDLE, "CFBundleURLSchemes": ["chatgptx-yozora-probe"]}],
        "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
    }
    (app / "Info.plist").write_bytes(plistlib.dumps(info))
    shutil.copyfile(HERE / "bridge.js", app / "bridge.js")
    shutil.copyfile(output / "tls/fixture-ca.pem", app / "fixture-ca.pem")
    shutil.copytree(HERE / "Resources", app, dirs_exist_ok=True)
    for language in ("en", "ru"):
        strings = ROOT / f"ios/localization/Resources/{language}.lproj/Kit.strings"
        shutil.copyfile(strings, app / f"{language}.lproj/Kit.strings")
    fonts = app / "fonts"
    fonts.mkdir(exist_ok=True)
    for name in ("Roboto-Regular.ttf", "Roboto-Bold.ttf"):
        shutil.copyfile(args.upstream / "app/fonts" / name, fonts / name)
    shutil.copyfile(args.upstream / "app/LICENSE-Roboto.txt", fonts / "LICENSE-Roboto.txt")
    shutil.copyfile(args.upstream / "LICENSE", app / "LICENSE-Yozora.txt")
    launch = ROOT / "ios/ui/gallery-app/Resources/Default-568h@2x.png"
    shutil.copyfile(launch, app / launch.name)
    ipa = output / f"{APP}.ipa"
    with zipfile.ZipFile(ipa, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=3) as archive:
        for path in sorted(app.rglob("*")):
            if path.is_file():
                archive.write(path, PREFIX + path.relative_to(app).as_posix())
    print(json.dumps(verify_ipa(ipa), indent=2))


def verify_ipa(ipa):
    with zipfile.ZipFile(ipa) as archive:
        info = plistlib.loads(archive.read(PREFIX + "Info.plist"))
        if info["CFBundleIdentifier"] != BUNDLE or info["CFBundleExecutable"] != APP or info["MinimumOSVersion"] != "6.0":
            raise RuntimeError("Probe IPA identity or minimum iOS differs")
        metadata = macho(archive.read(PREFIX + APP))
        forbidden = ("WebKit", "JavaScriptCore", "substrate", "libssl", "libcrypto", "/PrivateFrameworks/")
        if any(any(word in library for word in forbidden) for library in metadata["libraries"]):
            raise RuntimeError("Unexpected external browser framework in IPA")
        names = archive.namelist()
        if len(set(names)) != len(names) or not all(name.startswith(PREFIX) for name in names):
            raise RuntimeError("Unexpected or duplicate IPA payload")
        if any("/WebPort/" in name or name.endswith((".dylib", ".key")) for name in names):
            raise RuntimeError("Unexpected runtime or private key in IPA")
        if archive.read(PREFIX + "bridge.js") != (HERE / "bridge.js").read_bytes():
            raise RuntimeError("The IPA fixture bridge differs from current source")
    return metadata


class FixtureHandler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, format, *args):
        pass

    def do_GET(self):
        route = self.path
        host = self.headers.get("Host")
        self.server.requests.append({"path": route, "tls": self.connection.version(), "host": host})
        if host != "localhost:19443" or route not in ("/fixture", "/fixture-key"):
            self.send_error(404)
            return
        body, content_type = (PAGE, "text/html; charset=utf-8") if route == "/fixture" else (
            b'{"marker":"local"}', "application/json")
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Security-Policy", CSP)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


@contextmanager
def fixture(certificates):
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), FixtureHandler) as server:
        server.requests = []
        transport = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        transport.minimum_version = ssl.TLSVersion.TLSv1_2
        transport.load_cert_chain(certificates / "server.pem", certificates / "server.key")
        server.socket = transport.wrap_socket(server.socket, server_side=True)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield server
        finally:
            server.shutdown()
            thread.join()


@contextmanager
def tunnel(phone, server, output):
    args = [*phone.ssh[:-1], "-o", "ControlMaster=no", "-o", "ControlPath=none",
            "-o", "ExitOnForwardFailure=yes", "-R", f"19443:127.0.0.1:{server.server_port}",
            phone.ssh[-1], "echo PROBE_TUNNEL_READY && exec sleep 120"]
    with (output / "tunnel.log").open("w") as errors:
        process = subprocess.Popen(args, env=phone.env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                   stderr=errors, text=True)
        try:
            import select
            if not select.select([process.stdout], [], [], 12)[0] or process.stdout.readline().strip() != "PROBE_TUNNEL_READY":
                raise RuntimeError("USB SSH reverse tunnel failed. See tunnel.log.")
            yield
        finally:
            if process.poll() is None:
                process.terminate()
            try:
                process.communicate(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.communicate()


def package_path(phone, bundle, name):
    result = phone.apps()[bundle]["Path"]
    if not re.fullmatch(rf"(?:/private)?/var/mobile/Applications/[0-9A-Fa-f-]{{36}}/{name}\.app", result):
        raise RuntimeError(f"Unexpected registered path for {name}")
    return result


def device(args):
    meta = verify_ipa(args.ipa)
    output = args.output.resolve()
    options = SimpleNamespace(profile=args.profile, udid=None)
    phone = Phone(options, output)
    phone.receipt["bundleID"] = BUNDLE
    with phone.connection():
        real_app = phone.own()
        real_hash = phone.helper("hash", str(Path(real_app["Path"]) / "ChatGPTX"))["sha256"]
        with zipfile.ZipFile(args.ipa) as archive:
            expected = plistlib.loads(archive.read(PREFIX + "Info.plist"))
            expected_files = {name: sha(archive.read(PREFIX + name)) for name in
                              (APP, "Info.plist", "bridge.js", "fixture-ca.pem")}
        installed = phone.apps().get(BUNDLE)
        if installed:
            current_build = int(installed["CFBundleVersion"])
            expected_build = int(expected["CFBundleVersion"])
            if not ((args.reuse_installed and current_build == expected_build) or
                    (args.upgrade and current_build < expected_build)):
                raise RuntimeError("Use --reuse-installed for the same IPA or --upgrade with a newer build.")
        if not installed or args.upgrade:
            remote = phone.stage + "/YozoraProbe.ipa"
            phone.copy(args.ipa, phone.profile["host"] + ":" + remote)
            phone.save("probe-install-dispatched")
            log = phone.remote(["/usr/bin/appinst", remote], timeout=150)
            (output / "install.log").write_text(log)
        path = package_path(phone, BUNDLE, APP)
        for name, expected_hash in expected_files.items():
            if phone.helper("hash", path + "/" + name)["sha256"] != expected_hash:
                raise RuntimeError(f"Installed probe differs at {name}")
        phone.save("probe-installed-bytes-verified")
        with fixture(args.ipa.resolve().parent / "tls") as server, tunnel(phone, server, output):
            receipt = str(Path(path).parent / "Documents/YozoraProbe.json")
            phone.remote(["rm", "-f", receipt])
            phone.save("probe-launch-dispatched")
            phone.remote(["su", "mobile", "-c", "/usr/bin/uiopen chatgptx-yozora-probe://run"])
            result = None
            deadline = time.monotonic() + 42
            while time.monotonic() < deadline:
                try:
                    result = json.loads(phone.remote(["cat", receipt], timeout=5))
                    break
                except (RuntimeError, json.JSONDecodeError):
                    time.sleep(0.75)
            private_json(output / "requests.json", server.requests)
            if result is not None:
                private_json(output / "probe.json", result)
            foreground = phone.helper("state")["frontmostBundle"]
            if foreground == BUNDLE:
                phone.capture()
            if result is None or foreground != BUNDLE:
                phone.save("probe-launch-incomplete")
                raise RuntimeError("Probe result or foreground verification missing")
        latest = phone.own()
        latest_hash = phone.helper("hash", str(Path(latest["Path"]) / "ChatGPTX"))["sha256"]
        if latest["Path"] != real_app["Path"] or latest_hash != real_hash:
            raise RuntimeError("Installed ChatGPT X changed during probe")
        private_json(output / "verification.json", {
            "device": phone.identity, "binarySHA256": meta["sha256"],
            "probeForeground": foreground == BUNDLE, "chatgptXExecutableUnchanged": True,
        })
        phone.save("probe-finished")
    verify_evidence(output, "tls")
    verify_evidence(output, "cycle")


def verify_evidence(output, which):
    result = json.loads((output / "probe.json").read_text())
    requests = json.loads((output / "requests.json").read_text())
    device_report = json.loads((output / "verification.json").read_text())
    if result["bundle"] != BUNDLE or not device_report["probeForeground"]:
        raise RuntimeError("Receipt is not from the installed foreground probe")
    if which == "tls":
        if CHECKS[0] not in result["checks"] or any(r["host"] == "127.0.0.1:19443" for r in requests):
            raise RuntimeError("TLS hostname negative control did not pass")
        print("YOZORA_PROBE_TLS_OK")
    else:
        if (result["result"] != "passed" or result["checks"] != CHECKS or result["jitActive"] != 0 or
                result["webPortLoaded"] is not False or
                result["diagnostics"]["pageLoads"] != 2 or not device_report["chatgptXExecutableUnchanged"]):
            raise RuntimeError(f"Cycle verification failed ({result['issue']})")
        if sorted(r["path"] for r in requests) != sorted(["/fixture"] * 2 + ["/fixture-key"] * 4):
            raise RuntimeError("Unexpected fixture requests")
        if not all(r["host"] == "localhost:19443" and r["tls"] in ("TLSv1.2", "TLSv1.3") for r in requests):
            raise RuntimeError("Unexpected origin or transport")
        print("YOZORA_PROBE_CYCLE_OK")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for command in ("compile", "build"):
        p = commands.add_parser(command)
        p.add_argument("--output", type=Path, required=True)
        p.add_argument("--upstream", type=lambda p: Path(p).resolve(), required=True)
        p.add_argument("--sdk", type=Path, default=Path.home() / "theos/sdks/iPhoneOS6.1.sdk")
        p.add_argument("--clang", default="clang")
        if command == "build":
            p.add_argument("--link", type=lambda p: Path(p).resolve(), required=True)
            default = Path.home() / "theos/toolchain/legacy/bin"
            for tool in ("ld", "strip", "codesign_allocate"):
                p.add_argument("--" + tool.replace("_", "-"), type=Path, default=default / ("arm-apple-darwin11-" + tool))
            p.add_argument("--openssl", default="openssl")
            p.add_argument("--build-number", type=int, default=1)
    p = commands.add_parser("verify-ipa")
    p.add_argument("ipa", type=Path)
    p = commands.add_parser("device")
    p.add_argument("ipa", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("--profile", type=Path, default=ROOT / ".private/phone.json")
    install_mode = p.add_mutually_exclusive_group()
    install_mode.add_argument("--reuse-installed", action="store_true")
    install_mode.add_argument("--upgrade", action="store_true")
    p = commands.add_parser("verify-evidence")
    p.add_argument("output", type=Path)
    p.add_argument("which", choices=["tls", "cycle"])
    args = parser.parse_args()
    if args.command in ("build", "compile"):
        build(args, args.command == "compile")
    elif args.command == "verify-ipa":
        verify_ipa(args.ipa)
        print("YOZORA_PROBE_IPA_OK")
    elif args.command == "device":
        device(args)
    else:
        verify_evidence(args.output, args.which)


if __name__ == "__main__":
    main()
