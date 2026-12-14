/**************************************************************************/
/*  motion.c                                                              */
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

// Exercise the runtime loader and skinning loop with deterministic input on the host.
#include "../runtime/abi.h"

#include <assert.h>
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef uint8_t u8;
typedef uint16_t u16;
typedef uint32_t u32;
typedef struct {
	float x, y, z;
} Vec;
typedef struct {
	Vec pos;
	float rgba[4], uv[2];
} Vertex;
typedef struct {
	struct {
		u32 type, count;
	} part;
	Vertex *vertices;
} Draw;
static Draw draws[1];
static struct {
	u32 version, count, actors;
} scene = { 3, 1, 1 };
static float dx, dz;
enum { KEY_A = 1,
	KEY_B = 2,
	KEY_SELECT = 4 };
static u32 held, pressed;
#define hidKeysHeld() held
#define hidKeysDown() pressed
#define linearAlloc malloc
#define linearFree free
#define GSPGPU_FlushDataCache(ptr, size) ((void)0)
#include "../runtime/motion.h"

static void word(FILE *f, u32 val) {
	assert(fwrite(&val, 4, 1, f) == 1);
}

static FILE *fixture(void) {
	FILE *f = tmpfile();
	assert(f);
	word(f, 0x33474952);
	word(f, 1); // One palette.
	word(f, 1); // One draw.
	word(f, 2); // Two joints.
	word(f, 1); // Player.
	word(f, 4);
	for (int m = 0; m < 4; ++m) {
		word(f, m);
		word(f, 2);
		float duration = 1;
		assert(fwrite(&duration, 4, 1, f) == 1);
		for (int frame = 0; frame < 2; ++frame) {
			for (int j = 0; j < 2; ++j) {
				Joint sample = { { 1, 0, 0, m + 2 * j * frame, 0, 1, 0, 0, 0, 0, 1, 0 } };
				assert(fwrite(&sample, sizeof(sample), 1, f) == 1);
			}
		}
	}
	word(f, 0);
	word(f, 0);
	word(f, 2);
	Influence weights[] = { { { 0, 1 }, { 128, 127 } }, { { 1 }, { 255 } } };
	u16 indices[] = { 0, 1, 0 };
	assert(fwrite(weights, sizeof(weights), 1, f) == 1);
	assert(fwrite(indices, sizeof(indices), 1, f) == 1);
	rewind(f);
	return f;
}

int main(void) {
	FILE *f = fixture();
	draws[0].part.type = 1;
	draws[0].part.count = 3;
	draws[0].vertices = calloc(3, sizeof(Vertex));
	assert(draws[0].vertices);
	draws[0].vertices[1].pos.x = 4;
	assert(load_motion(f, 65536));
	reset_motion();
	animate(.25f);
	assert(fabsf(draws[0].vertices[0].pos.x - .5f * 127 / 255) < .00001f);
	assert(draws[0].vertices[0].pos.x == draws[0].vertices[2].pos.x);
	assert(draws[0].vertices[1].pos.x == 4.5f);
	dx = .05f;
	animate(.03f);
	assert(palettes[0].mode == 1 && palettes[0].transition > 0);
	assert(draws[0].vertices[1].pos.x > 4.5f && draws[0].vertices[1].pos.x < 5.06f);
	dx += .01f;
	held = KEY_B;
	animate(.03f);
	assert(palettes[0].mode == 2);
	pressed = KEY_A;
	animate(.03f);
	assert(palettes[0].mode == 3);
	pressed = held = 0;
	for (int i = 0; i < 40; ++i) {
		animate(.03f);
	}
	assert(palettes[0].mode == 0);
	dx = dz = 0;
	reset_motion();
	animate(.25f);
	assert(draws[0].vertices[1].pos.x == 4.5f);
	free_motion();
	// Corrupt an index and ensure the loader refuses it before skinning.
	memset(palettes, 0, sizeof(palettes));
	memset(skins, 0, sizeof(skins));
	assert(fseek(f, -2, SEEK_END) == 0);
	assert(fputc(3, f) == 3);
	rewind(f);
	assert(!load_motion(f, 65536));
	free_motion();
	fclose(f);
	free(draws[0].vertices);
	puts("Rig loading, weighted deformation, blending, locomotion, jump, reset and invalid remap passed.");
	return 0;
}
