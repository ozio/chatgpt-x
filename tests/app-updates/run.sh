#!/bin/sh
set -eu
mkdir -p "$1"
for variant in host sanitized; do
    flags=""
    if [ "$variant" = sanitized ]; then flags="-fsanitize=address,undefined -fno-omit-frame-pointer"; fi
    xcrun clang -Wall -Wextra -Werror -fno-objc-arc -fblocks $flags -Iios/chat -Iios/api \
        -framework Foundation ios/chat/CGXAppRelease.m ios/chat/CGXStartupUpload.m tests/app-updates/replay.m -o "$1/$variant"
    ASAN_OPTIONS=detect_leaks=0:abort_on_error=1 UBSAN_OPTIONS=halt_on_error=1 \
        sandbox-exec -p '(version 1)(allow default)(deny network*)' "$1/$variant"
done
