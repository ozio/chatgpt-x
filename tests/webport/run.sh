#!/bin/sh
set -eu
mkdir -p "$1"
for variant in host sanitized; do
    flags=""
    if [ "$variant" = sanitized ]; then flags="-fsanitize=address,undefined -fno-omit-frame-pointer"; fi
    xcrun clang -Wall -Wextra -Werror -fno-objc-arc -fblocks $flags -Iios/webport \
        -framework Foundation ios/webport/CGXWebPortPreflight.m tests/webport/replay.m -o "$1/$variant"
    ASAN_OPTIONS=detect_leaks=0:abort_on_error=1 UBSAN_OPTIONS=halt_on_error=1 \
        sandbox-exec -p '(version 1)(allow default)(deny network*)' "$1/$variant"
    xcrun clang -Wall -Wextra -Werror -fno-objc-arc $flags -Iios/webport -Iios/chat \
        -framework Foundation ios/webport/CGXWebPortIntegrity.m tests/webport/integrity.m -o "$1/check-$variant"
    ASAN_OPTIONS=detect_leaks=0:abort_on_error=1 UBSAN_OPTIONS=halt_on_error=1 \
        sandbox-exec -p '(version 1)(allow default)(deny network*)' "$1/check-$variant" \
        "$(python3 -B -c 'import sys;sys.path.insert(0,"scripts");from deps import WEBPORT_RUNTIME;print(WEBPORT_RUNTIME)')" "$1/fixture-$variant"
done
python3 -B tests/webport/loaders.py
