# Drawing the display

The editor draws the display the emulated unit actually exposes, rather than substituting a static screen image.  The
host separates three kinds of display: a character glass backed by DDRAM/CGRAM, a pixel-addressed bitmap, and the
Sound Canvas glass whose character cells and level-bar segments are wired to particular positions on a custom panel.

## Model display hardware

The following dimensions are the hardware's logical display dimensions, not the size of the editor's panel artwork.
The model table in `src/host/glass.cpp` selects the corresponding renderer.

| Model | Hardware display | Renderer | Notes |
|---|---|---|---|
| JV-1080 | 40 characters × 2 lines | `GLASS_CHARACTER` | Backlit character LCD; service notes identify the LCD unit as DMC2079 NBU-LY-B-4. |
| JV-2080 | 320 × 80 dots | `GLASS_BITMAP` | Graphic backlit LCD; service notes identify the LCD unit as RCM6027T-1A. |
| XV-3080 | 40 characters × 2 lines | `GLASS_CHARACTER` | L4052B1J000; 5×7 + cursor, 0.60×0.65 mm dots at 0.65×0.70 mm pitch. |
| XV-5080 | 320 × 80 dots | `GLASS_BITMAP` | RCM6048T-A; graphic backlit LCD. |

The XV-5080 service parts list identifies its fitted graphic display module as **RCM6048T-A**. The available
service information confirms the module part number and the 320×80 logical display, but not the active pixel area
or physical dot pitch. The bitmap renderer therefore preserves the controller's 320×80 pixel frame without
claiming a module-specific physical dot geometry.

The character machines are routed through the shared 8-bit, HD44780-compatible `periph::Lcd` instruction model. This
describes the emulated bus/command behavior, not a confirmed controller IC fitted inside every Roland display module:
the JV-1080 service parts list identifies its DMC2079 display unit, but does not identify the controller silicon.

The XV-3080's display path is separate from the XV-5080's: its `periph::Tc160g22af` is configured in LCD-bus mode, and the board adapter forwards gate-array register `0x38` to the character-LCD command port and `0x39` to its data port. The board instantiates `periph::Lcd` and does not instantiate the SED1335 used by the XV-5080. The XV-3080 `Lcd` instance uses the module's documented 270 kHz reference timing profile; its L4052B1J000 glyph table and dot geometry remain host-rendering data, separate from controller command timing.

The JV-1080 service parts list identifies the display unit as `DMC2079 NBU-LY-B-4`. Optrex's DMC-series
manual lists the DMC-2079 as 40×2, 5×8, 1/16 duty, with 3.2×5.55 mm characters and 0.6×0.65 mm dots;
it describes an internal CGROM with 160 5×7 and 32 5×10 patterns and states that custom CGROM tables
were also available. The manual's listed DMC-2079 suffixes include `LY1`, `NB-LY-B` and `NY-LY-B`,
which do not fully identify the Roland `NBU-LY-B-4` suffix. The standard font chart is therefore a reference,
not yet proof of the exact ROM fitted to the JV-1080.

The XV-3080's L4052B1J000 delivery specification includes a 16×16 code-to-glyph chart (PDF page 11). All
192 CGROM address positions (0x20–0x7F and 0xA0–0xFF) have been transcribed into
`src/host/lcd_font_l4052.h` and are used only by XV-3080. The chart's upper-nibble columns 0x0, 0x1, 0x8
and 0x9 are blank in CGROM; addresses 0x20, 0xA0 and 0xFE are additional blank glyphs. Codes 0x00–0x0F
continue to read CGRAM before the ROM table is consulted. Other character-LCD models retain the shared
`lcd_font.cpp` fallback map.

The character renderer reads the two 40-byte DDRAM rows, the eight user-defined CGRAM characters, the display shift,
and cursor/blink state. In 2-line mode, DDRAM `0x00–0x27` maps to line 1 and `0x40–0x67` maps to line 2; address
increment crosses `0x27` to `0x40` and wraps from `0x67` to `0x00`. A display shift moves both lines horizontally
without scrolling line 2 into line 1, and the host keeps the cursor tied to its DDRAM address as the visible column shifts.

The privately retained JV-1080 program ROM 1.02 contains a DMA setup helper at CPU address
`0x02020AF0` (program-ROM file offset `0x20AF0`). It saves GBR, loads the SH7034 peripheral base
`0x05FFFE00`, then writes R4 to DMA0 SAR, `0x04380038 + R5` to DMA0 DAR, R6 to DMA0 TCR,
and `0x1065` to DMA0 CHCR. The board maps gate-array address `0x04380038` to the LCD command
register and `0x04380039` to its data register, so this helper's R5 argument selects command (0)
or data (1); R4 is the source-buffer address and R6 is the transfer count. This is a generic byte-stream helper. The higher-level update routine at `0x02020B30` invokes the transfer callback indirectly with `R5=0` and a 2-byte length for command requests, then `R5=1` and a 40-byte length for data requests; the paired sequence is repeated for a second display buffer. The source pointers are runtime values, so the actual command and display bytes remain unconfirmed.

The SH7034 manual's CHCR bit table decodes `0x1065` as external DREQ0 request source (RS=0000,
dual-address mode), source increment (SM=01), fixed destination (DM=00), falling-edge DREQ
detection (DS=1), cycle-steal mode (TM=0), byte transfers (TS=0), transfer-end interrupt enabled
(IE=1), and DMA enabled (DE=1). The emulator represents DREQ0 with a pulse every 800 SH7034 CPU
cycles by default; at the configured 20 MHz clock this is 40 µs per request. This matches the DMC
manual's normal-instruction timing reference of 40 µs, but does not by itself prove the original
hardware's exact DREQ wiring or which initialization bytes the helper sends. The SH7034 DMA
registers and CHCR behavior are documented in Renesas Hardware Manual sections 9.2.1–9.3.2.

