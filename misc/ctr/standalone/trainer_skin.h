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

// One small window per active lane keeps interpolated poses contiguous
// even when two consecutive samples straddle a content boundary.
static const float *pose_window(int id, int slot, int first) {
	// Keep the existing 48 KiB per lane. Large rigs cache fewer samples,
	// including the next sample needed for interpolation across a page.
	enum { WINDOW = 8,
		WINDOW_JOINTS = 1024 };
	_Static_assert(WINDOW_JOINTS >= TRAINER_BONES * 2, "Two poses must fit in a window.");
	typedef struct {
		const TrainerClip *clip;
		int first, end;
		float values[WINDOW_JOINTS * 12];
	} Window;
	static Window windows[LANES];
	static int next;
	const TrainerMotion *rig = motions + id;
	const TrainerClip *clip = rig->slot + slot;
	int stride = rig->bones * 12;
	if (clip->matrices) {
		return clip->matrices + first * stride;
	}
	if ((!paged_world && id <= art_count) || !rig->weights) {
		return NULL;
	}
	int second = min2(clip->samples - 1, first + 1);
	for (int i = 0; i < LANES; i++) {
		const Window *w = windows + i;
		if (w->clip == clip && first >= w->first && second < w->end) {
			return w->values + (first - w->first) * stride;
		}
	}
	Window *w = windows + next;
	next = (next + 1) % LANES;
	w->clip = NULL;
	w->first = first;
	int frames = min2(WINDOW, WINDOW_JOINTS / rig->bones);
	w->end = min2(clip->samples, first + frames);
	int n = (w->end - first) * stride;
	if (!stream_read(partner_data[id].clip[slot] + first * stride * sizeof(float), w->values, n * sizeof(float))) {
		return NULL;
	}
	for (int i = 0; i < n; i++) {
		if (!(w->values[i] >= -100000 && w->values[i] <= 100000)) {
			stream_error = true;
			return NULL;
		}
	}
	w->clip = clip;
	return w->values;
}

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
	const float *a = pose_window(id, slot, first);
	if (!a) {
		return -1;
	}
	const float *b = a + (second - first) * rig->bones * 12;
	for (int i = 0; i < rig->bones * 12; i++) {
		palette[i] = a[i] + (b[i] - a[i]) * t;
	}
	int start = cursor3d;
	for (int i = 0; i < mesh->n; i++) {
		const WorldVertex *src = stream + mesh->start + i;
		const Influence *skin = rig->weights + i;
		Point p = src->p, q = { 0 };
		Point normal = { 0 }, posed = { 0 };
		if (art[id].custom == ART_PAINTED) {
			normal = read_vector(src->rgba);
		}
		for (int j = 0; j < 4; j++) {
			if (!skin->weight[j]) {
				continue;
			}
			const float *m = palette + skin->joint[j] * 12;
			float w = skin->weight[j] * (1.f / 255.f);
			q.x += w * (m[0] * p.x + m[1] * p.y + m[2] * p.z + m[3]);
			q.y += w * (m[4] * p.x + m[5] * p.y + m[6] * p.z + m[7]);
			q.z += w * (m[8] * p.x + m[9] * p.y + m[10] * p.z + m[11]);
			if (art[id].custom == ART_PAINTED) {
				// Skin the extrusion as a direction, without translation.
				posed.x += w * (m[0] * normal.x + m[1] * normal.y + m[2] * normal.z);
				posed.y += w * (m[4] * normal.x + m[5] * normal.y + m[6] * normal.z);
				posed.z += w * (m[8] * normal.x + m[9] * normal.y + m[10] * normal.z);
			}
		}
		uint32_t color = src->rgba;
		if (art[id].custom == ART_PAINTED) {
			color = (ink_vector(posed) & 0xffffff) | (src->rgba & 0xff000000);
		}
		vertex(q, src->u, src->v, color);
	}
	if (id < ART_SLOTS && Battler::active[id]) {
		const Battler::View &view = Battler::active[id]->view;
		int first = 0;
		for (unsigned i = 0; i < view.h->surfaces; ++i) {
			int end = first + view.surfaces[i].count;
			if (view.surfaces[i].flags & Battler::EFFECT) {
				for (int j = first; j < end; ++j) {
					stream[start + j].rgba = view.corners[j].color;
				}
			}
			first = end;
		}
	}
	if (mode == BATTLE && skin_count < LANES) {
		frame_skins[skin_count++] = (SkinRange){ clip, sample, start };
	}
	return start;
}

static bool draw_skinned(int id, int slot, float sample, float x, float y, float z, float angle, float size) {
	int start = skin_vertices(id, slot, sample);
	if (start < 0) {
		return false;
	}
	if (id == player && mode != BATTLE && travel == 3) {
		bike_transform(x, y, z, angle, size, .245f);
	} else {
		transform(x, y, z, angle, size);
	}
	draw_model(id, start, x, y, z, size);
	return true;
}
#endif // TRAINER_SKIN_H
