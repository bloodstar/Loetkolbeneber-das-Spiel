extends Node3D

# Level-Grafik "voxel" in der Draufsicht: Schlachtfeld-Diorama (Konzept C).
# Die Karte schwebt als Insel über einem rauchigen Abendhimmel. Um die
# Randmauer liegt ein Ring aus Deko-Boden (außerhalb der Spielfläche) mit
# toten Bäumen, Sandsack-Stellungen, Panzersperren, Fässern und Fahnen; an
# der Südkante sieht man den Erdschnitt der Insel. Auf der Spielfläche nur
# flache Spuren (Krater, Ruß, Hülsen, kleiner Schutt), damit nichts wie
# Deckung aussieht, die keine ist. Einige Fässer brennen (Rauchsäule, Glut,
# warmes Licht).
#
# Alles rein optisch, ohne Kollision, mit eigenem Zufall (fester Seed je
# Karte), damit alle Rechner dieselbe Deko sehen und die Spiel-RNG unberührt
# bleibt.

# Breite des Deko-Rings außerhalb der Randmauer (Kacheln).
const RING: int = 3
# Tiefe des Erdschnitts unter der Südkante (px), plus Zacken.
const STRATA_DEPTH: float = 170.0
const STRATA_JAG: float = 70.0

var _t: float = 36.0
var _g: float = 9.0
var _rng := RandomNumberGenerator.new()
var _parts: Array = []   # [Transform3D, Color] für Deko-Würfel
var _fires: Array = []   # [Vector3, float Stärke]
var _lights: Array[OmniLight3D] = []
var _time: float = 0.0
var _order: Array[Vector2i] = []
var _idx: int = 0
var _grid: ArenaGrid = null
# Einschläge zur Laufzeit (älteste werden entfernt).
const MAX_SCARS: int = 70
var _scars: Array[Node3D] = []
var _scar_mat: StandardMaterial3D = null

static func enabled() -> bool:
	return ArenaTextures.voxel_mode()

func build(map_data: Dictionary, grid: ArenaGrid, floor_mat: Material, env: Environment, cam2d: Camera2D) -> void:
	_t = grid.tile
	_g = _t / float(ArenaTextures.VOXELS_PER_TILE)
	_rng.seed = hash(str(map_data.get("name", "")) + "diorama") ^ (grid.width * 977 + grid.height)
	var kind := str(map_data.get("floor_tex", "grass"))
	var floor_col: Color = map_data.get("floor", Color(0.4, 0.6, 0.3))
	var closed := not grid.open_edge
	if closed:
		_build_ring_ground(grid, floor_mat)
		_build_strata(grid, kind, floor_col)
		_build_sky(env, cam2d)
		_build_ring_props(grid)
	_build_battle_marks(grid, kind, floor_col)
	_flush_parts()
	_build_fires()
	# Knistern und Rauch-Grollen als leise Atmo (SoundManager, je Anzahl Feuer).
	SoundManager.set_ambience_source(self, {"fire": _fires.size(), "smoke": _fires.size()})
	_grid = grid
	add_to_group("battle_scars")

# ------------------------------------------------------------------ Insel

func _ring_cells(grid: ArenaGrid) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(-1 - RING, grid.height + 1 + RING):
		for x in range(-1 - RING, grid.width + 1 + RING):
			if x >= -1 and x <= grid.width and y >= -1 and y <= grid.height:
				continue
			out.append(Vector2i(x, y))
	return out

func _build_ring_ground(grid: ArenaGrid, floor_mat: Material) -> void:
	var cells := _ring_cells(grid)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var box := BoxMesh.new()
	box.size = Vector3(_t, 10.0, _t)
	mm.mesh = box
	mm.instance_count = cells.size()
	for i in range(cells.size()):
		var c := cells[i]
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3((c.x + 0.5) * _t, -5.0, (c.y + 0.5) * _t)))
		mm.set_instance_color(i, Color.WHITE)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = floor_mat
	add_child(mmi)

