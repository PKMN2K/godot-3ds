/**************************************************************************/
/*  encounters.h                                                          */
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

#ifndef ENCOUNTERS_H
#define ENCOUNTERS_H

// A map can mix habitats. Weights are always relative to the current one.
static int wild_group, wild_guest;
static void reset_search(bool chain);
static int wild_kind, grace_steps;
// Curves measured in DllField.cro via encounter_reference.py. The counter
// advances on completed eligible steps. The first step arms it. After a
// battle the protected steps arm it before the first roll becomes eligible.
typedef struct {
	int gain, interval, cap, grace;
} EncounterCurve;
static const EncounterCurve curves[CURVE_COUNT] = {
	{ 3, 1, 13, 2 }, { 3, 1, 13, 1 }, { 2, 18, 7, 8 }, { 2, 10, 11, 4 }, { 1, 12, 7, 3 }
};
static struct {
	int method, steps;
	bool post;
} pacing;
static void reset_pace(void) {
	pacing.method = -1;
	pacing.steps = 0;
	pacing.post = false;
}
static int step_rate(const Map *m, int method) {
	if (!m->adaptive) {
		return m->chance;
	}
	if (pacing.method != method) {
		reset_pace();
		pacing.method = method;
	}
	pacing.steps = min2(65535, pacing.steps + 1);
	const EncounterCurve *c = curves + m->curves[method];
	if (pacing.post && pacing.steps <= c->grace) {
		return 0;
	}
	int progress = pacing.steps - (pacing.post ? c->grace : 1);
	return min2(c->cap, 1 + progress / c->interval * c->gain);
}
static int modified_rate(int base) {
	int adjusted = ability_event(0, AE_ENCOUNTER, NULL, 0, false, base);
	int held = journey.partners[0].held;
	// The held-item branch uses the original rate, even with a rate ability.
	if (held && items[held - 1].effect == HOLD && items[held - 1].param == CLEANSE_TAG) {
		adjusted = base * 2 / 3;
	}
	if (maps[game.map].adaptive) {
		if (travel == 3) {
			adjusted = adjusted * 80 / 100;
		} else if (travel == 4) {
			adjusted = adjusted * (walk.slow_water ? 20 : 30) / 100;
		}
	}
	return adjusted;
}
enum { ALL_ROWS,
	ORDINARY_ROWS,
	HORDE_ROWS };
static bool in_pool(const Map *m, int i, int method, int pool) {
	if (habitat(m, i) != method) {
		return false;
	}
	bool horde = m->methods && ((m->methods[i] >> 2) & 3) == 2;
	return pool == ALL_ROWS || (pool == HORDE_ROWS) == horde;
}
static int pool_weight(const Map *m, int method, int pool) {
	int total = 0;
	for (int i = 0; i < m->ne; i++) {
		if (in_pool(m, i, method, pool)) {
			total += m->wild[i].weight;
		}
	}
	return total;
}
static int encounter_weight(const Map *m, int method) {
	return pool_weight(m, method, ALL_ROWS);
}
static int pick_row(const Map *m, int method, int pool, int ticket) {
	for (int i = 0; i < m->ne; i++) {
		if (in_pool(m, i, method, pool) && (ticket -= m->wild[i].weight) < 0) {
			return i;
		}
	}
	return -1;
}
static int choose_encounter(const Map *m, int method, int ticket) {
	return pick_row(m, method, ALL_ROWS, ticket);
}
static int wild_row(const Map *m, int method) {
	if (m->adaptive && (method == GRASS || method == CAVE)) {
		int hordes = pool_weight(m, method, HORDE_ROWS);
		if (hordes) {
			int regular = pool_weight(m, method, ORDINARY_ROWS);
			if (!regular || roll(100) < m->horde_rate) {
				return pick_row(m, method, HORDE_ROWS, roll(hordes));
			}
			return pick_row(m, method, ORDINARY_ROWS, roll(regular));
		}
	}
	int total = encounter_weight(m, method);
	return total ? choose_encounter(m, method, roll(total)) : -1;
}
static bool meet_wild(int method, bool repelling) {
	const Map *m = maps + game.map;
	int id = wild_row(m, method);
	if (id < 0) {
		return false;
	}
	const Encounter *w = m->wild + id;
	int level = w->lo + roll(w->hi - w->lo + 1);
	if (repelling && level < lead.level) {
		return false;
	}
	trainer_id = -1;
	party_index = 0;
	reset_search(true);
	wild_kind = min2(method, FISH);
	int code = m->methods ? m->methods[id] : 0;
	wild_group = (code >> 2) & 3;
	wild_guest = encounter_guest(code);
	challenge(w->id, level);
	return true;
}
static int ground_method(const Cell *c) {
	if (rail(c->detail) || slope(c->detail)) {
		return -1;
	}
	if (c->reserved) {
		return travel == 4 ? SURF : -1;
	}
	if (c->detail == 11) {
		return GRASS;
	}
	return c->wall ? -1 : CAVE;
}
static void after_battle_pace(void) {
	reset_pace();
	const Map *m = maps + game.map;
	grace_steps = m->adaptive ? 0 : 3;
	if (m->adaptive) {
		pacing.method = ground_method(cell(m, game.x, game.y));
		pacing.post = true;
	}
}
static void check_wild(bool repelling) {
	const Map *m = maps + game.map;
	int method = ground_method(cell(m, game.x, game.y));
	if (method < 0 || !m->ne || !encounter_weight(m, method)) {
		reset_pace();
		return;
	}
	int base = step_rate(m, method);
	if (!base) {
		return;
	}
	int chance = modified_rate(base);
	if (roll(100) < chance) {
		meet_wild(method, repelling);
	}
}
#include "fishing.h"

#endif // ENCOUNTERS_H
