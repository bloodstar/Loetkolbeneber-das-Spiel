extends Node2D

## Würfel-Sprengung für den SceneFader: Das eingefrorene letzte Bild wird in
## Würfel zerlegt und von einem Einschlagpunkt aus auseinandergesprengt. Die
## Würfel glühen kurz auf, verrußen, drehen sich und fallen weg. Am
## Einschlag ein Blitz und eine Rauchwolke. Darunter ist die neue Phase schon
## zu sehen.
##
## Ein Mesh mit einem Quad pro Würfel; bewegt werden die Quads im Vertex-
## Shader (Würfelmitte und Zufallswert stehen in der Vertexfarbe). Kosten:
## ein Draw-Call, ca. 1.000 Quads bei 1600x900. Nur Optik, nur lokal.

const CELL: float = 40.0
const DURATION: float = 0.75
const SHADER_CODE: String = """
shader_type canvas_item;
render_mode unshaded;
uniform float progress = 0.0;
uniform vec2 impact = vec2(800.0, 450.0);
uniform vec2 screen = vec2(1600.0, 900.0);
uniform float cell = 40.0;
uniform float max_dist = 1000.0;
varying vec2 local;
varying float piece_p;
varying float rnd;

float piece_start(vec2 c, float r) {
	return length(c - impact) / max_dist * 0.38 + r * 0.06;
}

void vertex() {
	vec2 c = COLOR.rg * screen;
	rnd = COLOR.b;
	float start = piece_start(c, rnd);
	float p = clamp((progress - start) / 0.5, 0.0, 1.0);
	piece_p = p;
	vec2 rel = VERTEX - c;
	local = rel / cell;
	vec2 dir = c - impact;
	float len = max(length(dir), 1.0);
	dir /= len;
	// Leicht gestreute Flugrichtung, nahe Würfel fliegen schneller.
	float a = (rnd - 0.5) * 0.9;
	dir = vec2(dir.x * cos(a) - dir.y * sin(a), dir.x * sin(a) + dir.y * cos(a));
	float speed = mix(1300.0, 520.0, clamp(len / max_dist, 0.0, 1.0)) * (0.75 + rnd * 0.5);
	float t = p * 0.75;
	vec2 offset = dir * speed * t + vec2(0.0, 1700.0 * t * t);
	float ang = (rnd * 2.0 - 1.0) * 7.0 * t;
	float s = 1.0 - 0.45 * p;
	rel *= s;
	rel = vec2(rel.x * cos(ang) - rel.y * sin(ang), rel.x * sin(ang) + rel.y * cos(ang));
	// Kurz vor dem Abflug: Zittern (Riss läuft durchs Bild). Nur in einem
	// schmalen Ring vor der Druckwelle, sonst entstehen überall Fugen.
	float pre = (1.0 - step(0.001, p)) * step(start - 0.07, progress);
	offset += pre * vec2(sin(rnd * 91.0 + progress * 140.0), cos(rnd * 57.0 + progress * 120.0)) * 1.5;
	VERTEX = c + rel + offset;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float p = piece_p;
	// Würfelkante: Fugen dunkel, Oberkante etwas heller (Voxel-Look).
	vec2 e = abs(local) * 2.0;
	float edge = max(e.x, e.y);
	float grout = smoothstep(0.86, 0.98, edge) * step(0.0001, p);
	float lit = step(local.y, -0.32) * step(0.0001, p) * 0.12;
	vec3 col = base.rgb * (1.0 + lit);
	// Glühen am Anfang, danach Ruß.
	float heat = smoothstep(0.0, 0.12, p) * (1.0 - smoothstep(0.18, 0.6, p));
	vec3 ember = vec3(1.0, 0.45, 0.12);
	col = mix(col, ember, heat * (0.25 + 0.55 * smoothstep(0.5, 1.0, edge)));
	col = mix(col, vec3(0.09, 0.07, 0.06), smoothstep(0.15, 0.9, p) * 0.75);
	col = mix(col, vec3(0.05, 0.04, 0.035), grout * 0.85);
	float alpha = 1.0 - smoothstep(0.62, 1.0, p);
	COLOR = vec4(col, base.a * alpha);
}
"""

