# Ohne class_name (per preload genutzt), damit kein Klassen-Cache-Eintrag nötig ist.
extends CanvasLayer

## Hauptmenü → MATCHVERLAUF: links die gespeicherten Matches (MatchHistory),
## rechts alles vom Win-Screen (Ergebnis, Statistik, Ehrungen), dazu pro Runde
## Karte, gewählte Karten und die Kill-Clips zum Abspielen sowie das Kill-Log.
## Beim Ansehen setzt main.load_history_view Namen/Helden des alten Matches.

const MatchHistory := preload("res://scripts/match_history.gd")
const KillLogViewScript := preload("res://scripts/ui/kill_log_view.gd")
const DamageBreakdownScript := preload("res://scripts/ui/damage_breakdown.gd")
const RadarChartScript := preload("res://scripts/ui/radar_chart.gd")

signal closed

const STAT_HEADERS := ["Spieler", "Punkte", "Kills", "Tode", "Schaden", "Nahkampf", "Barriere", "Heilung", "Treffer", "Runden"]
const MAX_CARD_CHIPS: int = 8

var _list_box: VBoxContainer = null
var _detail: VBoxContainer = null
var _detail_scroll: ScrollContainer = null
var _back_btn: Button = null
var _root: Control = null
var _kill_log: Control = null
var _metas: Array = []
var _selected_id: String = ""
var _record: Dictionary = {}
# Spieler-Detail: Leiste zum Umschalten und der Block darunter.
var _player_slot: int = 0
var _player_tabs: HBoxContainer = null
var _player_box: VBoxContainer = null

func _ready() -> void:
	layer = 46
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()

func is_open() -> bool:
	return visible

func open_screen() -> void:
	# Das Kill-Log baut seine Zeilen über die HUD-Hilfen (build_kill_row).
	var main = _main_game()
	if main != null and _kill_log.hud == null:
		_kill_log.hud = main.get("hud")
	_metas = MatchHistory.list()
	_rebuild_list()
	visible = true
	if not _metas.is_empty():
		_select(str(_metas[0].get("id", "")))
	else:
		_show_empty()
	_back_btn.grab_focus()

func close_screen() -> void:
	if not visible:
		return
	visible = false
	_record = {}
	var main = _main_game()
	if main != null:
		main.clear_history_view()
	closed.emit()

func _main_game() -> Node:
	return get_tree().get_first_node_in_group("main_game")

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		SoundManager.play_sound("click")
		if _kill_log != null and _kill_log.visible:
			_kill_log.visible = false
			return
		close_screen()

# --- Aufbau ---

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.78)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(shade)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 40
	panel.offset_top = 30
	panel.offset_right = -40
	panel.offset_bottom = -30
	panel.add_theme_stylebox_override("panel", WorkshopStyle.panel_box())
	_root.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	margin.add_child(body)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	body.add_child(header)
	var title := Label.new()
	title.text = "MATCHVERLAUF"
	title.theme_type_variation = &"TitleLabel"
	title.add_theme_font_size_override("font_size", UiTheme.FS_H1)
	title.add_theme_color_override("font_color", WorkshopStyle.CYAN_LIGHT)
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.2, 0.2))
	title.add_theme_constant_override("outline_size", 6)
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_back_btn = Button.new()
	_back_btn.text = "ZURÜCK"
	_back_btn.custom_minimum_size = Vector2(200, 48)
	WorkshopStyle.style_button(_back_btn, false, UiTheme.FS_L)
	_back_btn.pressed.connect(func():
		SoundManager.play_sound("click")
		close_screen())
	header.add_child(_back_btn)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	body.add_child(split)

	var list_scroll := ScrollContainer.new()
	list_scroll.custom_minimum_size = Vector2(380, 0)
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(list_scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 6)
	list_scroll.add_child(_list_box)

	_detail_scroll = ScrollContainer.new()
	_detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(_detail_scroll)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 12)
	_detail_scroll.add_child(_detail)

	_kill_log = KillLogViewScript.new()
	_kill_log.setup(null)
	add_child(_kill_log)

func _rebuild_list() -> void:
	_clear(_list_box)
	if _metas.is_empty():
		var l := _label("Noch keine Matches gespeichert.\nNach jedem Match landet es hier.", UiTheme.FS_BODY, UiTheme.TEXT_MUTED)
		_list_box.add_child(l)
		return
	for m in _metas:
		_list_box.add_child(_make_list_button(m))

