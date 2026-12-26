/**************************************************************************/
/*  regular_checks.cpp                                                    */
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

// Run against the route built by the private standalone project with the 54 regular additions on the actual ARM runtime.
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
	arena_snapshot();
	use_attack(pos, 0, to, 0);
}

static void exercise_new() {
	Unit *a = unit_at(0), *b = unit_at(FOES);
	bool seen[420] = {};
	for (int i = 1; i <= 621; i++) {
		int id = serial_index(i);
		REQUIRE(id >= 0 && moves[id].serial == i && !moves[id].presentation);
	}
	for (int i = 622; i <= 728; i++) {
		now = i;
		int id = serial_index(i);
		if (!regular_move(i, 0)) {
			REQUIRE(id < 0);
			continue;
		}
		REQUIRE(id >= 0);
		if (id < 0) {
			return;
		}
		const Move &m = moves[id];
		REQUIRE(m.presentation && m.presentation->count && m.presentation->samples);
		REQUIRE(bool(m.alternate) == (i == 669 || i == 676));
		if (!seen[m.routine]) {
			seen[m.routine] = true;
			distinct++;
		}
		catalog++;
		for (int v = 0; v < 2; v++) {
			fixture(v ? 2 : 1);
			if (v) {
				a->p.hp /= 2;
				b->p.hp /= 2;
				b->p.condition = POISONED;
				b->stage[1] = 2;
				b->done = true;
				a->shell_hit = true;
				a->failed = true;
				battle_weather = 3;
				if (i == 682) {
					set_type(a, FIRE_TYPE);
				}
			}
			cast_move(0, i, FOES);
			REQUIRE(a->p.pp[0] == m.pp - 1);
			if (a->locked && alive(FOES)) {
				use_attack(0, a->locked - 1, FOES, 0);
			}
			arena_residual();
			REQUIRE(!duo[0] && !duo[1]);
			for (int j = 0; j < LANES; j++) {
				if (!alive(j)) {
					continue;
				}
				Unit *r = unit_at(j);
				REQUIRE(r->p.hp <= ceiling_hp(&r->p));
				for (int k = 1; k <= 7; k++) {
					REQUIRE(r->stage[k] >= -6 && r->stage[k] <= 6);
				}
			}
			if (problem && !bad) {
				bad = i;
			}
		}
	}
	REQUIRE(catalog == 54);
	fixture(1);
	a->p.hp = 1;
	battle_weather = 4;
	cast_move(0, 659, FOES);
	REQUIRE(a->p.hp == 1 + ceiling_hp(&a->p) * 2 / 3);
	fixture(1);
	a->age = 1;
	cast_move(0, 660, FOES);
	REQUIRE(!fight.hit);
	fixture(1);
	cast_move(0, 661, FOES);
	REQUIRE(a->guard == 383);
	cast_move(FOES, 660, 0);
	REQUIRE(b->p.condition == POISONED && a->p.hp == a->before);
	fixture(1);
	cast_move(0, 662, FOES);
	REQUIRE(b->trap == 1 && b->p.hp < b->before);
	fixture(1);
	b->p.condition = BURNED;
	cast_move(0, 664, FOES);
	REQUIRE(!b->p.condition);
	fixture(1);
	a->p.hp = 1;
	cast_move(0, 668, FOES);
	REQUIRE(a->p.hp > 1 && b->stage[1] == -1);
	fixture(1);
	battle_weather = 0;
	cast_move(0, 669, FOES);
	REQUIRE(a->locked && active_presentation == moves[serial_index(669)].alternate);
	use_attack(0, 0, FOES, 0);
	REQUIRE(!a->locked && b->p.hp < b->before && active_presentation == moves[serial_index(669)].presentation);
	fixture(1);
	cast_move(0, 672, FOES);
	REQUIRE(b->stage[5] == -1 && b->p.condition == POISONED);
	fixture(1);
	cast_move(0, 673, FOES);
	REQUIRE(a->laser_focus == 2);
	fixture(1);
	cast_move(0, 675, FOES);
	REQUIRE(b->silence == 2);
	teach(&b->p, 0, serial_index(691));
	REQUIRE(!can_pick(FOES, 0));
	fixture(1);
	unit_at(1)->p.hp = 1;
	cast_move(0, 676, 1);
	REQUIRE(unit_at(1)->p.hp > 1 && active_presentation == moves[serial_index(676)].alternate);
	fixture(1);
	cast_move(0, 677, FOES);
	REQUIRE(b->trap == 1);
	fixture(1);
	cast_move(0, 678, FOES);
	REQUIRE(battle_terrain == 10);
	cast_move(FOES, 660, 0);
	REQUIRE(!fight.hit);
	fixture(1);
	set_type(a, FIRE_TYPE);
	cast_move(0, 682, FOES);
	REQUIRE(!has_type(&a->p, FIRE_TYPE));
	fixture(1);
	a->p.battle_stats[5] = 42;
	b->p.battle_stats[5] = 79;
	cast_move(0, 683, FOES);
	REQUIRE(a->p.battle_stats[5] == 79 && b->p.battle_stats[5] == 42);
	fixture(1);
	a->p.hp = 1;
	b->p.condition = POISONED;
	cast_move(0, 685, FOES);
	REQUIRE(!b->p.condition && a->p.hp > 1);
	fixture(1);
	cast_move(FOES, 670, 0);
	int pp = b->p.pp[0];
	cast_move(0, 689, FOES);
	REQUIRE(b->p.pp[0] == pp - 1);
	fixture(1);
	b->chosen = serial_index(690);
	cast_move(0, 660, FOES);
	REQUIRE(a->p.condition == BURNED);
	fixture(1);
	cast_move(0, 691, FOES);
	REQUIRE(a->stage[2] == -1);
	fixture(1);
	battle_weather = 3;
	cast_move(0, 694, FOES);
	REQUIRE(fight.side[0].aurora == 5);
	cast_move(FOES, 706, 0);
	REQUIRE(!fight.side[0].aurora);
	fixture(1);
	cast_move(0, 704, FOES);
	REQUIRE(!fight.hit);
	fixture(1);
	a->shell_hit = true;
	cast_move(0, 704, FOES);
	REQUIRE(b->p.hp < b->before);
	fixture(1);
	cast_move(0, 705, FOES);
	REQUIRE(a->stage[3] == -2);
	fixture(1);
	cast_move(0, 711, FOES);
	REQUIRE(a->charge);
	fixture(1);
	b->stage[1] = 3;
	b->stage[2] = -1;
	cast_move(0, 712, FOES);
	REQUIRE(a->stage[1] == 3 && b->stage[1] == 0 && b->stage[2] == -1);
	fixture(1);
	cast_move(0, 715, FOES);
	REQUIRE(b->stage[1] == -1 && b->stage[3] == -1);
	fixture(1);
	cast_move(0, 720, FOES);
	REQUIRE(a->p.hp == ceiling_hp(&a->p) / 2);
	fixture(1);
	cast_move(0, 721, FOES);
	REQUIRE(fight.ion);
	fixture(1);
	a->stage[1] = 6;
	cast_move(0, 722, FOES);
	REQUIRE(last_category == 0);
	fixture(1);
	a->stage[3] = 6;
	cast_move(0, 722, FOES);
	REQUIRE(last_category == 1);
}
static void verify_multi(void) {
	REQUIRE(advanced && num_species >= 2 && num_moves == 675 && ruby_terrain);
	if (!problem) {
		rng = 304831;
		exercise_new();
	}
	arena_active = false;
	phase = READY;
	char line[150];
	if (problem) {
		snprintf(line, sizeof line, "Lines %d, %d. Move %d / %d.", problem, additional, bad, now);
	} else {
		snprintf(line, sizeof line, "%d checks passed. %d moves, %d effect IDs. Two scenarios each.", tests_run, catalog, distinct);
	}
	say(problem ? "Move check failed" : "Move checks passed", line, FIELD);
}
extern "C" int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	int r = application_play(upper, lower, 0, -1, -1);
	if (frame == 6) {
		verify_multi();
	}
	return r;
}
