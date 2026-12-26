/**************************************************************************/
/*  party.h                                                               */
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

#ifndef PARTY_H
#define PARTY_H
// Legacy saves store the first 24 bytes of each partner. Keep the training
// records in a checksummed extension so identities follow swaps and storage.
enum { HEALTHY,
	SLEEPING,
	PARALYZED,
	FROZEN,
	BURNED,
	POISONED,
	BAD_POISON };
typedef struct {
	uint16_t known[4]; // One-based move IDs. Zero terminates the list.
	uint8_t iv[6], ev[6];
	uint8_t location, met_level, ball, shiny; // One-based IDs. Older saves lack an origin.
} Training;
typedef struct {
	int id, level, hp, xp;
	uint8_t pp[4], condition, turns, nature, slot;
	Training training;
	uint8_t location_high; // Upper byte of the one-based map number in extended saves.
	int base_hp, type_override[3], changed_ability, battle_stats[6];
} Partner;
_Static_assert(offsetof(Partner, training) == 24, "Legacy party member size");
typedef struct {
	int count;
	Partner team[MAX_SPECIES];
} Collection;
template <int N>
struct DiscoveryLog {
	uint32_t sighted[(N + 31) / 32];
	int repel, share;
};
using FieldLog = DiscoveryLog<MAX_SPECIES>;
static uint16_t search_level[MAX_SPECIES];
static FieldLog field_log;
static bool share_available() {
	bool unlocked = condition_met(policy.share);
	if (!unlocked || !had_share) {
		field_log.share = unlocked;
	}
	had_share = unlocked;
	return unlocked;
}
// Projects beyond 64 maps also serialize the atlas extension.
#define ATLAS_SAVE_MAGIC 0x3153414dU
typedef struct {
	uint32_t pickups[LEGACY_EVENTS / 32], story[LEGACY_EVENTS / 32];
} MapFlags;
static MapFlags map_flags[MAX_MAPS - LEGACY_MAPS];
static uint32_t visited[MAX_MAPS / 32];
static bool map_visited(int id) {
	return (visited[id / 32] & (1u << (id % 32))) != 0;
}
static uint32_t *pickup_flags(int id) {
	return id < LEGACY_MAPS ? game.pickups[id] : map_flags[id - LEGACY_MAPS].pickups;
}
static uint32_t *story_flags(int id) {
	return id < LEGACY_MAPS ? journey.story[id] : map_flags[id - LEGACY_MAPS].story;
}
// Keep the first 256 pickup and conversation bits in their original save
// positions. An optional checksummed tail holds the remaining 768 of each.
typedef struct {
	uint32_t bits[2][(MAX_EVENTS - LEGACY_EVENTS) / 32];
} ExtraFlags;
static ExtraFlags extended_flags[MAX_MAPS];
static uint32_t *event_word(int map, int index, bool story) {
	if (index < LEGACY_EVENTS) {
		return (story ? story_flags(map) : pickup_flags(map)) + index / 32;
	}
	return &extended_flags[map].bits[story][(index - LEGACY_EVENTS) / 32];
}
static int met_location(const Partner *p) {
	return p->training.location | ((int)p->location_high << 8);
}
static void record_location(Partner *p) {
	p->training.location = (uint8_t)(game.map + 1);
	p->location_high = (game.map + 1) >> 8;
}
static Collection roster;
// Keep the Surf user's species stable when the battle lead changes.
static int surf_rider = -1;
static unsigned quick_items;
static void reset_features(void);
enum { SAVE_SURF_BASE = 4 };
#define lead (roster.team[0])
static Partner enemy;
static int team_size(void) {
	return min2(roster.count, 6);
}
static int ceiling_hp(const Partner *p) {
	return (2 * (p->base_hp ? p->base_hp : species[p->id].hp) + p->training.iv[0] + p->training.ev[0] / 4) * p->level / 100 + p->level + 10;
}
static int slots(const Partner *p) {
	int n = 0;
	while (n < 4 && p->training.known[n]) {
		n++;
	}
	return n;
}
static const Move *technique(const Partner *p, int i) {
	return moves + p->training.known[i] - 1;
}
static bool knows(const Partner *p, int move) {
	for (int i = 0; i < slots(p); i++) {
		if (p->training.known[i] == move + 1) {
			return true;
		}
	}
	return false;
}
static void teach(Partner *p, int pos, int move) {
	p->training.known[pos] = move + 1;
	p->pp[pos] = moves[move].pp;
}
static void initial_moves(Partner *p) {
	int count = usable(p->id, p->level);
	for (int i = 0; i < min2(count, 4); i++) {
		p->training.known[i] = 1 + move_for(p->id, p->level, i);
	}
}
static void restore_partner(Partner *p) {
	p->condition = HEALTHY;
	p->turns = 0;
	p->hp = ceiling_hp(p);
	for (int i = 0; i < slots(p); i++) {
		p->pp[i] = technique(p, i)->pp;
	}
}
static const Ability *ability_of(const Partner *p) {
	static const Ability suppressed = { .name = "Suppressed" };
	if (p->changed_ability < 0) {
		return &suppressed;
	}
	if (p->changed_ability > 0) {
		return abilities + p->changed_ability - 1;
	}
	const Species *s = species + p->id;
	int id = s->abilities[p->slot];
	return abilities + (id < 0 ? s->abilities[0] : id);
}
static Partner new_member(int id, int level) {
	const Species *s = species + id;
	Partner p = { .id = id, .level = level };
	p.nature = s->nature < 0 ? roll(num_natures) : s->nature;
	p.slot = s->slot == 3 ? (s->abilities[1] >= 0 ? roll(2) : 0) : s->slot;
	for (int i = 0; i < 6; i++) {
		p.training.iv[i] = roll(32);
	}
	p.training.shiny = !roll(4096);
	initial_moves(&p);
	restore_partner(&p);
	return p;
}
static void sight(int id) {
	field_log.sighted[id / 32] |= 1u << (id % 32);
}
static bool sighted(int id) {
	return game.seen[id] || (field_log.sighted[id / 32] & (1u << (id % 32)));
}
static int registered(bool owned) {
	return family_count(forms, num_species, [owned](int i) { return owned ? game.seen[i] > 0 : sighted(i); });
}
static void start_party(void) {
	roster.count = 1;
	lead = new_member(game.id, game.level);
	record_location(&lead);
	lead.training.met_level = lead.level;
	init_history(0, game.id, (unsigned)osGetTime());
	checkpoint = home;
	repel_item = -1;
	illuminated = had_share = false;
	field_log = {};
	share_available();
	sight(game.id);
}
static void rest_team(void) {
	for (int i = 0; i < team_size(); i++) {
		restore_partner(roster.team + i);
	}
}
static void swap_partner(int i) {
	History history = journey.partners[0];
	journey.partners[0] = journey.partners[i];
	journey.partners[i] = history;
	Partner old = lead;
	lead = roster.team[i];
	roster.team[i] = old;
}
static int total_xp(int curve, int n) {
	if (n <= 1) {
		return 0;
	}
	int cube = n * n * n;
	switch (curve) {
		case 1:
			if (n <= 50) {
				return cube * (100 - n) / 50;
			}
			if (n <= 68) {
				return cube * (150 - n) / 100;
			}
			if (n <= 98) {
				return cube * ((1911 - 10 * n) / 3) / 500;
			}
			return cube * (160 - n) / 100;
		case 2:
			if (n <= 15) {
				return cube * ((n + 1) / 3 + 24) / 50;
			}
			if (n <= 36) {
				return cube * (n + 14) / 50;
			}
			return cube * (n / 2 + 32) / 50;
		case 3:
			return 6 * cube / 5 - 15 * n * n + 100 * n - 140;
		case 4:
			return 4 * cube / 5;
		case 5:
			return 5 * cube / 4;
		default:
			return cube;
	}
}
static int growth(const Partner *p) {
	int c = species[p->id].growth;
	return total_xp(c, p->level + 1) - total_xp(c, p->level);
}
static void train(Partner *p, const Species *foe) {
	int old = ceiling_hp(p), left = 510;
	for (int j = 0; j < 6; j++) {
		left -= p->training.ev[j];
	}
	for (int j = 0; j < 6; j++) {
		int gain = min2(left, min2(252 - p->training.ev[j], foe->yield[j]));
		p->training.ev[j] += gain;
		left -= gain;
	}
	if (p->hp) {
		p->hp += ceiling_hp(p) - old;
	}
}
static bool valid_party(Collection *c) {
	if (c->count < 1 || c->count > MAX_SPECIES) {
		return false;
	}
	for (int i = 0; i < c->count; i++) {
		Partner *p = c->team + i;
		if (p->id < 0 || p->id >= num_species || p->level < 1 || p->level > 100 || p->hp < 0 || (!i && !p->hp) || p->condition > BAD_POISON || p->nature >= num_natures || p->slot > 2 || p->xp < 0 || !slots(p)) {
			return false;
		}
		int ev = 0;
		for (int j = 0; j < 6; j++) {
			if (p->training.iv[j] > 31 || p->training.ev[j] > 252) {
				return false;
			}
			ev += p->training.ev[j];
		}
		if (ev > 510 || met_location(p) > num_maps || p->training.met_level > 100 || p->training.ball > num_items) {
			return false;
		}
		p->xp = p->level == 100 ? 0 : min2(p->xp, growth(p) - 1);
		p->hp = min2(p->hp, ceiling_hp(p));
		for (int j = 0; j < 4; j++) {
			if (p->training.known[j] > num_moves || (j >= slots(p) && p->training.known[j])) {
				return false;
			}
			if (p->training.known[j]) {
				p->pp[j] = min2(p->pp[j], technique(p, j)->pp);
			}
		}
	}
	return true;
}
static uint32_t checksum(const void *p, size_t bytes) {
	uint32_t sum = 2166136261u;
	const uint8_t *b = static_cast<const uint8_t *>(p);
	for (size_t i = 0; i < bytes; i++) {
		sum = (sum ^ b[i]) * 16777619u;
	}
	return sum;
}
// Map-local puzzles survive a save in the area. Their tail is separate
// from the legacy event flags, so adding a crossing never renumbers events.
typedef struct {
	uint32_t layout, strength, removed[4], positions[128], sum;
} PuzzleSave;
static bool puzzle_active(void);
static void save_puzzle(PuzzleSave *p);
static bool check_puzzle(const PuzzleSave *p, int map);
static void restore_puzzle(const PuzzleSave *p);
// A distinct, checksummed tail follows the existing optional puzzle.
// Its size cannot be mistaken for a multiple of ExtraFlags, with or
// without the puzzle. Older saves initialize all script variables to zero.
struct LuaSave {
	uint32_t magic;
	int32_t vars[MteLua::VARIABLES];
	uint32_t sum;
};

