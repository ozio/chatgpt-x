#!/bin/sh
# Replays Voice lifecycle events against a synthetic runtime and denied network.
set -eu
cd "$(dirname "$0")/../.."
output=${1:-.artifacts/voice-realtime-offline}
mkdir -p "$output"
sdk=$(xcrun --show-sdk-path)
for mode in host sanitized; do
  set --
  if [ "$mode" = sanitized ]; then
    set -- -fsanitize=address,undefined -fno-omit-frame-pointer -O1 -g
  fi
  binary="$output/provider-$mode"
  xcrun clang -isysroot "$sdk" -fno-modules -fno-objc-arc -fblocks \
    -Wall -Wextra -Werror -Wno-incomplete-implementation -Wno-deprecated-declarations \
    "$@" ios/api/voice-realtime/CGXRealtimeVoiceProvider.m \
    ios/api/voice-realtime/CGXRealtimeVoiceRegistry.m ios/api/voice-realtime/CGXRealtimeDelta.m \
    ios/api/CGXAPICore.m ios/api/CGXAPISchema.m ios/api/CGXAPIOperations.m \
    tests/voice-realtime/provider.m -framework Foundation -framework CoreFoundation \
    -framework AVFoundation -o "$binary"
  result=$(ASAN_OPTIONS=detect_leaks=0:abort_on_error=1 UBSAN_OPTIONS=halt_on_error=1 \
    /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' "$binary")
  test "$result" = REALTIME_PROVIDER_LIFECYCLE_OK
  printf '%s %s\n' "$mode" "$result"
done
