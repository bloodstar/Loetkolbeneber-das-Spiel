extends Node3D

# Draufsicht: Feuer- und Plasmaflächen (EffectZone FIRE/PLASMA) als glühende
# Voxel-Flammen auf dem 3D-Boden, Eisflächen (ICE) als Eisplatten mit
# wachsenden Voxel-Kristallen. Die 2D-Zone zeichnet in der Arena selbst
# nichts mehr (ihre Flammen sind für die Seitenansicht gebaut und lagen in der
# Draufsicht als flache Reihe quer über dem Boden).
#
# Jede Zone bekommt ein MultiMesh aus Würfeln: eine flache Glutschicht je
# Bodenzelle, darauf gestapelte Flammenwürfel (Mitte hoch, Rand niedrig) und
# ein paar aufsteigende Funken. Das Flackern rechnet der Shader auf der GPU,
# die CPU setzt pro Bild nur Position, Einblenden und Ausblenden.
# Die Trefferfläche bleibt der Kreis der EffectZone (radius).

const VOXEL: float = 10.0
# Höchstens so viele Zonen bekommen ein eigenes Licht (Ignis-Napalm, Brandkapsel).
const MAX_LIGHTS: int = 6
const LIGHT_MIN_RADIUS: float = 40.0

const KIND_POOL: float = 0.0
const KIND_FLAME: float = 1.0
const KIND_EMBER: float = 2.0
const KIND_ICE_TILE: float = 3.0
const KIND_ICE_CRYSTAL: float = 4.0
const KIND_ICE_GLINT: float = 5.0

# Eis: dunkle Platte, helle Platte, Kristall unten -> Spitze, Glanz.
const ICE_COLORS: Array[Color] = [
	Color(0.2, 0.46, 0.78), Color(0.42, 0.7, 0.95), Color(0.3, 0.68, 1.0),
	Color(0.62, 0.9, 1.0), Color(0.95, 1.0, 1.0), Color(1.0, 1.0, 1.0),
]

# Farben: Glut, Flammen unten -> oben, Funken.
const FIRE_COLORS: Array[Color] = [
	Color(0.55, 0.09, 0.02), Color(0.95, 0.2, 0.03), Color(1.0, 0.5, 0.06),
	Color(1.0, 0.78, 0.2), Color(1.0, 0.95, 0.6), Color(1.0, 0.8, 0.3),
]
const PLASMA_COLORS: Array[Color] = [
	Color(0.3, 0.04, 0.45), Color(0.6, 0.12, 0.95), Color(0.9, 0.35, 1.0),
	Color(1.0, 0.65, 1.0), Color(1.0, 0.9, 1.0), Color(0.95, 0.7, 1.0),
]

const SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

uniform float fade = 1.0;
uniform float grow = 1.0;

varying vec3 v_col;
varying float v_face;

void vertex() {
	float phase = INSTANCE_CUSTOM.r;
	float kind = INSTANCE_CUSTOM.g;
	float level = INSTANCE_CUSTOM.b;
	float extra = INSTANCE_CUSTOM.a;
	float s = 1.0;
	vec3 off = vec3(0.0);
	float bright = 1.0;
	// Würfel wachsen vom Boden aus (Drehpunkt unten).
	vec3 v = VERTEX + vec3(0.0, 0.5, 0.0);
	if (kind < 0.5) {
		// Glut: flach, pulsiert.
		s = mix(0.35, 1.0, fade) * grow;
		bright = 0.75 + 0.3 * sin(TIME * 7.0 + phase * 6.2832);
	} else if (kind < 1.5) {
		// Flammenwürfel: die Säule flackert, obere Würfel gehen an und aus.
		float t = TIME * 7.5 + phase * 6.2832;
		float fl = 0.68 + 0.24 * sin(t) + 0.12 * sin(t * 2.3 + 1.7);
		float h = extra * fl * grow * mix(0.25, 1.0, fade);
		float vis = clamp(h - level, 0.0, 1.0);
		s = vis < 0.3 ? 0.0 : mix(0.6, 1.0, vis);
		off.x = sin(TIME * 5.0 + phase * 13.0) * 0.09 * level;
		off.z = cos(TIME * 4.3 + phase * 7.0) * 0.06 * level;
		bright = 0.95 + 0.35 * level / max(extra, 1.0);
	} else if (kind > 2.5 && kind < 3.5) {
		// Eisplatte: liegt still, schimmert leicht.
		s = mix(0.5, 1.0, fade) * grow;
		bright = 0.95 + 0.08 * sin(TIME * 2.0 + phase * 6.2832);
	} else if (kind > 3.5 && kind < 4.5) {
		// Eiskristall: wächst Würfel für Würfel aus dem Boden, schmilzt am Ende.
		float h = extra * grow * mix(0.0, 1.0, fade);
		float vis = clamp(h - level, 0.0, 1.0);
		s = vis;
		bright = 1.0 + 0.12 * sin(TIME * 3.0 + phase * 6.2832 + level);
	} else if (kind > 4.5) {
		// Glanzpunkt: blitzt kurz auf.
		float tw = sin(TIME * 4.0 + phase * 6.2832);
		s = clamp((tw - 0.55) / 0.45, 0.0, 1.0) * fade * grow;
		bright = 1.6;
	} else {
		// Funke: steigt auf und wird kleiner.
		float r = fract(TIME * 0.75 + phase);
		off.y = r * extra;
		off.x = sin(TIME * 3.0 + phase * 20.0) * 0.8;
		s = (1.0 - r) * fade;
		bright = 1.5;
	}
	s *= step(0.03, fade);
	VERTEX = v * s + off;
	v_col = COLOR.rgb * bright;
	// Voxel-Kanten lesbar halten: Deckfläche hell, Seiten dunkler.
	v_face = NORMAL.y > 0.5 ? 1.0 : (abs(NORMAL.x) > 0.5 ? 0.62 : 0.78);
}

