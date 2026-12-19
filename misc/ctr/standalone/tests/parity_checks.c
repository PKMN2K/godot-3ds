/**************************************************************************/
/*  parity_checks.c                                                       */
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

// Native standalone games use the existing dual_runtime initialization and both LCDs.
// ARM integration harness. Use only in a disposable Azahar profile. Run
// with the private two-island project described in the standalone guide.
#define play application_play
#include "../game.cpp"
#undef play

static int checks, failed, first_failure;
#define CHECK(c)                          \
	do {                                  \
		checks++;                         \
		if (!(c)) {                       \
			failed++;                     \
			if (!first_failure)           \
				first_failure = __LINE__; \
		}                                 \
	} while (0)
static void at_tile(int id, int x, int y, int dir, int riding) {
	game.map = id;
	game.x = x;
	game.y = y;
	face = dir;
	mode = FIELD;
	step = 0;
	set_travel(riding, false);
	locate();
	reset_features();
	grace_steps = 99;
	prior = 0;
}
static FieldSave snapshot;
// A player clip above the last partner slot used to overwrite the next
// model's location. Check the index after streaming the whole project.
static void check_motion_index(void) {
	bool ok = paged_world && player > 0 && player < art_count;
	if (ok) {
		const Art *a = art + player;
		uint64_t next = partner_data[player].start + pixel_bytes(a) + a->count * sizeof(Face);
		ok = partner_data[player + 1].start == next;
		for (int i = 1; i <= DIVE_RIDE; i++) {
			const TrainerClip *clip = &motions[player].slot[i];
			if (clip->samples) {
				uint64_t offset = partner_data[player].clip[i];
				uint64_t bytes = (uint64_t)clip->samples * motions[player].bones * 12 * sizeof(float);
				ok &= offset >= next && offset + bytes <= stream_size;
			}
		}
	}
	CHECK(ok);
}
static void check_inputs(void) {
	int x = game.x;
	input(KEY_X, -1, -1);
	CHECK(mode == FIELD_MENU);
	menu_cursor = 4;
	menu_input(KEY_A, -1, -1);
	CHECK(mode == SAVE_CONFIRM);
	menu_input(KEY_B, -1, -1);
	CHECK(mode == FIELD && game.x == x);
	register_gear(USE_MACH);
	CHECK(quick_items == 1);
	mode = SAVE_CONFIRM;
	confirm_choice();
	CHECK(mode == MESSAGE && strstr(note, "saved"));
	mode = FIELD;
	game.x--;
	input(KEY_Y, -1, -1);
	CHECK(travel == 3 && game.x == x - 1);
	mode = LOAD_CONFIRM;
	menu_input(KEY_B, -1, -1);
	CHECK(game.x == x - 1);
	mode = LOAD_CONFIRM;
	menu_input(KEY_A, -1, -1);
	CHECK(game.x == x && !travel && quick_items == 1);
	mode = FIELD;
	interact();
	CHECK(speaker_event < 0);
	mode = FIELD;
	face = 1;
	interact();
	CHECK(speaker_event == 0);
	speaker_event = -1;
	mode = FIELD;
	for (int i = USE_MACH; i <= USE_SUPER; i++) {
		int item = access_rules[i] - 1;
		game.stock[item] = 0;
		use_gear(i);
		CHECK(!travel && mode == MESSAGE);
		game.stock[item] = 1;
		mode = FIELD;
	}
	int rope = access_rules[USE_ROPE] - 1;
	atlas_input(KEY_X, -1, -1);
	CHECK(mode == ESCAPE_CONFIRM && game.stock[rope] == 1);
	menu_input(KEY_B, -1, -1);
	CHECK(game.map == home && game.stock[rope] == 1);
	atlas_input(KEY_X, -1, -1);
	menu_input(KEY_A, -1, -1);
	CHECK(game.map == 1 && !game.stock[rope]);
	Event *door = maps[1].events;
	for (int x = 10; x <= 14; x++) {
		CHECK(warp_at(door, x, 12) == (x >= 11 && x <= 13));
	}
	CHECK(!warp_at(door, 12, 13));
	for (int i = 11; i <= 13; i++) {
		at_tile(1, i, 12, 0, 0);
		arrive();
		CHECK(game.map == home && game.x == 12 && game.y == 7);
	}
	at_tile(home, 12, 9, 0, 0);
	open_atlas();
	destination = 1;
	atlas_input(KEY_A, -1, -1);
	CHECK(game.map == home && mode == MESSAGE);
	int serial = moves[0].serial;
	moves[0].serial = 19;
	teach(&lead, 0, 0);
	open_atlas();
	destination = 1;
	atlas_input(KEY_A, -1, -1);
	CHECK(game.map == 1);
	moves[0].serial = serial;
}
static void check_riding(void) {
	at_tile(home, 5, 9, 2, 0);
	CHECK(can_board() && next_surfer(-1, 1) == 0);
	int item = access_rules[USE_SURF] - 1;
	game.stock[item] = 0;
	event_travel(12);
	CHECK(!can_board() && travel == 0);
	game.stock[item] = 1;
	roster.count = 2;
	roster.team[1] = new_member(1, 5);
	Partner reserve = lead;
	lead.training.known[1] = 0;
	roster.team[1].training.known[1] = 0;
	CHECK(next_surfer(-1, 1) < 0);
	teach(roster.team + 1, 0, 1);
	CHECK(next_surfer(-1, 1) == 1);
	int flags = maps[home].flags;
	maps[home].flags &= ~SURF_OK;
	CHECK(!can_board());
	maps[home].flags = flags;
	access_rules[USE_SURF] = -1;
	CHECK(next_surfer(-1, 1) == 0);
	access_rules[USE_SURF] = item + 1;
	board(1);
	CHECK(travel == 4 && surf_rider == 1 && walk.crossing);
	for (int i = 0; i < 12; i++) {
		field_tick(0, (circlePosition){ 0 });
	}
	make_save(&snapshot);
	CHECK(restore_save(&snapshot, sizeof snapshot) && surf_rider == 1);
	lead = reserve;
	roster.count = 1;
	at_tile(home, 5, 7, 2, 4);
	surf_rider = lead.id;
	CHECK(mount_for(surf_rider)->art && mount_for(surf_rider)->seat == 530);
	CHECK(can_walk(5, 6));
	slide(0, -.5f, true);
	slide(0, -.45f, true);
	CHECK(travel == 4 && game.y == 6 && can_walk(5, 5));
	float water = height_at(maps + home, 5, 6);
	make_save(&snapshot);
	CHECK(restore_save(&snapshot, sizeof snapshot) && travel == 4 && surf_rider == lead.id);
	at_tile(home, 4, 6, 1, 3);
	CHECK(travel == 3 && can_walk(5, 6) && !can_walk(4, 7));
	slide(.5f, 0, true);
	CHECK(game.x == 5 && height_at(maps + home, 5, 6) > water + 1.5f);
	make_save(&snapshot);
	CHECK(restore_save(&snapshot, sizeof snapshot) && travel == 3 && surf_rider < 0);
	at_tile(home, 12, 9, 2, 0);
	set_travel(3, true);
	circlePosition neutral = { 0 };
	field_tick(KEY_B, neutral);
	CHECK(walk.wheelie && !walk.trick);
	field_tick(0, neutral);
	CHECK(!walk.wheelie);
	field_tick(KEY_B | KEY_DUP, neutral);
	CHECK(walk.wheelie && walk.moving && !walk.trick);
	locate_walker();
	for (int j = 0; j < 16; j++) {
		field_tick(KEY_B, neutral);
	}
	CHECK(walk.trick == HOP && step == 7);
	locate_walker();
	field_tick(KEY_B | KEY_DLEFT, neutral);
	CHECK(walk.trick == SIDE_HOP);
	locate_walker();
	field_tick(KEY_B | KEY_DDOWN, neutral);
	CHECK(walk.trick == TURN_HOP);
}
static void check_detector(void) {
	at_tile(home, 5, 7, 2, 4);
	surf_rider = lead.id;
	CHECK(available_rods() == 1);
	mounts[lead.id].fish = 0;
	CHECK(!available_rods() && !cast_line());
	mounts[lead.id].fish = 1;
	int level = game.seen[lead.id];
	game.seen[lead.id] = 0;
	sight(lead.id);
	search_for(1);
	CHECK(!search.active && mode == MESSAGE);
	game.seen[lead.id] = level;
	search_for(1);
	CHECK(search.active && cell(maps + home, search.x, search.y)->reserved);
	search.x = 5;
	search.y = 4;
	walk.slow_water = true;
	CHECK(track_step() && search.active);
	walk.slow_water = false;
	CHECK(track_step() && !search.active);
	at_tile(home, 12, 9, 0, 0);
	search = (Search){ .x = 12, .y = 5, .active = true, .started = clock_ms, .last_distance = 25 };
	CHECK(track_step() && search.active);
	game.y = 8;
	CHECK(track_step() && !search.active);
	search.active = true;
	walk.sneaking = true;
	CHECK(track_step() && search.active);
	game.x = 15;
	walk.sneaking = false;
	CHECK(track_step() && search.active);
	reset_search(true);
}
static void check_moves(void) {
	at_tile(home, 14, 5, 2, 0);
	int original = moves[0].serial;
	for (int action = USE_CUT; action <= USE_DIVE; action++) {
		int rule = access_rules[action];
		moves[0].serial = field_move[action];
		CHECK(field_user(action, -1, 1) == 0);
		access_rules[action] = 0;
		CHECK(field_user(action, -1, 1) < 0);
		access_rules[action] = -1;
		moves[0].serial = 0;
		CHECK(field_user(action, -1, 1) == 0);
		access_rules[action] = rule;
	}
	for (int k = 0; k < 3; k++) {
		int x = (int[]){ 14, 15, 17 }[k];
		game.x = x;
		CHECK(!can_walk(x, 4));
		moves[0].serial = field_move[USE_CUT + k];
		interact();
		CHECK(mode == USE_CONFIRM);
		menu_input(KEY_A, -1, -1);
		if (k < 2) {
			CHECK(can_walk(x, 4));
		} else {
			CHECK(strength_on && press_boulder(0, -1) && can_walk(x, 4) && !can_walk(x, 3));
		}
		mode = FIELD;
	}
	CHECK(persist(1));
	reset_features();
	CHECK(!can_walk(14, 4) && !strength_on);
	CHECK(persist(0) && strength_on && can_walk(14, 4) && can_walk(15, 4) && !can_walk(17, 3));
	at_tile(home, 2, 15, 2, 4);
	moves[0].serial = 127;
	CHECK(!can_walk(2, 14));
	interact();
	CHECK(mode == USE_CONFIRM);
	menu_input(KEY_A, -1, -1);
	for (int i = 0; i < 40 && mode == CASCADE; i++) {
		cascade_tick();
	}
	CHECK(game.y == 11 && travel == 4);
	face = 0;
	interact();
	for (int i = 0; i < 40 && mode == CASCADE; i++) {
		cascade_tick();
	}
	CHECK(game.y == 15);
	at_tile(home, 3, 12, 0, 4);
	surf_rider = lead.id;
	moves[0].serial = 291;
	interact();
	CHECK(mode == USE_CONFIRM);
	menu_input(KEY_A, -1, -1);
	CHECK(game.map == 3 && game.x == 1 && game.y == 1 && travel == 4 && areas[3].underwater);
	interact();
	menu_input(KEY_A, -1, -1);
	CHECK(game.map == home && game.x == 3 && game.y == 12 && travel == 4 && surf_rider == lead.id);
	moves[0].serial = original;
}
static void check_sight(void) {
	at_tile(1, 12, 10, 2, 0);
	Event *npc = maps[1].events + 1;
	Event saved = *npc;
	npc->x = 12;
	npc->y = 7;
	npc->sx = 0;
	npc->sy = 1;
	npc->range = 3;
	int n = areas[1].count;
	areas[1].count = 1;
	active_objects[0] = (Feature){ .kind = ROCK, .x = 12, .y = 8 };
	arrive();
	CHECK(mode != APPROACH);
	areas[1].count = 0;
	arrive();
	CHECK(mode == APPROACH && approach_cells == 2 && approach_offset() == 0);
	uint64_t old = motion_clock;
	motion_clock += 31ull * SYSCLOCK_ARM11;
	CHECK(approach_offset() == 1);
	motion_clock += 7ull * SYSCLOCK_ARM11;
	approach_tick();
	CHECK(mode == MESSAGE && follow == BATTLE && speaker_event == 1 && face == 2);
	motion_clock = old;
	*npc = saved;
	areas[1].count = n;
	alert_event = speaker_event = -1;
}
extern "C" int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	// Show a short, deterministic visual inspection sequence after the
	// result. No input or script from the project can start it in a release.
	if (!failed && frame == 7) {
		at_tile(home, 4, 6, 1, 3);
		set_travel(3, true);
	}
	if (!failed && frame == 14) {
		at_tile(home, 5, 8, 2, 4);
		surf_rider = lead.id;
	}
	if (!failed && frame == 20) {
		at_tile(home, 5, 6, 2, 4);
		surf_rider = lead.id;
		orbit = 1.57079633f;
	}
	if (!failed && frame == 25) {
		at_tile(home, 12, 9, 0, 0);
		say("Field checks passed", "Visual inspection complete.", FIELD);
	}
	int r = application_play(upper, lower, !failed && frame >= 9 && frame < 14 ? KEY_B : 0, -1, -1);
	if (frame == 3) {
		bool fixture = num_maps >= 4 && home == 0 && maps[0].w == 24 && maps[0].h == 18 && maps[0].n >= 2 && maps[1].n >= 2 && num_species >= 2 && num_moves >= 2 && maps[0].ne >= 2 && areas[0].count == 5;
		for (int a = 0; a < ACTION_COUNT; a++) {
			fixture &= access_rules[a] > 0 && access_rules[a] <= num_items;
		}
		CHECK(fixture);
		if (fixture) {
			at_tile(home, 12, 9, 0, 0);
			check_motion_index();
			check_inputs();
			check_riding();
			check_detector();
			check_moves();
			check_sight();
			at_tile(home, 12, 9, 0, 0);
		}
		char line[90];
		if (failed) {
			snprintf(line, sizeof line, "%d ARM checks. %d failures. First failure at line %d.", checks, failed, first_failure);
		} else {
			snprintf(line, sizeof line, "All %d ARM checks passed.", checks);
		}
		say(failed ? "Field checks failed" : "Field checks passed", line, FIELD);
	}
	return r;
}
