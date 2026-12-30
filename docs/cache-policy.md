# Build and development cache policy (mandatory)

This document is the source of truth for build caching and dependency reuse in
this repository. The supported application build target is Windows x64 only;
Linux and macOS are not product build targets for this fork. A small Ubuntu CI
detector is intentionally retained only for PR change detection, not for
compiling or testing the application. **Before changing CMake, dependencies, compiler flags, build
scripts, CI workflows, or cache keys, read this file first.** AI coding agents
must follow it in every development session; do not assume cache behavior from
memory or reintroduce an uncached build path.

## Goals

1. Reuse compiler outputs for unchanged translation units.
2. Reuse downloaded toolchain packages and pinned third-party source trees.
3. Keep incremental builds incremental: a UI-only source edit must not
   intentionally invalidate the emulator engine, and a docs-only edit must not
   start a compile job.
4. Keep dependency versions and cache invalidation deterministic.
5. Never trade correctness for a cache hit. A cache is disposable acceleration,
   not a source of truth.

## What is cached

The hosted Windows x64 workflow
(`.github/workflows/hosted-windows-x64-build.yml`) maintains three cache
layers:

| Layer | Location/provider | Key and invalidation | Purpose |
|---|---|---|---|
| MSYS2 packages | `msys2/setup-msys2` package cache | setup-msys2's package/environment cache | Avoid downloading UCRT64 compiler, CMake, Ninja and ccache packages on each run |
| Compiler results | `.ccache` | `Windows-ucrt64-ccache-${{ github.sha }}` with the toolchain-specific restore prefix; compiler identity is checked by content | Reuse C/C++ object compilation across commits |
| CMake dependency sources | `build/_deps` | `Windows-ucrt64-cmake-deps-${{ hashFiles('CMakeLists.txt', 'cmake/**', 'patches/**') }}` with a matching restore prefix | Reuse FetchContent source checkouts, including the pinned VST3 SDK and CLAP wrapper |

The compiler cache uses a 2 GiB maximum, compression, repository-relative
base paths and content-based compiler checks. Both C and C++ compilers must
continue to use CMake's compiler launchers (`ccache`).

The CMake dependency cache is separate from compiler outputs. If dependency
declarations, versions, patches or source-layout assumptions change, update
the CMake file and verify that the cache key invalidates or restores only
compatible source trees. Prefer immutable commit IDs or fixed release tags.
Do not follow floating `main` or `master` refs for build-critical dependencies.

## What is deliberately not cached

Do not restore an entire generated `build/` directory as a CI cache. CMake
build trees contain machine-specific paths, generated build-system metadata,
toolchain state and compiler configuration. Restore source dependencies and
compiler results instead, then configure a fresh Ninja build tree. Local
developers should keep their normal build directory and use Ninja's native
incremental dependency graph.

Never cache ROM dumps, user profiles, user-generated disk images, plugin state,
or other personal/large user data. Never add copyrighted firmware or ROM
images to CI caches or artifacts.

## Incremental-build rules

- Keep the emulation core, host, editor, standalone frontend and plugin
  frontend in separate targets where the dependency graph permits it. Keep the
  CLAP implementation in its own position-independent object-library target
  so CLAP and the self-contained VST3 can include the same compiled object
  without building duplicate engine/editor objects.
- A JavaScript/CSS/editor asset change should regenerate the editor bundle and
  relink the editor consumers, not force unrelated CPU/chip source files to
  recompile.
- A change limited to docs must not start the Windows compile job. Push events
  retain path filters. PR path filters are not sufficient because GitHub
  evaluates them against the full three-dot PR diff, so the Ubuntu detector
  hashes the exact tracked build-input tree instead of comparing only with the
  last successful build. The fingerprint covers `CMakeLists.txt`,
  `.gitmodules`, `cmake/**`, `patches/**`, `src/**`, `thirdparty/**` and
  `.github/workflows/**`, plus the PR base SHA.
- The detector is serialized per PR with `cancel-in-progress: false`. It
  restores the latest PR-local request marker; if the build-input fingerprint
  and base SHA are unchanged, it skips the Windows job even when the most
  recent source-changing commit is still compiling. If the marker is absent,
  it falls back to the base-to-head diff and errs on the side of building.
- The detector writes the current fingerprint, base SHA and head SHA to a
  newline-terminated ASCII marker and saves it before the Windows job starts.
  This marker records the latest detected source tree, **not a successful
  build**. That distinction is deliberate: a docs-only follow-up must not
  re-queue or cancel the same source build merely because that build has not
  finished yet. A new source/build-input change or a changed PR base triggers
  a new Windows build. A docs-only change does not automatically retry a
  previously failed build.
- Both marker restore and save run in the Ubuntu detector, so the marker does
  not require cross-OS archive sharing. Compiler and dependency caches remain
  strictly Windows/UCRT64-specific. The marker key is scoped to the PR number,
  head SHA and base SHA; its restore prefix is scoped to the PR number.
- The Windows build job alone owns the `windows-x64` concurrency group with
  `cancel-in-progress: true`. It can cancel an older Windows build only after
  the serialized detector has identified a changed build-input fingerprint.
  A docs-only detector result skips that job and therefore cannot cancel an
  in-progress source build.
- CMake, source, submodule, dependency declaration and workflow changes must
  trigger CI. Keep generated bundles dependent on the exact source files and
  bundle script that produce them; do not add broad dependencies that force
  regeneration.
- Prefer Ninja and `cmake --build build --parallel` for local incremental
  iteration. Reconfigure only when build configuration or dependency inputs
  change.

## Adding or changing a dependency

Before adding a third-party dependency:

1. Check whether an existing submodule or installed target already supplies
   the required capability.
2. Check the dependency's license and supported Windows toolchain.
3. Pin an immutable revision or release tag.
4. Minimize fetched components. For the VST3 wrapper, fetch only the VST3 SDK
   source submodules the wrapper compiles; do not fetch examples, VSTGUI,
   tutorials or documentation unless a feature actually needs them. Keep
   wrapper-specific fixes as small, reviewed patches under `patches/`. Apply
   them through an idempotent CMake source-transform helper with exact,
   uniqueness-checked anchors; reset only the patched upstream files from the
   pinned Git checkout when a cached source tree has stale edits, and fail
   loudly if any expected upstream anchor changes.