func _make_list_button(m: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(360, 74)
	b.toggle_mode = true
	b.button_pressed = str(m.get("id", "")) == _selected_id
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	var names: Array = []
	for p in m.get("players", []):
		names.append("%s %d" % [str(p.get("name", "")), int(p.get("score", 0))])
	var winner := str(m.get("winner_text", "")).split("\n")[0].replace("🏆", "").strip_edges()
	b.text = "%s · %s\n%s\n%s" % [str(m.get("time", "")), str(m.get("mode", "")), winner, "  ".join(PackedStringArray(names))]
	b.add_theme_font_size_override("font_size", UiTheme.FS_S)
	b.set_meta("match_id", str(m.get("id", "")))
	b.pressed.connect(func():
		SoundManager.play_sound("click")
		_select(str(m.get("id", ""))))
	return b

func _show_empty() -> void:
	_clear(_detail)
	_detail.add_child(_label("Spiel ein Match zu Ende, dann siehst du hier Ergebnis, Statistik, Ehrungen, Karten und Replays.", UiTheme.FS_BODY, UiTheme.TEXT_MUTED))

func _select(id: String) -> void:
	_selected_id = id
	for b in _list_box.get_children():
		if b is Button:
			(b as Button).button_pressed = str(b.get_meta("match_id", "")) == id
	_record = MatchHistory.load_match(id)
	var main = _main_game()
	if main != null and not _record.is_empty():
		main.load_history_view(_record)
	_build_detail()

# --- Detailansicht ---

func _build_detail() -> void:
	_clear(_detail)
	_detail_scroll.scroll_vertical = 0
	if _record.is_empty():
		_detail.add_child(_label("Match konnte nicht geladen werden.", UiTheme.FS_BODY, UiTheme.TEXT_MUTED))
		return
	var winner := _label(str(_record.get("winner_text", "")), UiTheme.FS_H2, UiTheme.GOLD)
	winner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.add_child(winner)
	var sub := _label("%s · %s · %d Runden" % [str(_record.get("time", "")), str(_record.get("mode_name", "")),
		(_record.get("rounds", []) as Array).size()], UiTheme.FS_S, UiTheme.TEXT_MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.add_child(sub)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	_detail.add_child(actions)
	var log_btn := Button.new()
	log_btn.text = "KILL-LOG ÖFFNEN"
	log_btn.custom_minimum_size = Vector2(240, 42)
	log_btn.disabled = (_record.get("kill_log", []) as Array).is_empty()
	log_btn.pressed.connect(func():
		SoundManager.play_sound("click")
		_kill_log.open(0))
	actions.add_child(log_btn)
	var full_btn := Button.new()
	full_btn.text = "▶  GANZES MATCH"
	full_btn.custom_minimum_size = Vector2(240, 42)
	full_btn.disabled = (_record.get("full_rounds", []) as Array).is_empty()
	full_btn.tooltip_text = "Alle Runden komplett abspielen, mit Zeitleiste." if not full_btn.disabled \
		else "Für dieses Match ist kein ganzes Replay gespeichert (nur die neuesten %d Matches)." % MatchHistory.MAX_FULL_MATCHES
	full_btn.pressed.connect(_play_full.bind(0))
	actions.add_child(full_btn)
	var del_btn := Button.new()
	del_btn.text = "LÖSCHEN"
	del_btn.custom_minimum_size = Vector2(160, 42)
	del_btn.pressed.connect(_on_delete_pressed.bind(del_btn))
	actions.add_child(del_btn)

	_detail.add_child(_section("MATCH-STATISTIK"))
	_detail.add_child(_build_stats_grid())
	_build_player_section()
	var honors: Array = _record.get("honors", [])
	if not honors.is_empty():
		_detail.add_child(_section("EHRUNGEN"))
		var grid := GridContainer.new()
		grid.columns = mini(4, honors.size())
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		_detail.add_child(grid)
		for h in honors:
			grid.add_child(MatchHonors.make_tile(h.get("honor", {}), h.get("info", {}), str(h.get("who", ""))))
	_detail.add_child(_section("RUNDEN"))
	for info in _record.get("rounds", []):
		_detail.add_child(_build_round(info))

func _on_delete_pressed(btn: Button) -> void:
	# Zweimal klicken: erst nachfragen, dann löschen.
	if not btn.has_meta("armed"):
		btn.set_meta("armed", true)
		btn.text = "WIRKLICH LÖSCHEN?"
		return
	SoundManager.play_sound("click")
	MatchHistory.delete(_selected_id)
	var main = _main_game()
	if main != null:
		main.clear_history_view()
	_selected_id = ""
	_metas = MatchHistory.list()
	_rebuild_list()
	if not _metas.is_empty():
		_select(str(_metas[0].get("id", "")))
	else:
		_record = {}
		_show_empty()

func _build_stats_grid() -> Control:
	var grid := GridContainer.new()
	grid.columns = STAT_HEADERS.size()
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 4)
	for text in STAT_HEADERS:
		var h := _label(text, UiTheme.FS_S, UiTheme.TEXT_MUTED)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if text == "Spieler" else HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(h)
	var mvp := int(_record.get("mvp", 0))
	for p in _record.get("players", []):
		var slot := int(p.get("slot", 0))
		var st: Dictionary = p.get("stats", {})
		var display := str(p.get("display", p.get("name", "")))
		if slot == mvp:
			display = "★ " + display
		if not str(p.get("title", "")).is_empty():
			display += "\n«%s»" % str(p.get("title", ""))
		grid.add_child(_label(display, UiTheme.FS_S, p.get("color", Color.WHITE)))
		var shots := float(st.get("shots_fired", 0.0))
		var acc := "0%" if shots <= 0.0 else "%d%%" % int(round(float(st.get("shots_hit", 0.0)) / shots * 100.0))
		var values := [str(int(p.get("score", 0))), str(int(st.get("kills", 0.0))), str(int(st.get("deaths", 0.0))),
			str(int(st.get("damage_dealt", 0.0))), str(int(st.get("melee_damage", 0.0))),
			str(int(st.get("damage_blocked", 0.0))), str(int(st.get("healing_done", 0.0))), acc,
			str(int(st.get("rounds_won", 0.0)))]
		for v in values:
			var l := _label(v, UiTheme.FS_S, UiTheme.GOLD if slot == mvp else UiTheme.TEXT)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			grid.add_child(l)
	return grid

# --- Spieler-Detail: Statistik, Schadens-Kuchen und Karten eines Spielers ---

func _build_player_section() -> void:
	var players: Array = _record.get("players", [])
	if players.is_empty():
		return
	_detail.add_child(_section("SPIELER-STATISTIK"))
	_player_tabs = HBoxContainer.new()
	_player_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_player_tabs.add_theme_constant_override("separation", 6)
	_detail.add_child(_player_tabs)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.10, 0.85)
	style.set_corner_radius_all(8)
	style.set_border_width_all(1)
	style.border_color = Color(0.35, 0.55, 0.70, 0.5)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	_detail.add_child(panel)
	_player_box = VBoxContainer.new()
	_player_box.add_theme_constant_override("separation", 10)
	panel.add_child(_player_box)
	# Auswahl bleibt beim Wechsel zwischen Matches, wenn der Slot existiert.
	var keep := false
	for p in players:
		if int(p.get("slot", 0)) == _player_slot:
			keep = true
	if not keep:
		_player_slot = int(players[0].get("slot", 0))
	_show_player(_player_slot)

