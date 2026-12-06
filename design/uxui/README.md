# ChatGPT X — UI/UX prototype for iPhone 5 / iOS 6

An interactive prototype of the ChatGPT client interface for **iPhone 5 / iOS 6.1.4**
(iPhone 4/4S: the same 320 pt width, 480 pt screen). Mockups for **iPad on iOS 6** are in
the [iPad](#ipad) section below (`ipad-index.html`, `ipad.html`). It is HTML/CSS/ES5
that runs directly in MobileSafari 6 (`-webkit-` only; no flexbox, CSS variables,
Promise or arrow functions), not native UIKit. It never touches a server or an account:
sending, streaming, sign-in and all answers are simulated in `js/model.js`.

The prototype's own UI copy is in Russian. Below, on-screen labels are given in English;
the Russian label follows in parentheses where you need it to find the element.

Style and iOS 6 kit: tap engine, navigation controller, UISwitch, alerts, action sheet
and HUD, recoloured in a green palette.

## Running

```sh
python3 tools/serve.py            # http://localhost:8738/
```

- `index.html`: the showcase. A framed iPhone, a **feature preset switcher** for chat and
  Codex, a list of how the selected preset differs from the one above it in the list, and
  scenarios (offline, slow send preparation, cut-off answer…).
- `iphone.html?preset=media`: the app itself (`&codex=connected` selects the Codex preset).
  On a phone: open the address printed by `serve.py` in Safari → Add to Home Screen. A
  triple tap on the status bar opens feature presets and scenarios.
- `map.html`: the map. All selected features by usefulness, their presets, screen and
  place in the interface, plus the deferred features with the reason.

Legacy links and saved selections are only read when parsed: `?stage=10…6` and
`localStorage` `rc-stage` → `core`, `text`, `media`, `tools`, `full`; `?codex=0…3` and
`rc-codex` → `off`, `essentials`, `connected`, `full`. New selections are stored in
`rc-preset` and `rc-codex-preset`.
- `?nofx` turns off transition animations (for screenshots in a background tab).

## Which features are included

Source: the exact ChatGPT 1.2026.300 function map
(`docs/support/function-map-data/features.json`, 527 scenarios).
`tools/build_features.py` selects them and lays them out in `js/features.js`:

- usefulness **6–10**;
- the feature has an interface on iOS 6 (not "no system equivalent": share/action
  extensions, Sign in with Apple, widgets, Siri and so on are deferred);
- the amount of work is known (not "R&D"). Exception: two features in a limited form for
  iOS 6: **turn-based** voice (record → answer → read aloud; live duplex stays R&D) and
  reading answers aloud (accepted in client 0.6.0 through a bridge).

Result: **202 features**; 20 useful ones are deferred, and 305 with usefulness below 6 are
not in the design. `map.html` shows where each feature lives in the interface.

## Feature presets

A preset is a named configuration (`js/presets.js`). The membership of each preset is
listed explicitly (`members`: feature id → the presets that include it); presets are not
derived from each other by number and may differ in any direction. The native gallery's
scenarios use the same ids (`ios/ui/gallery/CGXGalleryScenario.h`). Currently the
memberships are nested the same way stages 10 → 6 used to be, so the table lists what each
preset adds to the previous one. The showcase lists the presets in this order, under their
Russian titles.

| Preset (id) | Features | Added to the previous one |
|---|---:|---|
| Core chat (`core`) | 6 | New chat, history in the side menu, sending, streaming, session restore and renewal |
| Reliable text (`text`) | 15 | Retry of a failed send, Stop, copy/select (long-press menu), Markdown and code, dictation, VoiceOver, sign-out |
| Model, attachments, voice (`media`) | 43 | Model picker in the title, reasoning progress, sources, another answer, editing your own message, temporary chat, search in chats and on the web, "+" with photos/camera/files, turn-based voice, translation, text size, sign-in states |
| Library and tools (`tools`) | 99 | Pin/rename/archive/delete, projects, library, chat links, Continue answer, clarifying questions, research, images, charts, emails, action confirmation, read aloud, personalization, memory, data, security, subscription plan |
| All features (`full`) | 202 | GPTs, tasks, locked chats with a PIN, scanner, audio attachments, image editing, app connectors, Work mode, devices and sessions, account export and deletion, notifications, location |

Usefulness and size are the research's editorial estimates, not statistics. Including a
feature in the design does not mean that its server route has been verified on this
account.

## How a preset changes the interface

Each preset is a complete app, not a cut-down mockup of another one:

- **Fixed places.** The frame is the same in every preset: ☰ side menu on the left, New
  chat on the right, title in the centre, composer at the bottom. Features take places
  reserved for them in advance: the subtitle under the title becomes the model picker, "+"
  appears at the left of the composer and the microphone at its right, an action bar
  appears under an answer, and new rows and groups appear in the menu and in Account. There
  are no empty containers and no disabled "coming soon" buttons.
- **Account content is never lost.** History may contain things the preset cannot show (a
  chart, image, report or email). In their place is a neat card: "This part of the answer
  isn't shown on iPhone yet; it is saved in the conversation." Without `chat.rich_text`,
  Markdown is shown as plain text without markup characters.
- **Degraded actions.** Without `chat.retry`, an unsent message puts its text back in the
  composer; with it, "!" → Send again appears. Without Continue, a cut-off answer is marked
  "Answer not finished". The voice button replaces Send ("Отпр.") only when the preset
  includes voice; otherwise Send is simply disabled while the field is empty.

## Codex: presets

The Codex section (side menu → Codex) appears under the same rules, but with its own
presets (`PRESETS.codex`): 38 features from `docs/support/function-implementation-groups/codex.md`
that are useful inside Codex (`js/codex-features.js`). Choose the preset in the showcase
(Codex preset), on the Prototype screen ("Прототип"; triple tap on the status bar) or with
`?codex=off|essentials|connected|full`.

| Preset (id) | Usefulness | Features | Added to the previous one |
|---|---|---:|---|
| No Codex (`off`) | — | 0 | No section in the side menu |
| Codex basics (`essentials`) | 9–10 | 11 | iPhone check, task list by project (tasks awaiting a decision first, Active / Done), new task with a project choice, history with reconnection, cards for the terminal, changed files, permission requests and Codex questions, diff with line numbers |
| Connections and review (`connected`) | 8 | 20 | Connections (QR, code, SSH with a server key check), cloud environments, model and reasoning depth, plan mode, network permission "now / always for this domain", review with notes on lines, MCP calls |
| All Codex features (`full`) | 1–7 | 38 | Archive, rename, fork, goal and budget, permission policy, project files, worktree, attachments and dictation, subagents, hooks, charts in answers, computer screenshot, passcode lock, answer style, profile, rating and report |

Degradation works as in chat: in a preset without the feature, history items it does not
show (plan, MCP, review, subagents, charts) are replaced with a card "not shown on iPhone
yet; saved in the task"; network permission and MCP calls stay a plain Deny / Allow.
Places are fixed: the computer row (`codex.connections`) sits above the list, Archive
(`codex.archive`) is the third segment, and the task menu (`codex.rename`) is on the right
of the nav bar.
The "Codex: connection drops" scenario shows a reconnection banner and a "loaded N events"
mark. The Codex section is design only: the route to Codex (SSH, pairing, cloud) stays R&D
from `docs/support/codex-rd-20261112.md`. All three presets have been ported to the native
kit (`docs/ui-kit.md`: "Codex task history", "Codex plan and review", "Codex goals and settings").

### Section screens, as in the app

Since November 2026 the prototype follows the section's native design (`docs/codex-ui.md`),
modelled on Apple's 2012 apps:

- **Codex**: Mail mailboxes. Waiting for you, Running, the computer's projects (teal
  folder, latest task, count, status light), All projects, Automations, No project, All
  tasks, Archive. The title shows the computer with its light (a tap opens Where to run);
  at the bottom, a toolbar "↻ · Updated at … · ⋯". Without a computer or without a
  connection: the empty states Connect a computer / Not connected.
