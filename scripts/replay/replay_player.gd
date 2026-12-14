# Ohne class_name (per preload genutzt), damit kein Klassen-Cache-Eintrag nötig ist.
extends Node2D

## Spielt Kill-Clips (kill_replay.gd) ab: Das Spiel pausiert, die echten
## Figuren und Geschosse werden ausgeblendet, und eigene Nachbildungen
## (is_replica wie beim Online-Client) laufen die aufgenommenen Snapshots ab.
## Die Kamera folgt dem Schützen (DynamicCamera.start_replay_cam). Effekte und
## Flächen kommen aus den aufgenommenen Ereignissen. Jede Taste überspringt.

const KillReplay := preload("res://scripts/replay/kill_replay.gd")

signal finished

## Zeitlupe rund um jeden Todestreffer, schneller zwischen den Kills eines Multikills.
const SLOWMO_SPEED: float = 0.5
const SLOWMO_BEFORE: float = 0.5
const SLOWMO_AFTER: float = 0.15
const GAP_SPEED: float = 1.5
## Erst nach dieser Zeit (Echtzeit) lässt sich überspringen, damit ein noch
## gehaltener Schuss-Knopf den Clip nicht sofort beendet.
const SKIP_DELAY: float = 0.5
const HIDE_GROUPS := ["player", "bullet", "tower", "block_mine", "druid_wall",
	"effect_zone", "phantom_decoy", "round_effect"]

var main = null
## Für NetFx "mobj" (bewegliche Map-Objekte).
var level_generator: Node = null

var _playing: bool = false
var _clips: Array = []
var _clip_i: int = -1
var _clip: Dictionary = {}
var _frames: Array = []
var _events: Array = []
var _look: Dictionary = {}
var _fi: int = 0
var _ei: int = 0
var _t: float = 0.0
var _t_start: float = 0.0
var _t_end: float = 0.0
var _kills_seen: int = 0
var _elapsed_real: float = 0.0
var _world: Node2D = null
var _players: Dictionary = {}
var _reg := {"bullets": {}, "towers": {}, "mines": {}, "walls": {}, "ents": {}}
var _hidden: Array = []
var _modes: Array = []
var _paused_by_me: bool = false

var _overlay: CanvasLayer = null
var _title: Label = null
var _tags: Label = null
var _pop: Label = null
var _pop_time: float = 0.0
var _bar: ColorRect = null
var _bar_bg: ColorRect = null
var _dot: Label = null
var _cards_panel: PanelContainer = null
var _cards_box: VBoxContainer = null
## Höchstens so viele neue Karten pro Spieler, der Rest als "+n".
const MAX_CARD_CHIPS: int = 6

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_overlay()

func is_playing() -> bool:
	return _playing

## Startet die Clips nacheinander. false, wenn keiner abspielbar ist.
func play(clips: Array) -> bool:
	stop()
	var ok: Array = []
	for c in clips:
		if c is Dictionary and KillReplay.has_frames_for(c):
			ok.append(c)
	if ok.is_empty():
		return false
	_clips = ok
	_clip_i = -1
	_begin()
	_next_clip()
	return _playing

## Bricht ab, ohne finished zu senden (Rundenabbruch, Draft vom Host).
func stop() -> void:
	if _playing:
		_end(false)

## Für NetFx "pfx"/"barrier_break" und Türme: Nachbildung des Slots.
func get_player(slot: int) -> Player:
	var p = _players.get(slot, null)
	return p if p != null and is_instance_valid(p) else null

# --- Ablauf ---

func _begin() -> void:
	_playing = true
	_elapsed_real = 0.0
	level_generator = main.get("level_generator") if main != null else null
	_hidden.clear()
	for g in _hide_groups():
		for n in get_tree().get_nodes_in_group(g):
			if n is CanvasItem and is_instance_valid(n) and (n as CanvasItem).visible and not is_ancestor_of(n):
				(n as CanvasItem).visible = false
				_hidden.append(n)
	# HUD (Killfeed, Ansagen, Leisten) zeigt den Stand nach der Runde: ausblenden.
	var hud = main.get("hud") if main != null else null
	if hud is CanvasLayer and (hud as CanvasLayer).visible:
		(hud as CanvasLayer).visible = false
		_hidden.append(hud)
	_modes.clear()
	for key in ["camera", "arena_view", "lava_anim"]:
		var node = main.get(key) if main != null else null
		if node is Node and is_instance_valid(node):
			_modes.append([node, (node as Node).process_mode])
			(node as Node).process_mode = Node.PROCESS_MODE_ALWAYS
	_paused_by_me = not get_tree().paused
	get_tree().paused = true
	_overlay.visible = true

