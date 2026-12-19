class_name ArenaView3D
extends Node3D

# 3D-Voxel-Ansicht der Arena. Spiegelt die 2D-Simulation:
#   2D (x, y) + Höhe z  ->  3D (x, z, y)   (Einheit: Pixel, 1 Tile = 36)
# Die 2D-Kamera (DynamicCamera) bleibt führend und ist in y um
# sin(TILT) gestaucht. Die orthografische 3D-Kamera schaut im selben
# Winkel auf denselben Bodenpunkt, dadurch liegen 2D-Effekte (Explosionen,
# Zonen, Powerups, Schadenszahlen, Kugeln) passgenau auf dem 3D-Boden.
# Kugeln bleiben 2D-Leuchtkugeln und werden um ihre Höhe versetzt gezeichnet.

const CAMERA_DISTANCE: float = 3000.0
# Voxel-Schwein etwas größer als die Kollisionsbox, damit es gut lesbar ist.
const PIG_SCALE: float = 1.35
# Sichtbare Dicke der Stege.
const STEG_VIS: float = 14.0

var camera_2d: Camera2D = null
var cam: Camera3D
var _decoy_pigs: Dictionary = {}  # Köder-Instanz-ID -> VoxelBoar
var _pigs: Dictionary = {}        # Player-Instanz-ID -> VoxelBoar
var _crates: Dictionary = {}      # Vector2i -> Node3D
var _druid_walls: Dictionary = {} # DruidWall-Instanz-ID -> MeshInstance3D
var _druid_rubble: Dictionary = {} # DruidWall-Instanz-ID -> Node3D (Geröll + Erdriss)
var _beasts: Dictionary = {}      # HordeEnemy-Instanz-ID -> HordeBeast / VoxelPig (Boss)
var _balls: Dictionary = {}       # RollingBall-Instanz-ID -> MeshInstance3D (Bällebad)
var _shadow_mat: StandardMaterial3D
var _shadow_mesh: PlaneMesh
var _contact_mat: StandardMaterial3D
# Für die Grafikstufen (GameSettings): live umschaltbar.
var _env: Environment = null
var _sun: DirectionalLight3D = null
var _contact_shadows: Array[Node3D] = []
# Feuer-/Plasmaflächen als Voxel-Flammen (siehe arena_fire_voxels.gd).
var _fire_voxels: Node3D = null
var _rng := RandomNumberGenerator.new()
# Level-Grafik "voxel": Deko achsenparallel auf einem Würfelraster.
var _voxel: bool = false
var _voxel_unit: float = 4.0

func setup(map_data: Dictionary, grid: ArenaGrid, cam2d: Camera2D) -> void:
	camera_2d = cam2d
	_rng.seed = 4242
	_voxel = ArenaTextures.voxel_mode()
	_voxel_unit = grid.tile / float(ArenaTextures.VOXELS_PER_TILE * 2)
	_build_environment(map_data)
	_build_floor(map_data, grid)
	_build_blocks(map_data, grid)
	if grid.rocks != null and is_instance_valid(grid.rocks):
		var rv: Node3D = preload("res://scripts/arena/arena_rock_view.gd").new()
		rv.name = "Rocks"
		add_child(rv)
		rv.setup(grid.rocks)
	if ArenaTextures.pixel_mode():
		_build_floor_doodads(map_data, grid)
	if _voxel:
		_build_voxel_caps(map_data, grid)
	_build_abyss(map_data, grid)
	if not grid.open_edge:
		_build_border(map_data, grid)
	# Level-Grafik "voxel": Schlachtfeld-Diorama (Insel, Deko-Ring, Spuren, Feuer).
	if _voxel:
		var dio: Node3D = preload("res://scripts/arena/arena_diorama.gd").new()
		dio.name = "Diorama"
		add_child(dio)
		var fk := _tex_kind(map_data, "floor_tex", "grass")
		dio.build(map_data, grid, ArenaTextures.make_floor_material(fk, _floor_color(map_data), grid.tile), _env, cam2d)
	_fire_voxels = preload("res://scripts/arena/arena_fire_voxels.gd").new()
	add_child(_fire_voxels)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 10.0
	cam.far = CAMERA_DISTANCE * 2.0
	add_child(cam)
	cam.current = true
	_shadow_mesh = PlaneMesh.new()
	_shadow_mesh.size = Vector2(46.0, 46.0)
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_texture = ArenaTextures.get_soft_blob()
	_shadow_mat.albedo_color = Color(0.02, 0.04, 0.1, 0.55)
	_apply_graphics_settings()
	GameSettings.settings_changed.connect(_apply_graphics_settings)

## Grafikstufe: Glühen, Sonnenschatten und Kontaktschatten (statt AO).
func _apply_graphics_settings() -> void:
	if _env != null:
		_env.glow_enabled = GameSettings.glow_enabled()
	if _sun != null:
		var q := GameSettings.shadow_quality()
		_sun.shadow_enabled = q > 0
		_sun.shadow_blur = 1.2 if q >= 2 else 0.0
	var contact := GameSettings.contact_shadows_enabled()
	for node in _contact_shadows:
		if is_instance_valid(node):
			node.visible = contact

func _build_environment(_map_data: Dictionary) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.045, 0.07)
	# Kühles Himmelslicht von überall, warme Sonne von schräg oben: Schatten
	# werden bläulich statt schwarz, beleuchtete Flächen warm.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.75, 0.96)
	env.ambient_light_energy = 0.7
	# Leichtes Glühen nur für helle, leuchtende Teile (Zauberstab, Randlinie).
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 1.12
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.8
	sun.shadow_blur = 1.2
	sun.directional_shadow_max_distance = CAMERA_DISTANCE * 2.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	if ArenaTextures.voxel_mode():
		# Schlachtfeld-Diorama: tiefe, warme Abendsonne, kühler Rauchhimmel.
		sun.light_color = Color(1.0, 0.8, 0.62)
		sun.light_energy = 1.45
		sun.rotation_degrees = Vector3(-40.0, -48.0, 0.0)
		env.ambient_light_color = Color(0.6, 0.64, 0.78)
		env.ambient_light_energy = 0.62
		env.adjustment_saturation = 1.02
		env.adjustment_contrast = 1.12
		# Viele kleine Steinwürfel: mehr Normal-Bias gegen Schattenstreifen.
		sun.shadow_normal_bias = 1.4
		sun.shadow_bias = 0.12
	add_child(sun)
	_sun = sun

