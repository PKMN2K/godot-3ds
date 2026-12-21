/**************************************************************************/
/*  ride_checks.cpp                                                       */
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

#define play application_play
#include "../game.cpp"
#undef play

// Run only in a fresh emulator profile. The private fixture places the six
// obstacles and one hidden pickup described in the standalone guide.
static int passed, failed, lines_failed[6];
static void verify(bool ok, int line) {
	if (ok) {
		passed++;
	} else {
		lines_failed[min2(failed++, 5)] = line;
	}
}
#define EXPECT(expr) verify((expr), __LINE__)
static void place(int x, int y, int dir) {
	set_travel(0, false);
	face = dir;
	enter_map(0, x, y, true);
}
static void finish_crossing() {
	for (int i = 0; i < 14 && step; i++) {
		advance_step(terrain_here());
	}
	EXPECT(!step);
}
static void check_gates() {
	EXPECT(ultra_rules && num_maps > 1 && num_trainers && num_items);
	EXPECT(field_player() == player && ride_wear[0] && ride_wear[1]);
	for (int i = 1; i < RIDE_COUNT; i++) {
		EXPECT(has_ride(i));
		EXPECT(rides[i].art && rides[i].size >= 100);
	}
	EXPECT(!has_ride(0) && !has_ride(RIDE_COUNT));
	for (int i = 0; i <= USE_DIVE; i++) {
		access_rules[i] = -1;
		EXPECT(!unlocked(i) && field_user(i, -1, 1) < 0 && !protected_move(field_move[i]));
	}
	access_rules[USE_MACH] = 1;
	access_rules[USE_ACRO] = 1;
	EXPECT(!unlocked(USE_MACH) && !unlocked(USE_ACRO));
	EXPECT(item_action(0) != USE_MACH && item_action(0) != USE_ACRO);
	int gate = rides[TAUROS].gate, stock = game.stock[0], win = game.won[0];
	rides[TAUROS].gate = 1;
	game.stock[0] = 0;
	use_ride(TAUROS);
	EXPECT(!riding() && mode == MESSAGE);
	game.stock[0] = 1;
	EXPECT(has_ride(TAUROS));
	rides[TAUROS].gate = 256;
	game.won[0] = 0;
	EXPECT(!has_ride(TAUROS));
	game.won[0] = 1;
	EXPECT(has_ride(TAUROS));
	game.won[0] = win;
	game.stock[0] = stock;
	rides[TAUROS].gate = gate;
	mode = FIELD;
	input(KEY_Y, -1, -1);
	EXPECT(mode == RIDE_PAGER);
	input(0, -1, -1);
	pager_input(KEY_TOUCH, 195, 37);
	EXPECT(pager.choice == STOUTLAND);
	pager_input(KEY_X, -1, -1);
	EXPECT(pager.assign);
	pager_input(KEY_TOUCH, 8, 213);
	EXPECT(pager.keys[0] == STOUTLAND);
	pager_input(KEY_X, -1, -1);
	pager_input(KEY_DRIGHT, -1, -1);
	EXPECT(!pager.keys[0] && pager.keys[1] == STOUTLAND);
	pager_input(KEY_X, -1, -1);
	pager_input(KEY_DRIGHT, -1, -1);
	EXPECT(!pager.keys[1]);
	for (int i = 0; i < 4; i++) {
		pager.choice = i + 1;
		pager_input(KEY_X, -1, -1);
		pager_input(pager_keys[i], -1, -1);
		EXPECT(pager.keys[i] == i + 1);
	}
	pager_input(KEY_B, -1, -1);
	input(KEY_DUP, -1, -1);
	EXPECT(pager.active == TAUROS && mode == FIELD);
	EXPECT(field_player() == ride_wear[0] && field_clip(motions + field_player(), true, false) == 5);
	input(0, -1, -1);
	input(KEY_DUP, -1, -1);
	EXPECT(!riding());
	input(0, -1, -1);
	open_atlas();
	atlas_input(KEY_R | KEY_Y | KEY_L, -1, -1);
	EXPECT(!travel && !riding());
	mode = FIELD;
	open_scanner();
	EXPECT(mode == FIELD && !spontaneous_search(true));
	int camera = viewPreset;
	input(KEY_TOUCH, 200, 14);
	EXPECT(mode == FIELD && viewPreset == (camera + 1) % 4);
	input(0, -1, -1);
	open_pager();
	pager_input(KEY_TOUCH, 56, 81);
	EXPECT(pager.choice == LAPRAS);
	pager_input(KEY_TOUCH, 162, 215);
	EXPECT(pager.assign);
	pager_input(KEY_B, -1, -1);
	EXPECT(mode == RIDE_PAGER && !pager.assign);
	pager_input(KEY_B, -1, -1);
	event_travel(11);
	EXPECT(!travel);
}
static void check_field_rides() {
	place(14, 9, 1);
	EXPECT(feature_at(15, 9, ROCK) && !can_walk(15, 9));
	interact();
	EXPECT(mode == RIDE_PAGER && pager.choice == TAUROS);
	pager_input(KEY_A, -1, -1);
	EXPECT(riding() && !press_boulder(1, 0) && ride_rate(100) == 50);
	pager.action = true;
	EXPECT(ride_speed() > 8 && press_boulder(1, 0) && can_walk(15, 9));
	PuzzleSave puzzle;
	save_puzzle(&puzzle);
	reset_features();
	EXPECT(!can_walk(15, 9));
	restore_puzzle(&puzzle);
	EXPECT(can_walk(15, 9) && !can_walk(16, 9));
	use_ride(MUDSDALE);
	EXPECT(can_walk(16, 9) && ride_rate(100) == 65);
	game.x = 16;
	use_ride(ON_FOOT);
	EXPECT(mode == MESSAGE && pager.active == MUDSDALE);
	place(12, 11, 0);
	use_ride(TAUROS);
	pager.action = true;
	EXPECT(!press_boulder(0, 1));
	use_ride(MACHAMP);
	EXPECT(!press_boulder(0, 1) && ride_rate(100) == 100);
	pager.action = true;
	EXPECT(press_boulder(0, 1) && feature_at(12, 13, BOULDER));
	save_puzzle(&puzzle);
	reset_features();
	restore_puzzle(&puzzle);
	EXPECT(feature_at(12, 13, BOULDER));
	place(12, 9, 2);
	use_ride(STOUTLAND);
	EXPECT(ride_rate(100) == 55);
	unsigned flags = maps[0].flags;
	maps[0].flags &= ~BIKE_OK;
	use_ride(TAUROS);
	EXPECT(mode == MESSAGE && pager.active == STOUTLAND);
	maps[0].flags = flags;
	mode = FIELD;
	int j = scent_target();
	EXPECT(j >= 0 && can_walk(12, 8));
	if (j >= 0) {
		const Event &v = maps[0].events[j];
		int stock = game.stock[v.ref];
		EXPECT(hidden_pickup(&v) && v.x == 12 && v.y == 8);
		interact();
		EXPECT(picked(j) && scent_target() < 0 && game.stock[v.ref] == stock + v.dx);
		mode = FIELD;
		interact();
		EXPECT(game.stock[v.ref] == stock + v.dx);
	}
}
static void check_water() {
	place(12, 9, 0);
	use_ride(LAPRAS);
	EXPECT(!riding() && !travel);
	place(12, 2, 2);
	EXPECT(can_board());
	int flags = maps[0].flags;
	maps[0].flags &= ~SURF_OK;
	EXPECT(!can_board());
	maps[0].flags = flags;
	use_ride(LAPRAS);
	EXPECT(step && travel == 4 && surf_rider < 0);
	finish_crossing();
	EXPECT(game.y == 1 && ride_rate(100) == 20);
	EXPECT(field_player() == ride_wear[1] && motions[field_player()].slot[7].samples > 1);
	face = 3;
	EXPECT(available_rods() == 1);
	EXPECT(cast_line() && mode == FISHING && fishing.rod == FISH && fishing.distance == 1);
	mode = FIELD;
	face = 2;
	EXPECT(!cast_line());
	use_ride(ON_FOOT);
	EXPECT(travel == 4 && pager.active == LAPRAS && mode == MESSAGE);
	mode = FIELD;
	use_ride(SHARPEDO);
	EXPECT(travel == 4 && !step && ride_rate(100) == 15);
	face = 3;
	EXPECT(!cast_line() && !available_rods());
	face = 1;
	EXPECT(!press_boulder(1, 0) && !can_walk(13, 1));
	pager.action = true;
	EXPECT(press_boulder(1, 0) && can_walk(13, 1));
	PuzzleSave puzzle;
	save_puzzle(&puzzle);
	reset_features();
	EXPECT(!can_walk(13, 1));
	restore_puzzle(&puzzle);
	EXPECT(can_walk(13, 1));
	static FieldSave save;
	make_save(&save);
	int stored_face = face;
	pager = {};
	EXPECT(restore_save(&save, sizeof save));
	EXPECT(travel == 4 && pager.active == SHARPEDO && surf_rider < 0 && face == stored_face);
	for (int i = 0; i < 4; i++) {
		EXPECT(pager.keys[i] == i + 1);
	}
	rides[SHARPEDO].gate = 0;
	EXPECT(!restore_save(&save, sizeof save));
	rides[SHARPEDO].gate = -1;
	save.version ^= 1u << 9;
	save.sum = checksum(&save, offsetof(FieldSave, sum));
	EXPECT(!restore_save(&save, sizeof save));
	mode = FIELD;
	locate_walker();
	cross_bank(0, 1);
	finish_crossing();
	EXPECT(game.y == 2 && !travel && !riding());
	EXPECT(field_player() == player);
	place(11, 2, 2);
	EXPECT(cast_line() && mode == FISHING);
}
static void check_return() {
	place(12, 9, 0);
	use_ride(TAUROS);
	static FieldSave save;
	make_save(&save);
	pager = {};
	EXPECT(restore_save(&save, sizeof save));
	EXPECT(pager.active == TAUROS && !travel);
	save.version = (save.version & ~(7 << 6)) | (1 << 6);
	save.sum = checksum(&save, offsetof(FieldSave, sum));
	EXPECT(!restore_save(&save, sizeof save));
	save.version = 1;
	save.sum = checksum(&save, offsetof(FieldSave, sum));
	EXPECT(restore_save(&save, sizeof save) && !riding() && !pager.keys[0]);
	int flags = maps[0].flags;
	maps[0].flags &= ~FLY_OUT;
	use_ride(CHARIZARD);
	EXPECT(mode == MESSAGE && game.map == 0);
	maps[0].flags = flags;
	mode = FIELD;
	visited[0] &= ~2u;
	use_ride(CHARIZARD);
	EXPECT(mode == ATLAS && fly_only && !atlas_stop(1));
	destination = 1;
	atlas_input(KEY_A, -1, -1);
	EXPECT(game.map == 0 && mode == MESSAGE);
	visited[0] |= 2;
	mode = FIELD;
	use_ride(CHARIZARD);
	EXPECT(mode == ATLAS && destination == 1);
	atlas_input(KEY_A, -1, -1);
	EXPECT(mode == GLIDE && game.map == 0);
	RideProfile &profile = rides[CHARIZARD];
	TrainerMotion &mount = motions[profile.art];
	int count = mount.slot[4].samples;
	EXPECT(glide.slot == 4 && !profile.paired);
	EXPECT(glide.rider && glide.rider == ride_wear[0] && glide.rider != ride_wear[1]);
	EXPECT(count > 2 && count == motions[glide.rider].slot[GLIDE_RIDER].samples);
	EXPECT(glide.duration == ((count - 1) * 1000u + 29) / 30);
	Glide wrap = glide;
	wrap.start = 0xffffff00u;
	EXPECT(wrap.fraction(wrap.start) == 0.f);
	float mid = wrap.fraction(wrap.start + wrap.duration / 2);
	EXPECT(fabsf(mid - .5f) < .02f);
	EXPECT(wrap.fraction(wrap.start + wrap.duration + 1) == 1.f);
	EXPECT(glide_sample(profile.art, 4, mid) == glide_sample(glide.rider, GLIDE_RIDER, mid));
	EXPECT(glide_sample(glide.rider, GLIDE_RIDER, 1.f) == count - 1);
	profile.paired = true;
	begin_glide();
	EXPECT(!glide.rider && glide.slot == 4);
	mount.slot[4].samples = 0;
	begin_glide();
	EXPECT(!glide.rider && glide.slot != 4 && glide.duration == 1200);
	mount.slot[4].samples = count;
	profile.paired = false;
	begin_glide();
	input(KEY_A, -1, -1);
	EXPECT(game.map == 1 && !riding() && !travel);
	place(12, 9, 0);
	use_ride(CHARIZARD);
	atlas_input(KEY_A, -1, -1);
	EXPECT(mode == GLIDE && destination == 1);
	glide.start = clock_ms - glide.duration + 1;
	input(0, -1, -1);
	EXPECT(game.map == 0 && mode == GLIDE);
	--glide.start;
	input(0, -1, -1);
	EXPECT(game.map == 1 && !riding() && field_player() == player);
	place(12, 9, 0);
	use_ride(CHARIZARD);
	atlas_input(KEY_A, -1, -1);
	input(KEY_TOUCH, 150, 200);
	EXPECT(game.map == 1 && !riding() && !travel);
}
static void check_pager() {
	place(12, 9, 0);
	check_gates();
	if (!failed) {
		check_field_rides();
		check_water();
		check_return();
	}
	char line[120];
	if (failed) {
		snprintf(line, sizeof line, "%d of %d failed. %d %d %d %d %d %d", failed, passed + failed, lines_failed[0], lines_failed[1], lines_failed[2], lines_failed[3], lines_failed[4], lines_failed[5]);
	} else {
		snprintf(line, sizeof line, "%d checks passed. Seven rides, controls, gates and saves.", passed);
	}
	say(failed ? "Ride checks failed" : "Ride checks passed", line, FIELD);
}
extern "C" int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	int result = application_play(upper, lower, 0, -1, -1);
	if (frame == 6) {
		check_pager();
	}
	return result;
}