The callback pointer is loaded from the program-ROM literal at `0x02020BC4` (word value `0x0A020ABC`). The callback body beginning at `0x02020ABC` tests a lock/state byte and has a conditional branch to the DMA register writer at `0x02020AF0`; on another path it updates queue/state fields. Consequently, the higher-level calls prove that both command and data transfers are requested, but not that each request immediately starts a DMA transaction. The runtime choice and queue timing remain unresolved.

The SH7034 DMAOR is at `0x05FFFEA8` (`SH7034_IO_BASE + 0x148`, `O_DMAOR`). Its DME bit 0 is required in addition to CHCR0.DE; AE/NMIF must remain clear. The emulator's `sh7034_reset()` clears the SH7034 peripheral state, including DMAOR, while preserving the external DREQ levels. `sh7034_dreq_changed()` records a qualifying request edge and rechecks the channel, but does not set DME.

The missing global enable is initialized by the JV-1080 CPU boot ROM, not the 1.02 program flash. The board maps its 64 KiB CPU ROM at address zero and `cpu.reset()` obtains its reset PC from the first vector word. The retained CPU ROM's reset vector is `0x000007F8`; the boot code there masks interrupts, loads `GBR=0x05FFFE00` from the table at ROM offset `0x914`, and streams the following 16-bit initialization values into peripheral registers. At ROM offset `0x86A`, it reads the table word at `0x94C` (`0x0001`), and at `0x86C` executes `MOV.W R0,@(0x148,GBR)`, writing `0x0001` to DMAOR (`0x05FFFEA8`) and setting DME. The next table word `0x5A00` is written to the watchdog register at `GBR+0x1B8`. This closes the boot-time DMA master-enable path for the JV-1080 ROM set. The separate program-ROM helper at `0x02020AF0` then configures SAR0, DAR0, TCR0 and CHCR0 for each LCD transfer. The program flash itself does not need to repeat the DMAOR setup. See the DMAOR register description in Renesas SH7032/SH7034 Hardware Manual section 9.2.3.

The privately retained **XV-3080 program ROM 1.11** contains four small LCD port accessors in its mapped program flash. The board maps the 2 MiB flash at CPU address `0x00D00000`, so the routines at `0x00E19FB8` and `0x00E19FBE` read a byte from the gate-array command/status port `0x006C0038` and data port `0x006C0039`, respectively. The routines at `0x00E19FC4` and `0x00E19FCA` write the byte argument (R4) to those same command and data ports. Their PC-relative literal words point to the two gate-array addresses. Adjacent getter routines at `0x00E19FD0` and `0x00E19FD6` return the command and data port addresses; a function-pointer pair at program-ROM file offsets `0x15A6A8` and `0x15A6AC` points to those getters. The consumers of that pointer pair, the actual accessor call sites, and the complete boot-time command stream have not yet been traced. This confirms that the v1.11 firmware has direct CPU byte-access helpers for both LCD ports. It does not imply that the firmware uses only CPU byte writes; the separate DMA transfer path traced below is used by the same higher-level LCD wrappers.

Separately, the XV-3080 program ROM 1.11 contains a DMA0 control helper at CPU address `0x00E5A56C` (program-ROM file offset `0x15A56C`). It reads a 32-bit word from `0xFFFF86CC`, clears its low three bits with an AND-`0xFFFFFFF8` mask, and writes the word back in the RTS delay slot. On the SH7042A, DMA0 CHCR is a 32-bit register at `0xFFFF86CC`; the cleared low three bits are DE, TE and IE (bits 0–2). A direct BSR at `0x00E5A3A8` reaches this helper. The helper is part of the LCD transfer service path described below; it clears DE, TE and IE before the queue service selects or prepares the next transfer.

The XV-3080 v1.11 ROM also exposes how the LCD address getters are consumed. Code at `0x00E5A64E` loads the first entry of the pointer pair at file offset `0x15A6A8` (value `0x00E19FD0`) and calls it through `JSR @R3`; code at `0x00E5A682` does the same with the second entry at `0x15A6AC` (value `0x00E19FD6`). Each call then prepares its stack arguments and branches to the same common routine at `0x00E5A590`. This closes the pointer-table-to-getter-to-common-routine path for both LCD ports. The common routine's full behavior and the higher-level call chain that reaches these two sites are still under analysis, so this is not yet a complete reconstruction of the LCD boot sequence.

The next level up is also present in the v1.11 ROM. A second pointer pair at file offset `0x142850` contains `0x00E5A638` and `0x00E5A66C`, the entry points of the two wrappers above. PC-relative loads in the code around `0x00E4271C`, `0x00E427B4`, `0x00E427C0` and `0x00E427DC` retrieve these wrapper pointers; the routine around `0x00E42700` invokes the command/status wrapper and the data wrapper in the same flow. It also loads values from RAM around `0x011AD3D0` and reads small fields at offsets `0x94–0x96` from the context object before dispatching through the same wrapper pair. This is a real higher-level LCD access path, rather than an isolated pair of unused address getters. The wrappers pass the selected LCD port address, source pointer and transfer length to the common routine at `0x00E5A590`. The exact meaning of every context field, all firmware-generated bytes and the complete power-on initialization sequence remain unconfirmed.

One concrete 2-line update sequence can be read at the call site around `0x00E4271C`. It invokes the command wrapper with byte values `0x0C` and `0x80` (zero count, which the DMA helper converts into one-byte transfers), then sends 40 bytes from the runtime buffer pointed to by `*(0x011AD3D0)` through the data wrapper. It next invokes the command wrapper with `0xC0` and sends another 40 bytes from that buffer plus 40. In HD44780-compatible command terms, this enables the display with cursor/blink off, selects DDRAM address `0x00`, writes the first 40 cells, selects DDRAM address `0x40`, and writes the next 40 cells. The runtime buffer contents are not embedded in this ROM trace, so the exact characters displayed are not inferred.

The DMA0 service path is now connected to the LCD transfer queue. The common submit routine at `0x00E5A590` calls the descriptor writer at `0x00E5A41E`, which stores a 12-byte record containing the source pointer (R5), destination port address (R6), and byte count (R7), then advances the queue's write pointer. The exception service block beginning at `0x00E5A372` calls the wrapper at `0x00E5A3A2`; that wrapper clears DMA0 CHCR through `0x00E5A56C`, obtains the next queued record through `0x00E5A3E4`, and starts its transfer through `0x00E5A50C` when work is available.

