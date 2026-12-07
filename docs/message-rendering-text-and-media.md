# Message rendering on iOS 6

This guide covers the message model, text, code, formulas, media, files and sources in the [rendering map](message-rendering-map.md). Each subsection describes behavior to implement or preserve. The map records current implementation status and the official build's evidence. Unless a field is explicitly identified as an existing wire field, input shapes and examples below are proposed local interfaces and synthetic fixtures. Layout measurements, fallback wording and compatibility rules are implementation choices for ChatGPT X.

Keep the wire decoder in `ios/api`, source transformations in `ios/core`, state and row assembly in `ios/chat`, and views in the kit. Use the SDK 6.1 public APIs and Objective-C with manual reference counting. Decode and measure off the main thread where the APIs permit it. Apply UI changes on the main thread only if the destination still represents the same content. Measure against the actual row width and verify daylight and dark appearances, all five message text sizes, VoiceOver, narrow iPhone width and iPad split layouts supported by the kit. [Project contributions](../CONTRIBUTING.md) · [UI kit](ui-kit.md)

## Message model and rendering order

The following object illustrates a normalized render plan. It is a ChatGPT X fixture shape and can be represented by existing classes or dictionaries. Sequence values express body order after decoding. Store an owned source range separately from a display range. Reference identities should remain independent of a URL, visible label or current array position.

```json
{
  "messageId": "fixture-answer-1",
  "role": "assistant",
  "phase": "streaming",
  "revision": 3,
  "parts": [
    {"id": "body-0", "slot": "body", "order": 0, "kind": "markdown", "text": "See the sketch."},
    {"id": "figure-1", "slot": "body", "order": 1, "kind": "image", "assetId": "fixture-image-1"},
    {"id": "sources-0", "slot": "footer", "order": 0, "kind": "sources", "sourceIds": ["fixture-source-1"]}
  ]
}
```

### Role-aware rows

- **Input.** Decode `author.role` independently of `content.content_type` and any recipient, channel or visibility metadata. Preserve user, assistant, system, developer, tool and critic as distinct roles in the model. Use verified display permissions when projecting them into rows.
- **Rendering.** Give a user prompt and its attachments a user row. Use an answer row for an assistant response. Project eligible output from a tool into a typed result owned by its answer. Hidden context stays out of the public transcript and clipboard.
- **iOS 6.** Keep the existing user and assistant row construction. Apply visibility at the wire boundary and require an explicit user-facing part from adapters for other roles. Ignore unknown roles safely while keeping neighboring messages. [Wire decoder](../ios/api/CGXAPIWire.m) · [Conversation view](../ios/chat/CGXChatConversationController.m)
- **Fixture.** A user prompt, developer instruction, assistant answer and public generated image yield two text rows plus the answer's image. Developer text appears in neither row nor copied answer.

### Typed message content

- **Input.** Normalize content cases to text runs, media, code, execution output, reasoning recap, public error, browser display, terminal output or unknown. The existing decoder recognizes `text`, `multimodal_text` and typed entries including `image_asset_pointer` and `audio_transcription` inside `content.parts`.
- **Rendering.** A multimodal answer can contain multiple visible kinds in order. An execution result has its own body, and a public error can preserve adjacent content. Supply a readable fallback when a newly introduced kind has a safe representation.
- **iOS 6.** Keep the ordered list produced by the decoder through state assembly. Preserve kind and validated payload separately, with unsupported items rendered as bounded placeholders or fallback text where allowed. Use part types to route views and actions. [Wire decoder](../ios/api/CGXAPIWire.m) · [Chat state](../ios/chat/CGXChatUIState.m)
- **Fixture.** Interleave text, image, unknown part with a fallback and another paragraph. The first paragraph, image, fallback and second paragraph appear in order, and the image remains tappable.

### Structural message parts

- **Input.** Give each part a stable ID, placement before the body, in the body or in the footer, plus position within its slot. Normalize sources and message-level actions as footer data. Embedded references can reserve a body insertion position.
- **Rendering.** Lay out leading status or context, the interleaved answer body, then sources, notices and permitted actions. Keep semantic order for scrolling, VoiceOver and copying. Independent optional parts can appear after the text has rendered.
- **iOS 6.** Extend the existing `CGXAnswerCardView` part assembly to keep three slots. Reuse kit views and measure each slot separately. With no valid insertion position, render a standalone eligible part at its declared slot or keep the readable fallback in the body. [Answer card](../ios/ui/CGXAnswerCardView.m)
- **Fixture.** A progress part and two paragraphs surrounding one widget remain in the same order when sources arrive. The footer grows without moving the widget ahead of the first paragraph.

### Content references inside prose

- **Input.** Normalize `metadata.content_references` while preserving source evidence. Each local reference can supply `{id, kind, sourceRange, matchedText, urlAllowlist, payload, fallbackMarkdown}`. The official descriptors establish positional anchors and a stored match. Units for every service variant require verification before conversion.
- **Rendering.** Replace a verified source span with a source pill, file link, image, card or widget at its anchor. Group references that represent one marker. A stale, overlapping or unknown reference must leave readable prose or a deliberate fallback.
- **iOS 6.** Extend `CGXContentResolveCitations` to output a run/part model with source and visible ranges. Convert verified upstream offset units once and validate UTF-16 bounds and composed character boundaries before replacing. For text matching without trustworthy offsets, use unique exact matches. Validate link schemes and redirect targets. [Text normalization](../ios/core/CGXContent.m)
- **Fixture.** Feed `"🧭 Sources follow."` with a valid reference after the emoji and an invalid range inside its surrogate pair. The valid marker becomes a pill, the invalid range leaves the text intact, and no character disappears.

### Reference placement

- **Input.** A resolved reference can supply a compact display, an expanded destination and a presentation identity. Represent these as different view modes pointing at the same reference and source.
- **Rendering.** A collapsed pill, inline image or compact card preserves the answer's flow. Activation opens details, a gallery or a source sheet. Dismissal restores focus to the origin when it still exists. A deleted source leaves a readable compact state and cancels its presentation.
- **iOS 6.** Use inline kit controls and a kit sheet, popover or full-screen controller for expansion. Keep selection in the conversation controller, key it by reference identity and route it through a common handler. [Conversation view](../ios/chat/CGXChatConversationController.m) · [Sources kit](../ios/ui/CGXSourcesSheet.m)
- **Fixture.** Open a card near the end of an answer, receive unrelated text while expanded, then dismiss. The selected card stays correct and focus returns to it exactly once.