- **Task lists**: the Mail inbox. Search, plain section headers, a row with a status label,
  time, branch, +/− and the latest event. Inside a project, sections by status (Waiting for
  you / Running / Today / Earlier); in all other lists, **by project**, with tasks awaiting
  a decision first.
- **Where to run**: Settings › Wi-Fi; **computer**: the Wi-Fi network detail card;
  **add a computer**: Setup Assistant (steps, QR code, ABCD-EFGH code, SSH);
  **new task**: a Mail message (Where, Project, Branch, Model, Goal, Plan first);
  **automations**: read-only.

On iPad the same structure lives in the master column, in the side menu's material:
mailboxes → list → task on the right. The device check remains only in the presets that
have it; the iPad mockups do not have it (in the app it is `blocked`).

## Visual language

- **Logo** (`tools/logo.svg` → `img/icon-*.png`): a dark glossy iOS 6 tile, a white speech
  "bubble" and a green "spark" of eight rounded rays around a white core: a conversation
  coming back to life on an old iPhone. Original artwork: no ChatGPT/OpenAI logo or other
  third-party marks (a third-party client may not use them).
- **Materials.** Bars are "jade glass": a green-tinted UINavigationBar with gloss, and the
  status bar tinted to match, as in iOS 6. The side menu is dark green linen, like the
  slide-out menus of 2012 apps. Content is light linen; answers are white cards; your own
  messages are glossy green bubbles with a tail, as in Messages. Temporary chat recolours
  the nav bar graphite so the mode is visible at once.
