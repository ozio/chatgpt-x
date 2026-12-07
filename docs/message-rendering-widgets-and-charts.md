# Implement message widgets and visualizations on iOS 6

This companion to the [message rendering map](message-rendering-map.md) covers
templates, embedded apps, charts and generated visualizations. The map records
the observed behavior of ChatGPT iOS 1.2026.328 and points to the corresponding
evidence. This guide turns those observations into ChatGPT X implementation
targets. Examples are synthetic. Object properties in examples are proposed
local data fields unless explicitly identified as source fields. Release flags,
availability and private provider contracts require separate verification.

## Shared implementation

Parse typed references in the wire layer and retain their order and association
with the parent answer. Build a validated presentation object before creating
views. The kit owns measurement, drawing, accessibility and delegate callbacks.
The app owns requests, subscriptions, state and authorization. Use the existing
theme, buttons and part views. For new controls, use the kit design workflow.
[UI kit brief](ui-kit-brief.md) · [UI kit components](ui-kit.md)

Start with static cards and their detail screens, then extend the compiled
template renderer and native chart adapters. Add retained widget state and
incremental updates after independent node identity is available. Use an
explicit visualization result format for off-device diagram and document
rendering. An arbitrary executable app UI requires a host with its own
isolation and policy. Keep the readable Markdown, source links or static preview
available throughout these stages.

The following example describes the local boundary between parser and host.
A trusted app or server adapter chooses the kind and binds capabilities. The
template supplies content and data values.

```json
{
  "messageId": "message-1",
  "referenceId": "reference-2",
  "instanceId": "example-widget",
  "surface": "inline",
  "revision": 1,
  "kind": "template",
  "fallbackMarkdown": "**Trail checklist**",
  "tree": {
    "id": "root",
    "kind": "column",
    "children": [
      {"id": "heading", "kind": "text", "text": "Trail checklist"},
      {"id": "lamp", "kind": "checkbox", "stateKey": "lamp", "label": "Headlamp"}
    ]
  }
}
```

Use a bounded parser and renderer. Cap text, node count, nesting, media size
and decoded pixel dimensions. Validate dimensions and numeric scale values
before layout. Use a single generation identifier for each asynchronous
presentation and ensure callbacks still belong to its current message,
revision and view. Keep account-scoped state out of cross-account caches.

## Templates, widgets and embedded content

### Widget invocation in a message

- **Input.** The existing wire decoder resolves `model_dil_v2.clientDefinedWidgets` entries by `refIndex` into the message's `content_references`, then admits a typed widget object. Include message ID, stable reference ID, presentation surface, instance ID and revision in the host record. Older references can use their message-scoped ordinal when it is stable.
- **UI and port.** Bind a kit part at the reference position. Keep inline and expanded presentations associated with the same model and state, with separate view identities. Bind callback targets to the current instance and use the answer's Markdown if resolution fails. Start at [the wire adapter](../ios/api/CGXAPIWire.m#L264) and [client-defined widget dispatch](../ios/ui/CGXVisualAnswerView.m#L1007).
- **Fixture.** Add a second widget with the same kind to one message. Expand the first, toggle its control, then close it. The first inline instance reflects the update and the second stays independent.

### Declarative templates

