/**************************************************************************/
/*  field_menu.h                                                          */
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

#ifndef FIELD_MENU_H
#define FIELD_MENU_H
static int menu_cursor;
static int shortcuts[6], shortcut_count;
static const char *const field_options[] = { "Party", "Bag", "World Map", "DexNav", "Save game", "Load save" };
static void use_gear(int action) {
	mode = FIELD;
	if (!unlocked(action)) {
		say(action_name[action], "You do not have this item.", FIELD);
		return;
	}
	if (action == USE_ROPE || action == USE_ACRO || action == USE_MACH) {
		open_atlas();
		atlas_input(action == USE_ROPE ? KEY_X : action == USE_ACRO ? KEY_R
																	: KEY_Y,
				-1, -1);
		if (mode == MESSAGE && follow == ATLAS) {
			follow = FIELD;
		}
		return;
	}
	int rod = action - USE_OLD;
	if (!(available_rods() & (1 << rod)) || !open_water(game.x + face_dx[face], game.y + face_dz[face]) || rail(terrain_here()) || slope(terrain_here())) {
		say("Fishing", "You cannot cast this rod here.", FIELD);
		return;
	}
	start_cast(FISH + rod);
}
static void register_gear(int action) {
	if (action < USE_MACH || !unlocked(action)) {
		say("Register", "Select an owned bike, rod or Escape Rope.", BAG);
		return;
	}
	unsigned bit = 1u << (action - USE_MACH);
	if (!(quick_items & bit) && __builtin_popcount(quick_items) >= 4) {
		say("Register", "Remove a shortcut first. You can register four items.", BAG);
		return;
	}
	quick_items ^= bit;
	say(action_name[action], quick_items & bit ? "Registered to Y." : "Removed from Y.", BAG);
}
static void open_shortcuts(void) {
	shortcut_count = menu_cursor = 0;
	for (int i = USE_MACH; i < ACTION_COUNT; i++) {
		if ((quick_items & (1u << (i - USE_MACH))) && unlocked(i)) {
			shortcuts[shortcut_count++] = i;
		}
	}
	if (!shortcut_count) {
		say("Registered items", "Press Y on a bike, rod or Escape Rope in your Bag to register it.", FIELD);
	} else if (shortcut_count == 1) {
		use_gear(shortcuts[0]);
	} else {
		mode = QUICK_MENU;
	}
}
static void confirm_choice(void) {
	if (mode == USE_CONFIRM) {
		perform_field_move();
		return;
	}
	if (mode == ESCAPE_CONFIRM) {
		const Map *m = maps + game.map;
		int to = m->return_map;
		mode = FIELD;
		if (!(m->flags & ROPE_OK) || to == game.map || !unlocked(USE_ROPE)) {
			return;
		}
		int item = access_rules[USE_ROPE] - 1;
		travel = 0;
		enter_map(to, maps[to].x, maps[to].y, false);
		if (game.map == to && !stream_error && item >= 0) {
			game.stock[item]--;
		}
		return;
	}
	if (mode == SAVE_CONFIRM) {
		say("Save", persist(1) ? "Progress saved." : "Could not write the save.", FIELD);
		return;
	}
	bool restored = persist(0);
	if (restored) {
		reset_search(true);
		grace_steps = 0;
		evolution_pending = 0;
		next_evolution = team_size();
		locate();
		map_music(false);
	}
	say("Load", restored ? "Progress restored." : "No matching save found.", FIELD);
}
static void menu_input(uint32_t down, int tx, int ty) {
	if (mode == APPROACH) {
		approach_tick();
		return;
	}
	if (mode == CASCADE) {
		cascade_tick();
		return;
	}
	bool touch = (down & KEY_TOUCH) && tx >= 12 && tx < 308;
	if (down & KEY_B || (touch && ty >= 204)) {
		mode = FIELD;
		return;
	}
	if (mode >= SAVE_CONFIRM) {
		if (touch && ty >= 122 && ty < 166) {
			if (tx < 160) {
				mode = FIELD;
				return;
			}
			down |= KEY_A;
		}
		if (down & KEY_A) {
			confirm_choice();
		}
		return;
	}
	int n = mode == FIELD_MENU ? 6 : shortcut_count;
	if (touch && ty >= 34 && ty < 34 + 28 * n) {
		menu_cursor = (ty - 34) / 28;
		down |= KEY_A;
	}
	if (down & KEY_UP) {
		menu_cursor = (menu_cursor + n - 1) % n;
	}
	if (down & KEY_DOWN) {
		menu_cursor = (menu_cursor + 1) % n;
	}
	if (!(down & KEY_A)) {
		return;
	}
	if (mode == QUICK_MENU) {
		use_gear(shortcuts[menu_cursor]);
		return;
	}
	choice = 0;
	switch (menu_cursor) {
		case 0:
			party_details = trainer_card = false;
			mode = PARTY;
			break;
		case 1:
			mode = BAG;
			break;
		case 2:
			open_atlas();
			break;
		case 3:
			mode = FIELD;
			open_scanner();
			if (mode == FIELD) {
				say("DexNav", "No local encounters.", FIELD);
			}
			break;
		case 4:
			mode = SAVE_CONFIRM;
			break;
		case 5:
			mode = LOAD_CONFIRM;
			break;
	}
}
#endif // FIELD_MENU_H
