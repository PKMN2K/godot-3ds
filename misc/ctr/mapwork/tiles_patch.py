# SPDX-License-Identifier: GPL-3.0-only
"""Adapt the pinned Porymap3D sources without copying the upstream tree."""


def patch(path, s):
    def sub(old, new, count=1):
        nonlocal s
        if s.count(old) != count:
            raise ValueError(f"Unexpected {path} source at {old!r}")
        s = s.replace(old, new)

    if path == "MapLayout.java":
        # Keep native brush semantics. The optional mesh identity belongs to each
        # painted cell, independently of the map's currently visible palette.
        sub(
            "public final int[][] level;",
            """public final int[][] level;
    public final BlenderTiles.Brush[][] surface;""",
        )
        sub(
            "level = new int[height][width];",
            """level = new int[height][width];
        surface = new BlenderTiles.Brush[height][width];""",
        )
        sub(
            "System.arraycopy(level[top+y]",
            """System.arraycopy(surface[top+y], left, out.surface[y], 0, out.width);
            System.arraycopy(level[top+y]""",
        )
        sub(
            "!Arrays.deepEquals(level, other.level)",
            """!Arrays.deepEquals(level, other.level)
                || !Arrays.deepEquals(surface, other.surface)""",
        )
        sub(
            "TilePalette oldTile = ground[y][x];",
            """fill(x,y,tile,elevation,null);
    }

    public void fill(int x, int y, TilePalette tile, int elevation, BlenderTiles.Brush brush) {
        BlenderTiles.Brush oldBrush = surface[y][x];
        TilePalette oldTile = ground[y][x];""",
        )
        sub("oldTile == tile)", "(oldTile == tile && oldBrush == brush))")
        sub("ground[ny][nx] != oldTile)", "(ground[ny][nx] != oldTile || surface[ny][nx] != oldBrush))")
        for coord in ("[y][x]", "[ny][nx]"):
            sub(f"else ground{coord} = tile;", f"else {{ground{coord} = tile; surface{coord} = brush;}}")
        sub(
            "private static String key(BuildingCatalog.Entry e) {",
            """private static String key(BuildingCatalog.Entry e) {
        if(e instanceof BlenderTiles.Brush b) return b.key;""",
        )
        sub(
            "out.writeUTF(ground[y][x].name());",
            """BlenderTiles.Brush b=surface[y][x];
                if(b!=null && b.movement!=ground[y][x])throw new IOException("Inconsistent custom terrain.");
                out.writeUTF(b==null ? ground[y][x].name() : b.key);""",
        )
        sub(
            "m.ground[y][x] = TilePalette.valueOf(in.readUTF());",
            """String terrain=in.readUTF();
                if(terrain.startsWith("mtb/")){
                    m.surface[y][x]=BlenderTiles.resolve(terrain,true);
                    m.ground[y][x]=m.surface[y][x].movement;
                }else m.ground[y][x] = TilePalette.valueOf(terrain);""",
        )
        sub(
            "BuildingCatalog.Entry e = entries.get(name);",
            'BuildingCatalog.Entry e = name.startsWith("mtb/") ? BlenderTiles.resolve(name,false) : entries.get(name);',
        )
    elif path == "humaninterface/LayoutCanvas.java":
        sub(
            "TilePalette terrain = TilePalette.PATH;",
            """TilePalette terrain = TilePalette.PATH;
    ctrmap.BlenderTiles.Brush surface;""",
        )
        sub(
            "terrain=layout.ground[p.y][p.x];",
            """{
                        terrain=layout.ground[p.y][p.x];
                        surface=layout.surface[p.y][p.x];
                    }""",
        )
        sub("terrain : null,elevation);", "terrain : null,elevation,surface);")
        sub(
            "layout.ground[y][x]=terrain;",
            """layout.ground[y][x]=terrain;
            layout.surface[y][x]=surface;""",
        )
        sub(
            "System.arraycopy(layout.ground[y]",
            """System.arraycopy(layout.surface[y],0,next.surface[y],0,Math.min(layout.width,width));
            System.arraycopy(layout.ground[y]""",
        )
        sub(
            "layout.ground[p.y][p.x].label",
            "(layout.surface[p.y][p.x]==null ? layout.ground[p.y][p.x].label : layout.surface[p.y][p.x].name)",
        )
        sub(
            "} else drawTile(g,layout.ground[y][x],px,py,d,x,y);",
            """} else {
                drawTile(g,layout.ground[y][x],px,py,d,x,y);
                if(layout.surface[y][x]!=null)g.drawImage(layout.surface[y][x].icon(),px,py,d,d,null);
            }""",
        )
        sub(
            "h=p.e.tilesH()*d;",
            """h=p.e.tilesH()*d;
        if(p.e instanceof ctrmap.BlenderTiles.Brush b){g.drawImage(b.icon(),x,y,w,h,null);return;}""",
        )
    elif path == "humaninterface/LayoutDesigner.java":
        sub("JList<TilePalette> tiles = new JList<>", "JList<Object> tiles = new JList<Object>")
        sub(
            "TilePalette tile=(TilePalette)value;",
            """if(value instanceof ctrmap.BlenderTiles.Brush b){
                    cell.setText(b.name);
                    cell.setToolTipText(b.toString());
                    cell.setIcon(new ImageIcon(b.icon().getScaledInstance(25,25,java.awt.Image.SCALE_SMOOTH)));
                    return cell;
                }
                cell.setToolTipText(null);
                TilePalette tile=(TilePalette)value;""",
        )
        sub(
            "if (tiles.getSelectedValue()!=null) canvas.terrain=tiles.getSelectedValue();",
            """Object value=tiles.getSelectedValue();
            if(value instanceof ctrmap.BlenderTiles.Brush b){canvas.terrain=b.movement;canvas.surface=b;}
            else if(value instanceof TilePalette t){canvas.terrain=t;canvas.surface=null;}""",
        )
        sub(
            "tiles.setSelectedValue(canvas.terrain,true);",
            "tiles.setSelectedValue(canvas.surface==null?canvas.terrain:canvas.surface,true);",
            2,
        )
        sub("tiles.setListData(sets.terrain());", "tiles.setListData(sets.combined());")
        sub(
            "for (BuildingCatalog.Entry e:BuildingCatalog.entries())",
            """for (var b:sets.custom())
            if (b.movement==null && b.toString().toLowerCase(Locale.ROOT).contains(q)) catalog.addElement(b);
        for (BuildingCatalog.Entry e:BuildingCatalog.entries())""",
        )
        sub(
            "toggles.add(guides);",
            """if (!patch && System.getProperty("mte.layouts") != null)
            toggles.add(button("Blender / OBJ…", () -> sets.importDialog(this,this::applySet)));
        toggles.add(guides);""",
        )
        sub(
            ".updateMap(canvas.layout.ground,canvas.layout.level,canvas.layout.objects);",
            ".updateMap(canvas.layout);",
            2,
        )
        sub(
            'objects.setName("layoutObjects");',
            """objects.setName("layoutObjects");
        objects.setCellRenderer(new DefaultListCellRenderer(){
            public Component getListCellRendererComponent(JList<?> list,Object value,int i,boolean selected,boolean focused){
                super.getListCellRendererComponent(list,value,i,selected,focused);
                if(value instanceof ctrmap.BlenderTiles.Brush b){
                    setText(b.name);setToolTipText(b.toString());
                    setIcon(new ImageIcon(b.icon().getScaledInstance(24,24,java.awt.Image.SCALE_SMOOTH)));
                }else setToolTipText(null);
                return this;
            }
        });""",
        )
    elif path == "humaninterface/LayoutPreview.java":
        sub(
            "private TilePalette[][] grid;",
            """private TilePalette[][] grid;
    private ctrmap.BlenderTiles.Brush[][] surface;
    public void updateMap(ctrmap.MapLayout map){
        updateMap(map.ground,map.level,map.objects);
        surface=map.surface;
    }""",
        )
        sub("this.grid = grid;", "surface=null;this.grid = grid;")
        sub(
            "if (t.descent != TilePalette.FLAT",
            """if(surface!=null && surface[y][x]!=null){
                surface[y][x].sketch(g,turn,cx,near,PITCH,RISE);
                return;
            }
            if (t.descent != TilePalette.FLAT""",
        )
        sub(
            "String kind = p.e.kind;",
            """if(p.e instanceof ctrmap.BlenderTiles.Brush b){
                b.sketch(g,turn,x,y,PITCH,RISE);return;
            }
            String kind = p.e.kind;""",
        )
    elif path == "MapPainter.java":
        for name in ("whole", "p"):
            token = f"MapPrefab {name} = BuildingCatalog.prefab(Workspace.session(), pl.e);"
            sub(token, "if(pl.e instanceof BlenderTiles.Brush) continue;\n\t\t\t" + token)
        sub("texNeeds, note, null, 0, 0);", "texNeeds, note, null, 0, 0, null);")
        sub("design.multi() ? design : null, cx, cy);", "design.multi() ? design : null, cx, cy, part);")
        sub(
            "StringBuilder note, MapLayout canvas, int cx, int cy) {",
            "StringBuilder note, MapLayout canvas, int cx, int cy, MapLayout part) {",
        )
        sub(
            "built.tallGrass = LayoutGrass.build(",
            """if(part!=null) BlenderNative.paint(built,part,texNeeds,note);
        built.tallGrass = LayoutGrass.build(""",
        )
        sub(
            "/** One design, one edit transaction, one final pack. */",
            """public static String compileLayout(LoadedZone loaded, int zone, int region, MapLayout design, Host host) throws Exception {
        if(design.multi())throw new IllegalArgumentException("Choose a single region.");
        return apply(loaded,zone,design.ground,design.level,PaintedHeights.noRamps(),TerrainLighting.daytime(),
                false,design.objects,null,host,region,null,design,null);
    }

    /** One design, one edit transaction, one final pack. */""",
        )
        sub(
            "bc = buildLayout(donor, grid, height, placed, texNeeds, note);",
            "bc = design==null ? buildLayout(donor, grid, height, placed, texNeeds, note) : buildCell(donor, design, 0, 0, texNeeds, note);",
        )
        sub(
            "if (en.getKey() == zoneArea) {",
            """if(en.getKey()==BlenderNative.SLOT){
                    var kit=BlenderNative.carry(area.file(11),area.file(1),en.getValue());
                    if(kit.pack!=null)area.stage(kit.subfile,kit.pack);
                    continue;
                }
                if (en.getKey() == zoneArea) {""",
        )
    elif path == "humaninterface/LayoutTarget.java":
        sub(
            "MapPainter.buildLayout(gr.getFile(1),design.ground,design.level,design.objects,imports)",
            "MapPainter.buildCell(gr.getFile(1),design,0,0,imports)",
        )
        sub(
            "for (int id:imports.keySet()) {",
            """for (int id:imports.keySet()) {
                if(id==ctrmap.BlenderNative.SLOT){
                    textures.addAll(new BCHFile(ctrmap.BlenderNative.pack(imports.get(id))).textures);
                    continue;
                }""",
        )
    elif path == "humaninterface/PaintForm.java":
        sub("region, design.ground, design.level, design.objects, prompts", "region, design, prompts")
    return s
