# The plugin

`scemu.clap` is the emulator as a CLAP instrument, one per model: every emulated machine appears in the host's
instrument list as a plugin of its own (`net.superctr.sound-carcass.sc88pro`, `...xv5080` and so on), each running
its own firmware on its own emulated board, with the player's editor as its window. The optional `carcass.vst3` package exposes those same model descriptors to VST3 hosts. It embeds the same CLAP
implementation and entry point directly inside the VST3 module; the VST3 does not load a separate CLAP file and
does not fork or reimplement the audio engine.

## Installing

The build makes `scemu.clap` beside the other tools (`-DSCEMU_BUILD_PLUGIN=OFF` leaves it out).  Put it where the
host looks: `~/.clap/` or `/usr/lib/clap/` on Linux, `%COMMONPROGRAMFILES%\CLAP` on Windows.  A host that runs in a
sandbox (Flatpak) has to be allowed to see that folder and the ROMs.

When `SCEMU_BUILD_VST3=ON` (the default with the plugin enabled), the build also makes `carcass.vst3`.
Install **only `carcass.vst3`** in the host's VST3 directory. The VST3 module is built in thick/self-contained mode:
the CLAP entry point and the complete CLAP implementation are statically linked into that VST3 binary, so there
is no runtime search for `scemu.clap`. The separately built `scemu.clap` is optional and is needed only when
using a CLAP-capable host. Every model descriptor is registered as its own VST3 instrument class. On Windows,
the build emits a single-file `.vst3` module.

The ROM sets are found as the player finds them (`roms.md`), from the player's settings (`~/.config/scemu/settings.conf`,
`%APPDATA%\scemu\settings.conf` on Windows), the `roms` folder beside them and `~/.mame/roms`; the MACHINE page's ROM SETS changes those settings for the
player and the plugin alike.  An instrument whose set is not there says so in its window and stays silent.

## What the host sees

- **The unit's outputs** as stereo ports, as many as its rear panel has, and the audio inputs of the SD-90 and the
  samplers as input ports: a sampler samples what the host gives its INPUT.
- **Its MIDI INs** as separate named event buses, one for each model-defined CLAP MIDI input port, preserving the
  physical port order (A/B/C/D where present). Note on/off, tuning-expression and poly-pressure events keep their sample offsets;
  SysEx DataEvents keep their payload, port and sample offset. The VST3 IMidiMapping exposes CC, program change,
  channel pressure and pitch bend separately for every input bus and channel, and the adapter routes each mapped
  parameter back to its corresponding CLAP port instead of collapsing all inputs to port 0. The input is paced at
  the cable's speed, as on the unit.
- **Its MIDI OUTs** as separate named event buses too. Note events, channel MIDI messages and SysEx responses are
  mapped back to the corresponding VST3 output bus with their sample offsets; the response to a data request, for
  instance, comes back through the matching port.
- **Parameters**: the volume (0 to 127, 64 the machine's own level, starting at its model's place:
  [the volume](volume.md)); the instrument map on the Sound Canvases (the song's own, or every part forced onto one
  map); active sensing on the MIDI OUT; the computer switch on USB, on the SD-80 and SD-90; the write protect of the
  DATA card, on the machines that take one.
- **State**: the project keeps the whole instrument: its settings (what a player's profile holds: the ROM set, the
  boards and cards, the parameters), the editor's view and storage, the battery memory, the card's contents and the
  whole machine.  A project reopens with the machine as it was saved; notes that were held are let go.  A state
  from another model is refused, and one that a later version cannot load boots from the saved memory instead.
  Expansion boards that have moved are found again by their contents.
- **Category**: the samplers (the S-7xx) as samplers, the rest as synthesizers.

The host may run at any rate; the plugin converts from the machine's own. The machine loads when the host activates
the instrument or opens its window, and an offline render waits for it. The VST3 adapter forwards timestamped MIDI and SysEx through the embedded CLAP event path, including per-port
routing and per-port controller mapping; the same CLAP engine remains the real-time processor. The wrapper
pre-reserves its MIDI/event staging buffers for normal block traffic, preserves all timestamped CC automation
points in each block, and introduces no second synthesis or worker thread.

## Disks

On a sampler with a floppy drive, MACHINE's FLOPPY DISK sets the startup disk, the one in the drive as the machine
loads.  INSERT… there, and the drive on the panel (a click, or the right button for its menu), put a disk in the
running machine or take it out, as on the unit.  The images are files of the user's, which the machine writes in
place as the unit writes its disks: the project keeps their paths, not their contents.
It keeps the disk in the drive as well, so a project saved in the middle of a load reopens with that disk in the drive
and the load goes on.  What a sampler has loaded is in its memory, which the project keeps: a reopened sampler plays
without its disks.  A disk or CD whose file is gone leaves its drive empty, with a line in the host's log.

## The window

The window is the player's: the front panel and the editor's pages, worked the same way (`keybindings.md`). It opens
at once and shows how far the machine has come while it loads. The Standalone editor opens at a fixed
1280×540 logical-pixel size; the complete UI scrolls vertically when its panel and page content exceed the viewport.
The themed root scrollbar follows the editor's palette. The VST3 wrapper opens the same editor from the embedded
CLAP implementation, not a second UI. Its window is resizable by the DAW in both directions, with a 640×120
minimum; the Standalone-only fixed-size rule is not applied to VST3. The MACHINE page has the instrument's settings in
place of the player's profiles, with IMPORT PROFILE and EXPORT PROFILE to take a player's profile in or give one out;
the instrument's memory and cards are kept in the project, not in files.  There is no playlist and no audio page.
On Linux it is an X11 window, embedded in the host's; a Wayland host puts it through XWayland like any other
plugin's.

## VST3 packaging and performance

VST3 is a thick, self-contained adapter over the same CLAP implementation, using the pinned
`free-audio/clap-wrapper` release. The CMake build compiles `src/plugin/clap.cpp` once as the position-independent
`scemu_clap_impl` object-library target and adds that exact object to both the
standalone CLAP module and the VST3 module. It also compiles the wrapper's
`STATICALLY_LINKED_CLAP_ENTRY=1` path so its factory binds directly to the embedded `clap_entry`. It never
searches for or loads an external `scemu.clap`. On Windows, the VST3 target
statically links MinGW's thread/runtime libraries and selects static zlib; only
Windows system DLLs remain as operating-system imports. The maintained
`patches/clap-wrapper-vst3-midi-bus.patch` and checked CMake applier
`cmake/apply_clap_wrapper_midi_patch.cmake` preserve the physical MIDI bus index for note,
tuning-expression, poly-pressure, CC/program mapping, MIDI and SysEx in both directions. One synthesis,
resampling, state, MIDI and GUI implementation is shared by both formats. Every CLAP model descriptor is
registered as an individual VST3 instrument. The wrapper translates MIDI 1.0 and SysEx events; it does not add
an extra audio processing thread or duplicate the emulation engine. The standalone CLAP module remains available
for hosts that support CLAP, but is not a VST3 runtime dependency.

`SCEMU_BUILD_PLUGIN=OFF` disables both formats. Set `SCEMU_BUILD_VST3=OFF` to build CLAP only. The hosted Windows
UCRT64 job builds both formats; Standalone uses the fixed 1280×540 viewport, while VST3 remains host-resizable.
