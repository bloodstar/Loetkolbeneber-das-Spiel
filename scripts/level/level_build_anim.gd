extends Node2D

## Level-Aufbau beim Rundenstart (Seitenansicht): Alle Kacheln regnen von
## oben auf ihren Platz, Boden zuerst, dann Reihe für Reihe nach oben. Beim
## Aufprall stauchen sie kurz, an freien Oberkanten staubt es in kleinen
## Würfeln. Objekte, Tiefenflächen, Deko und Felsen blenden danach ein.
##
## Reine Optik: Bewegt werden nur position/scale/modulate der Grafik-Kinder,
## nie die Körper. Kollision steht vom ersten Frame an am Zielort, Netz und
## Spiellogik merken nichts. Die Reihenfolge kommt aus der Position (Hash),
## also sieht der Aufbau auf jedem Rechner gleich aus. Läuft im 3-s-Countdown.
##
## Start: LevelGenerator.play_build_anim() aus main.gd beim Rundenstart.
## Wird der Generator neu gebaut (Replay, nächste Runde), verschwindet dieser
## Knoten mit allen anderen Kindern.

const START_DELAY: float = 0.22     # Ab Start: erst wenn die Blende aufzieht
const ROW_SPREAD: float = 0.85      # Boden -> oberste Reihe
const COLUMN_JITTER: float = 0.14   # Spalten fallen leicht versetzt
const CELL_JITTER: float = 0.05
const FALL_TIME: float = 0.42
const FALL_HEIGHT: float = 420.0
const SQUASH_TIME: float = 0.14
const SQUASH_X: float = 0.14
const SQUASH_Y: float = 0.2
const POP_TIME: float = 0.22        # Objekte blenden nach der Landung ein
const LAYER_FADE: float = 0.35      # Tiefe, Deko, Felsen, Büsche
const SUPPORT_RANGE_X: float = 1.6  # Kacheln unter Spielern landen zuerst (in Kacheln)
const SUPPORT_RANGE_Y: float = 3.0
const DUST_CHANCE: float = 0.45
const DUST_PER_TILE: int = 3
const DUST_MAX: int = 420
const DUST_GRAVITY: float = 260.0
const RockGridScript := preload("res://scripts/level/rock_grid.gd")
const LevelBushScript := preload("res://scripts/level/level_bush.gd")
# Bildschirm-Overlays der Modifier bleiben sofort sichtbar.
const SKIP_SCRIPTS: Array[String] = [
	"res://scripts/level/night_overlay.gd",
	"res://scripts/level/wind_overlay.gd",
	"res://scripts/level/floor_lava_overlay.gd",
	"res://scripts/level/storm_zone.gd",
]

var _tile: float = 36.0
var _map_h_px: float = 1.0
var _solid_cells: Dictionary = {}

# Fallende Grafik (Kachel-Sprites, Polygone, Tiefen-Meshes fester Körper).
var _f_nodes: Array[CanvasItem] = []
var _f_home: PackedVector2Array = PackedVector2Array()
var _f_scale: PackedVector2Array = PackedVector2Array()
var _f_alpha: PackedFloat32Array = PackedFloat32Array()
var _f_delay: PackedFloat32Array = PackedFloat32Array()
var _f_squash: PackedByteArray = PackedByteArray()   # 1 = Sprite, staucht
var _f_dust: PackedByteArray = PackedByteArray()     # 1 = staubt beim Aufprall
var _f_dust_col: PackedColorArray = PackedColorArray()
var _f_half_h: PackedFloat32Array = PackedFloat32Array()
var _f_state: PackedByteArray = PackedByteArray()    # 0 wartet/fällt, 1 staucht, 2 fertig

# Objekte, die nach der Landung ihrer Reihe einblenden (nur Alpha).
var _p_nodes: Array[CanvasItem] = []
var _p_alpha: PackedFloat32Array = PackedFloat32Array()
var _p_delay: PackedFloat32Array = PackedFloat32Array()

# Ganze Ebenen, die am Ende einblenden.
var _l_nodes: Array[CanvasItem] = []
var _l_alpha: PackedFloat32Array = PackedFloat32Array()
var _layer_start: float = 0.0

var _time: float = 0.0
var _end_time: float = 0.0
var _shake_time: float = -1.0
var _running: bool = false
# Der Frame nach dem Levelbau ist lang (Aufbau, Laden). Erst danach zählen,
# sonst wäre der Boden schon gelandet, bevor man ihn sieht.
var _settle_frames: int = 2
const MAX_STEP: float = 1.0 / 30.0

# Staub: [pos, vel, life, max_life, size, color]
var _dust: Array = []
var _dust_color_cache: Dictionary = {}

func _ready() -> void:
	z_index = 20
	z_as_relative = false

