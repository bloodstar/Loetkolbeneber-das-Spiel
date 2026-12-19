extends Node3D
## Level-Grafik "voxel": feste Mauern, Deckungsblöcke, schräge Mauern und
## Randmauer als verschweißte Metallplatten (Schrottplatz-Look): Platten in
## Stahl, Rost und verblichener Farbe, Rostfahnen, Bolzen an den Ecken,
## ab und zu Warnstreifen, auf der Kappe Rohrstummel und Bewehrungsstäbe.
## Zerstörbares ist Holz (Kisten) oder Fels (arena_rocks.gd).
## Rein optisch: Kollision und Höhenraster bleiben unverändert.
## (Kein class_name, wird in ArenaView3D per preload geladen.)

const SEAM: float = 0.7            # Fuge zwischen Platten
const PLATE_T: float = 1.4         # Plattendicke
const PLATE_W: float = 34.0        # Zielbreite einer Platte
const BOLT: float = 1.5
# Plattenfarben mit Gewicht: Stahl, Rost, dunkler Rost, Oliv, Rot, Blau.
const PLATE_COLORS := [
	[Color(0.44, 0.45, 0.46), 42], [Color(0.5, 0.3, 0.17), 28], [Color(0.36, 0.22, 0.14), 20],
	[Color(0.4, 0.41, 0.3), 5], [Color(0.48, 0.25, 0.18), 3], [Color(0.31, 0.36, 0.41), 2],
]
const RUST := Color(0.5, 0.26, 0.12)
const HAZARD_Y := Color(0.86, 0.66, 0.14)
const HAZARD_K := Color(0.09, 0.08, 0.07)

var _rng := RandomNumberGenerator.new()
var _parts: Array = []      # [Transform3D, Color]
var _mortar: Array = []     # [Transform3D, Color] (dunkler Kern ohne Kantenlicht)
var _tint: Color = Color(1, 1, 1)

func build(map_data: Dictionary, grid: ArenaGrid) -> Dictionary:
	_rng.seed = hash(str(map_data.get("name", ""))) ^ 0x5701E
	var t := grid.tile
	_tint = map_data.get("wall", Color(0.6, 0.6, 0.6))
	for cell in grid.blocks.keys():
		if grid.destructible.has(cell) or grid.terrain.has(cell) or grid.stege.has(cell):
			continue
		var top := 0.0
		var bottom := 1e9
		for b in grid.blocks[cell]:
			top = maxf(top, (b as Vector2).y)
			bottom = minf(bottom, (b as Vector2).x)
		var open := _open_sides(grid, cell)
		_slab(Vector3((cell.x + 0.5) * t, bottom, (cell.y + 0.5) * t), Basis(), t, t, top - bottom, open, true)
	for seg in grid.segments:
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var thick: float = seg["thick"]
		var mid := (a + b) * 0.5
		var rot := Basis(Vector3.UP, -(b - a).angle())
		_slab(Vector3(mid.x, float(seg["bottom"]), mid.y), rot, a.distance_to(b) + thick, thick, float(seg["top"]) - float(seg["bottom"]), [true, true, true, true], true)
	_flush(_mortar, 0.0)
	_flush(_parts, 1.0)
	var crates := {}
	var crate_col := Color(0.62, 0.42, 0.24)
	for cell in grid.destructible.keys():
		crates[cell] = _crate(Vector3((cell.x + 0.5) * t, 0.0, (cell.y + 0.5) * t), t, crate_col)
	return crates

## Randmauer (Nord, West, Ost zwei Stufen hoch, Süd flach).
func build_border(grid: ArenaGrid, _col: Color) -> void:
	var t := grid.tile
	var h2 := ArenaMode.BAND_H * 2.0
	var mw := float(grid.width + 2) * t
	_slab(Vector3(grid.width * t * 0.5, 0.0, -0.5 * t), Basis(), mw, t, h2, [true, true, true, true], true)
	_slab(Vector3(grid.width * t * 0.5, 0.0, (grid.height + 0.5) * t), Basis(), mw, t, 10.0, [true, true, true, true], false)
	var mh := float(grid.height) * t
	_slab(Vector3(-0.5 * t, 0.0, mh * 0.5), Basis(), t, mh, h2, [true, true, true, true], true)
	_slab(Vector3((grid.width + 0.5) * t, 0.0, mh * 0.5), Basis(), t, mh, h2, [true, true, true, true], true)
	_flush(_mortar, 0.0)
	_flush(_parts, 1.0)

