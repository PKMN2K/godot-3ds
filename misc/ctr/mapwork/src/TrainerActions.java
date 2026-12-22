// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.setup.MapChanges.check;

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.regex.*;

import ctrmap.formats.animation.*;
import ctrmap.formats.animation.AnimationBank.Kind;
import ctrmap.formats.garc.GARC;

/**
 * Keep only sampled actions in the project. Read the two stock archives from
 * the attached card and replace all selected motions in one pass per archive.
 */
public final class TrainerActions {
	private static final Pattern NATIVE = Pattern.compile("(field|battle)-(0|[1-9][0-9]{0,4})-([1-9][0-9]{0,3})\\.p3a");
	private static final Pattern LOCAL = Pattern.compile("hero|actor-(?:guide|trainer|rival|nurse|shop|hero|(?=.{1,64}$)npc(?:[.][a-z_][a-z_0-9]*)+)");
	private static final String[] PLAYER = { "", "Idle", "Walk", "Run", "Battle entrance", "Mach Bike", "Acro Bike", "Surf", "Acro hop", "Fishing cast", "Fishing wait", "Fishing bite", "Surf cast", "Surf wait", "Surf bite", "Sneak" };
	private static final String[] NPC = { "", "Idle", "Conversation", "Battle entrance", "Walk" };
	private final Path dir;
	private final String key;
	private final MotionPack original;
	private final MotionData pose;
	public final Kind kind;
	public final int entry, count;
	public final GfMotion.Skeleton rig;
	public final String label;
	public final List<Path> embedded = new ArrayList<>();