// Save widths are determined by the project on write and by the original
// file header on read. Keep the old 512-slot layout byte-for-byte for small
// projects. An older save can also be opened after appending more records.
constexpr int LEGACY_SPECIES = 512;
static Collection pending;

template <int D, int S>
static void copy_progress(ProgressRows<D> &dest, const ProgressRows<S> &src) {
	memset(&dest, 0, sizeof dest);
	memcpy(&dest, &src, offsetof(ProgressRows<S>, seen));
	memcpy(dest.seen, src.seen, (D < S ? D : S) * sizeof(int));
	memcpy(dest.won, src.won, sizeof src.won);
	memcpy(dest.pickups, src.pickups, sizeof src.pickups);
}

template <int D, int S>
static void copy_journey(JourneyRows<D> &dest, const JourneyRows<S> &src, int count) {
	memset(&dest, 0, sizeof dest);
	memcpy(dest.story, src.story, sizeof src.story);
	for (int i = 0; i < count; i++) {
		auto &d = dest.partners[i];
		const auto &s = src.partners[i];
		memcpy(&d, &s, offsetof(HistoryRow<S>, defeated));
		memcpy(d.defeated, s.defeated, D < S ? sizeof d.defeated : sizeof s.defeated);
		memcpy(d.used, s.used, sizeof s.used);
	}
}

