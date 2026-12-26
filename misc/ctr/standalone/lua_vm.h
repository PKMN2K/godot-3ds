/**************************************************************************/
/*  lua_vm.h                                                              */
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

#ifndef LUA_VM_H
#define LUA_VM_H

#include <stdint.h>
#if defined(__3DS__) && !defined(LLONG_MAX)
#define LLONG_MAX __LONG_LONG_MAX__
#define LLONG_MIN (-LLONG_MAX - 1LL)
#define ULLONG_MAX (LLONG_MAX * 2ULL + 1ULL)
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
extern "C" {
#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"
}

// The host tool and ARM interpreter share the text-only reader and API.
// No host addresses, callbacks or paths come from a project.
namespace MteLua {
enum Scope { GLOBAL,
	MAP,
	MOVES,
	ITEMS,
	TRAINERS,
	SPECIES,
	ABILITIES,
	NATURES,
	TYPES,
	EVENT,
	WILD,
	DOOR };
constexpr uint32_t PACKET_MAGIC = 0x314c544d; // MTL1
constexpr unsigned MAX_PACKET = 1024 * 1024;
constexpr unsigned MAX_CODE = 16384;
constexpr unsigned MAX_HEAP = 1024 * 1024;
constexpr int VARIABLES = 128;
constexpr int SPECIES_LIMIT = 1200;

struct Target {
	int scope = GLOBAL;
	int key = -1;
};

struct Context {
	const char *hook;
	Target targets[3] = {};
	int map = 0, x = 0, y = 0, value = 0;
	int species = -1, level = 0, hp = 0, side = -1;
	const char *kind = "";
	const char *message = "";
	int index = -1;
	bool critical = false;
};

struct Effects {
	int hatch = -1, parent_a = 0, parent_b = 0;
	int coins;
	int stock[128];
	int32_t vars[VARIABLES];
	char message[1024];
};

struct Reader {
	const unsigned char *p;
	size_t left;

	int number() {
		if (left < 4) {
			return -1;
		}
		int n;
		memcpy(&n, p, 4);
		p += 4;
		left -= 4;
		return n;
	}

	const char *text(int limit) {
		int n = number();
		if (n < 0 || n > limit || size_t(n) >= left || p[n] || memchr(p, 0, n)) {
			return nullptr;
		}
		const char *s = (const char *)p;
		p += n + 1;
		left -= n + 1;
		return s;
	}
};

struct Script {
	Target target;
	const char *name, *source;
};

struct VM {
	lua_State *L = nullptr;
	size_t allocated = 0;
	int count = 0, globals = 0;
	Script scripts[1024];
	const char *ids[10000];
	int starts[TYPES + 1] = {}, sizes[TYPES + 1] = {};
	Effects effects = {};
	const int *won = nullptr;
	int (*offspring)(int, int) = nullptr;
	char error[320] = {};
	bool card = false;
	Context *current = nullptr;
	int active = 0;
	int handlers = 0;

	bool read(const void *data, size_t bytes, bool cartridge = false, bool syntax_only = false) {
		card = cartridge;
		if (!data || bytes > MAX_PACKET) {
			return false;
		}
		Reader r = { (const unsigned char *)data, bytes };
		const int limits[] = { 0, 4096, 1024, 128, 512, SPECIES_LIMIT, 2048, 256, 64 };
		int total = 0;
		for (int i = MAP; i <= TYPES; i++) {
			starts[i] = total;
			sizes[i] = r.number();
			if (sizes[i] < 0 || sizes[i] > limits[i]) {
				return false;
			}
			for (int j = 0; j < sizes[i]; j++) {
				const char *name = r.text(512);
				if (!name || !*name) {
					return false;
				}
				ids[total++] = name;
			}
		}
		count = r.number();
		globals = 0;
		if (count < 1 || count > 1024) {
			return false;
		}
		for (int i = 0; i < count; i++) {
			Script &s = scripts[i];
			s.target = { r.number(), r.number() };
			s.name = r.text(512);
			s.source = r.text(MAX_CODE);
			int group = s.target.scope, key = s.target.key;
			if (!s.name || !s.source || key < 0 || group < GLOBAL || group > DOOR ||
					(group != GLOBAL && !syntax_only && card != (group == DOOR))) {
				return false;
			}
			if (group == GLOBAL) {
				if (i != globals++ || globals > 64) {
					return false;
				}
			} else if (group <= TYPES) {
				if (key >= sizes[group]) {
					return false;
				}
			} else if (group != DOOR && (key / 1024 >= sizes[MAP] || (group == WILD && key % 1024 >= 128))) {
				return false;
			}
			if (i && group && (scripts[i - 1].target.scope > group || (scripts[i - 1].target.scope == group && scripts[i - 1].target.key >= key))) {
				return false;
			}
		}
		return r.left == 0;
	}

