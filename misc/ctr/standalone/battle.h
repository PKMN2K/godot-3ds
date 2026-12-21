/**************************************************************************/
/*  battle.h                                                              */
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

#ifndef BATTLE_H
#define BATTLE_H
// Each action resolves at its own animation beat. A faint cancels a pending
// move before it can spend PP. Combat stages never travel into the save.
enum { NO_ATTACK = -2,
	LAST_PUSH = -1 };
enum { FIRE_TYPE = 1,
	ELECTRIC_TYPE = 3,
	ICE_TYPE = 5,
	POISON_TYPE = 7,
	STEEL_TYPE = 16 };
enum { READY,
	ARRIVE_FOE,
	ARRIVE_PLAYER,
	ARRIVE_NEXT,
	ACT,
	RESIDUAL,
	FAINT,
	THROW,
	BREAK_OUT,
	REGISTER,
	REWARDS,
	ESCAPED,
	SWITCH_IN };
static int phase, action[2], activeSide, turns_done, medicine, bag_page, bag_choice, enemy_held, enemy_gender, weather_left, terrain_left;
static int acted, guarding[2], guard_chain[2], participants, hp_start[2], move_hits, last_type, last_category, flash_side;
static bool captured, switching_in;
static uint32_t beat_start, beat_length;
static char detail_line[88];
static const Text conditions[] = { "", "SLP", "PAR", "FRZ", "BRN", "PSN", "TOX" };
static void beat(int state, int ms) {
	phase = state;
	beat_start = clock_ms;
	beat_length = ms;
}
static float progress(void) {
	return beat_length ? fminf(1.f, (float)(clock_ms - beat_start) / beat_length) : 1.f;
}
static void battle_intro(bool first) {
	captured = false;
	if (first) {
		switching_in = false;
		weather_left = terrain_left = 0;
		guard_chain[0] = 0;
		turns_done = 0;
	}
	enemy_held = 0;
	guard_chain[1] = guarding[0] = guarding[1] = 0;
	participants = 1;
	flash_side = -1;
	move_hits = 0;
	detail_line[0] = 0;
	hp_start[0] = lead.hp;
	hp_start[1] = enemy.hp;
	if (trainer_id < 0) {
		snprintf(feedback, sizeof feedback, "Wild %.30s appeared!", species[enemy.id].name);
	} else {
		snprintf(feedback, sizeof feedback, "%.15s sent out %.17s!", trainers[trainer_id].name, species[enemy.id].name);
	}
	beat(first ? ARRIVE_FOE : ARRIVE_NEXT, 940);
}
static Partner *duo[2];
static int *gear[2];
static bool no_items[2];
static int held_kind(int side) {
	if (duo[side]) {
		int id = *gear[side];
		return !no_items[side] && id && items[id - 1].effect == HOLD ? items[id - 1].param : UNHELD;
	}
	int id = side ? enemy_held : journey.partners[0].held;
	return id && items[id - 1].effect == HOLD ? items[id - 1].param : UNHELD;
}
static void consume_held(int side) {
	if (duo[side]) {
		*gear[side] = 0;
		return;
	}
	if (side) {
		enemy_held = 0;
	} else {
		journey.partners[0].held = 0;
	}
}
static const Move fallback = { .name = "Struggle", .power = 50, .accuracy = 100, .type = -1 };
static Partner *battler(int side) {
	return duo[side] ? duo[side] : side ? &enemy
										: &lead;
}
static int stat_value(const Partner *p, int which, int stage) {
	const Species *s = species + p->id;
	int base = (int[]){ 0, s->atk, s->def, s->spa, s->spd, s->speed }[which];
	int raw = (2 * base + p->training.iv[which] + p->training.ev[which] / 4) * p->level / 100 + 5;
	const Nature *n = natures + p->nature;
	raw = raw * (n->up == which ? 110 : n->down == which ? 90
														 : 100) /
			100;
	const Ability *a = ability_of(p);
	if (a->effect == STAT_BOOST && a->argument == which) {
		raw = raw * (100 + a->percent) / 100;
	}
	if (p->battle_stats[which]) {
		raw = p->battle_stats[which];
	}
	int result = raw * (2 + max2(0, stage)) / (2 + max2(0, -stage));
	if (which == 5 && p->condition == PARALYZED) {
		result /= UltraRules::paralysis(ultra_rules);
	}
	return max2(1, result);
}
static int speed(int side) {
	return stat_value(battler(side), 5, stages[side][5]);
}
static int type_at(const Partner *p, int slot) {
	if (p->type_override[0]) {
		return p->type_override[slot] - 1;
	}
	return slot < 2 ? species[p->id].types_id[slot] : -1;
}
static bool has_type(const Partner *p, int type) {
	return type >= 0 && (type_at(p, 0) == type || type_at(p, 1) == type || type_at(p, 2) == type);
}
#include "abilities.h"
#include "evolution.h"
static int effectiveness(int type, const Partner *p) {
	if (type < 0) {
		return 4;
	}
	const Ability *a = ability_of(p);
	if (a->argument == type && (a->effect == TYPE_IMMUNITY || (a->effect == TYPE_RESIST && a->percent == 100))) {
		return 0;
	}
	int result = 4;
	for (int k = 0; k < 3; k++) {
		int id = type_at(p, k);
		if (id >= 0) {
			result = result * matchup[type][id] / 2;
		}
	}
	return result;
}
static const Move *selected(int side) {
	return action[side] < 0 ? &fallback : technique(battler(side), action[side]);
}
static int available(const Partner *p, int *choices) {
	int n = 0;
	for (int i = 0; i < slots(p); i++) {
		if (p->pp[i]) {
			choices[n++] = i;
		}
	}
	return n;
}
static bool can_move(Partner *p) {
	if (p->condition == SLEEPING) {
		if (p->turns) {
			p->turns--;
			return false;
		}
		p->condition = HEALTHY;
	} else if (p->condition == FROZEN) {
		if (roll(5)) {
			return false;
		}
		p->condition = HEALTHY;
	} else if (p->condition == PARALYZED && !roll(4)) {
		return false;
	}
	return true;
}
static void secondary(int side, const Move *m) {
	if (!(m->stage || m->condition) || roll(100) >= m->chance) {
		return;
	}
	int target = m->self ? side : 1 - side;
	Partner *p = battler(target);
	if (!p->hp) {
		return;
	}
	if (m->stage) {
		int *stat = &stages[target][m->stage];
		int old = *stat;
		*stat = bound(*stat + m->change, -6, 6);
		static const Text names[] = { "", "Attack", "Defense", "Sp. Atk", "Sp. Def", "Speed", "Accuracy", "Evasion" };
		snprintf(detail_line, sizeof detail_line, "%.14s's %s %s.", species[p->id].name, names[m->stage], old == *stat ? "hit its limit" : *stat > old ? "rose"
																																					   : "fell");
	}
	if (set_status(p, m->condition)) {
		trigger_ability(target, AE_STATUS);
		if (p->condition) {
			snprintf(detail_line, sizeof detail_line, "%.21s is now %s.", species[p->id].name, conditions[p->condition]);
		}
	} else if (m->category == 2 && m->condition && !m->stage) {
		snprintf(detail_line, sizeof detail_line, "It had no effect.");
	}
}
static bool swap_defenses;
static int damage(int side, const Move *m, int match, bool critical, int variance) {
	Partner *p = battler(side), *d = battler(1 - side);
	if (!match || !m->power || m->category == 2) {
		return 0;
	}
	int stat = m->category == 1 ? 3 : 1;
	int wall = m->routine == 282 ? 2 : stat + 1;
	int boost = stages[side][stat], guard = stages[1 - side][wall];
	int attack = stat_value(m->routine == 297 ? d : p, stat, critical ? max2(0, boost) : boost);
	int defense = stat_value(d, swap_defenses ? 6 - wall : wall, critical ? min2(0, guard) : guard);
	if (battle_weather == 4 && stat == 3 && has_type(d, 12)) {
		defense = defense * 3 / 2;
	}
	int64_t result = (int64_t)(2 * p->level / 5 + 2) * m->power * attack / defense / 50 + 2;
	if ((battle_weather == 1 && m->type == 2) || (battle_weather == 2 && m->type == FIRE_TYPE)) {
		result = result * 3 / 2;
	}
	if ((battle_weather == 2 && m->type == 2) || (battle_weather == 1 && m->type == FIRE_TYPE)) {
		result /= 2;
	}
	if ((battle_terrain == 7 && m->type == ELECTRIC_TYPE) || (battle_terrain == 8 && m->type == 4) || (battle_terrain == 10 && m->type == 10)) {
		if (!has_type(p, 9)) {
			result = result * 3 / 2;
		}
	}
	if (battle_terrain == 9 && m->type == 14 && !has_type(d, 9)) {
		result /= 2;
	}
	if (held_kind(side) == (stat == 1 ? BAND : GLASSES)) {
		result = result * 11 / 10;
	}
	if (critical) {
		result = result * 3 / 2;
	}
	result = result * variance / 100;
	if (has_type(p, m->type)) {
		result = result * 3 / 2;
	}
	result = result * match / 4;
	const Ability *offense = ability_of(p), *defender = ability_of(d);
	if (offense->argument == m->type && (offense->effect == TYPE_BOOST || (offense->effect == LOW_HP_BOOST && p->hp * 3 <= ceiling_hp(p)))) {
		result = result * (100 + offense->percent) / 100;
	}
	if (!UltraRules::ignores_ability(ultra_rules, m->serial) && defender->argument == m->type && defender->effect == TYPE_RESIST) {
		result = result * (100 - defender->percent) / 100;
	}
	if (p->condition == BURNED && m->category == 0) {
		result /= 2;
	}
	return result > 1000000 ? 1000000 : max2(1, (int)result);
}
static void held_response(int side, bool end) {
	Partner *p = battler(side);
	if (!p->hp) {
		return;
	}
	int max = ceiling_hp(p);
	int kind = held_kind(side);
	int heal = 0;
	if (kind == LEFTOVERS && end) {
		heal = max2(1, max / 16);
	} else if (kind == LUM && p->condition) {
		p->condition = p->turns = 0;
		consume_held(side);
		snprintf(detail_line, sizeof detail_line, "%.20s recovered from its status.", species[p->id].name);
		return;
	} else if (p->hp * 2 <= max) {
		if (kind == ORAN) {
			heal = 10;
		}
		if (kind == SITRUS) {
			heal = max2(1, max / 4);
		}
	}
	if (heal && p->hp < max) {
		p->hp = min2(max, p->hp + heal);
		if (kind != LEFTOVERS) {
			consume_held(side);
		}
		snprintf(detail_line, sizeof detail_line, "%.19s recovered HP with its item.", species[p->id].name);
	}
}
static int hit_chance(int side, const Move *m) {
	if (m->skill == SWIFT || (m->category == 2 && m->self) || (m->skill == TOXIC && has_type(battler(side), POISON_TYPE))) {
		return 100;
	}
	int stage = bound(stages[side][6] - stages[!side][7], -6, 6);
	return m->accuracy * (3 + max2(stage, 0)) / (3 + max2(-stage, 0));
}
static void hp_snapshot(void) {
	hp_start[0] = lead.hp;
	hp_start[1] = enemy.hp;
	flash_side = -1;
	move_hits = 0;
	detail_line[0] = 0;
}
static void execute_move(int side) {
	Partner *p = battler(side), *d = battler(!side);
	hp_snapshot();
	activeSide = side;
	const Move *m = selected(side);
	if (m->skill != GUARD) {
		guard_chain[side] = 0;
	}
	if (!can_move(p)) {
		snprintf(feedback, sizeof feedback, "%.20s cannot act (%s).", species[p->id].name, conditions[p->condition]);
		return;
	}
	if (action[side] >= 0) {
		p->pp[action[side]]--;
		if (!side) {
			record_move(0, (int)(m - moves));
		}
	}
	ability_event(side, AE_BEFORE, m, 0, false, 0);
	snprintf(feedback, sizeof feedback, "%.16s used %.20s!", species[p->id].name, m->name);
	if (m->skill == GUARD) {
		int odds = 1;
		for (int i = 0; i < guard_chain[side]; i++) {
			odds *= 3;
		}
		guarding[side] = !roll(odds);
		guard_chain[side] = guarding[side] ? min2(6, guard_chain[side] + 1) : 0;
		snprintf(detail_line, sizeof detail_line, "%s", guarding[side] ? "Protected from attacks." : "Protection failed.");
		return;
	}
	if (m->skill == RECOVER) {
		int before = p->hp;
		p->hp = min2(ceiling_hp(p), p->hp + max2(1, ceiling_hp(p) / 2));
		snprintf(detail_line, sizeof detail_line, p->hp == before ? "Already at full HP." : "Recovered %d HP.", p->hp - before);
		return;
	}
	if (m->skill >= RAIN && m->skill <= HAIL) {
		battle_weather = (int[]){ 1, 2, 4, 3 }[m->skill - RAIN];
		weather_left = 5;
		trigger_ability(side, AE_WEATHER);
		trigger_ability(!side, AE_WEATHER);
		snprintf(detail_line, sizeof detail_line, "Weather changed to %s.", weather_names[battle_weather]);
		return;
	}
	if (guarding[!side] && (m->category != 2 || !m->self)) {
		snprintf(detail_line, sizeof detail_line, "%.21s protected itself.", species[d->id].name);
		return;
	}
	if (roll(100) >= hit_chance(side, m)) {
		snprintf(detail_line, sizeof detail_line, "The attack missed.");
		return;
	}
	if (m->skill == TOXIC) {
		bool poisoned = set_status(d, BAD_POISON);
		if (poisoned) {
			trigger_ability(!side, AE_STATUS);
			held_response(!side, false);
		}
		snprintf(detail_line, sizeof detail_line, "%s", poisoned && d->condition == BAD_POISON ? "Badly poisoned." : "It had no effect.");
		return;
	}
	int match = m->category == 2 ? 4 : effectiveness(m->type, d);
	int count = 1;
	if (m->skill == BARRAGE) {
		count = (int[]){ 2, 2, 2, 3, 3, 3, 4, 5 }[roll(8)];
	}
	int total = 0;
	bool crit = false, saved = false;
	last_type = m->type;
	last_category = m->category;
	for (int hit = 0; hit < count && p->hp && d->hp && match; hit++) {
		bool critical = m->power && m->category != 2 && ability_of(d)->effect != CRIT_GUARD && !roll(UltraRules::critical(ultra_rules, m->skill == HIGH_CRIT));
		int amount = damage(side, m, match, critical, 85 + roll(16));
		if (amount) {
			amount = ability_event(side, AE_OUTGOING, m, match, critical, amount);
			amount = ability_event(!side, AE_INCOMING, m, match, critical, amount);
			if (!amount) {
				match = 0;
				break;
			}
		}
		if (m->skill == MERCY) {
			amount = min2(amount, d->hp - 1);
		} else if (amount >= d->hp && d->hp == ceiling_hp(d) && held_kind(!side) == SASH) {
			amount = d->hp - 1;
			consume_held(!side);
			saved = true;
		}
		int dealt = min2(d->hp, amount), before = d->hp;
		d->hp -= dealt;
		RuleChain fresh = {};
		hp_response(!side, before, &fresh);
		if (d->condition == FROZEN && m->type == FIRE_TYPE && dealt) {
			d->condition = HEALTHY;
		}
		if (dealt && m->drain) {
			p->hp = min2(ceiling_hp(p), p->hp + max2(1, (dealt * m->drain + 2048) / 4096));
		}
		if (dealt) {
			total += dealt;
			move_hits++;
			crit |= critical;
			flash_side = !side;
			strikeFrame = frame;
			ability_event(side, AE_HIT, m, match, critical, dealt);
			ability_event(!side, AE_HURT, m, match, critical, dealt);
			if (!d->hp) {
				ability_event(side, AE_KO, m, match, critical, dealt);
			}
			held_response(!side, false);
		}
	}
	int old = p->hp;
	if (total && m->recoil) {
		p->hp = max2(0, p->hp - max2(1, (total * m->recoil + 2048) / 4096));
	}
	if (m == &fallback) {
		p->hp = max2(0, p->hp - max2(1, ceiling_hp(p) / 4));
	}
	RuleChain fresh = {};
	hp_response(side, old, &fresh);
	if (match) {
		secondary(side, m);
	}
	held_response(side, false);
	held_response(!side, false);
	if (!match) {
		snprintf(detail_line, sizeof detail_line, "It had no effect.");
	} else if (saved && d->hp) {
		snprintf(detail_line, sizeof detail_line, "Held on with 1 HP!");
	} else if (total && !detail_line[0]) {
		Text strength = match > 4 ? "Super effective!" : match < 4 ? "Resisted."
																   : "";
		char hits[24] = "";
		if (move_hits > 1) {
			snprintf(hits, sizeof hits, "%d hits  ", move_hits);
		}
		snprintf(detail_line, sizeof detail_line, "%s-%d HP  %s%s", hits, total, crit ? "Critical!  " : "", strength);
	}
}
static void arena_after_rewards(void);
#include "battle_rewards.h"
#include "capture.h"

