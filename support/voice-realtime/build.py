#!/usr/bin/env python3
"""Realtime voice runtime: libpeer + libsrtp + usrsctp + Opus + a private Mbed TLS.

1. Clone libpeer and Opus at pinned commits (libsrtp and usrsctp are libpeer's
   pinned submodules) and apply the reviewed compatibility edits to a copy of
   libpeer/src. compatibility.patch records them.
2. Build libsrtp, usrsctp and Opus with CMake for the target.
3. Compile a second Mbed TLS with support/voice-runtime/mbed-voice.h, with every
   mbedtls_/psa_ symbol renamed to cgxrtc_*, so it cannot clash with the HTTP
   transport's Mbed TLS in the same binary.
4. Combine everything with the app's own C files (ios/voice) into
   libCGXRealtime.a and write build.json, which scripts/build-chat.py checks.

No network access except the two git clones; nothing is installed.
"""
import argparse, concurrent.futures, difflib, json, os, re, shutil, subprocess, sys
from pathlib import Path

R = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(R / 'scripts'))
import deps

sha = deps.sha
V = deps.VOICE_DIR
MBED = deps.MBED_SOURCE
VOICE_CONFIG = R / 'support/voice-runtime/mbed-voice.h'
OWN = [R / 'ios/voice' / n for n in ('CGXVoicePeer.c', 'CGXVoicePacket.c', 'CGXVoicePCM.c')]
DEFINES = ['-DCONFIG_DTLS_USE_ECDSA=1', '-DCONFIG_USE_USRSCTP=1', '-DDISABLE_PEER_SIGNALING=1', '-DLOG_LEVEL=-1',
           '-DCONFIG_SDP_BUFFER_SIZE=8192', '-DCONFIG_TLS_READ_TIMEOUT=1500']
SKIPPED_PEER = ('peer_signaling.c', 'ssl_transport.c')
ENV = dict(os.environ, ZERO_AR_DATE='1')