	const char *id(int group, int key) const {
		return group >= MAP && group <= TYPES && key >= 0 && key < sizes[group] ? ids[starts[group] + key] : "";
	}

	int find(Target t) const {
		int low = globals, high = count;
		while (low < high && t.scope && t.key >= 0) {
			int mid = (low + high) / 2;
			const Target &m = scripts[mid].target;
			if (m.scope == t.scope && m.key == t.key) {
				return mid;
			}
			if (m.scope < t.scope || (m.scope == t.scope && m.key < t.key)) {
				low = mid + 1;
			} else {
				high = mid;
			}
		}
		return -1;
	}

	static void *allocate(void *ud, void *ptr, size_t old, size_t bytes) {
		VM &vm = *(VM *)ud;
		size_t base = vm.allocated - (ptr ? old : 0);
		if (!bytes) {
			free(ptr);
			vm.allocated = base;
			return nullptr;
		}
		if (bytes > MAX_HEAP - base) {
			return nullptr;
		}
		void *next = realloc(ptr, bytes);
		if (next) {
			vm.allocated = base + bytes;
		}
		return next;
	}

	static VM &self(lua_State *state) {
		return **(VM **)lua_getextraspace(state);
	}

	static void timeout(lua_State *state, lua_Debug *) {
		luaL_error(state, "Lua instruction limit exceeded");
	}

	static int integer(lua_State *state, int arg, int low, int high) {
		lua_Integer n = luaL_checkinteger(state, arg);
		luaL_argcheck(state, n >= low && n <= high, arg, "integer out of range");
		return (int)n;
	}

	static int lookup(lua_State *state, int scope) {
		VM &vm = self(state);
		size_t n;
		const char *key = luaL_checklstring(state, 1, &n);
		for (int i = 0; i < vm.sizes[scope]; i++) {
			const char *name = vm.id(scope, i);
			if (strlen(name) == n && !memcmp(key, name, n)) {
				return i;
			}
		}
		return luaL_error(state, "Unknown project ID");
	}

	static int money(lua_State *s) {
		lua_pushinteger(s, self(s).effects.coins);
		return 1;
	}
	static int add_money(lua_State *s) {
		int &amount = self(s).effects.coins;
		amount += integer(s, 1, -amount, 99999999 - amount);
		return money(s);
	}
	static int stock(lua_State *s) {
		lua_pushinteger(s, self(s).effects.stock[lookup(s, ITEMS)]);
		return 1;
	}
	static int give(lua_State *s) {
		int &amount = self(s).effects.stock[lookup(s, ITEMS)];
		amount += integer(s, 2, -amount, 9999 - amount);
		lua_pushinteger(s, amount);
		return 1;
	}
	static int breed(lua_State *s) {
		auto &vm = self(s);
		int a = integer(s, 1, 1, 6) - 1;
		int b = integer(s, 2, 1, 6) - 1;
		if (!vm.current || strcmp(vm.current->hook, "event") || !vm.offspring || vm.effects.hatch >= 0) {
			lua_pushnil(s);
			return 1;
		}
		int child = vm.offspring(a, b);
		if (child < 0) {
			lua_pushnil(s);
		} else {
			vm.effects.hatch = child;
			vm.effects.parent_a = a;
			vm.effects.parent_b = b;
			lua_pushstring(s, vm.id(SPECIES, child));
		}
		return 1;
	}
	static int victory(lua_State *s) {
		int key = lookup(s, TRAINERS);
		lua_pushboolean(s, self(s).won && self(s).won[key]);
		return 1;
	}
	static int get_var(lua_State *s) {
		lua_pushinteger(s, self(s).effects.vars[integer(s, 1, 1, VARIABLES) - 1]);
		return 1;
	}
	static int set_var(lua_State *s) {
		self(s).effects.vars[integer(s, 1, 1, VARIABLES) - 1] = integer(s, 2, INT32_MIN, INT32_MAX);
		return 0;
	}
	static int say(lua_State *s) {
		size_t n;
		const char *msg = luaL_checklstring(s, 1, &n);
		auto &buffer = self(s).effects.message;
		size_t used = strlen(buffer);
		if (n + used + 1 >= sizeof buffer || memchr(msg, 0, n)) {
			return luaL_error(s, "Lua message too long or contains a null");
		}
		if (used) {
			buffer[used++] = '\n';
		}
		memcpy(buffer + used, msg, n + 1);
		return 0;
	}

