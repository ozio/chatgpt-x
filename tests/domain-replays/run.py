#!/usr/bin/env python3
"""Exercise native operation providers with synthetic data and network denied."""
import argparse
import base64
import json
import os
from pathlib import Path
import subprocess
import tempfile
import wave


ROOT = Path(__file__).resolve().parents[2]
API = ROOT / 'ios/api'
CONTRACTS = ROOT / 'contracts'
CATALOG = 'conversation-catalog'
CATALOG_CONTRACT = CONTRACTS / 'conversation-catalog/contracts.json'
PERSONALIZATION_CONTRACT = CONTRACTS / 'personalization/contracts.json'

COMMON = [
    API / 'CGXAPICore.m',
    API / 'CGXAPISchema.m',
    API / 'CGXAPIOperations.m',
    API / 'CGXAPILocalProvider.m',
    API / 'CGXAPIWire.m',
    API / 'conversation-catalog/CGXConversationCatalogCore.m',
    API / 'conversation-catalog/CGXConversationCatalogPolicy.m',
    API / 'generation/CGXGenerationOperationCore.m',
    API / 'generation/CGXRemoteOperationCore.m',
    ROOT / 'ios/core/CGXContent.m',
]
GENERATION_HELPERS = [
    API / 'generation/CGXMessageGenerationPlan.m',
    API / 'conversation-catalog/CGXConversationSources.m',
]
SCOPED = [
    API / 'personalization/CGXPersonalizationCore.m',
    API / 'personalization/CGXPersonalizationPolicy.m',
    *GENERATION_HELPERS,
    API / 'attachments/CGXAttachmentPolicy.m',
    ROOT / 'ios/chat/CGXChatNativePolicy.m',
]
ATTACHMENT_PROVIDER = [
    API / 'attachments/CGXAttachmentProvider.m',
    ROOT / 'ios/core/CGXFiles.m',
]
SUBSCRIPTION_POLICY = API / 'account-subscription/CGXAccountSubscriptionPolicy.m'
CONTENT_POLICY = API / 'conversation-content-actions/CGXConversationContentPolicy.m'

