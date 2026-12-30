#ifndef SCEMU_LCD_H
#define SCEMU_LCD_H

#include <array>
#include <cstdint>
#include "scemu/scemu.h"

namespace scemu::core
{
class StateRegistry;
}

namespace scemu::periph
{

/* Shared 8-bit character-LCD controller model; its command interface is HD44780-compatible. */

constexpr int LCD_DDRAM_SIZE = 0x80;
constexpr uint32_t LCD_CYCLE_NS = 3704u;                 /* 270 kHz controller clock */
constexpr uint32_t LCD_BUSY_SHORT_CYCLES = 10u;
constexpr uint32_t LCD_BUSY_LONG_CYCLES = 410u;          /* 1.52 ms at 270 kHz */
/* The Optrex DMC-2079 instruction table specifies 15.2 ms / 40 us at 250 kHz. */
constexpr uint32_t LCD_DMC_CYCLE_NS = 4000u;
constexpr uint32_t LCD_DMC_BUSY_LONG_CYCLES = 3800u;

/* the display's two lines of 40 as text, a character outside printable ASCII shown as '?' */
class Lcd
{
public:
	void init(uint32_t cycle_ns = LCD_CYCLE_NS, uint32_t long_busy_cycles = LCD_BUSY_LONG_CYCLES);
	void reset();
	void command(uint8_t data);
	void data(uint8_t data);
	uint8_t read_status() const;
	uint8_t read_data();
	void advance(uint32_t ns);
	void state(core::StateRegistry *reg);

	scemu_lcd_t out;
	std::array<uint8_t, LCD_DDRAM_SIZE> ddram;
	uint8_t address;
	bool cgram_mode;
	bool increment;
	bool entry_shift;
	bool two_line;
	uint8_t display_shift;
	uint32_t cycle_ns;
	uint32_t long_busy_cycles;
	uint32_t busy_ns;
};

void lcd_text(const scemu_lcd_t *out, char line1[41], char line2[41]);
/* whether either line holds the text */
bool lcd_shows(const scemu_lcd_t *out, const char *text);

}

#endif
