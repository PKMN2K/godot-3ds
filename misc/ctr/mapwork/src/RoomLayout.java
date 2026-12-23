// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.setup.MapChanges.check;

import java.io.BufferedReader;
import java.io.IOException;
import java.nio.file.*;
import java.util.*;

import ctrmap.BlenderTiles;
import ctrmap.MapLayout;
import ctrmap.MapPainter.Placed;
import ctrmap.formats.tilemap.TilePalette;

/**
 * Convert Studio's room layer into an ordinary, independently editable layout.
 *  Keep the optional base layout read-only. Use existing native model, movement,
 *  collision, multi-region and transaction code for the actual zone write.
 */
public final class RoomLayout {
	private RoomLayout() {}

	private static int coordinate(String value, int limit) throws IOException {
		try {
			int n = Integer.parseInt(value);
			check(n >= 0 && n < limit, "Room coordinate outside the layout.");
			return n;
		} catch (NumberFormatException ex) {
			throw new IOException("Bad room coordinate.", ex);
		}
	}

	public static MapLayout read(Path packet, Path layouts, String base) throws IOException {
		check(Files.isRegularFile(packet, LinkOption.NOFOLLOW_LINKS) && Files.size(packet) <= 20 * 1024 * 1024, "Missing or oversized room data.");
		try (BufferedReader reader = Files.newBufferedReader(packet)) {
			String header = reader.readLine();
			check(header != null && header.matches("MTER1\\t[0-9]{1,3}\\t[0-9]{1,3}\\t[12]"), "Bad room header.");
			String[] parts = header.split("\t");
			int w = coordinate(parts[1], 321), h = coordinate(parts[2], 321);
			check(w > 0 && h > 0 && w % 40 == 0 && h % 40 == 0, "Use complete 40-tile regions.");
			MapLayout layout;
			if (base.equals("-")) {
				layout = new MapLayout(w, h);
				for (var row : layout.ground)
					Arrays.fill(row, parts[3].equals("2") ? TilePalette.CAVE : TilePalette.INDOOR);
			} else {
				check(base.endsWith(".p3l") && !base.contains("/") && !base.contains("\\") && !base.contains(":") && !base.startsWith("."), "Select a project layout.");
				Path file = layouts.resolve(base);
				check(Files.isRegularFile(file, LinkOption.NOFOLLOW_LINKS), "Missing or linked base layout.");
				layout = MapLayout.read(file);
				check(layout.width == w && layout.height == h, "The base must match this zone's width and height.");
			}
			BitSet used = new BitSet(w * h);
			for (String line; (line = reader.readLine()) != null;) {
				String[] fields = line.split("\t", -1);
				check(fields.length == 4, "Invalid room cell.");
				int x = coordinate(fields[0], w), y = coordinate(fields[1], h);
				check(!used.get(y * w + x), "Duplicate room cell.");
				used.set(y * w + x);
				var floor = BlenderTiles.resolve(fields[2], true);
				layout.surface[y][x] = floor;
				layout.ground[y][x] = floor.movement;
				if (!fields[3].equals("-")) {
					var item = BlenderTiles.resolve(fields[3], false);
					check(item.tilesW() == 1 && item.tilesH() == 1, "Room modules must occupy one cell.");
					layout.objects.add(new Placed(item, x, y, false));
				}
			}
			check(!used.isEmpty(), "Paint a room or tunnel first.");
			// The serializer checks footprint overlaps including existing base objects.
			return layout;
		}
	}
}