static bool is_medicine(int id) {
	int effect = items[id].effect;
	return effect == MEDICINE || effect == CURE || effect == REVIVE;
}
static bool apply_medicine(int id, Partner *p) {
	int amount = items[id].param, old = p->hp, max = ceiling_hp(p);
	switch (items[id].effect) {
		case MEDICINE:
			if (!old || old >= max) {
				return false;
			}
			p->hp = min2(max, p->hp + amount);
			break;
		case REVIVE:
			if (old) {
				return false;
			}
			p->hp = max2(1, max * amount / 100);
			p->condition = p->turns = 0;
			break;
		case CURE:
			if (!old || !p->condition || (amount && amount != p->condition && !(amount == POISONED && p->condition == BAD_POISON))) {
				return false;
			}
			p->condition = p->turns = 0;
			break;
		default:
			return false;
	}
	if (p->hp != old) {
		snprintf(feedback, sizeof feedback, "%.18s regained %d HP.", species[p->id].name, p->hp - old);
	} else {
		snprintf(feedback, sizeof feedback, "%.20s recovered.", species[p->id].name);
	}
	return true;
}
static bool use_medicine(int id, int pos) {
	if (id < 0 || id >= num_items || game.stock[id] <= 0 || pos < 0 || pos >= team_size() || !apply_medicine(id, roster.team + pos)) {
		return false;
	}
	game.stock[id]--;
	return true;
}

