class_name LevelDepth
extends Node2D

## Räumliche Tiefe für die Seitenansicht: Jede feste Fläche bekommt Seiten-
## flächen, die perspektivisch nach hinten laufen (Fluchtpunkt = Bildmitte der
## Kamera). Wie ein Guckkasten: Links der Mitte sieht man die rechte Flanke
## der Plattformen, oberhalb die Unterseite. Verschiebt sich die Kamera
## (Folgen, Zoom, Wackeln), verschieben sich die Rückkanten gegen die
## Vorderkanten und das Level wirkt dreidimensional.
##
## Die Vorderseite bleibt exakt, wo sie war (Kollision und Kacheln ändern
## sich nicht). Die Perspektive rechnet ein Shader pro Eckpunkt: UV.x = 0
## liegt vorn, UV.x = 1 hinten.

# Wie weit die Rückseite zur Bildmitte rückt. 0.94 = 6 % näher zur Mitte,
# am Bildrand rund anderthalb Kacheln sichtbare Tiefe.
const FAR_SCALE: float = 0.94
# Hintergrund-Parallaxe: Anteil der Kamerabewegung, den der Hintergrund mitgeht.
const BACKDROP_FOLLOW: float = 0.3
# Tiefenflächen liegen hinter allen Kacheln, aber vor dem Hintergrund (-100).
const Z_DEPTH: int = -60

const SHADER_CODE: String = """
shader_type canvas_item;
render_mode unshaded;
uniform vec2 center = vec2(0.0);
uniform float far_scale = 0.94;
void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vec2 back = center + (world - center) * far_scale;
	float depth = UV.x;
	// UV.y = Winkel der Außennormale der Fläche. Zeigt sie von der Bildmitte
	// weg, liegt die Fläche auf der abgewandten Seite: nicht zeichnen (auf die
	// Vorderkante zusammenfalten). Sonst stünden rechts und links Wände über
	// der Oberseite und die Plattform sähe aus wie eine Wanne.
	if (UV.y < 50.0) {
		vec2 n = mat2(MODEL_MATRIX[0].xy, MODEL_MATRIX[1].xy) * vec2(cos(UV.y), sin(UV.y));
		if (dot(n, center - world) <= 0.0) {
			depth = 0.0;
		}
	}
	world = mix(world, back, depth);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 0.0, 1.0)).xy;
}
void fragment() {
	COLOR = COLOR;
}
"""