The DMA0 start helper at `0x00E5A50C` sets SAR0 (`0xFFFF86C0`) from the source pointer, DAR0 (`0xFFFF86C4`) from the LCD port address, and DMATCR0 (`0xFFFF86C8`) from the byte count. It then writes `0x00031045` to CHCR0 (`0xFFFF86CC`). For a nonzero count, the inputs are passed directly as source, fixed destination and count. For a zero count, the helper stores the single byte value in R5 at scratch RAM `0x01019418`, substitutes that address as SAR0, and sets DMATCR0 to one before starting the same DMA configuration.

The SH7042 group manual decodes CHCR0 `0x00031045` as: RS=0000 (external DREQ0, dual-address mode); DS=1 (falling-edge request detection); SM=01 (increment source); DM=00 (fixed destination); TS=00 (8-bit transfer); TM=0 (cycle-steal); AM=1 and AL=1 (DACK during the write cycle, active-low); IE=1 and DE=1, with TE=0. This matches byte-stream writes from memory to the LCD-mapped destination. The CHCR bit assignments were read against Renesas SH7040/SH7042 Group Hardware Manual section 11.2.4 (printed pp. 221–224).

There is one remaining global enable prerequisite. The SH7042A DMAOR is at `0xFFFF86B0`; its DME bit 0 is the DMAC master enable, and the manual specifies a zero value after power-on reset or software standby. Setting channel CHCR0.DE alone is not sufficient: DMAOR.DME must also be 1, and the DMAOR address-error and NMI-disable flags (AE/NMIF) must be clear for the emulator's `dma_enabled()` condition. In the emulator, `sh7042_reset()` clears the SH7042 peripheral state (including DMAOR) while preserving only the external DREQ input levels. `sh7042_dreq_changed()` records a qualifying DREQ edge and rechecks the channel, but it does not set DME; with DME clear, `dma_check()` leaves the channel inactive. The traced XV firmware start helper at `0x00E5A50C` writes SAR0, DAR0, DMATCR0 and CHCR0, but not DMAOR. A further static review of the retained XV-3080 v1.11 program and mask ROM, including direct searches for the DMAOR address, its known base-relative offset, and likely I/O-base references, has not identified the firmware write that sets DME. A follow-up scan of SH-2 GBR-relative word stores found four occurrences of the `MOV.W R0,@(0x58,GBR)` encoding (effective word displacement `0xB0`), at `0x00D62AAE`, `0x00DC900E`, `0x00DCA72E` and `0x00E3F75E`. None currently establishes a DMAOR access: the first lies in a table-like region, the two `0x00DC...` occurrences are in regions whose surrounding words do not form a consistent executable path, and the `0x00E3F75E` occurrence is in the literal/data area after the function returns at `0x00E3F74A`. The confirmed startup code at `0x00E1B1B0` loads `GBR=0xFFFF8200`; with that value, the same `+0xB0` store would address `0xFFFF82B0`, not DMAOR. Direct literal occurrences of `0xFFFF8600` and `0xFFFF86B0` were not found. This narrows the search but does not exclude an indirect runtime GBR change or a table-driven peripheral write. The subsequent hardware-init function at `0x00E19FE8` loads the distinct base pointer `0xFFFF81A0` and writes only offsets `0x1A8` through `0x1B4` in its straight-line register setup (`0xFFFF8348`–`0xFFFF8354`), followed by gate-array byte registers around `0x006C002B`–`0x006C003F`; that function returns before the later startup callbacks. The startup tail then enters `0x00ECD8DC`, which passes the board-object fields at `0x010024F0` and `0x010024F4` to the expansion-slot setup helper at `0x00ECD7A8`. The adjacent routines operate on expansion-memory descriptors and address windows; this path does not expose a DMAOR write. These specific startup paths therefore do not account for DME, although they do not rule out a later indirect initialization path. The mask ROM does contain an executable `LDC R0,GBR` at `0x00002B78`, but its preceding instruction loads R0 from the saved context record at `R4+0x18`; the following instructions restore MACL, MACH, the general registers, PR and SP from that same record. This is a context-restore path, not a fixed peripheral-base initializer. The reset entry at `0x000086F0` performs the early firmware checks and transfers control through the program-flash pointer at `0x00D0D08C`; the confirmed flash startup code later sets `GBR=0xFFFF8200` at `0x00E1B1B2`. The context-restore instruction therefore does not, by itself, establish a DMAOR write. The ROM trace therefore proves that the LCD service queues and programs DMA0 transfers, but it does not yet prove that the DMAC is globally enabled on the original unit; no code change is justified until that write or an equivalent hardware initialization path is found. See the DMAOR register description in Renesas SH7040 Group Hardware Manual, Section 11.2.3.

The SH7042-family pin tables list DREQ0 on the PE0/TIOC0A pin and also as an alternate function of PA2/SCK0/DREQ0/IRQ0. The package pin numbers differ: QFP-112 uses PE0 pin 85 and PA2 pin 49; TQFP-120 uses PE0 pin 92 and PA2 pin 52. The XV-3080 service parts list identifies IC3 as `HD6437042F33`, but the exact package variant and the board-level net from the selected DREQ0-capable pin to the LCD request source have not been confirmed from the available schematic pages. Accordingly, the model's 40 µs DREQ schedule remains a software model and must not be described as a verified physical pin connection.

