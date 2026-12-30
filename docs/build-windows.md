# Windows x64 build and cache

This fork supports **Windows x64 only** for the player, CLI and audio plugins. Linux, macOS and WebAssembly builds are not provided. The hosted Windows build is defined in
`.github/workflows/hosted-windows-x64-build.yml`.

## Toolchain

The workflow uses the MSYS2 **UCRT64** environment and MinGW-w64. The build
checks out the commit that triggered the workflow, including its submodules;
it does not pin a separate source revision.

## Reusing build inputs

Three independent cache layers are enabled:

- **MSYS2 package cache**: `msys2/setup-msys2` caches downloaded packages so
  the toolchain and build dependencies do not need to be fetched on every run.
- **Compiler cache**: `ccache` wraps both C and C++ compiler invocations, with a
  2 GiB limit, compression, repository-relative paths and content-based compiler identity.
- **CMake dependency cache**: `build/_deps` is cached separately using a key
  derived from `CMakeLists.txt`, `cmake/**` and `patches/**`. It retains pinned FetchContent checkouts such as
  the VST3 SDK and CLAP wrapper, so a later workflow does not need to clone them again.
  The cache is restored by the Windows runner and UCRT64 toolchain key, with
  a toolchain-specific restore prefix for later commits. Compiler identity is
  checked by content.

CMake uses Ninja and a Release configuration. The compiler launchers are set
to `ccache`, so unchanged translation units can reuse prior results while
changed files are rebuilt normally.

## Avoiding unnecessary builds

Pushes to the maintained branches are filtered to build inputs
(`CMakeLists.txt`, `.gitmodules`, `cmake/**`, `patches/**`, `src/**`,
`thirdparty/**`) and the workflow definition. For pull requests, GitHub's
built-in path filter evaluates the entire three-dot PR diff, so it would
rebuild on a docs-only commit whenever the PR already contains code changes.
A lightweight Ubuntu detector is retained solely as a low-cost CI helper for
PR change detection. It does not configure, compile or test the application on
Linux and is not Linux build support. The detector fingerprints the tracked
build-input tree (`CMakeLists.txt`, `.gitmodules`, `cmake/**`, `patches/**`,
`src/**`, `thirdparty/**` and `.github/workflows/**`) and combines that
fingerprint with the PR base SHA. A small PR-local Actions-cache marker stores
the most recently detected fingerprint, base SHA and head SHA. The marker is
saved by the Ubuntu detector before the Windows job starts; it is a request
fingerprint, not a record that a build succeeded. If no marker exists, the
detector falls back to the base-to-head diff and errs on the side of building.
Both marker cache operations run in the same Ubuntu environment, so no
cross-OS archive is required. The Windows compiler and dependency caches
remain Windows/UCRT64-specific.

Detection is serialized per PR without cancellation. Once it completes, the
Windows build job alone owns the `windows-x64` concurrency group. A docs-only
PR update has the same build-input fingerprint and skips that job, so it
cannot cancel an in-progress compile. A new build-input change or changed base
SHA starts a new Windows job and may cancel an older build. An unrelated docs
update does not automatically retry a failed source build.

## Outputs and scope

The hosted build collects the Standalone GUI (`scgui.exe`), command-line
runner (`scemu-cli.exe`), CLAP instrument (`scemu.clap`) and VST3 instrument
(`carcass.vst3`) when those targets are enabled. On Windows, `scgui.exe` is linked
as a GUI-subsystem application so launching it does not create a console window;
`scemu-cli.exe` intentionally remains a console application. CI inspects the
built PE headers and fails if the GUI target is not subsystem 2 or the CLI target
is not subsystem 3. The VST3 target statically embeds the shared CLAP implementation
and entry point, statically links MinGW thread/runtime and zlib dependencies,
and imports only Windows system DLLs; **installing `carcass.vst3` alone is
sufficient**. The separate `scemu.clap` file is only for CLAP hosts. Artifacts are retained for 14 days.

This job uses `BUILD_TESTING=OFF`, matching the existing project's Windows
build path and avoiding the addition of redundant tests. A green result means
the configured Windows targets compiled and the artifacts were collected; it
does not claim runtime ROM boot, MIDI, LCD, audio, or panel-function
equivalence. Those require model-specific runtime verification with the
corresponding user-supplied ROM sets.


See [cache-policy.md](cache-policy.md) for the mandatory cache rules and the
instructions AI coding agents must follow before changing build or dependency
configuration. The source of truth is that policy; update it together with CI
and this guide whenever cache behavior changes.

The CLAP-to-VST3 wrapper's multi-port MIDI routing correction is reviewed in `patches/clap-wrapper-vst3-midi-bus.patch` and applied with exact, checked source replacements by `cmake/apply_clap_wrapper_midi_patch.cmake`. Changes to the review patch or CMake applier invalidate the dependency-source cache key and trigger the Windows workflow.
