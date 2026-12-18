// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.setup.MapCard.*;
import static ctrmap.setup.MapChanges.check;

import java.io.*;
import java.nio.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.zip.*;

import javax.imageio.ImageIO;

import ctrmap.formats.garc.LZ11;

/**
 * OR Rev 2. Resolve each slot from a freshly parsed GARC and its layout archive.
 * Names never become filesystem paths. Slot identity includes the subfile (language).
 */
final class UiCard {
	private static final int[] ARCHIVES = {
		0, 2, 4, 5, 9, 11, 12, 15, 16, 17, 18, 19, 24, 25, 26, 27, 28, 30, 33, 41, 42, 43, 44, 45, 46, 47, 48,
		49, 50, 51, 52, 53, 54, 55, 56, 57, 61, 64, 65, 67, 68, 69, 70, 90, 93, 94, 95, 96, 97, 98, 103, 106,
		107, 109, 110, 111, 112, 113, 114, 131, 134, 138, 140, 141, 142, 144, 147, 148, 149, 150, 153, 155,
		157, 159, 161, 168, 171, 173, 177, 179, 187, 188, 199, 200, 201, 202, 203, 204, 205, 206, 207, 208,
		212, 213, 214, 215, 216, 217, 219, 224, 225, 226, 228, 231, 233, 234, 235, 236, 237, 238, 239, 240,
		241, 243, 244, 245, 246, 247, 248, 249, 250, 255, 258, 259, 265, 276, 278, 279, 280, 294
	};
	private final Map<String, byte[]> changes = new LinkedHashMap<>();
	private final StringBuilder index = new StringBuilder();
	private final Set<Integer> required = new HashSet<>();
	private ZipOutputStream templates;
	private int count;