void fragment() {
	ALBEDO = v_col * v_face;
}
"""

var _shader: Shader
var _box: BoxMesh
var _zones: Dictionary = {}  # EffectZone-Instanz-ID -> MultiMeshInstance3D

func _ready() -> void:
	_shader = Shader.new()
	_shader.code = SHADER_CODE
	_box = BoxMesh.new()
	_box.size = Vector3.ONE

static func handles(zone: EffectZone) -> bool:
	return zone.kind == EffectZone.Kind.FIRE or zone.kind == EffectZone.Kind.PLASMA \
			or zone.kind == EffectZone.Kind.ICE

func sync() -> void:
	if _zones.is_empty() and get_tree().get_first_node_in_group("effect_zone") == null:
		return
	var seen := {}
	var lights := 0
	for node in get_tree().get_nodes_in_group("effect_zone"):
		var z := node as EffectZone
		if z == null or not is_instance_valid(z) or z.is_queued_for_deletion() or not handles(z):
			continue
		var id := z.get_instance_id()
		seen[id] = true
		var mmi: MultiMeshInstance3D = _zones.get(id, null)
		if mmi == null:
			mmi = _build(z)
			_zones[id] = mmi
		var fade := z.modulate.a
		mmi.position = Vector3(z.global_position.x, z.ground_z, z.global_position.y)
		var mat := mmi.material_override as ShaderMaterial
		mat.set_shader_parameter("fade", fade)
		var g := clampf(z.age() / 0.2, 0.15, 1.0)
		if z.kind == EffectZone.Kind.ICE:
			g = 1.0 - pow(1.0 - clampf(z.age() / 0.18, 0.0, 1.0), 3.0)
		mat.set_shader_parameter("grow", g)
		var light := mmi.get_node_or_null("Glow") as OmniLight3D
		if light != null:
			light.visible = lights < MAX_LIGHTS
			if light.visible:
				lights += 1
				var flick := 0.85 + 0.15 * sin(z.age() * 17.0 + float(id % 97))
				light.light_energy = 1.6 * fade * flick
	for id in _zones.keys():
		if not seen.has(id):
			(_zones[id] as Node).queue_free()
			_zones.erase(id)

func _build(z: EffectZone) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = z.get_instance_id()
	if z.kind == EffectZone.Kind.ICE:
		return _finish(z, _ice_entries(z, rng), ICE_COLORS)
	var cols: Array[Color] = PLASMA_COLORS if z.kind == EffectZone.Kind.PLASMA else FIRE_COLORS
	var r := maxf(z.radius, VOXEL)
	# Mitte höher als der Rand; große Flächen (Napalm) lodern höher.
	var center_levels := clampf(r / 13.0, 2.0, 5.0)
	# Leichter Höhenversatz je Zone, damit sich überlappende Spuren nicht flimmern.
	var lift := rng.randf_range(0.2, 1.4)

	var entries: Array = []  # [Transform3D, Color, Color(custom)]
	var n := int(ceil(r / VOXEL))
	var columns: Array[Vector2] = []
	for ix in range(-n, n + 1):
		for iy in range(-n, n + 1):
			var c := Vector2(ix, iy) * VOXEL + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
			var d := c.length() / r
			if d > 1.0 - VOXEL * 0.25 / r:
				continue
			columns.append(c)
			var phase := rng.randf()
			# Glut-Kachel.
			var pool_h := VOXEL * 0.28
			var pool_col := cols[0].lerp(cols[1], rng.randf() * 0.5)
			entries.append([
				Transform3D(Basis.from_scale(Vector3(VOXEL * 0.9, pool_h, VOXEL * 0.9)), Vector3(c.x, lift, c.y)),
				pool_col, Color(phase, KIND_POOL, 0.0, 0.0)])
			# Flammen-Säule: nicht auf jeder Kachel, damit die Glut dazwischen
			# sichtbar bleibt; am Rand mehr Lücken.
			if rng.randf() < (0.6 if d > 0.65 else 0.3):
				continue
			var levels := int(round(lerpf(center_levels, 1.0, pow(d, 1.4)) + rng.randf_range(-0.6, 0.6)))
			levels = maxi(levels, 1)
			var y := lift + pool_h
			for lv in levels:
				var size := VOXEL * (0.8 - 0.12 * float(lv))
				var tcol := float(lv) / maxf(float(levels - 1), 1.0)
				var col := _ramp(cols, tcol, levels)
				entries.append([
					Transform3D(Basis.from_scale(Vector3(size, size, size)), Vector3(c.x, y, c.y)),
					col, Color(phase, KIND_FLAME, float(lv), float(levels))])
				y += size * 0.92

	# Funken über der Fläche.
	var embers := clampi(int(r / 7.0), 3, 12)
	for i in embers:
		var c: Vector2 = columns[rng.randi() % columns.size()] if not columns.is_empty() else Vector2.ZERO
		var size := VOXEL * rng.randf_range(0.28, 0.42)
		var rise := (r * 1.1 + 24.0) / size
		entries.append([
			Transform3D(Basis.from_scale(Vector3(size, size, size)), Vector3(c.x, lift + VOXEL, c.y)),
			cols[5], Color(rng.randf(), KIND_EMBER, 0.0, rise)])
	return _finish(z, entries, cols)

# Eis: Platten je Bodenzelle, darauf schräg wachsende Kristallsäulen (unten
# dick und blau, oben schmal und weiß) und ein paar blitzende Glanzwürfel.
func _ice_entries(z: EffectZone, rng: RandomNumberGenerator) -> Array:
	var cols := ICE_COLORS
	var r := maxf(z.radius, VOXEL)
	var lift := rng.randf_range(0.2, 1.4)
	var entries: Array = []
	var n := int(ceil(r / VOXEL))
	var tops: Array[Vector3] = []
	var max_levels := clampf(r / 7.0, 3.0, 7.0)
	for ix in range(-n, n + 1):
		for iy in range(-n, n + 1):
			var c := Vector2(ix, iy) * VOXEL + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
			var d := c.length() / r
			if d > 1.0 - VOXEL * 0.25 / r:
				continue
			var phase := rng.randf()
			var tile_h := VOXEL * 0.3
			entries.append([
				Transform3D(Basis.from_scale(Vector3(VOXEL * 0.92, tile_h, VOXEL * 0.92)), Vector3(c.x, lift, c.y)),
				cols[0].lerp(cols[1], rng.randf()), Color(phase, KIND_ICE_TILE, 0.0, 0.0)])
			if rng.randf() < (0.8 if d > 0.6 else 0.55):
				continue
			var levels := maxi(1, int(round(lerpf(max_levels, 1.0, pow(d, 1.2)) * rng.randf_range(0.55, 1.1))))
			# Kristalle stehen leicht schräg: jede Stufe rückt ein Stück weiter.
			var lean := Vector2.from_angle(rng.randf() * TAU) * VOXEL * rng.randf_range(0.12, 0.35)
			var y := lift + tile_h
			var pos := c
			for lv in levels:
				var k := float(lv) / maxf(float(levels - 1), 1.0)
				var size := VOXEL * lerpf(0.7, 0.32, k)
				var col := cols[2].lerp(cols[3], k)
				if lv == levels - 1:
					col = cols[4]
				entries.append([
					Transform3D(Basis.from_scale(Vector3(size, size * 1.5, size)), Vector3(pos.x, y, pos.y)),
					col, Color(phase, KIND_ICE_CRYSTAL, float(lv), float(levels))])
				y += size * 1.45
				pos += lean
			tops.append(Vector3(pos.x, y, pos.y))
	# Glanzwürfel an den Kristallspitzen.
	var glints := mini(tops.size(), clampi(int(r / 10.0), 1, 6))
	for i in glints:
		var p := tops[rng.randi() % tops.size()]
		entries.append([
			Transform3D(Basis.from_scale(Vector3.ONE * VOXEL * 0.35), p),
			cols[5], Color(rng.randf(), KIND_ICE_GLINT, 0.0, 0.0)])
	return entries

func _finish(z: EffectZone, entries: Array, cols: Array[Color]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _box
	mm.instance_count = entries.size()
	for i in entries.size():
		var e: Array = entries[i]
		mm.set_instance_transform(i, e[0])
		mm.set_instance_color(i, e[1])
		mm.set_instance_custom_data(i, e[2])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mmi.material_override = mat
	# Große Brandflächen werfen warmes Licht auf Boden und Eber (Eis nicht).
	if z.radius >= LIGHT_MIN_RADIUS and z.kind != EffectZone.Kind.ICE:
		var light := OmniLight3D.new()
		light.name = "Glow"
		light.light_color = cols[2]
		light.omni_range = z.radius * 2.4
		light.omni_attenuation = 1.6
		light.shadow_enabled = false
		light.position = Vector3(0.0, VOXEL * 3.0, 0.0)
		mmi.add_child(light)
	add_child(mmi)
	return mmi

# Farbe der Flammenstufe: unten rot, oben gelb; niedrige Säulen bleiben orange.
static func _ramp(cols: Array[Color], t: float, levels: int) -> Color:
	var top := clampf(float(levels) / 4.0, 0.4, 1.0)
	var u := t * top * 3.0
	if u <= 1.0:
		return cols[1].lerp(cols[2], u)
	if u <= 2.0:
		return cols[2].lerp(cols[3], u - 1.0)
	return cols[3].lerp(cols[4], u - 2.0)