## Erdschnitt an der Südkante: Würfelsäulen mit Schichten, unten gezackt.
func _build_strata(grid: ArenaGrid, kind: String, floor_col: Color) -> void:
	var layers := _strata_colors(kind, floor_col)
	var x0 := float(-1 - RING) * _t
	var x1 := float(grid.width + 1 + RING) * _t
	var z_back := float(grid.height + RING) * _t
	var z_front := z_back + _t
	var cols := int(ceil((x1 - x0) / _g))
	var list: Array = []
	for i in range(cols):
		var x := x0 + (i + 0.5) * _g
		var depth := STRATA_DEPTH + STRATA_JAG * (0.5 + 0.3 * sin(i * 0.11) + 0.2 * sin(i * 0.37 + 1.3)) + _rng.randf_range(-10.0, 10.0)
		# Ränder links/rechts laufen spitz zu.
		var edge := minf(float(i), float(cols - 1 - i)) / 10.0
		depth *= clampf(0.35 + edge, 0.35, 1.0)
		var y := -10.0
		var bounds: Array[float] = [6.0, 48.0, 52.0, 9999.0]
		for k in range(layers.size()):
			var h := minf(bounds[k] + _rng.randf_range(-4.0, 4.0), depth - (-10.0 - y))
			if h <= 0.5:
				break
			var col: Color = layers[k]
			col = col.darkened(_rng.randf_range(0.0, 0.1))
			list.append([Vector3(x, y - h * 0.5, (z_back + z_front) * 0.5), Vector3(_g, h, z_front - z_back), col])
			y -= h
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.albedo_texture = ArenaTextures.voxel_face()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = list.size()
	for i in range(list.size()):
		mm.set_instance_transform(i, Transform3D(Basis().scaled(list[i][1]), list[i][0]))
		mm.set_instance_color(i, list[i][2])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _strata_colors(kind: String, floor_col: Color) -> Array:
	match kind:
		"sand":
			return [floor_col.darkened(0.08), Color("b88d55"), Color("9a7044"), Color("6e5038")]
		"snow", "ice":
			return [floor_col.darkened(0.05), Color("8a8f9c"), Color("6f7482"), Color("50535e")]
		"cobble", "rock", "brick":
			return [floor_col.darkened(0.12), Color("85674a"), Color("6a5039"), Color("54473d")]
	return [floor_col.darkened(0.12), Color("845b3b"), Color("684631"), Color("4d3c31")]

func _build_sky(env: Environment, cam2d: Camera2D) -> void:
	var bg: CanvasLayer = preload("res://scripts/arena/arena_abyss_bg.gd").new()
	bg.name = "AbyssBackground"
	add_child(bg)
	bg.setup("dusk", cam2d)
	if env != null:
		env.background_mode = Environment.BG_CANVAS
		env.background_canvas_max_layer = bg.layer

# ------------------------------------------------------------------ Deko

func _box(pos: Vector3, size: Vector3, col: Color, rot: Basis = Basis()) -> void:
	_parts.append([Transform3D(rot * Basis().scaled(size), pos), col])

func _ring_free(grid: ArenaGrid, used: Dictionary, c: Vector2i) -> bool:
	if used.has(c):
		return false
	# Südseite frei lassen: dort würde Deko die Spielfläche verdecken.
	if c.y > grid.height:
		return false
	return true

func _build_ring_props(grid: ArenaGrid) -> void:
	var cells := _ring_cells(grid)
	var used := {}
	var area := grid.width * grid.height
	var trees := clampi(area / 45, 8, 26)
	var bags := clampi(area / 70, 5, 16)
	var traps := clampi(area / 80, 5, 14)
	var barrels := clampi(area / 90, 4, 12)
	_order.clear()
	_idx = 0
	var pool := cells.duplicate()
	while not pool.is_empty():
		_order.append(pool.pop_at(_rng.randi_range(0, pool.size() - 1)))
	for i in range(trees):
		var c: Vector2i = _take(grid, used)
		if c.x > -9000:
			_dead_tree(_cell_pos(c))
	for i in range(traps):
		var c: Vector2i = _take(grid, used)
		if c.x > -9000:
			_tank_trap(_cell_pos(c))
	for i in range(barrels):
		var c: Vector2i = _take(grid, used)
		if c.x > -9000:
			_barrel(_cell_pos(c), i < 2 or _rng.randf() < 0.25)
	# Sandsäcke direkt vor der Randmauer, außen entlang (Norden, Osten, Westen).
	for i in range(bags):
		var side := _rng.randi_range(0, 2)
		var c := Vector2i.ZERO
		var horiz := true
		match side:
			0:
				c = Vector2i(_rng.randi_range(0, grid.width - 3), -2)
			1:
				c = Vector2i(-2, _rng.randi_range(0, grid.height - 3))
				horiz = false
			_:
				c = Vector2i(grid.width + 1, _rng.randi_range(0, grid.height - 3))
				horiz = false
		_sandbags(_cell_pos(c), horiz, _rng.randi_range(3, 6))
	# Fahnen an den Nordecken.
	_flag(_cell_pos(Vector2i(-2, -2)))
	_flag(_cell_pos(Vector2i(grid.width + 1, -2)))
	# Krater auf dem Ring.
	for i in range(clampi(area / 80, 4, 14)):
		var c: Vector2i = _take(grid, used)
		if c.x > -9000:
			_crater(_cell_pos(c), _t * _rng.randf_range(0.5, 0.8))

