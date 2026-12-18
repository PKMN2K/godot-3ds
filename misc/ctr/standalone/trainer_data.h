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

#define TRAINER_BONES 96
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
	SNEAK };
// The slot flag adds a normalized hand position per frame to fishing clips.
#define ROD_TRACK 0x100
typedef struct {
	uint8_t joint[4], weight[4];
} Influence;
typedef struct {
	int samples;
	const float *matrices, *grip;
} TrainerClip;
typedef struct {
	int bones;
	const Influence *weights;
	TrainerClip slot[SNEAK + 1];
} TrainerMotion;
static TrainerMotion motions[256];

static int read_motions(void) {
	int count = bounded(1, 7);
	for (int i = 0; i < count; i++) {
		int id = bounded(1, art_count);
		TrainerMotion *rig = motions + id;
		if (failures || rig->bones || !art[id].count || id == cover) {
			return 0;
		}
		rig->bones = bounded(1, TRAINER_BONES);
		int max_slot = id == player ? SNEAK : 3;
		int clips = bounded(1, max_slot);
		int vertices = art[id].count * 3;
		rig->weights = take(vertices * sizeof(Influence));
		if (!rig->weights) {
			return 0;
		}
		for (int j = 0; j < vertices; j++) {
			const Influence *v = rig->weights + j;
			int sum = 0;
			for (int k = 0; k < 4; k++) {
				if (v->joint[k] >= rig->bones) {
					return 0;
				}
				sum += v->weight[k];
			}
			if (sum != 255) {
				return 0;
			}
		}
		for (int j = 0; j < clips; j++) {
			int tag = bounded(1, ROD_TRACK + max_slot);
			int slot = tag & ~ROD_TRACK;
			if (slot < 1 || slot > max_slot || ((tag & ROD_TRACK) && (slot < FISH_CAST || slot > SURF_BITE))) {
				return 0;
			}
			TrainerClip *clip = rig->slot + slot;
			if (clip->samples) {
				return 0;
			}
			clip->samples = bounded(2, 301);
			int floats = clip->samples * rig->bones * 12;
			int values = floats + ((tag & ROD_TRACK) ? clip->samples * 3 : 0);
			clip->matrices = take(values * sizeof(float));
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
	}
	return !failures;
}
#endif // TRAINER_DATA_H
