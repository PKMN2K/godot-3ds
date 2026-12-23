// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.gamedef.ArchiveType.*;
import static ctrmap.setup.MapChanges.*;
import static ctrmap.util.LittleEndian.*;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;

import ctrmap.*;
import ctrmap.formats.containers.*;
import ctrmap.formats.mapmatrix.MapMatrix;
import ctrmap.formats.scripts.NpcTemplates;
import ctrmap.formats.scripts.SignWrapperInjector;
import ctrmap.formats.scripts.ZoneScriptEdit;
import ctrmap.formats.text.GFMessageFile;
import ctrmap.formats.text.LocationNames;
import ctrmap.formats.tilemap.PaintedHeights;
import ctrmap.formats.zone.*;
import ctrmap.formats.zone.ZoneEntities.*;
import ctrmap.gamedef.ArchiveType;

/**
 * Native operations use the same workspace transaction and archive packer as the map window.
 */
final class NativeWorld {
	private final WorkspaceSession ws;
	private final Path metadata;
	private final Map<Integer, String[]> notes = new TreeMap<>();

	NativeWorld(WorkspaceSession session, Path project) throws IOException {
		ws = session;
		metadata = project.resolve("data/world.tsv");
		check(!Files.isSymbolicLink(metadata), "Linked world settings are not supported.");
		if (Files.exists(metadata)) {
			check(Files.size(metadata) < 8388608, "The world index is too large.");
			for (String line : Files.readAllLines(metadata)) {
				String[] row = line.split("\t", -1);
				check(row.length == 9 && notes.put(num(row[0], 0, 65535), row) == null, "Invalid world settings.");
				decode(row[1]);
				num(row[2], 0, 100);
				num(row[3], 0, 100);
				num(row[4], 0, 1);
				num(row[5], 0, 3);
				num(row[6], 0, 1);
				check(row[7].matches("[0-9,;]*") && row[8].matches("[0-9,;]*"), "Invalid water or trigger list.");
			}
		}
	}

	private static int num(String value, int min, int max) throws IOException {
		int n = Integer.parseInt(value);
		check(n >= min && n <= max, "Value outside the supported range.");
		return n;
	}

	private static String decode(String s) throws IOException {
		if (s.equals("-"))
			return "";
		String text = new String(Base64.getDecoder().decode(s), StandardCharsets.UTF_8);
		check(text.length() <= 240 && text.chars().noneMatch(Character::isISOControl), "Check the name or text.");
		return text;
	}

	private static int bit(boolean b) {
		return b ? 1 : 0;
	}

	private File file(ArchiveType type, int id) throws IOException {
		File f = ws.getWorkspaceFile(type, id);
		check(f != null && f.isFile(), "Missing map resource " + id);
		return f;
	}

	private byte[] read(ArchiveType type, int id) throws IOException {
		File f = new File(ws.getExtractionDirectory(type), Integer.toString(id));
		return f.isFile() ? Files.readAllBytes(f.toPath()) : ws.getArchive(type).getDecompressedEntry(id);
	}

	private String stamp(MasterTable table, int id, byte[] zone) {
		var hash = digest();
		hash.update(table.row(id));
		hash.update(zone);
		if (notes.containsKey(id))
			hash.update(String.join("\t", notes.get(id)).getBytes(StandardCharsets.UTF_8));
		return HexFormat.of().formatHex(hash.digest());
	}

	private String[] settings(int id, ZoneHeader h) {
		return notes.getOrDefault(id, new String[] { "" + id, "", "" + (5 + (h.townMapGroup % 11) * 9), "" + (5 + (h.townMapGroup / 11 % 11) * 9), "" + bit(!h.enableSkybox && (h.mapType == 3 || h.weather == 9)), "0", "1", "", "" });
	}

	// A cropped collision thumbnail for each zone. Coordinates stay relative to
	// the full matrix, including when several towns occupy different corners.
	private final Map<Integer, BitSet> walkable = new HashMap<>();

	private BitSet region(int id) throws IOException {
		BitSet result = walkable.get(id);
		if (result != null)
			return result;
		result = new BitSet(1600);
		byte[] raw = ContainerBytes.subfile(read(FIELD_DATA, id), 0);
		boolean[][] cells = PaintedHeights.walkableTiles(raw);
		if (cells != null) {
			for (int y = 0; y < 40; y++)
				for (int x = 0; x < 40; x++)
					if (cells[y][x])
						result.set(y * 40 + x);
		}
		walkable.put(id, result);
		return result;
	}

