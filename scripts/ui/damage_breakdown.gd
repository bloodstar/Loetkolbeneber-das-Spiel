extends Control

# Schadens-Statistik im Charakterbogen (Tab und Match-Übersicht), rechts neben
# den Attributen: Kuchendiagramm "Schaden nach Quelle" (welche Fähigkeit bzw.
# welcher Effekt wie viel Prozent gemacht hat) und Balkenliste "Schaden
# erhalten von" (inklusive Selbstschaden). Daten aus
# Global.get_damage_detail(slot). Wird ohne class_name per preload benutzt.
# Dieses Skript selbst ist das Kuchendiagramm; build_panel() baut den Block.

# Kategorische Farben (validiert für dunklen Hintergrund), feste Reihenfolge
# nach Größe der Stücke. Alles ab dem 8. Stück landet in "Sonstiges" (grau).
const SLICE_COLORS: Array[Color] = [
	Color("#338ced"), Color("#e76624"), Color("#00a888"), Color("#d28e05"),
	Color("#e24d8b"), Color("#0aac23"), Color("#9887ef"),
]
const OTHER_COLOR := Color(0.48, 0.52, 0.58)
const MAX_SLICES := 7
const GAP_COLOR := Color(0.07, 0.09, 0.13, 1.0)
const ENV_COLOR := Color(1.0, 0.7, 0.35)
const HORDE_COLOR := Color(0.75, 0.45, 0.35)
const PIE_SIZE := 150.0
const BAR_WIDTH := 130.0

# [{"label", "value", "color"}] im Uhrzeigersinn ab 12 Uhr.
var slices: Array = []
var total: float = 0.0

func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(PIE_SIZE, PIE_SIZE)

func setup(p_slices: Array) -> void:
	slices = p_slices
	total = 0.0
	for s in slices:
		total += float(s["value"])
	tooltip_text = " " # sonst fragt Godot _get_tooltip nicht ab
	queue_redraw()

func _draw() -> void:
	if total <= 0.0:
		return
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 2.0
	var angle := -PI * 0.5
	var edges: Array[float] = []
	for s in slices:
		var sweep := float(s["value"]) / total * TAU
		var points := PackedVector2Array([center])
		var steps := maxi(2, int(ceil(sweep / TAU * 64.0)))
		for i in range(steps + 1):
			var a := angle + sweep * float(i) / float(steps)
			points.append(center + Vector2(cos(a), sin(a)) * radius)
		draw_colored_polygon(points, s["color"])
		edges.append(angle)
		angle += sweep
	# 2 px Hintergrund-Fuge zwischen den Stücken.
	if slices.size() > 1:
		for a in edges:
			draw_line(center, center + Vector2(cos(a), sin(a)) * (radius + 1.0), GAP_COLOR, 2.0, true)
	# Loch in der Mitte: liest sich ruhiger, Summe steht darin.
	draw_circle(center, radius * 0.42, GAP_COLOR)
	var font := get_theme_default_font()
	var text := _fmt(total)
	var fs := UiTheme.FS_S
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, center + Vector2(-w * 0.5, fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

func _get_tooltip(at_position: Vector2) -> String:
	if total <= 0.0:
		return ""
	var center := size * 0.5
	var offset := at_position - center
	var radius := minf(size.x, size.y) * 0.5
	if offset.length() > radius:
		return ""
	var a := fposmod(offset.angle() + PI * 0.5, TAU)
	var acc := 0.0
	for s in slices:
		acc += float(s["value"]) / total * TAU
		if a <= acc:
			return "%s: %s Schaden (%d %%)" % [s["label"], _fmt(float(s["value"])), roundi(float(s["value"]) / total * 100.0)]
	return ""

static func _fmt(v: float) -> String:
	return "%d" % roundi(v)

# Name einer Schadensursache aus Global.match_damage_detail.
static func cause_label(cause: String) -> String:
	match cause:
		"attack", "":
			return "Angriff"
		"shot":
			return "Schüsse"
		"melee":
			return "Nahkampf"
		"effect":
			return "Folgeschaden"
		"reflect":
			return "Reflexion"
	var text := HUD.kill_cause_short(cause)
	if cause.begins_with("hero:"):
		var kind := cause.get_slice(":", 2)
		if kind == "ult":
			text = "Ulti: " + text
	return text if text != "" else cause.capitalize()

static func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

static func _swatch(color: Color, w: float = 12.0, h: float = 12.0) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.custom_minimum_size = Vector2(w, h)
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect

static func _sorted_pairs(dict: Dictionary) -> Array:
	var pairs: Array = []
	for key in dict.keys():
		var v := float(dict[key])
		if v >= 0.5:
			pairs.append([str(key), v])
	pairs.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	return pairs

## Ganzer Block für einen Spieler: Kuchen mit Legende, darunter "erhalten von".
## name_func(slot) liefert den Anzeigenamen, color_func(slot) die Spielerfarbe.
static func build_panel(slot: int, name_func: Callable, color_func: Callable) -> VBoxContainer:
	var detail: Dictionary = Global.get_damage_detail(slot)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_build_dealt(detail.get("dealt", {})))
	box.add_child(_build_taken(slot, detail.get("taken", {}), name_func, color_func))
	return box