	static int subscribe(lua_State *s) {
		static const char *const hooks[] = {
			"new_game", "continue_game", "map_enter", "map_leave", "step", "field_move", "event", "encounter",
			"trainer_start", "trainer_win", "item_use", "item_buy", "item_pickup", "caught", "evolved", "move",
			"enter", "leave", "before_move", "outgoing", "incoming", "hit", "hurt", "ko", "threshold", "status",
			"turn_end", "weather", "terrain", "field_enter", "field_step", "encounter_rate", "fishing_rate", "wild_traits", nullptr
		};
		VM &vm = self(s);
		const char *hook = hooks[luaL_checkoption(s, 1, nullptr, hooks)];
		luaL_checktype(s, 2, LUA_TFUNCTION);
		if (vm.current || ++vm.handlers > 256) {
			return luaL_error(s, "Register up to 256 handlers in global scripts only");
		}
		lua_getfield(s, LUA_REGISTRYINDEX, "mte_hooks");
		if (lua_getfield(s, -1, hook) == LUA_TNIL) {
			lua_pop(s, 1);
			lua_newtable(s);
			lua_pushvalue(s, -1);
			lua_setfield(s, -3, hook);
		}
		lua_pushvalue(s, 2);
		lua_rawseti(s, -2, lua_rawlen(s, -2) + 1);
		return 0;
	}

	static int init(lua_State *s) {
		// Never open IO, OS, package, coroutine or debug. No indirect file,
		// bytecode, metatable, finalizer or protected-call entry points.
		luaL_requiref(s, "_G", luaopen_base, 1);
		const char *blocked[] = { "collectgarbage", "dofile", "loadfile", "load", "pcall", "xpcall", "setmetatable", "getmetatable", "print", "warn", nullptr };
		for (int i = 0; blocked[i]; i++) {
			lua_pushnil(s);
			lua_setglobal(s, blocked[i]);
		}
		luaL_requiref(s, "math", luaopen_math, 1);
		luaL_requiref(s, "string", luaopen_string, 1);
		const char *strings[] = { "dump", "find", "match", "gmatch", "gsub", "rep", "format", "pack", "unpack", "packsize", nullptr };
		for (int i = 0; strings[i]; i++) {
			lua_pushnil(s);
			lua_setfield(s, -2, strings[i]);
		}
		lua_newtable(s);
		lua_setfield(s, LUA_REGISTRYINDEX, "mte_hooks");
		static const luaL_Reg api[] = {
			{ "money", money }, { "add_money", add_money }, { "count", stock }, { "give", give },
			{ "breed", breed }, { "won", victory }, { "get", get_var }, { "set", set_var }, { "say", say }, { "on", subscribe }, { nullptr, nullptr }
		};
		lua_newtable(s);
		if (!self(s).card) {
			luaL_setfuncs(s, api, 0);
		}
		lua_pushstring(s, self(s).card ? "cartridge" : "standalone");
		lua_setfield(s, -2, "target");
		lua_setglobal(s, "mte");
		return 0;
	}

	void close() {
		if (L) {
			lua_close(L);
			L = nullptr;
		}
	}