func _voxel_multimesh(count: int, size: Vector3, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var box := BoxMesh.new()
	box.size = size
	mm.mesh = box
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	return mmi

## Helligkeits-Tönung um Weiß (die Farbe steckt in der Textur).
func _tint(f: float, amount: float) -> Color:
	var v := clampf(f + _rng.randf_range(-amount, amount), 0.0, 1.0)
	return Color(v, v, v)

func _tex_kind(map_data: Dictionary, key: String, fallback: String) -> String:
	return str(map_data.get(key, fallback))

## Bodenfarbe der Karte; im Schlachtfeld-Diorama (voxel) etwas trockener,
## damit Gras nicht nach Sommerwiese aussieht.
func _floor_color(map_data: Dictionary) -> Color:
	var c: Color = map_data.get("floor", Color(0.4, 0.6, 0.3))
	if _voxel and _tex_kind(map_data, "floor_tex", "grass") == "grass":
		c = c.lerp(Color(0.5, 0.47, 0.3), 0.32)
	return c

func _build_floor(map_data: Dictionary, grid: ArenaGrid) -> void:
	var t := grid.tile
	var floor_col := _floor_color(map_data)
	var mat := ArenaTextures.make_floor_material(_tex_kind(map_data, "floor_tex", "grass"), floor_col, t)
	var mmi := _voxel_multimesh(grid.width * grid.height - grid.holes.size(), Vector3(t, 10.0, t), mat)
	var i := 0
	for y in range(grid.height):
		for x in range(grid.width):
			# Löcher: kein Boden, darunter sieht man den Abgrund-Hintergrund.
			if grid.holes.has(Vector2i(x, y)):
				continue
			var xf := Transform3D(Basis(), Vector3((x + 0.5) * t, -5.0, (y + 0.5) * t))
			mmi.multimesh.set_instance_transform(i, xf)
			# Die Farbvariation macht das Bodenmaterial (weich, ohne Raster).
			mmi.multimesh.set_instance_color(i, Color.WHITE)
			i += 1
	add_child(mmi)

## Level-Grafik "pixel": Natur-Deko auf freien Bodenzellen. Grasbüschel mit
## schräg stehenden Halmen, kleine Blumenbeete in einer Farbe, Kiesel. Gruppiert
## über ein Rauschfeld und gehäuft am Fuß von Mauern, damit es gewachsen wirkt
## statt gestreut. Rein optisch, ohne Kollision, eigener Zufall.
func _build_floor_doodads(map_data: Dictionary, grid: ArenaGrid) -> void:
	var t := grid.tile
	var kind := _tex_kind(map_data, "floor_tex", "grass")
	var floor_col: Color = map_data.get("floor", Color(0.4, 0.6, 0.3))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(map_data.get("name", "")) + kind) + grid.width * 131 + grid.height
	var noise := FastNoiseLite.new()
	noise.seed = int(rng.seed & 0x7fffffff)
	noise.frequency = 0.11
	var parts: Array = [] # [Transform3D, Color]
	var u := t / 9.0
	var density := 1.0 if kind == "grass" else (0.55 if kind == "sand" else 0.3)
	if _voxel:
		density *= 0.45
		floor_col = _floor_color(map_data)
	for y in range(grid.height):
		if parts.size() > 14000:
			break
		for x in range(grid.width):
			var cell := Vector2i(x, y)
			if _cell_occupied(grid, cell):
				continue
			var near := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nc: Vector2i = cell + d
				if grid.blocks.has(nc) or grid.terrain.has(nc) or grid.destructible.has(nc) or grid.segment_cells.has(nc):
					near = true
					break
			var n := noise.get_noise_2d(x, y)
			var chance := (0.04 + maxf(0.0, n) * 0.7 + (0.4 if near else 0.0)) * density
			if rng.randf() > chance:
				continue
			var count := 2 if near and rng.randf() < 0.5 else 1
			for k in range(count):
				var p := Vector3((x + rng.randf_range(0.1, 0.9)) * t, 0.0, (y + rng.randf_range(0.1, 0.9)) * t)
				var r := rng.randf()
				match kind:
					"grass":
						if r < 0.8:
							_doodad_tuft(parts, rng, p, u, floor_col.darkened(0.42), floor_col.darkened(0.12), 6, 9, 1.0)
						elif r < 0.93 and n > 0.0:
							_doodad_flowers(parts, rng, p, u, floor_col.darkened(0.4))
						else:
							_doodad_pebbles(parts, rng, p, u, Color("7a766e"))
					"sand":
						if r < 0.18:
							_doodad_cactus(parts, rng, p, u)
						elif r < 0.65:
							_doodad_tuft(parts, rng, p, u, Color("7d6234"), Color("b39352"), 4, 7, 0.8)
						else:
							_doodad_pebbles(parts, rng, p, u, floor_col.darkened(0.32))
					_:
						if r < 0.6:
							_doodad_tuft(parts, rng, p, u, Color("3a6029"), Color("5e8a3c"), 3, 5, 0.6)
						else:
							_doodad_pebbles(parts, rng, p, u, floor_col.darkened(0.22))
	if parts.is_empty():
		return
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	if _voxel:
		mat.albedo_texture = ArenaTextures.voxel_face()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = parts.size()
	for i in range(parts.size()):
		mm.set_instance_transform(i, parts[i][0])
		mm.set_instance_color(i, parts[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

## Voxel-Stil: kleine Würfel auf den Oberseiten von Mauern und Erhöhungen
## (Moos, Schutt, Grasbüschel), damit die Kanten nicht wie gesägt wirken.
## Rein optisch, ohne Kollision.
func _build_voxel_caps(map_data: Dictionary, grid: ArenaGrid) -> void:
	var t := grid.tile
	var g := t / float(ArenaTextures.VOXELS_PER_TILE)
	var floor_col: Color = map_data.get("floor", Color(0.4, 0.6, 0.3))
	var wall_col: Color = map_data.get("wall", Color(0.6, 0.6, 0.6))
	var green := _tex_kind(map_data, "floor_tex", "grass") == "grass"
	var moss := floor_col.darkened(0.1) if green else wall_col.lightened(0.12)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(map_data.get("name", ""))) ^ 0x70C
	var parts: Array = []
	var tops := {}
	for cell in grid.blocks.keys():
		if grid.destructible.has(cell) or grid.stege.has(cell):
			continue
		# Feste Mauern sind Metallplatten (arena_masonry.gd) mit eigenem Schrott.
		if not grid.terrain.has(cell):
			continue
		var top := 0.0
		for b in grid.blocks[cell]:
			top = maxf(top, (b as Vector2).y)
		tops[cell] = top
	for cell in grid.terrain.keys():
		tops[cell] = maxf(float(tops.get(cell, 0.0)), grid.top_at(cell))
	for raw in tops.keys():
		var cell: Vector2i = raw
		var top: float = tops[cell]
		if top <= 0.0:
			continue
		var count := rng.randi_range(0, 3) if green else rng.randi_range(0, 1)
		for k in range(count):
			var vx := rng.randi_range(0, ArenaTextures.VOXELS_PER_TILE - 1)
			var vz := rng.randi_range(0, ArenaTextures.VOXELS_PER_TILE - 1)
			var h := g * (1.0 if rng.randf() < 0.75 else 2.0)
			var col := moss.lerp(floor_col.lightened(0.15), rng.randf() * 0.5)
			if not green or (not grid.terrain.has(cell) and rng.randf() < 0.35):
				col = wall_col.lightened(rng.randf_range(0.0, 0.1))
			# Schlachtfeld: auf Mauern Ruß und Schutt statt Moos.
			if not grid.terrain.has(cell) and rng.randf() < 0.7:
				col = Color(0.2, 0.19, 0.18).lerp(wall_col.darkened(0.2), rng.randf() * 0.6)
			var pos := Vector3(cell.x * t + (vx + 0.5) * g, top + h * 0.5, cell.y * t + (vz + 0.5) * g)
			parts.append([Transform3D(Basis().scaled(Vector3(g, h, g)), pos), col])
	if parts.is_empty():
		return
	var mat := StandardMaterial3D.new()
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
	mm.instance_count = parts.size()
	for i in range(parts.size()):
		mm.set_instance_transform(i, parts[i][0])
		mm.set_instance_color(i, parts[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)

func _cell_occupied(grid: ArenaGrid, cell: Vector2i) -> bool:
	return grid.holes.has(cell) or grid.blocks.has(cell) or grid.terrain.has(cell) or grid.ramps.has(cell) or grid.stege.has(cell) or grid.destructible.has(cell) or grid.segment_cells.has(cell)

## Quader mit Fußpunkt base, gedreht um rot, Größe size. Im Voxel-Stil
## ohne Drehung und auf ein Würfelraster gerastet (alles achsenparallel).
func _doodad_box(parts: Array, base: Vector3, rot: Basis, size: Vector3, col: Color) -> void:
	if _voxel:
		var g := _voxel_unit
		var top := base + rot * Vector3(0.0, size.y, 0.0)
		var q := Vector3(snappedf(top.x, g), base.y, snappedf(top.z, g))
		var s := Vector3(maxf(g, snappedf(size.x, g)), maxf(g, snappedf(size.y, g)), maxf(g, snappedf(size.z, g)))
		parts.append([Transform3D(Basis().scaled(s), q + Vector3(0.0, s.y * 0.5, 0.0)), col])
		return
	parts.append([Transform3D(rot * Basis().scaled(size), base + rot * Vector3(0.0, size.y * 0.5, 0.0)), col])

## Büschel: Halme fächern vom Fuß aus schräg nach außen.
func _doodad_tuft(parts: Array, rng: RandomNumberGenerator, p: Vector3, u: float, dark: Color, light: Color, nmin: int, nmax: int, size: float) -> void:
	var blades := rng.randi_range(nmin, nmax)
	var yaw0 := rng.randf() * TAU
	for b in range(blades):
		var yaw := yaw0 + TAU * float(b) / float(blades) + rng.randf_range(-0.3, 0.3)
		var tilt := rng.randf_range(0.2, 0.6)
		var h := u * rng.randf_range(3.0, 5.5) * size
		var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
		var off := Vector3(cos(yaw), 0.0, sin(yaw)) * u * 0.3
		_doodad_box(parts, p + off, rot, Vector3(u * 0.55, h, u * 0.45), dark.lerp(light, rng.randf()))

## Kleines Beet: 3-6 Blumen einer Farbe mit Stiel und Blatt.
func _doodad_flowers(parts: Array, rng: RandomNumberGenerator, p: Vector3, u: float, stem: Color) -> void:
	var colors := [Color("ffd84a"), Color("ff8fb8"), Color("b48cff"), Color("ff6b5a"), Color("7fb8ff")]
	var petal: Color = colors[rng.randi() % colors.size()]
	var center := Color("ff9a3a") if petal == colors[0] else Color("ffe27a")
	for i in range(rng.randi_range(3, 6)):
		var q := p + Vector3(rng.randf_range(-3.0, 3.0) * u, 0.0, rng.randf_range(-3.0, 3.0) * u)
		var h := u * rng.randf_range(2.2, 3.4)
		var lean := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(0.0, 0.25))
		_doodad_box(parts, q, lean, Vector3(u * 0.3, h, u * 0.3), stem)
		_doodad_box(parts, q, lean * Basis(Vector3.FORWARD, 0.9), Vector3(u * 0.3, u * 1.4, u * 0.7), stem.lightened(0.15))
		var top := q + lean * Vector3(0.0, h, 0.0)
		var yaw := Basis(Vector3.UP, rng.randf() * TAU)
		_doodad_box(parts, top, yaw, Vector3(u * 1.5, u * 0.45, u * 0.6), petal)
		_doodad_box(parts, top, yaw * Basis(Vector3.UP, PI * 0.5), Vector3(u * 1.5, u * 0.45, u * 0.6), petal.darkened(0.08))
		_doodad_box(parts, top + Vector3(0.0, u * 0.2, 0.0), yaw, Vector3(u * 0.5, u * 0.35, u * 0.5), center)

## 1-3 flache Kiesel.
func _doodad_pebbles(parts: Array, rng: RandomNumberGenerator, p: Vector3, u: float, col: Color) -> void:
	for i in range(rng.randi_range(1, 3)):
		var q := p + Vector3(rng.randf_range(-1.5, 1.5) * u, 0.0, rng.randf_range(-1.5, 1.5) * u)
		var s := rng.randf_range(1.0, 2.0)
		var rot := Basis(Vector3.UP, rng.randf() * TAU)
		_doodad_box(parts, q, rot, Vector3(u * 1.4 * s, u * 0.6 * s, u * 1.0 * s), col.lightened(rng.randf_range(-0.08, 0.12)))

## Kleiner Kaktus mit ein bis zwei Armen.
func _doodad_cactus(parts: Array, rng: RandomNumberGenerator, p: Vector3, u: float) -> void:
	var green := Color("3b7a36")
	var h := u * rng.randf_range(4.5, 7.0)
	var rot := Basis(Vector3.UP, rng.randf() * TAU)
	_doodad_box(parts, p, rot, Vector3(u * 1.4, h, u * 1.4), green)
	for side in ([-1.0, 1.0] if rng.randf() < 0.5 else [1.0]):
		var ay := h * rng.randf_range(0.35, 0.6)
		_doodad_box(parts, p + rot * Vector3(side * u * 1.1, ay - u * 0.4, 0.0), rot, Vector3(u * 1.0, u * 0.8, u * 0.9), green)
		_doodad_box(parts, p + rot * Vector3(side * u * 1.5, ay, 0.0), rot, Vector3(u * 0.9, u * 2.2, u * 0.9), green.lightened(0.12))

func _build_blocks(map_data: Dictionary, grid: ArenaGrid) -> void:
	var t := grid.tile
	var wall_col: Color = map_data.get("wall", Color(0.6, 0.6, 0.6))
	var cover_col: Color = wall_col.lerp(Color(0.55, 0.45, 0.32), 0.35)
	var wall_mat := ArenaTextures.make_material(_tex_kind(map_data, "wall_tex", "brick"), wall_col, t)
	var cover_mat := ArenaTextures.make_material("rock", cover_col, t)
	var walls: Array = []
	var covers: Array = []
	for cell in grid.blocks.keys():
		if grid.destructible.has(cell) or grid.terrain.has(cell) or grid.stege.has(cell):
			continue
		for b in grid.blocks[cell]:
			var span: Vector2 = b
			var levels := int(round((span.y - span.x) / ArenaMode.BAND_H))
			for k in range(levels):
				var f := 1.0 if k == levels - 1 else 0.9 - 0.05 * float(levels - 1 - k)
				var entry := [Vector3((cell.x + 0.5) * t, span.x + (k + 0.5) * ArenaMode.BAND_H, (cell.y + 0.5) * t), f]
				if span.y <= ArenaMode.BAND_H:
					covers.append(entry)
				else:
					walls.append(entry)
	# Level-Grafik "voxel": Mauern, Deckung und Kisten aus einzelnen Steinen.
	var masonry: Node3D = null
	if _voxel:
		masonry = preload("res://scripts/arena/arena_masonry.gd").new()
		masonry.name = "Masonry"
		add_child(masonry)
		_crates = masonry.build(map_data, grid)
	for pair in [[walls, wall_mat], [covers, cover_mat]]:
		if masonry != null:
			break
		var list: Array = pair[0]
		if list.is_empty():
			continue
		var mmi := _voxel_multimesh(list.size(), Vector3(t, ArenaMode.BAND_H, t), pair[1])
		for i in range(list.size()):
			mmi.multimesh.set_instance_transform(i, Transform3D(Basis(), list[i][0]))
			mmi.multimesh.set_instance_color(i, _tint(list[i][1], 0.04))
		add_child(mmi)
	_build_contact_shadows(grid, walls + covers)
	if masonry == null:
		_build_segments(grid, wall_mat)
	else:
		_segment_skirts(grid)
	_build_terrain(map_data, grid)
	_build_stege(grid)
	_build_ramps(map_data, grid)
	# Zerstörbare Kisten einzeln, damit sie beim Bruch verschwinden können.
	var crate_mat := ArenaTextures.make_material("wood", Color(0.7, 0.47, 0.25), t)
	for cell in grid.destructible.keys():
		if masonry != null:
			_add_crate_skirt(_crates[cell], t)
			continue
		var crate := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(t - 2.0, ArenaMode.BAND_H - 2.0, t - 2.0)
		crate.mesh = bm
		crate.material_override = crate_mat
		crate.position = Vector3((cell.x + 0.5) * t, ArenaMode.BAND_H * 0.5, (cell.y + 0.5) * t)
		add_child(crate)
		_crates[cell] = crate
		var skirt := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(t * 2.0, t * 2.0)
		skirt.mesh = pm
		skirt.material_override = _contact_material()
		skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		skirt.position = Vector3(0.0, -ArenaMode.BAND_H * 0.5 + 0.5, 0.0)
		crate.add_child(skirt)
		_contact_shadows.append(skirt)

func _add_crate_skirt(crate: Node3D, t: float) -> void:
	var skirt := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(t * 2.0, t * 2.0)
	skirt.mesh = pm
	skirt.material_override = _contact_material()
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skirt.position = Vector3(0.0, 0.5, 0.0)
	crate.add_child(skirt)
	_contact_shadows.append(skirt)

## Nur die Kontaktschatten schräger Mauern (Voxel-Stil baut die Steine selbst).
func _segment_skirts(grid: ArenaGrid) -> void:
	for seg in grid.segments:
		if float(seg["bottom"]) >= 1.0:
			continue
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var thick: float = seg["thick"]
		var skirt := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(a.distance_to(b) + thick * 3.0, thick * 3.0)
		skirt.mesh = pm
		skirt.material_override = _contact_material()
		skirt.position = Vector3((a.x + b.x) * 0.5, 0.5, (a.y + b.y) * 0.5)
		skirt.rotation.y = -(b - a).angle()
		add_child(skirt)

## Kontaktschatten: weicher dunkler Saum am Fuß jedes Blocks. Erdet die
## Würfel auf dem Boden (ersetzt Ambient Occlusion, die der mobile Renderer
## nicht hat).
func _contact_material() -> StandardMaterial3D:
	if _contact_mat == null:
		_contact_mat = StandardMaterial3D.new()
		_contact_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_contact_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_contact_mat.albedo_texture = ArenaTextures.get_soft_square()
		_contact_mat.albedo_color = Color(0.02, 0.04, 0.1, 0.3)
	return _contact_mat

func _build_contact_shadows(grid: ArenaGrid, entries: Array) -> void:
	var t := grid.tile
	var cells := {}
	for e in entries:
		var pos: Vector3 = e[0]
		if pos.y < ArenaMode.BAND_H:
			cells[Vector2(pos.x, pos.z)] = true
	for cell in grid.terrain.keys():
		cells[Vector2((cell.x + 0.5) * t, (cell.y + 0.5) * t)] = true
	if cells.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var pm := PlaneMesh.new()
	pm.size = Vector2(t * 2.0, t * 2.0)
	mm.mesh = pm
	mm.instance_count = cells.size()
	var i := 0
	for c in cells.keys():
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(c.x, 0.5, c.y)))
		i += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _contact_material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_contact_shadows.append(mmi)

