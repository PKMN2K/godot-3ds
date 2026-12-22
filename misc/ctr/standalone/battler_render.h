/**************************************************************************/
/*  battler_render.h                                                      */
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

#ifndef BATTLER_RENDER_H
#define BATTLER_RENDER_H

// Only active opponents and allies need their UV records. Palettes are
// independent of the pose cache so identical species can share one pose.
namespace Battler {
struct Active {
	uint8_t *data;
	View view;
	C3D_Tex palette[2][MAX_TEXTURES];
};
static Active *active[ART_SLOTS];

static void release(int id) {
	Active *a = active[id];
	if (!a) {
		return;
	}
	for (auto &bank : a->palette) {
		for (auto &tex : bank) {
			if (tex.data) {
				C3D_TexDelete(&tex);
			}
		}
	}
	free(a->data);
	free(a);
	active[id] = nullptr;
}

static bool prepare(int id) {
	const PartnerData &p = partner_data[id];
	if (!p.material_bytes) {
		return true;
	}
	Header h;
	if (!stream_read(p.material, &h, sizeof(h)) || !header_ok(h, p.material_bytes, meshes[id].n)) {
		return false;
	}
	Active *a = static_cast<Active *>(calloc(1, sizeof(Active)));
	if (!a) {
		return false;
	}
	active[id] = a;
	a->data = static_cast<uint8_t *>(malloc(h.pixels));
	if (!a->data || !stream_read(p.material, a->data, h.pixels) ||
			!a->view.open(a->data, h.pixels, p.material_bytes, meshes[id].n)) {
		return false;
	}
	for (unsigned i = 0; i < h.tracks; ++i) {
		const Track &t = a->view.tracks[i];
		if (motions[id].bones && t.slot != 8 && t.samples > 1 &&
				motions[id].slot[t.slot].samples != (int)t.samples) {
			return false;
		}
	}
	WorldVertex *v = stream + meshes[id].start;
	const Corner *corner = a->view.corners;
	for (unsigned i = 0; i < h.surfaces; ++i) {
		const Surface &s = a->view.surfaces[i];
		for (unsigned n = 0; n < s.count; ++n, ++v, ++corner) {
			v->u = corner->u * (1.f / 2048);
			v->v = corner->v * (1.f / 2048);
			// Keep the packed ink normal for the hull. Effect meshes instead
			// carry the authored color used by their native texture stages.
			v->rgba = (s.flags & EFFECT) ? corner->color : (v->rgba & 0xffffff) | (corner->color & 0xff000000);
		}
	}
	return true;
}

static C3D_Tex *texture_for(int id, const Unit &binding, bool shiny) {
	if (!binding.image) {
		return &paper;
	}
	Active &a = *active[id];
	const unsigned key = binding.image - 1;
	const Image *pair = a.view.images + key * 2;
	unsigned bank = shiny && pair[0].start != pair[1].start;
	const Image &im = pair[bank];
	C3D_Tex &tex = a.palette[bank][key];
	if (!tex.data) {
		if (!textureInit(&tex, im.w, im.h, 1, (GPU_TEXCOLOR)im.format) ||
				tex.size != im.size() || !stream_read(partner_data[id].material + a.view.h->pixels + im.start, tex.data, tex.size)) {
			stream_error = true;
			return nullptr;
		}
		C3D_TexFlush(&tex);
	}
	C3D_TexSetWrap(&tex, (GPU_TEXTURE_WRAP_PARAM)(binding.wrap & 3), (GPU_TEXTURE_WRAP_PARAM)(binding.wrap >> 2));
	return &tex;
}

static void reset() {
	for (int i = 0; i < 3; ++i) {
		uniform(locUV + i, 1, 1, 0, 0);
		C3D_TexBind(i, &paper);
	}
	for (int i = 0; i < 6; ++i) {
		C3D_SetTexEnv(i, nullptr);
	}
	C3D_TexEnv *env = C3D_GetTexEnv(0);
	C3D_TexEnvSrc(env, C3D_Both, GPU_TEXTURE0, GPU_PRIMARY_COLOR);
	C3D_TexEnvFunc(env, C3D_Both, GPU_MODULATE);
	C3D_TexEnvBufUpdate(C3D_Both, 0);
	C3D_TexEnvBufColor(0);
	C3D_StencilTest(false, GPU_ALWAYS, 0, 255, 255);
	C3D_StencilOp(GPU_STENCIL_KEEP, GPU_STENCIL_KEEP, GPU_STENCIL_KEEP);
	C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_ALL);
	C3D_AlphaTest(true, GPU_GREATER, 10);
	C3D_CullFace(GPU_CULL_NONE);
	C3D_AlphaBlend(GPU_BLEND_ADD, GPU_BLEND_ADD, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA);
	uniform(locPaint, 0, 0, 1.f / 255, 0);
}

