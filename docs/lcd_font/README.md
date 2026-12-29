# Character LCD glyph map

The host renderer uses the static 5×7 glyph table in `src/host/lcd_font.cpp`.  The glass renderer places those rows in a
5×8 cell: the eighth row is normally blank, with selected descenders and the full-cell block supplied separately by
`lcd_font_eighth_row()`.

This table is a host-side rendering resource.  It is not a raw character-generator ROM image, and it does not imply that
every Roland model using a character LCD has an identical character-generator chip or bit-for-bit glyph set.  The table
is shared by the models currently routed through `GLASS_CHARACTER`.  Exact per-model shape, brightness, and photo
matching still require model-specific reference captures or hardware comparison.

## Character-code ranges

| Code range | Renderer behavior |
|---|---|
| `0x00–0x0f` | Uses one of eight user-defined CGRAM glyphs.  The low three bits select the CGRAM slot, so `0x00–0x07` and `0x08–0x0f` mirror the same eight slots. |
| `0x10–0x1f` | Special symbols in the current host glyph map: bar patterns, arithmetic signs, note symbols, squares, Roman numeral II, gender signs, and arrows. Their exact per-module CGROM mapping is not verified. |
| `0x20–0x7f` | ASCII punctuation, digits and letters, plus the right- and left-arrow glyphs at `0x7e` and `0x7f`. |
| `0x80–0x9f` | Selected Japanese kanji in the shared fallback map; the XV-3080 L4052B1J000 chart marks this full range blank, so its renderer displays blanks here. |
| `0xa0` | Blank glyph. |
| `0xa1–0xdf` | Half-width Katakana in the Shift-JIS code positions. |
| `0xe0–0xff` | Greek, mathematical, and selected Latin symbols; `0xff` is the full-cell block. |

Each glyph stores seven rows, with bit 4 representing the leftmost of five columns.  The eighth row is not part of the
main table: `lcd_font_eighth_row()` adds the descenders for the selected letters and symbols, and the block glyph's
bottom row.  This lets the display renderer represent a 5×8 character cell without changing the 5×7 source table.

## XV-3080 module-specific reference

The XV-3080 service parts list identifies its fitted display as **L4052B1J000 with harness**. The module's
manufacturer delivery specification includes a 16×16 display-font chart indexed by the upper and lower four
bits of the character code. This is a model-specific reference for the XV-3080, rather than a generic HD44780
font assumption.

The chart's axes are explicit: the horizontal columns are the upper four code bits (b7–b4), and the vertical
rows are the lower four bits (b3–b0). In that address layout, the complete columns for upper nibbles **0x8 and 0x9**
are blank across all sixteen lower-nibble rows. The XV-3080 renderer now honours this verified part of the chart by
blanking codes **0x80–0x9F** only for the L4052 display. The shared fallback glyph table remains unchanged for other
models.

The remaining chart has **not yet been transcribed into a verified bitmap table**. The other code ranges still use the
shared host glyph map; a complete model-specific implementation must transcribe and verify all occupied cells,
including their five active columns, row order, code-point indexing, and reserved / blank positions, before replacing
the remaining fallback glyphs.

References:
- [XV-3080 Service Notes](https://www.polynominal.com/roland-xv3080/roland-xv3080-service-manual.pdf) — front-panel parts list, page 2, LCD L4052B1J000 with harness.
- [L4052B1J000 Delivery Specification](https://akizukidenshi.com/goodsaffix/L4052B1J000-011.pdf) — appendix, display font chart (16×16 code map).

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
