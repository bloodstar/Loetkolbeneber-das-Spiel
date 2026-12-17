class_name SideLevelEditor
extends CanvasLayer

# Karteneditor für Seitenansicht-Level. Lädt den Bauplan eines Levels
# (LevelGenerator.LAYOUTS oder eine Überschreibung aus SideLevels), zeigt ihn
# als Kachelraster und erlaubt Plattformen, Einweg-Stege, Kistenblöcke, Wände,
# Stacheln, Sprungfedern, Mystery-Blöcke, Röhren und Gruben zu zeichnen. Alle
# übrigen Objekte (Wippen, Ketten, Drehbalken, Häuser, Pyramiden …) werden
# angezeigt und lassen sich verschieben und löschen.
#
# Gespiegelte Level: Jeder Eintrag erscheint zusätzlich gespiegelt (blass).
# Zufällige Zusatzplattformen, Kistenhaufen und Eis aus dem Profil kommen im
# Spiel noch dazu, außer "Zufällige Extras" ist aus.

signal closed
signal test_requested(map_id: String)
signal arena_editor_requested

const UNDO_LIMIT := 80

# Zeichenwerkzeuge: Schlüssel im Bauplan, Name, Farbe, Art der Eingabe
const DRAW_TOOLS := [
	["platforms", "Plattform", Color(0.45, 0.62, 0.35), "row"],
	["oneway", "Einweg-Steg", Color(0.85, 0.75, 0.35), "row"],
	["blocks", "Kistenblöcke", Color(0.80, 0.52, 0.25), "row"],
	["walls", "Wand", Color(0.42, 0.45, 0.52), "rect"],
	["rocks", "Fels (zerstörbar)", Color(0.62, 0.42, 0.30), "rect"],
	["spikes", "Stacheln", Color(0.90, 0.30, 0.30), "cell"],
	["pads", "Sprungfeder", Color(0.30, 0.85, 0.45), "cell"],
	["mystery", "Mystery-Block", Color(0.98, 0.80, 0.20), "cell"],
	["crates", "Holzkiste", Color(0.72, 0.48, 0.24), "cell"],
	["barrels", "Fass", Color(0.62, 0.38, 0.20), "cell"],
	["tnt", "TNT-Fass", Color(0.90, 0.20, 0.15), "cell"],
	["pipes", "Röhrenpaar", Color(0.25, 0.75, 0.40), "pair"],
	["ground_gaps", "Grube", Color(0.10, 0.10, 0.14), "gap"],
]
# Weitere Objekte: Name und Farbe (nur verschieben/löschen)
const OTHER_KINDS := {
	"houses": ["Haus", Color(0.75, 0.55, 0.45)],
	"pyramids": ["Pyramide", Color(0.85, 0.75, 0.45)],
	"stairs": ["Treppe", Color(0.55, 0.62, 0.40)],
	"seesaws": ["Wippe", Color(0.55, 0.75, 0.95)],
	"chains": ["Kettenplattform", Color(0.70, 0.70, 0.78)],
	"chain_grids": ["Gitterzaun", Color(0.70, 0.70, 0.78)],
	"crate_chains": ["Kistenkette", Color(0.80, 0.60, 0.35)],
	"movers": ["Fahrplattform", Color(0.40, 0.80, 0.95)],
	"rotators": ["Drehbalken", Color(0.95, 0.55, 0.85)],
	"ramps": ["Schräge", Color(0.60, 0.65, 0.50)],
	"ball_gates": ["Kugeltor", Color(0.95, 0.65, 0.30)],
	"ball_rows": ["Kugelreihe", Color(0.95, 0.65, 0.30)],
	"ball_chains": ["Kugelkette", Color(0.95, 0.65, 0.30)],
	"ball_spawners": ["Kugelquelle", Color(0.95, 0.65, 0.30)],
	"reserve": ["Freihaltefläche", Color(1, 1, 1, 0.25)],
	"switches": ["Schalter", Color(1.0, 0.85, 0.25)],
	"gates": ["Tür/Falltür", Color(0.95, 0.75, 0.2)],
	"lasers": ["Laser", Color(1.0, 0.3, 0.3)],
	"strikes": ["Orbitalschlag", Color(1.0, 0.5, 0.4)],
	"bushes": ["Gebüsch/Rauch", Color(0.25, 0.6, 0.3, 0.7)],
	"rock_mounds": ["Felsberg (natürlich)", Color(0.62, 0.42, 0.30, 0.8)],
	"icicles": ["Eiszapfen", Color(0.75, 0.9, 1.0)],
}
# Welche Felder eines Eintrags x- bzw. y-Koordinaten (in Kacheln) sind.
const COORDS := {
	"platforms": [[0, 1], [2]], "oneway": [[0, 1], [2]], "blocks": [[0, 1], [2]],
	"walls": [[0, 1], [2, 3]], "rocks": [[0, 1], [2, 3]], "reserve": [[0, 1], [2, 3]], "bushes": [[0, 1], [2, 3]],
	"spikes": [[0], [1]], "pads": [[0], [1]], "mystery": [[0], [1]],
	"crates": [[0], [1]], "barrels": [[0], [1]], "tnt": [[0], [1]],
	"pipes": [[0, 2], [1, 3]], "ground_gaps": [[0, 1], []],
	"houses": [[0, 1], [2]], "pyramids": [[0], [1, 2]], "stairs": [[0, 1], []],
	"seesaws": [[0], [1]], "chains": [[0], [1]], "movers": [[0], [1]],
	"rotators": [[0], [1]], "ball_gates": [[0], [1]], "ball_spawners": [[0], [1]],
	"crate_chains": [[0, 2], [1, 3]], "ramps": [[0, 2], [1, 3]],
	"ball_rows": [[0, 2], [1, 3]], "ball_chains": [[0, 2], [1, 3]],
	"switches": [[0], [1]], "gates": [[0, 1], [2, 3]],
	"rock_mounds": [[0], [1, 2]], "icicles": [[0, 1], [2]],
	"lasers": [[0, 2], [1, 3]], "strikes": [[0, 2], [1, 3]],
}
# Felder, die Mittelpunkte sind (Spiegelung an w statt w - 1).
const CENTER_KINDS := ["rock_mounds", "pyramids", "seesaws", "chains", "rotators", "crate_chains", "ramps", "ball_gates", "ball_rows", "ball_chains", "ball_spawners",
	"switches", "lasers", "strikes"]

