class_name DruidWall
extends StaticBody2D

# Rankenwand des Druiden (Fähigkeit "Wurzelwall"). Eine feste Wand quer zur
# Zielrichtung: blockt Bewegung und Kugeln aller Spieler, man kann darauf
# stehen. Kugeln und Nahkampf beschädigen sie (hit_tile); nach Ablauf der
# Dauer oder bei 0 HP zerfällt sie.
#
# Seitenansicht: lokale x-Achse = Länge der Wand, y = Dicke. Zielt man eher
# waagerecht, steht die Wand senkrecht auf dem Boden.
# Arena: Grundriss in der 2D-Ebene, Höhe ARENA_HEIGHT ab base_z (dem Boden
# an der Stelle, z. B. einem Plateau); ArenaView3D zeigt sie als 3D-Block.
#
# Der Host simuliert Lebensdauer, Schaden und Berührungen (Elementarwand,
# Lebensborke). Clients bekommen Lage und Zustand über den Snapshot
# (main.gd "dwalls") und haben nur Kollision + Optik.

const TOUCH_INTERVAL: float = 0.1
# Abstand, ab dem ein Spieler die Wand "berührt" (zusätzlich zur Körperbox).
const TOUCH_MARGIN: float = 6.0
const FxParticles := preload("res://scripts/fx/fx_particles.gd")

const FADE_IN: float = 0.18
const FADE_OUT: float = 0.45
const ARENA_HEIGHT: float = 108.0
const HIT_FLASH_TIME: float = 0.12
# Wachsen: Die Ranken schießen in dieser Zeit vom Zielpunkt zu den Enden.
const GROW_TIME: float = 0.4
# Erscheinen: Erdbrocken fliegen beim Aufbrechen heraus (Seitenansicht und
# Arena), in der Arena bleibt etwas Geröll neben der Wand liegen.
const SPAWN_DEBRIS_COLOR: Color = Color(0.36, 0.26, 0.17)
# Elementarwand: Abstand der Element-Partikel, die ständig an der Wand
# aufsteigen/abtropfen (Gift, Feuer, Frost, Blitz).
const ELEMENT_FX_INTERVAL: float = 0.16
# Dornen der Elementarwand (Seitenansicht): Abstand entlang der Wand.
const THORN_SPACING: float = 11.0
# Zerstörbare Segmente: Länge eines Segments (ungefähr) und Leben je Segment
# als Anteil des Wand-Lebens. Ein zerstörtes Segment reißt eine Lücke, durch
# die man laufen und schießen kann. Die Wand verschwindet, wenn alle
# Segmente zerstört sind oder die Dauer abläuft.
const SEGMENT_LEN: float = 18.0
const SEGMENT_HP_SHARE: float = 0.45

static var _next_net_id: int = 1

var net_id: int = 0
var is_replica: bool = false
var owner_player: Player = null
var owner_index: int = 0
var owner_team: int = -1

var length: float = 108.0
var thickness: float = 22.0
var duration: float = 5.0
var max_hp: float = 150.0
var hp: float = 150.0
# Evolutionen
var elemental: bool = false
var element_interval: float = 0.6
var heal_per_sec: float = 0.0
# Arena: Bodenhöhe, auf der die Wand steht (Plateau, Steg). Sonst 0.
var base_z: float = 0.0
# Rankennetz zwischen zwei Flächen (sonst freistehend) und Startpunkt des
# Wachsens auf der Längsachse (lokales x).
var web: bool = false
var grow_origin: float = 0.0

var _age: float = 0.0
var _touch_timer: float = 0.0
var _element_cooldowns: Dictionary = {}  # Spieler-Instanz-ID -> Restzeit
var _broken: bool = false
var _hit_flash: float = 0.0
var _anim_time: float = 0.0
var _healing_now: bool = false
var _shape: RectangleShape2D = null
# Segmente: Leben je Segment (Host absolut, Client 0..1) und ihre Formen.
var seg_hp: PackedFloat32Array = PackedFloat32Array()
var seg_max: float = 1.0
var _seg_shapes: Array[CollisionShape2D] = []
var _seg_flash: PackedFloat32Array = PackedFloat32Array()
# Farbe des Elements (aus den Waffeneffekten des Besitzers) für die Optik.
var element_color: Color = Color(0, 0, 0, 0)
# Elemente der Elementarwand ("poison", "fire", "frost", "shock"); leer =
# keine Elementarwand. Steuert Partikel und Optik, die Wirkung macht der Host.
var element_kinds: PackedStringArray = PackedStringArray()
var _element_fx_timer: float = 0.0
var _element_fx_index: int = 0
var _spawn_fx_done: bool = false
var _got_state: bool = false
# Nur Optik (Clients): verbleibende Sekunden laut Host.
var _left: float = 5.0

func _ready() -> void:
	add_to_group("solid")
	add_to_group("druid_wall")
	add_to_group("round_effect")
	if not is_replica:
		net_id = _next_net_id
		_next_net_id += 1
	collision_layer = ArenaMode.band_mask_range(base_z, base_z + ARENA_HEIGHT) if ArenaMode.active else 1
	collision_mask = 0
	_build_segments()
	z_index = 1
	queue_redraw()
	_spawn_fx.call_deferred()