static void combine(const Surface &s, bool hull) {
	// Restore all six combiner stages on fire and smoke. For watercolor
	// keep the authored pigment, retaining the native alpha chain on masks,
	// including the iris alpha multiplied by the animated eyelid mask.
	for (int i = 0; i < 6; ++i) {
		const uint32_t *stage = s.stages[i];
		C3D_TexEnv *env = C3D_GetTexEnv(i);
		C3D_TexEnvInit(env);
		if (s.flags & EFFECT) {
			env->srcRgb = stage[0] & 0xfff;
			env->opRgb = stage[1] & 0xfff;
			env->funcRgb = stage[2] & 15;
			env->scaleRgb = stage[4] & 3;
		} else if (!i) {
			C3D_TexEnvSrc(env, C3D_RGB, GPU_TEXTURE0, GPU_PRIMARY_COLOR);
			C3D_TexEnvFunc(env, C3D_RGB, GPU_MODULATE);
		}
		if ((s.flags & EFFECT) || (s.alpha & 1)) {
			env->srcAlpha = (stage[0] >> 16) & 0xfff;
			env->opAlpha = (stage[1] >> 12) & 0xfff;
			env->funcAlpha = (stage[2] >> 16) & 15;
			env->scaleAlpha = (stage[4] >> 16) & 3;
		} else if (!i) {
			C3D_TexEnvSrc(env, C3D_Alpha, GPU_TEXTURE0);
		}
		env->color = stage[3];
	}
	C3D_TexEnvBufUpdate(C3D_RGB, (s.update >> 8) & 15);
	C3D_TexEnvBufUpdate(C3D_Alpha, (s.update >> 12) & 15);
	C3D_TexEnvBufColor(s.buffer);
	const bool blend = (s.flags & BLEND) && !hull;
	C3D_AlphaBlend(GPU_BLEND_ADD, GPU_BLEND_ADD, blend ? GPU_SRC_ALPHA : GPU_ONE,
			blend ? GPU_ONE_MINUS_SRC_ALPHA : GPU_ZERO, GPU_ONE, GPU_ZERO);
	C3D_AlphaTest(s.alpha & 1, (GPU_TESTFUNC)((s.alpha >> 4) & 7), (s.alpha >> 8) & 255);
}

// The smoke shader uses the three corners as emission points. Expand the
// skinned positions into facing quads before the stencil test. Vertex alpha
// selects the phase of the eight-cell grayscale sheet.
static void emit(int first, unsigned count, float angle, float height, float offset, C3D_Tex *map) {
	const float co = cosf(angle), si = sinf(angle);
	const float x = camRight * co + camSin * si;
	const float z = camRight * si - camSin * co;
	const int start = cursor3d;
	uniform(locUV, 1, 1, 0, 0);
	for (unsigned i = 0; i < count && cursor3d + 6 <= vertexLimit; ++i) {
		const WorldVertex &v = stream[first + i];
		float cycle = (v.rgba >> 24) / 256.f - offset;
		cycle -= floorf(cycle);
		float radius = height * (.11f + .12f * cycle) * (v.rgba & 255) / 255.f;
		float u = floorf(cycle * 8) * .125f;
		static constexpr int indices[] = { 0, 1, 2, 0, 2, 3 };
		for (int corner : indices) {
			float dx = (corner == 1 || corner == 2) ? radius : -radius;
			float dy = corner >= 2 ? radius : -radius;
			Point p = pt(v.p.x + x * dx + z * camElev * dy,
					v.p.y + camCos * dy, v.p.z + z * dx - x * camElev * dy);
			vertex(p, u + (dx > 0 ? .123f : .002f), dy > 0 ? .99f : .01f, v.rgba);
		}
	}
	draw(start, cursor3d - start, map);
}

