# Review a new official iOS message renderer

Use this procedure with the [message rendering map](message-rendering-map.md).
The map describes the shipped reference. Its linked implementation guides define
what ChatGPT X can build and how to test it offline. A routine implementation
uses those guides and synthetic data. A new reference release is a reason to
repeat the comparison below.

## 1. Pin the two builds

1. Read the official [App Store version history][app-store] and record the region
   and date. Use local copies of the two IPA files you are permitted to inspect.
2. Extract the version, build number and bundle ID from the root app's
   `Info.plist`. Record the IPA SHA-256 and the SHA-256 of each native image or
   renderer resource used as evidence. Record the application's Git revision
   and local changes for the independent **ChatGPT X** assessment.
3. Save baselines, tool versions, extraction paths, and evidence in the private
   audit directory for the session. Retain the reviewed baseline after the audit.
   Keep only original summaries, safe identifiers, digests and locators in Git.

The initial reviewed baseline is **1.2026.328 / 46184797945**. The map records
its package and framework hashes. Use a fresh file's own version and digest for
every later comparison, even when its filename matches the expected release.

## 2. Find candidate changes

Run from the project root. The example uses an existing private Svalka session
directory. Supply the local IPA paths and use `zstd` for inner Valdi inventory.

```sh
audit_dir=/absolute/path/to/svalka/session/keep/rendering-audit
previous_ipa=/absolute/path/to/previous.ipa
candidate_ipa=/absolute/path/to/candidate.ipa
install -d -m 700 "$audit_dir"

python3 scripts/message-rendering-audit.py snapshot --valdi "$previous_ipa" > "$audit_dir/previous.json"
python3 scripts/message-rendering-audit.py snapshot --valdi "$candidate_ipa" > "$audit_dir/candidate.json"
python3 scripts/message-rendering-audit.py diff "$audit_dir/previous.json" "$audit_dir/candidate.json" > "$audit_dir/candidates.json"
```

The script hashes the uncompressed contents of each file in the main `.app` and
uses app-relative paths. It also inventories unpacked Valdi members by inner path
when `--valdi` is given. The inner records include SHA-256, size, flags and the
offset of the entry body in the decompressed module. A move within a module
updates its locator, while the digest comparison considers contents and flags.
Use matching snapshot modes. If an unfamiliar Valdi format prevents a full
snapshot, run both sides without `--valdi` and inspect the changed modules
separately. Use `diff --all` to include uncategorized members and check for new
renderer families. Package presence and byte changes are leads for inspection.

For a REA archive inventory, call `open_binary` on the IPA, then
`inspect_artifact` with `detail: "summary"`. Retain the parent evidence ID and
query its occurrences by exact paths. Save complete evidence before releasing the
connection. For a second build on the same connection, close the target, reopen
the other IPA, and retain both parent records for the comparison. Verify the
reported SHA-256 against the snapshot. Browse only the members needed to resolve
questions raised by the diff.

## 3. Verify behavior along the rendering path

Start with changed entry points, registries, decoders and state handling. Follow
the input through dispatch to a visible element, and identify its failure or
unsupported branch. Inspect both builds before writing a behavior change. An
opaque binary change, renamed type, bundled string, rearranged offset or unused
renderer can produce a candidate.

| Area | Start here | Compare these behaviors |
|---|---|---|
| Message structure | Swift message/content-reference descriptors, assistant content stack, `oai_conversation` when present | Role and part ordering, span index units, default and hidden references, fallback Markdown, insertion and completion |
| Text, math and code | Markdown compiler and text layout code, LaTeX and Mermaid builders, syntax highlighter resources | Accepted nodes and delimiters, stream finalization, selection/copy outputs, math renderer order, syntax versus preview and failure |
| Media and citations | Media pointer and source descriptors, attachment and image viewer code, converters and download policies | Pointer versus URL, thumbnails and full asset, grouping, progressive and inaccessible states, supported actions and citation routing |
| DIL and app widgets | `dil_compiler`, `dil_core`, `dil_widgets`, `dil_sandbox`, native widget dispatch | Loaded registry and supported components, accepted props, state scope, update operations, fallback and permitted host actions |
| Charts and visualization | Native Data Analysis decoder, `dil_charts`, `visualization_renderer`, HTML assets | Payload families, series/data spec, native/SVG/web routing, interaction events, access guards, size and timeouts |
| Work and Codex | Work message-part state and host action dispatch, Codex transcript/media/visualization rows, visualization document assets | Item ordering, artifact resolution, browser activity, separate tool state, user actions and reconnect behavior |