func _show_player(slot: int) -> void:
	_player_slot = slot
	_clear(_player_tabs)
	var player: Dictionary = {}
	for p in _record.get("players", []):
		var s := int(p.get("slot", 0))
		if s == slot:
			player = p
		var btn := Button.new()
		btn.text = str(p.get("display", p.get("name", "")))
		btn.toggle_mode = true
		btn.button_pressed = s == slot
		btn.add_theme_font_size_override("font_size", UiTheme.FS_S)
		btn.add_theme_color_override("font_color", p.get("color", Color.WHITE))
		btn.custom_minimum_size = Vector2(120, 36)
		btn.pressed.connect(func():
			SoundManager.play_sound("click")
			_show_player(s), CONNECT_DEFERRED)
		_player_tabs.add_child(btn)
	_clear(_player_box)
	if player.is_empty():
		return
	var color: Color = player.get("color", Color.WHITE)
	var hero: HeroData = Global.get_hero(str(player.get("hero", "")))
	var head := "%s · %d Punkte" % [str(player.get("display", player.get("name", ""))).to_upper(), int(player.get("score", 0))]
	if hero != null:
		head += " · " + hero.name
	_player_box.add_child(_label(head, UiTheme.FS_L, color))
	if not str(player.get("title", "")).is_empty():
		_player_box.add_child(_label("«%s»" % str(player.get("title", "")), UiTheme.FS_S, UiTheme.TEXT_MUTED))

	# Links die Zahlen, rechts daneben die zwei Schadens-Kuchen (wie im Tab).
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	_player_box.add_child(row)
	row.add_child(_build_player_stats(player.get("stats", {})))
	var detail = player.get("damage_detail", null)
	if detail is Dictionary:
		row.add_child(DamageBreakdownScript.build_panel(slot, _roster_name, _roster_color, detail))
	else:
		var hint := _label("Schadens-Kuchen gibt es erst für Matches,\ndie nach diesem Update gespielt wurden.", UiTheme.FS_S, UiTheme.TEXT_MUTED)
		hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(hint)

	var cards: Array = []
	for id in player.get("cards", []):
		var card: CardData = CardDatabase.get_card(str(id))
		if card != null:
			cards.append(card)
	_player_box.add_child(_section("KARTEN (%d)" % cards.size()))
	if cards.is_empty():
		_player_box.add_child(_label("Keine Upgrade-Karten.", UiTheme.FS_S, UiTheme.TEXT_MUTED))
		return
	var charts := RadarChartScript.build_card_charts(cards, 4, Vector2(200, 170))
	charts.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_player_box.add_child(charts)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	_player_box.add_child(grid)
	var main = _main_game()
	var hud = main.get("hud") if main != null else null
	for card in cards:
		var tile: Control = hud._create_tab_card(card) if hud != null and hud.has_method("_create_tab_card") else _card_chip(card)
		tile.custom_minimum_size.x = 260
		tile.tooltip_text = CardMechanics.tooltip(card, true)
		grid.add_child(tile)

