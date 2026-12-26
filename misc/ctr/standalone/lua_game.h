/**************************************************************************/
/*  lua_game.h                                                            */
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

#ifndef LUA_GAME_H
#define LUA_GAME_H

// All mutations are staged until the complete hook (including its local
// scripts) returns. A failure ends scripting for this session, not play.
static char lua_notice[1100];

static int resolve_offspring(int a, int b) {
	if (!permanent_forms || a == b || a >= team_size() || b >= team_size() || roster.count >= MAX_SPECIES) {
		return -1;
	}
	const auto &x = journey.partners[a];
	const auto &y = journey.partners[b];
	return inherited_form(forms, roster.team[a].id, roster.team[b].id, x.gender, y.gender, x.held, y.held);
}

static void hatch_partner(int child, int a, int b) {
	int slot = roster.count++;
	Partner &p = roster.team[slot];
	p = new_member(child, 1);
	const Species &s = species[child];
	for (int i = 0; i < s.egg_count; i++) {
		int move = s.egg[i];
		if (knows(&p, move) || (!knows(roster.team + a, move) && !knows(roster.team + b, move))) {
			continue;
		}
		int n = slots(&p);
		if (n == 4) {
			for (int k = 0; k < 3; k++) {
				teach(&p, k, p.training.known[k + 1] - 1);
			}
			n--;
		}
		teach(&p, n, move);
	}
	record_location(&p);
	p.training.met_level = 1;
	init_history(slot, child, (unsigned)osGetTime());
	game.seen[child] = max2(game.seen[child], 1);
}

static int lua_hook(MteLua::Context context, bool start = false) {
	if (!scripts.count || (!start && !scripts.L)) {
		return context.value;
	}
	if (!start && !scripts.handlers && scripts.find(context.targets[0]) < 0 &&
			scripts.find(context.targets[1]) < 0 && scripts.find(context.targets[2]) < 0) {
		return context.value;
	}
	context.map = game.map;
	context.x = game.x;
	context.y = game.y;
	MteLua::Effects &changes = scripts.effects;
	if (start) {
		lua_notice[0] = 0;
		changes.message[0] = 0;
	}
	changes.hatch = -1;
	scripts.offspring = resolve_offspring;
	changes.coins = game.coins;
	scripts.won = game.won;
	memcpy(changes.stock, game.stock, sizeof game.stock);
	memcpy(changes.vars, script_vars, sizeof script_vars);
	int original = context.value;
	if ((start && !scripts.start()) || !scripts.run(context)) {
		snprintf(lua_notice, sizeof lua_notice, "Lua stopped: %s", scripts.error);
		return original;
	}
	if (changes.hatch >= 0) {
		hatch_partner(changes.hatch, changes.parent_a, changes.parent_b);
	}
	game.coins = changes.coins;
	if (memcmp(game.stock, changes.stock, sizeof game.stock)) {
		memcpy(game.stock, changes.stock, sizeof game.stock);
		share_available();
	}
	memcpy(script_vars, changes.vars, sizeof script_vars);
	if (*changes.message) {
		size_t used = strlen(lua_notice);
		snprintf(lua_notice + used, sizeof lua_notice - used, "%s%s", used ? "\n" : "", changes.message);
		changes.message[0] = 0;
	}
	return context.value;
}

static bool lua_event(int index) {
	static const char *kinds[] = { "talk", "heal", "pickup", "warp", "trainer", "shop", "storage" };
	const Event *event = maps[game.map].events + index;
	MteLua::Context c = { "event", { { MteLua::EVENT, game.map * 1024 + index } } };
	c.index = index;
	c.kind = kinds[event->kind];
	c.message = event->text;
	c.value = 1;
	return lua_hook(c) != 0;
}

static void lua_item(int id, const char *hook = "item_use") {
	lua_hook({ hook, { { MteLua::ITEMS, id } } });
}

static void lua_species(const Partner *p, const char *hook) {
	MteLua::Context c = { hook, { { MteLua::SPECIES, p->id } } };
	c.species = p->id;
	c.level = p->level;
	c.hp = p->hp;
	lua_hook(c);
}

static void lua_power(Move &move, int id, const Partner *p, int side) {
	if (id < 0 || !scripts.L) {
		return;
	}
	MteLua::Context c = { "move", { { MteLua::MOVES, id }, { MteLua::TYPES, move.type } } };
	c.species = p->id;
	c.level = p->level;
	c.hp = p->hp;
	c.side = side;
	c.value = move.power;
	move.power = bound(lua_hook(c), 0, 999);
}

// During double battles the attacker temporarily occupies slot zero.
static int lua_side[] = { 0, 1 };

static int lua_trait(int event, const Partner *p, int side, int value, bool critical) {
	if (!scripts.L) {
		return value;
	}
	static const char *hooks[] = { "enter", "leave", "before_move", "outgoing", "incoming", "hit", "hurt", "ko", "threshold", "status", "turn_end", "weather", "terrain", "field_enter", "field_step", "encounter_rate", "fishing_rate", "wild_traits" };
	static_assert(sizeof hooks / sizeof *hooks == AE_WILD + 1);
	const int ability = p->changed_ability < 0 ? -1 : (int)(ability_of(p) - abilities);
	MteLua::Context c = { hooks[event], { { MteLua::SPECIES, p->id }, { MteLua::ABILITIES, ability }, { MteLua::NATURES, p->nature } } };
	c.species = p->id;
	c.level = p->level;
	c.hp = p->hp;
	c.side = lua_side[side];
	c.value = value;
	c.critical = critical;
	int result = lua_hook(c);
	if (event == AE_OUTGOING || event == AE_INCOMING) {
		return result == value ? value : bound(result, 0, 99999);
	}
	if (event == AE_FISHING || event == AE_ENCOUNTER) {
		return result == value ? value : bound(result, 0, 100);
	}
	return value;
}

#endif // LUA_GAME_H
