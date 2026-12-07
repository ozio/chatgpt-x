# Official iOS message rendering map

The reference is ChatGPT for iOS **1.2026.328**, build **46184797945**. The
App Store listed this version on December 6, 2026. This map describes the
official app's conversation surface, including rendering paths shared with
Work and the distinct paths used by Codex Remote. [App Store version history][app-store]

The **Official evidence** column points to the notes below each table.
**Code** means an observed implementation in shipped JavaScript, HTML, or ARM64 instructions.
**Native** means Swift type metadata or another native locator establishes a
compiled path, case, or state. **Docs** means public documentation corroborates
the user-facing behavior. The review was static. Account availability, feature
flags and live service responses depend on the current session and rollout.

## Implementation and updates

Each feature name links to its implementation notes. The notes cover the input
or syntax, display states and actions, an iOS 6 implementation route and a
synthetic acceptance fixture.

- [Message structure, text, math, code and media](message-rendering-text-and-media.md)
- [Templates, widgets, charts and embedded content](message-rendering-widgets-and-charts.md)
- [Work and Codex transcripts](message-rendering-work-and-codex.md)
- [Compare a new official iOS build and update this map](message-rendering-update.md)

## ChatGPT X status

✅ Supported · 🟡 Partial · ⬜ Unimplemented · ⛔ iOS 6 platform limit

Statuses come from the current iOS 6 app source in this checkout and the
phone checks of December 7, 2026. Linked icons point to the relevant renderer,
wire path or deployment target. A gallery demo or an API handler by itself
counts as unimplemented in the conversation. ✅ and 🟡 follow the definitions in
the [rendering plan](message-rendering-plan.md): 🟡 means 50–90% built, with
the note naming what is left. ⛔ marks web content that stock iOS 6 cannot run
(its `UIWebView` runs only ES5); each such row still needs a readable fallback.

## Message model and rendering order

