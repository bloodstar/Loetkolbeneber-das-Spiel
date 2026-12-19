class_name ArenaMapEditor
extends CanvasLayer

# Karteneditor für Arena-Karten (Optionen → KARTENEDITOR). Malt das
# Zeichenraster aus ArenaMaps (Boden, Deckung, Mauern, Kisten, Spawns,
# Erhöhungen, Stege, Rampen) und schräge Wände, speichert als JSON unter
# user://arena_maps und startet auf Wunsch eine Testrunde mit Bots.
#
# Maus: links malen, rechts radieren, Mausrad zoomen, mittlere Taste oder
# Leertaste + Ziehen verschiebt die Ansicht.
# Tasten: B Pinsel, R Rechteck, F Füllen, W schräge Wand, T Tor, Strg+Z / Strg+Y.
#
# Wettrennen: Tore ("checkpoints") der Reihe nach als Rechtecke ziehen, das
# erste ist Start und Ziel. Booster-Felder ("boosts") und Powerup-Punkte
# ("powerup_spots") liegen ebenfalls in den Kartendaten. Mit Haken "Im
# Wettrennen verwenden" ersetzt die Karte den Standard-Rundkurs.

signal closed
signal test_requested(map_id: String)
signal side_editor_requested

const MIN_W := 12
const MAX_W := 120
const MIN_H := 10
const MAX_H := 80
const UNDO_LIMIT := 80
const RAMP_CHARS := {"E": ">", "W": "<", "N": "^", "S": "v"}

# Palette: Zeichen, Name, Farbe im Editor, Kurz-Hinweis
const PALETTE := [
	[".", "Boden", Color(0.30, 0.42, 0.26), "Freie Fläche"],
	["c", "Deckung", Color(0.62, 0.52, 0.38), "1 Schicht hoch, überspringbar, begehbar"],
	["H", "Halbmauer", Color(0.55, 0.55, 0.58), "2 Schichten, nur mit viel Sprungkraft"],
	["#", "Mauer", Color(0.36, 0.36, 0.40), "3 Schichten, blockt alles"],
	["x", "Kiste", Color(0.85, 0.55, 0.22), "Zerstörbar, 1 Schicht"],
	["S", "Spawn", Color(0.25, 0.85, 0.95), "Startpunkt, mindestens 2"],
	["p", "Erhöhung 1", Color(0.48, 0.62, 0.32), "Gelände 1 Schicht hoch (hochspringen)"],
	["P", "Erhöhung 2", Color(0.62, 0.74, 0.38), "Gelände 2 Schichten (Rampe nötig)"],
	["T", "Erhöhung 3", Color(0.76, 0.84, 0.48), "Gelände 3 Schichten (Rampe nötig)"],
	["=", "Steg", Color(0.62, 0.42, 0.22), "Holzsteg auf Höhe 3, darunter frei"],
	["R", "Rampe", Color(0.70, 0.66, 0.50), "Reihe in Steigrichtung, von Boden/Stufe zur Erhöhung"],
	["o", "Loch", Color(0.06, 0.05, 0.10), "Abgrund: wer hineinfällt oder gestoßen wird, stürzt ab. Über 1 Kachel kann man springen"],
]
# Kartenrand: Mauer oder offener Rand mit Abgrund-Hintergrund (ArenaMaps "abyss").
const EDGE_ITEMS := [["", "Mauer"], ["lava", "Offen: Lava"], ["clouds", "Offen: Wolken"], ["space", "Offen: Weltraum"]]
const WALL_HEIGHTS := [["#", "hoch"], ["H", "halb"], ["c", "niedrig"]]
const THEMES := [
	["Wiese", "arena_steppe"], ["Pflaster", "arena_marktplatz"], ["Canyon", "arena_canyon"],
	["Burghof", "arena_hof"], ["Hochplateau", "arena_plateau"], ["Stegwerk", "arena_stegwerk"],
]
const FLOOR_TEXES := ["grass", "sand", "cobble"]
const WALL_TEXES := ["brick", "rock"]
const SYM_NAMES := ["Aus", "Links ↔ Rechts", "Oben ↔ Unten", "Vierfach", "Punkt (180°)"]
## Kartendaten der Rennstrecke, die das Undo mitführt.
const RACE_KEYS := ["checkpoints", "boosts", "powerup_spots"]
const RACE_TOOLS := ["gate", "boost", "pu"]
const DIR_ARROWS := {"E": "→", "W": "←", "N": "↑", "S": "↓"}
const BOOST_DIRS := ["e", "w", "n", "s"]
const RACE_DIR_ITEMS := [["", "Automatisch"], ["E", "→ rechts"], ["W", "← links"], ["N", "↑ oben"], ["S", "↓ unten"]]
const GATE_COLOR := Color(1.0, 0.7, 0.2)
const BOOST_COLOR := Color(0.3, 0.95, 1.0)
const PU_COLOR := Color(0.85, 0.45, 1.0)

# Zuletzt bearbeitete Karte bleibt über Testrunden hinweg erhalten.
static var _last_state: Dictionary = {}

var map_id: String = ""
var meta: Dictionary = {}
var cells: Array = [] # Array von Arrays mit Ein-Zeichen-Strings
var walls: Array = []
var map_w: int = 0
var map_h: int = 0

var tool: String = "brush"
var paint_char: String = "#"
var ramp_dir: String = "E"
var wall_height: String = "#"
var brush_size: int = 1
var symmetry: int = 0
var boost_dir: String = "e"

var _undo: Array = []
var _redo: Array = []
var _dirty: bool = false

var _canvas: Control
var _zoom: float = 16.0
var _pan: Vector2 = Vector2(20, 20)
var _painting: bool = false
var _erasing: bool = false
var _panning: bool = false
var _drag_start: Vector2i = Vector2i(-1, -1)
var _wall_start: Vector2i = Vector2i(-1, -1)
var _hover: Vector2i = Vector2i(-1, -1)
var _hover_corner: Vector2i = Vector2i(-1, -1)
var _space_down: bool = false
var _stroke_open: bool = false

var _name_edit: LineEdit
var _w_spin: SpinBox
var _h_spin: SpinBox
var _pool_check: CheckBox
var _floor_tex_opt: OptionButton
var _edge_opt: OptionButton
var _wall_tex_opt: OptionButton
var _floor_col: ColorPickerButton
var _wall_col: ColorPickerButton
var _load_opt: OptionButton
var _delete_btn: Button
var _status: Label
var _info: Label
var _palette_btns: Dictionary = {}
var _tool_btns: Dictionary = {}
var _ramp_btns: Dictionary = {}
var _wallh_btns: Dictionary = {}
var _brush_opt: OptionButton
var _sym_opt: OptionButton
var _race_check: CheckBox
var _race_dir_opt: OptionButton
var _boost_btns: Dictionary = {}
var _delete_armed: bool = false
# Felspinsel (zerstörbare Felsen, Kartenkey rock_stamps).
const ROCK_MATS := [["", "Automatisch (nach Boden)"], ["sandstone", "Sandstein"], ["granite", "Granit"], ["earth", "Erde"]]
const ArenaRocksScript := preload("res://scripts/arena/arena_rocks.gd")
var rock_radius: float = 1.5
var rock_level: int = 2
var _rock_last: Vector2 = Vector2(-999, -999)
var _rock_field := PackedByteArray()
var _rock_field_dirty: bool = true
var _rock_tiles: Vector2 = Vector2(-1, -1)
var _rock_size_label: Label
var _rock_mat_opt: OptionButton
var _rock_lvl_btns: Dictionary = {}

func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()

func is_open() -> bool:
	return visible

func open_editor() -> void:
	if _last_state.is_empty():
		_new_map()
	else:
		_restore_state(_last_state)
	_refresh_load_list()
	_sync_controls()
	visible = true
	_fit_view()
	_validate()

func close_editor() -> void:
	_store_state()
	visible = false
	closed.emit()

# --- Karte ---------------------------------------------------------------

