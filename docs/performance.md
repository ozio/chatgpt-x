# Chat and chat list performance (18 November, 6 December 2026)

What was measured on the iPhone 5 (iPhone5,2, iOS 6.1.4, USB), what changed in
the conversation screen and the side menu (chat list), what did not pay off, and
how to measure again.

## How it is measured

`CGX_PERF_PROBE=1` builds add a development probe (`ios/chat/CGXChatPerfProbe.m`).
Ordinary and release builds contain none of it (checked: no probe strings in the
build 83 binary). `scripts/perf.py` sends it `chatgpt://x-perf/<command>` links over
USB/SSH and copies back the JSON results.

```bash
CGX_PERF_PROBE=1 python3 scripts/phone.py build --output .artifacts/phone-theos-20261110/chatgptxN-perf
python3 scripts/phone.py install --package .artifacts/phone-theos-20261110/chatgptxN-perf
python3 scripts/perf.py --output /tmp/perf 'synth?count=200&tag=open' 'scroll?target=chat&passes=2&mode=tracking&tag=chat'
```

| Command | What it does |
|---|---|
| `scroll?target=chat\|drawer&speed=1600&passes=2&mode=tracking` | Scrolls the table from one end to the other and back at a constant speed, one step per display refresh (a CADisplayLink). It records the interval between refreshes: a 33 ms gap is one dropped frame. It also records main-thread work per frame, measured from the callback until the run loop goes idle, which covers layout, new cells, text drawing and the Core Animation commit. `mode=tracking` runs the run loop in `UITrackingRunLoopMode`, as UIKit does while a finger drags or a list decelerates. |
| `synth?count=200` | Opens a local synthetic conversation: questions and answers with headings, lists, code, tables, quotes and long paragraphs. Nothing is sent or read. |
| `earlier` | Loads every earlier message of the open chat, as tapping "Load earlier" repeatedly would. |
| `history?count=300` | Fills the chat list with synthetic rows (no request); `count=0` restores the real list. |
| `drawer?open=1` | Opens the side menu and times its rebuild. |
| `mem?warn=1` | Reports resident and malloc memory, then posts a memory warning and reports both again. |
| `launch` | Reports launch milestones measured from process start. |
| `receipt`, `receiptparts` | Time the `ChatUIState.json` receipt pass, in total and by module. |
| `stream?chars=6000&rate=25&chunk=24&code=1&scroll=0` | Grows a local answer in the open chat as a stream would: `rate` events a second of `chunk` characters up to `chars`, with code blocks unless `code=0`. `scroll=1` scrolls away first (tracking mode), as a reader going back up would. Records frames as `scroll` does, plus the main-thread spans of each render under `samples` (`streamRender`, `r1buildRows`…`r6scroll`, `heightForRow`, `mdRebuild`, `inkPaint`). Nothing is sent. |
| `recovery?files=10&kb=8&count=30` | Times `CGXChatRecoveryStore -save:` of a growing answer in a private scratch folder next to `files` other exchanges. |

Resident memory comes from `task_info` and includes framework pages, so compare
it only between runs of the same sequence. Live traffic for all rounds stayed
small: one chat list read per round and five conversation reads in all, plus one
bottom-refresh read. There were no rate limits or challenges.

## Results: build 219 (before) → build 223 (after), 6 December 2026

The same iPhone 5 and the same probe commands; only local, synthetic content (no
requests). Raw JSON: `.artifacts/perf-20261206/{before,after1,final}`; build 224
(`final`, with the API changes too) repeated the chat and chat list rows within
noise (long stream 49.5 fps, render p50 24 ms). All are
`CGX_PERF_PROBE=1` builds, which write the dev receipt; a release build has none.

| Measure | Before (219) | After (223) |
|---|---|---|
| Streaming a 6,000-character answer with code, 25 events/s | **21 fps**, 65 % frames dropped; one render p50 / p90 / max 178 / 289 / 312 ms | **49 fps**, 17.6 % dropped; 24 / 30 / 100 ms |
| Streaming 1,500 characters of plain text | 39 fps, 35 % dropped; render p50 67 ms | 53 fps, 11.9 % dropped; 20 ms |
| Streaming while scrolled away (tracking mode) | 59.5 fps, 0.9 % | 58.2 fps, 3 % (the one catch-up render when the scroll ends) |
| Scrolling the synthetic 200-message chat (tracking) | 1.3 % dropped, 5 long frames | 0.1 %, none |
| Opening it: first render / idle | 391 / 548 ms | 358 / 456 ms |
| Recovery snapshot of a growing answer (main thread) | 22.7 ms per save, on every `messageSnapshot` | 3.2 ms per save, at most once a second and off the main thread |
| Chat list rebuild, 300 chats | 30.7 ms after every change | 8.4 ms, only while the list can be seen |
| Chat list scroll, 300 chats | 0 % | 0 % |
| Receipt pass | 32 ms, once a second and on every UI change | 32 ms, once a second and coalesced; **none in release builds** |

