class_name DynamicCamera
extends Camera2D

@export var min_zoom: float = 0.65
# Untergrenze für große Karten ohne Scrollen (88 x 50 Kacheln), die bei
# min_zoom nicht ganz ins Bild passen. Die Kamera zoomt dort nie weiter heraus;
# stehen die Spieler weiter auseinander, folgt sie den eigenen (lokalen)
# Spielern wie in Scroll-Levels, und Randpfeile zeigen die übrigen.
# 0.75 statt vorher 0.55 (Jochen 2026-12-04: immer noch zu weit weg).
@export var big_map_min_zoom: float = 0.75
# Nächste Zoomstufe der Arena-Kamera. 0.96 statt 1.25 (rund 30 % weiter
# draußen), damit zwei nah kämpfende Spieler nicht zu groß im Bild sind.
@export var max_zoom: float = 0.96
@export var zoom_margin: float = 240.0
# Arena (Draufsicht): fester Zoom, die Kamera zoomt nie heraus, sondern folgt
# den lokalen Spielern und bleibt innerhalb der Karte.
@export var arena_zoom: float = 0.96
# Rand um die Karte (Randmauer), Norden etwas mehr wegen der Mauerhöhe.
const ARENA_VIEW_PAD := Vector4(80.0, 160.0, 80.0, 80.0) # links, oben, rechts, unten
@export var follow_speed: float = 6.0
@export var intro_start_zoom: float = 1.65
@export var intro_duration: float = 2.2

var targets: Array[Node2D] = []

# Scroll-Levels: Die Kamera folgt nur den Spielern in focus_targets (lokale
# Spieler) und bleibt innerhalb von world_rect. Alle anderen Ziele bekommen
# einen Randpfeil, sobald sie außerhalb des Bildes sind.
var scroll_mode: bool = false
var focus_targets: Array[Node2D] = []
var world_rect: Rect2 = Rect2()
@export var scroll_max_zoom: float = 1.0
var _indicator_layer: CanvasLayer
var _indicator_canvas: Control

# Rundenstart-Intro: Die Kamera beginnt nah am lokalen Charakter und zoomt
# anschließend zur normalen Übersicht über alle Spieler heraus.
var _intro_focus: Node2D = null
var _intro_elapsed: float = 0.0
var _intro_duration: float = 0.0
var _intro_start_zoom: float = 1.0
var _intro_active: bool = false

# Kill-Cam: Beim rundenentscheidenden Tod zoomt die Kamera nah auf Todesort
# und Schützen. Läuft in Echtzeit, weil main.gd dabei Engine.time_scale senkt.
@export var kill_cam_zoom: float = 2.0
@export var kill_cam_blend_time: float = 0.35
# Ist der Schütze weiter weg, als beide nah ins Bild passen, zeigt die
# Kamera nur den Todesort.
@export var kill_cam_min_fit_zoom: float = 1.25
var _kill_cam_active: bool = false
var _kill_cam_point: Vector2 = Vector2.ZERO
var _kill_cam_killer: Node2D = null
var _kill_cam_elapsed: float = 0.0
var _kill_cam_from_pos: Vector2 = Vector2.ZERO
var _kill_cam_from_zoom: float = 1.0

# Screen Shake
# Vorausblick: Die Kamera schiebt sich ein Stück in Richtung Mauszeiger
# (Fadenkreuz), weich nachgezogen. Nur wenn genau ein Mensch an diesem
# Bildschirm spielt; bei geteiltem Bildschirm würde sie hin und her ziehen.
@export var look_ahead_strength: float = 0.28
# Höchstens dieser Anteil der sichtbaren Bildbreite bzw. -höhe.
@export var look_ahead_max: float = 0.16
# Verlauf: 1 = linear (Schwenk erst spürbar Richtung Bildrand), größer = der
# Schwenk setzt schon nahe der Bildmitte deutlich ein und flacht zum Rand ab.
@export var look_ahead_curve: float = 2.0
@export var look_ahead_speed: float = 4.0
var _look: Vector2 = Vector2.ZERO

var trauma: float = 0.0
var trauma_decay: float = 2.5
var max_offset: Vector2 = Vector2(16.0, 16.0)

