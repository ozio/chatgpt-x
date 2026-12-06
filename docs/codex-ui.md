# Codex section — screen design (iOS 6)

A clean-slate design of the Codex section, made from the Codex features of the
[feature matrix](feature-matrix.md#codex-and-remote-work) that are useful on a phone: everything implemented
plus what iOS 6 can do. Voice, remote desktop and the local lock are out. It is
built in the ChatGPTXKit gallery first, without the API, from the kit: the
"Codex section (new design)" pages (`chatgptxkit://page/CxTasks`, `CxWhere`, …).

The model is a 2012 Apple app: Mail for the task list and the new-task sheet,
Settings › Wi-Fi for choosing where tasks run, Messages for a task's history,
Setup Assistant for pairing.

## Screens

| # | Screen | Pattern | Features |
|---|---|---|---|
| 1 | **Tasks** (section root) | Mail inbox: plain list, search bar with scopes "Active · Done · Archive", sections "Waiting for you / Running / Today / Earlier", swipe "Archive", pull to refresh, bottom toolbar (filter · "Updated at …" · settings) | home, task-list, archive, rename (row menu) |
| 1a | Tasks — no computer | Linen empty state, embossed glyph, "Connect Computer" / "Cloud Environments" | home, pair |
| 1b | Tasks — computer offline | Amber banner under the bar with Retry; cached list stays | connections, transcript |
| 2 | **Where to run** (title tap) | Settings › Wi-Fi: check on the left, device tile, "online / offline", detail button, "Searching…" spinner in the header, cloud section, "Other Computer…" | connections, cloud, computers |
| 3 | **Computer** (detail button) | Wi-Fi network details: big tile header with status, name (rename), system, Codex version, how it is connected, last contact, "Use for Tasks" switch, "Forget This Computer" | connections |
| 4 | **Add computer** | Setup Assistant: numbered steps on linen, "Scan QR Code" / "Enter Code", "Connect over SSH…"; OpenSSH missing card | pair, ssh |
| 4a | Enter code | Large code boxes «XXXX-XXXX» | pair |
| 4b | Pairing | Step list with spinner / check / failure and retry | pair |
| 4c | SSH | Grouped form | ssh |
| 5 | **New task** | Mail compose: "Where:", "Project:", "Branch:", "Model:", "Plan" fields over a white text area, attachments | new-task, workspace, worktree, model, plan, attachments |
| 6 | **Task** | Messages history on linen: title with lamp, goal strip, changes strip, "Load Earlier Events", bubbles and Codex parts (terminal, files, approval, plan, subagents, MCP, hooks, rich output), reconnection notes, rating at the end, composer with Stop | transcript, commands, file-changes, approvals, network-approval, plan, goals, subagents, collaboration, mcp, hooks, rich-output, feedback, fork, rename, archive |
| 6a | Subagent | Same history, read only, info banner | subagents |
| 7 | **Changes** | Segmented "Last turn · Unstaged · Staged · Branch", figures, file list → file diff; Review → findings | diff, review |
| 8 | **Commands** | Running and finished terminals with Stop | commands |
| 9 | **Project files** | Search, folders and files, preview with "Add to Task"; picker mode with "New Folder" / "Choose" | files, workspace |
| 10 | **Task settings** | Checklists: model, reasoning, speed, personality; permissions with the chosen policy explained | model, personality, approval-policy |
| 11 | **Codex** (settings and profile) | Account header, figures, 7-day activity chart, share card; computers, defaults, feedback | profile, connections, feedback |
| 12 | **Report a problem** | Form: what happened, text, "Attach Logs" with the cloud warning | feedback |

## New kit components

| Class | What |
|---|---|
| `CGXTaskCell` | Mail-style task row: attention dot / running lamp, bold title, time, project · branch, last event (blue when it waits for you), +/− counts |
| `CGXListHeaderView` | iOS 6 plain-table section header (grey gradient strip) |
| `CGXEmptyStateView` | Embossed glyph, title, text and up to two buttons on linen |
| `CGXComposeFieldView` | Mail compose header field: grey label, value, lamp, chevron or switch |
| `CGXCodeEntryView` | Pairing code boxes with a dash |
| `CGXSetupStepsView` | Numbered / busy / done / failed steps |
| `CGXDeviceHeaderView` | Large tile, name and status line for a device |
| `CGXFormRow.detailButton`, `.leadingCheck` | Wi-Fi style detail button and left check in forms |

## In the app (18 November 2026)

The section now opens on the new screens (`ios/chat/codex/CGXChatCodexSection.m`):
tasks (Mail inbox: "Waiting for you / Running / Today / Earlier" from the thread status and
`activeFlags`, archive scope, search, sort, pull to refresh, More), where to run
(Wi-Fi style; choosing a computer connects at once and is remembered), computer details
(name from the service's environment list — `display_name`/`name`, online, OS, arch,
Codex version, last contact — with a local name kept only on the iPhone,
`codex.pair.rename-host`), adding a computer (steps, scanner, code boxes, OpenSSH, SSH →
the existing pairing form) and the new task (Mail compose: where, project, text). The
task history keeps its screen with a two-line title and state lamp. Secondary pages
(folders, worktrees, MCP, recovery, SSH form, cloud environments) stay as forms.

Not in the app because the protocol has no operation for it: renaming and archiving a
task (the archive is read-only), task diff scopes beyond the existing ones.

Relay fixes found while wiring (live, iPhone 5): messages of another stream are skipped;
chunks up to 150 KB and messages up to 4 MB; history items over 64 KB are trimmed instead
of failing; `warning`/`error` notifications no longer drop the session; the WebSocket
lives up to 6 h (idle 45 s) instead of 80–90 s.

Task history presentation (live tasks, build 65): the `/bin/zsh -lc "…"` wrapper is
removed from commands; consecutive commands that only read, search or list files
(`commandActions`) are one `CGXTaskPartView` "Explored the project" with a row per action;
reasoning with an empty (encrypted) summary is hidden and a summary goes into the
reasoning row of the next answer; only the last answer of a running turn shows the
cursor, and "Codex is working…" (`CGXTimelineNoteActivity`) closes a running turn when
nothing else shows activity; `contextCompaction` is the capsule "Codex compacted the task
context". A history item the phone cannot draw becomes the placeholder, not a crash.

Projects and automations (build 77). The root is `CGXCodexHome`, Mail's mailboxes in the
`CGXFormViewController` look: "Waiting for you" / "Running" (only when not empty), the
computer's **Codex projects** (`project/list`: name, roots, the user's order) that have
tasks among the latest 100 — teal folder tile, newest task, count, lamp — then "All
Projects", "Automations", "No Project", "All Tasks", "Archive". A task belongs to the
project whose root holds its folder (deepest root; fewer roots win a tie); a task in its
own worktree (`~/.codex/worktrees/<id>/<repo>`, automation runs) to the project of the
repository folder with that name. Lists (`CGXCodexTasks`) filter the latest 100 tasks
on the phone; inside a project rows show the branch or "Automation".

