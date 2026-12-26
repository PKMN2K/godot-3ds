/**************************************************************************/
/*  move_presentation.h                                                   */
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

#ifndef MOVE_PRESENTATION_H
#define MOVE_PRESENTATION_H
#include <stdint.h>
static inline bool regular_move(int id, int routine) {
	return (id >= 0 && (id <= 621 || (id >= 659 && id <= 694) || (id >= 704 && id <= 718) || (id >= 720 && id <= 722))) && ((routine >= 0 && routine <= 411) || routine == 419);
}
struct MoveCue {
	uint16_t start, end, tile, role, first, count, group, scale;
	uint32_t rgb;
};
struct MoveVertex {
	int8_t x, y, z;
	uint8_t u, v, pad[3];
};
// Read-only, word-aligned MFX1. All arrays are bounds-checked before the
// battle renderer or audio mixer can retain a pointer into the resident world.
struct MovePresentation {
	uint32_t magic, frames, count, vertices, indices, samples, impact, reserved;
	const uint8_t *atlas() const { return reinterpret_cast<const uint8_t *>(this + 1); }
	const MoveCue *cues() const { return reinterpret_cast<const MoveCue *>(atlas() + 32768); }
	const MoveVertex *points() const { return reinterpret_cast<const MoveVertex *>(cues() + count); }
	const uint16_t *faces() const { return reinterpret_cast<const uint16_t *>(points() + vertices); }
	const int8_t *audio() const { return reinterpret_cast<const int8_t *>(faces() + ((indices + 1) & ~1u)); }
	bool valid(unsigned size) const {
		if (size < 32800 || size > 393216 || magic != 0x3158464d || frames < 2 || frames > 360 || !count || count > 512 || vertices > 65535 || indices > 65535 || samples > 144000 || !impact || impact >= frames || reserved) {
			return false;
		}
		if (size != 32800 + count * 20 + vertices * 8 + ((indices * 2 + 3) & ~3u) + ((samples + 3) & ~3u)) {
			return false;
		}
		for (unsigned k = 0; k < count; k++) {
			const MoveCue &c = cues()[k];
			if (c.start >= c.end || c.end > frames || c.tile > 15 || c.role > 3 || c.scale > 400 || c.count % 3 || c.first + c.count > indices) {
				return false;
			}
		}
		for (unsigned k = 0; k < indices; k++) {
			if (faces()[k] >= vertices) {
				return false;
			}
		}
		return true;
	}
};
static_assert(sizeof(MovePresentation) == 32 && sizeof(MoveCue) == 20 && sizeof(MoveVertex) == 8, "MFX1 layout");
#endif // MOVE_PRESENTATION_H
