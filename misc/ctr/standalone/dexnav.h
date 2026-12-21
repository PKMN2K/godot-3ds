/**************************************************************************/
/*  dexnav.h                                                              */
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

#ifndef DEXNAV_H
#define DEXNAV_H

#include "dexnav_timing.h"

// The scanner searches the actual map. Use a bounded flood fill so a target
// cannot be chosen behind a wall, NPC or door.
typedef struct {
	int row[128], count, selected, x, y, chain, stars, held, gender;
	bool active, hidden;
	SignalTimer timer;
	int last_distance, method, anchor_x, anchor_y, hops;

	Partner pending;
} Search;
static Search search;
static void reset_search(bool chain) {
	cadence.idle = 0;
	search.active = search.hidden = false;
	if (chain) {
		search.chain = 0;
	}
}
static void finish_search(bool success) {
	if (search.hidden && success) {
		cadence.walked = SearchCadence::charge;
		// The 100th encounter receives its bonus before the counter wraps.
		search.chain = (search.chain + 1) % 100;
	} else {
		search.chain = 0;
	}
	reset_search(false);
}
static void observed(int id) {
	sight(id);
	search_level[id] = min2(999, search_level[id] + 1);
}
static void open_scanner(void) {
	if (ultra_rules) {
		return;
	}
	const Map *m = maps + game.map;
	search.count = 0;
	search.selected = 0;
	for (int j = 0; j < m->ne; j++) {
		int method = habitat(m, j);
		if (method == SMASH_ROCK || (method == SURF && !unlocked(USE_SURF)) || (method >= FISH && method <= SUPER_ROD && !unlocked(USE_OLD + method - FISH))) {
			continue;
		}
		bool duplicate = false;
		for (int i = 0; i < search.count; i++) {
			int k = search.row[i];
			if (m->wild[k].id == m->wild[j].id && habitat(m, k) == habitat(m, j)) {
				duplicate = true;
			}
		}
		if (!duplicate) {
			search.row[search.count++] = j;
		}
	}
	if (search.count) {
		mode = SCANNER;
	}
}
static bool mobile_habitat(int method) {
	return method == CAVE || method == SURF || method == DEEP_SAND;
}
static bool target_cell(int method, bool moving = false) {
	const Map *m = maps + game.map;
	enum { RADIUS = 12,
		WIDTH = 25 };
	static uint8_t visited_cell[WIDTH][WIDTH];
	static int q[WIDTH * WIDTH];
	memset(visited_cell, 0, sizeof visited_cell);
	visited_cell[RADIUS][RADIUS] = 1;
	q[0] = RADIUS * WIDTH + RADIUS;
	int count = 1, n = 0;
	for (int i = 0; i < count; i++) {
		int px = q[i] % WIDTH, py = q[i] / WIDTH;
		for (int j = 0; j < 4; j++) {
			int u = px + (j == 0) - (j == 1), v = py + (j == 2) - (j == 3);
			if (u < 0 || v < 0 || u >= WIDTH || v >= WIDTH || visited_cell[u][v]) {
				continue;
			}
			visited_cell[u][v] = 1;
			int x = game.x + u - RADIUS, y = game.y + v - RADIUS;
			if (!can_walk(x, y) || terrain_at(x, y) >= SLIP_E) {
				continue;
			}
			bool door = false;
			for (int k = 0; k < m->n; k++) {
				if (warp_at(m->events + k, x, y)) {
					door = true;
				}
			}
			if (door || ((method == SURF || method == SEAWEED) && !cell(m, x, y)->reserved)) {
				continue;
			}
			q[count++] = v * WIDTH + u;
			if (ground_method(cell(m, x, y)) != method || abs(x - game.x) + abs(y - game.y) > 9) {
				continue;
			}
			if (moving && ((x == search.x && y == search.y) || abs(x - search.anchor_x) + abs(y - search.anchor_y) > 4)) {
				continue;
			}
			if (!roll(++n)) {
				search.x = x;
				search.y = y;
			}
		}
	}
	return n != 0;
}
// Measured at DllField.cro 0xe5734. IV chances are separate rolls
// from three down to one, unlike the cumulative held-item roll.
typedef struct {
	int threshold, hidden, egg, stars[3], common, rare;
} SearchTier;
static const SearchTier search_tiers[] = {
	{ 0, 0, 20, { 0, 0, 0 }, 40, 10 },
	{ 5, 0, 50, { 10, 0, 0 }, 40, 10 },
	{ 10, 5, 55, { 15, 10, 0 }, 45, 15 },
	{ 25, 15, 60, { 20, 15, 5 }, 50, 20 },
	{ 50, 20, 65, { 15, 20, 5 }, 50, 20 },
	{ 100, 25, 80, { 10, 25, 10 }, 50, 30 }
};
static const SearchTier *search_tier(int level) {
	int tier = sizeof search_tiers / sizeof search_tiers[0] - 1;
	while (tier && level < search_tiers[tier].threshold) {
		tier--;
	}
	return search_tiers + tier;
}
static int search_item(const Species *s, const SearchTier *tier, int traits, int ticket) {
	int extra = traits & WILD_ITEMS ? 5 : 0;
	if (ticket < tier->common + extra) {
		return s->wild[0];
	}
	return ticket < tier->common + tier->rare + 2 * extra ? s->wild[1] : 0;
}
// DexNav locks the target species. Sample matching slot minima uniformly,
// or use the highest minimum when the lead's level effect activates.
static int search_base(const Map *m, int index, int traits) {
	// Prefer regular rows when both regular and horde rows list the
	// target. Standalone also permits a species found only in hordes.
	int base = 0, count = 0, method = habitat(m, index);
	for (int pool = ORDINARY_ROWS; pool <= HORDE_ROWS && !count; pool++) {
		for (int i = 0; i < m->ne; i++) {
			if (m->wild[i].id == m->wild[index].id && in_pool(m, i, method, pool)) {
				count++;
				if (traits & WILD_HIGH) {
					base = max2(base, m->wild[i].lo);
				} else if (count == 1 || !roll(count)) {
					base = m->wild[i].lo;
				}
			}
		}
	}
	return base;
}
static int search_stars(const SearchTier *tier, bool boost) {
	for (int n = 3; n > 0; n--) {
		if (roll(100) < tier->stars[n - 1]) {
			return min2(3, n + boost);
		}
	}
	return boost;
}
static bool search_boosted(int chain) {
	return chain % 5 == 4 || roll(100) < 4;
}
static int search_checks(int chain, bool boost) {
	int extra = chain == 49 ? 5 : chain == 99 ? 10
											  : 0;
	return 1 + (boost ? 4 : 0) + extra;
}
static int search_shiny_tickets(int level) {
	// The ARM code compares the integer draw against a fractional limit.
	int scaled = 6 * min2(level, 100) + 2 * bound(level - 100, 0, 100) + max2(0, level - 200);
	return (scaled + 99) / 100;
}
static void search_for(int index, bool spontaneous = false) {
	const Map *m = maps + game.map;
	int method = habitat(m, index);
	const Encounter *e = m->wild + index;
	if (search.active) {
		reset_search(true);
		mode = FIELD;
		return;
	}
	if (!spontaneous && !game.seen[e->id]) {
		say("DexNav", "Catch this species before searching.", SCANNER);
		return;
	}
	if (method == SMASH_ROCK) {
		return;
	}
	if (method >= FISH && method <= SUPER_ROD) {
		if (!unlocked(USE_OLD + method - FISH)) {
			say("DexNav", "Obtain the matching rod first.", SCANNER);
			return;
		}
		method = SURF;
	}
	if ((method == SURF || method == SEAWEED) && travel != 4) {
		say("DexNav", "Start surfing before searching the water.", SCANNER);
		return;
	}
	// Consume a charged request after matching the species and method,
	// even when the map has no accessible tile. Passive scans are free.
	if (!spontaneous && !cadence.request()) {
		char message[80];
		snprintf(message, sizeof message, "Walk %d more step%s to search again.", SearchCadence::charge - cadence.walked, cadence.walked + 1 == SearchCadence::charge ? "" : "s");
		say("DexNav", message, SCANNER);
		return;
	}
	if (!target_cell(method)) {
		if (!spontaneous) {
			say("DexNav", "No reachable habitat close by.", SCANNER);
		}
		return;
	}
	int level = search_level[e->id];
	int traits = wild_traits();
	const SearchTier *tier = search_tier(level);
	bool boost = search_boosted(search.chain);
	int lv = search_base(m, index, traits) + search.chain / 5 + (boost ? 10 : 0);
	search.pending = new_member(e->id, min2(100, lv));
	Partner *p = &search.pending;
	const Species *s = species + p->id;
	if (traits & WILD_SYNC) {
		p->nature = lead.nature;
	}
	search.gender = wild_gender(p->id, traits);
	if (s->abilities[2] >= 0 && roll(100) < tier->hidden) {
		p->slot = 2;
	}
	search.stars = search_stars(tier, boost);
	int mask = 0;
	for (int i = 0; i < search.stars; i++) {
		int stat;
		do {
			stat = roll(6);
		} while (mask & (1 << stat));
		mask |= 1 << stat;
		p->training.iv[stat] = 31;
	}
	if (s->egg_count && (boost || roll(100) < tier->egg)) {
		int egg = s->egg[roll(s->egg_count)];
		if (!knows(p, egg)) {
			teach(p, 0, egg);
		}
	}
	restore_partner(p);
	search.held = search_item(s, tier, traits, roll(100));
	if (!search.held) {
		// No item override at 0xe5bc0 falls back to ordinary generation.
		search.held = wild_item(s, traits);
	}
	int checks = search_checks(search.chain, boost);
	int odds = search_shiny_tickets(level);
	while (checks--) {
		if (roll(10000) < odds) {
			p->training.shiny = 1;
		}
	}
	search.active = true;
	cadence.idle = 0;
	search.timer.start(s->number, search.chain, boost, policy.enabled(MOBILE_TARGET) && mobile_habitat(method), method == SURF);
	search.method = method;
	search.hops = 0;
	search.anchor_x = search.x;
	search.anchor_y = search.y;
	if (cry[e->id]) {
		play_clip(&call, cry[e->id], false);
	}
	int dx = game.x - search.x, dy = game.y - search.y;
	search.last_distance = dx * dx + dy * dy;
	mode = FIELD;
}
// A party member that knows Sweet Scent can lure a horde from a matching
// row while standing on that habitat. Keep field use separate from battle PP.
static bool scent_available(void) {
	for (int i = 0; i < team_size(); i++) {
		Partner *p = roster.team + i;
		for (int j = 0; j < slots(p); j++) {
			if (technique(p, j)->serial == 230) {
				return true;
			}
		}
	}
	return false;
}
static void lure_horde() {
	if (ultra_rules) {
		return;
	}
	const Map *m = maps + game.map;
	int method = ground_method(cell(m, game.x, game.y));
	int pool = pool_weight(m, method, HORDE_ROWS) ? HORDE_ROWS : ORDINARY_ROWS;
	if (!scent_available() || (pool == ORDINARY_ROWS && !policy.enabled(SCENT_FALLBACK)) || !pool_weight(m, method, pool)) {
		say("Sweet Scent", "No wild creatures responded.", mode == SCANNER ? SCANNER : FIELD);
		return;
	}
	int traits = wild_traits();
	begin_wild(pool_row(m, method, pool, traits), traits, false, true);
}
static void scanner_input(uint32_t down, int x, int y) {
	if (scent_available() && ((down & KEY_X) || ((down & KEY_TOUCH) && y >= 183 && y < 199))) {
		lure_horde();
		return;
	}
	if (down & KEY_TOUCH) {
		if (y >= 197) {
			down |= x < 90 ? KEY_B : KEY_A;
		} else if (y >= 35 && y < 185) {
			int next = search.selected / 5 * 5 + (y - 35) / 30;
			if (next < search.count) {
				search.selected = next;
			}
		}
	}
	if (down & KEY_B) {
		mode = FIELD;
		return;
	}
	int shift = (!!(down & KEY_DOWN) - !!(down & KEY_UP)) + 5 * (!!(down & KEY_RIGHT) - !!(down & KEY_LEFT));
	if (shift) {
		search.selected = (search.selected + shift + 5 * search.count) % search.count;
	}
	if (down & KEY_A) {
		search_for(search.row[search.selected]);
	}
}
static int target_distance(void) {
	int x = game.x - search.x, y = game.y - search.y;
	return x * x + y * y;
}
static bool spontaneous_search(bool due) {
	if (ultra_rules) {
		return false;
	}
	if (search.active || !policy.enabled(AUTO_SEARCH) || !condition_met(policy.detector) || travel == 3) {
		return false;
	}
	const Map *m = maps + game.map;
	const auto &zone = zone_rules[game.map];
	if (!(zone.flags & ZoneRules::PER_STEP) && !due) {
		return false;
	}
	int rate = zone.spawn;
	if (!rate || !m->ne) {
		return false;
	}
	int method = ground_method(cell(m, game.x, game.y));
	// A dry path beside a grass patch may also receive a signal.
	if (method == CAVE && !encounter_weight(m, CAVE)) {
		method = GRASS;
	}
	if (method < 0 || (mobile_habitat(method) && !condition_met(policy.mobile))) {
		return false;
	}
	if (!pool_weight(m, method, ORDINARY_ROWS) || field_draw(100) >= rate) {
		return false;
	}
	int row = pool_row(m, method, ORDINARY_ROWS, 0);
	if (row < 0) {
		return false;
	}
	search_for(row, true);
	return search.active;
}
static void tick_signal() {
	if (ultra_rules) {
		return;
	}
	if (!search.active) {
		return;
	}
	const auto change = search.timer.tick(field_draw);
	if (change == SignalTimer::None) {
		return;
	}
	if (change == SignalTimer::End || !target_cell(search.method, true)) {
		reset_search(true);
		return;
	}
	++search.hops;
	search.last_distance = target_distance();
	int sound = cry[search.pending.id];
	if (sound && !search.timer.index) {
		play_clip(&call, sound, false);
	}
}
static bool quiet_step(void) {
	return travel == 4 ? walk.slow_water && !walk.crossing : !travel && !running && walk.sneaking;
}
static void travel_noise(void) {
	if (search.active && search.timer.visible() && target_distance() <= 16) {
		reset_search(true);
	}
}
static bool track_step(void) {
	if (!search.active) {
		return false;
	}
	int dx = abs(game.x - search.x), dy = abs(game.y - search.y);
	int distance = dx * dx + dy * dy;
	// The four axial boundary tiles are safe to enter. Leaving one
	// without sneaking, even away from the target, loses the signal.
	bool startled = !quiet_step() && (distance < 16 || search.last_distance == 16);
	search.last_distance = distance;
	if (distance >= 576 || (search.timer.visible() && startled)) {
		reset_search(true);
		say("DexNav", "The hidden creature fled.", FIELD);
		return true;
	}
	if (search.timer.visible() && !dx && !dy) {
		search.active = false;
		search.hidden = true;
		wild_kind = battle_habitat(ground_method(cell(maps + game.map, game.x, game.y)));
		wild_group = 0;
		wild_guest = -1;
		trainer_id = -1;
		party_index = 0;
		challenge(search.pending.id, search.pending.level, NULL);
	}
	return true;
}

#endif // DEXNAV_H