## Level-Grafik "voxel": Seitenflächen in Würfel-Reihen (Kantenlänge VOXEL
## entlang der Kante, VOXEL_LAYERS Lagen nach hinten), mit Fugen und leichter
## Helligkeitsschwankung je Würfel. Der Generator setzt das Flag vor dem Bau.
const VOXEL: float = 6.0
const VOXEL_LAYERS: float = 5.0
# Diorama-Blick: Der Fluchtpunkt liegt um diesen Anteil der Bildhöhe über der
# Bildmitte. So schaut man von leicht oben auf das Level und sieht die
# Oberseiten aller Plattformen (wie ein Modell auf dem Tisch).
const VOXEL_LIFT: float = 0.6
const VOXEL_FAR_SCALE: float = 0.93
const VOXEL_SHADER_CODE: String = """
shader_type canvas_item;
render_mode unshaded;
uniform vec2 center = vec2(0.0);
uniform float far_scale = 0.94;
uniform float vox = 6.0;
uniform float layers = 5.0;
uniform float max_depth = 60.0;
uniform float fore = 0.55;
varying vec2 front;
varying float face;
varying float ext;
void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	front = VERTEX;
	face = UV.y;
	// Tiefe wie im Guckkasten, aber gedeckelt: kleine Objekte (Kisten,
	// Fässer) bleiben Würfel statt langer Balken.
	vec2 to_c = center - world;
	float dist = max(length(to_c), 0.001);
	// max_depth <= 0: ohne Deckel, echte Fluchtpunkt-Perspektive (gerade
	// Linien, kein Knick, wo der Deckel greift). Nur Objekte nutzen den Deckel.
	float k = max_depth > 0.0 ? min(1.0 - far_scale, max_depth / dist) : 1.0 - far_scale;
	vec2 back = world + to_c * k;
	// Länge der vollen Tiefe in Pixeln: Lagen so tief wie ein Würfel breit.
	ext = length(back - world);
	float depth = UV.x;
	if (UV.y < 50.0) {
		vec2 n = mat2(MODEL_MATRIX[0].xy, MODEL_MATRIX[1].xy) * vec2(cos(UV.y), sin(UV.y));
		if (dot(n, center - world) <= 0.0) {
			depth = 0.0;
		}
	}
	world = mix(world, back, depth);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 0.0, 1.0)).xy;
}
void fragment() {
	vec4 col = COLOR;
	if (face < 50.0) {
		vec2 n = vec2(cos(face), sin(face));
		float along = abs(n.y) > abs(n.x) ? front.x : front.y;
		float a = along / vox;
		// Verkürzung: schräg nach hinten wirkt eine Lage sonst tiefer als breit.
		float d = UV.x * ext / (vox * fore);
		vec2 cell = vec2(floor(a + 0.001), floor(d));
		vec2 f = vec2(a - floor(a + 0.001), fract(d));
		float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		col.rgb *= 0.93 + 0.14 * h + step(0.93, h) * 0.12;
		// Fugen: zwischen Würfeln entlang der Kante und zwischen den Lagen.
		float ea = min(f.x, 1.0 - f.x) / max(fwidth(a), 0.0001);
		float ed = (1.0 - f.y) / max(fwidth(d), 0.0001);
		float eb = f.y / max(fwidth(d), 0.0001);
		col.rgb *= mix(0.78, 1.0, clamp(ea - 0.4, 0.0, 1.0));
		col.rgb *= mix(0.84, 1.0, clamp(ed - 0.4, 0.0, 1.0));
		col.rgb *= mix(1.12, 1.0, clamp(eb - 0.8, 0.0, 1.0));
	}
	COLOR = col;
}
"""

# Größte Tiefe in Pixeln: Level-Blöcke und einzelne Objekte.
const VOXEL_MAX_DEPTH: float = 0.0 # 0 = ohne Deckel (Level), siehe Shader
const VOXEL_OBJECT_DEPTH: float = 26.0

static var voxel: bool = false
## Größte Kantenlänge der Tiefenflächen (siehe _append_faces).
const SUBDIV: float = 12.0
static var _material: ShaderMaterial = null
static var _voxel_material: ShaderMaterial = null
static var _voxel_object_material: ShaderMaterial = null

## Objekte (Kisten, Fässer, Stacheln, Federn, Portale) stehen nicht an der
## Vorderkante und reichen nicht bis ganz nach hinten, sondern stehen mitten
## auf der Plattform: Vorderseite bei OBJECT_FRONT, Rückseite bei OBJECT_BACK
## (Anteile der Leveltiefe). Kollision bleibt vorne, nur die Optik rückt.
const OBJECT_FRONT: float = 0.3
const OBJECT_BACK: float = 0.7
const PLANE_SHADER_CODE: String = """
shader_type canvas_item;
uniform vec2 center = vec2(0.0);
uniform float k = 0.07;
uniform float plane = 0.3;
void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	world += (center - world) * k * plane;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 0.0, 1.0)).xy;
}
"""
static var _plane_material: ShaderMaterial = null

## Material für Bilder/Zeichnungen eines Objekts: rückt sie auf OBJECT_FRONT.
static func plane_material() -> ShaderMaterial:
	if _plane_material == null:
		var sh := Shader.new()
		sh.code = PLANE_SHADER_CODE
		_plane_material = ShaderMaterial.new()
		_plane_material.shader = sh
		_plane_material.set_shader_parameter("k", 1.0 - (VOXEL_FAR_SCALE if voxel else FAR_SCALE))
		_plane_material.set_shader_parameter("plane", OBJECT_FRONT)
	return _plane_material