func _build_player_stats(st: Dictionary) -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 3)
	var shots := float(st.get("shots_fired", 0.0))
	var acc := "–" if shots <= 0.0 else "%d %%" % int(round(float(st.get("shots_hit", 0.0)) / shots * 100.0))
	var kills := float(st.get("kills", 0.0))
	var deaths := float(st.get("deaths", 0.0))
	var rows := [
		["KILLS", "%d" % int(kills), Color(1.0, 0.55, 0.45)],
		["TODE", "%d" % int(deaths), Color(0.75, 0.75, 0.85)],
		["K/D", "%.2f" % (kills / maxf(1.0, deaths)), Color(1.0, 0.82, 0.35)],
		["RUNDEN GEWONNEN", "%d" % int(st.get("rounds_won", 0.0)), UiTheme.GOLD],
		["SCHADEN", "%d" % int(st.get("damage_dealt", 0.0)), Color(1.0, 0.65, 0.35)],
		["FÄHIGKEITSSCHADEN", "%d" % int(st.get("ability_damage", 0.0)), Color(0.82, 0.68, 1.0)],
		["NAHKAMPFSCHADEN", "%d" % int(st.get("melee_damage", 0.0)), Color(1.0, 0.72, 0.42)],
		["SCHADEN ERHALTEN", "%d" % int(st.get("damage_taken", 0.0)), Color(0.95, 0.55, 0.55)],
		["GEBLOCKT", "%d (%d Treffer)" % [int(st.get("damage_blocked", 0.0)), int(st.get("blocked_hits", 0.0))], Color(0.55, 0.85, 1.0)],
		["HEILUNG", "%d" % int(st.get("healing_done", 0.0)), Color(0.45, 0.95, 0.50)],
		["SCHÜSSE", "%d / %d" % [int(st.get("shots_hit", 0.0)), int(shots)], Color(0.85, 0.85, 0.90)],
		["TREFFERQUOTE", acc, Color(0.45, 0.90, 1.0)],
	]
	for r in rows:
		grid.add_child(_label(str(r[0]), UiTheme.FS_XS, UiTheme.TEXT_MUTED))
		grid.add_child(_label(str(r[1]), UiTheme.FS_S, r[2]))
	return grid

func _roster_name(slot: int) -> String:
	for p in _record.get("players", []):
		if int(p.get("slot", 0)) == slot:
			return str(p.get("display", p.get("name", "")))
	return "Spieler %d" % slot

func _roster_color(slot: int) -> Color:
	for p in _record.get("players", []):
		if int(p.get("slot", 0)) == slot:
			return p.get("color", Color.WHITE)
	return Color.WHITE

