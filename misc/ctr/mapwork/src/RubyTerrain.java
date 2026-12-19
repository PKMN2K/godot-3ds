// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;

import static ctrmap.setup.MapChanges.check;

import java.io.*;
import java.nio.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.util.Arrays;

import ctrmap.formats.containers.ContainerBytes;
import ctrmap.formats.garc.GARC;
import ctrmap.formats.h3d.BchMapModel;
import ctrmap.formats.h3d.BchTexturePack;
import ctrmap.formats.h3d.PICACommandReader.TextureFormat;
import ctrmap.formats.h3d.texturing.TextureCodec;
import ctrmap.gamedef.ArchiveType;

/**
 * Read-only Omega Ruby Rev 2 field materials for private standalone tests.
 */
final class RubyTerrain {
	private record ObjectMesh(int field, int part, int mesh, int triangles, int first, int count) {}
	private record Brush(String code, int role, int area, int pack, String material, int width, int height, ObjectMesh object) {}

	// AD holds the shared textures. Each GR selection is a complete prop or
	// a single repeat from a combined mesh. Omit baked floor shadows.
	private static final Brush TRUNK = new Brush("t", 0, 8, 1, "chip_wood_a", 128, 64, new ObjectMesh(162, 1, 10, 12, 0, 12));
	private static final Brush[] BRUSHES = {
		new Brush("g", 1, 4, 11, "chip_kusa", 128, 128, null),
		new Brush("p", 2, 4, 11, "chip_soil_a", 128, 128, null),
		new Brush("s", 4, 4, 11, "sand", 64, 64, null),
		new Brush("c", 2, 12, 11, "chip_isi_kaina", 128, 128, null),
		new Brush("w", 5, 8, 11, "chip_sea_a", 128, 128, null),
		new Brush("b", 6, 22, 11, "c105_hashi01", 128, 128, null),
		new Brush("t", 0, 8, 1, "chip_wood_b", 256, 512, new ObjectMesh(162, 1, 3, 100, 0, 96)),
		new Brush("r", 0, 10, 11, "chip_iwa", 128, 128, new ObjectMesh(22, 1, 21, 116, 0, 116)),
		new Brush("f", 0, 21, 11, "c103_saku", 32, 32, new ObjectMesh(153, 1, 25, 636, 136, 2)),
		new Brush("x", 0, 9, 11, "chip_flower_b", 128, 64, new ObjectMesh(7, 1, 1, 16, 0, 4)),
		new Brush("h", 0, 8, 11, "enc_grass", 128, 128, new ObjectMesh(1, 5, 0, 476, 0, 8))
	};

	private static GARC archive(MapCard card, ArchiveType type, int count, Path file) throws IOException {
		Files.write(file, card.read(type));
		GARC g = new GARC(file.toFile());
		check(g.length == count && g.readableEntries == -1, "Expected a complete Omega Ruby Rev 2 " + type);
		return g;
	}

	static void run(MapCard card, Path output) throws Exception {
		Files.createDirectory(output);
		Path area = output.resolve("areas.tmp"), field = output.resolve("fields.tmp");
		try {
			GARC textures = archive(card, ArchiveType.AREA_DATA, 229, area);
			GARC models = archive(card, ArchiveType.FIELD_DATA, 857, field);
			for (Brush b : BRUSHES)
				write(output.resolve(b.code + ".mtetiles"), textures, models, b);
		} finally {
			Files.deleteIfExists(area);
			Files.deleteIfExists(field);
		}
	}

	private static byte[] pixels(GARC textures, Brush b) throws IOException {
		byte[] pack = ContainerBytes.subfile(textures.getDecompressedEntry(b.area), b.pack);
		check(BchTexturePack.isTexturePack(pack), "Missing area texture pack.");
		for (var t : BchTexturePack.parse(pack)) {
			if (!b.material.equals(t.name))
				continue;
			check(t.getWidth() == b.width && t.getHeight() == b.height, "Unexpected dimensions for " + b.material);
			byte[] rgba = TextureCodec.decode(t.data, b.width, b.height, TextureFormat.values()[t.format]);
			check(rgba.length == 4 * b.width * b.height, "Bad texture data for " + b.material);
			return rgba;
		}
		throw new IOException("Missing field texture " + b.material);
	}

	// Retain the native UV orientation. Use the plank strip of the bridge atlas.
	private static float[][] floor(boolean bridge) {
		float u = bridge ? 54f / 128 : 0, v = bridge ? 12f / 128 : 0;
		float end = bridge ? 114f / 128 : 1;
		float[] a = { 0, 0, 0, u, end }, b = { 1, 0, 0, 1, end }, c = { 1, 0, 1, 1, v }, d = { 0, 0, 1, u, v };
		return new float[][] { a, b, c, a, c, d };
	}