## Tiefe eines Objekts in der Mitte der Plattform (siehe OBJECT_FRONT).
static func attach_mid(parent: CanvasItem, points: PackedVector2Array, base: Color, top: Color = Color(0, 0, 0, 0), front: float = OBJECT_FRONT, back: float = OBJECT_BACK) -> MeshInstance2D:
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	_append_faces(verts, colors, uvs, points, base, fog, top, back, front)
	var mi := MeshInstance2D.new()
	mi.name = "Depth"
	mi.mesh = _make_mesh(verts, colors, uvs)
	mi.material = shared_material()
	mi.z_index = Z_DEPTH + 1
	mi.z_as_relative = false
	mi.set_meta("level_depth", true)
	parent.add_child(mi)
	return mi

## Alle Zeichnungen eines Objekts (der Knoten selbst und seine Kinder außer
## den Tiefen-Meshes) auf die Objektebene rücken.
static func to_object_plane(node: CanvasItem) -> void:
	if ArenaMode.active:
		return
	# Eigene Materialien (Shader) bleiben, Tiefen-Meshes auch.
	if not node.has_meta("level_depth") and (node.material == null or node.material == _plane_material):
		node.material = plane_material()
	for child in node.get_children():
		if child is CanvasItem:
			to_object_plane(child)

## Material für einzeln angehängte Objekte (im Voxel-Modus flacher).
static func object_material() -> ShaderMaterial:
	if not voxel:
		return shared_material()
	if _voxel_object_material == null:
		_voxel_object_material = shared_material().duplicate() as ShaderMaterial
		_voxel_object_material.set_shader_parameter("max_depth", VOXEL_OBJECT_DEPTH)
	return _voxel_object_material
static var _avg_cache: Dictionary = {}

var _st_vertices := PackedVector2Array()
var _st_colors := PackedColorArray()
var _st_uvs := PackedVector2Array()
var _mesh_instance: MeshInstance2D
var _backdrop: Node2D = null
var _backdrop_home: Vector2 = Vector2.ZERO
var _map_center: Vector2 = Vector2.ZERO
var _backdrop_limit: Vector2 = Vector2.ZERO
# Zielfarbe der Luftperspektive, je Level aus dem Hintergrund gesetzt. Statisch,
# damit auch einzeln angehängte Objekte (Kisten) dieselbe Farbe nehmen.
static var fog: Color = Color(0.05, 0.07, 0.12)

static func shared_material() -> ShaderMaterial:
	if voxel:
		if _voxel_material == null:
			var vshader := Shader.new()
			vshader.code = VOXEL_SHADER_CODE
			_voxel_material = ShaderMaterial.new()
			_voxel_material.shader = vshader
			_voxel_material.set_shader_parameter("far_scale", VOXEL_FAR_SCALE)
			_voxel_material.set_shader_parameter("vox", VOXEL)
			_voxel_material.set_shader_parameter("layers", VOXEL_LAYERS)
			_voxel_material.set_shader_parameter("max_depth", VOXEL_MAX_DEPTH)
		return _voxel_material
	if _material == null:
		var shader := Shader.new()
		shader.code = SHADER_CODE
		_material = ShaderMaterial.new()
		_material.shader = shader
		_material.set_shader_parameter("far_scale", FAR_SCALE)
	return _material