## Welche Nachbarn sind keine Mauer (dort sieht man die Seite).
## Reihenfolge: -x, +x, -z, +z.
func _open_sides(grid: ArenaGrid, cell: Vector2i) -> Array:
	var out: Array = []
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var n: Vector2i = cell + d
		out.append(not grid.blocks.has(n) or grid.destructible.has(n) or grid.terrain.has(n) or grid.stege.has(n))
	return out

func _plate_color() -> Color:
	var total := 0
	for e in PLATE_COLORS:
		total += int(e[1])
	var r := _rng.randi_range(0, total - 1)
	var c: Color = PLATE_COLORS[0][0]
	for e in PLATE_COLORS:
		r -= int(e[1])
		if r < 0:
			c = e[0]
			break
	c = c.lerp(_tint, 0.12)
	var v := _rng.randf_range(-0.06, 0.06)
	return c.lightened(v) if v > 0.0 else c.darkened(-v)

## Quader mit Fußpunkt-Mitte o, Drehung rot, Länge L (lokal x), Tiefe D
## (lokal z), Höhe H, beplankt auf den offenen Seiten (-x, +x, -z, +z)
## und oben. Lokale Koordinaten: x in [-L/2, L/2], z in [-D/2, D/2].
func _slab(o: Vector3, rot: Basis, L: float, D: float, H: float, open: Array, top_cap: bool) -> void:
	_mortar.append([Transform3D(rot * Basis().scaled(Vector3(L - 2.0 * PLATE_T, H - 0.4, D - 2.0 * PLATE_T)), o + Vector3(0.0, (H - 0.4) * 0.5, 0.0)), Color(0.16, 0.15, 0.14)])
	var rows := maxi(1, int(round(H / ArenaMode.BAND_H)))
	var rh := H / float(rows)
	# Lange Seiten (z = ±D/2): Platten entlang x.
	for side in [2, 3]:
		if not open[side]:
			continue
		var zs := -1.0 if side == 2 else 1.0
		_face(o, rot, L, rows, rh, func(u: float, y: float, w: float, h: float, out: float) -> Transform3D:
			return Transform3D(rot * Basis().scaled(Vector3(w, h, PLATE_T + out)), o + rot * Vector3(u, y, zs * (D * 0.5 - (PLATE_T - out) * 0.5))), zs, false)
	# Schmale Seiten (x = ±L/2): Platten entlang z.
	for side in [0, 1]:
		if not open[side]:
			continue
		var xs := -1.0 if side == 0 else 1.0
		_face(o, rot, D, rows, rh, func(u: float, y: float, w: float, h: float, out: float) -> Transform3D:
			return Transform3D(rot * Basis().scaled(Vector3(PLATE_T + out, h, w)), o + rot * Vector3(xs * (L * 0.5 - (PLATE_T - out) * 0.5), y, u)), xs, true)
	if top_cap:
		_cap(o, rot, L, D, H)