	private static float[][] prop(GARC models, Brush b, int edge) throws IOException {
		ObjectMesh m = b.object;
		var model = new BchMapModel(ContainerBytes.subfile(models.getDecompressedEntry(m.field), m.part));
		check(m.mesh < model.meshCount && model.getMaterialTextureNames(model.getMeshMaterialIndex(m.mesh)).contains(b.material),
				"Unexpected field model for " + b.material);
		var geo = model.geometry().get(m.mesh);
		var uv = model.findAttr(m.mesh, 4);
		float[][] positions = model.getVertexPositions(m.mesh);
		int[] indices = model.getTriangles(m.mesh);
		check(uv != null && uv.type == 3 && positions != null && indices != null && indices.length == 3 * m.triangles,
				"Unexpected mesh layout for " + b.material);
		ByteBuffer data = ByteBuffer.wrap(model.raw).order(ByteOrder.LITTLE_ENDIAN);
		float[][] rows = new float[3 * m.count][5];
		for (int i = 0; i < rows.length; i++) {
			int id = indices[m.first * 3 + i];
			int offset = geo.vtxAbs + geo.stride * id + uv.offset;
			float[] p = rows[i];
			for (int axis = 0; axis < 3; axis++) {
				p[axis] = positions[id][axis];
			}
			p[3] = data.getFloat(offset);
			p[4] = data.getFloat(offset + 4);
		}
		// A static brush needs the intended frame of the field atlas.
		// Preserve mirror addressing on the boulder, tree cap and bark.
		for (int i = 0; i < rows.length; i += 3) {
			float repeat = (float)Math.floor(Math.min(rows[i][3], Math.min(rows[i + 1][3], rows[i + 2][3])) + .00001);
			for (int j = i; j < i + 3; j++) {
				float[] p = rows[j];
				float u = p[3], v = p[4];
				switch (b.material) {
					case "chip_wood_b" -> u = v < .5f ? 2 - u : u - repeat;
					case "chip_wood_a", "chip_iwa" -> u = Math.abs(u);
					case "enc_grass" -> u -= .75f; // Green blade frame at the upper left.
					case "chip_flower_b" -> {
						if (i >= 6)
							v += .5f;
					} // Blooms above the leaves.
				}
				p[3] = (u * b.width + (b == TRUNK ? 320 : 0)) / edge;
				p[4] = (v * b.height + (b == TRUNK ? 256 : 0)) / edge;
			}
		}
		return rows;
	}

	// Normalize all component meshes together to preserve their shared origin.
	private static void normalize(float[][] rows) throws IOException {
		float[] min = new float[3], max = new float[3];
		Arrays.fill(min, Float.POSITIVE_INFINITY);
		Arrays.fill(max, Float.NEGATIVE_INFINITY);
		for (float[] p : rows) {
			for (int axis = 0; axis < 3; axis++) {
				min[axis] = Math.min(min[axis], p[axis]);
				max[axis] = Math.max(max[axis], p[axis]);
			}
		}
		float width = max[0] - min[0], depth = max[2] - min[2], span = Math.max(width, depth);
		check(span > 0, "Empty terrain mesh.");
		for (float[] p : rows) {
			p[0] = (p[0] - min[0] + (span - width) / 2) / span;
			p[1] = (p[1] - min[1]) / span;
			p[2] = (p[2] - min[2] + (span - depth) / 2) / span;
			for (int i = 0; i < p.length; i++)
				check(Float.isFinite(p[i]) && p[i] >= -.0001f && p[i] <= (i == 1 ? 24 : 1) + .0001f, "Unsupported terrain coordinates.");
		}
	}

	private static void write(Path dest, GARC textures, GARC models, Brush b) throws Exception {
		int edge = Math.max(64, Math.max(b.width, b.height));
		byte[] rgba = pixels(textures, b);
		float[][] rows = b.object == null ? floor(b.code.equals("b")) : prop(models, b, edge);
		byte[] atlas = new byte[edge * edge * 4];
		for (int y = 0; y < edge; y++)
			for (int x = 0; x < edge; x += b.width)
				System.arraycopy(rgba, 4 * (y % b.height) * b.width, atlas, 4 * (y * edge + x), 4 * b.width);
		if (b.code.equals("t")) {
			// U wraps across the two copies of the foliage. The middle of
			// the right half is unused by either the cap or skirt.
			byte[] bark = pixels(textures, TRUNK);
			for (int y = 0; y < TRUNK.height; y++)
				System.arraycopy(bark, y * TRUNK.width * 4, atlas, 4 * ((256 + y) * edge + 320), 4 * TRUNK.width);
			float[][] trunk = prop(models, TRUNK, edge);
			int size = rows.length;
			rows = Arrays.copyOf(rows, size + trunk.length);
			System.arraycopy(trunk, 0, rows, size, trunk.length);
		}
		if (b.object != null)
			normalize(rows);
		var bytes = new ByteArrayOutputStream();
		var out = new DataOutputStream(bytes);
		out.writeBytes("MTB1");
		out.writeShort(edge);
		out.writeShort(1);
		out.write(atlas);
		out.writeUTF("Ruby " + b.material);
		out.writeByte(b.role);
		out.writeByte(1);
		out.writeByte(1);
		out.writeByte("trf".contains(b.code) ? 1 : 0);
		out.writeShort(rows.length / 3);
		for (int i = 0; i < rows.length; i++) {
			for (float f : rows[i])
				out.writeFloat(f);
			if (i % 3 == 2)
				out.writeFloat(1);
		}
		out.write(MessageDigest.getInstance("SHA-256").digest(bytes.toByteArray()));
		Files.write(dest, bytes.toByteArray(), StandardOpenOption.CREATE_NEW);
	}
}
