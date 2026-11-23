#!/usr/bin/env python3
"""Run matched full-app browser-engine measurements on the local USB iPhone."""
import argparse
from contextlib import contextmanager, nullcontext
from collections import Counter
import hashlib
import http.server
import json
from pathlib import Path
import plistlib
import re
import shlex
import socket
import statistics
import subprocess
import sys
import threading
import time
from types import SimpleNamespace
from urllib.parse import parse_qs, urlsplit
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from phone import Phone, private_json

PREFIX = "Payload/ChatGPTX.app/"
ENGINES = ("webport", "yozora")
JS_ASSETS = {f"/compat-{name}.js": b"export var value = 42;" for name in ("dep", "dynamic", "preload")}
JS_PAGE = Path(__file__).with_name("js-compat.html").read_bytes()
JS_REJECT = b'Promise.resolve().then(function () { return fixtureMissingGlobal; });\nPromise.reject(new ReferenceError("private synthetic message must be omitted"));'
TRACE_CASES = ("redirect", "http", "assetlimit", "errors", "title", "marker")
ORDER = ("webport", "yozora", "yozora", "webport", "webport", "yozora", "yozora", "webport")
GLOBAL_FILES = (
    "/var/wkd/WebCore.framework/WebCore",
    "/var/wkd/JavaScriptCore.framework/JavaScriptCore",
)
HTML = """<!doctype html><meta charset=utf-8>
<meta name=viewport content="width=device-width,initial-scale=1">
<title>Local auth chooser fixture</title>
<link rel=stylesheet href="/chooser.css?run={tag}">
<script defer src="/chooser.js?run={tag}"></script>
<main><h1>Log in</h1><div id=options></div></main>"""
CSS = """html{{background:#fff;color:#1d1d1f;font:16px sans-serif}}
main{{margin:32px auto;padding:0 24px;max-width:400px}}
h1{{font-size:26px}} button{{display:block;width:100%;min-height:48px;margin:10px 0;background:white;
border:1px solid #777;border-radius:6px;color:#222;font:16px sans-serif}}"""
SCRIPT = """(function(){
var tag=location.search, assets=['/choices.json','/copy.json'];
Promise.all(assets.map(function(path){return fetch(path+tag).then(function(r){return r.json();});}))
.then(function(parts){
parts[0].forEach(function(key){var b=document.createElement('button');b.textContent=parts[1][key];
document.getElementById('options').appendChild(b);});
requestAnimationFrame(function(){document.documentElement.setAttribute('data-comparison-ready','true');});
});
})();"""
ASSETS = {
    "/chooser.css": (CSS.replace("{{", "{").replace("}}", "}").encode(), "text/css"),
    "/chooser.js": (SCRIPT.encode(), "application/javascript"),
    "/choices.json": (b'["google","apple","email"]', "application/json"),
    "/copy.json": (b'{"google":"Continue with Google","apple":"Continue with Apple","email":"Continue with email"}',
                   "application/json"),
}


