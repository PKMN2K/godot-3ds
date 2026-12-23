// SPDX-License-Identifier: GPL-3.0-only
package ctrmap;

import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.*;
import java.util.*;
import java.util.concurrent.TimeUnit;

import ctrmap.formats.h3d.BuildingCatalog;
import ctrmap.formats.tilemap.TilePalette;

/**
 * Immutable project-local meshes. Layouts name content, never a source path or a program.
 */
public final class BlenderTiles {
	private static final TilePalette[] ROLES = { null, TilePalette.GRASS, TilePalette.PATH, TilePalette.TALL_GRASS,
		TilePalette.SAND, TilePalette.WATER, TilePalette.WALKWAY, TilePalette.ROCK, TilePalette.INDOOR, TilePalette.CAVE };
	private static final int LIMIT = 4 << 20;
	private static final Map<Path, BlenderTiles> cache = new HashMap<>();
	public final String id;
	public final int edge;
	public final byte[] rgba;
	public final List<Brush> brushes;
	private static void check(boolean ok, String reason) throws IOException {
		if (!ok)
			throw new IOException(reason);
	}
	public static final class Brush extends BuildingCatalog.Entry {
		public final BlenderTiles tiles;
		public final String key;
		public final TilePalette movement;
		public final boolean solid;
		public final float[][] faces;
		private final BufferedImage[] views = new BufferedImage[5];
		private float maxHeight;
		private Brush[] borders;

