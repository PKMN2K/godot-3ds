/**************************************************************************/
/*  multi_checks.c                                                        */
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

// Run against the route built by multi_battle_test.gd on the actual ARM runtime.
static int tests_run, problem, additional;
#define REQUIRE(cond)                   \
	do {                                \
		++tests_run;                    \
		if (!(cond)) {                  \
			if (problem && !additional) \
				additional = __LINE__;  \
			if (!problem)               \
				problem = __LINE__;     \
		}                               \
	} while (0)
static int catalog, distinct, now, bad;
static void fixture(int formation) {
	wild_group = formation;
	wild_guest = -1;
	trainer_id = -1;
	party_index = 0;
	reset_search(true);
	roster.count = 3;
	for (int i = 0; i < 3; i++) {
		roster.team[i] = new_member(0, 40);
		init_history(i, 0, rng);
	}
	start_arena(0, 40, NULL);
}
static void cast_move(int pos, int serial, int to) {
	int id = serial_index(serial);
	REQUIRE(id >= 0);
	if (id < 0) {
		return;
	}
	Unit *a = unit_at(pos);
	teach(&a->p, 0, id);
	a->chosen = id;
	use_attack(pos, 0, to, 0);
}
static void exercise_generation(void) {
	fixture(2);
	Species old[2] = { species[0], species[1] };
	for (int i = 0; i < 2; i++) {
		species[i].nature = 1;
		species[i].slot = 0;
		species[i].abilities[2] = species[i].abilities[0];
		species[i].wild[0] = species[i].wild[1] = 1 + i;
	}
	lead.nature = 13;
	journey.partners[0].gender = 0;
	wild_guest = 1;
	WildPlan plan = { .traits = WILD_SYNC | WILD_CHARM, .levels = { 2, 5, 7, 4, 8 }, .hidden_index = 3 };
	start_arena(0, plan.levels[0], &plan);
	for (int i = 0; i < 5; i++) {
		const Unit *u = unit_at(FOES + i);
		REQUIRE(u->p.level == plan.levels[i] && u->p.nature == 13);
		REQUIRE(u->p.slot == (i == 3 ? 2 : 0) && u->gender == 1 && u->held == (i == 4 ? 2 : 1));
	}
	// Only the selected hidden slot may change. If absent, keep the ordinary ability.
	species[0].abilities[2] = -1;
	plan.traits = 0;
	start_arena(0, plan.levels[0], &plan);
	REQUIRE(unit_at(FOES + 3)->p.slot == 0 && unit_at(FOES)->p.nature == 1);
	species[0] = old[0];
	species[1] = old[1];
}
static void exercise_scanner(void) {
	access_rules[USE_SURF] = access_rules[USE_OLD] = access_rules[USE_SUPER] = -1;
	game.seen[0] = 5;
	int x = game.x, y = game.y;
	open_scanner();
	REQUIRE(mode == SCANNER && search.count == 4);
	const Map *route = maps + game.map;
	REQUIRE(habitat(route, 3) == SUPER_ROD && encounter_guest(route->methods[3]) == 1);
	REQUIRE(((route->methods[3] >> 2) & 3) == 1 && encounter_weight(route, FISH) == 2 && encounter_weight(route, SUPER_ROD) == 1);
	REQUIRE(pick_row(route, SUPER_ROD, ALL_ROWS, 0) == 3 && pick_row(route, GOOD_ROD, ALL_ROWS, 0) == -1);
	scanner_input(KEY_A, -1, -1);
	REQUIRE(mode == FIELD && search.active && search.timer.meter() == 40);
	REQUIRE(ground_method(cell(maps + game.map, search.x, search.y)) == GRASS);
	game.x = search.x;
	game.y = search.y;
	running = true;
	REQUIRE(track_step() && !search.active && mode == MESSAGE);
	game.x = x;
	game.y = y;
	running = false;
	open_scanner();
	for (int i = 0; i < 50; ++i) {
		cadence.step(false);
	}
	search.chain = 4;
	static const uint8_t rule[] = { AE_WILD, 100, 0, 0, 33, 0, 3, 0, AA_SYNC, 0, 0, 0, AA_ATTRACT, 4, 0, 0, AA_CHARM, 0, 0, 0 };
	Ability *a = abilities + species[lead.id].abilities[lead.slot];
	Ability original = *a;
	a->count = 1;
	a->rules = rule;
	int nature = lead.nature;
	lead.nature = 13;
	scanner_input(KEY_A, -1, -1);
	REQUIRE(search.active && search.pending.level == 12);
	REQUIRE(search.pending.id == 0 && search.pending.nature == 13 && search.gender != journey.partners[0].gender);
	REQUIRE(search.stars >= 1 && search.stars <= 3);
	*a = original;
	lead.nature = nature;
	game.x = search.x;
	game.y = search.y;
	int level = search_level[0];
	walk.sneaking = true;
	REQUIRE(track_step() && mode == BATTLE && fight.foes == 1 && search.hidden);
	REQUIRE(!memcmp(&search.pending, &unit_at(2)->p, sizeof(Partner)));
	REQUIRE(unit_at(FOES)->gender == search.gender && unit_at(FOES)->held == search.held);
	REQUIRE(search_level[0] == level + 1);
	conclude(true);
	REQUIRE(search.chain == 5 && !search.hidden);
	game.x = x;
	game.y = y;
	REQUIRE(persist(1));
	search_level[0] = 899;
	REQUIRE(persist(0) && search_level[0] == level + 1);
}
static void exercise_groups(void) {
	REQUIRE(meet_wild(GRASS, false));
	REQUIRE(fight.horde && living(1) == 5 && fight.players == 1 && unit_at(6)->p.id == 1);
	ask_actor(0);
	int supply = game.stock[1];
	menu = BATTLE_BAG;
	option = 1;
	arena_commands(KEY_A, -1, -1);
	REQUIRE(game.stock[1] == supply && phase == READY);
	menu = COMMAND;
	option = 0;
	arena_commands(KEY_A, -1, -1);
	REQUIRE(menu == MOVES && can_mega(0));
	arena_commands(KEY_Y, -1, -1);
	arena_commands(KEY_A, -1, -1);
	REQUIRE(phase == TRANSFORM_BEAT && fight.side[0].mega && unit_at(0)->p.id == 2 && !can_mega(0));
	advance_arena();
	// The guest may select Encourage (+5) ahead of Echo wave. Check
	// that action separately before inspecting the spread damage.
	if (fight.order[0].priority == 5) {
		REQUIRE(phase == AFTER_MOVE && fight.actor == 6 && living(1) == 5);
		REQUIRE(technique(&unit_at(6)->p, fight.order[0].slot)->routine == 176);
		advance_arena();
	}
	REQUIRE(phase == AFTER_MOVE && fight.actor == 0 && living(1) == 1 && alive(6));
	for (int iter = 0; phase != READY && iter < 70; iter++) {
		advance_arena();
	}
	REQUIRE(phase == READY && menu == COMMAND && turns_done == 1 && fight.dead == 60);
	unit_at(6)->gender = !enemy_gender;
	int gender = unit_at(6)->gender;
	menu = BATTLE_BAG;
	option = 1;
	arena_commands(KEY_A, -1, -1);
	REQUIRE(phase == THROW && game.stock[1] == supply - 1 && attempt.success && enemy.id == 1);
	advance_arena();
	REQUIRE(phase == REGISTER && team_size() == 2 && roster.team[1].id == 1);
	REQUIRE(journey.partners[1].gender == gender);
	for (int iter = 0; arena_active && iter < 30; iter++) {
		advance_arena();
	}
	REQUIRE(!arena_active && lead.id == 0 && lead.pp[0] == 11 && roster.team[1].training.ball == 2);
	trainer_id = 0;
	party_index = 0;
	next_trainer();
	ask_actor(0);
	REQUIRE(fight.players == 2 && fight.foes == 2 && unit_at(3)->held == 3);
	arena_commands(KEY_A, -1, -1);
	arena_commands(KEY_Y, -1, -1);
	arena_commands(KEY_RIGHT, -1, -1);
	arena_commands(KEY_A, -1, -1);
	REQUIRE(menu == AIM && fight.count == 2);
	arena_commands(KEY_RIGHT, -1, -1);
	arena_commands(KEY_A, -1, -1);
	REQUIRE(fight.owner == 1 && fight.plan[0].target == 3 && fight.plan[0].mega && unit_at(0)->p.pp[1] == 20);
	arena_commands(KEY_B, -1, -1);
	REQUIRE(fight.owner == 0 && !fight.requested);
	plan_command(STRIKE, 1, 3);
	REQUIRE(fight.owner == 1);
	plan_command(STRIKE, 1, 0);
	REQUIRE(fight.total == 4 && fight.order[0].actor == 1);
	for (int iter = 0; phase != READY && iter < 40; iter++) {
		advance_arena();
	}
	REQUIRE(fight.side[1].mega && unit_at(0)->p.pp[1] == 19);
	fixture(1);
	REQUIRE(fight.players == 2 && living(1) == 2);
	REQUIRE(active_size(0) == 0 && active_size(1) == 0);
	unit_at(1)->p.id = 2;
	unit_at(3)->p.id = 1;
	REQUIRE(active_size(0) == 2 && active_size(1) == 1);
	BattleView view = command_view(active_size(0), active_size(1), fight.foes);
	REQUIRE(view.eye.x == 2.76f && view.eye.y == 4.20f && view.eye.z == 7.29f);
	float dx = view.eye.x - view.aim.x, dz = view.eye.z - view.aim.z;
	REQUIRE(fabsf(atan2f(dx, dz) * 360 / TAU - 25.39f) < .01f);
	REQUIRE(fabsf(atan2f(view.eye.y - view.aim.y, sqrtf(dx * dx + dz * dz)) * 360 / TAU - 24.34f) < .01f);
	REQUIRE(command_view(0, 0, 5).eye.z == 4.80f && command_view(0, 1, 5).eye.z == 5.70f);
	// A finishing spread hit still needs the previous view until the
	// affected lane disappears. The other side keeps its own size class.
	Unit original_lane = *unit_at(3);
	int original_phase = phase, original_dead = fight.dead;
	unit_at(3)->before = unit_at(3)->p.hp;
	unit_at(3)->p.hp = 0;
	fight.dead |= 1 << 3;
	phase = AFTER_MOVE;
	REQUIRE(lane_on_stage(3) && active_size(1) == 1 && active_size(0) == 2);
	phase = READY;
	REQUIRE(!lane_on_stage(3) && active_size(1) == 0 && active_size(0) == 2);
	*unit_at(3) = original_lane;
	phase = original_phase;
	fight.dead = original_dead;
	unit_at(1)->p.id = unit_at(3)->p.id = 0;
	int hp = unit_at(0)->p.hp;
	fight.side[0].spikes = 3;
	switch_to(0, 2, false);
	REQUIRE(unit_at(0)->index == 2 && unit_at(0)->p.hp < ceiling_hp(&unit_at(0)->p) && roster.team[0].hp == hp);
	unit_at(0)->p.hp = 0;
	fight.post = true;
	arena_next();
	REQUIRE(phase == FAINT);
	advance_arena();
	REQUIRE(menu == REPLACE && phase == READY);
	arena_commands(KEY_A, -1, -1);
	REQUIRE(phase == SWITCH_IN && unit_at(0)->index == 0 && alive(0));
	fixture(1);
	REQUIRE(can_mega(0) && can_mega(1));
	species[0].key_stone = 3;
	species[0].stone = 3;
	REQUIRE(!can_mega(0));
	unit_at(0)->held = 3;
	game.stock[2] = 1;
	REQUIRE(can_mega(0));
	transform_mega(0);
	REQUIRE(!can_mega(1));
	switch_to(0, 2, false);
	switch_to(0, 0, false);
	REQUIRE(unit_at(0)->p.id == 2 && roster.team[0].id == 0);
	species[0].key_stone = species[0].stone = 0;
}
static void outcomes(void) {
	fixture(1);
	Unit *a = unit_at(0), *b = unit_at(2);
	cast_move(0, 14, 2);
	REQUIRE(a->stage[1] == 2 && b->stage[1] == 0);
	cast_move(0, 504, 2);
	REQUIRE(a->stage[1] == 4 && a->stage[2] == -1 && a->stage[3] == 2 && a->stage[4] == -1 && a->stage[5] == 2);
	cast_move(0, 113, 2);
	cast_move(0, 115, 2);
	REQUIRE(fight.side[0].screen == 5 && fight.side[0].reflect == 5);
	cast_move(0, 191, 2);
	cast_move(0, 390, 2);
	cast_move(0, 446, 2);
	cast_move(0, 564, 2);
	REQUIRE(fight.side[1].spikes == 1 && fight.side[1].toxic && fight.side[1].rock && fight.side[1].web);
	cast_move(0, 432, 2);
	REQUIRE(!fight.side[1].spikes && !fight.side[1].toxic && !fight.side[1].rock && !fight.side[1].web);
	cast_move(0, 433, 2);
	cast_move(0, 604, 2);
	REQUIRE(fight.trick == 5 && battle_terrain == 7 && !set_status(&b->p, SLEEPING));
	cast_move(0, 240, 2);
	REQUIRE(weather_left == 5 && battle_weather == 1);
	for (int n = 0; n < 5; n++) {
		arena_residual();
	}
	REQUIRE(!fight.trick && !weather_left && !terrain_left && !fight.side[0].screen);
	fixture(1);
	cast_move(1, 266, 2);
	cast_move(2, 1, 0);
	REQUIRE(a->p.hp == a->before && unit_at(1)->p.hp < unit_at(1)->before);
	cast_move(1, 270, 0);
	REQUIRE(a->helping);
	cast_move(0, 469, 2);
	int hp = unit_at(1)->p.hp;
	cast_move(2, 57, 0);
	REQUIRE(a->p.hp == a->before && unit_at(1)->p.hp == hp && unit_at(3)->p.hp < unit_at(3)->before);
	fixture(1);
	cast_move(0, 588, 2);
	cast_move(2, 1, 0);
	REQUIRE(b->stage[1] == -2 && a->p.hp == a->before);
	fixture(1);
	cast_move(0, 91, 2);
	REQUIRE(a->vanished && a->locked);
	int pp = a->p.pp[0];
	use_attack(0, 0, 2, 0);
	REQUIRE(!a->vanished && !a->locked && b->p.hp < b->before && a->p.pp[0] == pp);
	cast_move(0, 105, 0);
	b->p.hp = 1;
	cast_move(0, 206, 2);
	REQUIRE(b->p.hp == 1);
	a->p.hp = 1;
	cast_move(0, 105, 0);
	REQUIRE(a->p.hp == 1 + a->before / 2);
	fixture(1);
	cast_move(0, 164, 2);
	REQUIRE(a->sub > 0);
	int sub = a->sub;
	hp = a->p.hp;
	cast_move(2, 1, 0);
	REQUIRE(a->sub < sub && a->p.hp == hp);
	cast_move(0, 281, 2);
	REQUIRE(b->sleep_next == 2);
	arena_residual();
	arena_residual();
	REQUIRE(b->p.condition == SLEEPING);
	fixture(1);
	cast_move(0, 195, 2);
	REQUIRE(a->perish == 4 && unit_at(3)->perish == 4);
	for (int n = 0; n < 4; n++) {
		arena_residual();
	}
	REQUIRE(!living(0) && !living(1));
	fixture(1);
	cast_move(0, 105, 0);
	b->p.hp = 1;
	cast_move(0, 369, 2);
	REQUIRE(!alive(2) && fight.switch_after == 0);
	fixture(1);
	cast_move(0, 118, 2);
	REQUIRE(a->p.pp[0] == moves[serial_index(118)].pp - 1);
	fixture(1);
	cast_move(0, 248, 2);
	REQUIRE(b->delayed == 3 && b->p.hp == b->before);
	for (int i = 0; i < 3; i++) {
		arena_residual();
	}
	REQUIRE(!b->delayed && b->p.hp < b->before);
}
static void more_outcomes(void) {
	fixture(1);
	Unit *a = unit_at(0), *b = unit_at(2);
	int x = game.x, y = game.y;
	game.x = x - 1;
	teach(&lead, 0, serial_index(230));
	open_scanner();
	REQUIRE(scent_available());
	scanner_input(KEY_X, -1, -1);
	REQUIRE(mode == BATTLE && fight.horde && living(1) == 5 && unit_at(6)->base == 1);
	game.x = x;
	game.y = y;
	fixture(1);
	trainer_id = 0;
	party_index = 0;
	next_trainer();
	b->p.hp = 7;
	b->p.condition = BURNED;
	force_out(2);
	REQUIRE(b->index == 2 && fight.bench[0].hp == 7 && b->done);
	force_out(2);
	REQUIRE(b->index == 0 && b->p.hp == 7 && b->p.condition == BURNED && opponent_reserve() == 2);
	fixture(1);
	cast_move(0, 547, 2);
	REQUIRE(a->p.id == 2 && a->base == 0 && ceiling_hp(&a->p) == a->before);
	cast_move(0, 547, 2);
	REQUIRE(a->p.id == 0);
	cast_move(0, 475, 0);
	REQUIRE(a->weight == 1 && a->stage[5] == 2);
	fixture(1);
	a->p.hp = 10;
	cast_move(0, 273, 0);
	switch_to(0, 2, false);
	a->p.hp -= 5;
	int hp = a->p.hp;
	arena_residual();
	REQUIRE(a->p.hp == hp);
	arena_residual();
	REQUIRE(a->p.hp > hp);
	fixture(1);
	cast_move(0, 366, 0);
	REQUIRE(fight.side[0].tailwind == 4 && agent_speed(0) == 2 * stat_value(&a->p, 5, 0));
	cast_move(0, 446, 2);
	cast_move(0, 390, 2);
	cast_move(0, 390, 2);
	cast_move(0, 564, 2);
	enter_hazards(2);
	REQUIRE(b->p.hp < b->before && b->p.condition == BAD_POISON && b->stage[5] == -1);
	fixture(1);
	cast_move(0, 380, 2);
	REQUIRE(b->p.changed_ability < 0);
	cast_move(0, 487, 2);
	REQUIRE(b->p.type_override[0] == 3);
	cast_move(0, 571, 2);
	REQUIRE(has_type(&b->p, 4));
	cast_move(0, 513, 2);
	REQUIRE(has_type(&a->p, 4));
	fixture(1);
	cast_move(0, 160, 0);
	REQUIRE(type_at(&a->p, 0) == moves[serial_index(160)].type);
	cast_move(0, 266, 0);
	REQUIRE(a->redirect);
	cast_move(0, 501, 0);
	REQUIRE(fight.side[0].quick);
	cast_move(2, 98, 0);
	REQUIRE(a->p.hp == a->before);
	fixture(1);
	cast_move(0, 203, 0);
	REQUIRE(a->endure);
	a->p.hp = 1;
	cast_move(2, 1, 0);
	REQUIRE(alive(0) && a->p.hp == 1);
	fixture(1);
	cast_move(0, 258, 0);
	REQUIRE(battle_weather == 3);
	cast_move(0, 241, 0);
	cast_move(0, 74, 0);
	REQUIRE(a->stage[1] == 2 && a->stage[3] == 2);
	cast_move(0, 76, 2);
	REQUIRE(!a->charging);
	fixture(1);
	cast_move(0, 601, 0);
	REQUIRE(a->locked && !a->stage[3]);
	use_attack(0, 0, 0, 0);
	REQUIRE(a->stage[3] == 2 && a->stage[4] == 2 && a->stage[5] == 2);
	fixture(1);
	cast_move(0, 254, 0);
	cast_move(0, 254, 0);
	REQUIRE(a->stock == 2 && a->stage[4] == 2);
	a->p.hp = 1;
	cast_move(0, 256, 0);
	REQUIRE(!a->stock && !a->stage[4] && a->p.hp == 1 + a->before / 2);
	fixture(1);
	cast_move(0, 227, 2);
	REQUIRE(!b->encore);
	b->last = serial_index(1);
	cast_move(0, 227, 2);
	REQUIRE(b->encore == 3 && b->encore_id == b->last);
	cast_move(0, 50, 2);
	REQUIRE(b->disabled == 4 && !can_pick(2, 0));
	fixture(1);
	cast_move(0, 433, 0);
	cast_move(0, 433, 0);
	REQUIRE(!fight.trick);
	cast_move(0, 472, 0);
	REQUIRE(fight.wonder == 5);
	cast_move(0, 478, 0);
	REQUIRE(fight.magic == 5);
	cast_move(0, 356, 0);
	REQUIRE(fight.gravity == 5);
	fixture(1);
	cast_move(0, 219, 0);
	cast_move(2, 86, 0);
	REQUIRE(!a->p.condition);
	cast_move(0, 115, 0);
	cast_move(0, 113, 0);
	cast_move(2, 280, 0);
	REQUIRE(!fight.side[0].reflect && !fight.side[0].screen);
	fixture(1);
	cast_move(0, 171, 2);
	REQUIRE(!b->nightmare);
	b->p.condition = SLEEPING;
	cast_move(0, 171, 2);
	REQUIRE(b->nightmare);
	b->p.condition = HEALTHY;
	cast_move(0, 102, 2);
	REQUIRE(!a->temporary);
	b->last = serial_index(85);
	cast_move(0, 102, 2);
	REQUIRE(a->temporary && knows(&a->p, b->last));
	save_team();
	REQUIRE(!knows(&lead, b->last));
	fixture(1);
	cast_move(0, 493, 2);
	REQUIRE(b->p.changed_ability != 0);
	cast_move(0, 384, 2);
	REQUIRE(a->stage[1] == 0);
	a->stage[1] = 3;
	b->stage[1] = -1;
	cast_move(0, 384, 2);
	REQUIRE(a->stage[1] == -1 && b->stage[1] == 3);
	cast_move(0, 576, 2);
	REQUIRE(b->stage[1] == -3);
	fixture(1);
	teach(&a->p, 0, serial_index(518));
	teach(&unit_at(1)->p, 0, serial_index(519));
	queue_action((Choice){ .actor = 1, .kind = STRIKE, .slot = 0, .target = 2 });
	cast_move(0, 518, 2);
	REQUIRE(b->p.hp == b->before && fight.side[0].pledge == 324);
	fight.current = 1;
	cast_move(1, 519, 2);
	REQUIRE(fight.side[0].rainbow == 4 && b->p.hp < b->before);
	fixture(1);
	cast_move(0, 514, 2);
	REQUIRE(b->p.hp < b->before);
	cast_move(0, 415, 2);
	a->held = 3;
	cast_move(0, 271, 2);
	REQUIRE(!a->held && b->held == 3);
	cast_move(0, 282, 2);
	REQUIRE(!b->held);
	fixture(1);
	cast_move(0, 196, 2);
	cast_move(0, 381, 0);
	REQUIRE(fight.side[0].lucky == 5);
	cast_move(0, 581, 0);
	REQUIRE(battle_terrain == 9);
	cast_move(0, 580, 0);
	REQUIRE(battle_terrain == 8);
	fixture(1);
	int base = serial_index(573);
	REQUIRE(hit_factor(0, 2, moves + base, moves[base].routine) == 8);
	cast_move(0, 199, 2); // Lock-On makes the stat check independent of the 95% accuracy roll.
	REQUIRE(a->focus_pos == 3);
	cast_move(0, 557, 2);
	REQUIRE(a->stage[2] == -1 && a->stage[4] == -1 && a->stage[5] == -1);
	fixture(1);
	cast_move(0, 389, 2);
	REQUIRE(b->p.hp == b->before);
	b->chosen = serial_index(1);
	cast_move(0, 389, 2);
	REQUIRE(b->p.hp < b->before);
	fixture(1);
	b->p.hp = 1;
	cast_move(0, 565, 2);
	REQUIRE(!alive(2) && a->stage[1] == 2);
	fixture(1);
	cast_move(0, 173, 2);
	REQUIRE(b->p.hp == b->before);
	a->p.condition = SLEEPING;
	a->p.turns = 2;
	cast_move(0, 173, 2);
	REQUIRE(a->p.turns == 1 && b->p.hp < b->before);
	fixture(1);
	cast_move(0, 166, 2);
	REQUIRE(!a->temporary);
	fixture(1);
	a->p.hp = 55;
	b->p.hp = 87;
	cast_move(0, 283, 2);
	REQUIRE(b->p.hp == 55);
	fixture(1);
	a->stage[2] = 5;
	cast_move(0, 226, 2);
	REQUIRE(fight.switch_after == 0 && fight.swap);
	switch_to(0, 2, true);
	REQUIRE(a->stage[2] == 5);
}
// Keep both slots occupied through a trainer replacement, then make sure
// the reward is paid only once and the active forms never enter the save.
static void finish_double(void) {
	fixture(1);
	trainer_id = 0;
	party_index = 0;
	int money = game.coins;
	next_trainer();
	ask_actor(0);
	for (int step_no = 0; step_no < 80 && arena_active; step_no++) {
		if (phase != READY) {
			advance_arena();
			continue;
		}
		if (menu == REPLACE || menu == PIVOT || menu == LEARN) {
			arena_commands(KEY_A, -1, -1);
			continue;
		}
		int index = fight.owner;
		fight.requested = can_mega(index);
		plan_command(STRIKE, 1, choose_live(1, false));
	}
	REQUIRE(!arena_active && game.won[0] && game.coins == money + trainers[0].reward);
	REQUIRE(fight.next == 3 && !living(1) && lead.id == 0 && roster.team[1].id == 0);
	REQUIRE(lead.pp[1] < 20 && roster.team[1].pp[1] < 20);
}
static void sweep(void) {
	bool seen[381] = { 0 };
	for (int serial = 1; serial <= 621; serial++) {
		now = serial;
		int id = serial_index(serial);
		REQUIRE(id >= 0);
		if (id < 0) {
			continue;
		}
		int rule = moves[id].routine;
		if (!seen[rule]) {
			seen[rule] = true;
			distinct++;
		}
		catalog++;
		for (int variant = 0; variant < 2; variant++) {
			fixture(variant ? 2 : 1);
			Unit *a = unit_at(0), *b = unit_at(2);
			if (variant) {
				a->held = 4;
				a->p.hp /= 2;
				a->consumed = true;
				b->last = b->chosen = serial_index(1);
				b->p.condition = POISONED;
				b->p.hp /= 2;
				a->last_hit = b->last;
				a->source = 2;
				a->received = 3;
				a->physical = true;
			}
			if (rule == 92 || rule == 97) {
				a->p.condition = SLEEPING;
				a->p.turns = 2;
			}
			cast_move(0, serial, moves[id].aim == ALLY_ONLY && !variant ? 1 : 2);
			// Check that the actual user paid for the move even on a miss. Sketch,
			// Mimic and Transform can replace that slot. Ally Switch moves the user.
			Unit *actor = a->index == 0 ? a : unit_at(1);
			if (rule != 57 && rule != 82 && rule != 95 && rule != 83 && rule != 97 && rule != 180 && rule != 242) {
				if (actor->p.pp[0] != moves[id].pp - 1 && !bad) {
					bad = serial;
				}
				REQUIRE(actor->p.pp[0] == moves[id].pp - 1);
			}
			if (!variant) {
				const Move *m = moves + id;
				if (m->category != 2 && m->power > 1 && m->accuracy == 100 && m->aim == SELECT_ONE &&
						!charging_move(rule) && rule != 8 && rule != 45 && rule != 92 && rule != 122 && rule != 148 && rule != 246 && rule != 248 && rule != 338) {
					if (b->p.hp == b->before && !bad) {
						bad = serial;
					}
					REQUIRE(b->p.hp < b->before);
				}
				if (m->category == 2 && m->aim == SELF_ONLY && m->stage && m->change > 0 && m->chance == 100 && rule != 365) {
					if (a->stage[m->stage] != m->change && !bad) {
						bad = serial;
					}
					REQUIRE(a->stage[m->stage] == m->change);
				}
			}
			if (a->locked && a->p.hp && alive(2)) {
				use_attack(0, a->locked - 1, 2, 0);
			}
			arena_residual();
			bool valid = !duo[0] && !duo[1];
			for (int j = 0; j < LANES; j++) {
				Unit *u = unit_at(j);
				valid &= u->p.id >= 0 && u->p.id < num_species && u->p.hp >= 0 && u->p.hp <= ceiling_hp(&u->p) && u->p.condition <= BAD_POISON;
				for (int k = 1; k < 8; k++) {
					valid &= abs(u->stage[k]) <= 6;
				}
			}
			if (!valid && !bad) {
				bad = serial;
			}
			REQUIRE(valid);
		}
	}
	REQUIRE(catalog == 621 && distinct == 361);
}
// Pick a deterministic first ticket without consuming a turn in the fixture.
static void decision_ticket(int range, int ticket) {
	for (unsigned i = 0; i < 65536; i++) {
		rng = i;
		if (roll(range) == ticket) {
			rng = i;
			return;
		}
	}
	REQUIRE(false);
}

