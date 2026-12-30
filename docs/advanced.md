# scemu advanced usage

## Supported platform

This fork builds and validates the desktop player, CLI and plugins for **Windows x64 only**. Linux and macOS are not application build targets. The Ubuntu job in GitHub Actions is only a small pull-request change detector; all application compilation and artifact production happen on Windows.


## Build options

Options:
- `-DSCEMU_BUILD_TOOLS=OFF` builds the library and the plugin alone;
- `-DSCEMU_BUILD_PLUGIN=OFF` leaves the plugin out;
- `-DSCEMU_EXTERNAL_EXEC_ALLOCATOR=ON` leaves executable memory to the integrator (see `scemu_config_t` in `src/scemu/scemu.h`).


## Using the library

`src/scemu/scemu.h` is the whole interface.  Create a machine by its model's name from the ROM images, boot it, feed
it MIDI bytes and render frames at the machine's own rate, which `scemu_sample_rate` reports:

```c
scemu_t *m = scemu_create("sc88pro", &roms, NULL);
scemu_boot(m);
if (scemu_memory_damaged(m))      /* a blank battery memory: the first power-on, then the factory reset */
	scemu_factory_reset(m);
scemu_midi_write(m, 0, bytes, count, 0);
int32_t *out[SCEMU_MAX_OUTPUTS] = { output1, output2 };
scemu_render(m, out, frames);
```

`scemu_models` lists the models, and marks the ones the library was built with as emulated.  Panel keys, lamps, knobs and the display are exposed for a front end; the machine
state, the battery-backed memory and the cards can be saved and restored.

The outputs are the D/A converters' words.  Where the library has a model of a machine's analog output stage (the
JD-990, the JV-880, the JV-1080, the Sound Canvases, the XV racks, the SD-80, the Fantom, the Korg racks, the S-7xx samplers, and the
S-770, S-750 and S-760 with their input side as well), `scemu_set_analog` puts it after them: the hold, the
filters and whatever the stage distorts, at the same rate and level.  A model's `scemu_model_info` names the variants
of its stage, and `scemu-cli --analog[=VARIANT]` renders with it.  In the library and `scemu-cli` it is off unless
asked for.  The player and the plugin have it on: in `scgui` it is switched on MACHINE → Hardware (ANALOG OUTPUT, with
the variant beside it where a machine has more than one) or from the VOLUME knob's menu (a right click), and kept in
the profile (`analog = no`, `analog_variant = NAME`); `scgui --no-analog` leaves it out whatever a profile says.  In
the plugin it is the parameter Analog output stage, with Analog output variant where there is a choice.

## S-7xx removable SCSI media

The S-760, S-770, S-750 and SP-700 can use the Sony MO-7 magneto-optical drive and the SyQuest removable-disk drive on their SCSI bus. Both take 512-byte-block disk images. Raw images and dynamic or fixed VHD images are supported; VHD files are opened as containers, so the cartridge sees the virtual disk's sectors rather than the VHD header and footer.

A profile can configure a drive with a cartridge already inserted, or leave the drive connected and empty:

```ini
scsi1 = "mo:cartridge.vhd"
scsi2 = "syquest:cartridge.img"
scsi3 = "mo"
```

In scgui, MACHINE → Hardware selects the drive type and its startup image. LIBRARY → Hard disks (shown as **DISKS AND CARTRIDGE IMAGES** on these samplers) can insert or replace a cartridge in an already connected MO-7 or SyQuest drive while the machine runs, or assign an image to a new SCSI ID. A new drive assignment takes effect on the next Apply/restart; live cartridge changes take effect immediately. When an image is named by another profile, the library offers the existing **USE A COPY** safeguard.

## Tools

`scgui` is the player: the machine's front panel and its editor in one window, played from the computer's MIDI
ports and keyboard, with a playlist of MIDI files in a second window.  Its settings and profiles are kept in
`~/.config/scemu/`; its keys are in [docs/keybindings.md](docs/keybindings.md).

In the native Windows `scgui` player, the status line can tie each active **MIDI IN A–D** and **MIDI OUT** port to a separate physical device. The PortMidi path preserves System Exclusive messages and system real-time bytes, including real-time bytes interleaved with SysEx. Other editor hosts that expose generic **in / out / thru** selectors use **in** for the unit's MIDI OUT, **out** for the unit's MIDI IN, and **thru** for an additional keyboard or sequencer input; that thru stream now forwards SysEx and system real-time messages too. In VST3, MIDI reaches the instrument through the DAW's named input buses, so physical device selection is made in the DAW.

The playlist also plays Recomposer songs (`.RCP`, `.R36`, `.G36`, `.MCP`), converted in memory as they are about to
play by [rcm2smf](https://github.com/shingo45endo/rcm2smf); the control files a song names (`.GSD`, `.CM6`, `.MTD`)
are looked for beside it.  A song's menu saves it as a MIDI file.  How many times a loop plays is set on MACHINE →
MIDI (twice by default): a loop a Recomposer song repeats for ever, or the one between a MIDI file's `loopStart` and
`loopEnd` markers.

The editor edits the sound in the unit's edit buffer, as the unit's own EDIT does, so a sound chosen on the unit's
panel (its dial, a MODE button) replaces unwritten edits there.  Until the editor reads the unit again it still has
them: the refresh button then offers RECOVER, which sends them back.  Once a page has read the other sound, they are
gone.

`scemu-cli <romdir> <out.wav> --model MODEL [--midi file.mid|file.rcp] [--seconds N] ...` boots a machine (or loads a saved
state) and renders a song to a WAV file; `scemu-cli` alone lists its options.  It is mainly used for debugging.

`scemu.clap` is the emulator as a CLAP instrument, one per model, for a DAW.  See [docs/plugin.md](docs/plugin.md).