	private boolean owns(byte[] data, MapMatrix.Grid g, int id, int x, int y) {
		return x >= 0 && y >= 0 && x < g.width * 40 && y < g.height * 40 && g.id(x / 40, y / 40) != 65535 && (!g.hasZoneLayer || u16(data, g.zoneLayerOffset() + 2 * (y / 10 * 4 * g.width + x / 10)) == id);
	}

	private String footprint(int matrix, int id) throws IOException {
		byte[] data = read(MAP_MATRIX, matrix);
		MapMatrix.Grid g = MapMatrix.Grid.of(data);
		int x0 = 40 * g.width, y0 = 40 * g.height, x1 = 0, y1 = 0;
		for (int y = 0; y < 40 * g.height; y += 10) {
			for (int x = 0; x < 40 * g.width; x += 10) {
				if (!owns(data, g, id, x, y))
					continue;
				x0 = Math.min(x0, x);
				y0 = Math.min(y0, y);
				x1 = Math.max(x1, x + 10);
				y1 = Math.max(y1, y + 10);
			}
		}
		int w = x1 - x0, h = y1 - y0;
		if (w <= 0 || h <= 0 || w * h > 1048576)
			return "";
		byte[] bits = new byte[(w * h + 7) / 8];
		for (int y = y0; y < y1; y++) {
			for (int x = x0; x < x1; x += 10) {
				if (!owns(data, g, id, x, y))
					continue;
				BitSet row = region(g.id(x / 40, y / 40));
				for (int n = 0; n < 10; n++) {
					int bit = (y - y0) * w + x - x0 + n;
					if (row.get(y % 40 * 40 + x % 40 + n))
						bits[bit / 8] |= 1 << (bit % 8);
				}
			}
		}
		return x0 + "," + y0 + "," + w + "," + h + "," + Base64.getEncoder().encodeToString(bits);
	}

	void index(MasterTable table, Path dest) throws IOException {
		StringBuilder out = new StringBuilder();
		Map<Integer, String> sizes = new HashMap<>();
		for (int id = 0; id < table.zones(); id++) {
			ZoneHeader h = new ZoneHeader(table.row(id), ws.game());
			String[] row = settings(id, h);
			if (!sizes.containsKey(h.mapmatrixID)) {
				MapMatrix.Grid g = MapMatrix.Grid.of(read(MAP_MATRIX, h.mapmatrixID));
				sizes.put(h.mapmatrixID, g.width * 40 + "\t" + g.height * 40);
			}
			StringJoiner doors = new StringJoiner(";");
			byte[] container = read(ZONE_DATA, id);
			ZoneEntities e = new ZoneEntities(ContainerBytes.subfile(container, 1));
			for (Warp w : e.warps)
				doors.add(w.x / 18 + "," + w.y / 18 + "," + w.targetZone + "," + w.targetWarpId);
			Object[] fields = { id, stamp(table, id, container), h.parentMap, h.townMapGroup, h.weather, h.battleBG,
				bit(h.enableCycling), bit(h.enableFlyFrom), bit(h.enableEscapeRope), bit(h.enableRunning),
				h.camera1, h.camera2, h.cameraFlags, h.mapChange, bit(h.enableSkybox), row[1], row[2], row[3],
				row[4], row[5], row[6], sizes.get(h.mapmatrixID), doors, footprint(h.mapmatrixID, id), h.mapType, bit(notes.containsKey(id)) };
			StringJoiner line = new StringJoiner("\t");
			for (Object value : fields)
				line.add(String.valueOf(value));
			out.append(line).append('\n');
		}
		atomic(dest, out.toString().getBytes(StandardCharsets.UTF_8));
	}

	private void saveNotes(String[] row) throws IOException {
		notes.put(Integer.parseInt(row[0]), row);
		StringBuilder text = new StringBuilder();
		for (String[] entry : notes.values())
			text.append(String.join("\t", entry)).append('\n');
		byte[] data = text.toString().getBytes(StandardCharsets.UTF_8);
		check(data.length < 8388608, "The world index is too large.");
		WorkspaceUnit.write(metadata.toFile(), data);
	}

