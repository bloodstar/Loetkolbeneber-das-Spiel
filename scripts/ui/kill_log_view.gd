# Ohne class_name (per preload genutzt), damit kein Klassen-Cache-Eintrag nötig ist.
extends Control

## Kill-Log nach dem Match (Button im Endbildschirm): Zeitleiste wie bei
## einem DVR, eine Zeile pro Runde. Oben die hellgrüne Spur (Täter bzw. Kills
## des gewählten Spielers), unten die hellrote (Opfer bzw. seine Tode). Die
## Icons haben einen Rahmen in der Spielerfarbe. Filter nach Spieler und
## Ursache, Klick auf einen Marker oder Listeneintrag zeigt die Details,
## Pfeiltasten springen zum vorigen/nächsten passenden Eintrag.
## Daten: kill_log.gd (KillLog.entries).

const KillLog = preload("res://scripts/kill_log.gd")
const AbilityMedia = preload("res://scripts/ui/ability_media.gd")

const MARKER: float = 28.0
const MULTI_KILL_WINDOW: float = 0.3   # s: gleicher Täter = ein Angriff
const TRACK_H: float = 38.0
const LABEL_W: float = 150.0
const KILL_TINT: Color = Color(0.30, 0.85, 0.45, 0.13)
const DEATH_TINT: Color = Color(0.95, 0.30, 0.30, 0.13)
const ACCENT: Color = Color(1.0, 0.72, 0.30)

# Ursachen-Gruppen für den Filter.
const CATEGORIES: Array = [
	["all", "ALLE"], ["weapon", "WAFFE"], ["ability", "FÄHIGKEIT"], ["ult", "ULTI"],
	["card", "KARTE"], ["effect", "EFFEKT"], ["env", "UMGEBUNG"],
]

var hud: Node = null
var focus_slot: int = 0          # 0 = alle Spieler
var category: String = "all"
var selected: int = -1           # Index in KillLog.entries

var _player_row: HBoxContainer = null
var _cause_row: HBoxContainer = null
var _rows_box: VBoxContainer = null
var _list_box: VBoxContainer = null
var _detail_row: HBoxContainer = null
var _detail_label: Label = null
var _replay_button: Button = null
var _scroll: ScrollContainer = null
var _list_scroll: ScrollContainer = null
var _tracks: Array = []
var _list_buttons: Dictionary = {}   # entry index -> Button

static func category_of(cause: String) -> String:
	if cause.begins_with("hero:"):
		return "ult" if cause.ends_with(":ult") else "ability"
	if cause.begins_with("card:"):
		return "card"
	match cause:
		"shot", "melee", "chain", "dash", "attack", "explosion", "self":
			return "weapon"
		"ability", "name":
			return "ability"
		"ult":
			return "ult"
		"poison", "burn", "effect", "reflect", "time_stop":
			return "effect"
	return "env"

