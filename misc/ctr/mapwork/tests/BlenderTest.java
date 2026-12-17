// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.humaninterface;

import ctrmap.*;
import ctrmap.BlenderTiles.Brush;
import ctrmap.formats.tilemap.TilePalette;
import ctrmap.formats.h3d.*;
import ctrmap.formats.containers.*;
import ctrmap.formats.zone.Zone;
import java.awt.event.MouseEvent;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import java.util.*;
import javax.imageio.ImageIO;
import static ctrmap.gamedef.ArchiveType.*;
import static ctrmap.formats.tilemap.TilePalette.*;

/** Headless editor round-trip. Optional Cedar Run integration with a disposable project. */
public final class BlenderTest {
    static void check(boolean ok,String what){if(!ok)throw new AssertionError(what);}
    static void event(LayoutCanvas c,int x,int y,int id,int button){
        int dx=(c.getWidth()-c.unit()*c.layout.width+c.unit())/2;
        int dy=(c.getHeight()-c.unit()*c.layout.height+c.unit())/2;
        c.dispatchEvent(new MouseEvent(c,id,0,0,x*c.unit()+dx,y*c.unit()+dy,1,false,button));
    }
    static void click(LayoutCanvas c,int x,int y,int endX,int endY){
        event(c,x,y,MouseEvent.MOUSE_PRESSED,1);
        event(c,endX,endY,MouseEvent.MOUSE_RELEASED,1);
    }
    static void rect(LayoutCanvas c,Brush b,int x,int y,int right,int bottom){
        c.layer=LayoutCanvas.Layer.TERRAIN;c.tool=LayoutCanvas.Tool.RECTANGLE;
        c.terrain=b.movement;c.surface=b;
        click(c,x,y,right,bottom);
        check(c.layout.surface[bottom][right]==b,"Paint "+b.name);
    }
    static void prop(LayoutCanvas c,Brush b,int x,int y){
        c.layer=LayoutCanvas.Layer.OBJECT;c.object=b;
        click(c,x,y,x,y);
        check(c.layout.at(x,y)!=null && c.layout.at(x,y).e==b,"Place "+b.name);
    }
    static LayoutCanvas canvas(MapLayout map){
        var c=new LayoutCanvas(map,()->{},()->{},s->{});
        c.setSize(map.width*24+16,map.height*24+16);
        return c;
    }
    static void test(Map<String,Brush> kit,Path folder)throws Exception{
        var c=canvas(new MapLayout());
        var meadow=kit.get("Daisy Meadow");
        var pine=kit.get("Citrus Pine Tree");
        var road=kit.get("Honeybrick Path");
        check(kit.size()==8 && meadow.movement==GRASS && road.movement==PATH,"Terrain");
        check(pine.tilesW()==2 && pine.tilesH()==2 && pine.solid && !kit.get("Pink Flower").solid,"Footprints");
        for(var b:kit.values())check(b.icon().getWidth()==64,"Thumbnail");
        rect(c,meadow,2,2,6,6);
        c.history(true);check(c.layout.surface[2][2]==null,"Undo");c.history(false);
        c.surface=null;
        event(c,2,2,MouseEvent.MOUSE_PRESSED,3);
        check(c.surface==meadow,"Sample");
        c.tool=LayoutCanvas.Tool.FILL;
        c.terrain=PATH;c.surface=road;
        click(c,4,4,4,4);
        check(c.layout.surface[6][6]==road && c.layout.surface[7][7]==null,"Fill respects brush identity");
        c.resizeLayout(80,40);
        check(c.layout.surface[5][5]==road,"Resize");
        prop(c,pine,8,4);
        check(c.layout.placementProblem(new MapPainter.Placed(pine,39,4))!=null,"Reject split footprint");
        check(c.layout.placementProblem(new MapPainter.Placed(pine,9,4))!=null,"Reject overlap");
        var palette=Files.createTempFile(folder,"palette-",".p3t");
        try{
            var selected=Set.of("blender "+meadow.tiles.id,meadow.key,pine.key);
            MapTilesets.write(palette,selected);
            check(MapTilesets.read(palette).equals(selected),"Entirely custom palette");
        }finally{Files.deleteIfExists(palette);}
        var out=Files.createTempFile(folder,"roundtrip-",".p3l");
        try{
            c.layout.write(out);
            check(c.layout.same(MapLayout.read(out)),"Reload design");
        }finally{Files.deleteIfExists(out);}
    }
    static void sample(Map<String,Brush> kit,Path folder,Path png)throws Exception{
        var map=MapLayout.read(folder.resolve("Cedar.p3l"));
        map.objects.removeIf(p->p.tx>=35 && p.tx<=51 && p.ty>=30 && p.ty<=45);
        var c=canvas(map);
        for(int y=32;y<=49;y++)for(int x=26;x<=52;x++){
            String name=switch(map.ground[y][x]){
                case GRASS -> (x>=35 && x<52 && y<46)?"Daisy Meadow":null;
                case WATER -> "Azure Water";
                case WALKWAY -> "Cedar Boardwalk";
                case PATH -> "Honeybrick Path";
                default -> null;
            };
            if(name!=null)rect(c,kit.get(name),x,y,x,y);
        }
        rect(c,kit.get("Honeybrick Path"),40,39,42,39);
        prop(c,kit.get("Hilltop Windmill"),40,37);
        for(int[] p:new int[][]{{36,38},{37,35},{37,40},{44,40},{44,37},{46,34},{48,37},{44,44},{36,44}})
            prop(c,kit.get("Citrus Pine Tree"),p[0],p[1]);
        for(int[] p:new int[][]{{42,40},{40,43},{43,43},{36,42}})
            prop(c,kit.get("Lantern Post"),p[0],p[1]);
        for(int[] p:new int[][]{{39,40},{43,41},{38,42},{44,42},{43,39},{39,38},{45,43},{39,44},{43,44}})
            prop(c,kit.get("Pink Flower"),p[0],p[1]);
        check(c.layout.cell(1,1).surface[1][1]==kit.get("Honeybrick Path"),"Cell origin");
        check(map.at(39,41)==null && map.at(41,41)==null && map.ground[40][41]==DOOR,"Event access");
        var file=folder.resolve("Millbrook.p3l");
        map.write(file);
        check(map.same(MapLayout.read(file)),"Design");
        var sketch=new LayoutPreview();
        sketch.setSize(800,540);sketch.updateMap(map);
        for(int i=0;i<4;i++){
            var page=new BufferedImage(800,540,BufferedImage.TYPE_INT_RGB);
            var graphics=page.createGraphics();sketch.paint(graphics);graphics.dispose();
            check(page.getRGB(400,270)!=page.getRGB(0,0),"Sketch rotation");
            sketch.rotate(1);
        }
        var image=new BufferedImage(c.getWidth(),c.getHeight(),BufferedImage.TYPE_INT_RGB);
        c.showRegions=false;
        var g=image.createGraphics();c.paint(g);g.dispose();
        ImageIO.write(image.getSubimage(8+24*24,8+24*29,30*24,24*24),"png",png.toFile());
        System.out.println("Painted and reloaded Millbrook.");
    }
    static void verify(Path project,BlenderTiles set)throws Exception{
        Path root=project.resolve("MapWork");
        var ws=WorkspaceSession.open(root.resolve("Workspace").toFile(),root.resolve("RomFS").toFile());
        ws.prepareDirectories();Workspace.install(ws);
        var loaded=new LoadedZone();
        var zone=new Zone(new ZO(ws.getWorkspaceFile(ZONE_DATA,536),ws),ws.game());
        loaded.open(536,zone);
        var grid=LayoutGrid.of(loaded);
        check(zone.entities.npcs.get(0).xTile==39 && zone.entities.warps.get(0).targetZone==6,"NPC and warp");
        var map=MapLayout.read(project.resolve("layouts/Millbrook.p3l"));
        String texture="mt"+set.id.substring(0,9);
        int stamps=0,solid=0;
        for(int cell=0;cell<4;cell++){
            int cx=cell%2,cy=cell/2;
            var part=map.cell(cx,cy);
            byte[] data=ws.getArchive(FIELD_DATA).getDecompressedEntry(grid.id(cx,cy));
            byte[] movement=ContainerBytes.subfile(data,0),model=ContainerBytes.subfile(data,1);
            check(BchModelVerifier.verify(model).isEmpty(),"BCH model");
            var m=new BchMapModel(model);
            int mesh=m.meshWithMaterial("MTE_"+set.id.substring(0,14));
            check(mesh>=0 && m.getMaterialTextureNames(m.getMeshMaterialIndex(mesh)).contains(texture),"Material");
            int triangles=0;
            for(int j=0;j<1600;j++){
                int x=j%40,y=j/40;
                var brush=part.surface[y][x];
                if(brush!=null){triangles+=brush.faces.length;stamps++;}
                TilePalette t=part.ground[y][x];
                var p=part.at(x,y);
                if(p!=null){
                    if(!(p.e instanceof Brush b))continue;
                    if(x==p.tx && y==p.ty){triangles+=b.faces.length;stamps++;}
                    if(b.solid){t=ROCK;solid++;}
                }
                for(int i=0;i<4;i++)check((movement[4+j*4+i]&255)==t.tuple[i],"Movement "+cx+","+cy+" at "+x+","+y);
            }
            check(m.getTriangles(mesh).length==3*triangles,"Mesh triangles");
        }
        byte[] area=ws.getArchive(AREA_DATA).getDecompressedEntry(AreaForker.currentArea(536));
        var world=ContainerBytes.subfile(area,11);
        var props=ContainerBytes.subfile(area,1);
        check(BchTexturePack.missingIn(world,props,List.of(texture)).isEmpty(),"Texture missing");
        byte[] atlas=BchTexturePack.parse(BchTexturePack.isTexturePack(world)?world:props).stream()
                .filter(e->e.name.equals(texture)).findFirst().orElseThrow().data;
        // Decode every PICA texel independently. Row zero of this pack is the top of the picture.
        check(atlas.length==set.rgba.length,"Atlas dimensions");
        int edge=set.edge;
        for(int q=0;q<atlas.length/4;q++){
            int x=(q/64%(edge/8))*8,y=(q/64/(edge/8))*8;
            for(int bit=0;bit<3;bit++){
                x+=((q>>(2*bit))&1)<<bit;
                y+=((q>>(2*bit+1))&1)<<bit;
            }
            for(int channel=0;channel<4;channel++)
                check(atlas[4*q+3-channel]==set.rgba[4*((edge-1-y)*edge+x)+channel],"Texture orientation");
        }
        check(solid==49,"Blocked tile count");
        System.out.println("4 native regions verified. "+stamps+" imported placements, "+solid+" solid tiles. NPC and warp intact.");
    }
    public static void main(String[] args)throws Exception{
        Path root=Path.of(args[0]),folder=Files.createDirectories(root.resolve("layouts"));
        System.setProperty("mte.layouts",folder.toString());
        if(args[1].equals("import"))MapTilesets.importKit(536,Path.of(args[2]),BlenderTiles.executable());
        var sets=new MapTilesets();sets.attach(null,536);
        var kit=new LinkedHashMap<String,Brush>();
        for(var b:sets.custom())kit.putIfAbsent(b.name,b);
        if(args[1].equals("verify"))verify(root,kit.values().iterator().next().tiles);
        else {
            test(kit,folder);
            if(args[1].equals("sample"))sample(kit,folder,Path.of(args[2]));
            System.out.println("Passed palette, canvas, undo, sampling, flood fill, resize and persistence tests.");
        }
    }
}
