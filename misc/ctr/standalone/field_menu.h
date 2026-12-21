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
	if (ultra_rules) {
		say("Ride Pager", "Open the Ride Pager with Y to assign rides.", BAG);
		return;
	}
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
struct MemberOption {
	int action;
	Text name;
};
enum { LEAD_PARTY = ACTION_COUNT,
	USE_DIG,
	USE_TELEPORT,
	USE_FLASH,
	USE_SCENT };
static MemberOption member_options[5];
static int member_count;
static int menu_length() {
	return mode == PARTY_ACTIONS ? member_count : mode == FIELD_MENU ? 6
																	 : shortcut_count;
}
static void open_partner_actions() {
	const Partner *p = roster.team + choice;
	menu_cursor = 0;
	member_count = 1;
	member_options[0] = { LEAD_PARTY, "Make lead" };
	if (ultra_rules) {
		mode = PARTY_ACTIONS;
		return;
	}
	for (int i = 0; i < slots(p); i++) {
		const Move *move = technique(p, i);
		int action = -1;
		for (int j = 0; j <= USE_DIVE; j++) {
			if (field_move[j] == move->serial) {
				action = j;
			}
		}
		switch (move->serial) {
			case 91:
				action = USE_DIG;
				break;
			case 100:
				action = USE_TELEPORT;
				break;
			case 148:
				action = USE_FLASH;
				break;
			case 230:
				action = USE_SCENT;
				break;
		}
		if (action >= 0) {
			member_options[member_count++] = { action, move->name };
		}
	}
	mode = PARTY_ACTIONS;
}
static void use_member_action(int action) {
	const Map *m = maps + game.map;
	mode = FIELD;
	if (action <= USE_DIVE && !eligible(action, choice)) {
		say(action_name[action], "This field move is locked.", PARTY);
		return;
	}
	switch (action) {
		case LEAD_PARTY:
			if (roster.team[choice].hp) {
				swap_partner(choice);
			} else {
				say("Party", "Choose a healthy partner.", PARTY);
			}
			return;
		case USE_SURF:
			if (can_board()) {
				board(choice);
				return;
			}
			break;
		case USE_FLY:
			if (m->flags & FLY_OUT) {
				open_atlas();
				fly_only = true;
				int first = atlas_next(0, 1);
				if (first >= 0) {
					destination = first;
					return;
				}
			}
			break;
		case USE_DIG:
		case USE_TELEPORT: {
			bool dig = action == USE_DIG;
			if (dig ? !(m->flags & ROPE_OK) : ((m->flags & INDOORS) || areas[game.map].underwater || m->backdrop == 2)) {
				break;
			}
			int to = dig ? m->return_map : checkpoint;
			if (dig && to == game.map) {
				break;
			}
			set_travel(0, false);
			enter_map(to, maps[to].x, maps[to].y, false);
			return;
		}
		case USE_FLASH:
			if (!dark_cave() || illuminated) {
				break;
			}
			illuminated = true;
			say("Flash", "The cave lit up!", FIELD);
			return;
		case USE_SCENT:
			lure_horde();
			return;
		default:
			if (ask_field_move(action, choice)) {
				return;
			}
	}
	say("Party", "That move cannot be used here.", PARTY);
}
static void confirm_choice(void) {
	if (mode == REPEL_CONFIRM) {
		if (repel_item >= 0 && game.stock[repel_item] && items[repel_item].effect == REPEL && !field_log.repel) {
			game.stock[repel_item]--;
			field_log.repel = items[repel_item].param;
		}
		mode = FIELD;
		return;
	}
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
		set_travel(0, false);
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
		mode = mode == PARTY_ACTIONS ? PARTY : FIELD;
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
	int n = menu_length();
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
	if (mode == PARTY_ACTIONS) {
		use_member_action(member_options[menu_cursor].action);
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
			if (ultra_rules) {
				open_pager();
				break;
			}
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