### Hidden references and attribution

- **Input.** Distinguish hidden display, non-public content and visible content with hidden attribution. Keep an attribution record containing a source identity and a verified text span separately from a display marker.
- **Rendering.** A hidden display reference occupies no extra space. A citation panel or source-detail action can still use attribution if the source is permitted for the current audience. A shared transcript must omit private source details and their actions.
- **iOS 6.** Preserve attribution metadata through parsing. Filter by context before constructing accessibility labels, source panels or clipboard items. Suppress platform placeholders at the same normalization stage that strips recognized private citation tokens. [Text normalization](../ios/core/CGXContent.m)
- **Fixture.** A paragraph with a hidden reference looks and copies like ordinary prose. An authorized source list can still show its attribution, and the same answer in public mode cannot reveal the private source.

### Streaming and completed rows

- **Input.** Normalize in-progress, successful and partially completed statuses. Track the update generation and whether the latest snapshot is complete. Understand cancellation and transport failure as separate local outcomes. An explicit completion event may arrive without new text.
- **Rendering.** Keep the visible partial answer when generation stops or fails. Reserve progress controls while active and clear them on terminal outcomes. Only enable actions that have enough validated data and a valid audience.
- **iOS 6.** Keep row identity in `CGXChatUIState`, coalesce presentation updates in the controller, and protect sealed generations against late updates. Use the existing stream/cut/final states on the answer card. [Chat state](../ios/chat/CGXChatUIState.m) · [Conversation view](../ios/chat/CGXChatConversationController.m)
- **Fixture.** Send two partial snapshots, a terminal partial completion and a late update from the old generation. The terminal row keeps the second snapshot, removes its streaming indicator and rejects the stale event.

### Stable identity during updates

- **Input.** Make row identity account-, conversation- and message-scoped. Extend it for a part using stable reference or artifact identity. Keep `revision`, display mode and rendering context in cache inputs so the same identity can produce an updated presentation.
- **Rendering.** An update to one block keeps selection, expansion and scroll state for unchanged blocks. A moved part follows its identity. A part with changed content gets new measurements and an updated view. Side effects such as load completions apply once.
- **iOS 6.** Preserve the existing message/revision handling and introduce stable keys for additional parts. Cache measurements by content revision, width, theme and font scale. Include request generation in asynchronous jobs, particularly if a reused cell can represent another row. [Conversation view](../ios/chat/CGXChatConversationController.m)
- **Fixture.** Expand the second of two cards with equal titles, then insert a third card at the top and finish streaming. Expansion remains attached to the original second card's ID.

### Surface-specific layout

- **Input.** Pass a local configuration containing editable or read-only mode, account permissions, attachment presentation, available width, theme, text size and focus policy.
- **Rendering.** The same message is readable in a standard chat, shared transcript or detail presentation. Read-only surfaces can retain local copy and navigation where permitted. Mutating operations and private asset fetches depend on the current surface and permissions.
- **iOS 6.** Reuse the render plan across adapters for chat and shared views. Set margins and control visibility at the surface boundary, and reflow on width changes without re-decoding the wire payload. [Shared conversation](../ios/screens/conversation-sharing/CGXSharedConversation.m)
- **Fixture.** Render the same result in an editable chat and a narrow shared view. Image and math blocks fit the width, and edit controls disappear in the shared view.

### Answer variants

- **Input.** Model each alternative as a separate branch with a stable variant ID, active variant ID, position/count and capability to select or regenerate. Comparison and editable variants can have distinct presentation policies.
- **Rendering.** On a phone, use an active answer with previous and next controls. In a wide comparison surface, permit adjacent alternatives if the design calls for it. Each branch owns its message parts, sources and actions. A stale requested variant leaves the previous valid branch selected.
- **iOS 6.** Extend row state with a branch selector and reuse the existing conversation mapping and action bar. Only switch once the branch identity is validated and its local snapshot is ready. Keep scroll position for each variant where practical. [Conversation view](../ios/chat/CGXChatConversationController.m)
- **Fixture.** Two variants both contain a local part `0` but have different citations. Moving next, back and reopening the source panel never shows the other variant's sources.

### Notices under an answer

- **Input.** Use a local notice with severity or visual kind, Markdown body, provenance, actions and visibility policy. Each action has an explicit identifier and a known action kind.
- **Rendering.** Place a bounded Markdown notice beneath the owning answer. Provide its text independently of color and keep buttons in the accessible reading order. Unknown actions are omitted, with the notice still readable.
- **iOS 6.** Reuse the kit's banner or card, the Markdown viewer and `CGXButton`. Send button events through an allowlisted action dispatcher. An ordinary paragraph or a display string cannot authorize a command. [UI kit](ui-kit.md)
- **Fixture.** A notice with one permitted action and one unknown action displays its heading and body and only the permitted button. A read-only copy can preserve text with no action dispatch.

### Parallel Valdi conversation view

- **Input.** The official build also ships a cross-platform message renderer. Normalize its semantic inputs as text and typed fragments, presentation policy and update state when a compatible app payload is observed.
- **Rendering.** Reproduce the rendering behavior through the native message plan. Text order, attachment identity, links, clipping and copy semantics remain consistent between the ordinary renderer and rich blocks.
- **iOS 6.** Use existing Markdown, visual-answer and part views as the rendering adapters. Build any new presenter against the neutral plan so a rich block can fall back inside the same conversation. [Markdown view](../ios/ui/CGXMarkdownView.m) · [Visual answer view](../ios/ui/CGXVisualAnswerView.m)
- **Fixture.** Feed a paragraph, fenced code, an image and a link through both plain/typed and visual adapters. Both expose the same ordered readable content and action targets, with each layout permitted to style it differently.

## Text, code and formulas