## Erdbrocken und Staub beim Aufbrechen (rein optisch, jeder Rechner selbst).
func _spawn_fx() -> void:
	if _spawn_fx_done or not is_inside_tree() or get_parent() == null:
		return
	_spawn_fx_done = true
	# Replikas, die erst spät (z. B. nach Verbindungsaufbau) entstehen, sparen
	# sich den Ausbruch.
	if _age > 0.5:
		return
	var parent := get_parent()
	var arena := ArenaMode.active
	var lift := ArenaMode.height_offset(base_z) if arena else Vector2.ZERO
	# Arena: entlang der ganzen Wand bricht der Boden auf. Seitenansicht:
	# Erde spritzt an den Haftpunkten (Enden) und am Startpunkt.
	var spots: Array[float] = []
	if arena:
		var n := maxi(2, int(length / 30.0) + 1)
		for i in range(n):
			spots.append(((float(i) + 0.5) / float(n) - 0.5) * length)
	else:
		spots = [-length * 0.5, clampf(grow_origin, -length * 0.5, length * 0.5), length * 0.5]
	for lx in spots:
		var p := to_global(Vector2(lx, 0.0)) + lift
		var dir := Vector2.UP
		if not arena:
			# Weg von der Wand, aus der Fläche heraus, an der sie haftet.
			var end_dir := Vector2.RIGHT.rotated(rotation) * signf(lx)
			dir = (Vector2.UP * 0.7 - end_dir * 0.6).normalized() if absf(lx) > 1.0 else Vector2.UP
		FxParticles.burst(parent, "impact_debris", p, dir, {
			"color": SPAWN_DEBRIS_COLOR, "scale": 1.5, "count_mult": 2.5, "arena": arena})
		FxParticles.burst(parent, "impact_dust", p, Vector2.UP, {
			"surface": SPAWN_DEBRIS_COLOR, "scale": 1.6, "arena": arena})

## Teilt die Wand in Segmente und legt je Segment eine Kollisionsform an.
func segment_count() -> int:
	return maxi(2, int(round(length / SEGMENT_LEN)))

func segment_len() -> float:
	return length / float(segment_count())

func _build_segments() -> void:
	for c in _seg_shapes:
		if is_instance_valid(c):
			c.queue_free()
	_seg_shapes.clear()
	var n := segment_count()
	var sl := segment_len()
	if seg_hp.size() != n:
		seg_hp.resize(n)
		seg_max = maxf(1.0, max_hp * SEGMENT_HP_SHARE) if not is_replica else 1.0
		for i in range(n):
			seg_hp[i] = seg_max
	_seg_flash.resize(n)
	_shape = RectangleShape2D.new()
	_shape.size = Vector2(sl + 0.5, thickness)
	for i in range(n):
		var col := CollisionShape2D.new()
		col.shape = _shape
		col.position = Vector2(-length * 0.5 + (float(i) + 0.5) * sl, 0.0)
		col.disabled = seg_hp[i] <= 0.0
		add_child(col)
		_seg_shapes.append(col)

func segment_alive(i: int) -> bool:
	return i >= 0 and i < seg_hp.size() and seg_hp[i] > 0.0

## Segment unter einem Punkt (Weltkoordinaten), geklemmt auf die Wand.
func segment_at(world_pos: Vector2) -> int:
	var lx := to_local(world_pos).x
	return clampi(int(floor((lx + length * 0.5) / segment_len())), 0, seg_hp.size() - 1)

## Nächster Punkt auf der Mittellinie eines lebenden Segments (für Nahkampf).
func closest_point(world_pos: Vector2) -> Vector2:
	var lx := clampf(to_local(world_pos).x, -length * 0.5, length * 0.5)
	var i := clampi(int(floor((lx + length * 0.5) / segment_len())), 0, seg_hp.size() - 1)
	if not segment_alive(i):
		for d in range(1, seg_hp.size()):
			if segment_alive(i - d):
				i -= d
				break
			if segment_alive(i + d):
				i += d
				break
		var sl := segment_len()
		lx = clampf(lx, -length * 0.5 + float(i) * sl, -length * 0.5 + float(i + 1) * sl)
	return to_global(Vector2(lx, 0.0))

func setup(owner: Player, wall_length: float, wall_thickness: float, wall_duration: float, wall_hp: float) -> void:
	owner_player = owner
	owner_index = owner.player_index
	owner_team = owner.team_id
	length = wall_length
	thickness = wall_thickness
	duration = wall_duration
	max_hp = wall_hp
	hp = wall_hp

## Sekunden seit dem Erscheinen (Host und Clients).
func age() -> float:
	return _age

func remaining_time() -> float:
	return maxf(0.0, duration - _age)

func _physics_process(delta: float) -> void:
	if is_replica:
		return
	_age += delta
	if _age >= duration:
		crumble(false)
		return
	_touch_timer -= delta
	for key in _element_cooldowns.keys():
		_element_cooldowns[key] = float(_element_cooldowns[key]) - delta
	if _touch_timer <= 0.0:
		_touch_timer = TOUCH_INTERVAL
		_check_touches()

