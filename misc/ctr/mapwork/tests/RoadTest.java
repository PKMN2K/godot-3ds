// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.humaninterface;

import static ctrmap.formats.tilemap.TilePalette.*;
import static ctrmap.humaninterface.BlenderTest.*;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.MessageDigest;
import java.util.*;

import ctrmap.*;
import ctrmap.BlenderTiles.Brush;

/**
 * Game-free editor tests. Optionally pass a private MTB1 and a CSV of 256 expected IDs.
 */
public final class RoadTest {
	private static Path fixture(Path dir) throws Exception {
		var raw = new ByteArrayOutputStream();
		var out = new DataOutputStream(raw);
		out.writeInt(0x4d544231);
		out.writeShort(64);
		out.writeShort(48);
		out.write(new byte[64 * 64 * 4]);
		List<String> names = new ArrayList<>(List.of("00 Spring Grass"));
		try (var in = BlenderTiles.class.getResourceAsStream("/ctrmap/resources/road_masks.txt")) {
			new String(in.readAllBytes(), StandardCharsets.UTF_8).lines().forEach(line -> names.add(line.substring(4)));
		}
		Collections.reverse(names);
		for (var name : names) {
			out.writeUTF(name);
			out.writeByte(name.startsWith("00") ? 1 : 2);
			out.write(new byte[] { 1, 1, 0, 0, 1 });
			for (float f : new float[] { 0, 0, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 1, 0, 1, 1 })
				out.writeFloat(f);
		}
		out.write(MessageDigest.getInstance("SHA-256").digest(raw.toByteArray()));
		return Files.write(dir.resolve("tiles.mtetiles"), raw.toByteArray());
	}

	public static void main(String[] args) throws Exception {
		Path dir = Files.createTempDirectory("roads");
		try {
			System.setProperty("mte.layouts", dir.toString());
			var set = MapTilesets.importKit(6, args.length == 0 ? fixture(dir) : Path.of(args[0]), "");
			Brush[] tiles = new Brush[48];
			for (Brush b : set.brushes)
				tiles[Integer.parseInt(b.name.substring(0, 2))] = b;
			var road = tiles[1];
			int[] dx = { 0, 1, 1, 1, 0, -1, -1, -1 }, dy = { -1, -1, 0, 1, 1, 1, 0, -1 };
			Set<Brush> variants = new HashSet<>();
			String[] expected = args.length > 1 ? Files.readString(Path.of(args[1])).strip().split(",") : null;
			MapLayout m = new MapLayout();
			for (int mask = 0; mask < 256; mask++) {
				m.surface[1][1] = road;
				for (int bit = 0; bit < 8; bit++)
					m.surface[1 + dy[bit]][1 + dx[bit]] = (mask & (1 << bit)) == 0 ? null : road;
				BlenderTiles.retile(m, 1, 1);
				variants.add(m.surface[1][1]);
				if (expected != null)
					check(m.surface[1][1] == tiles[Integer.parseInt(expected[mask])], "Border mask " + mask);
			}
			check(variants.size() == 47, "All variants");
			var c = canvas(new MapLayout(80, 40));
			c.surface = road;
			c.terrain = PATH;
			click(c, 38, 0, 40, 0);
			check(c.layout.surface[0][38] == tiles[17] && c.layout.surface[0][39] == tiles[3] &&
							c.layout.cell(1, 0).surface[0][0] == tiles[19],
					"Stroke over a region boundary");
			c.resizeLayout(40, 40);
			check(c.layout.surface[0][39] == tiles[19], "Road cap after crop");
			c.history(true);
			check(c.layout.surface[0][39] == tiles[3], "Undo crop");
			c.surface = null;
			c.terrain = GRASS;
			click(c, 39, 0, 39, 0);
			check(c.layout.surface[0][38] == tiles[47] && c.layout.surface[0][40] == tiles[47], "Reconnect after overwrite");
			c.history(true);
			c.tool = LayoutCanvas.Tool.FILL;
			click(c, 38, 0, 38, 0);
			check(c.layout.surface[0][40] == null, "Flood across variants");
			c.surface = road;
			c.terrain = PATH;
			c.tool = LayoutCanvas.Tool.RECTANGLE;
			click(c, 0, 0, 2, 2);
			check(c.layout.surface[1][0] == tiles[7] && c.layout.surface[1][1] == road && c.layout.surface[1][2] == tiles[5], "Wide road");
			c.autoBorders = false;
			rect(c, tiles[12], 4, 3, 4, 3);
			Path out = dir.resolve("test.p3l");
			c.layout.write(out);
			check(c.layout.same(MapLayout.read(out)), "Reload manual and connected brushes");
			System.out.println("Road masks, regions, resize, undo, flood, manual selection and layout round trip passed.");
		} finally {
			try (var files = Files.list(dir)) {
				for (var f : files.toList())
					Files.delete(f);
			}
			Files.delete(dir);
		}
	}
}
