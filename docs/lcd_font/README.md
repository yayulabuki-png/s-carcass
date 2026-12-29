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
| `0x80–0x9f` | Selected Japanese kanji in the shared host fallback map; the exact L4052B1J000 character-ROM mapping is not verified. |
| `0xa0` | Blank glyph. |
| `0xa1–0xdf` | Half-width Katakana in the Shift-JIS code positions. |
| `0xe0–0xff` | Greek, mathematical, and selected Latin symbols; `0xff` is the full-cell block. |

Each glyph stores seven rows, with bit 4 representing the leftmost of five columns.  The eighth row is not part of the
main table: `lcd_font_eighth_row()` adds the descenders for the selected letters and symbols, and the block glyph's
bottom row.  This lets the display renderer represent a 5×8 character cell without changing the 5×7 source table.

## XV-3080 module-specific reference

The XV-3080 service parts list identifies its fitted display as **L4052B1J000 with harness**. The publicly
accessible [L4052B1J000 Delivery Specification](https://akizukidenshi.com/goodsaffix/L4052B1J000-011.pdf)
states that the module has a 5×7 character-generator ROM with 192 glyphs and refers to an attached
character-code / character-pattern table ("添付表参照").

However, the PDF currently available at that URL has 13 pages and does **not** contain the referenced glyph
table. It contains the module specifications, electrical information, reset sequence, and mechanical drawings.
The separate attachment containing the 192-glyph chart has not yet been located. Consequently, no code-range
or individual-glyph conclusions can be made from that PDF alone.

The XV-3080 renderer therefore continues to use the shared host glyph map, with no L4052-specific code overrides.
The exact character-ROM contents and whether the installed module revision matches the documented ROM remain
unverified. A model-specific implementation must wait for the actual character-pattern attachment or a reliable
hardware capture / ROM reference.

References:
- [XV-3080 Service Notes](https://www.polynominal.com/roland-xv3080/roland-xv3080-service-manual.pdf) — front-panel parts list, page 2, LCD L4052B1J000 with harness.
- [L4052B1J000 Delivery Specification](https://akizukidenshi.com/goodsaffix/L4052B1J000-011.pdf) — identifies 192 5×7 ROM glyphs and refers to a separate character-pattern table; the retrieved PDF does not include that attachment.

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
