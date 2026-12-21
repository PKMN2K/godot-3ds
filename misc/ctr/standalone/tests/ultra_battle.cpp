/**************************************************************************/
/*  ultra_battle.cpp                                                      */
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

// Private ARM11 checks. Use a Gen 7 standalone project with the full move
// table, one imported Pikanium-compatible species and a held Pikanium item.
static int checks, first_error, last_error, holder, crystal_slot;
static void require_at(bool result, int line) {
	checks++;
	if (!result) {
		if (!first_error) {
			first_error = line;
		}
		last_error = line;
	}
}
#define REQUIRE(expression) require_at((expression), __LINE__)

static Unit *setup_turn(int serial, bool pairs = false) {
	wild_group = pairs ? 1 : 0;
	wild_guest = trainer_id = -1;
	party_index = 0;
	reset_search(true);
	roster.count = 3;
	for (int i = 0; i < 3; i++) {
		roster.team[i] = new_member(holder, 40);
		init_history(i, holder, rng);
		journey.partners[i].held = crystal_slot;
	}
	start_arena(holder, 40, NULL);
	Unit *u = unit_at(0);
	int id = serial_index(serial);
	teach(&u->p, 0, id);
	Item &item = items[crystal_slot - 1];
	item.z_signature = 0;
	item.element = moves[id].type + 1;
	return u;
}
static Unit *exclusive_turn(int serial, int result, int crystal_id, bool pairs = false) {
	Unit *u = setup_turn(serial, pairs);
	Species &s = species[holder];
	s.z_signature = crystal_id;
	s.z_base = serial;
	s.z_result = serial_index(result) + 1;
	Item &item = items[crystal_slot - 1];
	item.element = 0;
	item.z_signature = crystal_id;
	if (crystal_id == 923) {
		REQUIRE(!can_z(0, 0));
		fight.side[0].burst = true;
		fight.side[0].ultra_slot = u->index + 1;
		fight.side[0].ultra_turn = turns_done;
		REQUIRE(!can_z(0, 0));
		turns_done++;
	}
	REQUIRE(can_z(0, 0));
	return u;
}
static void check_eligibility() {
	Unit *u = setup_turn(344, true);
	Item &item = items[crystal_slot - 1];
	item.element = 0;
	item.z_signature = 794;
	REQUIRE(can_z(0, 0));
	Move result = z_action(0, technique(&u->p, 0));
	REQUIRE(result.serial == 658 && result.power == 210 && result.z_attack);
	teach(&u->p, 0, serial_index(85));
	REQUIRE(!can_z(0, 0));
	teach(&u->p, 0, serial_index(344));
	item.z_signature = 803;
	REQUIRE(!can_z(0, 0));
	item.z_signature = 794;
	species[holder].z_signature = 0;
	REQUIRE(!can_z(0, 0));
	species[holder].z_signature = 794;
	fight.mega_slot = 0;
	REQUIRE(!can_z(0, 0));
	fight.mega_slot = -1;
	teach(&unit_at(1)->p, 0, serial_index(344));
	REQUIRE(offer_z(1));
	fight.plan[0].z = true;
	REQUIRE(!offer_z(1));
	fight.plan[0].z = false;
	int pp = u->p.pp[0];
	u->flinch = true;
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(!fight.side[0].spent_z && u->p.pp[0] == pp);
	u->flinch = false;
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(fight.side[0].spent_z && !fight.side[1].spent_z && u->p.pp[0] == pp - 1);
	REQUIRE(!can_z(1, 0) && u->held == crystal_slot);
	u = setup_turn(658);
	REQUIRE(!can_z(0, 0) && !can_pick(0, 0));
	u = setup_turn(98);
	Move normal = z_action(0, technique(&u->p, 0));
	REQUIRE(normal.z_attack && normal.priority == 0 && !normal.contact && normal.power == 100);
	u->p.pp[0] = 0;
	REQUIRE(!can_z(0, 0));
}
static void check_status() {
	Unit *u = setup_turn(150);
	REQUIRE(can_z(0, 0) && technique(&u->p, 0)->z_bonus == 3);
	ask_actor(0);
	arena_commands(KEY_A, -1, -1);
	REQUIRE(menu == MOVES && !fight.request_z);
	arena_commands(KEY_TOUCH, 99, 216);
	REQUIRE(fight.request_z && !fight.side[0].spent_z);
	arena_commands(KEY_Y, -1, -1);
	REQUIRE(!fight.request_z && !fight.side[0].spent_z);
	int pp = u->p.pp[0];
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(u->stage[1] == 3 && u->p.pp[0] == pp - 1 && !can_z(0, 0));
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(u->stage[1] == 3 && u->p.pp[0] == pp - 1);
	u = setup_turn(39);
	unit_at(FOES)->guard = 111;
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(u->stage[1] == 1 && unit_at(FOES)->stage[2] == 0);
	u = setup_turn(182);
	u->stage[1] = -4;
	u->stage[7] = 3;
	queue_action((Choice){ .actor = 0, .kind = STRIKE, .slot = 0, .z = true });
	REQUIRE(fight.order[0].priority == 4);
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(!u->stage[1] && u->stage[7] == 3 && u->guard);
	u = setup_turn(150);
	u->heal_block = 3;
	u->p.hp = 1;
	apply_z_bonus(0, 27);
	REQUIRE(u->p.hp == ceiling_hp(&u->p));
	apply_z_bonus(0, 25);
	apply_z_bonus(0, 29);
	REQUIRE(u->focus == 2 && u->redirect);
	set_type(u, 13);
	u->p.hp = 1;
	apply_z_bonus(0, 30);
	REQUIRE(u->p.hp == ceiling_hp(&u->p) && !u->stage[1]);
	set_type(u, 0);
	apply_z_bonus(0, 30);
	REQUIRE(u->stage[1] == 1);
	u = setup_turn(262);
	roster.team[1].hp = 1;
	roster.team[1].condition = BURNED;
	roster.team[1].pp[0] = 1;
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(!u->p.hp && fight.heal_wish[0] == 28);
	REQUIRE(unit_at(FOES)->stage[1] == -2 && unit_at(FOES)->stage[3] == -2);
	switch_to(0, 1, false);
	REQUIRE(u->p.hp == ceiling_hp(&u->p) && u->p.condition == BURNED && u->p.pp[0] == 1 && !fight.heal_wish[0]);
}
static void check_more_turns() {
	Unit *u = setup_turn(105);
	u->p.hp = 1;
	u->heal_block = 3;
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(u->p.hp == 1 + ceiling_hp(&u->p) / 2 && u->heal_block == 3);
	u = setup_turn(712);
	Unit *v = unit_at(FOES);
	v->stage[1] = 4;
	v->stage[2] = -2;
	v->stage[7] = 3;
	v->sub = 10;
	u->stage[1] = 4;
	u->stage[6] = 3; // Match the target's evasion so this is a guaranteed hit.
	int hp = v->p.hp;
	use_attack(0, 0, FOES, 0);
	REQUIRE(v->p.hp < hp && v->sub == 10 && !v->stage[1] && !v->stage[7]);
	REQUIRE(u->stage[1] == 6 && u->stage[7] == 3 && v->stage[2] == -2);

	u = setup_turn(84);
	v = unit_at(FOES);
	set_type(v, 2);
	int typed_hp = v->p.hp;
	int typed_pp = u->p.pp[0];
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(v->p.hp < typed_hp && fight.side[0].spent_z && u->p.pp[0] == typed_pp - 1);
	u = setup_turn(267);
	battle_terrain = 7;
	v = unit_at(FOES);
	set_type(v, 2);
	typed_hp = v->p.hp;
	typed_pp = u->p.pp[0];
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(v->p.hp < typed_hp && fight.side[0].spent_z && u->p.pp[0] == typed_pp - 1);
	u = setup_turn(150);
	for (int id = 0; id < num_moves; id++) {
		const Move *m = moves + id;
		if (m->z_bonus >= 0) {
			teach(&u->p, 0, id);
			items[crystal_slot - 1].element = m->type + 1;
			REQUIRE(can_z(0, 0));
			Move powered = z_action(0, m);
			REQUIRE(powered.z_status && !powered.z_attack && powered.aim == m->aim && powered.priority == m->priority && powered.accuracy == m->accuracy && powered.z_bonus == m->z_bonus);
		}
	}
	// Exercise each result on a custom holder with a Water-type target.
	static const int combinations[][3] = {
		{ 794, 344, 658 }, { 798, 662, 695 }, { 799, 663, 696 }, { 800, 664, 697 },
		{ 801, 717, 698 }, { 802, 712, 699 }, { 803, 85, 700 }, { 804, 416, 701 },
		{ 805, 387, 702 }, { 806, 94, 703 }, { 836, 85, 719 }, { 921, 713, 724 },
		{ 922, 714, 725 }, { 923, 722, 723 }, { 924, 583, 726 }, { 925, 444, 727 }, { 926, 691, 728 }
	};
	for (const auto &pair : combinations) {
		u = exclusive_turn(pair[1], pair[2], pair[0]);
		v = unit_at(FOES);
		set_type(v, 2);
		hp = v->p.hp;
		int pp = u->p.pp[0];
		Move result = z_action(0, technique(&u->p, 0));
		REQUIRE(result.serial == pair[2]);
		use_attack(0, 0, FOES, 0, true);
		REQUIRE(fight.side[0].spent_z && u->p.pp[0] == pp - 1);
		REQUIRE(pair[2] == 702 ? u->stage[3] == 2 : v->p.hp < hp);
	}
}
static void check_results() {
	Unit *u = exclusive_turn(387, 702, 805);
	use_attack(0, 0, FOES, 0, true);
	for (int k = 1; k <= 5; k++) {
		REQUIRE(u->stage[k] == 2);
	}
	for (int guard = 0; guard < 2; guard++) {
		exclusive_turn(717, 698, 801);
		Unit *v = unit_at(FOES);
		v->p.hp = 101;
		v->guard = guard ? 111 : 0;
		use_attack(0, 0, FOES, 0, true);
		REQUIRE(v->p.hp == (guard ? 83 : 26));
	}
	u = exclusive_turn(691, 728, 926, true);
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(fight.hit & (1 << FOES));
	REQUIRE(fight.hit & (1 << (FOES + 1)));
	for (int k = 1; k <= 5; k++) {
		REQUIRE(u->stage[k] == 1);
	}
	exclusive_turn(94, 703, 806);
	use_attack(0, 0, FOES, 0, true);
	REQUIRE(battle_terrain == 10);
}
static void verify_z() {
	holder = -1;
	for (int k = 0; k < num_species; k++) {
		if (species[k].z_signature == 794) {
			holder = k;
		}
	}
	for (int k = 0; k < num_items; k++) {
		if (items[k].z_signature == 794) {
			crystal_slot = k + 1;
		}
	}
	REQUIRE(advanced && ultra_rules && holder >= 0 && crystal_slot);
	int status = 0, signatures = 0;
	for (int k = 1; k <= 728; k++) {
		int id = serial_index(k);
		REQUIRE(id >= 0);
		if (id >= 0) {
			status += moves[id].z_bonus >= 0;
			signatures += UltraRules::exclusive(moves[id].serial);
		}
	}
	REQUIRE(status == 239 && signatures == 17);
	if (!first_error) {
		rng = 304831;
		check_eligibility();
		check_status();
		check_results();
		check_more_turns();
	}
	arena_active = false;
	phase = READY;
	char line[120];
	if (first_error) {
		snprintf(line, sizeof line, "Lines %d to %d. Total checks %d.", first_error, last_error, checks);
	} else {
		snprintf(line, sizeof line, "%d checks. %d status profiles and %d signature results.", checks, status, signatures);
	}
	say(first_error ? "Z checks failed" : "Z checks passed", line, FIELD);
}
extern "C" int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	int r = application_play(upper, lower, 0, -1, -1);
	if (frame == 6) {
		verify_z();
	}
	return r;
}