## gen = LevelGenerator, supports = Weltpositionen der Spieler (deren
## Standfläche landet zuerst).
func start(gen: Node2D, supports: Array[Vector2]) -> void:
	_tile = float(gen.TILE_SIZE)
	_map_h_px = maxf(1.0, gen.get_map_pixel_size().y)
	_solid_cells = gen._solid_cells
	var max_delay := START_DELAY
	for child in gen.get_children():
		if child == self or not (child is CanvasItem):
			continue
		var ci := child as CanvasItem
		if not ci.visible:
			continue
		if child is ThemeBackdrop or child is PixelParallax:
			continue
		if child is LevelDepth or child is LevelDressing or child.get_script() == RockGridScript or child.get_script() == LevelBushScript:
			_l_nodes.append(ci)
			_l_alpha.append(ci.modulate.a)
			continue
		if child is StaticBody2D:
			for k in child.get_children():
				if not (k is CanvasItem) or k is CollisionShape2D or k is CollisionPolygon2D:
					continue
				var kc := k as CanvasItem
				if not kc.visible:
					continue
				var d := _add_faller(kc, supports)
				max_delay = maxf(max_delay, d)
			continue
		var script := child.get_script() as Script
		if script != null and SKIP_SCRIPTS.has(script.resource_path):
			continue
		# Alles Übrige (Objekte, bewegliche Plattformen, Schienen, Deko)
		# blendet ein, sobald die Reihe darunter gelandet ist.
		if child is Node2D:
			var pos := (child as Node2D).global_position
			_p_nodes.append(ci)
			_p_alpha.append(ci.modulate.a)
			_p_delay.append(_delay_for(pos, supports) + FALL_TIME)
			ci.modulate.a = 0.0
	_layer_start = max_delay + FALL_TIME * 0.6
	_end_time = maxf(_layer_start + LAYER_FADE, max_delay + FALL_TIME + maxf(SQUASH_TIME, POP_TIME)) + 0.05
	_shake_time = START_DELAY + FALL_TIME + 0.04
	for i in range(_l_nodes.size()):
		_l_nodes[i].modulate.a = 0.0
	_time = 0.0
	_running = true
	_apply(0.0)

func _add_faller(node: CanvasItem, supports: Array[Vector2]) -> float:
	var n2 := node as Node2D
	if n2 == null:
		return 0.0
	var gpos := n2.global_position
	var is_sprite := node is Sprite2D
	if node is Polygon2D:
		# Polygone der Formkörper liegen in Weltkoordinaten: Mitte der Punkte.
		var poly := (node as Polygon2D).polygon
		if poly.size() > 0:
			var sum := Vector2.ZERO
			for p in poly:
				sum += p
			gpos = n2.to_global(sum / float(poly.size()))
	var delay := _delay_for(gpos, supports)
	_f_nodes.append(node)
	_f_home.append(n2.position)
	_f_scale.append(n2.scale)
	_f_alpha.append(node.modulate.a)
	_f_delay.append(delay)
	_f_squash.append(1 if is_sprite else 0)
	var dust := 0
	var dust_col := Color(0.8, 0.74, 0.62, 0.85)
	var half_h := _tile * 0.5
	if is_sprite:
		var sp := node as Sprite2D
		var cell := Vector2i(floori(gpos.x / _tile), floori(gpos.y / _tile))
		if not _solid_cells.has(cell + Vector2i(0, -1)) and PixelTiles.hash01(cell.x, cell.y, 77) < DUST_CHANCE:
			dust = 1
			dust_col = _dust_color(sp.texture)
		if sp.texture != null:
			var h := float(sp.texture.get_height())
			if sp.region_enabled:
				h = sp.region_rect.size.y
			half_h = h * absf(sp.scale.y) * 0.5
	_f_dust.append(dust)
	_f_dust_col.append(dust_col)
	_f_half_h.append(half_h)
	_f_state.append(0)
	node.modulate.a = 0.0
	return delay

func _delay_for(pos: Vector2, supports: Array[Vector2]) -> float:
	var cx := floori(pos.x / _tile)
	var cy := floori(pos.y / _tile)
	for s in supports:
		var dx := absf(pos.x - s.x) / _tile
		var dy := (pos.y - s.y) / _tile
		if dx < SUPPORT_RANGE_X and dy >= 0.0 and dy < SUPPORT_RANGE_Y:
			return START_DELAY * 0.4 + PixelTiles.hash01(cx, cy, 31) * CELL_JITTER
	var frac := clampf(1.0 - pos.y / _map_h_px, 0.0, 1.0)
	return START_DELAY + frac * ROW_SPREAD \
		+ PixelTiles.hash01(cx, 0, 53) * COLUMN_JITTER \
		+ PixelTiles.hash01(cx, cy, 31) * CELL_JITTER

func _dust_color(tex: Texture2D) -> Color:
	if tex == null:
		return Color(0.8, 0.74, 0.62, 0.85)
	var key := tex.get_rid().get_id()
	if _dust_color_cache.has(key):
		return _dust_color_cache[key]
	var c := LevelDepth.average_color(tex, true).lightened(0.18)
	c.a = 0.85
	_dust_color_cache[key] = c
	return c

func is_running() -> bool:
	return _running