func _ready() -> void:
	add_to_group("dynamic_camera")
	_indicator_layer = CanvasLayer.new()
	_indicator_layer.layer = 5
	add_child(_indicator_layer)
	_indicator_canvas = Control.new()
	_indicator_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_indicator_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_indicator_canvas.draw.connect(_draw_offscreen_indicators)
	_indicator_layer.add_child(_indicator_canvas)

## Schaltet zwischen Arena-Kamera (alle Spieler im Bild) und Scroll-Kamera
## (folgt den lokalen Spielern, begrenzt auf die Karte) um.
func configure_world(rect: Rect2, scrolling: bool, local_targets: Array[Node2D]) -> void:
	world_rect = rect
	scroll_mode = scrolling
	focus_targets = local_targets.duplicate()
	if scrolling and not ArenaMode.active:
		# Etwas Rand, damit die Gummiwand am Kartenrand sichtbar bleibt.
		limit_left = int(rect.position.x - 140.0)
		limit_right = int(rect.end.x + 140.0)
		limit_top = int(rect.position.y - 260.0)
		limit_bottom = int(rect.end.y + 140.0)
	else:
		limit_left = -10000000
		limit_right = 10000000
		limit_top = -10000000
		limit_bottom = 10000000
	if _indicator_canvas:
		_indicator_canvas.queue_redraw()

func _active_targets() -> Array[Node2D]:
	if not scroll_mode:
		return targets
	var result: Array[Node2D] = []
	for t in focus_targets:
		if is_instance_valid(t) and t.visible and targets.has(t):
			result.append(t)
	# Eigener Spieler tot oder Zuschauer: allen verbleibenden Spielern folgen.
	return result if not result.is_empty() else targets

## Bildmitte, auf die die Arena-Kamera zielt: Mitte aller Spieler, ohne
## Glättung, Intro, Kill-Cam und Shake. Hängt nur von den synchronisierten
## Spielerpositionen ab und ist damit auf allen Clients gleich. Vector2.INF,
## wenn es keine Ziele gibt.
func get_shared_view_center() -> Vector2:
	var bounds := Rect2()
	var found := false
	for t in targets:
		if not is_instance_valid(t) or not t.visible:
			continue
		if not found:
			bounds = Rect2(t.global_position, Vector2.ZERO)
			found = true
		else:
			bounds = bounds.expand(t.global_position)
	return bounds.get_center() if found else Vector2.INF

func add_target(node: Node2D) -> void:
	if not targets.has(node):
		targets.append(node)

func remove_target(node: Node2D) -> void:
	targets.erase(node)

func shake(amount: float = 0.4) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

# Startet den Rundenstart-Zoom am übergebenen Charakter. duration <= 0 nutzt
# den exportierten Standardwert; dasselbe gilt für start_zoom.
func start_round_intro(focus: Node2D, duration: float = -1.0, start_zoom: float = -1.0) -> void:
	if not is_instance_valid(focus):
		return
	_intro_focus = focus
	_intro_elapsed = 0.0
	_intro_duration = maxf(0.05, duration if duration > 0.0 else intro_duration)
	_intro_start_zoom = maxf(0.05, start_zoom if start_zoom > 0.0 else intro_start_zoom)
	_intro_active = true
	stop_kill_cam()
	global_position = focus.global_position
	zoom = Vector2(_intro_start_zoom, _intro_start_zoom)
	trauma = 0.0
	offset = Vector2.ZERO

func cancel_round_intro() -> void:
	_intro_active = false
	_intro_focus = null
	_intro_elapsed = 0.0

func is_round_intro_active() -> bool:
	return _intro_active

func get_round_intro_focus() -> Node2D:
	return _intro_focus

## Startet die Kill-Cam am Todesort. killer darf null sein (Lava, Selbsttod).
func start_kill_cam(point: Vector2, killer: Node2D = null) -> void:
	cancel_round_intro()
	_kill_cam_active = true
	_kill_cam_point = point
	_kill_cam_killer = killer
	_kill_cam_elapsed = 0.0
	_kill_cam_from_pos = global_position
	_kill_cam_from_zoom = zoom.x

# --- Kill-Replay: Kamera folgt dem Schützen, das Opfer kommt mit ins Bild,
# solange beide bei mindestens replay_min_fit_zoom hineinpassen. ---
@export var replay_zoom: float = 1.35
@export var replay_min_fit_zoom: float = 0.8
var _replay_active: bool = false
var _replay_focus: Node2D = null
var _replay_secondary: Node2D = null
## Match-Replay: ohne Fokus alle diese Figuren ins Bild nehmen.
var _replay_group: Array = []