func _hide_groups() -> Array:
	var groups := HIDE_GROUPS.duplicate()
	groups.append(NetEntity.GROUP)
	return groups

func _next_clip() -> void:
	_clear_world()
	_clip_i += 1
	if _clip_i >= _clips.size():
		_end(true)
		return
	_clip = _clips[_clip_i]
	var data := KillReplay.extract(_clip)
	_frames = data.get("frames", [])
	_events = data.get("events", [])
	_look = data.get("look", {})
	if _frames.size() < 2:
		_next_clip()
		return
	_world = Node2D.new()
	_world.name = "ReplayWorld"
	add_child(_world)
	_fi = 0
	_ei = 0
	_kills_seen = 0
	_t_start = float(_frames[0]["rt"])
	_t = _t_start
	_t_end = minf(float(_clip.get("t1", _t)), float(_frames[_frames.size() - 1]["rt"]))
	_apply_frame(_frames[0])
	var cam = main.get("camera")
	if cam != null and is_instance_valid(cam):
		cam.start_replay_cam(get_player(int(_clip.get("killer", 0))))
	_update_banner()
	_update_cards_panel()

func _end(emit: bool) -> void:
	_playing = false
	_clear_world()
	for child in get_children():
		if child != _overlay:
			child.queue_free()
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
	for entry in _modes:
		if is_instance_valid(entry[0]):
			(entry[0] as Node).process_mode = entry[1]
	_modes.clear()
	var cam = main.get("camera") if main != null else null
	if cam != null and is_instance_valid(cam):
		cam.stop_replay_cam()
	if main != null and main.has_method("_update_lava_overlay"):
		main._update_lava_overlay()
	if _paused_by_me:
		get_tree().paused = false
	_paused_by_me = false
	_overlay.visible = false
	if emit:
		finished.emit()

func _clear_world() -> void:
	if _world != null and is_instance_valid(_world):
		_world.queue_free()
	_world = null
	_players.clear()
	for key in _reg.keys():
		(_reg[key] as Dictionary).clear()

func _process(delta: float) -> void:
	if not _playing or _world == null:
		return
	_elapsed_real += delta
	_t = minf(_t + delta * _speed_at(_t), _t_end)
	while _fi + 1 < _frames.size() and float(_frames[_fi + 1]["rt"]) <= _t:
		_fi += 1
		_apply_frame(_frames[_fi])
	_interpolate()
	while _ei < _events.size() and float(_events[_ei]["t"]) <= _t:
		_play_event(_events[_ei])
		_ei += 1
	_update_kills()
	_update_overlay(delta)
	if _t >= _t_end:
		_next_clip()

func _input(event: InputEvent) -> void:
	if not _playing or _elapsed_real < SKIP_DELAY:
		return
	var pressed := false
	if event is InputEventKey:
		pressed = event.pressed and not event.echo
	elif event is InputEventMouseButton or event is InputEventJoypadButton:
		pressed = event.pressed
	if pressed:
		get_viewport().set_input_as_handled()
		_end(true)

func _speed_at(t: float) -> float:
	var kills: Array = _clip.get("kills_rt", [])
	for kt in kills:
		if t >= float(kt) - SLOWMO_BEFORE and t <= float(kt) + SLOWMO_AFTER:
			return SLOWMO_SPEED
	if kills.size() > 1 and t > float(kills[0]) and t < float(kills[kills.size() - 1]):
		return GAP_SPEED
	return 1.0

# --- Snapshots anwenden ---

func _apply_frame(frame: Dictionary) -> void:
	var list = frame.get("players", [])
	if list is Array:
		for i in range((list as Array).size()):
			var slot := i + 1
			var d = list[i]
			var p := get_player(slot)
			if d is Dictionary and not (d as Dictionary).is_empty():
				if p == null:
					p = _make_player(slot, d)
				var state: Dictionary = d
				if not p.has_meta("replay_look"):
					p.set_meta("replay_look", true)
					state = (d as Dictionary).duplicate()
					state.merge(_look.get(slot, {}), false)
				p.apply_network_state(state)
			elif p != null and p.visible:
				p.visible = false
				SoundManager.play_sound("death", 0.08, -1.0)
	if main == null:
		return
	_apply_lava(frame)
	main._sync_bullets_into(frame.get("bullets", []), _reg["bullets"], _world)
	main._sync_towers_into(frame.get("towers", []), _reg["towers"], _world)
	main._sync_mines_into(frame.get("mines", []), _reg["mines"], _world)
	main._sync_druid_walls_into(frame.get("dwalls", []), _reg["walls"], _world)
	main._sync_entities_into(frame.get("ents", []), _reg["ents"], _world)