func _process(delta: float) -> void:
	_anim_time += delta
	_hit_flash = maxf(0.0, _hit_flash - delta)
	for i in range(_seg_flash.size()):
		_seg_flash[i] = maxf(0.0, _seg_flash[i] - delta)
	if is_replica:
		_age += delta
		_left = maxf(0.0, _left - delta)
	else:
		_left = remaining_time()
	_update_element_fx(delta)
	queue_redraw()

const ELEMENT_FX_KINDS: Dictionary = {
	"poison": "hit_poison", "fire": "hit_fire", "frost": "hit_frost", "shock": "hit_shock",
}

## Elementarwand: ständig steigen Partikel des Elements aus der Wand auf
## (Gifttropfen, Glut, Eiskristalle, Blitzfunken), damit jeder sieht, dass
## Berühren weh tut. Rein optisch, läuft auf jedem Rechner selbst.
func _update_element_fx(delta: float) -> void:
	if element_kinds.is_empty() or _age < GROW_TIME or get_parent() == null:
		return
	_element_fx_timer -= delta
	if _element_fx_timer > 0.0:
		return
	# Längere Wände sprühen öfter, damit die Dichte gleich bleibt.
	_element_fx_timer = ELEMENT_FX_INTERVAL * clampf(108.0 / maxf(length, 30.0), 0.4, 1.6)
	var kind := str(element_kinds[_element_fx_index % element_kinds.size()])
	_element_fx_index += 1
	var fx_kind := str(ELEMENT_FX_KINDS.get(kind, "hit_poison"))
	# Zufälliges lebendes Segment.
	var alive: Array[int] = []
	for i in range(seg_hp.size()):
		if segment_alive(i):
			alive.append(i)
	if alive.is_empty():
		return
	var si: int = alive[randi() % alive.size()]
	var lx := -length * 0.5 + (float(si) + randf()) * segment_len()
	var ly := randf_range(-0.5, 0.5) * thickness
	var pos := to_global(Vector2(lx, ly))
	if ArenaMode.active:
		pos += ArenaMode.height_offset(base_z + ARENA_HEIGHT * randf_range(0.35, 1.0))
	FxParticles.burst(get_parent(), fx_kind, pos, Vector2.ZERO, {
		"scale": 0.75, "count_mult": 0.45, "arena": ArenaMode.active})

# --- Berührungen (nur Host) ---

func _check_touches() -> void:
	var owner_ok := is_instance_valid(owner_player) and not owner_player.is_dead
	_healing_now = false
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Player
		if p == null or not is_instance_valid(p) or p.is_dead or p.current_health <= 0.0 or not p.visible:
			continue
		if not touches(p):
			continue
		if p == owner_player:
			if heal_per_sec > 0.0 and p.current_health < p.max_health:
				p.heal(heal_per_sec * TOUCH_INTERVAL)
				_healing_now = true
			continue
		if not elemental or not owner_ok or p.team_id == owner_team:
			continue
		var pid := p.get_instance_id()
		if float(_element_cooldowns.get(pid, 0.0)) > 0.0:
			continue
		_element_cooldowns[pid] = element_interval
		owner_player.apply_druid_wall_elements(p, global_position)

## Berührt Spieler p die Wand? Prüft die Körperbox im Koordinatensystem der Wand.
func touches(p: Player) -> bool:
	var center: Vector2 = p.global_position
	var half := Vector2(16.0, 24.0)
	var cs = p.get("collision_shape")
	if cs is CollisionShape2D and is_instance_valid(cs) and cs.shape is RectangleShape2D:
		center = cs.global_position
		half = (cs.shape as RectangleShape2D).size * 0.5 * cs.global_scale.abs()
	if not overlaps_height(p):
		return false
	var local := to_local(center)
	if not segment_alive(clampi(int(floor((local.x + length * 0.5) / segment_len())), 0, seg_hp.size() - 1)):
		return false
	# Achsparallele Körperbox auf die Achsen der gedrehten Wand projiziert.
	var c := absf(cos(rotation))
	var sn := absf(sin(rotation))
	var hx := c * half.x + sn * half.y + TOUCH_MARGIN
	var hy := sn * half.x + c * half.y + TOUCH_MARGIN
	return absf(local.x) <= length * 0.5 + hx and absf(local.y) <= thickness * 0.5 + hy

## Schiebt Spieler, die beim Aufbau in der Wand stecken, zur nächsten Seite hinaus.
## Arena: Liegt der Eber in der Höhe der Wand (nicht darüber oder darunter)?
func overlaps_height(p: Player) -> bool:
	if not ArenaMode.active:
		return true
	return p.arena_z <= base_z + ARENA_HEIGHT + TOUCH_MARGIN \
		and p.arena_z + ArenaMode.BODY_H >= base_z - TOUCH_MARGIN