func _floor_material(map_data: Dictionary, grid: ArenaGrid) -> Material:
	var floor_col: Color = map_data.get("floor", Color(0.4, 0.6, 0.3))
	return ArenaTextures.make_material(_tex_kind(map_data, "floor_tex", "grass"), floor_col, grid.tile)

func _cliff_material(map_data: Dictionary, grid: ArenaGrid) -> Material:
	var wall_col: Color = map_data.get("wall", Color(0.6, 0.6, 0.6))
	var cliff_col: Color = map_data.get("cliff", wall_col.lerp(Color(0.45, 0.36, 0.28), 0.4))
	return ArenaTextures.make_material("rock", cliff_col, grid.tile)

## Erhöhungen: Felswand je Höhenschicht, oben eine dünne Platte mit
## Bodentextur (Grasnarbe), damit man die Fläche als begehbar erkennt.
func _build_terrain(map_data: Dictionary, grid: ArenaGrid) -> void:
	if grid.terrain.is_empty():
		return
	var t := grid.tile
	var sides: Array = []
	var tops: Array = []
	for cell in grid.terrain.keys():
		var top := grid.top_at(cell)
		var levels := int(round(top / ArenaMode.BAND_H))
		for k in range(levels):
			var f := 0.82 + 0.12 * float(k) / maxf(1.0, float(levels - 1))
			sides.append([Vector3((cell.x + 0.5) * t, (k + 0.5) * ArenaMode.BAND_H, (cell.y + 0.5) * t), f])
		# Randkacheln etwas dunkler: Die Kante der Erhöhung bleibt lesbar.
		var rim := false
		for dn in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = cell + dn
			if grid.in_bounds(nb) and not (grid.terrain.has(nb) and grid.top_at(nb) >= top):
				rim = true
		tops.append([Vector3((cell.x + 0.5) * t, top - 2.5, (cell.y + 0.5) * t), 0.8 if rim else 1.0])
	var side_mmi := _voxel_multimesh(sides.size(), Vector3(t, ArenaMode.BAND_H, t), _cliff_material(map_data, grid))
	for i in range(sides.size()):
		side_mmi.multimesh.set_instance_transform(i, Transform3D(Basis(), sides[i][0]))
		side_mmi.multimesh.set_instance_color(i, _tint(sides[i][1], 0.04))
	add_child(side_mmi)
	# Oberseite etwas heller und wärmer als der Boden, damit die Erhöhung
	# auch von oben klar vom Boden absticht.
	var floor_col: Color = map_data.get("floor", Color(0.4, 0.6, 0.3))
	var top_col: Color = map_data.get("top", floor_col.lerp(Color(0.9, 0.85, 0.5), 0.15))
	var top_mat := ArenaTextures.make_material(_tex_kind(map_data, "top_tex", _tex_kind(map_data, "floor_tex", "grass")), top_col, t)
	var top_mmi := _voxel_multimesh(tops.size(), Vector3(t, 6.0, t), top_mat)
	for i in range(tops.size()):
		top_mmi.multimesh.set_instance_transform(i, Transform3D(Basis(), tops[i][0]))
		top_mmi.multimesh.set_instance_color(i, _tint(tops[i][1], 0.04))
	add_child(top_mmi)

