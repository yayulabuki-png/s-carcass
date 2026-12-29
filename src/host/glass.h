/* The unit's display as the editor's glass shows it, for scgui's editor and scemu-cli's: RGBA as a canvas keeps it.
 * `pitch` is the horizontal dot-pitch in whole pixels (1 for one pixel per horizontal pitch); modules with a different
 * vertical pitch or dot shape apply their own vertical scale. Dots are smaller than their pitch by the glass's gap,
 * their edges covering pixels in part so that gaps fade rather than vanish at a small pitch. The XVs' and JVs'
 * glasses are opaque, with unlit dots faintly there, or `clear`, dots alone over a clear glass for panel artwork to
 * show through. Sound Canvases are always clear, with lit dots alone (the panel drawing has the unlit ones), laid out
 * as the panel's cells, fields and level bars. A glass whose backlight is off (scemu_backlight) is drawn dark, opaque.
 * Not the library's. */
#ifndef SCEMU_GLASS_H
#define SCEMU_GLASS_H

#include <stdbool.h>
#include <stdint.h>
#include "scemu/scemu.h"

/* the most pixels a glass has: a larger pitch is taken down to the largest that fits */
#define SCEMU_GLASS_PIXELS (1 << 21)
#define SCEMU_GLASS_PITCH_MAX 32

namespace scemu::host
{

/* the glass grid size at one horizontal pitch pixel, 0 by 0 for a model without one */
void scemu_glass_size(const char *model, int *width, int *height);
/* the glass blank, before the machine runs */
void scemu_glass_blank(const char *model, int pitch, bool clear, uint8_t *rgba, int *width, int *height);
/* the machine's display now, `blink` the phase of the cursor's blink; false where it cannot be read */
bool scemu_glass(scemu_t *m, const char *model, bool blink, int pitch, bool clear, uint8_t *rgba, int *width,
                 int *height);

/* what a panel drawing shows of the glass beside its dots: whether the display is on (its unlit glass shown while it
 * is off) and whether the Sound Canvases' L and R marks are lit; false for a model without a glass */
bool scemu_glass_state(scemu_t *m, const char *model, bool *display_on, bool *marks);

}

#endif