# Felder je Objektart für die Eigenschaften-Leiste:
# [Index, Bezeichnung, Typ (i = ganze Zahl, f = Kommazahl, b = an/aus,
#  s = Stil, a = Zahlenliste), min, max, Schritt]
const FIELDS := {
	"platforms": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1], [2, "Reihe", "i", -2, 200, 1]],
	"oneway": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1], [2, "Reihe", "i", -2, 200, 1]],
	"blocks": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1], [2, "Reihe", "i", -2, 200, 1]],
	"walls": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1], [2, "Reihe oben", "i", -2, 200, 1], [3, "Reihe unten", "i", -2, 200, 1]],
	"rocks": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1], [2, "Reihe oben", "i", -2, 200, 1], [3, "Reihe unten", "i", -2, 200, 1]],
	"reserve": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1], [2, "Reihe oben", "i", -2, 200, 1], [3, "Reihe unten", "i", -2, 200, 1]],
	"bushes": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1], [2, "Reihe oben", "i", -2, 200, 1], [3, "Reihe unten", "i", -2, 200, 1], [4, "Stil", "s", 0, 0, 0]],
	"spikes": [[0, "x", "i", -2, 200, 1], [1, "Reihe", "i", -2, 200, 1]],
	"pads": [[0, "x", "i", -2, 200, 1], [1, "Reihe", "i", -2, 200, 1]],
	"mystery": [[0, "x", "i", -2, 200, 1], [1, "Reihe", "i", -2, 200, 1]],
	"crates": [[0, "x", "i", -2, 200, 1], [1, "Reihe", "i", -2, 200, 1], [2, "Größe", "f", 0.5, 3.0, 0.1]],
	"rock_mounds": [[0, "Mitte x", "f", -2, 200, 0.5], [1, "Fußreihe", "i", -2, 200, 1], [2, "Spitzenreihe (unter Fuß = hängt)", "i", -2, 200, 1],
		[3, "halbe Breite", "f", 0.5, 40, 0.5], [4, "Rauheit", "f", 0, 3, 0.1], [5, "gespiegelt", "b", 0, 1, 1]],
	"icicles": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1], [2, "oberste Reihe", "i", -2, 200, 1], [3, "Länge", "i", 1, 10, 1], [4, "gespiegelt", "b", 0, 1, 1]],
	"barrels": [[0, "x", "i", -2, 200, 1], [1, "Reihe", "i", -2, 200, 1]],
	"tnt": [[0, "x", "i", -2, 200, 1], [1, "Reihe", "i", -2, 200, 1]],
	"pipes": [[0, "Eingang x", "i", -2, 200, 1], [1, "Eingang Reihe", "i", -2, 200, 1], [2, "Ausgang x", "i", -2, 200, 1], [3, "Ausgang Reihe", "i", -2, 200, 1]],
	"ground_gaps": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1]],
	"houses": [[0, "Wand links x", "i", -2, 200, 1], [1, "Wand rechts x", "i", -2, 200, 1], [2, "Bodenreihe", "i", -2, 200, 1]],
	"pyramids": [[0, "Mitte x", "f", -2, 200, 0.5], [1, "Unterkante", "f", -2, 200, 0.5], [2, "Spitze", "f", -2, 200, 0.5], [3, "halbe Breite", "f", 2, 40, 0.5],
		[4, "Spitze halbe Breite", "f", 0.5, 20, 0.5], [5, "Spitze Einweg-Steg", "b", 0, 1, 1]],
	"stairs": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1], [2, "Höhe links", "i", 0, 20, 1], [3, "Höhe rechts", "i", 0, 20, 1]],
	"seesaws": [[0, "Mitte x", "f", -2, 200, 0.5], [1, "Reihe", "i", -2, 200, 1], [2, "Breite", "i", 2, 30, 1]],
	"chains": [[0, "Mitte x", "f", -2, 200, 0.5], [1, "Ankerreihe", "i", -2, 200, 1], [2, "Kettenlänge", "i", 1, 20, 1], [3, "Breite", "i", 1, 20, 1]],
	"movers": [[0, "x Anfang", "i", -2, 200, 1], [1, "Reihe", "i", -2, 200, 1], [2, "Breite", "i", 1, 20, 1], [3, "Weg x", "f", -40, 40, 0.5],
		[4, "Weg y", "f", -20, 20, 0.5], [5, "Periode (s)", "f", 0.5, 60, 0.5], [6, "Phase", "f", 0, 1, 0.05], [7, "nicht spiegeln", "b", 0, 1, 1]],
	"rotators": [[0, "Mitte x", "f", -2, 200, 0.5], [1, "Mitte y", "f", -2, 200, 0.5], [2, "Arm", "f", 0.5, 20, 0.5], [3, "Gegenarm", "f", 0, 20, 0.5],
		[4, "Periode (s, < 0 links)", "f", -60, 60, 0.5], [5, "Phase", "f", 0, 1, 0.05], [6, "Balken (2 = Kreuz)", "i", 1, 4, 1], [7, "Stil", "s", 0, 0, 0]],
	"crate_chains": [[0, "Anker A x", "f", -2, 200, 0.5], [1, "Anker A y", "f", -2, 200, 0.5], [2, "Anker B x (-1 = hängt)", "f", -1, 200, 0.5],
		[3, "Anker B y / Länge", "f", -2, 200, 0.5], [4, "Kistengrößen", "a", 0, 0, 0], [5, "Durchhang", "f", 1.0, 2.0, 0.01]],
	"chain_grids": [[0, "Spalten x", "a", 0, 0, 0], [1, "Reihen y", "a", 0, 0, 0], [2, "Kistengröße", "f", 0.5, 3, 0.1]],
	"ramps": [[0, "Start x", "f", -2, 200, 0.5], [1, "Start y", "f", -2, 200, 0.5], [2, "Ende x", "f", -2, 200, 0.5], [3, "Ende y", "f", -2, 200, 0.5], [4, "Dicke", "f", 0.25, 5, 0.25], [5, "Einweg", "b", 0, 1, 1]],
	"ball_gates": [[0, "x", "f", -2, 200, 0.5], [1, "Oberkante y", "f", -2, 200, 0.5], [2, "Höhe", "f", 0.5, 20, 0.5], [3, "Öffnet nach (s)", "f", 0.5, 60, 0.5]],
	"ball_rows": [[0, "Start x", "f", -2, 200, 0.5], [1, "Start y", "f", -2, 200, 0.5], [2, "Ende x", "f", -2, 200, 0.5], [3, "Ende y", "f", -2, 200, 0.5]],
	"ball_chains": [[0, "Start x", "f", -2, 200, 0.5], [1, "Start y", "f", -2, 200, 0.5], [2, "Ende x", "f", -2, 200, 0.5], [3, "Ende y", "f", -2, 200, 0.5],
		[4, "Durchhang", "f", 1.0, 2.0, 0.01], [5, "Gliedmasse", "f", 0.1, 5, 0.1], [6, "Anteil große Kugeln", "f", 0, 1, 0.05], [7, "Anteil kleine Kugeln", "f", 0, 1, 0.05]],
	"ball_spawners": [[0, "x", "f", -2, 200, 0.5], [1, "y", "f", -2, 200, 0.5], [2, "Richtung", "f", -1, 1, 0.1], [3, "Abstand (s)", "f", 0.5, 60, 0.5]],
	"switches": [[0, "x", "f", -2, 200, 0.1], [1, "y (Platte: Reihe)", "f", -2, 200, 0.1], [2, "Kanal", "i", 0, 99, 1], [3, "Art", "s", 0, 0, 0],
		[4, "Modus", "s", 0, 0, 0], [5, "Dauer (s)", "f", 0.5, 60, 0.5], [6, "Sperre (s)", "f", 0, 60, 0.5]],
	"gates": [[0, "x Anfang", "i", -2, 200, 1], [1, "x Ende", "i", -2, 200, 1], [2, "Reihe oben", "i", -2, 200, 1], [3, "Reihe unten", "i", -2, 200, 1],
		[4, "Kanal", "i", 0, 99, 1], [5, "Art", "s", 0, 0, 0], [6, "normal offen", "b", 0, 1, 1]],
	"lasers": [[0, "Start x", "f", -2, 200, 0.1], [1, "Start y", "f", -2, 200, 0.1], [2, "Ende x", "f", -2, 200, 0.1], [3, "Ende y", "f", -2, 200, 0.1],
		[4, "Kanal", "i", 0, 99, 1], [5, "normal an", "b", 0, 1, 1]],
	"strikes": [[0, "Start x", "f", -2, 200, 0.5], [1, "Start y", "f", -2, 200, 0.5], [2, "Ende x", "f", -2, 200, 0.5], [3, "Ende y", "f", -2, 200, 0.5],
		[4, "Kanal", "i", 0, 99, 1]],
}
const ROTATOR_STYLES := ["bar", "clock"]
# Auswahllisten für Textfelder (Typ "s") je Objektart und Feldindex.
const STRING_OPTIONS := {
	"rotators": {7: ["bar", "clock"]},
	"switches": {3: ["lever", "plate"], 4: ["timed", "toggle"]},
	"gates": {5: ["door", "hatch"]},
	"bushes": {4: ["auto", "bush", "smoke"]},
}
# Neue Spezialobjekte: Vorlage relativ zur angeklickten Kachel c (x, y).
const PLACE_KINDS := ["seesaws", "chains", "movers", "rotators", "houses", "pyramids", "stairs",
	"crate_chains", "chain_grids", "ramps", "ball_spawners", "ball_gates", "ball_rows", "ball_chains", "reserve",
	"switches", "gates", "lasers", "strikes", "bushes", "rock_mounds", "icicles"]

