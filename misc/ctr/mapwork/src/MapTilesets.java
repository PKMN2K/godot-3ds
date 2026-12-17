// SPDX-License-Identifier: GPL-3.0-only
package ctrmap.humaninterface;

import ctrmap.formats.h3d.BuildingCatalog;
import ctrmap.formats.tilemap.TilePalette;
import java.awt.*;
import java.io.IOException;
import java.nio.file.*;
import java.util.*;
import javax.swing.*;

/** Per-zone brush selections. The layout, native movement tuples, object models,
 * and events stay independent of a change to this palette. */
final class MapTilesets {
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
    static Set<String> read(Path p) throws IOException {
        if(Files.isSymbolicLink(p) || !Files.isRegularFile(p) || Files.size(p)>65536)
            throw new IOException("Invalid tileset file.");
        var lines=Files.readAllLines(p);
        if(lines.isEmpty() || !HEADER.equals(lines.get(0))) throw new IOException("Expected an MTE-OR palette.");
        Set<String> set=new LinkedHashSet<>(lines.subList(1,lines.size()));
        if(Arrays.stream(TilePalette.brushes()).noneMatch(t->set.contains(key(t))))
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
        if(Files.exists(file)){
            try {enabled=read(file);}
            catch(IOException ex){JOptionPane.showMessageDialog(owner,ex.getMessage()+" Using all brushes.");}
        }
    }
    boolean manage(Component owner) {
        if(file==null)return false;
        JPanel body=new JPanel(new BorderLayout(8,8));
        var tabs=new JTabbedPane();
        Map<String,JCheckBox> boxes=new LinkedHashMap<>();
        JPanel ground=new JPanel(new GridLayout(0,1));
        JPanel objects=new JPanel(new GridLayout(0,1));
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
                boxes.forEach((k,b)->b.setSelected(selected.contains(k)));
            }catch(IOException ex){JOptionPane.showMessageDialog(owner,ex.getMessage());}
        });
        actions.add(reuse);
        body.add(actions,BorderLayout.SOUTH);
        while(JOptionPane.showConfirmDialog(owner,body,"Tileset  ·  "+file.getFileName(),
                JOptionPane.OK_CANCEL_OPTION,JOptionPane.PLAIN_MESSAGE)==JOptionPane.OK_OPTION){
            Set<String> choice=new LinkedHashSet<>();
            boxes.forEach((k,b)->{if(b.isSelected())choice.add(k);});
            try {write(file,choice);enabled=choice;return true;}
            catch(IOException ex){JOptionPane.showMessageDialog(owner,ex.getMessage());}
        }
        return false;
    }
}
