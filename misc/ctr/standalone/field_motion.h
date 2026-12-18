/**************************************************************************/
/*  field_motion.h                                                        */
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

#ifndef FIELD_MOTION_H
#define FIELD_MOTION_H

// Areas 8 and 17 in a/0/1/4. Pitch is in degrees, shift is parallel to the
// view plane. The static editor presets use one endpoint of each area cue.
typedef struct {
	float pitch, distance, shift;
} FieldView;
static const FieldView views[] = {
	{ 40.74f, 254.45f, 15.85f }, { 18.98f, 233.11f, 25.75f },
	{ 47.38f, 304.96f, 15.85f }, { 65.02f, 304.96f, 15.85f }
};
// Positions in tile units. D-pad actions complete a whole cell, whereas the
// Circle Pad can stop between cell centers. Save files keep the occupied cell.
typedef struct {
	uint64_t stamp;
	FieldView view;
	int preset, transition;
	float x, z, focus_x, focus_z, follow, boost;
	float heading, cycle;
	int dx, dz, turn, align;
	bool moving;
} Walker;
static Walker walk;
static void arrive(void);
static void locate_walker(void) {
	step = 0;
	running = false;
	walk = (Walker){ .stamp = motion_clock, .preset = viewPreset, .view = views[viewPreset], .x = game.x, .z = game.y, .focus_x = game.x, .focus_z = game.y, .follow = .15f, .heading = face * 1.57079633f };
}
static void follow_player(void) {
	if (walk.preset != viewPreset) {
		walk.preset = viewPreset;
		walk.transition = viewPreset == 0 || viewPreset == 2 ? 30 : 15;
	}
	if (walk.transition) {
		const FieldView *to = views + viewPreset;
		walk.view.pitch += (to->pitch - walk.view.pitch) / walk.transition;
		walk.view.distance += (to->distance - walk.view.distance) / walk.transition;
		walk.view.shift += (to->shift - walk.view.shift) / walk.transition;
		--walk.transition;
	}
	float u = walk.x - walk.focus_x, v = walk.z - walk.focus_z;
	// The initial response in the field trace is 15% per 30 Hz tick.
	// Approximate the subsequent catch-up from the measured tracking error.
	float lag = sqrtf(u * u + v * v);
	float demand = fminf(.30f, fmaxf(0.f, (lag - .60f) * .72f));
	walk.boost += (demand - walk.boost) * .12f;
	walk.follow += (.15f + walk.boost - walk.follow) * .08f;
	walk.focus_x += u * walk.follow;
	walk.focus_z += v * walk.follow;
}
static int walk_period(bool dash) {
	// Rev 2 field speeds are in units per tick, 18 units per cell.
	// Keep the standalone travel modes at a single speed each.
	if (travel == 3 || travel == 4) {
		return travel == 3 ? 3 : 6;
	}
	return dash ? 4 : 7;
}
static void advance_stride(float x, float z) {
	float dx = x - walk.x, dz = z - walk.z;
	walk.moving = dx != 0 || dz != 0;
	walk.cycle += sqrtf(dx * dx + dz * dz);
	if (walk.cycle >= 2.f) {
		walk.cycle -= 2.f;
	}
	walk.x = x;
	walk.z = z;
}
static void face_direction(float dx, float dz) {
	walk.heading = atan2f(dx, dz);
	face = fabsf(dx) > fabsf(dz) ? (dx > 0 ? 1 : 3) : (dz > 0 ? 0 : 2);
}
static void stick_step(float dx, float dz, float pressure, bool dash) {
	// Normalize before applying speed. The pad has a slow band for stalking.
	float r = sqrtf(dx * dx + dz * dz);
	dx /= r;
	dz /= r;
	face_direction(dx, dz);
	running = dash;
	float speed = 1.f / walk_period(dash);
	if (travel != 3 && pressure < .56f) {
		speed = (.16f + fmaxf(0, pressure - .37f) * 1.7f) / 18.f;
		running = false;
	} else {
		speed *= fminf(1.f, pressure / .95f);
	}
	float x = walk.x + dx * speed, z = walk.z + dz * speed;
	int i = floorf(x + .5f), j = floorf(z + .5f);
	// Test both edges before a diagonal change. Slide along a clear edge.
	if (i != game.x && !can_walk(i, game.y)) {
		i = game.x;
		x = walk.x;
	}
	if (j != game.y && !can_walk(game.x, j)) {
		j = game.y;
		z = walk.z;
	}
	if (i != game.x && j != game.y && !can_walk(i, j)) {
		return;
	}
	advance_stride(x, z);
	if (i != game.x || j != game.y) {
		game.x = i;
		game.y = j;
		arrive();
	}
}
static void field_tick(uint32_t held, circlePosition pad) {
	bool continuous = walk.moving;
	walk.moving = false;
	if (!step) {
		bool dash = travel != 3 && travel != 4 && (held & KEY_B) && (maps[game.map].flags & RUN_OK);
		float x = pad.dx, z = -pad.dy;
		float pressure = sqrtf(x * x + z * z) / 156.f;
		if (pressure >= .28f && !walk.align) {
			float c = cosf(orbit), s = sinf(orbit);
			walk.turn = 0;
			stick_step(x * c + z * s, z * c - x * s, pressure, dash);
			return;
		}
		int dx = !!(held & KEY_DRIGHT) - !!(held & KEY_DLEFT), dz = !!(held & KEY_DDOWN) - !!(held & KEY_DUP);
		if (!dx && !dz && !walk.align) {
			walk.turn = 0;
			running = false;
			return;
		}
		if (walk.align || walk.x != game.x || walk.z != game.y) {
			if (!walk.align) {
				walk.align = 4;
			}
			advance_stride(walk.x + (game.x - walk.x) / walk.align, walk.z + (game.y - walk.z) / walk.align);
			if (!--walk.align) {
				walk.x = game.x;
				walk.z = game.y;
			}
			return;
		}
		// A simultaneous D-pad chord resolves to a cardinal direction.
		if (dx && dz) {
			dz = 0;
		}
		int turns = (int)floorf(orbit / 1.57079633f + 4.5f) % 4;
		while (turns--) {
			int tmp = dx;
			dx = dz;
			dz = -tmp;
		}
		int before = face;
		face_direction(dx, dz);
		if (!continuous && before != face) {
			walk.turn = 3;
		}
		if (walk.turn) {
			--walk.turn;
			return;
		}
		if (!can_walk(game.x + dx, game.y + dz)) {
			return;
		}
		running = dash;
		walk.dx = dx;
		walk.dz = dz;
		step = stepTicks = walk_period(dash);
	}
	--step;
	float progress = (float)(stepTicks - step) / stepTicks;
	advance_stride(game.x + walk.dx * progress, game.y + walk.dz * progress);
	if (!step) {
		game.x += walk.dx;
		game.y += walk.dz;
		arrive();
	}
}
static void walk_input(uint32_t held, circlePosition pad) {
	// Let a slow render catch up without queuing a long move after suspension.
	uint64_t tick = SYSCLOCK_ARM11;
	if (motion_clock - walk.stamp > 4 * tick) {
		walk.stamp = motion_clock - 4 * tick;
	}
	while (motion_clock - walk.stamp >= tick && mode == FIELD) {
		walk.stamp += tick;
		field_tick(held, pad);
		follow_player();
	}
}
#endif // FIELD_MOTION_H