	String apply(String[] args) throws Exception {
		MasterTable table = MasterTable.read(ws);
		int id = num(args[5], 0, table.zones() - 1);
		check(stamp(table, id, read(ZONE_DATA, id)).equals(args[6]), "This zone changed. Reopen Zone Manager.");
		String message;
		try (WorkspaceUnit unit = WorkspaceUnit.begin("Edit map " + id, ws)) {
			switch (args[0]) {
				case "zone-set":
					message = properties(table, id, args);
					break;
				case "zone-connect":
					connect(table, id, args);
					message = "Both doors saved.";
					break;
				case "zone-sign":
				case "zone-trigger":
					boolean sign = args[0].equals("zone-sign");
					trigger(id, args, sign);
					message = sign ? "Interactive sign saved." : "Door event saved.";
					break;
				default:
					throw new IOException("Unknown world operation.");
			}
			unit.commit();
		}
		return message;
	}

	// Set only environment defaults on a newly allocated zone. Keep the
	// selected template's camera, lighting, encounter tables and scripts.
	void newEnvironment(int id, boolean cave) throws Exception {
		MasterTable table = MasterTable.read(ws);
		try (WorkspaceUnit unit = WorkspaceUnit.begin("Set new map environment", ws)) {
			ZO zone = new ZO(file(ZONE_DATA, id), ws);
			String[] row = settings(id, new ZoneHeader(table.row(id), ws.game())).clone();
			for (int i = 0; i < 2; i++) {
				byte[] raw = i == 0 ? table.row(id) : zone.getFile(0);
				ZoneHeader header = new ZoneHeader(raw, ws.game());
				check(Arrays.equals(raw, header.assembleData()), "Cannot preserve the zone header.");
				header.enableSkybox = false;
				header.enableCycling = false;
				header.enableFlyFrom = false;
				header.enableEscapeRope = cave;
				header.weather = 9;
				if (i == 0) {
					table.setRow(id, header.assembleData());
					table.write();
				} else {
					zone.storeFile(0, header.assembleData());
				}
			}
			row[4] = "1";
			saveNotes(row);
			unit.commit();
		}
	}

	void checkRoom(int id, String revision, MapLayout layout) throws IOException {
		byte[] container = read(ZONE_DATA, id);
		check(stamp(MasterTable.read(ws), id, container).equals(revision), "The zone changed. Reopen the room painter.");
		ZoneEntities events = new ZoneEntities(ContainerBytes.subfile(container, 1));
		for (var placement : layout.objects) {
			if (!(placement.e instanceof BlenderTiles.Brush b) || !b.solid)
				continue;
			int x = placement.tx, y = placement.ty;
			for (var npc : events.npcs)
				check(npc.xTile != x || npc.yTile != y, "Keep solid furniture clear of NPCs at " + x + ", " + y);
			for (var door : events.warps)
				check(door.x / 18 != x || (door.y / 18 != y && door.y / 18 + 1 != y), "Clear the doorway and approach at " + x + ", " + y);
		}
	}

	private String properties(MasterTable table, int id, String[] a) throws Exception {
		check(a.length == 24, "Incomplete map settings.");
		String name = decode(a[7]).trim();
		check(!name.isEmpty() && name.length() <= 63 && decode(a[8]).length() <= 63, "Use a shorter location name.");
		ZoneHeader h = new ZoneHeader(table.row(id), ws.game());
		String[] row = settings(id, h).clone();
		row[1] = a[8].equals("-") ? "" : a[8];
		row[2] = "" + num(a[9], 0, 100);
		row[3] = "" + num(a[10], 0, 100);
		row[4] = "" + num(a[11], 0, 1);
		row[5] = "" + num(a[22], 0, 3);
		int camera = num(a[19], -1, table.zones() - 1);
		int light = num(a[20], -1, table.zones() - 1);
		boolean surf = num(a[21], 0, 1) == 1;
		int tiles = 0;
		if (surf != row[6].equals("1") || !surf)
			tiles = water(table, id, row, surf);
		row[6] = "" + bit(surf);
		if (light >= 0 && table.id(ZoneResource.AREA, light) != h.areadataID) {
			AD donor = new AD(file(AREA_DATA, table.id(ZoneResource.AREA, light)), ws);
			byte[] env = donor.getFile(4);
			check(env.length == 2944, "The source has no compatible lighting preset.");
			AreaForker.forkIfShared(id);
			table = MasterTable.read(ws);
			int area = table.id(ZoneResource.AREA, id);
			check(table.sharing(ZoneResource.AREA, id).isEmpty(), "A private lighting area is required.");
			new AD(file(AREA_DATA, area), ws).storeFile(4, env);
		}
		LocationNames.loadFromGarc(ws);
		String before = LocationNames.getLocName(ws, h.parentMap).trim();
		if (!name.equals(before.isEmpty() ? "Unnamed" : before)) {
			ZoneManager.renameZone(ws, id, name, false);
			table = MasterTable.read(ws);
		}
		// Change only explicitly supported fields of each copy. The two records can
		// have different reserved bits, script references and spawn coordinates.
		ZO zo = new ZO(file(ZONE_DATA, id), ws);
		for (int copy = 0; copy < 2; copy++) {
			byte[] raw = copy == 0 ? table.row(id) : zo.getFile(0);
			ZoneHeader target = new ZoneHeader(raw, ws.game());
			check(Arrays.equals(raw, target.assembleData()), "This header cannot be rewritten safely.");
			target.weather = num(a[12], 0, 31);
			target.battleBG = num(a[13], 0, 127);
			target.enableCycling = num(a[14], 0, 1) == 1;
			target.enableFlyFrom = num(a[15], 0, 1) == 1;
			target.enableEscapeRope = num(a[16], 0, 1) == 1;
			target.enableRunning = num(a[17], 0, 1) == 1;
			target.townMapGroup = num(a[18], 0, 65535);
			target.mapChange = num(a[23], 0, 31);
			if (!row[4].equals(settings(id, h)[4]))
				target.enableSkybox = row[4].equals("0");
			if (camera >= 0) {
				ZoneHeader donor = new ZoneHeader(table.row(camera), ws.game());
				target.camera1 = donor.camera1;
				target.camera2 = donor.camera2;
				target.cameraFlags = donor.cameraFlags;
			}
			if (copy == 0) {
				table.setRow(id, target.assembleData());
				table.write();
			} else if (!Arrays.equals(raw, target.assembleData())) {
				zo.storeFile(0, target.assembleData());
			}
		}
		saveNotes(row);
		return "Map properties saved. " + tiles + " Surf tiles changed.";
	}

