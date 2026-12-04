extends Node2D

## Martyrium-Schockwelle: Aufladen zwischen K.O. und Explosion.
## Kind des Players, läuft auf Host und Clients (Restdauer per Snapshot
## "martyr"). Zeigt:
##   - Warnkreis über den vollen Explosionsradius, der sich von innen füllt,
##   - glühenden Kern auf dem Eber, der immer schneller pulsiert,
##   - den Eber selbst: bläht sich auf, zittert und blinkt weiß-orange.
## Die Explosion selbst kommt als NetFx-Ring vom Player.

const ARENA_BODY_OFFSET: Vector2 = Vector2(0.0, -15.0)
const SWELL: float = 0.4
const SEGMENTS: int = 56

var duration: float = 0.6
var radius: float = 250.0
var _t: float = 0.0
var _phase: float = 0.0
var _sprite: Node2D = null
var _base_scale: Vector2 = Vector2.ONE
var _base_pos: Vector2 = Vector2.ZERO
var _base_modulate: Color = Color.WHITE

func setup(sprite_node: Node2D, total: float, blast_radius: float) -> void:
	_sprite = sprite_node
	duration = maxf(0.05, total)
	radius = blast_radius
	if is_instance_valid(_sprite):
		_base_scale = _sprite.scale
		_base_pos = _sprite.position
		_base_modulate = _sprite.modulate

func _ready() -> void:
	z_index = 7
	add_to_group("round_effect")

func _exit_tree() -> void:
	# Scheintod/Rundenreset: Eber wieder normal zeigen.
	if is_instance_valid(_sprite):
		_sprite.scale = _base_scale
		_sprite.position = _base_pos
		_sprite.modulate = _base_modulate

func _progress() -> float:
	return clampf(_t / duration, 0.0, 1.0)

func _process(delta: float) -> void:
	_t += delta
	var k := _progress()
	# Blinken wird zum Ende hin immer schneller (wie eine Zündschnur).
	_phase += delta * lerpf(5.0, 24.0, k * k) * TAU
	var blink := 0.5 + 0.5 * sin(_phase)
	if is_instance_valid(_sprite):
		var swell := 1.0 + SWELL * k * k + 0.05 * blink * k
		_sprite.scale = _base_scale * swell
		var jitter := 2.5 * k
		_sprite.position = _base_pos + Vector2(randf_range(-jitter, jitter), randf_range(-jitter, jitter))
		var hot := Color(1.0, lerpf(0.75, 0.4, k), lerpf(0.5, 0.15, k))
		_sprite.modulate = hot.lerp(Color(2.0, 1.9, 1.6), blink * (0.35 + 0.65 * k))
	queue_redraw()

func _body_center() -> Vector2:
	var parent := get_parent()
	if ArenaMode.active and parent != null and parent.has_method("arena_lift"):
		return parent.call("arena_lift") + ARENA_BODY_OFFSET
	return Vector2(0.0, -2.0)

func _draw() -> void:
	var k := _progress()
	var blink := 0.5 + 0.5 * sin(_phase)
	var warn := Color(1.0, 0.45, 0.1)
	# Gefahrenzone: zarte Fläche, sich füllender Innenkreis, pulsierender Rand.
	draw_circle(Vector2.ZERO, radius, Color(warn.r, warn.g, warn.b, 0.06 + 0.06 * k))
	draw_circle(Vector2.ZERO, radius * k, Color(warn.r, warn.g, warn.b, 0.08 + 0.1 * k))
	var edge_a := 0.35 + 0.45 * blink * (0.4 + 0.6 * k)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, SEGMENTS, Color(0.15, 0.03, 0.0, 0.45 * edge_a), 6.0, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, SEGMENTS, Color(1.0, 0.7, 0.25, edge_a), 2.5, true)
	# Schadenszonen (Zentrum/Mitte/außen) als dünne Innenringe.
	for f: float in [1.0 / 3.0, 2.0 / 3.0]:
		draw_arc(Vector2.ZERO, radius * f, 0.0, TAU, SEGMENTS, Color(1.0, 0.6, 0.2, edge_a * 0.55), 1.5, true)
	# Glühender Kern auf der Figur.
	var c := _body_center()
	var core := lerpf(10.0, 30.0, k) * (0.85 + 0.3 * blink)
	draw_circle(c, core * 1.6, Color(1.0, 0.5, 0.1, 0.18 + 0.12 * k))
	draw_circle(c, core, Color(1.0, 0.75, 0.3, 0.3 + 0.25 * k))
	draw_circle(c, core * 0.45, Color(1.0, 1.0, 0.85, 0.5 + 0.4 * blink * k))