- **System elements in iOS 6 style:** blue UIAlertView, action sheet, the black
  Copy | Select long-press menu (UIMenuController), a "+" grid in the style of
  UIActivityViewController, a PIN keypad like the iOS passcode screen, UISwitch with a
  green ON.
- **The "what is really happening" light.** The subtitle under the title shows the real
  send state: pulsing amber "Preparing to send… N s", green "Ready", red "Offline". This
  reflects a real limitation of the build: cold preparation of Send on the phone took about
  100 s. An early tap on Send is neither lost nor duplicated: the message waits, marked
  "will be sent once".
- **Honest states.** A failed send ("!", retry is safe) is distinct from an unconfirmed one
  ("?": the connection dropped after the tap; only "Check in history", no automatic retry).
  An expired session shows a yellow Sign in banner, and the draft stays in place. Sign-in
  happens on the service's page inside the app; in the mockup that page is schematic and
  labelled as such.

## Familiar UX of current ChatGPT

Familiar places are kept wherever they do not conflict with iOS 6: the side menu with
search, projects and history by date; the model in the title; "+" to the left of the
composer; the voice button in place of Send while the field is empty; an action bar under
the answer (copy, another answer, read aloud, share, more) and Sources; temporary chat in
an empty new chat. The settings hierarchy uses iOS 6 grouped tables.

## Code layout

| File | Purpose |
|---|---|
| `css/kit.css`, `js/kit.js` | iOS 6 kit: tap engine without the 300 ms delay, long press, navigation, switches, alerts, action sheet, edit menu, activity grid, HUD, modal screens |
| `js/icons.js` | Original line glyphs and glossy tiles |
| `js/features.js` | Generated feature list with usefulness and place in the UI (`tools/build_features.py`) |
| `js/presets.js` | Chat and Codex feature presets with explicit membership; parsing of legacy `stage` / `codex` |
| `js/model.js` | Current preset (`M.on(id)`), scenarios, demo account data, simulated send preparation and answers |
| `js/s-chat.js` | Chat: messages, Markdown, streaming, composer, attachments, answer cards |
| `js/s-sheets.js` | Model, sources, links, dictation, voice, media, scanner, image viewer, sign-in, PIN, Prototype screen |
| `js/s-account.js` | Account and all settings |
| `js/s-tools.js` | Translation, library, projects, images, GPTs, tasks, locked chats |
| `js/codex-features.js`, `js/s-codex.js`, `css/codex.css` | Codex section: presets, tasks, history, diff, connections, settings |
| `js/app.js` | Shell: status bar, side menu, launch with session restore, showcase messages |