	private void connect(MasterTable table, int from, String[] a) throws Exception {
		check(a.length == 14, "Choose two door tiles.");
		int to = num(a[7], 0, table.zones() - 1);
		check(from != to, "Select a different destination.");
		ZO[] files = { new ZO(file(ZONE_DATA, from), ws), new ZO(file(ZONE_DATA, to), ws) };
		ZoneEntities[] events = new ZoneEntities[2];
		int[] ids = { from, to };
		for (int i = 0; i < 2; i++) {
			byte[] raw = files[i].getFile(1);
			events[i] = new ZoneEntities(raw);
			check(Arrays.equals(raw, events[i].assembleData()), "Cannot preserve this map's events.");
			int j = 8 + 3 * i;
			NewMapWizard.door(ws, table, events[i], -1, Integer.parseInt(a[j]), Integer.parseInt(a[j + 1]),
					Integer.parseInt(a[j + 2]), ids[i], table.id(ZoneResource.MAP, ids[i]), false, false);
		}
		for (int i = 0; i < 2; i++) {
			Warp door = events[i].warps.get(events[i].warps.size() - 1);
			door.targetZone = ids[1 - i];
			door.targetWarpId = events[1 - i].warps.size() - 1;
			files[i].storeFile(1, events[i].assembleData());
			ZoneBudget.check(ids[i], read(ZONE_DATA, ids[i]));
		}
	}

	// Surf is a property of the movement grid in ORAS. Record exact original
	// tuples and restore only tiles we still own and that have not been repainted.
	private int water(MasterTable table, int id, String[] row, boolean allow) throws IOException {
		int matrix = table.id(ZoneResource.MAP, id);
		byte[] data = read(MAP_MATRIX, matrix);
		MapMatrix.Grid grid = MapMatrix.Grid.of(data);
		Map<Integer, Map<Integer, Integer>> prior = new HashMap<>();
		for (String t : row[7].split(";")) {
			if (t.isEmpty())
				continue;
			String[] fields = t.split(",");
			check(fields.length == 3, "Invalid water tile history.");
			int index = num(fields[1], 0, 1599);
			int value = (int)Long.parseLong(fields[2]);
			check((value >>> 16) == 0x3D1A, "Invalid Surf tile.");
			prior.computeIfAbsent(num(fields[0], 0, 65534), k -> new HashMap<>()).put(index, value);
		}
		StringJoiner history = new StringJoiner(";");
		int count = 0;
		for (int i = 0; i < grid.cells(); i++) {
			int region = grid.id(i);
			if (region == 65535 || (allow && !prior.containsKey(region)))
				continue;
			byte[] tiles = ContainerBytes.subfile(read(FIELD_DATA, region), 0);
			if (tiles.length < 6404)
				continue;
			boolean changed = false;
			for (int n = 0; n < 1600; n++) {
				int x = (i % grid.width) * 4 + n % 40 / 10;
				int y = (i / grid.width) * 4 + n / 400;
				if (grid.hasZoneLayer && u16(data, grid.zoneLayerOffset() + 2 * (y * 4 * grid.width + x)) != id)
					continue;
				int off = 4 + 4 * n, value = i32(tiles, off);
				Integer old = prior.getOrDefault(region, Collections.emptyMap()).get(n);
				if (value == 0x01000021 && old != null) {
					if (!allow) {
						history.add(region + "," + n + "," + old);
						continue;
					}
					putI32(tiles, off, old);
				} else if (!allow && value >>> 16 == 0x3D1A) {
					history.add(region + "," + n + "," + value);
					putI32(tiles, off, 0x01000021);
				} else
					continue;
				changed = true;
				count++;
			}
			if (changed) {
				NewMapWizard.checkRegionOwners(ws, table, grid, matrix, id, region);
				new GR(file(FIELD_DATA, region), ws).storeFile(0, tiles);
			}
		}
		row[7] = history.toString();
		return count;
	}