### Native evidence

Extract the selected image by its exact ZIP member path. Select the arm64 slice
if applicable. Keep the extracted file private and use the actual name from the
snapshot if the framework moves. The following path and address range are an
example for **1.2026.328** only.

```sh
reference_ipa=/absolute/path/to/reference.ipa
native_dir=/absolute/path/to/svalka/session/work/rendering-native
install -d -m 700 "$native_dir"
unzip -p "$reference_ipa" Payload/ChatGPT.app/Frameworks/ChatGPT.framework/ChatGPT > "$native_dir/chat-core"
shasum -a 256 "$native_dir/chat-core"
xcrun dwarfdump --uuid "$native_dir/chat-core"
otool -l "$native_dir/chat-core" | rg -A 8 'LC_ENCRYPTION_INFO|__swift5_(types|fieldmd|reflstr)'
xcrun llvm-objdump -d --start-address=0x7ca6e88 --stop-address=0x7ca6e98 "$native_dir/chat-core"
```

If REA's native provider supports the image, locate the owning type or procedure,
inspect its inbound references, and run a focused comparison with the matched
procedure from the previous build. Match by qualified owner, role or normalized
data flow, with reliable cross-references for stripped names. Use
`match_native_functions` with complete relevant inventories and compare selected
matches in `compare_functions`. Record any missing coverage or ambiguous match.

The system tools can also establish focused facts. For a thin Mach-O, resolve
`__swift5_types` relative entries to nominal contexts and read their corresponding
field descriptors. Record the qualified name, case or field names, and virtual
address. Use `(section address, file offset, size)` from the image to translate
locations. Resolve ARM64 references through their target, including a GOT import
when the instruction loads a class. Report field presence separately from the
decoder or renderer instructions that use it. An encrypted or unavailable code
page limits the analysis to the sections that can actually be read. See
[Swift ABI metadata][swift-metadata] and the REA native artifact workflow.

### Packaged executable content

Read the changed module's inner path and offset from the snapshot. In the
reviewed Valdi format, zstd yields a container with a length header, aligned
path and body records, and a high-bit flag on each length field. The audit tool
checks the container bounds and hashes entries without executing them. Read the
selected entry using its decompressed offset and byte length. For JavaScript,
follow imports, the registry choice, input checks, state transitions and output
construction. For HTML, inspect the included host and page together. Record how
the host selects the renderer, transfers content, measures it, handles late
responses and chooses a fallback. Record the module/package digests, member name,
and a bounded offset or code locator that the next reviewer can recover.

For example, read the visualization host from the candidate IPA and verify the
selected entry against its recorded hash before inspecting it. Keep the output
in the private audit directory.

```sh
module=Frameworks/OpenAIXPlat.framework/visualization_renderer.valdimodule
entry=src/internal/VisualizationDocumentView.js
unzip -p "$candidate_ipa" "Payload/ChatGPT.app/$module" | zstd -dc > "$audit_dir/visualization.module"
python3 - "$audit_dir" "$module" "$entry" <<'PY'
from pathlib import Path
import hashlib
import json
import sys

root, module, entry = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
record = json.loads((root / 'candidate.json').read_text())['members'][f'{module}!{entry}']
with (root / 'visualization.module').open('rb') as source:
    source.seek(record['offset'])
    body = source.read(record['bytes'])
if len(body) != record['bytes'] or hashlib.sha256(body).hexdigest() != record['sha256']:
    raise SystemExit('Entry does not match the candidate inventory')
(root / Path(entry).name).write_bytes(body)
PY
```

