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
enum { NO_TRICK,
	HOP,
	SIDE_HOP,
	TURN_HOP };
// Positions in tile units. On foot the D-pad completes a cell. Riding
// and analog movement can stop between cells. Save files keep the occupied cell.
typedef struct {
	uint64_t stamp;
	FieldView view;
	int preset, transition;
	float x, z, focus_x, focus_z, follow, boost;
	float heading, cycle;
	// Course follows the input more quickly than the visible rider.
	float course, speed, lean;
	float start_x, start_z, start_angle;
	int trick, wheelie;
	bool crossing, slipping, repel_expired, slow_water;
	int dx, dz, turn, align;
	bool moving, sneaking;
} Walker;
static Walker walk;
static void arrive(void);
static bool press_boulder(int dx, int dy);
static bool along_rail(int tag, int dx, int dz) {
	return tag == RAIL_NS ? !dx && dz : tag == RAIL_EW ? !dz && dx
													   : true;
}
static void locate_walker(void) {
	int tag = terrain_here();
	if (rail(tag) && (face % 2 != (tag == RAIL_EW))) {
		face = tag == RAIL_EW ? 1 : 0;
	}
	step = 0;
	running = false;
	walk = (Walker){ .stamp = motion_clock, .view = views[viewPreset], .preset = viewPreset, .x = float(game.x), .z = float(game.y), .focus_x = float(game.x), .focus_z = float(game.y), .follow = .15f, .heading = face * 1.57079633f, .course = face * 1.57079633f };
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
static void travel_noise(void);
static void set_travel(int next, bool acro) {
	if (next != travel) {
		travel_noise();
	}
	int before = travel;
	if (ultra_rules && next != 4) {
		pager.active = ON_FOOT;
		pager.action = false;
	}
	travel = next;
	if (next != 4) {
		surf_rider = -1;
	}
	acro_bike = travel == 3 && acro;
	walk.speed = walk.lean = 0;
	walk.slow_water = false;
	walk.wheelie = 0;
	walk.course = walk.heading;
	walk.turn = 0;
	running = false;
	if (before != next) {
		map_music(false);
	}
}
static void cross_bank(int dx, int dz) {
	walk.crossing = true;
	walk.start_x = walk.x;
	walk.start_z = walk.z;
	walk.dx = dx;
	walk.dz = dz;
	walk.speed = 0;
	face_direction(dx, dz);
	walk.course = walk.heading;
	step = stepTicks = 12;
}
static const int face_dx[] = { 0, 1, 0, -1 }, face_dz[] = { 1, 0, -1, 0 };
static int shore_slot;
static int next_surfer(int from, int delta) {
	return field_user(USE_SURF, from, delta);
}
static bool can_board(void) {
	int x = game.x + face_dx[face], z = game.y + face_dz[face];
	return !step && travel != 4 && (ultra_rules ? can_launch() : next_surfer(-1, 1) >= 0) && cell(maps + game.map, game.x, game.y)->reserved < 2 && terrain_here() < SLIP_E && can_enter(x, z, true) && cell(maps + game.map, x, z)->reserved == 1;
}
static void board(int slot) {
	if (eligible(USE_SURF, slot) && can_board()) {
		surf_rider = roster.team[slot].id;
		set_travel(4, false);
		cross_bank(face_dx[face], face_dz[face]);
	}
}
static void event_travel(int command) {
	if (ultra_rules) {
		if (command == 13 && !step && travel != 4 && !feature_at(game.x, game.y, ROUGH_GROUND)) {
			set_travel(0, false);
		}
		return;
	}
	const Map *m = maps + game.map;
	if (command == 12) {
		board(next_surfer(-1, 1));
	} else if (!step && terrain_here() < SLIP_E && travel != 4) {
		if (command == 13) {
			set_travel(0, false);
		} else if ((m->flags & BIKE_OK) && unlocked(USE_MACH)) {
			set_travel(3, false);
		}
	}
}
// At most half a cell per tick. Only entering a new cell consumes a step.
static void slide(float dx, float dz, bool steer) {
	float x = walk.x + dx, z = walk.z + dz;
	int i = floorf(x + .5f), j = floorf(z + .5f);
	// Test both edges before a diagonal change. Slide along a clear edge.
	if (i != game.x && ((!can_walk(i, game.y) && !(j == game.y && press_boulder(i - game.x, 0))) || !along_rail(terrain_at(i, game.y), i - game.x, 0))) {
		i = game.x;
		x = walk.x;
	}
	if (j != game.y && ((!can_walk(game.x, j) && !(i == game.x && press_boulder(0, j - game.y))) || !along_rail(terrain_at(game.x, j), 0, j - game.y))) {
		j = game.y;
		z = walk.z;
	}
	int tag = terrain_at(i, j);
	if (i != game.x && j != game.y && (!can_walk(i, j) || rail(tag) || rail(terrain_at(i, game.y)) || rail(terrain_at(game.x, j)))) {
		return;
	}
	if (rail(tag)) {
		if (tag == RAIL_NS) {
			x = i;
		} else {
			z = j;
		}
		if (i != game.x || j != game.y) {
			face_direction(i - game.x, j - game.y);
			walk.course = walk.heading;
			walk.lean = 0;
		}
	}
	if (travel == 4 && (i != game.x || j != game.y) && !cell(maps + game.map, i, j)->reserved) {
		// Coasting never takes the player ashore.
		if (steer) {
			cross_bank(i - game.x, j - game.y);
		}
		return;
	}
	advance_stride(x, z);
	if (i != game.x || j != game.y) {
		game.x = i;
		game.y = j;
		arrive();
	}
}
static float steer_angle(float current, float target, float fraction, bool snap) {
	float delta = remainderf(target - current, 6.28318531f);
	if (snap && fabsf(delta) > 2.0943951f) {
		return target;
	}
	return current + fraction * delta;
}
static void steer_towards(float desired, bool snap) {
	float facing = steer_angle(walk.heading, desired, .3f, snap);
	face_direction(sinf(facing), cosf(facing));
	walk.course = steer_angle(walk.course, desired, .8f, snap);
}
static float pad_strength(float pressure) {
	// Approximate the processed input to the field command after the dead zone.
	return fminf(1, fmaxf(0, pressure - .28f) * 1.36426f);
}
static void stick_step(float dx, float dz, float pressure, bool dash) {
	steer_towards(atan2f(dx, dz), true);
	walk.sneaking = pressure < .56f;
	running = dash && !walk.sneaking;
	float strength = pad_strength(pressure);
	float speed;
	if (walk.sneaking) {
		speed = fmaxf(.160714286f, strength * (18.f / 14));
	} else if (running) {
		speed = 4.5f * fminf(1.f, pressure / .95f);
	} else {
		speed = fmaxf(1, strength * (18.f / 7));
	}
	slide(sinf(walk.course) * speed / 18, cosf(walk.course) * speed / 18, true);
}
static float surf_limit(void) {
	static const float caps[] = { 5.f, 3.5f, 5.4f, 9.f };
	return caps[species[travel == 4 && surf_rider >= 0 ? surf_rider : lead.id].surf_pace];
}
static float slow_surf(float speed, float pressure) {
	float target = fmaxf(.160714286f, 1.9f * fminf(1.f, pressure));
	float gap = target - speed;
	return fabsf(gap) > .4f ? speed + .2f * gap : target;
}
static void ride_step(float dx, float dz, float pressure) {
	bool bike = travel == 3;
	walk.slow_water = !bike && pressure > 0 && pressure < .56f;
	int tag = terrain_here();
	if (rail(tag)) {
		// Field rail constraints remove the transverse component before
		// bike steering. Avoid tiny residual components from orbit rotation.
		if (tag == RAIL_NS) {
			dx = 0;
		} else {
			dz = 0;
		}
		if (fabsf(dx) + fabsf(dz) < .001f) {
			dx = dz = 0;
		}
	}
	bool steer = dx || dz;
	float lean = 0;
	if (steer) {
		float desired = atan2f(dx, dz);
		if (rail(tag)) {
			face_direction(dx, dz);
			walk.course = walk.heading;
		} else {
			steer_towards(desired, bike);
		}
		if (riding()) {
			float target = ride_speed() * fminf(1.f, fmaxf(.24f, pressure));
			walk.speed = fminf(target, walk.speed + 1.6f);
		} else if (bike) {
			// Rev 2 CycleMachMove / CycleDirtMove, in field units per tick.
			walk.speed = acro_bike ? 6.6f : 9.f;
			lean = fminf(.17453293f, fmaxf(-.17453293f, remainderf(walk.course - walk.heading, 6.28318531f)));
		} else if (pressure < .56f) {
			walk.speed = slow_surf(walk.speed, pad_strength(pressure));
		} else if (walk.speed < surf_limit()) {
			walk.speed = fminf(surf_limit(), walk.speed + 1.5f);
			walk.course = desired;
		} else {
			walk.speed = surf_limit();
		}
	} else if (riding()) {
		walk.speed = 0;
	} else if (bike) {
		walk.speed = !acro_bike && walk.speed >= .7875f ? walk.speed * .75f : 0;
	} else {
		walk.speed = fmaxf(0, walk.speed - 1);
	}
	walk.lean += (lean - walk.lean) * .3f;
	if (fabsf(lean - walk.lean) < .017453293f) {
		walk.lean = lean;
	}
	if (walk.speed > 0) {
		float speed = walk.speed / 18.f;
		slide(sinf(walk.course) * speed, cosf(walk.course) * speed, steer);
		if (!walk.moving) {
			walk.speed = 0;
		}
	}
}
// Acro uses discrete landings. A side hop keeps the original heading.
// A turn changes heading in place. Neither can pass an occupied cell.
static void acro_start(float dx, float dz) {
	int x = 0, z = 0;
	if (fabsf(dx) > fabsf(dz)) {
		x = dx > 0 ? 1 : -1;
	} else if (dz) {
		z = dz > 0 ? 1 : -1;
	}
	int forward = x * face_dx[face] + z * face_dz[face];
	walk.trick = forward < 0 ? TURN_HOP : forward || (!x && !z) ? HOP
																: SIDE_HOP;
	if (forward < 0 || !can_walk(game.x + x, game.y + z) || (forward > 0 && !along_rail(terrain_at(game.x + x, game.y + z), x, z))) {
		x = z = 0;
	}
	walk.dx = x;
	walk.dz = z;
	walk.start_x = walk.x;
	walk.start_z = walk.z;
	walk.start_angle = walk.heading;
	walk.speed = walk.lean = 0;
	step = stepTicks = walk.trick == HOP ? 8 : 14;
}
static void acro_tick(void) {
	int tick = stepTicks - --step;
	float t = (float)tick / stepTicks;
	if (walk.trick == TURN_HOP) {
		// Fit the measured 14-tick turn. Hold the final bearing for four ticks.
		t = fminf(1, (tick - 1) / 9.f);
		float angle = walk.start_angle + 3.14159265f * (t + t * (1 - t) * (.923647f + .076351f * t));
		face_direction(sinf(angle), cosf(angle));
		walk.course = walk.heading;
	} else if (walk.dx || walk.dz) {
		// Side motion covers one tile in ten ticks. Forward hops use the
		// curved distance profile measured in CycleDirtWheelieMoveJump.
		t = walk.trick == SIDE_HOP ? fminf(1, tick * .1f) : t + t * (1 - t) * (.696948f - .228832f * t);
		advance_stride(walk.start_x + (game.x + walk.dx - walk.start_x) * t, walk.start_z + (game.y + walk.dz - walk.start_z) * t);
	}
	if (!step) {
		walk.trick = NO_TRICK;
		if (walk.dx || walk.dz) {
			game.x += walk.dx;
			game.y += walk.dz;
			// A side step onto a perpendicular rail takes the new axis.
			if (!along_rail(terrain_here(), face_dx[face], face_dz[face])) {
				face_direction(walk.dx, walk.dz);
				walk.course = walk.heading;
			}
			arrive();
		}
	}
}
// The field slope command uses the downhill vector. A moving Mach Bike
// may keep climbing. Once a slip starts, it continues to the landing.
static bool start_slope(int tag, float x, float z) {
	static const int slip_face[] = { 1, 3, 2, 0 };
	int dir = slip_face[tag - SLIP_E];
	int dx = face_dx[dir], dz = face_dz[dir];
	// Three of eight headings climb (straight or one octant either side).
	float uphill = -(x * dx + z * dz), sideways = fabsf(x * dz - z * dx);
	bool climb = !walk.slipping && travel == 3 && !acro_bike && walk.speed >= 9.f &&
			uphill > sideways * .41421356f && can_walk(game.x - dx, game.y - dz);
	if (climb) {
		dx = -dx;
		dz = -dz;
		face_direction(dx, dz);
	} else {
		int next = terrain_at(game.x + dx, game.y + dz);
		if (!can_walk(game.x + dx, game.y + dz) || rail(next) || (slope(next) && next != tag)) {
			return false;
		}
		// Slip backwards when facing the crest.
		if (face != (dir ^ 2)) {
			face_direction(dx, dz);
		}
		walk.speed = 0;
	}
	walk.slipping = !climb;
	walk.course = walk.heading;
	walk.lean = 0;
	walk.turn = 0;
	running = false;
	walk.dx = dx;
	walk.dz = dz;
	walk.start_x = walk.x;
	walk.start_z = walk.z;
	step = stepTicks = travel == 3 ? 2 : 4;
	return true;
}
static void advance_step(int tag) {
	--step;
	float progress = (float)(stepTicks - step) / stepTicks;
	bool from_position = walk.crossing || slope(tag);
	float x = from_position ? walk.start_x : game.x;
	float z = from_position ? walk.start_z : game.y;
	advance_stride(x + (game.x + walk.dx - x) * progress, z + (game.y + walk.dz - z) * progress);
	if (!step) {
		game.x += walk.dx;
		game.y += walk.dz;
		if (!slope(terrain_here())) {
			walk.slipping = false;
		}
		if (walk.crossing) {
			walk.crossing = false;
			if (!cell(maps + game.map, game.x, game.y)->reserved) {
				set_travel(0, false);
			}
		}
		arrive();
	}
}
static void field_tick(uint32_t held, circlePosition pad) {
	bool continuous = walk.moving;
	pager.action = riding() && (held & KEY_B);
	if (ultra_rules) {
		for (int i = 0; i < 4; i++) {
			if (pager.keys[i]) {
				held &= ~pager_keys[i];
			}
		}
	}
	walk.moving = walk.sneaking = false;
	if (!(held & KEY_B) && !walk.trick) {
		walk.wheelie = 0;
	}
	if (walk.trick) {
		acro_tick();
		return;
	}
	int tag = terrain_here();
	if (!step) {
		bool dash = (held & KEY_B) && (maps[game.map].flags & RUN_OK);
		float x = pad.dx, z = -pad.dy;
		float pressure = sqrtf(x * x + z * z) / 156.f;
		int dx = !!(held & KEY_DRIGHT) - !!(held & KEY_DLEFT), dz = !!(held & KEY_DDOWN) - !!(held & KEY_DUP);
		if (riding() || travel || slope(tag)) {
			if (pressure < .28f) {
				x = dx;
				z = dz;
				pressure = 1;
			}
			float c = cosf(orbit), s = sinf(orbit);
			float u = x * c + z * s, v = z * c - x * s;
			if (slope(tag) && start_slope(tag, u, v)) {
				// The first tick belongs to this input sample.
				advance_step(tag);
				return;
			}
			if (riding() || travel) {
				if (!acro_bike || !(held & KEY_B)) {
					walk.wheelie = 0;
				} else if (walk.wheelie < 16) {
					walk.wheelie++;
				}
				float forward = u * face_dx[face] + v * face_dz[face];
				bool lateral = (u || v) && forward < .7f * sqrtf(u * u + v * v);
				if (walk.wheelie && (walk.wheelie >= 16 || lateral)) {
					acro_start(u, v);
					acro_tick();
				} else {
					ride_step(u, v, pressure);
				}
				return;
			}
		}
		if (pressure >= .28f && !walk.align) {
			float c = cosf(orbit), s = sinf(orbit);
			walk.turn = 0;
			stick_step(x * c + z * s, z * c - x * s, pressure, dash);
			return;
		}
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
		walk.course = walk.heading;
		if (!continuous && before != face) {
			walk.turn = 3;
		}
		if (walk.turn) {
			--walk.turn;
			return;
		}
		if (!can_walk(game.x + dx, game.y + dz) && !press_boulder(dx, dz)) {
			return;
		}
		running = dash;
		walk.dx = dx;
		walk.dz = dz;
		step = stepTicks = walk_period(dash);
	}
	advance_step(tag);
}
static void walk_input(uint32_t held, circlePosition pad) {
	// Let a slow render catch up without queuing a long move after suspension.
	uint64_t tick = SYSCLOCK_ARM11;
	if (motion_clock - walk.stamp > 4 * tick) {
		walk.stamp = motion_clock - 4 * tick;
	}
	while (motion_clock - walk.stamp >= tick && mode == FIELD) {
		walk.stamp += tick;
		tick_signal();
		field_tick(held, pad);
		follow_player();
	}
}
#endif // FIELD_MOTION_H
