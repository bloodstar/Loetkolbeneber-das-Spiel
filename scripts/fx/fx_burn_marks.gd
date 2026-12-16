extends Node2D

# Glühende Brandflecken nach Explosionen (fx_explosion.gd): ein paar Glut-
# Würfel am Boden, die flackernd von hellem Orange über Dunkelrot zu Asche
# abkühlen und nach LIFE Sekunden verschwinden. Liegt über den dauerhaften
# Rußflecken (add_scar in level_dressing.gd / arena_diorama.gd).
#
# Ein einziger Knoten pro Eltern-Knoten zeichnet alle Flecken (keine neuen
# Nodes pro Explosion). Höchstens MAX_MARKS gleichzeitig, älteste zuerst weg.
# Reine Optik, jeder Rechner erzeugt seine Flecken selbst. Kein class_name.

const LIFE: float = 10.0
const MAX_MARKS: int = 20
const NODE_NAME := "_FxBurnMarks"

## Je Fleck: [pos, alter, offsets (x, y, größe), phasen, breite]
var _marks: Array = []
var _t: float = 0.0

## Legt einen Brandfleck an pos (Bodenpunkt) an. radius = Explosionsradius.
static func add(parent: Node, pos: Vector2, radius: float) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if int(GameSettings.get_graphics_value("effects")) < 1:
		return
	var node = parent.get_node_or_null(NODE_NAME)
	if node == null or node.is_queued_for_deletion():
		node = (load("res://scripts/fx/fx_burn_marks.gd") as GDScript).new()
		node.name = NODE_NAME
		node.z_index = 0
		# Wird mit den Rundeneffekten geräumt und beim nächsten Mal neu angelegt.
		node.add_to_group("round_effect")
		parent.add_child(node)
	node.call("_add_mark", pos, radius)

func _add_mark(pos: Vector2, radius: float) -> void:
	if _marks.size() >= MAX_MARKS:
		_marks.pop_front()
	var w := clampf(radius * 0.6, 18.0, 110.0)
	var n := clampi(int(w / 6.0) + 3, 5, 16)
	var offs := PackedVector3Array()
	var ph := PackedFloat32Array()
	var arena := ArenaMode.active
	for i in n:
		var s := randf_range(5.0, 9.0) * clampf(radius / 60.0, 0.8, 1.6)
		var o: Vector2
		if arena:
			# Draufsicht: Fleck als flache Ellipse auf dem Boden.
			var a := randf() * TAU
			var d := sqrt(randf()) * w * 0.55
			o = Vector2(cos(a) * d, sin(a) * d * 0.7)
		else:
			# Seitenansicht: Glut entlang der Bodenkante, halb eingesunken.
			o = Vector2(randf_range(-w, w) * 0.5, -s * randf_range(0.1, 0.7))
		offs.append(Vector3(snappedf(o.x, 1.0), snappedf(o.y, 1.0), roundf(s)))
		ph.append(randf() * TAU)
	_marks.append([pos, 0.0, offs, ph, w])
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	_t += delta
	var i := 0
	while i < _marks.size():
		var m: Array = _marks[i]
		m[1] = float(m[1]) + delta
		if float(m[1]) >= LIFE:
			_marks.remove_at(i)
		else:
			i += 1
	if _marks.is_empty():
		set_process(false)
	queue_redraw()

# Glutfarbe nach Hitze 0..1: Asche, Dunkelrot, Orange, Hellgelb.
static func _heat_color(h: float) -> Color:
	if h > 0.66:
		return Color(1.0, 0.45, 0.08).lerp(Color(1.0, 0.85, 0.4), (h - 0.66) / 0.34)
	if h > 0.33:
		return Color(0.6, 0.12, 0.04).lerp(Color(1.0, 0.45, 0.08), (h - 0.33) / 0.33)
	return Color(0.17, 0.12, 0.1).lerp(Color(0.6, 0.12, 0.04), h / 0.33)

func _draw() -> void:
	for m in _marks:
		var pos: Vector2 = m[0]
		var k := float(m[1]) / LIFE
		var heat := pow(1.0 - k, 1.4)
		# Zum Schluss ganz ausblenden.
		var a := clampf((1.0 - k) / 0.25, 0.0, 1.0)
		var offs: PackedVector3Array = m[2]
		var ph: PackedFloat32Array = m[3]
		var w := float(m[4])
		# Schwacher Glutschein unter den Würfeln.
		var glow := Color(1.0, 0.4, 0.06, 0.28 * heat * a)
		if ArenaMode.active:
			# Stufige Kreuzform statt hartem Rechteck, Mitte heller.
			glow.a *= 0.55
			draw_rect(Rect2(pos + Vector2(-w * 0.5, -w * 0.17), Vector2(w, w * 0.34)), glow)
			draw_rect(Rect2(pos + Vector2(-w * 0.3, -w * 0.3), Vector2(w * 0.6, w * 0.6)), glow)
		else:
			draw_rect(Rect2(pos + Vector2(-w * 0.55, -3.0), Vector2(w * 1.1, 5.0)), glow)
		for j in offs.size():
			var o := offs[j]
			var p := ph[j]
			# Flackern: zwei Sinus gegeneinander, langsamer werdend.
			var f := 0.78 + 0.22 * sin(_t * 7.0 + p) * sin(_t * 2.9 + p * 1.7)
			var col := _heat_color(clampf(heat * f * (0.8 + 0.2 * sin(p)), 0.0, 1.0))
			col.a = a
			var s := o.z
			var r := Rect2(pos + Vector2(o.x - s * 0.5, o.y - s * 0.5), Vector2(s, s))
			draw_rect(r, col)
			# Voxel-Schattierung: helle Oberseite, dunkle rechte Seite.
			var top := col.lightened(0.25)
			draw_rect(Rect2(r.position, Vector2(s, maxf(1.0, s * 0.25))), top)
			var side := col.darkened(0.35)
			draw_rect(Rect2(r.position + Vector2(s * 0.75, s * 0.25), Vector2(s * 0.25, s * 0.75)), side)