	private void trigger(int id, String[] a, boolean sign) throws Exception {
		check(a.length == 11, "Choose a tile and a message.");
		Zone zone = new Zone(new ZO(file(ZONE_DATA, id), ws), ws.game());
		int door = sign ? -1 : num(a[7], 0, zone.entities.warps.size() - 1);
		int x = num(a[8], 0, 1819), y = num(a[9], 0, 1819);
		String message = decode(a[10]).trim();
		check(!message.isEmpty(), "Enter a message.");
		Warp w = sign ? null : zone.entities.warps.get(door);
		check(sign || Math.abs(x - w.x / 18) + Math.abs(y - w.y / 18) <= 4, "Choose a tile near this door.");
		byte[] matrix = read(MAP_MATRIX, zone.header.mapmatrixID);
		MapMatrix.Grid g = MapMatrix.Grid.of(matrix);
		check(owns(matrix, g, id, x, y) && region(g.id(x / 40, y / 40)).get(y % 40 * 40 + x % 40),
				"Choose a walkable tile inside this zone.");
		for (Trigger t : zone.entities.triggers1)
			check(x < t.x || y < t.y || x >= t.x + t.w || y >= t.y + t.h, "That tile already has a trigger.");
		for (Trigger t : zone.entities.triggers2)
			check(x < t.x || y < t.y || x >= t.x + t.w || y >= t.y + t.h, "That tile already has an area event.");
		if (sign) {
			for (Prop p : zone.entities.furniture)
				check(x < p.x || y < p.y || x >= p.x + p.w || y >= p.y + p.h, "This tile already has an interaction.");
			for (NPC npc : zone.entities.npcs)
				check(x != npc.xTile || y != npc.yTile, "This tile has an NPC.");
			for (Warp warp : zone.entities.warps)
				check(x != warp.x / 18 || y != warp.y / 18, "This tile has a warp.");
		}
		// Count the new entity in ZoneScriptEdit's zone budget check.
		Prop prop = null;
		Trigger event = null;
		if (sign) {
			prop = NpcTemplates.makeSignFurniture(NpcTemplates.measuredOn(ws.game()), 0, x, y);
			zone.entities.furniture.add(prop);
		} else {
			event = new Trigger();
			event.u14 = w.z;
			event.x = x;
			event.y = y;
			zone.entities.triggers1.add(event);
		}
		File bank = file(STORYTEXT, zone.header.textID);
		GFMessageFile story = new GFMessageFile(Files.readAllBytes(bank.toPath()));
		ZoneScriptEdit edit = new ZoneScriptEdit(zone, sign ? "the sign" : "the doorway message")
									  .withText(story, zone.header.textID, List.of(GFMessageFile.escapeTyped(message)))
									  .injectSignWrapperFrom(SignWrapperInjector.donorFrom(ws));
		int script = edit.apply((profile, work, line) -> NpcTemplates.addSignScript(profile, work, line, 6), (key, text) -> {
			check(key == zone.header.textID, "Unexpected story table.");
			byte[] bytes = text.write();
			ZoneBudget.checkStory(key, bytes.length);
			WorkspaceUnit.write(bank, bytes);
			ws.addPersist(bank);
		});
		if (sign)
			prop.script = script;
		else
			event.script = script;
		zone.entities.modified = true;
		zone.store();
	}
}