SUITES = {
    'local-transcription': (
        [API / 'offline-transcription/CGXOfflineTranscriptionEngine.m',
         API / 'offline-transcription/CGXOfflineTranscriptionProvider.m',
         API / 'offline-transcription/CGXOfflineTranscriptionRegistry.m',
         ROOT / 'ios/core/CGXFiles.m'],
        [],
        'LOCAL_TRANSCRIPTION_REPLAY_OK',
    ),
    'device-integrations': (
        SCOPED + ATTACHMENT_PROVIDER + [
            API / 'device-integrations/CGXDeviceIntegrationRegistry.m',
            API / 'device-integrations/CGXDeviceIntegrationProvider.m',
            API / 'video/CGXLocalVideoFile.m',
            API / 'device-conversation-media/CGXDeviceConversationMediaRegistry.m',
            API / 'conversation-content-actions/CGXConversationContentRegistry.m',
            API / 'images/CGXConversationContentRender.m',
        ],
        [],
        'DEVICE_INTEGRATIONS_REPLAY_OK',
    ),
    'content-tools': (
        SCOPED + ATTACHMENT_PROVIDER + [
            API / 'content-tools/CGXContentToolsPolicy.m',
            API / 'content-tools/CGXContentToolsProvider.m',
            API / 'content-tools/CGXContentToolsRegistry.m',
            API / 'media/CGXSpeechAudioDecoder.m',
        ],
        [],
        'CONTENT_TOOLS_REPLAY_OK',
    ),
    'passkeys': (
        [API / 'passkeys/CGXPasskeyManagementPolicy.m',
         API / 'passkeys/CGXPasskeyManagementProvider.m',
         API / 'passkeys/CGXPasskeyManagementRegistry.m'],
        [],
        'PASSKEYS_REPLAY_OK',
    ),
    'group-conversations': (
        SCOPED + [
            API / 'group-conversations/CGXGroupConversationPolicy.m',
            API / 'group-conversations/CGXGroupConversationProvider.m',
            API / 'group-conversations/CGXGroupConversationCore.m',
        ],
        [CONTRACTS / 'group-conversations/contracts.json'],
        'GROUP_CONVERSATIONS_REPLAY_OK',
    ),
    'shared-library': (
        SCOPED + [
            API / 'shared-library/CGXSharedLibraryPolicy.m',
            API / 'shared-library/CGXSharedLibraryProvider.m',
        ],
        [CONTRACTS / 'shared-library/contracts.json'],
        'SHARED_LIBRARY_REPLAY_OK',
    ),
    'study-tools': (
        SCOPED + [
            API / 'study-tools/CGXStudyAndLearningPolicy.m',
            API / 'study-tools/CGXStudyAndLearningProvider.m',
            API / 'study-tools/CGXStudyAndLearningStore.m',
        ],
        [CONTRACTS / 'study-tools/contracts.json'],
        'STUDY_TOOLS_REPLAY_OK',
    ),
    'account-governance': (
        SCOPED + [
            API / 'account-governance/CGXAccountGovernancePolicy.m',
            API / 'account-governance/CGXAccountGovernanceProvider.m',
            API / 'account-governance/CGXAccountGovernanceCore.m',
        ],
        [CONTRACTS / 'account-governance/contracts.json'],
        'ACCOUNT_GOVERNANCE_REPLAY_OK',
    ),
    'family-safety': (
        SCOPED + [
            API / 'family-safety/CGXFamilySafetyPolicy.m',
            API / 'family-safety/CGXFamilySafetyProvider.m',
            API / 'family-safety/CGXFamilySafetyStore.m',
        ],
        [CONTRACTS / 'family-safety/contracts.json'],
        'FAMILY_SAFETY_REPLAY_OK',
    ),
    'device-conversation-media': (
        SCOPED + ATTACHMENT_PROVIDER + [
            API / 'device-conversation-media/CGXDeviceConversationMediaProvider.m',
            API / 'device-conversation-media/CGXDeviceConversationMediaRegistry.m',
        ],
        [],
        'DEVICE_CONVERSATION_MEDIA_REPLAY_OK',
    ),
    'conversation-content-actions': (
        SCOPED + ATTACHMENT_PROVIDER + [
            CONTENT_POLICY,
            API / 'conversation-content-actions/CGXConversationContentProvider.m',
            API / 'personalization/CGXConversationContent+MemoryAndPresentation.m',
            API / 'writing/CGXConversationContent+WritingAndCanvas.m',
            API / 'images/CGXConversationContent+Images.m',
            API / 'workspace-integrations/CGXConversationContent+ConnectorAuthorization.m',
            API / 'app-blocks/CGXConversationContent+AppBlocks.m',
            API / 'mail/CGXMailComposer.m',
            API / 'conversation-content-actions/CGXConversationContentRegistry.m',
            API / 'images/CGXConversationContentRender.m',
        ],
        [],
        'CONVERSATION_CONTENT_ACTIONS_REPLAY_OK',
    ),
    'conversation-content-transport': (
        SCOPED + [CONTENT_POLICY, API / 'conversation-content-actions/CGXConversationContentNetwork.m'],
        [],
        'CONVERSATION_CONTENT_TRANSPORT_REPLAY_OK',
    ),
    'account-subscription': (
        [SUBSCRIPTION_POLICY,
         API / 'account-subscription/CGXAccountSubscriptionProvider.m',
         API / 'account-subscription/CGXAccountSubscriptionRegistry.m'],
        [],
        'ACCOUNT_SUBSCRIPTION_REPLAY_OK',
    ),
    'account-subscription-transport': (
        [SUBSCRIPTION_POLICY, API / 'account-subscription/CGXAccountSubscriptionNetwork.m'],
        [],
        'ACCOUNT_SUBSCRIPTION_TRANSPORT_REPLAY_OK',
    ),
    'personal-preferences-policy': (
        SCOPED + [
            SUBSCRIPTION_POLICY,
            API / 'personalization/CGXPersonalPreferencesPolicy.m',
            API / 'personalization/CGXPersonalizationProvider.m',
            API / 'account-privacy/CGXAccountPrivacyProvider.m',
            API / 'account-privacy/CGXAccountPrivacyPolicy.m',
        ],
        [PERSONALIZATION_CONTRACT, CONTRACTS / 'account-privacy/contracts.json'],
        'PERSONAL_PREFERENCES_POLICY_REPLAY_OK',
    ),

    'chat-feature-extensions': (
        SCOPED + [
            API / 'group-conversations/CGXGroupConversationPolicy.m',
            API / 'skill-autocomplete/CGXSkillAutocompletePolicy.m',
            API / 'chat-feature-extensions/CGXChatFeatureRegistry.m',
            API / 'chat-feature-extensions/CGXChatFeatureProvider.m',
            API / 'composer/CGXChatFeatureProvider+Composer.m',
            API / 'skills/CGXChatFeatureProvider+Skills.m',
            API / 'codex/CGXChatFeatureProvider+CodexCatalog.m',
            API / 'images/CGXChatFeatureProvider+ImageLibrary.m',
            API / 'read-aloud/CGXChatFeatureProvider+ReadAloud.m',
            API / 'transport/CGXChatFeatureHTTPClient.m',
            API / 'media/CGXSpeechAudioDecoder.m',
            ROOT / 'ios/core/CGXFiles.m',
            ROOT / 'tests/chat-feature-extensions/network-stubs.m',
        ],
        [],
        'CHAT_FEATURE_EXTENSIONS_REPLAY_OK',
    ),
    'share-preparation': (
        SCOPED + [
            API / 'conversation-services/CGXConversationServicesCore.m',
            API / 'library/CGXRemoteLibraryPolicy.m',
            API / 'projects/CGXProjectConversationPolicy.m',
            API / 'account-privacy/CGXAccountPrivacyPolicy.m',
            API / 'conversation-tools/CGXConversationToolsPolicy.m',
            API / 'local-conversation/CGXLocalConversationProvider.m',
            ROOT / 'ios/core/CGXFiles.m',
            ROOT / 'ios/chat/CGXChatUIState.m',
            ROOT / 'ios/screens/conversation-sharing/CGXSharePreparation.m',
            ROOT / 'ios/screens/common/CGXOperationAccess.m',
            ROOT / 'ios/screens/common/CGXRequestOutcome.m',
        ],
        [],
        'SHARE_PREPARATION_REPLAY_OK',
    ),
    'account-feature-admission': (
        SCOPED + [
            API / 'account-features/CGXAccountFeatureAdmission.m',
            API / 'account-features/CGXAccountFeatureCore.m',
            API / 'conversation-services/CGXConversationServicesCore.m',
            API / 'library/CGXRemoteLibraryPolicy.m',
            API / 'projects/CGXProjectConversationPolicy.m',
            API / 'account-privacy/CGXAccountPrivacyPolicy.m',
            API / 'conversation-tools/CGXConversationToolsPolicy.m',
            API / 'local-conversation/CGXLocalConversationProvider.m',
            API / 'account-sessions/CGXAccountSessionsPolicy.m',
            API / 'conversation-access/CGXConversationAccessPolicy.m',
            API / 'workspace-integrations/CGXWorkspaceIntegrationPolicy.m',
            API / 'work-handoff/CGXWorkHandoffPolicy.m',
            API / 'workspace-collections/CGXWorkspaceCollectionPolicy.m',
            API / 'account-controls/CGXAccountControlsPolicy.m',
            API / 'conversation-configuration/CGXConversationConfigurationPolicy.m',
            ROOT / 'ios/chat/CGXInstalledState.m',
            ROOT / 'ios/core/CGXFiles.m',
        ],
        [CONTRACTS / 'account-features/admission.json'],
        'ACCOUNT_FEATURE_ADMISSION_REPLAY_OK',
    ),
    'conversation-configuration': (
        SCOPED + [
            API / 'conversation-configuration/CGXConversationConfigurationPolicy.m',
            API / 'conversation-configuration/CGXConversationConfigurationProvider.m',
            API / 'models/CGXModelConfiguration.m',
            API / 'conversation-configuration/CGXConversationConfigurationAssets.m',
            API / 'voice-settings/CGXVoiceSessionPresentation.m',
            ROOT / 'ios/core/CGXFiles.m',
        ],
        [CONTRACTS / 'conversation-configuration/contracts.json'],
        'CONVERSATION_CONFIGURATION_REPLAY_OK',
    ),
    'workspace-collections': (
        SCOPED + [
            API / 'workspace-collections/CGXWorkspaceCollectionPolicy.m',
            API / 'workspace-collections/CGXWorkspaceCollectionProvider.m',
        ],
        [CONTRACTS / 'workspace-collections/contracts.json'],
        'WORKSPACE_COLLECTIONS_REPLAY_OK',
    ),
    'account-controls': (
        SCOPED + [
            API / 'account-controls/CGXAccountControlsPolicy.m',
            API / 'account-controls/CGXAccountControlsProvider.m',
        ],
        [CONTRACTS / 'account-controls/contracts.json'],
        'ACCOUNT_CONTROLS_REPLAY_OK',
    ),
    'workspace-integrations': (
        [
            *GENERATION_HELPERS,
            API / 'attachments/CGXAttachmentPolicy.m',
            ROOT / 'ios/chat/CGXChatNativePolicy.m',
            API / 'workspace-integrations/CGXWorkspaceIntegrationPolicy.m',
            API / 'workspace-integrations/CGXWorkspaceIntegrationProvider.m',
            API / 'work-handoff/CGXWorkHandoffPolicy.m',
        ],
        [CONTRACTS / 'workspace-integrations/contracts.json'],
        'WORKSPACE_INTEGRATIONS_REPLAY_OK',
    ),
    'account-sessions': (
        [
            API / 'account-sessions/CGXAccountSessionsPolicy.m',
            API / 'account-sessions/CGXAccountSessionsProvider.m',
            API / 'account-sessions/CGXAccountSessionsCore.m',
        ],
        [CONTRACTS / 'account-sessions/contracts.json'],
        'ACCOUNT_SESSIONS_REPLAY_OK',
    ),
    'locked-conversations': (
        [
            API / 'conversation-access/CGXConversationAccessCore.m',
            API / 'conversation-access/CGXConversationAccessProvider.m',
            API / 'conversation-access/CGXConversationAccessPolicy.m',
        ],
        [CONTRACTS / 'conversation-access/contracts.json'],
        'LOCKED_CONVERSATIONS_REPLAY_OK',
    ),
    CATALOG: (
        [API / 'conversation-catalog/CGXConversationCatalogProvider.m'],
        [CATALOG_CONTRACT],
        'CONVERSATION_CATALOG_REPLAY_OK',
    ),
    'personalization': (
        [
            API / 'conversation-catalog/CGXConversationCatalogProvider.m',
            API / 'personalization/CGXPersonalizationCore.m',
            API / 'personalization/CGXPersonalizationPolicy.m',
            API / 'personalization/CGXPersonalizationProvider.m',
        ],
        [CATALOG_CONTRACT, PERSONALIZATION_CONTRACT],
        'PERSONALIZATION_REPLAY_OK',
    ),
    'account-privacy': (
        [
            API / 'personalization/CGXPersonalizationCore.m',
            API / 'personalization/CGXPersonalizationPolicy.m',
            API / 'account-privacy/CGXAccountPrivacyCore.m',
            API / 'account-privacy/CGXAccountPrivacyPolicy.m',
            API / 'account-privacy/CGXAccountPrivacyProvider.m',
        ],
        [CATALOG_CONTRACT, PERSONALIZATION_CONTRACT, CONTRACTS / 'account-privacy/contracts.json'],
        'ACCOUNT_PRIVACY_REPLAY_OK',
    ),
    'conversation-tools': (
        [
            API / 'conversation-tools/CGXDataAnalysisPayload.m',
            API / 'conversation-tools/CGXConversationToolsPolicy.m',
            API / 'conversation-tools/CGXConversationToolsProvider.m',
            *GENERATION_HELPERS,
            API / 'attachments/CGXAttachmentPolicy.m',
            ROOT / 'ios/chat/CGXChatNativePolicy.m',
        ],
        [CONTRACTS / 'conversation-tools/contracts.json'],
        'CONVERSATION_TOOLS_REPLAY_OK',
    ),
    'local-conversation': (
        [
            API / 'local-conversation/CGXLocalConversationProvider.m',
            API / 'media/CGXLocalMediaDevice.m',
            API / 'personalization/CGXPersonalizationPolicy.m',
            *GENERATION_HELPERS,
            API / 'attachments/CGXAttachmentPolicy.m',
            ROOT / 'ios/chat/CGXChatNativePolicy.m',
            ROOT / 'ios/core/CGXFiles.m',
        ],
        [CONTRACTS / 'local-conversation/contracts.json'],
        'LOCAL_CONVERSATION_REPLAY_OK',
    ),
    'conversation-services': (
        SCOPED + [
            API / 'conversation-services/CGXConversationServicesCore.m',
            API / 'conversation-services/CGXConversationServiceAdmission.m',
            API / 'conversation-catalog/CGXConversationCatalogProvider.m',
            API / 'personalization/CGXPersonalizationProvider.m',
            API / 'library/CGXRemoteLibraryPolicy.m',
            API / 'library/CGXRemoteLibraryProvider.m',
            API / 'projects/CGXProjectConversationPolicy.m',
            API / 'projects/CGXProjectConversationProvider.m',
            API / 'account-privacy/CGXAccountPrivacyPolicy.m',
            API / 'account-privacy/CGXAccountPrivacyProvider.m',
            API / 'conversation-tools/CGXConversationToolsPolicy.m',
            API / 'conversation-tools/CGXConversationToolsProvider.m',
            API / 'conversation-tools/CGXDataAnalysisPayload.m',
            API / 'local-conversation/CGXLocalConversationProvider.m',
            API / 'attachments/CGXAttachmentProvider.m',
            API / 'dictation/CGXDictationUpload.m',
            API / 'generation/CGXNativeGenerationProvider.m',
            API / 'models/CGXGenerationModelSelection.m',
            API / 'generation/CGXChatOperationControls.m',
            API / 'dictation/CGXChatOperationControls+Dictation.m',
            API / 'generation/CGXStopGenerationRequest.m',
            ROOT / 'ios/core/CGXFiles.m',
        ],
        [],
        'CONVERSATION_SERVICES_REPLAY_OK',
    ),
    'project-conversations': (
        SCOPED + [
            API / 'projects/CGXProjectConversationPolicy.m',
            API / 'projects/CGXProjectConversationProvider.m',
        ],
        [CATALOG_CONTRACT, PERSONALIZATION_CONTRACT, CONTRACTS / 'projects/conversation-contracts.json'],
        'PROJECT_CONVERSATION_REPLAY_OK',
    ),
    'remote-library': (
        SCOPED + [
            API / 'library/CGXRemoteLibraryPolicy.m',
            API / 'library/CGXRemoteLibraryProvider.m',
            API / 'attachments/CGXAttachmentProvider.m',
            API / 'dictation/CGXDictationUpload.m',
            API / 'generation/CGXNativeGenerationProvider.m',
            API / 'models/CGXGenerationModelSelection.m',
            API / 'generation/CGXChatOperationControls.m',
            API / 'dictation/CGXChatOperationControls+Dictation.m',
            API / 'generation/CGXStopGenerationRequest.m',
            API / 'CGXAPIWebAdapter.m',
            API / 'CGXAPISessionProvider.m',
            ROOT / 'ios/auth/CGXWebSession.m',
            ROOT / 'ios/auth/CGXWebCookies.m',
            ROOT / 'ios/core/CGXFiles.m',
        ],
        [CATALOG_CONTRACT, PERSONALIZATION_CONTRACT, CONTRACTS / 'library/remote-file-contracts.json'],
        'REMOTE_LIBRARY_REPLAY_OK',
    ),
}
EXTRA_INPUTS = {
    'local-conversation': [ROOT / 'ios/app/Resources/Icon-Small.png'],
    'account-feature-admission': [CONTRACTS],
    'chat-feature-extensions': [ROOT],
    'conversation-content-actions': [ROOT],
    'device-integrations': [ROOT],
    'content-tools': [ROOT],
}