static func _build_dealt(dealt: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_label("SCHADEN NACH QUELLE", UiTheme.FS_M, Color(1.0, 0.65, 0.35)))
	var pairs := _sorted_pairs(dealt)
	if pairs.is_empty():
		box.add_child(_label("Noch kein Schaden verursacht.", UiTheme.FS_XS, UiTheme.TEXT_MUTED))
		return box

	var slices: Array = []
	var other := 0.0
	var sum := 0.0
	for i in range(pairs.size()):
		sum += float(pairs[i][1])
		# Ein einzelner Rest bekommt seinen Namen statt "Sonstiges".
		if i < MAX_SLICES or (i == MAX_SLICES and pairs.size() == MAX_SLICES + 1):
			slices.append({"label": cause_label(pairs[i][0]), "value": float(pairs[i][1]),
				"color": SLICE_COLORS[i] if i < SLICE_COLORS.size() else OTHER_COLOR})
		else:
			other += float(pairs[i][1])
	if other > 0.0:
		slices.append({"label": "Sonstiges", "value": other, "color": OTHER_COLOR})

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var pie = load("res://scripts/ui/damage_breakdown.gd").new()
	pie.custom_minimum_size = Vector2(PIE_SIZE, PIE_SIZE)
	pie.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pie.mouse_filter = Control.MOUSE_FILTER_PASS
	pie.setup(slices)
	row.add_child(pie)

	var legend := GridContainer.new()
	legend.columns = 3
	legend.add_theme_constant_override("h_separation", 8)
	legend.add_theme_constant_override("v_separation", 3)
	legend.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(legend)
	for s in slices:
		legend.add_child(_swatch(s["color"]))
		legend.add_child(_label(str(s["label"]), UiTheme.FS_XS, UiTheme.TEXT_SOFT))
		var pct := roundi(float(s["value"]) / sum * 100.0)
		var value := _label("%d %%  ·  %s" % [pct, _fmt(float(s["value"]))], UiTheme.FS_XS, Color.WHITE)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		legend.add_child(value)
	return box

static func _build_taken(slot: int, taken: Dictionary, name_func: Callable, color_func: Callable) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_label("SCHADEN ERHALTEN VON", UiTheme.FS_M, Color(0.95, 0.55, 0.55)))
	var pairs := _sorted_pairs(taken)
	if pairs.is_empty():
		box.add_child(_label("Noch keinen Schaden erhalten.", UiTheme.FS_XS, UiTheme.TEXT_MUTED))
		return box
	var sum := 0.0
	for p in pairs:
		sum += float(p[1])
	var top := float(pairs[0][1])

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 3)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(grid)
	for p in pairs:
		var key: String = p[0]
		var value: float = p[1]
		var who := "Umgebung"
		var color := ENV_COLOR
		if key == "horde":
			who = "Horden-Gegner"
			color = HORDE_COLOR
		elif key.begins_with("p"):
			var src := int(key.substr(1))
			who = str(name_func.call(src))
			color = color_func.call(src)
			if src == slot:
				who = "Selbst (%s)" % who
		var name_label := _label(who, UiTheme.FS_XS, UiTheme.TEXT_SOFT)
		name_label.custom_minimum_size.x = 170.0
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.clip_text = true
		grid.add_child(name_label)

		var track := Control.new()
		track.custom_minimum_size = Vector2(BAR_WIDTH, 12.0)
		track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		track.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg := _swatch(Color(1, 1, 1, 0.06), BAR_WIDTH, 12.0)
		track.add_child(bg)
		var bar := _swatch(color, maxf(2.0, BAR_WIDTH * value / maxf(top, 0.001)), 12.0)
		track.add_child(bar)
		grid.add_child(track)

		grid.add_child(_label("%s  ·  %d %%" % [_fmt(value), roundi(value / sum * 100.0)], UiTheme.FS_XS, Color.WHITE))
	return box