## What has and has not been checked

- All five presets (then stages 10…6 with the same membership) were walked through in
  Chromium emulating 320 × 568: chat, sending and streaming, send errors, menu, "+", model, sources, voice, translation, library, GPTs, tasks,
  images, locked chats, project, settings, sign-in, showcase and map. No console errors.
- The move from stages to named presets (November 2026) was checked outside a browser:
  syntax, parsing of legacy `stage` / `codex`, memberships matching the old thresholds,
  showcase and map scenarios against DOM stubs. The prototype has not been opened in a
  browser since the move.
- The prototype has **not been run** on a physical iPhone 5 with iOS 6: animation
  performance, keyboard behaviour and `-webkit-overflow-scrolling` in standalone mode are
  unverified.
- Data, names, plan prices and models are illustrative. In the real app the model list
  must come from the account.

<a id="ipad"></a>

## iPad (iOS 6)

ChatGPT X mockups for iPad 2, iPad mini and iPad 3/4 on iOS 6 (1024 × 768 pt, both
orientations). It is the same prototype (the same screens, data and kit) in an iPad shell
and **without presets**: it shows exactly the features the app exposes today.

- `ipad-index.html`: the showcase. A live iPad (landscape / portrait, light / dark), a list
  of screens and the ready features by category; the All screens tab is a board of 35
  working frames (`ipad.html?scene=<name>`), each of which you can open and try.
- `ipad.html`: the app itself (`<html class="pad">`). On iPad: open it in Safari → Add to
  Home Screen. `?scene=<name>` opens a state directly, `&dark` selects the dark
  appearance, `&nofx` turns off animations (screenshots in a background tab).

### Feature set

`tools/build_ready.py` reads the feature map (`docs/feature-map.json`) and writes
`js/ready.js`: the features with status `done`, `partial` or `web`. That is currently
**181** app features (179 of them are in the prototype) and **25** Codex features. Hidden:
23 features without a screen in the app (`api`, `open`: scanner, audio attachments, image
editing, notifications, location, purchases…) and the items removed from "+" (`hidden`).
The app no longer has the Codex device check (`codex.secure-setup` is `blocked`; computer
pairing replaces it), so Codex opens straight to the task list. In iPad mode `M.on()` and
`C.on()` read this list instead of a preset. After changing the map:
`python3 design/uxui/tools/build_ready.py`.

### Authenticity to the 2012 iPad

Only stock iOS 6 iPad idioms; only what was recoloured back then is recoloured:

