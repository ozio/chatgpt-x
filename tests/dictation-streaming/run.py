#!/usr/bin/env python3
"""Replay recorded dictation events with synthetic audio and network denied."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
API = ROOT / 'ios/api'
SOURCES = [
    API / 'transport/CGXWebSocketWire.m',
    API / 'dictation/CGXDictationWire.m',
    API / 'dictation/CGXDictationAudioCapture.m',
    API / 'dictation/CGXStreamingDictationProvider.m',
    API / 'CGXAPICore.m',
    API / 'CGXAPISchema.m',
    API / 'CGXAPIOperations.m',
    API / 'CGXAPIWire.m',
    API / 'models/CGXModelConfiguration.m',
    API / 'CGXAPIWebAdapter.m',
    API / 'conversation-catalog/CGXConversationCatalogPolicy.m',
    API / 'personalization/CGXPersonalizationPolicy.m',
    API / 'local-conversation/CGXLocalConversationProvider.m',
    API / 'attachments/CGXAttachmentPolicy.m',
    ROOT / 'ios/auth/CGXWebSession.m',
    ROOT / 'ios/auth/CGXWebCookies.m',
    ROOT / 'ios/chat/CGXChatNativePolicy.m',
    ROOT / 'ios/core/CGXContent.m',
    ROOT / 'ios/core/CGXFiles.m',
    Path(__file__).with_name('replay.m'),
]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--mbed-include', type=Path, default=ROOT /
                        '.artifacts/deps/mbedtls/mbedtls-3.6.7/include')
    parser.add_argument('--mbed-archive', type=Path, default=ROOT /
                        '.artifacts/deps/mbedtls/libmbed-host.a')
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    home = output / 'home'
    home.mkdir(mode=0o700, exist_ok=True)
    env = dict(os.environ, CFFIXED_USER_HOME=str(home),
               ASAN_OPTIONS='detect_leaks=0:abort_on_error=1',
               UBSAN_OPTIONS='halt_on_error=1')
    sdk = subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    flags = ['-isysroot', sdk, '-fno-modules', '-fno-objc-arc', '-fblocks',
             '-Wall', '-Wextra', '-Werror', '-Wno-deprecated-declarations',
             '-I', args.mbed_include, '-I', ROOT / 'ios/auth',
             '-DMBEDTLS_USER_CONFIG_FILE="' +
             str(ROOT / 'third-party/mbedtls/mbed-user-threaded.h') + '"']
    frameworks = [arg for name in ['Foundation', 'CoreFoundation', 'CFNetwork',
                                    'Security', 'ImageIO', 'CoreGraphics']
                  for arg in ['-framework', name]]

    for mode, extra in [
        ('host', []),
        ('sanitized', ['-fsanitize=address,undefined', '-g', '-O1', '-fno-omit-frame-pointer']),
    ]:
        binary = output / ('replay-' + mode)
        subprocess.run(['xcrun', 'clang', *flags, *extra, *SOURCES,
                        args.mbed_archive, *frameworks, '-lz', '-o', binary],
                       check=True, timeout=180)
        with tempfile.TemporaryDirectory(prefix=mode + '-', dir=output) as fixture:
            run = subprocess.run(
                ['/usr/bin/sandbox-exec', '-p', '(version 1)(allow default)(deny network*)',
                 binary, ROOT / 'contracts/native-api/contracts.json',
                 ROOT / 'contracts/local-conversation/contracts.json', fixture],
                env=env, check=True, stdout=subprocess.PIPE, text=True, timeout=180,
            )
            if not run.stdout.startswith('DICTATION_STREAMING_REPLAY_OK'):
                raise RuntimeError(f'{mode} replay did not report success')
            print(mode, run.stdout.strip(), flush=True)


if __name__ == '__main__':
    main()
