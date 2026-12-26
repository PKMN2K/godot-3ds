// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.setup.MapCard.le;
import static ctrmap.setup.MapCard.up;
import static ctrmap.setup.MapChanges.check;

import java.io.*;
import java.nio.*;
import java.nio.file.*;
import java.util.*;

import ctrmap.formats.garc.LZ11;

/**
 * Rev 2 sound references. All destination names and offsets come from the verified image.
 */
final class AudioCard {
	private static final int MUSIC = 0x4928dc;
	private static final int CRY = 0x48dfec - 20, WAVES = 4594, FIRST = 3776, RATE = 24000;
	private static final String SOUND = "sound/sango_sound.bcsar", VOICES = "a/1/0/0", ZONES = "a/0/1/3";
	private final MapCard card;
	private final ByteBuffer code;
	private final TreeMap<Integer, byte[]> streams = new TreeMap<>();
	private final Map<Integer, Integer> zones = new HashMap<>();
	private final List<byte[]> cries = new ArrayList<>();
	private final Map<Integer, Integer> records = new TreeMap<>();
	private final ByteBuffer sar;
	private final int info, sounds, files;
	private final byte[] template;
	private byte[] garc;

	private byte[] read(String path, int limit) throws IOException {
		var entry = card.archives.get(path);
		check(entry != null && entry.length > 0 && entry.length <= limit, "Missing or invalid sound resource " + path);
		if (entry.replacement != null)
			return entry.replacement;
		byte[] b = new byte[entry.length];
		card.file.seek(card.blob + entry.offset);
		card.file.readFully(b);
		return b;
	}

	// Cry groups use their own indices. Move only the final alternate
	// of a validated permanent group, leaving all other references intact.
	static int moveCry(ByteBuffer data, int slot, int base) throws IOException {
		int donor, first, offset;
		switch (slot) {
			case 724 -> {
				donor = 386;
				first = 724;
				offset = 2;
			}
			case 726 -> {
				donor = 413;
				first = 727;
				offset = 1;
			}
			case 738 -> {
				donor = 550;
				first = 788;
				offset = 0;
			}
			case 790 -> {
				donor = 710;
				first = 848;
				offset = 2;
			}
			case 793 -> {
				donor = 711;
				first = 851;
				offset = 2;
			}
			default -> throw new IOException("Unsupported regional cry slot.");
		}
		int from = CRY + 20 * donor - 4, to = CRY + 20 * base - 4;
		check(data.getInt(from) == first && data.getInt(to) == 0, "Unexpected original cry group.");
		data.putInt(to, first + offset);
		if (offset == 0)
			data.putInt(from, 0);
		return donor;
	}

	AudioCard(MapCard source) throws IOException {
		this(source, null);
	}

	AudioCard(MapCard source, byte[] modified) throws IOException {
		card = source;
		code = le(modified == null ? card.code() : modified);
		check(code.getInt(CRY + 20) == 0xec00000 && code.getInt(CRY + 721 * 20) == 0x11cd0e8f, "Unsupported cry table.");
		ByteBuffer personal = le(read("a/1/9/5", 160000));
		for (int i = 1; i <= 721; i++) {
			records.put(i, i);
			int pos = personal.getInt(16) + i * 80;
			int first = Short.toUnsignedInt(personal.getShort(pos + 28));
			int forms = code.getInt(CRY + 20 * i - 4);
			if (first != 0 && forms >= 724) {
				for (int k = 0; k < Byte.toUnsignedInt(personal.get(pos + 32)) - 1; k++) {
					check(first + k >= 722 && first + k <= 825 && forms + k <= 912, "Unsupported cry form.");
					records.put(first + k, forms + k);
				}
			}
		}
		sar = le(read(SOUND, 32 << 20));
		info = sar.getInt(36);
		sounds = info + 8 + sar.getInt(info + 12);
		files = info + 8 + sar.getInt(info + 60);
		check(sar.getInt(0) == 0x52415343 && sar.getInt(sounds) == 1709 && sar.getInt(files) == 4518, "Unsupported sound archive.");
		template = Arrays.copyOf(read("sound/bgm_sg_gym.dspadpcm.bcstm", 8 << 20), 320);
		check(le(template).getInt(36) == 320 && template[98] == 2 && template[96] == 2, "Unknown stream layout.");
	}