## Eine Wandseite: Spalten von Platten (Breite um PLATE_W) je Höhenreihe.
## make(u, y, w, h, out) baut die Transformation einer Platte (u = Mitte
## entlang der Seite, y = Mitte in der Höhe, out = wie weit sie vorsteht).
func _face(o: Vector3, rot: Basis, length: float, rows: int, rh: float, make: Callable, _sgn: float, _x_side: bool) -> void:
	var cols := maxi(1, int(round(length / PLATE_W)))
	var cw := length / float(cols)
	for r in range(rows):
		for c in range(cols):
			var u0 := -length * 0.5 + c * cw
			var y0 := r * rh
			# Manche Felder sind zwei schmale Platten übereinander.
			var split := _rng.randf() < 0.35 and rh > 20.0
			var pieces: Array = [[y0, rh]] if not split else [[y0, rh * 0.45], [y0 + rh * 0.45, rh * 0.55]]
			for pc in pieces:
				var py: float = pc[0]
				var ph: float = pc[1]
				var col := _plate_color()
				var out := _rng.randf_range(0.0, 0.5)
				var w := cw - SEAM
				var h := ph - SEAM
				var hazard := _rng.randf() < 0.02 and r == rows - 1
				if hazard:
					var n := 4
					for k in range(n):
						var kc := HAZARD_Y if k % 2 == 0 else HAZARD_K
						_parts.append([make.call(u0 + SEAM * 0.5 + (k + 0.5) * w / n, py + ph * 0.5, w / n, h, out + 0.1), kc])
				else:
					_parts.append([make.call(u0 + cw * 0.5, py + ph * 0.5, w, h, out), col])
				# Rostfahne von oben herab.
				if not hazard and _rng.randf() < 0.45:
					var sw := _rng.randf_range(1.5, 3.5)
					var sl := h * _rng.randf_range(0.3, 0.85)
					var su := u0 + cw * _rng.randf_range(0.2, 0.8)
					_parts.append([make.call(su, py + ph - SEAM * 0.5 - sl * 0.5, sw, sl, out + 0.25), RUST.darkened(_rng.randf_range(0.0, 0.25))])
				# Bolzen an den Ecken.
				var bolt_c := Color(0.62, 0.6, 0.56) if _rng.randf() < 0.6 else RUST.lightened(0.1)
				for bu in [u0 + 2.6, u0 + cw - 2.6]:
					for by in [py + 2.6, py + ph - 2.6]:
						_parts.append([make.call(bu, by, BOLT, BOLT, out + 0.8), bolt_c])

## Deckplatte(n) oben mit Bolzen, dazu etwas Schrott.
func _cap(o: Vector3, rot: Basis, L: float, D: float, H: float) -> void:
	var cols := maxi(1, int(round(L / PLATE_W)))
	var cw := L / float(cols)
	var drows := maxi(1, int(round(D / PLATE_W)))
	var dw := D / float(drows)
	for dr in range(drows):
		var zc := -D * 0.5 + (dr + 0.5) * dw
		for c in range(cols):
			var uc := -L * 0.5 + (c + 0.5) * cw
			var col := _plate_color().darkened(0.05)
			_parts.append([Transform3D(rot * Basis().scaled(Vector3(cw - SEAM, PLATE_T, dw - SEAM)), o + rot * Vector3(uc, H - PLATE_T * 0.5 + 0.3, zc)), col])
			for bu in [uc - cw * 0.5 + 2.6, uc + cw * 0.5 - 2.6]:
				for bz in [zc - dw * 0.5 + 2.6, zc + dw * 0.5 - 2.6]:
					_parts.append([Transform3D(rot * Basis().scaled(Vector3(BOLT, 1.0, BOLT)), o + rot * Vector3(bu, H + 0.6, bz)), Color(0.6, 0.58, 0.54)])
	for c in range(cols):
		var u := -L * 0.5 + (c + 0.5) * cw
		var r := _rng.randf()
		if r < 0.1:
			# Rohrstummel
			var ph := _rng.randf_range(4.0, 9.0)
			_parts.append([Transform3D(rot * Basis().scaled(Vector3(4.0, ph, 4.0)), o + rot * Vector3(u + _rng.randf_range(-6, 6), H + ph * 0.5, _rng.randf_range(-D * 0.25, D * 0.25))), Color(0.3, 0.29, 0.28)])
		elif r < 0.2:
			# Bewehrungsstäbe
			for k in range(_rng.randi_range(2, 4)):
				var sh := _rng.randf_range(5.0, 12.0)
				_parts.append([Transform3D(rot * Basis().scaled(Vector3(1.0, sh, 1.0)), o + rot * Vector3(u + _rng.randf_range(-cw * 0.35, cw * 0.35), H + sh * 0.5, _rng.randf_range(-D * 0.35, D * 0.35))), RUST.darkened(0.2)])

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
