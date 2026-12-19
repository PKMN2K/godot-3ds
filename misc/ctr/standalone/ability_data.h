/**************************************************************************/
/*  ability_data.h                                                        */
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

#ifndef ABILITY_DATA_H
#define ABILITY_DATA_H

// MTE7 uses little records in the loaded world, with no project pointers or
// executable scripts. Order is the wire contract with ability_rules.gd.
enum RuleEvent {
	AE_ENTER,
	AE_LEAVE,
	AE_BEFORE,
	AE_OUTGOING,
	AE_INCOMING,
	AE_HIT,
	AE_HURT,
	AE_KO,
	AE_THRESHOLD,
	AE_STATUS,
	AE_END,
	AE_WEATHER,
	AE_TERRAIN,
	AE_MAP,
	AE_STEP,
	AE_ENCOUNTER,
	AE_FISHING,
	AE_WILD
};
enum { AL_ALWAYS,
	AL_TURN,
	AL_ENTRY,
	AL_BATTLE };
enum { AT_HP_LE,
	AT_HP_GT,
	AT_FOE_HP_LE,
	AT_FOE_HP_GT,
	AT_TYPE,
	AT_FOE_TYPE,
	AT_STATUS,
	AT_FOE_STATUS,
	AT_WEATHER,
	AT_TERRAIN,
	AT_BATTLE,
	AT_MOVE,
	AT_CATEGORY,
	AT_CONTACT,
	AT_CRITICAL,
	AT_MATCH,
	AT_TIME };
enum { AA_RAISE,
	AA_LOWER,
	AA_INFLICT,
	AA_CURE,
	AA_HEAL,
	AA_CHIP,
	AA_WEATHER,
	AA_TERRAIN,
	AA_BOOST,
	AA_REDUCE,
	AA_RATE,
	AA_PP,
	AA_ATTRACT,
	AA_HIGH_LEVEL,
	AA_DETER,
	AA_SYNC,
	AA_ITEMS,
	AA_CHARM };
typedef struct {
	uint8_t op, a, b, c;
} Instruction;
typedef struct {
	uint8_t event, chance, limit, any, threshold, tests, effects, reserved;
	Instruction lines[];
} AbilityRule;
static const AbilityRule *next_rule(const AbilityRule *r) {
	return (const AbilityRule *)(r->lines + r->tests + r->effects);
}
static bool valid_ability_test(const Instruction *line, int event) {
	int op = line->op, a = line->a;
	if (line->b || line->c ||
			(event >= AE_MAP && (op == AT_FOE_HP_LE || op == AT_FOE_HP_GT || op == AT_FOE_TYPE || op == AT_FOE_STATUS || op == AT_BATTLE)) ||
			(op >= AT_MOVE && op <= AT_MATCH && (event < AE_BEFORE || event > AE_KO || (event == AE_BEFORE && op >= AT_CRITICAL)))) {
		return false;
	}
	switch (op) {
		case AT_HP_LE:
		case AT_HP_GT:
		case AT_FOE_HP_LE:
		case AT_FOE_HP_GT:
			return a >= 1 && a <= 100;
		case AT_TYPE:
		case AT_FOE_TYPE:
		case AT_MOVE:
			return a < num_types;
		case AT_STATUS:
		case AT_FOE_STATUS:
		case AT_WEATHER:
			return a <= 5;
		case AT_TERRAIN:
			return a <= (event >= AE_MAP ? 6 : 10);
		case AT_BATTLE:
		case AT_CONTACT:
		case AT_CRITICAL:
		case AT_TIME:
			return a <= 1;
		case AT_CATEGORY:
		case AT_MATCH:
			return a <= 2;
		default:
			return false;
	}
}
static bool valid_ability_action(const Instruction *line, int event) {
	int op = line->op, a = line->a, b = line->b, c = line->c;
	if (event == AE_WILD) {
		return op >= AA_ATTRACT && op <= AA_CHARM && !b && !c && (op == AA_ATTRACT ? a < num_types : !a);
	}
	if (event == AE_ENCOUNTER || event == AE_FISHING) {
		return op == AA_RATE && a <= 200 && !b && !c;
	}
	if (event >= AE_MAP && op != AA_HEAL && op != AA_CURE && op != AA_PP) {
		return false;
	}
	if (op <= AA_CHIP && (a > 1 || (a && (event == AE_KO || event >= AE_MAP)))) {
		return false;
	}
	switch (op) {
		case AA_RAISE:
		case AA_LOWER:
			return b >= 1 && b <= 5 && c >= 1 && c <= 6;
		case AA_INFLICT:
			return b >= 1 && b <= 5 && !c;
		case AA_CURE:
			return !b && !c;
		case AA_HEAL:
		case AA_CHIP:
			return b >= 1 && b <= 100 && !c;
		case AA_WEATHER:
			return a <= 5 && !b && !c;
		case AA_TERRAIN:
			return a <= 10 && !b && !c;
		case AA_BOOST:
		case AA_REDUCE:
			return (event == AE_OUTGOING || event == AE_INCOMING) && a >= 1 && a <= 100 && !b && !c;
		case AA_PP:
			return event >= AE_MAP && a >= 1 && a <= 99 && !b && !c;
		default:
			return false;
	}
}
static bool read_rules(Ability *ability) {
	ability->count = bounded(0, 8);
	ability->rules = cursor;
	for (int i = 0; i < ability->count; i++) {
		const AbilityRule *r = static_cast<const AbilityRule *>(take(sizeof(AbilityRule)));
		if (!r || r->event > AE_WILD || !r->chance || r->chance > 100 || r->limit > AL_BATTLE ||
				(r->event >= AE_MAP && r->limit) || r->any > 1 || !r->threshold || r->threshold >= 100 ||
				r->reserved || r->tests > 6 || !r->effects || r->effects > 6 || !take((r->tests + r->effects) * sizeof(Instruction))) {
			return false;
		}
		for (int j = 0; j < r->tests + r->effects; j++) {
			if (j < r->tests ? !valid_ability_test(r->lines + j, r->event) : !valid_ability_action(r->lines + j, r->event)) {
				return false;
			}
		}
	}
	return !failures;
}

#endif // ABILITY_DATA_H
