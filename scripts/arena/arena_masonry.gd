extends Node3D
## Level-Grafik "voxel": Mauern, Deckungsblöcke, schräge Mauern und Kisten
## aus einzelnen Steinen statt aus einem gestreckten Quader. Versetzte
## Steinlagen mit Fugen, Ton je Stein, dunklere Fußlage, hellere Kappe,
## beschädigte Oberkante mit fehlenden Steinen und etwas Schutt am Fuß.
## Rein optisch: Kollision und Höhenraster bleiben unverändert.
## (Kein class_name, wird in ArenaView3D per preload geladen.)

const COURSES_PER_BAND: int = 4        # Steinlagen je Höhenstufe
const GAP: float = 0.6                 # Fugenbreite
const MISSING_TOP: float = 0.16        # Anteil fehlender Kappensteine
const LOWERED_TOP: float = 0.14        # Anteil abgeplatzter Kappensteine
const RUBBLE_PER_GAP: int = 2

var _rng := RandomNumberGenerator.new()
var _parts: Array = []      # [Transform3D, Color]
var _mortar: Array = []     # [Transform3D, Color]
var _wood: Array = []

func build(map_data: Dictionary, grid: ArenaGrid) -> Dictionary:
	_rng.seed = hash(str(map_data.get("name", ""))) ^ 0x5701E
	var t := grid.tile
	var wall_col: Color = map_data.get("wall", Color(0.6, 0.6, 0.6))
	var cover_col: Color = wall_col.lerp(Color(0.55, 0.45, 0.32), 0.35)
	for cell in grid.blocks.keys():
		if grid.destructible.has(cell) or grid.terrain.has(cell) or grid.stege.has(cell):
			continue
		var top := 0.0
		var bottom := 1e9
		for b in grid.blocks[cell]:
			top = maxf(top, (b as Vector2).y)
			bottom = minf(bottom, (b as Vector2).x)
		var cover := top <= ArenaMode.BAND_H
		var col := cover_col if cover else wall_col
		var open := _open_sides(grid, cell)
		_cell_stones(Vector3(cell.x * t, bottom, cell.y * t), t, top - bottom, col, open, cover)
	for seg in grid.segments:
		_segment_stones(seg, wall_col)
	_flush(_mortar, 0.0)
	_flush(_parts, 1.0)
	var crates := {}
	var crate_col := Color(0.62, 0.42, 0.24)
	for cell in grid.destructible.keys():
		crates[cell] = _crate(Vector3((cell.x + 0.5) * t, 0.0, (cell.y + 0.5) * t), t, crate_col)
	return crates

## Randmauer (Nord, West, Ost zwei Stufen hoch, Süd flach) aus Steinen.
func build_border(grid: ArenaGrid, col: Color) -> void:
	var t := grid.tile
	var h2 := ArenaMode.BAND_H * 2.0
	for x in range(-1, grid.width + 1):
		_cell_stones(Vector3(x * t, 0.0, -t), t, h2, col, [false, false, false, x >= 0 and x < grid.width], false)
		_cell_stones(Vector3(x * t, 0.0, grid.height * t), t, 10.0, col, [false, false, false, false], true)
	for y in range(0, grid.height):
		_cell_stones(Vector3(-t, 0.0, y * t), t, h2, col, [false, true, false, false], false)
		_cell_stones(Vector3(grid.width * t, 0.0, y * t), t, h2, col, [true, false, false, false], false)
	_flush(_mortar, 0.0)
	_flush(_parts, 1.0)

## Welche Nachbarn sind keine Mauer (dort sieht man die Seite, dort darf
## Schutt liegen). Reihenfolge: -x, +x, -z, +z.
func _open_sides(grid: ArenaGrid, cell: Vector2i) -> Array:
	var out: Array = []
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var n: Vector2i = cell + d
		out.append(not grid.blocks.has(n) or grid.destructible.has(n))
	return out

func _stone_color(base: Color, course: int, courses: int) -> Color:
	var v := _rng.randf_range(-0.05, 0.05)
	var c := base.lightened(v) if v > 0.0 else base.darkened(-v)
	# Fußlage dunkler (Erde, Schatten), Kappe heller (Sonne).
	var h := float(course) / float(maxi(1, courses - 1))
	c = c.darkened(0.16 * (1.0 - h) * (1.0 - h))
	if course == courses - 1:
		# Kappe: hell, stärker gestreut, damit man die Steine von oben liest.
		var w := _rng.randf_range(-0.12, 0.1)
		c = c.lightened(0.05 + w) if w > -0.05 else c.darkened(-w)
	var r := _rng.randf()
	if r < 0.06:
		c = c.darkened(0.3)                      # verrußter Stein
	elif r < 0.1:
		c = c.lerp(Color(0.85, 0.8, 0.7), 0.18)  # ausgeblichener Stein
	return c

