/**************************************************************************/
/*  trainer_skin.h                                                        */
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

#ifndef TRAINER_SKIN_H
#define TRAINER_SKIN_H

// Skin into the dynamic end of the frame buffer. Actors sharing a mesh can
// play different actions without writing into the immutable rest vertices.
static int skin_vertices(int id, int slot, float sample) {
	static float palette[TRAINER_BONES * 12];
	const Mesh *mesh = meshes + id;
	const TrainerMotion *rig = motions + id;
	const TrainerClip *clip = rig->slot + slot;
	if (!clip->samples || !(sample >= 0)) {
		return -1;
	}
	// Reuse a model-space vertex range for identical poses in this frame.
	// Scene transforms still belong to individual lanes.
	if (mode == BATTLE) {
		for (int i = 0; i < skin_count; i++) {
			const SkinRange *cached = &frame_skins[i];
			if (cached->clip == clip && cached->sample == sample) {
				return cached->start;
			}
		}
	}
	if (cursor3d + mesh->n > vertexLimit) {
		return -1;
	}
	int first = min2((int)sample, clip->samples - 1), second = min2(first + 1, clip->samples - 1);
	float t = sample - first;
	const float *a = clip->matrices + first * rig->bones * 12, *b = clip->matrices + second * rig->bones * 12;
	for (int i = 0; i < rig->bones * 12; i++) {
		palette[i] = a[i] + (b[i] - a[i]) * t;
	}
	int start = cursor3d;
	for (int i = 0; i < mesh->n; i++) {
		const WorldVertex *src = stream + mesh->start + i;
		const Influence *skin = rig->weights + i;
		Point p = src->p, q = { 0 };
		for (int j = 0; j < 4; j++) {
			if (!skin->weight[j]) {
				continue;
			}
			const float *m = palette + skin->joint[j] * 12;
			float w = skin->weight[j] * (1.f / 255.f);
			q.x += w * (m[0] * p.x + m[1] * p.y + m[2] * p.z + m[3]);
			q.y += w * (m[4] * p.x + m[5] * p.y + m[6] * p.z + m[7]);
			q.z += w * (m[8] * p.x + m[9] * p.y + m[10] * p.z + m[11]);
		}
		vertex(q, src->u, src->v, src->rgba);
	}
	if (mode == BATTLE && skin_count < LANES) {
		frame_skins[skin_count++] = (SkinRange){ clip, sample, start };
	}
	return start;
}

static bool draw_skinned(int id, int slot, float sample, float x, float y, float z, float angle, float size) {
	const Mesh *mesh = meshes + id;
	int start = skin_vertices(id, slot, sample);
	if (start < 0) {
		return false;
	}
	if (id == player && mode != BATTLE && travel == 3) {
		bike_transform(x, y, z, angle, size, .245f);
	} else {
		transform(x, y, z, angle, size);
	}
	draw(start, mesh->n, mesh->tex);
	return true;
}
#endif // TRAINER_SKIN_H
