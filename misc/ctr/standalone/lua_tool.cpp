/**************************************************************************/
/*  lua_tool.cpp                                                          */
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

#include "lua_vm.h"

// This helper never runs code during validation. Only the explicit door
// command evaluates a template, with a text result and no game API.
static unsigned char packet[MteLua::MAX_PACKET + 1024];
static MteLua::VM vm;

#ifdef _WIN32
#include <wchar.h>
int wmain(int argc, wchar_t **argv) {
	bool door = argc == 3 && !wcscmp(argv[1], L"door");
	FILE *file = argc == 3 && (door || !wcscmp(argv[1], L"check")) ? _wfopen(argv[2], L"rb") : nullptr;
#else
int main(int argc, char **argv) {
	bool door = argc == 3 && !strcmp(argv[1], "door");
	FILE *file = argc == 3 && (door || !strcmp(argv[1], "check")) ? fopen(argv[2], "rb") : nullptr;
#endif
	if (!file) {
		puts("Cannot read the Lua input.");
		return 1;
	}
	size_t size = fread(packet, 1, sizeof packet, file);
	bool ok = !ferror(file) && feof(file);
	fclose(file);
	MteLua::Reader reader = { packet, size };
	MteLua::Context ctx = { "door", { { MteLua::DOOR, 0 } } };
	if (door) {
		ctx.map = reader.number();
		ctx.index = reader.number();
		ctx.kind = ctx.index < 0 ? "sign" : "door";
		ctx.x = reader.number();
		ctx.y = reader.number();
		ctx.message = reader.text(960);
		ok = ok && ctx.message;
	}
	if (!ok || !vm.read(reader.p, reader.left, door, !door)) {
		puts("Invalid Lua input or script size.");
		return 1;
	}
	if (!vm.start(!door) || (door && !vm.run(ctx))) {
		puts(vm.error);
		return 1;
	}
	vm.close();
	if (door) {
		for (const unsigned char *p = (unsigned char *)vm.effects.message; *p; p++) {
			printf("%02x", (unsigned)*p);
		}
	}
	puts("");
	return 0;
}