Where the streaming time went (build 219, per render of the long answer): the
table's `beginUpdates`/`endUpdates` asked for the streaming row's height, which
re-parsed the whole Markdown (about 50 ms) and measured every label again; the
rest of `render:` was about 12 ms.

## What changed on 6 December

Streaming (the chat screen):

- **`CGXMarkdownView`** keeps the blocks before the changed tail when the new
  Markdown extends the old one (each block remembers its source lines), so a
  stream tick parses and builds only the last paragraph or two. Label frames are
  stored per width, so measuring and laying out no longer run the text system
  twice; a table at the same width keeps its layout and grid. The cursor blink
  repaints without invalidating heights. Hot regular expressions are compiled
  once (`CGXCachedRegex`).
- **Ink fade** (`CGXInkFade`): 8 alpha steps and at most 20 repaints a second,
  skipped when no step changed (was 30 a second, each a full relayout of the
  paragraph).
- **`CGXChatConversationController`**: a card configured in `render:` is not
  configured again when the table asks for its height in `endUpdates`; a
  streaming row skips the height key; the status poll redraws only when the
  phase or thinking steps change; the composer's `+` check stops at the first
  available item; part views (placeholders, file cards) are kept per message;
  favicon updates are applied once per run-loop pass.
- **`CGXAnswerCardView`**: reasoning step labels are rebuilt only when they
  change; plain-text mode converts and measures its text once per text.
- **Favicons**: disk lookups and decoding happen off the main thread, a miss is
  remembered, and downloads are written to disk on their own queue.
- **Downloads** report progress in 2 % steps (each step re-renders the chat).

Background and API:

- **Recovery** (`CGXChatRecoveryStore`, `CGXChatNativeProvider`): one serial
  queue; a growing answer is saved at most once a second with `-saveLater:`,
  rewriting its own file without scanning the folder or syncing the directory
  (the file is still fsync'd before the rename). The first save, dispatch and the
  final save stay synchronous; a pending save is flushed when the app goes to the
  background or terminates, and a failed background write fails the send as a
  failed synchronous one did.
- **Receipt** (`Documents/ChatUIState.json`): compiled only into tooling builds
  (`CGX_DEV_RECEIPT`, off with `build-chat.py --release`), and UI changes write it
  once 0.3 s later instead of at once.
- **API event path**: `CGXAPIJSONSnapshot` builds the immutable copy directly
  (no JSON write and re-parse) and remembers the length of what it made, so
  snapshotting it again is free; the stream decoder copies only the patched
  path instead of the whole state per delta (800 deltas: 148 → 49 ms on a Mac).
- **Operation journal**: entry counts and sizes are kept instead of scanning the
  folder on every write; completed records older than 30 days are pruned in the
  background past 2,048 entries.
- **Cookies**: a change to `__cf_bm` or `_cfuvid` alone is written to the Keychain
  within 30 s (or on background/terminate), not on every response.

Other screens (not measured on the device yet; checked in the kit gallery):

- Chat list: the animated diff moves only rows whose order changed, reconfigures
  only rows that look different, waits until the menu has settled, and a closed
  menu is rebuilt when it opens; search folds titles once and filters 0.15 s
  after typing stops.
- Codex: the model no longer re-posts a change for stream events that change
  nothing in it, hands out one cached copy of its data, and the task screen keeps
  row heights; section screens render once per run-loop pass and not while hidden.
- Voice: the orb's glow is two pre-drawn images instead of an animated layer
  shadow; one refresh per batch of changes; the poll timer waits while scrolling.
- Kit: photo thumbnails in sent bubbles decode in the background and are cached;
  image parts draw their own rounded corners instead of clipping (no offscreen
  pass) and big pictures are scaled down off the main thread; the terminal and
  progress bar avoid clipping masks; the composer caches its text height; the grid
  reloads once per batch of setters; the send lamp pulses only while visible;
  visual answers cache their measurements; glyph and favicon composites are cached.

Not changed: send preparation still polls the sentinel page with a synchronous
`stringByEvaluatingJavaScriptFromString` every 0.15 s (iOS 6's UIWebView has no
asynchronous call); measuring its effect needs live sends.

## Results: build 78 (before) → build 82 (after, same probe)

Dropped frames are counted against 60 Hz. "Work" is main-thread time per frame.

| Scroll | Before (78) | After, default run-loop mode | After, tracking mode (real finger scroll) |
|---|---|---|---|
| Real chat, one long answer with code (2,643 pt), 1,200 pt/s | 6.8 % (45), worst frame 237 ms, peak 109 MB | 1.8 % (12), worst 54 ms, peak 94 MB | **0 %**, worst 7 ms, peak 94 MB |
| Synthetic chat, 200 messages, last 40 shown, 1,600 pt/s | 3.2 % (52), work p99 23 ms, worst 89 ms, peak 116 MB | 1.6 % (25), worst 55 ms, peak 99 MB | **0 %**, worst 31 ms, peak 99 MB |
| Same at 3,200 pt/s | 0.6 % (5) | — | 0.2 % (2) |
| Synthetic chat, all 200 messages loaded | 10.3 % (426), work p99 88 ms, peak 132 MB | 3.4 % (140), p99 45 ms, peak 113 MB | **0.9 %** (36), p99 30 ms, peak 106 MB |
| Chat list, 20 real chats | 0.8 % (1) | 0 % | 0 % |
| Chat list, 300 synthetic chats | 1.3 % (26) | 0.1 % (2) | 0 % |

Baseline 78 had no tracking mode. Its receipt timer ran in every run-loop mode, so
for that cost default mode and a real swipe behave the same.

| Other | Before | After |
|---|---|---|
| Open the synthetic chat: first render / idle | 524 / 687 ms | 368 / 503 ms |
| Chat list rebuild (opening the menu): 20 chats / 300 chats | 16 / 187 ms | 8 / 32 ms |
| Memory after the long-chat run (all 200) | 130 MB | 106 MB |
| Memory warning in the long chat: before → after | 130 → 120 MB | 106 → 84 MB |
| Receipt pass (main thread, once a second) | 28 ms | 20 ms, and paused while scrolling |
| Load all 200 messages ("Load earlier" ×4) | 958 ms | 1,074 ms (see the trade-offs below) |
| Launch: process start → `didFinishLaunching` / chat screen | 4.2 / 6.2 s | 4.4 / 6.0 s (unchanged here; see "Launch" below: 2.8 / 4.2 s with build 86) |

Raw JSON for every run: `.artifacts/perf-20261118/{before,after1,after2,final}`.

## What changed

Kit (`ios/ui`):

- **`CGXMarkdownView`**: text blocks no longer implement `-drawRect:`. Every
  paragraph, list, heading and code container used to get a bitmap the size of
  the block. It held nothing, but doubled the memory of an answer and added a
  full-size transparent layer under each label for the GPU to blend. Only rules,
  quotes and tables draw now (`CGXMDDrawnBlock`). Heights are cached per width in
  each block and in the view, because measuring and laying out ran the text
  system twice. `setNeedsDisplay` is no longer called on every layout pass.
- **`CGXCodeBlockView`**: the rounded box is two shared stretchable images instead
  of `cornerRadius` with `clipsToBounds`. A masked layer is rendered offscreen on
  every frame while the chat scrolls. The scroll view sits inside the 1-pt border.
- **`CGXActionBar`**: one shared stretchable background instead of a per-answer
  `-drawRect:` bitmap that was redrawn on every configure. Setters return early
  when the value has not changed.
- **`CGXUserMessageView`**: every bubble is a cached image in an image view: a
  64-pt rendering stretched in its straight middle, or for short or narrow
  bubbles an exact-size image, which yields a few sizes in a whole chat. Before,
  each bubble drew and kept its own bitmap on every reuse. Setters return early
  on unchanged values.
- **`CGXAnswerCardView`**: no forced redraw on refresh. New
  `-discardRenderedText` drops the label bitmaps of an off-screen card.
- **`CGXDrawerController`**: row backgrounds are three shared images instead of a
  drawn view per cell. Section headers are cached, where they used to be created
  and drawn again each time one scrolled in.
- **`CGXRevealController`**: while the menu is closed, the menu view is hidden and
  the front shadow is off. Before, Core Animation composited the hidden list and a
  full-height blurred shadow on every chat frame.

App:

- **Conversation** (`CGXChatConversationController`):
  - A plain answer (text only) is measured with the card that will show it. The
    Markdown views are built once instead of twice. Cards with images, files,
    players, tools or a Work offer keep the separate measuring card.
  - A per-row height array carries heights of unchanged rows across renders. A
    stream tick no longer rebuilds every row's height key (citation resolving and
    hashing the whole text, for every row).
  - The card cache grew from 30 to 100, and only the 8 most recently shown cards
    keep their text bitmaps.
  - A memory warning drops every card that is not on screen. The old check,
    `!card.window`, missed cards held by cells waiting for reuse.
