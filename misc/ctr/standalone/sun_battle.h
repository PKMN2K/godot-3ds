/**************************************************************************/
/*  sun_battle.h                                                          */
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

#ifndef SUN_BATTLE_H
#define SUN_BATTLE_H

// A form belongs to a party member, never to its current battlefield position.
static unsigned member_bit(const Unit *u) {
	return u->index < 0 ? 0 : 1u << u->index;
}
static bool can_burst(int pos) {
	if (!ultra_rules || !alive(pos)) {
		return false;
	}
	const Unit *u = unit_at(pos);
	const int side = team_of(pos);
	return u->index >= 0 && !u->transformed && !u->locked && !u->charge && u->p.id == u->base &&
			species[u->base].ultra_form && crystal(u->held) && items[u->held - 1].z_signature == 923 &&
			!fight.side[side].burst && (side ? trainer_id >= 0 : !pos || !fight.plan[0].burst);
}
static void apply_burst_form(Unit *u) {
	u->p.base_hp = species[u->base].hp;
	u->p.id = species[u->base].ultra_form - 1;
	u->p.slot = u->p.changed_ability = 0;
	u->weight = species[u->p.id].weight;
	memset(u->p.type_override, 0, sizeof u->p.type_override);
	sight(u->p.id);
}
static void ultra_burst(int i) {
	Unit *u = unit_at(i);
	TeamSide &team = fight.side[team_of(i)];
	team.burst = true;
	team.ultra_slot = u->index + 1;
	team.ultra_turn = turns_done;
	apply_burst_form(u);
	fight.actor = i;
	snprintf(feedback, sizeof feedback, "%.21s used Ultra Burst!", species[u->base].name);
	snprintf(detail_line, sizeof detail_line, "%s", species[u->p.id].name);
	u->limits.used[AL_ENTRY] = 0;
	arena_event(i, AE_ENTER);
	play_clip(&call, cry[u->p.id], false);
	beat(BURST_BEAT, 1620);
}
static void ability_form(int i, bool active) {
	Unit *u = unit_at(i);
	Partner &p = u->p;
	const Species &base = species[u->base];
	if (u->transformed || u->alt_form == active || !base.ability_form) {
		return;
	}
	int trait = sun_trait(&p), max_hp = ceiling_hp(&p);
	// Preserve the triggering ability when the destination row has another preset.
	p.changed_ability = actor_ability(u);
	p.id = active ? base.ability_form - 1 : u->base;
	u->alt_form = active;
	u->weight = species[p.id].weight;
	if (trait == UltraRules::PowerConstruct) {
		bool returning = (fight.side[team_of(i)].persistent_form & member_bit(u)) != 0;
		int extra = returning ? (team_of(i) ? 0 : fight.extra_hp[u->index]) : max2(0, ceiling_hp(&p) - max_hp);
		p.hp = min2(ceiling_hp(&p), p.hp + extra);
	} else {
		p.base_hp = base.hp;
	}
	if (active && (trait == UltraRules::PowerConstruct || trait == UltraRules::BattleBond)) {
		fight.side[team_of(i)].persistent_form |= member_bit(u);
	}
	sight(p.id);
	announce(species[p.id].name);
}
static void health_form(int i, bool entry) {
	if (!alive(i)) {
		return;
	}
	Unit *u = unit_at(i);
	int hp = u->p.hp, max_hp = ceiling_hp(&u->p);
	switch (sun_trait(&u->p)) {
		case UltraRules::Schooling:
			ability_form(i, u->p.level >= 20 && hp * 4 > max_hp);
			break;
		case UltraRules::ShieldsDown:
			ability_form(i, hp * 2 <= max_hp);
			break;
		case UltraRules::PowerConstruct:
			if (!entry && hp * 2 <= max_hp) {
				ability_form(i, true);
			}
			break;
	}
}
static void sun_entry(int i) {
	using namespace UltraRules;
	Unit *u = unit_at(i);
	const TeamSide &team = fight.side[team_of(i)];
	if (team.ultra_slot && team.ultra_slot == u->index + 1 && u->p.id == u->base) {
		apply_burst_form(u);
	}
	u->disguise_broken = (team.disguise & member_bit(u)) != 0;
	if ((team.persistent_form & member_bit(u)) || u->disguise_broken) {
		ability_form(i, true);
	}
	health_form(i, true);
	switch (sun_trait(&u->p)) {
		case ElectricSurge:
			change_climate(-1, 7);
			break;
		case GrassySurge:
			change_climate(-1, 8);
			break;
		case MistySurge:
			change_climate(-1, 9);
			break;
		case PsychicSurge:
			change_climate(-1, 10);
			break;
		case RksSystem:
			set_type(u, item_kind(u) == MEMORY_DISC ? items[u->held - 1].element - 1 : 0);
			break;
		case WaterBubble:
			if (u->p.condition == BURNED) {
				clear_status(u);
			}
			break;
		case Comatose:
			clear_status(u);
			break;
	}
}
static bool shatter_disguise(Unit *u) {
	if (sun_trait(&u->p) != UltraRules::Disguise || u->disguise_broken || u->transformed) {
		return false;
	}
	int i = int(u - fight.u);
	u->disguise_broken = true;
	fight.side[team_of(i)].disguise |= member_bit(u);
	ability_form(i, true);
	announce("Disguise took the hit!");
	return true;
}
static bool blocks_drop(const Unit *u) {
	return sun_trait(&u->p) == UltraRules::FullMetalBody;
}
static bool priority_guard(int pos, int target, const Move &m) {
	if (!ultra_rules || m.priority <= 0 || team_of(pos) == team_of(target) || m.aim == WHOLE_FIELD || m.aim == FOE_FIELD || m.aim == EVERYONE || UltraRules::ignores_ability(true, m.serial)) {
		return false;
	}
	int side = team_of(target);
	for (int i = start_of(side); i < end_of(side); i++) {
		if (!alive(i)) {
			continue;
		}
		int trait = sun_trait(&unit_at(i)->p);
		if (trait == UltraRules::QueenlyMajesty || trait == UltraRules::Dazzling) {
			return true;
		}
	}
	return false;
}
static void sun_move(const Unit *u, Move &m) {
	using namespace UltraRules;
	if (!ultra_rules || m.z_attack) {
		return;
	}
	switch (sun_trait(&u->p)) {
		case LiquidVoice:
			if (m.flags & 0x100) {
				m.type = 2;
			}
			break;
		case LongReach:
			m.contact = false;
			break;
		case Triage:
			if (healing(m.serial) || m.drain) {
				m.priority += 3;
			}
			break;
		case Galvanize:
			if (!m.type && m.serial != 165 && m.serial != 449 && m.serial != 546 && m.serial != 686) {
				m.type = 3;
				m.power = (m.power * 6 + 2) / 5;
			}
			break;
		case BattleBond:
			if (u->alt_form && m.serial == 594) {
				m.power = 20;
			}
			break;
	}
}
static int sun_damage(int pos, int target, const Move &m, int match, int amount, bool ignore) {
	using namespace UltraRules;
	if (!ultra_rules || !amount) {
		return amount;
	}
	const Unit *a = unit_at(pos), *b = unit_at(target);
	const int atk = sun_trait(&a->p), def = sun_trait(&b->p);
	if (atk == Stakeout && b->switched) {
		amount *= 2;
	}
	if (atk == WaterBubble && m.type == 2) {
		amount *= 2;
	}
	if (atk == Steelworker && m.type == 16) {
		amount = amount * 3 / 2;
	}
	if (atk == Neuroforce && match > 4) {
		amount = (amount * 5 + 1) / 4;
	}
	if (m.category == 1) {
		for (int j = start_of(team_of(pos)); j < end_of(team_of(pos)); j++) {
			if (j != pos && alive(j) && sun_trait(&unit_at(j)->p) == Battery) {
				amount = (amount * 13 + 4) / 10;
			}
		}
	}
	// The two legendary defensive abilities also apply to ability-piercing moves.
	if (def == ShadowShield && b->p.hp == ceiling_hp(&b->p)) {
		amount /= 2;
	}
	if (def == PrismArmor && match > 4) {
		amount = (amount * 3 + 1) / 4;
	}
	if (!ignore) {
		if (def == WaterBubble && m.type == 1) {
			amount /= 2;
		}
		if (def == Fluffy) {
			if (m.type == 1) {
				amount *= 2;
			}
			if (m.contact) {
				amount /= 2;
			}
		}
	}
	return max2(1, amount);
}
static void threshold_response(Unit *u, int old) {
	if (!ultra_rules || !u->p.hp || old * 2 <= ceiling_hp(&u->p) || u->p.hp * 2 > ceiling_hp(&u->p)) {
		return;
	}
	int trait = sun_trait(&u->p);
	if (trait == UltraRules::WimpOut || trait == UltraRules::EmergencyExit) {
		u->exit_pending = true;
	}
}
static void resolve_exits() {
	for (int i = 0; i < LANES; i++) {
		Unit *u = unit_at(i);
		if (!u->exit_pending) {
			continue;
		}
		u->exit_pending = false;
		if (!alive(i) || !can_leave(i) || u->p.hp * 2 > ceiling_hp(&u->p)) {
			continue;
		}
		if (team_of(i)) {
			force_out(i);
		} else {
			switch_attack(i, false);
		}
	}
}
static void sun_hit(int pos, int target, const Move &m, int old, int lost, int match) {
	using namespace UltraRules;
	Unit *a = unit_at(pos), *b = unit_at(target);
	if (!ultra_rules || !lost) {
		return;
	}
	int def = sun_trait(&b->p), atk = sun_trait(&a->p);
	if (match > 4) {
		b->hit_effective = true;
	}
	if (def == TanglingHair && m.contact && alive(pos) && !blocks_drop(a)) {
		stage_change(a, 5, -1);
	}
	if (alive(target)) {
		if (def == Stamina) {
			stage_change(b, 2, 1);
		}
		if (def == WaterCompaction && m.type == 2) {
			stage_change(b, 2, 2);
		}
		threshold_response(b, old);
		return;
	}
	if (def == InnardsOut && alive(pos)) {
		int hp = a->p.hp;
		hurt_unit(a, lost);
		threshold_response(a, hp);
	}
	if (!alive(pos)) {
		return;
	}
	if (atk == BeastBoost) {
		Partner raw = a->p;
		raw.condition = HEALTHY;
		if (fight.wonder) {
			int defense = stat_value(&raw, 2, 0);
			raw.battle_stats[2] = stat_value(&raw, 4, 0);
			raw.battle_stats[4] = defense;
		}
		int strongest = 1;
		for (int k = 2; k <= 5; k++) {
			if (stat_value(&raw, k, 0) > stat_value(&raw, strongest, 0)) {
				strongest = k;
			}
		}
		stage_change(a, strongest, 1);
	}
	if (atk == BattleBond && team_of(pos) != team_of(target) && (living(team_of(target)) || (team_of(target) ? opponent_reserve() >= 0 : reserve(-1) >= 0))) {
		ability_form(pos, true);
	}
}
static void sun_faint(int pos) {
	using namespace UltraRules;
	int side = team_of(pos);
	Unit *u = unit_at(pos);
	TeamSide &team = fight.side[side];
	for (int j = 0; j < LANES; j++) {
		if (!alive(j)) {
			continue;
		}
		Unit *ally = unit_at(j);
		int trait = sun_trait(&ally->p);
		if (trait == SoulHeart) {
			stage_change(ally, 3, 1);
		}
		if (team_of(j) != side || (trait != Receiver && trait != PowerOfAlchemy)) {
			continue;
		}
		int donor = sun_trait(&u->p);
		if (permanent_trait(donor) || donor == Receiver || donor == PowerOfAlchemy || actor_ability(u) <= 0) {
			continue;
		}
		ally->p.changed_ability = actor_ability(u);
		arena_event(j, AE_ENTER);
	}
	if (sun_trait(&u->p) == PowerConstruct) {
		team.persistent_form &= ~member_bit(u);
	}
	if (team.ultra_slot == u->index + 1) {
		team.ultra_slot = 0;
		u->p.id = u->base;
		u->p.slot = u->original.slot;
		u->p.base_hp = u->p.changed_ability = 0;
	}
}
static void chain_bonus(Partner *p, int chain) {
	int stats[] = { 0, 1, 2, 3, 4, 5 };
	for (int i = 0; i < UltraRules::perfect_ivs(chain); i++) {
		int pick = i + roll(6 - i);
		p->training.iv[stats[pick]] = 31;
		stats[pick] = stats[i];
	}
	if (species[p->id].abilities[2] >= 0 && roll(100) < UltraRules::hidden_chance(chain)) {
		p->slot = 2;
	}
	for (int i = 1; !p->training.shiny && i < UltraRules::shiny_rolls(chain); i++) {
		p->training.shiny = !roll(4096);
	}
	restore_partner(p);
}
static bool sos_call() {
	using namespace UltraRules;
	if (!fight.sos_battle || trainer_id >= 0 || living(1) != 1 || !living(0) || (!fight.sos_mode && fight.sos_chain && !fight.orb)) {
		return false;
	}
	int caller = choose_live(1, false);
	Unit *u = unit_at(caller);
	const Species &s = species[u->base];
	int ally_slot = 1;
	if (fight.sos_mode) {
		// Only the original trial opponent may call. Its allies never inherit the script.
		if (caller != FOES) {
			return false;
		}
		if (fight.sos_mode == 1) {
			bool second = s.sos_rare && !(fight.called_slots & 2) && u->p.hp * 3 < ceiling_hp(&u->p) * 2;
			if (second) {
				ally_slot = 2;
			} else if (fight.called_slots & 1) {
				return false;
			}
			fight.called_slots |= ally_slot;
		}
	} else if (!s.call_rate || u->vanished || u->p.condition || asleep(&u->p) || roll(100) >= call_chance(s.call_rate, u->p.hp, ceiling_hp(&u->p), fight.orb)) {
		return false;
	}
	arena_snapshot();
	const char *name = ability_of(&unit_at(choose_live(0, false))->p)->name;
	bool pressure = !strcmp(name, "Intimidate") || !strcmp(name, "Pressure") || !strcmp(name, "Unnerve");
	int chance = answer_chance(s.call_rate, pressure, fight.last_call == turns_done - 1, fight.call_failed, u->hit_effective);
	fight.last_call = turns_done;
	fight.call_failed = !fight.sos_mode && roll(10000) >= chance;
	fight.actor = caller;
	snprintf(feedback, sizeof feedback, "%.20s called for help!", s.name);
	if (fight.call_failed) {
		announce("No one came.");
		beat(SOS_BEAT, 1050);
		return true;
	}
	int lane = caller == FOES ? FOES + 1 : FOES;
	bool secondary = fight.sos_mode == 1 ? ally_slot == 2 : s.sos_rare && roll(100) < 5;
	int id = secondary ? s.sos_rare - 1 : s.sos_ally ? s.sos_ally - 1
													 : u->base;
	Partner ally = new_member(id, u->p.level);
	int held = 0, gender = 0;
	wild_member(&ally, NULL, lane - FOES, &held, &gender);
	fight.sos_chain = min2(255, fight.sos_chain + 1);
	sos_rewards = true;
	chain_bonus(&ally, fight.sos_chain);
	fight.foes = 2;
	fight.dead &= ~(1 << lane);
	fight.side[1].disguise &= ~(1u << (lane - FOES));
	fight.side[1].persistent_form &= ~(1u << (lane - FOES));
	field_unit(lane, ally, lane - FOES, held);
	unit_at(lane)->gender = gender;
	observed(id);
	fight.actor = lane;
	enter_hazards(lane);
	play_clip(&call, cry[id], false);
	snprintf(detail_line, sizeof detail_line, "%.21s answered!  Chain %d", species[id].name, fight.sos_chain);
	beat(NEXT_SEND, 1280);
	return true;
}
#endif // SUN_BATTLE_H