static void tactics_fixture(void) {
	fixture(1);
	trainer_id = 0;
	next_trainer();
}

static void exercise_tactics(void) {
	tactics_fixture();
	Trainer *t = trainers;
	Trainer saved = *t;
	Trainer legacy = { .n = 2 };
	REQUIRE(read_tactics(&legacy, 0) && legacy.ai == 7 && !legacy.pairs);
	REQUIRE(read_tactics(&legacy, 1) && legacy.ai == 135 && legacy.pairs);
	REQUIRE(!read_tactics(&legacy, 2) && !read_tactics(&legacy, AI_LAYOUT | (AI_STRONG << 1)));
	REQUIRE(!read_tactics(&legacy, AI_LAYOUT | (259 << 1)));
	int original_art = species[0].art;
	species[0].art = 1;
	Mesh asset = meshes[1];
	meshes[1].height = .75f;
	meshes[1].center_x = .25f;
	meshes[1].center_z = -.125f;
	Point point = contact_point(0, 2.f, 0, .05f, 0, TAU * .25f);
	REQUIRE(fabsf(point.x + .25f) < .001f && fabsf(point.z + .5f) < .001f && fabsf(point.y - .83f) < .001f);
	species[0].art = original_art;
	meshes[1] = asset;
	REQUIRE(t->ai == (AI_DOUBLE | AI_BASIC | AI_STRONG | AI_EXPERT));
	REQUIRE(t->bag[0] == 1 && !t->bag[1] && t->bag[2] == 1 && !t->bag[3]);
	Unit *a = unit_at(FOES), *b = unit_at(FOES + 1);
	int limit = ceiling_hp(&a->p) / 4;
	a->p.hp = limit + 1;
	REQUIRE(trainer_medicine(FOES) == -1);
	int supply = game.stock[0], held = a->held;
	// All four remaining-party thresholds, including a full bench.
	t->n = 6;
	for (int i = 3; i < 6; i++) {
		fight.bench[i] = fight.bench[2];
	}
	a->p.hp = limit;
	REQUIRE(trainer_medicine(FOES) == 0);
	t->bag[0] = 0;
	t->bag[1] = 1;
	REQUIRE(trainer_medicine(FOES) == -1);
	fight.bench[5].hp = 0;
	REQUIRE(trainer_medicine(FOES) == -1);
	fight.bench[4].hp = 0;
	REQUIRE(trainer_medicine(FOES) == 1);
	fight.bench[3].hp = 0;
	*t = saved;
	a->p.hp = limit;
	b->p.hp = 1;
	a->perish = 1;
	Choice c = ai_command(FOES);
	REQUIRE(c.kind == MEDICATE && c.slot == 0 && c.target == 0);
	queue_action(c);
	REQUIRE(trainer_medicine(FOES + 1) == -1);
	arena_next();
	REQUIRE(phase == AFTER_MOVE && a->p.hp == min2(limit + items[0].param, ceiling_hp(&a->p)) && fight.used_bag == 1);
	REQUIRE(game.stock[0] == supply && a->held == held && b->p.hp == 1);
	REQUIRE(trainer_medicine(FOES + 1) == -1);
	fight.bench[2].hp = 0;
	REQUIRE(trainer_medicine(FOES + 1) == 2);
	t->bag[2] = 0;
	t->bag[3] = 1;
	REQUIRE(trainer_medicine(FOES + 1) == -1);
	a->p.hp = 0;
	REQUIRE(trainer_medicine(FOES + 1) == 3);
	Item old = items[0];
	items[0].effect = CURE;
	items[0].param = POISONED;
	b->p.condition = BURNED;
	REQUIRE(trainer_medicine(FOES + 1) == -1);
	b->p.condition = BAD_POISON;
	REQUIRE(trainer_medicine(FOES + 1) == 3);
	REQUIRE(apply_medicine(0, &b->p) && !b->p.condition && game.stock[0] == supply);
	items[0] = old;
	*t = saved;

	tactics_fixture();
	REQUIRE(!fight.used_bag && fight.next == 2 && opponent_reserve() == 2);
	a->p.type_override[0] = 1;
	a->perish = 1;
	a->trap = 1;
	REQUIRE(ai_command(FOES).kind == STRIKE);
	a->trap = 0;
	a->p.condition = PARALYZED;
	a->p.pp[0] = 2;
	a->held = 3;
	int hp = a->p.hp, gender = a->gender;
	c = ai_command(FOES);
	REQUIRE(c.kind == CHANGE && c.target == 2);
	queue_action(c);
	b->perish = 1;
	REQUIRE(ai_command(FOES + 1).kind == STRIKE);
	arena_next();
	REQUIRE(phase == NEXT_SEND && fight.next == 3 && a->index == 2 && a->done);
	REQUIRE(fight.bench[0].hp == hp && !fight.bench[2].hp);
	force_out(FOES);
	REQUIRE(a->index == 0 && a->gender == gender && a->p.hp == hp && a->held == 3 && a->p.pp[0] == 2);
	REQUIRE(a->p.condition == PARALYZED && !a->perish && !a->p.type_override[0] && fight.next == 3);

	// Interception works in both directions, including when the player's
	// move was queued before the opposing trainer decided to switch.
	for (int i = 0; i < 2; i++) {
		tactics_fixture();
		int user = i ? FOES : 0, target = i ? 0 : FOES;
		int pursuit = serial_index(228);
		teach(&unit_at(user)->p, 0, pursuit);
		Choice intercept = { .actor = user, .kind = STRIKE, .slot = 0, .target = target };
		Choice swap = { .actor = target, .kind = CHANGE, .target = 2 };
		queue_action(i ? swap : intercept);
		queue_action(i ? intercept : swap);
		order_actions();
		REQUIRE(fight.order[0].actor == user && fight.order[0].priority == 9 && fight.order[1].kind == CHANGE);
		Move hit = moves[pursuit];
		modified_power(user, target, 128, &hit, 0);
		REQUIRE(hit.power == 2 * moves[pursuit].power);
	}

	// A Normal-only set is walled by Ghost. Ground coverage from the
	// reserve is super effective against the second (Electric) type.
	tactics_fixture();
	fight.players = 1;
	unit_at(1)->p.hp = 0;
	Partner *d = &unit_at(0)->p;
	d->type_override[0] = 14;
	d->type_override[1] = 4;
	teach(&a->p, 0, serial_index(33));
	teach(&a->p, 1, serial_index(98));
	a->p.training.known[2] = 0;
	teach(&fight.bench[2], 0, serial_index(89));
	fight.bench[2].training.known[1] = 0;
	for (int i = 0; i < 3; i++) {
		decision_ticket(3, i);
		REQUIRE(trainer_switch(FOES) == (i < 2 ? 2 : -1));
	}
	a->p.pp[1] = 0;
	REQUIRE(trainer_switch(FOES) == -1);
	a->encore = 2;
	a->encore_id = serial_index(33);
	decision_ticket(3, 0);
	REQUIRE(trainer_switch(FOES) == 2);
	a->encore = 0;
	d->type_override[0] = 4;
	d->type_override[1] = 0;
	fight.bench[2].type_override[0] = 9;
	fight.last_damage_type[FOES] = 3;
	for (int i = 0; i < 2; i++) {
		decision_ticket(2, i);
		REQUIRE(trainer_switch(FOES) == (i ? -1 : 2));
	}
	fight.bench[2].type_override[0] = 5;
	for (int i = 0; i < 3; i++) {
		decision_ticket(3, i);
		REQUIRE(trainer_switch(FOES) == (i ? -1 : 2));
	}
	a->stage[1] = 4;
	REQUIRE(trainer_switch(FOES) == -1);

	tactics_fixture();
	d = &unit_at(0)->p;
	teach(&a->p, 0, serial_index(33));
	a->p.training.known[1] = 0;
	TrainerOption o = { .target = d, .slot = 0, .factor = 4, .hit = d->hp };
	for (int i = 229; i <= 230; i++) {
		decision_ticket(256, i);
		REQUIRE(trainer_score(AI_STRONG, &a->p, &o, o.hit, 0, true, 0) == (i < 230 ? 103 : 100));
	}
	decision_ticket(256, 10);
	REQUIRE(trainer_score(AI_STRONG, &a->p, &o, o.hit + 1, 0, true, 0) == 102);
	o.hit = 1;
	REQUIRE(trainer_score(AI_STRONG, &a->p, &o, 2, 0, true, 0) == 99);
	o.factor = 16;
	for (int i = 179; i <= 180; i++) {
		decision_ticket(256, i);
		REQUIRE(trainer_score(AI_STRONG, &a->p, &o, 1, 0, true, 0) == (i < 180 ? 102 : 100));
	}
	o.factor = 0;
	REQUIRE(trainer_score(AI_BASIC, &a->p, &o, 1, 0, true, 0) == 90);
	REQUIRE(trainer_score(AI_LENIENT, &a->p, &o, 1, 0, true, 0) == 101);
	REQUIRE(trainer_score(0, &a->p, &o, 1, 0, true, 0) == 100);
	teach(&a->p, 0, serial_index(105));
	REQUIRE(trainer_score(AI_BASIC | AI_EXPERT, &a->p, &o, 0, 0, true, 0) == 87);
	a->p.hp = 1;
	for (int i = 127; i <= 128; i++) {
		decision_ticket(256, i);
		REQUIRE(trainer_score(AI_EXPERT, &a->p, &o, 0, 0, true, 0) == (i < 128 ? 102 : 100));
	}
	a->p.hp = ceiling_hp(&a->p);
	teach(&a->p, 0, serial_index(33));
	d->type_override[0] = 14;
	unit_at(1)->p.hp = 1;
	int pp = a->p.pp[0];
	for (int i = 0; i < 12; i++) {
		c = ai_command(FOES);
		REQUIRE(c.kind == STRIKE && c.slot == 0 && c.target == 1);
	}
	REQUIRE(a->p.pp[0] == pp && !duo[0] && !duo[1]);
	teach(&a->p, 0, serial_index(505));
	TrainerOption partner = { .target = &b->p, .slot = 0, .ally = true };
	REQUIRE(trainer_score(AI_DOUBLE, &a->p, &partner, 0, 0, true, 50) == 100);
	REQUIRE(trainer_score(AI_DOUBLE, &a->p, &partner, 0, 0, true, 51) == 99);
	b->p.hp = 1;
	REQUIRE(trainer_score(AI_DOUBLE, &a->p, &partner, 0, 0, true, 127) == 102);
	REQUIRE(trainer_score(AI_DOUBLE, &a->p, &partner, 0, 0, true, 128) == 100);
	c = ai_command(FOES);
	REQUIRE(c.kind == STRIKE && c.target == FOES + 1);
	teach(&a->p, 0, serial_index(270));
	REQUIRE(ai_command(FOES).target == FOES + 1);
	teach(&a->p, 0, serial_index(33));
	teach(&a->p, 1, serial_index(98));
	a->p.pp[0] = 0;
	REQUIRE(ai_command(FOES).slot == 1);
	a->p.pp[1] = 0;
	REQUIRE(ai_command(FOES).slot == LAST_PUSH);
	*t = saved;
}