func _process(delta: float) -> void:
	if not _running and _dust.is_empty():
		queue_free()
		return
	if _settle_frames > 0:
		_settle_frames -= 1
		return
	delta = minf(delta, MAX_STEP)
	if _running:
		_time += delta
		_apply(_time)
		if _shake_time >= 0.0 and _time >= _shake_time:
			_shake_time = -1.0
			var cam := get_viewport().get_camera_2d()
			if cam != null and cam.has_method("shake"):
				cam.shake(0.18)
		if _time >= _end_time:
			finish()
	_update_dust(delta)

func _apply(t: float) -> void:
	for i in range(_f_nodes.size()):
		var st := _f_state[i]
		if st == 2:
			continue
		var node := _f_nodes[i]
		if not is_instance_valid(node):
			_f_state[i] = 2
			continue
		var n2 := node as Node2D
		var local := t - _f_delay[i]
		if local < 0.0:
			continue
		if local < FALL_TIME:
			var k := local / FALL_TIME
			n2.position = _f_home[i] + Vector2(0.0, -FALL_HEIGHT * (1.0 - k * k))
			node.modulate.a = _f_alpha[i] * clampf(k * 4.0, 0.0, 1.0)
			continue
		if st == 0:
			_f_state[i] = 1
			node.modulate.a = _f_alpha[i]
			if _f_dust[i] == 1:
				_spawn_dust(n2.global_position + Vector2(0.0, -_f_half_h[i]), _f_dust_col[i], i)
		var s := (local - FALL_TIME) / SQUASH_TIME
		if s >= 1.0 or _f_squash[i] == 0:
			n2.position = _f_home[i]
			n2.scale = _f_scale[i]
			_f_state[i] = 2
			continue
		var q := (1.0 - s) * (1.0 - s)
		n2.scale = _f_scale[i] * Vector2(1.0 + SQUASH_X * q, 1.0 - SQUASH_Y * q)
		n2.position = _f_home[i] + Vector2(0.0, _f_half_h[i] * SQUASH_Y * q)
	for i in range(_p_nodes.size()):
		var node := _p_nodes[i]
		if not is_instance_valid(node):
			continue
		var k := clampf((t - _p_delay[i]) / POP_TIME, 0.0, 1.0)
		node.modulate.a = _p_alpha[i] * k
	var lk := clampf((t - _layer_start) / LAYER_FADE, 0.0, 1.0)
	for i in range(_l_nodes.size()):
		if is_instance_valid(_l_nodes[i]):
			_l_nodes[i].modulate.a = _l_alpha[i] * lk

## Sofort alles an den Zielort (Ende oder Abbruch).
func finish() -> void:
	if not _running:
		return
	_running = false
	for i in range(_f_nodes.size()):
		var node := _f_nodes[i]
		if not is_instance_valid(node):
			continue
		var n2 := node as Node2D
		n2.position = _f_home[i]
		n2.scale = _f_scale[i]
		node.modulate.a = _f_alpha[i]
	for i in range(_p_nodes.size()):
		if is_instance_valid(_p_nodes[i]):
			_p_nodes[i].modulate.a = _p_alpha[i]
	for i in range(_l_nodes.size()):
		if is_instance_valid(_l_nodes[i]):
			_l_nodes[i].modulate.a = _l_alpha[i]

func _spawn_dust(top: Vector2, col: Color, seed_i: int) -> void:
	if _dust.size() >= DUST_MAX:
		return
	for j in range(DUST_PER_TILE):
		var h1 := PixelTiles.hash01(seed_i, j, 11)
		var h2 := PixelTiles.hash01(seed_i, j, 12)
		var h3 := PixelTiles.hash01(seed_i, j, 13)
		var side := -1.0 if j % 2 == 0 else 1.0
		var pos := top + Vector2((h1 - 0.5) * _tile * 0.9, -2.0)
		var vel := Vector2(side * (40.0 + h2 * 70.0), -(35.0 + h3 * 55.0))
		var life := 0.45 + h2 * 0.3
		_dust.append([pos, vel, life, life, 3.0 + h3 * 3.0, col])

func _update_dust(delta: float) -> void:
	if _dust.is_empty():
		return
	var i := _dust.size() - 1
	while i >= 0:
		var d: Array = _dust[i]
		d[2] = float(d[2]) - delta
		if float(d[2]) <= 0.0:
			_dust.remove_at(i)
		else:
			var v: Vector2 = d[1]
			v.y += DUST_GRAVITY * delta
			v.x *= maxf(0.0, 1.0 - 2.5 * delta)
			d[1] = v
			d[0] = (d[0] as Vector2) + v * delta
		i -= 1
	queue_redraw()

func _draw() -> void:
	for d in _dust:
		var pos: Vector2 = d[0]
		var k := clampf(float(d[2]) / float(d[3]), 0.0, 1.0)
		var size := float(d[4]) * (0.5 + 0.5 * k)
		var col: Color = d[5]
		col.a *= k
		# Kleine Voxel-Würfel: Deckfläche heller, Körper in Grundfarbe.
		var r := Rect2(pos - Vector2(size, size) * 0.5, Vector2(size, size))
		draw_rect(r, col)
		var top := col.lightened(0.25)
		draw_rect(Rect2(r.position, Vector2(size, maxf(1.0, size * 0.3))), top)
