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
// The first six slots travel together. Each catch keeps its own health,
// experience, conditions and remaining PP even if the species is the same.
enum { HEALTHY,
	SLEEPING,
	PARALYZED,
	FROZEN,
	BURNED,
	POISONED };
typedef struct {
	int id, level, hp, xp;
	// These two bytes were zero padding in earlier saves (Hardy, primary).
	uint8_t pp[4], condition, turns, nature, slot;
} Partner;
typedef struct {
	int count;
	Partner team[MAX_SPECIES];
} Collection;
typedef struct {
	Progress meta;
	Collection collection;
	uint32_t sum;
} Snapshot;
typedef struct {
	Snapshot party;
	EvolutionProgress progress;
	uint32_t sum;
} JourneySave;
typedef struct {
	JourneySave old;
	uint32_t seen_maps[2];
	uint32_t sum;
} WorldSave;
static uint64_t visited;
static Collection roster;
#define lead (roster.team[0])
static Partner enemy;
static int team_size(void) {
	return min2(roster.count, 6);
}
static int max_hp(int who, int level) {
	return (2 * species[who].hp + 15) * level / 100 + level + 10;
}
static int ceiling_hp(const Partner *p) {
	return max_hp(p->id, p->level);
}
static int slots(const Partner *p) {
	return min2(4, usable(p->id, p->level));
}
static const Move *technique(const Partner *p, int i) {
	return moves + move_for(p->id, p->level, i);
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
	const Species *s = species + p->id;
	int id = s->abilities[p->slot];
	// An evolution may not define the same secondary or hidden slot.
	return abilities + (id < 0 ? s->abilities[0] : id);
}
static Partner new_member(int id, int level) {
	const Species *s = species + id;
	Partner p = { .id = id, .level = level };
	p.nature = s->nature < 0 ? roll(num_natures) : s->nature;
	p.slot = s->slot == 3 ? (s->abilities[1] >= 0 ? roll(2) : 0) : s->slot;
	restore_partner(&p);
	return p;
}
static void start_party(void) {
	roster.count = 1;
	lead = new_member(game.id, game.level);
	init_history(0, game.id, (unsigned)osGetTime());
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
// Older saves had a single controllable partner and a level per seen species.
static bool upgrade_party(Snapshot *s) {
	Progress *p = &s->meta;
	if (p->id < 0 || p->id >= num_species || p->level < 1 || p->level > 100 || p->hp <= 0) {
		return false;
	}
	Collection *c = &s->collection;
	c->count = 1;
	c->team[0] = new_member(p->id, p->level);
	c->team[0].hp = min2(p->hp, ceiling_hp(c->team));
	for (int i = 0; i < num_species; i++) {
		if (i != p->id && p->seen[i] > 0 && p->seen[i] <= 100) {
			c->team[c->count++] = new_member(i, p->seen[i]);
		}
	}
	return true;
}
static int growth(int level) {
	return 3 * level * (level + 1) + 1;
}
static bool valid_party(Collection *c) {
	if (c->count < 1 || c->count > MAX_SPECIES) {
		return false;
	}
	for (int i = 0; i < c->count; i++) {
		Partner *p = c->team + i;
		if (p->id < 0 || p->id >= num_species || p->level < 1 || p->level > 100 || p->hp < 0 || (!i && !p->hp) || p->condition > POISONED || p->nature >= num_natures || p->slot > 2 || p->xp < 0 || p->xp >= growth(p->level)) {
			return false;
		}
		p->hp = min2(p->hp, ceiling_hp(p));
		for (int j = 0; j < slots(p); j++) {
			p->pp[j] = min2(p->pp[j], technique(p, j)->pp);
		}
	}
	return true;
}
static uint32_t checksum(const void *p, size_t bytes) {
	uint32_t sum = 2166136261u;
	const uint8_t *b = p;
	for (size_t i = 0; i < bytes; i++) {
		sum = (sum ^ b[i]) * 16777619u;
	}
	return sum;
}
static int persist(int write) {
	char path[48];
	snprintf(path, sizeof path, "/mte-%05lx-%08lx.save", (unsigned long)game.uid, (unsigned long)game.project);
	Handle h;
	if (FSUSER_OpenFileDirectly(&h, ARCHIVE_SDMC, (FS_Path){ PATH_EMPTY, 1, "" }, (FS_Path){ PATH_ASCII, strlen(path) + 1, path },
				write ? FS_OPEN_CREATE | FS_OPEN_WRITE : FS_OPEN_READ, 0) < 0) {
		return 0;
	}
	static WorldSave world;
	JourneySave save;
	memset(&save, 0, sizeof save);
	Snapshot data = { 0 };
	Progress *p = &data.meta;
	uint32_t done = 0;
	int ok;
	if (write) {
		*p = game;
		p->id = lead.id;
		p->level = lead.level;
		p->hp = lead.hp;
		p->xp = lead.xp;
		p->check = checksum(p, offsetof(Progress, check));
		data.collection = roster;
		data.sum = checksum(&data, offsetof(Snapshot, sum));
		save.party = data;
		save.progress = journey;
		save.sum = checksum(&save, offsetof(JourneySave, sum));
		world.old = save;
		memcpy(world.seen_maps, &visited, sizeof visited);
		world.sum = checksum(&world, offsetof(WorldSave, sum));
		ok = FSFILE_Write(h, &done, 0, &world, sizeof world, FS_WRITE_FLUSH) >= 0 && done == sizeof world;
	} else {
		u64 bytes = 0;
		ok = FSFILE_GetSize(h, &bytes) >= 0 && (bytes == sizeof(Progress) || bytes == sizeof(Snapshot) || bytes == sizeof(JourneySave) || bytes == sizeof(WorldSave)) && read_all(h, 0, &world, bytes);
		if (ok && bytes == sizeof(WorldSave)) {
			ok = world.sum == checksum(&world, offsetof(WorldSave, sum));
		}
		save = world.old;
		data = save.party;
		ok = ok && p->magic == MAGIC && p->project == game.project && p->uid == game.uid && p->check == checksum(p, offsetof(Progress, check)) && in_map(p->map, p->x, p->y) && (!cell(maps + p->map, p->x, p->y)->wall || (cell(maps + p->map, p->x, p->y)->reserved && (maps[p->map].flags & SURF_OK))) && p->coins >= 0 && p->coins <= 99999999;
		if (ok) {
			ok = bytes == sizeof(Progress) ? upgrade_party(&data) : data.sum == checksum(&data, offsetof(Snapshot, sum));
		}
		if (ok) {
			ok = valid_party(&data.collection);
		}
		if (ok && bytes >= sizeof(JourneySave)) {
			ok = save.sum == checksum(&save, offsetof(JourneySave, sum));
			for (int i = 0; i < data.collection.count && ok; i++) {
				const History *h = &save.progress.partners[i];
				ok = h->held <= num_items && h->gender <= 2 && h->personality <= 1;
			}
		}
		if (ok) {
			game = *p;
			roster = data.collection;
			journey = save.progress;
			visited = 0;
			if (bytes == sizeof(WorldSave)) {
				memcpy(&visited, world.seen_maps, sizeof visited);
			}
			travel = cell(maps + p->map, p->x, p->y)->reserved ? 4 : 0;
			if (bytes < sizeof(JourneySave)) {
				for (int i = 0; i < roster.count; i++) {
					init_history(i, roster.team[i].id, game.project + 1171u * i);
				}
			}
		}
	}
	FSFILE_Close(h);
	return ok;
}

#endif // PARTY_H
