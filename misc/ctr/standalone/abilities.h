/**************************************************************************/
/*  abilities.h                                                           */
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

#ifndef ABILITIES_H
#define ABILITIES_H

// Only the active battlers run rules. Keep counters outside Partner so
// switching, saving, catching and evolving cannot leak temporary effects.
typedef struct {
	uint8_t used[4];
} ActivationLimits;
static ActivationLimits party_limits[6], rival_limits;
static int battle_weather, battle_terrain;
static char ability_line[2][64];
static int ability_until[2], field_until;
static const Text weather_names[] = { "Clear", "Rain", "Sun", "Snow", "Sandstorm", "Fog" };
static const Text terrain_names[] = { "Lawn", "Path", "Sand", "Stone", "Water", "Bridge", "Tall grass", "Electric", "Grassy", "Misty", "Psychic" };
static int tile_terrain(void) {
	const Cell *c = cell(&maps[game.map], game.x, game.y);
	return c->detail == 11 ? 6 : ground_kind[c->ground] - 1;
}
static bool set_status(Partner *p, int condition, bool corrosive = false) {
	int trait = sun_trait(p);
	if (trait == UltraRules::Comatose || (trait == UltraRules::WaterBubble && condition == BURNED) ||
			(trait == UltraRules::ShieldsDown && species[p->id].ability_form)) {
		return false;
	}
	const Ability *a = ability_of(p);
	if (!p->hp || !condition || p->condition || (a->effect == STATUS_GUARD && a->argument == (condition == BAD_POISON ? POISONED : condition))) {
		return false;
	}
	if ((mode == BATTLE && !has_type(p, 9) && (battle_terrain == 9 || (battle_terrain == 7 && condition == SLEEPING))) || (condition == FROZEN && mode == BATTLE && battle_weather == 2) || (condition == BURNED && has_type(p, FIRE_TYPE)) || ((condition == POISONED || condition == BAD_POISON) && !corrosive && (has_type(p, POISON_TYPE) || has_type(p, STEEL_TYPE))) ||
			(condition == PARALYZED && has_type(p, ELECTRIC_TYPE)) || (condition == FROZEN && has_type(p, ICE_TYPE))) {
		return false;
	}
	p->condition = condition;
	p->turns = condition == SLEEPING ? 1 + roll(3) : 0;
	return true;
}
typedef struct {
	int event, previous_hp, current_hp;
	const Move *move;
	int match, critical, value;
} AbilityEvent;

