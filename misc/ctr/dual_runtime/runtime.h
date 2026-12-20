/**************************************************************************/
/*  runtime.h                                                             */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/
/* Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md). */
/* Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.                  */
/*                                                                        */
/* Permission is hereby granted, free of charge, to any person obtaining  */
/* a copy of this software and associated documentation files (the        */
/* "Software"), to deal in the Software without restriction, including    */
/* without limitation the rights to use, copy, modify, merge, publish,    */
/* distribute, sublicense, and/or sell copies of the Software, and to     */
/* permit persons to whom the Software is furnished to do so, subject to  */
/* the following conditions:                                              */
/*                                                                        */
/* The above copyright notice and this permission notice shall be         */
/* included in all copies or substantial portions of the Software.        */
/*                                                                        */
/* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,        */
/* EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF     */
/* MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. */
/* IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY   */
/* CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,   */
/* TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE      */
/* SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.                 */
/**************************************************************************/

#ifndef RUNTIME_H
#define RUNTIME_H

#include <stdint.h>

// Return 0 to present both RGB565 buffers, PLAY_HOLD to keep the current
// pair on screen for another refresh, or any other value to quit.
enum { PLAY_HOLD = -1 };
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

#endif // RUNTIME_H