## Stege: Holzplanken in Steghöhe, darunter Luft (Pfosten an den Ecken
## wären Hindernisse, daher schweben die Stege zwischen ihren Auflagern).
func _build_stege(grid: ArenaGrid) -> void:
	if grid.stege.is_empty():
		return
	var t := grid.tile
	var mat := ArenaTextures.make_material("planks", Color(0.62, 0.43, 0.26), t)
	var list: Array = []
	# Sichtbar nur die oberen STEG_VIS px (Bohlen), die Kollision belegt das
	# ganze Band darunter, damit man darunter nicht hochspringen kann.
	for cell in grid.stege.keys():
		for b in grid.blocks.get(cell, []):
			var span: Vector2 = b
			list.append(Vector3((cell.x + 0.5) * t, span.y - STEG_VIS * 0.5, (cell.y + 0.5) * t))
	var mmi := _voxel_multimesh(list.size(), Vector3(t, STEG_VIS, t), mat)
	for i in range(list.size()):
		mmi.multimesh.set_instance_transform(i, Transform3D(Basis(), list[i]))
		mmi.multimesh.set_instance_color(i, _tint(0.95, 0.05))
	add_child(mmi)

## Rampen: je Zelle ein Keil. Die schräge Oberseite trägt die Bodentextur,
## die Seiten die Felswand.
func _build_ramps(map_data: Dictionary, grid: ArenaGrid) -> void:
	if grid.ramps.is_empty():
		return
	var t := grid.tile
	var top_st := SurfaceTool.new()
	top_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side_st := SurfaceTool.new()
	side_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell in grid.ramps.keys():
		var r: Dictionary = grid.ramps[cell]
		var d: Vector2i = r["dir"]
		var s0 := float(r["s0"])
		# Höhen an drei Stellen der Zelle (Anfang, Mitte, Ende in Steigrichtung),
		# weil die Rampe eine halbe Kachel vor dem Ende flach wird.
		var hs: Array[float] = [ArenaGrid.ramp_height(r, s0), ArenaGrid.ramp_height(r, s0 + 0.5), ArenaGrid.ramp_height(r, s0 + 1.0)]
		var o := Vector3(cell.x * t, 0.0, cell.y * t)
		for k in range(2):
			var a := float(k) * 0.5
			var b := a + 0.5
			var ha: float = hs[k]
			var hb: float = hs[k + 1]
			# Vier Ecken des Streifens [a, b] in Steigrichtung, über die volle Breite.
			var p := _ramp_quad(o, t, d, a, b)
			var q0: Vector3 = p[0] + Vector3(0, ha, 0)
			var q1: Vector3 = p[1] + Vector3(0, ha, 0)
			var q2: Vector3 = p[2] + Vector3(0, hb, 0)
			var q3: Vector3 = p[3] + Vector3(0, hb, 0)
			_tri2(top_st, q0, q1, q2, q3)
			# Seiten links und rechts (Trapez bis zum Boden).
			_tri2(side_st, p[0], q0, q3, p[3])
			_tri2(side_st, p[1], p[2], q2, q1)
		# Stirnseite am unteren Ende (falls die Rampe nicht am Boden beginnt).
		if s0 == 0.0 and hs[0] > 0.5:
			var p0 := _ramp_quad(o, t, d, 0.0, 0.0)
			_tri2(side_st, p0[0], p0[1], p0[1] + Vector3(0, hs[0], 0), p0[0] + Vector3(0, hs[0], 0))
	for pair in [[top_st, _floor_material(map_data, grid)], [side_st, _cliff_material(map_data, grid)]]:
		var st: SurfaceTool = pair[0]
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = pair[1]
		var mat: StandardMaterial3D = (pair[1] as StandardMaterial3D)
		mat.vertex_color_use_as_albedo = false
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		add_child(mi)