- **Chat list** (`CGXChatRootController -renderDrawer`): row actions come from the
  row itself and a set of pinned IDs. `-conversationInfo:` used to search the
  whole history for every row, which is quadratic. The day label is computed
  once per list instead of with two calendar lookups per row.
- **Receipt** (`CGXChatCoordinator`): the once-a-second `ChatUIState.json` pass
  (about 20 ms on the main thread) now runs in the default run-loop mode only. It
  waits while a finger scrolls instead of dropping a frame every second in the
  middle of a scroll. The session's diagnostics are read once per pass instead of
  twice (28 → 20 ms). Writes on `CGXChatUIChanged` are unchanged, so the install
  tooling still sees sends and drafts.

## New UX

- **Scroll-to-bottom button** (`CGXScrollToBottomButton`): a glass disc with a jade
  arrow at the bottom right above the composer. It appears once the reader is
  most of a screen above the newest message and hides near it; the two thresholds
  stop it flickering. A jade dot marks new content below, such as a new message
  or an answer still being written. On a long jump the tap first moves to one
  screen above the end and animates only the last screen, so no rows in between
  are built.
- **Pull up to refresh at the bottom** (`CGXBottomRefreshView`): pulling 60 pt past
  the end of the chat arms it ("Release to refresh"). Releasing runs the same
  history read as the native pull at the top, with a spinner and "Refreshing…"
  under the last message. It is disabled whenever the top refresh is (sending,
  uncertain result, no saved chat).

Checked on the phone with build 83 (ordinary) and build 80:

- The button appears, the tap scrolls to the newest message, and the button hides.
- The pull at the bottom ran one history read (`manualRefreshes` 0 → 1, read
  succeeded); the "Refreshing…" state was captured on screen.
- ChatGPTXKit `chatgptxkit://page/Scroll` was checked in light and dark: every
  button state, and the refresh in progress.

## Tried or considered, and dropped

- **`shouldRasterize`** on cells or cards: content changes and cells are reused,
  so rasterized bitmaps would be thrown away constantly and double the memory.
  Flattening into shared stretchable images, as above, gives the same GPU win
  without the cost.
- **Opaque cells** (no blending): the chat shows linen through the list, a
  design requirement. Three blended layers per pixel stay well within the A6
  fill rate. Measured drops in tracking mode are 0 %.
- **Purging every off-screen card bitmap**: makes scrolling back redraw text.
  Keeping 8 cards' bitmaps was enough: memory dropped and scrolling stayed at
  0 % drops.
- **Loading all messages faster**: "Load earlier" now builds real cards while
  measuring (+12 % on loading all 200 at once). In return, scrolling through them
  no longer builds anything. Each tap loads 40 messages, so the extra cost is
  spread over the taps (not timed per tap).
- **Launch time**: the WebPort engine check was left to a separate change; see
  "Launch: WebPort engine check" below.
- **Streaming**: the 0.16 s render coalescing is kept. With row heights carried
  over, a tick now measures only the streaming row.

## Launch: WebPort engine check (build 85 → 86)

Before `UIApplicationMain`, `CGXWebPortBootstrap` (`ios/webport/CGXWebPortBootstrap.m`)
picks the web engine, checks it and loads it. Probe builds now mark each step
(`webport*` marks in `launch`) and record SHA-256 and checkpoint time per file in
`Library/ChatGPTXWebPortBootstrap.json` under `perf`. Cold launches were made with
`phone.py restart`: a normal launch that reuses the session, with nothing sent.