func _build_round(info: Dictionary) -> Control:
	var round_no := int(info.get("round", 0))
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.10, 0.85)
	style.set_corner_radius_all(8)
	style.set_border_width_all(1)
	style.border_color = Color(0.35, 0.55, 0.70, 0.5)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var map_name := str(info.get("map_name", info.get("map", "")))
	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 14)
	box.add_child(head_row)
	head_row.add_child(_label("RUNDE %d · %s" % [round_no, map_name], UiTheme.FS_M, WorkshopStyle.CYAN_LIGHT))
	var has_full := false
	for fr in _record.get("full_rounds", []):
		if int(fr.get("round", 0)) == round_no:
			has_full = true
	if has_full:
		var round_btn := Button.new()
		round_btn.text = "▶ RUNDE KOMPLETT"
		round_btn.add_theme_font_size_override("font_size", UiTheme.FS_S)
		round_btn.pressed.connect(_play_full.bind(round_no))
		head_row.add_child(round_btn)

	var picks: Dictionary = info.get("cards", {})
	var any_pick := false
	for p in _record.get("players", []):
		var slot := int(p.get("slot", 0))
		var fresh: Array = (picks.get(str(slot), {}) as Dictionary).get("new", [])
		if fresh.is_empty():
			continue
		if not any_pick:
			box.add_child(_label("Vor der Runde gewählt", UiTheme.FS_S, UiTheme.TEXT_MUTED))
			any_pick = true
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		var name_label := _label(str(p.get("name", "")), UiTheme.FS_S, p.get("color", Color.WHITE))
		name_label.custom_minimum_size = Vector2(150, 0)
		row.add_child(name_label)
		var flow := HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		row.add_child(flow)
		var n := 0
		for id in fresh:
			var card: CardData = CardDatabase.get_card(str(id))
			if card == null:
				continue
			if n >= MAX_CARD_CHIPS:
				flow.add_child(_label("+%d" % (fresh.size() - n), UiTheme.FS_S, UiTheme.TEXT_MUTED))
				break
			flow.add_child(_card_chip(card))
			n += 1

	var clips: Array = []
	for item in _record.get("clips", []):
		var c: Dictionary = item.get("clip", {})
		if int(c.get("round", 0)) == round_no:
			clips.append(c)
	if clips.is_empty():
		box.add_child(_label("Keine Kill-Clips in dieser Runde.", UiTheme.FS_S, UiTheme.TEXT_MUTED))
	else:
		box.add_child(_label("Kill-Clips", UiTheme.FS_S, UiTheme.TEXT_MUTED))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		box.add_child(flow)
		for c in clips:
			flow.add_child(_clip_button(c))
	return panel

func _clip_button(c: Dictionary) -> Button:
	var killer := int(c.get("killer", 0))
	var victims: Array = []
	for v in c.get("victims", []):
		victims.append(Global.get_player_name(int(v)))
	var tags: Array = c.get("tags", [])
	var b := Button.new()
	b.text = "▶  %s → %s%s" % [Global.get_player_name(killer), ", ".join(PackedStringArray(victims)),
		("  ·  " + " · ".join(PackedStringArray(tags))) if not tags.is_empty() else ""]
	b.add_theme_font_size_override("font_size", UiTheme.FS_S)
	b.add_theme_color_override("font_color", HUD.player_color(killer))
	b.custom_minimum_size = Vector2(0, 36)
	b.pressed.connect(_play_clip.bind(c))
	return b

func _play_clip(c: Dictionary) -> void:
	var main = _main_game()
	var kills: Array = c.get("kills_rt", [])
	if main == null or kills.is_empty():
		return
	SoundManager.play_sound("click")
	# Hauptmenü und diese Ansicht blendet main während des Replays aus.
	main.play_kill_log_replay(int(c.get("round", 0)), float(kills[0]))

func _play_full(start_round: int) -> void:
	var main = _main_game()
	if main == null:
		return
	SoundManager.play_sound("click")
	main.play_full_match_replay(start_round)

# --- Hilfen ---

func _card_chip(card: CardData) -> Control:
	var chip := PanelContainer.new()
	chip.tooltip_text = CardMechanics.tooltip(card, true)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.11, 0.15, 0.94)
	style.set_corner_radius_all(6)
	style.set_border_width_all(1)
	style.border_color = CardDatabase.get_rarity_color(card.rarity)
	style.content_margin_left = 4
	style.content_margin_right = 8
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(row)
	var icon := CardIcon.new()
	icon.setup(card, 22.0, false)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var title := _label(card.title, UiTheme.FS_S, card.color)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	return chip

func _section(text: String) -> Label:
	var l := _label(text, UiTheme.FS_BODY, Color(0.55, 0.85, 1.0, 1.0))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text.length() > 60 else TextServer.AUTOWRAP_OFF
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