	private static Path directory(Path project) throws IOException {
		Path root = project.resolve("animations"), dir = root.resolve("mte");
		check(!Files.isSymbolicLink(root) && !Files.isSymbolicLink(dir), "Use a project without linked animation folders.");
		return dir;
	}
	private static void clean(Path temp) throws IOException {
		try (var files = Files.walk(temp)) {
			for (Path p : files.sorted(Comparator.reverseOrder()).toList())
				Files.deleteIfExists(p);
		}
	}
	private static GARC archive(MapCard card, Kind kind, Path temp) throws IOException {
		MapCard.Entry e = card.archives.get(kind.path);
		check(e != null && e.length > 0 && e.length <= 256 << 20 && e.replacement == null, "Missing or conflicting trainer archive " + kind.path);
		Path input = temp.resolve("bank");
		card.file.seek(card.blob + (long)e.offset);
		byte[] bytes = new byte[65536];
		try (OutputStream out = Files.newOutputStream(input, StandardOpenOption.CREATE_NEW)) {
			for (int left = e.length; left > 0; left -= bytes.length) {
				int n = Math.min(left, bytes.length);
				card.file.readFully(bytes, 0, n);
				out.write(bytes, 0, n);
			}
		}
		GARC garc = new GARC(input.toFile());
		check(garc.readableEntries == -1, "Incomplete trainer archive.");
		return garc;
	}
	public static TrainerActions open(Path project, MapCard card, Kind kind, int entry) throws IOException {
		Path temp = Files.createTempDirectory("mte-trainer-");
		try {
			return new TrainerActions(project, archive(card, kind, temp), kind, entry);
		} finally {
			clean(temp);
		}
	}
	private TrainerActions(Path project, GARC garc, Kind kind, int entry) throws IOException {
		dir = directory(project);
		this.kind = kind;
		this.entry = entry;
		check(entry >= 0 && entry < garc.length, "Select an existing trainer entry from 0 to " + (garc.length - 1) + ".");
		key = kind.name().toLowerCase(Locale.ROOT) + "-" + entry;
		label = kind.label + "   /   Trainer " + entry;
		original = new MotionPack(garc.getDecompressedEntry(entry), kind == Kind.BATTLE);
		count = original.count;
		rig = GfMotion.skeleton(original.data(0));
		pose = null;
	}
	/**
	 * Standalone GLB rigs use parent-local channels and the model's own bind pose.
	 */
	public TrainerActions(Path project, String target, Path model) throws IOException {
		dir = directory(project);
		check(LOCAL.matcher(target).matches(), "Choose a player or NPC model.");
		kind = null;
		entry = 0;
		original = null;
		key = target;
		label = target.equals("hero") ? "Standalone   /   Player" : "Standalone   /   NPC " + target.substring(6);
		count = slots().length;
		pose = MotionData.read(model.resolve("rest.p3a")).retime(31, 30);
		List<String> parents = Files.readAllLines(model.resolve("parents.txt"));
		check(parents.size() == pose.tracks.size() && parents.size() <= 128, "Missing GLB joint hierarchy.");
		rig = new GfMotion.Skeleton(parents.size());
		int i = 0;
		for (var track : pose.tracks.entrySet()) {
			rig.parents[i] = Integer.parseInt(parents.get(i));
			check(rig.parents[i] >= -1 && rig.parents[i] < i, "Invalid GLB joint hierarchy.");
			rig.names[i] = track.getKey();
			rig.rest[i] = track.getValue()[0];
			i++;
		}
		try (var files = Files.newDirectoryStream(model, "clip-*.p3a")) {
			for (Path p : files)
				embedded.add(p);
		}
		Collections.sort(embedded);
	}
	private String[] slots() { return key.equals("hero") ? PLAYER : NPC; }
	private Path file(int slot) { return dir.resolve(key + "-" + slot + ".p3a"); }
	public boolean assigned(int slot) { return Files.isRegularFile(file(slot), LinkOption.NOFOLLOW_LINKS); }
	public boolean used(int slot) { return slot > 0 && slot < count && (original == null || original.used(slot)); }
	public String describe(int slot, Map<String, String> labels) {
		return original == null ? slots()[slot] : labels.getOrDefault(kind.name() + "." + entry + "." + slot, "Action " + slot);
	}
	public int samples(int slot) { return original != null ? original.samples(slot) : 31; }
	public void validate(MotionData action) {
		if (!action.tracks.keySet().equals(new HashSet<>(Arrays.asList(rig.names))))
			throw new IllegalArgumentException("Joint names must match the selected rig exactly. Expected " + rig.names.length + " joints, found " + action.tracks.size() + ".");
	}
	private void checkAction(int slot, MotionData action) throws IOException {
		check(used(slot), "Choose an existing animation slot in " + label + ".");
		validate(action);
		check(action.fps == 30, "Retime the action to 30 fps before assigning.");
		check(original != null || action.frames <= 301, "Standalone actions allow up to 301 samples (10 seconds).");
	}
	public MotionData read(int slot) {
		try {
			check(used(slot), "Invalid action slot.");
			if (assigned(slot)) {
				MotionData data = MotionData.read(file(slot));
				checkAction(slot, data);
				return data;
			}
			if (original == null)
				return new MotionData(slots()[slot], 30, pose.tracks);
			return new MotionData(label + " / " + slot, 30, GfMotion.read(original.data(0), original.data(slot)).tracks);
		} catch (IOException ex) {
			throw new IllegalArgumentException(ex.getMessage(), ex);
		}
	}
	public void remove(int slot) throws IOException {
		check(used(slot) && assigned(slot), "Choose an assigned slot.");
		Files.delete(file(slot));
	}
	public void save(int slot, MotionData action) throws IOException {
		checkAction(slot, action);
		if (original != null)
			replace(original, slot, action);
		Files.createDirectories(dir);
		check(!Files.isSymbolicLink(file(slot)), "Linked action files are unsupported.");
		Path temp = Files.createTempFile(dir, ".save-", ".tmp");
		try {
			action.write(temp);
			checkAction(slot, MotionData.read(temp));
			try {
				Files.move(temp, file(slot), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
			} catch (AtomicMoveNotSupportedException ex) {
				Files.move(temp, file(slot), StandardCopyOption.REPLACE_EXISTING);
			}
		} finally {
			Files.deleteIfExists(temp);
		}
	}
	private byte[] replace(MotionPack pack, int slot, MotionData action) throws IOException {
		checkAction(slot, action);
		byte[] raw = GfMotion.replace(pack.data(0), pack.data(slot), action.tracks);
		byte[] changed = pack.insert(slot, raw);
		pack.verify(changed, slot, raw);
		MotionPack verify = new MotionPack(changed, kind == Kind.BATTLE);
		var decoded = GfMotion.read(verify.data(0), verify.data(slot));
		check(decoded.frames == action.frames, "Animation duration changed.");
		for (String joint : rig.names) {
			float[][] expected = action.tracks.get(joint), actual = decoded.tracks.get(joint);
			for (int f = 0; f < action.frames; f++)
				for (int c = 0; c < 9; c++)
					check(Math.abs(expected[f][c] - actual[f][c]) <= .0001, "Unable to verify animation for " + joint);
		}
		return changed;
	}
	static void apply(Path project, MapCard card) throws IOException {
		Path dir = directory(project);
		if (!Files.exists(dir))
			return;
		var edits = new EnumMap<Kind, Map<Integer, List<Integer>>>(Kind.class);
		try (var files = Files.newDirectoryStream(dir)) {
			for (Path f : files) {
				if (f.getFileName().toString().startsWith("."))
					continue;
				Matcher m = NATIVE.matcher(f.getFileName().toString());
				check(m.matches() && Files.isRegularFile(f, LinkOption.NOFOLLOW_LINKS), "Invalid cartridge animation file " + f.getFileName());
				Kind k = Kind.valueOf(m.group(1).toUpperCase(Locale.ROOT));
				edits.computeIfAbsent(k, x -> new TreeMap<>()).computeIfAbsent(Integer.parseInt(m.group(2)), x -> new ArrayList<>()).add(Integer.parseInt(m.group(3)));
			}
		}
		for (var group : edits.entrySet()) {
			Kind kind = group.getKey();
			Path temp = Files.createTempDirectory("mte-actions-");
			try {
				GARC input = archive(card, kind, temp);
				Path changes = Files.createDirectory(temp.resolve("edits")), output = temp.resolve("packed");
				for (var row : group.getValue().entrySet()) {
					TrainerActions bank = new TrainerActions(project, input, kind, row.getKey());
					MotionPack pack = bank.original;
					byte[] result = null;
					for (int slot : row.getValue()) {
						result = bank.replace(pack, slot, MotionData.read(bank.file(slot)));
						pack = new MotionPack(result, kind == Kind.BATTLE);
					}
					Files.write(changes.resolve(row.getKey().toString()), result);
				}
				input.prepareRepack(changes.toFile(), f -> true, null, output.toFile());
				GARC verify = new GARC(output.toFile());
				check(verify.readableEntries == -1 && verify.length == input.length, "Trainer archive size changed.");
				for (int i = 0; i < input.length; i++) {
					if (group.getValue().containsKey(i)) {
						check(Arrays.equals(verify.getDecompressedEntry(i), Files.readAllBytes(changes.resolve(Integer.toString(i)))) &&
										verify.isEntryCompressed(i) == input.isEntryCompressed(i),
								"Repacked trainer differs from the verified actions.");
					} else {
						check(Arrays.equals(input.getStoredEntry(i), verify.getStoredEntry(i)), "Unexpected change to trainer " + i);
					}
				}
				card.archives.get(kind.path).replacement = Files.readAllBytes(output);
			} finally {
				clean(temp);
			}
		}
	}
}
