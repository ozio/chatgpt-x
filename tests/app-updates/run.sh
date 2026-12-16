#!/bin/sh
set -eu
for variant in host sanitized; do
    flags=""
    if [ "$variant" = sanitized ]; then flags="-fsanitize=address,undefined -fno-omit-frame-pointer"; fi
    bundle="$1/$variant.app/Contents"
    mkdir -p "$bundle/MacOS" "$bundle/Resources"
    touch "$bundle/Resources/roots.pem"
    cat > "$bundle/Info.plist" <<PLIST
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.ozio.tests.updates.$variant.$$</string>
<key>CFBundleExecutable</key><string>replay</string>
<key>CFBundleShortVersionString</key><string>1.9.9</string>
<key>CFBundleVersion</key><string>400</string>
</dict></plist>
PLIST
    xcrun clang -Wall -Wextra -Werror -fno-objc-arc -fblocks $flags -Iios/chat -Iios/api -Itests/app-updates \
        -framework Foundation ios/chat/CGXAppRelease.m ios/chat/CGXAppUpdates.m ios/chat/CGXStartupUpload.m ios/chat/CGXIncident.m \
        tests/app-updates/replay.m tests/app-updates/prompts.m -o "$bundle/MacOS/replay"
    ASAN_OPTIONS=detect_leaks=0:abort_on_error=1 UBSAN_OPTIONS=halt_on_error=1 \
        sandbox-exec -p '(version 1)(allow default)(deny network*)' "$bundle/MacOS/replay"
done