	static String run(MapCard card, Path path, boolean edit) throws IOException {
		UiCard ui = new UiCard();
		ImageIO.setUseCache(false);
		if (edit) {
			ui.readTheme(path);
			ui.scan(card);
			check(ui.changes.isEmpty() && ui.count > 0, "A requested UI slot was missing in this image.");
			card.apply(null);
			for (MapCard.Entry e : card.entries) {
				if (e.replacement == null)
					continue;
				card.file.seek((long)card.blob + e.offset + e.shift);
				byte[] actual = new byte[e.replacement.length];
				card.file.readFully(actual);
				check(Arrays.equals(actual, e.replacement), "Changed UI archive did not verify.");
			}
		} else {
			try (ZipOutputStream out = new ZipOutputStream(new BufferedOutputStream(
						 Files.newOutputStream(path, StandardOpenOption.CREATE_NEW)))) {
				out.setLevel(Deflater.NO_COMPRESSION);
				ui.templates = out;
				ui.scan(card);
				out.putNextEntry(new ZipEntry("index.tsv"));
				out.write(ui.index.toString().getBytes(StandardCharsets.UTF_8));
				out.closeEntry();
			}
		}
		return ui.count + (edit ? " UI textures verified." : " UI textures found.");
	}
	private void readTheme(Path path) throws IOException {
		check(!Files.isSymbolicLink(path) && Files.size(path) <= 64 << 20, "Invalid UI theme.");
		try (ZipFile z = new ZipFile(path.toFile())) {
			check(z.getEntry("MTE-UI-1.ctr") != null && z.size() <= 8193, "Expected an Omega Ruby theme.");
			long total = 0;
			for (Enumeration<? extends ZipEntry> it = z.entries(); it.hasMoreElements();) {
				ZipEntry e = it.nextElement();
				String name = e.getName();
				if (name.equals("MTE-UI-1.ctr"))
					continue;
				check(name.matches("or_[0-9]{1,3}_[0-9]{1,5}_[0-9]{1,2}_[0-9]{1,5}\\.0\\.png") &&
								e.getSize() >= 33 && e.getSize() <= 5 << 20 && (total += e.getSize()) <= 64 << 20,
						"Invalid UI texture entry.");
				String key = name.substring(0, name.length() - 6);
				required.add(Integer.parseInt(key.split("_")[1]));
				try (InputStream in = z.getInputStream(e)) {
					byte[] bytes = in.readNBytes((int)e.getSize() + 1);
					check(bytes.length == e.getSize() && changes.put(key, bytes) == null, "Invalid or duplicate UI texture.");
				}
			}
		}
	}
	private void scan(MapCard card) throws IOException {
		for (int id : ARCHIVES) {
			if (templates == null && !required.contains(id))
				continue;
			String path = "a/" + id / 100 + "/" + id / 10 % 10 + "/" + id % 10;
			MapCard.Entry e = card.archives.get(path);
			check(e != null && e.length >= 64 && e.length <= 24 << 20, "Unsupported UI archive " + path);
			byte[] original = new byte[e.length];
			card.file.seek((long)card.blob + e.offset);
			card.file.readFully(original);
			try {
				byte[] replacement = archive(id, original);
				if (replacement != null)
					e.replacement = replacement;
			} catch (RuntimeException | IOException ex) {
				throw new IOException("UI archive " + path + " — " + ex.getMessage(), ex);
			}
		}
	}
	private byte[] archive(int id, byte[] original) throws IOException {
		ByteBuffer b = le(original);
		int base = b.getInt(16), entries = b.getShort(36) & 65535, table = 28 + b.getInt(32) + 12;
		check(b.getInt(0) == 0x47415243 && b.getInt(4) == 28 && b.getInt(20) == original.length &&
						base >= 64 && base <= original.length && b.getInt(base - 12) == 0x46494d42 &&
						table >= 40 + entries * 4 && table <= base - 12,
				"Invalid GARC.");
		ByteArrayOutputStream data = templates != null ? null : new ByteArrayOutputStream();
		ByteBuffer header = le(Arrays.copyOf(original, base));
		int last = 0, max = 0, before = count;
		for (int i = 0; i < entries; i++) {
			int at = table + b.getInt(40 + i * 4);
			check(at >= table && at <= base - 16, "Invalid allocation table.");
			int mask = b.getInt(at);
			at += 4;
			for (int sub = 0; sub < 32; sub++) {
				if ((mask & (1 << sub)) == 0)
					continue;
				int start = b.getInt(at), end = b.getInt(at + 4), len = b.getInt(at + 8);
				check(start == last && end >= start && end <= original.length - base &&
								len >= 0 && len <= end - start && end - start - len < 4,
						"Unexpected GARC spans.");
				last = end;
				String prefix = "or_" + id + "_" + i + "_" + sub + "_";
				byte[] stored = Arrays.copyOfRange(original, base + start, base + start + len);
				if (templates != null || changes.keySet().stream().anyMatch(k -> k.startsWith(prefix))) {
					int size = len >= 5 && stored[0] == 17 ? le(stored).getInt(0) >>> 8 : 0;
					boolean compressed = size > 0 && size <= (16 << 20) && stored[4] == 0;
					byte[] raw = compressed ? LZ11.decompress(stored) : stored;
					check(raw != null && (!compressed || raw.length == size), "Invalid compressed subfile.");
					int seen = count;
					inspect(raw, prefix);
					if (data != null && count != seen && compressed) {
						stored = LZ11.compress(raw);
						check(Arrays.equals(raw, LZ11.decompress(stored)), "Could not verify LZ11 data.");
					}
				}
				if (data != null) {
					header.putInt(at, data.size());
					data.write(stored);
					while ((data.size() & 3) != 0)
						data.write(255);
					header.putInt(at + 4, data.size()).putInt(at + 8, stored.length);
					max = Math.max(max, stored.length);
				}
				at += 12;
			}
		}
		check(last == original.length - base, "Unexpected end of GARC data.");
		if (data == null || count == before)
			return null;
		header.putInt(20, base + data.size()).putInt(24, max).putInt(base - 4, data.size());
		ByteArrayOutputStream out = new ByteArrayOutputStream();
		out.write(header.array());
		data.writeTo(out);
		return out.toByteArray();
	}
	// A layout record starts with a name table followed by an aligned DARC.
	private void inspect(byte[] raw, String prefix) throws IOException {
		ByteBuffer d = le(raw);
		for (int a = 0; a <= raw.length - 40; a += 4) {
			if (d.getInt(a) != 0x63726164 || d.getInt(a + 4) != 0x001cfeff)
				continue;
			int length = d.getInt(a + 12), table = d.getInt(a + 16), data = d.getInt(a + 24), n = d.getInt(a + 36);
			check(length >= 40 && length <= raw.length - a && table == 28 && n >= 1 && n <= 16384 &&
							data >= 28 + 12 * n && data <= length,
					"Invalid layout archive.");
			String layout = "";
			Map<Integer, String> textures = new LinkedHashMap<>();
			for (int i = 0; i < n; i++) {
				int p = a + 28 + 12 * i, code = d.getInt(p);
				if ((code >>> 24) != 0)
					continue;
				int off = a + 28 + 12 * n + (code & 0xffffff), end = off;
				while (end + 2 <= a + data && d.getShort(end) != 0)
					end += 2;
				check(end + 2 <= a + data && end - off <= 512, "Bad layout name.");
				String name = new String(raw, off, end - off, StandardCharsets.UTF_16LE).replaceAll("[^a-zA-Z0-9_. -]", "_");
				if (name.endsWith(".bclyt") && layout.isEmpty())
					layout = name.substring(0, name.length() - 6);
				if (name.endsWith(".bclim"))
					textures.put(i, name.substring(0, name.length() - 6));
			}
			for (var item : textures.entrySet()) {
				int i = item.getKey(), p = a + 28 + 12 * i, off = d.getInt(p + 4), size = d.getInt(p + 8);
				String key = prefix + i;
				if (templates == null && !changes.containsKey(key))
					continue;
				check(off >= data && size >= 40 && off <= length - size, "Invalid UI file bounds.");
				UiTexture image = new UiTexture(raw, a + off, size);
				if (templates != null) {
					index.append(key).append('\t').append(layout).append('\t').append(item.getValue()).append('\t').append(image.w).append('\t').append(image.h).append('\t').append(UiTexture.FORMATS[image.fmt]).append('\n');
					templates.putNextEntry(new ZipEntry(key + ".png"));
					check(ImageIO.write(image.decode(), "PNG", templates), "Cannot create PNG template.");
					templates.closeEntry();
				} else {
					byte[] png = changes.remove(key);
					ByteBuffer header = ByteBuffer.wrap(png);
					check(header.getLong(0) == 0x89504e470d0a1a0aL && header.getInt(12) == 0x49484452 &&
									header.getInt(16) == image.w && header.getInt(20) == image.h,
							"Template mismatch for " + item.getValue() + ".");
					image.replace(ImageIO.read(new ByteArrayInputStream(png)));
				}
				count++;
			}
			return;
		}
	}
}
