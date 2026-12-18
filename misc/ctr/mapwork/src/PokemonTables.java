// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.setup.MapChanges.check;

import java.io.*;
import java.nio.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;

import ctrmap.formats.text.GFMessageFile;
import ctrmap.gamedef.ArchiveType;

/**
 * The editor exchanges only numbered records. Never accept a path or offset from a project.
 *  English messages are merged into the map editor's rebuilt text archive, when present.
 */
final class PokemonTables {
	private static final String TEXT = MapChanges.relative(ArchiveType.GAMETEXT);
	private static final Map<String, String> PATHS = Map.of("egg", "a/1/9/0", "learn", "a/1/9/1", "evolutions", "a/1/9/2", "text", TEXT);
	private static final Map<String, Integer> MESSAGES = Map.ofEntries(
			Map.entry("names", 98), Map.entry("moves", 14), Map.entry("items", 114),
			Map.entry("abilities", 37), Map.entry("ability_text", 36), Map.entry("natures", 51), Map.entry("types", 18),
			Map.entry("category", 2), Map.entry("entry", 6), Map.entry("alternate", 7), Map.entry("height", 4), Map.entry("weight", 1));
	private static final Set<String> EDITABLE = Set.of("category", "entry", "alternate", "height", "weight", "names", "abilities", "ability_text", "natures", "types");
	private static int first(String field) { return field.equals("types") || field.equals("natures") ? 0 : 1; }
	private static int last(String field) {
		return switch (field) {
			case "abilities", "ability_text" -> 191;
			case "types" -> 17;
			case "natures" -> 24;
			case "learn", "evolutions" -> 825;
			default -> 721;
		};
	}
	private static final int MAX = 16 << 20;

	// Rev 2 uses uncompressed, single-member GARC v4 slots for these tables.
	private static final class Archive {
		final MapCard.Entry target;
		final byte[] bytes;
		final int count, start, table;
		final Map<Integer, byte[]> changes = new HashMap<>();

		Archive(MapCard card, String name) throws IOException {
			target = card.archives.get(PATHS.get(name));
			check(target != null && target.length >= 64 && target.length <= MAX, "Missing Pokémon table " + name);
			if (target.replacement != null) {
				bytes = target.replacement;
			} else {
				bytes = new byte[target.length];
				card.file.seek(card.blob + target.offset);
				card.file.readFully(bytes);
			}
			ByteBuffer h = MapCard.le(bytes);
			check(bytes.length >= 64 && bytes.length <= MAX && h.getInt(0) == 0x47415243 && h.getInt(4) == 28 && h.getShort(10) == 0x400 && h.getInt(20) == bytes.length, "Invalid GARC for " + name);
			count = Short.toUnsignedInt(h.getShort(36));
			check(count == (name.equals("text") ? 175 : name.equals("egg") ? 722
																		   : 826),
					"Wrong record count for " + name);
			start = h.getInt(16);
			table = 52 + count * 4;
			check(start == table + count * 16 + 12 && start <= bytes.length && h.getInt(32) == 12 + count * 4,
					"Unexpected record table for " + name);
			int p = 0;
			for (int i = 0; i < count; i++) {
				int pos = table + i * 16, end = h.getInt(pos + 8), length = h.getInt(pos + 12);
				check(h.getInt(40 + 4 * i) == 16 * i && h.getInt(pos) == 1 && h.getInt(pos + 4) == p &&
								end >= p && end <= bytes.length - start && length >= 0 && MapCard.up(length, 4) == end - p,
						"Invalid record in " + name + " at " + i);
				p = end;
			}
			check(p == bytes.length - start, "Unexpected archive length for " + name);
		}

		byte[] read(int i) throws IOException {
			check(i >= 0 && i < count, "Pokémon entry is out of range.");
			ByteBuffer h = MapCard.le(bytes);
			int p = table + i * 16, at = start + h.getInt(p + 4);
			return Arrays.copyOfRange(bytes, at, at + h.getInt(p + 12));
		}

		void publish() throws IOException {
			if (changes.isEmpty())
				return;
			ByteArrayOutputStream out = new ByteArrayOutputStream();
			byte[] header = Arrays.copyOf(bytes, start);
			ByteBuffer h = MapCard.le(header);
			int longest = 0;
			for (int i = 0; i < count; i++) {
				int pos = table + i * 16, at = out.size();
				byte[] data = changes.containsKey(i) ? changes.get(i) : read(i);
				longest = Math.max(longest, data.length);
				if (changes.containsKey(i)) {
					out.write(data);
					while ((out.size() & 3) != 0)
						out.write(0xff);
				} else {
					int old = h.getInt(pos + 4);
					out.write(bytes, start + old, h.getInt(pos + 8) - old);
				}
				h.putInt(pos + 4, at).putInt(pos + 8, out.size()).putInt(pos + 12, data.length);
			}
			check(out.size() + start <= MAX, "Pokémon archive exceeds its limit.");
			h.putInt(20, start + out.size()).putInt(24, longest).putInt(start - 4, out.size());
			byte[] result = Arrays.copyOf(header, start + out.size());
			System.arraycopy(out.toByteArray(), 0, result, start, out.size());
			target.replacement = result;
		}
	}