## Steine einer Rasterzelle. Lagen abwechselnd in x und z geteilt
## (Verband), jede Hälfte noch einmal zufällig geteilt.
func _cell_stones(o: Vector3, t: float, height: float, base: Color, open: Array, cover: bool) -> void:
	var courses := maxi(1, int(round(height / ArenaMode.BAND_H * COURSES_PER_BAND)))
	var ch := height / float(courses)
	_mortar.append([Transform3D(Basis().scaled(Vector3(t - 2.0 * GAP, height - GAP, t - 2.0 * GAP)), o + Vector3(t * 0.5, height * 0.5, t * 0.5)), base.darkened(0.32)])
	for k in range(courses):
		var along_x := (k + int(o.x / t) + int(o.z / t)) % 2 == 0
		var halves := 2 if not cover else _rng.randi_range(1, 2)
		for hidx in range(halves):
			var w := t / float(halves)
			var cut := t * _rng.randf_range(0.35, 0.65)
			for piece in range(2):
				var a := 0.0 if piece == 0 else cut
				var b := cut if piece == 0 else t
				var lo := Vector3.ZERO
				var size := Vector3.ZERO
				if along_x:
					lo = Vector3(a, k * ch, hidx * w)
					size = Vector3(b - a, ch, w)
				else:
					lo = Vector3(hidx * w, k * ch, a)
					size = Vector3(w, ch, b - a)
				var top_course := k == courses - 1
				var drop := 0.0
				if top_course and not cover:
					var r := _rng.randf()
					if r < MISSING_TOP:
						_rubble_near(o, t, open)
						continue
					if r < MISSING_TOP + LOWERED_TOP:
						drop = ch * 0.45
					elif r > 0.82:
						drop = -_rng.randf_range(0.8, 1.6)
				var inset := _rng.randf_range(0.0, 0.6)
				var s := size - Vector3(GAP + inset, GAP + drop, GAP + inset)
				var p := o + lo + size * 0.5 - Vector3(0.0, drop * 0.5, 0.0)
				# Steine ragen leicht unterschiedlich weit heraus.
				p += Vector3(_rng.randf_range(-0.5, 0.5), 0.0, _rng.randf_range(-0.5, 0.5))
				_parts.append([Transform3D(Basis().scaled(s), p), _stone_color(base, k, courses)])

func _rubble_near(o: Vector3, t: float, open: Array) -> void:
	var sides: Array = []
	for i in range(4):
		if open[i]:
			sides.append(i)
	if sides.is_empty():
		return
	for n in range(_rng.randi_range(1, RUBBLE_PER_GAP)):
		var side: int = sides[_rng.randi() % sides.size()]
		var u := _rng.randf_range(0.1, 0.9) * t
		var off := _rng.randf_range(2.0, 7.0)
		var p := Vector3.ZERO
		match side:
			0: p = Vector3(-off, 0.0, u)
			1: p = Vector3(t + off, 0.0, u)
			2: p = Vector3(u, 0.0, -off)
			_: p = Vector3(u, 0.0, t + off)
		var sz := Vector3(_rng.randf_range(2.5, 5.0), _rng.randf_range(1.5, 3.0), _rng.randf_range(2.5, 4.5))
		_parts.append([Transform3D(Basis().scaled(sz), o + p + Vector3(0.0, sz.y * 0.5, 0.0)), Color(0.5, 0.47, 0.42).darkened(_rng.randf() * 0.3)])

## Schräge Mauer: Steine im eigenen Koordinatensystem der Mauer, zwei
## Reihen in der Tiefe, Lagen versetzt. Enden bröckeln oben ab.
func _segment_stones(seg: Dictionary, base: Color) -> void:
	var a: Vector2 = seg["a"]
	var b: Vector2 = seg["b"]
	var thick: float = seg["thick"]
	var bottom: float = seg["bottom"]
	var top: float = seg["top"]
	var length := a.distance_to(b) + thick
	var mid := (a + b) * 0.5
	var rot := Basis(Vector3.UP, -(b - a).angle())
	var origin := Vector3(mid.x, bottom, mid.y)
	var height := top - bottom
	var courses := maxi(1, int(round(height / ArenaMode.BAND_H * COURSES_PER_BAND)))
	var ch := height / float(courses)
	var rows := 2
	var rw := thick / float(rows)
	_mortar.append([Transform3D(rot * Basis().scaled(Vector3(length - 2.0 * GAP, height - GAP, thick - 2.0 * GAP)), origin + Vector3(0.0, height * 0.5, 0.0)), base.darkened(0.32)])
	# Bröckelnde Enden: an beiden Enden fehlen oben ein paar Steine (Stufen).
	var crumble_a := _rng.randi_range(0, 2)
	var crumble_b := _rng.randi_range(0, 2)
	for k in range(courses):
		var from_top := courses - 1 - k
		var x0 := -length * 0.5
		var x1 := length * 0.5
		if from_top < crumble_a:
			x0 += ch * 1.6 * float(crumble_a - from_top)
		if from_top < crumble_b:
			x1 -= ch * 1.6 * float(crumble_b - from_top)
		for r in range(rows):
			var x := x0
			# Versatz je Lage und Reihe (Läuferverband).
			var first := _rng.randf_range(0.4, 1.0) * ch * 2.2 if (k + r) % 2 == 1 else ch * 2.2
			var n := 0
			while x < x1 - 0.5:
				var ln := first if n == 0 else _rng.randf_range(1.6, 3.0) * ch
				var xe := minf(x + ln, x1)
				if x1 - xe < ch * 0.8:
					xe = x1
				n += 1
				var drop := 0.0
				if from_top == 0:
					var q := _rng.randf()
					if q < MISSING_TOP:
						_rubble_seg(origin, rot, (x + xe) * 0.5, thick)
						x = xe
						continue
					if q < MISSING_TOP + LOWERED_TOP:
						drop = ch * 0.45
					elif q > 0.82:
						drop = -_rng.randf_range(0.8, 1.6)
				var inset := _rng.randf_range(0.0, 0.6)
				var size := Vector3(xe - x - GAP, ch - GAP - drop, rw - GAP - inset)
				var zc := -thick * 0.5 + (r + 0.5) * rw + (inset * 0.5 if r == 0 else -inset * 0.5)
				var local := Vector3((x + xe) * 0.5, k * ch + (ch - drop) * 0.5, zc)
				_parts.append([Transform3D(rot * Basis().scaled(size), origin + rot * local), _stone_color(base, k, courses)])
				x = xe
	# Schutt an den bröckelnden Enden.
	for end in [[crumble_a, -1.0], [crumble_b, 1.0]]:
		for i in range(int(end[0]) * 2):
			_rubble_seg(origin, rot, float(end[1]) * (length * 0.5 + _rng.randf_range(2.0, 10.0)), thick)