| Element | On iPad with iOS 6 | In the mockup |
|---|---|---|
| Status bar | not tinted to match the nav bar on iPad with iOS 6 (that is iPhone-only) | always black; "iPad" and Wi-Fi on the left |
| Screen corners | black rounded corners at the top | `#main` rounded by 5 pt |
| Frame | `UISplitViewController`: 320 pt master, 1 pt divider; in portrait the master slides over the detail (iOS 5.1+) from a nav bar button or a gesture | the master is the side menu on dark linen with a "Chats ✎" nav bar; in portrait, ☰ and [⋯][✎] in the detail nav bar |
| Selection in the master | the selected row stays highlighted | the same (Codex) |
| Drill-down | Mail: Mailboxes → Inbox in the master, the message on the right; the deeper level keeps the column's material | Codex: tasks drill down inside the master ("‹ Chats") in the same dark linen as the menu: projects are sections (like Projects / Today); inside a project, "waiting for you" first, then running and done; at the bottom, the computer with its light replaces the account; the task is in the detail |
| Action sheet | `UIActionSheet` from a button, in a popover, without Cancel (tap outside to cancel) | chat actions ⋯, More under an answer, long press on a menu row |
| Popover | `UIPopoverController` with the stock dark blue frame and an arrow to the button | arrow to the tapped element (`K.lastTap`); without an anchor, centred, like `showInView:` |
| Pickers | a table in a popover with a title in the frame | model: an "Auto ▾" text button in the left corner of the nav bar (where chatgpt.com keeps it), a popover with an arrow to the button, a white table with a jade checkmark; the chat title is one line, with a second line only for a real status (preparing, offline) |
| Activities | `UIActivityViewController` in a popover on the frame glass | "+" and Share link |
| Camera roll | on iPad, `UIImagePickerController` with the photo library must be in a popover | "+" → Photo |
| Camera, scanner, voice, photo viewer | full screen | full screen |
| Modal screens | `UIModalPresentationFormSheet` 540 × 620 over a dimmed background | account and all settings, sign-in, PIN, editors, sources |
| Grouped tables | wider margins on iPad | 44 / 32 pt in the detail, 30 pt in a form sheet, 9 pt in the master |
| Dark appearance | `UIBarStyleBlack`, the grey linen of the iOS 6 Notification Center | the whole app in shades of black and dark grey: bars are black glass, content is graphite linen (`img/linen-graphite-deep.png`), the menu is lighter (`img/linen-graphite.png`); cards, cells, composer, buttons and answer parts are neutral graphite with no green tint. Green is only the accent: selection, your own bubbles, Send, "+" (dark green glass), switches, checkmarks, links, Done, the selected segment, status lights. Temporary chat keeps a light graphite bar. The same on iPhone and iPad |
| PIN | on iPad the passcode keypad is a rounded panel, not a full-width strip | title, fields and the 390 pt keypad as one block, centred in the panel or form sheet |
| Alerts, HUD, Copy menu | the same as on iPhone | unchanged |

The mark and icon are the current ones from the kit (`ios/ui/Resources` → `img/pad/`): a
debossed mark in the linen of an empty chat, a white embossed one on the welcome screen.
Text about the device says "iPad" (`K.dev`). The chat reads as a column up to ~700 pt,
with a 17/24 pt answer body; the composer spans the full width of the detail, as in
Messages on iPad.

### Code

| File | What it does |
|---|---|
| `ipad.html`, `css/pad.css` | the page and the iPad style layer on top of `kit.css`/`app.css` |
| `js/kit.js` | `K.pad`, `K.dev`, `K.lastTap`; `K.popover`, `K.popSheet`, `K.popGrid`; `K.present`: a form sheet or navigation in a popover (`opts.popover`), `opts.full` for full-screen; `s.left2` / `s.right2`: second bar buttons, `spec.html` |
| `js/s-codex.js` | `S.codexSide()`: the Codex list for the iPad master column, in the menu material; on iPhone and in the regular Codex screen, tasks are also grouped by project |
| `js/app.js` | iPad shell: master `K.Nav` with the menu, `S.showDetail`, Codex in the master, orientation (`land`/`port`) |
| `js/pad-scenes.js` | scenes for the board and the showcase: only taps a person would make |
| `js/ready.js`, `tools/build_ready.py` | the set of ready features from `docs/feature-map.json` |

iPad branches run only with `class="pad"`. Now shared by iPhone and iPad: the current
mark, "iPad"/"iPhone" in text (`K.dev`), the graphite dark theme with a green accent, and
Codex tasks grouped by project.

### What has and has not been checked

- All 35 scenes in both orientations were opened in Zen (Firefox) at iPad sizes: no
  errors; popovers, form sheet, master and detail in place; light and dark appearance.
- **Not run** on a real iPad with iOS 6: MobileSafari 6, gestures, the keyboard (in
  landscape the form sheet rises above it) and performance are unverified.
- These are mockups, not native code: the kit (`ios/ui`, `CGX*`) has no iPad components
  yet. A native version will need `UISplitViewController`, `UIPopoverController` (stock
  frame, no `popoverBackgroundViewClass`), form sheet and iPad layouts of
  `CGXComposerView`, `CGXDrawerController`, `CGXAnswerCardView`; the data stays the same.
