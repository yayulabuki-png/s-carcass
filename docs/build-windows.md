# Windows x64 build and cache

The fork's hosted Windows build is defined in
`.github/workflows/hosted-windows-x64-build.yml`.

## Toolchain

The workflow uses the MSYS2 **UCRT64** environment and MinGW-w64. The build
checks out the commit that triggered the workflow, including its submodules;
it does not pin a separate source revision.

## Reusing build inputs

Two independent caches are enabled:

- **MSYS2 package cache**: `msys2/setup-msys2` caches downloaded packages so
  the toolchain and build dependencies do not need to be fetched on every run.
- **Compiler cache**: `ccache` wraps both C and C++ compiler invocations.
  The cache is restored by the Windows runner and UCRT64 toolchain key, with
  a toolchain-specific restore prefix for later commits. Compiler identity is
  checked by content.

CMake uses Ninja and a Release configuration. The compiler launchers are set
to `ccache`, so unchanged translation units can reuse prior results while
changed files are rebuilt normally.

## Avoiding unnecessary builds

The workflow watches build inputs (`CMakeLists.txt`, `.gitmodules`,
`cmake/**`, `src/**`, `thirdparty/**`) and the workflow definition.
Documentation-only changes do not start a Windows build. Changes to build
scripts, source, submodules, or the workflow itself still do.

Runs for the same branch/ref cancel older in-progress runs to avoid wasting
hosted-runner time after a newer commit is pushed.

## Outputs and scope

The hosted build collects the Standalone GUI (`scgui.exe`), command-line
runner (`scemu-cli.exe`), and CLAP plugin (`scemu.clap`) when those targets
are enabled. Artifacts are retained for 14 days.

This job uses `BUILD_TESTING=OFF`, matching the existing project's Windows
build path and avoiding the addition of redundant tests. A green result means
the configured Windows targets compiled and the artifacts were collected; it
does not claim runtime ROM boot, MIDI, LCD, audio, or panel-function
equivalence. Those require model-specific runtime verification with the
corresponding user-supplied ROM sets.