	// The zone key is NOT the BCSAR ID. Preserve the silence IDs used by
	// stock maps (0, 45 and 192) and title startup (2). Other scripts may deliberately request silence.
	private boolean extra(int slot) {
		return slot > 2 && slot <= 210 && slot != 45 && slot != 192 && sar.getInt(ref(sounds, slot)) == 0;
	}
	private int musicSlot(int key) throws IOException {
		check(key >= 0 && key <= 210 && code.getInt(MUSIC + key * 4) >>> 16 == 256, "Unknown music key.");
		return code.getInt(MUSIC + key * 4) & 65535;
	}
	private int mapKey(int slot) throws IOException {
		for (int k = 0; k <= 210; k++)
			if (musicSlot(k) == slot)
				return k;
		throw new IOException("This track has no map music key.");
	}
	private int ref(int table, int index) {
		return table + sar.getInt(table + 8 + 8 * index);
	}
	private String path(int slot) throws IOException {
		check(slot >= 0 && slot <= 215, "Invalid stream number.");
		int file = sar.getInt(ref(sounds, slot));
		check(file >= 0 && file < 199, "Expected an external music file.");
		int start = ref(files, file) + 12, end = start;
		while (sar.get(end) != 0 && end - start < 128)
			end++;
		String name = new String(sar.array(), start, end - start, java.nio.charset.StandardCharsets.US_ASCII);
		check(name.matches("[a-zA-Z0-9_.-]+\\.bcstm") && card.archives.containsKey("sound/" + name), "Unknown stream path.");
		return "sound/" + name;
	}
	private int source(int slot) throws IOException {
		Integer id = records.get(slot);
		check(id != null, "No independent cry record for this form.");
		int wave = code.getInt(CRY + id * 20) >>> 16;
		check(wave >= FIRST && wave < WAVES, "Unexpected cry reference.");
		return wave;
	}
	void catalog(Path output) throws IOException {
		StringBuilder text = new StringBuilder();
		var names = PokemonTables.soundLabels(card, false);
		var locations = PokemonTables.soundLabels(card, true);
		ByteBuffer personal = le(read("a/1/9/5", 160000));
		for (int id : records.keySet()) {
			String label = id <= 721 ? names.getLine(id) : "Form " + id;
			if (id > 721)
				for (int base = 1; base <= 721; base++) {
					int p = personal.getInt(16) + 80 * base;
					int first = Short.toUnsignedInt(personal.getShort(p + 28));
					if (first > 0 && id >= first && id < first + Byte.toUnsignedInt(personal.get(p + 32)) - 1)
						label = names.getLine(base) + " · Form " + (id - first + 1);
				}
			text.append("cry\t" + id + "\t" + source(id) + "\t" + label.replaceAll("\\p{Cntrl}", " ") + "\n");
		}
		for (int i = 0; i <= 215; i++)
			text.append("track\t" + i + "\t" + path(i) + "\n");
		ByteBuffer z = le(read(ZONES, 8 << 20));
		int base = member(z, 536);
		for (int i = 0; i < 536; i++) {
			int region = z.getShort(base + i * 56 + 28) & 1023;
			String name = region < locations.getLineCount() ? locations.getLine(region) : "Map";
			text.append("zone\t" + i + "\t" + musicSlot(z.getInt(base + i * 56 + 8) - 65536) + "\t" + name.replaceAll("\\p{Cntrl}", " ") + "\n");
		}
		Files.writeString(output, text.toString(), StandardOpenOption.CREATE_NEW);
	}