func _new_map(w: int = 48, h: int = 30) -> void:
	map_id = ""
	meta = {"name": "Neue Karte", "description": "Eigene Karte aus dem Karteneditor.", "in_pool": false}
	_apply_theme_from("arena_steppe")
	map_w = w
	map_h = h
	cells = []
	for y in range(h):
		var row: Array = []
		row.resize(w)
		row.fill(".")
		cells.append(row)
	walls = []
	cells[h / 2][3] = "S"
	cells[h / 2][w - 4] = "S"
	_undo.clear()
	_redo.clear()
	_dirty = false

func _apply_theme_from(src_id: String) -> void:
	var src := ArenaMaps.get_map(src_id)
	for k in ["floor", "wall", "cliff", "top", "accent", "floor_tex", "wall_tex", "top_tex"]:
		if src.has(k):
			meta[k] = src[k]
		else:
			meta.erase(k)

func _load_map(id: String, as_copy: bool) -> void:
	var data := ArenaMaps.get_map(id)
	if data.is_empty():
		return
	meta = {}
	for k in data.keys():
		if k != "rows" and k != "walls":
			meta[k] = data[k]
	var rows: Array = data.get("rows", [])
	map_h = rows.size()
	map_w = 0
	for r in rows:
		map_w = maxi(map_w, str(r).length())
	cells = []
	for r in rows:
		var row: Array = []
		var text := str(r)
		for x in range(map_w):
			row.append(text[x] if x < text.length() else ".")
		cells.append(row)
	walls = []
	for wl in data.get("walls", []):
		walls.append([int(wl[0]), int(wl[1]), int(wl[2]), int(wl[3]), str(wl[4]) if wl.size() > 4 else "#"])
	if as_copy:
		map_id = ""
		meta["name"] = "%s Kopie" % str(data.get("name", id))
		meta["in_pool"] = false
		# Kopie einer Rennstrecke (Rundkurs): gleich fürs Wettrennen vormerken.
		meta.erase("challenge_only")
		meta["race"] = ArenaMaps.is_race_data(data)
	else:
		map_id = id
	_undo.clear()
	_redo.clear()
	_dirty = false
	_sync_controls()
	_fit_view()
	_validate()

func to_data() -> Dictionary:
	var data := meta.duplicate(true)
	var rows: Array = []
	for row in cells:
		rows.append("".join(PackedStringArray(row)))
	data["rows"] = rows
	var wl: Array = []
	for w in walls:
		wl.append(w.duplicate())
	data["walls"] = wl
	return data

func _store_state() -> void:
	_last_state = {"id": map_id, "data": to_data(), "dirty": _dirty}

func _restore_state(st: Dictionary) -> void:
	var data: Dictionary = st["data"]
	ArenaMaps.custom["__editor_tmp"] = data
	_load_map("__editor_tmp", false)
	ArenaMaps.custom.erase("__editor_tmp")
	map_id = str(st.get("id", ""))
	_dirty = bool(st.get("dirty", false))

func _resize(w: int, h: int) -> void:
	_push_undo()
	var new_cells: Array = []
	for y in range(h):
		var row: Array = []
		for x in range(w):
			row.append(cells[y][x] if y < map_h and x < map_w else ".")
		new_cells.append(row)
	cells = new_cells
	map_w = w
	map_h = h
	var kept: Array = []
	for wl in walls:
		if maxi(wl[0], wl[2]) <= w and maxi(wl[1], wl[3]) <= h:
			kept.append(wl)
	walls = kept
	for key in ["checkpoints", "boosts"]:
		var keep: Array = []
		for r in meta.get(key, []):
			if maxf(float(r[0]), float(r[2])) <= w and maxf(float(r[1]), float(r[3])) <= h:
				keep.append(r)
		if meta.has(key):
			meta[key] = keep
	if meta.has("rock_stamps"):
		var keep_r: Array = []
		for st in meta["rock_stamps"]:
			if float(st[0]) < w and float(st[1]) < h:
				keep_r.append(st)
		meta["rock_stamps"] = keep_r
	if meta.has("powerup_spots"):
		var keep_pu: Array = []
		for sp in meta["powerup_spots"]:
			if float(sp[0]) < w and float(sp[1]) < h:
				keep_pu.append(sp)
		meta["powerup_spots"] = keep_pu
	_changed()
	_fit_view()

# --- Undo ------------------------------------------------------------------

func _snapshot() -> Dictionary:
	var c: Array = []
	for row in cells:
		c.append(row.duplicate())
	var wl: Array = []
	for w in walls:
		wl.append(w.duplicate())
	var race := {}
	for key in RACE_KEYS:
		if meta.has(key):
			race[key] = (meta[key] as Array).duplicate(true)
	return {"cells": c, "walls": wl, "w": map_w, "h": map_h, "race": race, "rocks": (meta.get("rock_stamps", []) as Array).duplicate(true)}

func _apply_snapshot(s: Dictionary) -> void:
	cells = s["cells"]
	walls = s["walls"]
	map_w = s["w"]
	map_h = s["h"]
	var rs: Array = s.get("rocks", [])
	if rs.is_empty():
		meta.erase("rock_stamps")
	else:
		meta["rock_stamps"] = rs
	var race: Dictionary = s.get("race", {})
	for key in RACE_KEYS:
		if race.has(key):
			meta[key] = race[key]
		else:
			meta.erase(key)
	_sync_controls()
	_changed()

func _push_undo() -> void:
	_undo.append(_snapshot())
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()

func undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(_snapshot())
	_apply_snapshot(_undo.pop_back())

func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(_snapshot())
	_apply_snapshot(_redo.pop_back())

func _changed() -> void:
	_dirty = true
	_rock_field_dirty = true
	_validate()
	if _canvas:
		_canvas.queue_redraw()

# --- Malen -------------------------------------------------------------------

func _current_char() -> String:
	if paint_char == "R":
		return RAMP_CHARS[ramp_dir]
	return paint_char

