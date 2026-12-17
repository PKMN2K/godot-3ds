// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.humaninterface;

import ctrmap.BlenderTiles;
import ctrmap.formats.h3d.BuildingCatalog;
import ctrmap.formats.tilemap.TilePalette;
import java.awt.*;
import java.io.IOException;
import java.nio.file.*;
import java.util.*;
import javax.swing.*;

/** Per-zone brush selections. The layout, native movement tuples, object models,
 * and events stay independent of a change to this palette. */
public final class MapTilesets {
    private java.util.List<BlenderTiles.Brush> imported=java.util.List.of();
    private Path file;
    private Set<String> enabled;
    private static final String HEADER = "MTE-OR palette 1";
    private static String key(BuildingCatalog.Entry e) {
        return "object " + e.donorRegion + " " + e.tx0 + " " + e.ty0 + " " + e.name;
    }
    private static String key(TilePalette tile) { return "terrain " + tile.name(); }
    boolean includes(BuildingCatalog.Entry e) {return enabled==null || enabled.contains(key(e));}
    TilePalette[] terrain() {
        return Arrays.stream(TilePalette.brushes()).filter(t->enabled==null || enabled.contains(key(t)))
            .toArray(TilePalette[]::new);
    }
    java.util.List<BlenderTiles.Brush> custom(){
        return imported.stream().filter(b->enabled.contains(b.key)).toList();
    }
    Object[] combined(){
        var brushes=new ArrayList<Object>();
        for(var b:custom())if(b.movement!=null)brushes.add(b);
        Collections.addAll(brushes,terrain());
        return brushes.toArray();
    }
    private static java.util.List<BlenderTiles.Brush> brushes(Set<String> keys)throws IOException{
        var list=new ArrayList<BlenderTiles.Brush>();
        for(String k:keys)if(k.startsWith("blender "))list.addAll(BlenderTiles.open(k.substring(8)).brushes);
        return list;
    }
    private static BlenderTiles install(Path palette,Path source,String executable)throws Exception{
        Set<String> keys=new LinkedHashSet<>();
        if(Files.exists(palette))keys.addAll(read(palette));
        else {
            for(TilePalette t:TilePalette.brushes())keys.add(key(t));
            for(var e:BuildingCatalog.entries())if(!e.auto)keys.add(key(e));
        }
        brushes(keys);
        BlenderTiles set=BlenderTiles.install(source,executable);
        keys.add("blender "+set.id);
        for(var b:set.brushes)keys.add(b.key);
        write(palette,keys);
        return set;
    }
    public static BlenderTiles importKit(int zone,Path source,String executable)throws Exception{
        return install(BlenderTiles.directory().resolve("zone-"+zone+".p3t"),source,executable);
    }
    void importDialog(Component owner,Runnable refresh){
        if(file==null){JOptionPane.showMessageDialog(owner,"Open a map before importing a tileset.");return;}
        var pick=new JFileChooser();
        pick.setDialogTitle("Import a tileset into this map");
        pick.setFileFilter(new javax.swing.filechooser.FileNameExtensionFilter(
            "Blender, Wavefront, or converted brushes (*.blend, *.obj, *.mtetiles)","blend","obj","mtetiles"));
        if(pick.showOpenDialog(owner)!=JFileChooser.APPROVE_OPTION)return;
        Path source=pick.getSelectedFile().toPath();
        String program=BlenderTiles.executable();
        if(!source.toString().toLowerCase(Locale.ROOT).endsWith(".mtetiles") &&
                "blender".equals(program) && System.getProperty("os.name").startsWith("Windows")){
            var prefs=java.util.prefs.Preferences.userNodeForPackage(MapTilesets.class);
            program=prefs.get("blender","");
            if(program.isBlank() || !Files.isRegularFile(Path.of(program))){
                JFileChooser binary=new JFileChooser();
                binary.setDialogTitle("Locate Blender 4.3 or later (blender.exe)");
                binary.setFileFilter(new javax.swing.filechooser.FileNameExtensionFilter("Blender executable","exe"));
                if(binary.showOpenDialog(owner)!=JFileChooser.APPROVE_OPTION)return;
                if(!binary.getSelectedFile().getName().equalsIgnoreCase("blender.exe")){
                    JOptionPane.showMessageDialog(owner,"Choose blender.exe from your Blender installation.");
                    return;
                }
                program=binary.getSelectedFile().getAbsolutePath();
                prefs.put("blender",program);
            }
        }
        final String app=program;
        JDialog wait=new JDialog(SwingUtilities.getWindowAncestor(owner),"Import tileset",Dialog.ModalityType.APPLICATION_MODAL);
        wait.setDefaultCloseOperation(WindowConstants.DO_NOTHING_ON_CLOSE);
        var progress=new JProgressBar();
        progress.setIndeterminate(true);
        wait.add(new JLabel("    Converting meshes and textures…    "),BorderLayout.CENTER);
        wait.add(progress,BorderLayout.SOUTH);
        wait.pack();wait.setLocationRelativeTo(owner);
        new SwingWorker<BlenderTiles,Void>(){
            protected BlenderTiles doInBackground()throws Exception{return install(file,source,app);}
            protected void done(){
                wait.dispose();
                try {
                    var kit=get();
                    enabled=read(file);
                    imported=brushes(enabled);
                    refresh.run();
                    JList<BlenderTiles.Brush> preview=new JList<>(kit.brushes.toArray(BlenderTiles.Brush[]::new));
                    preview.setVisibleRowCount(Math.min(8,kit.brushes.size()));
                    preview.setCellRenderer(new DefaultListCellRenderer(){
                        public Component getListCellRendererComponent(JList<?> list,Object value,int i,boolean selected,boolean focused){
                            super.getListCellRendererComponent(list,value,i,selected,focused);
                            setIcon(new ImageIcon(((BlenderTiles.Brush)value).icon()));return this;
                        }
                    });
                    JOptionPane.showMessageDialog(owner,new Object[]{kit.summary(),new JScrollPane(preview),
                        "Use Terrain or Objects to paint. Choose Tileset to hide brushes."},
                        "Tileset imported",JOptionPane.PLAIN_MESSAGE);
                }catch(Exception ex){
                    Throwable reason=ex.getCause()==null?ex:ex.getCause();
                    JOptionPane.showMessageDialog(owner,reason.getMessage(),"Tileset import failed",JOptionPane.ERROR_MESSAGE);
                }
            }
        }.execute();
        wait.setVisible(true);
    }
    static Set<String> read(Path p) throws IOException {
        if(Files.isSymbolicLink(p) || !Files.isRegularFile(p) || Files.size(p)>65536)
            throw new IOException("Invalid tileset file.");
        var lines=Files.readAllLines(p);
        if(lines.isEmpty() || !HEADER.equals(lines.get(0))) throw new IOException("Expected an MTE-OR palette.");
        Set<String> set=new LinkedHashSet<>(lines.subList(1,lines.size()));
        if(Arrays.stream(TilePalette.brushes()).noneMatch(t->set.contains(key(t))) &&
                brushes(set).stream().noneMatch(b->b.movement!=null && set.contains(b.key)))
            throw new IOException("Choose at least one terrain brush.");
        return set;
    }
    static void write(Path p, Set<String> keys) throws IOException {
        Path tmp=Files.createTempFile(p.getParent(),".palette",".tmp");
        try {
            Files.writeString(tmp,HEADER+"\n"+String.join("\n",keys)+"\n");
            read(tmp);
            try {Files.move(tmp,p,StandardCopyOption.REPLACE_EXISTING,StandardCopyOption.ATOMIC_MOVE);}
            catch(AtomicMoveNotSupportedException ex){Files.move(tmp,p,StandardCopyOption.REPLACE_EXISTING);}
        } finally {Files.deleteIfExists(tmp);}
    }
    void attach(Component owner,int zone) {
        file=Path.of(System.getProperty("mte.layouts"),"zone-"+zone+".p3t");
        enabled=null;
        imported=java.util.List.of();
        if(Files.exists(file)){
            try {var keys=read(file);imported=brushes(keys);enabled=keys;}
            catch(IOException ex){JOptionPane.showMessageDialog(owner,ex.getMessage()+" Using the original brushes.");}
        }
    }
    boolean manage(Component owner) {
        if(file==null)return false;
        JPanel body=new JPanel(new BorderLayout(8,8));
        var tabs=new JTabbedPane();
        Map<String,JCheckBox> boxes=new LinkedHashMap<>();
        JPanel ground=new JPanel(new GridLayout(0,1));
        JPanel objects=new JPanel(new GridLayout(0,1));
        var kits=new LinkedHashSet<String>();
        java.util.function.Consumer<Set<String>> include=keys->{
            for(String k:keys)if(k.startsWith("blender "))kits.add(k);
        };
        java.util.function.Consumer<java.util.List<BlenderTiles.Brush>> addBrushes=items->{
            for(var b:items)if(!boxes.containsKey(b.key)){
                JCheckBox box=new JCheckBox(b.toString(),enabled!=null && enabled.contains(b.key));
                (b.movement==null?objects:ground).add(box);
                boxes.put(b.key,box);
            }
        };
        if(enabled!=null)include.accept(enabled);
        addBrushes.accept(imported);
        for(TilePalette t:TilePalette.brushes()){
            JCheckBox b=new JCheckBox(t.label, enabled==null || enabled.contains(key(t)));
            ground.add(b);boxes.put(key(t),b);
        }
        for(var entry:BuildingCatalog.entries())if(!entry.auto){
            JCheckBox b=new JCheckBox(entry.toString(),includes(entry));
            boxes.put(key(entry),b);objects.add(b);
        }
        tabs.addTab("Terrain",new JScrollPane(ground));
        tabs.addTab("Objects",new JScrollPane(objects));
        tabs.setPreferredSize(new Dimension(410,310));
        body.add(tabs);
        body.add(new JLabel("Select brushes for this map. Placed objects and events stay in place."),BorderLayout.NORTH);
        JPanel actions=new JPanel(new FlowLayout(FlowLayout.LEFT));
        for(boolean value:new boolean[]{true,false}){
            JButton button=new JButton(value?"Select tab":"Clear tab");
            button.addActionListener(e->{
                JPanel panel=tabs.getSelectedIndex()==0?ground:objects;
                for(Component c:panel.getComponents())((JCheckBox)c).setSelected(value);
            });
            actions.add(button);
        }
        JButton reuse=new JButton("Copy from…");
        reuse.addActionListener(e->{
            JFileChooser choose=new JFileChooser(file.getParent().toFile());
            choose.setFileFilter(new javax.swing.filechooser.FileNameExtensionFilter("MTE-OR palette (*.p3t)","p3t"));
            if(choose.showOpenDialog(owner)!=JFileChooser.APPROVE_OPTION)return;
            try {
                var selected=read(choose.getSelectedFile().toPath());
                addBrushes.accept(brushes(selected));
                include.accept(selected);
                boxes.forEach((k,b)->b.setSelected(selected.contains(k)));
                tabs.revalidate();tabs.repaint();
            }catch(IOException ex){JOptionPane.showMessageDialog(owner,ex.getMessage());}
        });
        actions.add(reuse);
        body.add(actions,BorderLayout.SOUTH);
        while(JOptionPane.showConfirmDialog(owner,body,"Tileset  ·  "+file.getFileName(),
                JOptionPane.OK_CANCEL_OPTION,JOptionPane.PLAIN_MESSAGE)==JOptionPane.OK_OPTION){
            Set<String> choice=new LinkedHashSet<>(kits);
            boxes.forEach((k,b)->{if(b.isSelected())choice.add(k);});
            try {var brushes=brushes(choice);write(file,choice);enabled=choice;imported=brushes;return true;}
            catch(IOException ex){JOptionPane.showMessageDialog(owner,ex.getMessage());}
        }
        return false;
    }
}
