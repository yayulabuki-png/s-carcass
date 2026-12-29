# Character LCD glyph map

The shared host fallback font is the static 5×7 glyph table in `src/host/lcd_font.cpp`. XV-3080 uses the
separate, module-specific 192-address L4052B1J000 table in `src/host/lcd_font_l4052.h`; the switch is made only
for the `xv3080` character glass. Other character-LCD models continue to use the shared fallback.

The renderer places seven glyph rows in a 5×8 character cell. The eighth row is normally blank, with the shared
fallback's selected descenders and full-cell block supplied by `lcd_font_eighth_row()`. The L4052 font is 5×7;
its eighth row remains blank except for the 0xFF full-cell block, and the controller's underline cursor is applied
independently. CGRAM characters 0x00–0x0F continue to come directly from the emulated LCD's eight RAM glyph slots.

The shared fallback is not a raw CGROM dump for every Roland model. The L4052 table, by contrast, is transcribed
from the XV-3080 module's own manufacturer chart. Exact glass brightness, dot rendering, and hardware-photo matching
remain separate visual-validation tasks.

## Character-code ranges

| Code range | XV-3080 L4052B1J000 | Other shared-fallback models |
|---|---|---|
| `0x00–0x0f` | CGRAM: eight user-defined glyphs; low three bits select a slot, so `0x00–0x07` and `0x08–0x0f` mirror the same slots. | Same CGRAM behavior. |
| `0x10–0x1f` | Blank CGROM addresses. | Uses the shared host fallback's special low-code symbols. |
| `0x20–0x7f` | L4052 module-specific 5×7 glyph table. `0x20` is the blank space character. | Shared host ASCII / arrow table. |
| `0x80–0x9f` | Blank CGROM addresses (both complete upper-nibble columns 8 and 9). | Selected Japanese kanji and module symbols in the shared fallback map. |
| `0xa0` | Blank CGROM address. | Blank glyph. |
| `0xa1–0xdf` | L4052 module-specific glyph table, including the half-width Katakana region. | Shared fallback half-width Katakana table. |
| `0xe0–0xff` | L4052 module-specific glyph table; `0xfe` is blank and `0xff` is the full-cell block. | Shared fallback Greek, mathematical, and selected Latin symbols. |

The manufacturer chart provides 192 CGROM address positions: `0x20–0x7f` and `0xa0–0xff`. All 192 positions are
transcribed in `src/host/lcd_font_l4052.h`. Three of those addresses have blank bitmaps (`0x20`, `0xa0`, and
`0xfe`), leaving 189 visibly populated glyphs. The 64 addresses in `0x00–0x1f` and `0x80–0x9f` are blank in
CGROM; `0x00–0x0f` are overlaid by CGRAM at runtime.

Each glyph stores seven rows, top to bottom, with bit 4 representing the leftmost of five columns. For L4052, the
eighth row is blank except for the `0xff` full-cell block. The underline cursor is overlaid independently, rather
than being baked into the character ROM bitmap.

## XV-3080 L4052B1J000 module-specific reference