static var _last_state: Dictionary = {}

var map_id: String = "grasarena"
var base_id: String = "grasarena"
var lay: Dictionary = {}
var extras: bool = true
var level_name: String = ""
var map_w: int = 44
var map_h: int = 25

var tool: String = "platforms"
var _undo: Array = []
var _redo: Array = []
var _dirty: bool = false
var _selected: Array = [] # [kind, index]

var _canvas: Control
var _zoom: float = 24.0
var _pan: Vector2 = Vector2(20, 20)
var _panning: bool = false
var _space_down: bool = false
var _drag_start: Vector2i = Vector2i(-1, -1)
var _drag_button: int = 0
var _move_last: Vector2i = Vector2i(-1, -1)
var _moving: bool = false
var _pipe_first: Vector2i = Vector2i(-1, -1)
var _hover: Vector2i = Vector2i(-1, -1)
# Pinsel: Wände/Felsen kachelweise malen (links) und radieren (rechts),
# Einzelobjekte (Stacheln, Kisten ...) beim Ziehen auf jede Kachel setzen.
var brush: bool = false
var brush_size: int = 1
var _painting: int = 0 # 0 = nein, 1 = malen, -1 = radieren
var _painted: Dictionary = {}

var _level_opt: OptionButton
var _name_edit: LineEdit
var _mirror_check: CheckBox
var _extras_check: CheckBox
var _reset_btn: Button
var _status: Label
var _info: Label
var _tool_btns: Dictionary = {}
var _reset_armed: bool = false
var _props: VBoxContainer
var _place_opt: OptionButton
var place_kind: String = "seesaws"

func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()

func is_open() -> bool:
	return visible

func open_editor() -> void:
	_refresh_level_list()
	if _last_state.is_empty():
		_load_level("grasarena")
	else:
		_restore(_last_state)
	visible = true
	_fit_view()

func close_editor() -> void:
	_store()
	visible = false
	closed.emit()

# --- Daten ------------------------------------------------------------------

func _load_level(id: String) -> void:
	map_id = id
	var entry: Dictionary = SideLevels.custom.get(id, {})
	base_id = str(entry.get("based_on", id))
	var profile: Dictionary = LevelGenerator.MAP_PROFILES.get(base_id, {})
	map_w = int(profile.get("width", LevelGenerator.MAP_WIDTH))
	map_h = int(profile.get("height", LevelGenerator.MAP_HEIGHT))
	lay = _clean(SideLevels.layout(id).duplicate(true))
	extras = SideLevels.extras_enabled(id)
	level_name = SideLevels.custom_name(id) if SideLevels.is_custom(id) else Global.get_map_name(id)
	_undo.clear()
	_redo.clear()
	_selected = []
	_dirty = false
	_sync_controls()
	_rebuild_props()
	_fit_view()
	_validate()

## JSON macht aus Zahlen float; ganzzahlige Felder wieder als int speichern,
## damit der Bauplan lesbar bleibt.
static func _clean(v):
	if v is Array:
		var out: Array = []
		for e in v:
			out.append(_clean(e))
		return out
	if v is Dictionary:
		var d := {}
		for k in v.keys():
			d[k] = _clean(v[k])
		return d
	if v is float and is_equal_approx(v, round(v)) and absf(v) < 100000.0:
		return int(round(v))
	return v

func _store() -> void:
	_last_state = {"id": map_id, "base": base_id, "lay": lay.duplicate(true), "extras": extras, "name": level_name, "dirty": _dirty}

func _restore(st: Dictionary) -> void:
	_load_level(str(st["id"]) if SideLevels.has(str(st["id"])) else "grasarena")
	if str(st["id"]) == map_id:
		lay = st["lay"]
		extras = bool(st["extras"])
		level_name = str(st["name"])
		_dirty = bool(st["dirty"])
		_sync_controls()
		_validate()

func _snapshot() -> Dictionary:
	return {"lay": lay.duplicate(true), "extras": extras}

func _push_undo() -> void:
	_undo.append(_snapshot())
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()

func undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(_snapshot())
	var s: Dictionary = _undo.pop_back()
	lay = s["lay"]
	extras = s["extras"]
	_selected = []
	_sync_controls()
	_changed()
	_rebuild_props()

func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(_snapshot())
	var s: Dictionary = _redo.pop_back()
	lay = s["lay"]
	extras = s["extras"]
	_selected = []
	_sync_controls()
	_changed()
	_rebuild_props()

func _changed() -> void:
	if not _selected.is_empty() and (not lay.has(_selected[0]) or int(_selected[1]) >= (lay[_selected[0]] as Array).size()):
		_selected = []
	if _selected.is_empty() and _props != null and _props.get_child_count() > 1:
		_rebuild_props()
	_dirty = true
	_validate()
	_canvas.queue_redraw()

func _entries(kind: String) -> Array:
	if not lay.has(kind):
		lay[kind] = []
	return lay[kind]

func _mirror() -> bool:
	return bool(lay.get("mirror", false))

# --- Geometrie --------------------------------------------------------------