template <int D, int S>
static void copy_log(DiscoveryLog<D> &dest, const DiscoveryLog<S> &src) {
	memset(&dest, 0, sizeof dest);
	memcpy(dest.sighted, src.sighted, D < S ? sizeof dest.sighted : sizeof src.sighted);
	dest.repel = src.repel;
	dest.share = src.share;
}

template <int N>
struct SaveFormat {
	using Progress = ProgressRows<N>;
	static constexpr uint32_t SAVE_MAGIC = N == LEGACY_SPECIES ? MAGIC : 0x3354454dU;
	static constexpr uint32_t ATLAS_MAGIC = N == LEGACY_SPECIES ? ATLAS_SAVE_MAGIC : 0x3253414dU;
	typedef struct {
		Progress meta;
		int count;
		uint8_t team[N][offsetof(Partner, training)];
		uint32_t sum;
	} Snapshot;
	typedef struct {
		Snapshot party;
		JourneyRows<N> progress;
		uint32_t sum;
	} JourneySave;
	typedef struct {
		JourneySave old;
		uint32_t seen_maps[2];
		uint32_t sum;
	} WorldSave;
	typedef struct {
		WorldSave world;
		uint32_t version;
		Training training[N];
		DiscoveryLog<N> log;
		uint32_t sum;
	} FieldSave;
	typedef struct {
		FieldSave base;
		uint16_t levels[N];
		uint32_t sum;
	} SearchSave;
	typedef struct {
		uint32_t magic;
		SearchSave old;
		uint32_t seen[(MAX_MAPS - LEGACY_MAPS) / 32];
		uint8_t location_high[N];
		MapFlags flags[MAX_MAPS - LEGACY_MAPS];
		uint32_t sum;
	} AtlasSave;
	static void make_save(FieldSave *save) {
		memset(save, 0, sizeof(*save));
		WorldSave *world = &save->world;
		JourneySave *history = &world->old;
		Snapshot *data = &history->party;
		Progress *p = &data->meta;
		copy_progress(*p, game);
		p->magic = SAVE_MAGIC;
		p->id = lead.id;
		p->level = lead.level;
		p->hp = lead.hp;
		p->xp = lead.xp;
		p->check = checksum(p, offsetof(Progress, check));
		data->count = roster.count;
		for (int i = 0; i < roster.count; i++) {
			memcpy(data->team[i], &roster.team[i], sizeof(data->team[i]));
			save->training[i] = roster.team[i].training;
		}
		data->sum = checksum(data, offsetof(Snapshot, sum));
		copy_journey(history->progress, journey, roster.count);
		history->sum = checksum(history, offsetof(JourneySave, sum));
		memcpy(world->seen_maps, visited, sizeof world->seen_maps);
		world->sum = checksum(world, offsetof(WorldSave, sum));
		copy_log(save->log, field_log);
		// Preserve legacy saves for the default rider. Higher values identify
		// the selected Surf species independently of battle order.
		save->version = travel == 3 ? (acro_bike ? 3 : 2) : 1;
		if (travel == 4 && surf_rider >= 0 && (surf_rider != lead.id || cell(maps + game.map, game.x, game.y)->reserved > 1)) {
			for (int i = 0; i < team_size(); ++i) {
				if (roster.team[i].id == surf_rider) {
					// Bit 15 carries the eleventh rider bit for slots 1021–1200.
					unsigned rider = SAVE_SURF_BASE + surf_rider;
					save->version = (rider & 1023u) | ((rider & 1024u) << 5);
					break;
				}
			}
		}
		// Retain the sizes and checksums of all nested saves. Bits 0..9 are
		// travel, 10..12 direction (+1), 13..14 light and item acquisition,
		// 15 the high rider bit, 16..21 shortcuts and 22..29 the Repel ID (+1).
		save->version |= quick_items << 16;
		save->version |= ((face + 1u) << 10) | (unsigned(illuminated) << 13) | (unsigned(had_share) << 14);
		if (field_log.repel) {
			save->version |= unsigned(repel_item + 1) << 22;
		}
		// The step counter takes ten bits. Zero above them means home.
		save->log.repel |= (checkpoint + 1) << 10;
		save->sum = checksum(save, offsetof(FieldSave, sum));
	}
	static int readable_size(u64 n) {
		return n == sizeof(Progress) || n == sizeof(Snapshot) || n == sizeof(JourneySave) || n == sizeof(WorldSave) || n == sizeof(FieldSave);
	}
	static bool restore_field(const FieldSave *save, u64 bytes, const AtlasSave *atlas) {
		const WorldSave *world = &save->world;
		const JourneySave *history = &world->old;
		const Snapshot *data = &history->party;
		const Progress *p = &data->meta;
		bool current = bytes == sizeof(FieldSave);
		unsigned version = current ? (save->version & 1023u) | ((save->version & 0x8000u) >> 5) : 1;
		unsigned shortcuts = current ? (save->version >> 16) & 63u : 0;
		int direction = current ? (save->version >> 10) & 7 : 0;
		int rep = current ? int(save->version >> 22) - 1 : -1;
		int center_id = current ? int(unsigned(save->log.repel) >> 10) - 1 : -1;
		if (direction > 4 || center_id >= num_maps || rep >= num_items || (rep >= 0 && items[rep].effect != REPEL) || (current && N == LEGACY_SPECIES && (save->version & 0x8000))) {
			return false;
		}
		if (shortcuts > 63 || __builtin_popcount(shortcuts) > 4) {
			return false;
		}
		if (!readable_size(bytes) || p->magic != SAVE_MAGIC || p->project != game.project || p->uid != game.uid || p->check != checksum(p, offsetof(Progress, check)) || !in_map(p->map, p->x, p->y) || p->coins < 0 || p->coins > 99999999) {
			return false;
		}
		const Cell *at = cell(maps + p->map, p->x, p->y);
		if (at->wall && !(at->reserved && (maps[p->map].flags & SURF_OK))) {
			return false;
		}
		if (slope(at->detail) || (rail(at->detail) && (!current || version != 3 || !(maps[p->map].flags & BIKE_OK)))) {
			return false;
		}
		if (current && (version < 1 || version >= (uint32_t)(SAVE_SURF_BASE + num_species) || save->sum != checksum(save, offsetof(FieldSave, sum)) || save->log.repel < 0 || (save->log.repel & 1023) > 999 || (unsigned)save->log.share > 1)) {
			return false;
		}
		if (bytes >= sizeof(WorldSave) && world->sum != checksum(world, offsetof(WorldSave, sum))) {
			return false;
		}
		if (bytes >= sizeof(JourneySave) && history->sum != checksum(history, offsetof(JourneySave, sum))) {
			return false;
		}
		for (int i = 0; i < num_items; i++) {
			if (p->stock[i] < 0 || p->stock[i] > 9999) {
				return false;
			}
		}
		memset(&pending, 0, sizeof pending);
		if (bytes == sizeof(Progress)) {
			if (p->id < 0 || p->id >= num_species || p->level < 1 || p->level > 100 || p->hp <= 0) {
				return false;
			}
			pending.count = 1;
			pending.team[0] = new_member(p->id, p->level);
			pending.team[0].hp = p->hp;
			pending.team[0].xp = p->xp;
			for (int i = 0; i < min2(N, num_species); i++) {
				if (i != p->id && p->seen[i] > 0 && p->seen[i] <= 100) {
					pending.team[pending.count++] = new_member(i, p->seen[i]);
				}
			}
		} else {
			if (data->sum != checksum(data, offsetof(Snapshot, sum)) || data->count < 1 || data->count > N) {
				return false;
			}
			pending.count = data->count;
			for (int i = 0; i < data->count; i++) {
				Partner *q = pending.team + i;
				memcpy(q, data->team[i], sizeof(data->team[i]));
				if (q->id < 0 || q->id >= num_species || q->level < 1 || q->level > 100) {
					return false;
				}
				if (current) {
					q->training = save->training[i];
					if (atlas) {
						q->location_high = atlas->location_high[i];
					}
				} else {
					memset(q->training.iv, 15, sizeof q->training.iv);
					initial_moves(q);
				}
				if (bytes >= sizeof(JourneySave)) {
					const auto *h = history->progress.partners + i;
					if (h->held > num_items || h->gender > 2 || h->personality > 1) {
						return false;
					}
				}
			}
		}
		if (!valid_party(&pending)) {
			return false;
		}
		int rider = -1;
		if (current && version >= SAVE_SURF_BASE) {
			if (!at->reserved) {
				return false;
			}
			for (int i = 0; i < min2(pending.count, 6); ++i) {
				if (pending.team[i].id == (int)version - SAVE_SURF_BASE) {
					rider = pending.team[i].id;
				}
			}
			if (rider < 0) {
				return false;
			}
		}
		bool afloat = at->reserved == 1 || (at->reserved > 1 && rider >= 0);
		quick_items = shortcuts;
		surf_rider = afloat ? (rider < 0 ? pending.team[0].id : rider) : -1;
		copy_progress(game, *p);
		game.magic = MAGIC;
		reset_features();
		roster = pending;
		memset(extended_flags, 0, sizeof extended_flags);
		memset(visited, 0, sizeof visited);
		if (bytes >= sizeof(WorldSave)) {
			memcpy(visited, world->seen_maps, sizeof world->seen_maps);
		}
		if (atlas) {
			memcpy(visited + LEGACY_MAPS / 32, atlas->seen, sizeof atlas->seen);
			memcpy(map_flags, atlas->flags, sizeof map_flags);
		} else {
			memset(map_flags, 0, sizeof map_flags);
		}
		if (bytes >= sizeof(JourneySave)) {
			copy_journey(journey, history->progress, roster.count);
		} else {
			memset(&journey, 0, sizeof journey);
			for (int i = 0; i < roster.count; i++) {
				init_history(i, roster.team[i].id, game.project + 1171u * i);
			}
		}
		field_log = {};
		if (current) {
			copy_log(field_log, save->log);
		}
		field_log.repel &= 1023;
		repel_item = rep;
		checkpoint = center_id < 0 ? home : center_id;
		face = direction ? direction - 1 : 0;
		illuminated = current && (save->version & (1 << 13));
		had_share = current && (save->version & (1 << 14));
		share_available();
		bool riding = current && version >= 2 && version < SAVE_SURF_BASE && (maps[p->map].flags & BIKE_OK);
		travel = afloat ? 4 : riding ? 3
									 : 0;
		acro_bike = travel == 3 && version == 3;
		return true;
	}
	static bool restore_save(const FieldSave *save, u64 bytes) {
		return restore_field(save, bytes, NULL);
	}
	static bool restore_search(const SearchSave *save, const AtlasSave *atlas) {
		if (save->sum != checksum(save, offsetof(SearchSave, sum)) || !restore_field(&save->base, sizeof save->base, atlas)) {
			return false;
		}
		memset(search_level, 0, sizeof search_level);
		memcpy(search_level, save->levels, sizeof save->levels);
		return true;
	}
	static void make_search_save(SearchSave *save) {
		make_save(&save->base);
		memcpy(save->levels, search_level, sizeof save->levels);
		save->sum = checksum(save, offsetof(SearchSave, sum));
	}
	static void make_atlas_save(AtlasSave *save) {
		save->magic = ATLAS_MAGIC;
		make_search_save(&save->old);
		memcpy(save->seen, visited + LEGACY_MAPS / 32, sizeof save->seen);
		memset(save->location_high, 0, sizeof save->location_high);
		for (int i = 0; i < roster.count; i++) {
			save->location_high[i] = roster.team[i].location_high;
		}
		memcpy(save->flags, map_flags, sizeof save->flags);
		save->sum = checksum(save, offsetof(AtlasSave, sum));
	}
	static bool restore_atlas(const AtlasSave *save) {
		return save->magic == ATLAS_MAGIC && save->sum == checksum(save, offsetof(AtlasSave, sum)) && restore_search(&save->old, save);
	}
	static unsigned expanded_bytes(void) {
		for (int i = num_maps - 1; i >= 0; i--) {
			if (maps[i].n > LEGACY_EVENTS) {
				return sizeof(AtlasSave) + (i + 1) * sizeof(ExtraFlags) + sizeof(uint32_t);
			}
		}
		return 0;
	}
	static bool has_extended_tail(u64 bytes) {
		const unsigned header = sizeof(AtlasSave) + sizeof(uint32_t);
		return bytes > header && bytes <= header + sizeof extended_flags && (bytes - header) % sizeof(ExtraFlags) == 0;
	}
	static bool save_layout(u64 n) {
		return has_extended_tail(n) || n == sizeof(AtlasSave) || n == sizeof(SearchSave) || readable_size(n);
	}
	static bool known_layout(u64 n) {
		return save_layout(n) || (n >= sizeof(SearchSave) + sizeof(PuzzleSave) && save_layout(n - sizeof(PuzzleSave)));
	}
	static int transfer(Handle h, int write) {
		u64 bytes = expanded_bytes();
		if (!bytes) {
			bytes = num_maps > LEGACY_MAPS ? sizeof(AtlasSave) : sizeof(SearchSave);
		}
		bool puzzle = write && puzzle_active();
		bool lua_tail = write && scripts.count;
		if (!write && FSFILE_GetSize(h, &bytes) >= 0) {
			if (!known_layout(bytes) && bytes >= sizeof(SearchSave) + sizeof(LuaSave) && known_layout(bytes - sizeof(LuaSave))) {
				lua_tail = true;
				bytes -= sizeof(LuaSave);
			}
			if (!save_layout(bytes) && bytes > sizeof(PuzzleSave)) {
				bytes -= sizeof(PuzzleSave);
				puzzle = true;
			}
		} else if (!write) {
			bytes = 0;
		}
		if (!save_layout(bytes) || (puzzle && bytes < sizeof(SearchSave))) {
			return 0;
		}
		uint32_t size = (uint32_t)bytes, done = 0;
		uint32_t prefix = size + (puzzle ? sizeof(PuzzleSave) : 0);
		uint32_t total = prefix + (lua_tail ? sizeof(LuaSave) : 0);
		uint8_t *disk = static_cast<uint8_t *>(malloc(total));
		if (!disk) {
			return 0;
		}
		PuzzleSave *extra = (PuzzleSave *)(disk + size);
		LuaSave *tail = (LuaSave *)(disk + prefix);
		bool ok, wide = has_extended_tail(bytes);
		uint32_t *sum = (uint32_t *)(disk + size - sizeof(uint32_t));
		if (write) {
			if (wide || bytes == sizeof(AtlasSave)) {
				make_atlas_save((AtlasSave *)disk);
				if (wide) {
					memcpy(disk + sizeof(AtlasSave), extended_flags, size - sizeof(AtlasSave) - sizeof(*sum));
					*sum = checksum(disk, size - sizeof(*sum));
				}
			} else {
				make_search_save((SearchSave *)disk);
			}
			if (puzzle) {
				save_puzzle(extra);
				extra->sum = checksum(disk, prefix - sizeof(extra->sum));
			}
			if (lua_tail) {
				tail->magic = MteLua::PACKET_MAGIC;
				memcpy(tail->vars, script_vars, sizeof script_vars);
				tail->sum = checksum(disk, total - sizeof(tail->sum));
			}
			ok = FSFILE_Write(h, &done, 0, disk, total, FS_WRITE_FLUSH) >= 0 && done == total && FSFILE_SetSize(h, total) >= 0;
		} else {
			ok = read_all(h, 0, disk, total);
			if (ok && lua_tail) {
				ok = tail->magic == MteLua::PACKET_MAGIC && tail->sum == checksum(disk, total - sizeof(tail->sum));
			}
			if (ok && puzzle) {
				const SearchSave *base = bytes == sizeof(SearchSave) ? (SearchSave *)disk : &((AtlasSave *)disk)->old;
				ok = extra->sum == checksum(disk, prefix - sizeof(extra->sum)) && check_puzzle(extra, base->base.world.old.party.meta.map);
			}
			if (ok && wide) {
				ok = *sum == checksum(disk, size - sizeof(*sum)) && restore_atlas((const AtlasSave *)disk);
				if (ok) {
					memcpy(extended_flags, disk + sizeof(AtlasSave), size - sizeof(AtlasSave) - sizeof(*sum));
				}
			} else if (ok && bytes == sizeof(AtlasSave)) {
				ok = restore_atlas((const AtlasSave *)disk);
			} else if (ok && bytes == sizeof(SearchSave)) {
				ok = restore_search((const SearchSave *)disk, NULL);
			} else if (ok) {
				ok = restore_save((const FieldSave *)disk, bytes);
				if (ok) {
					memset(search_level, 0, sizeof search_level);
				}
			}
		}
		if (ok && !write) {
			memset(script_vars, 0, sizeof script_vars);
			if (lua_tail) {
				memcpy(script_vars, tail->vars, sizeof script_vars);
			}
		}
		if (ok && !write && puzzle) {
			restore_puzzle(extra);
		}
		free(disk);

		return ok;
	}
};