The phone uses the `system` engine: `/var/wkd` and the TLS and VLC libraries in
`/usr/lib`, checked against the expected original hashes in the manifest.

Median of three cold launches, in ms from process start:

| Step | Build 85 (hash every launch) | Build 86 (cached check) |
|---|---|---|
| dyld and initializers, until the app image is loaded | 625 | 590 |
| Read and parse `Manifest.json` (1.2 MB) | 115 | not needed |
| SHA-256 of 15 engine files, about 69 MB (WebCore 667, JavaScriptCore 335, libvlc 213 ms) | 1,440 | 0; `stat()` of 15 files plus the cache key ≈ 15 |
| Private paths, TLS loader, engine `dlopen`, loaded-image and JavaScript check | ≈ 700 | ≈ 690 |
| **WebPort bootstrap in total** | **2,280** | **700** |
| `didFinishLaunching` | 4,410 | **2,770** |
| Coordinator started | 4,820 | 3,180 |
| Conversation screen appeared | 5,720 | **4,190** |

The first launch after an install or update still hashes everything: build 86
took 1,400 ms of SHA-256 on its first launch and was at `didFinishLaunching` at
4,430 ms. The earlier estimate of 3.6 s for the bootstrap was too high. It also
counted the 1.5 s between the end of the bootstrap and `didFinishLaunching`, which
is UIKit start-up and `CGXChatCoordinator` creation, not WebPort.

Raw JSON: `.artifacts/perf-20261118/launch-{before,after,after-first,invalidate}`.

### What the check guarantees now

Agreed with the owner before the change ("cache only, no background re-hash"):

- A full pass is unchanged: every engine Mach-O is SHA-256-checked against the
  manifest (bundled copies) or the expected originals (system copies) before
  anything is loaded, and a mismatch fails closed as before.
- The result of a passing check is stored in `Library/ChatGPTXWebPortVerified.json`
  (mode 0600). Each file is stored with its device, inode, size, mtime, ctime and
  birth time, taken before and after hashing. A file that changed while it was
  hashed is not stored. The cache is valid only for the same build number,
  payload path and the same `stat()` identity of `Manifest.json` and the app
  executable.
- A later launch skips the hashing only if every stored file still has exactly
  that identity. Writing, replacing, `touch`ing, reinstalling or updating the
  engine package changes ctime, and an ordinary process cannot set ctime back,
  so the next launch makes a full pass. Checked on the phone: after `touch` on a
  loader in the app bundle, the next launch hashed all 15 files again (1,376 ms),
  and the launch after that used the cache.
- A missing or different file is also stored, by its identity, as rejected. A
  mismatched system engine is then not hashed again on every launch until it
  changes. A rejection can only select the fully checked bundled engine or fail.
- What is given up: corruption that changes the bytes but not the metadata, such
  as a flash error or a raw block write by root, is not noticed until the next full
  pass. Such a pass happens after the next app update or reinstall, or after the file
  changes in any normal way.
- What was already the case: `Manifest.json` is not pinned inside the binary, and
  files are loaded by path after the check. Anyone who can write the app bundle or
  `/var/wkd` could already defeat the check by editing the manifest or the
  executable. The cache sits in the same app container and gives such a writer
  nothing new. In practice the check protects against partial or corrupt installs
  and against an engine package that does not match. Both still lead to a full pass.

Offline (macOS host, the bootstrap compiled with test stubs): a first pass hashes
and stores the result. The second uses the cache. Rewriting one file with the same
size makes the check fail closed and records the rejection. Restoring the file
leads to a new full pass. `touch` forces a full pass. A cache from another build or
a corrupt cache is ignored. The cache file is 0600.

Not done: a periodic background re-hash. It was offered and declined. It would cost
about 1.4 s of CPU in the background and would catch silent media corruption sooner.

Ordinary build 87 is installed. It used the cache on a cold launch
(`integrity: unchanged-since-sha256`, source `system`, ready).

## Not verified

- GPU or render-server time cannot be measured directly on iOS 6. Instruments no
  longer talks to iOS 6. The probe sees only main-thread delivery of frames, so
  GPU-side wins (no masks, no drawn backgrounds, no hidden layers) show only as
  fewer dropped frames.
- The user's real chats are short (one or two messages), so long-chat numbers
  come from the synthetic conversation.
- VoiceOver for the new controls was not exercised on the device. Their labels,
  traits and hints are set in code.
