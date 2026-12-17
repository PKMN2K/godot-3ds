// SPDX-License-Identifier: GPL-3.0-only
package ctrmap;

import ctrmap.formats.gfcollision.GfColl;
import ctrmap.formats.h3d.*;
import ctrmap.formats.tilemap.TilePalette;
import static ctrmap.formats.tilemap.PaintedGeometry.*;
import java.nio.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

/** Append one batched static mesh and texture per kit used in this region.
 * Native painted floors continue to supply the game's walkable surface. */
public final class BlenderNative {
    private BlenderNative(){}
    public static final int SLOT=-9401;
    private static final Map<String,BlenderTiles> atlases=new ConcurrentHashMap<>();
    private record Stamp(BlenderTiles.Brush brush,int x,int z,float height){}
    private static String texture(BlenderTiles set){return "mt"+set.id.substring(0,9);}

    // PICA200 RGBA8 uses 8x8 Morton blocks and ABGR byte order.
    private static BchTexturePack.Texture encode(BlenderTiles set){
        int n=set.edge;
        var out=new BchTexturePack.Texture();
        out.name=texture(set);
        out.dimParam=(n<<16)|n;
        out.format=0;
        out.data=new byte[set.rgba.length];
        for(int y=0;y<n;y++)for(int x=0;x<n;x++){
            int order=(x&1)|((y&1)<<1)|((x&2)<<1)|((y&2)<<2)|((x&4)<<2)|((y&4)<<3);
            int off=4*((y/8*(n/8)+x/8)*64+order),from=4*((n-1-y)*n+x); // Blender stores row zero at the bottom.
            for(int c=0;c<4;c++)out.data[off+c]=set.rgba[from+3-c];
        }
        return out;
    }
    public static byte[] pack(Set<String> names){
        var list=new ArrayList<BchTexturePack.Texture>();
        for(String name:names)list.add(encode(Objects.requireNonNull(atlases.get(name),"Missing atlas "+name)));
        return BchTexturePack.emit(list);
    }
    public static BchTexturePack.Carry carry(byte[] world,byte[] prop,Set<String> names){
        var carry=new BchTexturePack.Carry();
        var needed=new ArrayList<>(names);
        byte[] donor=pack(names);
        if(!BchTexturePack.clashesWith(world,prop,donor,needed).isEmpty())
            throw new IllegalArgumentException("Another texture already uses the imported atlas name.");
        carry.subfile=BchTexturePack.isTexturePack(world)?11:1;
        carry.imported.addAll(BchTexturePack.missingIn(world,prop,needed));
        if(!carry.imported.isEmpty())
            carry.pack=BchTexturePack.importTextures(carry.subfile==11?world:prop,donor,carry.imported);
        return carry;
    }
    private static byte[] material(byte[] target,String name,String tex){
        if(new BchMapModel(target).meshWithMaterial(name)>=0)return target;
        // Reuse only the source game's native mesh layout and material state.
        // Replace the texture binding in a private copy, never in the source.
        try {
            byte[] donor=BuildingCatalog.pristineRegion(Workspace.session(),6).getFile(1).clone();
            var model=new BchMapModel(donor);
            if(!model.getMaterialTextureNames(model.getMeshMaterialIndex(0)).equals(List.of("chip_kusa_a")))
                throw new IllegalStateException("The base material does not match Omega Ruby.");
            int slot=BchModelAppender.locateDonor(donor,model,0).tex0;
            System.arraycopy(tex.getBytes(StandardCharsets.US_ASCII),0,donor,slot,tex.length());
            return BchModelAppender.append(target,donor,0,name);
        }catch(Exception e){throw new IllegalStateException("Cannot create tileset material. "+e.getMessage(),e);}
    }
    private static void mesh(RegionFactory.BlankContent built,BlenderTiles set,List<Stamp> items,Set<String> names){
        String tex=texture(set),mat="MTE_"+set.id.substring(0,14);
        BlenderTiles previous=atlases.putIfAbsent(tex,set);
        if(previous!=null && !previous.id.equals(set.id))throw new IllegalStateException("Conflicting atlas names.");
        names.add(tex);
        byte[] target=material(built.model,mat,tex);
        var model=new BchMapModel(target);
        int mi=model.meshWithMaterial(mat);
        if(mi<0 || !model.getMaterialTextureNames(model.getMeshMaterialIndex(mi)).equals(List.of(tex))
                || model.findAttr(mi,0).offset!=0 || model.findAttr(mi,4).offset!=12 || model.findAttr(mi,3).offset!=20)
            throw new IllegalStateException("Incompatible template for the imported mesh.");
        int count=items.stream().mapToInt(i->i.brush.faces.length*3).sum();
        if(count>60000)throw new IllegalArgumentException("Reduce the imported geometry in one 40×40 region to 20,000 triangles per tileset.");
        ByteBuffer vertices=ByteBuffer.allocate(count*24).order(ByteOrder.LITTLE_ENDIAN);
        int[] indices=new int[count];
        int k=0;
        for(var p:items)for(float[] face:p.brush.faces){
            byte light=(byte)Math.round(face[15]*255);
            for(int i=0;i<15;i+=5){
                vertices.putFloat(ORIGIN+TILE*(p.x+face[i])).putFloat(p.height+TILE*face[i+1])
                        .putFloat(ORIGIN+TILE*(p.z+face[i+2]));
                vertices.putFloat(face[i+3]).putFloat(face[i+4]);
                vertices.put(light).put(light).put(light).put((byte)255);
                indices[k]=k;
                k++;
            }
        }
        built.model=model.setMeshGeometry(mi,vertices.array(),indices);
    }
    private static void block(Stamp p,byte[] movement,List<float[]> tris){
        int w=p.brush.tilesW(),d=p.brush.tilesH();
        for(int z=p.z;z<p.z+d;z++)for(int x=p.x;x<p.x+w;x++){
            int pos=4+4*(40*z+x);
            for(int i=0;i<4;i++)movement[pos+i]=(byte)TilePalette.ROCK.tuple[i];
        }
        float x=ORIGIN+p.x*TILE,z=ORIGIN+p.z*TILE,bottom=p.height,top=bottom+2*STEP;
        float[] xs={x,x,x+w*TILE,x+w*TILE},zs={z,z+d*TILE,z+d*TILE,z};
        for(int i=0;i<4;i++){
            int j=(i+1)%4;
            tris.add(new float[]{xs[i],bottom,zs[i],xs[j],bottom,zs[j],xs[j],top,zs[j]});
            tris.add(new float[]{xs[i],bottom,zs[i],xs[j],top,zs[j],xs[i],top,zs[i]});
        }
    }
    static void paint(RegionFactory.BlankContent built,MapLayout part,Map<Integer,Set<String>> needs,StringBuilder note){
        var batches=new LinkedHashMap<BlenderTiles,List<Stamp>>();
        for(int z=0;z<part.height;z++)for(int x=0;x<part.width;x++){
            var brush=part.surface[z][x];
            if(brush==null)continue;
            if(brush.movement!=part.ground[z][x])throw new IllegalArgumentException("Invalid surface "+brush.name);
            float height=STEP*part.level[z][x]+.20f-(brush.movement==TilePalette.WATER?WATER_SINK:0);
            batches.computeIfAbsent(brush.tiles,k->new ArrayList<>()).add(new Stamp(brush,x,z,height));
        }
        var walls=new ArrayList<float[]>();
        for(var item:part.objects)if(item.e instanceof BlenderTiles.Brush brush){
            var p=new Stamp(brush,item.tx,item.ty,STEP*part.level[item.ty][item.tx]);
            batches.computeIfAbsent(brush.tiles,k->new ArrayList<>()).add(p);
            if(brush.solid)block(p,built.tilemap,walls);
        }
        if(batches.isEmpty())return;
        var names=needs==null?new LinkedHashSet<String>():needs.computeIfAbsent(SLOT,k->new LinkedHashSet<>());
        for(var entry:batches.entrySet()){
            mesh(built,entry.getKey(),entry.getValue(),names);
            note.append("\nImported ").append(entry.getValue().size()).append(" brush placements.");
        }
        if(!walls.isEmpty()){
            GfColl old=new GfColl(built.collision);
            var tris=new ArrayList<>(old.uniqueTris);
            tris.addAll(walls);
            built.collision=GfColl.build(tris,old);
        }
    }
}