func _take(grid: ArenaGrid, used: Dictionary) -> Vector2i:
	while _idx < _order.size():
		var c: Vector2i = _order[_idx]
		_idx += 1
		if _ring_free(grid, used, c):
			used[c] = true
			return c
	return Vector2i(-9999, -9999)

func _cell_pos(c: Vector2i) -> Vector3:
	return Vector3((c.x + _rng.randf_range(0.25, 0.75)) * _t, 0.0, (c.y + _rng.randf_range(0.25, 0.75)) * _t)

func _dead_tree(p: Vector3) -> void:
	var bark := Color("3e2e22").lerp(Color("57412f"), _rng.randf())
	var h := _rng.randf_range(70.0, 130.0)
	var w := _g * 1.4
	_box(p + Vector3(0, h * 0.5, 0), Vector3(w, h, w), bark)
	# Kahle Äste: kurze schräge Würfelstangen.
	for k in range(_rng.randi_range(2, 4)):
		var y := h * _rng.randf_range(0.45, 0.9)
		var ang := _rng.randf() * TAU
		var len := _rng.randf_range(18.0, 36.0)
		var dir := Vector3(cos(ang), 0.55, sin(ang)).normalized()
		var rot := Basis(Vector3(0, 1, 0).cross(dir).normalized(), Vector3(0, 1, 0).angle_to(dir)) if absf(dir.y) < 0.999 else Basis()
		_box(p + Vector3(0, y, 0) + dir * len * 0.5, Vector3(w * 0.5, len, w * 0.5), bark.darkened(0.1), rot)
		if _rng.randf() < 0.5:
			var dir2 := (dir + Vector3(_rng.randf_range(-0.6, 0.6), 0.4, _rng.randf_range(-0.6, 0.6))).normalized()
			var rot2 := Basis(Vector3(0, 1, 0).cross(dir2).normalized(), Vector3(0, 1, 0).angle_to(dir2))
			_box(p + Vector3(0, y, 0) + dir * len * 0.85 + dir2 * len * 0.25, Vector3(w * 0.35, len * 0.5, w * 0.35), bark.darkened(0.15), rot2)
	# Verkohlter Fuß
	_box(p + Vector3(0, 2.0, 0), Vector3(w * 1.6, 4.0, w * 1.6), Color("2b2420"))

func _tank_trap(p: Vector3) -> void:
	var steel := Color("55585c").lerp(Color("7a4a2e"), _rng.randf_range(0.0, 0.6))
	var len := _rng.randf_range(26.0, 34.0)
	var th := 4.0
	var yaw := _rng.randf() * TAU
	for k in range(3):
		var b := Basis(Vector3.UP, yaw + k * TAU / 3.0) * Basis(Vector3.RIGHT, deg_to_rad(55.0))
		_box(p + Vector3(0, len * 0.32, 0), Vector3(th, len, th), steel.darkened(k * 0.08), b)

func _barrel(p: Vector3, burning: bool) -> void:
	var col: Color = [Color("4f5a3a"), Color("6a3a2a"), Color("4a4e55")][_rng.randi_range(0, 2)]
	if burning:
		col = Color("2e2a27")
	var h := 22.0
	_box(p + Vector3(0, h * 0.5, 0), Vector3(14, h, 14), col)
	_box(p + Vector3(0, h * 0.5, 0), Vector3(15, 3, 15), col.darkened(0.25))
	_box(p + Vector3(0, h + 0.5, 0), Vector3(12, 1, 12), Color("1e1b19") if burning else col.lightened(0.15))
	if burning:
		_fires.append([p + Vector3(0, h + 2.0, 0), 1.0])