using ClassicSave = SaveFormat<LEGACY_SPECIES>;
using FullSave = SaveFormat<MAX_SPECIES>;
static_assert(sizeof(ClassicSave::SearchSave) == 202396 && sizeof(ClassicSave::AtlasSave) == 461468);
using Snapshot = FullSave::Snapshot;
using JourneySave = FullSave::JourneySave;
using WorldSave = FullSave::WorldSave;
using FieldSave = FullSave::FieldSave;
[[maybe_unused]] static void make_save(FieldSave *save) {
	FullSave::make_save(save);
}
[[maybe_unused]] static bool restore_save(const FieldSave *save, u64 bytes) {
	return FullSave::restore_save(save, bytes);
}

static int persist(int write) {
	char path[48];
	snprintf(path, sizeof path, "/mte-%05lx-%08lx.save", (unsigned long)game.uid, (unsigned long)game.project);
	Handle h;
	if (FSUSER_OpenFileDirectly(&h, ARCHIVE_SDMC, (FS_Path){ PATH_EMPTY, 1, "" }, (FS_Path){ PATH_ASCII, strlen(path) + 1, path }, write ? FS_OPEN_CREATE | FS_OPEN_WRITE : FS_OPEN_READ, 0) < 0) {
		return 0;
	}
	uint32_t magic = 0;
	bool expanded = num_species > LEGACY_SPECIES || roster.count > LEGACY_SPECIES;
	if (!write) {
		if (!read_all(h, 0, &magic, sizeof magic)) {
			FSFILE_Close(h);
			return 0;
		}
		expanded = magic == FullSave::SAVE_MAGIC || magic == FullSave::ATLAS_MAGIC;
	}
	int ok = expanded ? FullSave::transfer(h, write) : ClassicSave::transfer(h, write);
	FSFILE_Close(h);
	return ok;
}

#endif // PARTY_H
