extends Node2D

# Druckwelle für NetFx "ring" (Explosionen, Novas, Fähigkeitsimpulse).
# Ersetzt den hochskalierten 16-px-Kreis (effect_circle.png), der bei großen
# Skalierungen als verpixelte Scheibe erschien. Alles wird glatt per _draw()
# gezeichnet:
#   - weicher Lichthof (Farbverlauf von innen nach außen),
#   - scharfe Stoßwellen-Kante, die beim Wachsen dünner wird,
#   - heller Kernblitz am Anfang,
#   - Splitter je nach Farbe: Glut-Brocken und Funken (warm), Eissplitter
#     (kalt) oder Lichtstreifen (alles andere).
# Schrumpfende Ringe (Sog, Implosion) ziehen die Streifen nach innen.
# Kein class_name: wird von NetFx per preload geladen.

const BASE_RADIUS: float = 8.0  # Radius des alten Kreises bei Skalierung 1
const SEGMENTS: int = 40

enum Style { GLOW, FIRE, ICE, BLOOD }

var color: Color = Color.WHITE
var r0: float = 8.0
var r1: float = 32.0
var grow_time: float = 0.25
var fade_time: float = 0.25
var smooth: bool = false
## Nur Glut/Splitter ohne Welle (z. B. Raketenschweif, viele pro Sekunde).
var embers_only: bool = false

var _t: float = 0.0
var _life: float = 0.3
var _style: int = Style.GLOW
var _bits: Array = []  # [angle, speed_mult, size, spin, phase]
var _ring_pts: PackedVector2Array

func setup(args: Dictionary) -> void:
	color = args.get("c", Color.WHITE)
	r0 = float(args.get("s0", 1.0)) * BASE_RADIUS
	r1 = float(args.get("s1", 4.0)) * BASE_RADIUS
	grow_time = maxf(0.01, float(args.get("t", 0.25)))
	fade_time = maxf(0.01, float(args.get("f", 0.25)))
	smooth = bool(args.get("e", false))
	embers_only = bool(args.get("m", false))
	_life = maxf(grow_time, fade_time)
	_style = _style_for(color)
	# Leuchtende Wellen addieren sich auf den Hintergrund (wirkt wie Licht);
	# Feuer (Rauch) und Blut bleiben normal gemischt.
	if _style == Style.GLOW or _style == Style.ICE:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = mat
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var big := maxf(r0, r1)
	var count := clampi(int(big / 9.0) + 5, 6, 16)
	if bool(args.get("m", false)):
		count = 3
	count = GameSettings.scaled_count(count, 4)
	for i in count:
		var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(count)
		_bits.append([a, rng.randf_range(0.75, 1.15), rng.randf_range(0.7, 1.3), rng.randf_range(-9.0, 9.0), rng.randf()])
	_ring_pts = PackedVector2Array()
	for i in SEGMENTS + 1:
		_ring_pts.append(Vector2.from_angle(TAU * float(i) / float(SEGMENTS)))

static func _style_for(c: Color) -> int:
	if c.r > 0.6 and c.g < 0.2 and c.b < 0.35:
		return Style.BLOOD
	if c.r > 0.85 and c.g >= 0.25 and c.g < 0.75 and c.b < 0.35:
		return Style.FIRE
	if c.b > 0.9 and c.g > 0.8 and c.r < 0.92:
		return Style.ICE
	return Style.GLOW

func _process(delta: float) -> void:
	_t += delta
	if _t >= _life:
		queue_free()
		return
	queue_redraw()

func _radius_at(t: float) -> float:
	var k := clampf(t / grow_time, 0.0, 1.0)
	if smooth:
		k = 1.0 - (1.0 - k) * (1.0 - k)
	return lerpf(r0, r1, k)

