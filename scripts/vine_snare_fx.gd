extends Node2D

## Ranken an den Füßen eines Ebers, solange ihn ein Wurzelwall verlangsamt
## (DRUID_WALL_SPAWN_SLOW_TIME). Ein paar dünne Ranken winden sich um die
## Beine, Blättchen wippen, gegen Ende welken sie und ziehen sich zurück.
## Der Player setzt jedes Frame die Restdauer (set_snare), online kommt sie
## per Snapshot ("vsn"), daher läuft das auch auf Replikas.

const FEET: Vector2 = Vector2(0.0, 18.0)
const WIDTH: float = 15.0
const VINES: int = 4
const FADE_IN: float = 8.0
const FADE_OUT: float = 4.0
const VINE_DARK: Color = Color(0.2, 0.38, 0.13, 1.0)
const VINE_LIGHT: Color = Color(0.42, 0.78, 0.28, 1.0)
const LEAF: Color = Color(0.5, 0.88, 0.32, 1.0)

var player: Node2D = null
var _remaining: float = 0.0
var _alpha: float = 0.0
var _grow: float = 0.0
var _time: float = 0.0

func _ready() -> void:
	z_index = 2
	set_process(false)
	visible = false

func set_snare(remaining: float) -> void:
	if remaining > 0.0 and _remaining <= 0.0:
		_grow = 0.0
	_remaining = remaining
	if remaining > 0.0 and not is_processing():
		set_process(true)
		visible = true

func _process(delta: float) -> void:
	_time += delta
	if _remaining > 0.0:
		_alpha = minf(1.0, _alpha + delta * FADE_IN)
		_grow = minf(1.0, _grow + delta * 4.0)
	else:
		_alpha = maxf(0.0, _alpha - delta * FADE_OUT)
		_grow = _alpha
		if _alpha <= 0.0:
			set_process(false)
			visible = false
			return
	queue_redraw()

func _draw() -> void:
	if _alpha <= 0.0:
		return
	var feet := FEET
	if ArenaMode.active:
		# Arena: Die 2D-Position ist der Bodenpunkt, das Schwein steht auf
		# seiner Höhe.
		feet = Vector2(0.0, 2.0)
		if is_instance_valid(player) and player.has_method("arena_lift"):
			var lift: Vector2 = player.call("arena_lift")
			var sc := global_scale
			feet += Vector2(lift.x / maxf(absf(sc.x), 0.01), lift.y / maxf(absf(sc.y), 0.01))
	# Gegen Ende welken die Ranken (braun) und schrumpfen.
	var wilt := clampf(1.0 - _remaining / 0.8, 0.0, 1.0) if _remaining > 0.0 else 1.0
	var reach := _grow * (1.0 - 0.4 * wilt)
	var dark := VINE_DARK.lerp(Color(0.35, 0.27, 0.15), wilt)
	var light := VINE_LIGHT.lerp(Color(0.55, 0.45, 0.22), wilt)
	dark.a = _alpha
	light.a = _alpha
	for v in range(VINES):
		var x0 := lerpf(-WIDTH, WIDTH, (float(v) + 0.5) / float(VINES))
		var pts := PackedVector2Array()
		var steps := 10
		var height := (16.0 + float(v % 2) * 6.0) * reach
		for st in range(steps + 1):
			var t := float(st) / float(steps)
			# Schraube um das Bein: seitlich hin und her, nach oben kürzer.
			var sway := sin(t * 7.0 + float(v) * 1.7 + _time * 2.0) * (5.0 - t * 2.0)
			pts.append(feet + Vector2(x0 * (1.0 - t * 0.45) + sway, -t * height))
		draw_polyline(pts, dark, 3.2, true)
		draw_polyline(pts, light, 1.7, true)
		# Blatt an der Spitze und eins in der Mitte.
		for li in [steps / 2, steps]:
			var p: Vector2 = pts[li]
			var dir := 1.0 if (v + li) % 2 == 0 else -1.0
			var wob := sin(_time * 4.0 + float(v + li)) * 1.0
			var leaf := LEAF.lerp(Color(0.6, 0.52, 0.25), wilt)
			leaf.a = _alpha
			var s := reach
			draw_colored_polygon(PackedVector2Array([p, p + Vector2(dir * 3.5, -1.5 + wob) * s,
				p + Vector2(dir * 6.0, -4.0 + wob) * s, p + Vector2(dir * 1.0, -3.5) * s]), leaf)
	# Wurzelknoten am Boden.
	var knot := dark
	draw_line(feet + Vector2(-WIDTH - 3.0, 1.0), feet + Vector2(WIDTH + 3.0, 1.0), knot, 3.0, true)