func push_out_players() -> void:
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Player
		if p == null or not is_instance_valid(p) or p.is_dead:
			continue
		if not overlaps_height(p):
			continue
		var local := to_local(p.global_position)
		var body_r := 18.0 * maxf(p.scale.x, 0.3) / Player.BASE_CHARACTER_SCALE
		if absf(local.x) > length * 0.5 + body_r * 0.5 or absf(local.y) > thickness * 0.5 + body_r:
			continue
		var side := 1.0 if local.y >= 0.0 else -1.0
		# Lokale y-Achse zeigt von der Zielrichtung weg: Der Besitzer bleibt
		# immer auf seiner Seite (hinter der Wand).
		if p == owner_player:
			side = 1.0
		var out_local := Vector2(local.x, side * (thickness * 0.5 + body_r + 2.0))
		p.global_position = to_global(out_local)

# --- Schaden ---

# Ohne Trefferpunkt (alte Aufrufer): trifft das lebende Segment, das der
# Wandmitte am nächsten liegt.
func hit_tile(amount: float = 0.0) -> void:
	var best := -1
	var best_d := INF
	var mid := (seg_hp.size() - 1) * 0.5
	for i in range(seg_hp.size()):
		if seg_hp[i] > 0.0 and absf(float(i) - mid) < best_d:
			best_d = absf(float(i) - mid)
			best = i
	if best >= 0:
		_damage_segment(best, amount)

# Kugeln, Nahkampf, Kugellawine: trifft das Segment am Trefferpunkt (oder
# das nächste noch stehende).
func hit_tile_at(amount: float, world_pos: Vector2) -> void:
	var i := segment_at(world_pos)
	if not segment_alive(i):
		var best := -1
		for d in range(1, seg_hp.size()):
			for j in [i - d, i + d]:
				if segment_alive(j):
					best = j
					break
			if best >= 0:
				break
		i = best
	if i >= 0:
		_damage_segment(i, amount)

func _damage_segment(i: int, amount: float) -> void:
	if is_replica or _broken:
		return
	seg_hp[i] = seg_hp[i] - maxf(amount, 0.0)
	_seg_flash[i] = HIT_FLASH_TIME
	_hit_flash = HIT_FLASH_TIME
	if seg_hp[i] <= 0.0:
		seg_hp[i] = 0.0
		_break_segment(i)
	var total := 0.0
	for v in seg_hp:
		total += v
	hp = total / maxf(1.0, seg_max * float(seg_hp.size())) * max_hp
	if total <= 0.0:
		crumble(true)

func _break_segment(i: int) -> void:
	if i < _seg_shapes.size() and is_instance_valid(_seg_shapes[i]):
		_seg_shapes[i].set_deferred("disabled", true)
	if not is_replica and get_parent() != null:
		var p := to_global(Vector2(-length * 0.5 + (float(i) + 0.5) * segment_len(), 0.0))
		if ArenaMode.active:
			p += ArenaMode.height_offset(base_z)
		NetFx.emit(get_parent(), "ring", NetFx.with_sound(NetFx.ring_args(p,
			Color(0.45, 0.75, 0.3, 0.8), 1.0, 1.4, 0.15, 0.25), "hit", 0.2, -8.0))

## Wand zerfällt. destroyed = durch Schaden (lauter), sonst Zeitablauf.
func crumble(destroyed: bool) -> void:
	if _broken:
		return
	_broken = true
	if get_parent() != null:
		var ring_pos := global_position + (ArenaMode.height_offset(base_z) if ArenaMode.active else Vector2.ZERO)
		NetFx.emit(get_parent(), "ring", NetFx.with_sound(NetFx.ring_args(ring_pos,
			Color(0.45, 0.75, 0.3, 0.8), 1.0, maxf(length, 40.0) / 16.0, 0.2, 0.35),
			"hit" if destroyed else "poison", 0.2, -4.0 if destroyed else -10.0))
	queue_free()

# Ohne Effekt entfernen (älteste Wand, wenn das Limit erreicht ist).
func discard() -> void:
	crumble(false)

# --- Netzwerk ---

func get_network_state() -> Dictionary:
	return {
		"id": net_id,
		"pos": global_position,
		"rot": rotation,
		"len": length,
		"th": thickness,
		"hp": clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0),
		"left": remaining_time(),
		"dur": duration,
		"ek": element_kinds,
		"el": element_color,
		"heal": _healing_now,
		"hv": heal_per_sec > 0.0,
		"bz": base_z,
		"web": web,
		"go": grow_origin,
		"segs": _seg_fractions(),
	}

func _seg_fractions() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(seg_hp.size())
	for i in range(seg_hp.size()):
		out[i] = clampf(seg_hp[i] / maxf(seg_max, 0.001), 0.0, 1.0)
	return out