func start_replay_cam(focus: Node2D) -> void:
	cancel_round_intro()
	stop_kill_cam()
	_replay_active = true
	_replay_focus = focus
	_replay_secondary = null
	if is_instance_valid(focus):
		global_position = focus.global_position
		zoom = Vector2(replay_zoom, replay_zoom)

func set_replay_secondary(node: Node2D) -> void:
	_replay_secondary = node

## Match-Replay: Fokus wechseln (null = alle aus set_replay_group).
func set_replay_focus(focus: Node2D) -> void:
	_replay_focus = focus
	_replay_secondary = null

func set_replay_group(nodes: Array) -> void:
	_replay_group = nodes

func stop_replay_cam() -> void:
	_replay_active = false
	_replay_focus = null
	_replay_secondary = null
	_replay_group = []

func _process_replay_cam(real_delta: float) -> void:
	if not is_instance_valid(_replay_focus):
		_process_replay_group(real_delta)
		return
	var center := _replay_focus.global_position
	var target_zoom := replay_zoom
	if is_instance_valid(_replay_secondary) and _replay_secondary.visible:
		var other := _replay_secondary.global_position
		var span := (other - center).abs()
		var screen_size := get_viewport_rect().size
		var fit := minf(screen_size.x / maxf(span.x + 360.0, 1.0), screen_size.y / maxf(span.y + 300.0, 1.0))
		if fit >= replay_min_fit_zoom:
			center = (center + other) * 0.5
			target_zoom = minf(replay_zoom, fit)
	if ArenaMode.active:
		center = _arena_clamp_center(center, target_zoom)
	var weight := minf(1.0, 5.0 * real_delta)
	global_position = global_position.lerp(center, weight)
	zoom = zoom.lerp(Vector2(target_zoom, target_zoom), weight)

## Alle sichtbaren Figuren einrahmen (Match-Replay ohne Fokus).
func _process_replay_group(real_delta: float) -> void:
	var box := Rect2()
	var any := false
	for n in _replay_group:
		if n is Node2D and is_instance_valid(n) and (n as Node2D).visible:
			var pos := (n as Node2D).global_position
			if not any:
				box = Rect2(pos, Vector2.ZERO)
				any = true
			else:
				box = box.expand(pos)
	if not any:
		return
	var screen_size := get_viewport_rect().size
	var fit := minf(screen_size.x / maxf(box.size.x + 420.0, 1.0), screen_size.y / maxf(box.size.y + 340.0, 1.0))
	var target_zoom := clampf(fit, 0.45, replay_zoom * 0.9)
	var center := box.get_center()
	if ArenaMode.active:
		center = _arena_clamp_center(center, target_zoom)
	var weight := minf(1.0, 4.0 * real_delta)
	global_position = global_position.lerp(center, weight)
	zoom = zoom.lerp(Vector2(target_zoom, target_zoom), weight)

func stop_kill_cam() -> void:
	_kill_cam_active = false
	_kill_cam_killer = null
	_kill_cam_elapsed = 0.0

func is_kill_cam_active() -> bool:
	return _kill_cam_active

# Mittelpunkt und Zoom der Kill-Cam: Todesort und Schütze zusammen, solange
# beide nah genug beieinander sind, sonst nur der Todesort.
func _kill_cam_frame() -> Array:
	var center := _kill_cam_point
	var target_zoom := kill_cam_zoom
	if is_instance_valid(_kill_cam_killer) and _kill_cam_killer.visible:
		var killer_pos := _kill_cam_killer.global_position
		var span := (killer_pos - _kill_cam_point).abs()
		var screen_size := get_viewport_rect().size
		var fit := minf(screen_size.x / maxf(span.x + 320.0, 1.0), screen_size.y / maxf(span.y + 260.0, 1.0))
		if fit >= kill_cam_min_fit_zoom:
			center = (_kill_cam_point + killer_pos) * 0.5
			target_zoom = minf(kill_cam_zoom, fit)
	return [center, target_zoom]

