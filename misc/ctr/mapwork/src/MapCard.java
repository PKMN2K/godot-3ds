// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.gamedef.ArchiveType.ZONE_DATA;
import static ctrmap.setup.MapChanges.*;

import java.io.*;
import java.nio.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.util.*;

import ctrmap.ZoneTables;
import ctrmap.formats.codepatch.Ips;
import ctrmap.formats.codepatch.ZoneLimitPatch;
import ctrmap.formats.garc.GARC;
import ctrmap.gamedef.*;

/**
 * Relocate archives only in MTE's verified, disposable build file. Grow to the right,
 * move from the end first, and preserve every file outside the explicit change set.
 * Expansion uses the same generated region limit and script bindings as LayeredFS.
 */
final class MapCard implements Closeable, MapChanges.Original {
	static final int APP = 0x4000, BLOCK = 4096, MEDIA = 512;
	static final long SIZE = 1L << 31;
	final RandomAccessFile file;
	final int exe, rom, data, blob, oldEnd;
	final byte[] header;
	byte[] meta;
	final ByteBuffer h;
	ByteBuffer m;
	private int soundDir = -1;
	final List<Entry> entries = new ArrayList<>();
	final Map<String, Entry> archives = new HashMap<>();
	private final Set<Integer> seen = new HashSet<>();
	static final class Entry {
		int row, offset, length, shift;
		byte[] replacement;
	}
	static ByteBuffer le(byte[] b) { return ByteBuffer.wrap(b).order(ByteOrder.LITTLE_ENDIAN); }
	static int up(int n, int a) { return Math.addExact(n, a - 1) & -a; }
	static byte[] sha(byte[] bytes, int p, int n) {
		MessageDigest d = digest();
		d.update(bytes, p, n);
		return d.digest();
	}
	@Override
	public void close() throws IOException { file.close(); }
	private byte[] get(long p, int n) throws IOException {
		byte[] b = new byte[n];
		file.seek(p);
		file.readFully(b);
		return b;
	}
	private void put(long p, byte[] b) throws IOException {
		file.seek(p);
		file.write(b);
	}

