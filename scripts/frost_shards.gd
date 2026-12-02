extends Node2D

# Kurzer Schwall aus Eissplittern und Schneeglitzern (Flockes Schlitterschritt,
# bei jedem Dash-Geist). Reine Optik, läuft auf Host und Clients gleich.
# Kein class_name: wird per preload geladen (kein Klassen-Cache nötig).

const LIFE: float = 0.5
const GRAVITY: float = 420.0

var _t: float = 0.0
var _shards: Array = []  # [pos, vel, size, rot, spin, light]

func setup(back_dir: float, count: int = 7) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in count:
		var vel := Vector2(back_dir * rng.randf_range(40.0, 150.0), rng.randf_range(-170.0, -40.0))
		_shards.append([Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-14.0, 8.0)), vel,
				rng.randf_range(2.0, 4.5), rng.randf() * TAU, rng.randf_range(-12.0, 12.0), rng.randf() < 0.5])

func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
		return
	for s in _shards:
		s[1] = (s[1] as Vector2) + Vector2(0.0, GRAVITY * delta)
		s[0] = (s[0] as Vector2) + (s[1] as Vector2) * delta
		s[3] = float(s[3]) + float(s[4]) * delta
	queue_redraw()

func _draw() -> void:
	var a := 1.0 - _t / LIFE
	for s in _shards:
		var p: Vector2 = s[0]
		var size: float = float(s[2]) * (0.5 + 0.5 * a)
		var dir := Vector2.from_angle(float(s[3]))
		var n := dir.orthogonal() * size * 0.45
		var col := Color(0.9, 0.98, 1.0, a) if bool(s[5]) else Color(0.5, 0.82, 1.0, a)
		draw_colored_polygon(PackedVector2Array([p - dir * size, p + n, p + dir * size, p - n]), col)
	# Ein Glanzpunkt in der Mitte des Schwalls.
	if _t < LIFE * 0.6:
		var s2 := 5.0 * (1.0 - _t / (LIFE * 0.6))
		var c := Color(1, 1, 1, 0.9)
		draw_colored_polygon(PackedVector2Array([Vector2(0, -s2), Vector2(s2 * 0.2, 0), Vector2(0, s2), Vector2(-s2 * 0.2, 0)]), c)
		draw_colored_polygon(PackedVector2Array([Vector2(-s2, 0), Vector2(0, -s2 * 0.2), Vector2(s2, 0), Vector2(0, s2 * 0.2)]), c)