		public boolean connects(Brush other) {
			return borders != null && other != null && other.borders == borders;
		}
		private Brush(BlenderTiles set, int index, DataInputStream in) throws IOException {
			tiles = set;
			key = "mtb/" + set.id + "/" + index;
			int n = in.readUnsignedShort();
			check(n > 0 && n <= 120, "Invalid brush name.");
			name = StandardCharsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(in.readNBytes(n))).toString();
			check(!name.isBlank() && name.chars().noneMatch(Character::isISOControl), "Invalid brush name.");
			int role = in.readUnsignedByte(), w = in.readUnsignedByte(), d = in.readUnsignedByte(), block = in.readUnsignedByte();
			check(role < ROLES.length && w > 0 && w <= 16 && d > 0 && d <= 16 && block <= 1, "Invalid footprint or movement type.");
			check(role == 0 || (w == 1 && d == 1 && block == 0), "Terrain must cover one tile.");
			movement = ROLES[role];
			solid = block == 1;
			kind = movement == null ? "CUSTOM" : "SURFACE";
			donorRegion = donorArea = -1;
			tx1 = w - 1;
			ty1 = d - 1;
			int count = in.readUnsignedShort();
			check(count > 0 && count <= 4096, "Invalid mesh triangle count.");
			faces = new float[count][16];
			for (float[] face : faces)
				for (int i = 0; i < 16; i++) {
					float v = in.readFloat();
					float limit = i == 15 ? 1 : switch (i % 5) {case 0->w;case 1->movement==null?24:.13f;case 2->d;default->1; };
							check(Float.isFinite(v) && v >= -.001f && v <= limit + .001f, "Invalid vertex or UV in " + name);
					face[i] = Math.max(0, Math.min(limit, v));
					if (i % 5 == 1)
						maxHeight = Math.max(maxHeight, v);
				}
		}
		@Override
		public String toString() {
			return name + "   ·   " + (movement == null ? tilesW() + "×" + tilesH() + (solid ? " solid" : " passable") : movement.label);
		}
		/**
		 * Orthographic projection using the exported UVs, with a depth buffer.
		 */
		public BufferedImage icon() { return project(-1, 0, 0); }
		/**
		 * Draw the same mesh in the designer's four isometric sketch views.
		 * The position is the front corner of the rotated footprint.
		 */
		public void sketch(java.awt.Graphics2D g, int turn, double x, double y, double pitch, double rise) {
			var view = project(turn, pitch, rise);
			double w = (turn & 1) == 0 ? tilesW() : tilesH(), span = tilesW() + tilesH();
			double height = span * pitch + maxHeight * rise;
			var transform = java.awt.geom.AffineTransform.getTranslateInstance(x - w, y - height);
			transform.scale(span / view.getWidth(), height / view.getHeight());
			g.drawImage(view, transform, null);
		}
		private synchronized BufferedImage project(int turn, double pitch, double rise) {
			if (views[turn + 1] != null)
				return views[turn + 1];
			final int n = turn < 0 || movement != null ? 64 : 128;
			BufferedImage result = new BufferedImage(n, n, BufferedImage.TYPE_INT_ARGB);
			float[] depth = new float[n * n];
			Arrays.fill(depth, -1);
			for (float[] f : faces) {
				float[] x = new float[3], y = new float[3];
				for (int i = 0; i < 3; i++) {
					double u = f[i * 5], v = f[i * 5 + 2];
					int w = tilesW(), h = tilesH();
					if (turn < 0) {
						x[i] = (float)(n * u / w);
						y[i] = (float)(n * v / h);
					} else {
						for (int j = 0; j < turn; j++) {
							double old = u;
							u = h - v;
							v = old;
							int swap = w;
							w = h;
							h = swap;
						}
						x[i] = (float)(n * (u - v + h) / (w + h));
						y[i] = (float)(n * ((u + v) * pitch + (maxHeight - f[i * 5 + 1]) * rise) / ((w + h) * pitch + maxHeight * rise));
					}
				}
				float ax = x[1] - x[0], ay = y[1] - y[0], bx = x[2] - x[0], by = y[2] - y[0];
				float det = ax * by - bx * ay;
				if (Math.abs(det) < .00001f)
					continue;
				int right = (int)Math.ceil(Math.max(x[0], Math.max(x[1], x[2])));
				int bottom = (int)Math.ceil(Math.max(y[0], Math.max(y[1], y[2])));
				for (int j = (int)Math.min(y[0], Math.min(y[1], y[2])); j < bottom; j++)
					for (int i = (int)Math.min(x[0], Math.min(x[1], x[2])); i < right; i++) {
						if (i < 0 || j < 0 || i >= n || j >= n)
							continue;
						float dx = i + .5f - x[0], dy = j + .5f - y[0];
						float u = (dx * by - bx * dy) / det, v = (ax * dy - dx * ay) / det, w = 1 - u - v;
						if (u < -.0001f || v < -.0001f || w < -.0001f)
							continue;
						float h = w * f[1] + u * f[6] + v * f[11];
						if (h < depth[j * n + i])
							continue;
						depth[j * n + i] = h;
						int p = tiles.texel(w * f[3] + u * f[8] + v * f[13], w * f[4] + u * f[9] + v * f[14]);
						int color = 0xff000000;
						for (int c = 0; c < 3; c++)
							color |= Math.round((tiles.rgba[p + c] & 255) * f[15]) << (16 - 8 * c);
						result.setRGB(i, j, color);
					}
			}
			return views[turn + 1] = result;
		}
	}
	private int texel(float u, float v) {
		return 4 * (Math.max(0, Math.min(edge - 1, (int)(edge * v))) * edge + Math.max(0, Math.min(edge - 1, (int)(edge * u))));
	}
	private BlenderTiles(byte[] raw) throws IOException {
		check(raw.length > 40 && raw.length <= LIMIT, "Invalid tileset length.");
		byte[] sum;
		try {
			MessageDigest hash = MessageDigest.getInstance("SHA-256");
			hash.update(raw, 0, raw.length - 32);
			sum = hash.digest();
		} catch (NoSuchAlgorithmException ex) {
			throw new AssertionError(ex);
		}
		check(MessageDigest.isEqual(sum, Arrays.copyOfRange(raw, raw.length - 32, raw.length)), "Tileset checksum failed.");
		id = HexFormat.of().formatHex(sum);
		try (DataInputStream in = new DataInputStream(new ByteArrayInputStream(raw, 0, raw.length - 32))) {
			check(in.readInt() == 0x4d544231, "Unknown tileset format.");
			edge = in.readUnsignedShort();
			int count = in.readUnsignedShort();
			check(edge >= 64 && edge <= 512 && (edge & (edge - 1)) == 0 && count > 0 && count <= 128, "Invalid atlas or brush count.");
			rgba = in.readNBytes(edge * edge * 4);
			check(rgba.length == edge * edge * 4, "Incomplete material atlas.");
			List<Brush> items = new ArrayList<>();
			Set<String> names = new TreeSet<>(String.CASE_INSENSITIVE_ORDER);
			int total = 0;
			for (int i = 0; i < count; i++) {
				Brush b = new Brush(this, i, in);
				check(names.add(b.name), "Duplicate brush " + b.name);
				total += b.faces.length;
				check(total <= 32768, "Too many triangles.");
				items.add(b);
			}
			check(in.available() == 0, "Unexpected trailing tileset data.");
			brushes = List.copyOf(items);
			registerRoads();
		}
	}
	// Share the standalone painter's mask convention. Only complete,
	// labeled sets of PATH meshes participate, independently per library.
	private void registerRoads() throws IOException {
		if (brushes.size() < 47)
			return;
		Map<String, Brush> paths = new TreeMap<>(String.CASE_INSENSITIVE_ORDER);
		for (Brush b : brushes)
			if (b.movement == TilePalette.PATH && paths.put(b.name.strip(), b) != null)
				return;
		Brush[] variants = new Brush[256];
		try (var data = BlenderTiles.class.getResourceAsStream("/ctrmap/resources/road_masks.txt")) {
			check(data != null, "Missing road masks. Reinstall MapWorkshop.");
			for (String rule : new String(data.readAllBytes(), StandardCharsets.UTF_8).lines().toList()) {
				Brush b = paths.get(rule.substring(4));
				if (b == null)
					return;
				variants[Integer.parseInt(rule.substring(0, 3))] = b;
			}
		}
		for (int mask = 0; mask < 256; mask++) {
			int sides = mask & 0x55;
			int adjacent = (sides << 1) & ((sides >> 1) | (sides << 7));
			variants[mask] = variants[sides | (mask & adjacent)];
			check(variants[mask] != null, "Incomplete road masks.");
		}
		for (Brush b : variants)
			b.borders = variants;
	}

	private static final int[] DX = { 0, 1, 1, 1, 0, -1, -1, -1 };
	private static final int[] DY = { -1, -1, 0, 1, 1, 1, 0, -1 };

	public static boolean same(Brush a, Brush b, boolean automatic) {
		return a == b || (automatic && a != null && a.connects(b));
	}

	public static void retile(MapLayout map, int x, int y) {
		for (int v = Math.max(0, y - 1); v <= Math.min(y + 1, map.height - 1); v++)
			for (int u = Math.max(0, x - 1); u <= Math.min(x + 1, map.width - 1); u++) {
				Brush b = map.surface[v][u];
				if (b == null || b.borders == null)
					continue;
				int mask = 0;
				for (int i = 0; i < 8; i++) {
					int nx = u + DX[i], ny = v + DY[i];
					if (nx >= 0 && ny >= 0 && nx < map.width && ny < map.height && b.connects(map.surface[ny][nx]))
						mask |= 1 << i;
				}
				map.surface[v][u] = b.borders[mask];
			}
	}

	public String summary() {
		long terrain = brushes.stream().filter(b -> b.movement != null).count();
		return terrain + " terrain brushes and " + (brushes.size() - terrain) + " objects. " + edge + " × " + edge + " texture atlas.";
	}
	public static Path directory() throws IOException {
		String path = System.getProperty("mte.layouts");
		check(path != null, "Open a source-backed MTE-OR project to load Blender brushes.");
		Path dir = Path.of(path).toAbsolutePath().normalize();
		check(Files.isDirectory(dir) && !Files.isSymbolicLink(dir), "Missing layouts directory.");
		return dir;
	}
	private static Path file(String id) throws IOException {
		check(id.matches("[0-9a-f]{64}"), "Invalid tileset ID.");
		return directory().resolve("blender-" + id + ".mtetiles");
	}
	private static byte[] bytes(Path p) throws IOException {
		check(Files.isRegularFile(p, LinkOption.NOFOLLOW_LINKS) && Files.size(p) <= LIMIT,
				"Missing, linked or oversized tileset " + p.getFileName() + ". Restore it alongside the layout.");
		try (InputStream stream = Files.newInputStream(p)) {
			return stream.readNBytes(LIMIT + 1);
		}
	}
	public static synchronized BlenderTiles open(String id) throws IOException {
		Path p = file(id);
		if (!cache.containsKey(p)) {
			check(cache.size() < 64, "Too many tilesets open. Close the map editor and reopen the project.");
			BlenderTiles set = new BlenderTiles(bytes(p));
			check(set.id.equals(id), "The tileset does not match its saved ID.");
			cache.put(p, set);
		}
		return cache.get(p);
	}
	public static Brush resolve(String key, boolean terrain) throws IOException {
		String[] parts = key.split("/", -1);
		check(parts.length == 3 && parts[0].equals("mtb") && parts[2].matches("[0-9]{1,3}"), "Invalid custom brush key.");
		BlenderTiles set = open(parts[1]);
		int n = Integer.parseInt(parts[2]);
		check(n < set.brushes.size(), "Missing custom brush.");
		Brush b = set.brushes.get(n);
		check((b.movement != null) == terrain, "Wrong layer for " + b.name);
		return b;
	}
	public static String executable() {
		String app = System.getenv("MTE_BLENDER");
		return app == null || app.isBlank() ? "blender" : app;
	}
	/**
	 * Never take an executable or Python program from a project. The exporter is a JAR resource.
	 */
	private static byte[] convert(Path source, String blender) throws Exception {
		Path tmp = Files.createTempDirectory("mte-convert-");
		Path script = tmp.resolve("tiles.py"), out = tmp.resolve("kit.mtetiles"), log = tmp.resolve("blender.log");
		try {
			try (InputStream stream = BlenderTiles.class.getResourceAsStream("/ctrmap/resources/mte_tiles.py")) {
				check(stream != null, "The conversion script is missing from MapWorkshop.");
				Files.copy(stream, script);
			}
			List<String> cmd = new ArrayList<>(List.of(blender, "--background", "--factory-startup", "--disable-autoexec",
					"--threads", "2", "-noaudio"));
			boolean obj = source.toString().toLowerCase(Locale.ROOT).endsWith(".obj");
			if (!obj)
				cmd.add(source.toString());
			cmd.addAll(List.of("--python-exit-code", "1", "--python", script.toString(), "--", out.toString()));
			if (obj)
				cmd.add(source.toString());
			Process p;
			try {
				p = new ProcessBuilder(cmd).directory(tmp.toFile()).redirectErrorStream(true).redirectOutput(log.toFile()).start();
			} catch (IOException ex) {
				throw new IOException("Choose the Blender executable or set MTE_BLENDER to its full path.", ex);
			}
			try {
				if (!p.waitFor(180, TimeUnit.SECONDS))
					throw new IOException("Blender took more than three minutes. Try a smaller scene.");
				if (p.exitValue() != 0 || !Files.isRegularFile(out)) {
					String message;
					try (var lines = Files.lines(log)) {
						message = lines.filter(s -> s.startsWith("MTE ERROR ")).findFirst().map(s -> s.substring(10)).orElse("Blender could not convert this scene. Check the file and its textures.");
					}
					throw new IOException(message);
				}
				return bytes(out);
			} finally {
				if (p.isAlive())
					p.destroyForcibly().waitFor();
			}
		} finally {
			try (var files = Files.walk(tmp)) {
				for (Path f : files.sorted(Comparator.reverseOrder()).toList())
					Files.deleteIfExists(f);
			}
		}
	}
	public static BlenderTiles install(Path source, String blender) throws Exception {
		source = source.toAbsolutePath().normalize();
		String name = source.getFileName().toString().toLowerCase(Locale.ROOT);
		check(Files.isRegularFile(source) && (name.endsWith(".blend") || name.endsWith(".obj") || name.endsWith(".mtetiles")),
				"Choose a Blender scene, Wavefront OBJ or converted .mtetiles.");
		byte[] raw = name.endsWith(".mtetiles") ? bytes(source) : convert(source, blender);
		BlenderTiles set = new BlenderTiles(raw);
		Path dest = file(set.id);
		if (!Files.exists(dest)) {
			Path tmp = Files.createTempFile(directory(), ".import-", ".tmp");
			try {
				Files.write(tmp, raw);
				Files.move(tmp, dest);
			} finally {
				Files.deleteIfExists(tmp);
			}
		} else
			check(Arrays.equals(bytes(dest), raw), "The saved tileset has changed on disk.");
		return open(set.id);
	}
}
