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
| `0x80–0x9f` | Selected Japanese kanji in the shared host fallback map; the XV-3080 L4052B1J000 chart marks this entire code range blank, and the XV-3080 renderer now honors that range. |
| `0xa0` | Blank glyph. |
| `0xa1–0xdf` | Half-width Katakana in the Shift-JIS code positions. |
| `0xe0–0xff` | Greek, mathematical, and selected Latin symbols; `0xff` is the full-cell block. |

Each glyph stores seven rows, with bit 4 representing the leftmost of five columns.  The eighth row is not part of the
main table: `lcd_font_eighth_row()` adds the descenders for the selected letters and symbols, and the block glyph's
bottom row.  This lets the display renderer represent a 5×8 character cell without changing the 5×7 source table.

## XV-3080 L4052B1J000 module-specific reference

The XV-3080 service parts list identifies its fitted display as **L4052B1J000 with harness**. The manufacturer's
[L4052B1J000 Delivery Specification](https://akizukidenshi.com/goodsaffix/L4052B1J000-011.pdf) contains the
previously missed attachment **"表示フォント一覧" (Display Font List)** on PDF page 11 (zero-based page index 10).
It is a 16×16 character-code / glyph-pattern chart. The horizontal axis is the upper four code bits; the vertical
axis is the lower four bits. Each address cell contains the module's printed dot pattern or an explicitly blank
grid. The specification states that the module has 192 5×7 CGROM glyphs and eight programmable CGRAM glyphs.

The chart has now been located and its address axes have been read directly: upper four bits run horizontally
and lower four bits vertically. The two complete columns for upper nibbles **0x8 and 0x9** contain only unlit
grid cells in all sixteen lower-nibble rows. The XV-3080 renderer therefore treats **0x80–0x9F as blank**, while
retaining the shared fallback glyphs for other models. Cursor underline and blink overlays remain independent of
the character bitmap.

The remaining occupied chart cells have **not yet been transcribed into a full verified bitmap table**. All other
L4052 addresses still use the shared host glyph map pending a complete cell-by-cell transcription and cross-check
against the chart's 5×7 dot rows.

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
attached chart and do not establish which suffix was installed in the XV-3080. The verified 0x80–0x9F blank range
comes from the L4052 chart, not from guessing the controller suffix. The remaining bitmap table still needs
cell-by-cell transcription; the hardware suffix remains a separate identification question.

References:
- [XV-3080 Service Notes](https://www.polynominal.com/roland-xv3080/roland-xv3080-service-manual.pdf) — front-panel parts list, page 2, LCD L4052B1J000 with harness.
- [L4052B1J000 Delivery Specification](https://akizukidenshi.com/goodsaffix/L4052B1J000-011.pdf) — 16×16 character-pattern attachment (PDF page 11), 5×7 / 192-glyph CGROM, and physical dot geometry.
- [Sitronix ST7066U Datasheet](https://www.crystalfontz.com/controllers/Sitronix/ST7066U/438) — lists ROM code variants 0A, 0B and 0E and supplies separate character-pattern tables (pages 13–15).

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
