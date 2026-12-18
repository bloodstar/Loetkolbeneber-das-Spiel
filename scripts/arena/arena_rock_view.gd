extends Node3D
## 3D-Darstellung der zerstörbaren Arena-Felsen (arena_rocks.gd): je
## Voxelsäule ein Quader, Gesteinsschichten und Körnung kommen aus einem
## Shader in Weltkoordinaten (Schichten laufen so über den ganzen Fels).
## Chunks werden nach Kratern neu gebaut, Trümmer fliegen als Würfel.
## (Kein class_name, preload in ArenaView3D.)

const SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec3 s0 : source_color;
uniform vec3 s1 : source_color;
uniform vec3 s2 : source_color;
uniform vec3 s3 : source_color;
uniform vec3 top_col : source_color;
uniform float vox = 9.0;
uniform float layer = 9.0;
varying vec3 wpos;
varying vec3 wnrm;
varying vec3 tint;
float h21(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	tint = COLOR.rgb;
}
void fragment() {
	float band = floor(wpos.y / layer + 0.001);
	float k = h21(vec2(band, 3.7));
	vec3 side = k < 0.25 ? s0 : (k < 0.5 ? s1 : (k < 0.75 ? s2 : s3));
	vec3 col;
	if (wnrm.y > 0.5) {
		vec2 g = floor(wpos.xz / (vox * 0.5));
		col = top_col * (0.9 + 0.18 * h21(g));
		vec2 f = fract(wpos.xz / vox);
		float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		col *= edge < 0.07 ? 0.86 : 1.0;
	} else {
		float u = abs(wnrm.x) > 0.5 ? wpos.z : wpos.x;
		vec2 g = floor(vec2(u, wpos.y) / (vox * 0.5));
		col = side * (0.88 + 0.18 * h21(g + band * 7.0));
		float fy = fract(wpos.y / layer + 0.001);
		col *= fy < 0.1 ? 0.8 : 1.0;
		// Fuß dunkler (Erdung, ersetzt Umgebungsverdeckung).
		col *= mix(0.72, 1.0, clamp(wpos.y / 20.0, 0.0, 1.0));
	}
	ALBEDO = col * tint * 0.9;
	ROUGHNESS = 1.0;
}
"""

var rocks: Node = null
var _mat: ShaderMaterial = null
var _chunks: Dictionary = {}   # Vector2i -> MultiMeshInstance3D
var _debris_mesh: BoxMesh = null
var _debris_mat: StandardMaterial3D = null

func setup(rock_node: Node) -> void:
	rocks = rock_node
	var m: Dictionary = rocks.MATERIALS[rocks.material_id]
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	var strata: Array = m["strata"]
	for i in range(4):
		var c: Color = strata[i % strata.size()]
		_mat.set_shader_parameter("s%d" % i, c)
	var tc: Color = m["top"]
	_mat.set_shader_parameter("top_col", tc)
	_mat.set_shader_parameter("vox", rocks.v)
	_mat.set_shader_parameter("layer", ArenaMode.BAND_H / 4.0)
	_debris_mesh = BoxMesh.new()
	_debris_mesh.size = Vector3.ONE * rocks.v * 0.45
	_debris_mat = StandardMaterial3D.new()
	_debris_mat.vertex_color_use_as_albedo = true
	_debris_mat.roughness = 1.0
	var ncx: int = (rocks.vw + rocks.CHUNK - 1) / rocks.CHUNK
	var ncy: int = (rocks.vh + rocks.CHUNK - 1) / rocks.CHUNK
	for cy in range(ncy):
		for cx in range(ncx):
			_build_chunk(Vector2i(cx, cy))
	rocks.chunks_changed.connect(_on_chunks_changed)
	rocks.debris.connect(_on_debris)

func _on_chunks_changed(list: Array) -> void:
	for c in list:
		_build_chunk(c)

func _build_chunk(chunk: Vector2i) -> void:
	if _chunks.has(chunk) and is_instance_valid(_chunks[chunk]):
		_chunks[chunk].queue_free()
	_chunks.erase(chunk)
	var n: int = rocks.CHUNK
	var v: float = rocks.v
	var items: Array = []
	for y in range(chunk.y * n, mini(chunk.y * n + n, rocks.vh)):
		for x in range(chunk.x * n, mini(chunk.x * n + n, rocks.vw)):
			var l: int = rocks.level_at(x, y)
			if l == 0:
				continue
			# Säulen, die rundum gleich hoch eingeschlossen sind, sieht man
			# nur von oben: trotzdem nötig für die Oberseite.
			var hgt := float(l) * ArenaMode.BAND_H
			var tone := 0.93 + 0.1 * _h(x * 31 + y * 17)
			items.append([Vector3((x + 0.5) * v, hgt * 0.5, (y + 0.5) * v), Vector3(v, hgt, v), Color(tone, tone, tone)])
	if items.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = items.size()
	for i in range(items.size()):
		mm.set_instance_transform(i, Transform3D(Basis().scaled(items[i][1]), items[i][0]))
		mm.set_instance_color(i, items[i][2])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat
	add_child(mmi)
	_chunks[chunk] = mmi

func _h(n: int) -> float:
	return float(((n * 2654435761) >> 7) & 1023) / 1023.0

## Trümmer: Würfel fliegen aus dem Krater und fallen, dazu eine Staubwolke.
func _on_debris(center: Vector2, z: float, count: int, color: Color) -> void:
	var p := CPUParticles3D.new()
	p.mesh = _debris_mesh
	p.material_override = _debris_mat
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(4, count)
	p.lifetime = 1.1
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = rocks.v * 1.2
	p.direction = Vector3(0, 1, 0)
	p.spread = 70.0
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 150.0
	p.gravity = Vector3(0, -520.0, 0)
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.color = color
	var grad := Gradient.new()
	grad.set_color(0, color.lightened(0.08))
	grad.set_color(1, color.darkened(0.25))
	p.color_ramp = grad
	p.position = Vector3(center.x, z, center.y)
	add_child(p)
	p.emitting = true
	var dust := CPUParticles3D.new()
	var dm := QuadMesh.new()
	dm.size = Vector2(14, 14)
	dust.mesh = dm
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dmat.vertex_color_use_as_albedo = true
	dmat.albedo_texture = ArenaTextures.get_soft_blob()
	dust.material_override = dmat
	dust.one_shot = true
	dust.explosiveness = 0.9
	dust.amount = 8
	dust.lifetime = 0.9
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = rocks.v
	dust.direction = Vector3(0, 1, 0)
	dust.spread = 80.0
	dust.initial_velocity_min = 15.0
	dust.initial_velocity_max = 40.0
	dust.gravity = Vector3.ZERO
	dust.scale_amount_min = 1.0
	dust.scale_amount_max = 2.2
	var m: Dictionary = rocks.MATERIALS[rocks.material_id]
	var dc: Color = m["dust"]
	var dg := Gradient.new()
	dg.set_color(0, Color(dc.r, dc.g, dc.b, 0.55))
	dg.set_color(1, Color(dc.r, dc.g, dc.b, 0.0))
	dust.color_ramp = dg
	dust.position = Vector3(center.x, z, center.y)
	add_child(dust)
	dust.emitting = true
	get_tree().create_timer(1.6).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free()
		if is_instance_valid(dust):
			dust.queue_free()
	)