def prepare():
    """Pinned sources plus the reviewed edits, applied only to exact upstream preimages."""
    peer_git = deps.git_checkout(deps.pin('libpeer')['url'], deps.pin('libpeer')['commit'], V / 'src/libpeer')
    deps.git_checkout(deps.pin('opus')['url'], deps.pin('opus')['commit'], V / 'src/opus')
    for name in ('libsrtp', 'usrsctp'):
        p = deps.pin(name)
        sub = peer_git / p['path']
        if not (sub / '.git').exists():
            subprocess.run(['git', '-C', str(peer_git), 'submodule', 'update', '--init', '--depth', '1', p['path']], check=True)
        head = subprocess.check_output(['git', '-C', str(sub), 'rev-parse', 'HEAD'], text=True).strip()
        assert head == p['commit'], (name, head)
    stage = V / 'prepared/libpeer/src'
    if stage.exists():
        shutil.rmtree(stage)
    shutil.copytree(peer_git / 'src', stage)
    originals = {}

    def edit(name, before, after):
        p = stage / name
        text = p.read_text()
        assert text.count(before) == 1, (name, before[:80])
        originals.setdefault(name, (peer_git / 'src' / name).read_text())
        p.write_text(text.replace(before, after))

    edit('ports.c', '#include <sys/types.h>', '#include <sys/types.h>\n#include <sys/socket.h>')
    edit('peer_connection.h', '  void* user_data;\n', '  int (*cancelled)(void* user_data);\n  void* user_data;\n')
    edit('peer_connection.h', '  int (*cancelled)(void* user_data);',
         '  void (*channel_ready)(void* user_data);\n  int (*cancelled)(void* user_data);')
    edit('sctp.h', '  void (*onopen)(void* userdata);',
         '  void (*onchannelready)(void* userdata);\n  void (*onopen)(void* userdata);')
    edit('peer_connection.c', '  pc->sctp.userdata = pc->config.user_data;',
         '  pc->sctp.userdata = pc->config.user_data;\n  pc->sctp.onchannelready = pc->config.channel_ready;')
    edit('peer_connection.c', '  agent_create(&pc->agent);',
         '  if (agent_create(&pc->agent) < 0) { free(pc); return NULL; }')
    edit('peer_connection.c', '    return pc->agent_ret;', '    int n = pc->agent_ret; pc->agent_ret = 0; return n;')
    edit('peer_connection.c', '  while (recv_max < CONFIG_TLS_READ_TIMEOUT && pc->state == PEER_CONNECTION_CHECKING) {',
         '  while (recv_max < CONFIG_TLS_READ_TIMEOUT && pc->state == PEER_CONNECTION_CHECKING) {\n'
         '    if (pc->config.cancelled && pc->config.cancelled(pc->config.user_data)) return MBEDTLS_ERR_SSL_TIMEOUT;')
    edit('peer_connection.c', '  return ret;\n}\n\nstatic int peer_connection_dtls_srtp_send',
         '  return ret > 0 ? ret : MBEDTLS_ERR_SSL_TIMEOUT;\n}\n\nstatic int peer_connection_dtls_srtp_send')
    edit('peer_connection.c', '        dtls_srtp_handshake(&pc->dtls_srtp, NULL,\n                            pc->remote_fingerprint);',
         '        if (dtls_srtp_handshake(&pc->dtls_srtp, NULL, pc->remote_fingerprint) != 0) {\n'
         '          STATE_CHANGED(pc, PEER_CONNECTION_FAILED); return -1;\n        }')
    edit('peer_connection.c', '          peer_connection_incoming_rtcp(pc, pc->agent_buf, pc->agent_ret);',
         '          if (pc->agent_ret > 0) peer_connection_incoming_rtcp(pc, pc->agent_buf, pc->agent_ret);')
    edit('peer_connection.c', '          ssrc = rtp_get_ssrc(pc->agent_buf);',
         '          if (pc->agent_ret < 12) break;\n          ssrc = rtp_get_ssrc(pc->agent_buf);')
    edit('peer_connection.c', '    strncpy(buf, start, line - start);',
         '    if (line - start >= (ptrdiff_t)sizeof(buf)) return;\n    strncpy(buf, start, line - start);')
    edit('peer_connection.c', '    if (strstr(buf, "a=fingerprint")) {',
         '    if (!strncmp(buf, "a=fingerprint:sha-256 ", 22)) {')
    edit('peer_connection.c', '  while (pos < len) {', '  while (len - pos >= sizeof(RtcpHeader)) {')
    edit('peer_connection.c', '    switch (rtcp_header->type) {',
         '    size_t block = 4 * (size_t)ntohs(rtcp_header->length) + 4;\n'
         '    if (block > len - pos) return;\n    switch (rtcp_header->type) {')
    edit('dtls_srtp.c', '  srtp_unprotect(dtls_srtp->srtp_in, packet, bytes);',
         '  if (srtp_unprotect(dtls_srtp->srtp_in, packet, bytes) != srtp_err_status_ok) *bytes = 0;')
    edit('dtls_srtp.c', '#include <string.h>', '#include <string.h>\n#include <strings.h>')
    edit('dtls_srtp.c', 'strncmp(remote_fingerprint, dtls_srtp->actual_remote_fingerprint,\n                DTLS_SRTP_FINGERPRINT_LENGTH)',
         'strcasecmp(remote_fingerprint, dtls_srtp->actual_remote_fingerprint)')
    edit('dtls_srtp.c', '  srtp_unprotect_rtcp(dtls_srtp->srtp_in, packet, bytes);',
         '  if (srtp_unprotect_rtcp(dtls_srtp->srtp_in, packet, bytes) != srtp_err_status_ok) *bytes = 0;')
    edit('agent.c', '  if ((ret = udp_socket_open(&agent->udp_sockets[0], AF_INET, 0)) < 0) {',
         '  agent->udp_sockets[0].fd = agent->udp_sockets[1].fd = -1;\n'
         '  if ((ret = udp_socket_open(&agent->udp_sockets[0], AF_INET, 0)) < 0) {')
    edit('agent.c', '    for (i = 0; i < 2; i++) {',
         '    for (i = 0; i < (int)(sizeof(addr_type) / sizeof(addr_type[0])); i++) {')
    edit('socket.c', '  if (udp_socket->fd > 0) {\n    close(udp_socket->fd);\n  }',
         '  if (udp_socket->fd >= 0) {\n    close(udp_socket->fd); udp_socket->fd = -1;\n  }')
    edit('sctp.c', '  usrsctp_init(0, sctp_outgoing_data_cb, NULL);',
         '  usrsctp_init_nothreads(0, sctp_outgoing_data_cb, NULL);')
    edit('sctp.c', '  sctp_handle_sctp_packet(sctp, buf, len);\n  usrsctp_conninput(sctp, buf, len, 0);',
         '  /* Parse DCEP only after SCTP validation and reassembly. */\n  usrsctp_conninput(sctp, buf, len, 0);')
    edit('sctp.c', '    case DATA_CHANNEL_PPID_CONTROL:\n      break;',
         '    case DATA_CHANNEL_PPID_CONTROL:\n'
         '      if (!(flags & MSG_EOR) || !data || !len || len > 1024) break;\n'
         '      if (sid == 0 && len == 1 && data[0] == DATA_CHANNEL_ACK && sctp->onchannelready) sctp->onchannelready(sctp->userdata);\n'
         '      else sctp_parse_data_channel_open(sctp, sid, data, len);\n      break;')
    edit('sctp.c', '      if (sctp->onmessage) {\n        sctp->onmessage(data, len, sctp->userdata, sid);',
         '      if (sctp->onmessage && data && len <= 16384 && (flags & MSG_EOR) && ppid == DATA_CHANNEL_PPID_DOMSTRING) {\n        sctp->onmessage(data, len, sctp->userdata, sid);')
    edit('sctp.c', '    sctp->sock = NULL;\n  }\n#endif\n}',
         '    sctp->sock = NULL;\n    usrsctp_deregister_address(sctp);\n  }\n#endif\n}')
    edit('agent.c', '      if (ice_candidate_from_description(&agent->remote_candidates[agent->remote_candidates_count], line_start, line_end) == 0) {',
         '      if (agent->remote_candidates_count >= AGENT_MAX_CANDIDATES) return;\n'
         '      if (ice_candidate_from_description(&agent->remote_candidates[agent->remote_candidates_count], line_start, line_end) == 0) {')
    edit('ice.c', '"%s %d %s %" PRIu32 " %s %" PRIu32 " typ %s"',
         '"%32s %d %32s %" PRIu32 " %45s %" PRIu32 " typ %15s"')
    edit('utils.c', '  srand(time(NULL));\n\n  for (i = 0; i < len; ++i) {\n    s[i] = alphanum[rand() % (sizeof(alphanum) - 1)];\n  }',
         '  for (i = 0; i < len; ++i) {\n    s[i] = alphanum[arc4random_uniform(sizeof(alphanum) - 1)];\n  }')
    edit('agent.c', '#include "stun.h"', '#include "stun.h"\n#include "CGXVoicePacket.h"')
    edit('agent.c', '    memcpy(stun_msg.buf, buf, ret);',
         '    if (!CGXVoiceValidateSTUN(buf, (size_t)ret)) return 0;\n'
         '    memset(&stun_msg, 0, sizeof(stun_msg));\n    memcpy(stun_msg.buf, buf, ret);')
    edit('stun.c', '  header->transaction_id[0] = htonl(CRC32_TABLE[1]);\n  header->transaction_id[1] = htonl(CRC32_TABLE[2]);\n  header->transaction_id[2] = htonl(CRC32_TABLE[3]);',
         '  arc4random_buf(header->transaction_id, sizeof(header->transaction_id));')
    edit('dtls_srtp.c', '      MBEDTLS_TLS_SRTP_AES128_CM_HMAC_SHA1_32,\n      MBEDTLS_TLS_SRTP_NULL_HMAC_SHA1_80,\n      MBEDTLS_TLS_SRTP_NULL_HMAC_SHA1_32,\n', '')
    certificate = ('  ret = dtls_srtp_selfsign_cert(dtls_srtp);\n'
                   '  if (ret != 0) {\n'
                   '    LOGE("dtls_srtp_selfsign_cert failed -0x%.4x", (unsigned int)-ret);\n'
                   '    return -1;\n  }\n')
    edit('dtls_srtp.c', certificate, '')
    # 3.x cookie_setup consumes this DRBG; selfsign seeds it before that first use.
    anchor = '  if (dtls_srtp->role == DTLS_SRTP_ROLE_SERVER) {\n    ret = mbedtls_ssl_config_defaults'
    edit('dtls_srtp.c', anchor, certificate + '\n' + anchor)
    edit('sctp.c', '    printf("DATA_CHANNEL_OPEN: Label=%s, sid=%d\\n", label_str, sid);',
         '    /* No server-controlled labels in application diagnostics. */')
    edit('sctp.c', '    if (length < 12 + label_length + protocol_length)',
         '    if (label_length >= sizeof(sctp->stream_table[0].label) || protocol_length > 255 || length < 12 + label_length + protocol_length)')
    edit('rtp.c', '#include "rtp.h"', '#include "rtp.h"\n#include "CGXVoicePacket.h"')
    edit('rtp.c', '  memcpy(rtp_encoder->buf + sizeof(RtpHeader), buf, size);',
         '  if (!buf || size > CONFIG_MTU - sizeof(RtpHeader)) return -1;\n'
         '  memcpy(rtp_encoder->buf + sizeof(RtpHeader), buf, size);')
    edit('rtp.c', '  RtpPacket* rtp_packet = (RtpPacket*)buf;\n'
                  '  if (rtp_decoder->on_packet != NULL)\n'
                  '    rtp_decoder->on_packet(rtp_packet->payload, size - sizeof(RtpHeader), rtp_decoder->user_data);',
         '  CGXVoiceRTP packet;\n  if (!CGXVoiceParseRTP(buf, size, &packet)) return -1;\n'
         '  if (rtp_decoder->on_packet != NULL)\n'
         '    rtp_decoder->on_packet((uint8_t*)packet.payload, packet.bytes, rtp_decoder->user_data);')
    # Realtime consent and audio-only answers.
    # An audio-only native offer needs no SDP-provided SSRC if authenticated RTP later identifies PT111.
    edit('peer_connection.c', 'if (ssrc == pc->remote_assrc) {',
         'if (ssrc == pc->remote_assrc || (!pc->remote_assrc && (pc->agent_buf[1] & 127) == 111 && pc->config.audio_codec == CODEC_OPUS)) {\n'
         '            if (!pc->remote_assrc) pc->remote_assrc = ssrc;')
    p = stage / 'peer_connection.c'
    p.write_text(p.read_text() + '\n/* Narrow private hooks; PeerConnection remains opaque to the app. */\n'
                 'int cgxrtc_peer_consent_pending(PeerConnection *pc){return pc->agent.binding_request_pending;}\n'
                 'int cgxrtc_peer_request_consent(PeerConnection *pc){return agent_send_binding_request(&pc->agent); }\n')
    patch = ''.join(''.join(difflib.unified_diff(old.splitlines(True), (stage / name).read_text().splitlines(True),
                    fromfile='a/src/' + name, tofile='b/src/' + name)) for name, old in sorted(originals.items()))
    (V / 'compatibility.patch').write_text(patch)
    return stage