func _sandbags(p: Vector3, horiz: bool, n: int) -> void:
	var along := Vector3(1, 0, 0) if horiz else Vector3(0, 0, 1)
	var bag := Vector3(14, 8, 9) if horiz else Vector3(9, 8, 14)
	for row in range(2):
		for k in range(n - row):
			var off := along * ((k - (n - row) * 0.5 + 0.5) * 14.5 + row * 7.0)
			var c := Color("a08a5e").lerp(Color("bba371"), _rng.randf())
			_box(p + off + Vector3(0, 4 + row * 8, 0), bag, c)
	# Patronenhülsen davor
	for k in range(_rng.randi_range(3, 7)):
		var q := p + Vector3(_rng.randf_range(-24, 24), 0.8, _rng.randf_range(-24, 24))
		_box(q, Vector3(2.2, 1.6, 2.2), Color("d9a63c"))

func _flag(p: Vector3) -> void:
	var h := 110.0
	_box(p + Vector3(0, h * 0.5, 0), Vector3(3, h, 3), Color("2e2a28"))
	# zerrissenes Tuch aus Würfeln, flattert leicht schräg
	var cloth := Color("962420")
	for row in range(5):
		var len := 8 - (row % 2) * 2 - (1 if row == 4 else 0)
		for k in range(len):
			var c := cloth.darkened(0.15) if row >= 3 else cloth
			if row == 1 and k >= 1 and k <= 2:
				c = Color("efe0c8")
			_box(p + Vector3(3.0 + k * 4.0, h - 3.0 - row * 4.0 - k * 0.6, 0), Vector3(4, 4, 1.5), c)

func _crater(p: Vector3, r: float) -> void:
	var cells := int(ceil(r / _g))
	for iz in range(-cells, cells + 1):
		for ix in range(-cells, cells + 1):
			var q := Vector3(ix * _g, 0, iz * _g)
			var d := q.length() / r
			if d > 1.05:
				continue
			var pos := Vector3(snappedf(p.x, _g) + q.x, 0.0, snappedf(p.z, _g) + q.z)
			if d < 0.72:
				var c := Color("2f2925").lerp(Color("473b33"), _rng.randf() * 0.6 + d * 0.4)
				_box(pos + Vector3(0, 0.6, 0), Vector3(_g, 1.2, _g), c)
			elif _rng.randf() < 0.8:
				var hh := _rng.randf_range(2.0, 5.0)
				_box(pos + Vector3(0, hh * 0.5, 0), Vector3(_g, hh, _g), Color("6b5440").lerp(Color("7d6650"), _rng.randf()))

func _scorch(p: Vector3, r: float) -> void:
	var cells := int(ceil(r / _g))
	for iz in range(-cells, cells + 1):
		for ix in range(-cells, cells + 1):
			var q := Vector3(ix * _g, 0, iz * _g)
			var d := q.length() / r
			if d > 1.0 or _rng.randf() < d * 0.7:
				continue
			var pos := Vector3(snappedf(p.x, _g) + q.x, 0.4, snappedf(p.z, _g) + q.z)
			_box(pos, Vector3(_g, 0.8, _g), Color(0.17, 0.16, 0.15).lerp(Color(0.33, 0.31, 0.27), d))