class Fixture(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def do_GET(self):
        url = urlsplit(self.path)
        tag = parse_qs(url.query).get("run", [""])[0]
        if self.headers.get("Host") == "localhost:19443" and self.js_response(tag, url):
            return
        if not re.fullmatch(r"[a-z0-9]{1,24}", tag) or self.headers.get("Host") != "localhost:19443":
            self.send_error(404)
            return
        if tag.startswith("trace") and self.trace_response(tag,url.path,url.query):
            return
        asset = (HTML.format(tag=tag).encode(), "text/html") if url.path == "/chooser" else ASSETS.get(url.path)
        if asset is None:
            self.send_error(404)
            return
        body, mime = asset
        self.server.events.append({"tag": tag, "path": url.path, "bytes": len(body)})
        self.send_response(200)
        self.send_header("Content-Type", mime + "; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def js_response(self, tag, url):
        if url.path in JS_ASSETS:
            body, mime = JS_ASSETS[url.path], "application/javascript"
        elif not re.fullmatch(r"tracejs(?:webport|yozora)", tag):
            return False
        elif url.path == "/trace":
            body, mime = JS_PAGE, "text/html"
        elif url.path == "/compat-reject.js":
            body, mime = JS_REJECT, "application/javascript"
        elif url.path == "/compat-report.png":
            values = parse_qs(url.query).get("checks", [""])[0]
            try:
                checks = json.loads(values) if len(values) < 1600 else None
            except json.JSONDecodeError:
                checks = None
            if not isinstance(checks, dict) or len(checks) != 18 or not all(
                re.fullmatch(r"[a-zA-Z]{1,32}", key) and isinstance(value, bool) for key, value in checks.items()
            ):
                self.send_error(400)
                return True
            self.server.events.append({"tag": tag, "path": url.path, "checks": checks})
            self.send_response(204)
            self.end_headers()
            return True
        else:
            return False
        self.server.events.append({"tag": tag, "path": url.path, "sha256": hashlib.sha256(body).hexdigest()})
        self.send_response(200)
        self.send_header("Content-Type", mime + "; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        return True

    def trace_response(self, tag, path, query):
        case = next((case for case in TRACE_CASES if tag.startswith("trace" + case)), None)
        if case is None:
            return False
        status, location, mime, body = 200, None, "text/html", b""
        if path == "/trace" and case == "redirect":
            status, location = 302, "/trace-middle?" + query
        elif path == "/trace-middle" and case == "redirect":
            status, location = 307, "/chooser?" + query
        elif path == "/trace" and case == "http":
            status, body = 429, b"<title>Fixture</title><p>Fixture HTTP status</p>"
        elif path == "/trace" and case == "assetlimit":
            body = (f'<title>Fixture</title><img src="/limited.png?{query}">').encode()
        elif path == "/limited.png" and case == "assetlimit":
            status, mime, body = 429, "text/plain", b"rate-limited fixture asset"
        elif path == "/trace" and case == "title":
            body = b"<title>Just a moment - fixture</title><p>Fixture title marker</p>"
        elif path == "/trace" and case == "marker":
            body = b"<title>Fixture</title><p id=cf-challenge-running>Fixture DOM marker</p>"
        elif path == "/trace" and case == "errors":
            body = ("""<!doctype html><meta name=viewport content="width=device-width,initial-scale=1">
<title>Fixture errors</title><main id=options></main><script>
setTimeout(function() {
  var failed = document.createElement('script'); failed.src='/missing.js'+location.search; document.body.appendChild(failed);
  var bad = document.createElement('img'); bad.src='/dropped.png'+location.search; document.body.appendChild(bad);
  var thrown = document.createElement('script'); thrown.src='/throw.js'+location.search; document.body.appendChild(thrown);
}, 450);
setTimeout(function() {
  document.getElementById('options').innerHTML='<button>Continue with Google</button><button>Continue with email</button>';
  document.documentElement.setAttribute('data-comparison-ready','true');
}, 2100);
</script>""").encode()
        elif path == "/throw.js" and case == "errors":
            mime, body = "application/javascript", b'throw new TypeError("synthetic fixture");'
        elif path == "/missing.js" and case == "errors":
            status, mime, body = 404, "text/plain", b"missing fixture script"
        elif path == "/dropped.png" and case == "errors":
            self.server.events.append({"tag": tag, "path": path, "status": None, "connectionClosed": True})
            self.connection.shutdown(socket.SHUT_RDWR)
            self.close_connection = True
            return True
        else:
            return False
        self.server.events.append({"tag":tag,"path":path,"status":status,"target":location.split("?")[0] if location else None})
        self.send_response(status)
        if location:
            self.send_header("Location",location)
        self.send_header("Content-Type",mime)
        self.send_header("Cache-Control","no-store")
        self.send_header("Content-Length",str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)
        return True


@contextmanager
def local_fixture(phone):
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Fixture) as server:
        server.events = []
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        args = [*phone.ssh[:-1], "-o", "ControlMaster=no", "-o", "ControlPath=none",
                "-o", "ExitOnForwardFailure=yes", "-R", f"19443:127.0.0.1:{server.server_port}",
                phone.ssh[-1], "echo COMPARISON_TUNNEL_READY && exec sleep 300"]
        with (phone.output / "tunnel.log").open("w") as errors:
            tunnel = subprocess.Popen(args, env=phone.env, stdin=subprocess.DEVNULL, stderr=errors,
                                      stdout=subprocess.PIPE, text=True)
            try:
                import select
                ready, _, _ = select.select([tunnel.stdout], [], [], 12)
                if not ready or tunnel.stdout.readline().strip() != "COMPARISON_TUNNEL_READY":
                    raise RuntimeError("Phone loopback tunnel did not start")
                yield server
            finally:
                if tunnel.poll() is None:
                    tunnel.terminate()
                try:
                    tunnel.communicate(timeout=5)
                except subprocess.TimeoutExpired:
                    tunnel.kill()
                    tunnel.communicate()
                server.shutdown()
                thread.join()


def package(directory, engine):
    ipa = directory / "ChatGPTX.ipa"
    metadata = json.loads((directory / "build.json").read_text())
    data = ipa.read_bytes()
    if hashlib.sha256(data).hexdigest() != metadata["ipaSHA256"]:
        raise RuntimeError("IPA hash differs from build report")
    with zipfile.ZipFile(ipa) as archive:
        payload = {f.filename.removeprefix(PREFIX): f for f in archive.infolist()}
        if not all(f.filename.startswith(PREFIX) for f in payload.values()):
            raise RuntimeError("Unexpected IPA entries")
        info = plistlib.loads(archive.read(PREFIX + "Info.plist"))
        if info["CFBundleIdentifier"] != "io.ozio.chatgptx.compare." + engine:
            raise RuntimeError("Not an isolated comparison IPA")
        files = {name: hashlib.sha256(archive.read(member)).hexdigest() for name, member in payload.items()}
    summary = {
        "bundle": info["CFBundleIdentifier"], "version": info["CFBundleVersion"],
        "ipaBytes": len(data), "bundleBytes": sum(f.file_size for f in payload.values()),
        "executableBytes": payload["ChatGPTX"].file_size,
        "engineResourcesBytes": sum(f.file_size for name, f in payload.items()
                                    if name.startswith(("WebPort/", "YozoraFonts/")) or name == "yozora-roots.pem"),
    }
    return ipa, metadata, files, summary


def matched_packages(root):
    packages = {engine: package(root / engine, engine) for engine in ENGINES}
    before, after = (packages[engine] for engine in ENGINES)
    if before[1]["sourceFiles"] != after[1]["sourceFiles"]:
        mismatches = [key for key in set(before[1]["sourceFiles"]) | set(after[1]["sourceFiles"])
                      if before[1]["sourceFiles"].get(key) != after[1]["sourceFiles"].get(key)]
        raise RuntimeError("Composition source differs: " + ", ".join(sorted(mismatches)))
    def common(files):
        return {name: fingerprint for name, fingerprint in files.items()
                if name not in ("ChatGPTX", "Info.plist", "yozora-roots.pem") and
                not name.startswith(("WebPort/", "YozoraFonts/", "Licenses/Yozora"))}
    if common(before[2]) != common(after[2]):
        raise RuntimeError("Non-engine resources differ between IPAs")
    return packages


def original_state(phone):
    app = phone.own()
    data = phone.helper("hash", app["Path"] + "/ChatGPTX")
    hashes = {}
    for path in GLOBAL_FILES:
        try:
            hashes[path] = phone.helper("hash", path)["sha256"]
        except RuntimeError:
            pass
    return app["Path"], data["sha256"], hashes


def installed(phone, data, engine, install, upgrade=False):
    ipa, _, files, summary = data
    bundle = summary["bundle"]
    record = phone.apps().get(bundle)
    if record is None or (upgrade and int(record["CFBundleVersion"]) < int(summary["version"])):
        if not install:
            raise RuntimeError("Comparison build is not installed")
        target = phone.stage + "/" + engine + ".ipa"
        phone.copy(ipa, phone.profile["host"] + ":" + target)
        phone.save("install-" + engine + "-dispatched")
        log = phone.remote(["/usr/bin/appinst", target], timeout=150)
        (phone.output / ("install-" + engine + ".log")).write_text(log)
        record = phone.apps().get(bundle)
    if not record or record["CFBundleVersion"] != summary["version"]:
        raise RuntimeError("Installed comparison build version differs")
    path = record["Path"]
    if not re.fullmatch(r"(?:/private)?/var/mobile/Applications/[0-9A-Fa-f-]{36}/ChatGPTX\.app", path):
        raise RuntimeError("Unexpected comparison bundle path")
    for name in ("Info.plist", "ChatGPTX"):
        if phone.helper("hash", path + "/" + name)["sha256"] != files[name]:
            raise RuntimeError("Installed comparison bytes differ")
    return path


def stop_process(phone, path):
    executable = path + "/ChatGPTX"
    if phone.helper("process", executable)["matches"]:
        phone.helper("stop", executable)
        deadline = time.monotonic() + 8
        while phone.helper("process", executable)["matches"]:
            if time.monotonic() >= deadline:
                raise RuntimeError("Comparison process remained active")
            time.sleep(.15)


def run_one(phone, path, engine, mode, tag, take_screen):
    stop_process(phone, path)
    receipt = str(Path(path).parent / "Documents/BrowserComparison.json")
    phone.remote(["rm", "-f", receipt])
    phone.save(mode + "-" + engine + "-" + tag + "-dispatched")
    phone.remote(["su", "mobile", "-c", shlex.join(["/usr/bin/uiopen", f"cgx-{engine}://{mode}/{tag}"])])
    deadline = time.monotonic() + (37 if mode == "live" else 24)
    result = None
    while time.monotonic() < deadline:
        try:
            result = json.loads(phone.remote(["cat", receipt], timeout=5))
            break
        except (RuntimeError, json.JSONDecodeError):
            time.sleep(.35)
    procs = phone.helper("process", path + "/ChatGPTX")["matches"]
    foreground = phone.helper("state")["frontmostBundle"] == "io.ozio.chatgptx.compare." + engine
    if take_screen and foreground:
        phone.capture(tag + ".png")
    if not result or result["tag"] != tag or len(procs) != 1 or procs[0]["pid"] != result["pid"] or not foreground:
        raise RuntimeError("Missing fresh foreground receipt for " + tag)
    result["comparisonBuild"] = engine
    private_json(phone.output / (tag + ".json"), result)
    stop_process(phone, path)
    return result


def bench(args):
    packages = matched_packages(args.root)
    phone = Phone(SimpleNamespace(profile=args.profile, udid=None), args.output)
    phone.receipt["bundleID"] = "private-browser-comparison"
    runs = []
    with phone.connection():
        before = original_state(phone)
        paths = {engine: installed(phone, packages[engine], engine, not args.live, args.upgrade) for engine in ENGINES}
        # Ensure only one of the comparison apps is resident between runs.
        for path in paths.values():
            stop_process(phone, path)
        order = ((args.engine,) if args.engine else ENGINES) if args.live else ORDER
        mode = "live" if args.live else "fixture"
        context = nullcontext(None) if args.live else local_fixture(phone)
        scenarios = [(engine, "trace" + case + engine) for case in TRACE_CASES for engine in ENGINES] if args.trace else [
            (engine, ("live" if args.live else "local") + f"{index + 1:02d}" + engine) for index,engine in enumerate(order)]
        if args.js:
            scenarios = [(engine, "tracejs" + engine) for engine in ENGINES]
        with context as server:
            for index, (engine, tag) in enumerate(scenarios):
                result = run_one(phone, paths[engine], engine, mode, tag, args.live or index < 2)
                runs.append(result)
                private_json(phone.output / "runs.json", runs)
                print(engine, result["result"], round(result["chooserMs"]), flush=True)
                rate_limited = any(e.get("status")==429 for e in result.get("trace", {}).get("events", []))
                if not args.trace and (result["result"] == "service_stop" or
                                       (args.live and rate_limited) or (not args.live and result["result"] != "rendered")):
                    break
                if not args.trace:
                    time.sleep(2.0)
            if server:
                private_json(phone.output / "fixture-requests.json", server.events)
        after = original_state(phone)
        if before != after:
            raise RuntimeError("Original ChatGPT X or the globally installed WebPort files changed")
        private_json(phone.output / "verification.json", {
            "device": phone.identity, "originalAppUnchanged": before[:2] == after[:2],
            "globalWebPortFiles": sorted(before[2]), "globalWebPortUnchanged": before[2] == after[2],
            "packages": {engine: data[3] for engine, data in packages.items()},
            "engineOrder": [item["comparisonBuild"] for item in runs],
        })
        phone.save("comparison-returned")
    if args.trace:
        verify_trace(phone.output)
    if args.js:
        verify_js(phone.output)


def verify_trace(output):
    runs = json.loads((output / "runs.json").read_text())
    requests = json.loads((output / "fixture-requests.json").read_text())
    verification = json.loads((output / "verification.json").read_text())
    if not verification["originalAppUnchanged"] or not verification["globalWebPortUnchanged"]:
        raise RuntimeError("Existing app or global WebPort changed")
    by_tag = {r["tag"]:r for r in runs}
    for engine in ENGINES:
        route = lambda case: by_tag["trace" + case + engine]
        network = "yozora_loader" if engine == "yozora" else "webport_urlprotocol"
        redirects = route("redirect")
        events = redirects["trace"]["events"]
        path = lambda event,key: urlsplit(event[key]).path
        actual = [(e["status"],path(e,"url"),path(e,"target")) for e in events
                  if e["kind"]=="redirect" and e["main"] and e["source"]==network]
        if actual != [(302,"/trace","/trace-middle"),(307,"/trace-middle","/chooser")]:
            raise RuntimeError(f"{engine}: incorrect native redirect trace {actual}")
        if redirects["result"] != "rendered" or not any(
            e["kind"]=="response" and e["main"] and e["status"]==200 and path(e,"url")=="/chooser" and e["source"]==network
            for e in events
        ):
            raise RuntimeError(f"{engine}: no 200 response and rendered fixture after redirects")
        cases = {
            "http":{"kind":"http_status","status":429,"source":network,"main":True},
            "assetlimit":{"kind":"http_status","status":429,"source":network,"main":False},
            "title":{"kind":"title","marker":"just a moment","source":"page_dom"},
            "marker":{"kind":"dom_marker","marker":"cf-challenge-running","source":"page_dom"},
        }
        for name, reason in cases.items():
            receipt = route(name)
            if receipt["result"]!="service_stop" or receipt["stopReason"]!=reason:
                raise RuntimeError(f"{engine}: wrong stop reason for {name}: {receipt['stopReason']}")
        errors = route("errors")
        if errors["result"] != "rendered" or errors["stopReason"] is not None:
            raise RuntimeError(f"{engine}: expected script and resource failures with a rendered page")
        events = errors["trace"]["events"]
        if not any(e["kind"]=="response" and e["status"]==404 and path(e,"url")=="/missing.js" and
                   e["source"]==network for e in events):
            raise RuntimeError(f"{engine}: 404 script response not recorded")
        if not any(e["kind"]=="load_error" and e["source"]=="page_event" and e.get("url") and
                   path(e,"url")=="/dropped.png" for e in events):
            raise RuntimeError(f"{engine}: dropped connection did not produce a page load error")
        if engine == "yozora" and not any(e["kind"]=="load_error" and e["source"]==network and e.get("url") and
                                          path(e,"url")=="/dropped.png" and e.get("code") for e in events):
            raise RuntimeError(f"{engine}: native transport error not recorded")
        if not any(e["kind"]=="js_error" and e["type"]=="exception" and e.get("url") and
                   path(e,"url")=="/throw.js" and e["line"]==1 for e in events):
            raise RuntimeError(f"{engine}: JavaScript exception not recorded")
        if not any(e["kind"]=="load_error" and e.get("type")=="resource" and e.get("url") and
                   path(e,"url")=="/missing.js" for e in events):
            raise RuntimeError(f"{engine}: JavaScript resource event not recorded")
        layers = {"webport":"url_loading_system", "yozora":"engine_loader"}
        for case in TRACE_CASES:
            trace = route(case)["trace"]
            if trace["httpLayer"] != layers[engine] or trace["dropped"] != 0:
                raise RuntimeError(f"{engine}: fixture trace layer or capacity differs")
            for event in trace["events"]:
                for key in ("url", "target"):
                    if "?" in event.get(key, "") or "#" in event.get(key, ""):
                        raise RuntimeError(f"{engine}: unsafe URL metadata")
        limited_requests = [e for e in requests if e["tag"]=="traceassetlimit"+engine and e["path"]=="/limited.png"]
        if len(limited_requests)!=1 or limited_requests[0].get("status")!=429:
            raise RuntimeError(f"{engine}: server did not return 429 for the rate-limited subresource")
        status_requests = [e for e in requests if e["tag"]=="tracehttp"+engine]
        if len(status_requests)!=1 or status_requests[0].get("status")!=429:
            raise RuntimeError(f"{engine}: server response does not match stop")
    print("BROWSER_TRACE_FIXTURES_OK")


def verify_js(output):
    reports = json.loads((output / "fixture-requests.json").read_text())
    runs = json.loads((output / "runs.json").read_text())
    matrix = {}
    if len(runs) != len(ENGINES):
        raise RuntimeError("Incomplete JS comparison")
    for engine in ENGINES:
        tag = "tracejs" + engine
        run = next(r for r in runs if r["tag"] == tag)
        if run["result"] != "rendered" or run["trace"]["dropped"]:
            raise RuntimeError(f"{engine}: incomplete JS fixture")
        events = run["trace"]["events"]
        rejections = [e for e in events if e.get("type") == "rejection"]
        expected = [e for e in rejections if e.get("symbol") == "fixtureMissingGlobal"]
        if len(expected) != 1 or expected[0].get("line") != 1 or not expected[0].get("url", "").endswith("/compat-reject.js"):
            raise RuntimeError(f"{engine}: missing JS reference and source location")
        if len(rejections) != 2 or any(e.get("errorClass") != "ReferenceError" for e in rejections):
            raise RuntimeError(f"{engine}: expected two ReferenceError rejections")
        if "private synthetic message" in json.dumps(run):
            raise RuntimeError(f"{engine}: raw error message persisted")
        fixture = [r for r in reports if r["tag"] == tag and r["path"] == "/trace"]
        if len(fixture) != 1 or fixture[0]["sha256"] != hashlib.sha256(JS_PAGE).hexdigest():
            raise RuntimeError(f"{engine}: fixture response differs")
        checks = [r["checks"] for r in reports if r["tag"] == tag and r["path"] == "/compat-report.png"]
        if len(checks) != 1:
            raise RuntimeError(f"{engine}: missing JS feature report")
        matrix[engine] = checks[0]
    private_json(output / "js-matrix.json", matrix)
    print("BROWSER_JS_COMPAT_FIXTURE_OK")


def summarize(out):
    runs = json.loads((out / "runs.json").read_text())
    metadata = json.loads((out / "verification.json").read_text())
    for engine in ENGINES:
        items = [r for r in runs if r["comparisonBuild"] == engine]
        if not items:
            continue
        cold = items[0]
        samples = items[1:] if cold["mode"] == "fixture" and len(items) > 1 else items
        medians = {metric: round(statistics.median(r[metric] for r in samples), 2)
                   for metric in ("appReadyMs", "chooserMs", "appReadyRSS", "chooserRSS", "peakRSS", "endRSS")}
        print(json.dumps({"engine": engine, "size": metadata["packages"][engine],
                          "firstRun": cold, "sampleCount": len(samples), "medians": medians,
                          "resourceCounts": dict(Counter(r["sample"].get("resources") for r in samples))}))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("output", type=Path, nargs="?")
    parser.add_argument("--profile", type=Path, default=ROOT / ".private/phone.json")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--size", action="store_true")
    mode.add_argument("--live", action="store_true")
    mode.add_argument("--summary", action="store_true")
    mode.add_argument("--js", action="store_true", help="compare JS execution on identical loopback page bytes")
    mode.add_argument("--trace", action="store_true", help="run the local diagnostics fixtures")
    mode.add_argument("--verify-trace", action="store_true")
    parser.add_argument("--upgrade", action="store_true", help="replace only older comparison bundles")
    parser.add_argument("--engine", choices=ENGINES, help="run only the selected side of a live pair")
    args = parser.parse_args()
    if args.engine and not args.live:
        parser.error("--engine is only available for a live pair")
    if args.size:
        print(json.dumps({engine: data[3] for engine, data in matched_packages(args.root).items()}, indent=2))
    elif args.summary:
        summarize(args.root)
    elif args.verify_trace:
        verify_trace(args.root)
    else:
        if args.output is None:
            parser.error("device run requires output directory")
        bench(args)


if __name__ == "__main__":
    main()