	bool protect(lua_CFunction fn) {
		lua_pushcfunction(L, fn);
		lua_sethook(L, timeout, LUA_MASKCOUNT, 50000);
		if (lua_pcall(L, 0, 0, 0) == LUA_OK) {
			return true;
		}
		const char *msg = lua_type(L, -1) == LUA_TSTRING ? lua_tostring(L, -1) : "Lua error";
		snprintf(error, sizeof error, "%.80s / %.225s", active >= 0 ? scripts[active].name : (current ? current->hook : "Lua"), msg);
		close();
		return false;
	}

	static int load(lua_State *s) {
		VM &vm = self(s);
		const Script &script = vm.scripts[vm.active];
		if (luaL_loadbufferx(s, script.source, strlen(script.source), script.name, "t") != LUA_OK) {
			return lua_error(s);
		}
		return 1;
	}

	bool start(bool syntax_only = false) {
		close();
		handlers = 0;
		current = nullptr;
		active = -1;
		error[0] = 0;
		L = lua_newstate(allocate, this);
		if (!L) {
			snprintf(error, sizeof error, "Lua memory limit");
			return false;
		}
		*(VM **)lua_getextraspace(L) = this;
		if (!protect(init)) {
			return false;
		}
		for (active = 0; active < (syntax_only ? count : globals); ++active) {
			if (!protect(syntax_only ? load : run_global)) {
				return false;
			}
		}
		active = -1;
		return true;
	}

	static int run_global(lua_State *s) {
		load(s);
		lua_call(s, 0, 0);
		return 0;
	}

	void context(const Context &c) {
		lua_createtable(L, 0, 18);
		auto number = [&](const char *field, int n) { lua_pushinteger(L,n); lua_setfield(L,-2,field); };
		auto str = [&](const char *field, const char *text) { lua_pushstring(L,text); lua_setfield(L,-2,field); };
		str("hook", c.hook);
		str("kind", c.kind);
		const Target &target = active < 0 ? c.targets[0] : scripts[active].target;
		str("id", id(target.scope, target.key));
		for (const Target &t : c.targets) {
			switch (t.scope) {
				case MOVES:
					str("move", id(t.scope, t.key));
					break;
				case TYPES:
					str("type", id(t.scope, t.key));
					break;
				case ABILITIES:
					str("ability", id(t.scope, t.key));
					break;
				case NATURES:
					str("nature", id(t.scope, t.key));
					break;
			}
		}
		str("species", id(SPECIES, c.species));
		str("message", c.message);
		if (card) {
			number("map", c.map);
		} else {
			str("map", id(MAP, c.map));
		}
		number("index", c.index);
		number("x", c.x);
		number("y", c.y);
		number("value", c.value);
		number("level", c.level);
		number("hp", c.hp);
		number("side", c.side);
		lua_pushboolean(L, c.critical);
		lua_setfield(L, -2, "critical");
		lua_pushvalue(L, -1);
		lua_setglobal(L, "ctx");
	}

	void invoke(Context &c) {
		context(c);
		lua_call(L, 1, 1);
		if (card) {
			luaL_checktype(L, -1, LUA_TSTRING);
			say(L);
		} else if (!lua_isnil(L, -1)) {
			c.value = integer(L, -1, INT32_MIN, INT32_MAX);
		}
		lua_pop(L, 1);
	}

	static int dispatch(lua_State *s) {
		VM &vm = self(s);
		Context &c = *vm.current;
		if (vm.handlers) {
			lua_getfield(s, LUA_REGISTRYINDEX, "mte_hooks");
			if (lua_getfield(s, -1, c.hook) == LUA_TTABLE) {
				int n = (int)lua_rawlen(s, -1);
				for (int j = 1; j <= n; j++) {
					lua_rawgeti(s, -1, j);
					vm.invoke(c);
				}
			}
			lua_pop(s, 2);
		}
		for (const auto &t : c.targets) {
			vm.active = vm.find(t);
			if (vm.active >= 0) {
				load(s);
				vm.invoke(c);
			}
		}
		return 0;
	}

	bool run(Context &c) {
		if (!L) {
			return false;
		}
		current = &c;
		active = -1;
		bool ok = protect(dispatch);
		current = nullptr;
		return ok;
	}
};
} // namespace MteLua

#endif // LUA_VM_H