func _process_kill_cam(real_delta: float) -> void:
	var frame := _kill_cam_frame()
	var center: Vector2 = frame[0]
	var target_zoom: float = frame[1]
	if _kill_cam_elapsed < kill_cam_blend_time:
		_kill_cam_elapsed = minf(_kill_cam_elapsed + real_delta, kill_cam_blend_time)
		var eased := smoothstep(0.0, 1.0, _kill_cam_elapsed / maxf(kill_cam_blend_time, 0.001))
		global_position = _kill_cam_from_pos.lerp(center, eased)
		var zoom_value := lerpf(_kill_cam_from_zoom, target_zoom, eased)
		zoom = Vector2(zoom_value, zoom_value)
	else:
		var weight := minf(1.0, follow_speed * real_delta)
		global_position = global_position.lerp(center, weight)
		zoom = zoom.lerp(Vector2(target_zoom, target_zoom), weight)

func _process(delta: float) -> void:
	# Filter dead targets
	targets = targets.filter(func(t): return is_instance_valid(t))
	focus_targets = focus_targets.filter(func(t): return is_instance_valid(t))
	if _indicator_canvas:
		_indicator_canvas.queue_redraw()

	# delta ist um Engine.time_scale verkürzt; Kill-Cam und Shake laufen in Echtzeit.
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	if _replay_active:
		_process_replay_cam(real_delta)
		_apply_shake(real_delta)
		_apply_arena_squash()
		return
	if _kill_cam_active:
		_process_kill_cam(real_delta)
		_apply_shake(real_delta)
		_apply_arena_squash()
		return

	if targets.is_empty():
		return
	var active := _active_targets()
	_update_look_ahead(real_delta)
	
	# Midpoint calculation
	var bounds = Rect2(active[0].global_position, Vector2.ZERO)
	for t in active:
		bounds = bounds.expand(t.global_position)
	
	var target_center = bounds.get_center()
	
	# Zoom calculation
	var screen_size = get_viewport_rect().size
	var width_zoom = screen_size.x / maxf(bounds.size.x + zoom_margin * 2.0, 1.0)
	var height_zoom = screen_size.y / maxf(bounds.size.y + zoom_margin * 2.0, 1.0)
	var target_zoom = clampf(minf(width_zoom, height_zoom), _effective_min_zoom(screen_size), scroll_max_zoom if scroll_mode else max_zoom)
	if ArenaMode.active:
		target_zoom = arena_zoom
	elif _is_big_map(screen_size):
		# Große Karte: Passen nicht alle Spieler ins Bild, folgt die Kamera den
		# eigenen Spielern; die übrigen zeigen Randpfeile.
		if minf(width_zoom, height_zoom) < big_map_min_zoom:
			var own_found := false
			var own := Rect2()
			for t in focus_targets:
				if not is_instance_valid(t) or not t.visible or not targets.has(t):
					continue
				if not own_found:
					own = Rect2(t.global_position, Vector2.ZERO)
					own_found = true
				else:
					own = own.expand(t.global_position)
			if own_found:
				target_center = own.get_center()
		# Erst ohne Vorausblick an den Kartenrand klemmen, dann Vorausblick
		# drauf: Sonst frisst die Klemmung am Rand den Schwenk, bis der Zeiger
		# fast am Bildrand ist.
		target_center = _big_map_clamp_center(target_center, target_zoom, screen_size)
		target_center = _big_map_clamp_center(target_center + _look, target_zoom, screen_size)
	elif not ArenaMode.active:
		target_center += _look
	# Autoscroll: Die Kamera fährt mit dem Streckenfenster, nicht mit den Spielern.
	var scroll := AutoScroll.current
	if scroll != null and is_instance_valid(scroll):
		if ArenaMode.active:
			target_center.x = scroll.center_x
		else:
			target_center = Vector2(scroll.center_x, scroll.map_px.y * 0.5 - 18.0)
			target_zoom = scroll.camera_zoom(screen_size)
	if ArenaMode.active:
		# Vorausblick nach der Klemmung: wirkt so auch auf Karten, die ganz ins
		# Bild passen, und am Kartenrand. Die Verschiebung der 3D-Kamera gibt
		# Säulen und Wänden Parallaxe und damit mehr Tiefengefühl.
		target_center = _arena_clamp_center(target_center, target_zoom) + _look

	var intro_running := _intro_active and is_instance_valid(_intro_focus)
	if _intro_active and not intro_running:
		cancel_round_intro()

	if intro_running:
		_intro_elapsed = minf(_intro_elapsed + delta, _intro_duration)
		var progress := _intro_elapsed / _intro_duration
		var eased := smoothstep(0.0, 1.0, progress)
		global_position = _intro_focus.global_position.lerp(target_center, eased)
		var zoom_value := lerpf(_intro_start_zoom, target_zoom, eased)
		zoom = Vector2(zoom_value, zoom_value)
		if progress >= 1.0:
			cancel_round_intro()
	else:
		global_position = global_position.lerp(target_center, follow_speed * delta)
		zoom = zoom.lerp(Vector2(target_zoom, target_zoom), follow_speed * delta)
	
	_apply_shake(real_delta)
	_apply_arena_squash()