## Rechtecke (in Kacheln) eines Eintrags zum Zeichnen und Anklicken.
func _rects(kind: String, e: Array) -> Array:
	var gr := float(map_h - 2)
	match kind:
		"platforms", "blocks", "houses":
			var y := float(e[2])
			if kind == "houses":
				return [Rect2(float(e[0]), y - 7.0, float(e[1]) - float(e[0]) + 1.0, 8.0)]
			return [Rect2(float(e[0]), y, float(e[1]) - float(e[0]) + 1.0, 1.0)]
		"oneway":
			return [Rect2(float(e[0]), float(e[2]), float(e[1]) - float(e[0]) + 1.0, 0.35)]
		"walls", "rocks", "reserve", "bushes":
			return [Rect2(float(e[0]), float(e[2]), float(e[1]) - float(e[0]) + 1.0, float(e[3]) - float(e[2]) + 1.0)]
		"spikes", "pads", "mystery", "barrels", "tnt":
			return [Rect2(float(e[0]), float(e[1]), 1.0, 1.0)]
		"rock_mounds":
			var top := mini(int(e[1]), int(e[2]))
			return [Rect2(float(e[0]) - float(e[3]), float(top), float(e[3]) * 2.0, float(absi(int(e[1]) - int(e[2])) + 1))]
		"icicles":
			return [Rect2(float(e[0]), float(e[2]), float(e[1]) - float(e[0]) + 1.0, float(e[3]))]
		"crates":
			var cs := float(e[2]) if e.size() > 2 else 1.0
			return [Rect2(float(e[0]) + 0.5 - cs * 0.5, float(e[1]) + 1.0 - cs, cs, cs)]
		"pipes":
			return [Rect2(float(e[0]), float(e[1]) - 1.0, 1.0, 2.0), Rect2(float(e[2]), float(e[3]) - 1.0, 1.0, 2.0)]
		"ground_gaps":
			return [Rect2(float(e[0]), gr, float(e[1]) - float(e[0]) + 1.0, 2.0)]
		"pyramids":
			return [Rect2(float(e[0]) - float(e[3]), float(e[2]), float(e[3]) * 2.0, float(e[1]) - float(e[2]))]
		"stairs":
			var hmax := float(maxi(int(e[2]), int(e[3])))
			return [Rect2(float(e[0]), gr - hmax, float(e[1]) - float(e[0]) + 1.0, hmax)]
		"seesaws":
			return [Rect2(float(e[0]) - float(e[2]) * 0.5, float(e[1]), float(e[2]), 0.6)]
		"chains":
			return [Rect2(float(e[0]) - float(e[3]) * 0.5, float(e[1]), float(e[3]), float(e[2]) + 1.0)]
		"movers":
			return [Rect2(float(e[0]), float(e[1]), float(e[2]), 1.0)]
		"rotators":
			var r := float(e[2])
			return [Rect2(float(e[0]) - r, float(e[1]) - r, r * 2.0, r * 2.0)]
		"chain_grids":
			var cols: Array = e[0]
			var rows: Array = e[1]
			return [Rect2(float(cols.min()), float(rows.min()), float(cols.max()) - float(cols.min()) + 1.0, float(rows.max()) - float(rows.min()) + 1.0)]
		"ball_gates":
			return [Rect2(float(e[0]) - 0.3, float(e[1]), 0.6, float(e[2]))]
		"ball_spawners":
			return [Rect2(float(e[0]) - 0.5, float(e[1]) - 0.5, 1.0, 1.0)]
		"crate_chains", "ramps", "ball_rows", "ball_chains", "lasers", "strikes":
			var a := Vector2(float(e[0]), float(e[1]))
			var b := Vector2(float(e[2]), float(e[3])) if float(e[2]) >= 0.0 else a + Vector2(0, float(e[3]))
			return [Rect2(a, Vector2.ZERO).expand(b).grow(0.4)]
		"switches":
			if str(e[3]) == "plate":
				return [Rect2(float(e[0]) - 0.7, float(e[1]) - 0.35, 1.4, 0.35)]
			return [Rect2(float(e[0]) - 0.4, float(e[1]) - 0.45, 0.8, 0.9)]
		"gates":
			var gh := 0.45 if str(e[5]) == "hatch" else float(e[3]) - float(e[2]) + 1.0
			return [Rect2(float(e[0]), float(e[2]), float(e[1]) - float(e[0]) + 1.0, gh)]
	return []

## Gespiegelter Eintrag (wie LevelGenerator ihn baut) oder [] ohne Spiegelung.
func _mirrored(kind: String, e: Array) -> Array:
	if not _mirror() or kind in ["pipes", "ground_gaps", "reserve", "chain_grids"]:
		return []
	if (kind == "rock_mounds" and e.size() > 5 and int(e[5]) == 0) or (kind == "icicles" and e.size() > 4 and int(e[4]) == 0):
		return []
	var m := e.duplicate(true)
	var c: Array = COORDS.get(kind, [[], []])
	var center := kind in CENTER_KINDS
	if kind == "movers":
		m[0] = map_w - int(e[0]) - int(e[2])
		return m if m[0] != e[0] else []
	if kind == "crate_chains" and float(e[2]) < 0.0:
		m[0] = float(map_w) - float(e[0])
		return m
	for i in c[0]:
		m[i] = (float(map_w) - float(e[i])) if center else (map_w - 1 - int(e[i]))
	if c[0].size() == 2 and not center:
		var t = m[c[0][0]]
		m[c[0][0]] = m[c[0][1]]
		m[c[0][1]] = t
	if m == e:
		return []
	return m

func _hit(tile_pos: Vector2) -> Array:
	# Kleine Objekte zuerst, damit sie über großen Flächen wählbar bleiben.
	var best: Array = []
	var best_area := INF
	for kind in lay.keys():
		if not (lay[kind] is Array):
			continue
		var list: Array = lay[kind]
		for i in range(list.size()):
			for r in _rects(kind, list[i]):
				var rr: Rect2 = r
				if rr.grow(0.15).has_point(tile_pos) and rr.get_area() < best_area:
					best_area = rr.get_area()
					best = [kind, i]
	return best

func _move_entry(kind: String, i: int, d: Vector2i) -> void:
	var e: Array = lay[kind][i]
	if kind == "chain_grids":
		var cols: Array = e[0]
		var rows: Array = e[1]
		for k in range(cols.size()):
			cols[k] = float(cols[k]) + d.x
		for k in range(rows.size()):
			rows[k] = float(rows[k]) + d.y
		return
	var c: Array = COORDS.get(kind, [[], []])
	for idx in c[0]:
		if kind == "crate_chains" and idx == 2 and float(e[2]) < 0.0:
			continue
		e[idx] = e[idx] + d.x
	for idx in c[1]:
		if kind == "crate_chains" and idx == 3 and float(e[2]) < 0.0:
			continue
		e[idx] = e[idx] + d.y

# --- Prüfung ----------------------------------------------------------------

func _validate() -> void:
	if _info == null:
		return
	var n := 0
	for k in lay.keys():
		if lay[k] is Array:
			n += (lay[k] as Array).size()
	var lines: Array[String] = []
	lines.append("%d × %d Kacheln, %d Einträge%s" % [map_w, map_h, n, " (gespiegelt)" if _mirror() else ""])
	var blocked := 0
	for e in lay.get("pads", []):
		for k in range(1, 9):
			var cell := Vector2(float(e[0]) + 0.5, float(e[1]) - k + 0.5)
			var hit := _hit(cell)
			if not hit.is_empty() and hit[0] in ["platforms", "walls", "blocks", "rocks"]:
				blocked += 1
				break
	if blocked > 0:
		lines.append("⚠ %d Sprungfeder(n) mit blockierter Flugbahn – das Spiel lässt sie weg." % blocked)
	if SideLevels.has_override(map_id) and not SideLevels.is_custom(map_id):
		lines.append("Dieses Level nutzt eine geänderte Fassung.")
	_info.text = "\n".join(lines)

# --- Speichern ----------------------------------------------------------------

func _save() -> bool:
	if SideLevels.is_custom(map_id):
		level_name = _name_edit.text.strip_edges() if not _name_edit.text.strip_edges().is_empty() else level_name
	var data := {"layout": lay, "extras": extras}
	if SideLevels.is_custom(map_id):
		data["based_on"] = base_id
		data["name"] = level_name
		data["description"] = "Eigenes Level (Basis: %s)." % Global.get_map_name(base_id)
	var err := SideLevels.save(map_id, data)
	if err != OK:
		_set_status("Speichern fehlgeschlagen (Fehler %d)." % err, true)
		return false
	LevelPreviewRenderer._cache.erase(map_id)
	_dirty = false
	_refresh_level_list()
	_set_status("Gespeichert.", false)
	_validate()
	return true

func _save_as_new() -> void:
	var nm := _name_edit.text.strip_edges()
	if nm.is_empty() or nm == Global.get_map_name(map_id):
		nm = "%s Variante" % Global.get_map_name(base_id)
	var id := SideLevels.make_custom_id(nm)
	var k := 2
	while SideLevels.has(id):
		id = SideLevels.make_custom_id("%s %d" % [nm, k])
		k += 1
	map_id = id
	level_name = nm
	var data := {"layout": lay, "extras": extras, "based_on": base_id, "name": nm,
		"description": "Eigenes Level (Basis: %s)." % Global.get_map_name(base_id)}
	if SideLevels.save(id, data) != OK:
		_set_status("Speichern fehlgeschlagen.", true)
		return
	_dirty = false
	_refresh_level_list()
	_sync_controls()
	_set_status("Neues Level „%s“ angelegt. Es erscheint im Levels-Tab der Lobby." % nm, false)

