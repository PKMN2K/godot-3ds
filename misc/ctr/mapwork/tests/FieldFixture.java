// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.setup;
import ctrmap.*;
import ctrmap.formats.containers.*;
import ctrmap.formats.h3d.*;
import ctrmap.formats.tilemap.*;
import ctrmap.formats.zone.*;
import ctrmap.formats.scripts.*;
import ctrmap.formats.text.GFMessageFile;
import ctrmap.humaninterface.MapEventOps;
import java.nio.file.*;
import java.util.*;
import static ctrmap.gamedef.ArchiveType.*;
import static ctrmap.formats.tilemap.TilePalette.*;

/** Private integration fixture. Only run with a disposable project after adding 536 from 6. */
public class FieldFixture {
    static void check(boolean ok) {if(!ok)throw new AssertionError();}
    private static void place(MapLayout layout,String name,int[][] tiles){
        var e=BuildingCatalog.entries().stream().filter(b->b.name.equals(name)).findFirst().orElseThrow();
        for(int[] tile:tiles)layout.objects.add(new MapPainter.Placed(e,tile[0],tile[1],!name.endsWith("house")));
    }
    public static void main(String[] args) throws Exception {
        Path root=Path.of(args[0]);
        WorkspaceSession ws=WorkspaceSession.open(root.resolve("Workspace").toFile(),root.resolve("RomFS").toFile());
        ws.prepareDirectories(); Workspace.install(ws);
        LoadedZone loaded=new LoadedZone();
        Zone z=new Zone(new ZO(ws.getWorkspaceFile(ZONE_DATA,536),ws),ws.game());
        loaded.open(536,z);
        LayoutGrid g=LayoutGrid.of(loaded);
        check(g.width==80 && g.height==80 && g.problem==null);
        check(z.entities.warps.get(0).targetZone==6);
        Zone town=new Zone(new ZO(ws.getWorkspaceFile(ZONE_DATA,6),ws),ws.game());
        check(town.entities.warps.stream().anyMatch(w->w.targetZone==536));
        Path path=root.getParent().resolve("layouts/Cedar.p3l");
        if(args[1].equals("create") || args[1].equals("redesign")){
            MapLayout map=new MapLayout(80,80);
            for(int y=0;y<80;y++)for(int x=0;x<80;x++){
                int stream=31+(int)Math.round(2*Math.cos((y-42)*0.22));
                int bank=Math.abs(x-stream);
                if(bank<3)map.ground[y][x]=WATER;
                if(bank==3 && y%11<7)map.ground[y][x]=SAND;
                if(x>=35 && x<=51 && y>=28 && y<=45)map.level[y][x]=1;
                if((x>=46&&x<51&&y>=39&&y<=43)||(x>=36&&x<=38&&y>=43&&y<=44)||
                   (x>=21&&x<27&&y>44&&y<51))map.ground[y][x]=TALL_GRASS;
                if((x>=40&&x<=42&&y>=39&&y<=43)||(x>=41&&x<=42&&y>=44&&y<=60)||
                   (x>=13&&x<59&&y>=47&&y<=48)||(x>=19&&x<=27&&y>=38&&y<=39))
                    map.ground[y][x]=bank<=3?WALKWAY:PATH;
                if((x==41||x==42)&&y==45)map.ground[y][x]=STAIRS_Z;
            }
            map.ground[40][41]=DOOR;
            place(map,"Roadside tree",new int[][]{{6,8},{55,18},{19,57},{69,65},{37,35},{36,38},{36,40},
                {44,40},{47,36},{49,33},{43,44},{27,43},{22,41},{16,44},{41,29},{37,31},{40,51}});
            place(map,"Oldale-style house",new int[][]{{40,34}});
            place(map,"Route sign",new int[][]{{42,40}});
            place(map,"Bush",new int[][]{{38,42},{43,42},{37,37},{45,43},{38,44},{26,46}});
            map.write(path);
            check(map.same(MapLayout.read(path)));
            if(args[1].equals("redesign")){
                var existing=z.entities.npcs.get(0);
                existing.xTile=39;existing.yTile=41;existing.z3DCoordinate=18;
                MapEventOps.apply(z.entities,0,existing);
                z.store();check(ws.packArchives((n,s)->{}).isEmpty());ws.savePersist();
                return;
            }
            int i=z.entities.npcs.size();
            var npc=NpcTemplates.makeScriptedNpc(NpcTemplates.measuredOn(z.game()),i,289,0,39,41);
            npc.z3DCoordinate=18;
            MapEventOps.apply(z.entities,-1,npc);
            var bank=ws.getWorkspaceFile(STORYTEXT,z.header.textID);
            var text=new GFMessageFile(Files.readAllBytes(bank.toPath()));
            EventSequence.install(z,536,npc,List.of(EventSequence.Step.message("Welcome to Cedar Run!")),text,
                MsgWrapperInjector.donorFrom(ws),(id,rows)->{Files.write(bank.toPath(),rows.write());ws.addPersist(bank);});
            z.store();
            check(ws.packArchives((n,s)->{}).isEmpty());
            ws.savePersist();
            return;
        }
        check(z.entities.npcs.size()==1);
        var npc=z.entities.npcs.get(0);
        check(npc.xTile==39 && npc.yTile==41 && npc.z3DCoordinate==18);
        var packed=new ZoneEntities(ContainerBytes.subfile(ws.getArchive(ZONE_DATA).getDecompressedEntry(536),1));
        check(packed.npcs.size()==1 && packed.npcs.get(0).xTile==39 && packed.npcs.get(0).yTile==41);
        check(z.entities.warps.get(0).z==18);
        var bank=new GFMessageFile(ws.getArchive(STORYTEXT).getDecompressedEntry(z.header.textID));
        var steps=EventSequence.read(z.s,z.entities.npcs.get(0).script,bank);
        check(steps.size()==1 && steps.get(0).text.equals("Welcome to Cedar Run!"));
        var map=MapLayout.read(path);
        for(int i=0;i<4;i++){
            byte[] region=ws.getArchive(FIELD_DATA).getDecompressedEntry(g.id(i%2,i/2));
            byte[] movement=ContainerBytes.subfile(region,0);
            check(BchModelVerifier.verify(ContainerBytes.subfile(region,1)).isEmpty());
            float[][] floor=PaintedHeights.sampleBaseY(ContainerBytes.subfile(region,2));
            for(int j=0;j<1600;j++){
                int x=j%40,y=j/40,gx=(i%2)*40+x,gy=(i/2)*40+y;
                TilePalette t=map.ground[gy][gx];
                if(map.at(gx,gy)==null) for(int b=0;b<4;b++)check((movement[4+4*j+b]&255)==t.tuple[b]);
                if(t==GRASS && map.at(gx,gy)==null)check(floor[y][x]==18*map.level[gy][gx]);
            }
        }
        System.out.println("Verified 4 native models, movement, heights, paired warps, NPC dialogue and layout.");
    }
}
