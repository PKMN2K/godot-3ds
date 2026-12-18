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
static int wild_kind, grace_steps, bite_delay;
static uint32_t cast_time;
static int encounter_weight(const Map *m, int method) {
	int total = 0;
	for (int i = 0; i < m->ne; i++) {
		if (habitat(m, i) == method) {
			total += m->wild[i].weight;
		}
	}
	return total;
}
static int choose_encounter(const Map *m, int method, int ticket) {
	for (int i = 0; i < m->ne; i++) {
		if (habitat(m, i) == method && (ticket -= m->wild[i].weight) < 0) {
			return i;
		}
	}
	return -1;
}
static bool meet_wild(int method, bool repelling) {
	const Map *m = maps + game.map;
	int total = encounter_weight(m, method);
	if (!total) {
		return false;
	}
	int id = choose_encounter(m, method, roll(total));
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
	wild_kind = method;
	int code = m->methods ? m->methods[id] : 0;
	wild_group = (code >> 2) & 3;
	wild_guest = (code >> 4) - 1;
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
static void check_wild(bool repelling) {
	const Map *m = maps + game.map;
	int method = ground_method(cell(m, game.x, game.y));
	if (method < 0 || !m->ne || !encounter_weight(m, method)) {
		return;
	}
	int chance = ability_event(0, AE_ENCOUNTER, NULL, 0, false, m->chance);
	if (roll(100) < chance) {
		meet_wild(method, repelling);
	}
}
static bool cast_line(void) {
	static const int dx[] = { 0, 1, 0, -1 }, dy[] = { 1, 0, -1, 0 };
	int x = game.x + dx[face], y = game.y + dy[face];
	const Map *m = maps + game.map;
	if (!in_map(game.map, x, y) || !cell(m, x, y)->reserved || !encounter_weight(m, FISH)) {
		return false;
	}
	mode = FISHING;
	cast_time = clock_ms;
	bite_delay = 650 + roll(1751);
	return true;
}
static void reel(uint32_t down) {
	int delay = (int)(clock_ms - cast_time) - bite_delay;
	if (down & KEY_B) {
		mode = FIELD;
		return;
	}
	if (delay > 1200) {
		say("Fishing", "The catch slipped away.", FIELD);
	} else if (down & (KEY_A | KEY_TOUCH)) {
		if (delay < 0) {
			say("Fishing", "Too soon. Wait for a bite!", FIELD);
		} else if (!meet_wild(FISH, false)) {
			mode = FIELD;
		}
	}
}

#endif // ENCOUNTERS_H
