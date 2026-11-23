#!/bin/sh
# Offline Codex pairing checks: OAuth token exchange, enrollment challenge and the
# ssh-agent device key (uses the host's OpenSSH; starts and stops its own agent) (no network: sandbox denies it).
# Builds a host binary and an ASan/UBSan binary. Usage: tests/codex-pair/oauth-http.sh [outdir]
set -e
cd "$(dirname "$0")/../.."
O=${1:-.artifacts/codex-pair-oauth}; mkdir -p "$O/home"
MBED=.artifacts/standalone-20261107/mbedtls/mbedtls-3.6.7
LIB=.artifacts/native-api-20261109/transport/libmbed-host.a
SRC="tests/codex-pair/oauth-http.m tests/codex-pair/harness.m tests/codex-pair/clock.m ios/api/codex/pair/CGXCodexPairHTTP.m ios/api/codex/pair/CGXCodexPairOAuth.m ios/api/codex/pair/CGXCodexPairDebug.m ios/api/CGXAPISchema.m ios/auth/CGXOAuthCrypto.m ios/api/codex/CGXCodexProtocol.m"
FLAGS="-isysroot $(xcrun --show-sdk-path) -fno-modules -fno-objc-arc -fblocks -Wall -Wextra -Werror -Wno-deprecated-declarations -Wno-unused-parameter -I$MBED/include -Iios/api -Iios/api/codex"
CFG="-DMBEDTLS_USER_CONFIG_FILE=\"$PWD/support/native-api/transport/mbed-user-threaded.h\""
for mode in host sanitized; do
  extra=""; [ $mode = sanitized ] && extra="-fsanitize=address,undefined -fno-omit-frame-pointer -O1 -g"
  clang $FLAGS "$CFG" $extra $SRC $LIB -framework Foundation -framework Security -o "$O/oauth-$mode"
  clang $FLAGS "$CFG" $extra tests/codex-pair/enroll-challenge.m tests/codex-pair/harness.m tests/codex-pair/clock.m ios/api/codex/pair/CGXCodexPairCrypto.m ios/api/codex/pair/CGXCodexPairDebug.m ios/api/CGXAPISchema.m ios/auth/CGXOAuthCrypto.m ios/api/codex/CGXCodexProtocol.m $LIB -framework Foundation -framework Security -o "$O/enroll-$mode"
  clang $FLAGS "$CFG" $extra tests/codex-pair/agent.m tests/codex-pair/harness.m tests/codex-pair/clock.m ios/api/codex/pair/CGXCodexPairAgent.m ios/api/codex/pair/CGXCodexPairCrypto.m ios/api/codex/pair/CGXCodexPairDebug.m ios/api/CGXAPISchema.m ios/auth/CGXOAuthCrypto.m ios/api/codex/CGXCodexProtocol.m $LIB -framework Foundation -framework Security -o "$O/agent-$mode"
  CFFIXED_USER_HOME="$O/home" "$O/agent-$mode" 2>"$O/agent-$mode.err" | grep CODEX_AGENT_OK || { tail -3 "$O/agent-$mode.err"; }
  SSHLIB=.artifacts/codex8-api-20261113
  clang $FLAGS "$CFG" -I$SSHLIB/libssh2-1.11.1/include $extra tests/codex-pair/pairing.m tests/codex-pair/stubs.m tests/codex-pair/clock.m ios/api/codex/CGXCodex*.m ios/api/codex/pair/*.m ios/api/transport/CGXWebSocketWire.m ios/api/CGXAPISchema.m ios/auth/CGXOAuthCrypto.m $SSHLIB/ssh-host/src/libssh2.a $LIB -framework Foundation -framework Security -framework CoreFoundation -framework CFNetwork -framework ImageIO -framework CoreGraphics -o "$O/pairing-$mode"
  D=$(mktemp -d /tmp/cxpd.XXXXXX); A=$(mktemp -d /tmp/cxpair.XXXXXX)  # private 0700 state dir per run
  CFFIXED_USER_HOME="$O/home" /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network-outbound (remote ip))' "$O/pairing-$mode" support/codex/contracts.json "$D" "$A" 2>"$O/pairing-$mode.err" | grep CODEX_PAIR_OK || { tail -5 "$O/pairing-$mode.err"; }
  pkill -f "ssh-agent -a $A/agent.sock" 2>/dev/null || true; rm -rf "$A" "$D"
  clang $FLAGS "$CFG" -I$SSHLIB/libssh2-1.11.1/include $extra tests/codex-pair/session.m tests/codex-pair/stubs.m tests/codex-pair/clock.m ios/api/codex/CGXCodex*.m ios/api/codex/pair/*.m ios/api/transport/CGXWebSocketWire.m ios/api/CGXAPISchema.m ios/auth/CGXOAuthCrypto.m $SSHLIB/ssh-host/src/libssh2.a $LIB -framework Foundation -framework Security -framework CoreFoundation -framework CFNetwork -framework ImageIO -framework CoreGraphics -o "$O/session-$mode"
  CFFIXED_USER_HOME="$O/home" /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' "$O/session-$mode" support/codex/contracts.json 2>"$O/session-$mode.err" | grep CODEX_SESSION_OK || { tail -5 "$O/session-$mode.err"; }
  clang $FLAGS "$CFG" -I$SSHLIB/libssh2-1.11.1/include $extra tests/codex-pair/operation-families.m tests/codex-pair/stubs.m tests/codex-pair/clock.m ios/api/codex/CGXCodex*.m ios/api/codex/pair/*.m ios/api/transport/CGXWebSocketWire.m ios/api/CGXAPISchema.m ios/auth/CGXOAuthCrypto.m $SSHLIB/ssh-host/src/libssh2.a $LIB -framework Foundation -framework Security -framework CoreFoundation -framework CFNetwork -framework ImageIO -framework CoreGraphics -o "$O/operations-$mode"
  ASAN_OPTIONS=detect_leaks=0:abort_on_error=1 UBSAN_OPTIONS=halt_on_error=1 \
      /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' "$O/operations-$mode"
  for t in oauth enroll; do
    CFFIXED_USER_HOME="$O/home" ASAN_OPTIONS=detect_leaks=0:abort_on_error=1 UBSAN_OPTIONS=halt_on_error=1 \
      /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' "$O/$t-$mode" 2>"$O/$t-$mode.err" | grep -E 'CODEX_(OAUTH_HTTP|ENROLL_CHALLENGE)_OK'
  done
done