static void exercise_battle_motion(void) {
	fixture(2);
	uint64_t stamp = motion_clock;
	int old_art = species[0].art;
	uint32_t seed = rng;
	TrainerMotion *rig = motions + 255;
	species[0].art = 255;
	for (int k = 0; k < LANES; k++) {
		unit_at(k)->p.id = 0;
	}
	Partner *p = &unit_at(FOES)->p;
	phase = READY;
	REQUIRE(!lane_motion(FOES, 0).slot);
	rig->bones = 1;
	rig->slot[PET_IDLE].samples = 31;
	rig->slot[PET_ALT].samples = 11;
	p->level = 5;
	p->base_hp = 50;
	p->training.iv[0] = p->training.ev[0] = 0;
	REQUIRE(ceiling_hp(p) == 20);
	p->hp = 5;
	p->condition = HEALTHY;
	motion_clock = 100ull * SYSCLOCK_ARM11;
	REQUIRE(idle_speed(p) == 2 && lane_motion(FOES, 0).sample == 0);
	motion_clock += 2ull * SYSCLOCK_ARM11;
	p->hp = 4;
	REQUIRE(idle_speed(p) == 1 && lane_motion(FOES, 0).sample == 2);
	motion_clock += 2ull * SYSCLOCK_ARM11;
	p->hp = 20;
	p->condition = FROZEN;
	REQUIRE(idle_speed(p) == 0 && lane_motion(FOES, 0).sample == 3);
	motion_clock += 6ull * SYSCLOCK_ARM11;
	REQUIRE(lane_motion(FOES, 0).sample == 3);
	for (int status = SLEEPING; status <= BAD_POISON; status++) {
		p->condition = status;
		REQUIRE(idle_speed(p) == (status == FROZEN ? 0 : 1));
	}
	p->condition = HEALTHY;
	motion_clock = 195ull * SYSCLOCK_ARM11;
	REQUIRE(lane_motion(FOES, 0).slot == PET_ALT);
	phase = ARRIVE_FOE;
	rig->slot[PET_FLOAT].samples = 21;
	REQUIRE(lane_motion(FOES, .5f).slot == PET_FLOAT && lane_motion(FOES, .5f).sample == 10);
	REQUIRE(lane_motion(0, .5f).slot != PET_FLOAT);
	phase = AFTER_MOVE;
	turns_done = last_category = 0;
	fight.actor = 0;
	fight.hit = (1 << FOES) | (1 << (FOES + 1));
	move_hits = 2;
	rig->slot[PET_PHYSICAL].samples = rig->slot[PET_PHYSICAL + 2].samples = 41;
	rig->slot[PET_HIT].samples = 21;
	REQUIRE(lane_motion(0, .1f).slot == PET_PHYSICAL);
	REQUIRE(lane_motion(0, .5f).slot == PET_PHYSICAL + 2);
	REQUIRE(lane_motion(FOES, .1f).slot != PET_HIT && lane_motion(FOES, .25f).slot == PET_HIT);
	REQUIRE(lane_motion(FOES + 1, .25f).slot == PET_HIT && lane_motion(FOES + 2, .25f).slot != PET_HIT);
	REQUIRE(lane_motion(FOES, .5f).slot != PET_HIT && lane_motion(FOES, 1).sample == 20);
	last_category = 1;
	REQUIRE(lane_motion(0, .1f).slot == PET_PHYSICAL);
	rig->slot[PET_SPECIAL].samples = 61;
	REQUIRE(lane_motion(0, .1f).slot == PET_SPECIAL && lane_motion(0, 1).sample == 60);
	phase = FAINT;
	fight.actor = FOES;
	REQUIRE(faint_scale(lane_motion(FOES, .7f), .7f, 1.64f) == 0);
	rig->slot[PET_FAINT].samples = 51;
	REQUIRE(lane_motion(FOES, .7f).slot == PET_FAINT && lane_motion(FOES + 1, .7f).slot != PET_FAINT);
	REQUIRE(faint_scale(lane_motion(FOES, .7f), .7f, 1.64f) == 1);
	phase = ACT;
	activeSide = 0;
	flash_side = 1;
	REQUIRE(duel_motion(p, 0, .25f).slot == PET_SPECIAL && duel_motion(p, 1, .25f).slot == PET_HIT);
	move_hits = 0;
	REQUIRE(!duel_motion(p, 0, .25f).attack && duel_motion(p, 1, .25f).slot != PET_HIT);
	REQUIRE(rng == seed);
	motion_clock = stamp;
	species[0].art = old_art;
	memset(rig, 0, sizeof *rig);
	memset(idle_clocks, 0, sizeof idle_clocks);
}

static void verify_multi(void) {
	REQUIRE(advanced && num_species == 3 && num_moves == 626);
	REQUIRE(species[1].surf_pace == 1 && species[1].battle_size == 1 && species[2].battle_size == 2);
	if (!problem) {
		rng = 304831;
		exercise_scanner();
		exercise_groups();
		outcomes();
		more_outcomes();
		finish_double();
		sweep();
		exercise_generation();
		exercise_tactics();
		exercise_battle_motion();
	}
	arena_active = false;
	phase = READY;
	char line[150];
	if (problem) {
		snprintf(line, sizeof line, "Lines %d, %d. Move %d / %d.", problem, additional, bad, now);
	} else {
		snprintf(line, sizeof line, "%d checks passed. %d moves, %d effect IDs. Two scenarios each.", tests_run, catalog, distinct);
	}
	say(problem ? "Multi check failed" : "Multi checks passed", line, FIELD);
}
extern "C" int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	int r = application_play(upper, lower, 0, -1, -1);
	if (frame == 6) {
		verify_multi();
	}
	return r;
}
