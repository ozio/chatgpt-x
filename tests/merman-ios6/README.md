# Merman DrawList on iOS 6

The CLI compares Mermaid DrawList v1 JSON on Mac and ARMv7. It also exercises the shared Merman 0.12.1 raster backend. The application and the separate UIKit viewer use the same painter and Core Text font loading. [Diagram coverage](../../docs/message-rendering-map.md#mermaid-family-coverage-in-chatgpt-x)

## Reproduce

Run from the repository root on a Mac with Xcode command-line tools, Rustup, and the project's Theos legacy linker and iPhoneOS 6.1 SDK. The default paths come from `THEOS` and `THEOS_LEGACY_PREFIX` as described in the [build guide](../../docs/building.md). For the device run, set up [USB SSH](../../docs/device.md) and make `ldid` available.

```sh
rustup toolchain install nightly-2026-08-21 --component rust-src
python3 tests/merman-ios6/run.py /absolute/path/to/new-private-directory --phone
```

Omit `--phone` to build both binaries, inspect the ARMv7 executable, and run the Mac fixtures. Use `--offline` with an existing Cargo cache or add `--device PROFILE` to select a configured phone. The device run stages the signed executable and synthetic fixtures in a temporary directory over USB SSH and removes the directory afterwards. No app install is needed. The output directory holds build logs, imported symbols, and the DrawList JSON from both platforms. This is an opt-in check outside `make test`.

Add `--families /System/Library/Fonts/Helvetica.ttc` to generate and validate a PNG for each fixture in `families.json` on the Mac. On the phone, the gallery's Mermaid page opens fixture indices in alphabetical order starting at `chatgptxkit://page/Mermaid?open=3`.

## Compatibility

The pinned nightly builds an upstream `std` and `panic_abort` for a custom ARMv7 target. Setting `has-thread-local` to `false` selects the pthread TLS implementation in `std`. The remaining imports are resolved by `compat.c`.

| Darwin symbol | iOS 6 implementation |
| --- | --- |
| `__tlv_bootstrap`, `__tlv_atexit` | Pthread TLS selected by the Rust target |
| `_CCRandomGenerateBytes` | `SecRandomCopyBytes` |
| `_clock_gettime` | `gettimeofday` for Darwin `CLOCK_REALTIME` and `mach_absolute_time` for `CLOCK_UPTIME_RAW` |
| `___sincos_stret` | `sin` and `cos` returned in Darwin's ARM struct ABI |
| `___sincosf_stret` | The same struct ABI with `sinf` and `cosf` |
| `___exp10` | The iOS 6 `pow` implementation |
| `_fstatat` | `ENOSYS` for the optional filesystem font provider. The app supplies font bytes through Core Text. |

The Rust objects carry an iOS 10 minimum, so the legacy linker emits deployment warnings. The final executable declares iOS 6.0 with SDK 6.1. The script checks its header and the compatibility imports after linking. Rust's supported iOS floor is 10.0, so this result covers the pinned toolchain and the code exercised by the probe. [Rust iOS target requirements](https://doc.rust-lang.org/rustc/platform-support/apple-ios.html#os-version)

The static library exports `CGXMermanDrawList`. It accepts up to 64 KiB of UTF-8 Mermaid and calls the C writer synchronously with borrowed UTF-8 JSON bytes. It returns 1 for an invalid argument, 2 for a renderer error, or the writer's return code. The CLI uses 3 for a write failure and 4 for a failed iOS compatibility check.

## Initial flowchart experiment

An iPhone 5 (`iPhone5,2`) on iOS 6.1.4 matched the Mac results for a branching flowchart with a cycle and an edge label, a flowchart with Japanese labels, and an 80-node graph. Both platforms rejected malformed and oversized sources. The device exercised all three compatibility functions before each fixture. The ARMv7 CLI was approximately 5.4 MB before stripping.

## Native DrawList screen

The separate **DrawList** app opens three offline flowchart examples in the existing image viewer. Merman lays out the source on the phone. The Objective-C painter decodes DrawList JSON, draws paths and fills with Core Graphics, and positions labels with Core Text. The lightbox provides paging, pan and zoom. The raster backing uses the native display scale and is capped at 1,536 pixels on its longest side.

The painter handles expanded arrowheads, outlined shapes, plain-text labels, and groups with transforms, clipping and opacity. In chat, diagrams with unsupported DrawList primitives fall back to local rasterization. The benchmark screen exercises the DrawList path directly.

```sh
python3 tests/merman-ios6/screen.py build /absolute/private/viewer-build
python3 tests/merman-ios6/screen.py phone /absolute/private/viewer-build/CGXDrawList.ipa /absolute/private/device-results
```

The device command installs the separate benchmark app and checks its executable against the IPA. It takes five cold and five warm samples for each fixture and captures the three rendered screens using the existing USB tooling. Cold samples start with a fresh benchmark process. Warm samples reuse that process and render the source again. There is no account or network activity.

- `firstFrameMs` starts at the in-app open request and ends on the second active display-link tick after the bitmap is assigned. This gives UIKit a full refresh interval to present it. The timestamp estimates the first visible frame within display scheduling granularity. The raw results also report bitmap-ready, image-assigned, and process-main timestamps.
- The peak is the process's resident-memory high-water mark at that frame. The raw before and frame readings give the context for the peak. Warm runs share the same lifetime high-water mark.
- The separate app-size experiment used matched builds before the chat integration. Both builds used dead stripping and the second additionally linked the Rust archive, compatibility object and painter. `screen.py size CONTROL.ipa CANDIDATE.ipa` compares those IPAs and rejects differences outside their executables. Current ChatGPT X release builds link Merman through `make deps`.

### iPhone 5 results, 7 December 2026

The device was an iPhone 5 on iOS 6.1.4. Timing columns are medians of five samples. RSS is the highest process peak of the five samples in each group.

| Fixture | Cold launch from `main` | Cold from open | Warm from open | Cold peak RSS | Warm peak RSS |
| --- | ---: | ---: | ---: | ---: | ---: |
| Branching flowchart | 235 ms | 123 ms | 59 ms | 9.04 MiB | 9.58 MiB |
| Japanese labels | 269 ms | 160 ms | 68 ms | 11.32 MiB | 11.91 MiB |
| 80 nodes, 72 edges | 322 ms | 218 ms | 166 ms | 16.30 MiB | 17.37 MiB |

The median warm 80-node run spent 29 ms in Merman, 34 ms decoding its DrawList JSON, and 57 ms painting the 1,536 × 1,316 bitmap.

The matched release build gained 5,036,272 bytes (4.80 MiB) in its installed executable and 1,873,765 bytes (1.79 MiB) in the zipped IPA. All other packaged files matched. Both captures used `CGXMarkdownDocument.m` from `b36b41a` because the concurrently edited working copy contained duplicate declarations. That substitution was limited to the private build inputs.