	// PCM -> independent DSP frames. Scale per frame, no history at seek/loop boundaries.
	private static byte[] encode(ByteBuffer pcm, int n, int fade) {
		byte[] data = new byte[(n + 13) / 14 * 8];
		int[] frame = new int[14];
		for (int start = 0, p = 0; start < n; start += 14, p += 8) {
			int shift = 0;
			for (int j = 0; j < 14; j++) {
				int k = start + j, v = k < n ? pcm.getShort(2 * k) : 0;
				if (k < fade)
					v = (int)((long)v * k / fade);
				frame[j] = v;
				while (shift < 12 && (v > (7 << shift) || v < (-8 << shift)))
					shift++;
			}
			data[p] = (byte)shift;
			for (int j = 0; j < 14; j++) {
				int q = Math.min(7, Math.max(-8, Math.round((float)frame[j] / (1 << shift))));
				data[p + 1 + j / 2] |= (byte)((q & 15) << (j % 2 == 0 ? 4 : 0));
			}
		}
		return data;
	}

	private byte[] stream(ByteBuffer pcm, int loop, int n, int fade) throws IOException {
		check(n > 0 && n <= pcm.capacity() / 2 && loop >= -1 && loop < n, "Invalid music loop.");
		byte[] encoded = encode(pcm, n, fade);
		int count = (n + 14335) / 14336, tail = n - (count - 1) * 14336, used = (tail + 13) / 14 * 8, padded = up(used, 32);
		int seek = up(8 + count * 8, 32), data = 320 + seek;
		byte[] b = Arrays.copyOf(template, data + 32 + 2 * (encoded.length - used + padded));
		ByteBuffer h = le(b);
		h.putInt(12, b.length).putInt(40, seek).putInt(48, data).putInt(52, b.length - data);
		b[97] = (byte)(loop >= 0 ? 1 : 0);
		h.position(100);
		for (int v : new int[] { RATE, Math.max(0, loop), n, count, 8192, 14336, used, tail, padded })
			h.putInt(v);
		for (int p : new int[] { 200, 246 }) {
			Arrays.fill(b, p, p + 46, (byte)0);
			b[p + 32] = encoded[0];
			b[p + 38] = encoded[Math.max(0, loop) / 14 * 8];
		}
		h.putInt(320, 0x4b454553).putInt(324, seek).putInt(data, 0x41544144).putInt(data + 4, b.length - data);
		int dest = data + 32;
		for (int i = 0; i < count; i++) {
			int size = i == count - 1 ? used : 8192;
			for (int ch = 0; ch < 2; ch++) {
				System.arraycopy(encoded, i * 8192, b, dest, size);
				dest += up(size, 32);
			}
		}
		return b;
	}