## Ecken eines Streifens einer Rampenzelle: von a bis b (0..1) in
## Steigrichtung d. Reihenfolge: links-a, rechts-a, rechts-b, links-b.
func _ramp_quad(o: Vector3, t: float, d: Vector2i, a: float, b: float) -> Array:
	var fwd := Vector3(d.x, 0, d.y)
	var side := Vector3(-d.y, 0, d.x)
	var center := o + Vector3(t * 0.5, 0, t * 0.5)
	var base := center - fwd * t * 0.5
	var l := -side * t * 0.5
	var rr := side * t * 0.5
	return [base + l + fwd * t * a, base + rr + fwd * t * a, base + rr + fwd * t * b, base + l + fwd * t * b]

func _tri2(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)

## Schräge Wände: je Höhenschicht ein gedrehter Quader.
func _build_segments(grid: ArenaGrid, wall_mat: Material) -> void:
	for seg in grid.segments:
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var thick: float = seg["thick"]
		var bottom: float = seg["bottom"]
		var top: float = seg["top"]
		var levels := maxi(1, int(round((top - bottom) / ArenaMode.BAND_H)))
		var length := a.distance_to(b) + thick
		var mid := (a + b) * 0.5
		var angle := (b - a).angle()
		if bottom < 1.0:
			var skirt := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(length + thick * 2.0, thick * 3.0)
			skirt.mesh = pm
			skirt.material_override = _contact_material()
			skirt.position = Vector3(mid.x, 0.5, mid.y)
			skirt.rotation.y = -angle
			add_child(skirt)
		for k in range(levels):
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(length, ArenaMode.BAND_H, thick)
			mi.mesh = bm
			var mat := wall_mat.duplicate() as StandardMaterial3D
			var f := 1.0 if k == levels - 1 else 0.9 - 0.05 * float(levels - 1 - k)
			mat.vertex_color_use_as_albedo = false
			mat.albedo_color = Color(f, f, f)
			mi.material_override = mat
			mi.position = Vector3(mid.x, bottom + (k + 0.5) * ArenaMode.BAND_H, mid.y)
			mi.rotation.y = -angle
			add_child(mi)

## Löcher und offener Rand: Felskante unter jeder Randkachel (die Insel
## hat sichtbar Tiefe), eine schmale Steinkante oben als Lochkachel und der
## Parallax-Hintergrund (Lava, Wolken, Weltraum) hinter dem 3D-Bild.
# Felskante unter Randkacheln: am Inselrand und an großen Löchern tiefer,
# an kleinen Löchern flach, damit man den Abgrund darunter noch sieht.
const ABYSS_CLIFF_DEEP: Array = [30.0, 30.0, 30.0]
const ABYSS_CLIFF_SHALLOW: Array = [18.0, 18.0]
const ABYSS_SMALL_HOLE: int = 40
func _build_abyss(map_data: Dictionary, grid: ArenaGrid) -> void:
	var kind := ArenaMaps.abyss_kind(map_data)
	if kind.is_empty():
		return
	var t := grid.tile
	# Unterseite: von oben hell nach unten dunkel, über Lava glühend warm.
	var deep := Color(1.0, 0.42, 0.12) if kind == "lava" else (Color(0.8, 0.86, 1.0) if kind == "clouds" else Color(0.12, 0.12, 0.22))
	var cliffs: Array = []
	var lips: Array = []
	var dirs := [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
	var big := _big_holes(grid)
	for y in range(grid.height):
		for x in range(grid.width):
			var cell := Vector2i(x, y)
			if grid.holes.has(cell):
				continue
			var rim := false
			var deep_rim := false
			for d in dirs:
				if not grid.is_hole(cell + d):
					continue
				rim = true
				if not grid.in_bounds(cell + d) or big.has(cell + d):
					deep_rim = true
				# Steinkante oben an der Lochseite (die "Lochkachel").
				var dv := Vector2(d)
				var c := (Vector2(cell) + Vector2(0.5, 0.5) + dv * 0.42) * t
				var size := Vector3(t, 3.0, 5.0) if d.y != 0 else Vector3(5.0, 3.0, t)
				lips.append([Vector3(c.x, 1.5, c.y), size])
			if not rim:
				continue
			var layers: Array = ABYSS_CLIFF_DEEP if deep_rim else ABYSS_CLIFF_SHALLOW
			var y0 := -10.0
			for k in range(layers.size()):
				var lh: float = layers[k]
				var f := float(k + 1) / float(layers.size())
				var col := Color(0.88, 0.88, 0.88).lerp(deep, f * 0.6)
				if kind != "lava":
					col = col.darkened(f * 0.4)
				cliffs.append([Vector3((x + 0.5) * t, y0 - lh * 0.5, (y + 0.5) * t), Vector3(t, lh, t), col])
				y0 -= lh
	var cliff_mat := _cliff_material(map_data, grid)
	if not cliffs.is_empty():
		var mmi := _voxel_multimesh(cliffs.size(), Vector3.ONE, cliff_mat)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in range(cliffs.size()):
			var c: Color = cliffs[i][2]
			mmi_set_box(mmi, i, cliffs[i][0], cliffs[i][1], c * _tint(1.0, 0.05))
		add_child(mmi)
	if not lips.is_empty():
		var lip_mmi := _voxel_multimesh(lips.size(), Vector3.ONE, cliff_mat)
		for i in range(lips.size()):
			mmi_set_box(lip_mmi, i, lips[i][0], lips[i][1], Color(1.15, 1.12, 1.08))
		add_child(lip_mmi)
	var bg: CanvasLayer = preload("res://scripts/arena/arena_abyss_bg.gd").new()
	bg.name = "AbyssBackground"
	add_child(bg)
	bg.setup(kind, camera_2d)
	if _env != null:
		_env.background_mode = Environment.BG_CANVAS
		_env.background_canvas_max_layer = bg.layer
		if kind == "lava":
			_env.ambient_light_color = Color(0.95, 0.72, 0.62)
		elif kind == "clouds":
			_env.ambient_light_color = Color(0.78, 0.84, 1.0)
			_env.ambient_light_energy = 0.8

## Lochzellen, die zu einem großen Loch gehören (am Kartenrand oder mehr als
## ABYSS_SMALL_HOLE Zellen). Kleine Löcher bekommen nur eine flache Kante.
func _big_holes(grid: ArenaGrid) -> Dictionary:
	var big := {}
	var seen := {}
	for start in grid.holes.keys():
		if seen.has(start):
			continue
		var comp: Array[Vector2i] = [start]
		seen[start] = true
		var edge := false
		var head := 0
		while head < comp.size():
			var c: Vector2i = comp[head]
			head += 1
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if not grid.in_bounds(n):
					edge = true
					continue
				if grid.holes.has(n) and not seen.has(n):
					seen[n] = true
					comp.append(n)
		if (edge and grid.open_edge) or comp.size() > ABYSS_SMALL_HOLE:
			for c in comp:
				big[c] = true
	return big

func mmi_set_box(mmi: MultiMeshInstance3D, i: int, pos: Vector3, size: Vector3, col: Color) -> void:
	mmi.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(size), pos))
	mmi.multimesh.set_instance_color(i, col)