	MapCard(Path path, boolean edit) throws IOException {
		check(!edit || path.getFileName().toString().matches("(?i).+\\.3ds\\.partial-[a-f0-9]{24}"),
				"A map build must target the temporary card.");
		file = new RandomAccessFile(path.toFile(), edit ? "rw" : "r");
		try {
			check(file.length() == SIZE, "Expected a 2 GiB card.");
			ByteBuffer a = le(get(0, APP + 512));
			check(a.getInt(0x120) == 32 && a.getInt(APP + 256) == 0x4843434e && (a.get(APP + 0x18f) & 4) != 0, "Invalid card header.");
			exe = APP + a.getInt(APP + 0x1a0) * MEDIA;
			rom = APP + a.getInt(APP + 0x1b0) * MEDIA;
			oldEnd = APP + a.getInt(APP + 260) * MEDIA;
			check(exe > APP && rom > exe && rom < (16 << 20) && oldEnd > rom && oldEnd == rom + a.getInt(APP + 0x1b4) * MEDIA, "Invalid application size.");
			data = rom + BLOCK;
			header = get(0, data);
			h = le(header);
			check(h.getInt(rom) == 0x43465649 && h.getInt(rom + 8) <= 928, "Expected Omega Ruby RomFS.");
			int bytes = le(get(data, 40)).getInt(36);
			check(bytes >= 40 && bytes <= 1048576, "Invalid file table.");
			blob = data + bytes;
			meta = get(data, bytes);
			m = le(meta);
			readDir(0, "", 0);
			entries.sort(Comparator.comparingInt(e -> e.offset));
			int end = 0;
			for (Entry e : entries) {
				check(e.offset >= end || e.length == 0, "File overlap.");
				end = Math.max(end, e.offset + e.length);
			}
		} catch (Throwable ex) {
			file.close();
			throw ex;
		}
	}
	private void readDir(int rel, String parent, int depth) throws IOException {
		int d = m.getInt(12) + rel;
		check(depth <= 32 && seen.add(d), "Repeated directory.");
		String dir = parent + new String(meta, d + 24, m.getInt(d + 20), java.nio.charset.StandardCharsets.UTF_16LE);
		if (dir.equals("sound"))
			soundDir = rel;
		if (!dir.isEmpty())
			dir += "/";
		for (int c = m.getInt(d + 8); c != -1; c = m.getInt(m.getInt(12) + c + 4))
			readDir(c, dir, depth + 1);
		for (int f = m.getInt(d + 12); f != -1;) {
			int p = m.getInt(28) + f;
			check(seen.add(p), "Repeated file.");
			String name = dir + new String(meta, p + 32, m.getInt(p + 28), java.nio.charset.StandardCharsets.UTF_16LE);
			Entry e = new Entry();
			e.row = p;
			e.offset = Math.toIntExact(m.getLong(p + 8));
			e.length = Math.toIntExact(m.getLong(p + 16));
			check(e.offset >= 0 && e.length >= 0 && (long)blob + e.offset + e.length <= data + h.getLong(rom + 68), "Invalid file range.");
			entries.add(e);
			check(archives.put(name, e) == null, "Duplicate file.");
			f = m.getInt(p + 4);
		}
	}
	@Override
	public byte[] read(ArchiveType type) throws IOException {
		Entry e = archives.get(relative(type));
		check(e != null && e.length <= 256 << 20, "Missing or oversized " + type);
		return get(blob + e.offset, e.length);
	}
	// Insert a directory record and hash chain, then append the stream after all
	// original RomFS entries. Account for metadata growth separately from file data.
	void addSound(String name, byte[] dataBytes) throws IOException {
		check(soundDir >= 0 && !archives.containsKey("sound/" + name), "Cannot add music to this filesystem.");
		byte[] text = name.getBytes(java.nio.charset.StandardCharsets.UTF_16LE);
		int relative = m.getInt(32), pos = m.getInt(28) + relative;
		int size = up(32 + text.length, 4);
		meta = Arrays.copyOf(meta, up(pos + size, 16));
		m = le(meta);
		m.putInt(32, relative + size).putInt(36, meta.length);
		int hash = soundDir ^ 123456789;
		for (char c : name.toCharArray())
			hash = Integer.rotateRight(hash, 5) ^ c;
		int bucket = m.getInt(20) + 4 * Integer.remainderUnsigned(hash, m.getInt(24) / 4);
		int head = m.getInt(12) + soundDir + 12;
		m.putInt(pos, soundDir).putInt(pos + 4, m.getInt(head)).putInt(head, relative);
		m.putInt(pos + 24, m.getInt(bucket)).putInt(bucket, relative);
		m.putInt(pos + 28, text.length).position(pos + 32).put(text);
		Entry e = new Entry();
		e.row = pos;
		e.offset = Math.toIntExact(h.getLong(rom + 68) + this.data - blob);
		e.replacement = dataBytes;
		entries.add(e);
		archives.put("sound/" + name, e);
	}