## Mittlere Farbe einer Kacheltextur (für die Seitenflächen).
## `top_only`: nur das obere Viertel (z. B. die Grasnarbe einer Bodenkachel).
static func average_color(tex: Texture2D, top_only: bool = false) -> Color:
	if tex == null:
		return Color(0.3, 0.3, 0.34)
	var key := "%d|%s" % [tex.get_rid().get_id(), top_only]
	if _avg_cache.has(key):
		return _avg_cache[key]
	var img := tex.get_image()
	var result := Color(0.3, 0.3, 0.34)
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		var sum := Vector3.ZERO
		var weight := 0.0
		var step := maxi(1, int(img.get_width() / 12))
		var rows := maxi(1, int(img.get_height() / 4)) if top_only else img.get_height()
		for y in range(0, rows, step if not top_only else 1):
			for x in range(0, img.get_width(), step):
				var c := img.get_pixel(x, y)
				sum += Vector3(c.r, c.g, c.b) * c.a
				weight += c.a
		if weight > 0.0:
			result = Color(sum.x / weight, sum.y / weight, sum.z / weight)
	_avg_cache[key] = result
	return result

func _init() -> void:
	z_index = Z_DEPTH
	z_as_relative = false

## Hintergrund, der bei Kamerabewegung langsamer mitzieht (wirkt weiter weg).
## `limit` = größter erlaubter Versatz (der Hintergrund hat nur so viel Rand).
func set_backdrop(node: Node2D, map_center: Vector2, limit: Vector2) -> void:
	_backdrop = node
	_backdrop_home = node.position
	_map_center = map_center
	_backdrop_limit = limit

## `top`: Farbe der Oberseite (Alpha 0 = aus `base` abgeleitet).
## `depth`: Anteil der vollen Tiefe (1 = bis ganz nach hinten).
func add_rect(rect: Rect2, base: Color, top: Color = Color(0, 0, 0, 0), depth: float = 1.0) -> void:
	add_polygon(PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y),
	]), base, top, depth)

## Konvexes Polygon (beliebige Umlaufrichtung) in Pixelkoordinaten des Levels.
func add_polygon(points: PackedVector2Array, base: Color, top: Color = Color(0, 0, 0, 0), depth: float = 1.0) -> void:
	_append_faces(_st_vertices, _st_colors, _st_uvs, points, base, fog, top, depth)

static func _append_faces(verts: PackedVector2Array, colors: PackedColorArray, uvs: PackedVector2Array, points: PackedVector2Array, base: Color, fog_color: Color, top: Color = Color(0, 0, 0, 0), depth: float = 1.0, depth0: float = 0.0) -> void:
	var top_col := top if top.a > 0.0 else base.lightened(0.1)
	top_col.a = 1.0
	var n := points.size()
	if n < 3:
		return
	var center := Vector2.ZERO
	for p in points:
		center += p
	center /= float(n)
	# Kanten in kurze Stücke teilen: Die Tiefenrichtung wird je Eckpunkt
	# berechnet und dazwischen nur linear gemischt. Ohne Teilung bekämen lange
	# Plattformen eine andere Musterrichtung als kurze Hügel daneben.
	var sub := PackedVector2Array()
	for i in range(n):
		var pa := points[i]
		var pb := points[(i + 1) % n]
		var k := maxi(1, int(ceil(pa.distance_to(pb) / SUBDIV)))
		for j in range(k):
			sub.append(pa.lerp(pb, float(j) / float(k)))
	points = sub
	n = sub.size()
	# Rückwand zuerst (sonst sähe man zwischen den Flanken durch).
	var back_col := base.darkened(0.45).lerp(fog_color, 0.5)
	for i in range(1, n - 1):
		for p in [points[0], points[i], points[i + 1]]:
			verts.append(p)
			colors.append(back_col)
			uvs.append(Vector2(depth, 100.0))
	for i in range(n):
		var a := points[i]
		var b := points[(i + 1) % n]
		var edge := b - a
		if edge.length_squared() < 0.01:
			continue
		var normal := Vector2(edge.y, -edge.x).normalized()
		if normal.dot((a + b) * 0.5 - center) < 0.0:
			normal = -normal
		# Licht von oben: Oberseiten hell, Unterseiten dunkel, Flanken mittel.
		var shade := base.darkened(0.3)
		var is_top := normal.y < -0.35
		if is_top:
			shade = top_col.darkened(0.08).lerp(base.darkened(0.3), 1.0 + normal.y)
		elif normal.y > 0.35:
			shade = base.darkened(0.3).lerp(base.darkened(0.58), normal.y)
		var far := shade.lerp(fog_color, 0.12) if is_top else shade.darkened(0.12).lerp(fog_color, 0.3)
		for item in [[a, depth0], [b, depth0], [b, depth], [a, depth0], [b, depth], [a, depth]]:
			verts.append(item[0])
			colors.append(shade if item[1] == depth0 else far)
			uvs.append(Vector2(item[1], normal.angle()))