App Store notes and Help Center docs can confirm expected user-facing behavior.
They can mention surfaces or rollout stages that differ from the reference. Live
tests are optional follow-up evidence only when authorized. Use the project's
account protections, one small sequential budget, and synthetic prompts. The
package passes in this procedure run offline.

## 4. Record the result and update the map

For each candidate, keep a record with the fields below. Use the implementation
heading anchor as the stable rendering ID. Keep the ID on later renames, or add
an explicit old anchor if the visible heading changes.

| Field | What to retain |
|---|---|
| Reference pair | Old and new version, build, archive digest and relevant image/module digests |
| Feature and entry point | Map ID, surface, supplying payload or adapter and selected dispatch path |
| Observation | Inputs or syntax, output placement, actions, state transitions, fallback and activation conditions established by the available evidence |
| Evidence | `Code`, `Native`, `Docs` or an explicitly authorized runtime observation, plus relevant locators or REA evidence IDs |
| Decision | New, changed, confirmed same, removed with evidence, or leave the existing row intact pending a specific check |
| Port impact | Client call site, current emoji and implementation guide/fixture changes |

1. Update a row's official behavior when evidence establishes a renderer change.
   When the evidence is narrower, put the bounded finding and exact missing
   check in the audit record. Verify decoder, dispatch, fallback and relevant
   flags before deleting a row. A missing symbol or member is insufficient.
2. Add an implementation section for a new row or revise the existing section.
   Specify the accepted syntax or a clearly labelled client-side DTO, display
   states, iOS 6 route, and a synthetic fixture. Cite the public grammar for
   Markdown, Mermaid, TeX or SVG subsets. Record only observed protocol facts
   and keep unverified wire assumptions out of production adapters.
3. Trace the current ChatGPT X app entry point through parsing, context, view and
   actions before changing its emoji. Demo-only and service-handler-only paths
   count as open in the conversation. Apply ⛔ only to the actual capability
   with an unavoidable platform requirement. A different route that delivers
   the feature, such as static Mermaid on iOS 6, keeps it implementable.
4. Update the reference version and digests, evidence notes and affected links.
   Confirm every rendering row links to exactly one implementation heading, and
   that every modified implementation section still has an acceptance fixture.
   Check `git diff --check`. Follow [offline testing](testing.md) if the update
   also changes app code. The feature matrix has its own generated workflow if
   the corresponding product feature changes status.
5. Retain the candidate and its evidence as the next baseline after you finish
   reviewing the affected rows. Keep the old snapshot and the compact diff for
   follow-up.

## Worked comparison from 1.2026.300 to 1.2026.328

The snapshot tool produced inventories of **99** and **124** Valdi modules,
respectively. It decoded **7,724** and **10,387** inner entries. Those are counts
of packaged paths, including metadata, resources and code. The following are
examples of how to interpret candidates.

| Candidate found in the diff | Follow-up and map conclusion |
|---|---|
| `oai_conversation` appeared with 69 inner entries | Follow the message presenter and content view. Shipped executable code establishes a parallel Valdi rendering path. Confirming which conversations route to it still depends on host routing and rollout. |
| `visualization_renderer` added WebM player and view entries | Read the view's extension dispatch and the selected player code. This establishes a WebM path in this module. The previous module comparison alone says nothing about other media subsystems. |
| `dil_charts` changed native chart entries | Compare the native chart selector and the Swift chart/result decoder individually. The changed package bytes alone establish neither new chart types nor that Data Analysis switched renderer. |
| The Swift message notice view gained background-color and inset fields | Match the qualified descriptor in both frameworks (0x9c39edc and 0xb4630d0). Record this as a layout-model change. A specific visual change requires an instruction-level or runtime check of how those fields are applied. |

[app-store]: https://apps.apple.com/us/app/chatgpt/id6448311069
[swift-metadata]: https://github.com/swiftlang/swift/blob/main/include/swift/ABI/Metadata.h
