/**************************************************************************/
/*  fishing.h                                                             */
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

#ifndef FISHING_H
#define FISHING_H

// The renderer and input use the same 30 Hz clock. The wait begins after
// the cast. Give the player the entire response window from the visible cue.
enum { CAST_TICKS = 12 };
static struct {
	int rod, chain, distance, wait, window;
	uint64_t start;
	bool bite;
} fishing;
static const char *rod_name(int rod) {
	static const Text rods[] = { "Old Rod", "Good Rod", "Super Rod" };
	return ultra_rules ? "Fishing Rod" : rods[rod - FISH];
}
static void break_cast_chain(void) {
	fishing.chain = 0;
}
static int bonus_rolls(int chain) {
	return ultra_rules ? 0 : 2 * min2(chain, 20);
}
static void fishing_rolls(Partner *p) {
	// new_member already made the first check. The current hook is
	// counted only after generating the encounter.
	for (int i = bonus_rolls(fishing.chain); i > 0 && !p->training.shiny; --i) {
		p->training.shiny = !roll(4096);
	}
}
static bool open_water(int x, int y) {
	return in_map(game.map, x, y) && cell(maps + game.map, x, y)->reserved;
}
static int available_rods(void) {
	if (ultra_rules) {
		if (pager.active != ON_FOOT && pager.active != LAPRAS) {
			return 0;
		}
		if (!feature_at(game.x + face_dx[face], game.y + face_dz[face], FISHING_SPOT)) {
			return 0;
		}
		return unlocked(USE_OLD) && encounter_weight(maps + game.map, FISH) ? 1 : 0;
	}
	if (travel == 4 && (areas[game.map].underwater || !mount_for(surf_rider)->fish)) {
		return 0;
	}
	int mask = 0;
	for (int rod = FISH; rod <= SUPER_ROD; rod++) {
		if (unlocked(USE_OLD + rod - FISH) && encounter_weight(maps + game.map, rod)) {
			mask |= 1 << (rod - FISH);
		}
	}
	return mask;
}
static int next_rod(int from, int delta, int mask) {
	for (int i = 0; i < 3; ++i) {
		from = FISH + (from - FISH + delta + 3) % 3;
		if (mask & (1 << (from - FISH))) {
			return from;
		}
	}
	return FISH;
}
static int fishing_ticks(void) {
	return (motion_clock - fishing.start) / SYSCLOCK_ARM11;
}
static int bite_wait(int ticket) {
	return 30 + 15 * ticket;
}
static int bite_window(int ticket) {
	return min2(60, 10 + 15 * ticket);
}
static int fishing_cover(void) {
	int x = game.x + face_dx[face] * fishing.distance;
	int y = game.y + face_dz[face] * fishing.distance;
	int cover = 0;
	for (int i = 0; i < 4; ++i) {
		// The tile behind the float faces back toward the player.
		if (i != (face ^ 2) && !open_water(x + face_dx[i], y + face_dz[i])) {
			++cover;
		}
	}
	return cover;
}
static int fishing_rate(int hour, int cover) {
	// DllField.cro 0x97e60 subtracts one from the fishing column (50
	// across all three rods in the Rev 2 encounter tables).
	int bonus = ((hour >= 4 && hour < 11) || (hour >= 18 && hour < 20)) ? 20 : 0;
	return min2(100, 49 + bonus + 20 * cover);
}
static void start_cast(int rod) {
	if (rod < FISH || rod > SUPER_ROD || !(available_rods() & (1 << (rod - FISH)))) {
		return;
	}
	if (travel == 3) {
		set_travel(0, false);
	}
	fishing.rod = rod;
	fishing.distance = !ultra_rules && open_water(game.x + 2 * face_dx[face], game.y + 2 * face_dz[face]) ? 2 : 1;
	fishing.wait = bite_wait(roll(7));
	fishing.start = motion_clock;
	fishing.bite = false;
	walk.heading = walk.course = face * 1.57079633f;
	mode = FISHING;
}
static bool cast_line(void) {
	if (rail(terrain_here()) || slope(terrain_here()) || !open_water(game.x + face_dx[face], game.y + face_dz[face])) {
		return false;
	}
	int rods = available_rods();
	if (!rods) {
		return false;
	}
	if (fishing.rod < FISH || !(rods & (1 << (fishing.rod - FISH)))) {
		fishing.rod = next_rod(SUPER_ROD, 1, rods);
	}
	if (rods & (rods - 1)) {
		mode = RODS;
	} else {
		start_cast(fishing.rod);
	}
	return true;
}
static void rod_input(uint32_t down, int tx, int ty) {
	int mask = available_rods();
	if ((down & KEY_TOUCH) && tx >= 12 && tx < 308) {
		if (ty >= 49 && ty < 181) {
			int rod = FISH + (ty - 49) / 44;
			if (mask & (1 << (rod - FISH))) {
				fishing.rod = rod;
				down |= KEY_A;
			}
		} else if (ty >= 190 && ty < 232) {
			down |= tx < 119 ? KEY_B : KEY_A;
		}
	}
	if (down & KEY_B) {
		mode = FIELD;
	} else if (down & KEY_A) {
		start_cast(fishing.rod);
	} else if (down & (KEY_UP | KEY_DOWN)) {
		fishing.rod = next_rod(fishing.rod, down & KEY_UP ? -1 : 1, mask);
	}
}
static void missed_cast(Text message) {
	break_cast_chain();
	say("Fishing", message, FIELD);
}
static void reel(uint32_t down) {
	int elapsed = fishing_ticks();
	bool pull = down & (KEY_A | KEY_TOUCH);
	if (down & KEY_B) {
		break_cast_chain();
		mode = FIELD;
	} else if (!fishing.bite) {
		if (elapsed < CAST_TICKS + fishing.wait) {
			if (pull) {
				missed_cast("Too soon. Wait for a bite!");
			}
			return;
		}
		int rate = fishing_rate((osGetTime() / 3600000) % 24, fishing_cover());
		rate = ability_event(0, AE_FISHING, NULL, 0, false, rate);
		if (roll(100) >= rate) {
			missed_cast("Not even a nibble...");
			return;
		}
		fishing.bite = true;
		fishing.window = bite_window(roll(5));
		fishing.start = motion_clock;
	} else if (elapsed >= fishing.window) {
		missed_cast("The catch slipped away.");
	} else if (pull) {
		if (meet_wild(fishing.rod, false)) {
			if (!ultra_rules) {
				fishing.chain = min2(9999, fishing.chain + 1);
			}
		} else {
			missed_cast("Not even a nibble...");
		}
	}
}

#endif // FISHING_H
