/**************************************************************************/
/*  battler_packet_test.cpp                                               */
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

#include "../battler_packet.h"

#include <cassert>
#include <cstddef>
#include <cstdio>
#include <limits>
#include <vector>

using namespace Battler;

struct Fixture {
	Header header;
	Surface surface;
	Image banks[2];
	Track track;
	Offset keys[3];
	Corner corners[3];
};

static void check_fixture() {
	Fixture f = {};
	f.header = { 0x31544d42, sizeof(Fixture) + 256, sizeof(Fixture), 3, 1, 1, 1, offsetof(Fixture, corners) };
	f.surface.count = 3;
	f.surface.unit[0] = { 1, 11, 2, 4, .25f, .25f };
	f.banks[0] = { 8, 8, 4, 0 };
	f.banks[1] = { 8, 8, 4, 128 };
	f.track = { 9, 0, 3, 0 };
	f.keys[1] = { .5f, .5f };
	f.keys[2] = { 1, .75f };
	View view = {};
	auto valid = [&]() { return view.open(&f, sizeof(f), sizeof(f) + 256, 3); };
	assert(valid());
	assert(view.images[1].start == 128);
	Offset uv[3] = {};
	view.evaluate(9, 1.99f, uv);
	assert(uv[0].u == .5f && uv[0].v == .5f);
	view.evaluate(9, 99, uv);
	assert(uv[0].u == 1 && uv[0].v == .75f);
	view.evaluate(1, 0, uv);
	assert(uv[0].u == .25f && uv[0].v == .25f);
	assert(!view.open(&f, sizeof(f) - 1, f.header.bytes, 3));
	assert(!view.open(&f, sizeof(f), f.header.bytes, 6));
	f.banks[1].start = 132;
	assert(!valid());
	f.banks[1].start = 0;
	assert(valid());
	f.surface.flags = EFFECT;
	f.surface.stages[0][0] = 7;
	assert(!valid());
	f.surface.stages[0][0] = 0;
	assert(valid());
	f.track.key = 3;
	assert(!valid());
	f.track.key = 0;
	f.track.offset = 8;
	assert(!valid());
	f.track.offset = 0;
	f.keys[1].v = std::numeric_limits<float>::quiet_NaN();
	assert(!valid());
	f.keys[1].v = .5f;
	f.header.corners += 8;
	assert(!valid());
}

// Optional arguments are raw material buffer views from local GLBs.
int main(int argc, char **argv) {
	check_fixture();
	for (int i = 1; i < argc; ++i) {
		FILE *f = fopen(argv[i], "rb");
		assert(f);
		Header h;
		assert(fread(&h, sizeof(h), 1, f) == 1);
		assert(fseek(f, 0, SEEK_END) == 0);
		assert(ftell(f) == (long)h.bytes && header_ok(h, h.bytes, h.vertices));
		rewind(f);
		std::vector<uint32_t> data(h.pixels / 4);
		assert(fread(data.data(), 1, h.pixels, f) == h.pixels);
		fclose(f);
		View view;
		assert(view.open(data.data(), h.pixels, h.bytes, h.vertices));
		Offset uv[3 * MAX_SURFACES] = {};
		for (unsigned t = 0; t < h.tracks; ++t) {
			const Track &track = view.tracks[t];
			for (unsigned j = 0; j < track.samples; ++j) {
				view.evaluate(track.slot, j + .5f, uv);
				const Offset &key = view.values[track.offset / sizeof(Offset) + j];
				assert(key.u == uv[track.key].u && key.v == uv[track.key].v);
			}
		}
	}
	printf("Battler packet checks passed with %d external packets.\n", argc - 1);
	return 0;
}