func _build_border(map_data: Dictionary, grid: ArenaGrid) -> void:
	# Randmauer als Rahmen. Im Süden (zur Kamera hin) flach, damit sie
	# niemanden verdeckt.
	var t := grid.tile
	var wall_col: Color = (map_data.get("wall", Color(0.6, 0.6, 0.6)) as Color).darkened(0.3)
	var accent: Color = map_data.get("accent", Color(1, 0.5, 0.2))
	var mat := ArenaTextures.make_material(_tex_kind(map_data, "wall_tex", "brick"), wall_col, t)
	var masonry := get_node_or_null("Masonry")
	if masonry != null:
		masonry.build_border(grid, wall_col)
	var cubes: Array = []
	for x in range(-1, grid.width + 1):
		cubes.append([Vector3((x + 0.5) * t, ArenaMode.BAND_H * 0.5, -0.5 * t), 1.0])
		cubes.append([Vector3((x + 0.5) * t, ArenaMode.BAND_H * 1.5, -0.5 * t), 1.1])
	for y in range(0, grid.height):
		for x in [-1, grid.width]:
			cubes.append([Vector3((x + 0.5) * t, ArenaMode.BAND_H * 0.5, (y + 0.5) * t), 1.0])
			cubes.append([Vector3((x + 0.5) * t, ArenaMode.BAND_H * 1.5, (y + 0.5) * t), 1.1])
	if masonry != null:
		cubes.clear()
	var mmi := _voxel_multimesh(maxi(cubes.size(), 0), Vector3(t, ArenaMode.BAND_H, t), mat)
	for i in range(cubes.size()):
		mmi.multimesh.set_instance_transform(i, Transform3D(Basis(), cubes[i][0]))
		mmi.multimesh.set_instance_color(i, _tint(cubes[i][1], 0.04))
	add_child(mmi)
	# Südkante flach (verdeckt nichts)
	var south := _voxel_multimesh(0 if masonry != null else grid.width + 2, Vector3(t, 10.0, t), mat)
	for x in range(-1, grid.width + 1):
		if masonry != null:
			break
		south.multimesh.set_instance_transform(x + 1, Transform3D(Basis(), Vector3((x + 0.5) * t, 5.0, (grid.height + 0.5) * t)))
		south.multimesh.set_instance_color(x + 1, _tint(1.0, 0.04))
	add_child(south)
	# Leuchtende Kante innen als Markierung der Kartengrenze.
	var mw := grid.width * t
	var mh := grid.height * t
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = accent
	glow.emission_enabled = true
	glow.emission = accent
	glow.emission_energy_multiplier = 1.4
	for seg in [
		[Vector3(mw * 0.5, 1.5, 0), Vector3(mw, 3, 4)],
		[Vector3(mw * 0.5, 1.5, mh), Vector3(mw, 3, 4)],
		[Vector3(0, 1.5, mh * 0.5), Vector3(4, 3, mh)],
		[Vector3(mw, 1.5, mh * 0.5), Vector3(4, 3, mh)],
	]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = seg[1]
		mi.mesh = bm
		mi.material_override = glow
		mi.position = seg[0]
		add_child(mi)

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _process(delta: float) -> void:
	_sync_camera()
	_sync_players(delta)
	_sync_decoys(delta)
	_sync_crates()
	_sync_druid_walls()
	_sync_horde(delta)
	_sync_balls(delta)
	if _fire_voxels != null:
		_fire_voxels.sync()

# Rollende Kugeln (Challenge Bällebad) als 3D-Kugeln mit Bodenschatten. Die
# Drehung folgt der Rollbewegung (Achse quer zur Bewegungsrichtung).
func _sync_balls(delta: float) -> void:
	if _balls.is_empty() and get_tree().get_first_node_in_group("rolling_ball") == null:
		return
	var seen := {}
	for node in get_tree().get_nodes_in_group("rolling_ball"):
		var b := node as RollingBall
		if b == null or not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
		var id := b.get_instance_id()
		seen[id] = true
		var r := RollingBall.radius_for(b.ball_size)
		var mi: MeshInstance3D = _balls.get(id, null)
		if mi == null:
			mi = MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = r
			sm.height = r * 2.0
			sm.radial_segments = 18
			sm.rings = 10
			mi.mesh = sm
			var mat_def: Dictionary = RollingBall.MATERIALS.get(b.ball_material, RollingBall.MATERIALS["wood"])
			var mat := StandardMaterial3D.new()
			mat.albedo_color = mat_def["color"]
			# Gummibälle bunt wie im Bällebad.
			if b.ball_material == "rubber":
				var pit: Array[Color] = [Color(0.93, 0.3, 0.38), Color(0.3, 0.6, 0.95), Color(0.98, 0.82, 0.25),
					Color(0.4, 0.85, 0.45), Color(0.75, 0.45, 0.95), Color(1.0, 0.55, 0.2)]
				mat.albedo_color = pit[b.net_id % pit.size()]
			mat.roughness = 0.35 if b.ball_material == "rubber" else (0.25 if b.ball_material == "iron" else 0.8)
			mat.metallic = 0.7 if b.ball_material == "iron" else 0.0
			mi.material_override = mat
			# Streifen, damit man das Rollen sieht.
			var band := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = r * 0.96
			tm.outer_radius = r * 1.04
			band.mesh = tm
			var band_mat := StandardMaterial3D.new()
			band_mat.albedo_color = mat_def["light"]
			band.material_override = band_mat
			band.rotation.x = PI * 0.5
			mi.add_child(band)
			var sh := MeshInstance3D.new()
			sh.mesh = _shadow_mesh
			sh.material_override = _shadow_mat
			sh.scale = Vector3.ONE * (r * 2.2 / 46.0)
			add_child(sh)
			mi.set_meta("shadow", sh)
			add_child(mi)
			_balls[id] = mi
		var pos := Vector3(b.global_position.x, r, b.global_position.y)
		var v := Vector3(b.linear_velocity.x, 0.0, b.linear_velocity.y)
		if v.length() > 1.0:
			var axis := Vector3.UP.cross(v.normalized())
			mi.rotate(axis.normalized(), v.length() * delta / maxf(1.0, r))
		mi.position = pos
		(mi.get_meta("shadow") as Node3D).position = Vector3(pos.x, 0.6, pos.z)
	for id in _balls.keys():
		if not seen.has(id):
			var old: MeshInstance3D = _balls[id]
			(old.get_meta("shadow") as Node3D).queue_free()
			old.queue_free()
			_balls.erase(id)

# Wände des Druiden als Rindenblock mit Moosdecke.
func _sync_druid_walls() -> void:
	var seen := {}
	for node in get_tree().get_nodes_in_group("druid_wall"):
		var w := node as DruidWall
		if w == null or not is_instance_valid(w) or w.is_queued_for_deletion():
			continue
		var wid := w.get_instance_id()
		seen[wid] = true
		var n := w.seg_hp.size()
		var holder: Node3D = _druid_walls.get(wid, null)
		if holder == null or holder.get_child_count() != n:
			if holder != null:
				holder.queue_free()
			# Je Segment ein Block mit Moos-Deckel; zerstörte Segmente verschwinden.
			holder = Node3D.new()
			var mat := StandardMaterial3D.new()
			mat.roughness = 0.95
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var moss_mat := StandardMaterial3D.new()
			moss_mat.roughness = 1.0
			moss_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			for k in range(n):
				var mi := MeshInstance3D.new()
				mi.mesh = BoxMesh.new()
				mi.material_override = mat
				var moss := MeshInstance3D.new()
				moss.name = "Moss"
				moss.mesh = BoxMesh.new()
				moss.material_override = moss_mat
				mi.add_child(moss)
				holder.add_child(mi)
			add_child(holder)
			_druid_walls[wid] = holder
		var h := DruidWall.ARENA_HEIGHT
		var sl := w.segment_len()
		holder.position = Vector3(w.global_position.x, w.base_z, w.global_position.y)
		holder.rotation = Vector3(0.0, -w.rotation, 0.0)
		var col := w.base_color()
		col.a = w.visual_alpha()
		var moss_col := Color(0.36, 0.7, 0.26)
		if w.element_color.a > 0.0:
			moss_col = moss_col.lerp(Color(w.element_color.r, w.element_color.g, w.element_color.b), 0.5)
		elif w.heal_per_sec > 0.0:
			moss_col = Color(0.5, 0.95, 0.55)
		moss_col.a = col.a
		var mm: StandardMaterial3D = null
		if n > 0:
			mm = holder.get_child(0).get_node("Moss").material_override as StandardMaterial3D
		if mm != null:
			# Elementarwand: Moos glüht in der Elementfarbe.
			mm.emission_enabled = not w.element_kinds.is_empty()
			if mm.emission_enabled:
				mm.emission = Color(w.element_color.r, w.element_color.g, w.element_color.b)
				mm.emission_energy_multiplier = 0.25 + 0.15 * sin(Time.get_ticks_msec() * 0.006)
		_sync_druid_rubble(w, wid)
		var age := w.age()
		for k in range(n):
			var mi := holder.get_child(k) as MeshInstance3D
			mi.visible = w.segment_alive(k)
			var f := w.segment_fraction(k)
			# Aufbrechen: Alle Segmente stoßen fast gleichzeitig aus dem Boden
			# (leicht versetzt, schießen kurz über die volle Höhe hinaus und
			# setzen sich), dazu ein kurzes Rütteln.
			var cx := -w.length * 0.5 + (float(k) + 0.5) * sl
			var delay := (absf(cx - w.grow_origin) / maxf(1.0, w.length)) * 0.08 + float((k * 7) % 3) * 0.02
			var u := clampf((age - delay) / DruidWall.GROW_TIME, 0.0, 1.0)
			var rise := _ease_out_back(u) if u < 1.0 else 1.0
			var seg_h := maxf(1.0, h * rise * (0.75 + 0.25 * f) * (1.0 + 0.06 * float((k * 5) % 3) * (1.0 - u)))
			(mi.mesh as BoxMesh).size = Vector3(sl - 1.5, seg_h, w.thickness * (0.85 + 0.15 * f))
			var shake := 1.6 * (1.0 - u) * sin(age * 70.0 + float(k)) if u < 1.0 else 0.0
			mi.position = Vector3(cx + shake, seg_h * 0.5, 0.0)
			(mi.material_override as StandardMaterial3D).albedo_color = col
			var moss_node := mi.get_node("Moss") as MeshInstance3D
			(moss_node.mesh as BoxMesh).size = Vector3(sl + 1.0, 6.0, w.thickness + 2.0)
			moss_node.position = Vector3(0.0, seg_h * 0.5, 0.0)
			(moss_node.material_override as StandardMaterial3D).albedo_color = moss_col
	for wid in _druid_walls.keys():
		if not seen.has(wid):
			(_druid_walls[wid] as Node).queue_free()
			_druid_walls.erase(wid)
	for wid in _druid_rubble.keys():
		if not seen.has(wid):
			(_druid_rubble[wid] as Node).queue_free()
			_druid_rubble.erase(wid)

