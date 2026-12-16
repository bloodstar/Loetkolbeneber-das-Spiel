extends CanvasLayer

# Hintergrund unter Löchern und um Karten mit offenem Rand (ArenaMaps
# "abyss"): Lavasee, Wolkenmeer oder Weltraum. Liegt als Canvas-Ebene hinter
# dem 3D-Bild (Environment BG_CANVAS) und füllt den ganzen Bildschirm. Die
# Ebenen des Shaders verschieben sich langsamer als die Kamera (Parallax),
# dadurch wirkt der Abgrund tief unter der Arena.

const LAYER: int = -100

const COMMON: String = """
shader_type canvas_item;
uniform vec2 cam = vec2(0.0);
uniform float zoom = 1.0;
uniform float squash = 0.707;
uniform vec2 screen_size = vec2(1600.0, 900.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
// Weltkoordinate einer Ebene mit Parallax-Faktor f (1 = wie der Boden).
// Tiefere Ebenen (kleines f) erscheinen außerdem kleiner.
vec2 layer(vec2 p, float f) {
	vec2 s = (p - screen_size * 0.5) / (zoom * mix(0.6, 1.0, f));
	return s + vec2(cam.x, cam.y * squash) * f;
}
// Punktfeld (Sterne, Glut): pro Zelle höchstens ein Punkt.
float specks(vec2 q, float cell, float density, float size) {
	vec2 g = q / cell;
	vec2 i = floor(g);
	vec2 fr = fract(g);
	float h = hash(i);
	if (h > density) {
		return 0.0;
	}
	vec2 c = vec2(hash(i + 3.1), hash(i + 7.7)) * 0.8 + 0.1;
	float d = length((fr - c) * cell);
	return smoothstep(size, 0.0, d) * (0.7 + 0.3 * sin(TIME * 2.0 + h * 50.0));
}
"""

const SPACE: String = """
void fragment() {
	vec2 p = UV * screen_size;
	vec3 col = mix(vec3(0.02, 0.015, 0.06), vec3(0.05, 0.03, 0.11), UV.y);
	vec2 q0 = layer(p, 0.06);
	float neb = fbm(q0 * 0.0022);
	float neb2 = fbm(q0 * 0.0035 + vec2(5.2, 1.3));
	col += vec3(0.38, 0.12, 0.52) * smoothstep(0.45, 0.85, neb) * 0.65;
	col += vec3(0.06, 0.26, 0.55) * smoothstep(0.5, 0.9, neb2) * 0.55;
	col += vec3(0.65, 0.7, 1.0) * specks(layer(p, 0.1), 16.0, 0.3, 1.1) * 0.55;
	col += vec3(0.85, 0.9, 1.0) * specks(layer(p, 0.25), 30.0, 0.22, 1.5);
	col += vec3(1.0, 0.95, 0.85) * specks(layer(p, 0.5), 64.0, 0.16, 2.3);
	// Ferner Planet mit Ring, sehr langsam (fast fest am Himmel).
	vec2 pl = layer(p, 0.03) - vec2(420.0, -260.0);
	float r = length(pl);
	float planet = smoothstep(95.0, 92.0, r);
	vec3 pcol = mix(vec3(0.85, 0.45, 0.3), vec3(0.35, 0.15, 0.25), clamp((pl.x + pl.y) / 180.0 + 0.5, 0.0, 1.0));
	pcol *= 0.8 + 0.2 * fbm(pl * 0.03);
	col = mix(col, pcol, planet);
	vec2 rr = vec2(pl.x, pl.y * 3.2);
	float ring = smoothstep(6.0, 0.0, abs(length(rr) - 150.0)) * (pl.y > 0.0 || r > 95.0 ? 1.0 : 0.0);
	col = mix(col, vec3(0.9, 0.75, 0.6), ring * 0.55);
	COLOR = vec4(col, 1.0);
}
"""

const CLOUDS: String = """
void fragment() {
	vec2 p = UV * screen_size;
	vec3 col = mix(vec3(0.42, 0.62, 0.92), vec3(0.72, 0.83, 0.97), UV.y);
	// Drei Wolkenschichten, die tiefste zuerst. Jede treibt leicht im Wind.
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float f = 0.12 + 0.2 * fi;
		vec2 q = layer(p, f) + vec2(TIME * (6.0 + 6.0 * fi), 0.0);
		float sc = 0.0045 - 0.001 * fi;
		float c = fbm(q * sc + vec2(fi * 13.1, fi * 7.3));
		float a = smoothstep(0.48, 0.66, c);
		// Oberseite heller (Licht von oben), Unterseite bläulich.
		float lit = fbm((q + vec2(0.0, -18.0)) * sc + vec2(fi * 13.1, fi * 7.3));
		vec3 cc = mix(vec3(0.68, 0.76, 0.9), vec3(1.0, 1.0, 0.98), smoothstep(0.45, 0.7, lit));
		cc = mix(cc, vec3(0.86, 0.9, 0.98), 0.35 * (1.0 - fi / 2.0));
		col = mix(col, cc, a * (0.75 + 0.1 * fi));
	}
	COLOR = vec4(col, 1.0);
}
"""

