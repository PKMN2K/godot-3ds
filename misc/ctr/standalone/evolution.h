/**************************************************************************/
/*  evolution.h                                                           */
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

#ifndef EVOLUTION_H
#define EVOLUTION_H

static int reputation(void) {
	int points = 0;
	for (int i = 0; i < num_trainers; i++) {
		points += game.won[i] != 0;
	}
	return points;
}
static void used_move(int id) {
	History *h = journey.partners;
	for (int i = 0; i < 64; i++) {
		MoveUsage *usage = h->used + i;
		if (!usage->id || usage->id == id + 1) {
			usage->id = id + 1;
			if (usage->count < 65535) {
				usage->count++;
			}
			return;
		}
	}
}
static bool satisfies(const Requirement *test, bool day) {
	const History *h = journey.partners;
	int a = test->value, k = test->kind;
	int lv = lead.level;
	switch (k) {
		case 1:
			return h->friendship >= 220;
		case 2:
			return h->friendship >= 220 && day;
		case 3:
			return h->friendship >= 220 && !day;
		case 4:
			return lv >= a;
		case 8:
		case 47:
			return true; // The trigger already checked the item.
		case 9:
		case 10:
		case 11: {
			int diff = stat_value(&lead, 1, 0) - stat_value(&lead, 2, 0);
			return lv >= a && (k == 9 ? diff > 0 : k == 10 ? diff == 0
														   : diff < 0);
		}
		case 12:
		case 13:
			return lv >= a && h->personality == k - 12;
		case 17:
		case 51:
			return h->gender == 0;
		case 18:
		case 52:
			return h->gender == 1;
		case 19:
		case 20:
		case 37:
			return h->held == a + 1 && (k == 37 || day == (k == 19));
		case 21:
		case 38:
			for (int i = 0; i < slots(&lead); i++) {
				const Move *m = technique(&lead, i);
				if (k == 21 ? m == moves + a : m->type == a) {
					return true;
				}
			}
			return false;
		case 22:
		case 30:
		case 39:
			for (int i = 1; i < team_size(); i++) {
				const Partner *p = roster.team + i;
				if (k == 22 ? p->id == a : (k == 30 ? lv >= a && has_type(p, 15) : has_type(p, a))) {
					return true;
				}
			}
			return false;
		case 23:
		case 24:
			return lv >= a && h->gender == k - 23;
		case 25:
		case 26:
		case 27:
			return landmark[game.map] == k - 24;
		case 31:
			return lv >= a && weather[game.map] == 1;
		case 32:
		case 33:
			return lv >= a && day == (k == 32);
		case 35:
			return game.map == a;
		case 36:
			return weather[game.map] == a;
		case 40:
			return h->wins >= a;
		case 41:
			return (h->defeated[a / 32] & (1u << (a % 32))) != 0;
		case 42:
			for (int i = 0; i < 64; i++) {
				if (h->used[i].id == a + 1 && h->used[i].count >= test->amount) {
					return true;
				}
			}
			return false;
		case 43:
			return (a == 0 ? ceiling_hp(&lead) : stat_value(&lead, a, 0)) >= test->amount;
		case 44:
			return reputation() >= a;
		case 45:
		case 46: {
			int m = a / MAX_EVENTS, i = a % MAX_EVENTS;
			const Event *ev = &maps[m].events[i];
			if (ev->kind == TRAINER) {
				return game.won[ev->ref] != 0;
			}
			const uint32_t *bits = k == 45 ? game.pickups[m] : journey.story[m];
			return (bits[i / 32] & (1u << (i % 32))) != 0;
		}
		case 49:
			return day;
		case 50:
			return !day;
		default:
			return false;
	}
}

// One evolution per action. Check in authored order and spend items only on success.
static bool evolve(unsigned triggers, int item) {
	if (!lead.hp || (item >= 0 && (item >= num_items || !game.stock[item]))) {
		return false;
	}
	const EvolutionSet *set = evolution_sets + lead.id;
	int hour = (int)(osGetTime() / 3600000u % 24u);
	bool day = hour >= 6 && hour < 18;
	for (int i = 0; i < set->n; i++) {
		const Evolution *path = set->paths + i;
		if (!(triggers & (1u << path->trigger)) || path->item != item) {
			continue;
		}
		bool ok = !path->any, spend_held = false;
		for (int j = 0; j < path->n; j++) {
			const Requirement *c = path->tests + j;
			bool hit = satisfies(c, day);
			if (hit && (c->kind == 19 || c->kind == 20 || c->kind == 37)) {
				spend_held = true;
			}
			if (hit == !!path->any) {
				ok = hit;
				break;
			}
		}
		if (!ok) {
			continue;
		}
		History *h = journey.partners;
		Partner old = lead;
		lead.id = path->target;
		play_clip(&call, cry[lead.id], false);
		lead.hp = bound(old.hp + ceiling_hp(&lead) - ceiling_hp(&old), 1, ceiling_hp(&lead));
		for (int mi = 0; mi < slots(&lead); mi++) {
			const Move *m = technique(&lead, mi);
			lead.pp[mi] = m->pp;
			for (int j = 0; j < slots(&old); j++) {
				if (m == technique(&old, j)) {
					lead.pp[mi] = old.pp[j];
					break;
				}
			}
		}
		if (item >= 0) {
			game.stock[item]--;
		}
		if (spend_held) {
			h->held = 0;
		}
		memset(h->used, 0, sizeof(h->used));
		memset(h->defeated, 0, sizeof(h->defeated));
		h->wins = 0;
		game.seen[lead.id] = max2(game.seen[lead.id], lead.level);
		char line[192];
		snprintf(line, sizeof line, "%.48s evolved into %.48s!\nLevel %d", species[old.id].name, species[lead.id].name, lead.level);
		say("Evolution", line, FIELD);
		return true;
	}
	return false;
}

#endif // EVOLUTION_H