func _rubble_seg(origin: Vector3, rot: Basis, x: float, thick: float) -> void:
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	var z := side * (thick * 0.5 + _rng.randf_range(2.0, 8.0))
	var sz := Vector3(_rng.randf_range(2.5, 5.0), _rng.randf_range(1.5, 3.0), _rng.randf_range(2.5, 4.5))
	var local := Vector3(x + _rng.randf_range(-4.0, 4.0), sz.y * 0.5, z)
	_parts.append([Transform3D(rot * Basis().scaled(sz), origin + rot * local), Color(0.5, 0.47, 0.42).darkened(_rng.randf() * 0.3)])

## Kiste aus Brettern: Lagen mit Fugen, dunkler Rahmen an den Kanten.
## Eigener Knoten, damit sie beim Bruch verschwinden kann.
func _crate(center: Vector3, t: float, wood: Color) -> Node3D:
	var node := Node3D.new()
	node.position = center
	add_child(node)
	var parts: Array = []
	var s := t - 2.0
	var h := ArenaMode.BAND_H - 2.0
	var planks := 4
	var ph := h / float(planks)
	parts.append([Transform3D(Basis().scaled(Vector3(s - 2.0, h - 0.5, s - 2.0)), Vector3(0.0, h * 0.5, 0.0)), wood.darkened(0.6)])
	for k in range(planks):
		var c := wood.darkened(_rng.randf_range(0.0, 0.14)).lightened(_rng.randf_range(0.0, 0.05))
		parts.append([Transform3D(Basis().scaled(Vector3(s - 1.0, ph - 1.0, s - 1.0)), Vector3(0.0, (k + 0.5) * ph, 0.0)), c])
	var fr := 3.5
	var frame := wood.darkened(0.38)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			parts.append([Transform3D(Basis().scaled(Vector3(fr, h + 0.4, fr)), Vector3(sx * (s - fr) * 0.5, h * 0.5, sz * (s - fr) * 0.5)), frame])
	for y in [fr * 0.5, h - fr * 0.5]:
		for sz in [-1.0, 1.0]:
			parts.append([Transform3D(Basis().scaled(Vector3(s + 0.4, fr, fr)), Vector3(0.0, y, sz * (s - fr) * 0.5)), frame])
			parts.append([Transform3D(Basis().scaled(Vector3(fr, fr, s + 0.4)), Vector3(sz * (s - fr) * 0.5, y, 0.0)), frame])
	# Deckel: zwei Bretter quer, damit man von oben eine Kiste erkennt.
	for i in range(3):
		var z := (float(i) - 1.0) * (s - 2.0 * fr) / 3.0
		parts.append([Transform3D(Basis().scaled(Vector3(s - 2.0 * fr, 1.2, (s - 2.0 * fr) / 3.0 - 1.0)), Vector3(0.0, h + 0.4, z)), wood.lightened(0.04).darkened(_rng.randf() * 0.12)])
	var mmi := _make_mmi(parts, 1.0)
	node.add_child(mmi)
	return node

func _flush(list: Array, edge: float) -> void:
	if list.is_empty():
		return
	add_child(_make_mmi(list, edge))
	list.clear()

func _make_mmi(list: Array, edge: float) -> MultiMeshInstance3D:
	var mat := StandardMaterial3D.new()
	if edge > 0.0:
		mat.albedo_texture = ArenaTextures.voxel_face()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = list.size()
	for i in range(list.size()):
		mm.set_instance_transform(i, list[i][0])
		mm.set_instance_color(i, list[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	return mmi