## Vorausblick Richtung Mauszeiger (siehe look_ahead_strength). Gerechnet aus
## dem Abstand des Zeigers zur Bildmitte in Bildschirm-Pixeln, damit die
## Kamerabewegung nicht auf sich selbst zurückwirkt.
func _update_look_ahead(real_delta: float) -> void:
	var want := Vector2.ZERO
	if look_ahead_strength > 0.0 and focus_targets.size() == 1 and not Global.is_spectator \
			and AutoScroll.current == null and not _intro_active:
		var p := focus_targets[0]
		if is_instance_valid(p) and p.visible and targets.has(p) and not bool(p.get("is_dead")) \
				and DisplayServer.window_is_focused():
			var vp := get_viewport()
			var screen := vp.get_visible_rect().size
			var rel := vp.get_mouse_position() - screen * 0.5
			var view := Vector2(screen.x / maxf(zoom.x, 0.01), screen.y / maxf(zoom.y, 0.01))
			# Zeigerabstand zur Mitte als -1..1 je Achse, dann weich gebogen
			# (1 - (1 - n)^k): früher Einsatz, am Rand gleiche Reichweite wie vorher.
			var reach := minf(look_ahead_strength * 0.5, look_ahead_max)
			want = Vector2(_look_curve(rel.x / maxf(screen.x * 0.5, 1.0)) * view.x * reach,
				_look_curve(rel.y / maxf(screen.y * 0.5, 1.0)) * view.y * reach)
	_look = _look.lerp(want, minf(1.0, look_ahead_speed * real_delta))

func _look_curve(n: float) -> float:
	var a := clampf(absf(n), 0.0, 1.0)
	return signf(n) * (1.0 - pow(1.0 - a, maxf(look_ahead_curve, 1.0)))

## Untergrenze des Zooms. Große Karten ohne Scrollen (z. B. die doppelt
## großen Sonnentempel/Serverhaus, 88 x 50) passen bei min_zoom nicht ganz ins
## Bild; dort gilt big_map_min_zoom (siehe _process: Kamera folgt dann den
## eigenen Spielern).
func _effective_min_zoom(screen_size: Vector2) -> float:
	if _is_big_map(screen_size):
		return big_map_min_zoom
	return min_zoom

## Große Karte ohne Scrollen, die bei min_zoom nicht ganz ins Bild passt.
func _is_big_map(screen_size: Vector2) -> bool:
	if scroll_mode or ArenaMode.active or world_rect.size == Vector2.ZERO:
		return false
	var fit := minf(screen_size.x / (world_rect.size.x + zoom_margin), screen_size.y / (world_rect.size.y + zoom_margin))
	return fit < min_zoom

## Große Karte: Dort können Spieler aus dem Bild laufen (Randpfeile).
func _world_exceeds_view() -> bool:
	return _is_big_map(get_viewport_rect().size)

## Große Karte: Bildmitte so halten, dass höchstens ein schmaler Rand neben
## der Karte zu sehen ist. Ist die Karte kleiner als das Bild, bleibt sie mittig.
func _big_map_clamp_center(c: Vector2, z: float, screen: Vector2) -> Vector2:
	var half := screen / maxf(z, 0.01) * 0.5
	var r := world_rect.grow_individual(80.0, 160.0, 80.0, 80.0)
	var out := c
	out.x = r.get_center().x if r.size.x <= half.x * 2.0 else clampf(c.x, r.position.x + half.x, r.end.x - half.x)
	out.y = r.get_center().y if r.size.y <= half.y * 2.0 else clampf(c.y, r.position.y + half.y, r.end.y - half.y)
	return out

