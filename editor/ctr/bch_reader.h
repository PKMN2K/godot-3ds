// SPDX-License-Identifier: MIT
// BCH/H3D static mesh decoder. Format references and fixtures in misc/ctr.
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

namespace ctr_bch {
struct Vertex {
	float xyz[3]{}, normal[3]{}, rgba[4]{ 1, 1, 1, 1 }, uv[2]{};
};
struct Surface {
	std::string name, texture;
	float matrix[12]{};
	std::vector<Vertex> vertices;
	std::vector<int> indices;
	bool has_normal = false, has_color = false, has_uv = false, skinned = false;
};
struct Texture {
	std::string name;
	unsigned width, height;
	std::vector<uint8_t> pixels;
};

class Reader {
	std::vector<uint8_t> data;
	size_t work = 0;
	uint32_t content = 0, content_size = 0, commands = 0, commands_size = 0, raw = 0, raw_size = 0, ext = 0, ext_size = 0;
	unsigned version = 0;
	static bool within(size_t pos, size_t n, size_t start, size_t len) {
		return pos >= start && n <= len && pos - start <= len - n;
	}
	bool info(size_t pos, size_t len) const { return within(pos, len, content, content_size); }
	bool buffer(size_t pos, size_t len) const { return within(pos, len, raw, raw_size) || within(pos, len, ext, ext_size); }
	bool fail(const char *why) {
		error = why;
		return false;
	}
	uint32_t u32(size_t p) const {
		return data[p] | uint32_t(data[p + 1]) << 8 | uint32_t(data[p + 2]) << 16 | uint32_t(data[p + 3]) << 24;
	}
	uint16_t u16(size_t p) const { return data[p] | uint16_t(data[p + 1]) << 8; }
	static float f32(uint32_t bits) {
		float f;
		std::memcpy(&f, &bits, 4);
		return f;
	}
	static float f24(uint32_t v) {
		return (v & 0x7fffff) ? f32(((v & 0x800000) << 8) | (((v >> 16 & 127) + 64) << 23) | ((v & 65535) << 7)) : 0;
	}
	std::string label(size_t p) const {
		std::string ret;
		if (!p) {
			return ret;
		}
		while (p < data.size() && data[p] && ret.size() < 240) {
			ret += char(data[p++]);
		}
		return ret;
	}
	bool relocate() {
		if (data.size() < 68 || std::memcmp(data.data(), "BCH\0", 4) != 0) {
			return fail("Expected a standalone BCH file.");
		}
		version = data[4];
		if (version < 7 || version > 0x23) {
			return fail("Unsupported BCH revision.");
		}
		unsigned count = version >= 0x21 ? 6 : 5;
		uint32_t addr[6]{}, length[6]{};
		for (unsigned i = 0; i < count; i++) {
			addr[i] = u32(8 + i * 4);
			length[i] = u32(8 + (i + count) * 4);
			if (!within(addr[i], length[i], 0, data.size())) {
				return fail("Invalid BCH section size.");
			}
		}
		content = addr[0];
		content_size = length[0];
		commands = addr[2];
		commands_size = length[2];
		raw = addr[3];
		raw_size = length[3];
		if (count == 6) {
			ext = addr[4];
			ext_size = length[4];
		}
		uint32_t rel = addr[count - 1], size = length[count - 1];
		if (!info(content, 48) || size % 4 || size > 16 * 1024 * 1024) {
			return fail("Invalid relocation table.");
		}
		uint32_t base[] = { content, addr[1], commands, commands, raw, raw, raw, raw | 0x80000000u, raw, ext, ext, ext, ext | 0x80000000u, ext, 0, 0 };
		for (size_t i = rel; i < rel + size; i += 4) {
			uint32_t entry = u32(i), src = entry >> 29, dst = entry >> 25 & 15;
			if (version > 7 && version < 0x21 && dst >= 6) {
				--dst;
			}
			uint32_t pos = base[src] + (entry & 0x1ffffff) * (dst == 1 ? 1 : 4);
			if (!info(pos, 4) && !within(pos, 4, commands, commands_size)) {
				return fail("Invalid relocation address.");
			}
			uint32_t value = u32(pos) + base[dst];
			for (int k = 0; k < 4; k++) {
				data[pos + k] = uint8_t(value >> (8 * k));
			}
		}
		return true;
	}
	struct GPU {
		uint32_t reg[0x300]{};
		float offset[4]{}, scale[8]{ 1, 1, 1, 1, 1, 1, 1, 1 };
	};
	bool read_gpu(size_t ptr, GPU &gpu) {
		uint32_t p = u32(ptr), words = u32(ptr + 4);
		if (!words || words > 65536 || !within(p, 4 * words, commands, commands_size) || (work += words) > 16000000) {
			return fail("Invalid PICA command list.");
		}
		unsigned uniform = 0, slot = 0;
		uint32_t packed[3]{};
		bool full = false;
		for (unsigned i = 0; i < words;) {
			if (i + 2 > words) {
				return fail("Truncated PICA packet.");
			}
			uint32_t first = u32(p + i * 4), header = u32(p + (i + 1) * 4);
			i += 2;
			unsigned extra = header >> 20 & 0x7ff;
			if (i + extra > words) {
				return fail("Invalid PICA parameter count.");
			}
			for (unsigned k = 0; k <= extra; k++) {
				unsigned reg = (header & 65535) + ((header >> 31) ? k : 0);
				uint32_t par = k ? u32(p + 4 * i++) : first;
				if (reg < 0x300) {
					gpu.reg[reg] = par;
				}
				if (reg == 0x2c0) {
					uniform = par & 255;
					full = par >> 31;
					slot = 0;
				}
				if (reg < 0x2c1 || reg > 0x2c8) {
					continue;
				}
				float *v = uniform == 6 ? gpu.offset : uniform == 7 ? gpu.scale
						: uniform == 8								? gpu.scale + 4
																	: nullptr;
				if (full) {
					if (v) {
						v[3 - slot] = f32(par);
					}
					if (++slot == 4) {
						++uniform;
						slot = 0;
					}
				} else {
					packed[slot++] = par;
					if (slot == 3) {
						if (v) {
							v[0] = f24(packed[2]);
							v[1] = f24(packed[2] >> 24 | packed[1] << 8);
							v[2] = f24(packed[1] >> 16 | packed[0] << 16);
							v[3] = f24(packed[0] >> 8);
						}
						++uniform;
						slot = 0;
					}
				}
			}
			i += (i & 1);
		}
		return true;
	}
	bool read_mesh(size_t model, size_t mesh, unsigned number) {
		GPU gpu;
		if (!read_gpu(mesh + 8, gpu)) {
			return false;
		}
		Surface s;
		s.name = label(u32(model + 132)) + "_" + std::to_string(number);
		for (int k = 0; k < 12; k++) {
			s.matrix[k] = f32(u32(model + 4 + 4 * k));
			if (!std::isfinite(s.matrix[k])) {
				return fail("Invalid transform.");
			}
		}
		unsigned mat = u16(mesh);
		if (mat < u32(model + 56) && version >= 0x21) {
			size_t m = u32(model + 52) + mat * 44;
			if (info(m, 44)) {
				s.texture = label(u32(m + 28));
			}
		}
		uint32_t sub = u32(mesh + 16), count = u32(mesh + 20), highest = 0;
		if (!count || count > 4096 || !info(sub, 52 * count)) {
			return fail("Unsupported submesh table.");
		}
		for (size_t i = 0; i < count; i++) {
			GPU index;
			size_t part = sub + 52 * i;
			s.skinned |= data[part] != 0;
			if (!read_gpu(part + 44, index)) {
				return false;
			}
			uint32_t addr = index.reg[0x227], n = index.reg[0x228], mode = index.reg[0x25e] >> 8 & 3;
			unsigned bytes = 1 + (addr >> 31);
			addr &= 0x7fffffff;
			if (n < 3 || n > 1500000 || (work += n) > 16000000 || !buffer(addr, n * bytes) ||
					(mode == 0 && n % 3) || mode == 3) {
				return fail("Invalid index data or unsupported primitive.");
			}
			auto at = [&](unsigned j) -> uint32_t { return bytes == 2 ? u16(addr + 2 * j) : data[addr + j]; };
			for (unsigned j = 2; j < n; j += mode ? 1 : 3) {
				uint32_t a = at(mode == 2 ? 0 : j - 2), b = at(j - 1), c = at(j);
				if (mode == 1 && (j & 1)) {
					std::swap(a, b);
				}
				if (a == b || a == c || b == c) {
					continue;
				}
				highest = std::max({ highest, a, b, c });
				// PICA uses counter-clockwise faces and Godot uses clockwise.
				s.indices.push_back(a);
				s.indices.push_back(c);
				s.indices.push_back(b);
			}
		}
		uint32_t *r = gpu.reg, start = r[0x203], stride = r[0x205] >> 16 & 255, attrs = r[0x205] >> 28;
		if (!stride || !attrs || attrs > 12 || s.indices.empty() || !buffer(start, (highest + 1) * stride) ||
				(work += (highest + 1) * 4) > 16000000) {
			return fail("Unsupported vertex buffer layout.");
		}
		auto pair = [&](unsigned j) { return r[j] | uint64_t(r[j + 1]) << 32; };
		struct Attribute {
			unsigned semantic, fmt, components, offset;
		};
		Attribute layout[12]{};
		unsigned used = 0;
		bool position = false;
		for (unsigned a = 0; a < attrs; a++) {
			unsigned id = pair(0x204) >> (a * 4) & 15;
			if (id >= 12) {
				return fail("Unsupported PICA padding attribute.");
			}
			unsigned fmt = pair(0x201) >> (4 * id) & 15, semantic = pair(0x2bb) >> (4 * id) & 15;
			unsigned type = fmt & 3, num = (fmt >> 2) + 1;
			if (type >= 2) {
				used += used & 1;
			}
			layout[a] = { semantic, type, num, used };
			used += num * (type == 3 ? 4 : type == 2 ? 2
													 : 1);
			position |= semantic == 0 && num >= 3;
			s.has_normal |= semantic == 1;
			s.has_color |= semantic == 3;
			s.has_uv |= semantic == 4;
			s.skinned |= semantic == 7 || semantic == 8;
		}
		if (!position || used > stride) {
			return fail("Invalid vertex attributes.");
		}
		s.vertices.resize(highest + 1);
		for (unsigned i = 0; i <= highest; i++) {
			Vertex &out = s.vertices[i];
			for (unsigned j = 0; j < attrs; j++) {
				auto a = layout[j];
				unsigned p = start + i * stride + a.offset;
				float *values = a.semantic == 0 ? out.xyz : a.semantic == 1 ? out.normal
						: a.semantic == 3									? out.rgba
						: a.semantic == 4									? out.uv
																			: nullptr;
				if (!values) {
					continue;
				}
				unsigned limit = a.semantic == 3 ? 4 : a.semantic == 4 ? 2
																	   : 3;
				for (unsigned k = 0; k < std::min(a.components, limit); k++) {
					float v;
					if (a.fmt == 0) {
						v = int8_t(data[p++]);
					} else if (a.fmt == 1) {
						v = data[p++];
					} else if (a.fmt == 2) {
						v = int16_t(u16(p));
						p += 2;
					} else {
						v = f32(u32(p));
						p += 4;
					}
					values[k] = v * gpu.scale[a.semantic] + (a.semantic == 0 ? gpu.offset[k] : 0);
					if (!std::isfinite(values[k]) || std::abs(values[k]) > 1e8f) {
						return fail("Invalid vertex component.");
					}
				}
			}
			out.uv[1] = 1.0f - out.uv[1];
		}
		surfaces.push_back(std::move(s));
		return true;
	}
	// Each 8x8 ETC tile stores four 4x4 subtiles. Selectors run down columns.
	void etc_pixel(uint8_t *dst, unsigned addr, bool alpha, unsigned x, unsigned y) const {
		static const int modifiers[8][2] = { { 2, 8 }, { 5, 17 }, { 9, 29 }, { 13, 42 }, { 18, 60 }, { 24, 80 }, { 33, 106 }, { 47, 183 } };
		unsigned bit = 4 * (x & 3) + (y & 3);
		dst[3] = 255;
		if (alpha) {
			dst[3] = ((data[addr + bit / 2] >> ((bit & 1) * 4)) & 15) * 17;
			addr += 8;
		}
		uint32_t selectors = u32(addr);
		uint8_t header = data[addr + 4];
		bool second = (header & 1) ? (y & 2) : (x & 2);
		unsigned table = header >> (second ? 2 : 5) & 7;
		int change = modifiers[table][(selectors >> bit) & 1];
		if ((selectors >> (16 + bit)) & 1) {
			change = -change;
		}
		for (int k = 0; k < 3; k++) {
			unsigned value = data[addr + 7 - k];
			int base;
			if (header & 2) {
				int lum = int(value >> 3) + (second ? int(value & 7) - int(value & 4) * 2 : 0);
				lum = std::clamp(lum, 0, 31);
				base = (lum << 3) | (lum >> 2);
			} else {
				base = ((value >> (second ? 0 : 4)) & 15) * 17;
			}
			dst[k] = uint8_t(std::clamp(base + change, 0, 255));
		}
	}
	bool read_texture(size_t t) {
		if (!info(t, 32)) {
			return fail("Invalid texture table.");
		}
		GPU gpu;
		if (!read_gpu(t, gpu)) {
			return false;
		}
		unsigned fmt = data[t + 24], addr = gpu.reg[0x85], w = (gpu.reg[0x82] >> 16) & 2047, h = gpu.reg[0x82] & 2047;
		if (fmt > 13) {
			skipped_textures = true;
			return true;
		}
		static const unsigned bits[] = { 32, 24, 16, 16, 16, 16, 16, 8, 8, 8, 4, 4, 4, 8 };
		unsigned bpp = bits[fmt] / 8;
		if (!w || !h || (w | h) % 8 || w > 1024 || h > 1024 || !buffer(addr, w * h * bits[fmt] / 8) || (work += w * h) > 16000000) {
			return fail("Invalid texture dimensions or address.");
		}
		Texture tex{ label(u32(t + 28)), w, h, {} };
		tex.pixels.resize(w * h * 4);
		for (unsigned y = 0; y < h; y++) {
			for (unsigned x = 0; x < w; x++) {
				unsigned morton = (x & 1) | ((y & 1) << 1) | ((x & 2) << 1) | ((y & 2) << 2) | ((x & 4) << 2) | ((y & 4) << 3);
				unsigned pixel = (y / 8 * w / 8 + x / 8) * 64 + morton;
				unsigned src = addr + pixel * bits[fmt] / 8;
				uint8_t *dst = tex.pixels.data() + ((h - 1 - y) * w + x) * 4;
				if (fmt >= 12) {
					etc_pixel(dst, addr + (pixel / 16) * (fmt == 12 ? 8 : 16), fmt == 13, x, y);
					continue;
				}
				unsigned v = bpp >= 2 ? u16(src) : data[src];
				dst[3] = 255;
				if (fmt <= 1) {
					for (unsigned i = 0; i < bpp; i++) {
						dst[i] = data[src + bpp - 1 - i];
					}
				}
				if (fmt == 2 || fmt == 3) {
					dst[0] = (v >> 11) * 255 / 31;
					dst[1] = (fmt == 2 ? ((v >> 6) & 31) * 255 / 31 : ((v >> 5) & 63) * 255 / 63);
					dst[2] = ((v >> (fmt == 2 ? 1 : 0)) & 31) * 255 / 31;
					if (fmt == 2) {
						dst[3] = (v & 1) * 255;
					}
				}
				if (fmt == 4) {
					for (unsigned i = 0; i < 4; i++) {
						dst[i] = ((v >> (12 - 4 * i)) & 15) * 17;
					}
				}
				if (fmt == 5) {
					dst[0] = dst[1] = dst[2] = v >> 8;
					dst[3] = v & 255;
				}
				if (fmt == 6) {
					dst[0] = v >> 8;
					dst[1] = v & 255;
					dst[2] = 0;
				}
				if (fmt >= 7) {
					if (fmt == 10 || fmt == 11) {
						v = ((v >> ((pixel & 1) * 4)) & 15) * 17;
					}
					dst[0] = dst[1] = dst[2] = (fmt == 8 || fmt == 11) ? 255 : fmt == 9 ? (v >> 4) * 17
																						: v;
					if (fmt == 8 || fmt == 11) {
						dst[3] = v;
					}
					if (fmt == 9) {
						dst[3] = (v & 15) * 17;
					}
				}
			}
		}
		textures.push_back(std::move(tex));
		return true;
	}

public:
	std::vector<Surface> surfaces;
	std::vector<Texture> textures;
	bool skipped_textures = false;
	std::string error;
	bool parse(const uint8_t *bytes, size_t size) {
		*this = Reader();
		if (!bytes || size > 64 * 1024 * 1024) {
			return fail("BCH exceeds the 64 MiB import limit.");
		}
		data.assign(bytes, bytes + size);
		if (!relocate()) {
			return false;
		}
		unsigned list = u32(content), n = u32(content + 4);
		if (!n || n > 1024 || !info(list, n * 4)) {
			return fail("No valid model dictionary.");
		}
		for (unsigned i = 0; i < n; i++) {
			size_t model = u32(list + 4 * i);
			if (!info(model, 152)) {
				return fail("Invalid model header.");
			}
			unsigned meshes = u32(model + 64), count = u32(model + 68);
			if (count > 4096 || (count && !info(meshes, count * 56)) || surfaces.size() + count > 4096) {
				return fail("Invalid mesh list.");
			}
			for (unsigned j = 0; j < count; j++) {
				if (!read_mesh(model, meshes + 56 * j, j)) {
					return false;
				}
			}
		}
		unsigned tex = u32(content + 36), nt = u32(content + 40);
		if (nt > 1024 || (nt && !info(tex, nt * 4))) {
			return fail("Invalid texture dictionary.");
		}
		for (unsigned j = 0; j < nt; j++) {
			if (!read_texture(u32(tex + 4 * j))) {
				return false;
			}
		}
		return !surfaces.empty() || fail("No triangulated meshes.");
	}
};
} //namespace ctr_bch