func apply_network_state(data: Dictionary) -> void:
	global_position = data.get("pos", global_position)
	rotation = float(data.get("rot", rotation))
	var new_len := float(data.get("len", length))
	var new_th := float(data.get("th", thickness))
	if not is_equal_approx(new_len, length) or not is_equal_approx(new_th, thickness):
		length = new_len
		thickness = new_th
		seg_hp = PackedFloat32Array()
		if is_inside_tree():
			_build_segments()
	var new_hp := float(data.get("hp", 1.0))
	if new_hp < hp / maxf(max_hp, 1.0) - 0.001:
		_hit_flash = HIT_FLASH_TIME
	max_hp = 1.0
	hp = new_hp
	_left = float(data.get("left", _left))
	if data.has("dur"):
		duration = float(data["dur"])
		if not _got_state:
			# Erstes Bild: Alter übernehmen, damit spät erzeugte Kopien nicht
			# noch einmal wachsen.
			_age = maxf(0.0, duration - _left)
	_got_state = true
	var ek = data.get("ek", null)
	if ek is PackedStringArray or ek is Array:
		element_kinds = PackedStringArray(ek)
	var el = data.get("el", element_color)
	if el is Color:
		element_color = el
	_healing_now = bool(data.get("heal", false))
	heal_per_sec = 1.0 if bool(data.get("hv", false)) else 0.0
	var segs = data.get("segs", null)
	if (segs is PackedFloat32Array or segs is Array) and segs.size() == seg_hp.size():
		for i in range(seg_hp.size()):
			var v := float(segs[i])
			if v < seg_hp[i] - 0.001:
				_seg_flash[i] = HIT_FLASH_TIME
			if v <= 0.0 and seg_hp[i] > 0.0 and i < _seg_shapes.size():
				_seg_shapes[i].set_deferred("disabled", true)
			seg_hp[i] = v
	web = bool(data.get("web", web))
	grow_origin = float(data.get("go", grow_origin))

func remove_replica() -> void:
	queue_free()

# --- Darstellung ---

## Deckkraft für Ein-/Ausblenden (auch von ArenaView3D genutzt).
func visual_alpha() -> float:
	var a := 1.0
	if _age < FADE_IN:
		a = _age / FADE_IN
	if _left < FADE_OUT:
		a = minf(a, 0.35 + 0.65 * _left / FADE_OUT)
	return clampf(a, 0.0, 1.0)

## Grundfarbe der Wand (Rinde), mit Element- und Heiltönung.
func base_color() -> Color:
	var bark := Color(0.42, 0.29, 0.17)
	if element_color.a > 0.0:
		bark = bark.lerp(Color(element_color.r, element_color.g, element_color.b), 0.35)
	if _hit_flash > 0.0:
		bark = bark.lerp(Color(1, 1, 1), 0.5 * _hit_flash / HIT_FLASH_TIME)
	return bark

func hp_fraction() -> float:
	return clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)

## Wie weit die Ranken schon gewachsen sind (0..1), weich auslaufend.
func grow_fraction() -> float:
	var t := clampf(_age / GROW_TIME, 0.0, 1.0)
	return 1.0 - pow(1.0 - t, 3.0)

## Anteil Leben eines Segments (0..1), für Host und Client gleich.
func segment_fraction(i: int) -> float:
	if i < 0 or i >= seg_hp.size():
		return 0.0
	return clampf(seg_hp[i] / maxf(seg_max, 0.001), 0.0, 1.0)

