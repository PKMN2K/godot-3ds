// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.setup.MapChanges.check;

import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.util.*;

import javax.imageio.ImageIO;

import ctrmap.formats.animation.*;
import ctrmap.humaninterface.TrainerPreview;

/**
 * Headless test of the same bank used by the project window.
 * Pass the Godot rig workspace, a fresh output folder and optionally Blender and its matching source.
 */
public final class StandaloneMotionTest {
	public static void main(String[] args) throws Exception {
		Path model = Path.of(args[0]), project = Files.createDirectory(Path.of(args[1]));
		TrainerActions bank = new TrainerActions(project, "hero", model);
		MotionData rest = bank.read(1);
		check(bank.used(15) && !bank.used(16) && bank.describe(15, Map.of()).equals("Sneak"), "Standalone player slots");
		for (int slot = 12; slot <= 14; slot++) {
			check(bank.describe(slot, Map.of()).startsWith("Surf "), "Fishing on Surf");
			bank.save(slot, rest);
			check(bank.assigned(slot) && bank.read(slot).frames == rest.frames, "Store a Surf clip");
			bank.remove(slot);
		}
		TrainerActions npc = new TrainerActions(project, "actor-trainer", model);
		check(npc.used(3) && !npc.used(4) && !npc.used(12), "NPC slots stay separate");
		PoseKeys edit = new PoseKeys(rest);
		edit.put(bank.rig.names[0], 15, new float[] { 0, 0, 10, 0, 0, 0 });
		bank.save(1, edit.bake());
		check(bank.assigned(1) && bank.read(1).frames == 31, "Store slot");
		bank.remove(1);
		check(!bank.assigned(1), "Clear slot");
		if (args.length == 4) {
			System.setProperty("mte.glbRig", "true");
			Path app = Path.of(args[2]), source = Path.of(args[3]);
			var actions = BlenderBridge.list(app, source);
			check(!actions.isEmpty(), "No actions");
			for (var item : actions) {
				MotionData clip = BlenderBridge.bake(app, source, item, false);
				bank.validate(clip);
				bank.save(4, clip);
				System.out.println("Imported " + clip.name + " with " + clip.frames + " samples.");
				TrainerPreview viewport = new TrainerPreview();
				viewport.setSize(540, 450);
				viewport.showPose(bank.rig, clip, clip.frames / 2, bank.rig.names[0]);
				BufferedImage image = new BufferedImage(540, 450, BufferedImage.TYPE_INT_RGB);
				var g = image.createGraphics();
				viewport.paint(g);
				g.dispose();
				ImageIO.write(image, "png", project.resolve("preview.png").toFile());
			}
		}
		System.out.println("Standalone studio tests passed.");
	}
}