	private static int member(ByteBuffer h, int i) throws IOException {
		int count = Short.toUnsignedInt(h.getShort(36));
		check(h.getInt(0) == 0x47415243 && i >= 0 && i < count && h.getInt(40 + 4 * i) == 16 * i, "Unexpected sound table.");
		return h.getInt(16) + h.getInt(52 + count * 4 + i * 16 + 4);
	}
	private void cry(int slot, ByteBuffer pcm) throws IOException {
		int wave = source(slot);
		if (garc == null)
			garc = read(VOICES, 32 << 20);
		int pos = member(le(garc), wave), n = pcm.capacity() / 2;
		check(n <= 68000, "For cartridge cries use up to 2.83 seconds after editing.");
		byte[] samples = encode(pcm, n, 0);
		int length = up(352 + samples.length, 32);
		byte[] out = new byte[length];
		System.arraycopy(garc, pos, out, 0, 352);
		ByteBuffer h = le(out);
		check(h.getInt(0) == 0x52415743 && h.getInt(128) == 0x56415743 && h.get(200) == 2, "Unknown wave archive.");
		h.putInt(12, length).putInt(40, length - 96).putInt(84, length - 128).putInt(100, length - 96);
		h.putInt(140, length - 128).putInt(168, length - 320).putInt(324, length - 320);
		h.put(201, (byte)0).putInt(204, RATE).putInt(208, 0).putInt(212, n);
		Arrays.fill(out, 252, 298, (byte)0);
		out[284] = samples[0];
		System.arraycopy(samples, 0, out, 352, samples.length);
		int index = WAVES + cries.size();
		cries.add(out);
		for (int j = 0; j < 4; j++) {
			int at = CRY + 20 * records.get(slot) + 4 * j;
			int old = code.getInt(at);
			if ((old >>> 16) >= FIRST && (old >>> 16) < WAVES)
				code.putInt(at, index << 16 | (old & 65535));
		}
	}
	private void publishCries() throws IOException {
		if (cries.isEmpty())
			return;
		int count = WAVES + cries.size(), start = 64 + 20 * count, old = le(garc).getInt(16);
		check(old == 64 + 20 * WAVES, "Wrong cry archive size.");
		int total = garc.length + start - old;
		for (byte[] b : cries)
			total += b.length;
		byte[] out = new byte[total];
		System.arraycopy(garc, 0, out, 0, 40 + 4 * WAVES);
		System.arraycopy(garc, 40 + 4 * WAVES, out, 40 + 4 * count, 12 + 16 * WAVES);
		System.arraycopy(garc, old - 12, out, start - 12, garc.length - old + 12);
		ByteBuffer h = le(out);
		h.putInt(16, start).putInt(20, total).putInt(32, 12 + 4 * count).putShort(36, (short)count);
		h.putInt(44 + 4 * count, 12 + 16 * count).putInt(48 + 4 * count, count).putInt(start - 4, total - start);
		int pos = garc.length - old;
		for (int i = WAVES; i < count; i++) {
			byte[] b = cries.get(i - WAVES);
			h.putInt(40 + 4 * i, 16 * i);
			h.position(52 + 4 * count + 16 * i);
			h.putInt(1).putInt(pos).putInt(pos + b.length).putInt(b.length);
			h.putInt(24, Math.max(h.getInt(24), b.length));
			System.arraycopy(b, 0, out, start + pos, b.length);
			pos += b.length;
		}
		card.archives.get(VOICES).replacement = out;
	}
	byte[] codeBytes() { return cries.isEmpty() ? null : code.array(); }