func _on_reset() -> void:
	var custom := SideLevels.is_custom(map_id)
	if not custom and not SideLevels.has_override(map_id):
		_set_status("Dieses Level ist unverändert.", false)
		return
	if not _reset_armed:
		_reset_armed = true
		_reset_btn.text = "Wirklich?"
		return
	SideLevels.remove(map_id)
	LevelPreviewRenderer._cache.erase(map_id)
	_set_status("Gelöscht." if custom else "Original wiederhergestellt.", false)
	_refresh_level_list()
	_load_level(base_id if custom else map_id)

func _refresh_level_list() -> void:
	if _level_opt == null:
		return
	_level_opt.clear()
	for id in Global.get_playable_maps():
		var label := Global.get_map_name(id)
		if SideLevels.is_custom(id):
			label = "★ " + label
		elif SideLevels.has_override(id):
			label += " (geändert)"
		_level_opt.add_item(label)
		_level_opt.set_item_metadata(_level_opt.item_count - 1, id)
		if id == map_id:
			_level_opt.select(_level_opt.item_count - 1)

func _set_status(text: String, error: bool) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5) if error else Color(0.8, 0.9, 1.0))

# --- Oberfläche -------------------------------------------------------------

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
	root.add_child(hbox)
	var side_scroll := ScrollContainer.new()
	side_scroll.custom_minimum_size = Vector2(330, 0)
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hbox.add_child(side_scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + m, 12)
	side_scroll.add_child(margin)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	margin.add_child(side)

	var title := Label.new()
	title.text = "KARTENEDITOR (SEITENANSICHT)"
	title.add_theme_font_size_override("font_size", UiTheme.FS_XL)
	title.add_theme_color_override("font_color", Color(0.5, 0.95, 1.0))
	side.add_child(title)
	var top_row := HBoxContainer.new()
	side.add_child(top_row)
	var test_btn := _button("TESTEN", func(): _on_test(), true)
	test_btn.tooltip_text = "Speichert und startet ein Match in der Seitenansicht auf diesem Level (Spieler und Bots wie in der letzten Lobby). ESC → Hauptmenü beendet den Test."
	test_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(test_btn)
	var close_btn := _button("SCHLIESSEN", func(): close_editor())
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(close_btn)
	var arena_btn := _button("Zum Arena-Editor", func():
		_store()
		visible = false
		arena_editor_requested.emit()
	)
	side.add_child(arena_btn)

	_section(side, "Level")
	_level_opt = OptionButton.new()
	_level_opt.clip_text = true
	_level_opt.focus_mode = Control.FOCUS_NONE
	_level_opt.item_selected.connect(func(i):
		_load_level(str(_level_opt.get_item_metadata(i)))
		_set_status("", false)
	)
	side.add_child(_level_opt)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name (für neues Level)"
	side.add_child(_name_edit)
	var file_row := HBoxContainer.new()
	side.add_child(file_row)
	file_row.add_child(_button("Speichern", func(): _save(), true))
	file_row.add_child(_button("Als neues Level", func(): _save_as_new()))
	_reset_btn = _button("Original", func(): _on_reset())
	_reset_btn.tooltip_text = "Eingebautes Level: Änderungen verwerfen. Eigenes Level: löschen."
	file_row.add_child(_reset_btn)
	_mirror_check = CheckBox.new()
	_mirror_check.text = "Gespiegelt (links ↔ rechts)"
	_mirror_check.toggled.connect(func(on):
		_push_undo()
		lay["mirror"] = on
		_changed()
	)
	side.add_child(_mirror_check)
	_extras_check = CheckBox.new()
	_extras_check.text = "Zufällige Extras (Zusatzplattformen, Kisten, Eis)"
	_extras_check.tooltip_text = "Das Profil des Levels streut pro Runde zufällige Zusatzplattformen, Kistenhaufen und Eisflächen dazu. Aus: nur der Bauplan."
	_extras_check.toggled.connect(func(on):
		_push_undo()
		extras = on
		_changed()
	)
	side.add_child(_extras_check)

	_section(side, "Zeichnen (links), Löschen (rechts)")
	var grid := GridContainer.new()
	grid.columns = 2
	side.add_child(grid)
	var group := ButtonGroup.new()
	var sel := _toggle("Auswählen / Verschieben", group, func(): _set_tool("select"))
	sel.icon = _swatch(Color(1, 1, 1))
	grid.add_child(sel)
	_tool_btns["select"] = sel
	for t in DRAW_TOOLS:
		var key: String = t[0]
		var b := _toggle(t[1], group, func(): _set_tool(key))
		b.icon = _swatch(t[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
		_tool_btns[key] = b
	var place_row := HBoxContainer.new()
	side.add_child(place_row)
	var place_btn := _toggle("Objekt setzen", group, func(): _set_tool("place"))
	place_btn.icon = _swatch(Color(0.95, 0.55, 0.85))
	place_row.add_child(place_btn)
	_tool_btns["place"] = place_btn
	_place_opt = OptionButton.new()
	_place_opt.focus_mode = Control.FOCUS_NONE
	_place_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in PLACE_KINDS:
		_place_opt.add_item(OTHER_KINDS[k][0])
	_place_opt.item_selected.connect(func(i):
		place_kind = PLACE_KINDS[i]
		_set_tool("place")
	)
	place_row.add_child(_place_opt)
	var brush_row := HBoxContainer.new()
	side.add_child(brush_row)
	var brush_check := CheckBox.new()
	brush_check.text = "Pinsel (rechts radiert)"
	brush_check.focus_mode = Control.FOCUS_NONE
	brush_check.tooltip_text = "Wand und Fels kachelweise malen, Stacheln, Kisten usw. beim Ziehen auf jede Kachel setzen. Rechte Maustaste radiert."
	brush_check.toggled.connect(func(on: bool): brush = on)
	brush_row.add_child(brush_check)
	var size_opt := OptionButton.new()
	size_opt.focus_mode = Control.FOCUS_NONE
	for n in [1, 2, 3, 5]:
		size_opt.add_item("%d x %d" % [n, n])
	size_opt.item_selected.connect(func(i): brush_size = [1, 2, 3, 5][i])
	brush_row.add_child(size_opt)
	var undo_row := HBoxContainer.new()
	side.add_child(undo_row)
	undo_row.add_child(_button("Rückgängig", func(): undo()))
	undo_row.add_child(_button("Wiederholen", func(): redo()))
	undo_row.add_child(_button("Entfernen", func(): _delete_selected()))

	_props = VBoxContainer.new()
	_props.add_theme_constant_override("separation", 4)
	side.add_child(_props)
	_rebuild_props()
	_section(side, "Info")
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
	help.text = "Plattformen, Stege, Kisten und Gruben waagrecht ziehen, Wände und Fels als Rechteck. Mit „Pinsel“ malst du Wand und Fels kachelweise (rechte Maustaste radiert) und setzt Stacheln, Kisten und Fässer beim Ziehen auf jede Kachel. Röhren: erst Eingang, dann Ausgang anklicken. Objekt setzen: Art wählen, dann klicken; die Werte stehen danach unter Eigenschaften. Rechtsklick löscht das Objekt unter der Maus. Auswählen: Objekt ziehen verschiebt es, Entf löscht. Blasse Objekte sind die automatische Spiegelung. Mausrad zoomt, Leertaste oder mittlere Taste + Ziehen verschiebt."
	side.add_child(help)

	_canvas = Control.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_canvas)
	_canvas.gui_input.connect(_canvas_input)
	hbox.add_child(_canvas)
	_tool_btns["platforms"].button_pressed = true

func _section(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.FS_M)
	l.add_theme_color_override("font_color", UiTheme.GOLD)
	parent.add_child(l)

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

func _swatch(c: Color) -> Texture2D:
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)