- **Input.** Accept a versioned data tree composed of registered kinds, typed properties, stable node IDs and children. For bindings, compile an allowlisted expression such as `{"op":"get","from":"state","key":"lamp"}`. Keep explicit scopes for state, immutable constants and sanitized host data. Collect default values before creating children that read them.
- **UI and port.** Resolve each node against the native widget registry and send its values to the corresponding kit view. Reuse the [existing visual tree renderer](../ios/ui/CGXVisualAnswerView.m#L713). Treat unsupported kinds, expression operations or type mismatches as node-level fallback where the schema carries one. Invalid roots show readable Markdown.
- **Fixture.** A column contains a heading, a recognized checkbox with initial state, and an unknown child with fallback text. Validate the heading, checkbox and fallback order.

### Compiled templates

- **Input.** The current app decodes bounded `model_dil_v2.code`, together with `constants`, `appData`, resolved widget references and `fallbackMarkdown`. The project already has an independent parser, evaluator and tree builder. Give each admitted program a schema version and a digest over code and component dependencies.
- **UI and port.** Reuse [CGXDILScript](../ios/ui/dil/CGXDILScript.m#L14). Interpret admitted instructions with separately bounded evaluation and output. Pass current theme, constrained width and permitted host data as values. Cache the parsed program by its identity and rerun its tree derivation on data or environment changes. Rebuild the program only when its inputs such as code or dependencies change. A parse, evaluation or tree error exposes the Markdown fallback.
- **Fixture.** Load a synthetic checklist program, switch the theme, then replace a data value. Verify a change to its rendered values while the parsed program identity stays the same. Replace the program with an unsupported construct and verify the Markdown.

This synthetic program uses the current ChatGPT X interpreter's own tested
call syntax. The host can pass `{"title":"Packing"}` as `constants`.
`__dil.jsx` makes a node with a kind, props and children. `DIL.render` publishes
the tree. The named state key belongs to this invocation and its setter is a
local action. [Interpreter fixtures](../tests/dil-script/cases/state.js)

```javascript
DIL.render(__dil.jsx(() => {
  const labels = DIL.useConstants();
  const [packed, setPacked] = DIL.useState(false, {key: "pack-item"});
  return __dil.jsx("card", null,
    __dil.jsx("title", null, labels.title),
    __dil.jsx("checkbox", {checked: packed, onChange: value => setPacked(value)}, "Map"));
}, {key: "pack-card"}));
```

### Incremental template patches

- **Input.** Normalize admitted updates into an ordered batch with a base revision and new revision. Example operations `set(nodeId,key,value)`, `append(parentId,child)`, `insert(parentId,beforeId,child)`, `replace(nodeId,child)`, `remove(nodeId)` and `truncate(parentId,count)` are internal reducer operations.
- **UI and port.** Validate a batch against a candidate tree and apply it atomically. Choose view reuse by stable node ID and compatible kind. Preserve the selected block, first responder and scroll anchor when unchanged. If a batch misses its base revision or targets an invalid node, keep the last valid tree and wait for a fresh full snapshot. Invalidate the affected height cache and reuse the answer shell.
- **Fixture.** Focus a text field and append two sibling rows in one batch. Verify its focus and text survive. Send a patch based on an earlier revision and verify the visible layout does not roll back.

### Widget state across streaming

- **Input.** Store separate server revision, last acknowledged values, local draft values and in-flight action IDs under the message/reference/instance key. Use the host's final-message and read-only capabilities.
- **UI and port.** Mount a lightweight provisional tree when sufficient validated content is available. Allow local toggles where declared and retain their values during remeasurement and final promotion. Defer a service action until its target binds to a finalized message. Reconcile acknowledgements by request ID and discard state when the account or parent message is replaced. Preserve local-only drafts in memory unless persistence is explicitly supported. The [answer card](../ios/ui/CGXAnswerCardView.m#L243) shows a visual answer while it streams as a provisional tree; "Show larger" waits for the final answer.
- **Fixture.** Toggle a local checkbox during the preview, replace the stream snapshot and finalize the answer. Its value survives. Reuse the view for a different account and verify the state is cleared.

### Layout primitives

- **Input.** Admit row, column, box, grid, flow, stack, card, carousel, list and table kinds. Give parents spacing, padding, alignment and wrapping rules and children stable IDs and optional width or aspect bounds. Keep semantic order even when visual wrapping changes.
- **UI and port.** Extend the [native box and layout dispatcher](../ios/ui/CGXVisualAnswerView.m#L912) with explicit measure and layout passes. Use a horizontal scroll region for carousels and wide tables. Traverse overlapping stacks in accessible reading order and give scrollables a content size computed from bounded children. Reflow to a vertical stack at widths that cannot fit the requested columns.
- **Fixture.** Render three cards at 320 pt and on an expanded screen. Confirm that the grid wraps and the carousel scrolls without clipping focused controls.

### Input controls

- **Input.** Bind controls to typed state keys and explicit actions. Example values are a Boolean for a checkbox, choice ID for radio/select, bounded string for text, finite `min/max/step` for a slider and normalized date and time zone for a date picker.
- **UI and port.** Reuse the [visual answer button and checkbox handling](../ios/ui/CGXVisualAnswerView.m#L1019) and kit-supported text, select, slider and date controls backed by UIKit. Keep labels, validation hints, disabled state, selection traits and hit targets. Commit slider changes at the end of a gesture unless live local redraw is requested. Preserve first responder and relevant keyboard focus across updates.
- **Fixture.** Change a slider from 0 to 5 in an enabled widget and receive a text update as a patch. Verify the value clamps and remains visible. Show a read-only copy with the same values and unavailable input.

### Text and media primitives

- **Input.** Use explicit kinds for text, trusted style roles, Markdown, formula source, icon token, SVG, image URL or asset, audio and provider video. Media records carry alt text, aspect, optional thumbnail and availability.
- **UI and port.** Reuse Markdown and SVG paths in the [visual renderer](../ios/ui/CGXVisualAnswerView.m#L912). The existing image route supports direct assets and trusted component results, with loading, failure and resolved states, fit, aspect and expanded preview. Keep the thumbnail URL distinct from the high-resolution asset and route both through the app image layer. Reserve bounds while downloading and offer alt text or a tap-to-open thumbnail when decoding or playback is unavailable. Keep inline formula baseline and line wrapping separate from block media measurement. [Current image layout route](../ios/ui/CGXVisualAnswerView.m#L1111)
- **Fixture.** A card has a heading, one formula and an image with an unavailable thumbnail. The first two remain visible, fallback text appears in the image slot and no player starts.

### Forms and clarifications

- **Input.** Observed client-defined categories include `ask_user_input`, `ask_user_input_v2` and `ask_user_input_v3`. Decode recognized versions to question ID, prompt, typed choices, selection cardinality, optional free text and validation. Route unknown versions to a description.
- **UI and port.** Reuse [the existing clarification route](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L601). Reuse the kit's choice controls for one or many options. Keep a local draft until Submit, preserve it upon a recoverable error, and disable duplicate submissions until the bound reply is acknowledged. For unsupported actions, show the questions as readable prompts. Use the already admitted operation and independently verified service payload.
- **Fixture.** Show two questions, require one selection and permit optional text on the second. Attempt to submit before choosing, then submit once and redraw the submitted form with the chosen value.

### Learning and translation

- **Input.** Observed client-defined categories include `learning_flashcards`, `language_learning_block`, `pronunciation_block` and `translation_block`. Normalize to items with stable ID, prompt, answer or translation, source/target language, optional phonetic text, audio asset and action capability.
- **UI and port.** Use a stack of kit cards for reveal, Previous/Next and translation disclosure. Reuse the app media handler for pronunciation. Store revealed state while paging. A missing or denied audio asset leaves the phonetic and translated text visible. Register a separate host action for review feedback if available.
- **Fixture.** Reveal a flashcard, page to a second item, then return. The first item remains revealed. Denied audio on the second item leaves its text and accessible description intact.

### Weather forecast

- **Input.** The observed `forecast` reference separates location, current, daily and hourly records. Normalize dates with their offsets, temperatures with an explicit source unit, a description plus a day/night marker.
- **UI and port.** Display current conditions as a header, hourly readings in a horizontally scrolling strip and daily lows/highs in a list. Keep display zone separate from handset zone and make any unit control local. Synthesize descriptions from text fields and approved kit icons. With partial data render only available groups and keep location visible.
- **Fixture.** Compare 0 °C and 10 °C data across a destination's midnight while the handset uses another zone. Switching units yields 32 °F and 50 °F and preserves the destination dates.

### Stock quotes

- **Input.** Observed finance payloads carry ticker, quote history with timestamp and close values, current price/change, currency, update time and available periods. Normalize periods by stable key and sort samples by time.
- **UI and port.** Use [CGXChartView](../ios/ui/CGXChartView.m#L29) for a time series with accessible quote values and a kit selector for periods actually supplied. Apply the market timezone in labels, show the quote timestamp and keep the existing period on transient errors. Display price and timestamp without an interactive chart when history is missing.
- **Fixture.** Admit two periods with an irregular gap and one stale timestamp. Verify the period switch changes the domain and the point selection updates the price annotation. Omit a third period and verify it has no control.

### Sports schedule and standings

- **Input.** The observed `sports_schedule` reference carries league, games, teams, date and live status. `sports_standings` carries league, grouped divisions, headers, teams and ranked values. Admit score fields as optional while games are upcoming.
- **UI and port.** Use accessible scoreboard rows grouped by date and table parts for standings. Keep columns horizontally scrollable with team identity readable. Show live/postponed only from explicit states. Reuse permitted team details and tolerate absent images or scores.
- **Fixture.** Put a scheduled game without a score above a completed game with score zero and two tied rows. Keep the missing score distinct from zero and preserve source tie order.

### Calculator and local time

- **Input.** The observed calculator reference contains an expression and result with optional affixes. Time references carry an absolute instant, display locale and offset. Store an explicit zone ID when provided and validate it before formatting.
- **UI and port.** Present a concise card with separate expression/result labels and copy the verified result. Treat an expression as display content. A local recompute feature can interpret an independently defined arithmetic grammar. Display the requested zone and locale in the time card. Use readable fallback text for absent or invalid values.
- **Fixture.** Render expression `2 + 3` with result 5 and an instant displayed at UTC+09:00. Changing the handset zone leaves both supplied results stable.

### Product displays

- **Input.** Observed kinds include `products`, `product`, `product_entity` and related grouped or review references. Normalize product ID, display mode, title, approved thumbnail, labeled price/currency, merchant, variant IDs, offer/source links, rating and review count.
- **UI and port.** Start with tappable inline names, hero cards and horizontal lists. Share a detail model with comparison tables, preserving the product ID in each column so image insertion and taps stay aligned. Offer variants, reviews and merchant links where present. A missing image keeps the name, and an unavailable link leaves a read-only card. Merchant or checkout actions require an admitted capability and a separate user action.
- **Fixture.** Show two products, one thumbnail missing and the second with two variants. Change the second variant and verify its visible price and merchant action refresh without changing the first column.

### Places and maps

- **Input.** Observed categories include `businesses_map` and `map`. Normalize ID, name, valid latitude/longitude, optional address/rating, group and permitted detail links. Accept a route from verified geometry and mode. When using GeoJSON, normalize `[longitude, latitude]` to latitude/longitude coordinates.
- **UI and port.** Start with a place list and selectable pins in an independently designed public MapKit kit component. Map overlays can use `MKPolyline` for admitted geometry. Share selected ID between cards and pins and fit bounds without losing user map position during updates. If map tiles or geometry are unavailable, preserve place names, addresses and link actions.
- **Fixture.** Load two Tokyo places, one invalid coordinate and a synthetic route. Only valid pins appear, and the invalid point's valid label/address remains in the list. Disable tiles and verify directions links and fallback list remain accessible.

### Link lists and summaries

- **Input.** Observed `nav_list` and `tldr` references carry an ordered set of titles, destinations, attribution and optional thumbnail or snippet. Decode each item and preserve provenance and permitted URLs.
- **UI and port.** Reuse safe destination handling and the [source presentation route](../ios/chat/CGXChatConversationController.m#L946) for cards or list rows. Keep an intentional summary above items and fallback to title plus domain if no image or snippet loads. Open browser or app destinations on a user tap through the host.
- **Fixture.** One preview has a snippet and no thumbnail. A second has an unsupported URL. Verify the first opens the admitted destination and the second preserves readable text with no tap action.

### Suggested follow-ups

- **Input.** Normalize prompt text, placement (inline, bottom list or paragraph), associated answer ID and an explicit action capability. Keep label and actual prompt distinct.
- **UI and port.** Place compact buttons or links from primary content order. On a single tap populate the composer, or use the normal send path in a surface that explicitly offers immediate sending. Preserve the correct parent message and leave read-only suggestions visible without mutation.
- **Fixture.** Open a response with three follow-ups, tap the second and verify the draft contains its prompt. A repeated render and an inaccessible third suggestion send no requests.

### Writing blocks

- **Input.** Normalize artifact ID, revision, kind (e.g. Markdown or email), title, body and capability set. Email records may include subject, recipient list and visible sender selection.
- **UI and port.** Render a compact draft with Copy and Open. Present the expanded editor as a separate kit screen with selection, local edits and saved/server revision. Reuse the existing [email draft handling](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L662) and independently authorized send action. Keep failed or conflicted edits available for resolution. Read-only drafts keep selection and export.
- **Fixture.** Open an email block, edit the subject, cancel a send, then return. The edited draft remains visible and the recipient has not received anything.

### Canvas previews

- **Input.** Use an artifact ID and revision, title, content format, optional preview Markdown and a tool state. Link the final artifact to the same message part.
- **UI and port.** Render a title bar and bounded selectable body. When the tool is still working, retain the previous preview and show its status. Open a dedicated reader or editor only for admitted types and capabilities. Offer persistent source text when opening fails. Reuse Markdown and code components with an independent project design.
- **Fixture.** Update an in-progress preview to its final version. Keep the row identity and restore the transcript scroll position when closing expanded view.

### Host-defined cards

- **Input.** The template declares a known host kind, validated props and resource bindings, state instance and optional fallback. A local registry maps allowed kind IDs to factories.
- **UI and port.** Extend the existing [chart widget factory path](../ios/ui/CGXVisualAnswerView.m#L1007) with an allowlisted factory per added family. The factory returns a kit view or fallback and exposes mediated actions. Unsupported factory names, denied capabilities and unknown action names have an accessible fallback with remaining text.
- **Fixture.** Present the same host card on two surfaces, with the factory disabled on the second. Both display useful content, and the disabled surface has no service action.

### Local and service actions

- **Input.** Give each action an ID, typed argument schema, effect class and message/widget binding. A checkbox update and Copy are local. A tool call or send goes through a registered app operation and capability. Keep per-action request IDs unique in one instance.
- **UI and port.** Reuse [the visual answer callback path](../ios/ui/CGXVisualAnswerView.m#L1360) for local effects. For a service action, recheck bound message, current revision, authentication and read-only state before execution. Reflect pending, accepted, failed and unknown outcomes and reuse durable request identity where available. An unavailable action leaves an inert or disabled affordance appropriate to the surface.
- **Fixture.** A local selector updates during streaming. A service button stays disabled until the answer is bound, and a double tap after enablement emits one operation.

### Loading and error states

- **Input.** Model working, loading, preview, ready, failed and unavailable states, optionally with measured height, preview and fallback. Keep timeout or cancellation distinct from a server-confirmed failure.
- **UI and port.** The existing [visual answer renderer](../ios/ui/CGXVisualAnswerView.m#L1094) already classifies loading states for some content. Extend it with placeholders sized from previous valid measurements or aspect. A preview or fallback can stay visible through background loading. Retry restarts only eligible reads and binds a fresh generation to the same row. Keep the error accessible without moving unrelated messages.
- **Fixture.** Load a chart, time out and retain its readable summary. Retry with a new generation. Deliver the older completion after it and verify the older result is ignored.

### DIL WebWidget

- **Input.** Observed implementation has width, height and aspect constraints plus a theme, state and layout bridge. Define an internal descriptor with resource identity, sizing bounds, background preference, capability set and readable or native fallback.
- **UI and port.** Implement a native equivalent for registered interactive chart and card families or use an explicitly supported remote preview. Keep hosted mode separate behind an isolated host with verified resource policy and capability checks. Activation uses `created → ready → mounted`, and only valid bounded height events may change inline layout. Reuse a mounted view only while account, origin, resource and runtime identity agree. The kit owns the shell and its fallback.
- **Fixture.** Measure an expanded-size widget at the narrow transcript width. Send its intrinsic height before readiness, then a valid height after readiness. Layout uses the earlier estimate until the valid event arrives and leaves all other rows stable.

### Client-defined app block

- **Input.** The observed `app_block` path includes a view snapshot and acknowledged updates. Normalize instance ID, revision, snapshot, optional height, update ID and valid completion state.
- **UI and port.** Bind the placeholder, apply an initial native view snapshot for app blocks with supported content, and send reportable actions through the host. Keep in-flight requests until matching acknowledgements. Handle duplicate, stale and out-of-order events by revision and request ID. A disconnected or unsupported app block retains the last readable snapshot with a retry or open action when allowed.
- **Fixture.** Send two height and one state update out of order across an unmount/remount. Only the latest valid height and matching acknowledgement affect the new view.

### Third-party MCP Apps UI

- **Input.** The public spec attaches a UI resource with MIME type `text/html;profile=mcp-app` to a tool. It uses the MCP Apps bridge for operations such as receiving tool results and display context. Separate structured tool results and plain source text from any executable resource.
- **UI and port.** Start with native cards for explicitly supported result schemas and a textual form of tool output. Generic third-party HTML execution requires a host that supports the app isolation, origin and capability model. An admitted isolated remote surface can supply static inline and expanded previews, with mediated actions only when the required capabilities are available. The fallback can offer a trusted external destination on user action.
- **Fixture.** Register a synthetic read-only weather card. A missing UI resource shows structured tool output. An unsupported expanded-mode request keeps the current state and produces no new tool call.

The MCP Apps bridge and the vendor's compatibility extensions are public
protocols. Follow their versioned reference for an actual integration. [MCP Apps UI](https://developers.openai.com/plugins/build/chatgpt-ui)

### Ecosystem widget lifecycle

- **Input.** Observed native renderer cases include Valdi and a Skybridge WebView path. Both need an internal host event model for readiness, intrinsic size, display mode, theme, navigation, actions, state and model context.
- **UI and port.** Route declared native types to the existing kit or the local template renderer. Route recognized external app resources through a separate host adapter. Keep a common presentation state machine and effect policy for mounted, suspended, reattached and disposed instances. Discard callbacks after teardown and keep cached state tied to account, conversation and resource.
- **Fixture.** Expand a native widget, detach its transcript cell, receive an update and return to inline mode. Verify the previous focus and valid state return with one active subscription.

## Charts, SVG and interactive visualizations

Keep each route explicit. A classic Data Analysis result comes from a tool
execution and its visualizations. A structured chart widget comes from its own
typed chart reference. SVG, Mermaid and generated HTML can arrive as separate
typed previews or source fences. A normalized graph renderer may be shared
after each parser has independently admitted its inputs.

### Data Analysis result row

- **Input.** The current provider recognizes `ada_visualizations` metadata and bound tool results. A local result object carries analysis run ID, status, accessible summary, visualization list and asset or chart specification IDs. Attach only to the verified parent answer and execution.
- **UI and port.** Add an inline summary with state, thumbnail and an Open control. Reuse the [existing Analysis results screen](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L513) and [result adapter](../ios/api/conversation-tools/CGXDataAnalysisPayload.h). The expanded screen presents execution outputs and each result in order. Enable retry and export for admitted results. Missing data shows a timed-out, unavailable or empty state with a predictable footprint.
- **Fixture.** One tool run has two results, one available immediately and one delayed. Opening and closing the expanded view preserves the conversation position. The second row alone changes when media finishes.

### Interactive Data Analysis charts

- **Input.** The official iOS app supports bar, line, pie and scatter in this route. Normalize series IDs, rows with stable IDs, field keys, axis definitions, legend/label and formatting metadata. Validate finite values, units and category labels. For pie charts accept positive finite slices and guard a zero total.
- **UI and port.** Use Core Graphics in a kit view. Extend the common [CGXChartView](../ios/ui/CGXChartView.m#L29) draw and hit-test model with scatter points and angular pie sectors. A line handles gaps as separated segments. A pie uses angular hit testing, a scatter uses a bounded nearest-point search, and bars distinguish grouped and stacked geometry. Downsample oversized series for drawing while keeping original point identities for selection and export. Use a static image or data summary for unsupported configurations. Announce selected series, point or sector in VoiceOver.
- **Fixture.** A synthetic analysis run includes one chart of each type. Select a bar, a line point, a pie slice and a scatter point, then verify each accessible annotation. A zero pie total displays its empty-state summary.

### Static chart fallback

- **Input.** Admit fallback image asset/URL, dimensions, a caption and any table or summary. Keep the fallback identity separate from the interactive spec and preserve its source attribution.
- **UI and port.** Reuse [the existing static analysis chart path](../ios/screens/conversation-interactions/CGXConversationInteractions.m#L587). Prefer a fitted cached image when interactive format is missing or unsupported. Paint a placeholder while fetching and show readable summary or data when decoding fails. Offer Open or export with the verified original asset where accessible.
- **Fixture.** Feed a future chart type plus a valid static preview. Verify image display, then remove the preview and verify the result summary remains readable in light and dark appearance.

### Data grid and sheet selection

- **Input.** Project a tabular result to workbook ID, sheet IDs, columns, typed cells, row IDs, dimensions and optional display formats. Hold raw and formatted values separately. For an initial implementation use already decoded rows or a bounded CSV/TSV adapter.
- **UI and port.** Use horizontally scrolling columns within a virtualized table or a custom viewport with reused visible cells and pinned headers. Keep selection by sheet and cell coordinate, independently support row/column selection and expose an explicit action to share the correct selected context. Keep huge data sets in pages, and a summary link available when pages are missing.
- **Fixture.** Select row 4 on sheet A, switch to B and select a cell, then return to A. The previous row selection remains and the follow-up uses only A's selected values.

### Structured chart widgets

- **Input.** The current `CGXChartView` admits `chartType: line|area|bar`, `xKey`, `series[].dataKey` and `data[]`. An accepted synthetic example is `{"chartType":"line","xKey":"day","series":[{"dataKey":"value","label":"Visits"}],"data":[{"day":"Mon","value":2},{"day":"Tue","value":5}]}`. The reference also carries axes, value formats, bands, legend and a visible-point/target-position configuration. Admit additions through a versioned adapter.
- **UI and port.** Keep the chart model separate from a classic analysis result. Preserve field types and original values while computing display ticks. Use bounded numeric-format functions and constrain overlays to axis/domain. Format currency, percent and units from explicit options. Apply the scroll target only once per matching revision and leave an unsupported widget readable via a summary or fallback asset.
- **Fixture.** Render a line with a missing point, a visible legend and a user-defined percent format. The gap does not become zero, and paging to the requested initial point does not reset later user scrolling.

### Native versus bridged chart widgets

- **Input.** Dispatch by an explicitly admitted content kind. The native kind supplies fields and rows. A hosted kind supplies resource ID, constraints, fallback and action declarations. Determine support based on the whole chart and required interactions. In 1.2026.328 the Valdi chart adapter selects the WebWidget for some combinations, including scrollable bars, and a line with an uncertainty band and hover action when a row lacks all plotted values. Treat these as route predicates, since the chart kind alone cannot predict the selected renderer.
- **UI and port.** Route supported native data to the [existing host chart dispatch](../ios/ui/CGXVisualAnswerView.m#L1007). Recognized unsupported interactive formats can use a static preview or an isolated hosted renderer once available. Attach ready/height/failure events to generation and moved presentation context. Keep a readable summary alongside either path.
- **Fixture.** Feed equivalent native and hosted chart examples of daily visitors. Verify the native route paints points, and the iOS 6 host fallback preserves the hosted variant's title and values.

### Chart interactions

- **Input.** Include stable point/series IDs, chart domain, tooltip format and legend capability. Track selected identity and scroll position separately from model data.
- **UI and port.** Extend [native point selection](../ios/ui/CGXChartView.m#L292) with tap/scrub and adjustable accessibility increments, legible tooltip content, legend toggles and predictable scroll gesture arbitration. Recompute positions when bounds or visible series change. Keep selection anchored by data ID during reload and offer a no-motion state.
- **Fixture.** Select Wednesday by touch, toggle a legend entry and repeat selection with VoiceOver adjustment. The active value remains correct and the outer transcript scrolls when a gesture begins outside the chart.

### SVG chart rendering

- **Input.** Render a validated graph model with deterministic dimensions, clip bounds, series and theme palette into SVG using the project's own markup emitter. Serialize finite coordinates and escape label strings in the output. Use a cache key covering spec hash, theme, width and scale.
- **UI and port.** Feed the generated SVG to [CGXSVGView](../ios/ui/CGXSVGView.m#L296) or use direct Core Graphics from the same normalized model. Derive a set of admitted SVG features first. A renderer with gradients or filters outside this subset can produce static PNG as a fallback. Keep interactive hit surfaces in a native overlay or choose the native chart route.
- **Fixture.** Repeat the same chart on two cards at the same width and theme and reuse the static image. Change theme or width and verify a distinct image and accessible selection state.

### Mathematical plots

- **Input.** A local plot spec can carry axes, domain and range, one or more named series as validated points, or a bounded expression AST for an admitted grammar. An initial grammar can include numbers, variable `x`, parentheses, arithmetic and a finite list such as `sin`, `cos`, `sqrt`. Give each series labels and optional controls such as bounded parameter values.
- **UI and port.** Start with sampled data and a general numeric-domain chart view. Add an independent evaluator with work, recursion and sample limits once needed. Split curves on discontinuities and invalid samples. Draw ticks from actual scale, fit a readable axis range, and retain expression as copyable text.
- **Fixture.** Plot `1/x` over `[-2, 2]` and confirm the line breaks at zero. A slider that multiplies by a finite coefficient recomputes the curve within bounds and keeps axis labels stable.

### Native SVG assets

- **Input.** Use explicit SVG resource, typed preview or admitted SVG fence. Check XML source length, dimensions and numeric attributes. The current native path admits a subset including paths, shapes, embedded text and presentation. Inspect the allowed elements in [CGXSVGView](../ios/ui/CGXSVGView.m#L296) before expanding that subset. [SVG specification](https://www.w3.org/TR/SVG/)
- **UI and port.** Use `viewBox` to compute intrinsic aspect and fit policy. Apply tint only to assets that declare it, preserve visibility and accessibility, and cache by content identity, target size and tint. Add gradients, clips or masks only after defining expected semantics and tests. Normalize or rasterize source formats outside the native subset. Raw SVG pasted in prose can remain source unless the message explicitly designates a preview.
- **Fixture.** Load a vector icon with a path and a valid view box at two scales. It remains crisp and preserves aspect. Send a filter-heavy chart with a PNG alternative and verify the fallback uses the same alt text.

### HTML and Mermaid visualizations

- **Input.** A typed record carries `kind` (HTML, Mermaid or video), source or artifact ID, MIME, revision, theme, width constraint and fallback. Preserve a Mermaid fence as copyable diagram source. Example source `flowchart LR; A[Input] --> B[Output]` is valid with a simple flowchart renderer.
- **UI and port.** A modern sidecar can compile supported diagrams/documents to an admitted SVG/PNG artifact. On-device code can also support a defined Mermaid subset with a native graph layout, starting with flowcharts and sequence diagrams. Reuse the existing native SVG view for compatible SVG, a raster part for other diagrams, and the media path for video. HTML should use independently supported static preview or a verified isolated runtime if interactive. Keep resource selection and actions tied to the originating message.
- **Fixture.** Render a two-node diagram and preview it in a narrow card and an expanded reader. Break the Mermaid source intentionally and verify the code remains selectable and copyable. [Mermaid flowcharts](https://mermaid.js.org/syntax/flowchart.html) · [Mermaid CLI](https://github.com/mermaid-js/mermaid-cli)

### Sandboxed visualization document

- **Input.** The official packaged route sends typed request and response messages to a child document, enforces bounds and uses a content policy. The 1.2026.328 bridge has ready, render, success and error messages. Its response parser rejects envelopes beyond 1,024 JavaScript string units and success requires a positive, bounded finite height and generation. The packaged renderer allows up to 50,000 Mermaid source units and 5 million HTML source units. Pick iOS 6 budgets independently. A local rendering request can be `{documentId, generation, kind, source, viewportWidth, theme, policyId}` with an independently bound reply.
- **UI and port.** For an iOS 6-safe first pass, display only admitted static outputs, using a trusted renderer service or native parser. If dynamic HTML is required, execute it in a separately vetted isolated host with per-resource policy and no access to the app account or unrestricted network. Validate result type, decoded size, dimensions and generation before mount. A disabled or denied runtime still offers a static preview or source text.
- **Fixture.** Send a document that requests a disallowed network resource, and then a valid static one. Verify the first yields a bounded error or fallback with no fetch by the app, and the second appears in its declared dimensions.

### Visualization loading and fallback

- **Input.** Track stable block ID, revision, generation, visibility, width, theme and explicit loading status. Accept a measured height only from the matching successful render response and within product bounds.
- **UI and port.** Start rendering once visible and sized. Preserve the previous measured footprint while resizing or replacing the preview. Show a compact spinner, accessible error or bounded source/preview on timeout. On retry, start a fresh generation and retain copy/open-source actions. Ignore late messages after rotation, cancellation or navigation.
- **Fixture.** Start a preview, rotate before it completes and start a second generation. Deliver the first response last. The new height and artifact remain in place, and the readable fallback survives a subsequent timeout.

### Interactive generated content

- **Input.** Start with locally supported declarative controls and finite typed values bound to named outputs. For example a slider updates a chart coefficient, a select chooses a dataset and a button reveals a plain-text explanation. Give conditional render states explicit IDs and defaults.
- **UI and port.** Use [native form controls in visual answers](../ios/ui/CGXVisualAnswerView.m#L1019) and the bounded template runtime. Recompute output on valid actions with a predictable work budget, keep revisions stateful across expand/collapse and announce visually changing output accessibly. Preview a richer unsupported experiment as static content or a textual explanation.
- **Fixture.** Adjust a scenario slider five times, expand the block and return. The diagram and numeric label retain the final value and create no service calls for local calculations.