## Lava (Sudden Death, Lavaturm, Lava-Flut) auf dem Stand des Snapshots.
func _apply_lava(frame: Dictionary) -> void:
	if not frame.has("lv"):
		return
	var lava = main.get("lava_anim")
	if lava == null or not is_instance_valid(lava):
		return
	var y := float(frame["lv"])
	lava.visible = y < INF
	if lava.visible:
		lava.set_surface_y(y)

func _make_player(slot: int, d: Dictionary) -> Player:
	var p: Player = main.player_scene.instantiate()
	p.player_index = slot
	p.team_id = Global.get_team_for_slot(slot)
	p.is_replica = true
	p.replay_view = true
	p.position = d.get("pos", Vector2.ZERO)
	_world.add_child(p)
	p.net_target_pos = p.position
	_players[slot] = p
	if slot == int(_clip.get("killer", 0)):
		var cam = main.get("camera")
		if cam != null and is_instance_valid(cam):
			cam.start_replay_cam(p)
	return p

## Figuren gleiten zwischen zwei Snapshots (20-25 pro Sekunde) statt zu springen.
func _interpolate() -> void:
	if _fi + 1 >= _frames.size():
		return
	var a: Dictionary = _frames[_fi]
	var b: Dictionary = _frames[_fi + 1]
	var ta := float(a["rt"])
	var tb := float(b["rt"])
	var w := clampf((_t - ta) / maxf(tb - ta, 0.001), 0.0, 1.0)
	var la = a.get("players", [])
	var lb = b.get("players", [])
	if not (la is Array and lb is Array):
		return
	for slot in _players.keys():
		var p := get_player(int(slot))
		var i := int(slot) - 1
		if p == null or not p.visible or i >= (la as Array).size() or i >= (lb as Array).size():
			continue
		var da = la[i]
		var db = lb[i]
		if not (da is Dictionary and db is Dictionary) or da.is_empty() or db.is_empty():
			continue
		var pos: Vector2 = (da.get("pos", p.global_position) as Vector2).lerp(db.get("pos", p.global_position), w)
		if pos.distance_to(p.global_position) < 250.0 or w >= 1.0:
			p.global_position = pos
		p.net_target_pos = pos
		if da.has("az") and db.has("az"):
			p.arena_z = lerpf(float(da["az"]), float(db["az"]), w)
	_interpolate_bullets(a, b, w)

## Kugeln ebenfalls zwischen zwei Snapshots gleiten lassen; sonst springen
## sie in der Zeitlupe von Snapshot zu Snapshot.
func _interpolate_bullets(a: Dictionary, b: Dictionary, w: float) -> void:
	var reg: Dictionary = _reg["bullets"]
	if reg.is_empty():
		return
	var next := {}
	for entry in b.get("bullets", []):
		next[int(entry.get("id", 0))] = entry
	for entry in a.get("bullets", []):
		var id := int(entry.get("id", 0))
		var bullet = reg.get(id, null)
		var to = next.get(id, null)
		if bullet == null or not is_instance_valid(bullet) or to == null:
			continue
		var pos: Vector2 = (entry.get("pos", Vector2.ZERO) as Vector2).lerp(to.get("pos", Vector2.ZERO), w)
		bullet.net_target_pos = pos
		bullet.global_position = pos

func _play_event(e: Dictionary) -> void:
	var a: Dictionary = e.get("a", {})
	match str(e.get("k", "")):
		"fx":
			var args: Dictionary = a.get("args", {})
			# Nur-für-einen-Slot-Töne (Nachladen) gehören nicht ins Replay.
			if args.has("o"):
				return
			NetFx.play(self, str(a.get("fx", "")), args)
		"zone":
			var zone_owner := get_player(int(a.get("owner_index", 0)))
			if zone_owner != null:
				zone_owner.spawn_network_zone(a)
		"zone_refresh":
			if _world != null:
				EffectZone.apply_refresh(_world.get_children(), a)
		"zone_end":
			var pos: Vector2 = a.get("pos", Vector2.ZERO)
			var kind := int(a.get("kind", -1))
			if _world == null:
				return
			for child in _world.get_children():
				var z := child as EffectZone
				if z != null and int(z.kind) == kind and z.global_position.distance_to(pos) < 24.0 and not z.is_queued_for_deletion():
					z.queue_free()
					break

# --- Kamera und Anzeige ---