func _set_tool(t: String) -> void:
	tool = t
	_pipe_first = Vector2i(-1, -1)
	if _tool_btns.has(t):
		_tool_btns[t].button_pressed = true
	_canvas.queue_redraw()

func _sync_controls() -> void:
	if _name_edit == null:
		return
	_name_edit.text = level_name if SideLevels.is_custom(map_id) else ""
	_name_edit.placeholder_text = "Name für „Als neues Level“"
	_mirror_check.set_pressed_no_signal(_mirror())
	_extras_check.set_pressed_no_signal(extras)
	_reset_armed = false
	_reset_btn.text = "Löschen" if SideLevels.is_custom(map_id) else "Original"
	_refresh_level_list()

func _on_test() -> void:
	if _dirty or SideLevels.is_custom(map_id) or SideLevels.has_override(map_id):
		if not _save():
			return
	_store()
	visible = false
	test_requested.emit(map_id)

func _delete_selected() -> void:
	if _selected.is_empty():
		return
	_push_undo()
	(lay[_selected[0]] as Array).remove_at(int(_selected[1]))
	_selected = []
	_changed()
	_rebuild_props()

# --- Eingabe ----------------------------------------------------------------

func _fit_view() -> void:
	if _canvas == null:
		return
	var size := _canvas.size
	if size.x < 10.0:
		size = get_viewport().get_visible_rect().size - Vector2(330, 0)
	_zoom = clampf(minf((size.x - 40.0) / map_w, (size.y - 40.0) / map_h), 4.0, 48.0)
	_pan = (size - Vector2(map_w, map_h) * _zoom) * 0.5
	_canvas.queue_redraw()

func _tiles(p: Vector2) -> Vector2:
	return (p - _pan) / _zoom

func _cell(p: Vector2) -> Vector2i:
	var t := _tiles(p)
	return Vector2i(clampi(int(floor(t.x)), 0, map_w - 1), clampi(int(floor(t.y)), 0, map_h - 1))