	byte[] code() throws IOException {
		check(h.getLong(exe) == 0x65646f632eL && h.getInt(exe + 8) == 0, "Expected the original .code slot.");
		byte[] code = Arrays.copyOfRange(header, exe + 512, exe + 512 + h.getInt(exe + 12));
		if ((header[APP + 0x20d] & 1) != 0)
			code = OrasImport.expand(code);
		ZoneLimitPatch.verify(code);
		return code;
	}
	byte[] zonePatch(MapChanges changes) throws IOException {
		if (!changes.changed.containsKey(ZONE_DATA)) {
			check(changes.zones == 536, "Missing expanded zone data.");
			return null;
		}
		Path temp = Files.createTempFile("mte-zones-", ".garc");
		try {
			Files.write(temp, changes.changed.get(ZONE_DATA));
			GARC g = new GARC(temp.toFile());
			int count = ZoneTables.zoneCount(g, GameProfile.of(GameType.ORAS));
			check(count == changes.zones && g.readableEntries == -1, "Inconsistent zone count.");
			if (count == 536)
				return null;
			byte[] master = g.getDecompressedEntry(count);
			check(master.length == count * ZoneLimitPatch.MASTER_ROW, "Wrong zone table length.");
			byte[] ips = ZoneLimitPatch.forZoneCount(count, code(), master);
			ZoneLimitPatch.verifyIPS(count, ips, master);
			return ips;
		} finally {
			Files.deleteIfExists(temp);
		}
	}
	private byte[] prefix(MapChanges changes, byte[] modified) throws IOException {
		byte[] ips = changes == null ? null : zonePatch(changes);
		if (ips == null && modified == null)
			return header;
		byte[] next = modified == null ? code() : modified;
		if (ips != null)
			next = Ips.apply(next, ips);
		int old = h.getInt(exe + 12), growth = up(next.length, MEDIA) - up(old, MEDIA);
		check(growth > 0 && rom + growth < 16 << 20, "Unexpected executable size.");
		byte[] out = Arrays.copyOf(header, header.length + growth);
		int rest = exe + 512 + up(old, MEDIA);
		System.arraycopy(header, rest, out, rest + growth, header.length - rest);
		System.arraycopy(next, 0, out, exe + 512, next.length);
		Arrays.fill(out, exe + 512 + next.length, rest + growth, (byte)0);
		ByteBuffer buf = le(out);
		buf.putInt(exe + 12, next.length);
		for (int i = 1; i < 10; i++) {
			int p = exe + 16 * i;
			if (h.getInt(p + 12) != 0)
				buf.putInt(p + 8, h.getInt(p + 8) + growth);
		}
		buf.put(exe + 480, digest().digest(next));
		buf.putInt(APP + 0x1a4, h.getInt(APP + 0x1a4) + growth / MEDIA);
		buf.putInt(APP + 0x1b0, (rom + growth - APP) / MEDIA);
		out[APP + 0x20d] &= ~1;
		buf.put(APP + 0x160, sha(out, APP + 512, 1024));
		buf.put(APP + 0x1c0, sha(out, exe, 512));
		return out;
	}
	private final byte[] buffer = new byte[2 << 20];
	private void move(long start, long end, long by) throws IOException {
		check(start >= 0 && end >= start && by >= 0 && end + by <= SIZE, "Invalid relocation.");
		if (by == 0)
			return;
		while (end > start) {
			int n = (int)Math.min(buffer.length, end - start);
			end -= n;
			file.seek(end);
			file.readFully(buffer, 0, n);
			file.seek(end + by);
			file.write(buffer, 0, n);
		}
	}
	private static byte[] level(byte[] bytes) throws IOException {
		ByteArrayOutputStream out = new ByteArrayOutputStream();
		for (int i = 0; i < bytes.length; i += BLOCK)
			out.write(sha(bytes, i, BLOCK));
		return out.toByteArray();
	}
	void apply(MapChanges changes) throws IOException {
		apply(changes, null);
	}
	void apply(MapChanges changes, Path edits) throws IOException {
		apply(changes, edits, null);
	}
	void apply(MapChanges changes, Path edits, Path audio) throws IOException {
		if (changes != null)
			for (var item : changes.changed.entrySet())
				archives.get(relative(item.getKey())).replacement = item.getValue();
		BattleTables battle = edits == null ? null : PokemonTables.merge(this, edits);
		byte[] modified = battle == null ? null : battle.apply(this, null);
		if (audio != null) {
			AudioCard bank = new AudioCard(this, modified);
			bank.apply(audio);
			if (bank.codeBytes() != null)
				modified = bank.codeBytes();
		}
		byte[] out = prefix(changes, modified);
		ByteBuffer b = le(out);
		int growth = out.length - header.length, r = rom + growth;
		int metadata = meta.length - (blob - data);
		int extra = 0;
		for (Entry e : entries) {
			e.shift = extra + growth + metadata;
			m.putLong(e.row + 8, e.offset + extra);
			if (e.replacement != null) {
				m.putLong(e.row + 16, e.replacement.length);
				extra += up(Math.max(0, e.replacement.length - e.length), 16);
			}
		}
		int logical = Math.toIntExact(h.getLong(rom + 68) + extra + metadata);
		int padded = up(logical, BLOCK), l2 = padded / 128, l1 = up(l2, BLOCK) / 128, master = up(l1, BLOCK) / 128;
		check(master + 96 <= 1024, "Too much data for the Rev 2 integrity header.");
		long end = (long)out.length + padded + up(l1, BLOCK) + up(l2, BLOCK);
		long shift = end - oldEnd;
		int used = oldEnd;
		for (int i = 1; i < 8; i++) {
			int p = 0x120 + i * 8, size = h.getInt(p + 4) * MEDIA;
			if (size == 0)
				continue;
			int start = h.getInt(p) * MEDIA;
			check(start >= used && (long)start + size + shift <= SIZE, "Map archives exceed the card capacity.");
			b.putInt(p, (int)((start + shift) / MEDIA));
			used = start + size;
		}
		check(used == h.getInt(0x300) && used + shift <= SIZE, "Unexpected used-card boundary.");
		file.seek(used);
		for (long left = shift; left > 0; left -= buffer.length) {
			int length = (int)Math.min(left, buffer.length);
			file.readFully(buffer, 0, length);
			for (int i = 0; i < length; i++)
				check(buffer[i] == -1, "Secondary partition would overwrite data.");
		}
		move(oldEnd, used, shift);
		b.putInt(0x300, (int)(used + shift));
		b.putInt(0x124, (int)((end - APP) / MEDIA));
		b.putInt(APP + 260, b.getInt(0x124));
		b.putInt(APP + 0x1b4, (int)((end - r) / MEDIA));
		long right = data + h.getLong(rom + 68);
		for (int i = entries.size() - 1; i >= 0; i--) {
			Entry e = entries.get(i);
			if (e.replacement == null)
				continue;
			long pos = blob + e.offset;
			int reserved = e.length + up(Math.max(0, e.replacement.length - e.length), 16);
			move(pos + e.length, right, e.shift + reserved - e.length);
			put(pos + e.shift, e.replacement);
			byte[] zeros = new byte[65536];
			for (int n = reserved - e.replacement.length; n > 0; n -= zeros.length)
				file.write(zeros, 0, Math.min(n, zeros.length));
			right = pos;
		}
		move(blob, right, growth + metadata);
		put(out.length, meta);
		put((long)out.length + logical, new byte[padded - logical]);
		b.putInt(r + 8, master);
		b.putLong(r + 20, l1);
		b.putLong(r + 36, up(l1, BLOCK));
		b.putLong(r + 44, l2);
		b.putLong(r + 60, up(l1, BLOCK) + up(l2, BLOCK));
		b.putLong(r + 68, logical);
		byte[] leaves = new byte[up(l2, BLOCK)];
		MessageDigest dig = digest();
		file.seek(out.length);
		for (int p = 0; p < padded; p += buffer.length) {
			int n = Math.min(buffer.length, padded - p);
			file.readFully(buffer, 0, n);
			for (int q = 0; q < n; q += BLOCK) {
				dig.update(buffer, q, BLOCK);
				System.arraycopy(dig.digest(), 0, leaves, (p + q) / 128, 32);
			}
		}
		byte[] parents = Arrays.copyOf(level(leaves), up(l1, BLOCK));
		put((long)out.length + padded, parents);
		file.write(leaves);
		check(file.getFilePointer() == end, "Integrity levels have an unexpected size.");
		b.put(r + 96, level(parents));
		b.put(APP + 0x1e0, sha(out, r, 1024));
		// Mirror only changed fields. The card info header retains its own encryption flags.
		for (int[] t : new int[][] { { 0x104, 4 }, { 0x160, 32 }, { 0x1a0, 96 } })
			System.arraycopy(out, APP + t[0], out, 0x1000 + t[0], t[1]);
		put(0, out);
		file.getFD().sync();
		for (Entry e : entries)
			if (e.replacement != null) {
				check(Arrays.equals(get(blob + e.offset + e.shift, e.replacement.length), e.replacement), "Repacked archive differs from its map workspace.");
			}
	}
}