func _in_map(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < map_w and c.y < map_h

## Zeichen für eine gespiegelte Kopie (Rampen drehen ihre Richtung mit).
static func _mirror_char(ch: String, flip_x: bool, flip_y: bool) -> String:
	if flip_x:
		if ch == ">":
			ch = "<"
		elif ch == "<":
			ch = ">"
	if flip_y:
		if ch == "^":
			ch = "v"
		elif ch == "v":
			ch = "^"
	return ch

## Alle Symmetrie-Kopien einer Zelle: [Zelle, flip_x, flip_y].
func _sym_cells(c: Vector2i) -> Array:
	var out := [[c, false, false]]
	var mx := map_w - 1 - c.x
	var my := map_h - 1 - c.y
	match symmetry:
		1:
			out.append([Vector2i(mx, c.y), true, false])
		2:
			out.append([Vector2i(c.x, my), false, true])
		3:
			out.append([Vector2i(mx, c.y), true, false])
			out.append([Vector2i(c.x, my), false, true])
			out.append([Vector2i(mx, my), true, true])
		4:
			out.append([Vector2i(mx, my), true, true])
	return out

func _set_cell(c: Vector2i, ch: String) -> void:
	for s in _sym_cells(c):
		var sc: Vector2i = s[0]
		if _in_map(sc):
			cells[sc.y][sc.x] = _mirror_char(ch, s[1], s[2])

func _paint_at(c: Vector2i, ch: String) -> void:
	var r := brush_size - 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var p := c + Vector2i(dx, dy)
			if _in_map(p):
				_set_cell(p, ch)

func _fill_rect(a: Vector2i, b: Vector2i, ch: String) -> void:
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			if _in_map(Vector2i(x, y)):
				_set_cell(Vector2i(x, y), ch)

func _flood(start: Vector2i, ch: String) -> void:
	if not _in_map(start):
		return
	var from: String = cells[start.y][start.x]
	if from == ch:
		return
	var queue: Array[Vector2i] = [start]
	var seen := {start: true}
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		_set_cell(c, ch)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if _in_map(n) and not seen.has(n) and cells[n.y][n.x] == from:
				seen[n] = true
				queue.append(n)

func _add_wall(a: Vector2i, b: Vector2i) -> void:
	if a == b:
		return
	var copies := [[a, b]]
	match symmetry:
		1:
			copies.append([Vector2i(map_w - a.x, a.y), Vector2i(map_w - b.x, b.y)])
		2:
			copies.append([Vector2i(a.x, map_h - a.y), Vector2i(b.x, map_h - b.y)])
		3:
			copies.append([Vector2i(map_w - a.x, a.y), Vector2i(map_w - b.x, b.y)])
			copies.append([Vector2i(a.x, map_h - a.y), Vector2i(b.x, map_h - b.y)])
			copies.append([Vector2i(map_w - a.x, map_h - a.y), Vector2i(map_w - b.x, map_h - b.y)])
		4:
			copies.append([Vector2i(map_w - a.x, map_h - a.y), Vector2i(map_w - b.x, map_h - b.y)])
	for cp in copies:
		var p: Vector2i = cp[0]
		var q: Vector2i = cp[1]
		var dup := false
		for w in walls:
			if (Vector2i(w[0], w[1]) == p and Vector2i(w[2], w[3]) == q) or (Vector2i(w[0], w[1]) == q and Vector2i(w[2], w[3]) == p):
				dup = true
		if not dup:
			walls.append([p.x, p.y, q.x, q.y, wall_height])

func _remove_wall_near(pos_tiles: Vector2) -> bool:
	var best := -1
	var best_d := 0.6
	for i in range(walls.size()):
		var w: Array = walls[i]
		var d := pos_tiles.distance_to(Geometry2D.get_closest_point_to_segment(pos_tiles, Vector2(w[0], w[1]), Vector2(w[2], w[3])))
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		return false
	walls.remove_at(best)
	return true

# --- Rennstrecke: Tore, Booster, Powerup-Punkte ---------------------------------

## Rechteck aus zwei Zellen (inklusive) als Kachel-Ecken [x0, y0, x1, y1].
func _cells_rect(a: Vector2i, b: Vector2i) -> Array:
	return [mini(a.x, b.x), mini(a.y, b.y), maxi(a.x, b.x) + 1, maxi(a.y, b.y) + 1]

func _rect_has_cell(r: Array, c: Vector2i) -> bool:
	return float(c.x) >= minf(float(r[0]), float(r[2])) and float(c.x) < maxf(float(r[0]), float(r[2])) \
		and float(c.y) >= minf(float(r[1]), float(r[3])) and float(c.y) < maxf(float(r[1]), float(r[3]))

func _list(key: String) -> Array:
	if not meta.has(key) or not (meta[key] is Array):
		meta[key] = []
	return meta[key]

func _add_race_rect(a: Vector2i, b: Vector2i) -> void:
	var r := _cells_rect(a, b)
	if tool == "gate":
		_list("checkpoints").append(r)
	elif tool == "boost":
		r.append(boost_dir)
		_list("boosts").append(r)

## Oberstes Objekt des aktiven Werkzeugs unter der Zelle entfernen.
func _remove_race_object(c: Vector2i) -> bool:
	var key: String = {"gate": "checkpoints", "boost": "boosts", "pu": "powerup_spots"}[tool]
	var arr: Array = meta.get(key, [])
	for i in range(arr.size() - 1, -1, -1):
		var hit := false
		if tool == "pu":
			hit = int(floor(float(arr[i][0]))) == c.x and int(floor(float(arr[i][1]))) == c.y
		else:
			hit = _rect_has_cell(arr[i], c)
		if hit:
			arr.remove_at(i)
			return true
	return false

func _toggle_powerup_spot(c: Vector2i) -> void:
	if not _remove_race_object(c):
		_list("powerup_spots").append([c.x, c.y])

## Laufrichtung umdrehen: Start-Tor bleibt, die übrigen Tore in umgekehrter Folge.
func _reverse_gates() -> void:
	var cps: Array = meta.get("checkpoints", [])
	if cps.size() < 3:
		_set_status("Zum Umdrehen braucht es mindestens 3 Tore.", true)
		return
	_push_undo()
	var rest := cps.slice(1)
	rest.reverse()
	meta["checkpoints"] = [cps[0]] + rest
	var forced := str(meta.get("race_dir", ""))
	if forced != "":
		meta["race_dir"] = {"E": "W", "W": "E", "N": "S", "S": "N"}.get(forced, "")
	_sync_controls()
	_changed()
	_set_status("Laufrichtung umgedreht. Spawns ggf. auf die andere Seite des Start-Tors setzen.", false)

func _clear_gates() -> void:
	if (meta.get("checkpoints", []) as Array).is_empty():
		return
	_push_undo()
	meta["checkpoints"] = []
	_changed()
	_set_status("Alle Tore gelöscht (Rückgängig holt sie zurück).", false)

# --- Prüfung -----------------------------------------------------------------

func _validate() -> void:
	if _info == null:
		return
	var spawns: Array[Vector2i] = []
	for y in range(map_h):
		for x in range(map_w):
			if cells[y][x] == "S":
				spawns.append(Vector2i(x, y))
	var lines: Array[String] = []
	lines.append("%d × %d Kacheln, %d Spawns, %d schräge Wände" % [map_w, map_h, spawns.size(), walls.size()])
	var ok := true
	if spawns.size() < 2:
		lines.append("⚠ Mindestens 2 Spawns setzen.")
		ok = false
	else:
		var grid := ArenaBuilder.build_grid(to_data())
		var reached := _reachable(grid, spawns[0])
		var missing := 0
		for s in spawns:
			if not reached.has(s):
				missing += 1
		if missing > 0:
			lines.append("⚠ %d Spawn(s) vom ersten Spawn aus nicht erreichbar." % missing)
			ok = false
	var bad_ramps := _ramp_problems()
	if bad_ramps > 0:
		lines.append("⚠ %d Rampe(n) führen nicht höher (Ende ohne Erhöhung)." % bad_ramps)
	var race_warn := _race_problems(lines, spawns)
	if ok:
		lines.append("✓ Alle Spawns erreichbar.")
	_info.text = "\n".join(lines)
	_info.add_theme_color_override("font_color", Color(0.75, 1.0, 0.75) if ok and bad_ramps == 0 and not race_warn else Color(1.0, 0.8, 0.45))

## Wettrennen-Prüfung: Anzahl Tore, Startpfeil, erreichbare Tore. true = Warnung.
func _race_problems(lines: Array[String], spawns: Array[Vector2i]) -> bool:
	var cps: Array = meta.get("checkpoints", [])
	var boosts: Array = meta.get("boosts", [])
	var pus: Array = meta.get("powerup_spots", [])
	var want_race := bool(meta.get("race", false))
	if cps.is_empty() and boosts.is_empty() and pus.is_empty() and not want_race:
		return false
	var warn := false
	var dir := ArenaMaps.race_start_dir(meta)
	var arrow: String = DIR_ARROWS.get(_dir_key(dir), "→")
	lines.append("Wettrennen: %d Tore, Startpfeil %s, %d Booster, %d Powerup-Punkte" % [cps.size(), arrow, boosts.size(), pus.size()])
	if cps.size() < 2:
		lines.append("⚠ Mindestens 2 Tore setzen (Tor 1 = Start und Ziel).")
		return true
	if spawns.is_empty():
		return warn
	var grid := ArenaBuilder.build_grid(to_data())
	var reached := _reachable(grid, spawns[0])
	var bad: Array[String] = []
	for i in range(cps.size()):
		var r: Array = cps[i]
		var any := false
		for y in range(int(minf(float(r[1]), float(r[3]))), int(maxf(float(r[1]), float(r[3])))):
			for x in range(int(minf(float(r[0]), float(r[2]))), int(maxf(float(r[0]), float(r[2])))):
				if reached.has(Vector2i(x, y)):
					any = true
		if not any:
			bad.append(str(i + 1))
	if not bad.is_empty():
		lines.append("⚠ Tor %s nicht erreichbar." % ", ".join(bad))
		warn = true
	return warn

static func _dir_key(d: Vector2) -> String:
	for k in ArenaMaps.RACE_DIRS.keys():
		if (ArenaMaps.RACE_DIRS[k] as Vector2).is_equal_approx(d):
			return k
	return "E"

## Erreichbare Zellen wie bei der Bot-Wegsuche (laufen, Rampen, 1 Schicht springen).
func _reachable(grid: ArenaGrid, start: Vector2i) -> Dictionary:
	var height := {start: 0.0}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			# Loch von einer Kachel: drüberspringen.
			if grid.is_hole(n):
				n += d
				if grid.is_hole(n):
					continue
			if height.has(n):
				continue
			var nz := grid.reach_height(n, float(height[c]), ArenaBot.JUMPABLE_TOP)
			if nz < 0.0:
				continue
			height[n] = nz
			queue.append(n)
	return height

func _ramp_problems() -> int:
	var count := 0
	for y in range(map_h):
		for x in range(map_w):
			var ch: String = cells[y][x]
			if not ArenaMaps.RAMP_DIRS.has(ch):
				continue
			var d: Vector2i = ArenaMaps.RAMP_DIRS[ch]
			var nxt := Vector2i(x, y) + d
			if _in_map(nxt) and cells[nxt.y][nxt.x] == ch:
				continue
			var top_ch: String = cells[nxt.y][nxt.x] if _in_map(nxt) else "."
			if not ArenaMaps.BLOCK_HEIGHTS.has(top_ch) or ArenaMaps.BLOCK_BOTTOMS.has(top_ch) or top_ch == "x":
				count += 1
	return count

# --- Speichern / Laden ---------------------------------------------------------

func _save() -> bool:
	meta["name"] = _name_edit.text.strip_edges() if not _name_edit.text.strip_edges().is_empty() else "Eigene Karte"
	if map_id.is_empty() or not ArenaMaps.is_custom(map_id):
		map_id = ArenaMaps.make_custom_id(str(meta["name"]))
	var err := ArenaMaps.save_custom(map_id, to_data())
	if err != OK:
		_set_status("Speichern fehlgeschlagen (Fehler %d)." % err, true)
		return false
	_dirty = false
	_refresh_load_list()
	_set_status("Gespeichert als %s." % map_id.trim_prefix(ArenaMaps.CUSTOM_PREFIX), false)
	return true

func _refresh_load_list() -> void:
	if _load_opt == null:
		return
	_load_opt.clear()
	for id in ArenaMaps.custom_ids():
		if id.begins_with("__"):
			continue
		_load_opt.add_item(ArenaMaps.display_name(id))
		_load_opt.set_item_metadata(_load_opt.item_count - 1, {"id": id, "copy": false})
	# Rennstrecke zuerst: Kopie bearbeiten, Haken "Im Wettrennen verwenden".
	for race_id in ArenaMaps.RACE_BUILTIN_MAPS:
		_load_opt.add_item("Vorlage: %s (Wettrennen)" % ArenaMaps.display_name(race_id))
		_load_opt.set_item_metadata(_load_opt.item_count - 1, {"id": race_id, "copy": true})
	for id in ArenaMaps.MAP_IDS:
		_load_opt.add_item("Vorlage: %s" % ArenaMaps.display_name(id))
		_load_opt.set_item_metadata(_load_opt.item_count - 1, {"id": id, "copy": true})

func _set_status(text: String, error: bool) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5) if error else Color(0.8, 0.9, 1.0))

