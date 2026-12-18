/**************************************************************************/
/*  asset_stream.h                                                        */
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

#ifndef ASSET_STREAM_H
#define ASSET_STREAM_H

// large_cia.gd writes a single logical byte stream in 128 MiB RomFS files.
// Only per-file positions are narrowed. Keep four recent archives open so
// background music and battle art can come from different parts of a title.
#define ZONE_MAGIC 0x5a45544du
#define WORLD_LIMIT (20u << 20)
#define INLINE_LIMIT (1536u << 20)
static Handle inline_file;
static unsigned inline_base, inline_length;
static bool paged_world, pcm_sound;
static uint64_t stream_position;
#define LARGE_MAGIC 0x4c45544du
#define PART_MAGIC 0x5045544du
#define BANK_BYTES (128u << 20)
#define STREAM_LIMIT (128ull * BANK_BYTES)
typedef struct {
	Handle handle;
	unsigned index, base;
} StreamBank;
static StreamBank banks[4];
static unsigned next_bank, stream_key[2];
static uint64_t stream_size;
static bool large_build, stream_error;

static void close_stream(void) {
	if (inline_file) {
		FSFILE_Close(inline_file);
		inline_file = 0;
	}
	for (int i = 0; i < 4; i++) {
		if (banks[i].handle) {
			FSFILE_Close(banks[i].handle);
			banks[i].handle = 0;
		}
	}
}

static StreamBank *open_bank(unsigned index) {
	for (int i = 0; i < 4; i++) {
		if (banks[i].handle && banks[i].index == index) {
			return &banks[i];
		}
	}
	// Open one installed NCCH belonging to this standalone title.
	uint32_t archive[4] = { game.uid << 8, 0x00040000, MEDIATYPE_SD, 0 };
	uint32_t path[5] = { 0, index, 0, 0, 0 };
	Handle h;
	if (FSUSER_OpenFileDirectly(&h, (FS_ArchiveID)0x2345678a, (FS_Path){ PATH_BINARY, sizeof(archive), archive }, (FS_Path){ PATH_BINARY, sizeof(path), path }, FS_OPEN_READ, 0) < 0) {
		return NULL;
	}
	uint64_t remaining = stream_size - (uint64_t)(index - 1) * BANK_BYTES;
	unsigned n = remaining < BANK_BYTES ? (unsigned)remaining : BANK_BYTES;
	uint32_t hdr[10], record[6], tag[5];
	u64 length;
	if (FSFILE_GetSize(h, &length) < 0 || !read_all(h, 0, hdr, sizeof hdr) ||
			hdr[0] != 40 || hdr[7] < 40 || hdr[7] >= 4096 || hdr[9] < hdr[7] + 32 || hdr[9] >= 4096 ||
			length < hdr[9] + sizeof tag + n || !read_all(h, hdr[7], record, sizeof record) ||
			record[2] || record[3] || record[5] || record[4] != sizeof tag + n ||
			!read_all(h, hdr[9], tag, sizeof tag) || tag[0] != PART_MAGIC || tag[1] != stream_key[0] ||
			tag[2] != stream_key[1] || tag[3] != index || tag[4] != n) {
		FSFILE_Close(h);
		return NULL;
	}
	StreamBank *b = banks + next_bank;
	next_bank = (next_bank + 1) % 4;
	if (b->handle) {
		FSFILE_Close(b->handle);
	}
	*b = (StreamBank){ h, index, hdr[9] + sizeof tag };
	return b;
}

static bool stream_read(uint64_t at, void *dst, unsigned size) {
	if (at > stream_size || size > stream_size - at) {
		stream_error = true;
		return false;
	}
	if (inline_file) {
		if (!read_all(inline_file, inline_base + (unsigned)at, dst, size)) {
			stream_error = true;
			return false;
		}
		return true;
	}
	while (size) {
		unsigned offset = at % BANK_BYTES;
		unsigned take_bytes = BANK_BYTES - offset;
		if (take_bytes > size) {
			take_bytes = size;
		}
		StreamBank *b = open_bank(1 + at / BANK_BYTES);
		if (!b || !read_all(b->handle, b->base + offset, dst, take_bytes)) {
			stream_error = true;
			return false;
		}
		dst = (uint8_t *)dst + take_bytes;
		at += take_bytes;
		size -= take_bytes;
	}
	return true;
}
// The directory is serialized in payload order. Validate each range before
// advancing and require the final end to match the declared stream length.
static uint64_t stream_range(unsigned bytes) {
	uint64_t start = stream_position;
	if (start > stream_size || bytes > stream_size - start) {
		failures = 1;
		return 0;
	}
	stream_position += bytes;
	return start;
}

static uint64_t wide_word(void) {
	uint64_t low = word();
	return low | ((uint64_t)word() << 32);
}

#endif // ASSET_STREAM_H
