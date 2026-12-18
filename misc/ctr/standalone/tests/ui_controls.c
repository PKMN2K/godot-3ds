/**************************************************************************/
/*  ui_controls.c                                                         */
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

// Host-side input checks only. Include the actual command handler used by
// both combat engines. No game, textures or emulator are started here.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>

#include "../ui_slots.h"

typedef uint16_t Pixel;
enum { KEY_A = 1,
	KEY_TOUCH = 2,
	KEY_UP = 4,
	KEY_DOWN = 8,
	KEY_LEFT = 16,
	KEY_RIGHT = 32,
	WHITE = 0xffff,
	NIGHT = 1 };
static Pixel *top;
static const uint8_t *ui_pixels[UI_COUNT];
static uint8_t ui_ink[UI_COUNT];
static int min2(int x, int y) {
	return x < y ? x : y;
}
static int max2(int x, int y) {
	return x > y ? x : y;
}
static int lcd_index(int x, int y) {
	return x * 240 + 239 - y;
}

#include "../ui_art.h"

static void tap(int x, int y, int expected) {
	int choice = -1;
	uint32_t result = ui_command_input(KEY_TOUCH, x, y, &choice);
	assert(choice == expected);
	assert(result == (expected < 0 ? 0 : KEY_A));
}

int main(void) {
	tap(0, 176, 1);
	tap(105, 239, 1);
	tap(106, 239, -1);
	tap(214, 176, 2);
	tap(319, 239, 2);
	tap(213, 239, -1);
	tap(110, 190, 3);
	tap(209, 239, 3);
	tap(160, 187, 0);
	tap(160, 188, -1);
	tap(160, 25, -1);
	tap(-1, 180, -1);
	tap(320, 180, -1);
	tap(160, 240, -1);
	int choice = 0;
	assert(ui_command_input(KEY_LEFT, 0, 0, &choice) == 0 && choice == 1);
	assert(ui_command_input(KEY_RIGHT, 0, 0, &choice) == 0 && choice == 3);
	assert(ui_command_input(KEY_RIGHT, 0, 0, &choice) == 0 && choice == 2);
	assert(ui_command_input(KEY_UP, 0, 0, &choice) == 0 && choice == 0);
	return 0;
}