The XV-3080 v1.11 firmware also independently supports the emulator's `SH2_MODEL_SH7042A` selection. Its routine at `0x00E1AB52` loads the A/D control/status register address `0xFFFF8411` (ADCSR1), sets bit 5 (ADST) and writes the byte back in the RTS delay slot. The routine at `0x00E1AB5C` clears that same ADST bit. The result reader at `0x00E1AB66` loads `0xFFFF8408` (ADDRA1), reads the 16-bit conversion result, shifts it right by six, and stores the resulting 10-bit value through the RAM pointer at `0x01003170`. Renesas Section 16 identifies ADCSR1 as the A/D1 control/status register and ADDRA1 as the A/D1 result register for analog input AN4; the converted 10-bit sample occupies the upper ten bits of the 16-bit result word. This is the SH7042A mid-speed A/D register map; Section 15's high-speed A/D converter is explicitly for devices excluding the A mask. The XV-3080 ROM therefore uses the A-mask register interface, consistent with the board emulator's `SH2_MODEL_SH7042A` selection. See Renesas Hardware Manual Sections 15–16, especially 16.2.1–16.2.2. The same manual's pin-arrangement tables identify AN4 as `PF4`, which is a different MCU terminal from the DREQ0-capable `PE0` and `PA2` pins. PF4/AN4 is pin 95 on QFP-112 and pin 102 on TQFP-120. Thus the firmware's AN4 sample is not the emulated DREQ0 request line; the physical board net feeding PF4 is still unknown. The listed pin numbers are package references only, not a claim about the unconfirmed package fitted as IC3. [Renesas SH7040/SH7042 Group Hardware Manual, pin arrangement tables](https://www.renesas.com/ja/document/mah/sh7040-sh7041-sh7042-sh7043-sh7044-sh7045-group-hardware-manual?language=en&r=1054686#page=19).

The emulator-side analog input is currently a placeholder: `Xv3080::bus_read_adc()` ignores both the channel and board context and always returns `0x266`. `src/cpu/sh7042.cpp` masks the callback result to ten bits for the mid-speed ADC, then exposes the result register as `sample << 6`; the XV firmware's right-shift by six therefore recovers the constant `0x266` (614). The ROM trace confirms that AN4 is sampled, but the current board model does not provide a varying AN4 source. This is a known input-fidelity gap, not evidence that the original hardware's AN4 signal itself is fixed. The channel routing is explicit in the SH7042A implementation: `ADDRA1` at `0xFFFF8408` is the mid-speed ADC result register for ADC unit 1, result slot 0 (`IO_MS_ADDR + 8`); `adcms_tick()` computes `base = 4 * unit` and calls `adc_sample()` with channel `4` for that slot. `adc_sample()` forwards the channel to `cpu->bus.read_adc`. Thus the XV firmware's `ADDRA1` read reaches `Xv3080::bus_read_adc(user, 4)`, even though the current board callback discards the channel and returns the same constant for every input. See [`sh7042.cpp` ADC sample and unit routing](https://github.com/yayulabuki-png/s-carcass/blob/sync/upstream-master-20261229/src/cpu/sh7042.cpp#L693-L755) and [`xv3080.cpp` ADC callback](https://github.com/yayulabuki-png/s-carcass/blob/sync/upstream-master-20261229/src/board/xv3080.cpp#L235-L240).

The XV firmware's caller-side trace shows why the fixed value matters. Its sampling loop at `0x00E1AB80` repeats the ADCSR1 start/read/stop sequence eight times and updates the four-word filter state beginning at `0x01003170`. The callback at `0x00E1AB10` obtains the filtered word at `0x01003176` through `0x00E1ABF8`: that helper sets R3 to the word address, then the `MOV.W @R3,R0` at `0x00E1AC02` executes in the helper's RTS delay slot. The callback implements an inclusive 25–40 acceptance window. It copies the value to R4, compares R4 against 25 with `CMP/GE`, and the `BF` at `0x00E1AB1C` returns the original value when it is below 25. For values at least 25, it compares R4 against 40 with `CMP/GT`; the `BF` at `0x00E1AB22` branches to `MOV #1,R0` at `0x00E1AB2A` when the value is not greater than 40. Thus values from 25 through 40 inclusive return the sentinel `1`, while values below 25 or above 40 return the original filtered value. The periodic caller around `0x00E8F68C` compares that result with `1` and enqueues event value `5` when it differs. This confirms that both sides of the accepted range are checked; the earlier reading that the low side was accepted was caused by following the wrong `BF` target.

The four-word filter at `0x00E1AAC4` does more than average the ADC samples: after updating its intermediate state, it multiplies the filtered 10-bit value by 50 and divides by `0x0400` using the mask-ROM integer division helper at `0x00000A18`. The result is stored at `0x01003176` and is the value read by the callback. Let `n` be that filtered 10-bit ADC count (0–1023) and `s = floor(n × 50 / 1024)` be the scaled value. The callback returns its success sentinel `1` for scaled values 25–40 inclusive; otherwise it returns `s` unchanged. The periodic caller treats every return value other than `1` as Battery Low event value `5`. The exact partition of the entire 10-bit input range is:

| Filtered ADC count `n` | Scaled value `s` | Firmware result |
|---:|---:|---|
| 0–20 | 0 | Out of range; queues event 5 |
| 21–40 | 1 | Sentinel collision; out-of-range value is mistaken for success |
| 41–511 | 2–24 | Out of range; queues event 5 |
| **512–839** | **25–40** | **Accepted; returns success sentinel 1** |
| 840–1023 | 41–49 | Out of range; queues event 5 |

At a stable input of `614` (`0x266`), the scale produces `floor(614 × 50 / 1024) = 29`, which is inside the accepted window, so the current fixed board callback does not cause a false Battery Low message. The 21–40-count collision is a concrete false-negative band caused by reusing `1` both as the success sentinel and as a possible unchanged out-of-range result. These are exact integer ADC-count boundaries, not battery-voltage thresholds; they do not establish the analog circuit's polarity or calibration. The scale and branch behavior are visible in the retained XV-3080 v1.11 program flash and the division routine in its 256 KiB mask ROM.

The service-mode battery check independently reuses this exact firmware path. Its result descriptor around `0x00E8DBA0` references an evaluator at `0x00ECC5F0`, the result-rendering routine at `0x00E42672`, and the `OK` / `NG` status strings at `0x00D1F0DC` / `0x00D1F0E0`. The evaluator at `0x00ECC5F0` calls the filtered-value reader at `0x00E1ABF8`, then calls the same threshold callback at `0x00E1AB10` used by the periodic Battery Low annunciator. This ties the service manual's explicit SRAM-battery `OK` / `NG` test to the AN4 sampling and conversion path, rather than merely inferring the association from the user-facing warning text. It still does not identify the analog components or the copper net between the Main Board battery-sense circuit and PF4/AN4.