	// Restore independently addressable streams behind the silent aliases.
	private static byte[] zoneHeaders(byte[] bytes, Map<Integer, Integer> music) throws IOException {
		ByteBuffer z = le(bytes);
		int count = Short.toUnsignedInt(z.getShort(36)), start = z.getInt(16);
		check(start == 64 + 20 * count, "Unsupported zone archive.");
		ByteArrayOutputStream out = new ByteArrayOutputStream();
		out.write(bytes, 0, start);
		int longest = 0;
		for (int i = 0; i < count; i++) {
			int p = 52 + 4 * count + 16 * i;
			int pos = member(z, i), size = z.getInt(p + 12);
			byte[] part = Arrays.copyOfRange(bytes, pos, pos + size);
			if (music.containsKey(i)) {
				check(part[0] == 17 && (le(part).getInt(0) >>> 8) < 1048576, "Expected a compressed map.");
				byte[] raw = LZ11.decompress(part);
				ByteBuffer h = le(raw);
				check(h.getShort(0) == 0x4f5a && h.getInt(4) == 28, "Unknown zone header.");
				h.putInt(36, 65536 + music.get(i));
				part = LZ11.compress(raw);
			}
			int offset = out.size() - start;
			out.write(part);
			while (out.size() % 4 != 0)
				out.write(255);
			longest = Math.max(longest, part.length);
			z.putInt(p + 4, offset).putInt(p + 8, out.size() - start).putInt(p + 12, part.length);
		}
		z.putInt(20, out.size()).putInt(24, longest).putInt(start - 4, out.size() - start);
		byte[] rebuilt = out.toByteArray();
		System.arraycopy(bytes, 0, rebuilt, 0, start);
		return rebuilt;
	}
	private void publishStreams() throws IOException {
		int n = streams.size();
		if (n > 0) {
			int old = sar.getInt(files), at = files + 4 + 8 * old, tail = info + 8 + sar.getInt(info + 68);
			int descriptors = 8 * n, growth = up(descriptors + n * 32, 32);
			byte[] b = new byte[sar.capacity() + growth];
			System.arraycopy(sar.array(), 0, b, 0, at);
			System.arraycopy(sar.array(), at, b, at + descriptors, tail - at);
			System.arraycopy(sar.array(), tail, b, tail + growth, sar.capacity() - tail);
			ByteBuffer h = le(b);
			h.putInt(12, b.length).putInt(40, h.getInt(40) + growth).putInt(48, h.getInt(48) + growth);
			h.putInt(info + 4, h.getInt(info + 4) + growth).putInt(info + 68, h.getInt(info + 68) + growth);
			h.putInt(files, old + n);
			for (int i = 0; i < old; i++) {
				int p = files + 8 + 8 * i;
				h.putInt(p, h.getInt(p) + descriptors);
			}
			int k = 0;
			for (var entry : streams.entrySet()) {
				int slot = entry.getKey(), pos = tail + descriptors + 32 * k;
				check(sar.getInt(ref(sounds, slot)) == 0, "This expansion slot is already in use.");
				String name = "mte" + slot + ".bcstm";
				card.addSound(name, entry.getValue());
				h.putInt(at + 8 * k, 0x220a).putInt(at + 8 * k + 4, pos - files);
				h.putInt(pos, 0x220d).putInt(pos + 4, 12);
				h.position(pos + 12).put(name.getBytes(java.nio.charset.StandardCharsets.US_ASCII));
				h.putInt(ref(sounds, slot), old + k++);
			}
			card.archives.get(SOUND).replacement = b;
		}
		if (!zones.isEmpty()) {
			byte[] bytes = read(ZONES, 64 << 20);
			ByteBuffer z = le(bytes);
			int count = Short.toUnsignedInt(z.getShort(36)) - 2;
			int master = member(z, count);
			check(count >= 536 && master + 56 * count <= bytes.length, "Unexpected zone master table.");
			for (var r : zones.entrySet()) {
				int slot = r.getValue();
				check(!extra(slot) || streams.containsKey(slot), "Assign music to this new slot before using it on a map.");
				check(r.getKey() < count, "This map no longer exists. Check its music assignment.");
				int at = master + 56 * r.getKey() + 8;
				check((z.getInt(at) >>> 16) == 1, "Unknown zone music record.");
				r.setValue(mapKey(slot));
				z.putInt(at, 65536 + r.getValue());
			}
			card.archives.get(ZONES).replacement = zoneHeaders(bytes, zones);
		}
	}
	void apply(Path dir) throws IOException {
		Path plan = dir.resolve("audio.tsv");
		check(Files.size(plan) < 262144, "Audio plan too large.");
		long size = 0;
		for (String line : Files.readAllLines(plan)) {
			String[] fields = line.split("\t");
			int id = Integer.parseInt(fields[1]);
			if (fields[0].equals("zone")) {
				int slot = Integer.parseInt(fields[2]);
				check(id >= 0 && id < 1024 && slot >= 0 && slot <= 210, "Invalid music destination.");
				zones.put(id, slot);
				continue;
			}
			check(fields.length == 6 && fields[2].matches("a[0-9a-f]{16}"), "Invalid sound file.");
			Path path = dir.resolve(fields[2] + ".pcm");
			long length = Files.size(path);
			size += length;
			check(length > 0 && length <= 28800000 && length % 2 == 0 && size <= 160L << 20, "Audio exceeds the cartridge project limit.");
			ByteBuffer pcm = le(Files.readAllBytes(path));
			if (fields[0].equals("cry")) {
				cry(id, pcm);
			} else {
				check(fields[0].equals("card"), "Unknown audio destination.");
				byte[] data = stream(pcm, Integer.parseInt(fields[3]), Integer.parseInt(fields[4]), Integer.parseInt(fields[5]));
				if (extra(id))
					streams.put(id, data);
				else {
					String name = path(id);
					check(!name.contains("silence"), "Select a named stream or a new slot.");
					check(card.archives.get(name).replacement == null, "Two assignments use the same shared theme. Keep one assignment for " + name);
					card.archives.get(name).replacement = data;
				}
			}
		}
		publishCries();
		publishStreams();
	}
}
