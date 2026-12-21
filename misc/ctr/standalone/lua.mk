# Both the editor checker and the ARM11 runtime use the exact same Lua sources.
LUA_REV := 6e22fedb74cf0c9b6656e9fce8b7331db847c605
LUA := build/lua-$(LUA_REV)
LUA_FLAGS := -I$(LUA) -DLUAI_MAXCCALLS=80 -ffunction-sections -fdata-sections
HOST_CC ?= cc
WIN_CC ?= x86_64-w64-mingw32-gcc
WIN_CXX ?= x86_64-w64-mingw32-g++

$(LUA)/.ready:
	mkdir -p $(LUA)
	git -C $(LUA) init -q
	git -C $(LUA) fetch --depth=1 https://github.com/lua/lua.git $(LUA_REV)
	git -C $(LUA) checkout -q --detach $(LUA_REV)
	touch $@

# Omit library implementations outside the scripting API on every platform.
build/lua-core.c: $(LUA)/.ready lua.mk
	sed -E '/^#include "(lcorolib|ldblib|liolib|loadlib|loslib|ltablib|lutf8lib|linit)\.c"/d' $(LUA)/onelua.c > $@

build/lua-arm.o: build/lua-core.c
	$(CC) $(FLAGS) $(LUA_FLAGS) -std=gnu99 -DMAKE_LIB -c $< -o $@

build/lua-host.o: build/lua-core.c
	$(HOST_CC) $(LUA_FLAGS) -std=gnu99 -O2 -DMAKE_LIB -c $< -o $@

build/lua-win.o: build/lua-core.c
	$(WIN_CC) $(LUA_FLAGS) -std=gnu99 -O2 -DMAKE_LIB -c $< -o $@

build/mte-lua: lua_tool.cpp lua_vm.h build/lua-host.o
	$(HOST_CXX) $(LUA_FLAGS) -std=c++17 -O2 $< build/lua-host.o -lm -Wl,--gc-sections -o $@

build/mte-lua.exe: lua_tool.cpp lua_vm.h build/lua-win.o
	$(WIN_CXX) $(LUA_FLAGS) -std=c++17 -Os -static -s -municode $< build/lua-win.o -lm -Wl,--gc-sections -o $@

.PHONY: lua-checks
lua-checks: build/mte-lua build/lua-test
	./build/lua-test

build/lua-test: tests/lua_test.cpp lua_vm.h build/lua-host.o
	$(HOST_CXX) $(LUA_FLAGS) -std=c++17 -Wall -O2 $< build/lua-host.o -lm -Wl,--gc-sections -o $@