	static GFMessageFile soundLabels(MapCard card, boolean locations) throws IOException {
		return new GFMessageFile(new Archive(card, "text").read(locations ? 90 : 98));
	}

	static void export(MapCard card, Path destination) throws IOException {
		try (BufferedWriter out = Files.newBufferedWriter(destination, StandardOpenOption.CREATE_NEW)) {
			Archive texts = new Archive(card, "text");
			for (var table : MESSAGES.entrySet()) {
				var lines = new GFMessageFile(texts.read(table.getValue()));
				for (int i = first(table.getKey()); i < lines.getLineCount(); i++) {
					String value = lines.getLine(i).replace("\\n", "\n");
					out.write(table.getKey() + "\t" + i + "\t" + Base64.getEncoder().encodeToString(value.getBytes(StandardCharsets.UTF_8)) + "\n");
				}
			}
			for (String name : List.of("learn", "egg", "evolutions")) {
				Archive archive = new Archive(card, name);
				for (int i = 1; i < archive.count; i++) {
					out.write(name + "\t" + i + "\t" + HexFormat.of().formatHex(archive.read(i)) + "\n");
				}
			}
		}
	}

	static BattleTables merge(MapCard card, Path patch) throws IOException {
		BattleTables battle = new BattleTables();
		check(Files.size(patch) > 0 && Files.size(patch) <= MAX, "Invalid Pokémon edit size.");
		Map<String, Archive> archives = new HashMap<>();
		Map<String, GFMessageFile> text = new HashMap<>();
		Set<String> seen = new HashSet<>();
		for (String line : Files.readAllLines(patch)) {
			String[] part = line.split("\t", -1);
			check(part.length == 3 && seen.add(part[0] + ":" + part[1]), "Duplicate or incomplete Pokémon edit.");
			String field = part[0], name = EDITABLE.contains(field) ? "text" : field;
			int i = Integer.parseInt(part[1]);
			check(Integer.toString(i).equals(part[1]), "Invalid record number.");
			if (field.equals("matchups") || field.equals("nature_stats")) {
				battle.add(field, i, HexFormat.of().parseHex(part[2]));
				continue;
			}
			check(!field.equals("text") && PATHS.containsKey(name) && i >= first(field) && i <= last(field),
					"Unsupported Pokémon entry.");
			if (!archives.containsKey(name))
				archives.put(name, new Archive(card, name));
			Archive a = archives.get(name);
			if (name.equals("text")) {
				check(EDITABLE.contains(field), "Unknown Pokédex field.");
				if (!text.containsKey(field))
					text.put(field, new GFMessageFile(a.read(MESSAGES.get(field))));
				String value = new String(Base64.getDecoder().decode(part[2]), StandardCharsets.UTF_8);
				check(value.length() <= 600 && !value.contains("[") && !value.contains("\\") && !value.contains("\0"),
						"Use plain Pokédex text without message codes.");
				check(i < text.get(field).getLineCount(), "Missing text slot.");
				if (first(field) == 0 || field.equals("abilities"))
					check(!value.isBlank() && value.length() <= 16 && !value.contains("\n") && !value.contains("\r"), "Invalid battle name.");
				if (field.equals("ability_text"))
					check(value.length() <= 160, "Ability description is too long.");
				text.get(field).setLine(i, GFMessageFile.escapeTyped(value));
			} else {
				byte[] b = HexFormat.of().parseHex(part[2]);
				checkRecord(name, b);
				a.changes.put(i, b);
			}
		}
		for (var table : text.entrySet()) {
			var lines = table.getValue();
			byte[] data = lines.write();
			check(lines.getLines().equals(new GFMessageFile(data).getLines()), "Pokédex text cannot be encoded safely.");
			archives.get("text").changes.put(MESSAGES.get(table.getKey()), data);
		}
		for (Archive a : archives.values())
			a.publish();
		return battle;
	}

	private static void checkRecord(String name, byte[] data) throws IOException {
		ByteBuffer b = MapCard.le(data);
		int n = data.length;
		if (name.equals("learn")) {
			check(n >= 8 && n <= 260 && n % 4 == 0 && b.getInt(n - 4) == -1, "Invalid level-up list.");
			int previous = 1;
			for (int p = 0; p < n - 4; p += 4) {
				int move = b.getShort(p), level = b.getShort(p + 2);
				check(move >= 1 && move <= 621 && level >= previous && level <= 100 && (p != 0 || level == 1), "Invalid level-up move.");
				previous = level;
			}
		} else if (name.equals("egg")) {
			check(n >= 2 && n <= 130 && n == b.getShort(0) * 2 + 2, "Invalid egg list.");
			for (int p = 2; p < n; p += 2)
				check(b.getShort(p) > 0 && b.getShort(p) <= 621, "Invalid egg move.");
		} else {
			check(n == 48, "Invalid evolution table.");
			for (int p = 0; p < n; p += 6) {
				int method = b.getShort(p), target = b.getShort(p + 4);
				check(method >= 0 && method <= 34 && target >= 0 && target <= 721 && (method == 0) == (target == 0), "Invalid evolution.");
			}
		}
	}
}
