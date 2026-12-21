/**************************************************************************/
/*  sun_checks.cpp                                                        */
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

// ARM11 integration driver. Supply a Gen 7 project with the complete move table,
// two species, a burst link, its signature crystal, a memory and an orb.
using namespace UltraRules;
static int total, failed, errors[6], holder, guest, crystal_id, memory_slot, orb_index = -1;
static int presets[Neuroforce + 1];
static void check(bool ok, int line) {
	total++;
	if (!ok) {
		errors[min2(failed++, 5)] = line;
	}
}
#define EXPECT(expr) check((expr), __LINE__)

static void give(int i, int trait) {
	unit_at(i)->p.changed_ability = trait ? presets[trait] : -1;
}
static void setup(bool pair = false) {
	roster.count = 3;
	for (int i = 0; i < 3; i++) {
		roster.team[i] = new_member(holder, 40);
		init_history(i, holder, rng);
		journey.partners[i].held = crystal_id;
	}
	party_index = 0;
	wild_group = pair ? 1 : 0;
	wild_guest = trainer_id = -1;
	reset_search(true);
	start_arena(guest, 40, NULL);
	ask_actor(0);
	battle_terrain = battle_weather = 0;
	for (int i = 0; i < LANES; i++) {
		if (alive(i)) {
			give(i, 0);
		}
	}
}
static void check_burst() {
	setup(true);
	Unit *a = unit_at(0);
	teach(&a->p, 0, serial_index(722));
	EXPECT(!can_z(0, 0) && can_burst(0));
	a->held = 0;
	EXPECT(!can_burst(0));
	a->held = crystal_id;
	arena_commands(KEY_A, -1, -1);
	arena_commands(KEY_TOUCH, 99, 216);
	EXPECT(fight.request_burst && !fight.request_z);
	plan_command(STRIKE, 0, FOES);
	EXPECT(fight.plan[0].burst && !can_burst(1));
	int pp = a->p.pp[0];
	plan_command(PASS, 0, 0);
	EXPECT(phase == BURST_BEAT && fight.side[0].burst && !fight.side[0].spent_z);
	EXPECT(a->p.id == species[holder].ultra_form - 1 && a->p.pp[0] == pp && !can_z(0, 0));
	turns_done++;
	EXPECT(can_z(0, 0) && !can_burst(0) && !fight.side[0].mega);
	switch_to(0, 2, false);
	EXPECT(unit_at(0)->p.id == holder && !can_burst(0));
	switch_to(0, 0, false);
	EXPECT(unit_at(0)->p.id == species[holder].ultra_form - 1 && can_z(0, 0));
	a->flinch = true;
	use_attack(0, 0, FOES, 0, true);
	EXPECT(!fight.z_film && !fight.side[0].spent_z && a->p.pp[0] == pp);
	a->flinch = false;
	use_attack(0, 0, FOES, 0, true);
	EXPECT(fight.z_film && fight.z_kind == 1 && fight.z_serial == 723 && fight.z_target == FOES && fight.z_name == moves[serial_index(723)].name);
	EXPECT(fight.side[0].spent_z && a->p.pp[0] == pp - 1);
	arena_snapshot();
	EXPECT(!fight.z_film && !can_z(0, 0));
	a->p.hp = 0;
	sun_faint(0);
	EXPECT(a->p.id == holder && !fight.side[0].ultra_slot && fight.side[0].burst);
	a->p.hp = 1;
	EXPECT(!can_burst(0));
	setup();
	Item original = items[crystal_id - 1];
	Item &item = items[crystal_id - 1];
	item.z_signature = 0;
	item.element = 1;
	teach(&a->p, 0, serial_index(150));
	int bonus = moves[serial_index(150)].z_bonus;
	moves[serial_index(150)].z_bonus = 3;
	use_attack(0, 0, 0, 0, true);
	EXPECT(fight.z_film && fight.z_kind == 2 && a->stage[1] == 3);
	moves[serial_index(150)].z_bonus = bonus;
	setup();
	item.element = 4;
	teach(&a->p, 0, serial_index(85));
	pp = a->p.pp[0];
	fight.order[0] = (Choice){ .actor = 0, .kind = STRIKE, .slot = 0, .target = FOES, .z = true };
	fight.current = 0;
	fight.total = 1;
	arena_next();
	EXPECT(fight.z_film && !fight.z_kind && phase == AFTER_MOVE && beat_length > 2500);
	arena_commands(KEY_TOUCH, 100, 200);
	EXPECT(!fight.z_film && a->p.pp[0] == pp - 1);
	items[crystal_id - 1] = original;
}
static void check_calls() {
	setup(true);
	EXPECT(!sos_call());
	setup();
	Unit *b = unit_at(FOES);
	int rate = species[guest].call_rate;
	species[guest].call_rate = 0;
	EXPECT(!sos_call());
	species[guest].call_rate = 100;
	b->p.condition = PARALYZED;
	EXPECT(!sos_call());
	b->p.condition = 0;
	b->vanished = true;
	EXPECT(!sos_call());
	b->vanished = false;
	EXPECT(sos_call() && phase == NEXT_SEND && living(1) == 2 && sos_rewards && fight.sos_chain == 1);
	EXPECT(!sos_call());
	Species effort = {};
	effort.yield[1] = 2;
	train(&unit_at(0)->p, &effort);
	EXPECT(unit_at(0)->p.training.ev[1] == 4);
	unit_at(FOES + 1)->p.hp = 0;
	fight.dead |= 1 << (FOES + 1);
	EXPECT(!sos_call());
	game.stock[orb_index] = 2;
	fight.order[0] = (Choice){ .actor = 0, .kind = MEDICATE, .slot = orb_index };
	fight.total = 1;
	arena_next();
	EXPECT(fight.orb && game.stock[orb_index] == 1);
	fight.current = 0;
	unit_at(0)->done = false;
	arena_next();
	EXPECT(game.stock[orb_index] == 1);
	fight.sos_chain = 29;
	EXPECT(sos_call() && fight.sos_chain == 30 && !(fight.dead & (1 << (FOES + 1))));
	int perfect = 0;
	for (int n : unit_at(FOES + 1)->p.training.iv) {
		perfect += n == 31;
	}
	EXPECT(perfect >= 4 && living(1) == 2);
	fight.sos_chain = 255;
	b->p.hp = 0;
	unit_at(FOES + 1)->base = guest;
	EXPECT(sos_call() && fight.sos_chain == 255 && alive(FOES));
	int rare = species[guest].sos_rare;
	species[guest].sos_rare = holder + 1;
	species[guest].sos_mode = 1;
	setup();
	b->p.condition = FROZEN;
	EXPECT(sos_call() && fight.called_slots == 1);
	unit_at(FOES + 1)->p.hp = 0;
	EXPECT(!sos_call());
	b->p.hp = ceiling_hp(&b->p) / 2;
	EXPECT(sos_call() && fight.called_slots == 3 && unit_at(FOES + 1)->base == holder);
	unit_at(FOES + 1)->p.hp = 0;
	EXPECT(!sos_call());
	setup();
	b->p.hp = 1;
	EXPECT(sos_call() && fight.called_slots == 2);
	unit_at(FOES + 1)->p.hp = 0;
	EXPECT(sos_call() && fight.called_slots == 3);
	species[guest].sos_mode = 2;
	setup();
	b->p.condition = SLEEPING;
	EXPECT(sos_call());
	unit_at(FOES + 1)->p.hp = 0;
	EXPECT(sos_call());
	b->p.hp = 0;
	EXPECT(!sos_call());
	species[guest].sos_mode = 0;
	species[guest].sos_rare = rare;
	species[guest].call_rate = rate;
	setup();
	EXPECT(!sos_rewards && !fight.orb && !fight.sos_chain);
}
static void check_attacks() {
	setup(true);
	Unit *a = unit_at(0), *b = unit_at(FOES);
	Move m = {};
	m.serial = 33;
	m.contact = true;
	m.power = 50;
	give(0, Galvanize);
	sun_move(a, m);
	EXPECT(m.type == 3 && m.power == 60);
	give(0, LongReach);
	sun_move(a, m);
	EXPECT(!m.contact);
	give(0, LiquidVoice);
	m.flags = 0x100;
	sun_move(a, m);
	EXPECT(m.type == 2);
	give(0, Triage);
	m.serial = 105;
	sun_move(a, m);
	EXPECT(m.priority == 3);
	give(FOES + 1, QueenlyMajesty);
	EXPECT(priority_guard(0, FOES, m));
	give(FOES + 1, Dazzling);
	EXPECT(!can_connect(0, FOES, 0, &m));
	m.priority = 0;
	EXPECT(!priority_guard(0, FOES, m));
	give(0, WaterBubble);
	EXPECT(sun_damage(0, FOES, m, 4, 100, false) == 200 && !set_status(&a->p, BURNED));
	give(FOES, WaterBubble);
	m.type = 1;
	EXPECT(sun_damage(0, FOES, m, 4, 100, false) == 50 && sun_damage(0, FOES, m, 4, 100, true) == 100);
	give(FOES, Fluffy);
	EXPECT(sun_damage(0, FOES, m, 4, 100, false) == 200);
	m.contact = true;
	EXPECT(sun_damage(0, FOES, m, 4, 100, false) == 100);
	m.type = 16;
	EXPECT(sun_damage(0, FOES, m, 4, 100, false) == 50);
	give(0, Steelworker);
	give(FOES, 0);
	EXPECT(sun_damage(0, FOES, m, 4, 100, false) == 150);
	give(0, Stakeout);
	b->switched = true;
	EXPECT(sun_damage(0, FOES, m, 4, 100, false) == 200);
	b->switched = false;
	give(1, Battery);
	m.category = 1;
	EXPECT(sun_damage(0, FOES, m, 4, 100, false) == 130);
	m.category = 0;
	give(FOES, ShadowShield);
	EXPECT(sun_damage(0, FOES, m, 4, 100, true) == 50);
	b->p.hp--;
	EXPECT(sun_damage(0, FOES, m, 4, 100, true) == 100);
	give(FOES, PrismArmor);
	EXPECT(sun_damage(0, FOES, m, 8, 100, true) == 75);
	give(0, Neuroforce);
	give(FOES, 0);
	EXPECT(sun_damage(0, FOES, m, 8, 100, false) == 125);
	give(FOES, Stamina);
	sun_hit(0, FOES, m, b->p.hp + 1, 1, 8);
	EXPECT(b->stage[2] == 1 && b->hit_effective);
	m.type = 2;
	give(FOES, WaterCompaction);
	sun_hit(0, FOES, m, b->p.hp + 1, 1, 4);
	EXPECT(b->stage[2] == 3);
	give(FOES, TanglingHair);
	sun_hit(0, FOES, m, b->p.hp + 1, 1, 4);
	EXPECT(a->stage[5] == -1);
	give(0, FullMetalBody);
	sun_hit(0, FOES, m, b->p.hp + 1, 1, 4);
	EXPECT(a->stage[5] == -1);
	give(FOES, InnardsOut);
	give(0, BeastBoost);
	a->p.battle_stats[4] = 500;
	b->p.hp = 0;
	int hp = a->p.hp;
	sun_hit(0, FOES, m, 8, 8, 4);
	EXPECT(a->stage[4] == 1 && a->p.hp == hp - 8);
	give(0, SoulHeart);
	give(FOES + 1, Receiver);
	sun_faint(FOES);
	EXPECT(a->stage[3] == 1 && sun_trait(&unit_at(FOES + 1)->p) == InnardsOut);
	give(FOES + 1, PowerOfAlchemy);
	give(FOES, Stamina);
	sun_faint(FOES);
	EXPECT(sun_trait(&unit_at(FOES + 1)->p) == Stamina);
}
static void check_triggers() {
	setup(true);
	Unit *a = unit_at(0), *b = unit_at(FOES);
	int speed0 = agent_speed(0);
	give(0, SlushRush);
	battle_weather = 3;
	EXPECT(agent_speed(0) == 2 * speed0);
	battle_weather = 0;
	int terrain[] = { 7, 10, 9, 8 };
	for (int v = 0; v < 4; v++) {
		give(0, ElectricSurge + v);
		sun_entry(0);
		EXPECT(battle_terrain == terrain[v] && terrain_left == 5);
	}
	give(0, SurgeSurfer);
	battle_terrain = 7;
	EXPECT(agent_speed(0) == 2 * speed0);
	battle_terrain = 0;
	give(0, RksSystem);
	a->held = memory_slot;
	sun_entry(0);
	EXPECT(type_at(&a->p, 0) == items[memory_slot - 1].element - 1 && protected_item(a));
	give(0, Comatose);
	EXPECT(asleep(&a->p) && !set_status(&a->p, POISONED) && !prevented(a, 97));
	give(0, Corrosion);
	set_type(b, 16);
	EXPECT(!set_status(&b->p, BAD_POISON));
	Move toxic = {};
	toxic.category = 2;
	toxic.condition = POISONED;
	toxic.chance = 100;
	apply_secondary(0, FOES, 0, &toxic, 0);
	EXPECT(b->p.condition == POISONED);
	give(0, Merciless);
	a->chosen = serial_index(33);
	detail_line[0] = 0;
	one_hit(0, FOES, moves[a->chosen], 0, 0, false, 0);
	EXPECT(strstr(detail_line, "Critical") != NULL);
	setup();
	give(FOES, Disguise);
	teach(&a->p, 0, serial_index(33));
	int hp = b->p.hp;
	use_attack(0, 0, FOES, 0, false);
	EXPECT(b->disguise_broken && b->p.hp == hp && move_hits == 1);
	use_attack(0, 0, FOES, 0, false);
	EXPECT(b->p.hp < hp);
	give(0, Disguise);
	EXPECT(shatter_disguise(a));
	switch_to(0, 1, false);
	EXPECT(!a->disguise_broken);
	switch_to(0, 0, false);
	EXPECT(a->disguise_broken && !shatter_disguise(a));
	give(FOES, Stamina);
	b->done = true;
	apply_secondary(0, FOES, 401, &moves[serial_index(687)], 0);
	EXPECT(!sun_trait(&b->p));
	give(FOES, Comatose);
	apply_secondary(0, FOES, 401, &moves[serial_index(687)], 0);
	EXPECT(sun_trait(&b->p) == Comatose);
	give(FOES, Berserk);
	b->p.hp = ceiling_hp(&b->p) / 2 + 1;
	a->p.battle_stats[1] = 10;
	teach(&a->p, 0, serial_index(33));
	use_attack(0, 0, FOES, 0, false);
	EXPECT(b->stage[3] == 1 && b->p.hp);
	for (int trait = WimpOut; trait <= EmergencyExit; trait++) {
		give(0, trait);
		a->p.hp = ceiling_hp(&a->p) / 2;
		threshold_response(a, a->p.hp + 1);
		resolve_exits();
		EXPECT(fight.switch_after == 0);
		fight.switch_after = -1;
		threshold_response(a, a->p.hp);
		EXPECT(!a->exit_pending);
	}
	setup(true);
	give(1, Dancer);
	int pp = unit_at(1)->p.pp[0];
	teach(&a->p, 0, serial_index(14));
	use_attack(0, 0, 0, 0, false);
	EXPECT(unit_at(1)->stage[1] == 2 && a->stage[1] == 2 && unit_at(1)->p.pp[0] == pp);
}
static void check_forms() {
	Species &s = species[holder];
	int original = s.ability_form;
	s.ability_form = species[holder].ultra_form;
	setup(true);
	Unit *a = unit_at(0);
	give(0, Schooling);
	health_form(0, true);
	EXPECT(a->alt_form);
	a->p.hp = ceiling_hp(&a->p) / 4;
	health_form(0, false);
	EXPECT(!a->alt_form);
	give(0, ShieldsDown);
	EXPECT(!set_status(&a->p, POISONED));
	health_form(0, false);
	EXPECT(a->alt_form && set_status(&a->p, POISONED));
	setup(true);
	give(0, PowerConstruct);
	a->p.hp = ceiling_hp(&a->p) / 2;
	health_form(0, false);
	EXPECT(a->alt_form && fight.side[0].persistent_form);
	int base_ability = species[holder].abilities[0], alt_hp = species[s.ability_form - 1].hp;
	species[holder].abilities[0] = presets[PowerConstruct] - 1;
	species[a->p.id].hp = min2(255, s.hp + 90);
	a->p.hp = ceiling_hp(&a->p) - 3;
	int high_hp = a->p.hp;
	switch_to(0, 2, false);
	switch_to(0, 0, false);
	EXPECT(a->alt_form && a->p.hp == high_hp);
	a->p.hp = 2;
	switch_to(0, 2, false);
	switch_to(0, 0, false);
	EXPECT(a->alt_form && a->p.hp == 2);
	species[s.ability_form - 1].hp = alt_hp;
	species[holder].abilities[0] = base_ability;
	setup(true);
	give(0, BattleBond);
	unit_at(FOES)->p.hp = 0;
	Move m = moves[serial_index(594)];
	sun_hit(0, FOES, m, 1, 1, 4);
	sun_move(a, m);
	EXPECT(a->alt_form && m.power == 20 && hit_total(0, &m, m.routine) == 3);
	s.ability_form = original;
}
static void run_sun_checks() {
	EXPECT(ultra_rules && num_species >= 2 && serial_index(728) >= 0);
	for (int i = 0; i < num_species; i++) {
		if (species[i].ultra_form) {
			holder = i;
		}
		if (species[i].call_rate) {
			guest = i;
		}
	}
	for (int i = 0; i < num_items; i++) {
		if (crystal(i + 1) && items[i].z_signature == 923) {
			crystal_id = i + 1;
		}
		if (items[i].effect == ADRENALINE) {
			orb_index = i;
		}
		if (items[i].effect == HOLD && items[i].param == MEMORY_DISC) {
			memory_slot = i + 1;
		}
	}
	EXPECT(species[holder].ultra_form && species[guest].call_rate && holder != guest);
	EXPECT(crystal_id && orb_index >= 0 && memory_slot);
	for (int i = 0; i < num_abilities; i++) {
		if (abilities[i].sun) {
			presets[abilities[i].sun] = i + 1;
		}
	}
	for (int k = Stamina; k <= Neuroforce; k++) {
		EXPECT(presets[k] > 0);
	}
	if (!failed) {
		check_burst();
		check_calls();
		check_attacks();
		check_triggers();
		check_forms();
	}
	char line[132];
	if (failed) {
		snprintf(line, sizeof line, "%d of %d failed. %d %d %d %d %d %d", failed, total, errors[0], errors[1], errors[2], errors[3], errors[4], errors[5]);
	} else {
		snprintf(line, sizeof line, "%d checks passed. Ultra Burst, SOS, 42 abilities and Z-Moves.", total);
	}
	arena_active = false;
	phase = READY;
	say(failed ? "Battle checks failed" : "Battle checks passed", line, FIELD);
}
extern "C" int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	int r = application_play(upper, lower, 0, -1, -1);
	if (frame == 6) {
		run_sun_checks();
	}
	return r;
}
