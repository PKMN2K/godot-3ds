// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.humaninterface;

import ctrmap.formats.h3d.BuildingCatalog;
import ctrmap.formats.tilemap.TilePalette;
import java.nio.file.*;
import java.util.*;

/** A reusable palette should affect its own zone only. */
public final class TilesetTest {
    public static void main(String[] args) throws Exception {
        Path dir=Files.createTempDirectory("tileset");
        Path file=dir.resolve("zone-536.p3t");
        try {
            System.setProperty("mte.layouts",dir.toString());
            var keys=new LinkedHashSet<>(List.of("terrain GRASS","terrain PATH","terrain WATER",
                "object 5 5 27 Roadside tree"));
            MapTilesets.write(file,keys);
            var palette=new MapTilesets();
            palette.attach(null,536);
            var objects=BuildingCatalog.entries().stream().filter(e->!e.auto && palette.includes(e)).toList();
            if(!MapTilesets.read(file).equals(keys) || palette.terrain().length!=3 ||
                objects.size()!=1 || !objects.get(0).name.equals("Roadside tree"))throw new AssertionError();
            try {
                MapTilesets.write(file,Set.of("not a brush"));
                throw new AssertionError("Empty brush set accepted");
            } catch(java.io.IOException expected) {
                if(!keys.equals(MapTilesets.read(file)))throw new AssertionError("Original was lost");
            }
            palette.attach(null,6);
            if(palette.terrain().length!=TilePalette.brushes().length)throw new AssertionError();
            System.out.println("Per-zone palette, persistence, invalid selection and fallback passed.");
        } finally {
            Files.deleteIfExists(file);
            Files.deleteIfExists(dir);
        }
    }
}
