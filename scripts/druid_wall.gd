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
const FADE_IN: float = 0.18
const FADE_OUT: float = 0.45
const ARENA_HEIGHT: float = 108.0
const HIT_FLASH_TIME: float = 0.12
# Wachsen: Die Ranken schießen in dieser Zeit vom Zielpunkt zu den Enden.
const GROW_TIME: float = 0.28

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
# Farbe des Elements (aus den Waffeneffekten des Besitzers) für die Optik.
var element_color: Color = Color(0, 0, 0, 0)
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
	var col := CollisionShape2D.new()
	_shape = RectangleShape2D.new()
	_shape.size = Vector2(length, thickness)
	col.shape = _shape
	add_child(col)
	z_index = 1
	queue_redraw()

func setup(owner: Player, wall_length: float, wall_thickness: float, wall_duration: float, wall_hp: float) -> void:
	owner_player = owner
	owner_index = owner.player_index
	owner_team = owner.team_id
	length = wall_length
	thickness = wall_thickness
	duration = wall_duration
	max_hp = wall_hp
	hp = wall_hp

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
	if is_replica:
		_age += delta
		_left = maxf(0.0, _left - delta)
	else:
		_left = remaining_time()
	queue_redraw()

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

# Wird von Kugeln (Bullet._handle_collision) und Nahkampf aufgerufen.
func hit_tile(amount: float = 0.0) -> void:
	if is_replica or _broken:
		return
	hp -= maxf(amount, 0.0)
	_hit_flash = HIT_FLASH_TIME
	if hp <= 0.0:
		crumble(true)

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
		"el": element_color,
		"heal": _healing_now,
		"hv": heal_per_sec > 0.0,
		"bz": base_z,
		"web": web,
		"go": grow_origin,
	}

func apply_network_state(data: Dictionary) -> void:
	global_position = data.get("pos", global_position)
	rotation = float(data.get("rot", rotation))
	var new_len := float(data.get("len", length))
	var new_th := float(data.get("th", thickness))
	if not is_equal_approx(new_len, length) or not is_equal_approx(new_th, thickness):
		length = new_len
		thickness = new_th
		if _shape != null:
			_shape.size = Vector2(length, thickness)
	var new_hp := float(data.get("hp", 1.0))
	if new_hp < hp / maxf(max_hp, 1.0) - 0.001:
		_hit_flash = HIT_FLASH_TIME
	max_hp = 1.0
	hp = new_hp
	_left = float(data.get("left", _left))
	var el = data.get("el", element_color)
	if el is Color:
		element_color = el
	_healing_now = bool(data.get("heal", false))
	heal_per_sec = 1.0 if bool(data.get("hv", false)) else 0.0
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

