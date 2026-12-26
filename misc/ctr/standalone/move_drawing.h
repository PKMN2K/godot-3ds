/**************************************************************************/
/*  move_drawing.h                                                        */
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

#ifndef MOVE_DRAWING_H
#define MOVE_DRAWING_H

static C3D_Tex move_texture;
static const MovePresentation *uploaded_move;
static void release_move_texture() {
	if (uploaded_move) {
		C3D_TexDelete(&move_texture);
		uploaded_move = nullptr;
	}
}
static Point move_offset(Point p, float dx, float dy, float dz) {
	return pt(p.x + camRight * dx - camSin * camElev * dy + camSin * camCos * dz, p.y + camCos * dy + camElev * dz, p.z - camSin * dx - camRight * camElev * dy + camRight * camCos * dz);
}
static void draw_move(const MovePresentation *fx, float u, Point from, Point to, bool first) {
	if (fx != uploaded_move) {
		if (!uploaded_move && !textureInit(&move_texture, 128, 128, 1, GPU_RGBA4)) {
			return;
		}
		memcpy(move_texture.data, fx->atlas(), 32768);
		C3D_TexFlush(&move_texture);
		uploaded_move = fx;
	}
	float frame = u * fx->frames;
	int begin = cursor3d;
	transform(0, 0, 0, 0, 1);
	for (unsigned k = 0; k < fx->count; k++) {
		const MoveCue &c = fx->cues()[k];
		if (frame < c.start || frame >= c.end || (!first && (c.role == 0 || c.role == 3))) {
			continue;
		}
		float t = (frame - c.start) / (c.end - c.start), s = sinf(.5f * TAU * t);
		float f = c.role == 0 ? 0.f : c.role == 2 ? unit(t * 1.4f)
				: c.role == 3					  ? .5f
												  : 1.f;
		Point p = pt(from.x + f * (to.x - from.x), from.y + f * (to.y - from.y) + (c.role == 2 ? .18f * s : 0), from.z + f * (to.z - from.z));
		float x = ((c.tile % 4) * 32 + .5f) / 128, y = ((c.tile / 4) * 32 + .5f) / 128, w = 31.f / 128;
		// Cap screen coverage on the close camera and reduce repeated soft layers.
		float depth = fmaxf(.1f, view_depth(p.x, p.y, p.z) - .38f);
		float cap = depth * (c.count ? .38f : c.role == 3 ? .45f
														  : .26f) /
				fmaxf(.2f, cameraLens);
		float r = fminf(cap, c.scale * (c.count ? .0059f : .0053f)) * (.68f + .32f * s);
		uint32_t color = (ink(c.rgb) & 0xffffff) | (uint32_t((c.count ? 248 : c.role == 3 ? 46
																						  : 155) *
															unit(s * 3))
														   << 24);
		if (c.count) {
			if (cursor3d + c.count > vertexLimit) {
				continue;
			}
			float angle = c.role == 2 ? 0 : TAU * (.18f * t + .12f * (c.group % 5));
			float ca = cosf(angle), sa = sinf(angle);
			for (int j = 0; j < c.count; j++) {
				const MoveVertex &q = fx->points()[fx->faces()[c.first + j]];
				Point v = move_offset(p, (q.x * ca + q.z * sa) * r / 116, q.y * r / 116, .24f + (q.z * ca - q.x * sa) * r / 116);
				vertex(v, x + w * q.u / 255, y + w * q.v / 255, color);
			}
		} else {
			int amount = c.role == 3 ? 1 : bound(c.group >> 8, 1, 4);
			static const int order[] = { 0, 1, 2, 0, 2, 3 };
			for (int j = 0; j < amount && cursor3d + 6 <= vertexLimit; j++) {
				float a = TAU * (j / (float)amount + .127f * (c.group % 13) + .27f * t), radius = j ? r * (.15f + t) : 0.f;
				float dx = cosf(a) * radius, dy = sinf(a) * radius, sz = r * (j ? .48f : 1.f) * (.45f + .55f * s);
				Point corners[4];
				for (int n = 0; n < 4; n++) {
					corners[n] = move_offset(p, dx + (n == 1 || n == 2 ? sz : -sz), dy + (n < 2 ? -sz : sz), .32f + j * .012f);
				}
				for (int n : order) {
					vertex(corners[n], x + (n == 1 || n == 2 ? w : 0), y + (n < 2 ? 0 : w), color);
				}
			}
		}
	}
	if (cursor3d > begin) {
		C3D_AlphaBlend(GPU_BLEND_ADD, GPU_BLEND_ADD, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA);
		C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_COLOR);
		sendBatch(begin, &move_texture);
		C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_ALL);
	}
}
#endif // MOVE_DRAWING_H