## Spielfläche: nur flache Spuren, nichts was nach Deckung aussieht.
func _build_battle_marks(grid: ArenaGrid, kind: String, floor_col: Color) -> void:
	var free: Array[Vector2i] = []
	for y in range(grid.height):
		for x in range(grid.width):
			var c := Vector2i(x, y)
			if grid.blocks.has(c) or grid.terrain.has(c) or grid.holes.has(c) or grid.destructible.has(c) \
					or grid.stege.has(c) or grid.segment_cells.has(c) or grid.ramps.has(c):
				continue
			free.append(c)
	if free.is_empty():
		return
	var area := free.size()
	for i in range(clampi(area / 70, 2, 16)):
		var c: Vector2i = free[_rng.randi_range(0, free.size() - 1)]
		_crater(_cell_pos(c), _t * _rng.randf_range(0.45, 0.75))
	for i in range(clampi(area / 60, 3, 20)):
		var c: Vector2i = free[_rng.randi_range(0, free.size() - 1)]
		_scorch(_cell_pos(c), _t * _rng.randf_range(0.5, 1.1))
	# Hülsen und kleiner Schutt (höchstens 4 px hoch)
	for i in range(clampi(area / 6, 10, 160)):
		var c: Vector2i = free[_rng.randi_range(0, free.size() - 1)]
		var p := _cell_pos(c)
		if _rng.randf() < 0.55:
			_box(p + Vector3(0, 0.8, 0), Vector3(2.2, 1.6, 2.2), Color("d9a63c").darkened(_rng.randf() * 0.25))
		else:
			var s := _rng.randf_range(2.5, 4.5)
			_box(p + Vector3(0, s * 0.5, 0), Vector3(s, s, s), Color("8a8276").lerp(Color("5c554d"), _rng.randf()))