| Feature | Rendering behavior | ChatGPT X | Official evidence |
|---|---|:---:|---|
| [Role-aware rows](message-rendering-text-and-media.md#role-aware-rows) | The payload distinguishes user, assistant, system, developer, tool and critic roles. The conversation row has separate user and assistant presentations. | [✅](../ios/chat/CGXChatConversationController.m#L274) | Native M1, M2 |
| [Typed message content](message-rendering-text-and-media.md#typed-message-content) | Text, multimodal text, code, execution output, reasoning and recaps, system errors, browser display and citable terminal output have separate content cases. Context and unsupported cases also exist in the data model. | [✅](../ios/api/CGXAPIWire.m#L244) | Native M1 |
| [Structural message parts](message-rendering-text-and-media.md#structural-message-parts) | The assistant row places parts before and after the body and can add sources, footers and action controls. The body combines Markdown, widgets and file-related insertions at ordered positions. | [🟡](../ios/chat/CGXChatConversationController.m#L338) | Native M2 |
| [Content references inside prose](message-rendering-text-and-media.md#content-references-inside-prose) | References carry a text match, start and end positions, style, allowed URLs, typed content and fallback Markdown. The reference determines whether a text range becomes a link, image, chip, card or widget. | [✅](../ios/core/CGXContent.m#L285) | Native M1, T1 |
| [Reference placement](message-rendering-text-and-media.md#reference-placement) | The model distinguishes collapsed and expanded reference presentation. Inline placements and full-screen destinations carry separate state. | [🟡](../ios/chat/CGXChatConversationController.m#L346) | Native M1, M2 |
| [Hidden references and attribution](message-rendering-text-and-media.md#hidden-references-and-attribution) | The reference model carries hidden display and attribution cases. A passage can retain source association without a dedicated visible card. | [✅](../ios/core/CGXContent.m#L238) | Native M1 |
| [Streaming and completed rows](message-rendering-text-and-media.md#streaming-and-completed-rows) | The wire model distinguishes progress, successful completion and partial completion. The assistant stack tracks completeness, blocking, the latest Markdown part and visual-block positions. | [✅](../ios/chat/CGXChatConversationController.m#L278) | Native M1, M2 |
| [Stable identity during updates](message-rendering-text-and-media.md#stable-identity-during-updates) | Parts carry an index and content identity. Widget caches include the source message, reference identity and, for some kinds, whether the message is streaming. | [🟡](../ios/chat/CGXChatConversationController.m#L318) | Native M2, W1 |
| [Surface-specific layout](message-rendering-text-and-media.md#surface-specific-layout) | Conversation, read-only presentations and other surfaces pass options for actions, theme, focus, attachments and spacing into the row. | [🟡](../ios/screens/conversation-sharing/CGXSharedConversation.m#L55) | Native M2 |
| [Answer variants](message-rendering-text-and-media.md#answer-variants) | The variant row tracks visibility and selection for alternative responses. The metadata distinguishes presentations such as full-width comparison and edit variants. | [⬜](../ios/chat/CGXChatConversationController.m#L341) | Native M2 |
| [Notices under an answer](message-rendering-text-and-media.md#notices-under-an-answer) | The row can include a Markdown notice with its own background, typography and action buttons. Placement and actions depend on the notice and message state. | [🟡](../ios/chat/CGXChatConversationController.m#L279) | Native M2 |
| [Parallel Valdi conversation view](message-rendering-text-and-media.md#parallel-valdi-conversation-view) | The bundled cross-platform message component builds its own view tree. Swift row metadata separately establishes the native iOS conversation path. | ⬜ | Code M3, Native M2 |

**M1.** Swift descriptors in the main framework at 0xb51f0a0, 0xb51f4ec,
0xb51f524, 0xb51eb18, 0xb51eb40 and 0xb520fd4.

**M2.** Row and assistant-stack descriptors at 0xb4530d8, 0xb45317c,
0xb4531a4, 0xb454190 and 0xb4553d8. Variant action and presentation are at
0xb44c648 and 0xb51f874, and the notice model and view are at 0xb451630 and
0xb4630d0. ARM64 instructions at 0x5ed2c0c and 0x5ed4938 refer to
assistant-stack implementation files.

**M3.** Executable entries in the packaged oai_conversation module at
decompressed offsets 0x2378, 0x55f0 and 0x3f8c8. Offsets in this document are
for this release. Native offsets are framework virtual addresses.

## Text, code and formulas

| Feature | Rendering behavior | ChatGPT X | Official evidence |
|---|---|:---:|---|
| [Native Markdown](message-rendering-text-and-media.md#native-markdown) | A per-message compiler converts CommonMark input into text, code, table and image blocks. TextKit 2 lays out prose and can host attachments within it. | [✅](../ios/ui/CGXMarkdownView.m#L1563) | Code T1, T2, Native T2 |
| [Typography and spacing](message-rendering-text-and-media.md#typography-and-spacing) | Separate body, heading, footnote, table and code styles carry font and line-height choices. Paragraph, list and visual-block spacing and indentation can differ. | [✅](../ios/ui/CGXMarkdownView.m#L1563) | Native T2 |
| [Inline formatting](message-rendering-text-and-media.md#inline-formatting) | Links, inline code backgrounds, emphasis, quoting, highlighting and underlines participate in native text layout. The layout accounts for fallback fonts and Japanese punctuation. | [✅](../ios/ui/CGXMarkdownView.m#L146) | Native T2 |
| [Quotes, lists and dividers](message-rendering-text-and-media.md#quotes-lists-and-dividers) | Nested quotes retain their nesting in the renderer. Lists, separators and checklist attachments have their own rendering paths. | [✅](../ios/ui/CGXMarkdownView.m#L1419) | Native T2, Docs T5 |
| [Markdown tables](message-rendering-text-and-media.md#markdown-tables) | Tables have a separate horizontal viewport and column and row layout. Cells preserve formatting, selection and accessibility. | [✅](../ios/ui/CGXMarkdownView.m#L858) | Native T2, Docs T5 |
| [Long text and selection](message-rendering-text-and-media.md#long-text-and-selection) | The native renderer tracks source and visible text ranges, handles selection across blocks, and can scroll when a selection reaches the viewport edge. | [🟡](../ios/chat/CGXChatScreens.m#L46) | Native T2, Docs T5 |
| [Copy variants](message-rendering-text-and-media.md#copy-variants) | The compiled paths distinguish copying rendered text, Markdown source and formatted content, including HTML for table copy. | [✅](../ios/chat/CGXChatConversationController.m#L913) | Code T1, Native T2 |
| [Incremental parsing](message-rendering-text-and-media.md#incremental-parsing) | The compiler keeps the parsed syntax and rendered prefix, tracks completed bytes, and reprocesses streamed text with context for links, citations and writing blocks. Recompilation can be coalesced. | [✅](../ios/ui/CGXMarkdownView.m#L1563) | Code T1, Native T2 |
| [Incremental drawing](message-rendering-text-and-media.md#incremental-drawing) | The text view has options for partial redraw and visible-fragment layout. A display-link animator tracks insertions and final draw state so streamed text can fade in. | [✅](../ios/ui/CGXMarkdownView.m#L1631) | Code T1, Native T2 |
| [Accessibility and text sizing](message-rendering-text-and-media.md#accessibility-and-text-sizing) | Layout and font settings include system text sizing. Links and table cells have their own accessibility presentation. | [✅](../ios/screens/messages/CGXMessageTextScale.m#L3) | Native T2 |
| [Rich layout in Valdi](message-rendering-text-and-media.md#rich-layout-in-valdi) | The Valdi message view preserves list markers, quote styling, table alignment and table headers, and can place Markdown images inside lists and table cells. Its rich path also adds code headers, copy actions and a streaming cursor. | [🟡](../ios/ui/CGXVisualAnswerView.m#L872) | Code M3 |
| [Truncation in Valdi](message-rendering-text-and-media.md#truncation-in-valdi) | The presenter preserves Unicode surrogate pairs at truncation boundaries and treats formulas as atomic when they fit. An overlong formula can become text. | ⬜ | Code M3 |
| [Fenced code](message-rendering-text-and-media.md#fenced-code) | Code has its own view with language-aware syntax highlighting, horizontal scrolling or wrapping, copy and detail presentation. Highlightr runs bundled JavaScript through JavaScriptCore. | [✅](../ios/ui/CGXCodeBlockView.m#L13) | Code T3, Native T3, Docs T6 |
| [Code versus visual preview](message-rendering-text-and-media.md#code-versus-visual-preview) | Eligible code blocks switch between source and a preview for formats including HTML, React, SVG, Mermaid and Vega or Vega-Lite. ChatGPT X shows a rendered Mermaid fence as the diagram alone, with a small code disc beside its corner and "Diagram" in the code's header to go back, and a source switch for supported SVG fences. | [🟡](../ios/ui/CGXMarkdownView.m) | Native T3, Docs T6 |
| [Code execution results](message-rendering-text-and-media.md#code-execution-results) | The execution surface can show output, errors, result images and SVG. Code display and execution are distinct paths. | [🟡](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L579) | Native T3, Docs T6 |
| [Inline and display math](message-rendering-text-and-media.md#inline-and-display-math) | Two internal marker pairs select inline and display mode. A successful render becomes a measured attachment. Typed content references can also request LaTeX rendering. | [✅](../ios/ui/CGXMarkdownView.m#L1500) | Code T4, Native T4 |
| [Math engines and text fallback](message-rendering-text-and-media.md#math-engines-and-text-fallback) | The renderer tries native iosMath first and can try KaTeX in JavaScriptCore next. The web label can lay out MathML, measure its height and apply theme settings. If all builders fail, the renderer returns delimited TeX text. | [✅](../ios/ui/CGXMarkdownView.m#L175) | Code T4, Native T4 |
| [Mermaid diagrams](message-rendering-text-and-media.md#mermaid-diagrams) | Dedicated inline and expanded WebViews hold loading, loaded and failed states. ChatGPT X renders 22 diagram families from Markdown fences with a native preview, light and dark styling, zoom and copyable source, also inside visual answers. A flowchart and its code switch were checked in a real conversation on the phone. | [🟡](../ios/ui/CGXFlowchart.m) | Code T3, T7, Native T3, Docs T6 |

**T1.** Compiler construction at 0x5eb8f9c, coalescing at 0x5fcaeb0,
asynchronous result at 0x881d1b0, postprocessing cache at 0x884d740,
CommonMark conversion at 0x88b92a8, animation at 0x7cac1e8 and Markdown copy
at 0x5ceec94. These instructions reference the corresponding implementation
paths or operations.

**T2.** Compiler state at 0xb45a454 and 0xb45a4b8, stream state at 0xb530e40
and 0xb53200c, block cases at 0xb531398, typography at 0xb5311e8–0xb5312b8,
table layouts at 0xb4f3eec–0xb4f3fa8, selection at 0xb4f4160, layout options at
0xb4f42ac and fade state at 0xb4f4a38. The instructions at 0x7cb0a4c and
0x7cb0c84 load the TextKit 2 layout manager and content storage.

**T3.** Code view at 0xb4f3978 and 0xb4f3a64, execution output at 0xb31cd80,
Mermaid phase and fallback at 0xb4f4ee0 and 0xb4f58f4. The highlighter loads
JavaScriptCore at 0x887bc00 and the Mermaid view loads WebKit at 0x7ca6e88.

**T4.** LaTeX descriptors at 0xb531840 and 0xb53216c. The builder order and
first-success dispatch are visible at 0x88531e4–0x8853298 and
0x8854ea0–0x8854fc4. Marker parsing is at 0x885495c–0x8854a30, the delimited
text fallback is at 0x8854c18–0x8854c8c, and the web engine and label load
JavaScriptCore and WebKit at 0x8857708 and 0x8857af4.

**T5–T6.** [ChatGPT release notes][release-notes] · [Writing and code blocks][writing-help]

### Mermaid family coverage in ChatGPT X

| Families | Preview | Coverage |
|---|---|:---:|
| Flowchart (including subgraphs), XY, quadrant, kanban, packet | Core Graphics and Core Text; native raster fallback for unsupported primitives | 🟡 |
| Sequence, class, state, entity relationship, Gantt, pie, mind map, Git graph, timeline, user journey, block | Off-thread native raster preview with UIKit viewer and source switch | 🟡 |
| Architecture, C4, requirement, Sankey, treemap, radar | Off-thread native raster preview with UIKit viewer and source switch | 🟡 |

The [fixture set](../tests/merman-ios6/families.json) covers 22 families. Unsupported
syntax and diagrams that exceed rendering limits retain their code block.
The native raster path builds an image locally from generated SVG and uses fonts
loaded through Core Text.

**T7.** The packaged `RendererDocument.js` sets Mermaid configuration at
decompressed byte offset `0x43f517`. The host selects Arial with a sans-serif
fallback, switches default and dark themes, disables HTML labels and uses compact
sequence spacing with wrapping and a single actor row. ChatGPT X uses its own
UIKit body size, palette and control styling.

## Images, attachments and citations

| Feature | Rendering behavior | ChatGPT X | Official evidence |
|---|---|:---:|---|
| [Outgoing photo previews](message-rendering-text-and-media.md#outgoing-photo-previews) | The attachment grid can show the local thumbnail before the uploaded asset has resolved. Each item carries pending state and a selection target. | [✅](../ios/screens/attachments/CGXAttachmentViews.m#L19) | Native A1, Docs A6 |
| [Typed media](message-rendering-text-and-media.md#typed-media) | Multimodal parts distinguish image, audio, video and realtime audio/video. Assets carry typed pointers and media metadata. | [🟡](../ios/api/CGXAPIWire.m#L281) | Code A1, Native A1 |
| [Markdown images](message-rendering-text-and-media.md#markdown-images) | Images in Markdown retain alternate text, title, link, attribution, source position and layout metadata. Adjacent images can become a single image block. | [✅](../ios/ui/CGXMarkdownView.m#L206) | Native A2 |
| [Inline search images](message-rendering-text-and-media.md#inline-search-images) | Image references can point to a media asset inside the answer. An optimistic image reference carries query, image and resolution state so a preview can be represented before the final result. | [✅](../ios/ui/CGXMarkdownView.m#L767) | Native M1, A2 |
| [Structured image groups](message-rendering-text-and-media.md#structured-image-groups) | Search and other image results can be full-width, bento grids or carousels. The model distinguishes original, proxied and thumbnail URLs, image dimensions, crop hints and attribution. | [✅](../ios/ui/CGXMarkdownView.m#L767) | Code A1, Native A2 |
| [Streaming image generation](message-rendering-text-and-media.md#streaming-image-generation) | A dedicated view manages skeleton, preview and final stages, with blurred or clear partial bases, queued progressive images, downsampling, and retry and failure states. | [🟡](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L273) | Native A2 |
| [Generation progress card](message-rendering-text-and-media.md#generation-progress-card) | The row can show a generation or waiting card with image previews, progress per item and deferred-generation state. | [🟡](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L273) | Native A1, A2 |
| [Deleted, blocked and failed images](message-rendering-text-and-media.md#deleted-blocked-and-failed-images) | The image pipeline distinguishes blocked, failed and deleted states. It can render a placeholder and offer restoration where the asset policy allows it. | [✅](../ios/screens/images/CGXImagePreview.m#L173) | Native A2 |
| [Image viewer](message-rendering-text-and-media.md#image-viewer) | Selection opens a full-screen viewer for the selected item and related images. Sources and attribution, share, save, edit and feedback are driven by explicit action availability. | [✅](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L360) | Native A2, A3, Docs A6 |
| [Image zoom and accessibility](message-rendering-text-and-media.md#image-zoom-and-accessibility) | The native viewer carries zoom and placeholder state, title and focus handling, and accessibility settings for motion and animated images. The Valdi viewer implements zoom, retry, save and feedback. | [✅](../ios/ui/CGXImageViewerController.m#L67) | Native A3, Code A4 |
| [Panoramic images](message-rendering-text-and-media.md#panoramic-images) | Projection-tagged assets have a dedicated viewer with loading and error state. Drag gestures change yaw and pitch, and the camera state includes field of view. | ⬜ | Native A3, Code A3 |
| [Inline image actions](message-rendering-text-and-media.md#inline-image-actions) | Copy, save to Photos, share, feedback and Library actions can be presented inline or in a context menu. | [✅](../ios/chat/CGXChatPictureActions.m#L1) | Native A2 |
| [GIF viewer](message-rendering-text-and-media.md#gif-viewer) | Generated media can carry animation or sprite-sheet metadata. The GIF viewer tracks frame index and timing, supports playback rate, seeking, scrubbing and retry, and has save and share actions. | ⬜ | Native A3, Docs A6 |
| [Uploaded audio](message-rendering-text-and-media.md#uploaded-audio) | Message rows load audio from uploads or files. Playback state includes elapsed time and duration, with eligibility tied to activity, account and asset access. | [🟡](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L475) | Native A3 |
| [Uploaded and linked video](message-rendering-text-and-media.md#uploaded-and-linked-video) | Attachment videos can include thumbnail and audio pointers. The viewer supports scrubbing, playback, mute and export. Structured provider videos have a separate lightbox action. | [⬜](../ios/api/CGXAPIWire.m#L281) | Native A3 |
| [WebM media](message-rendering-text-and-media.md#webm-media) | The cross-platform visualization component selects a dedicated WebM viewer by file name, with a native inline video path for other video sources. | ⬜ | Code A4 |
| [Files from tools and chats](message-rendering-text-and-media.md#files-from-tools-and-chats) | File references route to image, video, remote preview, Markdown editor, research, flashcards, site or unavailable presentation. Remote previews have preparing, ready and error states. | [🟡](../ios/screens/attachments/CGXAttachmentViews.m#L74) | Native A3 |
| [File actions](message-rendering-text-and-media.md#file-actions) | Depending on file type and access, the UI offers open original, download, share, save a copy, version history, move, favorite or delete. | [🟡](../ios/screens/attachments/CGXAttachmentViews.m#L74) | Native A3 |
| [Inline citations](message-rendering-text-and-media.md#inline-citations) | The parser maps citation metadata to buttons or attachments for text, quotes, code and files. A citation can show a title, a title with favicon, or a favicon stack with a count. | [✅](../ios/ui/CGXMarkdownView.m#L373) | Native A5 |
| [Source panel and rich links](message-rendering-text-and-media.md#source-panel-and-rich-links) | Sources distinguish web, file, app and memory entries. Cards include title, snippet, attribution, date and sometimes clinical metadata. The UI handles favicon failure and can warn before opening an unverified URL. | [🟡](../ios/chat/CGXChatConversationController.m#L989) | Code A5, Native A5 |
| [Footer sources and navigation](message-rendering-text-and-media.md#footer-sources-and-navigation) | Grouped source links, source footnotes and file navigation lists are typed references. The answer can expose a separate source list alongside inline markers. | [✅](../ios/chat/CGXChatConversationController.m#L976) | Native M1, A5 |

**A1.** Attachment grid at 0xb462ff8, pending preview at 0xb455920,
generation card at 0xb4542c4 and media branches at 0x84c97e4–0x84c9834 and
0x6451ae8–0x6451b24.

**A2.** Markdown image fields at 0xb531464, grouping at 0xb531704, image
group layout at 0xb51e424, progressive rendering at 0xb4f3aec, image actions
at 0xb4f3b9c–0xb4f3c68, selection at 0xb4f46fc and optimistic image state at
0xb51e3b8.

**A3.** Image and video lightbox actions at 0xb529948–0xb5299e0, GIF viewer at
0xb34b388 and 0xb34cc28, row audio at 0xb4515c0, file presentation and policies
at 0xb44edd0–0xb44f024 and remote preview at 0xb3ed04c. The full-screen
artwork accessibility descriptors are at 0xb34eac0–0xb34ff98. Panorama
descriptors are at 0xb3ecbcc, 0xb3ee0e4, 0xb3eefec and 0xb5310fc, with an
ARM64 reference at 0x4675f44.

**A4.** Packaged visualization_renderer, VisualizationView entry at 0x24a4
and WebMVideoView entry at 0x30. The ImageViewerView entry is at 0x2c in
oai_conversation.

**A5.** Citation parser and payloads at 0xb46cb9c–0xb46cee4, source presentation
at 0xb452884–0xb452a84 and source view references at 0x5f52ee4 and 0x60cb714.

**A6.** [Images in ChatGPT][images-help] · [ChatGPT release notes][release-notes]

## Templates, widgets and embedded content

| Feature | Rendering behavior | ChatGPT X | Official evidence |
|---|---|:---:|---|
| [Widget invocation in a message](message-rendering-widgets-and-charts.md#widget-invocation-in-a-message) | The Swift host identifies source message, reference index, presentation surface and instance. It exposes the widget's state and dispatches actions back to the host. | [🟡](../ios/api/CGXAPIWire.m#L207) | Native W1 |
| [Declarative templates](message-rendering-widgets-and-charts.md#declarative-templates) | The DIL compiler validates a typed component tree, resolves registered elements and collects initial state. The earlier expression path evaluates template expressions against a scoped model. | [🟡](../ios/ui/CGXVisualAnswerView.m#L1166) | Code W2 |
| [Compiled templates](message-rendering-widgets-and-charts.md#compiled-templates) | A second path accepts code or a compiled representation and renders with current app data, theme and viewport information. It reloads the program when required inputs such as code or component dependencies change. | [🟡](../ios/ui/dil/CGXDILScript.m#L14) | Code W2 |
| [Incremental template patches](message-rendering-widgets-and-charts.md#incremental-template-patches) | Updates can change properties or append, insert, replace, remove or truncate children without rebuilding the full answer. App data and constants can change without reloading unchanged compiled code. | [⬜](../ios/ui/CGXAnswerCardView.m#L189) | Code W2 |
| [Widget state across streaming](message-rendering-widgets-and-charts.md#widget-state-across-streaming) | The root and individual widgets keep snapshots. The host can restore state after rerender, retain pending interactions and synchronize once streaming or read-only constraints permit it. | [⬜](../ios/ui/CGXAnswerCardView.m#L393) | Code W2, Native W1 |
| [Layout primitives](message-rendering-widgets-and-charts.md#layout-primitives) | Registered elements form rows, columns, boxes, grids, flows and stacks. Templates can also compose cards, carousels, lists and tables. | [🟡](../ios/ui/CGXVisualAnswerView.m#L1045) | Code W3 |
| [Input controls](message-rendering-widgets-and-charts.md#input-controls) | Supported primitives include buttons, checkboxes, radio groups, selects, text inputs, sliders and date controls. State and actions are explicit inputs to the template. | [🟡](../ios/ui/CGXVisualAnswerView.m#L1130) | Code W3 |
| [Text and media primitives](message-rendering-widgets-and-charts.md#text-and-media-primitives) | Typed elements cover text and Markdown, math, icons, SVG, remote images, animated artwork, audio and provider video. A widget can mix these with native or hosted children. ChatGPT X typesets math, shows code widgets as highlighted code and draws every picture as a photo print; a model-written picture address loads too, which the official policy does not allow. | [🟡](../ios/ui/CGXVisualAnswerView.m#L1041) | Code W3 |
| [Forms and clarifications](message-rendering-widgets-and-charts.md#forms-and-clarifications) | Client-defined references include multiple versions of the ask-user-input renderer. They can present questions as structured choices. | [🟡](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L573) | Native W1, W4 |
| [Learning and translation](message-rendering-widgets-and-charts.md#learning-and-translation) | Client-defined kinds include flashcards, language-learning and pronunciation blocks, translation, and related interactive actions. | ⬜ | Native W4, Code W3 |
| [Weather forecast](message-rendering-widgets-and-charts.md#weather-forecast) | The forecast payload separates current conditions from hourly and daily results. Conditions carry temperature, a description, time and day or night context. | ⬜ | Native W4 |
| [Stock quotes](message-rendering-widgets-and-charts.md#stock-quotes) | The finance result has quote history and price metadata. The chart view tracks a selected quote and time scale. | ⬜ | Native W4 |
| [Sports schedule and standings](message-rendering-widgets-and-charts.md#sports-schedule-and-standings) | Schedule results carry games, teams and live state. Standings carry league, conference, division and team structure for tabular display. | ⬜ | Native W4 |
| [Calculator and local time](message-rendering-widgets-and-charts.md#calculator-and-local-time) | Typed references carry an expression and formatted result, or a time value with locale and offset. | ⬜ | Native M1, W4 |
| [Product displays](message-rendering-widgets-and-charts.md#product-displays) | Product references support hero, card, inline and comparison table layouts, variants, reviews and external or in-app details. A table postprocessor can attach product imagery to cells. | ⬜ | Native W4 |
| [Places and maps](message-rendering-widgets-and-charts.md#places-and-maps) | Business results carry place details, location and rating. Map references can group points and carry route geometry and travel mode. | ⬜ | Native W4, Code W3 |
| [Link lists and summaries](message-rendering-widgets-and-charts.md#link-lists-and-summaries) | Navigation references can present a group of results with titles, thumbnails and attribution. A separate preview reference has its own title, snippet and destination. | [✅](../ios/chat/CGXChatConversationController.m#L946) | Native M1, W4 |
| [Suggested follow-ups](message-rendering-widgets-and-charts.md#suggested-follow-ups) | The reference model supports inline, bottom-list and paragraph placement for suggested prompts. | [🟡](../ios/chat/CGXChatConversationController.m#L355) | Native W4 |
| [Writing blocks](message-rendering-widgets-and-charts.md#writing-blocks) | Writing content can appear inline with actions and expand into a full-screen editor. Email drafts have dedicated recipient, sender and send flows. | [🟡](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L521) | Native W4, Docs T6 |
| [Canvas previews](message-rendering-widgets-and-charts.md#canvas-previews) | An inline Canvas part carries a title bar, preview and selectable Markdown. The preview tracks whether its tool call is still in progress. | ⬜ | Native W4 |
| [Host-defined cards](message-rendering-widgets-and-charts.md#host-defined-cards) | A registered template can delegate to a host factory. The template can supply fallback content if the factory is absent or the host lacks the capability. | [🟡](../ios/ui/CGXVisualAnswerView.m#L1118) | Code W3 |
| [Local and service actions](message-rendering-widgets-and-charts.md#local-and-service-actions) | The dispatcher validates action payloads, capabilities and read-only state. Some local actions can run while content is streaming, while service actions wait for a completed, bound message. | [🟡](../ios/ui/CGXVisualAnswerView.m#L1147) | Code W2 |
| [Loading and error states](message-rendering-widgets-and-charts.md#loading-and-error-states) | Widget state covers working, loading, ready, streamed preview, failure, fallback, retry and sandbox failure. Some failures preserve the last measured height or fallback content. | [🟡](../ios/ui/CGXVisualAnswerView.m#L1441) | Code W2, W3, Native W5 |
| [DIL WebWidget](message-rendering-widgets-and-charts.md#dil-webwidget) | A widget type can host a WebView with width, height and aspect constraints. The bridge can send theme, state and layout information after loading and reuse an eligible view. | [⛔](../ios/app/Makefile#L3) | Code W3 |
| [Client-defined app block](message-rendering-widgets-and-charts.md#client-defined-app-block) | App blocks track snapshot, in-flight updates and acknowledgements. The message bridge exchanges readiness, height, update and completion events. | [⛔](../ios/app/Makefile#L3) | Native W5, Code W3 |
| [Third-party MCP Apps UI](message-rendering-widgets-and-charts.md#third-party-mcp-apps-ui) | The app has a separate ecosystem WebView path with intrinsic sizing, loading, recovery and modal presentation. The public interface exposes sandboxed HTML, tool results and actions through a bridge, including inline and expanded display. | [⛔](../ios/app/Makefile#L3) | Native W5, Docs W6 |
| [Ecosystem widget lifecycle](message-rendering-widgets-and-charts.md#ecosystem-widget-lifecycle) | Native renderer cases distinguish Valdi and Skybridge. The host tracks readiness and resizing and has callbacks for navigation, theme, display mode, follow-up messages, tool requests, widget state and model context. | [⛔](../ios/app/Makefile#L3) | Native W5 |

**W1.** Native host and widget kinds at 0xb4607e8, 0xb460cbc and 0xb461a44.
The DIL row path has an ARM64 reference at 0x5f93ff8.

**W2.** Shipped dil_compiler entries at 0xabc8 and 0x6f14, dil_core root
component at 0x25ae8, and the QuickJS worker evaluator in dil_sandbox at
0x6a38. The QuickJS path is present alongside other host paths.

**W3.** Packaged dil_widgets registries at 0x13dcb0 and 0x1406d4, entry point
at 0x161230, action handler at 0x156964, host widget at 0xa16a0 and WebWidget
at 0xc19d4.

**W4.** Client-defined category descriptor at 0xb51dbbc, product and map
payloads around 0xb51dc80–0xb51e5ac, comparison processing at 0xb44fff0,
suggested prompts around 0xb51d960, calculator around 0xb51d7e4, stock and
chart state at 0xb51e2b4 and 0xb46154c, sports at 0xb51e678 and 0xb51e734,
and forecast at 0xb51e908. Writing and email presentation is at 0xb451190.
Canvas preview and title bar are at 0xb455690, 0xb456984 and 0xb4572e0.

**W5.** Native AppBlock stream and bridge descriptors at
0xb464640–0xb464a7c, HTML loading and policy at 0xb464ef8–0xb464f30, and
ecosystem WebView row at 0xb43e5d4. Ecosystem route, host and client callback
descriptors are at 0xb43eb20, 0xb43dc9c, 0xb43e96c and 0xb43f81c.

**W6.** [MCP Apps UI][mcp-ui] · [Writing and code blocks][writing-help]

## Charts, SVG and interactive visualizations

| Feature | Rendering behavior | ChatGPT X | Official evidence |
|---|---|:---:|---|
| [Data Analysis result row](message-rendering-widgets-and-charts.md#data-analysis-result-row) | A result appears as its own assistant part with compact layout and a separate expanded view. It loads file data and can retry or export the result. | [🟡](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L579) | Code G1, Native G1 |
| [Interactive Data Analysis charts](message-rendering-widgets-and-charts.md#interactive-data-analysis-charts) | The native Data Analysis decoder has bar, line, pie and scatter cases, with datasets, labels and axes. Views track selected points or sectors and show annotations and legends. | [⬜](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L579) | Native G1, Docs G6 |
| [Static chart fallback](message-rendering-widgets-and-charts.md#static-chart-fallback) | The native result view has a separate fallback image path for unsupported or noninteractive results, with its own load and failure states. | [🟡](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L389) | Native G1, Docs G6 |
| [Data grid and sheet selection](message-rendering-widgets-and-charts.md#data-grid-and-sheet-selection) | A distinct spreadsheet-style layout tracks the current sheet and cell, row or column selection. It can expose selected context to a follow-up action. | ⬜ | Native G1 |
| [Structured chart widgets](message-rendering-widgets-and-charts.md#structured-chart-widgets) | A separate chart-widget spec carries chart type, fields, series, axes, number formats, labels, optional bands, legend, visible point count and target scroll position. | [🟡](../ios/ui/CGXChartView.m#L29) | Native G2 |
| [Native versus bridged chart widgets](message-rendering-widgets-and-charts.md#native-versus-bridged-chart-widgets) | The native chart widget has native and WebView-backed content cases. The bridge tracks readiness, document height and render failure. A DIL chart host can delegate unsupported data/action combinations to a WebWidget. | [🟡](../ios/ui/CGXVisualAnswerView.m#L1118) | Code G3, Native G2 |
| [Chart interactions](message-rendering-widgets-and-charts.md#chart-interactions) | Native and DIL chart paths can handle point selection, tooltip formatting, legend selection and horizontal scrolling. Some views expose haptics and reduced-motion controls. | [🟡](../ios/ui/CGXChartView.m#L292) | Code G3, Native G2 |
| [SVG chart rendering](message-rendering-widgets-and-charts.md#svg-chart-rendering) | A Valdi chart variant constructs SVG from data, converts it into an image asset and caches unchanged markup. DIL also ships a separate drawing-based chart variant with a native layout capability check. | [⬜](../ios/ui/CGXVisualAnswerView.m#L1118) | Code G3 |
| [Mathematical plots](message-rendering-widgets-and-charts.md#mathematical-plots) | DIL ships a dedicated Plot component in addition to the charts for tabular data. It has its own axis, range and label code. The available interactive controls depend on the supplied template. | ⬜ | Code G3 |
| [Native SVG assets](message-rendering-widgets-and-charts.md#native-svg-assets) | The native image pipeline includes an SVG processor with sizing, tint, cache and placeholder controls. Explicit SVG variants exist for console output and widget icons. The bundled SVG engine has models for paths, shapes, transforms, gradients, masks and text. | [🟡](../ios/ui/CGXSVGView.m#L296) | Code G1, Native G4 |
| [HTML and Mermaid visualizations](message-rendering-widgets-and-charts.md#html-and-mermaid-visualizations) | The packaged visualization component distinguishes HTML, Mermaid and video. It sends source, width and theme to a WebView renderer and waits for a generation-matched result. | [⬜](../ios/ui/CGXMarkdownView.m#L1482) | Code G5, Docs G6 |
| [Sandboxed visualization document](message-rendering-widgets-and-charts.md#sandboxed-visualization-document) | The packaged HTML renderer uses a sandboxed child frame and a content-security policy. It sanitizes SVG and Mermaid, validates message envelopes, caps source size and bounds measured height. | [⛔](../ios/app/Makefile#L3) | Code G5 |
| [Visualization loading and fallback](message-rendering-widgets-and-charts.md#visualization-loading-and-fallback) | Visibility and layout gate rendering. The code handles loading, timeout and failure, discards stale replies, and can expose a bounded source preview when rendering fails. | [🟡](../ios/ui/CGXAnswerCardView.m#L193) | Code G5 |
| [Interactive generated content](message-rendering-widgets-and-charts.md#interactive-generated-content) | The product can present controls and changing visual output in a response. Public docs describe mobile availability by account and app version. | [🟡](../ios/ui/CGXVisualAnswerView.m#L1130) | Code G5, Docs G6 |

**G1.** Data Analysis descriptions at 0xb3038f8–0xb304020. The message
entry point has ARM64 references at 0x5edf630 and 0x5edf858. The framework
links Apple's Charts framework. The native SVG processor has a code reference
at 0x8ec87ac.

**G2.** Chart widget model and native/bridge cases at 0xb3049b0–0xb30502c.
Interaction and appearance fields at 0xb30537c–0xb305594.

**G3.** dil_charts native and SVG chart entries at 0xfe4, 0x3694 and
0x172a8, dil_widgets chart host at 0xa5ca8, and the compiled Plot component
in dil_generated_components at 0x11939c.

**G4.** SVG image and console descriptors at 0xb5579d8, 0xb566404 and
0xb31cd80. Console display state is at 0xb31d420 and a widget icon field is at
0xb464754. These routes accept an explicitly typed SVG asset or preview. Raw
SVG in ordinary Markdown remains outside these confirmed routes.

**G5.** visualization_renderer protocol at 0x5e0, WebView host at 0xac8 and
bundled renderer document at 0x1ab828.

**G6.** [Data analysis with ChatGPT][data-help] · [Visualizations in ChatGPT][visualizations-help]

## Work and Codex-specific message parts

| Feature | Rendering behavior | ChatGPT X | Official evidence |
|---|---|:---:|---|
| [Browser activity and snapshots](message-rendering-work-and-codex.md#browser-activity-and-snapshots) | Work has separate row parts for browser authentication and control handoff. Availability and click actions depend on the session and current browser state. | ⬜ | Native R1, Docs R4 |
| [Tool result and progress cards](message-rendering-work-and-codex.md#tool-result-and-progress-cards) | The conversation can present tool-session status, loading, consent or connector authorization as structured row parts alongside the text. | [🟡](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L277) | Native R1, W5 |
| [Code-backed artifacts](message-rendering-work-and-codex.md#code-backed-artifacts) | Responses can supply separate artifact resources and file actions. The conversation row can open a specialized preview while retaining the original message. | [🟡](../ios/chat/CGXChatConversationController.m#L317) | Native R1, A3 |
| [Research and retrieval](message-rendering-work-and-codex.md#research-and-retrieval) | Dedicated source and artifact parts carry retrieval results and can open research or document readers. | [🟡](../ios/screens/conversation-interactions/CGXConversationFeatureActions.m#L387) | Native A3, R1 |
| [Codex Markdown and media](message-rendering-work-and-codex.md#codex-markdown-and-media) | Codex Remote has its own Markdown result renderer, image and video plugins, host file reads, inline citation handling, media gating and preview caches. | [🟡](../ios/chat/codex/CGXChatCodexTask.m#L155) | Native R2, Docs R4 |
| [Codex inline HTML visualization](message-rendering-work-and-codex.md#codex-inline-html-visualization) | A transcript can split into Markdown and visualization sections. The visualization has per-item identity, host artifact loading, theme and locale, a measured-height WebView, retry and failure. | [⛔](../ios/app/Makefile#L3) | Code R3, Native R2 |
| [Codex visual controls](message-rendering-work-and-codex.md#codex-visual-controls) | The bundled visualization document implements pointer and touch handling, tooltips and carousel controls. The container updates the visual appearance independently of the Markdown text. | [⛔](../ios/app/Makefile#L3) | Code R3, Native R2 |
| [Codex task events](message-rendering-work-and-codex.md#codex-task-events) | The mobile transcript can show terminal output, file diffs, screenshots, approvals, tests and connected tool results from the host. | [🟡](../ios/chat/codex/CGXChatCodexTask.m#L155) | Native R2, Docs R4 |
| [Reasoning and interrupted output](message-rendering-work-and-codex.md#reasoning-and-interrupted-output) | The model carries distinct reasoning and recap content, expandable search sources, cancellation status and a partial-completion state. These can be shown alongside ordinary text. | [✅](../ios/chat/CGXChatConversationController.m#L279) | Native M1, R1 |

**R1.** Message-row parts at 0xb454068–0xb4540bc and 0xb454324–0xb45435c.
Reasoning fields at 0xb51f77c and 0xb520728.

**R2.** Codex result renderer at 0xb3a6a68, inline media at 0xb3a70a0,
visualization host and state at 0xb3a72b0–0xb3a7334 and presentation sections
at 0xb3ac404.

**R3.** Codex Remote native code references at 0x3196528 and 0x31977a8.
The CodexRemoteThread resources include the executable visualize.html
document with the carousel and tooltips.

**R4.** [Codex on mobile][codex-mobile] · [Cloud browser in ChatGPT][browser-help]

## Audit boundary

The IPA SHA-256 is
**d321b55623e0b281b93e864c025153d0522cf347f5f203e43346bddc914bb0bb**.
The main framework SHA-256 is
**4e8d5010c8426aef0d0da406eecb5c7b248f1e396ccfde736bc35e91d3a55d4a**.
REA inventoried the IPA. The detailed checks read selected executable package
entries, Swift nominal and field descriptors, and ARM64 instructions. The
stripped binary and server-controlled experiments limit recovery of the
complete routing and activation rules. In particular, compiled type families
and alternate renderers can coexist in one build. The active path for a
specific account or message depends on rollout and payload.

[app-store]: https://apps.apple.com/us/app/chatgpt/id6448311069
[release-notes]: https://help.openai.com/en/articles/6825453-chatgpt-release-notes
[writing-help]: https://help.openai.com/en/articles/20001246-working-with-writing-blocks-and-code-blocks-in-chatgpt
[images-help]: https://help.openai.com/en/articles/11084440-images-in-chatgpt
[mcp-ui]: https://developers.openai.com/plugins/build/chatgpt-ui
[data-help]: https://help.openai.com/en/articles/8437071-data-analysis-with-chatgpt
[visualizations-help]: https://learn.chatgpt.com/docs/visualizations
[codex-mobile]: https://learn.chatgpt.com/docs/mobile
[browser-help]: https://help.openai.com/en/articles/20001280-using-cloud-browser-in-chatgpt
