/**************************************************************************/
/*  field_checks.c                                                        */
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

// Run against the route built by field_battle_test.gd on the actual ARM runtime.
static int tests_run, problem;
#define REQUIRE(cond)            \
	do {                         \
		++tests_run;             \
		if (!(cond) && !problem) \
			problem = __LINE__;  \
	} while (0)
enum { TONIC,
	PRISM,
	CORD,
	FLASH_ORB,
	ACE_ORB,
	FRUIT,
	SPRAY,
	REMEDY,
	REVIVER };
static FieldSave saved;

static void set_ticket(int ticket) {
	uint32_t seed = 0;
	do {
		rng = ++seed;
	} while (roll(100) != ticket);
	rng = seed;
}
static void check_generation(void) {
	uint32_t seed = rng;
	Species target = { .wild = { 11, 22, 33 } };
	const int rates[][5] = {
		{ 0, 4, 40, 10, 0 }, { 5, 9, 40, 10, 0 }, { 10, 24, 45, 15, 5 },
		{ 25, 49, 50, 20, 15 }, { 50, 99, 50, 20, 20 }, { 100, 999, 50, 30, 25 }
	};
	for (int t = 0; t < 6; t++) {
		const SearchTier *tier = search_tier(rates[t][0]);
		REQUIRE(tier == search_tiers + t && tier == search_tier(rates[t][1]) && tier->hidden == rates[t][4]);
		for (int improved = 0; improved < 2; improved++) {
			int traits = improved ? WILD_ITEMS : 0;
			for (int k = 0; k < 100; k++) {
				int a = rates[t][2] + 5 * improved, b = a + rates[t][3] + 5 * improved;
				REQUIRE(search_item(&target, tier, traits, k) == (k < a ? 11 : k < b ? 22
																					 : 0));
			}
		}
	}
	for (int k = 0; k < 100; k++) {
		set_ticket(k);
		REQUIRE(wild_item(&target, 0) == (k < 50 ? 11 : k < 55 ? 22
															   : 0));
		set_ticket(k);
		REQUIRE(wild_item(&target, WILD_ITEMS) == (k < 60 ? 11 : k < 80 ? 22
																		: 0));
	}
	target.wild[1] = 11;
	uint32_t constant = rng;
	REQUIRE(wild_item(&target, 0) == 11 && rng == constant);
	target.wild[0] = target.wild[1] = 0;
	REQUIRE(!wild_item(&target, WILD_ITEMS) && rng == constant);
	for (int chain = 0; chain < 100; chain++) {
		set_ticket(3);
		REQUIRE(search_boosted(chain));
		set_ticket(4);
		REQUIRE(search_boosted(chain) == (chain % 5 == 4));
		search.chain = chain;
		search.hidden = true;
		finish_search(true);
		REQUIRE(search.chain == (chain + 1) % 100 && !search.hidden);
	}
	REQUIRE(search_checks(48, false) == 1 && search_checks(49, true) == 10 && search_checks(99, true) == 15);
	REQUIRE(search_shiny_tickets(0) == 0 && search_shiny_tickets(1) == 1 && search_shiny_tickets(99) == 6);
	REQUIRE(search_shiny_tickets(100) == 6 && search_shiny_tickets(101) == 7 && search_shiny_tickets(200) == 8);
	REQUIRE(search_shiny_tickets(201) == 9 && search_shiny_tickets(999) == 16);
	REQUIRE(!search_stars(search_tiers, false) && search_stars(search_tiers, true) == 1);
	set_ticket(9);
	REQUIRE(search_stars(search_tier(100), true) == 3);

	int initial = species[0].types_id[1], first = species[0].types_id[0], other = species[1].types_id[0];
	const int methods[] = { GRASS, GRASS, GRASS, GRASS | 8 | (2 << 4), CAVE, SURF, GRASS | 4 | (1 << 4) };
	const Encounter rows[] = { { 0, 999, 3, 3 }, { 0, 1, 4, 15 }, { 1, 1, 30, 30 }, { 0, 1, 40, 40 }, { 0, 1, 50, 50 }, { 0, 1, 60, 60 }, { 1, 1, 7, 7 } };
	static Map m;
	m.methods = methods;
	m.wild = rows;
	m.ne = 7;
	REQUIRE(matching_members(&m, 3, first) == 4 && matching_members(&m, 3, other) == 1);
	REQUIRE(matching_members(&m, 6, first) == 1 && matching_members(&m, 6, other) == 1);
	REQUIRE(pool_row(&m, GRASS, HORDE_ROWS, other + 1) == 3);
	REQUIRE(pool_row(&m, SURF, ALL_ROWS, other + 1) == 5);
	species[0].types_id[1] = other;
	REQUIRE(matching_members(&m, 3, other) == 5 && matching_members(&m, 0, other) == 1);
	species[0].types_id[1] = initial;
	m.ne = 3;
	for (int k = 0; k < 100; k++) {
		set_ticket(k);
		REQUIRE(wild_row(&m, GRASS, first + 1) == k % 2);
		REQUIRE(wild_row(&m, GRASS, other + 1) == 2);
	}
	m.ne = 7;
	REQUIRE(wild_level(&m, 0, WILD_HIGH) == 15 && wild_level(&m, 0, 0) == 3);
	REQUIRE(wild_level(&m, 3, WILD_HIGH) == 40);
	REQUIRE(search_base(&m, 3, WILD_HIGH) == 4);
	m.ne = 3;
	REQUIRE(search_base(&m, 0, WILD_HIGH) == 4);
	for (int k = 0; k < 20; k++) {
		uint32_t before = rng;
		int raw = wild_level(&m, 1, 0);
		rng = before;
		REQUIRE(wild_level(&m, 1, WILD_HIGH) == min2(15, raw + 5));
		int base = search_base(&m, 0, 0);
		REQUIRE(base == 3 || base == 4);
	}
	int level = lead.level, gender = journey.partners[0].gender, ratio = evolution_sets[1].gender;
	lead.level = 12;
	REQUIRE(blocked_group(7, WILD_DETER, false, false) && !blocked_group(8, WILD_DETER, false, false));
	REQUIRE(blocked_group(11, 0, true, false) && !blocked_group(12, 0, true, false));
	REQUIRE(!blocked_group(1, WILD_DETER, true, true));
	journey.partners[0].gender = 0;
	evolution_sets[1].gender = 127;
	REQUIRE(wild_gender(1, WILD_CHARM) == 1);
	journey.partners[0].gender = 1;
	REQUIRE(wild_gender(1, WILD_CHARM) == 0);
	evolution_sets[1].gender = 255;
	REQUIRE(wild_gender(1, WILD_CHARM) == 2);
	evolution_sets[1].gender = 254;
	REQUIRE(wild_gender(1, WILD_CHARM) == 1);
	evolution_sets[1].gender = 0;
	REQUIRE(wild_gender(1, WILD_CHARM) == 0);
	evolution_sets[1].gender = ratio;
	journey.partners[0].gender = gender;
	lead.level = level;
	rng = seed;
}
static void check_encounter_pacing(void) {
	Map *m = maps + game.map;
	static Map saved_map;
	saved_map = *m;
	uint32_t seed = rng;
	int old_grace = grace_steps, old_travel = travel;
	bool slow = walk.slow_water;
	int old_held = journey.partners[0].held;
	REQUIRE(!m->adaptive && step_rate(m, GRASS) == 100);
	REQUIRE(!read_pacing(m, 101) && !read_pacing(m, 128 + 101));
	for (int i = 0; i < 3; i++) {
		REQUIRE(!read_pacing(m, 128 | (5 << (8 + 3 * i))));
	}
	REQUIRE(!read_pacing(m, 128 | (1 << 17)) && !read_pacing(m, UINT32_MAX));
	REQUIRE(read_pacing(m, 138 | (2 << 11) | (4 << 14)) && m->adaptive && m->horde_rate == 10);
	REQUIRE(m->curves[GRASS] == 0 && m->curves[CAVE] == 2 && m->curves[SURF] == 4);
	const int expected[][4] = { { 3, 1, 13, 2 }, { 3, 1, 13, 1 }, { 2, 18, 7, 8 }, { 2, 10, 11, 4 }, { 1, 12, 7, 3 } };
	for (int i = 0; i < 5; i++) {
		m->curves[GRASS] = i;
		for (int post = 0; post <= 1; post++) {
			reset_pace();
			if (post) {
				pacing.method = GRASS;
				pacing.post = true;
			}
			for (int step_number = 1; step_number <= 100; step_number++) {
				int age = step_number - (post ? expected[i][3] : 1);
				int want = post && age <= 0 ? 0 : min2(expected[i][2], 1 + expected[i][0] * (age / expected[i][1]));
				REQUIRE(step_rate(m, GRASS) == want);
			}
		}
	}
	m->curves[GRASS] = 0;
	REQUIRE(step_rate(m, CAVE) == 1 && step_rate(m, GRASS) == 1 && step_rate(m, GRASS) == 4);
	pacing.steps = 65535;
	REQUIRE(step_rate(m, GRASS) == 13 && pacing.steps == 65535);
	travel = 0;
	journey.partners[0].held = 0;
	REQUIRE(modified_rate(13) == 13);
	travel = 3;
	REQUIRE(modified_rate(13) == 10 && modified_rate(1) == 0);
	travel = 4;
	walk.slow_water = false;
	REQUIRE(modified_rate(7) == 2 && modified_rate(3) == 0);
	walk.slow_water = true;
	REQUIRE(modified_rate(7) == 1 && modified_rate(4) == 0);
	Item original = items[CORD];
	items[CORD].effect = HOLD;
	items[CORD].param = CLEANSE_TAG;
	journey.partners[0].held = CORD + 1;
	travel = 0;
	REQUIRE(item_valid(items + CORD) && modified_rate(13) == 8);
	items[CORD].param++;
	REQUIRE(!item_valid(items + CORD));
	items[CORD] = original;
	journey.partners[0].held = old_held;

	int methods[] = { GRASS, GRASS | 8, GRASS | 4, GRASS | 8, CAVE, SURF | 8 };
	const Encounter wild[] = { { 0, 2, 2, 3 }, { 1, 4, 2, 3 }, { 1, 3, 2, 3 }, { 0, 1, 2, 3 }, { 0, 2, 2, 3 }, { 0, 7, 2, 3 } };
	m->ne = 6;
	m->methods = methods;
	m->wild = wild;
	REQUIRE(pool_weight(m, GRASS, ORDINARY_ROWS) == 5 && pool_weight(m, GRASS, HORDE_ROWS) == 5);
	REQUIRE(pick_row(m, GRASS, HORDE_ROWS, 3) == 1 && pick_row(m, GRASS, HORDE_ROWS, 4) == 3);
	REQUIRE(pick_row(m, GRASS, ORDINARY_ROWS, 2) == 2 && pick_row(m, GRASS, ORDINARY_ROWS, 5) == -1);
	for (int t = 0; t < 100; t++) {
		set_ticket(t);
		int row = wild_row(m, GRASS, 0);
		REQUIRE(t < 10 ? row == 1 || row == 3 : row == 0 || row == 2);
	}
	m->horde_rate = 0;
	set_ticket(0);
	REQUIRE(in_pool(m, wild_row(m, GRASS, 0), GRASS, ORDINARY_ROWS));
	methods[0] = methods[2] = CAVE;
	REQUIRE(in_pool(m, wild_row(m, GRASS, 0), GRASS, HORDE_ROWS));
	methods[0] = GRASS;
	m->horde_rate = 100;
	set_ticket(99);
	REQUIRE(in_pool(m, wild_row(m, GRASS, 0), GRASS, HORDE_ROWS));
	REQUIRE(wild_row(m, SURF, 0) == 5 && wild_row(m, FISH, 0) == -1);
	int x = game.x, y = game.y;
	game.x = 11;
	game.y = 9;
	grace_steps = 3;
	locate();
	REQUIRE(!grace_steps && pacing.method == -1);
	after_battle_pace();
	REQUIRE(!grace_steps && pacing.post && pacing.method == GRASS);
	uint32_t prior_roll = rng;
	check_wild(false);
	check_wild(false);
	REQUIRE(rng == prior_roll && pacing.steps == 2);
	set_ticket(99);
	check_wild(false);
	REQUIRE(pacing.steps == 3 && mode != BATTLE);
	// Repel still rejects the only eligible levels without starting a battle.
	set_ticket(0);
	check_wild(true);
	REQUIRE(pacing.steps == 4 && mode != BATTLE);
	m->ne = 0;
	check_wild(false);
	REQUIRE(pacing.method == -1 && !pacing.steps);
	game.x = x;
	game.y = y;
	*m = saved_map;
	reset_pace();
	grace_steps = old_grace;
	travel = old_travel;
	walk.slow_water = slow;
	rng = seed;
}
static void check_fishing(void) {
	uint64_t now = motion_clock;
	uint32_t seed = rng;
	Map *m = maps + game.map;
	int n = m->ne;
	const int *old = m->methods;
	int rows[] = { FISH, FISH | (1 << 16), FISH | (2 << 16) };
	const int waits[] = { 30, 45, 60, 75, 90, 105, 120 };
	const int windows[] = { 10, 25, 40, 55, 60 };
	for (int i = 0; i < 7; ++i) {
		REQUIRE(bite_wait(i) == waits[i]);
	}
	for (int i = 0; i < 5; ++i) {
		REQUIRE(bite_window(i) == windows[i]);
	}
	for (int h = 0; h < 24; ++h) {
		int base = h < 4 ? 49 : h <= 10 ? 69
				: h < 18				? 49
				: h < 20				? 69
										: 49;
		REQUIRE(fishing_rate(h, 0) == base && fishing_rate(h, 1) == base + 20);
		REQUIRE(fishing_rate(h, 2) == min2(100, base + 40) && fishing_rate(h, 3) == 100);
	}
	REQUIRE(bonus_rolls(0) == 0 && bonus_rolls(1) == 2 && bonus_rolls(19) == 38 && bonus_rolls(20) == 40 && bonus_rolls(9999) == 40);
	Partner p = lead;
	p.training.shiny = 0;
	uint32_t shiny_seed = 0;
	do {
		rng = ++shiny_seed;
	} while (roll(4096));
	rng = shiny_seed;
	fishing.chain = 0;
	fishing_rolls(&p);
	REQUIRE(!p.training.shiny && rng == shiny_seed);
	fishing.chain = 1;
	fishing_rolls(&p);
	REQUIRE(p.training.shiny);
	mode = FIELD;
	face = 1;
	REQUIRE(!cast_line() && mode == FIELD);
	face = 0;
	REQUIRE(available_rods() == 1 && cast_line() && mode == FISHING);
	REQUIRE(fishing.rod == FISH && fishing.distance == 2 && fishing_cover() == 0);
	TrainerMotion pose = { 0 };
	pose.slot[FISH_WAIT].samples = 2;
	REQUIRE(field_clip(&pose, true, false) == FISH_WAIT);
	pose.slot[FISH_CAST].samples = pose.slot[FISH_BITE].samples = 7;
	REQUIRE(field_clip(&pose, true, false) == FISH_CAST && field_clip(&pose, false, false) == 1);
	travel = 4;
	REQUIRE(field_clip(&pose, true, false) == FISH_CAST);
	pose.slot[SURF_WAIT].samples = 2;
	REQUIRE(field_clip(&pose, true, false) == SURF_WAIT);
	pose.slot[SURF_CAST].samples = pose.slot[SURF_BITE].samples = 7;
	REQUIRE(field_clip(&pose, true, false) == SURF_CAST && fishing_sample(SURF_CAST, 7) == 0);
	travel = 0;
	REQUIRE(field_clip(&pose, true, false) == FISH_CAST);
	const float track[] = { 0, .1f, -.1f, .2f, .3f, .1f };
	TrainerClip grip = { .samples = 2, .grip = track };
	Point middle = rod_grip(&grip, .5f);
	REQUIRE(fabsf(middle.x - .154f) < .0001f && fabsf(middle.y - .308f) < .0001f && fabsf(middle.z) < .0001f);
	REQUIRE(rod_grip(&grip, 1).x == .2f * TRAINER_SCALE);
	motion_clock += (uint64_t)(CAST_TICKS + fishing.wait - 1) * SYSCLOCK_ARM11;
	reel(0);
	REQUIRE(mode == FISHING && !fishing.bite && field_clip(&pose, true, false) == FISH_WAIT);
	travel = 4;
	REQUIRE(field_clip(&pose, true, false) == SURF_WAIT && fishing_sample(SURF_WAIT, 7) == fishing_sample(FISH_WAIT, 7));
	travel = 0;
	reel(KEY_A);
	REQUIRE(mode == MESSAGE && !fishing.chain && strstr(note, "Too soon"));
	// Seed just the bite roll to keep the test independent of the RTC.
	REQUIRE(cast_line());
	set_ticket(99);
	motion_clock += (uint64_t)(CAST_TICKS + fishing.wait) * SYSCLOCK_ARM11;
	reel(0);
	REQUIRE(mode == MESSAGE && strstr(note, "nibble") && !fishing.chain);
	REQUIRE(cast_line());
	set_ticket(0);
	motion_clock += (uint64_t)(CAST_TICKS + fishing.wait) * SYSCLOCK_ARM11;
	reel(0);
	REQUIRE(mode == FISHING && fishing.bite && field_clip(&pose, true, false) == FISH_BITE);
	travel = 4;
	REQUIRE(field_clip(&pose, true, false) == SURF_BITE && fishing_sample(SURF_BITE, 7) == 0);
	travel = 0;
	motion_clock += (uint64_t)fishing.window * SYSCLOCK_ARM11;
	reel(KEY_A);
	REQUIRE(mode == MESSAGE && strstr(note, "slipped") && !fishing.chain);
	m->methods = rows;
	REQUIRE(available_rods() == 7 && valid_habitat(m, 1, false) && valid_habitat(m, 2, true));
	REQUIRE(cast_line() && mode == RODS);
	rod_input(KEY_UP, -1, -1);
	REQUIRE(fishing.rod == SUPER_ROD);
	rod_input(KEY_DOWN, -1, -1);
	REQUIRE(fishing.rod == FISH);
	rod_input(KEY_TOUCH, 87, 105);
	REQUIRE(mode == FISHING && fishing.rod == GOOD_ROD);
	reel(KEY_B);
	REQUIRE(mode == FIELD);
	REQUIRE(pick_row(m, GOOD_ROD, ALL_ROWS, 2) == 1 && pick_row(m, SUPER_ROD, ALL_ROWS, 0) == 2);
	rows[1] = FISH | (2 << 16);
	REQUIRE(available_rods() == 5 && cast_line() && fishing.rod == FISH);
	rod_input(KEY_TOUCH, 52, 105);
	REQUIRE(mode == RODS && fishing.rod == FISH);
	rod_input(KEY_DOWN, -1, -1);
	REQUIRE(fishing.rod == SUPER_ROD);
	rod_input(KEY_B, -1, -1);
	REQUIRE(mode == FIELD);
	rows[1] = SURF | (1 << 16);
	REQUIRE(!valid_habitat(m, 1, true));
	rows[1] = FISH | (6 << 16);
	REQUIRE(!valid_habitat(m, 1, false));
	rows[1] = FISH | (2 << 16) | (2 << 4) | 4;
	REQUIRE(valid_habitat(m, 1, true) && encounter_guest(rows[1]) == 1 && !valid_habitat(m, 1, false));
	m->ne = 0;
	REQUIRE(!cast_line());
	m->methods = old;
	m->ne = n;
	fishing.chain = 8;
	grace_steps = 1;
	arrive();
	REQUIRE(!fishing.chain);
	mode = TITLE;
	motion_clock = now;
	rng = seed;
}
static void check_field(void) {
	const Map *m = maps + game.map;
	REQUIRE(m->ne == 3 && m->chance == 100);
	REQUIRE(encounter_weight(m, GRASS) == 5 && encounter_weight(m, SURF) == 3 && encounter_weight(m, FISH) == 2);
	REQUIRE(pick_row(m, GRASS, ALL_ROWS, 4) == 0 && pick_row(m, SURF, ALL_ROWS, 0) == 1 && pick_row(m, FISH, ALL_ROWS, 1) == 2);
	REQUIRE(pick_row(m, CAVE, ALL_ROWS, 0) == -1 && pick_row(m, GRASS, ALL_ROWS, 5) == -1);
	REQUIRE(ground_method(cell(m, game.x - 1, game.y)) == GRASS);
	REQUIRE(ground_method(cell(m, game.x, game.y)) == CAVE);
	REQUIRE(ground_method(cell(m, game.x, game.y + 1)) < 0);
	travel = 4;
	REQUIRE(ground_method(cell(m, game.x, game.y + 1)) == SURF);
	travel = 0;
	face = 0;
	uint64_t now = motion_clock;
	for (int i = 1; i <= 2; ++i) {
		REQUIRE(cast_line() && mode == FISHING);
		motion_clock += (uint64_t)(CAST_TICKS + fishing.wait) * SYSCLOCK_ARM11;
		set_ticket(0);
		reel(0);
		REQUIRE(fishing.bite && fishing.chain == i - 1);
		motion_clock += (uint64_t)(fishing.window - 1) * SYSCLOCK_ARM11;
		reel(i == 1 ? KEY_TOUCH : KEY_A);
		REQUIRE(mode == BATTLE && wild_kind == FISH && enemy.id == 0 && fishing.chain == i);
		mode = FIELD;
	}
	motion_clock = now;
	break_cast_chain();
	mode = BAG;
	choice = SPRAY;
	choose_item(KEY_A);
	REQUIRE(field_log.repel == 100 && game.stock[SPRAY] == 2);
	mode = FIELD;
	REQUIRE(!meet_wild(GRASS, true) && mode == FIELD);
	REQUIRE(meet_wild(SURF, true) && enemy.level >= lead.level);
	REQUIRE(meet_wild(GRASS, false) && enemy.id == 1 && enemy.level == 4);
	REQUIRE(registered(false) == 2 && registered(true) == 1 && species[1].number == 2);
}
static void check_catches(void) {
	REQUIRE(phase == ARRIVE_FOE);
	advance_turn();
	REQUIRE(phase == ARRIVE_PLAYER);
	advance_turn();
	REQUIRE(!phase && menu == COMMAND && bag_count() == 6 && bag_item(2) == FLASH_ORB);
	REQUIRE(ball_bonus(QUICK) == 5 && ball_bonus(TIMER) == 1);
	turns_done = 10;
	REQUIRE(ball_bonus(QUICK) == 1 && ball_bonus(TIMER) == 4);
	turns_done = 0;
	float full = capture_rate(STANDARD);
	REQUIRE(full > 66 && full < 67 && capture_rate(QUICK) == 255);
	enemy.condition = SLEEPING;
	REQUIRE(capture_rate(STANDARD) > 2.4f * full);
	enemy.condition = HEALTHY;
	enemy.hp = 1;
	REQUIRE(capture_rate(STANDARD) > full);
	restore_partner(&enemy);
	REQUIRE(!critical_threshold(240, 30) && critical_threshold(240, 31) == 20 && critical_threshold(240, 451) == 80);
	trainer_id = 0;
	catch_wild(ACE_ORB);
	REQUIRE(!phase && game.stock[ACE_ORB] == 2);
	trainer_id = -1;
	roster.count = MAX_SPECIES;
	catch_wild(ACE_ORB);
	REQUIRE(!phase && game.stock[ACE_ORB] == 2);
	roster.count = 1;
	species[1].catch_rate = 1;
	rng = 42;
	catch_wild(PRISM);
	REQUIRE(phase == THROW && !attempt.success && game.stock[PRISM] == 3);
	advance_turn();
	REQUIRE(phase == BREAK_OUT && roster.count == 1 && !game.seen[1]);
	advance_turn();
	advance_turn();
	REQUIRE(phase == ACT && acted == 2 && activeSide == 1);
	species[1].catch_rate = 200;
	restore_partner(&lead);
	WildPlan plan = { .traits = WILD_SYNC | WILD_CHARM, .hidden_index = -1 };
	challenge(1, 4, &plan);
	REQUIRE(enemy_gender != journey.partners[0].gender && enemy.nature == lead.nature && enemy_held == FRUIT + 1);
	prompt_command();
	commands(KEY_TOUCH, 245, 65);
	REQUIRE(menu == BATTLE_BAG);
	commands(KEY_TOUCH, 40, 116);
	REQUIRE(phase == THROW && attempt.success && attempt.shakes == 3 && game.stock[FLASH_ORB] == 3);
	advance_turn();
	REQUIRE(phase == REGISTER && roster.count == 2 && roster.team[1].level == 4 && registered(true) == 2);
	REQUIRE(journey.partners[1].gender == enemy_gender && journey.partners[1].held == FRUIT + 1);
	REQUIRE(ball_bonus(REPEAT) == 3);
	advance_turn();
	REQUIRE(phase == REWARDS && lead.level == 6 && lead.xp == 5 && lead.training.ev[1] == 1);
	REQUIRE(roster.team[1].xp == 0 && !roster.team[1].training.ev[1]);
	advance_turn();
	REQUIRE(!phase && menu == LEARN && caught_rewards() && learn_move == 4);
	commands(KEY_TOUCH, 30, 65);
	REQUIRE(knows(&lead, 4) && !knows(&lead, 0) && lead.pp[0] == 15);
	advance_turn();
	REQUIRE(mode == FIELD && grace_steps == 3);
	REQUIRE(!meet_wild(GRASS, true));
	REQUIRE(lead.training.met_level == 5 && lead.level == 6);
}
static void check_saves(void) {
	REQUIRE(persist(1));
	// Reopen a classic save after appending records. Exercise the final
	// partial word of both discovery and defeat history, then switch back.
	int original_count = num_species;
	const int last = MAX_SPECIES - 1;
	const uint32_t mask = 1u << (last % 32);
	num_species = MAX_SPECIES;
	REQUIRE(persist(0) && !sighted(last));
	sight(last);
	search_level[last] = 123;
	journey.partners[0].defeated[last / 32] |= mask;
	REQUIRE(persist(1));
	field_log.sighted[last / 32] = 0;
	search_level[last] = 0;
	journey.partners[0].defeated[last / 32] = 0;
	REQUIRE(persist(0) && sighted(last) && !game.seen[last] && search_level[last] == 123);
	REQUIRE((journey.partners[0].defeated[last / 32] & mask) != 0);
	num_species = original_count;
	REQUIRE(persist(1) && persist(0) && !sighted(last) && !search_level[last]);
	int old = lead.training.iv[3];
	lead.training.iv[3] = 255;
	game.stock[PRISM] = 0;
	REQUIRE(persist(0) && lead.training.iv[3] == old && knows(&lead, 4) && game.stock[PRISM] == 3 && field_log.repel == 100);
	REQUIRE(journey.partners[1].gender != journey.partners[0].gender && journey.partners[1].held == FRUIT + 1);
	REQUIRE(roster.team[1].nature == lead.nature);
	REQUIRE(roster.team[1].training.ball == FLASH_ORB + 1 && roster.team[1].training.met_level == 4 && met_location(&roster.team[1]) == game.map + 1);
	make_save(&saved);
	saved.sum ^= 1;
	REQUIRE(!restore_save(&saved, sizeof saved));
	saved.sum ^= 1;
	REQUIRE(!restore_save(&saved, sizeof saved - 1));
	REQUIRE(restore_save(&saved, sizeof(WorldSave)) && roster.count == 2 && lead.training.iv[0] == 15 && !field_log.repel);
	REQUIRE(restore_save(&saved, sizeof(JourneySave)));
	REQUIRE(restore_save(&saved, sizeof(Snapshot)));
	REQUIRE(restore_save(&saved, sizeof(Progress)));
	REQUIRE(restore_save(&saved, sizeof saved) && lead.training.ev[1] == 1 && knows(&lead, 4));
	saved.training[0].known[0] = num_moves + 1;
	saved.sum = checksum(&saved, offsetof(FieldSave, sum));
	REQUIRE(!restore_save(&saved, sizeof saved) && knows(&lead, 4));
}
static void check_turns(void) {
	challenge(1, 4, NULL);
	prompt_command();
	enemy_held = 0;
	policy.share = -1;
	REQUIRE(share_available());
	REQUIRE(!caught_rewards() && field_log.share && experience_gain(0) == 96 && experience_gain(1) == 48);
	REQUIRE(!use_medicine(TONIC, 0) && game.stock[TONIC] == 3);
	lead.hp = 1;
	REQUIRE(use_medicine(TONIC, 0) && lead.hp == min2(ceiling_hp(&lead), 21));
	lead.condition = BAD_POISON;
	lead.turns = 3;
	REQUIRE(use_medicine(REMEDY, 0) && !lead.condition && !lead.turns);
	roster.team[1].hp = 0;
	REQUIRE(!use_medicine(TONIC, 1) && use_medicine(REVIVER, 1) && roster.team[1].hp == ceiling_hp(&roster.team[1]) / 2);
	journey.partners[0].held = FRUIT + 1;
	lead.hp = 1;
	held_response(0, false);
	REQUIRE(lead.hp == 11 && !journey.partners[0].held);
	rest_team();
	stages[0][6] = -3;
	REQUIRE(hit_chance(0, moves) == 50);
	stages[0][6] = 0;
	stages[1][7] = 6;
	REQUIRE(hit_chance(0, moves) == 33);
	stages[1][7] = 0;
	int plain = damage(0, moves + 1, 4, false, 100);
	battle_weather = 1;
	REQUIRE(damage(0, moves + 1, 4, false, 100) > plain);
	battle_weather = 2;
	REQUIRE(damage(0, moves + 1, 4, false, 100) < plain && !set_status(&enemy, FROZEN));
	battle_weather = 0;
	begin_round(2, false);
	advance_turn();
	REQUIRE(guarding[0] && activeSide == 0 && lead.pp[2] == 9);
	advance_turn();
	REQUIRE(activeSide == 1 && lead.hp == ceiling_hp(&lead));
	advance_turn();
	advance_turn();
	REQUIRE(!phase && turns_done == 1);
	enemy.hp = 1;
	action[0] = 3;
	execute_move(0);
	REQUIRE(enemy.hp == 1);
	restore_partner(&enemy);
	action[0] = 0;
	execute_move(0);
	REQUIRE(move_hits >= 2 && move_hits <= 5 && lead.pp[0] == 14);
	restore_partner(&enemy);
	change_battler(1);
	REQUIRE(participants == 3 && experience_gain(1) == 96);
	change_battler(1);
	lead.hp = 0;
	phase = FAINT;
	advance_turn();
	REQUIRE(!phase && menu == REPLACE);
	commands(KEY_B, -1, -1);
	REQUIRE(menu == REPLACE);
	commands(KEY_A, -1, -1);
	REQUIRE(phase == SWITCH_IN && lead.hp > 0);
	rest_team();
	trainer_id = 0;
	party_index = 0;
	next_trainer();
	enemy.hp = 0;
	phase = FAINT;
	for (int n = 0; n < 12 && phase; n++) {
		advance_turn();
	}
	REQUIRE(menu == OFFER && !game.won[0]);
	commands(KEY_B, -1, -1);
	REQUIRE(phase == ARRIVE_NEXT && party_index == 1 && enemy.id == 0);
	int money = game.coins;
	enemy.hp = 0;
	phase = FAINT;
	for (int n = 0; n < 12 && phase; n++) {
		advance_turn();
	}
	REQUIRE(game.won[0] && game.coins == money + 100 && mode == MESSAGE);
	trainer_id = -1;
	challenge(1, 4, NULL);
	for (int i = 2; i < 6; i++) {
		roster.team[i] = new_member(0, 5);
	}
	roster.count = 6;
	catch_wild(ACE_ORB);
	advance_turn();
	REQUIRE(phase == REGISTER && team_size() == 6 && roster.count == 7 && roster.team[6].id == 1 && reward_count == 6);
}
static void check_motion(void) {
	int ox = game.x, oy = game.y;
	uint64_t stamp = motion_clock;
	circlePosition neutral = { 0 };
	mode = FIELD;
	locate();
	grace_steps = 3;
	field_log.repel = 4;
	// Turn in place, then try to walk into the Scout.
	for (int i = 0; i < 3; i++) {
		field_tick(KEY_DLEFT, neutral);
	}
	field_tick(0, neutral);
	REQUIRE(face == 3 && !step && walk.x == ox);
	for (int i = 0; i < 12; i++) {
		field_tick(KEY_DRIGHT, neutral);
	}
	REQUIRE(face == 1 && !step && game.x == ox && field_log.repel == 4);
	face = 3;
	// Rendering twice at the same time cannot consume a second tick.
	motion_clock += SYSCLOCK_ARM11;
	walk_input(KEY_DLEFT, neutral);
	walk_input(KEY_DLEFT, neutral);
	REQUIRE(fabsf(walk.x - (ox - 1.f / 7)) < .0001f && step == 6);
	REQUIRE(fabsf(walk.focus_x - (ox - .15f / 7)) < .0001f);
	motion_clock += 3ull * SYSCLOCK_ARM11;
	walk_input(0, neutral);
	REQUIRE(game.x == ox && field_log.repel == 4 && step == 3);
	motion_clock += 3ull * SYSCLOCK_ARM11;
	walk_input(0, neutral);
	REQUIRE(!step && game.x == ox - 1 && walk.x == game.x && game.y == oy);
	REQUIRE(grace_steps == 2 && field_log.repel == 3 && mode == FIELD);
	// B-dash turns continuously, including when the D-pad is chorded.
	motion_clock += 4ull * SYSCLOCK_ARM11;
	walk_input(KEY_DRIGHT | KEY_DUP | KEY_B, neutral);
	REQUIRE(running && !step && game.x == ox && game.y == oy && walk.x == ox);
	REQUIRE(grace_steps == 1 && field_log.repel == 2);
	field_tick(0, (circlePosition){ -35, 0 });
	REQUIRE(walk.x == ox && !walk.moving);
	field_tick(0, (circlePosition){ -58, 0 });
	float partial = walk.x;
	REQUIRE(partial < ox && partial > ox - .01f && !running);
	TrainerMotion walker = { 0 };
	walker.slot[2].samples = 7;
	REQUIRE(field_clip(&walker, true, false) == 2);
	walker.slot[SNEAK].samples = 7;
	REQUIRE(walk.sneaking && field_clip(&walker, true, false) == SNEAK);
	field_tick(0, neutral);
	REQUIRE(walk.x == partial && !walk.moving && !walk.sneaking && field_clip(&walker, true, false) == 1);
	field_tick(KEY_DLEFT, neutral);
	REQUIRE(walk.align == 3 && walk.x > partial && walk.x < ox);
	for (int i = 0; i < 3; i++) {
		field_tick(0, neutral);
	}
	REQUIRE(!walk.align && walk.x == ox && game.x == ox && field_log.repel == 2);
	// Slide along water without entering it or cutting the diagonal.
	field_tick(0, (circlePosition){ -110, -110 });
	REQUIRE(!walk.sneaking && field_clip(&walker, true, false) == 2);
	// A 45-degree change rotates the course 36 degrees on the first tick.
	REQUIRE(fabsf((ox - walk.x) * 18 - 2.035498f) < .0001f);
	REQUIRE(fabsf((walk.z - oy) * 18 - 1.478876f) < .0001f);
	for (int i = 0; i < 5; ++i) {
		field_tick(0, (circlePosition){ -110, -110 });
	}
	REQUIRE(game.x == ox - 1 && game.y == oy && walk.z < oy + .5f && field_log.repel == 1);
	game.x = ox;
	locate();
	viewPreset = 1;
	for (int i = 0; i < 15; i++) {
		follow_player();
	}
	REQUIRE(!walk.transition && fabsf(walk.view.pitch - 18.98f) < .001f);
	viewPreset = 0;
	for (int i = 0; i < 29; i++) {
		follow_player();
	}
	REQUIRE(walk.transition == 1);
	follow_player();
	REQUIRE(!walk.transition && fabsf(walk.view.pitch - 40.74f) < .001f);
	// Match the view direction independently observed in the singles trace.
	BattleView v = command_view(0, 1, 1);
	float x = v.eye.x - v.aim.x, z = v.eye.z - v.aim.z;
	REQUIRE(fabsf(atan2f(x, z) * 360 / TAU - 27.62f) < .01f);
	REQUIRE(fabsf(atan2f(v.eye.y - v.aim.y, sqrtf(x * x + z * z)) * 360 / TAU - 4.85f) < .01f);
	REQUIRE(fabsf(focal_length(30) - 3.73205f) < .0001f);
	// A large imported opponent used to lose its head and tail on the
	// far half of the orbit. Check both caps at 16 points around that pose.
	float yaw = 164.f * TAU / 360, pitch = -2.f * TAU / 360, lens = focal_length(24.70f);
	float d = mesh_distance(0, -.56f, -2.1f, yaw, pitch, lens, .82f, 1.47f);
	REQUIRE(d > 4.55f && d < 9.f);
	for (int i = 0; i < 16; i++) {
		float u = .82f * cosf(i * TAU / 16), w = -2.1f + .82f * sinf(i * TAU / 16);
		float across = u * cosf(yaw) - w * sinf(yaw), front = u * sinf(yaw) + w * cosf(yaw);
		for (int j = 0; j < 2; ++j) {
			float up = j ? 1.47f + .11f - .56f : .04f - .56f;
			float depth = d - front * cosf(pitch) - up * sinf(pitch);
			REQUIRE(depth > 0 && .6f * lens * fabsf(across) <= .941f * depth);
			REQUIRE(lens * fabsf(up * cosf(pitch) - front * sinf(pitch)) <= .941f * depth);
		}
	}
	Partner falling = { 0 };
	int previous_phase = phase;
	phase = ACT;
	REQUIRE(single_on_stage(&falling));
	phase = FAINT;
	REQUIRE(single_on_stage(&falling));
	phase = READY;
	REQUIRE(!single_on_stage(&falling));
	phase = previous_phase;
	grace_steps = field_log.repel = 0;
	mode = TITLE;
	game.x = ox;
	game.y = oy;
	face = 0;
	motion_clock = stamp;
	locate();
}
static void check_tricks(void) {
	circlePosition neutral = { 0 };
	int ox = game.x, oy = game.y;
	mode = FIELD;
	face = 0;
	locate();
	grace_steps = field_log.repel = 20;
	atlas_input(KEY_R, -1, -1);
	TrainerMotion rig = { 0 };
	REQUIRE(field_clip(&rig, true, false) == 1);
	for (int i = 1; i <= ACRO_HOP; i++) {
		rig.slot[i].samples = 2;
	}
	REQUIRE(field_clip(&rig, true, false) == ACRO_RIDE && field_clip(&rig, false, true) == 2);
	// Water and the adjacent Scout block both kinds of landing.
	field_tick(KEY_B, neutral);
	REQUIRE(walk.wheelie && !walk.trick);
	field_tick(0, neutral);
	REQUIRE(!walk.wheelie);
	for (int i = 0; i < 15; i++) {
		field_tick(KEY_B, neutral);
	}
	for (int i = 0; i < 8; i++) {
		field_tick(KEY_B | KEY_DDOWN, neutral);
		if (!i) {
			REQUIRE(field_clip(&rig, true, false) == ACRO_HOP);
			rig.slot[ACRO_HOP].samples = 0;
			REQUIRE(field_clip(&rig, true, false) == ACRO_RIDE);
		}
	}
	for (int i = 0; i < 14; i++) {
		field_tick(KEY_B | KEY_DRIGHT, neutral);
	}
	REQUIRE(!walk.trick && !step && game.x == ox && game.y == oy && field_log.repel == 20);
	field_tick(0, neutral);
	for (int i = 0; i < 8; i++) {
		field_tick(KEY_B, neutral);
	}
	REQUIRE(!step && field_log.repel == 20);
	for (int i = 0; i < 14; i++) {
		field_tick(KEY_B | KEY_DUP, neutral);
		if (i == 4) {
			REQUIRE(fabsf(walk.heading * 360 / TAU - 122.559f) < .002f);
		}
	}
	REQUIRE(!walk.trick && !step && face == 2 && field_log.repel == 20);
	walk.wheelie = 15;
	for (int i = 0; i < 8; i++) {
		field_tick(KEY_B | KEY_DUP, neutral);
		if (i == 3) {
			REQUIRE(fabsf((oy - walk.z) * 18 - 11.621f) < .001f);
		}
	}
	REQUIRE(!step && game.y == oy - 1 && field_log.repel == 19);
	for (int i = 0; i < 14; i++) {
		field_tick(KEY_B | KEY_DRIGHT, neutral);
		if (i == 4) {
			REQUIRE(walk.x == ox + .5f && field_log.repel == 19);
		}
	}
	REQUIRE(game.x == ox + 1 && face == 2 && field_log.repel == 18 && !step);
	set_travel(3, false);
	REQUIRE(field_clip(&rig, true, false) == MACH_RIDE);
	set_travel(0, false);
	game.x = ox;
	game.y = oy;
	mode = TITLE;
	face = 0;
	grace_steps = field_log.repel = 0;
	locate();
}
static void check_travel(void) {
	circlePosition neutral = { 0 };
	int ox = game.x, oy = game.y;
	Map *m = maps + game.map;
	int flags = m->flags;
	mode = FIELD;
	grace_steps = field_log.repel = 100;
	REQUIRE(surf_limit() == 5 && species[1].surf_pace == 3);
	for (int i = 1; i <= 3; i++) {
		species[lead.id].surf_pace = i;
		float expected[] = { 5, 3.5f, 5.4f, 9 };
		REQUIRE(surf_limit() == expected[i]);
	}
	species[lead.id].surf_pace = 0;
	REQUIRE(fabsf(slow_surf(3, .4f) - 2.552f) < .0001f);
	REQUIRE(fabsf(slow_surf(0, 0) - .160714286f) < .0001f);
	REQUIRE(fabsf(slow_surf(1.7f, 1) - 1.9f) < .0001f);
	// No travel through a disabled flag or through the Scout on the right.
	m->flags &= ~(BIKE_OK | SURF_OK);
	atlas_input(KEY_Y, -1, -1);
	REQUIRE(mode == MESSAGE && !travel && !can_board());
	event_travel(11);
	event_travel(12);
	REQUIRE(!travel && !step);
	m->flags = flags;
	face = 1;
	locate();
	atlas_input(KEY_L, -1, -1);
	REQUIRE(mode == MESSAGE && !travel && !step);
	atlas_input(KEY_Y, -1, -1);
	REQUIRE(mode == FIELD && travel == 3 && !acro_bike);
	field_tick(KEY_DRIGHT, neutral);
	REQUIRE(game.x == ox && !walk.speed && !walk.moving && field_log.repel == 100);
	// The two turn vectors are independent. Compare with a 90-degree input
	// in the Rev 2 Mach routine, then check the release curve on open ground.
	--game.y;
	face = 0;
	locate();
	field_tick(KEY_DRIGHT, neutral);
	REQUIRE(fabsf(sinf(walk.heading) - .453990f) < .0001f);
	REQUIRE(fabsf((walk.x - ox) * 18 - 8.559508f) < .0001f && fabsf((walk.z - game.y) * 18 - 2.781155f) < .0001f);
	REQUIRE(walk.lean > 0 && walk.speed == 9 && !running);
	face = 1;
	locate();
	field_tick(KEY_DRIGHT, neutral);
	REQUIRE(walk.x == ox + .5f && game.x == ox + 1 && field_log.repel == 99);
	field_tick(0, neutral);
	REQUIRE(walk.speed == 6.75f && walk.x == ox + .875f);
	field_tick(0, neutral);
	REQUIRE(walk.speed == 5.0625f);
	for (int i = 0; i < 10; ++i) {
		field_tick(0, neutral);
	}
	REQUIRE(!walk.speed && !walk.moving && game.x == ox + 2 && field_log.repel == 98);
	make_save(&saved);
	event_travel(13);
	REQUIRE(!travel && restore_save(&saved, sizeof saved) && travel == 3 && !acro_bike);
	locate();
	atlas_input(KEY_TOUCH, 185, 219);
	REQUIRE(acro_bike && travel == 3);
	field_tick(0, (circlePosition){ -156, 0 });
	REQUIRE(walk.speed == 6.6f && fabsf((game.x - walk.x) * 18 - 6.6f) < .0001f && face == 3);
	field_tick(0, neutral);
	REQUIRE(!walk.speed && !walk.moving);
	make_save(&saved);
	atlas_input(KEY_R, -1, -1);
	REQUIRE(!travel && restore_save(&saved, sizeof saved) && acro_bike && travel == 3);
	m->flags &= ~BIKE_OK;
	REQUIRE(restore_save(&saved, sizeof saved) && !travel);
	m->flags = flags;
	game.x = ox;
	game.y = oy;
	face = 0;
	locate();
	interact();
	REQUIRE(mode == SHORE);
	shore_input(KEY_TOUCH, 155, 128);
	REQUIRE(mode == FISHING);
	reel(KEY_B);
	interact();
	shore_input(KEY_B, -1, -1);
	REQUIRE(mode == FIELD && !step && !travel);
	interact();
	shore_input(KEY_A, -1, -1);
	REQUIRE(travel == 4 && walk.crossing && step && mode == FIELD);
	TrainerMotion rider = { 0 };
	rider.slot[SURF_RIDE].samples = 2;
	REQUIRE(field_clip(&rider, true, false) == SURF_RIDE);
	for (int i = 0; i < 12; i++) {
		field_tick(0, neutral);
	}
	REQUIRE(!step && !walk.crossing && game.y == oy + 1 && field_log.repel == 97 && travel == 4);
	make_save(&saved);
	event_travel(13);
	event_travel(11);
	REQUIRE(travel == 4);
	atlas_input(KEY_Y, -1, -1);
	REQUIRE(mode == MESSAGE && travel == 4);
	mode = FIELD;
	const float acceleration[] = { 1.5f, 3, 4.5f, 5 };
	for (int i = 0; i < 4; i++) {
		field_tick(KEY_DDOWN, neutral);
		REQUIRE(walk.speed == acceleration[i]);
	}
	for (int i = 4; i >= 0; --i) {
		field_tick(0, neutral);
		REQUIRE(walk.speed == i);
	}
	REQUIRE(game.y == oy + 2 && field_log.repel == 96 && fabsf(walk.z - oy - 1 - 24.f / 18) < .0001f);
	travel = 0;
	REQUIRE(restore_save(&saved, sizeof saved) && travel == 4);
	locate();
	field_tick(0, (circlePosition){ 0, -62 });
	REQUIRE(fabsf(walk.speed - .304405f) < .0001f);
	face = 2;
	locate();
	field_tick(KEY_DUP, neutral);
	field_tick(KEY_DUP, neutral);
	field_tick(KEY_DUP, neutral);
	field_tick(0, neutral);
	REQUIRE(travel == 4 && !step && game.y == oy + 1 && !walk.speed);
	field_tick(KEY_DUP, neutral);
	REQUIRE(walk.crossing && step && travel == 4);
	for (int i = 0; i < 12; i++) {
		field_tick(0, neutral);
	}
	REQUIRE(!travel && !step && !walk.crossing && game.y == oy && field_log.repel == 96);
	grace_steps = field_log.repel = 0;
	mode = TITLE;
	face = 0;
	locate();
}
static void check_terrain(void) {
	const circlePosition neutral = { 0 };
	int ox = game.x, oy = game.y;
	const Map *m = maps + game.map;
	mode = FIELD;
	field_log.repel = grace_steps = 100;
	game.x = 11;
	game.y = 9;
	face = 3;
	locate();
	REQUIRE(terrain_at(10, 9) == RAIL_EW && terrain_at(4, 7) == RAIL_NS);
	REQUIRE(ground_method(cell(m, 10, 9)) < 0 && ground_method(cell(m, 12, 5)) < 0);
	REQUIRE(!can_walk(10, 9) && !can_enter(10, 9, true));
	set_travel(3, false);
	REQUIRE(!can_walk(10, 9));
	set_travel(3, true);
	REQUIRE(can_walk(10, 9));
	for (int i = 0; i < 3; ++i) {
		field_tick(KEY_DLEFT, neutral);
	}
	REQUIRE(game.x == 10 && walk.z == 9 && face == 3 && field_log.repel == 99);
	float x = walk.x;
	field_tick(KEY_DUP, neutral);
	REQUIRE(!walk.speed && walk.x == x && walk.z == 9 && face == 3);
	field_tick(0, (circlePosition){ 110, 110 });
	REQUIRE(walk.x > x && walk.z == 9 && face == 1 && fabsf(walk.heading - walk.course) < .0001f);
	atlas_input(KEY_Y, -1, -1);
	REQUIRE(mode == MESSAGE && travel == 3 && acro_bike);
	mode = FIELD;
	event_travel(13);
	REQUIRE(travel == 3 && acro_bike);
	make_save(&saved);
	set_travel(0, false);
	REQUIRE(restore_save(&saved, sizeof saved) && travel == 3 && acro_bike);
	saved.version = 2;
	saved.sum = checksum(&saved, offsetof(FieldSave, sum));
	REQUIRE(!restore_save(&saved, sizeof saved));
	locate();
	for (int i = 0; i < 14; ++i) {
		field_tick(KEY_B | KEY_DUP, neutral);
	}
	REQUIRE(face == 1 && game.x == 10 && game.y == 8 && !step && field_log.repel == 98);
	game.x = 4;
	locate();
	for (int i = 0; i < 14; ++i) {
		field_tick(KEY_B | KEY_DUP, neutral);
	}
	REQUIRE(face == 2 && game.x == 4 && game.y == 7 && !step);
	field_tick(KEY_DLEFT, neutral);
	REQUIRE(walk.x == 4 && walk.z == 7 && !walk.speed);
	for (int i = 0; i < 3; ++i) {
		field_tick(KEY_DUP, neutral);
	}
	REQUIRE(game.x == 4 && game.y == 6 && face == 2);
	game.x = 5;
	game.y = 7;
	face = 0;
	locate();
	field_tick(KEY_DDOWN, neutral);
	field_tick(KEY_DDOWN, neutral);
	REQUIRE(game.y == 7 && !walk.speed);
	// Each painted arrow is the opposite of the forced slip vector.
	REQUIRE(terrain_at(12, 5) == SLIP_S && terrain_at(14, 3) == SLIP_N);
	REQUIRE(terrain_at(17, 3) == SLIP_E && terrain_at(17, 4) == SLIP_W);
	set_travel(0, false);
	game.x = 12;
	game.y = 6;
	face = 2;
	locate();
	int count = field_log.repel;
	for (int i = 0; i < 7; ++i) {
		field_tick(KEY_DUP, neutral);
	}
	REQUIRE(game.y == 5 && !step);
	field_tick(KEY_DUP, neutral);
	REQUIRE(walk.slipping && face == 2 && step == 3 && walk.z == 5.25f);
	for (int i = 0; i < 3; ++i) {
		field_tick(0, neutral);
	}
	REQUIRE(game.y == 6 && !walk.slipping && field_log.repel == count - 2);
	set_travel(3, true);
	game.y = 3;
	locate();
	for (int i = 0; i < 6; ++i) {
		field_tick(KEY_B | KEY_DUP, neutral);
	}
	REQUIRE(game.y == 6 && !step && !walk.trick && face == 2);
	set_travel(3, false);
	locate();
	// A moving Mach Bike reaches the crest. Releasing midway slips back.
	for (int i = 0; i < 8; ++i) {
		field_tick(KEY_DUP, neutral);
	}
	REQUIRE(game.y == 2 && !step && !walk.slipping && walk.speed == 9);
	game.y = 6;
	locate();
	for (int i = 0; i < 4; ++i) {
		field_tick(KEY_DUP, neutral);
	}
	REQUIRE(game.y == 4);
	field_tick(0, neutral);
	REQUIRE(walk.slipping && step == 1 && !walk.speed);
	for (int i = 0; i < 3; ++i) {
		field_tick(KEY_DUP, neutral);
	}
	REQUIRE(game.y == 6 && !step && !walk.slipping);
	game.y = 5;
	locate();
	walk.speed = 9;
	field_tick(0, (circlePosition){ 142, 30 });
	REQUIRE(walk.slipping && step == 1);
	field_tick(0, neutral);
	game.y = 5;
	locate();
	walk.speed = 9;
	field_tick(0, (circlePosition){ 110, 110 });
	REQUIRE(!walk.slipping && step == 1 && face == 2);
	field_tick(0, neutral);
	set_travel(0, false);
	const int xs[] = { 14, 19, 17 }, ys[] = { 3, 3, 4 };
	for (int i = 0; i < 3; ++i) {
		game.x = xs[i];
		game.y = ys[i];
		locate();
		for (int j = 0; j < 4; ++j) {
			field_tick(0, neutral);
		}
		REQUIRE(game.x == xs[i] + (i == 1) - (i == 2) && game.y == ys[i] - (i == 0));
	}
	game.x = 12;
	game.y = 6;
	face = 2;
	locate();
	repel_item = SPRAY;
	game.stock[SPRAY] = 1;
	field_log.repel = 1;
	for (int i = 0; i < 7; i++) {
		field_tick(KEY_DUP, neutral);
	}
	REQUIRE(mode == FIELD && walk.repel_expired && !field_log.repel);
	for (int i = 0; i < 4; i++) {
		field_tick(0, neutral);
	}
	REQUIRE(mode == REPEL_CONFIRM && !walk.repel_expired && game.y == 6);
	menu_input(KEY_B, -1, -1);
	mode = FIELD;
	game.x = ox;
	game.y = oy;
	face = 0;
	locate();
	// A non-lead partner can supply Surf. Preserve that choice on reload.
	int old_count = roster.count;
	Partner reserve = roster.team[1];
	roster.count = 2;
	roster.team[1] = new_member(1, 5);
	interact();
	REQUIRE(mode == SHORE && shore_slot == 0);
	shore_input(KEY_RIGHT, -1, -1);
	REQUIRE(mode == SHORE && shore_slot == 1);
	shore_input(KEY_TOUCH, 40, 83);
	REQUIRE(shore_slot == 0);
	shore_input(KEY_TOUCH, 270, 83);
	shore_input(KEY_A, -1, -1);
	REQUIRE(travel == 4 && surf_limit() == 9 && lead.id == 0 && surf_rider == 1);
	for (int i = 0; i < 12; ++i) {
		field_tick(0, neutral);
	}
	make_save(&saved);
	surf_rider = -1;
	REQUIRE(restore_save(&saved, sizeof saved) && surf_limit() == 9 && surf_rider == 1);
	saved.version = SAVE_SURF_BASE + num_species;
	saved.sum = checksum(&saved, offsetof(FieldSave, sum));
	REQUIRE(!restore_save(&saved, sizeof saved));
	int last = num_moves - 1, old_serial = moves[last].serial;
	moves[last].serial = 57;
	access_rules[USE_SURF] = 1;
	game.stock[0] = 1;
	teach(&roster.team[1], 0, last);
	REQUIRE(next_surfer(-1, 1) == 1 && next_surfer(1, -1) == 1);
	access_rules[USE_SURF] = -1;
	moves[last].serial = old_serial;
	roster.team[1] = reserve;
	roster.count = old_count;
	set_travel(0, false);
	game.x = ox;
	game.y = oy;
	field_log.repel = grace_steps = 0;
	mode = TITLE;
	face = 0;
	locate();
}
static void check_partner_animation(void) {
	// One triangle, one joint, one idle clip. Every vertex is weighted
	// entirely to joint zero. Sample two translates it by two units.
	int id = ++art_count, old_art = species[0].art;
	const uint8_t *old_cursor = cursor, *old_end = end_data;
	uint32_t block[36] = { 1, uint32_t(id), 1, 1, 0, 255, 0, 255, 0, 255, PET_IDLE, 2 };
	art[id].count = 1;
	species[0].art = id;
	for (int i = 0; i < 2; i++) {
		for (int j = 0; j < 3; j++) {
			block[12 + 12 * i + 5 * j] = 0x3f800000;
		}
	}
	block[27] = 0x40000000;
	TrainerMotion *rig = &motions[id];
	// The in-memory fixture below exercises the older interleaved layout.
	// First verify the equivalent streamed index, including a truncated range.
	bool saved_paging = paged_world;
	uint64_t saved_size = stream_size, saved_position = stream_position;
	PartnerData saved_data = partner_data[id];
	const uint32_t index[] = { 1, uint32_t(id), 1, 1, PET_IDLE, 2 };
	paged_world = true;
	uint64_t start = (1ull << 32) - 8;
	for (int i = 0; i < 2; i++) {
		memset(rig, 0, sizeof *rig);
		failures = 0;
		cursor = (const uint8_t *)index;
		end_data = cursor + sizeof index;
		stream_position = start;
		stream_size = start + 3 * sizeof(Influence) + 24 * sizeof(float) - i;
		REQUIRE(read_motions() == (i == 0));
		if (!i) {
			REQUIRE(cursor == end_data && stream_position == stream_size);
			REQUIRE(partner_data[id].weights == start && partner_data[id].clip[PET_IDLE] == start + 3 * sizeof(Influence));
			REQUIRE(!rig->weights && !rig->slot[PET_IDLE].matrices && rig->slot[PET_IDLE].samples == 2);
		}
	}
	stream_size = saved_size;
	stream_position = saved_position;
	partner_data[id] = saved_data;
	paged_world = false;
	const int tags[] = { 3, ROD_TRACK | PET_PHYSICAL, PET_HIT, PET_IDLE, PET_IDLE };
	for (int i = 0; i < 5; i++) {
		memset(rig, 0, sizeof *rig);
		block[10] = tags[i];
		failures = 0;
		cursor = (const uint8_t *)block;
		end_data = cursor + sizeof block - (i == 3 ? 4 : 0);
		REQUIRE(read_motions() == (i == 4));
	}
	REQUIRE(cursor == end_data);
	paged_world = saved_paging;
	cursor = old_cursor;
	end_data = old_end;
	failures = 0;
	int old_mode = mode, mark = cursor3d, limit = vertexLimit, count = skin_count;
	WorldVertex *original = stream, corners[9] = { 0 };
	mode = BATTLE;
	cursor3d = 3;
	skin_count = 0;
	vertexLimit = 9;
	meshes[id].n = 3;
	stream = corners;
	corners[0].p.x = 1;
	if (rig->slot[PET_IDLE].matrices && rig->weights) {
		REQUIRE(skin_vertices(id, PET_IDLE, .5f) == 3 && corners[3].p.x == 2);
		REQUIRE(skin_vertices(id, PET_IDLE, .5f) == 3 && cursor3d == 6);
		REQUIRE(skin_vertices(id, PET_IDLE, 1) == 6 && corners[6].p.x == 3 && corners[0].p.x == 1);
		REQUIRE(skin_vertices(id, PET_IDLE, 0) < 0 && cursor3d == 9);
	}
	stream = original;
	mode = old_mode;
	cursor3d = mark;
	skin_count = count;
	vertexLimit = limit;
	meshes[id].n = art[id].count = 0;
	memset(rig, 0, sizeof *rig);
	species[0].art = old_art;
	art_count--;
}

