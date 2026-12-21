/**************************************************************************/
/*  ride_menu.h                                                           */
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

#ifndef RIDE_MENU_H
#define RIDE_MENU_H

static uint32_t glide_start;
static void finish_glide() {
	set_travel(0, false);
	enter_map(destination, maps[destination].x, maps[destination].y, false);
}
static void flight_page() {
	panel(bottom, 0, 0, 320, 240, NIGHT);
	center(bottom, 160, 53, "CHARIZARD GLIDE", 2, MINT, 22);
	center(bottom, 160, 97, maps[game.map].name, 1, CYAN, 44);
	center(bottom, 160, 120, maps[destination].name, 2, WHITE, 23);
	int elapsed = min2(1200, int(clock_ms - glide_start));
	rect(bottom, 48, 157, 224, 4, INK);
	rect(bottom, 48, 157, elapsed * 224 / 1200, 4, GOLD);
	center(bottom, 160, 194, "A   Land", 1, WHITE, 24);
}
static void open_pager(int select) {
	if (!ultra_rules) {
		return;
	}
	pager.action = false;
	pager.assign = false;
	pager.choice = select ? select : pager.active;
	if (!pager.choice) {
		for (int i = 1; i < RIDE_COUNT; i++) {
			if (has_ride(i)) {
				pager.choice = i;
				break;
			}
		}
	}
	mode = RIDE_PAGER;
}
static void use_ride(int id) {
	if (!ultra_rules || step || walk.align || slope(terrain_here())) {
		return;
	}
	if (id && !has_ride(id)) {
		say("Ride Pager", "This ride is still locked.", FIELD);
		return;
	}
	pager.assign = false;
	if (id == CHARIZARD) {
		if (!(maps[game.map].flags & FLY_OUT)) {
			say(ride_names[id], "You cannot take off here.", FIELD);
			return;
		}
		fly_only = true;
		int next = atlas_next((game.map + 1) % num_maps, 1);
		if (next < 0) {
			fly_only = false;
			say(ride_names[id], "Visit a landing site first.", FIELD);
			return;
		}
		destination = next;
		mode = ATLAS;
		return;
	}
	if (id == pager.active) {
		id = ON_FOOT;
	}
	bool water = water_ride(id);
	if (travel == 4 && !water) {
		say("Ride Pager", "Reach the shore before getting off.", FIELD);
		return;
	}
	if (feature_at(game.x, game.y, ROUGH_GROUND) && id != MUDSDALE) {
		say("Ride Pager", "Cross the rough ground before getting off.", FIELD);
		return;
	}
	if (water && travel != 4 && !can_board()) {
		say(ride_names[id], "Face open water at the shore.", FIELD);
		return;
	}
	if (!water && id && !(maps[game.map].flags & BIKE_OK)) {
		say(ride_names[id], "Land rides are disabled here.", FIELD);
		return;
	}
	bool change_music = !water && (riding() != (id != ON_FOOT));
	bool boarding = water && travel != 4;
	mode = FIELD;
	set_travel(water ? 4 : 0, false);
	pager.active = id;
	pager.action = false;
	surf_rider = -1;
	if (change_music) {
		map_music(false);
	}
	if (boarding) {
		cross_bank(face_dx[face], face_dz[face]);
	}
}
static void pager_input(uint32_t down, int tx, int ty) {
	if (down & KEY_TOUCH) {
		if (ty >= 29 && ty < 181 && !pager.assign) {
			int row = (ty - 29) / 38;
			pager.choice = row * 2 + (tx >= 160 ? 2 : 1);
			if (pager.choice == RIDE_COUNT) {
				pager.choice = 0;
			}
		} else if (ty >= 206) {
			if (pager.assign) {
				down |= pager_keys[bound(tx / 80, 0, 3)];
			} else {
				down |= tx < 105 ? KEY_A : tx < 215 ? KEY_X
													: KEY_B;
			}
		}
	}
	if (down & (KEY_B | KEY_Y)) {
		if (pager.assign) {
			pager.assign = false;
		} else {
			mode = FIELD;
		}
		return;
	}
	if (pager.assign) {
		for (int i = 0; i < 4; i++) {
			if (!(down & pager_keys[i])) {
				continue;
			}
			bool clear = pager.keys[i] == pager.choice;
			for (int &key : pager.keys) {
				if (key == pager.choice) {
					key = 0;
				}
			}
			if (!clear) {
				pager.keys[i] = pager.choice;
			}
			pager.assign = false;
			break;
		}
		return;
	}
	if ((down & KEY_X) && has_ride(pager.choice)) {
		pager.assign = true;
		return;
	}
	if (down & KEY_A) {
		use_ride(pager.choice);
		return;
	}
	int index = (pager.choice + 7) % 8;
	if (down & (KEY_LEFT | KEY_RIGHT)) {
		index ^= 1;
	}
	if (down & (KEY_UP | KEY_DOWN)) {
		index = (index + (down & KEY_UP ? 6 : 2)) % 8;
	}
	pager.choice = (index + 1) % 8;
}
static void pager_page() {
	rect(bottom, 0, 0, 320, 240, NIGHT);
	label(bottom, 11, 8, "RIDE PAGER", 2, WHITE, 12);
	label(bottom, 208, 12, "Y    CLOSE", 1, CYAN, 14);
	for (int n = 0; n < 8; n++) {
		int id = (n + 1) % 8;
		int x = 5 + (n % 2) * 158, y = 29 + n / 2 * 38;
		bool selected = pager.choice == id, enabled = !id || has_ride(id);
		Pixel bg = selected ? MINT : INK;
		Pixel fg = selected ? NIGHT : enabled ? WHITE
											  : CYAN;
		panel(bottom, x, y, 152, 34, bg);
		label(bottom, x + 8, y + 6, ride_names[id], 1, fg, 22);
		const char *state = !enabled ? "Locked" : id == pager.active ? "Active"
																	 : "Ready";
		label(bottom, x + 8, y + 20, state, 1, selected ? INK : enabled ? GOLD
																		: CYAN,
				11);
		if (id) {
			for (int i = 0; i < 4; i++) {
				if (pager.keys[i] == id) {
					label(bottom, x + 91, y + 20, pager_directions[i], 1, fg, 8);
				}
			}
		}
	}
	const char *hint = pager.assign ? "Choose a direction. Repeat to clear." : pager.choice && !has_ride(pager.choice) ? "Unlock this ride to use it."
																													   : ride_help[pager.choice];
	center(bottom, 160, 189, hint, 1, GOLD, 49);
	const char *options[] = { pager.active && (!pager.choice || pager.choice == pager.active) ? "A  Get off" : !pager.choice ? "A  Close"
																															 : "A  Use",
		"X  Assign", "B  Back" };
	int n = pager.assign ? 4 : 3;
	for (int i = 0; i < n; i++) {
		int x = i * 320 / n, w = 320 / n;
		panel(bottom, x + 3, 206, w - 6, 30, INK);
		center(bottom, x + w / 2, 217, pager.assign ? pager_directions[i] : options[i], 1, i == 1 && !pager.assign && !has_ride(pager.choice) ? CYAN : WHITE, 15);
	}
}
// Hidden pickups keep their normal event ordinal, quantity and save bit.
static int scent_target() {
	int best = -1, dist = 11;
	const Map &map = maps[game.map];
	for (int i = 0; i < map.n; i++) {
		const Event *v = map.events + i;
		if (!hidden_pickup(v) || picked(i) || !same_level(v, false)) {
			continue;
		}
		int d = abs(v->x - game.x) + abs(v->y - game.y);
		if (d < dist) {
			best = i;
			dist = d;
		}
	}
	return best;
}
static void scent_panel() {
	char text[50] = "No scent nearby";
	int j = scent_target();
	if (j >= 0) {
		const Event &v = maps[game.map].events[j];
		int dx = v.x - game.x, dy = v.y - game.y;
		if (!dx && !dy) {
			snprintf(text, sizeof text, "A  Pick up here");
		} else if (dx == face_dx[face] && dy == face_dz[face]) {
			snprintf(text, sizeof text, "A  Pick up ahead");
		} else {
			snprintf(text, sizeof text, "%s %d   %s %d", dx < 0 ? "West" : "East", abs(dx), dy < 0 ? "North" : "South", abs(dy));
		}
	}
	panel(bottom, 165, 126, 148, 52, INK);
	center(bottom, 239, 133, "ITEM SEARCH", 1, MINT, 20);
	center(bottom, 239, 154, text, 1, GOLD, 22);
}
#endif // RIDE_MENU_H