func _flush_parts() -> void:
	if _parts.is_empty():
		return
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.albedo_texture = ArenaTextures.voxel_face()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = _parts.size()
	for i in range(_parts.size()):
		mm.set_instance_transform(i, _parts[i][0])
		mm.set_instance_color(i, _parts[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	_parts.clear()

# ------------------------------------------------------------------ Feuer

func _cube_mesh(size: float) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * size
	return bm

func _particle_mat(unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.roughness = 1.0
	return m

func _build_fires() -> void:
	var level := int(GameSettings.get_graphics_value("effects"))
	var max_lights: int = [0, 2, 4][clampi(level, 0, 2)]
	for i in range(_fires.size()):
		var p: Vector3 = _fires[i][0]
		var fire := CPUParticles3D.new()
		fire.mesh = _cube_mesh(5.0)
		fire.material_override = _particle_mat(true)
		fire.amount = 18
		fire.lifetime = 0.7
		fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		fire.emission_box_extents = Vector3(5, 1, 5)
		fire.direction = Vector3.UP
		fire.spread = 15.0
		fire.gravity = Vector3(0, 30, 0)
		fire.initial_velocity_min = 18.0
		fire.initial_velocity_max = 34.0
		fire.scale_amount_min = 0.6
		fire.scale_amount_max = 1.3
		var fc := Gradient.new()
		fc.set_color(0, Color(1.0, 0.92, 0.5, 1.0))
		fc.set_color(1, Color(0.9, 0.25, 0.05, 0.0))
		fc.add_point(0.45, Color(1.0, 0.55, 0.12, 1.0))
		fire.color_ramp = fc
		fire.position = p
		fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fire)
		var smoke := CPUParticles3D.new()
		smoke.mesh = _cube_mesh(12.0)
		smoke.material_override = _particle_mat(true)
		smoke.amount = 34 if level >= 1 else 14
		smoke.lifetime = 5.5
		smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		smoke.emission_sphere_radius = 4.0
		smoke.direction = Vector3(0.25, 1, -0.1)
		smoke.spread = 12.0
		smoke.gravity = Vector3(9, 6, -3)
		smoke.initial_velocity_min = 22.0
		smoke.initial_velocity_max = 32.0
		smoke.angular_velocity_min = -40.0
		smoke.angular_velocity_max = 40.0
		var sc := Curve.new()
		sc.max_value = 3.0
		sc.add_point(Vector2(0.0, 0.5))
		sc.add_point(Vector2(1.0, 2.6))
		smoke.scale_amount_curve = sc
		var gc := Gradient.new()
		gc.set_color(0, Color(0.16, 0.15, 0.15, 0.9))
		gc.set_color(1, Color(0.42, 0.38, 0.36, 0.0))
		gc.add_point(0.5, Color(0.3, 0.28, 0.27, 0.6))
		smoke.color_ramp = gc
		smoke.position = p + Vector3(0, 6, 0)
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke.preprocess = 5.0
		add_child(smoke)
		if i < max_lights:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.55, 0.22)
			l.light_energy = 2.2
			l.omni_range = _t * 3.2
			l.omni_attenuation = 1.2
			l.shadow_enabled = false
			l.position = p + Vector3(0, 14, 0)
			add_child(l)
			_lights.append(l)
	# Glut, die über der ganzen Karte aufsteigt
	if level >= 1:
		var em := CPUParticles3D.new()
		em.mesh = _cube_mesh(2.2)
		em.material_override = _particle_mat(true)
		em.amount = 40 if level >= 2 else 20
		em.lifetime = 6.0
		em.preprocess = 6.0
		em.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		var cx := ArenaMode.grid.width * _t * 0.5 if ArenaMode.grid != null else 400.0
		var cz := ArenaMode.grid.height * _t * 0.5 if ArenaMode.grid != null else 300.0
		em.emission_box_extents = Vector3(cx, 4, cz)
		em.position = Vector3(cx, 4, cz)
		em.direction = Vector3(0.3, 1, 0)
		em.spread = 30.0
		em.gravity = Vector3(6, 4, 0)
		em.initial_velocity_min = 10.0
		em.initial_velocity_max = 25.0
		var ec := Gradient.new()
		ec.set_color(0, Color(1.0, 0.75, 0.3, 0.0))
		ec.set_color(1, Color(1.0, 0.35, 0.1, 0.0))
		ec.add_point(0.15, Color(1.0, 0.7, 0.25, 1.0))
		ec.add_point(0.8, Color(1.0, 0.4, 0.12, 0.8))
		em.color_ramp = ec
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(em)

func _process(delta: float) -> void:
	if _lights.is_empty():
		return
	_time += delta
	for i in range(_lights.size()):
		var f := 0.85 + 0.1 * sin(_time * 11.0 + i * 1.7) + 0.08 * sin(_time * 23.0 + i * 3.1)
		_lights[i].light_energy = 2.2 * f

# ------------------------------------------------------------------ Einschläge

func _floor_free(x: float, z: float) -> bool:
	if _grid == null:
		return false
	var c := Vector2i(floori(x / _t), floori(z / _t))
	if not _grid.in_bounds(c):
		return false
	return not (_grid.blocks.has(c) or _grid.terrain.has(c) or _grid.holes.has(c) or _grid.destructible.has(c) \
			or _grid.stege.has(c) or _grid.segment_cells.has(c) or _grid.ramps.has(c))

## Krater und Ruß an einer Explosion (aus NetFx, Gruppe "battle_scars").
## Nur auf freiem Boden; nichts davon hat Kollision.
func add_scar(pos: Vector2, radius: float) -> void:
	if _grid == null:
		return
	var r := clampf(radius * 0.75, 12.0, 70.0)
	var g := _g
	var cells := int(ceil(r / g))
	var list: Array = []
	var cx := snappedf(pos.x, g)
	var cz := snappedf(pos.y, g)
	for iz in range(-cells, cells + 1):
		for ix in range(-cells, cells + 1):
			var q := Vector2(ix * g, iz * g)
			var d := q.length() / r
			if d > 1.0:
				continue
			var x := cx + q.x
			var z := cz + q.y
			if not _floor_free(x, z):
				continue
			if d > 0.55 and _rng.randf() < (d - 0.55) * 1.6:
				continue
			var inner := d < 0.4 and r > 20.0
			var col := Color(0.14, 0.13, 0.12) if inner else Color(0.2, 0.18, 0.16).lerp(Color(0.36, 0.32, 0.27), d)
			var h := 1.0 + _rng.randf() * 0.4
			if not inner and d > 0.6 and _rng.randf() < 0.25:
				h = _rng.randf_range(2.0, 3.5)
				col = Color("6b5440")
			list.append([Vector3(x, h * 0.5 + 0.3, z), Vector3(g, h, g), col])
	if list.is_empty():
		return
	if _scar_mat == null:
		_scar_mat = StandardMaterial3D.new()
		_scar_mat.vertex_color_use_as_albedo = true
		_scar_mat.vertex_color_is_srgb = true
		_scar_mat.roughness = 1.0
		_scar_mat.albedo_texture = ArenaTextures.voxel_face()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = list.size()
	for i in range(list.size()):
		mm.set_instance_transform(i, Transform3D(Basis().scaled(list[i][1]), list[i][0]))
		mm.set_instance_color(i, list[i][2])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _scar_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_scars.append(mmi)
	while _scars.size() > MAX_SCARS:
		var old: Node3D = _scars.pop_front()
		if is_instance_valid(old):
			old.queue_free()
