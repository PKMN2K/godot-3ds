# Field Guide

Open **Field Guide** in the Godot bottom panel. If hidden, enable it under **Project Settings → Plugins**. Pick a table and ID, edit the JSON for that entry, then choose **Save entry** and start a fresh run. To add an entry, choose **Duplicate** first and give the copy a new ID. For example, copy a move, save it and reference its new ID in a species' `learn` list.

The panel checks JSON, duplicate keys, basic record fields and common links. Test gameplay after edits. New species may need their own art, and adding item IDs beyond `tonic`, `berry` and `prism` requires corresponding game logic. Map collision, events and destinations still need playtesting.

Save or revert an edit before switching entries. If someone changed the file on disk, copy your draft before reloading. Each save backs up the previous table in `user://field-guide-<table>.bak`. Closing the panel's plugin or editor with edits stores a local draft for the next opening.
