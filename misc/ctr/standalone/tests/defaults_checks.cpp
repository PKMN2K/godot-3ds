/**************************************************************************/
/*  defaults_checks.cpp                                                   */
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

// Private two-island regression fixture. No diagnostic code is linked into
// the editor's release ELF. Each CIA runs in its own throwaway save profile.
#define play client_play
#include "../game.cpp"
#undef play

static int checks, failed, first;
static void verify(bool ok, int line) {
	++checks;
	if (!ok) {
		if (!first) {
			first = line;
		}
		++failed;
	}
}
#define CHECK(test) verify((test), __LINE__)
static void place(int id, int x, int y, int dir = 0, int riding = 0) {
	game.map = id;
	game.x = x;
	game.y = y;
	face = dir;
	mode = FIELD;
	step = prior = 0;
	set_travel(riding, false);
	locate();
	reset_features();
	grace_steps = 99;
	trainer_id = speaker_event = alert_event = -1;
	menu = COMMAND;
	phase = READY;
	arena_active = false;
	arrival_samples = 0;
	if (riding == 4) {
		surf_rider = lead.id;
	}
	reset_search(true);
}
static void check_progress() {
	place(0, 12, 9, 1);
	CHECK(!share_available() && !field_log.share);
	static FieldSave directions;
	for (int i = 0; i < 4; ++i) {
		face = i;
		make_save(&directions);
		face = (i + 1) % 4;
		CHECK(restore_save(&directions, sizeof directions) && face == i);
	}
	face = 1;
	int key = policy.share - 1;
	game.stock[key] = 1;
	CHECK(share_available() && field_log.share);
	choice = key;
	mode = BAG;
	choose_item(KEY_A);
	CHECK(!field_log.share && game.stock[key] == 1);
	int spray = -1;
	for (int i = 0; i < num_items; ++i) {
		if (items[i].effect == REPEL) {
			spray = i;
		}
	}
	CHECK(spray >= 0);
	if (spray < 0) {
		return;
	}
	choice = spray;
	mode = BAG;
	choose_item(KEY_A);
	CHECK(field_log.repel == 100 && game.stock[spray] == 1);
	mode = FIELD;
	CHECK(persist(1));
	face = 0;
	repel_item = -1;
	field_log.share = 1;
	CHECK(persist(0) && face == 1 && !field_log.share && share_available() && !field_log.share && repel_item == spray);
	locate();
	field_log.repel = 1;
	arrive();
	CHECK(mode == REPEL_CONFIRM);
	menu_input(KEY_B, -1, -1);
	CHECK(!field_log.repel && game.stock[spray] == 1);
	field_log.repel = 1;
	arrive();
	menu_input(KEY_TOUCH, 210, 135);
	CHECK(field_log.repel == 100 && game.stock[spray] == 0);
	field_log.repel = 1;
	arrive();
	CHECK(mode == MESSAGE && !field_log.repel);
	place(1, 12, 10, 1);
	Event *e = maps[1].events + 1;
	Event orig = *e;
	e->kind = HEAL;
	e->range = 4096;
	lead.hp = 1;
	interact();
	CHECK(checkpoint == home && lead.hp == ceiling_hp(&lead));
	mode = FIELD;
	e->range = 0;
	interact();
	*e = orig;
	CHECK(checkpoint == 1 && persist(1));
	checkpoint = home;
	CHECK(persist(0) && checkpoint == 1);
	place(0, 12, 9);
	game.coins = 3000;
	lead.hp = 0;
	defeat();
	CHECK(game.map == 1 && game.coins == 2500 && lead.hp == ceiling_hp(&lead));
	game.coins = 10;
	CHECK(loss_cost() == 10);
	policy.overrides |= BLACKOUT;
	defeat();
	CHECK(game.map == home && game.coins == 10);
	policy.overrides &= ~BLACKOUT;
}
static void check_bridge() {
	place(0, 5, 6, 1, 4);
	Event *v = maps[0].events;
	Event saved = v[0];
	v[0].x = 6;
	v[0].y = 6;
	interact();
	CHECK(speaker_event != 0);
	mode = FIELD;
	v[0].range = 2 << 10;
	interact();
	CHECK(speaker_event == 0);
	v[0].range = 0;
	travel = 0;
	mode = FIELD;
	speaker_event = -1;
	interact();
	CHECK(speaker_event == 0);
	v[0] = saved;
	place(0, 5, 6, 1, 4);
	v = maps[0].events;
	Event warp = v[1];
	v[1].x = 5;
	v[1].y = 6;
	v[1].range = 0;
	arrive();
	CHECK(game.map == 0);
	CHECK(!warp_at(&v[1], 5, 6));
	travel = 0;
	CHECK(warp_at(&v[1], 5, 6));
	v[1] = warp;
}
static void check_diving() {
	place(0, 4, 12, 3, 4);
	CHECK(!ask_field_move());
	place(0, 3, 12, 0, 4);
	interact();
	CHECK(mode == USE_CONFIRM);
	menu_input(KEY_A, -1, -1);
	CHECK(game.map == 3 && areas[3].underwater && travel == 4);
	CHECK(ground_method(cell(maps + 3, 1, 1)) < 0);
	CHECK(ground_method(cell(maps + 3, 2, 1)) == SEAWEED && encounter_weight(maps + 3, SEAWEED) > 0);
	for (int serial : field_move) {
		CHECK(protected_move(serial));
	}
	CHECK(!protected_move(91));
	policy.overrides |= HM_GUARD;
	CHECK(!protected_move(291));
	policy.overrides &= ~HM_GUARD;
	Partner old = lead;
	menu = LEARN;
	phase = READY;
	reward_index = 0;
	option = 2;
	learn_move = 4;
	commands(KEY_A, -1, -1);
	CHECK(menu == LEARN && technique(&lead, 2)->serial == 291);
	option = 0;
	commands(KEY_A, -1, -1);
	CHECK(technique(&lead, 0)->serial == 249);
	lead = old;
	// Simulate a pre-fix save with only Surf. Confirm recovery at the marker.
	teach(&lead, 2, 4);
	CHECK(field_user(USE_DIVE, -1, 1) < 0 && persist(1) && persist(0));
	mode = FIELD;
	menu = COMMAND;
	phase = READY;
	locate();
	game.x = 2;
	face = 3;
	CHECK(!ask_field_move());
	game.x = 1;
	prior = 0;
	input(KEY_B, -1, -1);
	CHECK(mode == USE_CONFIRM);
	menu_input(KEY_A, -1, -1);
	CHECK(game.map == 0 && game.x == 3 && game.y == 12);
	lead = old;
}
static void check_actions() {
	place(0, 12, 9);
	Partner old = lead;
	teach(&lead, 0, 5);
	teach(&lead, 1, 6);
	teach(&lead, 2, 7);
	mode = PARTY;
	choice = 0;
	input(KEY_A, -1, -1);
	CHECK(mode == PARTY_ACTIONS && member_count == 5);
	menu_input(KEY_TOUCH, 80, 34 + 28 * 3 + 4);
	CHECK(illuminated && persist(1));
	illuminated = false;
	CHECK(persist(0) && illuminated);
	mode = FIELD;
	use_member_action(USE_DIG);
	CHECK(game.map == 1 && !illuminated);
	place(0, 12, 9);
	use_member_action(USE_TELEPORT);
	CHECK(game.map == 1);
	lead = old;
	place(0, 15, 5, 2);
	teach(&lead, 0, 4);
	interact();
	CHECK(mode == USE_CONFIRM);
	menu_input(KEY_A, -1, -1);
	CHECK(mode == BATTLE && trainer_id < 0 && wild_kind == CAVE);
	place(0, 15, 5, 2);
	int drop = zone_rules[0].drops[0], before = game.stock[drop];
	zone_rules[0].battle = 0;
	interact();
	menu_input(KEY_A, -1, -1);
	CHECK(mode == MESSAGE && game.stock[drop] == before + 1 && !object_at(15, 4));
	place(0, 15, 5, 2);
	Feature *fixture = object_at(15, 4);
	CHECK(fixture && fixture->kind == ROCK);
	if (fixture) {
		fixture->to = 1;
		zone_rules[0].battle = 100;
		interact();
		menu_input(KEY_A, -1, -1);
		CHECK(mode == MESSAGE && game.stock[drop] == before + 1 && !object_at(15, 4));
	}
	// Exercise all native outcomes using the real confirmation path.
	// Bind the fixture's inventory item to each potential reward slot.
	auto scripted = zone_rules[0];
	zone_rules[0] = {};
	int saved[15];
	memcpy(saved, rock_items, sizeof saved);
	for (int &item : rock_items) {
		item = drop;
	}
	for (int outcome = 0; outcome < 4; ++outcome) {
		place(0, 15, 5, 2);
		if (outcome == 3) {
			zone_rules[0].flags = ZoneRules::FOSSILS;
		}
		int stock = game.stock[drop];
		interact();
		CHECK(mode == USE_CONFIRM);
		uint32_t seed = 0;
		do {
			rng = ++seed;
		} while (field_draw(3) != (outcome == 3 ? 1 : outcome) && seed < 100);
		rng = seed;
		menu_input(KEY_A, -1, -1);
		CHECK(!object_at(15, 4) && mode == (outcome == 0 ? BATTLE : MESSAGE));
		CHECK(game.stock[drop] == stock + (outcome == 1 || outcome == 3));
	}
	memcpy(rock_items, saved, sizeof saved);
	zone_rules[0] = scripted;
	lead = old;
}
static void check_smash_tables() {
	ZoneRules zone{};
	int calls = 0;
	for (int ticket = 0; ticket < 3; ++ticket) {
		auto draw = [&](int limit) { ++calls; return limit==3 ? ticket : -1; };
		CHECK(smash_result(zone, true, draw) == static_cast<SmashResult>(ticket));
		CHECK(smash_result(zone, false, draw) == (ticket == 1 ? SmashResult::Item : SmashResult::Clear));
	}
	zone.flags = ZoneRules::QUIET_ROCK;
	CHECK(smash_result(zone, true, [&](int) { ++calls; return 0; }) == SmashResult::Clear && calls == 6);
	int save[15];
	for (int i = 0; i < 15; ++i) {
		save[i] = rock_items[i];
		rock_items[i] = i;
	}
	zone.flags = 0;
	// Fifteen equiprobable tickets split evenly among both 5- and 3-item tiers.
	int counts[15] = {};
	bool valid = true;
	for (int tier = 0; tier < 100; ++tier) {
		for (int slot = 0; slot < 15; ++slot) {
			int draws = 0;
			int item = smash_item(zone, [&](int limit) {
				++draws;
				valid &= limit == (draws == 1 ? 100 : (tier < 60 ? 5 : 3));
				return draws == 1 ? tier : slot % limit;
			});
			valid &= draws == 2 && item >= 0 && item < 11;
			if (item >= 0 && item < 11) {
				++counts[item];
			}
		}
	}
	CHECK(valid);
	for (int i = 0; i < 11; ++i) {
		CHECK(counts[i] == (i < 5 ? 180 : i < 8 ? 150
												: 50));
	}
	zone.flags = ZoneRules::FOSSILS;
	for (int i = 0; i < 4; ++i) {
		CHECK(smash_item(zone, [&](int n) { return n == 4 ? i : 0; }) == 11 + i);
	}
	rock_items[11] = -1;
	calls = 0;
	CHECK(smash_item(zone, [&](int) {++calls;return 0; }) == -1 && calls == 1);
	memcpy(rock_items, save, sizeof save);
}
static void check_signal_timing() {
	SearchCadence counter{};
	bool exact = true;
	for (int i = 1; i <= 49; ++i) {
		exact &= counter.step(false) == (i % 20 == 0) && !counter.request();
	}
	CHECK(exact && counter.walked == 49 && counter.idle == 9);
	CHECK(!counter.step(true) && counter.idle == 9 && counter.request() && !counter.request());
	for (int i = 0; i < 60; ++i) {
		counter.step(true);
	}
	CHECK(counter.walked == 50 && counter.idle == 9);
	SignalTimer timer{};
	constexpr int delays[] = { 91, 81, 71, 61, 21, 21 };
	constexpr int cycles[] = { 6, 5, 4, 3, 2, 2 };
	for (int chain = 0; chain < 6; ++chain) {
		for (int gap = 0; gap <= 29; gap += 29) {
			timer.start(25, chain, false, true, true);
			int calls = 0;
			auto draw = [&](int n) { ++calls; return n==30 ? gap : -1; };
			const int visible = 16 + delays[chain] + 16;
			const int period = visible + 31 + gap;
			const int total = cycles[chain] * 2;
			exact = true;
			for (int i = 1; i <= period * total; ++i) {
				auto event = timer.tick(draw);
				const auto expected = i == period * total ? SignalTimer::End : i % period == 0 ? SignalTimer::Move
																							   : SignalTimer::None;
				exact &= event == expected;
				if (event != SignalTimer::End) {
					exact &= timer.visible() == (i % period < visible);
				}
			}
			CHECK(exact && calls == total);
		}
		timer.start(25, chain, true, false, false);
		int ticks = 0;
		do {
			++ticks;
		} while (timer.tick([](int) { return 0; }) != SignalTimer::End && ticks < 5000);
		CHECK(ticks == 6 + 384 * (cycles[chain] + 1) - 16);
	}
	timer.start(0, 0, false, false, false);
	CHECK(timer.duration == 2678);
	timer.start(319, 2, true, false, false);
	CHECK(timer.duration == 6 + 348 * 5 - 20);
	timer.start(129, 4, false, true, true);
	for (int i = 0; i < 84; ++i) {
		timer.tick([](int) { return 0; });
	}
	CHECK(timer.phase == SignalTimer::Ripple && timer.remaining == 21);
}
static void check_detector_defaults() {
	place(0, 12, 9);
	Map *m = maps;
	bool grass = false;
	for (int y = 0; y < m->h && !grass; y++) {
		for (int x = 0; x < m->w; x++) {
			if (ground_method(cell(m, x, y)) == GRASS && can_walk(x, y)) {
				place(0, x, y);
				grass = true;
				break;
			}
		}
	}
	CHECK(grass && scent_available() && !pool_weight(m, GRASS, HORDE_ROWS));
	lure_horde();
	CHECK(mode == BATTLE && !wild_group);
	place(0, 5, 8, 2, 4);
	policy.overrides |= AUTO_SEARCH;
	CHECK(!spontaneous_search(true));
	policy.overrides &= ~AUTO_SEARCH;
	const auto original = zone_rules[0];
	zone_rules[0].flags &= ~ZoneRules::PER_STEP;
	CHECK(!spontaneous_search(false));
	zone_rules[0] = original;
	cadence.walked = 13;
	CHECK(spontaneous_search(false) && search.method == SURF && cadence.walked == 13);
	if (!search.active) {
		return;
	}
	int x = search.x, y = search.y;
	search.x = search.anchor_x = 5;
	search.y = search.anchor_y = 5;
	for (int i = 0; i < 123; ++i) {
		tick_signal();
	}
	CHECK(search.active && !search.timer.visible() && !search.hops);
	game.y = 5;
	CHECK(track_step() && !search.hidden && search.active && mode == FIELD);
	game.y = 8;
	int gap = search.timer.remaining;
	for (int i = 1; i < gap; ++i) {
		tick_signal();
	}
	CHECK(search.active && !search.timer.visible() && !search.hops && gap >= 31 && gap <= 60);
	tick_signal();
	CHECK(search.active && search.timer.visible() && search.hops == 1 && (search.x != 5 || search.y != 5));
	search.x = x;
	search.y = y;
	reset_search(true);
	int row = pick_row(m, SURF, ORDINARY_ROWS, 0);
	CHECK(row >= 0);
	if (row < 0) {
		return;
	}
	int id = m->wild[row].id;
	auto previous = game.seen[id];
	game.seen[id] = 1;
	cadence.walked = 49;
	search_for(row);
	CHECK(mode == MESSAGE && !search.active && cadence.walked == 49);
	cadence.step(false);
	search_for(row);
	CHECK(mode == FIELD && search.active && !cadence.ready());
	search.active = false;
	search.hidden = true;
	finish_search(true);
	CHECK(cadence.ready() && search.chain == 1);
	game.seen[id] = previous;
	reset_search(true);
}
static void check_singles() {
	place(0, 12, 9);
	roster.count = 2;
	roster.team[1] = lead;
	journey.partners[1] = journey.partners[0];
	trainer_id = 0;
	party_index = 0;
	continue_match();
	CHECK(menu == OFFER);
	advanced = true;
	challenge(trainers[0].party[0].id, 3, nullptr);
	fight.u[FOES].p.hp = 0;
	fight.dead |= 1u << FOES;
	fight.post = true;
	continue_match();
	CHECK(arena_active && fight.foes == 1 && fight.players == 1 && menu == OFFER);
	arena_commands(KEY_RIGHT, -1, -1);
	arena_commands(KEY_A, -1, -1);
	CHECK(menu == FREE_SWITCH);
	arena_commands(KEY_A, -1, -1);
	CHECK(fight.u[0].index == 1 && phase == SWITCH_IN);
	advance_arena();
	CHECK(phase == NEXT_SEND && fight.u[FOES].index == 1);
	place(0, 12, 9);
	trainer_id = 0;
	party_index = 0;
	policy.overrides |= SWITCH_STYLE;
	challenge(trainers[0].party[0].id, 3, nullptr);
	fight.u[FOES].p.hp = 0;
	fight.dead |= 1u << FOES;
	fight.post = true;
	continue_match();
	CHECK(phase == NEXT_SEND && menu != OFFER);
	policy.overrides = 0;
	place(0, 12, 9);
}
extern "C" int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	int result = client_play(upper, lower, frame < 3 ? held : 0, -1, -1);
	if (frame == 4) {
		bool ready = num_maps >= 4 && home == 0 && maps[0].n >= 2 && maps[1].n >= 2 && num_moves >= 8 && trainers[0].n == 2 && policy.share > 0 && zone_rules[0].count && areas[3].underwater;
		CHECK(ready);
		if (ready) {
			check_progress();
			check_bridge();
			check_diving();
			check_actions();
			check_smash_tables();
			check_signal_timing();
			check_detector_defaults();
			check_singles();
		}
	}
	if (checks) {
		char result_line[80];
		snprintf(result_line, sizeof result_line, "%d checks   %d failed   first line %d", checks, failed, first);
		panel(lower, 10, 15, 300, 62, NIGHT);
		label(lower, 22, 27, failed ? "Review failures" : "Field tests passed", 2, failed ? GOLD : MINT, 28);
		label(lower, 22, 55, result_line, 1, WHITE, 55);
	}
	return result;
}