static var _shader: Shader = null

var _mesh_instance: MeshInstance2D
var _material: ShaderMaterial
var _impact: Vector2 = Vector2.ZERO
var _size: Vector2 = Vector2.ZERO
var progress: float = 0.0:
	set(value):
		progress = value
		if _material != null:
			_material.set_shader_parameter("progress", value)
		queue_redraw()

func _ready() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = _shader
	_mesh_instance = MeshInstance2D.new()
	_mesh_instance.material = _material
	add_child(_mesh_instance)
	# Blitz und Rauch über den Würfeln.
	z_index = 0

## Baut das Würfelraster für die Bildgröße und setzt die Textur.
func setup(tex: Texture2D, size: Vector2, impact: Vector2) -> void:
	_size = size
	_impact = impact
	_mesh_instance.texture = tex
	_mesh_instance.mesh = _build_mesh(size)
	var corners := [Vector2.ZERO, Vector2(size.x, 0.0), Vector2(0.0, size.y), size]
	var max_d := 1.0
	for c in corners:
		max_d = maxf(max_d, (c as Vector2).distance_to(impact))
	_material.set_shader_parameter("impact", impact)
	_material.set_shader_parameter("screen", size)
	_material.set_shader_parameter("cell", CELL)
	_material.set_shader_parameter("max_dist", max_d)
	progress = 0.0

func _build_mesh(size: Vector2) -> ArrayMesh:
	var cols := int(ceil(size.x / CELL))
	var rows := int(ceil(size.y / CELL))
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	for y in range(rows):
		for x in range(cols):
			var p0 := Vector2(x * CELL, y * CELL)
			var p1 := Vector2(minf((x + 1) * CELL, size.x), minf((y + 1) * CELL, size.y))
			var c := (p0 + p1) * 0.5
			var col := Color(c.x / size.x, c.y / size.y, rng.randf(), 1.0)
			var a := p0
			var b := Vector2(p1.x, p0.y)
			var d := p1
			var e := Vector2(p0.x, p1.y)
			for v in [a, b, d, a, d, e]:
				verts.append(v)
				uvs.append((v as Vector2) / size)
				colors.append(col)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _draw() -> void:
	if progress <= 0.0 or progress >= 1.0:
		return
	# Blitz am Einschlag.
	var flash := 1.0 - clampf(progress / 0.12, 0.0, 1.0)
	if flash > 0.0:
		draw_circle(_impact, 50.0 + 200.0 * (1.0 - flash), Color(1.0, 0.55, 0.18, 0.4 * flash))
		draw_circle(_impact, 20.0 + 60.0 * (1.0 - flash), Color(1.0, 0.85, 0.5, 0.6 * flash))
	# Rauchwolke aus Würfeln, die aufquillt und verblasst.
	var smoke_a := (1.0 - smoothstep(0.35, 1.0, progress)) * smoothstep(0.0, 0.1, progress)
	if smoke_a <= 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in range(26):
		var ang := rng.randf() * TAU
		var dist := (40.0 + rng.randf() * 220.0) * (0.3 + progress)
		var pos := _impact + Vector2(cos(ang), sin(ang) * 0.7) * dist + Vector2(0.0, -90.0 * progress)
		var s := (26.0 + rng.randf() * 34.0) * (0.6 + progress)
		var shade := 0.12 + rng.randf() * 0.1
		var col := Color(shade, shade * 0.95, shade * 0.9, 0.55 * smoke_a)
		draw_rect(Rect2(pos - Vector2(s, s) * 0.5, Vector2(s, s)), col)
		draw_rect(Rect2(pos - Vector2(s, s) * 0.5, Vector2(s, s * 0.28)), Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, col.a))