func _update_kills() -> void:
	var kills: Array = _clip.get("kills_rt", [])
	var victims: Array = _clip.get("victims", [])
	while _kills_seen < kills.size() and _t >= float(kills[_kills_seen]):
		_kills_seen += 1
		if kills.size() > 1:
			_show_pop("%d / %d" % [_kills_seen, kills.size()] if _kills_seen < kills.size() else KillReplay._multi_label(kills.size()))
	# Kamera: das nächste Opfer (bis kurz nach seinem Tod) mit ins Bild nehmen.
	var cam = main.get("camera")
	if cam == null or not is_instance_valid(cam):
		return
	var next_victim: Node2D = null
	for i in range(kills.size()):
		var kt := float(kills[i])
		if _t <= kt + 0.4 and _t >= kt - 2.5 and i < victims.size():
			next_victim = get_player(int(victims[i]))
			break
	cam.set_replay_secondary(next_victim)

func _update_banner() -> void:
	var killer := int(_clip.get("killer", 0))
	var killer_name := Global.get_player_name(killer) if killer > 0 else ""
	var head := "MVP-CLIP" if _clips.size() == 1 else "MVP-CLIP %d/%d" % [_clip_i + 1, _clips.size()]
	# Aus dem Kill-Log: kein MVP, sondern ein Replay dieser Runde.
	if _clip.has("_arch"):
		head = "REPLAY · RUNDE %d" % int(_clip.get("round", 0))
	_title.text = "%s  ·  %s" % [head, killer_name]
	var tags: Array = _clip.get("tags", [])
	_tags.text = "  ·  ".join(PackedStringArray(tags)) if not tags.is_empty() else "Kill"
	_pop.visible = false

## Links: welche Karten jeder vor dieser Runde gewählt hat (aus der Rundeninfo).
## Archivierte Clips bringen ihre eigene Info mit, sonst die laufende Runde.
func _update_cards_panel() -> void:
	for child in _cards_box.get_children():
		_cards_box.remove_child(child)
		child.queue_free()
	var item := KillReplay._archived_item(_clip)
	var info: Dictionary = item.get("info", {}) if not item.is_empty() else {}
	if item.is_empty() and main != null:
		info = main.get("_round_info")
	var picks: Dictionary = info.get("cards", {}) if info is Dictionary else {}
	var slots: Array = []
	var killer := int(_clip.get("killer", 0))
	if killer > 0:
		slots.append(killer)
	var others: Array = []
	for key in picks.keys():
		var s := int(key)
		if s != killer:
			others.append(s)
	others.sort()
	slots.append_array(others)
	var shown := 0
	for slot in slots:
		var row: Dictionary = picks.get(str(slot), {})
		var fresh: Array = row.get("new", [])
		if fresh.is_empty():
			continue
		_cards_box.add_child(_make_card_row(slot, fresh))
		shown += 1
	if shown == 0:
		_cards_panel.visible = false
		return
	var head := Label.new()
	head.text = "GEWÄHLT VOR RUNDE %d" % int(_clip.get("round", 0))
	head.add_theme_font_override("font", UiTheme.FONT_BOLD)
	head.add_theme_font_size_override("font_size", UiTheme.FS_S)
	head.add_theme_color_override("font_color", UiTheme.GOLD)
	_cards_box.add_child(head)
	_cards_box.move_child(head, 0)
	_cards_panel.visible = true
	_cards_panel.reset_size()

func _make_card_row(slot: int, ids: Array) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label := Label.new()
	var hero: HeroData = Global.get_hero(Global.get_player_hero_id(slot))
	name_label.text = Global.get_player_name(slot) + ((" · " + hero.name) if hero != null else "")
	name_label.add_theme_font_override("font", UiTheme.FONT_BOLD)
	name_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	name_label.add_theme_color_override("font_color", HUD.player_color(slot))
	box.add_child(name_label)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(flow)
	var count := 0
	for id in ids:
		var card: CardData = CardDatabase.get_card(str(id))
		if card == null:
			continue
		if count >= MAX_CARD_CHIPS:
			var more := Label.new()
			more.text = "+%d" % (ids.size() - count)
			more.add_theme_font_size_override("font_size", UiTheme.FS_S)
			more.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
			flow.add_child(more)
			break
		flow.add_child(_make_card_chip(card))
		count += 1
	return box

func _make_card_chip(card: CardData) -> Control:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	var title := Label.new()
	title.text = card.title
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", UiTheme.FS_S)
	title.add_theme_color_override("font_color", card.color)
	row.add_child(title)
	return chip

func _show_pop(text: String) -> void:
	_pop.text = text
	_pop.visible = true
	_pop_time = 1.1
	_pop.scale = Vector2(1.4, 1.4)