func _draw() -> void:
	var a := clampf(1.0 - _t / fade_time, 0.0, 1.0)
	if a <= 0.0:
		return
	var r := _radius_at(_t)
	var k := clampf(_t / grow_time, 0.0, 1.0)
	var inward := r1 < r0
	var light := color.lerp(Color.WHITE, 0.35)
	light.a = 1.0

	if embers_only:
		_draw_radial(maxf(r0, 4.0), Color(1.0, 0.85, 0.4, 0.7 * a), Color(color.r, color.g, color.b, 0.0), 0.2)
		_draw_fire_bits(r, a)
		return
	# Lichthof: Farbverlauf von der Mitte zum Rand (kein harter Kreis).
	if r > 1.0:
		_draw_radial(r, Color(color.r, color.g, color.b, color.a * 0.1 * a), Color(color.r, color.g, color.b, color.a * 0.4 * a), 0.25)

	# Explosionen: Feuerball aus mehreren Glutballen, der zu Rauch verglimmt.
	if _style == Style.FIRE and not inward:
		_draw_fireball(r, a)

	# Kernblitz in den ersten Momenten.
	var flash := 1.0 - clampf(_t / (grow_time * 0.45 + 0.03), 0.0, 1.0)
	if flash > 0.0 and not inward:
		var fr := maxf(r0, BASE_RADIUS) * (0.8 + 0.6 * flash) + r * 0.25
		_draw_radial(fr, Color(1.0, 1.0, 1.0, 0.9 * flash * a), Color(light.r, light.g, light.b, 0.0), 0.35)

	# Stoßwelle: dünner werdende Kante, außen hell, nach innen ausblendend.
	var band := clampf(r * 0.34, 3.0, 24.0) * (1.0 - 0.55 * k)
	if r > 2.0:
		_draw_band(r, band, Color(light.r, light.g, light.b, minf(1.0, color.a * 1.15) * a), Color(color.r, color.g, color.b, 0.0))
		draw_polyline(_scaled_ring(r), Color(1.0, 1.0, 1.0, 0.75 * a * (1.0 - k * 0.5)), 1.6, true)

	# Splitter.
	match _style:
		Style.FIRE:
			_draw_fire_bits(r, a)
		Style.ICE:
			_draw_ice_bits(r, a)
		Style.BLOOD:
			_draw_blood_bits(a)
		_:
			_draw_streaks(r, a, inward, light)

func _scaled_ring(r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(_ring_pts.size())
	for i in _ring_pts.size():
		pts[i] = _ring_pts[i] * r
	return pts

# Scheibe mit Farbverlauf: bis 'solid' (Anteil des Radius) voll 'inner',
# danach weich zu 'outer'.
func _draw_radial(r: float, inner: Color, outer: Color, solid: float = 0.0, c: Vector2 = Vector2.ZERO, step: int = 1) -> void:
	var pts := PackedVector2Array([c])
	var cols := PackedColorArray([inner])
	var n := SEGMENTS / step
	for i in n + 1:
		pts.append(c + _ring_pts[i * step] * r * solid)
		cols.append(inner)
	for i in n + 1:
		pts.append(c + _ring_pts[i * step] * r)
		cols.append(outer)
	var idx := PackedInt32Array()
	for i in n:
		idx.append_array([0, i + 1, i + 2])
		var a0 := i + 1
		var b0 := n + 2 + i
		idx.append_array([a0, b0, b0 + 1, a0, b0 + 1, a0 + 1])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)

# Ring von r - w bis r: außen 'outer_col', innen 'inner_col'.
func _draw_band(r: float, w: float, outer_col: Color, inner_col: Color) -> void:
	var ri := maxf(0.0, r - w)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in SEGMENTS + 1:
		pts.append(_ring_pts[i] * r)
		cols.append(outer_col)
		pts.append(_ring_pts[i] * ri)
		cols.append(inner_col)
	# Zusätzlich ein schmaler Saum nach außen, damit die Kante nicht hart abreißt.
	var ro := r + w * 0.35
	var base := pts.size()
	for i in SEGMENTS + 1:
		pts.append(_ring_pts[i] * ro)
		cols.append(Color(outer_col.r, outer_col.g, outer_col.b, 0.0))
	var idx := PackedInt32Array()
	for i in SEGMENTS:
		var o0 := i * 2
		var o1 := (i + 1) * 2
		idx.append_array([o0, o0 + 1, o1 + 1, o0, o1 + 1, o1])
		idx.append_array([base + i, o0, o1, base + i, o1, base + i + 1])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)

# Lichtstreifen, die mit der Welle mitlaufen (bei Sog nach innen).
func _draw_streaks(r: float, a: float, inward: bool, light: Color) -> void:
	for b in _bits:
		var dir := Vector2.from_angle(float(b[0]))
		var d := r * float(b[1])
		var len := clampf(r * 0.22, 4.0, 22.0) * float(b[2])
		var p0 := dir * d
		var p1 := dir * (d + (-len if not inward else len))
		draw_line(p0, p1, Color(light.r, light.g, light.b, 0.95 * a), 2.2 * float(b[2]), true)