func setup(owner_hud: Node) -> void:
	hud = owner_hud
	name = "KillLogView"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.02, 0.04, 0.88)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# Fast bildschirmfüllend, damit die Liste rechts ~25 % der Breite bekommt.
	var center := MarginContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		center.add_theme_constant_override("margin_" + side, 24)
	add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.13, 0.98)
	style.set_corner_radius_all(14)
	style.set_border_width_all(4)
	style.border_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.85)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	margin.add_child(outer)

	var header := HBoxContainer.new()
	outer.add_child(header)
	var title := Label.new()
	title.text = "KILL-LOG · ZEITLEISTE"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", UiTheme.FS_XL)
	title.add_theme_color_override("font_color", ACCENT)
	header.add_child(title)
	var hint := Label.new()
	hint.text = "← / → springen · Klick zeigt Details"
	hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(hint)
	var close := Button.new()
	close.text = "SCHLIESSEN"
	close.custom_minimum_size = Vector2(150, 36)
	close.pressed.connect(func():
		SoundManager.play_sound("click")
		visible = false
	)
	header.add_child(close)

	_player_row = HBoxContainer.new()
	_player_row.add_theme_constant_override("separation", 6)
	outer.add_child(_player_row)
	_cause_row = HBoxContainer.new()
	_cause_row.add_theme_constant_override("separation", 6)
	outer.add_child(_cause_row)

	# Links 75 %: Zeitleiste und Textliste als eigene Abschnitte; rechts 25 %: Details.
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	outer.add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 3.0
	left.add_theme_constant_override("separation", 10)
	body.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)

	left.add_child(_section_title("ZEITLEISTE"))
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(_scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 8)
	_scroll.add_child(_rows_box)

	_scroll.size_flags_stretch_ratio = 1.6
	left.add_child(_section_title("ALLE EINTRÄGE"))
	_list_scroll = ScrollContainer.new()
	_list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_scroll.custom_minimum_size = Vector2(0, 160)
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(_list_scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 2)
	_list_scroll.add_child(_list_box)

	var detail := PanelContainer.new()
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var dstyle := StyleBoxFlat.new()
	dstyle.bg_color = Color(0.04, 0.05, 0.08, 0.95)
	dstyle.set_corner_radius_all(8)
	dstyle.set_border_width_all(1)
	dstyle.border_color = Color(1, 1, 1, 0.12)
	dstyle.content_margin_left = 12
	dstyle.content_margin_right = 12
	dstyle.content_margin_top = 8
	dstyle.content_margin_bottom = 8
	detail.add_theme_stylebox_override("panel", dstyle)
	right.add_child(_section_title("DETAILS"))
	right.add_child(detail)
	var dbox := VBoxContainer.new()
	dbox.add_theme_constant_override("separation", 12)
	detail.add_child(dbox)
	_detail_row = HBoxContainer.new()
	_detail_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_detail_row.clip_contents = true
	dbox.add_child(_detail_row)
	_detail_label = Label.new()
	_detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	_detail_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	dbox.add_child(_detail_label)
	# Kill-Replay (scripts/replay): Clip des gewählten Kills abspielen.
	_replay_button = Button.new()
	_replay_button.text = "▶  REPLAY ANSEHEN"
	_replay_button.custom_minimum_size = Vector2(0, 40)
	_replay_button.add_theme_font_size_override("font_size", UiTheme.FS_M)
	_replay_button.tooltip_text = "Den Clip dieses Kills abspielen (auch Enter). Jede Taste beendet ihn."
	_replay_button.visible = false
	_replay_button.pressed.connect(_play_selected_replay)
	dbox.add_child(_replay_button)

func _main_game() -> Node:
	return get_tree().get_first_node_in_group("main_game")

func _has_replay(e: Dictionary) -> bool:
	var main = _main_game()
	return main != null and e.has("rt") and main.has_kill_log_replay(int(e.get("round", 0)), float(e["rt"]))

func _play_selected_replay() -> void:
	if selected < 0 or selected >= KillLog.entries.size():
		return
	var e: Dictionary = KillLog.entries[selected]
	var main = _main_game()
	if main == null or not e.has("rt"):
		return
	SoundManager.play_sound("click")
	visible = false
	var ok: bool = main.play_kill_log_replay(int(e.get("round", 0)), float(e["rt"]), func(): visible = true)
	if not ok:
		visible = true

func _section_title(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.FS_M)
	l.add_theme_color_override("font_color", ACCENT)
	return l

func open(slot: int = 0) -> void:
	focus_slot = slot
	category = "all"
	selected = -1
	visible = true
	refresh()

func refresh() -> void:
	_build_player_chips()
	_build_cause_chips()
	_build_rows()
	_build_list()
	_update_selection()

# --- Filter ---

func _matches_player(e: Dictionary) -> bool:
	if focus_slot <= 0:
		return true
	return int(e.get("killer", 0)) == focus_slot or int(e.get("victim", 0)) == focus_slot \
		or is_assist(e, focus_slot)