func _update_overlay(delta: float) -> void:
	var span := maxf(0.001, _t_end - _t_start)
	var frac := clampf((_t - _t_start) / span, 0.0, 1.0)
	_bar.size.x = _bar_bg.size.x * frac
	_dot.modulate.a = 0.55 + 0.45 * sin(_elapsed_real * 6.0)
	if _pop.visible:
		_pop_time -= delta
		_pop.scale = _pop.scale.lerp(Vector2.ONE, minf(1.0, 10.0 * delta))
		_pop.pivot_offset = _pop.size * 0.5
		_pop.modulate.a = clampf(_pop_time / 0.3, 0.0, 1.0)
		if _pop_time <= 0.0:
			_pop.visible = false

func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 30
	_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay.visible = false
	add_child(_overlay)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(root)
	# Kinobalken oben und unten.
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0, 0, 0, 0.82)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_left = 0.0
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if top else 1.0
		bar.anchor_bottom = 0.0 if top else 1.0
		bar.offset_top = 0.0 if top else -74.0
		bar.offset_bottom = 74.0 if top else 0.0
		root.add_child(bar)
	_dot = Label.new()
	_dot.text = "● REPLAY"
	_dot.add_theme_font_override("font", UiTheme.FONT_BOLD)
	_dot.add_theme_font_size_override("font_size", UiTheme.FS_L)
	_dot.add_theme_color_override("font_color", Color(1.0, 0.25, 0.25))
	_dot.position = Vector2(24, 24)
	root.add_child(_dot)
	_title = Label.new()
	_title.add_theme_font_override("font", UiTheme.FONT_DISPLAY)
	_title.add_theme_font_size_override("font_size", UiTheme.FS_H2)
	_title.add_theme_color_override("font_color", UiTheme.GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 6.0
	_title.offset_bottom = 44.0
	root.add_child(_title)
	_tags = Label.new()
	_tags.add_theme_font_override("font", UiTheme.FONT_BOLD)
	_tags.add_theme_font_size_override("font_size", UiTheme.FS_M)
	_tags.add_theme_color_override("font_color", UiTheme.TEXT)
	_tags.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tags.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_tags.offset_top = 44.0
	_tags.offset_bottom = 70.0
	root.add_child(_tags)
	_pop = Label.new()
	_pop.add_theme_font_override("font", UiTheme.FONT_DISPLAY)
	_pop.add_theme_font_size_override("font_size", UiTheme.FS_DISPLAY)
	_pop.add_theme_color_override("font_color", UiTheme.ACCENT_LIGHT)
	_pop.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_pop.add_theme_constant_override("outline_size", 10)
	_pop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pop.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_pop.offset_left = -400.0
	_pop.offset_right = 400.0
	_pop.offset_top = 110.0
	_pop.offset_bottom = 190.0
	_pop.visible = false
	root.add_child(_pop)
	_bar_bg = ColorRect.new()
	_bar_bg.color = Color(1, 1, 1, 0.15)
	_bar_bg.anchor_left = 0.2
	_bar_bg.anchor_right = 0.8
	_bar_bg.anchor_top = 1.0
	_bar_bg.anchor_bottom = 1.0
	_bar_bg.offset_top = -44.0
	_bar_bg.offset_bottom = -38.0
	_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bar_bg)
	_bar = ColorRect.new()
	_bar.color = UiTheme.GOLD
	_bar.size = Vector2(0, 6)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_bg.add_child(_bar)
	# Links unter dem Kinobalken: Karten, die vor dieser Runde gewählt wurden.
	_cards_panel = PanelContainer.new()
	_cards_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.04, 0.05, 0.08, 0.78)
	panel_style.set_corner_radius_all(8)
	panel_style.set_border_width_all(1)
	panel_style.border_color = Color(1.0, 0.82, 0.25, 0.45)
	panel_style.set_content_margin_all(10)
	_cards_panel.add_theme_stylebox_override("panel", panel_style)
	_cards_panel.position = Vector2(18, 90)
	_cards_panel.custom_minimum_size = Vector2(0, 0)
	_cards_panel.visible = false
	root.add_child(_cards_panel)
	_cards_box = VBoxContainer.new()
	_cards_box.add_theme_constant_override("separation", 8)
	_cards_box.custom_minimum_size = Vector2(300, 0)
	_cards_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards_panel.add_child(_cards_box)
	var hint := Label.new()
	hint.text = "Beliebige Taste: überspringen"
	hint.add_theme_font_override("font", UiTheme.FONT_BODY)
	hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -32.0
	hint.offset_bottom = -8.0
	root.add_child(hint)
