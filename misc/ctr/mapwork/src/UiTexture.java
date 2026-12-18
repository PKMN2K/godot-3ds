// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.setup.MapCard.le;
import static ctrmap.setup.MapChanges.check;

import java.awt.image.BufferedImage;
import java.io.IOException;
import java.nio.ByteBuffer;

/**
 * Little-endian BCLIM pixels. Only the pixel area is edited, never the footer or layout.
 */
final class UiTexture {
	static final String[] FORMATS = { "L8", "A8", "LA4", "LA8", "HILO8", "RGB565", "RGB8",
		"RGB5A1", "RGBA4", "RGBA8", "ETC1", "ETC1A4", "L4", "A4" };
	private static final int[] BITS = { 8, 8, 8, 16, 16, 16, 24, 16, 16, 32, 4, 8, 4, 4 };
	final int w, h, fmt, stride, base;
	final ByteBuffer b;

	static int padded(int size) {
		return Math.max(8, Integer.highestOneBit(size - 1) * 2);
	}
	UiTexture(byte[] data, int offset, int length) throws IOException {
		b = le(data);
		base = offset;
		int f = offset + length - 40;
		check(offset >= 0 && length >= 40 && offset <= data.length - length &&
						b.getInt(f) == 0x4d494c43 && b.getInt(f + 4) == 0x0014feff &&
						b.getInt(f + 12) == length && b.getInt(f + 20) == 0x67616d69 &&
						b.getInt(f + 36) == length - 40,
				"Invalid BCLIM header.");
		w = b.getShort(f + 28);
		h = b.getShort(f + 30);
		fmt = b.getInt(f + 32);
		check(w > 0 && h > 0 && w <= 1024 && h <= 1024 &&
						fmt >= 0 && fmt < BITS.length && fmt != 4,
				"Unsupported UI image.");
		int width = padded(w), height = padded(h);
		// Some narrow ETC strips reserve a minimum 16-pixel pitch.
		if (fmt == 10 && width == 8 && length - 40 == 8 * height)
			width = 16;
		stride = width;
		check(stride * height * BITS[fmt] / 8 == length - 40, "Unknown UI image padding.");
	}
	private int morton(int x, int y) {
		return (y & ~7) * stride + (x & ~7) * 8 + (x & 1) + (y & 1) * 2 +
				(x & 2) * 2 + (y & 2) * 4 + (x & 4) * 4 + (y & 4) * 8;
	}
	private static int to8(int x, int n) {
		return ((x & n) * 255 + n / 2) / n;
	}
	private static int color(int r, int g, int b, int a) {
		return a << 24 | r << 16 | g << 8 | b;
	}
	private int read(int i) {
		int pos = base + i * BITS[fmt] / 8;
		int v = b.get(pos) & 255;
		if (BITS[fmt] == 4)
			v = to8(v >> ((i & 1) * 4), 15);
		if (BITS[fmt] == 16)
			v = b.getShort(pos) & 65535;
		return switch (fmt) {
			case 0, 12 -> color(v, v, v, 255);
			case 1, 13 -> color(255, 255, 255, v);
			case 2 -> (v >> 4) * 0x111111 | (v & 15) * 17 << 24;
			case 3 -> (v >> 8) * 0x010101 | v << 24;
			case 5 -> color(to8(v >> 11, 31), to8(v >> 5, 63), to8(v, 31), 255);
			case 6 -> color(b.get(pos + 2) & 255, b.get(pos + 1) & 255, v, 255);
			case 7 -> color(to8(v >> 11, 31), to8(v >> 6, 31), to8(v >> 1, 31), (v & 1) * 255);
			case 8 -> color(to8(v >> 12, 15), to8(v >> 8, 15), to8(v >> 4, 15), to8(v, 15));
			case 9 -> Integer.rotateRight(b.getInt(pos), 8);
			default -> throw new IllegalStateException();
		};
	}
	private void write(int i, int p) {
		int pos = base + i * BITS[fmt] / 8;
		int a = p >>> 24, r = p >> 16 & 255, g = p >> 8 & 255, blue = p & 255;
		int l = (77 * r + 150 * g + 29 * blue + 128) >> 8;
		switch (fmt) {
			case 0, 1 -> b.put(pos, (byte)(fmt == 0 ? l : a));
			case 2 -> b.put(pos, (byte)((l & 240) | (a >> 4)));
			case 3 -> b.putShort(pos, (short)(l << 8 | a));
			case 5 -> b.putShort(pos, (short)((r >> 3) << 11 | (g >> 2) << 5 | (blue >> 3)));
			case 6 -> {
				b.put(pos, (byte)blue);
				b.put(pos + 1, (byte)g);
				b.put(pos + 2, (byte)r);
			}
			case 7 -> b.putShort(pos, (short)((r >> 3) << 11 | (g >> 3) << 6 | (blue >> 3) << 1 | (a >> 7)));
			case 8 -> b.putShort(pos, (short)((r >> 4) << 12 | (g >> 4) << 8 | (blue >> 4) << 4 | (a >> 4)));
			case 9 -> b.putInt(pos, Integer.rotateLeft(p, 8));
			case 12, 13 -> {
				int s = (i & 1) * 4;
				b.put(pos, (byte)((b.get(pos) & ~(15 << s)) | (((fmt == 12 ? l : a) >> 4) << s)));
			}
			default -> throw new IllegalStateException();
		}
	}
	BufferedImage decode() {
		BufferedImage out = new BufferedImage(w, h, BufferedImage.TYPE_INT_ARGB);
		if (fmt == 10 || fmt == 11) {
			int[] pixels = new int[16];
			for (int y = 0; y < h; y += 4)
				for (int x = 0; x < w; x += 4) {
					decodeBlock(block(x, y), pixels);
					for (int u = 0; u < Math.min(4, w - x); ++u)
						for (int v = 0; v < Math.min(4, h - y); ++v)
							out.setRGB(x + u, y + v, pixels[u * 4 + v]);
				}
		} else {
			for (int y = 0; y < h; ++y)
				for (int x = 0; x < w; ++x)
					out.setRGB(x, y, read(morton(x, y)));
		}
		return out;
	}
	void replace(BufferedImage in) throws IOException {
		check(in != null && in.getWidth() == w && in.getHeight() == h, "Expected a " + w + " × " + h + " PNG.");
		boolean opaque = fmt == 0 || fmt == 5 || fmt == 6 || fmt == 10 || fmt == 12;
		boolean visible = false;
		for (int y = 0; y < h; ++y)
			for (int x = 0; x < w; ++x) {
				int alpha = in.getRGB(x, y) >>> 24;
				check(!opaque || alpha == 255, FORMATS[fmt] + " needs an opaque PNG.");
				visible |= alpha > 0;
			}
		check(visible, "Empty UI texture.");
		if (fmt != 10 && fmt != 11) {
			for (int y = 0; y < h; ++y)
				for (int x = 0; x < w; ++x) {
					int i = morton(x, y), p = in.getRGB(x, y);
					if (read(i) != p)
						write(i, p);
				}
			return;
		}
		int[] pixels = new int[16];
		for (int y = 0; y < h; y += 4)
			for (int x = 0; x < w; x += 4) {
				int pos = block(x, y);
				decodeBlock(pos, pixels);
				boolean changed = false;
				for (int u = 0; u < 4; u++)
					for (int v = 0; v < 4; v++) {
						if (x + u >= w || y + v >= h)
							continue;
						int k = u * 4 + v, p = in.getRGB(x + u, y + v);
						changed |= pixels[k] != p;
						pixels[k] = p;
					}
				if (!changed)
					continue;
				if (fmt == 11) {
					long a = 0;
					for (int i = 0; i < 16; i++)
						a |= (long)(pixels[i] >>> 28) << (4 * i);
					b.putLong(pos, a);
					pos += 8;
				}
				b.putLong(pos, encodeBlock(pixels));
			}
	}
	private int block(int x, int y) {
		return base + morton(x, y) * BITS[fmt] / 8;
	}
	private static final int[][] MOD = {
		{ 2, 8, -2, -8 }, { 5, 17, -5, -17 }, { 9, 29, -9, -29 }, { 13, 42, -13, -42 },
		{ 18, 60, -18, -60 }, { 24, 80, -24, -80 }, { 33, 106, -33, -106 }, { 47, 183, -47, -183 }
	};
	static int clamp(int n) { return Math.min(255, Math.max(0, n)); }
	private static int component(int v, boolean diff, int part) {
		v &= 255;
		if (!diff)
			return (part == 0 ? v >> 4 : v & 15) * 17;
		int n = (v >> 3) + (part == 0 ? 0 : ((v & 7) ^ 4) - 4);
		return (n << 3) | (n >> 2);
	}
	private void decodeBlock(int pos, int[] pixels) {
		long alpha = fmt == 11 ? b.getLong(pos) : -1L;
		if (fmt == 11)
			pos += 8;
		int bits = b.getInt(pos), pairs = b.getInt(pos + 4);
		boolean diff = (pairs & 2) != 0;
		for (int i = 0; i < 16; i++) {
			int part = (i >> ((pairs & 1) != 0 ? 1 : 3)) & 1;
			int delta = MOD[(pairs >> (part == 0 ? 5 : 2)) & 7][(bits >> i & 1) | ((bits >> (i + 15)) & 2)];
			pixels[i] = color(clamp(component(pairs >>> 24, diff, part) + delta),
					clamp(component(pairs >>> 16, diff, part) + delta),
					clamp(component(pairs >>> 8, diff, part) + delta), (int)(alpha >>> (i * 4) & 15) * 17);
		}
	}
	// Individual mode. Test both partitions and all eight palettes. Ignore hidden RGB.
	private static long encodeBlock(int[] pixels) {
		long best = 0;
		int lowest = Integer.MAX_VALUE;
		for (int flip = 0; flip < 2; flip++) {
			int head = flip, indices = 0, total = 0;
			for (int part = 0; part <= 1; part++) {
				int r = 0, g = 0, b = 0, n = 0, shift = flip == 0 ? 3 : 1;
				for (int i = 0; i < 16; i++)
					if ((i >> shift & 1) == part) {
						int p = pixels[i], a = p >>> 28;
						n += a;
						r += a * (p >> 16 & 255);
						g += a * (p >> 8 & 255);
						b += a * (p & 255);
					}
				if (n == 0)
					continue;
				int div = n * 17;
				r = (r + div / 2) / div;
				g = (g + div / 2) / div;
				b = (b + div / 2) / div;
				head |= (r << 20 | g << 12 | b << 4) << (part == 0 ? 8 : 4);
				int cost = Integer.MAX_VALUE, choice = 0, mask = 0;
				for (int t = 0; t < 8; t++) {
					int err = 0, key = 0;
					for (int i = 0; i < 16; i++)
						if ((i >> shift & 1) == part) {
							int p = pixels[i], min = Integer.MAX_VALUE, code = 0;
							for (int j = 0; j < 4; j++) {
								int d = MOD[t][j];
								int dr = (p >> 16 & 255) - clamp(17 * r + d), dg = (p >> 8 & 255) - clamp(17 * g + d), db = (p & 255) - clamp(17 * b + d);
								int e = dr * dr + dg * dg + db * db;
								if (e < min) {
									min = e;
									code = j;
								}
							}
							err += min * (p >>> 28);
							key |= ((code & 1) | ((code & 2) << 15)) << i;
						}
					if (err < cost) {
						cost = err;
						mask = key;
						choice = t;
					}
				}
				indices |= mask;
				head |= choice << (part == 0 ? 5 : 2);
				total += cost;
			}
			if (total < lowest) {
				lowest = total;
				best = (long)head << 32 | (indices & 0xffffffffL);
			}
		}
		return best;
	}
}
