/**************************************************************************/
/*  lua_test.cpp                                                          */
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

#include "../lua_vm.h"
#include <assert.h>

// Run the embedded VM on the host. Exercise the production API and its
// limits without relying on a console SDK, game image or project assets.
using namespace MteLua;
static VM vm;
static int wins[1] = { 1 };

int main() {
	vm.count = 4;
	vm.globals = 2;
	vm.won = wins;
	const char *keys[] = { "", "forest", "strike", "tonic", "ranger", "bird", "bright", "0", "sky" };
	for (int i = MAP; i <= TYPES; ++i) {
		vm.sizes[i] = 1;
		vm.starts[i] = i;
		vm.ids[i] = keys[i];
	}
	vm.scripts[0] = { { GLOBAL, 0 }, "@common", R"(
		assert(mte.target=="standalone" and not os and not io and not require and not debug)
		assert(not load and not loadfile and not dofile and not package and not string.dump)
		assert(not coroutine and not pcall and not setmetatable and not getmetatable)
		function bonus(n) mte.add_money(n) end
		mte.on("move",function(c)
			assert(c.id=="strike" and c.map=="forest" and c.species=="bird")
			assert(c.move=="strike" and c.type=="sky" and c.side==0 and c.value==20)
			return c.value+1
		end)
	)" };
	vm.scripts[1] = { { GLOBAL, 1 }, "@setup", R"(
		assert(bonus and mte.won("ranger"))
		mte.on("move",function(c)
			assert(c.value==21)
			bonus(7)
			mte.set(128,-29)
			mte.give("tonic",2)
			mte.say("Result "..mte.money())
			return c.value*2
		end)
	)" };
	vm.scripts[2] = { { MOVES, 0 }, "@move", "assert(ctx.value==42 and mte.count('tonic')==2) return 8" };
	vm.scripts[3] = { { TYPES, 0 }, "@type", "assert(ctx.id=='sky' and mte.get(128)==-29) return ctx.value+1" };
	Context c = { "move", { { MOVES, 0 }, { TYPES, 0 } } };
	c.species = 0;
	c.side = 0;
	c.value = 20;
	assert(vm.start(true) && !vm.handlers);
	assert(vm.start() && vm.run(c));
	assert(c.value == 9 && vm.effects.coins == 7 && vm.effects.vars[127] == -29);
	assert(!strcmp(vm.effects.message, "Result 7"));
	vm.close();
	assert(!vm.allocated);

	vm.count = 1;
	vm.globals = 1;
	const char *bad[] = {
		"while true do end", "local a='x' for i=1,22 do a=a..a end",
		"mte.give('missing',1)", "mte.give('tonic',-100)",
		"mte.on('typo',function() end)", "mte.get(0)", "mte.set(129,1)",
		"mte.set(1,0x100000000)", "mte.add_money(-99)", "mte.say('a\\0b')"
	};
	for (const char *source : bad) {
		vm.scripts[0].source = source;
		assert(vm.start(true));
		assert(!vm.start() && !vm.L && vm.error[0] && !vm.allocated);
	}
	vm.scripts[0].source = "if then";
	assert(!vm.start(true) && strstr(vm.error, "common"));
	vm.scripts[0].source = "mte.on('event', function(c) return 0 end)";
	Context gate = { "event", {} };
	gate.value = 1;
	assert(vm.start() && vm.run(gate) && gate.value == 0);
	vm.close();
	vm.offspring = [](int a, int b) { return a == 0 && b == 1 ? 0 : -1; };
	vm.scripts[0].source = R"(
		assert(mte.breed(1,2)==nil)
		mte.on("event",function()
			assert(mte.breed(1,1)==nil)
			assert(mte.breed(1,2)=="bird")
			assert(mte.breed(1,2)==nil)
		end)
	)";
	assert(vm.start() && vm.run(gate));
	assert(vm.effects.hatch == 0 && vm.effects.parent_a == 0 && vm.effects.parent_b == 1);
	vm.close();
	unsigned char truncated[36] = {};
	assert(!vm.read(truncated, sizeof truncated));
	assert(!vm.read(truncated, MAX_PACKET + 1));
	puts("Lua VM checks passed.");
}
