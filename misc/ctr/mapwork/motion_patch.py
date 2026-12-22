# SPDX-License-Identifier: GPL-3.0-only
"""Bind the pinned Animation Studio controls to an MTE project session.

The unmodified class stays available in Porymap's independent mod workflow.
Only the bank, file and slot commands differ in the project window.
"""


def project_studio(text, change):
    def section(start, end, replacement):
        nonlocal text
        a = text.index(start)
        b = text.index(end, a)
        text = text[:a] + replacement + text[b:]

    section("    private void openTrainer()", "    private final class Slot", "")
    section("    private void build()", "    private <T> T waitFor", PROJECT_TOOLS)
    section("    private Path directory(", "    private boolean ok(", "")
    text = text.replace("AnimationStudio", "ProjectAnimationStudio")
    text = change(text, "import ctrmap.formats.animation.AnimationBank.Kind;", "import ctrmap.setup.TrainerActions;")
    text = text.replace("AnimationBank", "TrainerActions")
    replacements = [
        ("private Path folder, lastAction;", "private Path lastAction;"),
        ("JFrame owner,Path romfs", "JFrame owner,TrainerActions session"),
        ('"Porymap3D   /   Animation Studio"', '"MTE-OR   /   Trainer animations"'),
        ("folder=romfs;", "bank=session;"),
        (
            'commands.add(btn("Open trainer…",this::openTrainer));',
            'if(!bank.embedded.isEmpty())commands.add(btn("GLB clips…",this::chooseClip));',
        ),
        (
            'JButton build=tool("Build mod…",this::build);',
            'commands.add(tool("Clear slot",this::clearSlot));\n        JButton build=tool("Assign to project…",this::assign);',
        ),
        ('if(folder!=null)source.setText("ORAS   /   Choose Open trainer");', "setBank(session);"),
        ('name=names.getOrDefault(b.kind.name()+"."+b.entry+"."+id,"Action "+id);', "name=b.describe(id,names);"),
        ("id,name);}", 'id,(bank.assigned(id)?"●  ":"")+name);}'),
        ("next.pack.count", "next.count"),
        ("next.pack.used(i)", "next.used(i)"),
        ('source.setText("ORAS    /    "+bank.kind+"    /    "+bank.entry);', "source.setText(bank.label);"),
        ("source.setToolTipText(bank.source.toString());", "source.setToolTipText(bank.label);"),
        (
            "setAction(new MotionData(actions.getSelectedValue().name,clip.fps,clip.tracks),false);",
            "setAction(bank.assigned(id)?clip:new MotionData(actions.getSelectedValue().name,clip.fps,clip.tracks),false);",
        ),
        ('"Save action…"', '"Export .p3a…"'),
        (
            'dirty=false;\n        status.setText("Saved all joint samples to "+dest);',
            'status.setText("Exported "+dest+". Assign to project to use this action in game.");',
        ),
    ]
    for before, after in replacements:
        text = change(text, before, after)
    return text.replace("bank.pack.samples(selected)", "bank.samples(selected)")


PROJECT_TOOLS = """
    private void chooseClip() throws Exception {
        stop();
        List<String> titles = new ArrayList<>();
        for (Path file : bank.embedded) {
            try (BufferedReader in = Files.newBufferedReader(file)) {
                titles.add(in.readLine().split("\\t",5)[4]);
            }
        }
        JComboBox<String> list = new JComboBox<>(titles.toArray(new String[0]));
        if (ok("Use an embedded GLB action", list) && discard())
            setAction(MotionData.read(bank.embedded.get(list.getSelectedIndex())),true);
    }

    private void assign() throws Exception {
        stop();
        JComboBox<Slot> target = new JComboBox<>();
        for (int i=0;i<slots.size();i++) target.addItem(slots.get(i));
        target.setSelectedIndex(actions.getSelectedIndex());
        if (!ok("Assign to project", new Object[]{bank.label, "Destination slot", target,
            "● indicates a project override. Assigning replaces its saved samples.",
            "Use Retime action to match the original timing. Build to play the change."})) return;
        int id = ((Slot)target.getSelectedItem()).id;
        waitFor("Saving and checking the action…", () -> { bank.save(id,action); return null; });
        loadSlot(id);
        actions.repaint();
        status.setText("Saved slot "+id+" to this project. Rebuild the game to play the new action.");
    }

    private void clearSlot() throws Exception {
        stop();
        if (!bank.assigned(selected)) { status.setText("This slot is using its default."); return; }
        if (!ok("Clear project override?", "Remove the saved assignment and any unsaved edits for slot "+selected+"?")) return;
        bank.remove(selected);
        loadSlot(selected);
        actions.repaint();
        status.setText("Original slot restored.");
    }

"""


def standalone_exporter(text, change):
    """Sample every joint of a matching Blender glTF armature in local units."""
    start = text.index("def trainer(rig):")
    end = text.index("def action_bones(", start)
    text = text[:start] + LOCAL_RIG + text[end:]
    text = change(text, 'if bone.name == "Origin":', "if bone.parent is None:")
    text = change(text, 'units = float(rig.get("oras_scale", rig.get("ORAS scale", 1.0)))', "units = 1.0")
    text = change(text, 'world_feet = uses_world_feet(rig) if feet is None else feet == "world"', "world_feet = False")
    return text.replace("ORAS trainer", "standalone trainer")


LOCAL_RIG = """
def trainer(rig):
    return (rig and rig.type == 'ARMATURE' and rig.users_scene
            and 1 <= len(rig.data.bones) <= 256)


def joints(rig):
    return [valid_name(b.name) for b in rig.data.bones]


"""
