/**************************************************************************/
/*  evolution_data.h                                                      */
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

#ifndef EVOLUTION_DATA_H
#define EVOLUTION_DATA_H

enum { EVO_LEVEL,
	EVO_WIN,
	EVO_ITEM,
	EVO_EVENT };
typedef struct {
	int kind, value, amount;
} Requirement;
typedef struct {
	int target, trigger, item, any, n;
	const Requirement *tests;
} Evolution;
typedef struct {
	int gender, friendship, n;
	Evolution paths[8];
} EvolutionSet;
static EvolutionSet evolution_sets[MAX_SPECIES];
static int weather[MAX_MAPS], landmark[MAX_MAPS];

static int valid_test(const Requirement *test) {
	int a = test->value, b = test->amount;
	if (a < 0 || b < 0) {
		return 0;
	}
	switch (test->kind) {
		case 1:
		case 2:
		case 3:
		case 25:
		case 26:
		case 27:
		case 49:
		case 50:
		case 51:
		case 52:
			return a == 0;
		case 4:
		case 9:
		case 10:
		case 11:
		case 12:
		case 13:
		case 23:
		case 24:
		case 30:
		case 31:
		case 32:
		case 33:
			return a > 0 && a <= 100;
		case 8:
		case 17:
		case 18:
		case 19:
		case 20:
		case 37:
		case 47:
			return a < num_items;
		case 21:
			return a < num_moves;
		case 22:
		case 41:
			return a < num_species;
		case 35:
			return a < num_maps;
		case 36:
			return a < 6;
		case 38:
		case 39:
			return a < num_types;
		case 40:
			return a > 0 && a <= 65535;
		case 42:
			return a < num_moves && b > 0 && b <= 65535;
		case 43:
			return a <= 5 && b > 0 && b <= 999;
		case 44:
			return a > 0 && a <= MAX_TRAINERS;
		case 45:
		case 46: {
			int m = a / event_stride(), i = a % event_stride();
			if (m >= num_maps || i >= maps[m].n) {
				return 0;
			}
			int kind = event_key(maps + m, i) & 255;
			return test->kind == 46 ? kind == TALK : kind == TRAINER || kind == PICKUP;
		}
		default:
			return 0;
	}
}
static int read_evolutions(void) {
	for (int i = 0; i < num_maps; i++) {
		weather[i] = bounded(0, 5);
		landmark[i] = bounded(0, 3);
	}
	for (int id = 0; id < num_species && !failures; id++) {
		EvolutionSet *set = evolution_sets + id;
		set->gender = bounded(0, 255);
		set->friendship = bounded(0, 255);
		set->n = bounded(0, 8);
		for (int i = 0; i < set->n; i++) {
			Evolution *path = set->paths + i;
			path->target = bounded(0, num_species - 1);
			path->trigger = bounded(EVO_LEVEL, EVO_EVENT);
			path->item = bounded(-1, num_items - 1);
			path->any = bounded(0, 1);
			path->n = bounded(1, 8);
			path->tests = static_cast<const Requirement *>(take(path->n * sizeof(Requirement)));
			if (!path->tests || path->target == id || (path->trigger == EVO_ITEM) != (path->item >= 0)) {
				return 0;
			}
			for (int j = 0; j < path->n; j++) {
				if (!valid_test(path->tests + j)) {
					return 0;
				}
			}
		}
	}
	return !failures;
}

// Store evolution progress separately to retain the exact layout of older party saves.
typedef struct {
	uint16_t id, count;
} MoveUsage;
template <int N>
struct HistoryRow {
	uint16_t wins, held;
	uint8_t friendship, gender, personality, pending;
	uint32_t defeated[(N + 31) / 32];
	MoveUsage used[64];
};
using History = HistoryRow<MAX_SPECIES>;
template <int N>
struct JourneyRows {
	HistoryRow<N> partners[N];
	uint32_t story[LEGACY_MAPS][LEGACY_EVENTS / 32];
};
using EvolutionProgress = JourneyRows<MAX_SPECIES>;
static EvolutionProgress journey;

static void init_history(int slot, int id, unsigned random_value) {
	History *h = &journey.partners[slot];
	memset(h, 0, sizeof(*h));
	h->friendship = evolution_sets[id].friendship;
	int ratio = evolution_sets[id].gender;
	h->gender = ratio == 255 ? 2 : ratio == 254 || (int)(random_value % 252) < ratio;
	h->personality = (random_value >> 10) & 1;
}

#endif // EVOLUTION_DATA_H