#include "trainer_score.h"

static int enemy_choice(void) {
	int choices[4];
	int total = available(&enemy, choices);
	if (!total) {
		return LAST_PUSH;
	}
	if (trainer_id < 0) {
		return choices[roll(total)];
	}
	TrainerOption options[4];
	for (int i = 0; i < total; i++) {
		const Move *m = technique(&enemy, choices[i]);
		int match = effectiveness(m->type, &lead);
		int hit = damage(1, m, match, false, 100);
		options[i] = (TrainerOption){
			.target = &lead,
			.slot = choices[i],
			.factor = match,
			.hit = m->skill == BARRAGE ? hit * 3 : hit,
			.capped = stages_capped(m, stages[m->self ? 1 : 0]),
		};
	}
	return options[trainer_pick(&enemy, options, total, turns_done, team_size() > 1)].slot;
}
static void begin_round(int slot, bool used_item) {
	action[0] = slot;
	action[1] = enemy_choice();
	int a = selected(0)->priority, b = selected(1)->priority;
	enemyFirst = b > a || (a == b && (speed(1) > speed(0) || (speed(1) == speed(0) && roll(2))));
	acted = used_item ? 1 : 0;
	guarding[0] = guarding[1] = 0;
	if (used_item) {
		activeSide = -1;
		guard_chain[0] = 0;
	}
	beat(ACT, used_item ? 760 : 0);
}
static void end_effects(void) {
	hp_snapshot();
	feedback_line("End of turn");
	bool foe_first = speed(1) > speed(0), changed = false;
	for (int j = 0; j < 2; j++) {
		int i = foe_first ? !j : j;
		Partner *p = battler(i);
		int old = p->hp, max = ceiling_hp(p);
		int loss = 0;
		if ((battle_weather == 4 && !has_type(p, 8) && !has_type(p, 12) && !has_type(p, 16)) || (battle_weather == 3 && !has_type(p, ICE_TYPE))) {
			loss = max2(1, max / 16);
		}
		p->hp = max2(0, p->hp - loss);
		RuleChain fresh = {};
		hp_response(i, old, &fresh);
		if (!p->hp) {
			continue;
		}
		if (battle_terrain == 8 && !has_type(p, 9)) {
			p->hp = min2(max, p->hp + max2(1, max / 16));
		}
		held_response(i, true);
		old = p->hp;
		if (p->condition == BURNED || p->condition == POISONED) {
			p->hp = max2(0, p->hp - max2(1, max / UltraRules::residual(ultra_rules, p->condition == BURNED)));
		}
		if (p->condition == BAD_POISON) {
			p->turns = min2(15, p->turns + 1);
			p->hp = max2(0, p->hp - max2(1, max / 16) * p->turns);
		}
		RuleChain after_weather = {};
		hp_response(i, old, &after_weather);
		held_response(i, false);
		trigger_ability(i, AE_END);
	}
	if (weather_left && !--weather_left) {
		changed = true;
		battle_weather = weather[game.map];
		trigger_ability(0, AE_WEATHER);
		trigger_ability(1, AE_WEATHER);
		feedback_line("The weather settled.");
	}
	if (terrain_left && !--terrain_left) {
		changed = true;
		battle_terrain = tile_terrain();
		trigger_ability(0, AE_TERRAIN);
		trigger_ability(1, AE_TERRAIN);
		feedback_line("The terrain returned to normal.");
	}
	int self = lead.hp - hp_start[0], foe = enemy.hp - hp_start[1];
	if (self || foe) {
		snprintf(detail_line, sizeof detail_line, "HP   Yours %+d    Opponent %+d", self, foe);
	}
	turns_done++;
	clear_turn_limits();
	beat(RESIDUAL, (self || foe || changed) ? 820 : 0);
}
static void prompt_command(void) {
	menu = COMMAND;
	option = 0;
	phase = READY;
	detail_line[0] = 0;
	snprintf(feedback, sizeof feedback, "What will %.22s do?", species[lead.id].name);
}
static void advance_turn(void) {
	switch (phase) {
		case ARRIVE_FOE:
			snprintf(feedback, sizeof feedback, "Go, %.29s!", species[lead.id].name);
			beat(ARRIVE_PLAYER, 670);
			break;
		case ARRIVE_PLAYER:
		case ARRIVE_NEXT:
			prompt_command();
			break;
		case THROW:
			resolve_throw();
			break;
		case BREAK_OUT:
			hp_snapshot();
			begin_round(NO_ATTACK, true);
			beat_length = 0;
			break;
		case REGISTER:
			begin_rewards(true, reward_count);
			break;
		case REWARDS:
			advance_rewards();
			break;
		case ESCAPED:
			end_match(false);
			break;
		case FAINT:
			if (!lead.hp && healthy_reserve() < 0) {
				defeat();
			} else if (!enemy.hp) {
				begin_rewards(false, team_size());
			} else {
				replace_lead();
			}
			break;
		case SWITCH_IN:
			if (enemy.hp) {
				prompt_command();
			} else {
				continue_match();
			}
			break;
		case ACT:
		case RESIDUAL:
			if (!lead.hp || !enemy.hp) {
				if (phase == ACT) {
					clear_turn_limits();
				}
				hp_snapshot();
				if (!lead.hp && !enemy.hp) {
					feedback_line("Both partners fainted!");
				} else {
					snprintf(feedback, sizeof feedback, "%.27s fainted!", species[lead.hp ? enemy.id : lead.id].name);
				}
				beat(FAINT, 930);
				break;
			}
			if (phase == RESIDUAL) {
				prompt_command();
			} else if (acted < 2) {
				int side = action[0] == NO_ATTACK ? 1 : acted ? !enemyFirst
															  : enemyFirst;
				acted++;
				execute_move(side);
				beat(ACT, 920 + max2(0, move_hits - 1) * 260);
			} else {
				end_effects();
			}
			break;
	}
}
static int bag_item(int index) {
	for (int i = 0; i < num_items; i++) {
		if (game.stock[i] && (is_medicine(i) || items[i].effect == CAPSULE || (trainer_id < 0 && items[i].effect == ADRENALINE)) && !index--) {
			return i;
		}
	}
	return -1;
}
static int bag_count(void) {
	int count = 0;
	for (int i = 0; i < num_items; i++) {
		if (game.stock[i] && (is_medicine(i) || items[i].effect == CAPSULE || (trainer_id < 0 && items[i].effect == ADRENALINE))) {
			count++;
		}
	}
	return count;
}
static int page_size(void) {
	if (menu == MOVES) {
		int candidates[4];
		return available(&lead, candidates) ? slots(&lead) : 1;
	}
	if (menu == SWITCH || menu == REPLACE || menu == FREE_SWITCH || menu == TREAT_TEAM) {
		return team_size();
	}
	if (menu == OFFER) {
		return 2;
	}
	if (menu == LEARN) {
		return 5;
	}
	if (menu == BATTLE_BAG) {
		return min2(6, bag_count() - bag_page * 6);
	}
	return 4;
}
static void next_opponent(void) {
	party_index++;
	next_trainer();
	play_clip(&call, cry[enemy.id], false);
}
static void commands(uint32_t pressed, int tx, int ty) {
	if (phase) {
		if (clock_ms - beat_start >= beat_length || (pressed & (KEY_A | KEY_B | KEY_TOUCH))) {
			advance_turn();
		}
		return;
	}
	if (menu == COMMAND) {
		pressed = ui_command_input(pressed, tx, ty, &option);
	}
	int count = page_size();
	if (pressed & KEY_TOUCH) {
		if (ty >= 204) {
			if (menu == BATTLE_BAG && tx < 80) {
				pressed |= KEY_L;
			} else if (menu == BATTLE_BAG && tx >= 240) {
				pressed |= KEY_R;
			} else {
				pressed |= KEY_B;
			}
		} else if (ty >= 56 && ty < 56 + ((count + 1) / 2) * 48) {
			int i = ((ty - 56) / 48) * 2 + (tx >= 160);
			if (i < count) {
				option = i;
				pressed |= KEY_A;
			}
		}
	}
	if (menu == BATTLE_BAG && (pressed & (KEY_L | KEY_R))) {
		int pages = (bag_count() + 5) / 6;
		bag_page = (bag_page + pages + ((pressed & KEY_L) ? -1 : 1)) % pages;
		option = 0;
		return;
	}
	if (pressed & (KEY_LEFT | KEY_RIGHT)) {
		option = (option ^ 1) < count ? option ^ 1 : option;
	}
	if (pressed & KEY_DOWN) {
		option = option + 2 < count ? option + 2 : option % 2;
	}
	if (pressed & KEY_UP) {
		option = option >= 2 ? option - 2 : option + 2 * ((count - 1 - option) / 2);
	}
	if (pressed & KEY_B) {
		if (menu == REPLACE) {
			return;
		}
		if (menu == LEARN) {
			option = 4;
			pressed |= KEY_A;
		} else if (menu == OFFER) {
			next_opponent();
			return;
		} else if (menu == FREE_SWITCH) {
			menu = OFFER;
			option = 0;
			return;
		} else if (menu == TREAT_TEAM) {
			menu = BATTLE_BAG;
			option = bag_choice;
			return;
		} else if (menu != COMMAND) {
			prompt_command();
			return;
		} else {
			option = 3;
			return;
		}
	}
	if (!(pressed & KEY_A)) {
		return;
	}
	if (menu == LEARN) {
		Partner *p = roster.team + reward_index;
		if (option < 4) {
			if (protected_move(technique(p, option)->serial)) {
				feedback_line("An HM move cannot be forgotten here.");
				return;
			}
			snprintf(detail_line, sizeof detail_line, "Forgot %.26s.", technique(p, option)->name);
			teach(p, option, learn_move);
			snprintf(feedback, sizeof feedback, "%.15s learned %.19s!", species[p->id].name, moves[learn_move].name);
		} else {
			feedback_line("Kept the current moves.");
		}
		reward_message(980);
		return;
	}
	if (menu == OFFER) {
		if (!option) {
			next_opponent();
		} else {
			menu = FREE_SWITCH;
			option = healthy_reserve();
		}
		return;
	}
	if (menu == COMMAND) {
		if (option == 3) {
			if (trainer_id >= 0) {
				feedback_line("You cannot leave a trainer battle.");
				return;
			}
			hp_snapshot();
			escapes++;
			if (has_type(&lead, 13) || speed(0) > speed(1) || roll(256) < 128 * speed(0) / speed(1) + 30 * escapes) {
				feedback_line("Got away safely.");
				beat(ESCAPED, 670);
			} else {
				feedback_line("Could not escape.");
				begin_round(NO_ATTACK, true);
			}
			return;
		}
		if (option == 1 && !bag_count()) {
			feedback_line("No usable items in your bag.");
			return;
		}
		menu = (int[]){ MOVES, BATTLE_BAG, SWITCH }[option];
		bag_page = 0;
		option = menu == MOVES ? min2(move_index, page_size() - 1) : 0;
		return;
	}
	if (menu == MOVES) {
		int choices[4];
		bool empty = !available(&lead, choices);
		if (!lead.pp[option] && !empty) {
			feedback_line("That move is out of PP.");
			return;
		}
		move_index = option;
		begin_round(empty ? LAST_PUSH : option, false);
		advance_turn();
		return;
	}
	if (menu == BATTLE_BAG) {
		int item = bag_item(bag_page * 6 + option);
		if (item < 0) {
			return;
		}
		if (items[item].effect == CAPSULE) {
			catch_wild(item);
			return;
		}
		medicine = item;
		bag_choice = option;
		menu = TREAT_TEAM;
		option = 0;
		feedback_line("Choose a partner to treat.");
		return;
	}
	if (menu == TREAT_TEAM) {
		hp_snapshot();
		if (!use_medicine(medicine, option)) {
			feedback_line("That would have no effect.");
			return;
		}
		begin_round(NO_ATTACK, true);
		return;
	}
	if (!option || !roster.team[option].hp) {
		feedback_line("Choose another healthy teammate.");
		return;
	}
	change_battler(option);
	play_clip(&call, cry[lead.id], false);
	move_index = 0;
	hp_snapshot();
	if (menu == FREE_SWITCH) {
		next_opponent();
		return;
	}
	snprintf(feedback, sizeof feedback, "Go, %.28s!", species[lead.id].name);
	if (menu == REPLACE) {
		if (!enemy.hp) {
			if (trainer_id >= 0 && party_index + 1 < trainers[trainer_id].n) {
				next_opponent();
			} else {
				continue_match();
			}
		} else {
			beat(SWITCH_IN, 710);
		}
		return;
	}
	begin_round(NO_ATTACK, true);
}
#include "arena.h"
#endif // BATTLE_H