## Rankenwand, prozedural: drei verflochtene Stränge von Ende zu Ende,
## dazwischen Querfäden wie bei einem Netz, ein Knoten am Startpunkt mit
## Speichen, an den Enden fächern Haftwurzeln auf die Fläche. Alles wächst
## vom Startpunkt (grow_origin) aus. Die Wand besteht aus Segmenten: Zerstörte
## Segmente reißen eine Lücke mit herabhängenden Rankenenden. Die Form hängt
## nur von Länge/Lage ab, also sehen Host und Clients dasselbe.
func _draw() -> void:
	# In der Arena zeigt ArenaView3D die Segmente als Blöcke.
	if ArenaMode.active:
		return
	var n := seg_hp.size()
	if n == 0:
		return
	var alpha := visual_alpha()
	var half := Vector2(length, thickness) * 0.5
	var sl := segment_len()
	var g := grow_fraction()
	var o := clampf(grow_origin, -half.x, half.x)
	var gx0 := lerpf(o, -half.x, g)
	var gx1 := lerpf(o, half.x, g)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(length * 13.0) * 7919 + int(absf(rotation) * 1000.0)
	var bark := base_color()
	var vine_cols: Array[Color] = [bark, Color(0.26, 0.55, 0.2), Color(0.33, 0.66, 0.24)]
	var widths := [4.0, 3.0, 2.4]
	var freq := TAU / maxf(46.0, thickness * 2.6)
	var phases: Array[float] = []
	for k in range(3):
		phases.append(float(k) * TAU / 3.0 + rng.randf() * 0.4)
	var strand_y := func(k: int, x: float) -> float:
		return sin(x * freq + phases[k] + _anim_time * 0.6 * float(k - 1)) * half.y * 0.62
	var glow := Color(0, 0, 0, 0)
	if element_color.a > 0.0:
		glow = Color(element_color.r, element_color.g, element_color.b, alpha * (0.35 + 0.2 * sin(_anim_time * 5.0)))
	elif heal_per_sec > 0.0:
		glow = Color(0.5, 1.0, 0.55, alpha * (0.18 + 0.12 * sin(_anim_time * 3.0) + (0.25 if _healing_now else 0.0)))
	var web_col := Color(0.62, 0.85, 0.45, alpha * 0.9)
	# Zusammenhängende Läufe lebender Segmente, jeweils auf den gewachsenen
	# Bereich beschnitten.
	var runs: Array = []
	var i := 0
	while i < n:
		if not segment_alive(i):
			i += 1
			continue
		var j := i
		while j + 1 < n and segment_alive(j + 1):
			j += 1
		var rx0 := maxf(-half.x + float(i) * sl, gx0)
		var rx1 := minf(-half.x + float(j + 1) * sl, gx1)
		if rx1 > rx0 + 0.5:
			runs.append([rx0, rx1, i, j])
		i = j + 1
	for run in runs:
		var x0: float = run[0]
		var x1: float = run[1]
		var steps := maxi(3, int((x1 - x0) / 5.0))
		var strands: Array[PackedVector2Array] = []
		for k in range(3):
			var pts := PackedVector2Array()
			for st in range(steps + 1):
				var x := lerpf(x0, x1, float(st) / float(steps))
				pts.append(Vector2(x, strand_y.call(k, x)))
			strands.append(pts)
		if glow.a > 0.0:
			for pts in strands:
				draw_polyline(pts, glow, 8.0, true)
		# Blattwerk-Band je Segment, mit Treffer-Aufblitzen und Welke.
		for si in range(int(run[2]), int(run[3]) + 1):
			var sx0 := maxf(-half.x + float(si) * sl, x0)
			var sx1 := minf(-half.x + float(si + 1) * sl, x1)
			if sx1 <= sx0:
				continue
			var f := segment_fraction(si)
			var fill := Color(0.2, 0.42, 0.16).lerp(Color(0.42, 0.34, 0.16), 1.0 - f)
			if _seg_flash.size() > si and _seg_flash[si] > 0.0:
				fill = fill.lerp(Color.WHITE, 0.6 * _seg_flash[si] / HIT_FLASH_TIME)
			fill.a = alpha * (0.3 + 0.25 * f)
			draw_rect(Rect2(Vector2(sx0, -half.y * 0.8), Vector2(sx1 - sx0, half.y * 1.6)), fill, true)
		# Netz-Querfäden.
		var rung := 9.0
		var xr := ceilf(x0 / rung) * rung
		var flip := (int(xr / rung) % 2) == 0
		while xr < x1 - 2.0:
			var xb := minf(xr + rung * 0.5, x1)
			var ya := -half.y * 0.85
			var yb := half.y * 0.85
			if flip:
				draw_line(Vector2(xr, yb), Vector2(xb, ya), web_col, 1.2, true)
			else:
				draw_line(Vector2(xr, ya), Vector2(xb, yb), web_col, 1.2, true)
			flip = not flip
			xr += rung
		for k in range(3):
			var c := vine_cols[k]
			c.a = alpha
			draw_polyline(strands[k], c.darkened(0.45), widths[k] + 1.6, true)
			draw_polyline(strands[k], c, widths[k], true)
	# Elementarwand: Dornen und Element-Schicht über den Ranken.
	if not element_kinds.is_empty():
		_draw_element_layer(runs, half, alpha)
	# Wachstumsspitzen: eingerollte Rankentriebe an den Wachstumsfronten.
	if g < 1.0:
		_draw_grow_tips(gx0, gx1, half, alpha, g)
	# Lücken: abgerissene Rankenenden hängen schlaff herab.
	if g > 0.95:
		var torn := Color(0.3, 0.5, 0.2, alpha)
		# Schwerkraft im lokalen Raum der Wand (in der Arena gibt es kein Unten).
		var down := Vector2.DOWN.rotated(-rotation)
		for si in range(n):
			if segment_alive(si):
				continue
			for side in [-1, 1]:
				var nb: int = si + side
				if not segment_alive(nb):
					continue
				var ex := -half.x + float(si if side < 0 else si + 1) * sl
				for k in range(3):
					var y0: float = strand_y.call(k, ex)
					var a := Vector2(ex, y0)
					var droop := a + down * (7.0 + float(k) * 2.5) + Vector2(-float(side) * 3.0, 0.0)
					var c := vine_cols[k].darkened(0.1)
					c.a = alpha
					draw_line(a, droop, c, widths[k] * 0.7, true)
				draw_line(Vector2(ex, 0.0), Vector2(ex, 0.0) + down * 12.0 + Vector2(-float(side) * 2.0, 0.0), torn, 1.0, true)
	# Haftwurzeln an intakten Enden: tasten sich nach dem Ankommen der
	# Ranken nach außen, statt plötzlich da zu sein.
	var root_t := clampf((_age - GROW_TIME * 0.8) / 0.3, 0.0, 1.0)
	if root_t > 0.0:
		var root := bark.darkened(0.15)
		root.a = alpha
		root_t = 1.0 - pow(1.0 - root_t, 2.0)
		for side in [-1.0, 1.0]:
			if not segment_alive(0 if side < 0.0 else n - 1):
				continue
			var ex: float = half.x * side
			for r in range(5):
				var spread := (float(r) - 2.0) / 2.0
				var a := Vector2(ex - side * 10.0, spread * half.y * 0.5)
				var b := Vector2(ex + side * (2.0 + rng.randf() * 3.0), spread * half.y * (1.3 + rng.randf() * 0.5))
				draw_line(a, a.lerp(b, root_t), root, 1.8, true)
	# Knoten am Startpunkt mit Speichen (solange sein Segment steht).
	var hub_seg := clampi(int(floor((o + half.x) / sl)), 0, n - 1)
	if segment_alive(hub_seg):
		var hub := Vector2(o, 0.0)
		var spoke := Color(0.4, 0.7, 0.3, alpha)
		for h in range(7):
			var ang := TAU * float(h) / 7.0 + rng.randf() * 0.3
			draw_line(hub, hub + Vector2.RIGHT.rotated(ang) * thickness * 0.75 * minf(1.0, g * 2.0), spoke, 1.4, true)
		var knot := bark.darkened(0.2)
		knot.a = alpha
		draw_circle(hub, 4.5, knot)
		draw_circle(hub, 2.5, Color(0.42, 0.82, 0.3, alpha))
	# Blätter und Blüten; welken je Segment bei wenig Leben.
	var leaf := Color(0.42, 0.82, 0.30, alpha)
	var leaf_dark := Color(0.28, 0.6, 0.22, alpha)
	var wilted := Color(0.6, 0.55, 0.25, alpha)
	var count := int(length / 9.0)
	for li in range(count):
		var k := rng.randi() % 3
		var t := rng.randf()
		var keep := rng.randf()
		var flower := rng.randf() < 0.08
		var x := lerpf(-half.x, half.x, t)
		if x < gx0 or x > gx1:
			continue
		var si := clampi(int(floor((x + half.x) / sl)), 0, n - 1)
		if not segment_alive(si):
			continue
		var f := segment_fraction(si)
		if keep > 0.35 + f * 0.65:
			continue
		var p := Vector2(x, strand_y.call(k, x))
		var sway := sin(_anim_time * 2.4 + float(li)) * 1.2
		var dir := 1.0 if li % 2 == 0 else -1.0
		# Knospen springen auf, kurz nachdem die Wachstumsfront vorbei ist.
		var pop := 1.0
		if g < 1.0 or _age < GROW_TIME + 0.25:
			var reach := (o + half.x) if x < o else (half.x - o)
			var passed := clampf(absf(x - o) / maxf(1.0, reach), 0.0, 1.0)
			var t_front := GROW_TIME * (1.0 - pow(1.0 - passed, 1.0 / 3.0))
			var u := clampf((_age - t_front) / 0.18, 0.0, 1.0)
			if u <= 0.05:
				continue
			# Kurz über die volle Größe hinaus, dann zurück (Aufspringen).
			pop = u + 0.35 * sin(u * PI)
		if flower:
			var petal := Color(1.0, 0.62, 0.78, alpha) if li % 3 != 0 else Color(1.0, 0.95, 0.8, alpha)
			for q in range(5):
				draw_circle(p + Vector2.RIGHT.rotated(TAU * float(q) / 5.0) * 2.4 * pop, 1.8 * pop, petal)
			draw_circle(p, 1.4 * pop, Color(1.0, 0.85, 0.3, alpha))
			continue
		var c := (leaf if li % 3 != 0 else leaf_dark) if f > 0.4 else wilted
		var tip := p + Vector2(3.0 + sway, dir * (5.5 + absf(sway))) * pop
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(4.5, dir * 1.5) * pop, tip, p + Vector2(0.5, dir * 3.5) * pop]), c)