static func _ease_out_back(t: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)

const DRUID_RUBBLE_GRAVITY: float = 900.0
const DRUID_RUBBLE_COLORS: Array[Color] = [
	Color(0.36, 0.26, 0.17), Color(0.45, 0.34, 0.22), Color(0.4, 0.38, 0.35), Color(0.3, 0.22, 0.15),
]

## Aufgebrochener Boden unter dem Wurzelwall: ein dunkler Erdriss und Brocken,
## die beim Erscheinen seitlich herausfliegen und neben der Wand liegen
## bleiben. Die Flugbahn hängt nur vom Alter der Wand ab (kein eigener
## Zustand), Host und Clients sehen dasselbe.
func _sync_druid_rubble(w: DruidWall, wid: int) -> void:
	var node: Node3D = _druid_rubble.get(wid, null)
	if node == null:
		node = Node3D.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = int(w.length * 31.0) + int(absf(w.rotation) * 977.0) + int(w.global_position.x) * 13
		var mat_cache := {}
		# Erdriss: flache, dunkle Platte unter der Wand.
		var rift := MeshInstance3D.new()
		var rift_mesh := BoxMesh.new()
		rift_mesh.size = Vector3(w.length + 12.0, 1.5, w.thickness + 14.0)
		rift.mesh = rift_mesh
		var rift_mat := StandardMaterial3D.new()
		rift_mat.albedo_color = Color(0.17, 0.12, 0.08)
		rift_mat.roughness = 1.0
		rift.material_override = rift_mat
		rift.position = Vector3(0.0, 0.6, 0.0)
		rift.name = "Rift"
		node.add_child(rift)
		var count := 8 + int(w.length / 10.0)
		for i in range(count):
			var chunk := MeshInstance3D.new()
			var box := BoxMesh.new()
			var sz := rng.randf_range(3.5, 8.5)
			box.size = Vector3(sz, sz * rng.randf_range(0.6, 1.0), sz * rng.randf_range(0.7, 1.1))
			chunk.mesh = box
			var ci := rng.randi() % DRUID_RUBBLE_COLORS.size()
			if not mat_cache.has(ci):
				var m := StandardMaterial3D.new()
				m.albedo_color = DRUID_RUBBLE_COLORS[ci]
				m.roughness = 1.0
				mat_cache[ci] = m
			chunk.material_override = mat_cache[ci]
			var side := -1.0 if i % 2 == 0 else 1.0
			chunk.set_meta("p0", Vector3(rng.randf_range(-0.5, 0.5) * w.length, sz * 0.4, side * w.thickness * 0.4))
			chunk.set_meta("v", Vector3(rng.randf_range(-30.0, 30.0), rng.randf_range(160.0, 300.0), side * rng.randf_range(45.0, 120.0)))
			chunk.set_meta("spin", Vector3(rng.randf_range(-9.0, 9.0), rng.randf_range(-9.0, 9.0), rng.randf_range(-9.0, 9.0)))
			chunk.set_meta("rest", sz * 0.4)
			node.add_child(chunk)
		add_child(node)
		_druid_rubble[wid] = node
	node.position = Vector3(w.global_position.x, w.base_z, w.global_position.y)
	node.rotation = Vector3(0.0, -w.rotation, 0.0)
	var age := w.age()
	var alpha := w.visual_alpha()
	for c in node.get_children():
		if c.name == "Rift":
			(c as MeshInstance3D).scale = Vector3(1.0, 1.0, clampf(age / 0.15, 0.05, 1.0))
			continue
		var p0: Vector3 = c.get_meta("p0")
		var v: Vector3 = c.get_meta("v")
		var rest: float = c.get_meta("rest")
		# Flug bis zur Landung, dann liegen bleiben.
		var t_land := (v.y + sqrt(v.y * v.y + 2.0 * DRUID_RUBBLE_GRAVITY * maxf(0.0, p0.y - rest))) / DRUID_RUBBLE_GRAVITY
		var t := minf(age, t_land)
		var pos := p0 + v * t + Vector3(0.0, -0.5 * DRUID_RUBBLE_GRAVITY * t * t, 0.0)
		pos.y = maxf(pos.y, rest)
		(c as Node3D).position = pos
		(c as Node3D).rotation = (c.get_meta("spin") as Vector3) * t
		# Zerfällt die Wand, versinkt das Geröll mit.
		(c as Node3D).scale = Vector3.ONE * clampf(alpha * 1.2, 0.05, 1.0)

func _sync_camera() -> void:
	if cam == null or camera_2d == null or not is_instance_valid(camera_2d):
		return
	var center := camera_2d.get_screen_center_position()
	var zoom_x := maxf(0.01, camera_2d.zoom.x)
	var vis_h := get_viewport().get_visible_rect().size.y
	cam.size = vis_h / zoom_x
	var tilt := deg_to_rad(ArenaMode.TILT_DEG)
	var target := Vector3(center.x, 0.0, center.y)
	var back := Vector3(0.0, sin(tilt), cos(tilt))
	cam.global_position = target + back * CAMERA_DISTANCE
	cam.look_at(target, Vector3.UP)