# Warm: würfelige Glutbrocken fliegen raus und fallen, dazu Funken.
func _draw_fire_bits(_r: float, a: float) -> void:
	var life_k := _t / _life
	var reach := maxf(r1, r0) * 1.15
	var fall := 0.0 if ArenaMode.active else 70.0 * _t * _t * 4.0
	for i in _bits.size():
		var b: Array = _bits[i]
		var dir := Vector2.from_angle(float(b[0]))
		var d := lerpf(maxf(r0, 2.0), reach * float(b[1]), 1.0 - pow(1.0 - clampf(_t / (grow_time * 1.3), 0.0, 1.0), 2.0))
		var p := dir * d + Vector2(0.0, fall)
		var s := (2.5 + 3.0 * float(b[2])) * (1.0 - life_k * 0.6) * (0.6 if embers_only else 1.0)
		var hot := Color(1.0, 0.92, 0.55, a) if i % 3 == 0 else Color(1.0, lerpf(0.35, 0.6, float(b[4])), 0.08, a)
		if i % 2 == 0:
			# Glutbrocken: kleiner gedrehter Würfel mit dunkler Kante.
			var rot := float(b[3]) * _t
			var e1 := Vector2.from_angle(rot) * s
			var e2 := e1.orthogonal()
			var quad := PackedVector2Array([p - e1 - e2, p + e1 - e2, p + e1 + e2, p - e1 + e2])
			draw_colored_polygon(quad, Color(0.45, 0.08, 0.02, a))
			var inner := PackedVector2Array([p - e1 * 0.6 - e2 * 0.6, p + e1 * 0.6 - e2 * 0.6, p + e1 * 0.6 + e2 * 0.6, p - e1 * 0.6 + e2 * 0.6])
			draw_colored_polygon(inner, hot)
		else:
			# Funke mit kurzem Schweif.
			draw_line(p, p - dir * (4.0 + 6.0 * float(b[2])), Color(hot.r, hot.g, hot.b, 0.85 * a), 1.6, true)

# Kalt: Eissplitter (Rauten) mit heller Kante fliegen raus.
func _draw_ice_bits(r: float, a: float) -> void:
	for i in _bits.size():
		var b: Array = _bits[i]
		var dir := Vector2.from_angle(float(b[0]))
		var p := dir * r * (0.85 + 0.25 * float(b[1]))
		var s := (3.0 + 3.0 * float(b[2])) * (1.0 - 0.5 * _t / _life)
		var n := dir.orthogonal() * s * 0.38
		var tip := p + dir * s
		var back := p - dir * s * 0.7
		draw_colored_polygon(PackedVector2Array([back, p + n, tip]), Color(0.9, 0.98, 1.0, a))
		draw_colored_polygon(PackedVector2Array([back, tip, p - n]), Color(0.45, 0.76, 1.0, a))

# Feuerball: 5-7 Glutballen um die Mitte (heller Kern, oranger Rand), die
# mitwachsen und zu dunklem Rauch abkühlen.
func _draw_fireball(r: float, a: float) -> void:
	var cool := pow(clampf(_t / _life, 0.0, 1.0), 1.4)
	var fr := r * 0.62
	var hot := Color(1.0, 0.82, 0.25).lerp(Color(0.32, 0.27, 0.25), cool)
	var edge := Color(1.0, 0.32, 0.02).lerp(Color(0.18, 0.15, 0.14), cool)
	var lumps := mini(_bits.size(), 7)
	for i in lumps:
		var b: Array = _bits[i]
		var dir := Vector2.from_angle(float(b[0]) + 0.4)
		var c := dir * fr * 0.55 * float(b[1]) + Vector2(0.0, -fr * 0.25 * cool * (0.0 if ArenaMode.active else 1.0))
		var lr := fr * (0.45 + 0.2 * float(b[2]))
		_draw_blob(c, lr, Color(hot.r, hot.g, hot.b, 0.95 * a), Color(edge.r, edge.g, edge.b, 0.0))
	_draw_blob(Vector2.ZERO, fr * 0.55, Color(1.0, 0.97, 0.75, (1.0 - cool) * a), Color(1.0, 0.55, 0.05, 0.0))

func _draw_blob(c: Vector2, r: float, inner: Color, outer: Color) -> void:
	_draw_radial(r, inner, outer, 0.5, c, 2)

# Blut: Tropfen spritzen raus und fallen (Seitenansicht).
func _draw_blood_bits(a: float) -> void:
	var reach := maxf(r1, r0) * 1.1
	var fall := 0.0 if ArenaMode.active else 260.0 * _t * _t
	for i in _bits.size():
		var b: Array = _bits[i]
		var dir := Vector2.from_angle(float(b[0]))
		var d := lerpf(maxf(r0, 2.0), reach * float(b[1]), 1.0 - pow(1.0 - clampf(_t / (grow_time * 1.4), 0.0, 1.0), 2.0))
		var p := dir * d + Vector2(0.0, fall)
		var s := 1.8 + 2.2 * float(b[2])
		var tail := p - (dir * 7.0 + Vector2(0.0, fall * 0.08)).normalized() * s * 2.2
		var n := (p - tail).orthogonal().normalized() * s * 0.7
		draw_colored_polygon(PackedVector2Array([tail, p + n, p + (p - tail).normalized() * s, p - n]), Color(0.62, 0.02, 0.08, a))
		draw_colored_polygon(PackedVector2Array([p + n * 0.4, p + (p - tail).normalized() * s * 0.7, p - n * 0.1]), Color(1.0, 0.45, 0.45, 0.8 * a))