static func _make_mesh(verts: PackedVector2Array, colors: PackedColorArray, uvs: PackedVector2Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Nach dem Levelaufbau: alle gesammelten Flächen zu einem Mesh backen.
func bake() -> void:
	if _st_vertices.is_empty():
		return
	_mesh_instance = MeshInstance2D.new()
	_mesh_instance.mesh = _make_mesh(_st_vertices, _st_colors, _st_uvs)
	_mesh_instance.material = shared_material()
	add_child(_mesh_instance)
	_st_vertices = PackedVector2Array()
	_st_colors = PackedColorArray()
	_st_uvs = PackedVector2Array()

## Tiefe für ein einzelnes, bewegliches oder zerstörbares Objekt (Kiste,
## zerstörbare Kachel): eigener Knoten als Kind, zieht mit, dreht mit,
## verschwindet mit dem Elternknoten. `points` in lokalen Koordinaten.
static func attach(parent: CanvasItem, points: PackedVector2Array, base: Color, top: Color = Color(0, 0, 0, 0), depth: float = 1.0) -> MeshInstance2D:
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	_append_faces(verts, colors, uvs, points, base, fog, top, depth)
	var mi := MeshInstance2D.new()
	mi.name = "Depth"
	mi.mesh = _make_mesh(verts, colors, uvs)
	mi.material = object_material()
	mi.z_index = Z_DEPTH + 1
	mi.z_as_relative = false
	mi.set_meta("level_depth", true)
	parent.add_child(mi)
	return mi

static func attach_box(parent: CanvasItem, size: Vector2, base: Color, offset: Vector2 = Vector2.ZERO, top: Color = Color(0, 0, 0, 0)) -> MeshInstance2D:
	var h := size * 0.5
	return attach(parent, PackedVector2Array([
		offset + Vector2(-h.x, -h.y), offset + Vector2(h.x, -h.y), offset + Vector2(h.x, h.y), offset + Vector2(-h.x, h.y),
	]), base, top)

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var center := cam.get_screen_center_position()
	if _material != null:
		_material.set_shader_parameter("center", center)
	if _plane_material != null:
		var lift_p := get_viewport().get_visible_rect().size.y / maxf(0.01, cam.zoom.y) * VOXEL_LIFT if voxel else 0.0
		_plane_material.set_shader_parameter("center", center - Vector2(0.0, lift_p))
		_plane_material.set_shader_parameter("k", 1.0 - (VOXEL_FAR_SCALE if voxel else FAR_SCALE))
	if _voxel_material != null:
		var lift := get_viewport().get_visible_rect().size.y / maxf(0.01, cam.zoom.y) * VOXEL_LIFT
		_voxel_material.set_shader_parameter("center", center - Vector2(0.0, lift))
		if _voxel_object_material != null:
			_voxel_object_material.set_shader_parameter("center", center - Vector2(0.0, lift))
	if _backdrop != null and is_instance_valid(_backdrop):
		var shift := (center - _map_center) * BACKDROP_FOLLOW
		shift.x = clampf(shift.x, -_backdrop_limit.x, _backdrop_limit.x)
		shift.y = clampf(shift.y, -_backdrop_limit.y, _backdrop_limit.y)
		_backdrop.position = _backdrop_home + shift