# --- Oberfläche --------------------------------------------------------------

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.08, 0.98)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 0)
	root.add_child(hbox)

	var side_scroll := ScrollContainer.new()
	side_scroll.custom_minimum_size = Vector2(330, 0)
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hbox.add_child(side_scroll)
	var side_margin := MarginContainer.new()
	side_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m in ["left", "right", "top", "bottom"]:
		side_margin.add_theme_constant_override("margin_" + m, 12)
	side_scroll.add_child(side_margin)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	side_margin.add_child(side)

	var title := Label.new()
	title.text = "KARTENEDITOR (ARENA)"
	title.add_theme_font_size_override("font_size", UiTheme.FS_XL)
	title.add_theme_color_override("font_color", Color(0.5, 0.95, 1.0))
	side.add_child(title)
	var top_row := HBoxContainer.new()
	side.add_child(top_row)
	var test_btn := _button("TESTEN", func(): _on_test(), true)
	test_btn.tooltip_text = "Speichert und startet eine Arena-Runde auf dieser Karte (Spieler und Bots wie in der letzten Lobby). ESC → Hauptmenü beendet den Test."
	test_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(test_btn)
	var close_btn := _button("SCHLIESSEN", func(): close_editor())
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(close_btn)
	side.add_child(_button("Zum Seitenansicht-Editor", func():
		_store_state()
		visible = false
		side_editor_requested.emit()
	))

	# Datei
	_section(side, "Karte")
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name der Karte"
	_name_edit.text_changed.connect(func(t): meta["name"] = t; _dirty = true)
	side.add_child(_name_edit)
	var load_row := HBoxContainer.new()
	side.add_child(load_row)
	_load_opt = OptionButton.new()
	_load_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_opt.clip_text = true
	load_row.add_child(_load_opt)
	load_row.add_child(_button("Laden", func():
		if _load_opt.selected < 0:
			return
		var md: Dictionary = _load_opt.get_item_metadata(_load_opt.selected)
		_load_map(str(md["id"]), bool(md["copy"]))
		_set_status("Vorlage geladen. Speichern legt eine eigene Karte an." if md["copy"] else "Geladen.", false)
	))
	var file_row := HBoxContainer.new()
	side.add_child(file_row)
	file_row.add_child(_button("Neu", func():
		_push_undo()
		_new_map(int(_w_spin.value), int(_h_spin.value))
		_sync_controls()
		_fit_view()
		_validate()
		_set_status("Neue Karte.", false)
	))
	file_row.add_child(_button("Speichern", func(): _save(), true))
	_delete_btn = _button("Löschen", func(): _on_delete())
	file_row.add_child(_delete_btn)
	_pool_check = CheckBox.new()
	_pool_check.text = "Im Zufallspool der Arena"
	_pool_check.tooltip_text = "Gespeicherte Karten mit Haken kommen in die zufällige Kartenauswahl der Arena (online schickt der Host die Karte mit)."
	_pool_check.toggled.connect(func(on): meta["in_pool"] = on; _dirty = true)
	side.add_child(_pool_check)

	# Größe und Aussehen
	_section(side, "Größe und Aussehen")
	var size_row := HBoxContainer.new()
	side.add_child(size_row)
	_w_spin = _spin(MIN_W, MAX_W)
	_h_spin = _spin(MIN_H, MAX_H)
	size_row.add_child(_small_label("B"))
	size_row.add_child(_w_spin)
	size_row.add_child(_small_label("H"))
	size_row.add_child(_h_spin)
	size_row.add_child(_button("Ändern", func():
		_resize(int(_w_spin.value), int(_h_spin.value))
	))
	var theme_row := HBoxContainer.new()
	side.add_child(theme_row)
	theme_row.add_child(_small_label("Stil"))
	var theme_opt := OptionButton.new()
	theme_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t in THEMES:
		theme_opt.add_item(t[0])
	theme_opt.item_selected.connect(func(i):
		_apply_theme_from(THEMES[i][1])
		_sync_controls()
		_dirty = true
	)
	theme_row.add_child(theme_opt)
	var tex_row := HBoxContainer.new()
	side.add_child(tex_row)
	_floor_tex_opt = _option(FLOOR_TEXES, func(i): meta["floor_tex"] = FLOOR_TEXES[i]; _dirty = true)
	_wall_tex_opt = _option(WALL_TEXES, func(i): meta["wall_tex"] = WALL_TEXES[i]; _dirty = true)
	tex_row.add_child(_small_label("Boden"))
	tex_row.add_child(_floor_tex_opt)
	tex_row.add_child(_small_label("Mauer"))
	tex_row.add_child(_wall_tex_opt)
	var edge_row := HBoxContainer.new()
	side.add_child(edge_row)
	var edge_names: Array = []
	for e in EDGE_ITEMS:
		edge_names.append(e[1])
	_edge_opt = _option(edge_names, func(i):
		if str(EDGE_ITEMS[i][0]).is_empty():
			meta.erase("abyss")
		else:
			meta["abyss"] = EDGE_ITEMS[i][0]
		_dirty = true
		_canvas.queue_redraw()
	)
	_edge_opt.tooltip_text = "Offener Rand: keine Randmauer, außerhalb der Karte ist Abgrund. Der Hintergrund ist auch unter Löchern zu sehen."
	edge_row.add_child(_small_label("Rand"))
	edge_row.add_child(_edge_opt)
	var col_row := HBoxContainer.new()
	side.add_child(col_row)
	_floor_col = ColorPickerButton.new()
	_floor_col.custom_minimum_size = Vector2(60, 28)
	_floor_col.color_changed.connect(func(c): meta["floor"] = c; _dirty = true; _canvas.queue_redraw())
	_wall_col = ColorPickerButton.new()
	_wall_col.custom_minimum_size = Vector2(60, 28)
	_wall_col.color_changed.connect(func(c): meta["wall"] = c; _dirty = true)
	col_row.add_child(_small_label("Bodenfarbe"))
	col_row.add_child(_floor_col)
	col_row.add_child(_small_label("Mauerfarbe"))
	col_row.add_child(_wall_col)

	# Werkzeuge
	_section(side, "Werkzeug")
	var tools_row := HBoxContainer.new()
	side.add_child(tools_row)
	var tool_group := ButtonGroup.new()
	for t in [["brush", "Pinsel (B)"], ["rect", "Rechteck (R)"], ["fill", "Füllen (F)"], ["wall", "Schräg (W)"]]:
		var b := _toggle(t[1], tool_group, func(): _set_tool(t[0]))
		tools_row.add_child(b)
		_tool_btns[t[0]] = b
	var brush_row := HBoxContainer.new()
	side.add_child(brush_row)
	brush_row.add_child(_small_label("Pinsel"))
	_brush_opt = _option(["1×1", "3×3", "5×5"], func(i): brush_size = i + 1)
	brush_row.add_child(_brush_opt)
	brush_row.add_child(_small_label("Symmetrie"))
	_sym_opt = _option(SYM_NAMES, func(i): symmetry = i; _canvas.queue_redraw())
	brush_row.add_child(_sym_opt)

	_section(side, "Kacheln (links malen, rechts radieren)")
	var grid := GridContainer.new()
	grid.columns = 2
	side.add_child(grid)
	var pal_group := ButtonGroup.new()
	for e in PALETTE:
		var ch: String = e[0]
		var b := _toggle(e[1], pal_group, func():
			paint_char = ch
			if tool == "wall" or RACE_TOOLS.has(tool):
				_set_tool("brush")
		)
		b.tooltip_text = e[3]
		b.icon = _swatch(e[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
		_palette_btns[ch] = b
	var ramp_row := HBoxContainer.new()
	side.add_child(ramp_row)
	ramp_row.add_child(_small_label("Rampe steigt"))
	var ramp_group := ButtonGroup.new()
	for r in [["E", "→"], ["W", "←"], ["N", "↑"], ["S", "↓"]]:
		var b := _toggle(r[1], ramp_group, func(): ramp_dir = r[0]; paint_char = "R"; _palette_btns["R"].button_pressed = true)
		ramp_row.add_child(b)
		_ramp_btns[r[0]] = b
	var wall_row := HBoxContainer.new()
	side.add_child(wall_row)
	wall_row.add_child(_small_label("Schräge Wand"))
	var wh_group := ButtonGroup.new()
	for wh in WALL_HEIGHTS:
		var b := _toggle(wh[1], wh_group, func(): wall_height = wh[0]; _set_tool("wall"))
		wall_row.add_child(b)
		_wallh_btns[wh[0]] = b

	# Felsen
	_section(side, "Felsen (zerstörbar)")
	var rock_tool := _toggle("Felspinsel (G)", tool_group, func(): _set_tool("rock"))
	rock_tool.tooltip_text = "Links malen setzt Fels, rechts radiert. Breite und Höhe unten. Felsen lassen sich im Spiel zerschießen und sprengen."
	rock_tool.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(rock_tool)
	_tool_btns["rock"] = rock_tool
	var rsize_row := HBoxContainer.new()
	side.add_child(rsize_row)
	rsize_row.add_child(_small_label("Breite"))
	var rslider := HSlider.new()
	rslider.min_value = 0.5
	rslider.max_value = 6.0
	rslider.step = 0.25
	rslider.value = rock_radius
	rslider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rslider.tooltip_text = "Pinselradius in Kacheln (Mausrad mit Strg ändert ihn auch)."
	rslider.value_changed.connect(func(vv): rock_radius = vv; _update_rock_label(); _canvas.queue_redraw())
	rsize_row.add_child(rslider)
	_rock_size_label = _small_label("")
	rsize_row.add_child(_rock_size_label)
	var rlvl_row := HBoxContainer.new()
	side.add_child(rlvl_row)
	rlvl_row.add_child(_small_label("Höhe"))
	var rl_group := ButtonGroup.new()
	for lv in [[1, "niedrig"], [2, "halb"], [3, "hoch"]]:
		var b := _toggle(lv[1], rl_group, func(): rock_level = lv[0]; _set_tool("rock"))
		rlvl_row.add_child(b)
		_rock_lvl_btns[lv[0]] = b
	var rmat_row := HBoxContainer.new()
	side.add_child(rmat_row)
	rmat_row.add_child(_small_label("Gestein"))
	var mat_names: Array = []
	for m in ROCK_MATS:
		mat_names.append(m[1])
	_rock_mat_opt = _option(mat_names, func(i):
		if str(ROCK_MATS[i][0]).is_empty():
			meta.erase("rock_mat")
		else:
			meta["rock_mat"] = ROCK_MATS[i][0]
		_dirty = true
		_canvas.queue_redraw()
	)
	_rock_mat_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rmat_row.add_child(_rock_mat_opt)
	rmat_row.add_child(_button("Alle löschen", func():
		_push_undo()
		meta.erase("rock_stamps")
		_changed()
	))
	_update_rock_label()

	# Wettrennen
	_section(side, "Wettrennen")
	var race_tools := HBoxContainer.new()
	side.add_child(race_tools)
	for t in [["gate", "Tor (T)", "Tore der Reihe nach als Rechteck quer über die Strecke ziehen. Tor 1 ist Start und Ziel. Rechtsklick löscht ein Tor."],
			["boost", "Booster", "Booster-Feld als Rechteck ziehen, schiebt in die gewählte Richtung. Rechtsklick löscht."],
			["pu", "Powerup", "Klick setzt oder entfernt einen Powerup-Punkt (im Rennen erscheint dort eine Kiste)."]]:
		var b := _toggle(t[1], tool_group, func(): _set_tool(t[0]))
		b.tooltip_text = t[2]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		race_tools.add_child(b)
		_tool_btns[t[0]] = b
	var boost_row := HBoxContainer.new()
	side.add_child(boost_row)
	boost_row.add_child(_small_label("Booster schiebt"))
	var boost_group := ButtonGroup.new()
	for bd in BOOST_DIRS:
		var b := _toggle(DIR_ARROWS[bd.to_upper()], boost_group, func(): boost_dir = bd; _set_tool("boost"))
		boost_row.add_child(b)
		_boost_btns[bd] = b
	var dir_row := HBoxContainer.new()
	side.add_child(dir_row)
	dir_row.add_child(_small_label("Startpfeil"))
	var dir_names: Array = []
	for it in RACE_DIR_ITEMS:
		dir_names.append(it[1])
	_race_dir_opt = _option(dir_names, func(i):
		_push_undo()
		if str(RACE_DIR_ITEMS[i][0]).is_empty():
			meta.erase("race_dir")
		else:
			meta["race_dir"] = RACE_DIR_ITEMS[i][0]
		_changed()
	)
	_race_dir_opt.tooltip_text = "Richtung des Pfeils am Start-Tor. Automatisch: quer durchs Start-Tor zur Seite, auf der Tor 2 liegt."
	_race_dir_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir_row.add_child(_race_dir_opt)
	var gate_row := HBoxContainer.new()
	side.add_child(gate_row)
	gate_row.add_child(_button("Richtung umdrehen", func(): _reverse_gates()))
	gate_row.add_child(_button("Tore löschen", func(): _clear_gates()))
	_race_check = CheckBox.new()
	_race_check.text = "Im Wettrennen verwenden"
	_race_check.tooltip_text = "Gespeicherte Karten mit Haken und mindestens 2 Toren ersetzen in der Challenge Wettrennen den Standard-Rundkurs (mehrere: zufällig). TESTEN spielt eine Karte mit Toren immer als Wettrennen."
	_race_check.toggled.connect(func(on): meta["race"] = on; _dirty = true; _validate())
	side.add_child(_race_check)

	var undo_row := HBoxContainer.new()
	side.add_child(undo_row)
	undo_row.add_child(_button("Rückgängig", func(): undo()))
	undo_row.add_child(_button("Wiederholen", func(): redo()))

	_section(side, "Prüfung")
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_info)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_status)

	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", UiTheme.FS_S)
	help.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	help.text = "Mausrad zoomt, mittlere Maustaste oder Leertaste + Ziehen verschiebt. Schräge Wände: von Ecke zu Ecke ziehen, Rechtsklick auf eine Wand löscht sie. Rampen: eine Reihe gleicher Pfeile, die an einer Erhöhung endet. Wettrennen: Tore der Reihe nach quer über die Strecke ziehen, Tor 1 ist Start und Ziel, der goldene Pfeil zeigt die Laufrichtung."
	side.add_child(help)


	_canvas = Control.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.focus_mode = Control.FOCUS_CLICK
	_canvas.draw.connect(_draw_canvas)
	_canvas.gui_input.connect(_canvas_input)
	_canvas.mouse_exited.connect(func(): _hover = Vector2i(-1, -1); _canvas.queue_redraw())
	hbox.add_child(_canvas)

	_tool_btns["brush"].button_pressed = true
	_palette_btns["#"].button_pressed = true
	paint_char = "#"
	_ramp_btns["E"].button_pressed = true
	_wallh_btns["#"].button_pressed = true
	_boost_btns["e"].button_pressed = true
	_rock_lvl_btns[2].button_pressed = true

