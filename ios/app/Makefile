THEOS ?= $(HOME)/theos
THEOS_LEGACY_PREFIX ?= $(THEOS)/toolchain/legacy
TARGET := iphone:clang:6.1:6.0
ARCHS := armv7
DEBUG := 0
FINALPACKAGE := 1
TARGET_STRIP := $(THEOS_LEGACY_PREFIX)/bin/arm-apple-darwin11-strip
TARGET_CODESIGN_ALLOCATE := $(THEOS_LEGACY_PREFIX)/bin/arm-apple-darwin11-codesign_allocate
TARGET_CODESIGN_FLAGS := -S -Hsha1
include $(THEOS)/makefiles/common.mk
CGXKIT_DIR := ../ui
include $(THEOS_PROJECT_DIR)/$(CGXKIT_DIR)/CGXKit.mk
APPLICATION_NAME := ChatGPTX
ChatGPTX_FILES := main.m ../chat/CGXChatCoordinator.m ../chat/CGXChatEngine.m ../chat/CGXStartupDiagnostics.m ../chat/CGXStartupUpload.m ../chat/CGXIncident.m ../chat/CGXChatRootController.m ../chat/CGXChatConversationController.m ../chat/CGXChatSessionController.m ../chat/CGXChatUIState.m ../chat/CGXChatScreens.m ../chat/CGXChatWelcomeController.m ../chat/CGXChatNativeProvider.m ../chat/CGXChatPreparation.m ../chat/CGXChatWebPreparation.m ../chat/CGXChatNativeHTTP.m ../chat/CGXChatNativePolicy.m ../chat/CGXChatRecoveryStore.m ../api/CGXAPICore.m ../api/CGXAPISchema.m ../api/CGXAPIOperations.m ../api/CGXAPILocalProvider.m ../api/CGXAPISessionProvider.m ../api/CGXAPIHTTP.m ../api/CGXAPIWire.m ../api/CGXAPIWebAdapter.m ../core/CGXContent.m ../auth/CGXWebSession.m ../auth/CGXWebStore.m ../auth/CGXWebCookies.m ../auth/CGXWebTransport.m ../auth/CGXWebHTTP.m
ChatGPTX_FILES += ../auth/CGXWebLoginController.m ../chat/CGXAppRelease.m ../chat/CGXAppUpdates.m
ChatGPTX_FILES += $(wildcard ../webport/*.m) $(wildcard ../webport/*.c)
ChatGPTX_FILES += ../chat/CGXChatFavicons.m ../chat/CGXChatRemoteImages.m ../chat/CGXChatPictureActions.m ../chat/CGXInstalledState.m ../chat/CGXChatPreparationFactory.m $(wildcard ../chat/stock/*.m)
ChatGPTX_FILES += $(wildcard ../screens/generation/*.m) $(wildcard ../screens/messages/*.m) $(wildcard ../screens/dictation/*.m) $(wildcard ../api/dictation/*.m) ../core/CGXAudio.m
ChatGPTX_FILES += $(foreach module,common conversation-catalog account models translation settings personalization,$(wildcard ../screens/$(module)/*.m)) $(wildcard ../api/session/*.m) $(wildcard ../api/attachments/*.m) $(wildcard ../api/generation/*.m) $(wildcard ../api/models/*.m) ../core/CGXFiles.m
# Conversation services, its domain providers and the associated UI.
ChatGPTX_FILES += $(wildcard ../api/conversation-services/*.m) $(wildcard ../api/local-conversation/*.m) $(wildcard ../api/media/*.m) $(wildcard ../api/conversation-catalog/*.m) $(wildcard ../api/personalization/*.m) $(wildcard ../api/account-privacy/*.m) $(wildcard ../api/conversation-tools/*.m) $(wildcard ../api/projects/*.m) $(wildcard ../api/library/*.m) $(wildcard ../screens/conversation-interactions/*.m) $(foreach module,images composer conversation-sharing,$(wildcard ../screens/$(module)/*.m))
ChatGPTX_FILES += $(wildcard ../screens/attachments/*.m) $(wildcard ../api/content/*.m) $(wildcard ../api/transport/*.m)
# Account feature providers use the bundled admission rules.
ChatGPTX_FILES += $(foreach m,conversation-access workspace-integrations work-handoff workspace-collections account-controls account-sessions conversation-configuration account-features voice-settings,$(wildcard ../api/$(m)/*.m)) $(foreach module,workspace-integrations voice-settings,$(wildcard ../screens/$(module)/*.m)) $(foreach module,library projects tasks,$(wildcard ../screens/$(module)/*.m)) $(wildcard ../screens/conversation-access/*.m) $(wildcard ../screens/account-sessions/*.m) $(wildcard ../screens/gpts/*.m) $(wildcard ../screens/account-privacy/*.m)
ChatGPTX_FILES += $(foreach module,chat-feature-extensions composer skills images read-aloud,$(wildcard ../api/$(module)/*.m)) $(foreach module,skills codex,$(wildcard ../screens/$(module)/*.m)) ../api/skill-autocomplete/CGXSkillAutocompletePolicy.m
ChatGPTX_FILES += $(wildcard ../api/voice-realtime/*.m) ../voice/CGXRealtimeRuntime.m ../voice/CGXVoiceAudio.m
ChatGPTX_FILES += $(wildcard ../chat/voice/*.m)
ChatGPTX_FILES += $(wildcard ../api/codex/*.m) $(wildcard ../api/codex/pair/*.m) $(wildcard ../chat/codex/*.m) $(wildcard ../chat/codex/qr/*.c) ../auth/CGXOAuthCrypto.m
# Preserve the pinned upstream C source; suppress only its existing warnings.
../chat/codex/qr/identify.c_CFLAGS := -Wno-unused-parameter -Wno-sign-compare
ChatGPTX_FILES += $(foreach module,conversation-capabilities device-conversation-media conversation-content-actions account-subscription mail writing app-blocks,$(wildcard ../api/$(module)/*.m))
ChatGPTX_FILES += $(foreach m,chat-interactions shared-library study-tools account-governance family-safety extended-features native-capabilities workspace-context device-integrations video content-tools passkeys,$(wildcard ../api/$(m)/*.m))
ChatGPTX_FRAMEWORKS := EventKit AssetsLibrary CoreLocation MessageUI UIKit Foundation CoreFoundation CoreGraphics CoreText Security CFNetwork AVFoundation AudioToolbox ImageIO MediaPlayer CoreVideo CoreMedia
ChatGPTX_LIBRARIES := z
ChatGPTX_USE_MODULES := 0
ChatGPTX_FILES += $(CGXKIT_FILES)
ChatGPTX_RESOURCE_DIRS := Resources $(CGXKIT_RESOURCE_DIRS)
ChatGPTX_CFLAGS := -fno-objc-arc -fblocks $(CGXKIT_CFLAGS) -I$(THEOS_PROJECT_DIR)/../chat -I$(THEOS_PROJECT_DIR)/../api -I$(THEOS_PROJECT_DIR)/../auth -I$(CGX_API_MBED_SOURCE)/include -DMBEDTLS_USER_CONFIG_FILE=\"$(THEOS_PROJECT_DIR)/../../third-party/mbedtls/mbed-user-threaded.h\"
ifeq ($(CGX_LEGACY_REALTIME_ABI),1)
ChatGPTX_CFLAGS += -include $(THEOS_PROJECT_DIR)/../voice/CGXLegacyRealtimeABI.h
endif
ChatGPTX_CFLAGS += -DCGX_ATTACHMENT_REAL_HTTP=1 -I$(CGX_CODEX_SSH_SOURCE)/include
ChatGPTX_LDFLAGS := $(CGX_REALTIME_ARCHIVE) $(CGXKIT_LDFLAGS) -fuse-ld=$(THEOS_LEGACY_PREFIX)/bin/arm-apple-darwin11-ld -mlinker-version=450 -Wl,-no_data_const -Wl,-no_fixup_chains -Wl,-sdk_version,6.1 $(CGX_CODEX_SSH_ARCHIVE) $(CGX_API_MBED_ARCHIVE)
ifeq ($(CGX_CHAT_ACCEPTANCE),1)
ChatGPTX_FILES += ../../tests/stock-production/PhoneCycle.m ../../tests/codex-ui/PhoneFixture.m ../../tests/codex-pair/key-phone.m
ChatGPTX_FILES += ../chat/CGXChatAcceptance.m ../../tests/operation-controls-device/PhoneFixture.m
ChatGPTX_FILES += ../../tests/chat-models-device/PhoneFixture.m
ChatGPTX_FILES += ../../tests/conversation-services-live/Policy.m ../../tests/conversation-services-live/PhoneProbe.m
ChatGPTX_FILES += ../../tests/voice-realtime-device/PhoneFixture.m
ChatGPTX_FILES += ../../tests/conversation-media-device/Backend.m ../../tests/conversation-media-device/PhoneFixture.m
ChatGPTX_CFLAGS += -DCGX_CHAT_ACCEPTANCE
endif
# Documents/ChatUIState.json is a receipt for the install tooling and device tests
# (scripts/phone.py). Every build has it except a release (CGX_RELEASE=1).
ifneq ($(CGX_RELEASE),1)
ChatGPTX_CFLAGS += -DCGX_DEV_RECEIPT
else
ChatGPTX_CFLAGS += -DCGX_PUBLIC_RELEASE=1
# Strip the executable before signing. Theos defaults to -x, which keeps
# externally visible symbols from the static Rust and C libraries.
TARGET_STRIP_FLAGS :=
endif
# Development performance probe (docs/performance.md): never in ordinary or release builds.
ifeq ($(CGX_PERF_PROBE),1)
ChatGPTX_FILES += ../chat/CGXChatPerfProbe.m
ChatGPTX_CFLAGS += -DCGX_PERF_PROBE
endif
include $(THEOS_MAKE_PATH)/application.mk

