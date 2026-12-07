# Message rendering: priorities

This plan ranks every feature in the [rendering map](message-rendering-map.md)
by how much it matters in ordinary conversations, records what keeps each one
from ✅, and says how it gets there.

Statuses:

- ✅ the conversation shows the feature as its notes describe. A check on the
  phone backs it; a row may be ✅ without every case run there when the code
  path is complete and the cases share it.
- 🟡 partial: 50–90% built. The part that works is used in conversations; the
  row's note names what is left. Roughly: the main case works and one or two
  secondary cases (a format, an action, a fallback) do not.
- ⬜ under half built, or only a gallery demo or an API handler.
- ⛔ blocked: the service gives this client nothing to build on yet; the note says what is missing.

- **P0** appears in almost every answer, or loses or garbles content today.
- **P1** is common but not in every conversation, or completes a P0 surface.
- **P2** is rare, needs a service we cannot reach, or is blocked on iOS 6.

The gaps come from a source review on December 6, 2026 (after `fa9e493`).
Size: S under an hour, M a few hours, L a day or more.

## Foundations

Most P0 rows share three foundations. They are built first.

1. **A Markdown syntax tree.** `CGXMarkdownView` parses line by line and builds
   views directly. That one design causes a dozen gaps: no `~~~` or indented
   fences, no fences inside list items, nested quotes shown as a literal `>`,
   table alignment ignored and `\|` split, no `_em_`, autolinks or hard breaks,
   images shown as `!` and a link. The fix is [md4c](https://github.com/mity/md4c)
   (C, MIT, CommonMark with GFM tables, task lists, strikethrough and `$` math
   spans), pinned in `make deps`, behind a `CGXMarkdownDocument` tree that has no
   UIKit in it, so offline fixtures can check the tree and the readable text.
2. **Typeset math.** Formulas are an italic Unicode approximation today. The
   official app tries iosMath first; [iosMath](https://github.com/kostub/iosMath)
   targets iOS 6, draws with Core Text and ships the Latin Modern Math font.
   Pinned in `make deps`, compiled with ARC per file, wrapped in a kit view with
   ascent and descent for inline placement. The readable approximation stays as
   the fallback.
3. **References that keep their data.** `WReference` keeps a few fields and
   rejects the whole message on one unexpected value; `CGXContentResolveCitations`
   deletes every marker it does not know. References must keep their typed
   payload (`items`, `images`, `sources`, `alt`, `prompt_text`), a bad reference
   must drop alone, and an unknown marker must leave its `alt` text.

## Progress

P0 is closed: every row below is ✅. On December 7, 2026 one conversation on an iPhone 5
(builds 294–299) went through image generation in a new chat, a Markdown test answer
(headings, emphasis, inline code, strikethrough, autolinks, nested quotes, a fence inside a
list item, a nested task list, an aligned table with an escaped pipe, a `~~~` fence), a
Python tool run with inline and display math, a web search with photos and source pills,
and a Markdown image whose link failed. It fixed what it found: the first image of a new
chat ended "not confirmed" (`_aid` never set, the history was not read), visual answers
drew inline math as text and dropped strikethrough and code spans, an entity in an answer
flattened its nested lists, a nested task had no indent, and a failed picture in a visual
answer showed no description. Rows not exercised on the phone that day (VoiceOver, the
shared view, footer sources, `image_group` layouts) are ✅ on their offline fixtures and
earlier phone passes; their routes are complete.

P1 work done so far, each committed with offline checks:

| P1 feature | Commit |
|---|---|
| Image viewer: paging through a group, attribution, loading and failed states | `2c56f65`, `9f4d997` |
| Image zoom and accessibility: VoiceOver zoom and paging, escape to close, focus return | `9f4d997` |
| Deleted, blocked and failed images: no Retry where it cannot work, no cached picture | `3a746ef` |
| Code versus visual preview: a drawn SVG switches to its source with Copy | `94ada9f` |
| Copy variants: an answer with a table also copies as HTML | `0f800a3` |
| Static chart fallback: a run's chart picture whole and titled, opens in the viewer with Share; otherwise its title and why there is no picture | `1229123` |
| Reasoning and interrupted output: an answer the service ended early is cut with Continue after a reload; a failed or interrupted run says so | `c2acff3` |
| Declarative templates: an unknown component shows the fallback its node carries, in place | `2d104a5` |
| Inline citations in visual answers: a Cite pill starts with its site's icon, as in Markdown | `7c62666` |
| Inline image actions: a long press or the viewer saves, copies and shares the full-size picture and opens its source page | `b449824` |
| Suggested follow-ups: `followup_a` and its kin decoded; a list under the latest answer or a dotted link in its text; a tap fills the message field and never sends | `e3c32dc` |
| Generation progress card: a developing instant photo from the image tool call; the picture follows in place | `e29ddf4`, `e159947` |
| Link lists and summaries: `nav_list` and `tldr` references in place of their markers | `e159947` |
| Files from tools and chats: a downloaded answer file opens in Quick Look | `e159947` |
| Answer variants: a read-only pager on regenerated answers and edited prompts | `92baa28` |
| Run pictures: a picture a code run drew is downloaded and shown in the answer | `8c675cd` |
| Sandbox file links: a `sandbox:/mnt/data/…` link downloads through the interpreter endpoint and opens with Open in… | `da3e9ad` |
| Text and media primitives: a `markdown` component in visual answers | `e29ddf4` |
| Inline image actions: the long-press sheet on generated images | `e159947` |
| Source panel and rich links: each source shows its publisher, publication date and an excerpt | `a7a84c9` |
| Layout primitives: carousel and flow in visual answers | `579a9ca` |
| Structured chart widgets and chart interactions: formats, bands, reference lines, legend toggles, sideways scrolling | `1ce58cb` |
| Loading and error states: picture retry, readable fallback for undrawable or missing widgets | `ec7f4ad` |
| Input controls: switch, select, slider and text field in visual answers | `6796a29` |
| Surface-specific layout: the shared view resolves pictures and link lists and lists its sources | `1aac0a8` |
| Forms and clarifications: a button under the last answer that waits for questions or an action | `657fe3c` |
| Code execution results: a card per visible Python run under its answer, opening its code and output | `4dd5389` |
| Widget state across streaming (part): a visual answer keeps its state when its card is reused or remeasured | `219fd9b` |
| Reference placement: a visual answer's Cite pill opens the source panel for its sources | `ee0606c` |
| Widget invocation in a message: a chart's "Show larger" page | `ef6b07a` |
| Structural message parts (part): a slot before the body, used by code run cards | `9998522` |

| P0 feature | Built in |
|---|---|
| Native Markdown, inline formatting, quotes and lists, tables, fenced code, typography, accessibility | md4c tree (`b18ff74`) |
| Inline and display math, math engines and fallback | iosMath (`7b54570`, `bf264de`) |
| Content references, footer sources, inline search images, structured image groups | `efacfda` |
| Typed message content | part order and readable fallbacks (`76b5b6b`) |
| Inline citations | pills (`efacfda`), site icons (`a2f9aba`) |
| Hidden references and attribution | shared view (`efacfda`), locked chat transcript (`8fdf296`) |
| Markdown images and the group viewer | `b18ff74`, `2c56f65` |

## P0

| Feature | Status | Gap today | Route to ✅ | Size |
|---|:---:|---|---|:---:|
| Typed message content | ✅ | One bad reference fails the whole message; text, images and unknown parts lose their order; `code`, `execution_output` and `system_error` have no readable form | Drop a bad reference alone; keep part order through state; readable fallbacks per kind | M |
| Native Markdown | ✅ | Line parser without a tree (see Foundations) | md4c tree, views built from it, fixtures on the tree | L |
| Inline formatting | ✅ | No `_em_`, `***x***`, double-backtick spans, autolinks; a tap anywhere in a paragraph opens its link | md4c spans; link hit-testing per wrapped fragment | M |
| Quotes, lists and dividers | ✅ | `> >` shows `>`; list items hold no code, quote or table; task items lose nesting and checked state | Recursive blocks from the tree; check mark view with VoiceOver state | M |
| Markdown tables | ✅ | Alignment ignored, `\|` splits a cell, no row and column context for VoiceOver | Alignment and cells from the tree; cell elements with header context | M |
| Fenced code | ✅ | `~~~`, fence length and indented fences unknown; one keyword list for every language; code text does not follow the text size | Fences from the tree; language-aware tokenizer for common languages; scaled code font | M |
| Typography and spacing | ✅ | Code font fixed at 11.5 pt | Scaled with the five text sizes | S |
| Accessibility and text sizing | ✅ | Headings without header trait; several links read as one element; table cells without context | Traits and elements from the tree | M |
| Inline and display math | ✅ | Not typeset; `$…$` ignored; text after `$$…$$` on a line is lost | iosMath view inline and in display blocks; md4c math spans plus `\(…\)` and `\[…\]` | L |
| Math engines and text fallback | ✅ | Readable approximation only | iosMath first, readable text when it rejects the formula, TeX source for copy | M |
| Content references inside prose | ✅ | Unknown markers vanish; data dropped; no grouping | Keep typed data; unknown marker leaves its `alt`; one marker, one group | M |
| Inline citations | ✅ | Bold host links, one per source; a tap opens a link chooser | Pill with favicon, title and `+N`; tap opens that group's sources | M |
| Footer sources and navigation | ✅ | `sources_footnote` and nav-list sources lost or counted wrong | Footer sources from all reference kinds, deduped, counted once | S |
| Hidden references and attribution | ✅ | The shared view shows raw text and repeats "### ChatGPT" on long answers | Shared view resolves references and joins continued rows | S |
| Markdown images | ✅ | `![alt](url)` shows `!` and a link | Image block from the tree, reserved size, alt text on failure, viewer on tap | M |
| Inline search images | ✅ | `i` markers and `image_v2` references vanish in ordinary answers | Picture in place from the reference's image data | M |
| Structured image groups | ✅ | `image_group` vanishes; `AsyncImageGroup` draws one picture | Gallery, bento or carousel by hint; viewer with the whole group | L |

## P1

| Feature | | Gap today | Size |
|---|:---:|---|:---:|
| Structural message parts | 🟡 | Done: a slot before the body (`leadingPartViews`), where a code run's card now sits above the answer's text, checked on the phone; a code run's pictures sit on its card; a Code Interpreter file's card goes right under the paragraph that links it (`![](cgx-part:N)` after the link's paragraph, not inside code), checked in the gallery (Markdown page). A visual answer shows its own tree, so its file cards stay under it (checked on the phone, build 354). A visible Python run shows its card while it runs and the answer streams: the stream decoder sends the turn's runs when one starts, ends or prints, and the read-back replaces them (checked offline; live on the phone, build 356: the stream carried the run, a `python` call on the commentary channel and its `execution_output` with `aggregate_result`, and the answer ended with its card; the run took under the 3 s between screenshots, so the card was not caught on screen mid-run). Left: files the answer links still come with the read-back | L |
| Widget state across streaming | 🟡 | Done: what the person set in a visual answer (checkboxes, switches, fields) survives scrolling away and back and remeasuring: the last 24 answers' scripts are kept by their code and shared by the cards that show or measure them. A visual answer whose script arrives while the answer streams shows at once as a provisional tree: local controls work and keep their values into the final answer (same code, same script), and "Show larger" waits, dimmed, until the answer ends (checked in the gallery on the phone, `chatgptxkit://page/Visual?open=5`). Left: whether the service sends the script before the answer ends was not seen live (the stream decoder passes it through when it does), and a script whose code changes mid-stream starts over | M |
| Reference placement | ✅ | Each reference has a compact form in the answer's flow and an expanded one: a source pill opens the source panel with just its sources, in Markdown and now in visual answers too (site, date and excerpt where the answer has them); a picture opens the viewer; a link list or summary sits in place of its marker. Checked on the phone (the STScI pill of the James Webb answer). When the panel closes with Done, VoiceOver goes back to the text block that carries the pill (a visual answer's pill: its answer; Sources under an answer: the action bar). Built; not driven with VoiceOver on the phone (that would change a system setting) | M |
| Image viewer | ✅ | Paging through a group, attribution, loading and failed states | M |
| Image zoom and accessibility | ✅ | VoiceOver zoom and paging, escape to close, focus returns | S |
| Inline image actions | ✅ | Answer pictures and generated images: a long press acknowledges the touch and offers Open, Save to Photos and Share… (generated images keep their own Save and Send) | S |
| Deleted, blocked and failed images | ✅ | No Retry where it cannot work; blocked and deleted states | S |
| Source panel and rich links | ✅ | Each row shows the publisher (or host) with the publication date and an excerpt of up to three lines, read by VoiceOver too. Checked in the gallery in both themes and offline; the live answers of the test day carried plain links, not citations. Not done: separate kinds for file, app and memory sources | M |
| Copy variants | ✅ | An answer with a table also copies as HTML | S |
| Code versus visual preview | ✅ | A drawn SVG switches to its source with Copy | S |
| Answer variants | ✅ | An edited prompt and a regenerated answer show “‹ 1 / 2 ›”; a tap reads the conversation again at the next variant's newest leaf. The server's current node is left alone, the next message goes under the branch on screen, and the server's head wins again once it descends from the chosen node. Prompt pager checked on the phone; the answer pager offline only, since this client has no Regenerate button yet (`chat.regenerate` is API-only) | L |
| Notices under an answer | ⛔ | The cut note stays. Blocked: the conversation and stream decoded here carry no other notice under an answer (no moderation, policy or model-change note in the message metadata of the test day), so there is nothing to show; revisit when a fixture with one turns up | M |
| Surface-specific layout | 🟡 | Done: the shared view resolves an answer's references as the chat does (search pictures, link lists, fallbacks in place of their markers) and lists every source of the chat once, with its site, date and excerpt, opening in Safari; the locked view's sources gain the same detail. Built and checked offline; not opened on the phone (no shared link at hand, and making one publishes the chat). Left: the account's own pictures stay out of the shared view (a private fetch) | M |
| Streaming image generation | ✅ | The picture arrives in the answer without a reload, after a progress bar. The service's partial frames are not used: none reached this client, and on December 7, 2026 a plain progress bar was chosen in their place | L |
| Generation progress card | ✅ | From the tool call until the picture arrives the answer shows the placeholder with "Creating image…" and a plain progress bar on the app's estimate (the service gives no percentage); one picture per turn, no per-item progress for several | M |
| Files from tools and chats | 🟡 | Done: a downloaded answer file opens in Quick Look (its own Open in… and Print) from a private temporary copy, removed when it closes. Code Interpreter links `[name](sandbox:/mnt/data/…)` become file cards under the answer; Download (or a tap on the link) checks that the answer's text carries that link, asks `GET /backend-api/conversation/{id}/interpreter/download` for the file and fetches it from the account's content route or a signed file-host link (without account credentials), then Open in… as for other files. If the service refuses, the card says the file stayed in the sandbox and points to the web. Checked live on the phone (build 333): a `.cab` the model made downloaded (103 bytes) and opened in the Open in… menu. A finished answer is read back from history once, so the file and run cards appear as soon as it ends | M |
| File actions | 🟡 | Done on this device: download, then Quick Look with its Open in…, Share and Print. Left: favourite, move, delete and version history, which the client API does not reach (it has only the asset reads) | M |
| Code execution results | 🟡 | Every visible Python run of any chat (read from its history) is a card under the answer it belongs to: its state, the first line of its code and the last lines it printed or its error, with Code and output opening the Analysis results page for that run (code with Copy, every output, chart titles). Runs inside a thinking model's hidden reasoning stay hidden. Checked on the phone on the test day's run (first ten primes). Pictures a run drew are downloaded and shown on its card (see Data Analysis result row). The card appears while the run happens (running, then its output) and is replaced by the read-back when the answer ends; live, the stream carries the call and its output (build 356), the card mid-run was not caught on screen | M |
| Data Analysis result row | 🟡 | The inline row exists for code runs (see above). A picture a run drew (its `image_url` file) is downloaded like the answer's own images, through the same private vault, and shown on that run's card, under its output, with the viewer; the download is admitted because the file belongs to one of that answer's runs. The card counts only charts it does not show, and the page notes that its picture is in the answer. Checked on the phone (build 342) with a matplotlib sine wave: the picture is on the run card and opens in the viewer. Left: retry and export | M |
| Static chart fallback | ✅ | A chart kept as an account file is downloaded and shown in the answer (see Data Analysis result row); one that is only described keeps its title and the reason | S |
| Declarative templates | 🟡 | Bound expressions beyond the script's own state are not compiled | S |
| Host-defined cards | 🟡 | A card the kit has a factory for (charts) is drawn natively; any other host card shows the fallback its node carries, else its data as a table under its title, else a quiet line, so none renders as nothing (`ec7f4ad`, `2d104a5`). Left: native factories for further families (weather, stocks and the like are P2) and mediated actions from such cards | M |
| Layout primitives | ✅ | `carousel` (also `hscroll` and a horizontal `scroll`): cards side by side in a sideways scroll, the next one peeking in, page dots under them (`itemWidth` in points or %, `dots: false`); `flow` (or `wrap: true` on a row) wraps its items onto new lines. Checked in the gallery on the phone; the swipe itself was not driven there (the touch tool drives only the app) | M |
| Input controls | ✅ | Besides checkbox and button: `switch` (`toggle`), `select` (`segmented`, `radio-group`; options or `option` children: a segmented control for up to four short ones, else a button that opens a sheet), `slider` (`range`; min, max, step, reported on release) and `input` (`textfield`, `textarea`; placeholder, number keyboard, reported when editing ends), each calling the answer's own handler with the new value; light and dark, VoiceOver labels. Checked in the gallery on the phone in both themes; the controls were not operated there (the touch tool works only in the app) | L |
| Text and media primitives | 🟡 | Done: math is typeset, a `markdown` component is drawn by the Markdown view, code widgets and pictures as before. Left: audio and provider video components | M |
| Loading and error states | ✅ | A picture that failed to load shows a retry mark and loads again when touched (VoiceOver hint too); a widget this client cannot draw shows the node's fallback, else its data as a table under its title (a pie chart's rows), else a quiet line; a widget whose data never arrived says so and suggests reloading. Checked in the gallery on the phone; the retry tap was not driven there. A visual answer shows only once the answer is done, so there is no in-stream widget placeholder (see Widget state across streaming) | M |
| Structured chart widgets | 🟡 | Done: value formats (`valueFormat`, a series `format`, an axis `format`: currency, percent, units, compact, digits, prefix and suffix), bands on y or x (`bands` / `referenceAreas`) and reference lines (`referenceLines`), missing points as gaps. Checked in the gallery in both themes. Left: the field names follow recharts and are not yet confirmed on a real answer's chart (none came up that day) | M |
| Chart interactions | 🟡 | Done: a tap on a legend entry hides or shows its series (one always stays); a long series scrolls sideways (`scrollable`, `visiblePoints`, over 24 bars or 60 points), opens once at `initialIndex` / `scrollTo` or the end, and keeps later scrolling; vertical drags still scroll the conversation; VoiceOver stepping keeps the point in view. With two or more series VoiceOver sees the plot (adjustable, as before) and a button per legend entry, "Shown" or "Hidden", that a double tap toggles (iOS 6 has no custom actions, so the chart is an accessibility container). Left: the toggles and the sideways drag were not driven on the device (the touch tool works only in the app), and the VoiceOver buttons are built but not heard | M |
| Link lists and summaries | ✅ | Done: a `nav_list` is its title and one row per page (the title as a link, its site), a `tldr` a link with its snippet, in place of the marker; pages stay in Sources. Thumbnails are not drawn; checked offline (the live news answer of the test day had no list) | M |
| Suggested follow-ups | 🟡 | Done for content references. The follow-up shelf is built: after a send, an answer marked `metadata.conversation_followup_suggestions_eligible` gets one `chat.followupShelf.get` (`POST /backend-api/conversation/<id>/followup_suggestions` with `{assistant_message_id}`, suggestions `{id, title, body, tier, source_id}`), shown in the same list under the answer. Live on the iPhone 5 (builds 358 and 360): the flag arrives, but the service answers 404 "Not Found", so the address prefix or a client gate is still unknown; after a 404 the app pauses the shelf for a week. A tapped suggestion is sent without `chosen_suggestion`: its wire shape is not confirmed | M |
| Forms and clarifications | 🟡 | The last answer that waits for questions or an action shows a green button under it (Answer the questions / Review the action). When it waits only for questions, the button reads them (one request) and the questions are drawn in the answer itself as structured choices (`CGXClarifyPartView`: one at a time, single or multiple choice, own answer, Skip / Next → Answer); the answer is sent from there and the questions leave the answer. An action to approve still opens its page. Built and installed on the phone (build 355); no answer waiting for questions came up, so the questions were not seen in place live. Left: seeing it on a real pending answer | M |
| Widget invocation in a message | 🟡 | A chart widget in a visual answer has "Show larger" under it, which opens the same chart on its own page (the full width, landscape too; light and dark). Checked in the gallery on the phone in both themes; no live answer with a chart came up. The page opens as the inline chart was left: hidden series and the chosen point (checked in the gallery, `chatgptxkit://page/Visual?open=4`). What the reader changes on the page (hidden series, chosen point) flows back to the inline chart when it closes and stays with that answer while it is shown (checked in the gallery on the phone, `chatgptxkit://page/Visual?open=6`). Left: other widget kinds have no expanded form | M |
| Reasoning and interrupted output | ✅ | Done; the service's recap ("Thought for 9s", "Worked for 6s") is read from history and titles the reasoning row in the reader's language | S |

## P2

Stable identity during updates (moved from P1 on December 7, 2026: a per-part key so an
update keeps each part's expansion, scroll and selection; today the key is the message, and
the resets it causes are rarely visible).

Weather forecast, stock quotes, sports, calculator and local time, product
displays, places and maps, learning and translation, canvas previews, writing
blocks, panoramic images, GIF viewer, uploaded audio, uploaded and linked video,
WebM media, typed media beyond images, SVG
chart rendering, mathematical plots, native SVG assets beyond the current subset,
interactive Data Analysis charts, data grid, incremental template patches, compiled
templates, local and service actions, long text and selection, truncation and the
parallel Valdi view, Codex Markdown and media, Codex task events, research and
retrieval, code-backed artifacts, tool result cards, browser activity.

Completed Mermaid fences render through Merman and appear as the diagram with a
code disc beside it; the code has "Diagram" in its header. The kit paints DrawList with Core Graphics and Core Text and
displays bounded native raster output for the other supported families. The preview
opens in the existing zoomable viewer. Unsupported input remains copyable code.
[Family coverage](message-rendering-map.md#mermaid-family-coverage-in-chatgpt-x)

Blocked on stock iOS 6 (its `UIWebView` runs only ES5): DIL WebWidget, app blocks,
MCP Apps UI, the ecosystem widget lifecycle, HTML visualizations and their
sandboxed document, and Codex HTML visualizations and controls. Each needs a
readable fallback, not a web view.