def notices():
    """License texts of everything in libCGXRealtime.a, as bundled in Licenses/Realtime-Third-Party.txt."""
    files = [('libpeer', V / 'src/libpeer', 'LICENSE'),
             ('libsrtp', V / 'src/libpeer/third_party/libsrtp', 'LICENSE'),
             ('usrsctp', V / 'src/libpeer/third_party/usrsctp', 'LICENSE.md'),
             ('opus', V / 'src/opus', 'COPYING'),
             ('opus', V / 'src/opus', 'LICENSE_PLEASE_READ.txt'),
             ('mbedtls', MBED.parent / MBED.name, 'LICENSE')]
    parts = [f'{name} — {fname}\n\n' + (root / fname).read_text(errors='replace').strip() + '\n\n' for name, root, fname in files]
    deps.VOICE_NOTICES.write_text('\n'.join(parts))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--target', choices=['host', 'armv7'], required=True)
    target = ap.parse_args().target
    tool = json.loads(deps.MBED_BUILD.read_text())
    clang = tool['clang']
    flags = tool['hostFlags'] if target == 'host' else tool['armFlags']
    D = V / target
    if D.exists():
        shutil.rmtree(D)
    logs = D / 'logs'
    logs.mkdir(parents=True)
    commands = []

    def run(name, argv, cwd=R):
        p = subprocess.run(list(map(str, argv)), cwd=cwd, capture_output=True, text=True, timeout=900, env=ENV)
        (logs / (name + '.log')).write_text(p.stdout + p.stderr)
        commands.append({'name': name, 'exit': p.returncode})
        if p.returncode:
            raise SystemExit(name + '\n' + (p.stdout + p.stderr)[-5000:])
        return p.stdout

    peer_src = prepare()
    notices()

    # 2. Codec, SRTP and SCTP libraries.
    common = ['-DCMAKE_POLICY_VERSION_MINIMUM=3.5', '-DCMAKE_BUILD_TYPE=Release', '-DBUILD_SHARED_LIBS=OFF',
              '-DCMAKE_C_COMPILER=' + clang, '-DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY',
              '-DCMAKE_INSTALL_PREFIX=' + str(D / 'dist'), '-DCMAKE_C_FLAGS=' + ' '.join(flags)]
    if target == 'armv7':
        common += ['-DCMAKE_SYSTEM_NAME=Darwin', '-DCMAKE_SYSTEM_PROCESSOR=arm', '-DCMAKE_OSX_ARCHITECTURES=armv7',
                   '-DCMAKE_OSX_SYSROOT=' + str(deps.theos() / 'sdks/iPhoneOS6.1.sdk')]
    libraries = {
        'srtp': (V / 'src/libpeer/third_party/libsrtp', 'libsrtp2.a', ['-DTEST_APPS=OFF', '-DENABLE_OPENSSL=OFF', '-DENABLE_MBEDTLS=OFF']),
        'sctp': (V / 'src/libpeer/third_party/usrsctp', 'libusrsctp.a', ['-Dsctp_build_programs=OFF', '-Dsctp_werror=OFF', '-Dsctp_inet=OFF', '-Dsctp_inet6=OFF', '-Dsctp_debug=OFF']),
        'opus': (V / 'src/opus', 'libopus.a', ['-DOPUS_BUILD_TESTING=OFF', '-DOPUS_BUILD_PROGRAMS=OFF', '-DOPUS_FIXED_POINT=ON', '-DOPUS_DISABLE_INTRINSICS=ON', '-DOPUS_DNN=OFF']),
    }
    codec = []
    for name, (source, library, options) in libraries.items():
        build = D / name
        print('build', target, name, flush=True)
        run(name + '-configure', ['cmake', '-S', source, '-B', build, *common, *options])
        run(name + '-build', ['cmake', '--build', build, '--parallel', str(os.cpu_count() or 4)])
        run(name + '-install', ['cmake', '--install', build])
        found = list(build.rglob(library))
        assert len(found) == 1, (name, found)
        codec.append(found[0])

    # 3. Symbol names of this Mbed TLS configuration, then the renamed build.
    mbed_inc = ['-I' + str(MBED / 'include'), '-I' + str(MBED / 'library')]
    mbed_sources = sorted((MBED / 'library').glob('*.c')) + [R / 'support/voice-runtime/clock.c']
    config = '-DMBEDTLS_USER_CONFIG_FILE="' + str(VOICE_CONFIG) + '"'

    def compile_all(group, sources, extra):
        objects = D / group
        objects.mkdir(exist_ok=True)

        def one(src):
            kind = 'mbed-' if src.parent == MBED / 'library' else 'peer-' if src.parent == peer else 'own-'
            obj = objects / (kind + src.stem + '.o')
            run(group + '-' + kind + src.stem, [clang, *flags, *extra, '-c', src, '-o', obj])
            return obj
        with concurrent.futures.ThreadPoolExecutor(max_workers=os.cpu_count() or 4) as pool:
            return list(pool.map(one, sources))

    peer = D / 'peer'
    print('build', target, 'mbedtls symbol map', flush=True)
    plain = compile_all('plain-mbed', mbed_sources, [*mbed_inc, config, '-Wno-deprecated-declarations'])
    plain_archive = D / 'libmbedvoice-plain.a'
    run('plain-archive', ['/usr/bin/ar', 'rcs', plain_archive, *plain])
    names = sorted(set(re.findall(r'\b_((?:mbedtls_|psa_)[A-Za-z0-9_]+)$', run('symbols-before', ['nm', '-gU', plain_archive]), re.M)))
    assert len(names) > 500, len(names)
    prefix = D / 'tls-prefix.h'
    prefix.write_text('/* Generated private RTC TLS namespace. Never include from HTTP callers. */\n' +
                      ''.join('#define ' + n + ' cgxrtc_' + n + '\n' for n in names))

    # 4. libpeer, the renamed Mbed TLS and the app's own C files.
    shutil.copytree(peer_src, peer)
    includes = [*mbed_inc, '-I' + str(peer), '-I' + str(D / 'dist/include'), '-I' + str(R / 'ios/voice')]
    extra = ['-DCGX_VOICE_REALTIME_CONSENT=1', '-include', str(prefix), config, *DEFINES, '-Wno-deprecated-declarations']
    sources = mbed_sources + [p for p in sorted(peer.glob('*.c')) if p.name not in SKIPPED_PEER] + OWN
    print('build', target, 'realtime', flush=True)
    objects = compile_all('objects', sources, [*includes, *extra])
    archive = D / 'libCGXRealtime.a'
    run('archive', ['xcrun', 'libtool', '-static', '-o', archive, *objects, *codec])
    defined = run('symbols-after', ['nm', '-gU', archive])
    leaked = set(re.findall(r'\b_((?:mbedtls_|psa_)[A-Za-z0-9_]+)$', defined, re.M))
    assert not leaked, sorted(leaked)[:20]
    http = Path(tool[('host' if target == 'host' else 'armv7') + 'Archive']['path'])
    http_names = set(re.findall(r'\b_(\w+)$', run('http-symbols', ['nm', '-gU', http]), re.M))
    clash = http_names & set(re.findall(r'\b_(\w+)$', defined, re.M))
    assert not clash, sorted(clash)[:20]

    rel = lambda p: str(Path(p).relative_to(R))
    report = {'schema': 2, 'target': target, 'archive': str(archive), 'archiveSHA256': sha(archive),
              'prefix': str(prefix), 'prefixSHA256': sha(prefix), 'renamedSymbols': len(names),
              'HTTPArchive': str(http), 'HTTPArchiveSHA256': sha(http), 'symbolIntersection': [],
              'pins': {k: deps.pin(k)['commit'] for k in ('libpeer', 'libsrtp', 'usrsctp', 'opus')},
              'compatibilityPatchSHA256': sha(V / 'compatibility.patch'),
              'sources': {rel(p): sha(p) for p in sources},
              'dependencyArchives': {rel(p): sha(p) for p in codec},
              'headers': {rel(p): sha(p) for p in [*sorted((R / 'ios/voice').glob('*.h')), *sorted(peer.glob('*.h')), VOICE_CONFIG]},
              'includes': includes, 'defines': extra, 'flags': flags, 'commands': commands}
    (D / 'build.json').write_text(json.dumps(report, indent=2) + '\n')
    print('VOICE_REALTIME_BUILT', target, len(names), sha(archive))


if __name__ == '__main__':
    main()