EXTRA_FRAMEWORKS = {
    'chat-feature-extensions': ('AudioToolbox',),
    'content-tools': ('AudioToolbox',),
    'device-integrations': ('AVFoundation', 'CoreMedia'),
    'local-transcription': ('AudioToolbox',),
}
CONVERSATION_CONTRACTS = [
    CATALOG_CONTRACT,
    PERSONALIZATION_CONTRACT,
    CONTRACTS / 'library/remote-file-contracts.json',
    CONTRACTS / 'projects/conversation-contracts.json',
    CONTRACTS / 'account-privacy/contracts.json',
    CONTRACTS / 'conversation-tools/contracts.json',
    CONTRACTS / 'local-conversation/contracts.json',
]


def write_configuration_assets(directory):
    audio = directory / 'preview.wav'
    with wave.open(str(audio), 'wb') as stream:
        stream.setparams((1, 2, 8000, 0, 'NONE', 'not compressed'))
        stream.writeframes(b'\0' * 16000)
    scan = directory / 'scan.png'
    scan.write_bytes(base64.b64decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='))
    return [audio, scan]


def write_conversation_base(path):
    """Form the registry passed to the account capability leaf fixtures."""
    merged = {'schemaVersion': 1, 'types': {}, 'operations': [], 'featureMap': []}
    operations = set()
    features = set()
    for source in (CONTRACTS / 'native-api/contracts.json', *CONVERSATION_CONTRACTS):
        registry = json.loads(source.read_text())
        assert registry['schemaVersion'] == merged['schemaVersion']
        assert not (merged['types'].keys() & registry['types'].keys())
        merged['types'].update(registry['types'])
        for operation in registry['operations']:
            assert operation['id'] not in operations
            operations.add(operation['id'])
            merged['operations'].append(operation)
        for feature in registry['featureMap']:
            assert feature['featureId'] not in features
            features.add(feature['featureId'])
            merged['featureMap'].append(feature)
    path.write_text(json.dumps(merged))
    return path


def write_recognizer_inputs(directory, build):
    fixtures = directory / 'speech-fixtures'
    fixtures.mkdir()
    source = Path(build['sourceDirectory']) / 'test/data/goforward.raw'
    samples = source.read_bytes()
    speech = fixtures / 'goforward.wav'
    for name, frames in ((speech, samples), (fixtures / 'silence.wav', bytes(32000)),
                         (fixtures / 'too-long.wav', bytes(16000 * 31 * 2))):
        with wave.open(str(name), 'wb') as stream:
            stream.setparams((1, 2, 16000, 0, 'NONE', 'not compressed'))
            stream.writeframes(frames)
    (fixtures / 'malformed.wav').write_bytes(b'RIFF\xff\xff\xff\xffWAVEbad')
    # afconvert ships with macOS, so the fixtures need no extra host tools.
    # Apple's AAC at 16 kHz tops out at 48 kbit/s, which turns "years" into
    # "meters"; at 44.1 kHz and 96 kbit/s the words survive, as from a phone.
    for target, options in (('goforward.m4a', ('-f', 'm4af', '-d', 'aac@44100', '-b', '96000')),
                            ('stereo.wav', ('-f', 'WAVE', '-d', 'LEI16@44100', '-c', '2'))):
        subprocess.run(['afconvert', *options, speech, fixtures / target], check=True)
    return [fixtures, Path(build['modelDirectory'])]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('suite', choices=SUITES)
    parser.add_argument('output', type=Path)
    parser.add_argument('--mbed-include', type=Path,
                        default=ROOT / '.artifacts/deps/mbedtls/mbedtls-3.6.7/include')
    parser.add_argument('--mbed-archive', type=Path,
                        default=ROOT / '.artifacts/deps/mbedtls/libmbed-host.a')
    parser.add_argument('--recognizer-build', type=Path)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    home = output / 'home'
    home.mkdir(mode=0o700, exist_ok=True)
    sdk = subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
    flags = ['-isysroot', sdk, '-fno-modules', '-fno-objc-arc', '-fblocks', '-Wall', '-Wextra',
             '-Werror', '-Wno-deprecated-declarations', '-I', ROOT / 'ios/auth', '-I', args.mbed_include]
    frameworks = [arg for name in ('Foundation', 'CoreFoundation', 'CFNetwork',
                                   'Security', 'ImageIO', 'CoreGraphics', *EXTRA_FRAMEWORKS.get(args.suite, ()))
                  for arg in ('-framework', name)]
    sources, contracts, marker = SUITES[args.suite]
    replay = ROOT / 'tests' / args.suite / 'replay.m'
    env = dict(os.environ, CFFIXED_USER_HOME=str(home),
               ASAN_OPTIONS='detect_leaks=0:abort_on_error=1', UBSAN_OPTIONS='halt_on_error=1')
    recognizer = None
    if args.suite == 'local-transcription':
        build = args.recognizer_build
        if build is None:
            build = ROOT / '.artifacts/deps/pocketsphinx/build.json'
        recognizer = json.loads(build.read_text())
    for mode, extra in (
        ('host', []),
        ('sanitized', ['-fsanitize=address,undefined', '-g', '-O1', '-fno-omit-frame-pointer']),
    ):
        binary = output / ('replay-' + mode)
        recognizer_flags = recognizer['includeFlags'][mode] if recognizer else []
        recognizer_archives = [recognizer['archives'][mode]] if recognizer else []
        subprocess.run(['xcrun', 'clang', *flags, *extra, *recognizer_flags, *COMMON, *sources, replay,
                        args.mbed_archive, *recognizer_archives, *frameworks, '-lobjc', '-lz', '-o', binary],
                       check=True, timeout=180)
        with tempfile.TemporaryDirectory(prefix=mode + '-', dir=output) as fixture:
            base = CONTRACTS / 'native-api/contracts.json'
            if args.suite in {'workspace-collections', 'account-controls', 'account-feature-admission'}:
                base = write_conversation_base(Path(fixture) / 'conversation-registry.json')
            inputs = EXTRA_INPUTS.get(args.suite, ())
            if args.suite == 'conversation-configuration':
                inputs = write_configuration_assets(Path(fixture))
            if recognizer:
                inputs = write_recognizer_inputs(Path(fixture), recognizer)

            run = subprocess.run(
                ['/usr/bin/sandbox-exec', '-p', '(version 1)(allow default)(deny network*)',
                 binary, base, *contracts, fixture,
                 *inputs],
                env=env, check=True, stdout=subprocess.PIPE, text=True, timeout=180,
            )
            if not run.stdout.startswith(marker):
                raise RuntimeError(f'{args.suite} {mode} replay did not report success')
            print(mode, run.stdout.strip(), flush=True)


if __name__ == '__main__':
    main()