The XV-3080 service parts list identifies its fitted display as **L4052B1J000 with harness**. The manufacturer's
[L4052B1J000 Delivery Specification](https://akizukidenshi.com/goodsaffix/L4052B1J000-011.pdf) contains the
previously missed attachment **"表示フォント一覧" (Display Font List)** on PDF page 11 (zero-based page index 10).
It is a 16×16 character-code / glyph-pattern chart. The horizontal axis is the upper four code bits; the vertical
axis is the lower four bits. Each address cell contains the module's printed dot pattern or an explicitly blank
grid. The specification states that the module has 192 5×7 CGROM glyphs and eight programmable CGRAM glyphs.

The chart's address axes were transcribed directly: upper four code bits run horizontally and lower four
bits vertically. The module table contains 192 CGROM addresses (`0x20–0x7f` and `0xa0–0xff`) and eight
programmable CGRAM slots. All 192 CGROM address cells have now been transcribed into the XV-3080-only table
`src/host/lcd_font_l4052.h`. The extracted `0x41` bitmap matches the expected 5×7 capital A and `0x30`
matches the 5×7 digit zero; the full-cell block at `0xff` and explicit blank entries were also checked.

The complete blank CGROM columns are upper nibbles **0x0, 0x1, 0x8, and 0x9**. Runtime CGRAM takes precedence for
`0x00–0x0f`; `0x10–0x1f` and `0x80–0x9f` render blank for XV-3080. Within the 192-address CGROM region,
`0x20`, `0xa0`, and `0xfe` are also explicitly blank. Other character-LCD models retain the shared fallback
font. Cursor underline and blink overlays remain independent of the L4052 glyph bitmap.

### Verified L4052 physical geometry

The same delivery specification gives the active-dot geometry (horizontal × vertical):
- Dot size: **0.60 × 0.65 mm**.
- Dot pitch: **0.65 × 0.70 mm**.
- Visible area: **154.4 × 15.8 mm**; module outline: **182.0 × 33.5 mm**.

The XV-3080 glass renderer now applies the measured pitch and dot-size ratios to the L4052 character grid only.
The horizontal pitch remains the host's scale unit; the vertical pitch is 14/13 of it, with independent horizontal
and vertical dot fill ratios. Other model renderers retain their existing geometry.

### Sitronix controller-ROM candidates

The L4052B1J000 specification lists the controller-driver options **ST7063C, ST7066U**, without identifying
which controller suffix / CGROM variant is fitted. The module-specific attached 16×16 character-pattern chart is
the source for the verified L4052 code map; a separate Sitronix ST7066U datasheet publishes three controller CGROM variants:
- **ST7066U-0A** — English / Japan.
- **ST7066U-0B** — English / European.
- **ST7066U-0E** — English / European.

These controller tables are useful cross-check references, but they do not replace the L4052 module-specific
attached chart and do not establish which suffix was installed in the XV-3080. The complete table now implemented
comes from the L4052 chart itself; the ST7066U suffix remains a separate hardware-identification question.

References:
- [XV-3080 Service Notes](https://www.polynominal.com/roland-xv3080/roland-xv3080-service-manual.pdf) — front-panel parts list, page 2, LCD L4052B1J000 with harness.
- [L4052B1J000 Delivery Specification](https://akizukidenshi.com/goodsaffix/L4052B1J000-011.pdf) — 16×16 character-pattern attachment (PDF page 11), 5×7 / 192-glyph CGROM, and physical dot geometry.
- [Sitronix ST7066U Datasheet](https://www.crystalfontz.com/controllers/Sitronix/ST7066U/438) — lists ROM code variants 0A, 0B and 0E and supplies separate character-pattern tables (pages 13–15).

## JV-1080 DMC-2079 module reference

The JV-1080 service parts list identifies the fitted character display as **DMC2079 NBU-LY-B-4**. The Optrex
DMC-series manual's DMC-2079 entry specifies a 40-character × 2-line, 5×8 display with a 142.5 × 16.5 mm
viewing area, 3.2 × 5.55 mm character cells, 0.60 × 0.65 mm dots, and a 172.0 × 33.5 × 15.5 mm module
outline. These are useful physical reference values, but they do not by themselves establish the renderer's
exact dot pitch or inter-character gap; those should be measured from the module drawing or a square-on capture
before changing the JV-1080 glass scale.

The Optrex DMC-series manual's DMC-2079 product row specifies a 40×2, 5×8 module and lists these available
variant suffixes: **LY1**, **NB-LY-B**, and **NY-LY-B**. The Roland service parts list names the fitted unit
**DMC2079 NBU-LY-B-4**. The similar suffix is useful identification evidence, but the manual does not tie any of
those suffixes to a particular character bitmap or identify the exact CGROM contents shipped in this service
part. The series manual's Table 5.3 is explicitly the *standard* character-font table; the same manual says that
custom CGROM tables can be supplied. The standard table is therefore a comparison reference, not proof of the
JV-1080's fitted glyph set.

For the 40×2 DMC-2079 row, the manual gives a 172.0 × 33.5 × 15.5 mm module, a 142.5 × 16.5 mm viewing area,
3.2 × 5.55 mm character cells, and 0.60 × 0.65 mm dots. It does **not** specify the horizontal/vertical dot pitch
or the character generator's code-to-bitmap table for the exact NBU-LY-B-4 part. Do not infer dot pitch from the
L4052B1J000's XV-3080 values, and do not select the generic DMC standard ROM table as the JV-1080's exact ROM
without a verified module-specific capture or dump.

Accordingly, src/host/lcd_font.cpp remains a clearly labelled host fallback for JV-1080. A future JV-1080-specific
map should be added only when the exact address chart, matching module suffix, or a lawful known-code display
capture establishes the bitmap and code ordering.

References:
- [JV-1080 Service Notes](https://www.synfo.nl/servicemanuals/Roland/JV-1080_SERVICE_NOTES.pdf) — service parts list identifies LCD unit DMC2079 NBU-LY-B-4 (part 00452978).
- [Optrex DMC Series User Manual](https://users.ece.utexas.edu/~valvano/Datasheets/LCDOptrex.pdf) — DMC-2079 dimensions and the DMC-series standard/custom CGROM description.

## Model-specific verification status

The table covers the code values currently consumed by the emulated character displays.  Static table coverage and
successful Windows compilation do not establish exact visual fidelity to every physical LCD module.  In particular,
the following remain separate hardware-validation tasks:

- Compare representative glyphs, including descenders, punctuation, Katakana, and the custom low-code symbols, against
  clear photographs or captures from each supported hardware model.
- Confirm whether JV-1080, XV-3080, JV-880, SD-80/90, and M1R use the same glyph mapping where they share this renderer.
- Compare dot pitch, inter-character spacing, backlight color, glass opacity, and unlit-dot behavior against the
  corresponding panel revisions.

No character-generator ROM binary is included in this repository.  The table is retained as ordinary source code and
can be refined from lawful reference captures without adding ROM data to build artifacts.
