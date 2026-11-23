# Yozora probe for iPhone 5

A separate iOS 6 app (`io.ozio.chatgptx.yozoraprobe`) runs the
`OR6ChatPreparation` protocol against a loopback HTTPS fixture. The bridge
uses a synthetic context, mock requirements, and a same-origin JS fetch.
The UI is an existing kit form. The build links the engine statically with
the interpreter selected. The production ChatGPT X app has its own bundle ID.

## Build and run

Use Yozora at `187552e019610d05d4bc2e9eca18f2f4920d50e3`. The armv7
build was prepared on macOS with Python 3.12, LLVM 22, CMake, Ninja, and
Ruby on PATH. The build patch limits dependency builds to armv7 and lets
Yozora's cross toolchain select the legacy SDK on macOS.

```sh
repo="$(pwd)"
probe_output="$repo/.artifacts/yozora-probe"
yozora_source="$probe_output/upstream"
mkdir -p "$probe_output/toolchain"
git clone --depth 1 --branch v1.3.0-stable https://github.com/sqmrak/yozora.git "$yozora_source"
test "$(git -C "$yozora_source" rev-parse HEAD)" = 187552e019610d05d4bc2e9eca18f2f4920d50e3
git -C "$yozora_source" apply "$repo/prototype-yozora/armv7-build.patch"

legacy_prefix="${THEOS_LEGACY_PREFIX:-${THEOS:-$HOME/theos}/toolchain/legacy}"
export YOZORA_TC="$probe_output/toolchain"
for tool in ld lipo otool nm; do
  ln -s "$legacy_prefix/bin/arm-apple-darwin11-$tool" "$YOZORA_TC/$tool"
done
export YOZORA_SDK_V7="${THEOS:-$HOME/theos}/sdks/iPhoneOS6.1.sdk"
export YOZORA_SLICES=armv7 YOZORA_ARMV7_JIT=0 YOZORA_BUILD_APP=0 YOZORA_CORE_JOBS=8
export YOZORA_WEBCORE_IOS_BUILD="$yozora_source/build/core/webcore-probe"

cd "$yozora_source"
python3 -B scripts/fetch_core.py
python3 -B scripts/build_core_tools.py
bash scripts/build_core_deps.sh
python3 -B scripts/build_web_deps.py ios
bash scripts/build_text_deps.sh ios
bash scripts/build_webcore_ios.sh webcore
python3 -B scripts/export_link_line.py "$YOZORA_WEBCORE_IOS_BUILD/armv7" build/armv7/link.rsp

cd "$repo"
python3 prototype-yozora/probe.py build --output "$probe_output" \
  --upstream "$yozora_source" --link "$yozora_source/build/armv7/link.rsp"
python3 prototype-yozora/probe.py verify-ipa "$probe_output/YozoraProbe.ipa"
python3 prototype-yozora/probe.py device "$probe_output/YozoraProbe.ipa" "$probe_output/device"
```

If the zlib download has moved, put the [v1.3.2 release archive](https://github.com/madler/zlib/releases/download/v1.3.2/zlib-1.3.2.tar.xz)
at `build/cache/webcore/zlib-1.3.2.tar.xz`. The upstream build checks
its original size and SHA-256 before extraction. Its other downloads can
also be seeded in the cache using an archive that matches the original pin.

The build uses OpenSSL to generate a temporary private CA and a localhost
server certificate. Only the CA's public certificate goes in the IPA. The
device command forwards the phone's loopback port to the fixture on the Mac
through the repository's USB SSH connection. The first load uses the IP
address to verify hostname rejection. The next two documents load through
the valid hostname. The app verifies the result, cancellation, document
reuse and reopening. The Mac collects the app receipt and the fixture
request log independently.

Use a new output subdirectory on each device run. For an existing installation,
`--reuse-installed` requires an exact IPA match. To install a newer probe IPA,
increment `--build-number` and use `--upgrade`. The local CA and server keys
belong in the ignored build directory.

## Full-app comparison

The comparison targets build the full ChatGPT X binary with separate bundle
identities. Both use the existing web frame around the page. The preview is
read-only, including provider buttons and form fields. The Yozora target
links the renderer and uses the Yozora preparation adapter.

```sh
out="$PWD/.artifacts/yozora-comparison"
MAKEFLAGS=-j8 python3 scripts/build-chat.py --engine-comparison webport --output "$out/webport"
MAKEFLAGS=-j8 python3 scripts/build-chat.py --engine-comparison yozora --yozora-root "$yozora_source" --output "$out/yozora"
python3 prototype-yozora/compare.py "$out" --size
python3 prototype-yozora/compare.py "$out" "$out/local"
python3 prototype-yozora/compare.py "$out/local" --summary
```

The local run uses an HTTP loopback fixture via USB. Both engines are given
identical page bytes and a fresh process per trial. The runner checks the
non-engine resources, both installed executables, the foreground receipts,
and the global WebPort libraries before and after. The first launch of
each build is recorded separately.

The live mode uses one load of the service login page per engine, in sequence.
It stops the whole live run on a service stop marker or an observed HTTP 429,
including a rate limit on a subresource. A successful measurement requires at
least two visible authentication options and a presented browser frame.
Resource Timing counts completed subresources and omits inflight requests.
RSS measures resident process pages and can include shared pages.

### Redirect and error diagnostics

To link the diagnostic callbacks into the Yozora comparison, compile the
two instrumented objects against the existing armv7 CMake tree, using
the same Ninja and LLVM tools. The original engine archive stays intact.

```sh
out="$PWD/.artifacts/yozora-diagnostics"
python3 prototype-yozora/build-trace-engine.py "$yozora_source" "$out/engine"
MAKEFLAGS=-j8 python3 scripts/build-chat.py --engine-comparison webport --output "$out/webport" --build-number 4
MAKEFLAGS=-j8 python3 scripts/build-chat.py --engine-comparison yozora --yozora-root "$yozora_source" \
  --yozora-link "$out/engine/link.rsp" --output "$out/yozora" --build-number 4
python3 prototype-yozora/compare.py "$out" "$out/device" --trace --upgrade
python3 prototype-yozora/compare.py "$out/device" --verify-trace
```

The trace fixture mode opens only loopback. It checks redirects ending in a
rendered page, HTTP 429 on a document and a subresource, a missing script,
a connection closed before headers,
a JavaScript exception, and two distinct web-page stop signals. The exported
events include source, time, safe URL, status or error code, and redirect
target where applicable. URL queries, fragments, headers, and raw JavaScript
messages are omitted. JavaScript events also carry the source location when
available. The stop reason identifies which evidence caused the stop.

WebPort observes responses by forwarding through an `NSURLProtocol` wrapper
around `NSURLConnection`. This affects the loading path, so runs with the
wrapper are diagnostics and should not be compared to uninstrumented latency
measurements. Its status describes the URL Loading System's response. On
the phone, dropping a fixture connection before the server sent any headers
still produced an observed 200 in WebPort. The page raised a resource error
for that same URL, which is recorded independently. Its JS listener attaches
on the first available page sample.
It can miss exceptions before attachment. Yozora also records JS errors
from its native console callback and HTTP events from its own loader.
