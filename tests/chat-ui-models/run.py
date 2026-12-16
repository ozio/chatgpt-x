#!/usr/bin/env python3
"""Replay the chat models against a synthetic backend on the Mac."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = Path(__file__).resolve().parent
SOURCES = [
    'ios/screens/common/CGXChatCapabilities.m',
    'ios/screens/common/CGXRequestOutcome.m',
    'ios/screens/generation/CGXGenerationPresentation.m',
    'ios/screens/attachments/CGXDraftAttachments.m',
    'ios/screens/attachments/CGXAttachmentDownloads.m',
    'ios/screens/attachments/CGXFilePresentation.m',
    'ios/screens/conversation-catalog/CGXConversationSearch.m',
    'ios/screens/conversation-catalog/CGXConversationSourceRows.m',
    'ios/screens/messages/CGXMessageTextScale.m',
    'ios/screens/account/CGXSignInNotice.m',
    'ios/screens/models/CGXModelCatalog.m',
    'ios/screens/translation/CGXTranslation.m',
    'ios/screens/generation/CGXGenerationActions.m',
    'ios/screens/dictation/CGXDictationModel.m',
    'ios/chat/CGXChatUIState.m',
    'ios/api/generation/CGXGenerationOperationCore.m',
    'ios/api/generation/CGXNativeGenerationProvider.m',
    'ios/api/models/CGXGenerationModelSelection.m',
    'ios/api/generation/CGXMessageGenerationPlan.m',
    'ios/api/generation/CGXRemoteOperationCore.m',
    'ios/api/generation/CGXChatOperationControls.m',
    'ios/api/generation/CGXStopGenerationRequest.m',
    'ios/api/conversation-catalog/CGXConversationSources.m',
    'ios/api/attachments/CGXAttachmentProvider.m',
    'ios/api/attachments/CGXAttachmentPolicy.m',
    'ios/api/dictation/CGXChatOperationControls+Dictation.m',
    'ios/api/dictation/CGXDictationUpload.m',
    'ios/api/content/CGXContentAccessibility.m',
    'ios/api/CGXAPICore.m',
    'ios/api/CGXAPISchema.m',
    'ios/api/CGXAPIOperations.m',
    'ios/api/CGXAPISessionProvider.m',
    'ios/api/CGXAPILocalProvider.m',
    'ios/api/CGXAPIWire.m',
    'ios/api/models/CGXModelConfiguration.m',
    'ios/auth/CGXWebSession.m',
    'ios/auth/CGXWebCookies.m',
    'ios/chat/CGXChatNativePolicy.m',
    'ios/chat/CGXChatNativeHTTP.m',
    'ios/chat/CGXIncident.m',
    'ios/core/CGXContent.m',
    'ios/core/CGXFiles.m',
]
FRAMEWORKS = ('Foundation', 'CoreFoundation', 'CFNetwork', 'Security', 'ImageIO', 'CoreGraphics')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    transport = json.loads((ROOT / '.artifacts/deps/mbedtls/build.json').read_text())
    feature_contract = json.loads((FIXTURE / 'features.json').read_text())
    expected = {operation for feature in feature_contract['selected'] for operation in feature['operations']}
    compile_flags = (
        '-fno-objc-arc', '-fblocks', '-Wall', '-Wextra', '-Werror', '-Wno-deprecated-declarations',
        '-Iios/auth', '-Iios', '-Iios/api',
        *transport['includeFlags'],
    )
    framework_flags = [flag for framework in FRAMEWORKS for flag in ('-framework', framework)]
    variants = {
        'host': (),
        'sanitized': ('-fsanitize=address,undefined', '-fno-omit-frame-pointer', '-g', '-O1'),
    }
    previous = None
    for name, flags in variants.items():
        binary = output / name
        subprocess.run([transport['clang'], *transport['hostFlags'], *compile_flags, *flags, *SOURCES,
                        str(FIXTURE / 'replay.m'), transport['hostArchive']['path'], *framework_flags,
                        '-lz', '-o', binary], cwd=ROOT, check=True)
        with tempfile.TemporaryDirectory(dir=output) as storage:
            replay = subprocess.run(['/usr/bin/sandbox-exec', '-p', '(version 1)(allow default)(deny network*)',
                                     binary, 'contracts/native-api/contracts.json', storage],
                                    cwd=ROOT, check=True, text=True, stdout=subprocess.PIPE,
                                    env=dict(os.environ, ASAN_OPTIONS='detect_leaks=0:abort_on_error=1',
                                             UBSAN_OPTIONS='halt_on_error=1'))
        summary, operation_result = replay.stdout.splitlines()
        assert summary.startswith('CHAT_UI_MODELS_REPLAY_OK') and 'effortIntegration=verified' in summary
        operations = json.loads(operation_result.removeprefix('CHAT_UI_MODEL_OPERATIONS '))
        assert expected.issubset(operations), sorted(expected - set(operations))
        assert previous is None or operations == previous
        previous = operations
        (output / f'{name}-operations.json').write_text(json.dumps(operations, indent=2) + '\n')
        print(name, summary, flush=True)


if __name__ == '__main__':
    main()
