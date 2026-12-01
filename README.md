# Undertale macOS ARM64 patch

Run the 2015 Steam build of **Undertale** natively on modern Apple Silicon Macs, where the original binary crashes on launch.

Tested on macOS 26 (ARM64 VM, no GPU, software OpenGL renderer, Rosetta 2) with ~4 hours of instrumented playtesting up to Toriel's house. Full playtest report with screenshots in [docs/PLAYTEST_REPORT.md](docs/PLAYTEST_REPORT.md).

## Quick start

Download the single-file patch and run it:

```sh
curl -LO https://raw.githubusercontent.com/cmdr-chara/undertale-macos-arm64-patch/determination/undertale-macos-patch.sh
bash undertale-macos-patch.sh
```

Then:

1. **Disable the Steam Overlay** for Undertale (Steam → game Properties → uncheck "Enable the Steam Overlay while in-game") — it corrupts rendering under Rosetta
2. Launch the game normally from Steam
3. If no window appears within ~10 seconds, just relaunch — about 1 boot in 5 dies in the first seconds (documented flaky boot)

**Requirements:** Xcode Command Line Tools (`clang`), Rosetta 2 (`softwareupdate --install-rosetta --agree-to-license`). Optional: [UndertaleModTool CLI](https://github.com/UnderminersTeam/UndertaleModTool) for the audio neuter step — only needed on machines without a working audio device (VMs); on real hardware use `--no-audio-neuter` or just skip it.

To restore the original game at any time: Steam → verify integrity of game files.

## Why the game is broken

The 2015 binary is a fat i386+x86_64 executable with a GameMaker Studio 1.4 runner that:

1. **Crashes immediately** (`strstr(NULL, ...)` → segfault): it requests an *accelerated* OpenGL pixel format, which doesn't exist on systems without a compatible GPU. The GL context comes back NULL and the code never checks.
2. **Freezes on the intro** on machines with no audio device: audio errors abort game events.
3. Has further trouble with the Steam overlay and App Nap under Rosetta.

## What the patch does

1. **Thins the binary** to pure x86_64 (`lipo`) — Rosetta handles the fat binary incorrectly
2. **Builds and loads `libglfix.dylib`** (source in `src/libglfix.m`) — an Objective-C shim that swizzles `NSOpenGLPixelFormat initWithAttributes:` and drops `NSOpenGLPFAAccelerated`, so the GL context is created with whatever renderer is available. Loaded through a tiny launcher wrapper that sets `DYLD_INSERT_LIBRARIES` — no mach-o surgery
3. **Writes `steam_appid.txt`** — allows direct launch without the Steam restart loop
4. **Neuters the audio** via UndertaleModTool (`utmt/neuter_audio.csx`): `caster_*`/`snd_*` become no-ops. Needed only on audio-less machines
5. **Re-signs the app** adhoc and disables App Nap

The shim optionally also provides file-based input injection (`/tmp/utinput`) used by the automation tooling in `tools/` — useful for scripted playtesting.

## Playtest findings

- **Playable**: intro, title, menus, battles, puzzles, savepoints — all tested gameplay is vanilla-faithful, zero game-logic bugs found in ~4 hours
- **~19% of boots die in the first ~8 seconds** (SIGSEGV in the translated runner): relaunch until it starts
- **Intermittent corrupted rendering** (dense horizontal/vertical stripes) on some boots — an artifact of the software GL renderer, also solved by relaunching; may not exist at all on real GPU hardware
- Mid-game deaths with clean exit were only observed during automated input injection — likely an automation artifact, never occurred in 17+ minutes of idle or on boot
- Progression verified up to Toriel's house (rooms 1-34) with authentic working saves

Full classification of bugs, false positives and evidence: [docs/PLAYTEST_REPORT.md](docs/PLAYTEST_REPORT.md).

## Repository layout

| Path | What |
|---|---|
| `undertale-macos-patch.sh` | **single-file patch** — everything embedded, the recommended way |
| `apply_patch.sh` | same logic in modular form, uses the files below |
| `src/libglfix.m` | GL/input shim source |
| `utmt/neuter_audio.csx` | UndertaleModTool audio-neuter script |
| `tools/` | playtest automation helpers (keypost.c, utkey, uttitle) |
| `docs/` | full playtest report + evidence screenshots |

## Troubleshooting

- **The process is named `Mac_Runner.bin`** after patching (the wrapper renames it) — adjust automation accordingly
- **No window after ~10s**: flaky boot, relaunch
- **Striped/garbled screen**: corrupted boot, relaunch
- **Frozen intro**: audio not neutered and no audio device present — apply the UTMT neuter
- **Nothing works**: verify game integrity in Steam and re-apply the patch

## Notes

- The patch neither includes nor distributes any part of the game: it operates on your own Steam installation. You must own Undertale on Steam.
- The input-injection portion of the shim uses addresses specific to this runner build (Mac_Runner, 10,675,312 bytes); the GL part is generic.
- Tested on the current Steam build (December 2025). Not affiliated with Toby Fox.
