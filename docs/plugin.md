# The plugin

`scemu.clap` is the emulator as a CLAP instrument, one per model: every emulated machine appears in the host's
instrument list as a plugin of its own (`net.superctr.sound-carcass.sc88pro`, `...xv5080` and so on), each running
its own firmware on its own emulated board, with the player's editor as its window. The optional `scemu.vst3`
package exposes those same model descriptors to VST3 hosts by wrapping this CLAP module; it does not fork or
reimplement the audio engine.

## Installing

The build makes `scemu.clap` beside the other tools (`-DSCEMU_BUILD_PLUGIN=OFF` leaves it out).  Put it where the
host looks: `~/.clap/` or `/usr/lib/clap/` on Linux, `%COMMONPROGRAMFILES%\CLAP` on Windows.  A host that runs in a
sandbox (Flatpak) has to be allowed to see that folder and the ROMs.

When `SCEMU_BUILD_VST3=ON` (the default with the plugin enabled), the build also makes `scemu.vst3`.
Install it in the host's VST3 directory **and keep the matching `scemu.clap` installed in a standard CLAP
directory**: the VST3 adapter loads the same-basename CLAP module at runtime. Installing only the VST3 wrapper is
not sufficient. Every CLAP model descriptor is registered as its own VST3 instrument class in the bundle.
On Windows, the build emits a single-file `.vst3` module alongside `scemu.clap`.

The ROM sets are found as the player finds them (`roms.md`), from the player's settings (`~/.config/scemu/settings.conf`,
`%APPDATA%\scemu\settings.conf` on Windows), the `roms` folder beside them and `~/.mame/roms`; the MACHINE page's ROM SETS changes those settings for the
player and the plugin alike.  An instrument whose set is not there says so in its window and stays silent.

## What the host sees

- **The unit's outputs** as stereo ports, as many as its rear panel has, and the audio inputs of the SD-90 and the
  samplers as input ports: a sampler samples what the host gives its INPUT.
- **Its MIDI INs** as note ports taking MIDI (channel messages and sysex alike; CLAP note events become note on and
  off), and **its MIDI OUT** as a note port out: the answer to a data request, for instance, comes back as events.
  The input is paced at the cable's speed, as on the unit.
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
the instrument or opens its window, and an offline render waits for it. The VST3 adapter forwards the host's MIDI
and SysEx events through CLAP's event path and translates the machine's MIDI/SysEx output back to VST3 events;
the original CLAP engine remains the real-time processor.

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
at once and shows how far the machine has come while it loads. The Standalone and plugin editors open at a fixed
1024×640 logical-pixel size; the complete UI scrolls vertically when its panel and page content exceed the viewport.
The themed root scrollbar follows the editor's palette. The VST3 wrapper opens the same CLAP editor, not a second UI.  The MACHINE page has the instrument's settings in
place of the player's profiles, with IMPORT PROFILE and EXPORT PROFILE to take a player's profile in or give one out;
the instrument's memory and cards are kept in the project, not in files.  There is no playlist and no audio page.
On Linux it is an X11 window, embedded in the host's; a Wayland host puts it through XWayland like any other
plugin's.

## VST3 packaging and performance

VST3 is a thin adapter over `scemu.clap` (pinned `free-audio/clap-wrapper` release), so there is one synthesis,
resampling, state, MIDI, and GUI implementation. Its plug-in factory exposes every CLAP model descriptor as an
individual VST3 instrument. The wrapper translates MIDI 1.0 and SysEx events; it does not add an extra audio
processing thread or copy the emulation engine. Keep the CLAP module installed beside the VST3 installation in
the host's normal CLAP search path so the wrapper can locate it.

`SCEMU_BUILD_PLUGIN=OFF` disables both formats. Set `SCEMU_BUILD_VST3=OFF` to build CLAP only. The hosted Windows
UCRT64 job builds both formats; the plugin's embedded GUI uses the fixed 1024×640 layout.
