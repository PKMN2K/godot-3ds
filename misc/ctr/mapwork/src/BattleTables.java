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
	final Map<Integer, Integer> regionalTransfers = new TreeMap<>();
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
		if (!regionalTransfers.isEmpty()) {
			if (code == null)
				code = card.code();
			Map<Integer, Integer> owners = new TreeMap<>();
			for (var edit : regionalTransfers.entrySet()) {
				int donor = AudioCard.moveCry(le(code), edit.getKey(), edit.getValue());
				owners.put(donor, edit.getValue());
			}
			moveDexForms(card, code, owners);
		}
		if (!chart.isEmpty())
			updateModule(card);
		return code;
	}

	// Rev 2 looks up seen and displayed forms by summing the preceding row
	// widths, independently of the personal and model tables. Each of the
	// four bitsets has 38 bytes. A split group costs one additional base bit.
	private static final int DEX = 0x48c42c, ROW = 6, ROWS = 82, IMAGE = 0x100000;
	private static final int[] DEX_REFERENCES = { 0x367664, 0x3678d4, 0x3eae94, 0x3eb104, 0x3eb1dc, 0x3eb7f0 };

	private static void moveDexForms(MapCard card, byte[] code, Map<Integer, Integer> owners) throws IOException {
		int ro = APP + 0x220, start = card.h.getInt(ro) - IMAGE, end = start + card.h.getInt(ro + 8);
		check(start == 0x47a000 && end == 0x4eba14 && card.h.getInt(ro + 4) == 0x72 && code.length == 0x530000,
				"Unexpected Rev 2 read-only segment.");
		check(Arrays.equals(sha(code, DEX, (ROWS + 1) * ROW), HexFormat.of().parseHex("03e347611c375d1a890c76319f11b680045d81bfb6a092d6fafa2d714379aacb")),
				"Unknown Rev 2 form discovery table.");
		ByteBuffer data = le(code);
		Set<Integer> species = new HashSet<>();
		for (int i = 0; i < ROWS; i++)
			species.add((int)data.getShort(DEX + ROW * i));
		for (var edit : owners.entrySet())
			check(species.contains(edit.getKey()) && species.add(edit.getValue()), "Conflicting Pokédex form groups.");

		// Preserve the native order and flags. When the only alternate moves,
		// its new owner can occupy the entire old group. Otherwise the donor
		// keeps its remaining forms and a new two-form group goes at the end.
		ByteBuffer rows = le(new byte[(ROWS + owners.size() + 1) * ROW]);
		List<Integer> append = new ArrayList<>();
		int bits = 0;
		for (int i = 0; i < ROWS; i++) {
			int p = DEX + i * ROW, id = data.getShort(p), count = data.getShort(p + 2);
			short flags = data.getShort(p + 4);
			if (owners.containsKey(id)) {
				check(flags == 0 && count >= 2, "Expected a permanent form group.");
				if (count == 2) {
					id = owners.get(id);
				} else {
					count--;
					append.add(owners.get(id));
				}
			}
			rows.putShort((short)id).putShort((short)count).putShort(flags);
			bits += count;
		}
		for (int id : append) {
			rows.putShort((short)id).putShort((short)2).putShort((short)0);
			bits += 2;
		}
		int length = rows.position() + ROW; // zero terminator
		check(bits <= 38 * 8, "Too many Pokédex form flags.");
		int dest = DEX;
		if (!append.isEmpty()) {
			// Extend the initialized data inside the existing final read-only
			// page. No new pages or changes to the writable segment are needed.
			dest = end;
			check(dest + length <= up(end, BLOCK) && Arrays.equals(code, dest, dest + length, new byte[length], 0, length),
					"No room for regional Pokédex rows.");
			for (int ref : DEX_REFERENCES) {
				check(data.getInt(ref) == IMAGE + DEX, "Unexpected Rev 2 form table reference.");
				data.putInt(ref, IMAGE + dest);
			}
			card.h.putInt(ro + 8, dest + length - start);
		}
		System.arraycopy(rows.array(), 0, code, dest, length);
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
