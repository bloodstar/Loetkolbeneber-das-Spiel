# Fähigkeiten-Clips

Kurze Clips jeder aktiven Heldenfähigkeit (Fähigkeit, Dash, Ulti) für die
Heldenauswahl in der Lobby (Mouse-over auf einen Kit-Eintrag in der
Großansicht). Die Clips werden im echten Spiel aufgenommen:

1. `recorder.tscn` baut ein flaches Testlevel (Grasarena ohne Plattformen und
   Objekte), stellt den Helden und einen Dummy (Bastion) nebeneinander, setzt die
   Kamera fest und löst die Fähigkeit aus. Läuft mit dem Godot Movie Maker
   (`--write-movie`, 30 fps fest), daher ruckelfrei auch auf langsamen Rechnern.
2. `run_all.sh <ordner>` nimmt alle 36 Clips auf (Linux, braucht `godot`,
   `xvfb-run`; Vulkan über mesa/lavapipe reicht).
3. `build_clips.sh <ordner>` macht daraus 480x270-Theora-Clips in
   `assets/clips/abilities/<held>_<art>.ogv`.

Einzelner Clip: `run_one.sh ignis ult /tmp/clips`.
Sonderfälle (Schild für Blutbersten, Blutkugeln, Anlauf für Rückspul,
Abstand, Nachlaufen nach der Ulti) stehen in `recorder.gd` (`_setup_special`,
`FOLLOW_UP`, `FOE_DISTANCE_OVERRIDE`).

Neuer Held: Held in `run_all.sh` ergänzen, aufnehmen, bauen. Die Icons kommen
aus `tools/build_ability_icons.py`.
