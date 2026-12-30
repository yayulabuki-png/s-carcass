#ifndef SCEMU_SED1335_H
#define SCEMU_SED1335_H

#include <array>
#include <cstdint>
#include <cstddef>

namespace scemu::core
{
class StateRegistry;
}

namespace scemu::periph
{

/* Epson SED1335 LCD controller with the 32 kB of display memory the XV-5080 gives it. */

constexpr uint32_t SED1335_MEMORY_SIZE = 0x8000u;

class Sed1335
{
public:
	void init();
	void reset();
	/* a smaller display memory than the 32 kB, a power of two the addresses wrap at */
	void set_memory_size(unsigned size);
	/* The two ports of the chip: A0 low is the data port, A0 high the command and status port. */
	void write_command(uint8_t data);
	void data_write(uint8_t data);
	uint8_t data_read();
	uint8_t status() const;
	uint8_t status_at(uint64_t cpu_cycles) const;
	/* CPU-cycle position in the current sample for precise display-status polling. */
	void begin_sample(uint32_t sample_rate, uint64_t cpu_cycle_base, uint32_t cpu_cycle_budget);
	void sync_cpu_cycles(uint64_t cpu_cycles);
	/* Drop non-serialized CPU/sample interpolation state after loading a machine state. */
	void after_state_load();
	/* Advance the LCD scan/flash clock by one emulated audio sample. */
	void frame(uint32_t sample_rate);
	/* What the glass shows: width x height dots, one byte a dot, 255 a dark dot and 0 a clear one, rows width bytes
	 * apart.  Anything the chip does not scan reads zero. */
	void render(uint8_t *dots, unsigned width, unsigned height) const;
	void state(core::StateRegistry *reg);

	std::array<uint8_t, SED1335_MEMORY_SIZE> memory;

	uint8_t command;
	uint8_t index;
	uint8_t staged;

	bool display_on;
	bool sleeping;

	uint8_t m0, m1, m2, ws, iv, wf;
	uint8_t fx, fy;
	uint8_t cr, tcr, lf;
	uint16_t ap;
	uint16_t sad[4];
	uint8_t sl[2];
	uint16_t sag;
	uint8_t hdot;
	uint16_t cursor;
	uint8_t direction;
	uint8_t crx, cry, cm;
	uint8_t fc;
	uint8_t fp;
	uint8_t mx, dm, ov;

	uint32_t generation;
	uint32_t flash_generation;
	uint32_t flash_phase;
	uint64_t flash_accumulator;
	uint64_t scan_accumulator;
	uint64_t scan_step;
	uint64_t scan_cpu_base;
	uint32_t scan_cpu_budget;
	uint64_t scan_cycles_whole;
	uint32_t scan_cycles_fraction_q32;
	bool scan_active;
	uint16_t mask;
};

}

#endif
