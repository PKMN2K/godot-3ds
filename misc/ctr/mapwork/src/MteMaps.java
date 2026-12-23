// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.gamedef.ArchiveType.*;
import static ctrmap.setup.MapChanges.*;
import static ctrmap.util.LittleEndian.u16;

import java.io.*;
import java.nio.channels.*;
import java.nio.file.*;
import java.util.*;
import java.util.zip.*;

import ctrmap.*;
import ctrmap.formats.animation.AnimationBank.Kind;
import ctrmap.formats.codepatch.ZoneLimitPatch;
import ctrmap.formats.containers.ZO;
import ctrmap.formats.text.LocationNames;
import ctrmap.formats.zone.Zone;
import ctrmap.humaninterface.ProjectAnimationStudio;

/**
 * One process per operation, with a project-local workspace and no GUI preferences shared with standalone Porymap.
 */
public final class MteMaps {
	private final Path project, game, rom, work, delta, layouts, pending;
	private final String sha;
	private final Path source;
	private MteMaps(String[] a) throws IOException {
		project = Path.of(a[2]).toRealPath();
		check(Files.isRegularFile(project.resolve("project.mteproj")), "Open an MTE-OR project first.");
		source = Path.of(a[3]).toAbsolutePath();
		sha = a[4];
		check(sha.matches("[0-9a-f]{64}"), "Invalid image fingerprint.");
		game = project.resolve("MapWork");
		rom = game.resolve("RomFS");
		work = game.resolve("Workspace");
		delta = project.resolve("data/field.mted");
		layouts = project.resolve("layouts");
		pending = game.resolve("pending");
		for (Path p : List.of(project.resolve("data"), game, rom, work, delta, layouts, game.resolve("source.sha256")))
			check(!Files.isSymbolicLink(p), "Use a project without linked map folders.");
	}
	private WorkspaceSession open() throws Exception {
		Workspace.reset();
		WorkspaceSession ws = WorkspaceSession.open(work.toFile(), rom.toFile());
		ws.prepareDirectories();
		Workspace.install(ws);
		check(ws.openWarnings().isEmpty(), "Game archives could not be read cleanly. " + ws.openWarnings());
		return ws;
	}
	private MapChanges readChanges(MapCard card) throws IOException {
		check(Files.size(delta) <= LIMIT, "Map edit data is too large.");
		return new MapChanges(Files.readAllBytes(delta), sha, card);
	}
	private void prepare() throws Exception {
		check(hash(source).equals(sha), "Attach the original image for this project.");
		Files.createDirectories(layouts);
		Path marker = game.resolve("source.sha256");
		if (Files.exists(game)) {
			check(Files.isRegularFile(marker) && Files.readString(marker).equals(sha),
					"MapWork is incomplete or belongs to another source. Keep a backup and move it aside before preparing a fresh copy.");
			return;
		}
		OrasImport.importGame(source.toFile(), game, () -> false);
		WorkspaceSession fresh = open();
		check(fresh.snapshotOriginals().failure == null, "Could not preserve the original maps.");
		if (Files.exists(delta)) {
			try (MapCard card = new MapCard(source, false)) {
				MapChanges edits = readChanges(card);
				byte[] patch = card.zonePatch(edits);
				for (var pair : edits.changed.entrySet())
					atomic(rom.resolve(relative(pair.getKey())), pair.getValue());
				if (patch != null)
					atomic(work.resolve("code.ips"), patch);
				check(MasterTable.read(open()).zones() == edits.zones, "Restored zone table is inconsistent.");
			}
		}
		atomic(marker, sha.getBytes(java.nio.charset.StandardCharsets.US_ASCII));
	}
	private int index(WorkspaceSession ws) throws IOException {
		MasterTable m = MasterTable.read(ws);
		LocationNames.loadFromGarc(ws);
		StringBuilder s = new StringBuilder();
		for (int i = 0; i < m.zones(); i++) {
			int loc = u16(m.row(i), ZoneManager.PARENTMAP_OFFSET) & ZoneManager.PARENTMAP_MASK;
			String name = LocationNames.getLocName(ws, loc).replaceAll("\\p{Cntrl}", " ").trim();
			s.append(i).append('\t').append(name.isEmpty() ? "Unnamed" : name).append('\t').append(m.id(ZoneResource.MAP, i)).append('\t').append(m.id(ZoneResource.AREA, i)).append('\n');
		}
		atomic(game.resolve("zones.tsv"), s.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8));
		new NativeWorld(ws, project).index(m, game.resolve("world.tsv"));
		return m.zones();
	}
	private void pack(WorkspaceSession ws) throws IOException {
		List<String> warnings = ws.packArchives((n, s) -> {});
		check(warnings.isEmpty(), "Packing needs review in the map editor. " + String.join(" ", warnings));
		ws.savePersist();
	}
	private String sync(WorkspaceSession ws) throws Exception {
		pack(ws);
		int count = index(ws);
		String result;
		try (MapCard card = new MapCard(source, false)) {
			byte[] data = MapChanges.save(card, rom, sha, count);
			if (data.length > 0) {
				MapChanges verified = new MapChanges(data, sha, card);
				byte[] patch = card.zonePatch(verified);
				if (patch != null)
					atomic(work.resolve("code.ips"), patch);
				atomic(delta, data);
				result = verified.changed.size() + " changed archives saved to the project.";
			} else {
				Files.deleteIfExists(delta);
				result = "No changes to the source archives.";
			}
		}
		Files.deleteIfExists(pending);
		return count + " zones. " + result;
	}
	private String compile(WorkspaceSession ws, int id, Path layoutFile) throws Exception {
		MapLayout layout = MapLayout.read(layoutFile);
		LoadedZone loaded = new LoadedZone();
		loaded.open(id, new Zone(new ZO(ws.getWorkspaceFile(ZONE_DATA, id), ws), ws.game()));
		LayoutGrid grid = LayoutGrid.of(loaded);
		check(grid.problem == null && grid.width == layout.width && grid.height == layout.height,
				"The design must match the whole zone. Use the map window to choose a single region.");
		class Compiler implements MapPainter.Host {
			boolean staged;
			public AreaForker.ForkResult ownArea(LoadedZone l, int z, String reason) {
				try {
					return AreaForker.forkIfShared(z);
				} catch (IOException e) {
					throw new UncheckedIOException(e);
				}
			}
			public MapPainter.DoorWiring doorWiring(int n) { return MapPainter.DoorWiring.SKIP; }
			public boolean transplantSignRoutine(int n) { return false; }
			public MapPainter.SignText signText(MapPainter.Placed sign) { return null; }
			public void slotTaken(int slot) { throw new IllegalStateException("Unexpected interior."); }
			public void tell(String msg, String title) { System.out.println(msg); }
			public void error(String msg, String title) { throw new IllegalStateException(msg); }
			public void pack(int zone, String report) { staged = true; }
		}
		Compiler host = new Compiler();
		String report = layout.multi() ? MapPainter.compileLayout(loaded, id, grid, layout, host) : MapPainter.compileLayout(loaded, id, grid.id(0, 0), layout, host);
		check(host.staged, "Map compilation stopped. " + report);
		return sync(ws) + " " + report;
	}
	private String op(String[] a) throws Exception {
		if ("build".equals(a[0]) || "build-with-pokemon".equals(a[0]) || "build-audio".equals(a[0])) {
			check(!Files.exists(pending), "Finish syncing your map workspace first.");
			try (MapCard card = new MapCard(source, true)) {
				TrainerActions.apply(project, card);
				card.apply(Files.exists(delta) ? readChanges(card) : null, a.length > 5 && !a[5].equals("-") ? Path.of(a[5]) : null, a.length > 6 ? Path.of(a[6]) : null);
			}
			return "Repacked project data and verified the changed archives.";
		}
		if ("motion".equals(a[0])) {
			check(!Files.exists(pending), "Finish syncing your map workspace first.");
			check(!java.awt.GraphicsEnvironment.isHeadless(), "A desktop is required to edit animations.");
			TrainerActions session;
			if ("-".equals(a[3])) {
				System.setProperty("mte.glbRig", "true");
				session = new TrainerActions(project, a[5], Path.of(a[6]));
			} else {
				check(hash(source).equals(sha), "Attach the original image for this project.");
				try (MapCard card = new MapCard(source, false)) {
					session = TrainerActions.open(project, card, Kind.valueOf(a[5]), Integer.parseInt(a[6]));
				}
			}
			javax.swing.SwingUtilities.invokeAndWait(() -> {
				ProjectAnimationStudio ui = new ProjectAnimationStudio(null, session);
				ui.setVisible(true);
			});
			return "Animation Studio closed. Rebuild to play assigned actions.";
		}
		prepare();
		System.setProperty("mte.layouts", layouts.toString());
		if ("edit".equals(a[0])) {
			check(!java.awt.GraphicsEnvironment.isHeadless(), "A desktop is required to edit maps.");
			atomic(pending, new byte[] { 1 });
			System.setProperty("mte.mapRoot", game.toString());
			System.setProperty("mte.zone", Integer.toString(Integer.parseInt(a[5])));
			CtrmapMainframe.main(new String[0]);
			return null;
		}
		WorkspaceSession ws = open();
		switch (a[0]) {
			case "prepare":
				return index(ws) + " zones ready. Open a map to edit its terrain and events.";
			case "sync":
				return sync(ws);
			case "zone-set":
			case "zone-connect":
			case "zone-sign":
			case "zone-trigger":
				check(!Files.exists(pending), "Sync pending changes first.");
				NativeWorld world = new NativeWorld(ws, project);
				String note = world.apply(a);
				atomic(pending, new byte[] { 1 });
				return note + " " + sync(ws);
			case "import-tiles":
				int zone = Integer.parseInt(a[5]);
				check(zone >= 0 && zone < MasterTable.read(ws).zones(), "Select an existing map.");
				return ctrmap.humaninterface.MapTilesets.importKit(zone, Path.of(a[6]), ctrmap.BlenderTiles.executable()).summary();
			case "rooms": {
				check(a.length == 8 && !Files.exists(pending), "Sync pending changes first.");
				int id = Integer.parseInt(a[5]);
				check(id >= 0 && id < MasterTable.read(ws).zones(), "Select an existing zone.");
				MapLayout design = RoomLayout.read(game.resolve("rooms-" + id + ".tsv"), layouts, a[7]);
				new NativeWorld(ws, project).checkRoom(id, a[6], design);
				Path result = layouts.resolve("Rooms-" + id + ".p3l");
				check(!Files.isSymbolicLink(result) && !result.getFileName().toString().equalsIgnoreCase(a[7]), "Choose a separate base layout.");
				design.write(result);
				atomic(pending, new byte[] { 1 });
				return compile(ws, id, result);
			}
			case "compile":
				atomic(pending, new byte[] { 1 });
				return compile(ws, Integer.parseInt(a[5]), Path.of(a[6]));
			case "new":
				NewMapWizard.Options opts = new NewMapWizard.Options(Integer.parseInt(a[5]), a[6]);
				opts.width = Integer.parseInt(a[7]);
				opts.height = Integer.parseInt(a[8]);
				check(a.length == 9 || a.length == 10 || a.length == 13 || a.length == 14, "Invalid new map arguments.");
				String preset = (a.length == 10 || a.length == 14) ? a[a.length - 1] : "0";
				check(preset.matches("[012]") || (a.length == 14 && preset.matches("[12]:[uv]")), "Choose Outdoor, Indoor or Cave.");
				int environment = preset.charAt(0) - '0';
				if (a.length >= 13) {
					opts.link = true;
					opts.sourceX = Integer.parseInt(a[9]);
					opts.sourceY = Integer.parseInt(a[10]);
					opts.targetX = Integer.parseInt(a[11]);
					opts.targetY = Integer.parseInt(a[12]);
				}
				atomic(pending, new byte[] { 1 });
				NewMapWizard.Result r = NewMapWizard.create(ws, opts, Files.readAllBytes(game.resolve("ExeFS/code.bin")));
				if (environment != 0) {
					// The append moves the master table. Publish its new index before opening a second transaction.
					pack(ws);
					new NativeWorld(ws, project).newEnvironment(r.zone, environment == 2);
					Path plan = layouts.resolve("zone-" + r.zone + ".mteroom");
					String landing = preset.length() == 3 ? ",\"stair\":\"" + preset.charAt(2) + "\",\"x\":" + opts.targetX + ",\"y\":" + opts.targetY : "";
					if (!Files.exists(plan, LinkOption.NOFOLLOW_LINKS))
						atomic(plan, ("{\"mode\":" + environment + landing + "}").getBytes(java.nio.charset.StandardCharsets.UTF_8));
				}
				String message = sync(ws);
				NewMapWizard.verifyPacked(ws, opts, r);
				return "Created #" + r.zone + ". " + message;
			default:
				throw new IOException("Unknown map command.");
		}
	}
	private static void unpack(Path input, Path dest) throws Exception {
		check(!Files.exists(dest), "Use a new output file.");
		List<InputStream> parts = new ArrayList<>();
		Path tmp = Files.createTempFile(dest.getParent(), "mte-source-", ".tmp");
		try {
			String name = input.toString();
			if (name.endsWith(".001")) {
				for (int i = 1; i <= 128; i++) {
					Path p = Path.of(name.substring(0, name.length() - 3) + String.format(Locale.ROOT, "%03d", i));
					if (!Files.isRegularFile(p))
						break;
					parts.add(Files.newInputStream(p));
				}
			} else
				parts.add(Files.newInputStream(input));
			try (ZipInputStream zip = new ZipInputStream(new BufferedInputStream(new SequenceInputStream(Collections.enumeration(parts)), 1 << 20));
					OutputStream out = Files.newOutputStream(tmp)) {
				ZipEntry entry;
				do {
					entry = zip.getNextEntry();
				} while (entry != null && entry.isDirectory());
				check(entry != null && entry.getName().toLowerCase(Locale.ROOT).matches(".*\\.(3ds|cci)"), "Expected a .3ds or .cci as the first ZIP file.");
				byte[] buf = new byte[1 << 20];
				long done = 0;
				for (int n; (n = zip.read(buf)) != -1;) {
					done += n;
					check(done <= MapCard.SIZE, "This image exceeds 2 GiB.");
					out.write(buf, 0, n);
				}
				check(done == MapCard.SIZE, "Incomplete image. Keep every ZIP part in the same folder.");
			}
			try (MapCard ignored = new MapCard(tmp, false)) {
			}
			Files.move(tmp, dest);
		} finally {
			for (InputStream part : parts)
				part.close();
			Files.deleteIfExists(tmp);
		}
	}
	private static FileChannel held;
	private static FileLock lock;
	public static void main(String[] args) throws Exception {
		if (args.length == 0 || "practice".equals(args[0])) {
			CtrmapMainframe.main(new String[] { "--practice" });
			return;
		}
		Path receipt = Path.of(args[1]);
		int rc = 0;
		try {
			String result;
			if ("ruby-terrain".equals(args[0])) {
				try (MapCard card = new MapCard(Path.of(args[2]), false)) {
					RubyTerrain.run(card, Path.of(args[3]));
				}
				result = "Ruby terrain ready.";
			} else if ("ui-index".equals(args[0]) || "ui-build".equals(args[0])) {
				boolean edit = "ui-build".equals(args[0]);
				try (MapCard card = new MapCard(Path.of(args[2]), edit)) {
					result = UiCard.run(card, Path.of(args[3]), edit);
				}
			} else if ("audio-read".equals(args[0]) || "audio-build".equals(args[0])) {
				boolean edit = args[0].equals("audio-build");
				try (MapCard card = new MapCard(Path.of(args[2]), edit)) {
					if (edit)
						card.apply(null, args[3].equals("-") ? null : Path.of(args[3]), Path.of(args[4]));
					else
						new AudioCard(card).catalog(Path.of(args[3]));
				}
				result = "Audio ready.";
			} else if ("pokemon-read".equals(args[0])) {
				try (MapCard card = new MapCard(Path.of(args[2]), false)) {
					PokemonTables.export(card, Path.of(args[3]));
				}
				result = "Pokémon records ready.";
			} else if ("pokemon-build".equals(args[0])) {
				try (MapCard card = new MapCard(Path.of(args[2]), true)) {
					card.apply(null, Path.of(args[3]));
				}
				result = "Pokémon archives verified.";
			} else if ("unpack".equals(args[0])) {
				unpack(Path.of(args[2]), Path.of(args[3]));
				result = "Image extracted.";
			} else {
				MteMaps tool = new MteMaps(args);
				held = FileChannel.open(tool.project.resolve(".mte-map-lock"), StandardOpenOption.CREATE, StandardOpenOption.WRITE);
				lock = held.tryLock();
				check(lock != null, "The map window is still open for this project.");
				result = tool.op(args);
				if (result == null)
					return; // The GUI holds the project lock until its process exits.
			}
			Files.writeString(receipt, "OK\n" + result, StandardOpenOption.CREATE_NEW);
		} catch (Throwable ex) {
			ex.printStackTrace();
			Files.writeString(receipt, "ERROR\n" + (ex.getMessage() == null ? ex.toString() : ex.getMessage()), StandardOpenOption.CREATE_NEW);
			rc = 1;
		}
		System.exit(rc);
	}
}