## Hält die Bildmitte so, dass nicht über den Kartenrand hinaus geschaut
## wird. Ist die Karte kleiner als das Bild, bleibt sie mittig.
func _arena_clamp_center(c: Vector2, z: float) -> Vector2:
	if world_rect.size == Vector2.ZERO:
		return c
	var screen := get_viewport_rect().size
	var half := Vector2(screen.x / z, screen.y / (z * ArenaMode.y_squash())) * 0.5
	var r := world_rect.grow_individual(ARENA_VIEW_PAD.x, ARENA_VIEW_PAD.y, ARENA_VIEW_PAD.z, ARENA_VIEW_PAD.w)
	var out := c
	out.x = r.get_center().x if r.size.x <= half.x * 2.0 else clampf(c.x, r.position.x + half.x, r.end.x - half.x)
	out.y = r.get_center().y if r.size.y <= half.y * 2.0 else clampf(c.y, r.position.y + half.y, r.end.y - half.y)
	return out

## Arena (Draufsicht): Die 2D-Ebene ist der Boden und wird wie von der
## geneigten 3D-Kamera gesehen in y gestaucht. So liegen 2D-Effekte genau auf
## dem 3D-Boden, und die Mausposition trifft den Boden unter dem Zeiger.
func _apply_arena_squash() -> void:
	if ArenaMode.active:
		zoom.y = zoom.x * ArenaMode.y_squash()
	elif zoom.y != zoom.x:
		zoom.y = zoom.x

func _apply_shake(delta: float) -> void:
	if trauma > 0.0:
		trauma = maxf(trauma - (trauma_decay * delta), 0.0)
		var shake_amount = trauma * trauma
		offset = Vector2(
			randf_range(-max_offset.x, max_offset.x) * shake_amount,
			randf_range(-max_offset.y, max_offset.y) * shake_amount
		)
	else:
		offset = Vector2.ZERO

# Randpfeile für Spieler außerhalb des Bildes (Scroll-Levels und große Karten,
# die nicht ganz ins Bild passen; dort nicht während Intro und Kill-Cam). Die
# Farbe ist die Teamfarbe, die Größe wächst mit der Nähe.
func _draw_offscreen_indicators() -> void:
	if _indicator_canvas == null:
		return
	if not scroll_mode and (not _world_exceeds_view() or _intro_active or _kill_cam_active):
		return
	var vp := get_viewport()
	if vp == null:
		return
	var screen := vp.get_visible_rect().size
	var xform := get_canvas_transform()
	var margin := 26.0
	var center := screen * 0.5
	for t in targets:
		if not is_instance_valid(t) or not t.visible or focus_targets.has(t):
			continue
		# Für diesen Betrachter unsichtbare Spieler (Powerup) verraten keinen Pfeil.
		if t is Player and (t.is_invisible() or t.is_in_bush_cover()) and t.modulate.a < 0.3:
			continue
		var sp: Vector2 = xform * t.global_position
		if sp.x >= 0.0 and sp.x <= screen.x and sp.y >= 0.0 and sp.y <= screen.y:
			continue
		var dir := (sp - center)
		if dir.length() < 0.01:
			continue
		var scale_x := (screen.x * 0.5 - margin) / maxf(0.001, absf(dir.x))
		var scale_y := (screen.y * 0.5 - margin) / maxf(0.001, absf(dir.y))
		var edge := center + dir * minf(scale_x, scale_y)
		var n := dir.normalized()
		var side := Vector2(-n.y, n.x)
		var dist := t.global_position.distance_to(global_position)
		var size := clampf(22.0 - dist / 160.0, 10.0, 20.0)
		var color := Color(1, 1, 1, 0.9)
		var team = t.get("team_id")
		if team != null:
			color = Global.get_team_color(int(team))
		color.a = 0.9
		var pts := PackedVector2Array([edge + n * size, edge - n * size * 0.6 + side * size * 0.7, edge - n * size * 0.6 - side * size * 0.7])
		_indicator_canvas.draw_colored_polygon(pts, color)
		_indicator_canvas.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(0, 0, 0, 0.6), 2.0)
