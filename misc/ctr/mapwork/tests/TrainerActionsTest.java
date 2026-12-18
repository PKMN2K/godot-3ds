// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.setup.MapChanges.check;

import java.nio.file.*;
import java.util.*;

import ctrmap.formats.animation.*;
import ctrmap.formats.animation.AnimationBank.Kind;

/**
 * Run against a private Rev 2 fixture. Only the new scratch directory is written.
 */
public final class TrainerActionsTest {
	public static void main(String[] args) throws Exception {
		Path project = Path.of(args[1]);
		boolean verify = args.length == 3;
		if (!verify)
			Files.createDirectory(project);
		try (MapCard card = new MapCard(Path.of(args[0]), false)) {
			for (Kind kind : Kind.values()) {
				TrainerActions bank = TrainerActions.open(project, card, kind, kind.example);
				int[] slots = kind == Kind.FIELD ? new int[] { 3, 1 } : new int[] { 7 };
				for (int id : slots) {
					MotionData action = bank.read(id);
					System.out.println(bank.label + ", slot " + id + ", " + action.frames + " samples, " + bank.rig.names.length + " joints.");
					int center = action.frames / 2;
					String joint = "Waist";
					if (verify) {
						MotionData expected = MotionData.read(Path.of(args[2], "animations/mte/" + kind.name().toLowerCase(Locale.ROOT) + "-" + kind.example + "-" + id + ".p3a"));
						check(action.frames == expected.frames, "Wrong duration");
						for (String name : bank.rig.names)
							for (int i = 0; i < action.frames; i++)
								for (int j = 0; j < 9; j++)
									check(Math.abs(expected.tracks.get(name)[i][j] - action.tracks.get(name)[i][j]) < .0001, "Changed sample " + name);
						continue;
					}
					PoseKeys keys = new PoseKeys(action);
					keys.put(joint, center, new float[] { 0, 0, 14, 0, 0, 0 });
					MotionData result = keys.bake();
					bank.save(id, result);
					check(bank.assigned(id) && bank.read(id).tracks.get(joint)[center][5] != action.tracks.get(joint)[center][5], "Missing action edit.");
					bank.remove(id);
					check(!bank.assigned(id) && bank.read(id).tracks.get(joint)[center][5] == action.tracks.get(joint)[center][5], "Default restore.");
					bank.save(id, result);
					try {
						bank.save(id, result.retime(31, 24));
						throw new AssertionError("Invalid rate accepted.");
					} catch (java.io.IOException expected) {
						check(bank.read(id).frames == action.frames, "Damaged existing assignment.");
					}
				}
			}
			if (!verify)
				TrainerActions.apply(project, card);
		}
		System.out.println(verify ? "Rebuilt card verified." : "Both motion banks repacked.");
	}
}
