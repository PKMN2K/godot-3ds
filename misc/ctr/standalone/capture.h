/**************************************************************************/
/*  capture.h                                                             */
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

#ifndef CAPTURE_H
#define CAPTURE_H

typedef struct {
	int item, shakes, success, critical, first;
} Capture;
static Capture attempt;
static float ball_bonus(int rule) {
	switch (rule) {
		case GREAT:
			return 1.5f;
		case ULTRA:
			return 2;
		case NET:
			return has_type(&enemy, 2) || has_type(&enemy, 11) ? 3 : 1;
		case DIVE:
			return wild_kind == SURF || wild_kind == FISH ? 3.5f : 1;
		case NEST:
			return enemy.level < 30 ? (41 - enemy.level) * .1f : 1;
		case REPEAT:
			return game.seen[enemy.id] ? 3 : 1;
		case TIMER:
			return fminf(4.f, 1.f + turns_done * (1229.f / 4096));
		case QUICK:
			return !turns_done ? 5 : 1;
		case DUSK: {
			int hour = osGetTime() / 3600000u % 24u;
			return wild_kind == CAVE || maps[game.map].backdrop == 2 || hour < 6 || hour >= 18 ? 3.5f : 1;
		}
		default:
			return 1;
	}
}
static float capture_rate(int rule) {
	if (rule == MASTER) {
		return 255;
	}
	int hp = ceiling_hp(&enemy);
	float status = enemy.condition == SLEEPING || enemy.condition == FROZEN ? 2.5f : enemy.condition ? 1.5f
																									 : 1.f;
	return fminf(255.f, species[enemy.id].catch_rate * (3 * hp - 2 * enemy.hp) * ball_bonus(rule) / (3 * hp) * status);
}
static int critical_threshold(float rate, int count) {
	int factor = count > 600 ? 5 : count > 450 ? 4
			: count > 300					   ? 3
			: count > 150					   ? 2
			: count > 30					   ? 1
											   : 0;
	return (int)(rate * factor / 12);
}
static Capture throw_result(int item) {
	int rule = items[item].param;
	float rate = capture_rate(rule);
	Capture result = { .item = item, .first = !game.seen[enemy.id] };
	result.critical = rule != MASTER && roll(256) < critical_threshold(rate, registered(true));
	int limit = rate >= 255 ? 65536 : (int)(65536.f * powf(rate / 255.f, 3.f / 16));
	int checks = result.critical ? 1 : 4;
	int passed = 0;
	while (passed < checks && roll(65536) < limit) {
		passed++;
	}
	result.success = passed == checks;
	result.shakes = result.critical ? 1 : min2(3, passed);
	return result;
}
static void catch_wild(int item) {
	if (trainer_id >= 0) {
		feedback_line("Trainer battles do not allow capture.");
		return;
	}
	if (roster.count >= MAX_SPECIES) {
		feedback_line("Storage is full.");
		return;
	}
	if (item < 0 || item >= num_items || items[item].effect != CAPSULE || game.stock[item] <= 0 || !enemy.hp) {
		return;
	}
	game.stock[item]--;
	lua_item(item);
	hp_snapshot();
	attempt = throw_result(item);
	snprintf(feedback, sizeof feedback, "You threw %.26s!", items[item].name);
	if (attempt.critical) {
		snprintf(detail_line, sizeof detail_line, "Critical throw!");
	}
	beat(THROW, 1110 + attempt.shakes * 440);
}
static void resolve_throw(void) {
	if (!attempt.success) {
		static const Text messages[] = { "It broke free!", "It got out!", "So close!", "Almost caught it!" };
		feedback_line(messages[attempt.shakes]);
		detail_line[0] = 0;
		beat(BREAK_OUT, 790);
		return;
	}
	reward_count = team_size();
	int slot = roster.count++;
	if (items[attempt.item].param == HEAL_BALL) {
		restore_partner(&enemy);
	}
	if (enemy.condition == BAD_POISON) {
		enemy.turns = 0;
	}
	record_location(&enemy);
	enemy.training.met_level = enemy.level;
	enemy.training.ball = attempt.item + 1;
	roster.team[slot] = enemy;
	init_history(slot, enemy.id, rng);
	journey.partners[slot].held = enemy_held;
	journey.partners[slot].gender = enemy_gender;
	game.seen[enemy.id] = max2(game.seen[enemy.id], enemy.level);
	lua_species(&enemy, "caught");
	snprintf(feedback, sizeof feedback, "Caught %.28s!", species[enemy.id].name);
	snprintf(detail_line, sizeof detail_line, "%s", slot < 6 ? "Joined your party." : "Party full. Sent to storage.");
	beat(REGISTER, attempt.first ? 2450 : 1450);
}

#endif // CAPTURE_H
