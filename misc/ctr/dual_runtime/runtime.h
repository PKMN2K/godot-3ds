#pragma once
#include <stdint.h>

// Implement this callback. Redraw both RGB565 buffers, then return nonzero to quit.
// Touch coordinates are (-1, -1) while the pen is up.
int play(uint16_t *top, uint16_t *bottom, uint32_t held, int touch_x, int touch_y);

static inline int lcd_index(int x, int y) {
    return x * 240 + 239 - y;
}

// The caller owns the returned buffer. Failure returns NULL with length zero.
void *asset_load(int *length);

// Override save_path with an absolute SD path, for example "/my-game.sav".
extern const char save_path[];
int save_data(void *buffer, int size, int write);