func _canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				var f := 1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
				var before := _tiles(mb.position)
				_zoom = clampf(_zoom * f, 3.0, 72.0)
				_pan = mb.position - before * _zoom
				_canvas.queue_redraw()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE or (mb.button_index == MOUSE_BUTTON_LEFT and _space_down):
			_panning = mb.pressed
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and _brush_active():
			if mb.pressed:
				_push_undo()
				_painting = -1
				_painted.clear()
				_paint_at(_cell(mb.position))
			else:
				_painting = 0
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var hit := _hit(_tiles(mb.position))
			if not hit.is_empty():
				_push_undo()
				(lay[hit[0]] as Array).remove_at(int(hit[1]))
				_selected = []
				_changed()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press(mb.position)
			else:
				_release(mb.position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _panning:
			_pan += mm.relative
			_canvas.queue_redraw()
			return
		_hover = _cell(mm.position)
		if _painting != 0:
			_paint_at(_hover)
		if _moving and not _selected.is_empty():
			var c := Vector2i(int(floor(_tiles(mm.position).x)), int(floor(_tiles(mm.position).y)))
			var d := c - _move_last
			if d != Vector2i.ZERO:
				_move_entry(_selected[0], int(_selected[1]), d)
				_move_last = c
				_changed()
		_canvas.queue_redraw()

func _press(pos: Vector2) -> void:
	var c := _cell(pos)
	if tool == "select":
		_selected = _hit(_tiles(pos))
		_rebuild_props()
		if not _selected.is_empty():
			_push_undo()
			_moving = true
			_move_last = Vector2i(int(floor(_tiles(pos).x)), int(floor(_tiles(pos).y)))
		_canvas.queue_redraw()
		return
	if tool == "place":
		var tpl := _template(place_kind, c)
		if tpl.is_empty():
			return
		_push_undo()
		_entries(place_kind).append(tpl)
		_selected = [place_kind, _entries(place_kind).size() - 1]
		_changed()
		_rebuild_props()
		return
	var kind := _tool_kind()
	if _brush_active():
		_push_undo()
		_painting = 1
		_painted.clear()
		_paint_at(c)
		return
	if kind == "cell":
		_push_undo()
		_entries(tool).append([c.x, c.y])
		_changed()
	elif kind == "pair":
		if _pipe_first.x < 0:
			_pipe_first = c
		else:
			_push_undo()
			_entries("pipes").append([_pipe_first.x, _pipe_first.y, c.x, c.y])
			_pipe_first = Vector2i(-1, -1)
			_changed()
	else:
		_drag_start = c
	_canvas.queue_redraw()

func _release(pos: Vector2) -> void:
	if _painting != 0:
		_painting = 0
		_canvas.queue_redraw()
		return
	if _moving:
		_moving = false
		_rebuild_props()
		_canvas.queue_redraw()
		return
	if _drag_start.x < 0:
		return
	var c := _cell(pos)
	var x0 := mini(_drag_start.x, c.x)
	var x1 := maxi(_drag_start.x, c.x)
	_push_undo()
	match _tool_kind():
		"row":
			_entries(tool).append([x0, x1, _drag_start.y])
		"rect":
			_entries(tool).append([x0, x1, mini(_drag_start.y, c.y), maxi(_drag_start.y, c.y)])
		"gap":
			_entries(tool).append([x0, x1])
	_drag_start = Vector2i(-1, -1)
	_changed()

# --- Pinsel ------------------------------------------------------------------

func _brush_active() -> bool:
	return brush and _tool_kind() in ["rect", "cell"]

## Kacheln unter dem Pinsel (Quadrat brush_size, Maus oben links der Mitte).
func _brush_cells(c: Vector2i) -> Array:
	var out: Array = []
	var o := (brush_size - 1) / 2
	for dy in range(brush_size):
		for dx in range(brush_size):
			out.append(Vector2i(c.x - o + dx, c.y - o + dy))
	return out

func _paint_at(c: Vector2i) -> void:
	if c.x < 0:
		return
	var cells := _brush_cells(c)
	if _tool_kind() == "rect":
		var have := _kind_cells(tool)
		var changed := false
		for raw in cells:
			var v: Vector2i = raw
			if v.x < 0 or v.y < 0 or v.x >= map_w or v.y >= map_h:
				continue
			if _painting > 0 and not have.has(v):
				have[v] = true
				changed = true
			elif _painting < 0 and have.has(v):
				have.erase(v)
				changed = true
		if changed:
			_set_kind_cells(tool, have)
			_changed()
		return
	# Einzelobjekte: je Kachel ein Eintrag, radieren entfernt sie.
	var list := _entries(tool)
	var changed2 := false
	for raw in cells:
		var v: Vector2i = raw
		if v.x < 0 or v.y < 0 or v.x >= map_w or v.y >= map_h or _painted.has(v):
			continue
		_painted[v] = true
		var found := -1
		for i in range(list.size()):
			if int(list[i][0]) == v.x and int(list[i][1]) == v.y:
				found = i
				break
		if _painting > 0 and found < 0:
			list.append([v.x, v.y])
			changed2 = true
		elif _painting < 0 and found >= 0:
			list.remove_at(found)
			changed2 = true
	if changed2:
		_changed()

## Alle Kacheln der Rechteck-Einträge einer Art.
func _kind_cells(kind: String) -> Dictionary:
	var out := {}
	for e in _entries(kind):
		for y in range(int(e[2]), int(e[3]) + 1):
			for x in range(int(e[0]), int(e[1]) + 1):
				out[Vector2i(x, y)] = true
	return out

## Kacheln wieder zu möglichst wenigen Rechtecken zusammenfassen.
func _set_kind_cells(kind: String, cells: Dictionary) -> void:
	var left := cells.duplicate()
	var rects: Array = []
	var keys := left.keys()
	keys.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	for raw in keys:
		var v: Vector2i = raw
		if not left.has(v):
			continue
		var x1 := v.x
		while left.has(Vector2i(x1 + 1, v.y)):
			x1 += 1
		var y1 := v.y
		var grow := true
		while grow:
			for x in range(v.x, x1 + 1):
				if not left.has(Vector2i(x, y1 + 1)):
					grow = false
					break
			if grow:
				y1 += 1
		for y in range(v.y, y1 + 1):
			for x in range(v.x, x1 + 1):
				left.erase(Vector2i(x, y))
		rects.append([v.x, x1, v.y, y1])
	lay[kind] = rects
	_selected = []

func _template(kind: String, c: Vector2i) -> Array:
	var x := float(c.x)
	var y := float(c.y)
	match kind:
		"crates": return [c.x, c.y, 1.0]
		"rock_mounds": return [x + 0.5, c.y, c.y - 5, 4.0, 1.0, 1]
		"icicles": return [c.x, c.x + 2, c.y, 2, 1]
		"seesaws": return [x + 0.5, c.y, 6]
		"chains": return [x + 0.5, c.y, 5, 4]
		"movers": return [c.x, c.y, 4, 6.0, 0.0, 6.0, 0.0]
		"rotators": return [x + 0.5, y + 0.5, 4.0, 4.0, 8.0, 0.0, 1, "bar"]
		"houses": return [c.x, c.x + 11, c.y]
		"pyramids": return [x + 0.5, y + 1.0, y - 7.0, 8.0, 1.0, 0]
		"stairs": return [c.x, c.x + 3, 1, 4]
		"crate_chains": return [x, y, x + 8.0, y, [1.0, 1.0, 1.0], 1.06]
		"chain_grids": return [[x, x + 4.0, x + 8.0], [y, y + 3.5], 1.3]
		"ramps": return [x, y, x + 5.0, y - 3.0, 0.75, 0]
		"ball_spawners": return [x + 0.5, y + 0.5, 0.0, 8.0]
		"ball_gates": return [x + 0.5, y, 3.0, 7.0]
		"ball_rows": return [x, y, x + 5.0, y]
		"ball_chains": return [x, y, x + 8.0, y, 1.02, 0.9, 0.15, 0.4]
		"reserve": return [c.x, c.x + 3, c.y, c.y + 3]
		"bushes": return [c.x, c.x + 3, c.y, c.y + 1, "auto"]
		"switches": return [x + 0.5, y + 0.5, 0, "lever", "timed", 5.0, 3.0]
		"gates": return [c.x, c.x, c.y, c.y + 1, 0, "door", 0]
		"lasers": return [x, y + 0.5, x + 6.0, y + 0.5, 0, 0]
		"strikes": return [x + 0.5, 0.0, x + 0.5, y, 0]
	return []

func _tool_kind() -> String:
	for t in DRAW_TOOLS:
		if t[0] == tool:
			return t[3]
	return ""

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if k.keycode == KEY_SPACE:
		_space_down = k.pressed
	if not k.pressed or k.echo:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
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
	elif k.keycode == KEY_DELETE or k.keycode == KEY_BACKSPACE:
		_delete_selected()
	elif k.keycode == KEY_ESCAPE:
		close_editor()
	elif k.keycode == KEY_SPACE:
		pass
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()

# --- Zeichnen ---------------------------------------------------------------

func _kind_color(kind: String) -> Color:
	for t in DRAW_TOOLS:
		if t[0] == kind:
			return t[2]
	return OTHER_KINDS.get(kind, ["", Color.MAGENTA])[1]

func _kind_name(kind: String) -> String:
	for t in DRAW_TOOLS:
		if t[0] == kind:
			return t[1]
	return OTHER_KINDS.get(kind, [kind])[0]

func _r(r: Rect2) -> Rect2:
	return Rect2(_pan + r.position * _zoom, r.size * _zoom)

func _draw_canvas() -> void:
	var z := _zoom
	var font := ThemeDB.fallback_font
	_canvas.draw_rect(_r(Rect2(0, 0, map_w, map_h)), Color(0.16, 0.2, 0.3))
	# Boden (zwei Reihen) ohne Gruben
	var gaps := {}
	for g in lay.get("ground_gaps", []):
		for x in range(int(g[0]), int(g[1]) + 1):
			gaps[x] = true
	for x in range(map_w):
		if not gaps.has(x):
			_canvas.draw_rect(_r(Rect2(x, map_h - 2, 1, 1)), Color(0.36, 0.55, 0.3))
			_canvas.draw_rect(_r(Rect2(x, map_h - 1, 1, 1)), Color(0.36, 0.26, 0.18))
	if z >= 8.0:
		var gc := Color(1, 1, 1, 0.06)
		for x in range(map_w + 1):
			_canvas.draw_line(_pan + Vector2(x, 0) * z, _pan + Vector2(x, map_h) * z, gc)
		for y in range(map_h + 1):
			_canvas.draw_line(_pan + Vector2(0, y) * z, _pan + Vector2(map_w, y) * z, gc)
	if _mirror():
		_canvas.draw_dashed_line(_pan + Vector2(map_w * 0.5, 0) * z, _pan + Vector2(map_w * 0.5, map_h) * z, Color(1, 0.4, 0.9, 0.45), 2.0, 8.0)
	# Objekte: erst Spiegelungen blass, dann Originale
	for pass_i in range(2):
		for kind in lay.keys():
			if not (lay[kind] is Array) or kind == "ground_gaps":
				continue
			var list: Array = lay[kind]
			for i in range(list.size()):
				var e: Array = list[i]
				if pass_i == 0:
					var m := _mirrored(kind, e)
					if not m.is_empty():
						_draw_entry(kind, m, 0.38, false)
				else:
					_draw_entry(kind, e, 1.0, _selected == [kind, i])
	# Vorschau beim Ziehen
	if _drag_start.x >= 0 and _hover.x >= 0:
		var a := Vector2(mini(_drag_start.x, _hover.x), _drag_start.y)
		var w := absi(_hover.x - _drag_start.x) + 1
		var h := 1
		if _tool_kind() == "rect":
			a.y = mini(_drag_start.y, _hover.y)
			h = absi(_hover.y - _drag_start.y) + 1
		elif _tool_kind() == "gap":
			a.y = map_h - 2
			h = 2
		_canvas.draw_rect(_r(Rect2(a, Vector2(w, h))), Color(1, 1, 1, 0.9), false, 2.0)
	elif _hover.x >= 0 and _brush_active():
		var o := (brush_size - 1) / 2
		_canvas.draw_rect(_r(Rect2(Vector2(_hover - Vector2i(o, o)), Vector2.ONE * brush_size)), Color(1, 0.9, 0.4, 0.9), false, 2.0)
	elif _hover.x >= 0 and tool != "select":
		_canvas.draw_rect(_r(Rect2(Vector2(_hover), Vector2.ONE)), Color(1, 1, 1, 0.8), false, 2.0)
	if _pipe_first.x >= 0:
		_canvas.draw_rect(_r(Rect2(Vector2(_pipe_first), Vector2.ONE)), Color(0.3, 1, 0.5), false, 3.0)
	if _hover.x >= 0:
		var hit := _hit(Vector2(_hover) + Vector2(0.5, 0.5))
		var txt := "%d, %d" % [_hover.x, _hover.y]
		if not hit.is_empty():
			txt += "  %s %s" % [_kind_name(hit[0]), str(lay[hit[0]][hit[1]])]
		_canvas.draw_string(font, Vector2(12, _canvas.size.y - 12), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.9, 0.95, 1.0))

