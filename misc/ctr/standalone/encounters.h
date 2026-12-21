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
	const EncounterCurve *c = curves + m->curves[method == SEAWEED ? int(GRASS) : method == DEEP_SAND ? int(CAVE)
																									  : method];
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
// Attraction gives one ticket to each matching member, regardless of the
// row's ordinary weight. A dual-type member can contribute at most one.
static int group_size(int code) {
	int formation = (code >> 2) & 3;
	return formation == 2 ? 5 : formation + 1;
}
static bool species_matches(int id, int type) {
	return species[id].types_id[0] == type || species[id].types_id[1] == type;
}
static int matching_members(const Map *m, int index, int type) {
	int code = m->methods ? m->methods[index] : 0;
	int guest = encounter_guest(code);
	int count = group_size(code);
	int matches = 0;
	if (guest >= 0) {
		count--;
		matches = species_matches(guest, type);
	}
	return matches + (species_matches(m->wild[index].id, type) ? count : 0);
}
static int pool_row(const Map *m, int method, int pool, int traits) {
	int type = (traits & WILD_TYPE_MASK) - 1;
	if (type >= 0) {
		int count = 0;
		for (int i = 0; i < m->ne; i++) {
			if (in_pool(m, i, method, pool)) {
				count += matching_members(m, i, type);
			}
		}
		if (count) {
			int ticket = method == SMASH_ROCK ? field_draw(count) : roll(count);
			for (int i = 0; i < m->ne; i++) {
				if (in_pool(m, i, method, pool) && (ticket -= matching_members(m, i, type)) < 0) {
					return i;
				}
			}
		}
	}
	int total = pool_weight(m, method, pool);
	if (!total) {
		return -1;
	}
	int ticket = method == SMASH_ROCK ? field_draw(total) : roll(total);
	return pick_row(m, method, pool, ticket);
}
static int wild_row(const Map *m, int method, int traits) {
	int pool = ALL_ROWS;
	if (m->adaptive && (method == GRASS || method == CAVE) && pool_weight(m, method, HORDE_ROWS)) {
		bool horde = !pool_weight(m, method, ORDINARY_ROWS) || roll(100) < m->horde_rate;
		pool = horde ? HORDE_ROWS : ORDINARY_ROWS;
	}
	return pool_row(m, method, pool, traits);
}
// Fixed slots search the habitat for a higher level of the same species.
// Ranged slots instead add five to the rolled level, capped by that slot.
static int wild_level(const Map *m, int row, int traits) {
	const Encounter *w = m->wild + row;
	bool high = (traits & WILD_HIGH) && in_pool(m, row, habitat(m, row), ORDINARY_ROWS);
	if (w->lo < w->hi) {
		int level = w->lo + roll(w->hi - w->lo + 1);
		return high ? min2(w->hi, level + 5) : level;
	}
	int level = w->lo;
	if (high) {
		for (int i = 0; i < m->ne; i++) {
			if (m->wild[i].id == w->id && in_pool(m, i, habitat(m, row), ORDINARY_ROWS)) {
				level = max2(level, m->wild[i].hi);
			}
		}
	}
	return level;
}
static bool blocked_group(int highest, int traits, bool repelling, bool forced) {
	return !forced && ((repelling && lead.level > highest) || ((traits & WILD_DETER) && lead.level >= highest + 5));
}
// Only the three rod methods get fishing bonuses. Keep the original
// four presentation categories separate from the encounter table keys.
static int battle_habitat(int method) {
	if (method == SEAWEED) {
		return SURF;
	}
	if (method == SMASH_ROCK || method == DEEP_SAND) {
		return CAVE;
	}
	return bound(method, GRASS, FISH);
}
static bool begin_wild(int row, int traits, bool repelling, bool forced) {
	const Map *m = maps + game.map;
	int code = m->methods ? m->methods[row] : 0;
	int count = group_size(code), highest = 0;
	WildPlan plan = { .traits = traits, .hidden_index = -1 };
	for (int i = 0; i < count; i++) {
		plan.levels[i] = wild_level(m, row, traits);
		highest = max2(highest, plan.levels[i]);
	}
	if (blocked_group(highest, traits, repelling, forced)) {
		return false;
	}
	if (count == 5 && roll(100) < 20) {
		plan.hidden_index = roll(count);
	}
	trainer_id = -1;
	party_index = 0;
	reset_search(true);
	wild_kind = battle_habitat(habitat(m, row));
	wild_group = (code >> 2) & 3;
	wild_guest = encounter_guest(code);
	MteLua::Context encounter = { "encounter", { { MteLua::WILD, game.map * 1024 + row } } };
	encounter.index = row;
	encounter.species = m->wild[row].id;
	encounter.value = encounter.level = plan.levels[0];
	plan.levels[0] = bound(lua_hook(encounter), 1, 100);
	challenge(m->wild[row].id, plan.levels[0], &plan);
	return true;
}
static bool meet_wild(int method, bool repelling) {
	int traits = wild_traits();
	int row = wild_row(maps + game.map, method, traits);
	return row >= 0 && begin_wild(row, traits, repelling, method >= FISH && method <= SUPER_ROD);
}
static int ground_method(const Cell *c) {
	if (rail(c->detail) || slope(c->detail)) {
		return -1;
	}
	if (c->reserved) {
		if (travel != 4) {
			return -1;
		}
		if (areas[game.map].underwater) {
			return c->detail == 11 ? SEAWEED : -1;
		}
		return SURF;
	}
	if (c->detail == 12) {
		return DEEP_SAND;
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
