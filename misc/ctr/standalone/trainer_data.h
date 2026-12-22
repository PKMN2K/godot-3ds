/**************************************************************************/
/*  trainer_data.h                                                        */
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

#ifndef TRAINER_DATA_H
#define TRAINER_DATA_H
#include "battler_packet.h"

// Match the standalone GLB and action limits in motion_data.gd.
#define TRAINER_BONES 256
_Static_assert(TRAINER_BONES <= UINT8_MAX + 1, "Influence joint indices must fit in one byte.");
#define MODEL_TRIANGLES 12288
// First PB section of a/0/0/8. A partner and its trainer have separate
// namespaces, even when their source GLB happens to be the same file.
enum { PET_IDLE = 1,
	PET_ALT = 2,
	PET_LAND = 4,
	PET_FLOAT = 7,
	PET_PHYSICAL = 9,
	PET_SPECIAL = 13,
	PET_HIT = 17,
	PET_FAINT = 18 };

static bool partner_slot(int slot) {
	return slot == PET_IDLE || slot == PET_ALT || (slot >= PET_LAND && slot <= PET_FLOAT) ||
			(slot >= PET_PHYSICAL && slot < PET_PHYSICAL + 3) ||
			(slot >= PET_SPECIAL && slot < PET_SPECIAL + 3) || slot == PET_HIT || slot == PET_FAINT;
}
// Append player slots without renumbering the battle entrance or NPC clips.
enum { MACH_RIDE = 5,
	ACRO_RIDE,
	SURF_RIDE,
	ACRO_HOP,
	FISH_CAST,
	FISH_WAIT,
	FISH_BITE,
	SURF_CAST,
	SURF_WAIT,
	SURF_BITE,
	SNEAK,
	WHEELIE,
	MOVING_WHEELIE,
	BUNNY_HOP,
	KYOGRE_RIDE,
	SHARPEDO_RIDE,
	WAILMER_RIDE,
	CUSTOM_RIDE,
	KYOGRE_DIVE,
	SHARPEDO_DIVE,
	DIVE_RIDE,
	MOTION_SLOTS };
_Static_assert((int)PET_FAINT < MOTION_SLOTS, "The shared motion index must also fit partner actions.");
// The slot flag adds a normalized hand position per frame to fishing clips.
#define ROD_TRACK 0x100
typedef struct {
	uint8_t joint[4], weight[4];
} Influence;
typedef struct {
	int samples;
	const float *matrices, *grip;
	uint64_t grip_at;
} TrainerClip;
typedef struct {
	int bones;
	const Influence *weights;
	TrainerClip slot[MOTION_SLOTS];
} TrainerMotion;
static TrainerMotion motions[ART_SLOTS];

// Partner records describe external storage in the same order as the builder.
// Descriptors remain available for the camera and animation selector. The
// meshes in a fight, a portrait and short pose windows are loaded on demand.
typedef struct {
	uint64_t start, weights, clip[MOTION_SLOTS], material;
	uint32_t material_bytes;
	bool shiny_portrait;
} PartnerData;
static PartnerData partner_data[ART_SLOTS];

static unsigned pixel_bytes(const Art *a) {
	return (a->w * a->h * 2 + 3) & ~3;
}

static int read_partners(void) {
	uint64_t pos = sound_size;
	last_art += bounded(0, MAX_SPECIES);
	for (int id = art_count + 1; id <= last_art; id++) {
		Art *a = art + id;
		PartnerData *packed = partner_data + id;
		a->w = bounded(1, 512);
		a->h = bounded(1, 512);
		a->count = bounded(0, MODEL_TRIANGLES);
		a->custom = bounded(1, ART_PAINTED);
		if (a->custom != 1 && (a->custom != ART_PAINTED || !a->count)) {
			return 0;
		}
		packed->start = pos;
		pos += pixel_bytes(a) + a->count * sizeof(Face);
		unsigned flags = bounded(0, 7);
		packed->shiny_portrait = flags & 4;
		if (packed->shiny_portrait) {
			if (!(flags & 2)) {
				return false;
			}
			pos += pixel_bytes(a);
		}
		if (flags & 2) {
			if (!a->count) {
				return false;
			}
			packed->material = pos;
			packed->material_bytes = bounded(sizeof(Battler::Header), Battler::MAX_PACKET);
			pos += packed->material_bytes;
			if ((packed->material_bytes & 3) || pos > stream_size) {
				return false;
			}
		}
		if (!(flags & 1)) {
			continue;
		}
		if (!a->count || word() != (unsigned)id) {
			return 0;
		}
		TrainerMotion *rig = motions + id;
		rig->bones = bounded(1, TRAINER_BONES);
		int count = bounded(1, PET_FAINT);
		packed->weights = pos;
		pos += 3 * a->count * sizeof(Influence);
		for (int i = 0; i < count; i++) {
			int slot = bounded(1, PET_FAINT);
			TrainerClip *clip = rig->slot + slot;
			if (!partner_slot(slot) || clip->samples) {
				return 0;
			}
			clip->samples = bounded(2, 301);
			packed->clip[slot] = pos;
			pos += clip->samples * rig->bones * 12 * sizeof(float);
		}
		if (!rig->slot[PET_IDLE].samples) {
			return 0;
		}
	}
	stream_position = pos;
	if (failures || pos > stream_size) {
		return 0;
	}
	return true;
}

