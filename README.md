# RamBar

**v1.2** — A tiny native macOS menu-bar app that shows **how much RAM is actually used,
what's left, and why** — at a glance, without opening Activity Monitor.

![no Dock icon, no Electron](https://img.shields.io/badge/native-Swift%20%2B%20AppKit-green)

## Download

**[Download the latest release](https://github.com/eKuG/Rambar/releases/latest)**:
take the `.dmg`, open it and drag RamBar onto Applications. macOS blocks the
first launch because the app is not notarized;
[how to allow it](#first-launch-gatekeeper).

Works on macOS 13 or later, on Apple silicon and Intel.

## Screenshot

<img src="docs/rambar.png" width="372" alt="RamBar showing memory usage in the macOS menu bar and a popover with memory breakdown, usage trend, and top processes">

RamBar’s menu-bar gauge and detail popover with sample memory readings.

## What it does

- **Menu-bar item**: a mini capsule progress bar + percentage, tinted by the kernel's
  real memory-pressure level (`kern.memorystatus_vm_pressure_level`):
  🟢 normal → 🟡 elevated → 🔴 critical.
- **Left-click** for a popover with:
  - Activity-Monitor-style stacked bar (App Memory / Wired / Compressed / Cached Files / Free)
  - Detailed rows incl. *Available* (conservative: free + speculative) and swap used/total
  - A 5-minute rolling sparkline of memory usage
  - Top processes by resident memory
  - An **Open Activity Monitor** button for the deep dive
- **Quit anytime** — two exits, because menu-bar apps with no exit are hostile:
  - the ⏻ **Quit** button in the popover footer, or
  - **right-click / ⌃-click** the menu-bar item → *Quit RamBar*
  No orphan processes, no `pkill` needed. (There is deliberately no Dock icon or
  window to close — see `LSUIElement` below.)
- **Lightweight**: ~40 MB RSS (mostly shared SwiftUI runtime), 0.0% CPU at idle,
  samples every 2 s via `vm_stat` + `sysctl` (no polling loops in user land).

## Requirements

- macOS 13 Ventura or later (developed and verified on macOS 27.3)
- **Users: nothing to install** — download the zip from Releases and run it (see
  [Distribution](#distribution)). Building from source needs the Swift toolchain /
  Xcode Command Line Tools; no full Xcode project.

## Build & run

```bash
./build.sh          # compile, bundle into build/RamBar.app, ad-hoc sign
./build.sh --run    # ...and launch it (kills any previous instance)
./build.sh --dist   # universal (arm64 + x86_64) build → build/RamBar-<ver>-universal.zip
```

## Distribution (no compiling required for users)

`./build.sh --dist` cross-compiles both architectures, merges them with `lipo` into
one universal binary, bundles, ad-hoc-signs, and zips the finished `.app`:

```
build/RamBar-1.2-universal.zip   (~1.1 MB)
build/RamBar-1.2-universal.dmg   (~1.4 MB, drag-install disk image)
```

Both files are on the [releases page](https://github.com/eKuG/Rambar/releases).
Two ways to install, neither involving a compiler:

**From the .dmg (recommended — nicest experience):**
1. Download `RamBar-1.2-universal.dmg`, double-click it — a window opens
   showing `RamBar` next to an `Applications` shortcut.
2. Drag **RamBar onto Applications**. Done.
3. First launch only: right-click (⌃-click) `RamBar` in /Applications → **Open**
   → confirm (see Gatekeeper note below). After that, it's a normal menu-bar app.

**From the .zip:** unzip, then drag `RamBar.app` into `/Applications` yourself —
same first-launch step.

The app is menu-bar-only (`LSUIElement`): once launched you'll see the capsule in
the menu bar, not a window or Dock icon. To remove it later: quit via the popover
⏻ button or right-click menu, then drag `RamBar.app` from Applications to Trash —
nothing else is left behind.

### First launch (Gatekeeper)

The app is ad-hoc signed but not notarized
(notarization requires a paid Apple Developer account), so macOS quarantines
downloads from browsers.

- **macOS 15 (Sequoia) and later:** Control-click → Open no longer bypasses the
  block for unnotarized apps. Instead: double-click `RamBar` once (it will be
  refused), then go to **System Settings → Privacy & Security**, scroll to the
  message about RamBar, and click **Open Anyway**. (This is Apple's deliberate
  policy change — see [Apple's Gatekeeper update](https://developer.apple.com/news/?id=saqachfa).)
- **macOS 14 and earlier:** right-click (⌃-click) the app → **Open** → confirm.
- **Any version, Terminal route:** `xattr -dr com.apple.quarantine /Applications/RamBar.app`

Subsequent launches are normal.

### Publishing a release

1. Set `VERSION` in `build.sh`, add a changelog entry below, commit and push.
2. Push a matching tag: `git tag v1.3 && git push origin v1.3`.

The [release workflow](.github/workflows/release.yml) then builds the app and
attaches the `.dmg` and `.zip` to the release. It fails if the tag and `VERSION`
differ. To upload files by hand instead, edit the release on GitHub, or run
`gh release upload v1.3 <file>`.

## Install permanently

1. Copy `build/RamBar.app` to `/Applications`.
2. Launch once; then add it under
   **System Settings → General → Login Items** to start it at login.

## Understanding the numbers

| Row | Meaning |
|---|---|
| **App Memory** | Residual "used" memory attributable to apps — Activity Monitor's *Memory Used* minus wired, compressed and cached. The number your workloads actually own. |
| **Wired** | Kernel, drivers and pinned memory; can never be paged out or compressed. On AI/unified-memory machines this can be surprisingly large. |
| **Compressed** | Pages currently held by the kernel's memory compressor (`Pages occupied by compressor`). The VM's way of stretching RAM before it swaps. |
| **Cached Files** | File-backed pages (`File-backed pages`) — disk cache kept in RAM; free to reclaim, so mostly "good" usage. |
| **Free** | Completely untouched pages. |
| **Available** | *Conservative* reclaim estimate: free + speculative pages only. Inactive pages are deliberately excluded — `vm_stat` can't split them into clean (cheap to drop) and dirty (would need compression or swap), so including them would overstate what apps can actually reclaim (see [Apple's VM guide](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/ManagingMemory/Articles/AboutMemory.html)). A low number here is honest, not alarming: disk cache is counted under Cached Files and is reclaimable too. |
| **Swap used** | Swap-file consumption from `vm.swapusage`. Non-zero here is normal; growing fast is not. |
| **Pressure chip** | Kernel `memorystatus` level: 1 = normal 🟢, 2–3 = warn 🟡, 4 = critical 🔴. |

Headline **used** figure = App Memory + Wired + Compressed (Activity Monitor's
definition), shown as a percentage of physical RAM.

## Development & diagnostics

Verify sampled numbers without the GUI (cross-check against the system tools):

```bash
.build/release/RamBar --probe
# compare with: vm_stat && sysctl vm.swapusage
```

Auto-open the popover for screenshotting (test mode never auto-closes it):

```bash
open build/RamBar.app --args --show-popover
```

Diagnostics: `dlog()` writes unbuffered lines to **stderr** (stdout is fully buffered
when redirected — a classic trap). Capture a running instance's log with:

```bash
.build/release/RamBar 2> rambar_diag.txt &
```

Popover lifecycle (`popoverDidShow` / `popoverWillClose`) and right-click delivery are
logged there too.

## Architecture

| File | Role |
|---|---|
| `Sources/RamBar/main.swift` | Entry point + `--probe` diagnostic mode |
| `MemorySampler.swift` | Parses `vm_stat`, reads `hw.memsize`, `vm.swapusage` (`xsw_usage`), pressure level |
| `ProcessSampler.swift` | Top processes via `ps -axo pid=,rss=,comm=` |
| `RamStore.swift` | Observable state; samples on a background utility queue every 2 s |
| `MenuBarUsageView.swift` | Custom-drawn `NSStatusItem` view: capsule bar + %; click routing (see note) |
| `PopoverView.swift` | SwiftUI detail view + hand-rolled `Canvas` sparkline |
| `AppDelegate.swift` | Wires status item, popover, store, context menu |
| `Util.swift` | `runCapturingOutput()` — tiny subprocess helper |
| `Formatting.swift` | Byte formatting (`12.3 GB`) shared by all UI |
| `Tools/make-icon.swift` | Renders the app icon entirely in code (no stock art) → `icon-source.png`; `build.sh` turns it into `RamBar.icns` via `sips` + `iconutil` |

**Event-routing note (hard-won):** AppKit delivers right-clicks to
`rightMouseDown(with:)` / `menu(for:)`, *never* to `mouseDown(with:)`. An earlier
version checked `event.type == .rightMouseDown` inside `mouseDown` — dead code that
silently swallowed every right-click. The current view hooks all three entry points.

`LSUIElement` in the bundle's Info.plist → no Dock icon, menu-bar only.

## Changelog

### 1.2
- **Reliability:** a failed `vm_stat`/`hw.memsize` read no longer publishes a
  fake snapshot (previously an all-zeros sample could masquerade as "100% used");
  the last good reading stays on screen, flagged with a staleness banner. Swap
  and pressure reads that fail fall back to the last known value, marked "(stale)".
- **Honesty:** *Available* is now a conservative estimate (free + speculative);
  inactive pages are excluded because dirty ones would require compression/swap.
- **Packaging:** `--dist` resolves SwiftPM binary paths via `--show-bin-path`
  (no hardcoded layout), verifies both architectures after `lipo`, and signing
  failures now abort the build instead of shipping an unsigned bundle.
- Docs: macOS 15+ Gatekeeper instructions (Control-click override removed by Apple).

### 1.1
- Added quit affordances: ⏻ button in popover footer **and** right-click/⌃-click
  context menu → *Quit RamBar* (verified on-device).
- Universal (`--dist`) distribution builds: arm64 + x86_64 in one zip, ready for
  GitHub Releases — end users never compile anything.
- Fixed: right-click was silently dead — AppKit routes right-buttons to
  `rightMouseDown`, not `mouseDown`. Now handled via `rightMouseDown` +
  `menu(for:)` + control-click fallback.
- Added `--show-popover` dev flag and unbuffered stderr diagnostics (`dlog`,
  popover delegate callbacks).

### 1.0
- Initial release: pressure-tinted menu-bar capsule, detail popover (stacked bar,
  legend rows, 5-min sparkline, top processes), *Open Activity Monitor*, `--probe`
  verification mode. Numbers validated against `vm_stat` / `sysctl`.

## Roadmap ideas

- [ ] Launch-at-login toggle (SMAppService) inside the popover
- [ ] CPU + swap-activity mini graphs in the menu bar (option-click to cycle)
- [ ] Notification when pressure hits critical, with top offender name
- [ ] Per-app memory rollup (group Chrome/Electron helpers by app)
- [ ] Configurable sample interval & menu-bar width

## License

Apache License 2.0. See [LICENSE](LICENSE).
