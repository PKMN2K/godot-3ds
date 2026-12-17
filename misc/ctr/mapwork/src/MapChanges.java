// SPDX-License-Identifier: GPL-3.0-only
// MTE-OR map companion, used with Porymap3D 0.5.
package ctrmap.setup;

import ctrmap.gamedef.*;
import java.io.*;
import java.nio.file.*;
import java.security.*;
import java.util.*;
import static ctrmap.gamedef.ArchiveType.*;

/** A checkpoint holds only literal changes and references into the exact original archives.
 * No path, program, Java object or executable patch is deserialized from a project. */
final class MapChanges {
    static final int MAGIC = 0x4d544401, LIMIT = 64 << 20;
    static final List<ArchiveType> TYPES = List.of(AREA_DATA, FIELD_DATA, MAP_MATRIX, GAMETEXT,
        ZONE_DATA, BUILDING_MODELS, NPC_REGISTRIES, STORYTEXT, TRAINER_DATA, TRAINER_POKE,
        MAISON_SET_POOL_A, MAISON_CLASS_LIST_A, MAISON_SET_POOL_B, MAISON_CLASS_LIST_B, MAISON_SET_POOL_C, ITEM_DATA);
    static String relative(ArchiveType t) {
        return GameProfile.of(GameType.ORAS).archivePath(t).replaceFirst("^/","");
    }
    static void check(boolean ok, String why) throws IOException {
        if (!ok) throw new IOException(why);
    }
    static MessageDigest digest() {
        try {return MessageDigest.getInstance("SHA-256");}
        catch (NoSuchAlgorithmException ex) {throw new AssertionError(ex);}
    }
    static String hash(Path path) throws IOException {
        MessageDigest h = digest();
        try (InputStream in = Files.newInputStream(path)) {
            byte[] buffer = new byte[1 << 20];
            for (int n; (n=in.read(buffer))!=-1;) h.update(buffer,0,n);
        }
        return HexFormat.of().formatHex(h.digest());
    }
    static void atomic(Path dest, byte[] value) throws IOException {
        Path tmp=Files.createTempFile(dest.getParent(),".maps", ".tmp");
        try {
            Files.write(tmp,value);
            try {Files.move(tmp,dest,StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);}
            catch (AtomicMoveNotSupportedException ex) {Files.move(tmp,dest,StandardCopyOption.REPLACE_EXISTING);}
        } finally { Files.deleteIfExists(tmp); }
    }
    interface Original { byte[] read(ArchiveType type) throws IOException; }

    // Index 256-byte anchors in the original. The next match can be unaligned after a
    // variable-length GARC member, so search byte by byte only between matches.
    private static long anchor(byte[] b,int i) {
        long v=0;
        for(int j=0;j<8;j++) v=(v<<8)|(b[i+j]&255);
        return v;
    }
    private static void encode(DataOutputStream out, byte[] base,byte[] data) throws IOException {
        out.writeInt(data.length);
        out.write(digest().digest(base));
        out.write(digest().digest(data));
        Map<Long,Integer> index=new HashMap<>();
        for(int i=0;i+32<=base.length;i+=256) index.putIfAbsent(anchor(base,i),i);
        int start=0, cursor=0;
        while(cursor+32<=data.length) {
            Integer at=index.get(anchor(data,cursor));
            if(at==null || !Arrays.equals(base,at,at+32,data,cursor,cursor+32)) {cursor++; continue;}
            int count=Math.min(base.length-at,data.length-cursor);
            int mismatch=Arrays.mismatch(base,at,at+count,data,cursor,cursor+count);
            if(mismatch>=0) count=mismatch;
            if(cursor>start) {out.writeInt(cursor-start);out.write(data,start,cursor-start);}
            out.writeInt(-count);out.writeInt(at);
            start=cursor+=count;
            check(out.size()<=LIMIT,"Map changes exceed the checkpoint size limit.");
        }
        if(start<data.length) {out.writeInt(data.length-start);out.write(data,start,data.length-start);}
    }
    static byte[] save(Original source, Path rom, String sha, int zones) throws IOException {
        ByteArrayOutputStream bytes=new ByteArrayOutputStream();
        DataOutputStream out=new DataOutputStream(bytes);
        out.writeInt(MAGIC);
        out.write(HexFormat.of().parseHex(sha));
        out.writeInt(zones);
        for(int i=0;i<TYPES.size();i++) {
            ArchiveType t=TYPES.get(i);
            Path edited=rom.resolve(relative(t));
            check(Files.isRegularFile(edited) && Files.size(edited)<=(256L<<20),"Missing or oversized "+t);
            byte[] base=source.read(t), data=Files.readAllBytes(edited);
            if(Arrays.equals(base,data)) continue;
            out.writeByte(i);
            encode(out,base,data);
            check(out.size()+33<=LIMIT,"Map changes exceed the checkpoint size limit.");
        }
        if(out.size()==40) return new byte[0];
        out.writeByte(255);
        out.write(digest().digest(bytes.toByteArray()));
        return bytes.toByteArray();
    }
    final int zones;
    final Map<ArchiveType,byte[]> changed=new EnumMap<>(ArchiveType.class);
    MapChanges(byte[] bytes,String sha,Original source) throws IOException {
        check(bytes.length>=74 && bytes.length<=LIMIT,"Invalid map change file size.");
        MessageDigest h=digest();
        h.update(bytes,0,bytes.length-32);
        check(Arrays.equals(h.digest(),Arrays.copyOfRange(bytes,bytes.length-32,bytes.length)),"Damaged map change file.");
        DataInputStream in=new DataInputStream(new ByteArrayInputStream(bytes,0,bytes.length-32));
        check(in.readInt()==MAGIC && Arrays.equals(in.readNBytes(32),HexFormat.of().parseHex(sha)),"Map edits belong to a different source.");
        zones=in.readInt();
        check(zones>=536 && zones<=1020 && zones%4==0,"Invalid zone count.");
        int remaining=384<<20;
        for(int i;(i=in.readUnsignedByte())!=255;) {
            check(i<TYPES.size() && !changed.containsKey(TYPES.get(i)),"Invalid map archive ID.");
            ArchiveType t=TYPES.get(i);
            int len=in.readInt();
            check(len>=32 && len<=Math.min(remaining,256<<20),"Invalid archive size.");
            remaining-=len;
            byte[] base=source.read(t);
            check(Arrays.equals(in.readNBytes(32),h.digest(base)),"Wrong base archive for "+t);
            byte[] expected=in.readNBytes(32);
            byte[] result=new byte[len];
            for(int pos=0;pos<len;) {
                int n=in.readInt();
                check(n!=0 && n<=len-pos && n>=pos-len,"Invalid change length.");
                if(n>0) in.readFully(result,pos,n);
                else {
                    int from=in.readInt(); n=-n;
                    check(from>=0 && from<=base.length-n,"Bad reference in map change file.");
                    System.arraycopy(base,from,result,pos,n);
                }
                pos+=n;
            }
            check(Arrays.equals(expected,h.digest(result)) && result[0]=='C' && result[1]=='R' && result[2]=='A' && result[3]=='G',"Bad reconstructed archive "+t);
            changed.put(t,result);
        }
        check(in.available()==0 && !changed.isEmpty(),"Unexpected end of map changes.");
    }
}
