/**************************************************************************/
/*  battle_rewards.h                                                      */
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

#ifndef BATTLE_REWARDS_H
#define BATTLE_REWARDS_H

// Resolve rewards against the party that faced this opponent. In particular,
// the newly caught partner must never earn its own experience or effort yield.
static int reward_count, reward_index, learn_at, prior_level, learn_move, next_evolution;
static bool caught_rewards(void) {
	return captured && (phase == REWARDS || menu == LEARN);
}
static void pending_evolutions(void) {
	if (evolution_pending) {
		unsigned triggers = evolution_pending;
		evolution_pending = 0;
		if (evolve(triggers, -1)) {
			return;
		}
	}
	while (next_evolution < team_size()) {
		int i = next_evolution++;
		if (!journey.partners[i].pending) {
			continue;
		}
		journey.partners[i].pending = 0;
		if (i) {
			swap_partner(i);
		}
		bool done = evolve(1u << EVO_LEVEL, -1);
		if (i) {
			swap_partner(i);
		}
		if (done) {
			return;
		}
	}
}
static void end_match(bool win) {
	finish_search(win || captured);
	after_battle_pace();
	if (lead.condition == BAD_POISON) {
		lead.turns = 0;
	}
	phase = READY;
	menu = COMMAND;
	option = 0;
	if (win) {
		if (journey.partners[0].wins < 65535) {
			journey.partners[0].wins++;
		}
		evolution_pending = (1u << EVO_WIN) | (trainer_id >= 0 ? 1u << EVO_EVENT : 0);
	}
	next_evolution = 0;
	if (lead.hp) {
		if (journey.partners[0].pending) {
			evolution_pending |= 1u << EVO_LEVEL;
		}
		journey.partners[0].pending = 0;
	}
	if (mode != MESSAGE) {
		mode = FIELD;
		pending_evolutions();
	}
}
static int healthy_reserve(void) {
	for (int i = 1; i < team_size(); i++) {
		if (roster.team[i].hp) {
			return i;
		}
	}
	return -1;
}
static int loss_cost() {
	constexpr int cost[] = { 8, 16, 24, 36, 48, 64, 80, 100, 120 };
	int badges = 0, level = 1;
	for (int gate : policy.badges) {
		badges += condition_met(gate);
	}
	for (int i = 0; i < team_size(); i++) {
		level = max2(level, roster.team[i].level);
	}
	return min2(game.coins, cost[badges] * level);
}
static void defeat(void) {
	reset_search(true);
	if (trainer_id >= 0 && match[trainer_id][3]) {
		play_clip(&music, match[trainer_id][3], false);
	}
	phase = READY;
	menu = COMMAND;
	rest_team();
	travel = 0;
	bool standard = policy.enabled(BLACKOUT) && !(zone_rules[game.map].flags & ZoneRules::SAFE_LOSS);
	int cost = standard ? loss_cost() : 0;
	game.coins -= cost;
	game.map = standard ? checkpoint : home;
	reset_features();
	game.x = maps[game.map].x;
	game.y = maps[game.map].y;
	illuminated = false;
	locate();
	for (int i = 0; i < team_size(); i++) {
		journey.partners[i].pending = 0;
	}
	evolution_pending = 0;
	after_battle_pace();
	char msg[144];
	snprintf(msg, sizeof msg, "Returned to %.48s to recover. Lost %d coins.", maps[game.map].name, cost);
	say("Out of partners", msg, FIELD);
}
static void replace_lead(void) {
	int i = healthy_reserve();
	if (i < 0) {
		defeat();
		return;
	}
	phase = READY;
	menu = REPLACE;
	option = i;
	feedback_line("Send out a healthy partner.");
}
static void continue_match(void) {
	if (arena_active) {
		arena_after_rewards();
		return;
	}
	if (!lead.hp) {
		replace_lead();
		return;
	}
	if (trainer_id >= 0) {
		Trainer *t = trainers + trainer_id;
		if (party_index + 1 < t->n) {
			if (switch_style() && healthy_reserve() > 0) {
				phase = READY;
				menu = OFFER;
				option = 0;
				snprintf(feedback, sizeof feedback, "Next up: %.23s. Switch?", species[t->party[party_index + 1].id].name);
			} else {
				party_index++;
				next_trainer();
				play_clip(&call, cry[enemy.id], false);
			}
			return;
		}
		game.won[trainer_id] = 1;
		if (match[trainer_id][2]) {
			play_clip(&music, match[trainer_id][2], false);
		}
		game.coins = min2(99999999, game.coins + t->reward);
		lua_hook({ "trainer_win", { { MteLua::TRAINERS, trainer_id } } });
		char line[2048];
		snprintf(line, sizeof line, "Won %d coins!\n%.1950s", t->reward, t->after);
		say(t->name, line, FIELD);
	}
	end_match(!captured);
}
static int experience_gain(int i) {
	int gain = species[enemy.id].reward * enemy.level / 7;
	if (trainer_id >= 0) {
		gain = gain * 3 / 2;
	}
	if (!(participants & (1 << i))) {
		gain /= 2;
	}
	return max2(1, gain);
}
static void reward_message(int duration) {
	menu = COMMAND;
	option = 0;
	beat(REWARDS, duration);
}
static void advance_rewards(void) {
	while (reward_index < reward_count) {
		if (reward_index >= 0 && learn_at >= 0) {
			Partner *p = roster.team + reward_index;
			const Species *mon = species + p->id;
			while (learn_at < mon->n) {
				Technique learn = mon->learn[learn_at++];
				if (learn.level <= (uint32_t)prior_level || learn.level > (uint32_t)p->level || knows(p, learn.move)) {
					continue;
				}
				learn_move = learn.move;
				detail_line[0] = 0;
				if (slots(p) == 4) {
					phase = READY;
					menu = LEARN;
					option = 4;
					snprintf(feedback, sizeof feedback, "%.16s wants %.18s.", mon->name, moves[learn_move].name);
				} else {
					teach(p, slots(p), learn_move);
					snprintf(feedback, sizeof feedback, "%.16s learned %.18s!", mon->name, moves[learn_move].name);
					reward_message(1150);
				}
				return;
			}
		}
		if (++reward_index >= reward_count) {
			break;
		}
		int i = reward_index;
		Partner *p = roster.team + i;
		History *h = journey.partners + i;
		learn_at = -1;
		if (!p->hp || (!field_log.share && !(participants & (1 << i)))) {
			continue;
		}
		if (!captured && (participants & (1 << i))) {
			h->defeated[enemy.id / 32] |= 1u << (enemy.id % 32);
		}
		train(p, species + enemy.id);
		if (p->level == 100) {
			continue;
		}
		int gain = experience_gain(i);
		prior_level = p->level;
		p->xp += gain;
		while (p->level < 100 && p->xp >= growth(p)) {
			int old = ceiling_hp(p);
			p->xp -= growth(p);
			p->level++;
			p->hp += ceiling_hp(p) - old;
		}
		if (p->level == 100) {
			p->xp = 0;
		}
		snprintf(feedback, sizeof feedback, "%.20s earned %d XP!", species[p->id].name, gain);
		detail_line[0] = 0;
		if (p->level != prior_level) {
			h->pending = 1;
			h->friendship = min2(255, h->friendship + 5 * (p->level - prior_level));
			learn_at = 0;
			snprintf(detail_line, sizeof detail_line, "Level %d  >  %d     HP %d / %d", prior_level, p->level, p->hp, ceiling_hp(p));
		} else if (!(participants & (1 << i))) {
			snprintf(detail_line, sizeof detail_line, "Exp. Share");
		}
		reward_message(p->level > prior_level ? 1400 : 820);
		return;
	}
	continue_match();
}
static void begin_rewards(bool caught, int count) {
	share_available();
	captured = caught;
	reward_count = count;
	reward_index = learn_at = -1;
	advance_rewards();
}

#endif // BATTLE_REWARDS_H