func _section(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.FS_M)
	l.add_theme_color_override("font_color", UiTheme.GOLD)
	parent.add_child(l)

func _small_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.FS_S)
	return l

func _button(text: String, cb: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	WorkshopStyle.style_button(b, primary, 14)
	b.pressed.connect(func():
		SoundManager.play_sound("click")
		cb.call()
	)
	return b

func _toggle(text: String, group: ButtonGroup, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	WorkshopStyle.style_button(b, false, UiTheme.FS_S)
	b.pressed.connect(cb)
	return b

func _option(items: Array, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.focus_mode = Control.FOCUS_NONE
	o.item_selected.connect(cb)
	return o

func _spin(lo: int, hi: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.custom_minimum_size = Vector2(70, 0)
	return s

func _swatch(c: Color) -> Texture2D:
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)

func _set_tool(t: String) -> void:
	tool = t
	if _tool_btns.has(t):
		_tool_btns[t].button_pressed = true
	_canvas.queue_redraw()

func _sync_controls() -> void:
	if _name_edit == null:
		return
	_name_edit.text = str(meta.get("name", ""))
	_w_spin.value = map_w
	_h_spin.value = map_h
	_pool_check.set_pressed_no_signal(bool(meta.get("in_pool", false)))
	_floor_tex_opt.select(maxi(0, FLOOR_TEXES.find(str(meta.get("floor_tex", "grass")))))
	_wall_tex_opt.select(maxi(0, WALL_TEXES.find(str(meta.get("wall_tex", "brick")))))
	var edge_i := 0
	for i in range(EDGE_ITEMS.size()):
		if EDGE_ITEMS[i][0] == str(meta.get("abyss", "")):
			edge_i = i
	_edge_opt.select(edge_i)
	_floor_col.color = meta.get("floor", Color(0.4, 0.6, 0.3))
	_wall_col.color = meta.get("wall", Color(0.6, 0.6, 0.6))
	_race_check.set_pressed_no_signal(bool(meta.get("race", false)))
	var rd := 0
	for i in range(RACE_DIR_ITEMS.size()):
		if RACE_DIR_ITEMS[i][0] == str(meta.get("race_dir", "")):
			rd = i
	_race_dir_opt.select(rd)
	var rm := 0
	for i in range(ROCK_MATS.size()):
		if ROCK_MATS[i][0] == str(meta.get("rock_mat", "")):
			rm = i
	_rock_mat_opt.select(rm)
	_delete_armed = false
	_delete_btn.text = "Löschen"

func _on_delete() -> void:
	if map_id.is_empty() or not ArenaMaps.is_custom(map_id):
		_set_status("Diese Karte ist nicht gespeichert.", true)
		return
	if not _delete_armed:
		_delete_armed = true
		_delete_btn.text = "Wirklich?"
		return
	ArenaMaps.delete_custom(map_id)
	_set_status("Gelöscht: %s" % str(meta.get("name", map_id)), false)
	map_id = ""
	_refresh_load_list()
	_delete_armed = false
	_delete_btn.text = "Löschen"

func _on_test() -> void:
	if not _save():
		return
	_store_state()
	visible = false
	test_requested.emit(map_id)

# --- Ansicht -------------------------------------------------------------------

func _fit_view() -> void:
	if _canvas == null or map_w == 0:
		return
	var size := _canvas.size
	if size.x < 10.0:
		size = get_viewport().get_visible_rect().size - Vector2(330, 0)
	_zoom = clampf(minf((size.x - 40.0) / map_w, (size.y - 40.0) / map_h), 4.0, 48.0)
	_pan = (size - Vector2(map_w, map_h) * _zoom) * 0.5
	_canvas.queue_redraw()

func _to_cell(p: Vector2) -> Vector2i:
	var t := (p - _pan) / _zoom
	return Vector2i(int(floor(t.x)), int(floor(t.y)))

func _to_tiles(p: Vector2) -> Vector2:
	return (p - _pan) / _zoom

func _to_corner(p: Vector2) -> Vector2i:
	var t := _to_tiles(p)
	return Vector2i(clampi(int(round(t.x)), 0, map_w), clampi(int(round(t.y)), 0, map_h))

func _canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed and tool == "rock" and mb.ctrl_pressed:
				rock_radius = clampf(rock_radius + (0.25 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -0.25), 0.5, 6.0)
				_update_rock_label()
				_canvas.queue_redraw()
				return
			if mb.pressed:
				var f := 1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
				var before := _to_tiles(mb.position)
				_zoom = clampf(_zoom * f, 3.0, 64.0)
				_pan = mb.position - before * _zoom
				_canvas.queue_redraw()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE or (mb.button_index == MOUSE_BUTTON_LEFT and _space_down):
			_panning = mb.pressed
			return
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			var erase := mb.button_index == MOUSE_BUTTON_RIGHT
			if mb.pressed:
				_begin_action(mb.position, erase)
			else:
				_end_action(mb.position)
			return
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _panning:
			_pan += mm.relative
			_canvas.queue_redraw()
			return
		_hover = _to_cell(mm.position)
		_hover_corner = _to_corner(mm.position)
		_rock_tiles = _to_tiles(mm.position)
		if _painting and tool == "brush":
			_paint_at(_hover, "." if _erasing else _current_char())
			_changed()
		elif _painting and tool == "rock":
			_rock_stroke(_rock_tiles)
		_canvas.queue_redraw()

func _begin_action(pos: Vector2, erase: bool) -> void:
	var c := _to_cell(pos)
	_erasing = erase
	if tool == "rock":
		_push_undo()
		_painting = true
		_rock_last = Vector2(-999, -999)
		_rock_stroke(_to_tiles(pos))
		return
	if tool == "wall":
		if erase:
			_push_undo()
			if _remove_wall_near(_to_tiles(pos)):
				_changed()
			else:
				_undo.pop_back()
			return
		_wall_start = _to_corner(pos)
		return
	if not _in_map(c):
		return
	_push_undo()
	if RACE_TOOLS.has(tool):
		if erase:
			if _remove_race_object(c):
				_changed()
			else:
				_undo.pop_back()
		elif tool == "pu":
			_toggle_powerup_spot(c)
			_changed()
		else:
			_drag_start = c
		return
	var ch := "." if erase else _current_char()
	match tool:
		"brush":
			_painting = true
			_paint_at(c, ch)
			_changed()
		"rect":
			_drag_start = c
		"fill":
			_flood(c, ch)
			_changed()

func _end_action(pos: Vector2) -> void:
	if tool == "wall" and _wall_start.x >= 0:
		var end := _to_corner(pos)
		if end != _wall_start:
			_push_undo()
			_add_wall(_wall_start, end)
			_changed()
		_wall_start = Vector2i(-1, -1)
	elif (tool == "gate" or tool == "boost") and _drag_start.x >= 0:
		var c := _to_cell(pos)
		c = Vector2i(clampi(c.x, 0, map_w - 1), clampi(c.y, 0, map_h - 1))
		_add_race_rect(_drag_start, c)
		_drag_start = Vector2i(-1, -1)
		_changed()
	elif tool == "rect" and _drag_start.x >= 0:
		var c := _to_cell(pos)
		c = Vector2i(clampi(c.x, 0, map_w - 1), clampi(c.y, 0, map_h - 1))
		_fill_rect(_drag_start, c, "." if _erasing else _current_char())
		_drag_start = Vector2i(-1, -1)
		_changed()
	_painting = false
	_canvas.queue_redraw()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.keycode == KEY_SPACE:
			_space_down = k.pressed
		if not k.pressed or k.echo:
			return
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is SpinBox or (focus != null and focus.get_parent() is SpinBox):
			if k.keycode == KEY_ESCAPE:
				focus.release_focus()
				get_viewport().set_input_as_handled()
			return
		var handled := true
		if k.ctrl_pressed and k.keycode == KEY_Z:
			if k.shift_pressed:
				redo()
			else:
				undo()
		elif k.ctrl_pressed and k.keycode == KEY_Y:
			redo()
		elif k.ctrl_pressed and k.keycode == KEY_S:
			_save()
		elif k.keycode == KEY_B:
			_set_tool("brush")
		elif k.keycode == KEY_R:
			_set_tool("rect")
		elif k.keycode == KEY_F:
			_set_tool("fill")
		elif k.keycode == KEY_W:
			_set_tool("wall")
		elif k.keycode == KEY_T:
			_set_tool("gate")
		elif k.keycode == KEY_G:
			_set_tool("rock")
		elif k.keycode == KEY_ESCAPE:
			close_editor()
		elif k.keycode == KEY_SPACE:
			pass
		else:
			handled = false
		if handled:
			get_viewport().set_input_as_handled()

func _char_color(ch: String) -> Color:
	if ArenaMaps.RAMP_DIRS.has(ch):
		return PALETTE[10][2]
	for e in PALETTE:
		if e[0] == ch:
			return e[2]
	return Color.MAGENTA

func _draw_canvas() -> void:
	var font := ThemeDB.fallback_font
	var z := _zoom
	var floor_c: Color = meta.get("floor", PALETTE[0][2])
	floor_c = floor_c.darkened(0.35)
	_canvas.draw_rect(Rect2(_pan - Vector2(6, 6), Vector2(map_w, map_h) * z + Vector2(12, 12)), Color(0.18, 0.18, 0.22))
	for y in range(map_h):
		for x in range(map_w):
			var ch: String = cells[y][x]
			var r := Rect2(_pan + Vector2(x, y) * z, Vector2(z, z))
			var col := floor_c if ch == "." or ch == "S" else _char_color(ch)
			if (x + y) % 2 == 0:
				col = col.darkened(0.05)
			_canvas.draw_rect(r, col)
			if ch == "S":
				_canvas.draw_circle(r.get_center(), z * 0.36, PALETTE[5][2])
			elif ch == "x":
				_canvas.draw_line(r.position + Vector2(2, 2), r.end - Vector2(2, 2), Color(0.4, 0.22, 0.08), maxf(1.0, z * 0.08))
				_canvas.draw_line(Vector2(r.position.x + 2, r.end.y - 2), Vector2(r.end.x - 2, r.position.y + 2), Color(0.4, 0.22, 0.08), maxf(1.0, z * 0.08))
			elif ch == "=":
				for k in range(1, 3):
					var yy := r.position.y + r.size.y * k / 3.0
					_canvas.draw_line(Vector2(r.position.x, yy), Vector2(r.end.x, yy), Color(0.35, 0.22, 0.1), 1.0)
			elif ArenaMaps.RAMP_DIRS.has(ch):
				var d: Vector2 = Vector2(ArenaMaps.RAMP_DIRS[ch])
				var c := r.get_center()
				var tip := c + d * z * 0.36
				var side := Vector2(-d.y, d.x) * z * 0.22
				_canvas.draw_colored_polygon(PackedVector2Array([tip, c - d * z * 0.1 + side, c - d * z * 0.1 - side]), Color(0.25, 0.2, 0.12))
				_canvas.draw_line(c - d * z * 0.36, c, Color(0.25, 0.2, 0.12), maxf(1.0, z * 0.1))
			elif z >= 14.0 and ArenaMaps.BLOCK_HEIGHTS.has(ch):
				var lv := int(round(float(ArenaMaps.BLOCK_HEIGHTS[ch]) / ArenaMode.BAND_H))
				_canvas.draw_string(font, r.position + Vector2(z * 0.32, z * 0.72), str(lv), HORIZONTAL_ALIGNMENT_LEFT, -1, int(z * 0.5), Color(0, 0, 0, 0.55))
	# Raster
	if z >= 8.0:
		var gc := Color(0, 0, 0, 0.18)
		for x in range(map_w + 1):
			_canvas.draw_line(_pan + Vector2(x * z, 0), _pan + Vector2(x * z, map_h * z), gc, 1.0)
		for y in range(map_h + 1):
			_canvas.draw_line(_pan + Vector2(0, y * z), _pan + Vector2(map_w * z, y * z), gc, 1.0)
	# Symmetrie-Achsen
	var axis_c := Color(1, 0.4, 0.9, 0.5)
	if symmetry == 1 or symmetry == 3:
		_canvas.draw_dashed_line(_pan + Vector2(map_w * z * 0.5, 0), _pan + Vector2(map_w * z * 0.5, map_h * z), axis_c, 2.0, 8.0)
	if symmetry == 2 or symmetry == 3:
		_canvas.draw_dashed_line(_pan + Vector2(0, map_h * z * 0.5), _pan + Vector2(map_w * z, map_h * z * 0.5), axis_c, 2.0, 8.0)
	if symmetry == 4:
		_canvas.draw_circle(_pan + Vector2(map_w, map_h) * z * 0.5, 5.0, axis_c)
	# Schräge Wände
	for w in walls:
		var wc := _char_color(str(w[4])).lightened(0.15)
		_canvas.draw_line(_pan + Vector2(w[0], w[1]) * z, _pan + Vector2(w[2], w[3]) * z, wc, maxf(3.0, z * 0.8))
	_draw_rocks(z)
	_draw_race_objects(font, z)
	# Vorschau
	if tool == "rock" and _rock_tiles.x > -1.0:
		for p in _sym_points(_rock_tiles):
			_canvas.draw_arc(_pan + p * z, rock_radius * z, 0.0, TAU, 48, Color(1, 0.85, 0.5, 0.9), 2.0)
	if tool == "wall":
		if _hover_corner.x >= 0:
			_canvas.draw_circle(_pan + Vector2(_hover_corner) * z, maxf(3.0, z * 0.18), Color(1, 1, 1, 0.8))
		if _wall_start.x >= 0 and _hover_corner.x >= 0:
			_canvas.draw_line(_pan + Vector2(_wall_start) * z, _pan + Vector2(_hover_corner) * z, Color(1, 1, 1, 0.7), maxf(3.0, z * 0.8))
	elif (tool == "rect" or tool == "gate" or tool == "boost") and _drag_start.x >= 0 and _hover.x >= 0:
		var a := Vector2(mini(_drag_start.x, _hover.x), mini(_drag_start.y, _hover.y))
		var b := Vector2(maxi(_drag_start.x, _hover.x) + 1, maxi(_drag_start.y, _hover.y) + 1)
		var pc := Color(1, 1, 1, 0.9)
		if tool == "gate":
			pc = GATE_COLOR
		elif tool == "boost":
			pc = BOOST_COLOR
		_canvas.draw_rect(Rect2(_pan + a * z, (b - a) * z), pc, false, 2.0)
	elif RACE_TOOLS.has(tool) and _in_map(_hover):
		_canvas.draw_rect(Rect2(_pan + Vector2(_hover) * z, Vector2(z, z)), Color(1, 1, 1, 0.85), false, 2.0)
	elif _in_map(_hover):
		var r := brush_size - 1 if tool == "brush" else 0
		for s in _sym_cells(_hover):
			var sc: Vector2i = s[0]
			_canvas.draw_rect(Rect2(_pan + Vector2(sc - Vector2i(r, r)) * z, Vector2(r * 2 + 1, r * 2 + 1) * z), Color(1, 1, 1, 0.85), false, 2.0)
	if _in_map(_hover):
		var ch: String = cells[_hover.y][_hover.x]
		var txt := "%d, %d  %s" % [_hover.x, _hover.y, _cell_name(ch)]
		_canvas.draw_string(font, Vector2(12, _canvas.size.y - 12), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.9, 0.95, 1.0))

func _update_rock_label() -> void:
	if _rock_size_label != null:
		_rock_size_label.text = str(snappedf(rock_radius, 0.25))

## Spiegelpunkte eines Punkts in Kachelkoordinaten (Symmetrie-Einstellung).
func _sym_points(p: Vector2) -> Array:
	var out: Array = [p]
	var mx := float(map_w) - p.x
	var my := float(map_h) - p.y
	match symmetry:
		1:
			out.append(Vector2(mx, p.y))
		2:
			out.append(Vector2(p.x, my))
		3:
			out.append(Vector2(mx, p.y))
			out.append(Vector2(p.x, my))
			out.append(Vector2(mx, my))
		4:
			out.append(Vector2(mx, my))
	return out

## Pinselstrich: setzt Stempel im Abstand eines halben Radius, rechts
## radiert alle Stempel im Pinselkreis.
func _rock_stroke(p: Vector2) -> void:
	if p.x < 0.0 or p.y < 0.0 or p.x > map_w or p.y > map_h:
		return
	if _rock_last.distance_to(p) < maxf(0.25, rock_radius * 0.45):
		return
	_rock_last = p
	var list: Array = (meta.get("rock_stamps", []) as Array).duplicate()
	for q in _sym_points(p):
		var qp: Vector2 = q
		if _erasing:
			var keep: Array = []
			for st in list:
				if Vector2(float(st[0]), float(st[1])).distance_to(qp) > rock_radius:
					keep.append(st)
			list = keep
		else:
			list.append([snappedf(qp.x, 0.05), snappedf(qp.y, 0.05), rock_radius, rock_level])
	if list.is_empty():
		meta.erase("rock_stamps")
	else:
		meta["rock_stamps"] = list
	_changed()

## Felsen als Voxelvorschau (4 x 4 je Kachel), dunkler je höher.
func _draw_rocks(z: float) -> void:
	if (meta.get("rock_stamps", []) as Array).is_empty():
		return
	if _rock_field_dirty:
		_rock_field = ArenaRocksScript.generate(meta, map_w, map_h)
		_rock_field_dirty = false
	var vpt: int = ArenaRocksScript.VPT
	var vw := map_w * vpt
	var vz := z / float(vpt)
	var tmp := {"floor_tex": meta.get("floor_tex", "grass"), "rock_mat": meta.get("rock_mat", "")}
	var mat: Dictionary = ArenaRocksScript.MATERIALS[ArenaRocksScript.material_for(tmp)]
	var strata: Array = mat["strata"]
	for i in range(_rock_field.size()):
		var l: int = _rock_field[i]
		if l == 0:
			continue
		var vx := i % vw
		var vy := i / vw
		var cell := Vector2i(vx / vpt, vy / vpt)
		var ch: String = cells[cell.y][cell.x] if _in_map(cell) else "."
		if ch != "." :
			continue
		var c: Color = strata[mini(l - 1, strata.size() - 1)]
		c = c.lightened(0.12 * float(l - 1))
		_canvas.draw_rect(Rect2(_pan + Vector2(vx, vy) * vz, Vector2(vz, vz)), c)

## Tore (nummeriert, Tor 1 = Start/Ziel mit Pfeil), Booster und Powerup-Punkte.
func _draw_race_objects(font: Font, z: float) -> void:
	var lw := maxf(2.0, z * 0.14)
	for b in meta.get("boosts", []):
		var r := _canvas_rect(b)
		_canvas.draw_rect(r, Color(BOOST_COLOR.r, BOOST_COLOR.g, BOOST_COLOR.b, 0.22))
		_canvas.draw_rect(r, BOOST_COLOR, false, lw)
		var d: Vector2 = ArenaMaps.RACE_DIRS.get(str(b[4]).to_upper() if b.size() > 4 else "E", Vector2.RIGHT)
		_draw_chevrons(r, d, BOOST_COLOR, z)
	for sp in meta.get("powerup_spots", []):
		var c := _pan + (Vector2(floor(float(sp[0])), floor(float(sp[1]))) + Vector2(0.5, 0.5)) * z
		var k := z * 0.42
		var dia := PackedVector2Array([c + Vector2(0, -k), c + Vector2(k, 0), c + Vector2(0, k), c + Vector2(-k, 0)])
		_canvas.draw_colored_polygon(dia, PU_COLOR)
		if z >= 12.0:
			_canvas.draw_string(font, c + Vector2(-z * 0.16, z * 0.2), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, int(z * 0.55), Color(1, 1, 1))
	var cps: Array = meta.get("checkpoints", [])
	for i in range(cps.size()):
		var r := _canvas_rect(cps[i])
		var col := GATE_COLOR if i > 0 else Color(1.0, 0.95, 0.4)
		_canvas.draw_rect(r, Color(col.r, col.g, col.b, 0.18))
		_canvas.draw_rect(r, col, false, lw * (1.6 if i == 0 else 1.0))
		var label := "START" if i == 0 else str(i + 1)
		var fs := int(clampf(z * 0.9, 12.0, 28.0))
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_canvas.draw_string(font, r.get_center() + Vector2(-tw * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.95))
	if cps.size() >= 2:
		var gate := _canvas_rect(cps[0])
		var d := ArenaMaps.race_start_dir(meta)
		var side := Vector2(-d.y, d.x)
		var half := absf(d.x) * gate.size.x * 0.5 + absf(d.y) * gate.size.y * 0.5
		var tail := gate.get_center() + d * (half + z * 0.4)
		var tip := tail + d * z * 3.0
		var neck := tip - d * z * 1.2
		var hw := z * 1.1
		var sw := z * 0.45
		var poly := PackedVector2Array([tail + side * sw, neck + side * sw, neck + side * hw, tip, neck - side * hw, neck - side * sw, tail - side * sw])
		_canvas.draw_colored_polygon(poly, Color(1.0, 0.85, 0.25, 0.95))
		var outline := poly.duplicate()
		outline.append(poly[0])
		_canvas.draw_polyline(outline, Color(0.3, 0.18, 0.05), 2.0, true)
		# Verbindungslinie der Tore in Fahrreihenfolge.
		for i in range(cps.size()):
			var a := _canvas_rect(cps[i]).get_center()
			var b := _canvas_rect(cps[(i + 1) % cps.size()]).get_center()
			_canvas.draw_dashed_line(a, b, Color(GATE_COLOR.r, GATE_COLOR.g, GATE_COLOR.b, 0.45), 2.0, 10.0)

func _canvas_rect(r: Array) -> Rect2:
	var a := Vector2(minf(float(r[0]), float(r[2])), minf(float(r[1]), float(r[3])))
	var b := Vector2(maxf(float(r[0]), float(r[2])), maxf(float(r[1]), float(r[3])))
	return Rect2(_pan + a * _zoom, (b - a) * _zoom)

func _draw_chevrons(r: Rect2, d: Vector2, col: Color, z: float) -> void:
	var side := Vector2(-d.y, d.x)
	var span := absf(d.x) * r.size.x + absf(d.y) * r.size.y
	var n := maxi(1, int(span / (z * 1.2)))
	var w := minf(z * 0.4, (absf(d.x) * r.size.y + absf(d.y) * r.size.x) * 0.4)
	for i in range(n):
		var c := r.get_center() + d * (span * ((float(i) + 0.5) / float(n) - 0.5))
		_canvas.draw_polyline(PackedVector2Array([c - d * w + side * w, c, c - d * w - side * w]), col, maxf(1.5, z * 0.1))

func _cell_name(ch: String) -> String:
	if ArenaMaps.RAMP_DIRS.has(ch):
		return "Rampe " + {">": "→", "<": "←", "^": "↑", "v": "↓"}[ch]
	for e in PALETTE:
		if e[0] == ch:
			return e[1]
	return ch