static void verify_field(void) {
	// This legacy physics fixture has no badge/gear table. Explicitly grant
	// its actions here. parity_checks.c exercises the shipping defaults.
	for (int i = 0; i < ACTION_COUNT; i++) {
		access_rules[i] = -1;
	}
	check_partner_animation();
	check_motion();
	check_travel();
	check_tricks();
	check_terrain();
	const int totals[] = { 1000000, 600000, 1640000, 1059860, 800000, 1250000 };
	for (int i = 0; i < 6; i++) {
		REQUIRE(total_xp(i, 100) == totals[i] && total_xp(i, 1) == 0);
	}
	Partner p = lead;
	p.training.ev[1] = 251;
	p.training.ev[2] = 252;
	p.training.ev[3] = 6;
	train(&p, species + 1);
	train(&p, species + 1);
	REQUIRE(p.training.ev[1] == 252);
	check_generation();
	check_encounter_pacing();
	check_fishing();
	check_field();
	check_catches();
	check_saves();
	check_turns();
	char line[90];
	if (problem) {
		snprintf(line, sizeof line, "Failed on line %d of field_checks.c.", problem);
	} else {
		snprintf(line, sizeof line, "All %d ARM checks passed.", tests_run);
	}
	say(problem ? "Field check failed" : "Field checks passed", line, FIELD);
}
extern "C" int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	int r = application_play(upper, lower, 0, -1, -1);
	if (frame == 6) {
		verify_field();
	}
	return r;
}