## Eingerollte Rankentriebe an den Wachstumsfronten: zwei, drei dünne
## Spiralen, die sich beim Vorwärtswachsen aufrollen.
func _draw_grow_tips(gx0: float, gx1: float, half: Vector2, alpha: float, g: float) -> void:
	var col := Color(0.42, 0.8, 0.3, alpha)
	var dark := Color(0.22, 0.45, 0.16, alpha)
	var uncurl := g # 0 = eng eingerollt, 1 = gestreckt
	for front in [gx0, gx1]:
		var side := -1.0 if front == gx0 else 1.0
		if absf(front - clampf(grow_origin, -half.x, half.x)) < 1.0 and g > 0.05:
			continue
		for k in range(3):
			var yoff := (float(k) - 1.0) * half.y * 0.55
			var pts := PackedVector2Array()
			var turns := lerpf(1.6, 0.4, uncurl) + float(k) * 0.15
			var r0 := 7.0 + float(k) * 1.5
			var start := Vector2(front, yoff)
			for st in range(13):
				var t := float(st) / 12.0
				# Läuft erst vorwärts, rollt dann zur Spitze hin ein.
				var ang := t * turns * TAU * 0.5 + (_anim_time * 3.0 + float(k)) * 0.15
				var r := r0 * (1.0 - t * 0.85)
				var fwd := t * r0 * 1.2
				pts.append(start + Vector2(side * (fwd + sin(ang) * r * 0.6), (1.0 - cos(ang)) * r * 0.5 * (1.0 if k != 1 else -1.0)))
			draw_polyline(pts, dark, 2.6, true)
			draw_polyline(pts, col, 1.5, true)
			draw_circle(pts[pts.size() - 1], 1.4, col.lightened(0.3))