5. Put FetchContent/CPM source checkouts under `build/_deps` (or the
   repository's configured dependency cache root).
6. Add/adjust the hosted dependency-cache key when CMake dependency inputs
   change.
7. Document any special SDK environment variables and packaging constraints.
8. Run a clean configure/build once after changing dependency resolution, then
   verify a second run restores dependencies and reports compiler cache hits.

Do not commit generated dependency trees or compiler caches.

The VST3 adapter patch at `patches/clap-wrapper-vst3-midi-bus.patch` documents
per-model MIDI input/output bus routing and per-bus controller mapping in the
pinned clap-wrapper release. The VST3 build must select the wrapper's
`STATICALLY_LINKED_CLAP_ENTRY=1` mode and add the `scemu_clap_impl` object
target directly to the VST3 module. This thick-wrapper path embeds the CLAP
entry and engine code in the single `.vst3` file; an external `scemu.clap`
must never be needed at runtime. On Windows, prefer static zlib through
`ZLIB_USE_STATIC_LIBS` and link MinGW runtime/thread dependencies statically
for the VST3 target. Validate its PE import table to ensure no application-
specific or MinGW runtime DLLs remain. The authoritative applier is
`cmake/apply_clap_wrapper_midi_patch.cmake`: it applies exact checked source
replacements after CMake restores only the five touched files from the pinned
Git checkout. Keep the review patch and applier in sync, keep the operation
idempotent, update the `cmake/**` and `patches/**` cache-key inputs whenever either changes,
and never silently skip a failed source-anchor check.

## CI validation and cache measurement

The hosted Windows job uses MSYS2 UCRT64, MinGW-w64, CMake, Ninja and Release
configuration. It reports `ccache --show-stats` after the build. Evaluate
actual hits/misses from those logs; the mere presence of an actions/cache step
is not evidence that the compiler cache is effective.

The latest verified Windows x64 build is **Run #129** (PR head
`1449563f8113535ade6adc38a03cb1a9edb55f90`). All three build caches were
restored before the Release configure: ccache and the pinned CMake dependency
source tree through their toolchain restore keys, and the MSYS2 package cache
through its package cache. The successful job completed all 335 Ninja build
steps for the Standalone GUI, CLI, CLAP plugin and self-contained single-file
VST3 module, checked the Windows PE subsystem IDs (`scgui.exe` = GUI 2;
`scemu-cli.exe` = console 3), and verified the VST3's embedded
`clap_entry` and system-only runtime imports. The compiler cache reported
**11,222 hits from 11,598 cacheable calls (96.76%; 376 misses; 100%
cacheable)** after the build, with a cache size of 0.2 / 2.0 GiB (9.58%).
The four-file artifact is 82,912,525 bytes and GitHub reports SHA-256
`49147a0a536c35830061c9f4faa156cb0f4b0a04835d8f9eb9b1039524bb7706`.
The downloaded ZIP passed its integrity check and contains exactly
`scgui.exe` (36,082,265 bytes), `scemu-cli.exe` (34,836,049 bytes),
`scemu.clap` (36,203,376 bytes) and `carcass.vst3` (39,905,438 bytes).
No ROM images or ROM-derived data are present in this artifact.
[Run #129](https://github.com/yayulabuki-png/s-carcass/actions/runs/52497066456)
· [Run #129 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52497066456/artifacts/18134681515).

Run #129 validates the Windows x64-only CMake guard, native Windows PUGL and
file-dialog configuration, the four application/plugin outputs, PE subsystem
checks and self-contained VST3 imports. It restored the prior compiler,
dependency-source and MSYS2 package caches, then saved the updated caches and
successful PR build marker only after all build, verification and artifact
steps passed. The measured cache figures describe this completed build; they
are not a promised future hit rate.

The workflow currently keeps `BUILD_TESTING=OFF` to match the existing
Windows build configuration and avoid adding redundant tests. A successful
build proves compilation and artifact collection only; it does not prove ROM
boot, live MIDI interoperability, GUI behavior in every host, audio
equivalence or hardware-faithful behavior.

## Required instructions for AI coding agents

At the start of any task affecting the build or dependencies:

1. Read `AGENTS.md` and this policy.
2. Inspect the current workflow and CMake cache variables before editing.
3. Preserve existing cache layers unless there is measured evidence that a
   replacement is better.
4. Keep cache paths, cache keys, pinned versions and invalidation rules in sync
   across CMake, CI and documentation.
5. After edits, inspect the workflow logs for cache restore/save and ccache
   hit/miss statistics. Do not report a cache win without measured evidence.
6. Report any uncached dependency, cold build, or unavailable runtime check
   explicitly.

When changing a third-party patch or its CMake applier, update both cache-key
inputs, re-check the replacements against the pinned upstream source, and
verify clean and cache-restored configure paths. If this policy changes, update the CI configuration and the build guide
in the same change. This policy takes precedence over ad-hoc cache advice in old
commit messages.


The latest verified Windows x64 build is **Run #135** (PR head
`5da49524873e80ae700d17d6b953352e1b80243c`). The MSYS2 UCRT64 package,
compiler and pinned CMake dependency caches were restored before configuration.
All **335 Ninja build steps** completed, including the Standalone GUI, CLI,
CLAP module and self-contained VST3. The Windows PE checks reported
`scgui.exe` subsystem 2 (GUI) and `scemu-cli.exe` subsystem 3 (console);
the VST3 check confirmed its embedded `clap_entry` and system-only imports.
The compiler cache reported **11,820 hits from 12,198 cacheable calls
(96.90%; 378 misses; 100% cacheable)** after the build, at 0.2 / 2.0 GiB
(9.58%).

The four-file ZIP is **82,912,913 bytes** with SHA-256
`6aeaa1e342e06d7a5446c3ea758f93c868e32ea67d9ff5491512b7f84b8a6e34`.
Its downloaded copy passed ZIP integrity verification and contains exactly
`scgui.exe` (36,082,872 bytes), `scemu-cli.exe` (34,836,656 bytes),
`scemu.clap` (36,203,471 bytes) and `carcass.vst3` (39,906,557 bytes).
No ROM images or ROM-derived data are included.
[Run #135](https://github.com/yayulabuki-png/s-carcass/actions/runs/52506329161)
· [Run #135 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52506329161/artifacts/18138856761).


## Latest verified Windows x64 build — Run #137
- Run #137 built the Sound Canvas display-shift fix at PR head
  `1a07a11922582f59765493b0c2033fdb5363de76`. All **335 Ninja tasks**
  completed. Windows PE checks confirmed `scgui.exe` subsystem 2 (GUI) and
  `scemu-cli.exe` subsystem 3 (console); the self-contained VST3 check
  confirmed its embedded `clap_entry` and system-only imports.
- The MSYS2 package cache, pinned CMake dependency cache and compiler cache
  were restored. ccache finished at **12,119 hits from 12,498 cacheable calls
  (96.97%; 379 misses; 100% cacheable)**, using 0.2 / 2.0 GiB (9.58%).
- Artifact: **82,913,508 bytes**, SHA-256
  `b566bfbff2ddbc8827d381ca0afbcbee01acc9202349086f3f680bb02cb32061`.
  The upload contains exactly four deliverables:
  `scgui.exe` (36,083,384 bytes), `scemu-cli.exe` (34,837,168 bytes),
  `scemu.clap` (36,203,983 bytes), and `carcass.vst3` (39,906,557 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #137](https://github.com/yayulabuki-png/s-carcass/actions/runs/52507953263)
  · [Run #137 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52507953263/artifacts/18138043546).


## Latest verified Windows x64 build — Run #140
- Run #140 built the JV-2080 keyboard-map fix at PR head
  `9ccd49b6384528706b1eedde17a666ad16bcf96f`. All **335 Ninja build tasks**
  completed. The Windows PE checks confirmed `scgui.exe` subsystem 2 (GUI)
  and `scemu-cli.exe` subsystem 3 (console); the VST3 check confirmed the
  embedded `clap_entry` and system-only imports.
- The compiler cache, pinned CMake dependency cache and MSYS2 package cache
  were restored. The compiler cache ended at **12,418 hits from 12,798
  cacheable calls (97.03%; 380 misses; 100% cacheable)**, using 0.2 / 2.0 GiB
  (10.26%).
- Artifact: **82,913,887 bytes**, SHA-256
  `1752a0d13ffc3b21da532f6548be485da25ba75ffb6b380ae89ac7fe13e48138`.
  It contains exactly `carcass.vst3` (39,906,557 bytes),
  `scemu-cli.exe` (34,837,680 bytes), `scemu.clap` (36,204,495 bytes)
  and `scgui.exe` (36,083,896 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #140](https://github.com/yayulabuki-png/s-carcass/actions/runs/52510344260)
  · [Run #140 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52510344260/artifacts/18140836329).

## Verified Windows x64 build — Run #148 (superseded by Run #153)
- Run #148 built the SED1335 cursor/screen-block flash timing and save-state compatibility changes at PR head
  `36cef2c22f71a3e5cdb2f2d0ec6c01a987217998`. All **335 Ninja tasks** completed.
  Windows PE checks confirmed `scgui.exe` subsystem 2 (GUI) and
  `scemu-cli.exe` subsystem 3 (console); the VST3 check confirmed its embedded
  `clap_entry` and system-only imports.
- The compiler cache, pinned CMake dependency cache and MSYS2 package cache
  were restored. ccache finished at **13,010 hits from 13,698 cacheable calls
  (94.98%; 688 misses; 100% cacheable)**, using 0.2 / 2.0 GiB (10.69%).
- Artifact: **82,914,925 bytes**, SHA-256
  `120455f92af652d62866488ddcf51ae1593f3996b788c87b8ea5729f7d599dab`.
  It contains exactly `carcass.vst3` (39,901,284 bytes),
  `scemu-cli.exe` (34,831,868 bytes), `scemu.clap` (36,200,336 bytes)
  and `scgui.exe` (36,077,707 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #148](https://github.com/yayulabuki-png/s-carcass/actions/runs/52516620407)
  · [Run #148 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52516620407/artifacts/18141009570).


## Verified Windows x64 build — Run #153 (superseded by Run #159)
- Run #153 built the JV-1080/XV-3080 HD44780 character-LCD blink timing and redraw-invalidation changes at PR head
  `3c073b0614dd2a57052a4eabd8a6043ebd364fdf`. All **335 Ninja tasks** completed.
  Windows PE checks confirmed `scgui.exe` subsystem 2 (GUI) and
  `scemu-cli.exe` subsystem 3 (console); the self-contained VST3 check
  confirmed its embedded `clap_entry` and system-only imports.
- The compiler cache, pinned CMake dependency cache and MSYS2 package cache
  were restored. ccache finished at **13,308 hits from 13,998 cacheable calls
  (95.07%; 690 misses; 100% cacheable)**, using 0.2 / 2.0 GiB (10.69%).
- Artifact: **82,914,882 bytes**, SHA-256
  `a7d081bbe7339d5b8adcd14e9fe63efef4c3b40f607e4ba82818583e9717062c`.
  It contains exactly `carcass.vst3` (39,900,772 bytes),
  `scemu-cli.exe` (34,831,868 bytes), `scemu.clap` (36,200,336 bytes)
  and `scgui.exe` (36,077,707 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #153](https://github.com/yayulabuki-png/s-carcass/actions/runs/52519554363)
  · [Run #153 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52519554363/artifacts/18143657316).


## Verified Windows x64 build — Run #159 (superseded by Run #169)
- Run #159 built the per-module character LCD Clear/Home timing change at PR head
  `efe58c7a5a7267ed6da78f53fd4a505d285a7ef0`. All **335 Ninja tasks** completed.
  Windows PE checks confirmed `scgui.exe` subsystem 2 (GUI) and
  `scemu-cli.exe` subsystem 3 (console); the self-contained VST3 check
  confirmed its embedded `clap_entry` and system-only imports.
- The compiler cache, pinned CMake dependency cache and MSYS2 package cache
  were restored. ccache finished at **13,890 hits from 14,598 cacheable calls
  (95.15%; 708 misses; 100% cacheable)**, using 0.2 / 2.0 GiB (10.71%).
- Artifact: **82,915,762 bytes**, SHA-256
  `c39c118fdf4ad14b7bb224408874293ab18d2b194db042dc7085ad377c1043a6`.
  It contains exactly `carcass.vst3` (39,901,285 bytes),
  `scemu-cli.exe` (34,831,869 bytes), `scemu.clap` (36,200,337 bytes)
  and `scgui.exe` (36,077,708 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #159](https://github.com/yayulabuki-png/s-carcass/actions/runs/52523214962)
  · [Run #159 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52523214962/artifacts/18144867859).


## Latest verified Windows x64 build — Run #169

- Run #169 built the XV-3080 L4052B1J000 display-renderer updates at PR head
  `df6eb2f9d8103588365caf962343afae8ef1dd6d`: model-specific blank CGROM
  codes `0x80–0x9F`, plus anisotropic dot/pitch scaling from the module
  specification. All **335 Ninja tasks** completed.
- Windows PE checks confirmed `scgui.exe` subsystem 2 (GUI) and
  `scemu-cli.exe` subsystem 3 (console). The self-contained VST3 check
  confirmed its embedded `clap_entry` and system-only imports.
- The ccache, pinned CMake dependency source, and MSYS2 package caches were
  all restored. Final ccache statistics were **14,785 hits from 15,498
  cacheable calls (95.40%; 713 misses; 100% cacheable)**, using 0.2 / 2.0 GiB
  (10.72%).
- Artifact: **82,918,977 bytes**, SHA-256
  `1397ac323f1eea42f226994bbe6129285c8f79c9bbe4f2a9115abaa29bc11c8f`.
  It contains exactly `carcass.vst3` (39,902,309 bytes),
  `scemu-cli.exe` (34,832,893 bytes), `scemu.clap` (36,201,873 bytes),
  and `scgui.exe` (36,078,220 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #169](https://github.com/yayulabuki-png/s-carcass/actions/runs/52532472965)
  · [Run #169 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52532472965/artifacts/18148503582).

## Latest verified Windows x64 build — Run #196

- Run #196 built PR head `6705a12bd81f0a0f0aee66f0e58c276e1d2f3be6`.
  All **335 Ninja tasks** completed. The new Node 22 editor syntax gate
  parsed all **147 JavaScript modules** successfully before the Windows build.
- Windows PE checks confirmed `scgui.exe` subsystem 2 (GUI) and
  `scemu-cli.exe` subsystem 3 (console). The self-contained VST3 check
  confirmed the embedded `clap_entry` and system-only imports.
- The compiler cache, pinned CMake dependency cache and MSYS2 package cache
  were restored. Final ccache statistics were **16,580 hits from 17,298
  cacheable calls (95.85%; 718 misses; 100% cacheable)**, using 0.3 / 2.0 GiB
  (12.77%).
- Artifact: **82,925,835 bytes**, SHA-256
  `c83751a2ae6aa9ba4deef370b4b397a405b68080385d4c93b1c2e8a216c74a4b`.
  The downloaded ZIP passed integrity verification (`testzip() == None`)
  and contains exactly four files:
  `carcass.vst3` (39,904,633 bytes), `scemu.clap` (36,204,197 bytes),
  `scemu-cli.exe` (34,835,217 bytes), and `scgui.exe` (36,081,056 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #196](https://github.com/yayulabuki-png/s-carcass/actions/runs/52554304427)
  · [Run #196 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52554304427/artifacts/18158362319).

## Latest verified Windows x64 build — Run #201

- Run #201 built PR head `6b8ee959f9b39998b63b4f6c77a3a2e2ef3dfa8c`.
  The Node.js 22 gate parsed all **147 editor JavaScript modules**. The
  Windows UCRT64 Release build completed all **335 Ninja tasks** for the
  Standalone GUI, CLI, CLAP plugin and self-contained VST3.
- Windows PE checks confirmed `scgui.exe` subsystem 2 (GUI) and
  `scemu-cli.exe` subsystem 3 (console). The VST3 check confirmed the
  embedded `clap_entry` and system-only runtime imports.
- The compiler, pinned CMake dependency-source and MSYS2 package caches were
  restored. Final ccache statistics were **16,879 hits from 17,598
  cacheable calls (95.91%; 719 misses; 100% cacheable)**, using 0.3 / 2.0 GiB
  (13.45%).
- Artifact: **82,926,728 bytes**, SHA-256
  `5d2f3b62f79a9eaf4d263a0679360887cf1e04374f491d6cdccc90dda5cf4762`.
  The downloaded ZIP passed integrity verification (`testzip() == None`)
  and its SHA-256 matched the GitHub artifact digest. It contains exactly
  `carcass.vst3` (39,905,145 bytes), `scemu-cli.exe` (34,835,729 bytes),
  `scemu.clap` (36,204,709 bytes) and `scgui.exe` (36,081,056 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #201](https://github.com/yayulabuki-png/s-carcass/actions/runs/52596695094)
  · [Run #201 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52596695094/artifacts/18177790308).

## Latest verified Windows x64 build — Run #203

- Run #203 built PR head `d00f25db43e883689c58db7b00c0dac8f0d1e1be`,
  including physical-key identity for keyboard shortcut resolution and
  press/release tracking. The Node.js 22 gate parsed all **147 editor
  JavaScript modules**. The Windows UCRT64 Release build completed all
  **335 Ninja tasks** for the Standalone GUI, CLI, CLAP plugin and
  self-contained VST3.
- The MSYS2 package, compiler and pinned CMake dependency-source caches were
  restored before configuration. Windows PE checks confirmed
  `scgui.exe` subsystem 2 (GUI) and `scemu-cli.exe` subsystem 3 (console).
  The VST3 check confirmed the embedded `clap_entry` and system-only runtime
  imports.
- Final ccache statistics were **17,178 hits from 17,898 cacheable calls
  (95.98%; 720 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (14.13%).
- Artifact: **82,926,804 bytes**, SHA-256
  `1184b6b779786c784a4b38397f79f01c8176b7f2e8d0bfb561d9e52aacabba8a`.
  The downloaded ZIP passed integrity verification (`testzip() == None`)
  and its SHA-256 matched GitHub's artifact digest. It contains exactly
  `carcass.vst3` (39,905,145 bytes), `scemu-cli.exe` (34,835,729 bytes),
  `scemu.clap` (36,204,709 bytes) and `scgui.exe` (36,081,056 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #203](https://github.com/yayulabuki-png/s-carcass/actions/runs/52616280702)
  · [Run #203 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52616280702/artifacts/18184133350).

## Latest verified Windows x64 build — Run #208

- Run #208 built PR head `14026798ccd5d8f328dd994f962d326126ac06d3`.
  The Node.js 22 gate parsed all **147 editor JavaScript modules**. The
  Windows UCRT64 Release build completed all **335 Ninja tasks** for the
  Standalone GUI, CLI, CLAP plugin and self-contained VST3.
- The MSYS2 package, compiler and pinned CMake dependency-source caches were
  restored before configuration. Windows PE checks confirmed
  `scgui.exe` subsystem 2 (GUI) and `scemu-cli.exe` subsystem 3 (console).
  The VST3 check confirmed the embedded `clap_entry` and system-only runtime
  imports.
- Final ccache statistics were **17,477 hits from 18,198 cacheable calls
  (96.04%; 721 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (14.13%).
- Artifact: **82,929,641 bytes**, SHA-256
  `c920a9d88af496614a20ddcada59f90ac83e3459fc959040395125b8f1edc1a5`.
  The downloaded ZIP passed integrity verification (`testzip() == None`)
  and its SHA-256 matched GitHub's artifact digest. It contains exactly
  `carcass.vst3` (39,906,169 bytes), `scemu.clap` (36,205,221 bytes),
  `scgui.exe` (36,082,592 bytes), and `scemu-cli.exe` (34,836,753 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #208](https://github.com/yayulabuki-png/s-carcass/actions/runs/52621027467)
  · [Run #208 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52621027467/artifacts/18186033885).

## Latest verified Windows x64 build — Run #210

- Run #210 built PR head `fceb48e9375ef2cc82bd328cae48bc615ad6d698`,
  including the state-load error-path fix that selects the diagnostic before
  releasing the loaded image buffer. The Node.js 22 gate parsed all **147
  editor JavaScript modules**. The Windows UCRT64 Release build completed all
  **335 Ninja tasks** for the Standalone GUI, CLI, CLAP plugin and
  self-contained VST3.
- The MSYS2 package, compiler and pinned CMake dependency-source caches were
  restored before configuration. Windows PE checks confirmed
  `scgui.exe` subsystem 2 (GUI) and `scemu-cli.exe` subsystem 3 (console).
  The VST3 check confirmed the embedded `clap_entry` and system-only runtime
  imports.
- Final ccache statistics were **17,776 hits from 18,498 cacheable calls
  (96.10%; 722 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (14.13%).
- Artifact: **82,929,609 bytes**, SHA-256
  `623fb36e584203ffe913f2c44cf2b6b21248dbc6ba9403264883a3380397f364`.
  The downloaded ZIP passed integrity verification (`testzip() == None`)
  and its SHA-256 matched GitHub's artifact digest. It contains exactly
  `carcass.vst3` (39,906,169 bytes), `scemu.clap` (36,205,221 bytes),
  `scgui.exe` (36,082,592 bytes), and `scemu-cli.exe` (34,836,753 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #210](https://github.com/yayulabuki-png/s-carcass/actions/runs/52622082320)
  · [Run #210 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52622082320/artifacts/18187686442).

## Latest verified Windows x64 build — Run #214

- Run #214 built PR head `00c8b5d8fe4e9e72f24c4cb305cb7d7998dab784`,
  including duplicate expansion-slot assignment rejection in profile parsing.
  The Node.js 22 gate parsed all **147 editor JavaScript modules**. The
  Windows UCRT64 Release build completed all **335 Ninja tasks** for the
  Standalone GUI, CLI, CLAP plugin and self-contained VST3.
- The MSYS2 package, compiler and pinned CMake dependency-source caches were
  restored before configuration. Windows PE checks confirmed
  `scgui.exe` subsystem 2 (GUI) and `scemu-cli.exe` subsystem 3 (console).
  The VST3 check confirmed the embedded `clap_entry` and system-only runtime
  imports.
- Final ccache statistics were **18,075 hits from 18,798 cacheable calls
  (96.15%; 723 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (14.14%).
- Artifact: **82,929,709 bytes**, SHA-256
  `bdd615103d3ee07facee7d851410e035aab3e7e848a0179127f2961dbc8f928e`.
  The downloaded ZIP passed integrity verification (`testzip() == None`)
  and its SHA-256 matched GitHub's artifact digest. It contains exactly
  `carcass.vst3` (39,906,169 bytes), `scemu.clap` (36,205,221 bytes),
  `scgui.exe` (36,082,592 bytes), and `scemu-cli.exe` (34,836,753 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #214](https://github.com/yayulabuki-png/s-carcass/actions/runs/52624388323)
  · [Run #214 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52624388323/artifacts/18187814733).

## Latest verified Windows x64 build — Run #216

- Run #216 built PR head `c0d28d22fc7a723828d2233667a32bf1894e9005`,
  including the SED1335 M2-dependent external CGROM/CGRAM 8-row/16-row
  addressing correction. The Node.js 22 gate parsed all **147 editor
  JavaScript modules**. The Windows UCRT64 Release build completed all
  **335 Ninja tasks** for the Standalone GUI, CLI, CLAP plugin and
  self-contained VST3.
- The MSYS2 package, compiler and pinned CMake dependency-source caches were
  restored before configuration. Windows PE checks confirmed
  `scgui.exe` subsystem 2 (GUI) and `scemu-cli.exe` subsystem 3 (console).
  The VST3 check confirmed the embedded `clap_entry` and system-only runtime
  imports.
- Final ccache statistics were **18,374 hits from 19,098 cacheable calls
  (96.21%; 724 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (14.14%).
- Artifact: **82,929,972 bytes**, SHA-256
  `34872cada7ddfc8603431613dd17778df33f1d1a4a7be46410b1351843499e26`.
  The downloaded ZIP passed integrity verification (`testzip() == None`)
  and its SHA-256 matched GitHub's artifact digest. It contains exactly
  `carcass.vst3` (39,906,169 bytes), `scemu.clap` (36,205,733 bytes),
  `scemu-cli.exe` (34,836,753 bytes), and `scgui.exe` (36,082,592 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #216](https://github.com/yayulabuki-png/s-carcass/actions/runs/52625701386)
  · [Run #216 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52625701386/artifacts/18189481228).



## Verified Windows x64 build — Run #222

- Run #222 built PR head `37ac7886a96719fc3080c1f66063edef767e8ddd`,
  including the SED1335 CPU-synchronized horizontal-retrace status and scan
  accumulator state-compatibility updates. The Node.js editor syntax gate
  passed. The Windows UCRT64 Release build completed all **335 Ninja tasks**
  for the Standalone GUI, CLI, CLAP plugin and self-contained VST3.
- The MSYS2 package, compiler and pinned CMake dependency caches were restored.
  Windows PE checks confirmed `scgui.exe` subsystem 2 (GUI) and
  `scemu-cli.exe` subsystem 3 (console). The VST3 check confirmed the
  embedded `clap_entry` and system-only runtime imports.
- Final ccache statistics were **18,962 hits from 19,698 cacheable calls
  (96.26%; 736 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (14.15%).
- Artifact: **82,935,661 bytes**, SHA-256
  `ba315d8eef219f2db39a082c5c1392f25f2da38e9ba5e1060ee52f485bc705d3`.
  It contains exactly `carcass.vst3` (39,908,450 bytes),
  `scemu-cli.exe` (34,839,034 bytes), `scemu.clap` (36,207,502 bytes)
  and `scgui.exe` (36,084,873 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #222](https://github.com/yayulabuki-png/s-carcass/actions/runs/52628569100)
  · [Run #222 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52628569100/artifacts/18189678035).

Run #222 is the last completed Windows build before the subsequent SED1335
scan-rate interpolation optimizations. Those newer source revisions must pass
their own Windows build before they are recorded as verified.

## Latest verified Windows x64 build — Run #225

- Run #225 built PR head `92b04548c435994177aa643fc348caec52fc09dc`,
  including CPU-cycle-interpolated SED1335 horizontal-retrace status,
  synchronized controller writes, the JD-990 SED1335 frame clock, and the
  Q32 fixed-point scan-rate optimization. The Node.js 22 gate parsed all
  **147 editor JavaScript modules**. The Windows UCRT64 Release build completed
  all **335 Ninja tasks** for the Standalone GUI, CLI, CLAP plugin and
  self-contained VST3.
- MSYS2 packages, compiler objects and pinned CMake dependency sources were
  restored from cache before configuration. Windows PE checks confirmed
  `scgui.exe` subsystem 2 (GUI) and `scemu-cli.exe` subsystem 3 (console).
  The VST3 check confirmed the embedded `clap_entry` and system-only runtime
  imports.
- Final ccache statistics were **19,256 hits from 19,998 cacheable calls
  (96.29%; 742 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (14.16%).
- Artifact: **82,935,476 bytes**, SHA-256
  `485cafe77666db3f14ed57fbd50bae322ba91c1833e17a593c982f58139ad7fc`.
  The downloaded ZIP passed integrity verification (`testzip() == None`)
  and its SHA-256 matched GitHub's artifact digest. It contains exactly
  `carcass.vst3` (39,908,450 bytes), `scemu-cli.exe` (34,839,034 bytes),
  `scgui.exe` (36,084,873 bytes), and `scemu.clap` (36,208,014 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #225](https://github.com/yayulabuki-png/s-carcass/actions/runs/52629626536)
  · [Run #225 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52629626536/artifacts/18191316656).

## Latest verified Windows x64 build — Run #235

- Run #235 built PR head `0bd3007c57c4b5bca9917511422bac2213cb8d1c`,
  including reset of non-serialized SED1335 CPU/sample interpolation state
  after restoring a saved machine state. The Node.js 22 gate parsed all
  **147 editor JavaScript modules**. The Windows UCRT64 Release build
  completed all **335 Ninja tasks** for the Standalone GUI, CLI, CLAP plugin
  and self-contained VST3.
- The MSYS2 package, compiler and pinned CMake dependency-source caches were
  restored before configuration. Windows PE checks confirmed
  `scgui.exe` subsystem 2 (GUI) and `scemu-cli.exe` subsystem 3 (console).
  The VST3 check confirmed the embedded `clap_entry` and system-only runtime
  imports.
- Final ccache statistics were **19,550 hits from 20,298 cacheable calls
  (96.31%; 748 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (14.17%).
- Artifact: **82,935,377 bytes**, SHA-256
  `4c025eb94f0123c2ba1d9a3a9bc43023381f2840bdddb75f22f943b4994f8fd7`.
  The downloaded ZIP passed integrity verification (`testzip() == None`)
  and its SHA-256 matched GitHub's artifact digest. It contains exactly
  `carcass.vst3` (39,908,531 bytes), `scemu-cli.exe` (34,839,115 bytes),
  `scemu.clap` (36,208,095 bytes), and `scgui.exe` (36,084,954 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #235](https://github.com/yayulabuki-png/s-carcass/actions/runs/52631761877)
  · [Run #235 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52631761877/artifacts/18192127343).

## Latest verified Windows x64 build — Run #239

- Run #239 built PR head `cf6c5edf45c3347bfb080d42e384972012de04c9`,
  including the DMC-2079 physical dot geometry applied to the JV-1080
  character glass. The Node.js 22 gate parsed all **147 editor JavaScript
  modules**. The Windows UCRT64 Release build completed all **335 Ninja
  tasks** for the Standalone GUI, CLI, CLAP plugin and self-contained VST3.
- MSYS2 packages, compiler objects and pinned CMake dependency sources were
  restored before configuration. Windows PE checks confirmed `scgui.exe`
  subsystem 2 (GUI) and `scemu-cli.exe` subsystem 3 (console). The VST3
  check confirmed the embedded `clap_entry` and system-only runtime imports.
- Final ccache statistics were **19,849 hits from 20,598 cacheable calls
  (96.36%; 749 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (14.17%).
- Artifact: **82,935,376 bytes**, SHA-256
  `225206d3ebb36ca738e375a1a868e468f1e84528f5e6ce32909d4db714333264`.
  The downloaded ZIP passed integrity verification (`testzip() == None`)
  and its SHA-256 matched GitHub's artifact digest. It contains exactly
  `carcass.vst3` (39,908,531 bytes), `scemu.clap` (36,208,095 bytes),
  `scemu-cli.exe` (34,839,115 bytes), and `scgui.exe` (36,084,954 bytes).
  No ROM binaries or ROM-derived data are included.
- [Run #239](https://github.com/yayulabuki-png/s-carcass/actions/runs/52633455616)
  · [Run #239 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52633455616/artifacts/18192666979).

## Verified Windows x64 build — Run #248 (superseded by Run #255)

- Run #248 built PR head `9fc4974d7d4f9e0fa1901ebabd8af275274e1f9b`,
  including the XV-5080 SRX bank-metadata fallback: prefer XV-5080 record tags
  `4:7` / `5:6`, then fall back to the XV-3080 tags `4:6` / `5:5` for both
  bank selection metadata and sound names. The Node.js 22 gate parsed all
  **147 editor JavaScript modules**. The Windows UCRT64 Release build completed
  all **335 Ninja tasks** for Standalone GUI, CLI, CLAP and self-contained VST3.
- MSYS2 packages, compiler objects and pinned CMake dependency sources were
  restored from cache. Windows PE checks confirmed `scgui.exe` subsystem 2
  (GUI) and `scemu-cli.exe` subsystem 3 (console). The VST3 check confirmed
  its embedded `clap_entry` and only Windows system DLL / API-set imports.
- Final ccache statistics were **20,148 hits from 20,898 cacheable calls
  (96.41%; 750 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (14.85%).
- Artifact: **82,936,015 bytes**, SHA-256
  `9c78887aba4343986688ffba40c9dcfd01a0f7ca3eb8f81094f28d09c5dbfc67`.
  It contains exactly `carcass.vst3` (39,909,043 bytes),
  `scemu-cli.exe` (34,839,627 bytes), `scemu.clap` (36,208,607 bytes),
  and `scgui.exe` (36,084,954 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #248](https://github.com/yayulabuki-png/s-carcass/actions/runs/52637625091)
  · [Run #248 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52637625091/artifacts/18194061835).

## Verified Windows x64 build — Run #255 (superseded by Run #258)

- Run #255 built PR source head `6fcffdb40155cb37b17afa7178d0440eb60e330c`,
  including the SRX bank chooser's requirement for a populated name list and
  an explicit bank-select value before a record shape can be selected. This
  prevents an empty SRX directory placeholder from masking a populated
  XV-3080-format fallback bank on the XV-5080. The same source revision also
  contains the model-specific editor socket-index documentation updates. The
  Node.js 22 gate parsed all **147 editor JavaScript modules**. The Windows
  UCRT64 Release build completed all **335 Ninja tasks** for Standalone GUI,
  CLI, CLAP and self-contained VST3.
- MSYS2 packages, compiler objects and pinned CMake dependency sources were
  restored from cache. Windows PE checks confirmed `scgui.exe` subsystem 2
  (GUI) and `scemu-cli.exe` subsystem 3 (console). The VST3 check confirmed
  its embedded `clap_entry` and only Windows system DLL / API-set imports.
- Final ccache statistics were **20,437 hits from 21,198 cacheable calls
  (96.41%; 761 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (15.55%).
- Artifact: **82,936,966 bytes**, SHA-256
  `3bd251bb1e18dfcf2f1a22a9b690b3e81d68aa324d51c9bcf708379e25e3e0ca`.
  It contains exactly `carcass.vst3` (39,909,555 bytes),
  `scemu-cli.exe` (34,839,627 bytes), `scemu.clap` (36,209,119 bytes),
  and `scgui.exe` (36,085,466 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #255](https://github.com/yayulabuki-png/s-carcass/actions/runs/52639787976)
  · [Run #255 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52639787976/artifacts/18195670388).

## Verified Windows x64 build — Run #258 (superseded by Run #261)

- Run #258 built PR source head `03f1d323d0e8606c1eabf07b2d18f72f3c4b801d`,
  which changes the XV-3080/5080 shared editor's patch/rhythm tab classifier
  to use the full rhythm-bank MSB set (86, 88, 90, 92 and 120) in both
  selection-preservation and unit-following paths. This matches the already
  complete predicate used by Fantom and keeps SR-JV80, SRX and GM2 drum-kit
  selections on the RHYTHM tab. The Node.js 22 gate parsed all **147 editor
  JavaScript modules**. The Windows UCRT64 Release build completed all
  **335 Ninja tasks** for Standalone GUI, CLI, CLAP and self-contained VST3.
- MSYS2 packages, compiler objects and pinned CMake dependency sources were
  restored from cache. Windows PE checks confirmed `scgui.exe` subsystem 2
  (GUI) and `scemu-cli.exe` subsystem 3 (console). The VST3 check confirmed
  its embedded `clap_entry` and only Windows system DLL / API-set imports.
- Final ccache statistics were **20,736 hits from 21,498 cacheable calls
  (96.46%; 762 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (16.23%).
- Artifact: **82,936,732 bytes**, SHA-256
  `3c31fbb3280a1351e60b3e20fb81736570477ea41bace34a521c17835660c98e`.
  It contains exactly `carcass.vst3` (39,909,555 bytes),
  `scemu-cli.exe` (34,840,139 bytes), `scemu.clap` (36,209,119 bytes),
  and `scgui.exe` (36,085,466 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #258](https://github.com/yayulabuki-png/s-carcass/actions/runs/52643101867)
  · [Run #258 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52643101867/artifacts/18195569789).

## Latest verified Windows x64 build — Run #261

- Run #261 built PR source head `f592f27f6b86f0fefe4cf08bcff5357580ff4085`,
  correcting the XV SR-JV80 bank label for the second board-number range:
  MSB 89/88 maps LSB pairs to `XP1`–`XP64`, while MSB 91/90 restarts at
  `XP65` using `65 + (LSB >> 1)`. This keeps the displayed board number
  consistent with the MIDI bank series for SR-JV80-65 and higher. The Node.js
  22 gate parsed all **147 editor JavaScript modules**. The Windows UCRT64
  Release build completed all **335 Ninja tasks** for Standalone GUI, CLI,
  CLAP and self-contained VST3.
- MSYS2 packages, compiler objects and pinned CMake dependency sources were
  restored from cache. Windows PE checks confirmed `scgui.exe` subsystem 2
  (GUI) and `scemu-cli.exe` subsystem 3 (console). The VST3 check confirmed
  its embedded `clap_entry` and only Windows system DLL / API-set imports.
- Final ccache statistics were **21,035 hits from 21,798 cacheable calls
  (96.50%; 763 misses; 100% cacheable)**, using 0.3 / 2.0 GiB (16.91%).
- Artifact: **82,936,801 bytes**, SHA-256
  `1dcc5101137b13d5c071f091b85c12e9049ad41022db8dca3265c720042e0ca7`.
  It contains exactly `carcass.vst3` (39,909,555 bytes),
  `scemu-cli.exe` (34,840,139 bytes), `scemu.clap` (36,209,119 bytes),
  and `scgui.exe` (36,085,466 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #261](https://github.com/yayulabuki-png/s-carcass/actions/runs/52645424253)
  · [Run #261 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52645424253/artifacts/18197726817).

## Latest verified Windows x64 build — Run #265

- Run #265 built PR source head `89d6a0ed79786ccabb94968786f77c6aba5c6008`.
  The XV SRX bank metadata reader now accepts only a non-empty bank of the
  expected kind (patch or rhythm) whose Bank Select value is an integer in the
  MIDI 14-bit range. The same validated metadata selection is used for the
  displayed sound names and the actual bank-select/count information. This
  preserves native XV-5080 format preference with the XV-3080-compatible
  fallback, while preventing a malformed same-tag or wrong-kind entry from
  hiding the populated compatible bank. The Node.js 22 gate parsed all **147
  editor JavaScript modules**. The Windows UCRT64 Release build completed all
  **335 Ninja tasks** for Standalone GUI, CLI, CLAP and self-contained VST3.
- MSYS2 packages, compiler objects and pinned CMake dependency sources were
  restored from cache. Windows PE checks confirmed `scgui.exe` subsystem 2
  (GUI) and `scemu-cli.exe` subsystem 3 (console). The VST3 check confirmed
  its embedded `clap_entry` and only Windows system DLL / API-set imports.
- Final ccache statistics were **21,334 hits from 22,098 cacheable calls
  (96.54%; 764 misses; 100% cacheable)**, using 0.4 / 2.0 GiB (17.59%).
- Artifact: **82,937,719 bytes**, SHA-256
  `72dd89ddcfbd2ee5bc21e26d613898b099b2fb7eeb4ca2fefe385b82a865a01b`.
  It contains exactly `carcass.vst3` (39,909,555 bytes),
  `scemu-cli.exe` (34,840,139 bytes), `scemu.clap` (36,209,119 bytes),
  and `scgui.exe` (36,085,978 bytes). No ROM binaries or ROM-derived data
  are included.
- [Run #265](https://github.com/yayulabuki-png/s-carcass/actions/runs/52652612861)
  · [Run #265 artifact](https://github.com/yayulabuki-png/s-carcass/actions/runs/52652612861/artifacts/18200138236).
- The follow-up documentation update (including this measured build record and
  the SRX metadata validation notes in `docs/roms.md`) passed **Run #266**:
  all 147 JavaScript modules parsed, the build-input detector returned
  `build_required=false`, and the Windows x64 job was skipped. This did not
  trigger another compile. [Run #266](https://github.com/yayulabuki-png/s-carcass/actions/runs/52652633556).



Runs #251, #253 and #254 were superseded by newer PR commits and cancelled;
their detector steps succeeded, and no compiler/test failure was reported.
Run #255 is the successful build for the updated SRX selection logic.


## Verified docs-only PR detector runs — #241–#247, #249–#250, #252, #256, #259 and #262

Each detector parsed all **147 editor JavaScript modules**, restored the prior
PR input fingerprint, found the tracked build-input tree unchanged, emitted
`build_required=false`, and skipped the Windows build job. Runs #241–#247
followed Run #239; Runs #249–#250 and #252 followed the subsequent successful
source builds; Run #256 followed Run #255. They are syntax/detection checks,
not additional application builds.

- [Run #241](https://github.com/yayulabuki-png/s-carcass/actions/runs/52634634426)
  · PR head `26ea97f0e8c1cc05d42872c34ba378eaa376ba7a` (DMC-2079 dot-pitch notes).
- [Run #242](https://github.com/yayulabuki-png/s-carcass/actions/runs/52635657344)
  · PR head `4b2db8e0e518d8e04b80e57ecd4d2d05b249888f` (SED1335 clock evidence by model).
- [Run #243](https://github.com/yayulabuki-png/s-carcass/actions/runs/52635790102)
  · PR head `bb10d05c9b930a85abf3ead2af815aa478a677e5` (JD-990 LCD clock reference).
- [Run #244](https://github.com/yayulabuki-png/s-carcass/actions/runs/52636250391)
  · PR head `0f34f1749ddb965eff254b4bb81f324b2feb6dbd` (XV-3080 LCD-bus path).
- [Run #245](https://github.com/yayulabuki-png/s-carcass/actions/runs/52636397000)
  · PR head `1814aee31d078f04af8d60ad9a8f30879776259a` (detector-run records).
- [Run #246](https://github.com/yayulabuki-png/s-carcass/actions/runs/52637122764)
  · PR head `303ee085d7d4703b3bcb519983538e66e011189a` (JV/XV expansion-bank documentation).
- [Run #247](https://github.com/yayulabuki-png/s-carcass/actions/runs/52637335569)
  · PR head `8931fbb9b7e9646ae8d4af58201d02791d3acd9c` (cache-history cleanup).
- [Run #249](https://github.com/yayulabuki-png/s-carcass/actions/runs/52637641108)
  · PR head `335957158129b4cc8e0dee98203eff25b4237963` (XV-5080 SRX fallback documentation).
- [Run #250](https://github.com/yayulabuki-png/s-carcass/actions/runs/52638534801)
  · PR head `3c2513e55e2cb758726d188d34fbe172ccb4ce3e` (cache-policy build record).
- [Run #252](https://github.com/yayulabuki-png/s-carcass/actions/runs/52639195422)
  · PR head `4fcf217243e0444353f909c89460548d674a4a04` (socket-index documentation).
- [Run #256](https://github.com/yayulabuki-png/s-carcass/actions/runs/52639804378)
  · PR head `6d1fcd6fdc192530f142d97b7e7a80a2d2876ec1` (empty SRX fallback documentation).
- [Run #259](https://github.com/yayulabuki-png/s-carcass/actions/runs/52643142242)
  · PR head `276a751e7c9ac067bed234f9f083f60a702bf128` (XV rhythm-tab behavior documentation).
- [Run #262](https://github.com/yayulabuki-png/s-carcass/actions/runs/52645467986)
  · PR head `84753ea6f71e45b785827b7478f7f05ae6367ea3` (XV SR-JV80 bank-label documentation).

Documentation-only PR updates neither restart nor cancel an in-progress
Windows compile because the detector and Windows build use separate concurrency
groups.