static bool render(int id, int start, unsigned slot, float sample, bool shiny,
		float x, float y, float z, float angle, float size) {
	const View &view = active[id]->view;
	Offset offset[3 * MAX_SURFACES];
	view.evaluate(slot ? slot : PET_IDLE, sample, offset);
	bool painted = art[id].custom == ART_PAINTED;
	bool haze = false;
	for (unsigned i = 0; i < view.h->surfaces; ++i) {
		if ((view.surfaces[i].flags & (BLEND | EFFECT)) == (BLEND | EFFECT)) {
			haze = true;
		}
	}
	float distance = view_depth(x, y + size * meshes[id].height * .5f, z);
	bool outline = painted && distance > .2f && size > .05f;
	float amount = outline ? fminf(.022f, 1.5f * distance / (120.f * cameraLens * size)) / 127 : 0;
	// Opaque surfaces, transparent overlays, then the expanded back faces.
	// Never outline an iris or a stencil proxy.
	for (int pass = 0; pass < (outline ? 3 : 2); ++pass) {
		bool hull = pass == 2;
		int base = start;
		for (unsigned i = 0; i < view.h->surfaces; ++i) {
			const Surface &s = view.surfaces[i];
			int first = base;
			base += s.count;
			bool effect = s.flags & EFFECT;
			// Do not paint an untextured clipping volume as a white box.
			if (!s.unit[0].image) {
				continue;
			}
			bool overlay_pass = s.flags & (EFFECT | BLEND | IRIS);
			if (hull ? overlay_pass : overlay_pass != (pass == 1)) {
				continue;
			}
			C3D_Tex *maps[3];
			for (unsigned j = 0; j < 3; ++j) {
				const Unit &u = s.unit[j];
				const Offset &t = offset[3 * i + j];
				float drift = haze && effect ? ((frame % 192) / 192.f) : 0;
				uniform(locUV + j, u.sx, u.sy, -u.sx * t.u + (j == 0 ? drift : 0),
						-u.sy * t.v - (j == 1 ? drift : 0));
				maps[j] = texture_for(id, u, shiny);
				if (!maps[j]) {
					reset();
					return false;
				}
			}
			for (int j = 1; j < 3; ++j) {
				C3D_TexBind(j, maps[j]);
			}
			combine(s, hull);
			uint32_t stencil = hull ? 0 : s.stencil;
			GPU_TESTFUNC test = (GPU_TESTFUNC)((stencil >> 4) & 7);
			bool core = effect && (stencil & 1) && test == GPU_ALWAYS;
			if (haze && !hull) {
				// The outer volume encloses the face. Reserve the high stencil
				// bit for the opaque silhouette and keep the cloud outside it.
				int ref = (stencil >> 16) & 127;
				if (!effect) {
					C3D_StencilTest(true, GPU_ALWAYS, 128, 255, 255);
				} else if (core) {
					C3D_StencilTest(true, GPU_EQUAL, ref, 128, 255);
				} else {
					C3D_StencilTest(true, GPU_EQUAL, ref, 255, 0);
					// Use the moving color maps for translucent smoke in the
					// absence of the original geometry shader's color inputs.
					C3D_TexEnv *env = C3D_GetTexEnv(0);
					C3D_TexEnvInit(env);
					C3D_TexEnvColor(env, s.stages[0][3]);
					C3D_TexEnvSrc(env, C3D_RGB, GPU_CONSTANT);
					C3D_TexEnvSrc(env, C3D_Alpha, GPU_TEXTURE0, GPU_TEXTURE1);
					C3D_TexEnvOpAlpha(env, GPU_TEVOP_A_SRC_R, GPU_TEVOP_A_SRC_R);
					C3D_TexEnvFunc(env, C3D_Alpha, GPU_ADD);
					for (int j = 1; j < 6; ++j) {
						C3D_SetTexEnv(j, nullptr);
					}
					env = C3D_GetTexEnv(1);
					C3D_TexEnvColor(env, s.stages[1][3]);
					C3D_TexEnvSrc(env, C3D_RGB, GPU_CONSTANT, GPU_PREVIOUS, GPU_TEXTURE0);
					C3D_TexEnvFunc(env, C3D_RGB, GPU_INTERPOLATE);
					C3D_TexEnvSrc(env, C3D_Alpha, GPU_PREVIOUS, GPU_TEXTURE2);
					C3D_TexEnvOpAlpha(env, GPU_TEVOP_A_SRC_ALPHA, GPU_TEVOP_A_ONE_MINUS_SRC_R);
					C3D_TexEnvFunc(env, C3D_Alpha, GPU_MODULATE);
				}
			} else {
				C3D_StencilTest(stencil & 1, test, (stencil >> 16) & 255, stencil >> 24, (stencil >> 8) & 255);
			}
			C3D_StencilOp(GPU_STENCIL_KEEP, GPU_STENCIL_KEEP, GPU_STENCIL_REPLACE);
			C3D_DepthTest(true, overlay_pass ? GPU_GEQUAL : GPU_GREATER,
					core ? (GPU_WRITEMASK)0 : (s.flags & DEPTH_WRITE) ? GPU_WRITE_ALL
																	  : GPU_WRITE_COLOR);
			C3D_CullFace(hull ? GPU_CULL_BACK_CCW : (s.flags & CULL) ? GPU_CULL_FRONT_CCW
																	 : GPU_CULL_NONE);
			if (hull) {
				uniform(locPaint, amount, -128 * amount, 0, .092f);
			} else if (painted && !effect) {
				uniform(locPaint, 0, 0, 0, 1);
			} else {
				uniform(locPaint, 0, 0, 1.f / 255, 0);
			}
			if (core && s.alpha == 0x3361 && !s.unit[1].image) {
				float time = haze ? -(frame % 48) / 48.f : offset[3 * i].u;
				emit(first, s.count, angle, meshes[id].height, time, maps[0]);
			} else {
				draw(first, s.count, maps[0]);
			}
		}
	}
	reset();
	return true;
}
} // namespace Battler
#endif // BATTLER_RENDER_H
