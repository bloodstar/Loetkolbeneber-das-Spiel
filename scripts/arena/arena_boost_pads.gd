class_name ArenaBoostPads
extends Node2D

# Booster-Felder der Draufsicht (Karten-Key "boosts"). Wer am Boden über ein
# Feld läuft, bekommt einen Schub in Pfeilrichtung (Player.apply_boost_pad).
#   "boosts": [[x0, y0, x1, y1, "e"|"w"|"n"|"s"], ...]
# Kachel-Rechteck wie bei den Toren des Wettrennens (x1/y1 = Außenkante).
# Ohne Richtung: Schub in Laufrichtung.
#
# Nur der Host (bzw. offline) löst aus: Bewegung wird dort simuliert und
# kommt per Snapshot zu den Clients. Zeichnen tun alle.

const DIRS: Dictionary = {
	"e": Vector2.RIGHT, "w": Vector2.LEFT, "n": Vector2.UP, "s": Vector2.DOWN,
}
# Erst nach dieser Zeit kann dasselbe Feld denselben Spieler wieder anschieben.
const RETRIGGER: float = 0.45
const COLOR_A: Color = Color(0.24, 0.92, 1.0)
const COLOR_B: Color = Color(1.0, 0.32, 0.78)
const BASE: Color = Color(0.03, 0.07, 0.13, 0.5)

var pads: Array = [] # {rect: Rect2, dir: Vector2}
var _cooldowns: Dictionary = {} # "pad:player" -> Restzeit
var _time: float = 0.0

static func create(data: Dictionary) -> ArenaBoostPads:
	var raw: Array = data.get("boosts", [])
	if raw.is_empty():
		return null
	var node := ArenaBoostPads.new()
	node.name = "ArenaBoostPads"
	var t := LevelGenerator.TILE_SIZE
	for r in raw:
		if not (r is Array) or (r as Array).size() < 4:
			continue
		var a := Vector2(float(r[0]), float(r[1])) * t
		var b := Vector2(float(r[2]), float(r[3])) * t
		var rect := Rect2(a, b - a).abs()
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		var dir: Vector2 = DIRS.get(str(r[4]).to_lower() if r.size() > 4 else "", Vector2.ZERO)
		node.pads.append({"rect": rect, "dir": dir})
	return node

func _ready() -> void:
	z_index = 2

func _physics_process(delta: float) -> void:
	_time += delta
	queue_redraw()
	for key in _cooldowns.keys():
		var left := float(_cooldowns[key]) - delta
		if left <= 0.0:
			_cooldowns.erase(key)
		else:
			_cooldowns[key] = left
	if not ArenaMode.active:
		return
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Player
		if p == null or p.is_replica or p.is_dead or p.current_health <= 0.0:
			continue
		# Über das Feld springen löst nicht aus.
		if not p.arena_grounded or p.arena_z > 4.0:
			continue
		for i in range(pads.size()):
			var pad: Dictionary = pads[i]
			if not (pad["rect"] as Rect2).has_point(p.global_position):
				continue
			var key := "%d:%d" % [i, p.get_instance_id()]
			var fresh := not _cooldowns.has(key)
			_cooldowns[key] = RETRIGGER
			var dir: Vector2 = pad["dir"]
			if dir == Vector2.ZERO:
				dir = p.velocity.normalized()
			if dir == Vector2.ZERO:
				continue
			if fresh:
				p.apply_boost_pad(dir)
				_feedback(p)
			else:
				# Solange man drauf steht, bleibt der volle Schub.
				p.boost_pad_timer = Player.BOOST_PAD_DURATION
				p.boost_pad_dir = dir
			break

func _feedback(p: Player) -> void:
	var parent := get_parent() if get_parent() != null else self
	NetFx.emit(parent, "ring", NetFx.with_sound(NetFx.ring_args(p.global_position,
		Color(COLOR_A.r, COLOR_A.g, COLOR_A.b, 0.85), 0.45, 10.0, 0.25, 0.25), "dash", 0.12, -4.0))

func _draw() -> void:
	for pad in pads:
		var r: Rect2 = pad["rect"]
		var dir: Vector2 = pad["dir"]
		draw_rect(r, BASE, true)
		draw_rect(r.grow(-2.0), Color(COLOR_A.r, COLOR_A.g, COLOR_A.b, 0.55), false, 2.0)
		if dir == Vector2.ZERO:
			continue
		# Wandernde Pfeile (Chevrons) quer über das Feld.
		var along := absf(dir.x) * r.size.x + absf(dir.y) * r.size.y
		var across := absf(dir.y) * r.size.x + absf(dir.x) * r.size.y
		var side := Vector2(-dir.y, dir.x)
		var spacing := 22.0
		var count := maxi(1, int(along / spacing))
		var half_w := minf(across * 0.36, 26.0)
		var depth := minf(half_w * 0.7, spacing * 0.55)
		var travel := fposmod(_time * 60.0, spacing)
		var start := r.get_center() - dir * (along * 0.5)
		for k in range(count):
			var d := float(k) * spacing + travel + spacing * 0.2
			if d > along - depth * 0.5:
				continue
			var tip := start + dir * (d + depth * 0.5)
			var fade := clampf(minf(d, along - d) / (spacing * 0.8), 0.15, 1.0)
			var col := COLOR_A if k % 2 == 0 else COLOR_B
			col.a = 0.9 * fade
			draw_polyline(PackedVector2Array([
				tip - dir * depth + side * half_w,
				tip,
				tip - dir * depth - side * half_w,
			]), col, 4.0, true)
