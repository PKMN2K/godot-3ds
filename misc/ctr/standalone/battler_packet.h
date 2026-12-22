/**************************************************************************/
/*  battler_packet.h                                                      */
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

#ifndef BATTLER_PACKET_H
#define BATTLER_PACKET_H

#include <stdint.h>

// BMT1 is little-endian. Offsets into the pixel bank and curve samples are
// relative to their respective tables. No native pointers appear on disk.
namespace Battler {
enum { MAX_TEXTURES = 48,
	MAX_SURFACES = 16,
	MAX_PACKET = 8 * 1024 * 1024 };
enum { EFFECT = 1,
	BLEND = 2,
	DEPTH_WRITE = 4,
	IRIS = 8,
	CULL = 16 };

struct Header {
	uint32_t magic, bytes, pixels, vertices, surfaces, textures, tracks, corners;
};
struct Unit {
	uint32_t image, wrap;
	float sx, sy, tx, ty;
};
struct Surface {
	uint32_t count, flags, alpha, stencil;
	Unit unit[3];
	uint32_t update, buffer, stages[6][5];
};
struct Image {
	uint32_t w, h, format, start;
	uint32_t size() const {
		static constexpr uint8_t bpp[] = { 32, 24, 16, 16, 16, 16, 16, 8, 8, 8, 4, 4, 4, 8 };
		return format < sizeof(bpp) ? w * h * bpp[format] / 8 : 0;
	}
};
struct Track {
	uint32_t slot, key, samples, offset;
};
struct Corner {
	int16_t u, v;
	uint32_t color;
};
struct Offset {
	float u, v;
};
static_assert(sizeof(Header) == 32 && sizeof(Surface) == 216 && sizeof(Image) == 16 &&
		sizeof(Track) == 16 && sizeof(Corner) == 8 && sizeof(Offset) == 8);

inline bool header_ok(const Header &h, unsigned bytes, unsigned vertices) {
	if (h.magic != 0x31544d42 || h.bytes != bytes || bytes > MAX_PACKET ||
			!vertices || h.vertices != vertices || vertices > 3 * 12288 ||
			!h.surfaces || h.surfaces > MAX_SURFACES || !h.textures ||
			h.textures > MAX_TEXTURES || h.tracks > 18 * 3 * MAX_SURFACES) {
		return false;
	}
	unsigned first = sizeof(Header) + h.surfaces * sizeof(Surface) + 2 * h.textures * sizeof(Image) + h.tracks * sizeof(Track);
	return first <= h.corners && h.corners <= bytes && !(h.corners & 3) &&
			h.pixels == h.corners + vertices * sizeof(Corner) && h.pixels <= bytes;
}

// Only pass supported texture combiners and unit selectors to the GPU.
// RGB is synthesized for painted surfaces. Alpha can still use a mask.
inline bool valid_stages(const Surface &s) {
	for (const auto &stage : s.stages) {
		for (unsigned channel = 0; channel < 2; ++channel) {
			if (!(s.flags & EFFECT) && (!channel || !(s.alpha & 1))) {
				continue;
			}
			unsigned shift = channel * 16;
			if (((stage[2] >> shift) & 15) > 9 || ((stage[4] >> shift) & 3) == 3) {
				return false;
			}
			for (unsigned arg = 0; arg < 12; arg += 4) {
				unsigned src = (stage[0] >> (shift + arg)) & 15;
				if (src > 5 && src < 13) {
					return false;
				}
			}
		}
	}
	return true;
}

struct View {
	const Header *h;
	const Surface *surfaces;
	const Image *images;
	const Track *tracks;
	const Offset *values;
	const Corner *corners;

	// Caller reads the header first and limits resident data to h->pixels.
	bool open(const void *data, unsigned resident, unsigned bytes, unsigned vertices) {
		if (!data || resident < sizeof(Header)) {
			return false;
		}
		h = static_cast<const Header *>(data);
		if (!header_ok(*h, bytes, vertices) || h->pixels > resident) {
			return false;
		}
		surfaces = reinterpret_cast<const Surface *>(h + 1);
		images = reinterpret_cast<const Image *>(surfaces + h->surfaces);
		tracks = reinterpret_cast<const Track *>(images + 2 * h->textures);
		values = reinterpret_cast<const Offset *>(tracks + h->tracks);
		corners = reinterpret_cast<const Corner *>(static_cast<const uint8_t *>(data) + h->corners);
		unsigned remaining = vertices;
		for (unsigned i = 0; i < h->surfaces; ++i) {
			const Surface &s = surfaces[i];
			if (!s.count || s.count > remaining || s.count % 3 || s.flags > 31 || !valid_stages(s)) {
				return false;
			}
			remaining -= s.count;
			for (const Unit &u : s.unit) {
				if (u.image > h->textures || u.wrap > 15 ||
						!(u.sx > -4096 && u.sx < 4096 && u.sy > -4096 && u.sy < 4096 &&
								u.tx > -4096 && u.tx < 4096 && u.ty > -4096 && u.ty < 4096)) {
					return false;
				}
			}
		}
		if (remaining) {
			return false;
		}
		for (unsigned i = 0; i < 2 * h->textures; ++i) {
			const Image &im = images[i];
			if (im.w < 8 || im.h < 8 || im.w > 1024 || im.h > 1024 ||
					(im.w & (im.w - 1)) || (im.h & (im.h - 1)) || !im.size() ||
					(im.start & 3) || im.start > bytes - h->pixels || im.size() > bytes - h->pixels - im.start) {
				return false;
			}
		}
		unsigned count = 0;
		uint32_t seen[3 * MAX_SURFACES] = {};
		for (unsigned i = 0; i < h->tracks; ++i) {
			const Track &t = tracks[i];
			if (!t.slot || t.slot > 18 || t.key >= h->surfaces * 3 ||
					!t.samples || t.samples > 301 || t.offset != count * sizeof(Offset) ||
					(seen[t.key] & (1u << t.slot))) {
				return false;
			}
			seen[t.key] |= 1u << t.slot;
			count += t.samples;
		}
		if (reinterpret_cast<const uint8_t *>(values) - static_cast<const uint8_t *>(data) + count * sizeof(Offset) != h->corners) {
			return false;
		}
		for (unsigned i = 0; i < count; ++i) {
			const Offset &o = values[i];
			if (!(o.u > -4096 && o.u < 4096 && o.v > -4096 && o.v < 4096)) {
				return false;
			}
		}
		return true;
	}

	// Matrix interpolation must never smear two expression cells together.
	// Sample the last authored 30 Hz key, holding the final frame on a hit.
	void evaluate(unsigned slot, float sample, Offset *out) const {
		for (unsigned i = 0; i < h->surfaces; ++i) {
			for (int j = 0; j < 3; ++j) {
				const Unit &u = surfaces[i].unit[j];
				out[3 * i + j] = { u.tx, u.ty };
			}
		}
		for (unsigned i = 0; i < h->tracks; ++i) {
			const Track &t = tracks[i];
			if (t.slot == slot) {
				unsigned frame = !(sample > 0) ? 0 : sample >= t.samples ? t.samples - 1
																		 : (unsigned)sample;
				out[t.key] = values[t.offset / sizeof(Offset) + frame];
			}
		}
	}
};
} // namespace Battler
#endif // BATTLER_PACKET_H
