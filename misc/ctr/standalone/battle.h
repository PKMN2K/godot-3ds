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
static int phase, nextBeat, action[2], activeSide;
static const Text conditions[] = { "", "SLP", "PAR", "FRZ", "BRN", "PSN" };
static const Move fallback = { .name = "Last Push", .power = 50, .accuracy = 100, .type = -1 };
static Partner *battler(int side) {
	return side ? &enemy : &lead;
}
static int stat_value(const Partner *p, int which, int stage) {
	const Species *s = species + p->id;
	int base = (int[]){ 0, s->atk, s->def, s->spa, s->spd, s->speed }[which];
	int raw = (2 * base + 15) * p->level / 100 + 5;
	const Nature *n = natures + p->nature;
	raw = raw * (n->up == which ? 110 : n->down == which ? 90
														 : 100) /
			100;
	const Ability *a = ability_of(p);
	if (a->effect == STAT_BOOST && a->argument == which) {
		raw = raw * (100 + a->percent) / 100;
	}
	int result = raw * (2 + max2(0, stage)) / (2 + max2(0, -stage));
	if (which == 5 && p->condition == PARALYZED) {
		result /= 4;
	}
	return max2(1, result);
}
static int speed(int side) {
	return stat_value(battler(side), 5, stages[side][5]);
}
static bool has_type(const Partner *p, int type) {
	const int *ids = species[p->id].types_id;
	return type >= 0 && (ids[0] == type || ids[1] == type);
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
	const int *ids = species[p->id].types_id;
	return matchup[type][ids[0]] * (ids[1] < 0 ? 2 : matchup[type][ids[1]]);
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
		*stat = bound(*stat + m->change, -6, 6);
	}
	if (set_status(p, m->condition)) {
		trigger_ability(target, AE_STATUS);
	}
}
static int damage(int side, const Move *m, int match, bool critical, int variance) {
	Partner *p = battler(side), *d = battler(1 - side);
	if (!match || !m->power || m->category == 2) {
		return 0;
	}
	int stat = m->category == 1 ? 3 : 1;
	int boost = stages[side][stat], guard = stages[1 - side][stat + 1];
	int attack = stat_value(p, stat, critical ? max2(0, boost) : boost);
	int defense = stat_value(d, stat + 1, critical ? min2(0, guard) : guard);
	int64_t result = (int64_t)(2 * p->level / 5 + 2) * m->power * attack / defense / 50 + 2;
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
	if (defender->argument == m->type && defender->effect == TYPE_RESIST) {
		result = result * (100 - defender->percent) / 100;
	}
	if (p->condition == BURNED && m->category == 0) {
		result /= 2;
	}
	return result > 1000000 ? 1000000 : max2(1, (int)result);
}
static void execute_move(int side) {
	Partner *p = battler(side), *d = battler(1 - side);
	if (!can_move(p)) {
		snprintf(feedback, sizeof feedback, "%.18s cannot act (%s).", species[p->id].name, conditions[p->condition]);
		return;
	}
	const Move *m = selected(side);
	if (action[side] >= 0) {
		p->pp[action[side]]--;
		if (!side) {
			used_move((int)(m - moves));
		}
	}
	ability_event(side, AE_BEFORE, m, 0, false, 0);
	strikeFrame = frame;
	activeSide = side;
	if (roll(100) >= m->accuracy) {
		snprintf(feedback, sizeof feedback, "%.23s missed.", m->name);
		return;
	}
	int match = m->category == 2 ? 4 : effectiveness(m->type, d);
	bool critical = m->power && m->category != 2 && ability_of(d)->effect != CRIT_GUARD && !roll(16);
	int amount = damage(side, m, match, critical, 85 + roll(16));
	if (amount) {
		amount = ability_event(side, AE_OUTGOING, m, match, critical, amount);
		amount = ability_event(!side, AE_INCOMING, m, match, critical, amount);
		if (!amount) {
			match = 0;
		}
	}
	int dealt = min2(d->hp, amount);
	int before = d->hp;
	d->hp -= dealt;
	hp_response(!side, before, &(RuleChain){ 0 });
	if (d->condition == FROZEN && m->type == FIRE_TYPE && dealt) {
		d->condition = HEALTHY;
	}
	if (dealt && m->drain) {
		p->hp = min2(ceiling_hp(p), p->hp + max2(1, (dealt * m->drain + 2048) / 4096));
	}
	int prior_hp = p->hp;
	if (dealt && m->recoil) {
		p->hp = max2(0, p->hp - max2(1, (dealt * m->recoil + 2048) / 4096));
	}
	if (m == &fallback) {
		p->hp = max2(0, p->hp - max2(1, ceiling_hp(p) / 4));
	}
	hp_response(side, prior_hp, &(RuleChain){ 0 });
	if (match) {
		secondary(side, m);
	}
	if (dealt) {
		ability_event(side, AE_HIT, m, match, critical, dealt);
		ability_event(!side, AE_HURT, m, match, critical, dealt);
		if (!d->hp) {
			ability_event(side, AE_KO, m, match, critical, dealt);
		}
	}
	Text modifier = !match ? "Immune" : match > 4 ? "Strong"
			: match < 4							  ? "Resisted"
			: critical							  ? "Critical"
												  : "";
	if (m->category == 2) {
		snprintf(feedback, sizeof feedback, "%.14s used %.23s.", species[p->id].name, m->name);
	} else {
		snprintf(feedback, sizeof feedback, "%.13s  %.15s  -%d HP  %s", species[p->id].name, m->name, dealt, modifier);
	}
}
static void level_up(Partner *p) {
	int old = ceiling_hp(p), n = usable(p->id, p->level);
	p->xp -= growth(p->level);
	p->level++;
	int acquired = usable(p->id, p->level) - n;
	int count = slots(p);
	if (acquired) {
		int skip = max2(0, min2(n, 4) + acquired - 4);
		for (int i = 0; i < count; i++) {
			p->pp[i] = i + acquired >= count ? technique(p, i)->pp : p->pp[i + skip];
		}
	}
	if (p->hp) {
		p->hp += ceiling_hp(p) - old;
	}
	if (p->level == 100) {
		p->xp = 0;
	}
}
static void finish_round(void) {
	clear_turn_limits();
	phase = 0;
	menu = COMMAND;
	option = 0;
	if (!lead.hp) {
		for (int i = 1; i < team_size(); i++) {
			if (roster.team[i].hp) {
				menu = REPLACE;
				option = i;
				feedback_line("Send out a teammate.");
				return;
			}
		}
		if (trainer_id >= 0 && match[trainer_id][3]) {
			play_clip(&music, match[trainer_id][3], false);
		}
		game.map = home;
		game.x = maps[home].x;
		game.y = maps[home].y;
		rest_team();
		say("Rested", "Your party returned home to recover.", FIELD);
		return;
	}
	if (enemy.hp) {
		return;
	}
	History *h = journey.partners;
	h->defeated[enemy.id / 32] |= 1u << (enemy.id % 32);
	int previous = lead.level;
	int gain = lead.level == 100 ? 0 : max2(1, species[enemy.id].reward * enemy.level * (trainer_id >= 0 ? 3 : 2) / 14);
	lead.xp += gain;
	while (lead.level < 100 && lead.xp >= growth(lead.level)) {
		level_up(&lead);
	}
	if (lead.level > previous) {
		h->pending = 1;
		h->friendship = min2(255, h->friendship + 5 * (lead.level - previous));
	}
	char line[512];
	int len = snprintf(line, sizeof line, "%.24s earned %d XP.", species[lead.id].name, gain);
	if (lead.level != previous) {
		len += snprintf(line + len, sizeof line - len, "\nReached level %d!", lead.level);
	}
	if (trainer_id >= 0) {
		Trainer *t = trainers + trainer_id;
		if (++party_index < t->n) {
			next_trainer();
			say("Battle", line, BATTLE);
			return;
		}
		game.won[trainer_id] = 1;
		if (match[trainer_id][2]) {
			play_clip(&music, match[trainer_id][2], false);
		}
		game.coins = min2(99999999, game.coins + t->reward);
		snprintf(note, sizeof note, "%s\nReceived %d coins.\n%s", line, t->reward, t->after);
		snprintf(heading, sizeof heading, "%s", t->name);
		mode = MESSAGE;
		follow = FIELD;
		page = 0;
	} else {
		say("Victory", line, FIELD);
	}
	if (h->wins < 65535) {
		h->wins++;
	}
	evolution_pending = (1u << EVO_WIN) | (h->pending ? 1u << EVO_LEVEL : 0u) | (trainer_id >= 0 ? 1u << EVO_EVENT : 0u);
	for (int i = 0; i < team_size(); i++) {
		journey.partners[i].pending = 0;
	}
}
static void begin_round(int slot, bool usedItem) {
	int options[4];
	int total = available(&enemy, options);
	action[0] = slot;
	action[1] = total ? options[roll(total)] : LAST_PUSH;
	int a = selected(0)->priority, b = selected(1)->priority;
	enemyFirst = usedItem || b > a || (a == b && (speed(1) > speed(0) || (speed(1) == speed(0) && roll(2))));
	phase = usedItem ? 2 : 1;
	nextBeat = frame + (usedItem ? 14 : 0);
}
static void advance_turn(void) {
	if (frame < nextBeat) {
		return;
	}
	if (!lead.hp || !enemy.hp || phase == 4) {
		finish_round();
		return;
	}
	if (phase <= 2) {
		execute_move(phase == 1 ? enemyFirst : (action[0] == NO_ATTACK ? 1 : !enemyFirst));
		phase++;
		nextBeat = frame + 15;
		return;
	}
	for (int i = 0; i < 2; i++) {
		Partner *p = battler(i);
		if (p->condition == BURNED || p->condition == POISONED) {
			int hp = p->hp;
			p->hp = max2(0, p->hp - max2(1, ceiling_hp(p) / 8));
			hp_response(i, hp, &(RuleChain){ 0 });
		}
	}
	for (int i = 0; i < 2; i++) {
		trigger_ability(i, AE_END);
	}
	if (!lead.hp || !enemy.hp) {
		phase = 4;
		nextBeat = frame + 8;
	} else {
		finish_round();
	}
}
static void catch_wild(int item) {
	if (trainer_id >= 0) {
		feedback_line("You cannot capture a trainer's partner.");
		return;
	}
	if (roster.count >= MAX_SPECIES) {
		feedback_line("Storage is full.");
		return;
	}
	int max = ceiling_hp(&enemy);
	int rate = max2(1, species[enemy.id].catch_rate * (3 * max - 2 * enemy.hp) / (3 * max));
	if (enemy.condition) {
		rate = rate * ((enemy.condition == SLEEPING || enemy.condition == FROZEN) ? 5 : 3) / 2;
	}
	game.stock[item]--;
	int limit = rate >= 255 ? 65536 : (int)(65536.f * powf(rate / 255.f, .1875f));
	for (int i = 0; i < 4; i++) {
		if (roll(65536) >= limit) {
			feedback_line("It broke free!");
			begin_round(NO_ATTACK, true);
			return;
		}
	}
	init_history(roster.count, enemy.id, rng);
	roster.team[roster.count++] = enemy;
	game.seen[enemy.id] = max2(game.seen[enemy.id], enemy.level);
	say(species[enemy.id].name, roster.count <= 6 ? "Joined your party." : "Your party is full. Sent to storage.", FIELD);
}
static int page_size(void) {
	if (menu == MOVES) {
		return slots(&lead);
	}
	if (menu == SWITCH || menu == REPLACE) {
		return team_size();
	}
	return menu == BATTLE_BAG ? 2 : 4;
}
static void commands(uint32_t pressed, int tx, int ty) {
	if (phase) {
		advance_turn();
		return;
	}
	int count = page_size();
	if (pressed & KEY_TOUCH) {
		if (ty >= 204) {
			pressed |= KEY_B;
		} else if (ty >= 56 && ty < 56 + ((count + 1) / 2) * 48) {
			int i = ((ty - 56) / 48) * 2 + (tx >= 160);
			if (i < count) {
				option = i;
				pressed |= KEY_A;
			}
		}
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
		if (menu != COMMAND) {
			menu = COMMAND;
			option = 0;
			return;
		}
		option = 3;
	}
	if (!(pressed & KEY_A)) {
		return;
	}
	if (menu == COMMAND) {
		if (option == 3) {
			if (trainer_id >= 0) {
				feedback_line("Finish the trainer battle first.");
				return;
			}
			if (speed(0) > speed(1) || roll(256) < 128 * speed(0) / speed(1) + 30 * (++escapes)) {
				mode = FIELD;
				return;
			}
			feedback_line("Could not escape.");
			begin_round(NO_ATTACK, true);
			return;
		}
		menu = (int[]){ MOVES, BATTLE_BAG, SWITCH }[option];
		option = menu == MOVES ? move_index : 0;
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
		int item = first_item(option);
		if (item < 0) {
			feedback_line("No matching item in your bag.");
			return;
		}
		if (option) {
			catch_wild(item);
			return;
		}
		if (lead.hp >= ceiling_hp(&lead)) {
			feedback_line("Already at full health.");
			return;
		}
		game.stock[item]--;
		lead.hp = min2(lead.hp + 20, ceiling_hp(&lead));
		feedback_line("Restored health.");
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
	if (menu == REPLACE) {
		finish_round();
		return;
	}
	feedback_line("Changed partners.");
	begin_round(NO_ATTACK, true);
}

#endif // BATTLE_H
