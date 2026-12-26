// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.setup.MapCard.*;
import static ctrmap.setup.MapChanges.check;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.util.*;

/**
 * Fixed-size, verified Omega Ruby Rev 2 tables. Projects provide rows, never offsets.
 */
final class BattleTables {
	final Map<Integer, Integer> regionalCries = new HashMap<>();
	private static final int NATURES = 0x4b3ba0, MATCHUPS = 0xdb428;
	private final Map<Integer, byte[]> natures = new HashMap<>(), chart = new HashMap<>();

	void add(String field, int id, byte[] row) throws IOException {
		if (field.equals("matchups")) {
			check(id >= 0 && id < 18 && row.length == 18, "Invalid type chart row.");
			for (byte v : row)
				check(v == 0 || v == 2 || v == 4 || v == 8, "Invalid damage multiplier.");
			chart.put(id, row);
		} else {
			check(id >= 0 && id < 25 && row.length == 5, "Invalid nature slot.");
			int up = 0, down = 0;
			for (byte v : row) {
				check(v >= -1 && v <= 1, "Invalid nature modifier.");
				if (v > 0)
					up++;
				if (v < 0)
					down++;
			}
			check(up == down && up <= 1, "A nature must be neutral or change two stats.");
			natures.put(id, row);
		}
	}

	private static void replace(byte[] bytes, int start, int size, String expected, Map<Integer, byte[]> edits) throws IOException {
		check(start + size <= bytes.length && Arrays.equals(sha(bytes, start, size), HexFormat.of().parseHex(expected)),
				"The original Rev 2 battle table does not match. Use the unmodified source.");
		for (var edit : edits.entrySet()) {
			byte[] row = edit.getValue();
			System.arraycopy(row, 0, bytes, start + edit.getKey() * row.length, row.length);
		}
	}

	byte[] apply(MapCard card, byte[] code) throws IOException {
		if (!natures.isEmpty()) {
			if (code == null)
				code = card.code();
			replace(code, NATURES, 25 * 5, "77ee97c8904d043982a827822e40b8190ed01e80c35333ce4890882a9acb9184", natures);
		}
		if (!regionalCries.isEmpty()) {
			if (code == null)
				code = card.code();
			for (var edit : regionalCries.entrySet())
				AudioCard.moveCry(le(code), edit.getKey(), edit.getValue());
		}
		if (!chart.isEmpty())
			updateModule(card);
		return code;
	}

	private static byte[] stage(MapCard card, String path, int size) throws IOException {
		Entry entry = card.archives.get(path);
		check(entry != null && entry.length == size && entry.replacement == null, "Missing or conflicting battle resource " + path);
		byte[] bytes = new byte[size];
		card.file.seek(card.blob + entry.offset);
		card.file.readFully(bytes);
		entry.replacement = bytes;
		return bytes;
	}

	// The module's second hash covers its text and constant data. The registry
	// holds a sorted list of the hashes of the four-hash module headers.
	private void updateModule(MapCard card) throws IOException {
		byte[] cro = stage(card, "DllBattle.cro", 0x10a000);
		byte[] registry = stage(card, ".crr/static.crr", 0x2000);
		ByteBuffer module = le(cro), index = le(registry);
		int offset = module.getInt(0xb0), size = module.getInt(0xb4);
		check(module.getInt(0x80) == 0x304f5243 && offset == 0x180 && size == 0xe6e80 &&
						Arrays.equals(sha(cro, offset, size), Arrays.copyOfRange(cro, 32, 64)),
				"Invalid battle module.");
		int start = index.getInt(0x350), count = index.getInt(0x354);
		check(index.getInt(0) == 0x30525243 && start == 0x360 && count == 145, "Unknown battle module registry.");
		byte[] old = sha(cro, 0, 128);
		replace(cro, MATCHUPS, 18 * 18, "7ce3941bb754bac872d6e4864201805ae739d5f3e35e169d3482dbb4418eedc8", chart);
		module.position(32).put(sha(cro, offset, size));
		byte[][] hashes = new byte[count][32];
		int changed = 0;
		index.position(start);
		for (byte[] hash : hashes) {
			index.get(hash);
			if (Arrays.equals(hash, old)) {
				System.arraycopy(sha(cro, 0, 128), 0, hash, 0, 32);
				changed++;
			}
		}
		check(changed == 1, "Battle module not found in registry.");
		Arrays.sort(hashes, Arrays::compareUnsigned);
		index.position(start);
		for (byte[] hash : hashes)
			index.put(hash);
	}
}