## Rankenwand, prozedural: drei verflochtene Stränge von Ende zu Ende,
## dazwischen Querfäden wie bei einem Netz, ein Knoten am Startpunkt mit
## Speichen, an den Enden fächern Haftwurzeln auf die Fläche. Alles wächst
## vom Startpunkt (grow_origin) aus. Form hängt nur von Länge/Lage ab, also
## sehen Host und Clients dasselbe.
func _draw() -> void:
	# In der Arena zeigt ArenaView3D den Block; die 2D-Ebene liegt auf dem Boden.
	if ArenaMode.active:
		return
	var alpha := visual_alpha()
	var half := Vector2(length, thickness) * 0.5
	var g := grow_fraction()
	var o := clampf(grow_origin, -half.x, half.x)
	var x0 := lerpf(o, -half.x, g)
	var x1 := lerpf(o, half.x, g)
	var frac := hp_fraction()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(length * 13.0) * 7919 + int(absf(rotation) * 1000.0)
	var bark := base_color()
	var vine_cols: Array[Color] = [bark, Color(0.26, 0.55, 0.2), Color(0.33, 0.66, 0.24)]
	var widths := [4.0, 3.0, 2.4]
	var freq := TAU / maxf(46.0, thickness * 2.6)
	var strands: Array[PackedVector2Array] = []
	var steps := maxi(8, int((x1 - x0) / 5.0))
	for k in range(3):
		var phase := float(k) * TAU / 3.0 + rng.randf() * 0.4
		var pts := PackedVector2Array()
		for i in range(steps + 1):
			var x := lerpf(x0, x1, float(i) / float(steps))
			var y := sin(x * freq + phase + _anim_time * 0.6 * float(k - 1)) * half.y * 0.62
			pts.append(Vector2(x, y))
		strands.append(pts)
	# Leuchten unter den Strängen: Elementarwand / Lebensborke.
	var glow := Color(0, 0, 0, 0)
	if element_color.a > 0.0:
		glow = Color(element_color.r, element_color.g, element_color.b, alpha * (0.35 + 0.2 * sin(_anim_time * 5.0)))
	elif heal_per_sec > 0.0:
		glow = Color(0.5, 1.0, 0.55, alpha * (0.18 + 0.12 * sin(_anim_time * 3.0) + (0.25 if _healing_now else 0.0)))
	if glow.a > 0.0:
		for pts in strands:
			if pts.size() > 1:
				draw_polyline(pts, glow, 8.0, true)
	# Dichtes Blattwerk als halbdurchsichtiges Band: Die Wand liest sich als
	# Hindernis, die Stränge bleiben sichtbar.
	if x1 - x0 > 2.0:
		var fill := Color(0.2, 0.42, 0.16, alpha * (0.32 + 0.2 * frac))
		draw_rect(Rect2(Vector2(x0, -half.y * 0.8), Vector2(x1 - x0, half.y * 1.6)), fill, true)
	# Querfäden (Netz): zickzack zwischen oberstem und unterstem Strang.
	var web_col := Color(0.62, 0.85, 0.45, alpha * 0.9)
	var rung := 9.0
	var xr := ceilf(x0 / rung) * rung
	var flip := false
	while xr < x1 - 2.0:
		var ya := -half.y * 0.85
		var yb := half.y * 0.85
		var xa := xr
		var xb := minf(xr + rung * 0.5, x1)
		if flip:
			draw_line(Vector2(xa, yb), Vector2(xb, ya), web_col, 1.2, true)
		else:
			draw_line(Vector2(xa, ya), Vector2(xb, yb), web_col, 1.2, true)
		flip = not flip
		xr += rung
	# Hauptstränge.
	for k in range(3):
		var pts := strands[k]
		if pts.size() < 2:
			continue
		var c := vine_cols[k]
		c.a = alpha
		draw_polyline(pts, c.darkened(0.45), widths[k] + 1.6, true)
		draw_polyline(pts, c, widths[k], true)
	# Haftwurzeln an den Enden, sobald die Ranken dort angekommen sind.
	if g > 0.95:
		var root := bark.darkened(0.15)
		root.a = alpha
		for side in [-1.0, 1.0]:
			var ex: float = half.x * side
			for r in range(5):
				var spread := (float(r) - 2.0) / 2.0
				var a := Vector2(ex - side * 10.0, spread * half.y * 0.5)
				var b := Vector2(ex + side * (2.0 + rng.randf() * 3.0), spread * half.y * (1.3 + rng.randf() * 0.5))
				draw_line(a, b, root, 1.8, true)
	# Knoten am Startpunkt mit Speichen (Netzmitte).
	var hub := Vector2(o, 0.0)
	var spoke := Color(0.4, 0.7, 0.3, alpha)
	for i in range(7):
		var ang := TAU * float(i) / 7.0 + rng.randf() * 0.3
		draw_line(hub, hub + Vector2.RIGHT.rotated(ang) * thickness * 0.75 * minf(1.0, g * 2.0), spoke, 1.4, true)
	draw_circle(hub, 4.5, Color(bark.darkened(0.2).r, bark.darkened(0.2).g, bark.darkened(0.2).b, alpha))
	draw_circle(hub, 2.5, Color(0.42, 0.82, 0.3, alpha))
	# Blätter und ein paar Blüten entlang der Stränge; bei wenig Leben welker.
	var leaf := Color(0.42, 0.82, 0.30, alpha)
	var leaf_dark := Color(0.28, 0.6, 0.22, alpha)
	var wilted := Color(0.6, 0.55, 0.25, alpha)
	var count := int(length / 9.0)
	for i in range(count):
		var k := rng.randi() % 3
		var t := rng.randf()
		var keep := rng.randf()
		var flower := rng.randf() < 0.08
		var pts := strands[k]
		if pts.size() < 2:
			continue
		var x := lerpf(-half.x, half.x, t)
		if x < x0 or x > x1:
			continue
		if keep > 0.35 + frac * 0.65:
			continue
		var p := pts[clampi(int((x - x0) / maxf(1.0, x1 - x0) * float(steps)), 0, pts.size() - 1)]
		var sway := sin(_anim_time * 2.4 + float(i)) * 1.2
		var dir := 1.0 if i % 2 == 0 else -1.0
		if flower:
			var petal := Color(1.0, 0.62, 0.78, alpha) if i % 3 != 0 else Color(1.0, 0.95, 0.8, alpha)
			for q in range(5):
				draw_circle(p + Vector2.RIGHT.rotated(TAU * float(q) / 5.0) * 2.4, 1.8, petal)
			draw_circle(p, 1.4, Color(1.0, 0.85, 0.3, alpha))
			continue
		var c := (leaf if i % 3 != 0 else leaf_dark) if frac > 0.33 else wilted
		var tip := p + Vector2(3.0 + sway, dir * (5.5 + absf(sway)))
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(4.5, dir * 1.5), tip, p + Vector2(0.5, dir * 3.5)]), c)
