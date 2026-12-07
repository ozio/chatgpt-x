# ChatGPTX UI kit (ios/ui) for Theos projects. Include AFTER common.mk:
#   CGXKIT_DIR := ../ui               # path from the project dir to ios/ui
#   include $(THEOS_PROJECT_DIR)/$(CGXKIT_DIR)/CGXKit.mk
#   App_FILES      += $(CGXKIT_FILES)
#   App_CFLAGS     += $(CGXKIT_CFLAGS)
#   App_FRAMEWORKS += $(CGXKIT_FRAMEWORKS)   # UIKit Foundation CoreGraphics CoreText
#   App_RESOURCE_DIRS := Resources $(CGXKIT_RESOURCE_DIRS)
# The component gallery is compiled only with CGX_UI_GALLERY=1 (make variable);
# without it no gallery code or strings are linked into the app.
CGXKIT_DIR ?= ../../ui
CGXKIT_SOURCES := CGXTheme.m CGXGlyph.m CGXLampView.m CGXButton.m CGXTitleView.m CGXBannerView.m \
	CGXUserMessageView.m CGXAnswerCardView.m CGXActionBar.m CGXPartPlaceholderView.m \
	CGXComposerView.m CGXActivitySheet.m CGXRevealController.m CGXDrawerController.m \
	CGXProgressView.m CGXHUD.m CGXCodeBlockView.m CGXCodeHighlight.m CGXMathFormula.m CGXMarkdownView.m CGXMarkdownDocument.m CGXMarkdownText.m CGXInkFade.m CGXSVGView.m CGXChartView.m CGXVisualAnswerView.m CGXPartView.m CGXImagePartView.m \
	CGXChartPartView.m CGXTaskPartView.m CGXMailPartView.m CGXClarifyPartView.m CGXFilePartView.m CGXFollowUpListView.m \
	CGXEmptyChatView.m CGXDictationView.m CGXTextStackView.m CGXTransition.m
# Shell screens and small elements (second kit pass).
CGXKIT_SOURCES += CGXSelectTextViewController.m CGXTextSizeSlider.m CGXSegmentedControl.m CGXAccountHeaderView.m \
	CGXSwipeToDelete.m CGXWelcomeViewController.m CGXWebFrameController.m CGXSourcesSheet.m CGXVoiceViewController.m \
	CGXPINViewController.m CGXImageViewerController.m CGXScannerViewController.m CGXGridViewController.m \
	CGXTranslateViewController.m CGXShareLinkSheet.m CGXReportViewController.m CGXLaunchView.m CGXFileIcon.m \
	CGXChartViewController.m
# Visual answers: the DIL script interpreter (model_dil_v2) behind CGXVisualAnswerView.
CGXKIT_SOURCES += dil/CGXDILSyntax.m dil/CGXDILValues.m dil/CGXDILRuntime.m dil/CGXDILScript.m
# Sectioned checklist (model picker: family / mode / thinking effort).
CGXKIT_SOURCES += CGXChecklistViewController.m CGXRefreshControl.m
# Grouped settings form and local audio playback controls.
CGXKIT_SOURCES += CGXFormViewController.m CGXPlaybackView.m CGXReadAloudBar.m
# Codex task history: parts and the diff screen.
CGXKIT_SOURCES += CGXFileChangesPartView.m CGXTerminalPartView.m CGXApprovalPartView.m CGXTimelineNoteView.m CGXDiffViewController.m
# Codex plan card (review notes live in CGXDiffViewController).
CGXKIT_SOURCES += CGXPlanPartView.m
# Codex goal strip, rating row, profile figures (hooks are an CGXTimelineNoteView style).
CGXKIT_SOURCES += CGXGoalStripView.m CGXRatingRowView.m CGXStatsRowView.m
# Codex section screens (docs/codex-ui.md): task list, empty state, compose fields, pairing.
CGXKIT_SOURCES += CGXTaskCell.m CGXListHeaderView.m CGXEmptyStateView.m CGXComposeFieldView.m CGXCodeEntryView.m CGXSetupStepsView.m CGXDeviceHeaderView.m
# Long-chat navigation: scroll-to-bottom button and pull-up refresh (docs/performance.md).
CGXKIT_SOURCES += CGXScrollToBottomButton.m CGXBottomRefreshView.m
CGXKIT_FILES := $(addprefix $(CGXKIT_DIR)/,$(CGXKIT_SOURCES))
CGXKIT_CFLAGS := -fno-objc-arc -fblocks -I$(THEOS_PROJECT_DIR)/$(CGXKIT_DIR)
# md4c parses Markdown (CGXMarkdownDocument); `make deps` builds it. The app and gallery
# builds pass its include folder and armv7 archive; by default both come from .artifacts.
CGX_MD4C_INCLUDE ?= $(THEOS_PROJECT_DIR)/$(CGXKIT_DIR)/../../.artifacts/deps/md4c/md4c-release-0.5.2/src
CGX_MD4C_ARCHIVE ?= $(THEOS_PROJECT_DIR)/$(CGXKIT_DIR)/../../.artifacts/deps/md4c/libmd4c-armv7.a
CGXKIT_CFLAGS += -I$(CGX_MD4C_INCLUDE)
CGXKIT_LDFLAGS := $(CGX_MD4C_ARCHIVE)
# iosMath typesets formulas (CGXMathFormula); `make deps` builds it with ARC. The app needs
# its mathFonts.bundle (Latin Modern Math) next to the executable.
CGX_IOSMATH_INCLUDE ?= $(THEOS_PROJECT_DIR)/$(CGXKIT_DIR)/../../.artifacts/deps/iosmath/include
CGX_IOSMATH_ARCHIVE ?= $(THEOS_PROJECT_DIR)/$(CGXKIT_DIR)/../../.artifacts/deps/iosmath/libiosmath-armv7.a
CGXKIT_CFLAGS += -isystem $(CGX_IOSMATH_INCLUDE) # its headers are written for ARC
CGXKIT_LDFLAGS += $(CGX_IOSMATH_ARCHIVE)
CGXKIT_FRAMEWORKS := UIKit Foundation CoreGraphics CoreText
ifneq ($(strip $(CGX_MERMAN_ARCHIVE)),)
CGXKIT_FILES += $(CGXKIT_DIR)/CGXFlowchart.m
CGXKIT_CFLAGS += -DCGX_MERMAN=1
CGXKIT_LDFLAGS += $(CGX_MERMAN_COMPAT) $(CGX_MERMAN_ARCHIVE) -Wl,-dead_strip
CGXKIT_FRAMEWORKS += Security
endif
CGXKIT_RESOURCE_DIRS := $(CGXKIT_DIR)/Resources
ifeq ($(CGX_UI_GALLERY),1)
CGXKIT_FILES += $(addprefix $(CGXKIT_DIR)/gallery/,CGXGalleryViewController.m CGXGalleryScenario.m CGXGalleryPages.m \
	CGXGalleryContentPages.m CGXGalleryScreenPages.m CGXGalleryInputPages.m CGXGalleryFormPages.m \
	CGXGalleryCodexHistoryPages.m CGXGalleryCodexSectionPages.m CGXGalleryScrollPage.m)
CGXKIT_CFLAGS += -DCGX_UI_GALLERY=1 -I$(THEOS_PROJECT_DIR)/$(CGXKIT_DIR)/gallery
endif