static func is_assist(e: Dictionary, slot: int) -> bool:
	for a in e.get("assists", []):
		if int(a.get("slot", 0)) == slot:
			return true
	return false

func _matches_cause(e: Dictionary) -> bool:
	return category == "all" or category_of(str(e.get("cause", ""))) == category

func _matches(e: Dictionary) -> bool:
	return _matches_player(e) and _matches_cause(e)

func _chip(text: String, active: bool, color: Color, icon: Texture2D = null) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = icon
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", UiTheme.FS_S)
	b.add_theme_constant_override("icon_max_width", 20)
	for state in ["normal", "hover", "pressed", "focus"]:
		var st := StyleBoxFlat.new()
		st.bg_color = Color(color.r, color.g, color.b, 0.28 if active else (0.14 if state == "hover" else 0.06))
		st.set_corner_radius_all(6)
		st.set_border_width_all(2 if active else 1)
		st.border_color = Color(color.r, color.g, color.b, 0.95 if active else 0.4)
		st.content_margin_left = 8
		st.content_margin_right = 10
		b.add_theme_stylebox_override(state, st)
	return b

func _build_player_chips() -> void:
	_clear(_player_row)
	var lbl := Label.new()
	lbl.text = "SPIELER"
	lbl.custom_minimum_size = Vector2(90, 0)
	lbl.add_theme_font_size_override("font_size", UiTheme.FS_S)
	lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	_player_row.add_child(lbl)
	var all := _chip("ALLE", focus_slot <= 0, ACCENT)
	all.pressed.connect(_set_focus.bind(0))
	_player_row.add_child(all)
	for slot in Global.get_active_player_indices():
		var s := int(slot)
		var chip := _chip(_short_name(s), focus_slot == s, _player_color(s), CardMechanics.get_hero_icon(Global.get_player_hero_id(s)))
		chip.tooltip_text = "%s: Kills oben (Mithilfe kleiner), Tode unten" % Global.get_player_name(s)
		chip.pressed.connect(_set_focus.bind(s))
		_player_row.add_child(chip)

func _build_cause_chips() -> void:
	_clear(_cause_row)
	var lbl := Label.new()
	lbl.text = "URSACHE"
	lbl.custom_minimum_size = Vector2(90, 0)
	lbl.add_theme_font_size_override("font_size", UiTheme.FS_S)
	lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	_cause_row.add_child(lbl)
	for c in CATEGORIES:
		var id: String = c[0]
		var count := 0
		for e in KillLog.entries:
			if _matches_player(e) and (id == "all" or category_of(str(e.get("cause", ""))) == id):
				count += 1
		var chip := _chip("%s (%d)" % [c[1], count], category == id, Color(0.75, 0.82, 0.95))
		chip.disabled = count == 0 and id != "all"
		chip.pressed.connect(_set_category.bind(id))
		_cause_row.add_child(chip)

func _set_focus(slot: int) -> void:
	SoundManager.play_sound("click")
	focus_slot = slot
	if selected >= 0 and not _matches(KillLog.entries[selected]):
		selected = -1
	refresh()

func _set_category(id: String) -> void:
	SoundManager.play_sound("click")
	category = id
	if selected >= 0 and not _matches(KillLog.entries[selected]):
		selected = -1
	refresh()

# --- Zeitleiste ---