Lists are split by project (build 179). Inside one project a list keeps Mail's
status sections ("Waiting for you / Running / Today / Earlier"); every other list —
"Waiting for you", "Running", "All Tasks", "No Project", "Archive" and a search — has one
section per project (`ProjectOf`), or for a task outside every project per folder it
runs in, in the order of the project's newest task; inside a section the tasks that
wait for you come first, then the running ones, then the rest. The section header
names the project, so a row's second line shows only the branch or "Automation".

Automations are local to the computer: ChatGPT.app (Codex) keeps them in
`$CODEX_HOME/automations/<id>/automation.toml` and its own `codex.db`, runs them
itself, and the app-server has no automation methods (found with REA in
`ChatGPT.app/Contents/Resources/app.asar`, main process `early-bootstrap-*.js`; the
backend `/automations` API only lists automations mirrored with an `installation_id`,
which local ones are not). The phone reads the TOML files over the relay
(`fs/readDirectory` + `fs/readFile`, `codexHome` from `initialize`) and parses them
(`CGXCodexAutomations.m`). `cron` runs start a new task named after the automation
(preview header «Automation: … Automation ID: …»; `threadSource` is null in
`thread/list`); `heartbeat` runs continue `target_thread_id`. The list (On / Paused) and
the card (schedule in words from the RRULE, project, working copy, model,
instructions, recent runs or the task) are read only: they are changed on the computer.