## Dornen und Element-Schicht der Elementarwand (Seitenansicht). Zeigt auf
## einen Blick, welche Wirkung eine Berührung hat.
func _draw_element_layer(runs: Array, half: Vector2, alpha: float) -> void:
	var ec := Color(element_color.r, element_color.g, element_color.b, alpha)
	if element_color.a <= 0.0:
		ec = Color(0.55, 1.0, 0.3, alpha)
	var thorn := Color(0.3, 0.2, 0.12, alpha)
	var down := Vector2.DOWN.rotated(-rotation)
	var kinds := element_kinds
	for run in runs:
		var x0: float = run[0]
		var x1: float = run[1]
		# Dornen auf beiden Seiten, Spitzen in Elementfarbe.
		var x := ceilf(x0 / THORN_SPACING) * THORN_SPACING + THORN_SPACING * 0.5
		var idx := 0
		while x < x1 - 2.0:
			for side in [-1.0, 1.0]:
				var base := Vector2(x + (2.0 if side > 0.0 else -2.0) * float(idx % 2), side * half.y * 0.82)
				var tip := base + Vector2(1.5 * float((idx % 3) - 1), side * (5.0 + float(idx % 2) * 1.5))
				draw_colored_polygon(PackedVector2Array([base + Vector2(-2.2, 0.0), tip, base + Vector2(2.2, 0.0)]), thorn)
				draw_line(base.lerp(tip, 0.55), tip, ec, 1.6, true)
			x += THORN_SPACING
			idx += 1
		var w := x1 - x0
		if "poison" in kinds:
			# Gifttropfen sammeln sich unten und fallen ab.
			var nd := maxi(1, int(w / 16.0))
			for d in range(nd):
				var dx := x0 + (float(d) + 0.5) * w / float(nd)
				var ph := fposmod(_anim_time * 0.9 + float(d) * 0.37, 1.0)
				var edge := Vector2(dx, 0.0) + down * half.y * 0.85
				var grow := clampf(ph / 0.6, 0.0, 1.0)
				var fall := maxf(0.0, ph - 0.6) / 0.4
				var drop := edge + down * (2.0 + grow * 2.0 + fall * fall * 22.0)
				var dc := Color(0.5, 1.0, 0.25, alpha * (1.0 - fall * 0.8))
				draw_circle(drop, 1.4 + grow * 1.3, dc)
				draw_circle(edge + down * 1.5, 1.8, Color(0.4, 0.85, 0.2, alpha * 0.8))
		if "fire" in kinds:
			# Flammenzungen züngeln an beiden Kanten.
			var nf := maxi(2, int(w / 9.0))
			for f in range(nf):
				var fx := x0 + (float(f) + 0.5) * w / float(nf)
				var side := -1.0 if f % 2 == 0 else 1.0
				var flick := 0.6 + 0.4 * sin(_anim_time * 13.0 + float(f) * 2.1)
				var base := Vector2(fx, side * half.y * 0.7)
				var tip := base + Vector2(sin(_anim_time * 7.0 + float(f)) * 2.0, side * (6.0 + 6.0 * flick))
				draw_colored_polygon(PackedVector2Array([base + Vector2(-3.0, 0.0), tip, base + Vector2(3.0, 0.0)]),
					Color(1.0, 0.45, 0.1, alpha * 0.85))
				draw_colored_polygon(PackedVector2Array([base + Vector2(-1.5, 0.0), base.lerp(tip, 0.6), base + Vector2(1.5, 0.0)]),
					Color(1.0, 0.9, 0.4, alpha))
		if "frost" in kinds:
			# Raureif-Überzug und Eiszacken.
			draw_rect(Rect2(Vector2(x0, -half.y * 0.9), Vector2(w, half.y * 1.8)), Color(0.75, 0.93, 1.0, alpha * 0.22), true)
			var ni := maxi(1, int(w / 13.0))
			for i2 in range(ni):
				var ix := x0 + (float(i2) + 0.5) * w / float(ni)
				var side := 1.0 if i2 % 2 == 0 else -1.0
				var base := Vector2(ix, side * half.y * 0.9)
				var tip := base + Vector2(0.0, side * (5.0 + float(i2 % 3) * 2.0))
				draw_colored_polygon(PackedVector2Array([base + Vector2(-2.0, 0.0), tip, base + Vector2(2.0, 0.0)]),
					Color(0.8, 0.95, 1.0, alpha * 0.9))
		if "shock" in kinds:
			# Zuckende Blitzbögen entlang der Wand.
			var seed_t := int(_anim_time * 14.0)
			var rr := RandomNumberGenerator.new()
			rr.seed = seed_t * 131 + int(x0)
			var nb := maxi(1, int(w / 40.0))
			for b in range(nb):
				var pts := PackedVector2Array()
				var bx0 := x0 + w * float(b) / float(nb)
				var bx1 := x0 + w * float(b + 1) / float(nb)
				for st in range(7):
					var t := float(st) / 6.0
					pts.append(Vector2(lerpf(bx0, bx1, t), rr.randf_range(-1.0, 1.0) * half.y * 0.9))
				draw_polyline(pts, Color(0.5, 0.8, 1.0, alpha * 0.5), 4.0, true)
				draw_polyline(pts, Color(1.0, 1.0, 0.7, alpha), 1.5, true)
