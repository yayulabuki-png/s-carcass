# Repository instructions for AI coding agents

## Platform scope

The supported application target is **Windows x64 only**. Do not add Linux, macOS or WebAssembly product build jobs, release artifacts or platform-specific dependencies. The Ubuntu PR change-detector job is an allowed CI helper only; it must never become an application build or test job. Keep all application compilation and deliverables on Windows x64.


Before changing code, inspect the relevant existing implementation and keep
changes scoped to the user's active request. Do not substitute status reports
for repository changes.

## Mandatory build/cache procedure

For every task that touches CMake, source compilation, third-party
dependencies, build scripts, compiler flags or CI, read
[`docs/cache-policy.md`](docs/cache-policy.md) first and follow it. Also read
[`docs/build-windows.md`](docs/build-windows.md) for Windows build changes.
Keep dependency versions pinned and preserve the MSYS2, ccache and CMake
FetchContent cache layers. Do not cache generated build trees or user ROMs.

Docs-only changes should not trigger compile workflows. UI/editor-only source
changes should not cause unrelated emulation-core recompilation; inspect the
CMake dependency graph before widening target dependencies.

## Plugin and UI invariants

- Standalone and plugin editors use the same editor sources and shared host
  behavior. Do not fork or visually approximate one UI for a plugin format.
- The Standalone main editor window is fixed at 1280x540 logical pixels. UI
  content that exceeds the viewport scrolls vertically; keep the scrollbar
  integrated with the editor theme. The VST3 editor must remain host-resizable
  (both width and height) and must not inherit Standalone's fixed-size
  constraint. Auxiliary windows and headless render/snapshot paths may retain
  their own dimensions.
- On Windows, the interactive `scgui` target uses the GUI subsystem and must
  not open a console window. Keep `scemu-cli` as a console application.
- Keep the existing CLAP processing implementation as the single source of
  truth for synthesis, resampling, machine state, MIDI and SysEx. Build it as
  the shared position-independent `scemu_clap_impl` object-library target and
  include that exact object in the standalone CLAP module and the self-contained
  VST3 module. VST3 must use the pinned
  clap-wrapper's `STATICALLY_LINKED_CLAP_ENTRY=1` path and must never search
  for, load, or require a separately installed `scemu.clap`. On Windows,
  statically link non-system dependencies (including MinGW thread/runtime and
  zlib) so the VST3 has no companion application DLL requirements. The
  standalone CLAP binary remains optional for users of CLAP hosts.
- Preserve MIDI event sample offsets, MIDI 1.0 channel messages, SysEx payloads,
  output MIDI and all model-specific MIDI ports. In VST3, each model-defined
  CLAP note port must map to its corresponding VST3 event bus; preserve bus
  indices for NoteOn/Off, poly pressure, SysEx, CC, program change and MIDI OUT.
  Review `patches/clap-wrapper-vst3-midi-bus.patch` whenever updating the pinned
  wrapper; never reintroduce port-0-only routing. Avoid allocations, locks,
  file I/O and blocking work on the audio processing callback.

## Verification discipline

Do not claim runtime or audio equivalence from a compile-only CI result. Report
which target compiled, cache metrics, artifacts produced and which host/runtime
checks remain outstanding. Do not merge a pull request unless the user directs
it and the required checks are complete.