func _draw_entry(kind: String, e: Array, alpha: float, selected: bool) -> void:
	var col := _kind_color(kind)
	col.a *= alpha
	var z := _zoom
	match kind:
		"pyramids":
			var cx := float(e[0])
			var pts := PackedVector2Array([
				_pan + Vector2(cx - float(e[3]), float(e[1])) * z,
				_pan + Vector2(cx + float(e[3]), float(e[1])) * z,
				_pan + Vector2(cx, float(e[2])) * z])
			_canvas.draw_colored_polygon(pts, col)
		"rotators":
			var c := _pan + Vector2(float(e[0]), float(e[1])) * z
			_canvas.draw_arc(c, float(e[2]) * z, 0, TAU, 32, col, 2.0)
			_canvas.draw_line(c - Vector2(float(e[2]), 0) * z, c + Vector2(float(e[3]), 0) * z, col, maxf(2.0, z * 0.3))
		"crate_chains", "ramps", "ball_rows", "ball_chains", "lasers", "strikes":
			var a := Vector2(float(e[0]), float(e[1]))
			var b := Vector2(float(e[2]), float(e[3])) if float(e[2]) >= 0.0 else a + Vector2(0, float(e[3]))
			_canvas.draw_line(_pan + a * z, _pan + b * z, col, maxf(2.0, z * 0.3))
		"movers":
			var r := _r(Rect2(float(e[0]), float(e[1]), float(e[2]), 1.0))
			_canvas.draw_rect(r, col)
			var off := Vector2(float(e[3]), float(e[4])) * z
			_canvas.draw_dashed_line(r.get_center(), r.get_center() + off, col, 2.0, 6.0)
		"chains":
			var top := _pan + Vector2(float(e[0]), float(e[1])) * z
			var bottom := top + Vector2(0, float(e[2])) * z
			_canvas.draw_line(top, bottom, col, 2.0)
			_canvas.draw_rect(_r(Rect2(float(e[0]) - float(e[3]) * 0.5, float(e[1]) + float(e[2]), float(e[3]), 0.6)), col)
		"reserve":
			for r in _rects(kind, e):
				_canvas.draw_rect(_r(r), Color(1, 1, 1, 0.25 * alpha), false, 1.0)
		_:
			for r in _rects(kind, e):
				var rr := _r(r)
				if kind == "houses":
					_canvas.draw_rect(rr, col, false, maxf(2.0, z * 0.2))
				else:
					_canvas.draw_rect(rr, col)
				if kind == "spikes":
					_canvas.draw_colored_polygon(PackedVector2Array([rr.position + Vector2(0, rr.size.y), rr.end, rr.position + Vector2(rr.size.x * 0.5, 0)]), Color(1, 0.85, 0.85, alpha))
	if selected:
		for r in _rects(kind, e):
			_canvas.draw_rect(_r(r).grow(3.0), Color(1, 1, 1), false, 2.0)

# --- Eigenschaften ----------------------------------------------------------

## Eigenschaften-Leiste für das ausgewählte Objekt neu aufbauen.
func _rebuild_props() -> void:
	if _props == null:
		return
	for c in _props.get_children():
		c.queue_free()
	var head := Label.new()
	head.add_theme_font_size_override("font_size", UiTheme.FS_M)
	head.add_theme_color_override("font_color", UiTheme.GOLD)
	_props.add_child(head)
	if _selected.is_empty():
		head.text = "Eigenschaften"
		var hint := Label.new()
		hint.text = "Mit „Auswählen“ ein Objekt anklicken, um seine Werte einzustellen."
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
		hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		_props.add_child(hint)
		return
	var kind: String = _selected[0]
	var e: Array = lay[kind][int(_selected[1])]
	head.text = "Eigenschaften: %s" % _kind_name(kind)
	for f in FIELDS.get(kind, []):
		_props.add_child(_field_row(kind, e, f))
	var del := _button("Objekt entfernen", func(): _delete_selected())
	_props.add_child(del)

func _field_row(kind: String, e: Array, f: Array) -> Control:
	var idx: int = f[0]
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = str(f[1])
	l.add_theme_font_size_override("font_size", UiTheme.FS_S)
	l.custom_minimum_size = Vector2(150, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	var type: String = f[2]
	var cur = e[idx] if idx < e.size() else null
	match type:
		"i", "f":
			var sb := SpinBox.new()
			sb.min_value = float(f[3])
			sb.max_value = float(f[4])
			sb.step = float(f[5])
			sb.allow_lesser = true
			sb.allow_greater = true
			sb.custom_minimum_size = Vector2(110, 0)
			sb.value = float(cur) if cur != null else _field_default(kind, idx)
			sb.value_changed.connect(func(v): _set_field(idx, int(v) if type == "i" else v))
			row.add_child(sb)
		"b":
			var cb := CheckBox.new()
			cb.button_pressed = cur != null and int(cur) == 1
			cb.toggled.connect(func(on): _set_field(idx, 1 if on else 0))
			row.add_child(cb)
		"s":
			var ob := OptionButton.new()
			var opts: Array = (STRING_OPTIONS.get(kind, {}) as Dictionary).get(idx, ROTATOR_STYLES)
			for st in opts:
				ob.add_item(st)
			ob.select(maxi(0, opts.find(str(cur if cur != null else opts[0]))))
			ob.item_selected.connect(func(i): _set_field(idx, opts[i]))
			row.add_child(ob)
		"a":
			var le := LineEdit.new()
			le.custom_minimum_size = Vector2(110, 0)
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var parts: Array[String] = []
			for v in (cur if cur is Array else []):
				parts.append(str(v))
			le.text = ", ".join(parts)
			le.tooltip_text = "Kommagetrennte Zahlen"
			le.text_submitted.connect(func(t): _set_field(idx, _parse_list(t)))
			le.focus_exited.connect(func(): _set_field(idx, _parse_list(le.text)))
			row.add_child(le)
	return row

func _field_default(kind: String, idx: int) -> float:
	var tpl := _template(kind, Vector2i(0, 0))
	if idx < tpl.size() and (tpl[idx] is float or tpl[idx] is int):
		return float(tpl[idx])
	return 0.0

func _parse_list(t: String) -> Array:
	var out: Array = []
	for part in t.split(",", false):
		var p := part.strip_edges()
		if p.is_valid_float():
			out.append(float(p))
	return out

## Einen Wert des ausgewählten Objekts setzen (fehlende Felder werden mit
## den Standardwerten der Vorlage aufgefüllt).
func _set_field(idx: int, value) -> void:
	if _selected.is_empty():
		return
	var kind: String = _selected[0]
	var e: Array = lay[kind][int(_selected[1])]
	if idx < e.size() and e[idx] == value:
		return
	if value is Array and (value as Array).is_empty():
		return
	_push_undo()
	var tpl := _template(kind, Vector2i(0, 0))
	while e.size() <= idx:
		e.append(tpl[e.size()] if e.size() < tpl.size() else 0)
	e[idx] = value
	_dirty = true
	_validate()
	_canvas.queue_redraw()