// The CPU only needs one raw mesh at a time. The renderer copies vertices
// and textures into GPU memory before this scratch buffer can be reused.
// Coalesce small neighboring scenery reads in the existing one-mesh buffer.
// No raw pointers survive a refill. GPU textures and vertices are independent.
static int loaded_art;
static const uint8_t *mesh_bytes(uint64_t offset, unsigned size, bool scenery_read) {
	static uint8_t *buffer;
	static uint64_t base;
	static unsigned valid;
	const unsigned capacity = 512 * 512 * 2 + MODEL_TRIANGLES * sizeof(Face);
	if (size > capacity) {
		stream_error = true;
		return NULL;
	}
	if (offset >= base && offset + size <= base + valid) {
		return buffer + (unsigned)(offset - base);
	}
	if (!buffer) {
		buffer = static_cast<uint8_t *>(malloc(capacity));
		if (!buffer) {
			stream_error = true;
			return NULL;
		}
	}
	if (loaded_art) {
		art[loaded_art].pixels = NULL;
		art[loaded_art].faces = NULL;
		loaded_art = 0;
	}
	if (scenery_read && size < 65536 && offset + 65536 <= stream_size) {
		size = 65536;
	}
	valid = 0;
	if (!stream_read(offset, buffer, size)) {
		return NULL;
	}
	base = offset;
	valid = size;
	return buffer;
}

static bool load_art(int id, bool shiny = false) {
	static bool loaded_shiny;
	shiny = shiny && partner_data[id].shiny_portrait;
	if (loaded_art == id && loaded_shiny == shiny) {
		return true;
	}
	Art *a = art + id;
	unsigned face_bytes = a->count * sizeof(Face);
	const uint8_t *data = mesh_bytes(partner_data[id].start + (shiny ? pixel_bytes(a) : 0), pixel_bytes(a) + face_bytes, false);
	if (!data) {
		return false;
	}
	a->pixels = (const Pixel *)(data + (shiny ? face_bytes : 0));
	a->faces = (const Face *)(data + (shiny ? 0 : pixel_bytes(a)));
	loaded_shiny = shiny;
	loaded_art = id;
	return true;
}

static bool valid_weights(const Influence *weights, int vertices, int bones) {
	for (int j = 0; j < vertices; j++) {
		const Influence *v = weights + j;
		int sum = 0;
		for (int k = 0; k < 4; k++) {
			if (v->joint[k] >= bones) {
				return false;
			}
			sum += v->weight[k];
		}
		if (sum != 255) {
			return false;
		}
	}
	return true;
}

static int read_motions(void) {
	int count = bounded(1, art_count);
	for (int i = 0; i < count; i++) {
		int id = bounded(1, art_count);
		TrainerMotion *rig = motions + id;
		if (failures || rig->bones || !art[id].count || id == cover) {
			return 0;
		}
		rig->bones = bounded(1, TRAINER_BONES);
		bool partner = false;
		for (int k = 0; k < num_species; k++) {
			if (species[k].art == id) {
				partner = true;
				break;
			}
		}
		if (partner && id == player) {
			return 0;
		}
		int max_slot = partner ? PET_FAINT : id == player ? DIVE_RIDE
														  : 4;
		int clips = bounded(1, max_slot);
		int vertices = art[id].count * 3;
		if (paged_world) {
			partner_data[id].weights = stream_range(vertices * sizeof(Influence));
		} else {
			rig->weights = static_cast<const Influence *>(take(vertices * sizeof(Influence)));
			if (!rig->weights || !valid_weights(rig->weights, vertices, rig->bones)) {
				return 0;
			}
		}
		for (int j = 0; j < clips; j++) {
			int tag = bounded(1, ROD_TRACK + max_slot);
			int slot = tag & ~ROD_TRACK;
			if ((partner && !partner_slot(tag)) || slot < 1 || slot > max_slot || ((tag & ROD_TRACK) && (slot < FISH_CAST || slot > SURF_BITE))) {
				return 0;
			}
			TrainerClip *clip = rig->slot + slot;
			if (clip->samples) {
				return 0;
			}
			clip->samples = bounded(2, 301);
			int floats = clip->samples * rig->bones * 12;
			int values = floats + ((tag & ROD_TRACK) ? clip->samples * 3 : 0);
			if (paged_world) {
				partner_data[id].clip[slot] = stream_range(floats * sizeof(float));
				if (tag & ROD_TRACK) {
					clip->grip_at = stream_range(clip->samples * 3 * sizeof(float));
				}
				continue;
			}
			clip->matrices = static_cast<const float *>(take(values * sizeof(float)));
			if (!clip->matrices) {
				return 0;
			}
			clip->grip = (tag & ROD_TRACK) ? clip->matrices + floats : NULL;
			for (int k = 0; k < values; k++) {
				if (!(clip->matrices[k] >= -100000 && clip->matrices[k] <= 100000)) {
					return 0;
				}
			}
		}
		if (partner && !rig->slot[PET_IDLE].samples) {
			return 0;
		}
	}
	return !failures;
}
#endif // TRAINER_DATA_H