The target grammar starts with CommonMark blocks and inline syntax. Add documented extensions separately so the source grammar and normalized AST stay testable. Implement GFM table and task-list rules when those features are in scope. Math and diagram fences are explicit renderer extensions. Service references are sidecar data and resolve outside code fences and code spans. Raw HTML remains text or a separately typed preview input. [CommonMark](https://spec.commonmark.org/0.31.2/) · [GitHub Flavored Markdown](https://github.github.com/gfm/)

### Native Markdown

- **Input.** Parse heading, paragraph, thematic break, blockquote, ordered and unordered list, inline link and image, code span and fenced/indented code into semantic nodes. Retain source slices for nodes. Table and math recognition can use explicitly enabled extensions.
- **Rendering.** The body interleaves attributed prose, separate code panels, tables and image blocks in source order. Unknown or malformed syntax remains readable as source. Escapes and precedence follow the selected grammar.
- **iOS 6.** Extend the `CGXMarkdownView` parser or put a compatible C parser behind a local AST adapter. Lay out paragraphs with Core Text and reusable kit views for block attachments. Keep parsing independent of `UIView` so offline fixtures can assert trees and text. [Markdown view](../ios/ui/CGXMarkdownView.m)
- **Fixture.** An escaped `\*`, heading, nested list, image and unterminated fence produce a literal asterisk and ordered blocks. An unrecognized marker inside code remains literal source.

### Typography and spacing

- **Input.** Resolve style tokens from semantic role, nesting, appearance and text size. Preserve a separate spacing token for paragraphs, ordered/unordered lists, code, tables, images and notices.
- **Rendering.** Headings have visible hierarchy, tables and code maintain their own leading, and adjacent blocks use intentional margins. Short messages avoid extra empty vertical space. Small widths wrap long text and keep controls within the viewport.
- **iOS 6.** Keep font/spacing selectors in `CGXTheme` and text attributes in the renderer. Use Core Text typographic bounds or the kit's measurement path for display and measuring, rounding at screen scale. Base measurements and display on the same width, line rules and fallback typeface.
- **Fixture.** Measure and render a heading, two paragraphs, a table and code on a narrow screen at the largest supported text setting. No empty line or row is clipped and measured height equals the actual layout height.

### Inline formatting

- **Input.** Recognize emphasis, strong emphasis, links and code spans. Treat attribution-driven highlighting, underline and similar decoration as typed styles from an approved reference or the existing renderer. Keep escaped delimiters literal.
- **Rendering.** Apply semantic styles to ranges, retaining link hit targets and their accessible names. Style inline code with a monospace font and background. Prevent wrapping of an attachment through its own bounds while allowing fallback fonts for its neighbors.
- **iOS 6.** Use `NSAttributedString` and Core Text runs. Draw inline backgrounds from line/run rectangles, retaining a rectangle per wrapped fragment for activation. Fall back to the system font for missing glyphs and preserve source spans across mixed scripts. [Markdown view](../ios/ui/CGXMarkdownView.m)
- **Fixture.** A Japanese and Latin paragraph containing `**bold**`, a link and an inline code span wraps tightly on a phone. Only the wrapped link fragments activate, and the code span retains its distinct appearance.

### Quotes, lists and dividers

- **Input.** Parse `>` blockquote depth, list marker/type/start and nesting, a thematic break per CommonMark precedence and GFM task markers such as `- [x]` and `- [ ]`.
- **Rendering.** Display quotation levels and list depth through indentation and rules or markers. Continue the indentation on wrapped lines. Read ordered lists with actual item numbers. Use a display-only checkbox unless an explicit state/action contract enables interaction.
- **iOS 6.** Replace line-prefix-only behavior with recursive blocks or a block stack. Lay out marker and body in separate measured columns. Use a kit checkbox view for a task indicator and preserve the task's checked state in accessibility.
- **Fixture.** Parse `> > quote` followed by a list starting at `4.`, a nested unchecked item and a divider. Show two quote levels, the right ordered start, an unchecked nested indicator and a visible divider at the right precedence.

### Markdown tables

- **Input.** Parse GFM header and delimiter rows, escaped pipes and colon alignment such as `:---`, `---:` and `:---:`. Retain per-cell inline nodes, row/cell identity and header roles. Tolerate missing tail cells using empty values.
- **Rendering.** Give the table a horizontal viewport when measured columns exceed the available width. Layout stays aligned across all rows, with bold headers, per-cell formatting and selection bounds. Keep header context available to VoiceOver.
- **iOS 6.** Extend `CGXMarkdownView`'s table renderer with measured column widths, row maxima, `UIScrollView` and virtualized drawing for large tables. Use source/visible ranges for copy and expose each accessible cell with its row and column context. Produce escaped HTML and TSV/plain text from the selected cell model. [Markdown view](../ios/ui/CGXMarkdownView.m)
- **Fixture.** A five-column table contains `A\|B`, an inline link, two alignments and an empty trailing cell. Columns align and scroll, the link activates, and a two-cell copy preserves `A|B` as one cell.

### Long text and selection

- **Input.** Keep source ranges, visible ranges, UTF-16 grapheme boundaries and block IDs. For overlays, produce rect fragments/range mappings and retain tokens for files, images and inline math.
- **Rendering.** Select text across adjacent blocks, show selected fragments within their layout, and scroll the transcript near the edges if selection is active. Support long text even when the row is taller than the screen.
- **iOS 6.** Preserve the existing text-selection sheet as a fallback. For inline selection, resolve touch points through `CTLineGetStringIndexForPosition` and snap to composed sequences. Update highlight rectangles across visible blocks and use a display link for edge auto-scroll. [Conversation selection entry](../ios/chat/CGXChatConversationController.m#L942)
- **Fixture.** Drag between two paragraphs containing a family emoji and an inline formula, through the bottom edge of the viewport. The answer scrolls, the emoji remains whole and copied range follows the visible selection.

### Copy variants

- **Input.** Expose copy intents for selected or rendered text, preserved Markdown, original fenced code, and a formatted table or rich fragment. Keep source and visible representations separately.
- **Rendering.** Copy preserves relevant line breaks. Markdown copy includes source markers when requested. Code copies exact unhighlighted content. For compatible rich targets, table copy provides structured HTML and plain TSV fallback.
- **iOS 6.** Build clipboard representations from the AST and filtered public data. Use `UIPasteboard` with appropriate content types. Add a plain-text representation for any formatted copy and bound a large selection before serialization. [Copy entry](../ios/chat/CGXChatConversationController.m#L898)
- **Fixture.** Copy `**one**` and a table containing `A&B`. Rendered plain text contains `one`, source copy retains the asterisks, and HTML encodes the ampersand while a plain paste keeps it literal.

### Incremental parsing

- **Input.** Accept append and replacement events with a generation and revision. Keep original UTF-8 bytes or decoded source plus a stable parser checkpoint at a known block boundary. Incoming chunks may split a Unicode character, link, fence or math delimiter.
- **Rendering.** A streaming message can show a readable partial suffix while preserving already complete blocks. Rebuild from an earlier checkpoint when a later delimiter or reference changes interpretation. The final render matches parsing the complete source once.
- **iOS 6.** Preserve `CGXMarkdownView`'s unchanged-prefix reuse and coalescing. Track cumulative input, reset at invalidation points, and rebuild only the affected suffix. Defer any unsupported partial widget or diagram until it has enough data. [Markdown view](../ios/ui/CGXMarkdownView.m#L617)
- **Fixture.** Feed a heading, a fenced block and an emoji across awkward chunk boundaries, then edit a link target before closing the fence. Assert identical final AST and text versus one-shot input, with unchanged leading block identities.

### Incremental drawing

- **Input.** The render plan supplies old and new text runs, changed ranges or block IDs, current visible viewport and whether finish or cancel occurred.
- **Rendering.** Keep old content stable as new fragments appear. Restrict ink/fade effects to newly inserted glyphs and avoid repeating effects when the cell scrolls back into view. Finish clears temporary animation state and cursor.
- **iOS 6.** Reuse the existing incremental draw and `CADisplayLink` patterns for a bounded set of visible dirty rects. Invalidate only affected rows and stop the animation when hidden, recycled, corrected or no longer streaming. Provide an immediate, motion-free mode. [Markdown stream drawing](../ios/ui/CGXMarkdownView.m#L845)
- **Fixture.** Append four chunks while scrolling offscreen, including one final empty state event. No background animation runs for the offscreen row, and revisiting shows the complete body with no streaming cursor.

### Accessibility and text sizing

- **Input.** Use semantic labels, traits, alternate text, focus targets, current font scale and a local motion preference. Table cells and links retain their own accessibility identities.
- **Rendering.** VoiceOver reads heading, paragraph, link, figure, table and actions in order, with actionable items announced once. Changing text size keeps relative hierarchy and respects clipping/scroll layouts. Streaming updates avoid repeated full-answer announcements.
- **iOS 6.** Use `UIAccessibilityElement` containers for Core Text fragments, setting labels, traits and frames from measured positions. Reuse the app's five text sizes and keep a motion preference on legacy targets. Use focus and layout-change notifications for meaningful actions like opening/dismissing a sheet. [App text scale](../ios/screens/messages/CGXMessageTextScale.m)
- **Fixture.** Increase type size during an answer with a table, a linked image and a button. Each control remains reachable once in reading order and the row remeasures without losing focus to unrelated text.

### Rich layout in Valdi

- **Input.** At the adapter boundary, use a rich tree of paragraph, list, quote, table, image and code nodes. A list item or a table cell can carry more than bare text, and code blocks may carry a language label.
- **Rendering.** Preserve list markers, quotes, horizontal/vertical alignment per cell, header emphasis and width constraints for nested images. Add code header, copy behavior and the final streaming cursor where the route permits it.
- **iOS 6.** Route normalized rich nodes to `CGXVisualAnswerView` and share body primitives with ordinary Markdown. Permit an image view inside a list item or table cell with a reserved measured aspect ratio. Keep readable text derived from the same tree. [Visual answer view](../ios/ui/CGXVisualAnswerView.m)
- **Fixture.** Render an image inside an ordered item and one inside a table cell, then append a code block. The marker and cell alignment remain intact, and copying the code excludes the language header.

### Truncation in Valdi

- **Input.** Use a preview budget in visible grapheme units for ChatGPT X, with references and formulas represented as typed atoms. Keep the original source and full result available to expansion. The official budget calculation can vary by surface.
- **Rendering.** End a collapsed preview at a safe character or block boundary. Treat a formula that fits as a unit. For an overlong formula, show a bounded readable representation and let expansion load the full formula.
- **iOS 6.** Walk attributed text with composed character sequences or `rangeOfComposedCharacterSequenceAtIndex:` and apply a break at the last permitted boundary. Reuse the original text/attachment model for copy and expansion. Reserve space for truncation decoration when layout width is restrictive.
- **Fixture.** A preview budget lands inside an emoji with a variation selector and then inside a long formula. The emoji is intact if it fits, and the truncated formula offers its fallback without a broken attachment delimiter.

### Fenced code

- **Input.** Recognize CommonMark backtick and tilde fences with an optional info string. Parse language separately from the exact code body and preserve whitespace. A final unclosed fence retains its visible source.
- **Rendering.** Label the language where known, use monospaced code with optional syntax highlights, support horizontal scrolling or a user-selected wrap mode, copy exact source and open an expanded viewer for long snippets.
- **iOS 6.** Extend `CGXCodeBlockView`, start with existing token coloring and use a bounded Objective-C/C tokenizer for supported languages. Unrecognized languages get plain monospace styling. Keep syntax colors separate from copied data. [Code block view](../ios/ui/CGXCodeBlockView.m)
- **Fixture.** A `~~~~python` block contains a literal triple-backtick string and trailing spaces. The fence remains open until the matching tilde delimiter, and copying preserves every body byte.

### Code versus visual preview

- **Input.** Use a typed preview kind or a validated fence info string plus source. The official surfaces expose eligible previews for HTML, React, SVG, Mermaid, Vega and Vega-Lite. Availability depends on the owning surface and format.
- **Rendering.** Make source and preview distinct modes of one block. Keep original code available for copy while preview is loading or failed. Make the preview action visible only when an actual adapter exists.
- **iOS 6.** Begin with the existing SVG adapter, add a Mermaid or Vega result adapter as available, and render compatible static output using the kit. For arbitrary HTML/React, only enable visual preview when an isolated rendering route has been verified for that input. Keep its controls and navigation limited to explicit preview actions. [Markdown fence dispatch](../ios/ui/CGXMarkdownView.m#L689) · [Code block behavior](https://help.openai.com/en/articles/20001246-working-with-writing-blocks-and-code-blocks-in-chatgpt)
- **Fixture.** Toggle a valid SVG between code and preview twice, then select a malformed SVG block. The valid preview reuses its cache and the malformed input displays source with copy still available.

### Code execution results

- **Input.** Normalize execution states and output items into a job ID plus ordered stdout, stderr, result text and typed artifacts. Execution requires an explicit tool action and its own result identity. Source text cannot imply execution.
- **Rendering.** Place progress, output and results in a console/result presentation. Preserve line breaks, copy text, show typed image/SVG results, and keep earlier output visible on error. Avoid presenting command output from hidden tool context.
- **iOS 6.** Extend existing analysis/result interactions. Use a bounded text buffer and an expandable/scrollable console view for long output. Route admissible images through Image I/O, SVG through the approved parser, and unknown artifacts to a verified download or fallback. [Conversation interactions](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L575)
- **Fixture.** A synthetic job publishes text, an SVG artifact and an error. The earlier text and valid SVG remain visible, the error is displayed, and nothing in the displayed output triggers a new run.

### Inline and display math

- **Input.** Keep `{mode, source, range}` where mode is `inline` or `display`. The current parser recognizes inline `\(...\)`, display `\[...\]` and `$$...$$` in its display path, plus existing service marker pairs such as `$begin:math:text$` and `$end:math:text$`. The official static evidence confirms separate inline and display marker families. Test dollar-delimiter handling explicitly before extending to `$...$`.
- **Rendering.** Inline math occupies a measured attachment with a baseline, ascent and descent. Display math has its own centered block and a scrolling or fitting policy when wider than the body. Preserve TeX for copy and accessibility. Reject math recognition inside code.
- **iOS 6.** Extend the readable-math extraction already in `CGXMarkdownView`. Use `CTRunDelegate` for inline attachment metrics and a dedicated view for display math. Keep the readable text implementation as the fallback while adding a typesetter. [Markdown math parser](../ios/ui/CGXMarkdownView.m#L105)
- **Fixture.** Parse `Speed \(v=\frac{d}{t}\).`, `\[x^2+y^2=r^2\]` and a code span containing `\(x\)`. Only the first two typeset, with the inline fraction aligned to its prose and literal code kept intact.

### Math engines and text fallback

- **Input.** Pass a bounded TeX source plus style, available width, scaling and syntax capability. The official renderer tries a native iosMath path and can try KaTeX. A failed render preserves a delimited text fallback.
- **Rendering.** Use the successful renderer's measured ascent, descent and width. Preserve original source through partial support, syntax errors and rejected inputs. Readable mode can show a Unicode approximation for common LaTeX if an attachment is unavailable.
- **iOS 6.** Verify the selected native library against SDK 6.1 before integrating, or implement a scoped C/Objective-C math layout for fractions, scripts, roots and common symbols first. Draw with Core Text or Core Graphics. An external renderer can return an approved, bounded result with metrics. Keep original delimited TeX available if both visual and readable renderers fail. [Existing readable math](../ios/ui/CGXMarkdownView.m#L48)
- **Fixture.** Render a supported fraction, a formula with an unsupported macro and an extreme nested expression. The valid fraction has sane metrics and the other two remain bounded, readable and copyable.

### Mermaid diagrams

- **Input.** Recognize a `mermaid` fence or an explicitly typed Mermaid source. A minimal synthetic fixture is `flowchart LR` followed by `A[Draft] --> B[Review]` on the next line. Preserve the original source and select theme and locale outside the authored block.
- **Rendering.** Offer source and preview, with loading, ready and failed states. Fit the first view to available width, allow expanded zoom and keep copy/source available on parse failure or unsupported syntax.
- **iOS 6.** A completed Markdown answer queues its Mermaid fences on a serial background queue. Merman emits DrawList v1 for the primitives the kit can paint with Core Graphics and Core Text. The remaining supported families produce bounded local PNGs through Merman's native SVG raster path. The diagram, its code disc and the code's "Diagram" action share the answer card's styling, and a tap opens the existing picture viewer. During streaming or when a preview fails, the fence stays copyable code. [Native painter](../ios/ui/CGXFlowchart.m) · [Family coverage and appearance evidence](message-rendering-map.md#mermaid-family-coverage-in-chatgpt-x)
- **Fixture.** The Mermaid gallery uses the same renderer for every example. The Markdown gallery has a working preview with both tabs and a malformed fence that remains copyable code. [Diagram fixtures](../tests/merman-ios6/families.json)

## Images, attachments and citations

Use an opaque asset ID or a validated URL adapter to resolve media. Keep the source attribution target distinct from the URL that loads the image. Before requesting pixels, apply the asset scope, available width, visual density and load priority. Before displaying pixels, verify the current revision and target identity. Apply the same checks to previews from a local cache. The following object is a local fixture example.

```json
{
  "id": "fixture-image-1",
  "kind": "image",
  "phase": "preview",
  "revision": 2,
  "assetId": "fixture-download-1",
  "pixelWidth": 1600,
  "pixelHeight": 900,
  "alt": "A route along the river",
  "sourceId": "fixture-source-1",
  "actions": ["view", "copy", "save"]
}
```

### Outgoing photo previews

- **Input.** A photo attachment starts with a stable local attachment ID, a local thumbnail or original, dimensions and upload state. Add the remote asset ID after a verified response.
- **Rendering.** Show the thumbnail immediately. Present a per-item pending/failure state with an accessible selection target. Keep the local preview usable while the remote asset resolves, and remove an attachment the user cancels.
- **iOS 6.** Use existing attachment view state, scale thumbnails through Image I/O with EXIF orientation, and reconcile remote confirmation to the local attachment ID. Release the original local buffer once the persisted or remote representation owns it. [Attachment views](../ios/screens/attachments/CGXAttachmentViews.m)
- **Fixture.** Select two photos, remove the first during upload and deliver its late remote response. Only the second photo remains visible and selectable, while its successful confirmation replaces precisely its own placeholder.

### Typed media

- **Input.** Keep distinct kinds for image, audio, video and realtime media references plus dimensions, duration, poster, transcript or projections when supplied. Model opaque pointers separately. Accept `image_asset_pointer` and `audio_transcription` through the repository's verified wire branches. Extend the decoder only with verified discriminators and fields.
- **Rendering.** Route media by verified type. A transcript can remain readable beside a failed audio attachment. Preserve MIME or type hints for display and resolve inconsistencies as unsupported assets.
- **iOS 6.** Use `CGXAPIWire` for role/type validation, then inspect file signatures or supported container types upon download. Keep unknown/realtime-only kinds as typed placeholders until there is an admitted playback path. [Wire decoder](../ios/api/CGXAPIWire.m)
- **Fixture.** Interleave an image with an extensionless pointer, a transcript and an unsupported realtime item. The image is selected by type, the transcript appears in order and a generic fallback occupies only the unhandled position.

### Markdown images

- **Input.** Parse `![alternate text](https://example.test/image.png "title")` and CommonMark reference-style images, with optional wrapping link, source position and remote or local source metadata. Read spacing and alignment from render metadata.
- **Rendering.** Reserve space from known dimensions, display alt text when the asset cannot load, and expose the correct wrapper link/attribution separately from the image itself. Group adjacent image nodes only when there is no intervening body paragraph or independent link action that changes the group behavior.
- **iOS 6.** Extend the Markdown AST and image part view with a block/inline attachment adapter. Use Image I/O for responsive downsampling and a stable `CGSize` placeholder while a URL or asset ID resolves. Keep precise link targets when an image is nested in a link. [CommonMark images](https://spec.commonmark.org/0.31.2/#images) · [Image part view](../ios/ui/CGXImagePartView.m)
- **Fixture.** Parse two adjacent images, one linked image and one broken image with alt text. The pair shares the intended block, the linked preview has the correct target and the broken image keeps alt text and source order.

### Inline search images

- **Input.** Normalize a typed image reference with source range, query or caption, image/source ID, optional candidate thumbnail and resolution state. The official model carries query, image and status for optimistic references.
- **Rendering.** An optimistic reference can reserve a location and show a pending or provisional visual. Resolve using the same identity, then surface source attribution and image details. A skipped or failed result should stay readable and should avoid accidental replacement of another result.
- **iOS 6.** Extend `CGXVisualAnswerView`'s image input into the ordinary reference resolver when supported. Store pending state before making a network request, validate the resolved asset and invoke the same Kit image actions as other media. [Visual answer image path](../ios/ui/CGXVisualAnswerView.m#L1111)
- **Fixture.** A pending photo after sentence A resolves after a second result after sentence B. The first replaces only its own reserved location, and the second stays associated with sentence B.

### Structured image groups

- **Input.** A group has ordered image items and a layout hint from `fullWidth`, `bento`, `carousel` or an unknown fallback. Normalize thumbnail/proxy/original targets, image dimensions, crop hints and attribution per item. IDs remain unique even when two results share a title.
- **Rendering.** Show a vertically fitted gallery, bento or horizontal carousel according to the hint and current width. Preserve aspect/crop information and allow selection from a tile into an ordered viewer. Missing or failed tiles retain stable positions when measured.
- **iOS 6.** Use existing grid and scroll primitives. Implement bento templates with explicit slot rectangles and a vertical fallback when they become too narrow. Load visible thumbnails first, prefetch adjacent tiles within limits, and release offscreen decoded images under memory pressure.
- **Fixture.** Show a five-image group with a portrait, a wide panorama, one failed thumbnail and two identically titled images. Rotate or resize, then select the second identically titled item. Layout remains bounded and detail opens the correct ID.

### Streaming image generation

- **Input.** Match stage and revision to one image's identity. The official model exposes skeleton/partial/final concepts, blurred and clear base requests and queued progressive parts. A local stream model can use `waiting`, `preview`, `final`, `failed` and `canceled`, with a preview source or accumulated bytes.
- **Rendering.** Reserve a stable frame from the known aspect ratio, optionally transition from blurred to clear previews, and replace a preview with final output. Preserve the last valid preview when a later partial frame cannot decode. On failure, provide the retry or backout behavior admitted by the source.
- **iOS 6.** Use `CGImageSourceCreateIncremental` / `CGImageSourceUpdateData` for progressive bytes already verified to belong to one supported file, or downsample discrete preview frames separately. Process decode away from the main thread and show only measured, visible frames. Bound decode size, animation and queued frames, and reject previews for superseded generations. [Image I/O incremental sources](https://developer.apple.com/library/archive/documentation/GraphicsImaging/Conceptual/ImageIOGuide/imageio_source/ikpg_source.html)
- **Fixture.** Transition from skeleton to blurred partial to clear final while replaying a duplicate preview and one invalid payload. The frame stays the same size, paints final once and rejects a stale partial after final.

### Generation progress card

- **Input.** Use a task ID, overall phase, ordered image entries, known progress or `null`, status timestamps and whether the job was deferred. Keep image-ready and task-complete as different facts.
- **Rendering.** Show a waiting or generating card next to associated previews. Display determinate progress only when supplied or calculated from known totals. A deferred job can outlive the visible chat and keep its recognized waiting state when the chat reopens.
- **iOS 6.** Compose a kit progress view and per-item thumbnails from an existing task/answer model. Rehydrate saved task identity when the conversation reopens and apply verified stream updates. Use an indeterminate indicator with an accessible state label when progress is unknown.
- **Fixture.** Start a two-item task with no percentage, complete the first image, background/reopen the screen, then fail the second. The first stays visible, the second explains failure and the card clears its indeterminate state.

### Deleted, blocked and failed images

- **Input.** Use distinguishable states for permission blocked, deleted/revoked, transport failed and decode failed. Carry `canRetry` or `canRestore` only when the current asset policy permits the exact operation.
- **Rendering.** Reserve a placeholder with state-specific actionable affordances. A revoked image must cease to display even if its thumbnail is cached. A retryable transport failure can keep a temporary placeholder and retry affordance.
- **iOS 6.** Extend the remote image preview path with typed failure and authorizations. Erase the in-memory rendered image and invalidate the scoped cache when access is revoked. Use the account's approved restore/download path for retry or restore. [Image preview controller](../ios/screens/images/CGXImagePreview.m)
- **Fixture.** Replay success then revocation, a network failure, and a deletion with restore permitted. Only the retry scenario shows Retry, only the restorable asset shows Restore, and the revoked image cannot open from cache.

### Image viewer

- **Input.** A gallery route has an ordered list of eligible items, selected item ID, source attribution and a permitted action set per image. Resolve a missing selected ID deterministically by showing the source block or a valid item.
- **Rendering.** Open the selected image full screen with position in its group and neighboring accessible items. Present sources, captions and permitted share, save, edit or feedback actions. Keep an error/retry state on the current item if only its full-size version fails.
- **iOS 6.** Extend `CGXImageViewerController` with the item list and stable selection. Reuse existing preview and delivery routing. Manage a small page window around selection and defer full-size decode until selection or zoom requires it. [Image viewer](../ios/ui/CGXImageViewerController.m)
- **Fixture.** Open the second of three images, make its full-size request fail, swipe to the third and return. The correct captions and action sets follow the item and retry remains attached to the second image.

### Image zoom and accessibility

- **Input.** Supply dimensions, display caption/title, alternative text, supported zoom, source identity and a local motion/animation preference. Keep a fallback label for remote assets with no caption.
- **Rendering.** Offer pinch and double-tap zoom, pan bounds, fit/reset, and an accessibility path to zoom and close. Restore VoiceOver focus to the invoking cell when dismissed. Loading and failure placeholders communicate actual state.
- **iOS 6.** Reuse `UIScrollView` zoom delegate, label elements and kit controls from `CGXImageViewerController`. Keep zoom scoped to the current image and width. A local motion setting can suppress scale/fade transitions or default animated media to still. [Image viewer](../ios/ui/CGXImageViewerController.m#L67)
- **Fixture.** Open, zoom, rotate, reset and close a named image in motion-free mode. Buttons remain operable, VoiceOver announces one caption, and focus returns to the same image cell.

### Panoramic images

- **Input.** A panorama cue comes from a verified projection tag plus its image, dimensions and optional framing metadata. A local fixture can use `projection: "equirectangular"` with bounded yaw, pitch and field of view. A wide aspect ratio alone is an ordinary image.
- **Rendering.** Open a dedicated panoramic surface after the texture is ready. Drag adjusts yaw/pitch and pinch changes field of view. Clamp pitch and field of view, wrap yaw, and offer the standard full-screen still when the projection is unsupported or the texture fails.
- **iOS 6.** Implement a low-resolution textured sphere or panorama mesh in OpenGL ES 2 with an explicit camera matrix and bounded texture size. Use touch gestures and accessible increment/decrement controls, with static image fallback on graphics failure or insufficient memory.
- **Fixture.** Open an equirectangular grid and pan across the horizontal seam. The image wraps without jumping and keeps vertical bounds. A separate wide image without a recognized projection launches the regular viewer.

### Inline image actions

- **Input.** Compute action availability separately for copy, save to Photos, share, edit, feedback and Library. Inputs include asset phase, ownership, access policy and whether the app has the original file or only a preview.
- **Rendering.** Offer permitted actions in the inline overlay, a long-press action sheet or viewer controls. Show progress/confirmation for asynchronous actions and avoid offering an original-quality export of a cached thumbnail alone.
- **iOS 6.** Route through the conversation's existing asset/viewer action handlers, `UIPasteboard`, `ALAssetsLibrary` and `UIActivityViewController` where appropriate. Verify the asset again at action time, and use a named failure for denied Photos permission. [Picture actions](../ios/chat/CGXChatPictureActions.m#L1)
- **Fixture.** A preview-only image exposes open and source actions. Once the original is verified, Save becomes available. A denied Photos request leaves the image open and offers a readable failure.

### GIF viewer

- **Input.** Accept GIF frames and timing properties, or a verified sprite-sheet descriptor with per-frame rectangles, durations and loop count. Store playback rate, seek index and paused state per selected asset.
- **Rendering.** Show poster and playback controls plus frame scrubbing/seek and playback rate. Preserve variable durations, support finite or infinite looping and stop or pause offscreen. Save/share the original supported animation or an explicitly exported animation.
- **iOS 6.** Decode with Image I/O, reading per-frame timing and falling back to a reasonable minimum for zero/bogus delays. For sprite sheets, crop validated rectangles on demand. Use `CADisplayLink` or a bounded timer with an elapsed-time accumulator and frame cache. [Image I/O GIF metadata](https://developer.apple.com/documentation/imageio/gif-image-properties?language=objc)
- **Fixture.** Play three synthetic frames of 80, 120 and 200 ms at half speed, seek to the third frame and pause. The clock uses scaled delays and the share output contains all three original frames.

### Uploaded audio

- **Input.** An authorized asset ID or admitted file URL can carry duration, waveform metadata and a transcript reference. Keep playback, buffering, paused, ended and error state separate from download state.
- **Rendering.** Present a compact player with play/pause, elapsed and total duration, and seek behavior when supported. Keep the transcript accessible. Missing permission, unsupported audio and interrupted playback have distinct outcomes.
- **iOS 6.** Reuse the existing audio action path and kit state. Use `AVAudioPlayer` for an admitted local file or `AVPlayer` for a compatible source when streaming is needed. Follow the existing audio-session policy and stop scoped playback on logout or revoked authorization. [Conversation audio actions](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L303)
- **Fixture.** Play a known three-second WAV, interrupt and resume from position, then revoke the asset. Duration/elapsed stay coherent, playback stops on revoke, and the visible transcript remains readable.

### Uploaded and linked video

- **Input.** A typed video can carry video asset and poster, duration, optional separate audio reference, and a verified provider action for linked content. Resolve uploaded and provider-linked videos through separate typed adapters.
- **Rendering.** Show a poster before playback. Provide normal play/scrub/mute and expand where supported, plus save/share only when authorized. A linked provider opens its supported detail or safe link when direct playback is unavailable.
- **iOS 6.** For verified compatible MP4/HLS, use `AVPlayer`, `AVPlayerLayer` and Kit controls. Budget decode and resource use, validate the asset type and keep poster fallback. Only combine separate audio/video pointers when the service provides enough timing information and the combination has been admitted.
- **Fixture.** One clip has a poster and local MP4, one points to a provider and one has an unsupported codec. The first seeks, the second follows its safe action, and the third preserves its poster and readable error.

### WebM media

- **Input.** The official bundled visual component routes `.webm` through a dedicated WebM viewer based on its source file name. Locally normalize media type and container along with file bytes or an asset ID and validate the container before playback.
- **Rendering.** Present a viewer only after detecting a supported source, and retain a poster plus precise unavailable state if no suitable decoder is present. Reused rows cancel old playback and stale completion callbacks.
- **iOS 6.** Prefer a compatible rendition supplied by an approved host that converts the asset to MP4. A fully local alternative needs an audited armv7 WebM decoder and memory/CPU checks for the target device. Preserve authorization and original asset identity through either action.
- **Fixture.** Deliver a WebM fixture with a compatible poster and approved MP4 rendition, then an unsupported WebM. The first selects the rendition, the second stays bounded with an explicit fallback and no indefinite loading.

### Files from tools and chats

- **Input.** Normalize a file/artifact ID, ownership/scope, type, name, size and any verified preview route. The official model can route distinct preview types including image, video, remote document, Markdown, report, flashcards or site.
- **Rendering.** Show a file card in answer order with type/size and only admitted actions. The preview can show preparing, ready, failed or unavailable. Unknown types retain a verified open or download action when allowed.
- **iOS 6.** Extend existing file cells with type adapters. Use the local image/video paths for compatible media, a native Markdown view for text and `UIDocumentInteractionController` or Quick Look for verified supported files. Prefer an admitted static preview for documents that need a newer viewer. [Attachment views](../ios/screens/attachments/CGXAttachmentViews.m#L73)
- **Fixture.** An answer contains markdown and opaque binary files with the same display name. Selecting the first opens the correct local document, and the second stays downloadable under its own ID with no incorrect preview.

### File actions

- **Input.** Each file has explicit capability flags for open-original, download, share, copy/save, version history, move, favorite and delete, plus a typed request for destructive or remote operations where admitted.
- **Rendering.** Allow local copy/share when ownership and content permit. Show operation progress, error and cancellation, and refresh metadata after mutations. Deleting or moving an item should update its own card and close inaccessible detail views.
- **iOS 6.** Reuse the existing attachment controller and export hooks, `UIDocumentInteractionController`, `UIActivityViewController` and typed commands through the client API. Verify account scope at action and completion, use a staged local write for downloads, and separate local file cache actions from remote mutations. [Attachment views](../ios/screens/attachments/CGXAttachmentViews.m#L73)
- **Fixture.** Expose Download and Open for a read-only fixture, then enable Favorite but leave Delete disallowed. Cancel an in-flight download and assert that temporary bytes and disabled actions do not become available afterward.

### Inline citations

- **Input.** A citation ties a verified content reference to an ordered list of source IDs and presentation hint such as title, title with favicon, compact favicon group or file. Preserve source IDs even when URLs coincide or a title changes.
- **Rendering.** Place a pill or file attachment at the anchor. Show title, favicon and counter as appropriate. Activating a group opens its source detail, with a safe fallback icon or plain label if a favicon fails.
- **iOS 6.** Extend the existing citation resolver to produce attachment runs with source/visible bounds. Reserve Core Text run metrics for inline chips and use Kit controls for tappable overlays/VoiceOver. Resolve link actions through the existing sources controller and approved URL policy. [Citation resolution](../ios/core/CGXContent.m#L261)
- **Fixture.** The same URL appears in two mentions with different groups and one absent favicon. Tapping each shows its own groups and the failed favicon falls back to a readable label with a stable hit target.

### Source panel and rich links

- **Input.** Normalize source classes such as web, file, app and memory with title, snippet, attribution, optional icon/date and destination. Additional metadata appears only when the source type and audience admit it. Keep trust and verification separate from display fields.
- **Rendering.** Present an ordered source list and richer card/detail layout as applicable. Load favicons independently with placeholders. Describe the destination before opening an unverified link and preserve native file/in-app routes separately from web URLs.
- **iOS 6.** Extend `CGXSourcesSheet` and the existing navigation guard. Keep per-source load state and scheme/allowlist checks across redirects. Open approved URLs through the app's existing explicit Safari action. [Source navigation](../ios/chat/CGXChatConversationController.m#L903) · [Sources kit](../ios/ui/CGXSourcesSheet.m)
- **Fixture.** Open a source panel containing an approved site, a missing favicon, an unverified link, a file and an inaccessible private source. Authorized items remain navigable, the missing icon has a placeholder, and the private source is omitted.

### Footer sources and navigation

- **Input.** Use grouped source IDs, explicit footnote items and a separate typed file navigation list when present. Dedupe identical logical sources while retaining order, counts and association with the originating message.
- **Rendering.** Place the sources button or file navigation list after the body. Use the same normalized source records for inline markers and footer access, with ordinary copy/VoiceOver behavior preserved for footnote text.
- **iOS 6.** Pass groups of source IDs to the existing answer footer and source list. Keep file rows distinct from URL rows and apply permission and capability filters before computing the footer count. [Answer footer entry](../ios/chat/CGXChatConversationController.m#L330)
- **Fixture.** A visible source occurs both inline and in a two-source footer, and one file entry is revoked between renders. The visible source appears once in the panel, the count adjusts, and the revoked file cannot open.