static bool ability_test(int side, const AbilityEvent *event, const Instruction *test) {
	Partner *p = battler(side), *other = battler(!side);
	bool field_rule = event->event >= AE_MAP;
	int a = test->a;
	switch (test->op) {
		case AT_HP_LE:
		case AT_HP_GT:
			return (p->hp * 100 <= ceiling_hp(p) * a) == (test->op == AT_HP_LE);
		case AT_FOE_HP_LE:
		case AT_FOE_HP_GT:
			return (other->hp * 100 <= ceiling_hp(other) * a) == (test->op == AT_FOE_HP_LE);
		case AT_TYPE:
			return has_type(p, a);
		case AT_FOE_TYPE:
			return has_type(other, a);
		case AT_STATUS:
			return p->condition == a || (p->condition == BAD_POISON && a == POISONED);
		case AT_FOE_STATUS:
			return other->condition == a || (other->condition == BAD_POISON && a == POISONED);
		case AT_WEATHER:
			return (field_rule ? weather[game.map] : battle_weather) == a;
		case AT_TERRAIN:
			return (field_rule ? tile_terrain() : battle_terrain) == a;
		case AT_BATTLE:
			return (trainer_id >= 0) == a;
		case AT_MOVE:
			return event->move && event->move->type == a;
		case AT_CATEGORY:
			return event->move && event->move->category == a;
		case AT_CONTACT:
			return event->move && event->move->contact == a;
		case AT_CRITICAL:
			return event->critical == a;
		case AT_MATCH:
			return (event->match < 4 ? 0 : event->match == 4 ? 1
															 : 2) == a;
		case AT_TIME: {
			int hour = osGetTime() / 3600000u % 24u;
			return (hour < 6 || hour >= 18) == a;
		}
	}
	return false;
}
static bool matches_rule(int side, const AbilityEvent *event, const AbilityRule *r) {
	if (r->event == AE_THRESHOLD) {
		int cutoff = ceiling_hp(battler(side)) * r->threshold;
		if (event->previous_hp * 100 <= cutoff || event->current_hp * 100 > cutoff) {
			return false;
		}
	}
	for (int i = 0; i < r->tests; i++) {
		bool pass = ability_test(side, event, r->lines + i);
		if (pass == r->any) {
			return pass;
		}
	}
	return !r->any || !r->tests;
}
// An action can trigger a status, threshold, weather or terrain response.
// Mark each rule before running its actions so cycles are bounded to 16 calls.
typedef struct {
	uint8_t fired[2];
} RuleChain;
static int resolve_abilities(int side, AbilityEvent event, RuleChain *chain);
static void hp_response(int side, int old, RuleChain *chain) {
	int hp = battler(side)->hp;
	if (hp && hp < old) {
		resolve_abilities(side, (AbilityEvent){ .event = AE_THRESHOLD, .previous_hp = old, .current_hp = hp }, chain);
	}
}
static void ability_action(int side, AbilityEvent *event, const Instruction *line, RuleChain *chain) {
	int op = line->op, a = line->a, b = line->b, c = line->c;
	int target = op <= AA_CHIP && a ? !side : side;
	Partner *p = battler(target);
	if (!p->hp) {
		return;
	}
	switch (op) {
		case AA_RAISE:
		case AA_LOWER:
			if (op == AA_LOWER && target != side && sun_trait(p) == UltraRules::FullMetalBody) {
				break;
			}
			stages[target][b] = bound(stages[target][b] + (op == AA_RAISE ? c : -c), -6, 6);
			break;
		case AA_INFLICT:
			if (set_status(p, b)) {
				resolve_abilities(target, (AbilityEvent){ .event = AE_STATUS }, chain);
			}
			break;
		case AA_CURE:
			p->condition = HEALTHY;
			p->turns = 0;
			break;
		case AA_HEAL:
			p->hp = min2(ceiling_hp(p), p->hp + max2(1, ceiling_hp(p) * b / 100));
			break;
		case AA_CHIP: {
			int old = p->hp;
			p->hp = max2(1, old - max2(1, ceiling_hp(p) * b / 100));
			hp_response(target, old, chain);
			break;
		}
		case AA_WEATHER:
		case AA_TERRAIN: {
			int *state = op == AA_WEATHER ? &battle_weather : &battle_terrain;
			if (*state != a) {
				*state = a;
				if (op == AA_WEATHER) {
					weather_left = 5;
				} else {
					terrain_left = 5;
				}
				AbilityEvent change = { .event = op == AA_WEATHER ? AE_WEATHER : AE_TERRAIN };
				resolve_abilities(side, change, chain);
				resolve_abilities(!side, change, chain);
			}
			break;
		}
		case AA_BOOST:
		case AA_REDUCE:
			if (event->value) {
				int factor = op == AA_BOOST ? 100 + a : 100 - a;
				event->value = factor ? bound(event->value * factor / 100, 1, 1000000) : 0;
			}
			break;
		case AA_RATE:
			event->value = bound(event->value * a / 100, 0, 100);
			break;
		case AA_ATTRACT:
			event->value = (event->value & ~WILD_TYPE_MASK) | (a + 1);
			break;
		case AA_HIGH_LEVEL:
			event->value |= WILD_HIGH;
			break;
		case AA_DETER:
			event->value |= WILD_DETER;
			break;
		case AA_SYNC:
			event->value |= WILD_SYNC;
			break;
		case AA_ITEMS:
			event->value |= WILD_ITEMS;
			break;
		case AA_CHARM:
			event->value |= WILD_CHARM;
			break;
		case AA_PP:
			for (int i = 0; i < slots(p); i++) {
				p->pp[i] = min2(technique(p, i)->pp, p->pp[i] + a);
			}
			break;
	}
}
static int resolve_abilities(int side, AbilityEvent event, RuleChain *chain) {
	Partner *holder = battler(side);
	if (!holder->hp) {
		return event.value;
	}
	const Ability *ability = ability_of(holder);
	ActivationLimits *limits = side ? &rival_limits : party_limits;
	const AbilityRule *rule = static_cast<const AbilityRule *>(ability->rules);
	for (int i = 0; i < ability->count; i++, rule = next_rule(rule)) {
		uint8_t bit = 1u << i;
		if (rule->event != event.event || (chain->fired[side] & bit) || (limits->used[rule->limit] & bit) ||
				!matches_rule(side, &event, rule) || (rule->chance < 100 && roll(100) >= rule->chance)) {
			continue;
		}
		chain->fired[side] |= bit;
		if (rule->limit) {
			limits->used[rule->limit] |= bit;
		}
		snprintf(ability_line[side], sizeof ability_line[side], "%.16s  /  %.26s", species[holder->id].name, ability->name);
		if (event.event >= AE_MAP) {
			field_until = frame + 60;
		} else {
			ability_until[side] = frame + 90;
		}
		for (int j = 0; j < rule->effects; j++) {
			ability_action(side, &event, rule->lines + rule->tests + j, chain);
		}
	}
	return event.value;
}
static int ability_event(int side, int event, const Move *move, int match, bool critical, int value) {
	RuleChain fresh = {};
	return resolve_abilities(side, (AbilityEvent){ .event = event, .move = move, .match = match, .critical = critical, .value = value }, &fresh);
}
static void trigger_ability(int side, int event) {
	ability_event(side, event, NULL, 0, false, 0);
}
static void open_battle(bool first) {
	memset(&rival_limits, 0, sizeof rival_limits);
	ability_until[1] = 0;
	if (first) {
		field_until = 0;
		memset(party_limits, 0, sizeof party_limits);
		ability_until[0] = 0;
		battle_weather = weather[game.map];
		battle_terrain = tile_terrain();
	}
	if (first || switching_in) {
		switching_in = false;
		if (speed(1) > speed(0)) {
			trigger_ability(1, AE_ENTER);
			trigger_ability(0, AE_ENTER);
			return;
		}
		trigger_ability(0, AE_ENTER);
	}
	trigger_ability(1, AE_ENTER);
}
static void change_battler(int position) {
	if (lead.hp) {
		trigger_ability(0, AE_LEAVE);
	}
	ActivationLimits tmp = party_limits[position];
	party_limits[position] = party_limits[0];
	party_limits[0] = tmp;
	party_limits[0].used[AL_ENTRY] = 0;
	if (lead.condition == BAD_POISON) {
		lead.turns = 0;
	}
	int bit = 1 << position;
	participants = (participants & ~bit) | ((participants & 1) ? bit : 0) | 1;
	guard_chain[0] = guarding[0] = 0;
	swap_partner(position);
	memset(stages[0], 0, sizeof stages[0]);
	// Wait until the next opposing combatant exists before applying entry effects.
	switching_in = !enemy.hp;
	if (!switching_in) {
		trigger_ability(0, AE_ENTER);
	}
}
static void clear_turn_limits(void) {
	for (int i = 0; i < 6; i++) {
		party_limits[i].used[AL_TURN] = 0;
	}
	rival_limits.used[AL_TURN] = 0;
}

#endif // ABILITIES_H