func _build_rows() -> void:
	_clear(_rows_box)
	_tracks.clear()
	var rounds: Array = KillLog.rounds()
	if rounds.is_empty():
		var none := Label.new()
		none.text = "In diesem Match ist niemand gestorben."
		none.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		_rows_box.add_child(none)
		return
	var top_text := "TÄTER"
	var bottom_text := "OPFER"
	for r in rounds:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_rows_box.add_child(row)
		var info := VBoxContainer.new()
		info.custom_minimum_size = Vector2(LABEL_W, 0)
		row.add_child(info)
		var rl := Label.new()
		rl.text = "RUNDE %d" % int(r)
		rl.add_theme_font_size_override("font_size", UiTheme.FS_M)
		rl.add_theme_color_override("font_color", UiTheme.TEXT)
		info.add_child(rl)
		var ml := Label.new()
		ml.text = KillLog.map_name(int(r))
		ml.add_theme_font_size_override("font_size", UiTheme.FS_XS)
		ml.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		ml.clip_text = true
		ml.custom_minimum_size = Vector2(LABEL_W, 0)
		info.add_child(ml)
		var track := Track.new()
		track.view = self
		track.round_no = int(r)
		track.length = KillLog.round_length(int(r))
		track.top_text = top_text
		track.bottom_text = bottom_text
		track.custom_minimum_size = Vector2(0, TRACK_H * 2.0 + 18.0)
		track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(track)
		_tracks.append(track)
		track.build()