The event object is RAM at `0x010194C4`: the initializer at `0x00E5C208` seeds read/write pointers to the 16-byte ring buffer at object offsets +20 through +35, and the queue writer at `0x00E5C1CE` appends 16-bit event values. The queue consumer at `0x00E5C346` dequeues the event number, selects a 44-byte record at `0x00D1AD10 + 44 × event`, and passes that record into the text-message routine at `0x00E424DE`. ROM record 3 reads `User Memory Damaged`, record 4 `User Memory Write Protected`, record 5 **`Battery Low`**, and record 6 `Sync Error`; the separate caller around `0x00E8F6A6` queues code 3, consistent with this indexed message table. Event 5 is therefore specifically the firmware's Battery Low annunciation, not an arbitrary ADC-channel label. Roland's Owner's Manual says the battery preserves internal memory while power is off and that INFO > BATTERY CHECK reports `OK` or `LOW`; the Battery Low error entry identifies the same internal backup battery retaining user memory. The XV-3080 Service Notes separately state that Test Mode checks SRAM battery voltage, that `2.5–4.0 V` is the OK range, and that an NG result calls for checking `BT1`, `IC9`, `DA4`, `Q1` and `Q2` on the Main Board. The parts list identifies BT1 as the CR2032 holder, IC9 as an M5238AFP-600C JFET op amp, DA4 as an MA142WK diode array, Q1 as a 2SA1576A and Q2 as an RN1307. This corroborates the battery-monitor purpose of the warning but does not yet trace the exact analog route from that circuit to PF4/AN4 or establish its polarity and ADC calibration. Do not map AN4 to the panel volume control or substitute a guessed ADC level. References: [XV-3080 Owner's Manual, INFO / BATTERY CHECK](https://cdn.roland.com/assets/media/pdf/XV-3080_OM.pdf#page=134), [Owner's Manual, Battery Low](https://cdn.roland.com/assets/media/pdf/XV-3080_OM.pdf#page=150), [XV-3080 Service Notes](https://www.polynominal.com/roland-xv3080/roland-xv3080-service-manual.pdf).

A cross-model schematic comparison provides one additional search lead, but not a confirmed XV-3080 net connection. The June 2000 XV-5080 Service Notes identify the Main Board processor as IC3 `HD6437042AA13F` and show a battery-backed reset/power section containing BT1 (CR2032), Q1 (2SA1576A), Q2 (RN1307), DA4 (MA142WK) and IC9A (M5238AFP); the same schematic labels a battery-related signal `BATCHK` and a reset-related signal `XRST`. The schematic's text description separately lists `BATCH` among the input-protection signals in grid G–J, while `BATCHK` is listed in the battery section at grid O–R. The available extraction does not show whether those labels are one continuous net, a separate signal, or an OCR truncation; they must not be silently treated as identical. The XV-5080 service test specifies 2.5–4.0 V as the OK SRAM-battery range. Several of these component identities match the XV-3080 Main Board parts list, making `BATCHK` a useful label to search for when a legible XV-3080 schematic becomes available. However, the XV-5080 drawing is a different model, and the available schematic text extraction does not establish the exact IC3 pin carrying `BATCHK`, its polarity, or whether it uses the same SH7042A AN4/PF4 path traced in the XV-3080 firmware. It therefore does not prove that the XV-3080 uses the same net or that the two ADC calibrations are interchangeable. References: [XV-5080 Service Notes, Main Board circuit diagram, page 22](https://www.vintagesynthparts.com/wp-content/uploads/2018/01/XV-5080_SERVICE_NOTES.pdf#page=22), [XV-5080 Service Notes, SRAM battery test, page 11](https://www.vintagesynthparts.com/wp-content/uploads/2018/01/XV-5080_SERVICE_NOTES.pdf#page=11).

The XV-3080 and XV-5080 board callbacks both currently return `0x266` for every channel, while the JV-1080/JV-2080 callbacks model different channel roles using `ADC_HEALTHY_CELL = 620` and, on JV-2080, `ADC_HEALTHY_CARD = 440` with card-presence gating. Although the XV-3080 ROM trace now identifies the AN4-driven firmware warning as `Battery Low`, the numerical proximity of 614 to the JV constant 620 does not prove a shared sensor or voltage rail. The remaining hardware task is to trace the Main Board battery-sense components to PF4/AN4 and determine the analog polarity and scale.

The XV-3080 Owner's Manual identifies the front VOLUME knob as an attenuator for the A(MIX) and PHONES outputs (not OUTPUT B/C), and its rear-panel connector list contains MIDI IN/OUT/THRU and audio outputs, but no external analog-control input. The service parts list identifies the front-panel control as a dual-gang 10 kΩ rotary potentiometer with switch, specifically **VR1 on the Phones Board** (not the Main Board). The panel parts list and board-level parts list identify the same `RK0971224 10KBX2 W/SW2` rotary-pot part. This board assignment is a useful constraint: the front volume control is not itself identified as an AN4 control. The ROM event trace identifies the AN4 status check's firmware effect as `Battery Low`, and the service notes corroborate that the product monitors its SRAM backup battery; however, the actual electrical route from the Main Board battery-sense components to PF4/AN4 still needs a visual schematic continuity trace or hardware measurement. Do not infer a direct connection, polarity or calibration from the event name alone. References: [XV-3080 Owner's Manual, front and rear panels](https://static.roland.com/assets/media/pdf/XV-3080_OM.pdf#page=10); [XV-3080 Service Notes, panel and PCB parts lists](https://device.report/m/530a0c11a5471629608c3de0066a99f592ab7c44164c5a0a36dfa7e3978654a5.pdf#page=6); [XV-3080 Service Notes, circuit diagrams](https://www.polynominal.com/roland-xv3080/roland-xv3080-service-manual.pdf#page=19).

The XV-3080 service parts list calls IC3 `HD6437042F33`, while Renesas's published standard product-code table lists non-A SH7042 mask parts such as `HD6437042F28` and A-mask SH7042A parts such as `HD6437042AF28` / `HD6437042AVX16`. The exact meaning of the service-manual `F33` suffix and its relation to the A-mask silicon is not resolved by those published tables. The firmware's direct use of ADCSR1/ADDRA1 is strong evidence for the A-mask register behavior, but the exact physical chip/package marking should remain an open hardware-identification item rather than being inferred from the service BOM alone.

The XV-3080 board model currently emits a DREQ0 pulse every `XV3080_DISPLAY_REQUEST_CYCLES = 1320` SH-2 cycles. With the configured 33 MHz SH-2 clock, that is 40 µs per modelled request. The firmware's DS=1 setting requires a falling edge on the active-low DREQ0 input; the emulator represents `true` as the asserted (low) request state and therefore detects the transition into that state. The 40 µs schedule remains an emulator-side model, not an independent measurement of the original board's DREQ0 waveform.

The shared LCD peripheral accepts per-module instruction timing. The JV-1080's Optrex DMC-2079 is configured
from the DMC series' specified 250 kHz instruction table: 40 µs for normal instructions and 15.2 ms for Clear/Home.
The XV-3080's L4052B1J000 module identifies Sitronix ST7066U/ST7063C drivers and specifies a 270 kHz clock;
its ST7066U Clear/Home time is 1.52 ms, so it retains the shared 270 kHz default. The same module specification
gives 0.60×0.65 mm dots at 0.65×0.70 mm pitch; the XV-3080 glass renderer applies those horizontal/vertical
ratios only to its L4052 character grid. The Optrex DMC-2079 table lists 3.2×5.55 mm character dimensions and 0.6×0.65 mm dot dimensions,
but does not provide a separate pitch column. The nominal grid pitch is derived from the 5×8 matrix:
horizontal `(3.20−0.60)/4 = 0.65 mm`, vertical `(5.55−0.65)/7 = 0.70 mm`. The JV-1080 renderer
therefore applies horizontal dot fill `0.60/0.65 = 12/13`, vertical cell pitch `0.70/0.65 = 14/13`,
and vertical dot fill `0.65/0.70 = 13/14` while preserving its separately documented color treatment. JV-880 and Sound Canvas instances retain the prior geometry and timing until
exact module-specific evidence establishes otherwise.
The DMC-2079 controller clock itself is not specified by the JV-1080 service parts list, so its 250 kHz table
reference is used as the DMC manual's reference timing profile; the service notes do not identify the module's internal oscillator frequency.

HD44780 character blink alternates the selected glyph with a full-cell block every
379.2 ms at the emulated 270 kHz controller clock; the independent cursor underline remains visible when enabled.
The host includes the blink phase in redraw invalidation only while a powered character display has blink enabled and a valid DDRAM cursor, avoiding periodic refreshes on graphic/custom-canvas displays and while blinking is inactive.
Character codes outside CGRAM use the shared host 5×7/eighth-row table in `src/host/lcd_font.cpp`,
except for XV-3080, which uses its module-specific 5×7 L4052B1J000 map in
`src/host/lcd_font_l4052.h`. The L4052 eighth row is blank except for its 0xFF full-cell block; the cursor
underline is drawn separately. The bitmap renderer instead consumes the machine's pixel frame through
`scemu_bitmap()`; it does not convert the graphic display into text.  The JV-2080, XV-5080 and JD-990 board models use the shared Epson SED1335 controller implementation;
the JV-2080 and XV-5080 expose its 320×80 graphic frame through their fitted modules.  The SED1335
`SYSTEM SET` `M0` bit selects the character ROM source: `M0=0` selects the built-in 160-character,
5×7 CGROM, while `M0=1` selects external character-generator memory.  The character-code map automatically selects CGROM or CGRAM.  Codes `0x80–0x9F` select
CGRAM1.  Codes `0xE0–0xFF` select CGRAM2 only when `M1=1`; with `M1=0`, that range is treated as
the selected CGROM.  Thus, `M1=0` leaves CGRAM1 and CGRAM2 address regions separate and only CGRAM1
is RAM, while `M1=1` makes both ranges RAM and applies the controller's D6 correction by clearing
character-code bit 6 for CGRAM2, making the two storage regions contiguous.  The controller supports
up to 64 characters per CGRAM bank.

In external-ROM mode (`M0=1`), codes routed to CGROM read the external table from `0xF000`; in
internal-ROM mode (`M0=0`), they use the built-in 160-character 5×7 table.  The external CGROM
occupies `0xF000–0xF7FF` for `M2=0` or `0xF000–0xFFFF` for `M2=1`, for up to 256 glyphs.
The manual describes up to 192 external glyphs when CGRAM is used alongside the ROM.  `CGRAM ADR`
sets the CGRAM storage address (`SAG`); the address is formed from SAG, the routed character code,
and the row select.  Changing SAG selects another CGRAM bank, with no more than 64 characters per bank.

The character stride is 8 bytes for `M2=0` and 16 bytes for `M2=1`; the row mask selects 8 or 16
scan rows.  The renderer now follows the code-based selection: CGRAM1 always reads from SAG, CGRAM2
does so only with `M1=1` after D6 correction, and all other codes read from the CGROM selected by
`M0`.  This also preserves the JV-2080 v1.02 startup mapping below: it selects external ROM with
`M1=0`, sets `SAG=0xF000`, and loads a complete 256-glyph table at that same base.  Its CGRAM1
address window therefore aliases the corresponding part of the overlaid external table, as specified
for the more-than-192-character external-ROM layout.

The SED1335 VRAM mask is model-specific: the JV-2080 and JD-990 allocate 8 KiB (`0x2000` bytes),
while the XV-5080 retains the controller's default 32 KiB (`0x8000` bytes).  The `0xF000` external-font
window therefore aliases to backing offsets `0x1000` on the JV-2080/JD-990 and `0x7000` on the XV-5080.
These sizes agree with the service hardware: XV-5080 IC51 (SED1335F0B) is paired with IC52
(TC55257DFL-70L, 32K×8 SRAM), while JD-990 IC8 (SED1335F0B) is paired with IC7
(SRM2064M15G, 64-Kbit / 8K×8 SRAM).  The XV-5080 schematic connects the controller's display-memory
data bus to IC52 and lists the 10.000 MHz X4 crystal at IC51; the JD-990 block diagram sends 10 MHz
to IC8 and shows its 64K SRAM beside the LCD driver.  The 8 KiB and 32 KiB software masks therefore
match the fitted byte-addressable SRAM capacities rather than a generic SED1335 default.

The D6 status flag is low while the controller scans visible character clocks
and high during horizontal retrace at each line's end. Its phase is advanced at the emulated sample cadence and interpolated from the active CPU's cycle counter plus current bus wait states for status reads. Controller writes synchronize phase before timing parameters change. Only the persistent scan-phase accumulator is serialized; the sample-relative CPU-cycle interpolation state is cleared by the model's post-load callback and is re-armed at the next sample. Its scan clock advances once per emulated sample, using
`(9 × [TC/R] + 1) × [L/F]` oscillator clocks per frame (`[TC/R] = TC/R + 1`,
`[C/R] = C/R + 1`, `[L/F] = L/F + 1`). Each display-memory read cycle takes nine oscillator periods. D6 is high for exactly `[TC/R] - [C/R]` read cycles at the end of each line, so horizontal retrace lasts `9 × (TC/R - C/R)` oscillator periods. The controller's additional one-clock line adjustment remains in the D6-low portion; the status transition therefore begins one oscillator period after the visible `9 × [C/R]` display-read interval.  Cursor flashing follows the controller's `/32` and `/64` modes with an
approximately 70% on duty cycle; screen blocks follow `/32` and `/4` modes.  Flash-frame generation is tracked separately from firmware memory writes,
so a blinking screen does not continually reset the machine's boot/idle stability timer.  Its
render-invalidation counter is host-side only; the flash phase and fractional scan-clock
accumulator are optional state hints, so older save states load with the animation restarted.

The shared controller implementation currently uses a 10 MHz oscillator. The XV-5080 service schematic explicitly pairs IC51 (SED1335) with X4 (10.000 MHz), and the JD-990 block diagram routes a 10 MHz clock to IC8, which its parts list identifies as SED1335. The JV-2080 service notes identify IC4 as SED1335 and show both a 20 MHz source and 10 MHz-related circuitry, but the available extracted schematic description does not explicitly connect the latter to IC4. The 10 MHz assignment for JV-2080 is therefore retained as the shared implementation value, but its board-level clock path remains unconfirmed and should not be treated as independently verified.

The owner-retained **JV-2080 v1.02** firmware was statically traced against the SED1335 initialization sequence. Its routine at CPU address `0x0615F65C` sends `SYSTEM SET` with P1=`0x31`: `M0=1` (external CGROM), `M1=0`, and `M2=0`. The routine then sends `CGRAM ADR` with P1=`0x00`, P2=`0xF0` (SAG=`0xF000`), sets the display-memory cursor to `0xF000` with `CSRW`, and starts `MWRITE`. A byte-copy loop transfers exactly `0x800` bytes (256 eight-byte glyphs) from the ROM table referenced by SH7034 address `0x0E085628` into the SED1335 display memory at `0xF000`. The JV-2080 configures an `0x2000`-byte SED memory, so the controller address mask (`0x1FFF`) maps the `0xF000–0xF7FF` font window to backing-memory offsets `0x1000–0x17FF`; both `MWRITE` and the host glyph lookup apply that same mask. The SH7034 address mask (`0x07FFFFFF`) aliases that source to `0x06085628`, offset `0x85628` in the mapped 2 MiB program flash. This matches the emulator's external-ROM lookup, `0xF000 + (code << 3) + row`, for every 8-row code when `M2=0`. The corrected code-routing path preserves this startup: with `M1=0`, CGRAM1 codes `0x80–0x9F` use `SAG=0xF000`, which aliases the same offsets in the 256-glyph external table, while `0xE0–0xFF` continue through external CGROM. The separate `M1=1` mode is implemented from the SED1335 D6-correction rule; no owner firmware trace for that configuration has been established.

This firmware trace covers JV-2080 v1.02 only. It does not establish the configuration used by XV-5080, JD-990, other firmware revisions, or every optional external CGRAM bank arrangement. No owner ROM bytes or glyph payloads are copied into the repository. The controller behavior is cross-checked against the [Epson SED1335 Series Technical Manual, Sections 8.2.1 and 10](https://www.pacificdisplay.com/ics_app%20notes/epson/SED1335e.pdf).

The Sound Canvas custom glass uses fixed physical fields, but the source characters and bar segments still come from
its HD44780-compatible controller's visible 40-column DDRAM window.  The host applies the controller's display shift
when resolving each physical cell, including the L/R mark cell; scrolling therefore moves the segment content without
moving the glass's physical field and bar geometry.  The implementation is shared by the text fields, all sixteen
level bars, and the L/R mark state in `src/host/glass.cpp`.

The host-side character code map and its limits are documented in [`lcd_font/README.md`](lcd_font/README.md).

The panel strip's `glassH` setting controls the compact panel drawing's layout only.  It does not change the
hardware resolution or the bitmap's aspect ratio.  The full-panel glass is placed over the panel artwork, while the
compact view presents the same machine display at a size appropriate to the strip.

Hardware references:

- [JV-1080 Service Notes](https://www.synfo.nl/servicemanuals/Roland/JV-1080_SERVICE_NOTES.pdf) — display unit and 40×2 character LCD specification.
- [JV-2080 Service Notes](https://www.synfo.nl/servicemanuals/Roland/JV-2080_SERVICE_NOTES.pdf) and [Roland's JV-2080 product page](https://www.roland.com/global/products/jv-2080/) — RCM6027T-1A and 320×80 graphic LCD.
- [XV-3080 Owner's Manual](https://static.roland.com/assets/media/pdf/XV-3080_OM.pdf) — 40-character, 2-line backlit LCD.
- [Roland XV Catalog](https://cdn.roland.com/assets/media/pdf/XVCatalog.pdf) — XV-5080 320×80-dot graphic backlit LCD.
- [Epson SED1335 Series Technical Manual](https://www.pacificdisplay.com/ics_app%20notes/epson/SED1335e.pdf) — scan timing and cursor/screen-block flash-rate tables.
- [Hitachi HD44780U Datasheet](https://www.sparkfun.com/datasheets/LCD/HD44780.pdf) — character blink timing (p. 26) and the block-cursor blink illustration (p. 30).
- [Optrex DMC Series User Manual](https://users.ece.utexas.edu/~valvano/Datasheets/LCDOptrex.pdf) — the DMC-2079 40×2 module entry (p. 9) and Clear/Home execution times (Table 3.1, p. 39).
- [L4052B1J000 Delivery Specification](https://akizukidenshi.com/goodsaffix/L4052B1J000-011.pdf) — XV-3080 module dimensions, 16×16 character-pattern attachment (PDF page 11), 0.60×0.65 mm dots / 0.65×0.70 mm pitch, Sitronix driver options, and 270 kHz initialization reference.
- [Sitronix ST7066U Datasheet](https://crystage.com/pdf2/Sitronix/ST7066U.pdf) — 1.52 ms Clear/Home instruction timing at 270 kHz.
- [XV-5080 Service Notes](https://www.vintagesynthparts.com/wp-content/uploads/2018/01/XV-5080_SERVICE_NOTES.pdf) — the parts list identifies the RCM6048T-A display module and IC51 as the 10 MHz SED1335 LCD controller.
- [JD-990 Service Notes](https://www.synfo.nl/servicemanuals/Roland/JD-990_SERVICE_NOTES.pdf) — IC8 SED1335 and the 10 MHz display-clock distribution.
- [JV-2080 Service Notes](https://www.synfo.nl/servicemanuals/Roland/JV-2080_SERVICE_NOTES.pdf) — IC4 is the SED1335F0B LCD controller.
- [Renesas SH-1 SH7032/SH7034 Hardware Manual](https://www.renesas.com/en/document/mah/sh7032-sh7034-hardware-manual?language=ja&r=1054666) — DMA channel registers, CHCR request mode, DREQ edge selection, transfer size and address modes (Sections 9.2–9.3).
- [Renesas SH7040/SH7041/SH7042/SH7043/SH7044/SH7045 Group Hardware Manual](https://www.renesas.com/en/document/mah/sh7040-sh7041-sh7042-sh7043-sh7044-sh7045-group-hardware-manual?r=1054691) — SH7042A DMA0 register map and the 32-bit CHCR0 bit assignments (Sections 11.1.4 and 11.2.4).

## Sound Canvas displays

The SC-88 family's and the SC-55mkII's display is a custom glass (Roland's RCM2024T) driven by an
HD44780-compatible controller in 2-line × 40-character mode.  `scemu_lcd()` hands the host the
controller's memory: `ddram[0..39]` is line 0, `ddram[40..79]` is line 1, `cgram` holds the eight
user-defined 5×8 characters (8 bytes each, one row per byte, bits 4..0 left to right), `display_on` is
the controller's display flag and `changed` is set whenever any of it was written (clear it with
`scemu_lcd_ack()`).

Only some cells are wired to segments on the glass.  A cell is a 5×7 character (row 7 of a pattern is
never visible) unless noted.

### Line 0

| cells | segments |
|---|---|
| 0-2 | the PART field ("A01"), left column, top row |
| 3-18 | the INSTRUMENT field: number and name, 16 characters, right column, top row |
| 19 | not wired |
| 20-23 | the upper halves of the 16 level bars (see below) |
| 24-39 | not wired |

### Line 1

| cells | segments |
|---|---|
| 0-2 | LEVEL (left column, row 1) |
| 3-5 | PAN (right column, row 1) |
| 6-8 | CHORUS (right column, row 2) |
| 9-11 | REVERB (left column, row 2) |
| 12-14 | K SHIFT (left column, row 3) |
| 15-17 | MIDI CH (right column, row 3) |
| 18 | the L and R marks beside the bars: both follow pixel (x = 4, y = 0) of this cell's pattern |
| 19 | not wired |
| 20-23 | the lower halves of the 16 level bars |
| 24-39 | not wired |

### The level bars

Sixteen bars of sixteen segments each, one per part.  Cells 20-23 of each line are drawn with their
CGRAM patterns; column x of cell 20 + k is bar 5k + x (bars 0-15, so cell 23 uses columns 0 only), and
pattern row y is segment y of the upper half (line 0) or 8 + y of the lower half (line 1), counted from the top.
The firmware fills the patterns so a bar's lit segments run from the bottom.

### Characters

Codes 0-7 are the CGRAM patterns; everything else is a character of the module's own generator, which
is not a Hitachi one.  The firmwares write ASCII, and two codes beside it: `0x11` is `±`, the first
character of the SC-88 family's KEY SHIFT field while the shift is zero, and `0x1a` is the `Ⅱ` the
SC-55mkII writes in `SC-55 mkⅡ` all through its boot.

### Geometry

Positions in the driver's 720 × 272 rendering of the glass, for a host that wants the same look:

| item | position |
|---|---|
| left column x | 24 |
| right column x | 143 |
| character pitch | 35 |
| rows y | 14, 78, 142, 206 |
| dot pitch / size | 6 / 5 |
| bars: x, y, pitch x, pitch y, size | 283, 74, 26, 11, 24 × 9 |
| L mark / R mark | (254, 74) / (254, 234), 11 × 12 |

Colours the SC-88's backlight gives: background `#f8c840`, segment on `#201000`.

## The glass is slower than the memory

A host that draws the memory as it stands is sharper than the machine.  The plainest case: on the
SC-55mkII the display task repaints the instrument name over a scrolling display message whenever the
level bars move and puts the message back 63 ms later, which the response time of the real glass
swallows and a frame-rate sample does not.
