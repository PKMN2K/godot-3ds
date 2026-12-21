/**************************************************************************/
/*  arena.h                                                               */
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

#ifndef ARENA_H
#define ARENA_H

// The active positions are independent of party order. Commands refer to a
// position so switching redirects a queued attack to the incoming partner.
enum { LANES = 7,
	FOES = 2,
	TRANSFORM_BEAT = 40,
	AFTER_MOVE,
	AFTER_ROUND,
	NEXT_SEND,
	SOS_BEAT,
	BURST_BEAT };
enum { SELECT_ONE,
	SELF_OR_ALLY,
	ALLY_ONLY,
	ONE_FOE,
	ALL_OTHER,
	ALL_FOES,
	WHOLE_TEAM,
	SELF_ONLY,
	EVERYONE,
	RANDOM_FOE,
	WHOLE_FIELD,
	FOE_FIELD,
	OWN_FIELD,
	REACTIVE };
enum { STRIKE,
	CHANGE,
	MEDICATE,
	CAPSULE_USE,
	RUN_AWAY,
	PASS };
typedef struct {
	int actor, kind, slot, target, priority, speed, tie;
	bool mega, z, burst;
} Choice;
typedef struct {
	Partner p;
	int index, base, held, spent, gender, age, stage[8], before;
	ActivationLimits limits;
	int focus_pos, last, chosen, used, last_hit, source, received, physical, last_type, streak, guard, guard_streak, charge, charging, locked, lock_aim, turns;
	int sleep_next, confusion, perish, heal_block, encore, encore_id, disabled, disable_id, taunt, bind, embargo, levitate, telekinesis, sub, focus, stock, seed, curse, attracted, trap;
	int delayed, wish, heal, damage_later, rollout, bide, taken, rampage, uproar, charge_boost;
	int old_move, old_pp, temporary, weight, carrier;
	bool done, flinch, helping, endure, destiny, grudge, root, ring, nightmare, torment, imprison, identified, grounded, minimized, curled, consumed, transformed, rage, magic_coat, snatch, powder, electrified, roost, redirect, vanished;
	int laser_focus, throat_chop;
	bool switched, hit_effective, disguise_broken, alt_form, exit_pending;
	Partner original;
} Unit;
typedef struct {
	int spikes, toxic, web, rock, reflect, screen, veil, mist, tailwind, lucky, swamp, sea, rainbow, retaliate, pledge;
	bool mega, wide, quick, crafty, mat, happy, spent_z, burst;
	int ultra_slot, ultra_turn;
	unsigned disguise, persistent_form;
	int aurora;
} TeamSide;
typedef struct {
	Unit u[LANES];
	TeamSide side[2];
	Choice order[LANES], plan[2];
	int players, foes, next, owner, actor, hit, mega_slot, mega_form, mega_enemy, total, current, dead, replace, swap, selected_move, targets[6], count;
	int trick, gravity, magic, wonder, water, mud, lock, echo, last, bonus, heal_wish[LANES], round, switch_after;
	Partner bench[6];
	int bench_held[6], bench_gender[6], initial_held[6], extra_hp[6];
	unsigned sent, used_bag;
	int last_damage_type[LANES];
	ActivationLimits memory[6];
	bool offered, horde, ion, requested, post, retreat, has_damage, echoed, request_z;
	bool request_burst, sos_battle, orb, sos_checked, call_failed, dancing;
	int sos_chain, sos_mode, called_slots, last_call, z_actor, z_target, z_type, z_serial, z_kind;
	bool z_film;
	Text z_name;
} Arena;
static Arena fight;
static Unit *unit_at(int pos) {
	return fight.u + pos;
}
static int team_of(int pos) {
	return pos >= FOES;
}
static int start_of(int side) {
	return side ? FOES : 0;
}
static int end_of(int side) {
	return side ? FOES + fight.foes : fight.players;
}
static bool alive(int i) {
	return i >= 0 && i < LANES && fight.u[i].p.hp > 0;
}
static int living(int side) {
	int n = 0;
	for (int i = start_of(side); i < end_of(side); i++) {
		n += alive(i);
	}
	return n;
}
static int choose_live(int side, bool random) {
	int pick = -1, n = 0;
	for (int i = start_of(side); i < end_of(side); i++) {
		if (alive(i)) {
			if (!random) {
				return i;
			}
			if (!roll(++n)) {
				pick = i;
			}
		}
	}
	return pick;
}
static int mate(int pos) {
	for (int i = start_of(team_of(pos)); i < end_of(team_of(pos)); i++) {
		if (i != pos && alive(i)) {
			return i;
		}
	}
	return -1;
}
static bool active_partner(int index) {
	for (int k = 0; k < fight.players; k++) {
		if (fight.u[k].index == index) {
			return true;
		}
	}
	return false;
}
static int reserve(int avoid) {
	for (int i = 0; i < team_size(); i++) {
		if (i != avoid && !active_partner(i) && roster.team[i].hp) {
			return i;
		}
	}
	return -1;
}
static int agent_speed(int pos) {
	Unit *a = unit_at(pos);
	int trait = sun_trait(&a->p);
	int mult = (trait == UltraRules::SurgeSurfer && battle_terrain == 7) || (trait == UltraRules::SlushRush && battle_weather == 3) ? 2 : 1;
	return stat_value(&a->p, 5, a->stage[5]) * mult * (fight.side[team_of(pos)].tailwind ? 2 : 1) / (fight.side[team_of(pos)].swamp ? 4 : 1);
}
static void focus_pair(int a, int b) {
	swap_defenses = fight.wonder;
	int pair[] = { a, b };
	for (int k = 0; k < 2; k++) {
		Unit *u = unit_at(pair[k]);
		duo[k] = &u->p;
		gear[k] = &u->held;
		no_items[k] = fight.magic || u->embargo;
		memcpy(stages[k], u->stage, sizeof u->stage);
	}
	party_limits[0] = unit_at(a)->limits;
	rival_limits = unit_at(b)->limits;
}
static void release_pair(int a, int b) {
	for (int k = 0; k < 2; k++) {
		Unit *u = unit_at(k ? b : a);
		if (!k || a != b) {
			memcpy(u->stage, stages[k], sizeof u->stage);
			u->limits = k ? rival_limits : party_limits[0];
		}
		swap_defenses = false;
		duo[k] = NULL;
		gear[k] = NULL;
	}
}
static void sun_entry(int pos);
static void arena_event(int pos, int event) {
	int other = choose_live(!team_of(pos), false);
	if (other < 0 || !alive(pos)) {
		return;
	}
	if (event == AE_ENTER && ultra_rules) {
		sun_entry(pos);
	}
	focus_pair(pos, other);
	trigger_ability(0, event);
	release_pair(pos, other);
}
static int item_kind(const Unit *u) {
	return !u->held || u->embargo || fight.magic || items[u->held - 1].effect != HOLD ? 0 : items[u->held - 1].param;
}
static void save_unit(int pos) {
	Unit *u = unit_at(pos);
	if (u->index < 0 || team_of(pos)) {
		return;
	}
	Partner *p = &roster.team[u->index];
	p->hp = min2(ceiling_hp(p), u->p.hp);
	// Power Construct may exceed the base species HP while in battle.
	fight.extra_hp[u->index] = u->alt_form && sun_trait(&u->p) == UltraRules::PowerConstruct ? u->p.hp - p->hp : 0;
	p->condition = u->p.condition;
	p->turns = u->p.turns;
	if (!u->transformed) {
		for (int k = 0; k < 4; k++) {
			if (k + 1 != u->temporary) {
				p->training.known[k] = u->p.training.known[k];
				p->pp[k] = u->p.pp[k];
			} else {
				p->pp[k] = u->old_pp;
			}
		}
	} else {
		memcpy(p->pp, u->original.pp, sizeof p->pp);
	}
	journey.partners[u->index].held = u->held;
	fight.memory[u->index] = u->limits;
}
static void save_team(void) {
	for (int i = 0; i < fight.players; i++) {
		save_unit(i);
	}
}
static void update_team(void) {
	for (int i = 0; i < fight.players; i++) {
		Unit *u = unit_at(i);
		if (u->index < 0) {
			continue;
		}
		Partner *p = roster.team + u->index;
		u->p.hp = p->hp ? p->hp + fight.extra_hp[u->index] : 0;
		u->p.condition = p->condition;
		u->p.turns = p->turns;
		u->p.level = p->level;
		u->p.xp = p->xp;
		if (!u->transformed) {
			memcpy(u->p.training.ev, p->training.ev, 6);
			for (int j = 0; j < 4; j++) {
				if (j + 1 != u->temporary) {
					u->p.training.known[j] = p->training.known[j];
					u->p.pp[j] = p->pp[j];
				}
			}
		}
	}
}
static void field_unit(int i, Partner p, int index, int held) {
	Unit *u = unit_at(i);
	fight.last_damage_type[i] = -1;
	*u = (Unit){ .p = p, .index = index, .base = p.id, .held = held, .before = p.hp, .last = -1, .chosen = -1, .last_hit = -1, .source = -1, .last_type = -1, .seed = -1, .attracted = -1, .weight = species[p.id].weight, .carrier = -1, .original = p };
	if (!team_of(i)) {
		participants |= 1 << index;
		u->gender = journey.partners[index].gender;
		u->limits = fight.memory[index];
		u->limits.used[AL_ENTRY] = 0;
		if (fight.mega_slot == index) {
			u->p.base_hp = species[u->base].hp;
			u->weight = species[fight.mega_form].weight;
			u->p.id = fight.mega_form;
			u->p.slot = 0;
		}
	}
}
static int opponent_reserve(void) {
	if (trainer_id < 0) {
		return -1;
	}
	int returning = -1;
	for (int j = 0; j < trainers[trainer_id].n; j++) {
		if (fight.bench[j].hp) {
			if (!(fight.sent & (1u << j))) {
				return j;
			}
			if (returning < 0) {
				returning = j;
			}
		}
	}
	return returning;
}
static void deploy_index(int i, int index) {
	Unit *u = unit_at(i);
	int delayed = u->delayed, amount = u->damage_later, wish = u->wish, heal = u->heal;
	if (alive(i)) {
		arena_event(i, AE_LEAVE);
		Partner p = u->transformed ? u->original : u->p;
		p.id = u->base;
		p.slot = u->original.slot;
		p.hp = u->p.hp;
		p.condition = u->p.condition;
		p.turns = p.condition == BAD_POISON ? 0 : u->p.turns;
		p.base_hp = p.changed_ability = 0;
		memset(p.type_override, 0, sizeof p.type_override);
		memset(p.battle_stats, 0, sizeof p.battle_stats);
		if (u->temporary) {
			p.training.known[u->temporary - 1] = u->old_move;
			p.pp[u->temporary - 1] = u->old_pp;
		}
		fight.bench[u->index] = p;
		fight.bench_held[u->index] = u->held;
		fight.bench_gender[u->index] = u->gender;
	}
	if (!(fight.sent & (1u << index))) {
		fight.sent |= 1u << index;
		fight.next++;
	}
	bool replaced_live = alive(i);
	field_unit(i, fight.bench[index], index, fight.bench_held[index]);
	u->switched = replaced_live;
	u->gender = fight.bench_gender[index];
	fight.bench[index].hp = 0;
	if (fight.mega_enemy == index) {
		u->p.base_hp = species[u->base].hp;
		u->p.id = species[u->base].mega - 1;
		u->p.slot = 0;
		u->weight = species[u->p.id].weight;
	}
	u->delayed = delayed;
	u->damage_later = amount;
	u->wish = wish;
	u->heal = heal;
	if (fight.heal_wish[i]) {
		if (fight.heal_wish[i] == 270) {
			restore_partner(&u->p);
		} else if (fight.heal_wish[i] == 28) {
			u->p.hp = ceiling_hp(&u->p);
		} else {
			u->p.condition = u->p.turns = 0;
			u->p.hp = ceiling_hp(&u->p);
		}
		fight.heal_wish[i] = 0;
	}
	sight(u->base);
}
static void deploy_foe(int i) {
	int index = opponent_reserve();
	if (index >= 0) {
		deploy_index(i, index);
	}
}
static bool crystal(int held);
static bool can_mega(int i) {
	if (!alive(i) || fight.side[team_of(i)].mega || fight.side[team_of(i)].ultra_slot == unit_at(i)->index + 1) {
		return false;
	}
	Unit *u = unit_at(i);
	Species *s = species + u->base;
	if (crystal(u->held) || u->transformed || !s->mega || (s->stone && s->stone != u->held) || (s->mega_move && !knows(&u->p, s->mega_move - 1))) {
		return false;
	}
	if (team_of(i)) {
		return trainer_id >= 0;
	}
	return (!s->key_stone || game.stock[s->key_stone - 1]) && (!i || !fight.plan[0].mega);
}
static void transform_mega(int i) {
	Unit *u = unit_at(i);
	fight.side[team_of(i)].mega = true;
	u->p.base_hp = species[u->base].hp;
	u->p.id = species[u->base].mega - 1;
	u->p.slot = 0;
	u->p.changed_ability = 0;
	u->weight = species[u->p.id].weight;
	memset(u->p.type_override, 0, sizeof u->p.type_override);
	if (!team_of(i)) {
		fight.mega_slot = u->index;
		fight.mega_form = u->p.id;
	} else {
		fight.mega_enemy = u->index;
	}
	sight(u->p.id);
	fight.actor = i;
	fight.hit = 0;
	snprintf(feedback, sizeof feedback, "%.22s Mega Evolved!", species[u->base].name);
	snprintf(detail_line, sizeof detail_line, "%s", species[u->p.id].name);
	u->limits.used[AL_ENTRY] = 0;
	arena_event(i, AE_ENTER);
	play_clip(&call, cry[u->p.id], false);
	beat(TRANSFORM_BEAT, 1270);
}
static void arena_snapshot(void) {
	hp_snapshot();
	fight.z_film = false;
	fight.hit = 0;
	fight.actor = -1;
	for (int k = 0; k < LANES; k++) {
		fight.u[k].before = fight.u[k].p.hp;
	}
}
static void start_arena(int idx, int level, const WildPlan *plan) {
	bool pairs = trainer_id < 0 ? wild_group == 1 : trainers[trainer_id].pairs;
	memset(&fight, 0, sizeof fight);
	for (int i = 0; i < LANES; i++) {
		fight.u[i].index = -1;
	}
	sos_rewards = false;
	fight.last_call = -2;
	fight.sos_battle = ultra_rules && trainer_id < 0 && wild_group == 0;
	if (fight.sos_battle) {
		fight.sos_mode = species[idx].sos_mode;
	}
	fight.horde = trainer_id < 0 && wild_group == 2;
	fight.mega_slot = fight.mega_enemy = fight.last = fight.switch_after = -1;
	fight.players = 1;
	fight.foes = fight.horde ? 5 : pairs ? 2
										 : 1;
	// Build each trainer member once. Reserve evaluation must never reroll
	// natures, stats, gender or abilities when a switch is chosen.
	if (trainer_id >= 0) {
		const Trainer *t = trainers + trainer_id;
		for (int i = 0; i < t->n; i++) {
			const Member *m = t->party + i;
			fight.bench[i] = new_member(m->id, m->level);
			fight.bench_gender[i] = wild_gender(m->id, 0);
			fight.bench_held[i] = m->held;
		}
		enemy = fight.bench[0];
	} else {
		enemy = new_member(idx, level);
	}
	mode = BATTLE;
	menu = COMMAND;
	option = move_index = escapes = 0;
	memset(stages, 0, sizeof stages);
	memset(party_limits, 0, sizeof party_limits);
	field_until = ability_until[0] = ability_until[1] = 0;
	for (int i = 0; i < team_size(); i++) {
		journey.partners[i].pending = 0;
		fight.initial_held[i] = journey.partners[i].held;
	}
	battle_intro(true);
	prepare_opponent(plan);
	battle_weather = weather[game.map];
	battle_terrain = tile_terrain();
	arena_active = true;
	field_unit(0, lead, 0, journey.partners[0].held);
	int second = reserve(-1);
	if (pairs && second >= 0) {
		fight.players = 2;
		field_unit(1, roster.team[second], second, journey.partners[second].held);
	}
	for (int i = 0; i < fight.foes; i++) {
		if (trainer_id >= 0) {
			deploy_foe(FOES + i);
		} else {
			int id = i == fight.foes - 1 && i && wild_guest >= 0 ? wild_guest : idx;
			Partner p = i ? new_member(id, plan ? plan->levels[i] : level) : enemy;
			int held = enemy_held, gender = enemy_gender;
			if (i) {
				wild_member(&p, plan, i, &held, &gender);
			}
			field_unit(FOES + i, p, i, held);
			fight.u[FOES + i].gender = gender;
			observed(id);
		}
	}
	enemy = fight.u[FOES].p;
	if (fight.horde) {
		feedback_line("A wild horde appeared!");
	} else if (pairs) {
		feedback_line(trainer_id < 0 ? "A wild pair appeared!" : "A double battle begins!");
	} else if (search.hidden) {
		snprintf(feedback, sizeof feedback, "DexNav found %.24s!", species[idx].name);
	}
	for (int i = 0; i < LANES; i++) {
		if (alive(i)) {
			arena_event(i, AE_ENTER);
		}
	}
	arena_snapshot();
}
static void stage_change(Unit *u, int stat, int delta) {
	if (stat == 8) {
		for (int k = 1; k <= 5; k++) {
			stage_change(u, k, delta);
		}
		return;
	}
	if (stat > 0 && stat < 8) {
		u->stage[stat] = bound(u->stage[stat] + delta, -6, 6);
	}
}
static bool uproar_active(void) {
	for (int j = 0; j < LANES; j++) {
		if (alive(j) && unit_at(j)->uproar) {
			return true;
		}
	}
	return false;
}
static void set_condition(int i, int cond) {
	if (cond == SLEEPING && uproar_active()) {
		return;
	}
	Unit *u = unit_at(i);
	if (set_status(&u->p, cond)) {
		arena_event(i, AE_STATUS);
	}
}
static void hurt_unit(Unit *u, int hp) {
	u->p.hp = max2(0, u->p.hp - max2(1, hp));
}
static void heal_unit(Unit *u, int hp, bool powered = false) {
	if (u->p.hp && (powered || !u->heal_block)) {
		u->p.hp = min2(ceiling_hp(&u->p), u->p.hp + max2(1, hp));
	}
}
static void threshold_response(Unit *u, int old);
static void enter_hazards(int pos) {
	Unit *u = unit_at(pos);
	TeamSide *s = &fight.side[team_of(pos)];
	int old = u->p.hp;
	int hp = ceiling_hp(&u->p);
	if (s->rock) {
		hurt_unit(u, hp * effectiveness(12, &u->p) / 32);
	}
	if (!has_type(&u->p, 9) || fight.gravity) {
		if (s->spikes) {
			hurt_unit(u, hp / (int[]){ 1, 8, 6, 4 }[s->spikes]);
		}
		if (s->toxic) {
			if (has_type(&u->p, 7)) {
				s->toxic = 0;
			} else {
				set_condition(pos, s->toxic > 1 ? BAD_POISON : POISONED);
			}
		}
		if (s->web && sun_trait(&u->p) != UltraRules::FullMetalBody) {
			stage_change(u, 5, -1);
		}
	}
	if (alive(pos)) {
		threshold_response(u, old);
		arena_event(pos, AE_ENTER);
	}
}
static void switch_to(int pos, int index, bool baton) {
	Unit *u = unit_at(pos);
	int old[8], sub = u->sub, wish = u->wish, heal = u->heal, delayed = u->delayed, amount = u->damage_later;
	memcpy(old, u->stage, sizeof old);
	if (alive(pos)) {
		arena_event(pos, AE_LEAVE);
	}
	if (u->p.condition == BAD_POISON) {
		u->p.turns = 0;
	}
	save_unit(pos);
	for (int i = 0; i < LANES; i++) {
		if (fight.u[i].attracted == pos) {
			fight.u[i].attracted = -1;
		}
		if (fight.u[i].trap == pos + 1) {
			fight.u[i].trap = 0;
		}
	}
	bool replaced_live = alive(pos);
	field_unit(pos, roster.team[index], index, journey.partners[index].held);
	u->switched = replaced_live;
	u->wish = wish;
	u->heal = heal;
	u->delayed = delayed;
	u->damage_later = amount;
	if (baton) {
		memcpy(u->stage, old, sizeof old);
		u->sub = sub;
	}
	if (fight.heal_wish[pos]) {
		if (fight.heal_wish[pos] == 270) {
			restore_partner(&u->p);
		} else if (fight.heal_wish[pos] == 28) {
			u->p.hp = ceiling_hp(&u->p);
		} else {
			u->p.condition = u->p.turns = 0;
			u->p.hp = ceiling_hp(&u->p);
		}
		fight.heal_wish[pos] = 0;
	}
	enter_hazards(pos);
	fight.actor = pos;
	u->before = u->p.hp;
	play_clip(&call, cry[u->p.id], false);
	snprintf(feedback, sizeof feedback, "Go, %.26s!", species[u->p.id].name);
}
static bool trapped(int pos) {
	Unit *u = unit_at(pos);
	return !has_type(&u->p, 13) && (u->bind || u->trap || u->root || fight.lock);
}
static void announce(const char *text) {
	snprintf(detail_line, sizeof detail_line, "%s", text);
}
static void use_attack(int pos, int slot, int target, int depth, bool z = false);
static bool can_pick(int pos, int slot);
static bool exhausted_at(int i);
#include "move_effects.h"
#include "turns.h"

#endif // ARENA_H