## Marker einer Spur: Icon (Held oder Ursache) mit Rahmen in der Spielerfarbe.
## with_name: zusätzlich kleines Ursachen-Icon (Spieler-Filter); der Spieler ist an der Rahmenfarbe erkennbar.
func make_marker(entry_index: int, slot: int, cause: String, big: bool, streak: int, with_name: bool = false) -> Control:
	var holder := PanelContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.06, 0.09, 0.95)
	st.set_corner_radius_all(5)
	st.set_border_width_all(3 if big else 2)
	st.content_margin_left = 2
	st.content_margin_right = 2
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	var size_px := MARKER + (6.0 if big else 0.0)
	var tex: Texture2D = null
	var text := ""
	if slot > 0:
		st.border_color = _player_color(slot)
		tex = CardMechanics.get_hero_icon(Global.get_player_hero_id(slot))
	else:
		st.border_color = Color(1.0, 0.6, 0.25)
		tex = _cause_texture(cause)
		if tex == null and not cause.begins_with("card:"):
			text = HUD.kill_cause_short(cause)
	if streak >= 2:
		st.shadow_color = Color(UiTheme.GOLD.r, UiTheme.GOLD.g, UiTheme.GOLD.b, 0.7)
		st.shadow_size = 5
	holder.add_theme_stylebox_override("panel", st)
	holder.set_meta("style", st)
	holder.set_meta("entry", entry_index)
	var card: CardData = CardDatabase.get_card(cause.substr(5)) if slot <= 0 and cause.begins_with("card:") else null
	if card != null:
		st.border_color = CardDatabase.get_rarity_color(card.rarity)
		var card_icon := CardIcon.new()
		card_icon.setup(card, size_px - 8.0, false)
		card_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(card_icon)
	elif tex != null:
		var rect := TextureRect.new()
		rect.texture = tex
		rect.custom_minimum_size = Vector2(size_px - 8.0, size_px - 8.0)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if with_name and slot > 0:
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 3)
			hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_child(rect)
			hb.add_child(_small_cause_icon(cause, size_px - 12.0))
			holder.add_child(hb)
		else:
			holder.add_child(rect)
	else:
		var l := Label.new()
		l.text = text if text != "" else "?"
		l.custom_minimum_size = Vector2(maxf(size_px - 8.0, float(l.text.length()) * 7.0 + 6.0), size_px - 8.0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", UiTheme.FS_XXS)
		l.add_theme_color_override("font_color", Color(1.0, 0.7, 0.35))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(l)
	holder.tooltip_text = HUD.kill_tooltip(KillLog.entries[entry_index])
	holder.gui_input.connect(func(ev: InputEvent):
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			select_entry(entry_index)
	)
	return holder

## Kleines Ursachen-Symbol hinter dem Namen: Fähigkeits-Icon, Karten-Icon oder Kurztext.
func _small_cause_icon(cause: String, px: float) -> Control:
	var card: CardData = CardDatabase.get_card(cause.substr(5)) if cause.begins_with("card:") else null
	if card != null:
		var ci := CardIcon.new()
		ci.setup(card, px, false)
		ci.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return ci
	var tex := _cause_texture(cause)
	if tex != null:
		var r := TextureRect.new()
		r.texture = tex
		r.custom_minimum_size = Vector2(px, px)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if cause.ends_with(":ult"):
			r.modulate = UiTheme.GOLD.lightened(0.4)
		return r
	var l := Label.new()
	l.text = HUD.kill_cause_short(cause)
	l.custom_minimum_size = Vector2(float(l.text.length()) * 6.0 + 4.0, 0.0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", UiTheme.FS_XXS)
	l.add_theme_color_override("font_color", Color(0.75, 0.78, 0.85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _cause_texture(cause: String) -> Texture2D:
	if cause.begins_with("hero:"):
		var parts := cause.split(":")
		if parts.size() >= 3:
			return AbilityMedia.icon(parts[1], parts[2])
	if cause.begins_with("card:"):
		return null
	return null

# --- Liste ---

func _build_list() -> void:
	_clear(_list_box)
	_list_buttons.clear()
	var shown := 0
	for i in range(KillLog.entries.size()):
		var e: Dictionary = KillLog.entries[i]
		if not _matches(e):
			continue
		shown += 1
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 32)
		b.clip_contents = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = HUD.kill_tooltip(e)
		var st := StyleBoxFlat.new()
		st.bg_color = _list_tint(e)
		st.set_corner_radius_all(5)
		st.content_margin_left = 10
		b.add_theme_stylebox_override("normal", st)
		var hover := st.duplicate() as StyleBoxFlat
		hover.bg_color = hover.bg_color.lightened(0.15)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.add_theme_stylebox_override("focus", st)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 10
		b.add_child(row)
		var when := Label.new()
		when.text = "R%d · %s s" % [int(e.get("round", 0)), HUD._fmt_num(float(e.get("t", 0.0)))]
		when.custom_minimum_size = Vector2(90, 0)
		when.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		when.add_theme_font_size_override("font_size", UiTheme.FS_S)
		when.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		when.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(when)
		var kill_row: HBoxContainer = hud.build_kill_row(e)
		_ignore_mouse(kill_row)
		row.add_child(kill_row)
		if _has_replay(e):
			var play := Label.new()
			play.text = "▶"
			play.tooltip_text = "Replay vorhanden"
			play.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			play.add_theme_color_override("font_color", ACCENT)
			play.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(play)
		b.pressed.connect(select_entry.bind(i))
		_list_box.add_child(b)
		_list_buttons[i] = b
	if shown == 0:
		var none := Label.new()
		none.text = "Keine Einträge für diesen Filter."
		none.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		_list_box.add_child(none)

func _list_tint(e: Dictionary) -> Color:
	if focus_slot > 0:
		if int(e.get("killer", 0)) == focus_slot and int(e.get("victim", 0)) != focus_slot:
			return Color(KILL_TINT.r, KILL_TINT.g, KILL_TINT.b, 0.16)
		if int(e.get("victim", 0)) == focus_slot:
			return Color(DEATH_TINT.r, DEATH_TINT.g, DEATH_TINT.b, 0.16)
	return Color(1, 1, 1, 0.04)

func _ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in node.get_children():
		_ignore_mouse(c)

# --- Auswahl ---

func select_entry(index: int) -> void:
	if index < 0 or index >= KillLog.entries.size():
		return
	selected = index
	_update_selection()
	var b: Button = _list_buttons.get(index, null)
	if b != null and is_instance_valid(b):
		_list_scroll.ensure_control_visible(b)

func _update_selection() -> void:
	for t in _tracks:
		if is_instance_valid(t):
			t.update_highlight(selected)
	for i in _list_buttons.keys():
		var b: Button = _list_buttons[i]
		var st := b.get_theme_stylebox("normal") as StyleBoxFlat
		if st != null:
			st.set_border_width_all(2 if i == selected else 0)
			st.border_color = ACCENT
	_clear(_detail_row)
	_replay_button.visible = false
	if selected < 0:
		_detail_label.text = "Marker oder Eintrag anklicken für Details."
		return
	var e: Dictionary = KillLog.entries[selected]
	var row: HBoxContainer = hud.build_kill_row(e)
	_detail_row.add_child(row)
	_detail_label.text = HUD.kill_tooltip(e)
	_replay_button.visible = _has_replay(e)

func _visible_indices() -> Array:
	var out: Array = []
	for i in range(KillLog.entries.size()):
		if _matches(KillLog.entries[i]):
			out.append(i)
	return out

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER) and _replay_button.visible:
		_play_selected_replay()
		get_viewport().set_input_as_handled()
		return
	if key.keycode != KEY_LEFT and key.keycode != KEY_RIGHT:
		return
	var list := _visible_indices()
	if list.is_empty():
		return
	var pos := list.find(selected)
	if pos < 0:
		pos = 0 if key.keycode == KEY_RIGHT else list.size() - 1
	else:
		pos = clampi(pos + (1 if key.keycode == KEY_RIGHT else -1), 0, list.size() - 1)
	select_entry(int(list[pos]))
	get_viewport().set_input_as_handled()

# --- Hilfen ---

func _player_color(slot: int) -> Color:
	return HUD.player_color(slot)

func _short_name(slot: int) -> String:
	var n := Global.get_player_name(slot)
	return n if n.length() <= 12 else n.substr(0, 11) + "…"

func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

## Eine Runde: zwei getönte Spuren, Zeitachse, Marker.
class Track extends Control:
	var view = null
	var round_no: int = 0
	var length: float = 20.0
	var top_text: String = ""
	var bottom_text: String = ""
	var _markers: Array = []   # [Control, t, lane(0 oben, 1 unten, 2 Mitte), entry]
	var _dots: Array = []      # [t, entry] andere Tode (Mittellinie)

	func build() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		var focus: int = view.focus_slot
		var names: bool = focus > 0
		# Jeder Kill ist ein Paar: Täter oben, Opfer unten – auch im Spielerfilter.
		var last_top: Dictionary = {}   # killer -> [t, marker] für Mehrfach-Kills
		for i in range(KillLog.entries.size()):
			var e: Dictionary = KillLog.entries[i]
			if int(e.get("round", 0)) != round_no:
				continue
			var t := float(e.get("t", 0.0))
			var killer := int(e.get("killer", 0))
			var victim := int(e.get("victim", 0))
			if killer == victim:
				killer = 0
			var cause := str(e.get("cause", ""))
			var big := _is_last_in_round(i)
			var streak := int(e.get("streak", 0))
			var assist := false
			if focus > 0 and killer != focus and victim != focus:
				if view.is_assist(e, focus):
					assist = true
				else:
					_dots.append([t, i])
					continue
			# Ein Angriff tötet mehrere: Täter oben nur einmal, Opfer unten nebeneinander.
			var prev = last_top.get(killer) if killer > 0 else null
			if prev != null and absf(t - float(prev[0])) <= MULTI_KILL_WINDOW:
				var pm: Control = prev[1]
				pm.set_meta("entries", (pm.get_meta("entries", []) as Array) + [i])
				if big:
					var pst: StyleBoxFlat = pm.get_meta("style")
					pst.set_border_width_all(3)
			else:
				var top: Control = view.make_marker(i, killer, cause, big, streak, names)
				top.set_meta("entries", [i])
				if assist:
					top.set_meta("assist", true)
				_add(top, t, 0, i)
				if killer > 0:
					last_top[killer] = [t, top]
			var bottom: Control = view.make_marker(i, victim, cause, big, 0, names)
			if assist:
				bottom.set_meta("assist", true)
			_add(bottom, t, 1, i)
		resized.connect(_layout)
		_layout()
		# Label-Größen stehen erst nach dem ersten Frame fest.
		_layout.call_deferred()
		update_highlight(view.selected)

	func _is_last_in_round(index: int) -> bool:
		for j in range(index + 1, KillLog.entries.size()):
			if int(KillLog.entries[j].get("round", 0)) == round_no:
				return false
		return true

	func _add(marker: Control, t: float, lane: int, entry: int) -> void:
		add_child(marker)
		_markers.append([marker, t, lane, entry])

	# Rechts so viel Platz, dass der breiteste Marker am Rundenende noch ganz hineinpasst.
	var _pad_right: float = 22.0

	func _x_for(t: float) -> float:
		var pad := 22.0
		return pad + clampf(t / maxf(1.0, length), 0.0, 1.0) * maxf(1.0, size.x - pad - _pad_right)

	func _layout() -> void:
		var right_edge := [-INF, -INF]   # je Spur: rechter Rand des letzten Markers
		_pad_right = 22.0
		for m in _markers:
			_pad_right = maxf(_pad_right, (m[0] as Control).get_combined_minimum_size().x + 8.0)
		for m in _markers:
			var c: Control = m[0]
			var ms: Vector2 = c.get_combined_minimum_size()
			c.size = ms
			var lane := int(m[2])
			var y := 4.0 + (TRACK_H - ms.y) * 0.5 if lane == 0 else TRACK_H + 14.0 + (TRACK_H - ms.y) * 0.5
			# Linksbündig am Zeitpunkt; gleichzeitige Tode nebeneinander statt übereinander.
			var x := maxf(_x_for(float(m[1])), float(right_edge[lane]) + 3.0)
			c.position = Vector2(x, y)
			right_edge[lane] = x + ms.x
		queue_redraw()

	func update_highlight(selected: int) -> void:
		for m in _markers:
			var c: Control = m[0]
			var e: Dictionary = KillLog.entries[int(m[3])]
			var on: bool = view._matches_cause(e)
			var assist: bool = c.has_meta("assist")
			c.modulate.a = (0.6 if assist else 1.0) if on else 0.22
			var st: StyleBoxFlat = c.get_meta("style")
			if int(m[3]) == selected or (c.get_meta("entries", []) as Array).has(selected):
				st.bg_color = Color(0.35, 0.3, 0.12, 1.0)
				c.scale = Vector2(1.18, 1.18)
				c.pivot_offset = c.size * 0.5
			else:
				st.bg_color = Color(0.05, 0.06, 0.09, 0.95)
				c.scale = Vector2(0.75, 0.75) if assist else Vector2.ONE
				c.pivot_offset = c.size * 0.5
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		draw_rect(Rect2(0, 4, w, TRACK_H), KILL_TINT, true)
		draw_rect(Rect2(0, TRACK_H + 14.0, w, TRACK_H), DEATH_TINT, true)
		var mid := TRACK_H + 9.0
		draw_line(Vector2(0, mid), Vector2(w, mid), Color(1, 1, 1, 0.18), 1.0)
		var font := get_theme_default_font()
		if font != null:
			draw_string(font, Vector2(6, 16), top_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.95, 0.6, 0.55))
			draw_string(font, Vector2(6, TRACK_H + 26.0), bottom_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.55, 0.55, 0.55))
			# Sekundenmarken alle 10 s.
			var step := 10.0
			var s := step
			while s < length:
				var x := _x_for(s)
				draw_line(Vector2(x, mid - 3), Vector2(x, mid + 3), Color(1, 1, 1, 0.25), 1.0)
				draw_string(font, Vector2(x + 2, mid + 4), "%ds" % int(s), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1, 0.3))
				s += step
		for d in _dots:
			draw_circle(Vector2(_x_for(float(d[0])), mid), 3.5, Color(0.75, 0.78, 0.85, 0.5))