func _sync_players(delta: float) -> void:
	var seen := {}
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Player
		if p == null or not is_instance_valid(p):
			continue
		var pid := p.get_instance_id()
		seen[pid] = true
		var pig: VoxelBoar = _pigs.get(pid, null)
		if pig == null:
			pig = VoxelBoar.new()
			pig.xray = true
			add_child(pig)
			var shadow := MeshInstance3D.new()
			shadow.name = "Shadow"
			shadow.mesh = _shadow_mesh
			shadow.material_override = _shadow_mat
			add_child(shadow)
			pig.set_meta("shadow", shadow)
			_pigs[pid] = pig
		pig.sync_with_player(p, delta)
		var z: float = p.arena_z
		var pos := p.global_position
		pig.visible = p.visible and not p.is_dead
		var size_scale: float = p.scale.x / Player.BASE_CHARACTER_SCALE if Player.BASE_CHARACTER_SCALE > 0.0 else 1.0
		pig.scale = Vector3.ONE * clampf(size_scale, 0.3, 3.0) * PIG_SCALE
		pig.global_position = Vector3(pos.x, z, pos.y)
		var aim := p.aim_direction
		if aim.length_squared() > 0.001:
			pig.rotation.y = -atan2(aim.y, aim.x)
		pig.animate(delta, p.velocity.length() > 30.0, not p.arena_grounded, p.modulate.a, p.velocity, pig.rotation.y, p.arena_vz)
		var shadow_node := pig.get_meta("shadow") as MeshInstance3D
		if shadow_node:
			shadow_node.visible = pig.visible and not (ArenaMode.grid != null and ArenaMode.grid.hole_at(pos) \
					and ArenaMode.grid.support_height(pos, maxf(z, 0.0), Vector2(8, 8), 0.5) <= 0.0)
			var ground := 0.0
			if ArenaMode.grid:
				ground = ArenaMode.grid.support_height(pos, z, Vector2(8, 8), 0.5)
			shadow_node.global_position = Vector3(pos.x, ground + 0.8, pos.y)
			# Je höher die Figur über dem Boden, desto kleiner und blasser.
			var lift := clampf((z - ground) / 120.0, 0.0, 1.0)
			shadow_node.scale = Vector3.ONE * pig.scale.x / PIG_SCALE * lerpf(1.0, 0.6, lift)
		pig.set_own_outline(p.own_marker_color())
	for pid in _pigs.keys():
		if not seen.has(pid):
			var pig: VoxelBoar = _pigs[pid]
			var sh = pig.get_meta("shadow")
			if sh is Node:
				(sh as Node).queue_free()
			pig.queue_free()
			_pigs.erase(pid)

# Phantoms Köder: gleiches Voxel-Schwein wie sein Besitzer, damit er in der
# Arena nicht vom echten Eber zu unterscheiden ist.
func _sync_decoys(delta: float) -> void:
	var seen := {}
	for node in get_tree().get_nodes_in_group("phantom_decoy"):
		var d := node as PhantomDecoy
		if d == null or not is_instance_valid(d) or not d.is_active():
			continue
		var did := d.get_instance_id()
		seen[did] = true
		var pig: VoxelBoar = _decoy_pigs.get(did, null)
		if pig == null:
			# Gleiches Voxel-Modell wie der Besitzer (Baukasten-Teile, Klassenhut).
			pig = VoxelBoar.new()
			add_child(pig)
			pig.build(VoxelBoar.spec_for_player(d.owner_index, Global.get_team_color(d.team_id),
				Global.get_player_hero_id(d.owner_index)))
			_decoy_pigs[did] = pig
		var size_scale: float = d.scale.x / Player.BASE_CHARACTER_SCALE if Player.BASE_CHARACTER_SCALE > 0.0 else 1.0
		pig.scale = Vector3.ONE * clampf(size_scale, 0.3, 3.0) * PIG_SCALE
		pig.global_position = Vector3(d.global_position.x, d.arena_z, d.global_position.y)
		var aim: Vector2 = d.aim_direction
		if aim.length_squared() > 0.001:
			pig.rotation.y = -atan2(aim.y, aim.x)
		pig.animate(delta, d.velocity.length() > 30.0, false, 1.0, d.velocity, pig.rotation.y, 0.0)
	for did in _decoy_pigs.keys():
		if not seen.has(did):
			(_decoy_pigs[did] as VoxelBoar).queue_free()
			_decoy_pigs.erase(did)

func _sync_crates() -> void:
	var lg := get_parent().get_node_or_null("ProceduralLevel") as LevelGenerator
	if lg == null or ArenaMode.grid == null:
		return
	for cell in _crates.keys():
		var tile_id: int = ArenaMode.grid.destructible.get(cell, -1)
		var tile := lg.get_special_tile(tile_id) as SpecialTile
		var broken := tile == null or not is_instance_valid(tile) or tile.is_broken
		var crate: Node3D = _crates[cell]
		if broken and crate.visible:
			crate.visible = false
			ArenaMode.grid.clear_cell(cell)

## Sichtbarer Bodenausschnitt (2D-Koordinaten) mit großzügigem Rand. Die
## Kamera ist gekippt, deshalb zeigt sie in y mehr Boden als in x.
func _horde_view_rect() -> Rect2:
	if camera_2d == null or not is_instance_valid(camera_2d):
		return Rect2(-1e7, -1e7, 2e7, 2e7)
	var vis := get_viewport().get_visible_rect().size / maxf(0.01, camera_2d.zoom.x)
	var tilt := deg_to_rad(ArenaMode.TILT_DEG)
	var ground_h := vis.y / maxf(0.3, sin(tilt))
	var half := Vector2(vis.x * 0.5 + 220.0, ground_h * 0.5 + 260.0)
	var c := camera_2d.get_screen_center_position()
	return Rect2(c - half, half * 2.0)

# Horden-Modus: Gegner als Voxel-Tiere, Bosse als riesiges Helden-Schwein.
func _sync_horde(delta: float) -> void:
	if _beasts.is_empty() and not HordeDirector.is_active():
		return
	var seen := {}
	# Nur Gegner im Bild (plus Rand) zeigen und animieren: Neue Gegner
	# erscheinen außerhalb des Bildes, das spart viel CPU und GPU.
	var view := _horde_view_rect()
	for node in get_tree().get_nodes_in_group(HordeEnemy.GROUP):
		var e := node as HordeEnemy
		if e == null or not is_instance_valid(e) or e.is_dead or e.is_queued_for_deletion():
			continue
		var eid := e.get_instance_id()
		seen[eid] = true
		var model: Node3D = _beasts.get(eid, null)
		if not view.has_point(e.global_position) and not e.is_boss:
			if model != null and model.visible:
				model.visible = false
				var sh_off := model.get_meta("shadow") as MeshInstance3D
				if sh_off:
					sh_off.visible = false
			continue
		if model != null and not model.visible:
			model.visible = true
			var sh_on := model.get_meta("shadow") as MeshInstance3D
			if sh_on:
				sh_on.visible = true
		if model == null:
			if e.is_boss:
				var pig := VoxelPig.new()
				add_child(pig)
				pig.build(Color(0.62, 0.42, 0.46), Color(0.3, 0.08, 0.1), Color(1.0, 0.25, 0.2), 1.0, e.hero_id, Color(1.0, 0.3, 0.3))
				model = pig
			else:
				var beast := HordeBeast.new()
				add_child(beast)
				beast.build(e.kind)
				model = beast
			var shadow := MeshInstance3D.new()
			shadow.mesh = _shadow_mesh
			shadow.material_override = _shadow_mat
			add_child(shadow)
			model.set_meta("shadow", shadow)
			_beasts[eid] = model
		var pos := e.global_position
		model.global_position = Vector3(pos.x, e.arena_z, pos.y)
		var aim := e.aim_direction
		if e.velocity.length_squared() > 400.0 and not e.is_boss and e.ai != "ranged" and e.ai != "throw":
			aim = e.velocity.normalized()
		if aim.length_squared() > 0.001:
			model.rotation.y = lerp_angle(model.rotation.y, -atan2(aim.y, aim.x), minf(1.0, delta * 12.0))
		var frozen := e.freeze_timer > 0.0
		if model is VoxelPig:
			var pig2 := model as VoxelPig
			pig2.scale = Vector3.ONE * e.size * PIG_SCALE
			pig2.animate(delta, e.velocity.length() > 30.0, false, 1.0, e.velocity, pig2.rotation.y, 0.0)
			if e.hit_flash > 0.0:
				pig2.flash()
			if e.anim_action > 0.0:
				pig2.recoil(1.0)
		else:
			var beast2 := model as HordeBeast
			beast2.scale = Vector3.ONE * e.size * PIG_SCALE
			beast2.animate(delta, e.velocity.length(), e.anim_action, e.hit_flash > 0.0, frozen, e.riese)
		var sh := model.get_meta("shadow") as MeshInstance3D
		if sh:
			sh.global_position = Vector3(pos.x, 0.8, pos.y)
			var lift := clampf(e.arena_z / 120.0, 0.0, 1.0)
			sh.scale = Vector3.ONE * (e.radius / 16.0) * lerpf(1.0, 0.55, lift)
	for eid in _beasts.keys():
		if not seen.has(eid):
			var m: Node3D = _beasts[eid]
			var sh2 = m.get_meta("shadow")
			if sh2 is Node:
				(sh2 as Node).queue_free()
			m.queue_free()
			_beasts.erase(eid)
