/**************************************************************************/
/*  ability_checks.c                                                      */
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

// Dedicated ARM fixture. The production make target only compiles game.c.
static int tests_run, problem;
#define REQUIRE(cond)            \
	do {                         \
		++tests_run;             \
		if (!(cond) && !problem) \
			problem = __LINE__;  \
	} while (0)
static void verify_rules(void) {
	// This build instruments the actual Ability Lab project on the ARM CPU.
	// Pin the HP stat for the exact 50% threshold and fractional healing checks.
	memset(lead.training.iv, 15, sizeof lead.training.iv);
	restore_partner(&lead);
	REQUIRE(ability_of(&lead)->count == 4);
	lead.pp[0] = 3;
	trigger_ability(0, AE_MAP);
	REQUIRE(lead.pp[0] == 5);
	trainer_id = 0;
	party_index = 0;
	challenge(1, 6, NULL);
	REQUIRE(stages[1][1] == -1);
	REQUIRE(ability_of(&enemy)->count == 2);
	REQUIRE(battle_weather == 1 && battle_terrain == 8);
	REQUIRE(ability_event(0, AE_INCOMING, moves, 4, 0, 30) == 15);
	REQUIRE(lead.condition == HEALTHY);
	ability_event(1, AE_HURT, moves + 1, 4, 0, 4);
	REQUIRE(lead.condition == HEALTHY && stages[1][1] == -1);
	ability_event(1, AE_HURT, moves, 4, 0, 4);
	REQUIRE(lead.condition == PARALYZED && stages[1][1] == 1);
	ability_event(1, AE_HURT, moves, 4, 0, 4);
	REQUIRE(stages[1][1] == 1);
	clear_turn_limits();
	ability_event(1, AE_HURT, moves, 4, 0, 4);
	REQUIRE(stages[1][1] == 3);
	Ability *a = abilities + species[lead.id].abilities[0];
	Ability *d = abilities + species[enemy.id].abilities[0];
	d->count = 0;
	static const uint8_t rules[] = {
		AE_ENTER, 100, AL_BATTLE, 0, 33, 0, 1, 0, AA_LOWER, 1, 1, 1,
		AE_LEAVE, 100, 0, 0, 33, 0, 1, 0, AA_CURE, 0, 0, 0,
		AE_BEFORE, 100, AL_ENTRY, 0, 33, 0, 1, 0, AA_RAISE, 0, 2, 2,
		AE_STEP, 100, 0, 0, 33, 0, 1, 0, AA_HEAL, 0, 10, 0,
		AE_ENCOUNTER, 100, 0, 0, 33, 0, 1, 0, AA_RATE, 50, 0, 0,
		AE_THRESHOLD, 100, AL_BATTLE, 0, 50, 0, 1, 0, AA_HEAL, 0, 25, 0,
		AE_STATUS, 100, 0, 0, 33, 0, 1, 0, AA_CURE, 0, 0, 0,
		AE_HIT, 100, 0, 1, 33, 2, 1, 0, AT_MOVE, 14, 0, 0, AT_CONTACT, 1, 0, 0, AA_CHIP, 1, 100, 0
	};
	a->count = 8;
	a->rules = rules;
	memset(stages, 0, sizeof stages);
	open_battle(true);
	REQUIRE(stages[1][1] == -1);
	ability_event(0, AE_BEFORE, moves, 4, 0, 0);
	ability_event(0, AE_BEFORE, moves, 4, 0, 0);
	REQUIRE(stages[0][2] == 2);
	roster.count = 2;
	roster.team[1] = new_member(1, 4);
	change_battler(1);
	REQUIRE(roster.team[1].condition == HEALTHY);
	REQUIRE(stages[0][2] == 0);
	change_battler(1);
	REQUIRE(stages[1][1] == -1);
	ability_event(0, AE_BEFORE, moves, 4, 0, 0);
	REQUIRE(stages[0][2] == 2);
	REQUIRE(ability_event(0, AE_ENCOUNTER, NULL, 0, 0, 80) == 40);
	lead.hp = 10;
	{
		RuleChain chain{};
		hp_response(0, 13, &chain);
	}
	REQUIRE(lead.hp == 15);
	lead.hp = 10;
	{
		RuleChain chain{};
		hp_response(0, 13, &chain);
	}
	REQUIRE(lead.hp == 10);
	trigger_ability(0, AE_STEP);
	REQUIRE(lead.hp == 12);
	REQUIRE(set_status(&lead, PARALYZED));
	trigger_ability(0, AE_STATUS);
	REQUIRE(lead.condition == HEALTHY);
	ability_event(0, AE_HIT, moves, 4, 0, 8);
	REQUIRE(enemy.hp == 1);
	open_battle(true);
	REQUIRE(stages[1][1] == -2);
	static const uint8_t chain[] = {
		AE_END, 100, 0, 0, 33, 0, 1, 0, AA_WEATHER, 1, 0, 0,
		AE_WEATHER, 100, 0, 0, 33, 0, 1, 0, AA_TERRAIN, 7, 0, 0,
		AE_TERRAIN, 100, 0, 0, 33, 0, 1, 0, AA_WEATHER, 2, 0, 0,
		AE_OUTGOING, 100, 0, 0, 33, 1, 1, 0, AT_MATCH, 2, 0, 0, AA_BOOST, 50, 0, 0,
		AE_KO, 100, 0, 0, 33, 0, 1, 0, AA_RAISE, 0, 5, 3
	};
	a->rules = chain;
	a->count = 5;
	trigger_ability(0, AE_END);
	REQUIRE(battle_weather == 2 && battle_terrain == 7);
	REQUIRE(ability_event(0, AE_OUTGOING, moves, 8, 0, 40) == 60);
	REQUIRE(ability_event(0, AE_OUTGOING, moves, 4, 0, 40) == 40);
	enemy.hp = 0;
	trigger_ability(0, AE_KO);
	REQUIRE(stages[0][5] == 3);
	// Status immunity, probability boundaries and the encounter-rate cap.
	lead.condition = HEALTHY;
	a->effect = STATUS_GUARD;
	a->argument = POISONED;
	REQUIRE(!set_status(&lead, POISONED));
	a->effect = NO_EFFECT;
	static const uint8_t chance[] = {
		AE_ENCOUNTER, 30, 0, 0, 33, 0, 1, 0, AA_RATE, 200, 0, 0
	};
	a->rules = chance;
	a->count = 1;
	for (int wanted = 29; wanted <= 30; wanted++) {
		uint32_t seed = 0;
		do {
			rng = ++seed;
		} while (roll(100) != wanted);
		rng = seed;
		REQUIRE(ability_event(0, AE_ENCOUNTER, NULL, 0, false, 80) == (wanted == 29 ? 100 : 80));
	}
	static const uint8_t illuminate[] = {
		AE_ENCOUNTER, 100, 0, 0, 33, 0, 1, 0, AA_RATE, 200, 0, 0
	};
	static const uint8_t quiet[] = {
		AE_ENCOUNTER, 100, 0, 0, 33, 0, 1, 0, AA_RATE, 50, 0, 0
	};
	int prev_travel = travel, prev_item = journey.partners[0].held;
	bool adaptive = maps[game.map].adaptive;
	maps[game.map].adaptive = true;
	Item original = items[0];
	journey.partners[0].held = 0;
	travel = 3;
	a->rules = illuminate;
	REQUIRE(modified_rate(13) == 20);
	REQUIRE(ability_event(0, AE_FISHING, NULL, 0, false, 49) == 49);
	items[0].effect = HOLD;
	items[0].param = CLEANSE_TAG;
	journey.partners[0].held = 1;
	REQUIRE(modified_rate(13) == 6);
	a->rules = quiet;
	REQUIRE(modified_rate(13) == 6);
	journey.partners[0].held = 0;
	REQUIRE(modified_rate(13) == 4);
	travel = 0;
	REQUIRE(modified_rate(13) == 6);
	travel = prev_travel;
	journey.partners[0].held = prev_item;
	items[0] = original;
	maps[game.map].adaptive = adaptive;
	static const uint8_t wild[] = {
		AE_WILD, 50, 0, 0, 33, 0, 6, 0,
		AA_ATTRACT, 1, 0, 0, AA_HIGH_LEVEL, 0, 0, 0, AA_DETER, 0, 0, 0,
		AA_SYNC, 0, 0, 0, AA_ITEMS, 0, 0, 0, AA_CHARM, 0, 0, 0
	};
	a->rules = wild;
	for (int ticket = 0; ticket < 100; ticket++) {
		uint32_t seed = 0;
		do {
			rng = ++seed;
		} while (roll(100) != ticket);
		uint32_t after = rng;
		rng = seed;
		int expected = 2 | WILD_HIGH | WILD_DETER | WILD_SYNC | WILD_ITEMS | WILD_CHARM;
		REQUIRE(wild_traits() == (ticket < 50 ? expected : 0) && rng == after);
	}
	{
		const Instruction instruction{ AA_ATTRACT, uint8_t(num_types - 1), 0, 0 };
		REQUIRE(valid_ability_action(&instruction, AE_WILD));
	}
	{
		const Instruction instruction{ AA_ATTRACT, uint8_t(num_types), 0, 0 };
		REQUIRE(!valid_ability_action(&instruction, AE_WILD));
	}
	{
		const Instruction instruction{ AA_CHARM, 1, 0, 0 };
		REQUIRE(!valid_ability_action(&instruction, AE_WILD));
	}
	{
		const Instruction instruction{ AA_SYNC, 0, 0, 0 };
		REQUIRE(!valid_ability_action(&instruction, AE_ENTER));
	}
	{
		const Instruction instruction{ AA_ITEMS, 0, 0, 0 };
		REQUIRE(!valid_ability_action(&instruction, AE_ENCOUNTER));
	}
	{
		const Instruction instruction{ AA_RATE, 100, 0, 0 };
		REQUIRE(!valid_ability_action(&instruction, AE_WILD));
	}
	static const uint8_t suction[] = {
		AE_FISHING, 100, 0, 0, 33, 0, 1, 0, AA_RATE, 200, 0, 0
	};
	a->rules = suction;
	REQUIRE(!wild_traits());
	REQUIRE(ability_event(0, AE_FISHING, NULL, 0, false, 49) == 98);
	REQUIRE(ability_event(0, AE_FISHING, NULL, 0, false, 69) == 100);
	REQUIRE(ability_event(0, AE_ENCOUNTER, NULL, 0, false, 49) == 49);
	{
		const Instruction instruction{ AA_PP, 1, 0, 0 };
		REQUIRE(!valid_ability_action(&instruction, AE_FISHING));
	}
	{
		const Instruction instruction{ AA_CHIP, 1, 10, 0 };
		REQUIRE(!valid_ability_action(&instruction, AE_STEP));
	}
	{
		const Instruction instruction{ AT_MOVE, 255, 0, 0 };
		REQUIRE(!valid_ability_test(&instruction, AE_HIT));
	}
	{
		const Instruction instruction{ AA_RAISE, 0, 0, 1 };
		REQUIRE(!valid_ability_action(&instruction, AE_ENTER));
	}
	{
		const Instruction instruction{ AA_RAISE, 1, 5, 7 };
		REQUIRE(!valid_ability_action(&instruction, AE_ENTER));
	}
	{
		const Instruction instruction{ AA_BOOST, 50, 0, 0 };
		REQUIRE(!valid_ability_action(&instruction, AE_END));
	}
	{
		const Instruction instruction{ AA_HEAL, 1, 20, 0 };
		REQUIRE(!valid_ability_action(&instruction, AE_KO));
	}
	{
		const Instruction instruction{ AA_RATE, 201, 0, 0 };
		REQUIRE(!valid_ability_action(&instruction, AE_ENCOUNTER));
	}
	char result[100];
	if (problem) {
		snprintf(result, 100, "Failed on line %d of ability_checks.c.", problem);
	} else {
		snprintf(result, 100, "All %d ARM checks passed.", tests_run);
	}
	say(problem ? "Ability check failed" : "Abilities passed", result, FIELD);
}
extern "C" int play(Pixel *upper, Pixel *lower, uint32_t held, int tx, int ty) {
	int r = application_play(upper, lower, 0, -1, -1);
	if (frame == 6) {
		verify_rules();
	}
	return r;
}