const LAVA: String = """
void fragment() {
	vec2 p = UV * screen_size;
	// Ferner Lavasee: fließende Adern, dunkle Krustenschollen.
	vec2 q = layer(p, 0.14);
	vec2 flow = vec2(TIME * 4.0, TIME * 2.5);
	float n = fbm(q * 0.006 + flow * 0.006);
	float ridge = 1.0 - abs(2.0 * fbm(q * 0.009 - flow * 0.004 + vec2(n)) - 1.0);
	float heat = pow(ridge, 3.0);
	vec3 col = mix(vec3(0.2, 0.025, 0.0), vec3(0.95, 0.32, 0.03), heat);
	col += vec3(0.05, 0.22, 0.1) * pow(ridge, 12.0);
	float crust = smoothstep(0.52, 0.66, fbm(q * 0.012 + vec2(3.3, 8.1)));
	col *= mix(1.0, 0.25, crust * (1.0 - heat));
	// Etwas gedämpft, damit die Arena davor gut lesbar bleibt.
	col *= 0.72;
	// Pulsierendes Glühen.
	col *= 0.9 + 0.12 * sin(TIME * 1.3 + n * 6.0);
	// Rauchschwaden in mittlerer Tiefe.
	vec2 q2 = layer(p, 0.35) + vec2(0.0, -TIME * 10.0);
	float smoke = smoothstep(0.55, 0.8, fbm(q2 * 0.006));
	col = mix(col, vec3(0.1, 0.05, 0.04), smoke * 0.45);
	// Aufsteigende Glut nah am Rand.
	vec2 q3 = layer(p, 0.6) + vec2(sin(TIME * 0.7) * 12.0, TIME * 45.0);
	col += vec3(1.0, 0.6, 0.2) * specks(q3, 38.0, 0.12, 2.0) * 0.9;
	COLOR = vec4(col, 1.0);
}
"""

const DUSK: String = """
void fragment() {
	vec2 p = UV * screen_size;
	// Rauchiger Abendhimmel unter der Schlachtfeld-Insel: oben graublau,
	// unten Abendrot, dazwischen treibende Rauchbänke und etwas Glut.
	vec3 col = mix(vec3(0.27, 0.3, 0.38), vec3(0.86, 0.55, 0.36), smoothstep(0.0, 1.0, UV.y));
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float f = 0.1 + 0.18 * fi;
		vec2 q = layer(p, f) + vec2(TIME * (5.0 + 5.0 * fi), -TIME * 2.0);
		float sc = 0.004 - 0.0008 * fi;
		float c = fbm(q * sc + vec2(fi * 11.3, fi * 5.7));
		float a = smoothstep(0.5, 0.72, c);
		float lit = fbm((q + vec2(0.0, 22.0)) * sc + vec2(fi * 11.3, fi * 5.7));
		vec3 cc = mix(vec3(0.16, 0.15, 0.17), vec3(0.55, 0.38, 0.3), smoothstep(0.45, 0.72, lit));
		col = mix(col, cc, a * (0.55 + 0.12 * fi));
	}
	vec2 q3 = layer(p, 0.5) + vec2(sin(TIME * 0.6) * 10.0, TIME * 30.0);
	col += vec3(1.0, 0.55, 0.2) * specks(q3, 46.0, 0.08, 1.6) * 0.8;
	COLOR = vec4(col, 1.0);
}
"""

var camera_2d: Camera2D = null
var _rect: ColorRect = null
var _mat: ShaderMaterial = null

func _init() -> void:
	layer = LAYER

func setup(kind: String, cam: Camera2D) -> void:
	camera_2d = cam
	var body := SPACE
	match kind:
		"lava":
			body = LAVA
		"clouds":
			body = CLOUDS
		"dusk":
			body = DUSK
	var sh := Shader.new()
	sh.code = COMMON + body
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("squash", ArenaMode.y_squash())
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	_update()

func _process(_delta: float) -> void:
	_update()

func _update() -> void:
	if _mat == null:
		return
	var size := get_viewport().get_visible_rect().size
	_rect.position = Vector2.ZERO
	_rect.size = size
	_mat.set_shader_parameter("screen_size", size)
	if camera_2d != null and is_instance_valid(camera_2d):
		var center := camera_2d.get_screen_center_position()
		_mat.set_shader_parameter("cam", center)
		_mat.set_shader_parameter("zoom", maxf(0.01, camera_2d.zoom.x))
