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
#
# Leistung (viele Karten = viele Flächen): Die MultiMeshes werden pro Art,
# Radius-Stufe und Variante einmal gebaut und von allen Zonen geteilt; alle
# Zonen nutzen ein Material (fade/grow/seed als Instanz-Uniforms). Flächen,
# die fast deckungsgleich auf einer anderen liegen (Feuerspur, Treffer-
# flächen bei schnellem Feuer), werden nicht doppelt gezeichnet, und es gibt
# eine Obergrenze sichtbarer Flächen sowie nur wenige Lichter.
# Die Trefferfläche bleibt der Kreis der EffectZone (radius).

const VOXEL: float = 10.0  # nur noch für die Lichthöhe; Würfelgröße siehe _build_mesh
# Lichter für die größten Flächen, je Effekt-Stufe (niedrig, mittel, hoch).
const LIGHTS_BY_LEVEL: Array[int] = [0, 1, 2]
const LIGHT_MIN_RADIUS: float = 40.0
# Höchstens so viele Flächen gleichzeitig sichtbar, je Effekt-Stufe.
const MAX_VISIBLE_BY_LEVEL: Array[int] = [10, 18, 28]
# Eine Fläche, deren Mitte näher als dieser Anteil des Radius an einer schon
# gezeichneten, mindestens gleich großen Fläche liegt, wird ausgelassen.
const OVERLAP_SKIP: float = 0.55
const VARIANTS: int = 3
const RADIUS_STEP: float = 6.0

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

instance uniform float fade = 1.0;
instance uniform float grow = 1.0;
instance uniform float seed = 0.0;

varying vec3 v_col;
varying float v_face;

void vertex() {
	float phase = fract(INSTANCE_CUSTOM.r + seed);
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
var _material: ShaderMaterial
var _box: BoxMesh
var _zones: Dictionary = {}   # EffectZone-Instanz-ID -> MultiMeshInstance3D
var _meshes: Dictionary = {}  # Cache-Schlüssel -> MultiMesh (geteilt)
var _lights: Array[OmniLight3D] = []

func _ready() -> void:
	_shader = Shader.new()
	_shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = _shader
	_box = BoxMesh.new()
	_box.size = Vector3.ONE

static func handles(zone: EffectZone) -> bool:
	return zone.kind == EffectZone.Kind.FIRE or zone.kind == EffectZone.Kind.PLASMA \
			or zone.kind == EffectZone.Kind.ICE

func _effects_level() -> int:
	return clampi(int(GameSettings.get_graphics_value("effects")), 0, 2)

func sync() -> void:
	if _zones.is_empty() and get_tree().get_first_node_in_group("effect_zone") == null:
		return
	var level := _effects_level()
	var zones: Array[EffectZone] = []
	for node in get_tree().get_nodes_in_group("effect_zone"):
		var z := node as EffectZone
		if z == null or not is_instance_valid(z) or z.is_queued_for_deletion() or not handles(z):
			continue
		zones.append(z)
	# Große und junge Flächen zuerst: sie werden gezeichnet, verdeckte kleine
	# oder ältere Flächen darunter fallen weg.
	zones.sort_custom(func(a: EffectZone, b: EffectZone) -> bool:
		if roundi(a.radius) != roundi(b.radius):
			return roundi(a.radius) > roundi(b.radius)
		return a.age() < b.age())
	var max_visible: int = MAX_VISIBLE_BY_LEVEL[level]
	var shown: Array[EffectZone] = []
	var seen := {}
	for z in zones:
		var id := z.get_instance_id()
		seen[id] = true
		var visible_now := shown.size() < max_visible
		if visible_now:
			for o in shown:
				if o.kind == z.kind and absf(o.ground_z - z.ground_z) < 4.0 \
						and o.global_position.distance_to(z.global_position) < o.radius * OVERLAP_SKIP:
					visible_now = false
					break
		var mmi: MultiMeshInstance3D = _zones.get(id, null)
		if not visible_now:
			if mmi != null:
				mmi.visible = false
			continue
		shown.append(z)
		if mmi == null:
			mmi = MultiMeshInstance3D.new()
			mmi.multimesh = _mesh_for(z, level)
			mmi.material_override = _material
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Funken steigen im Shader über die Würfel hinaus.
			mmi.extra_cull_margin = z.radius + 40.0
			mmi.set_instance_shader_parameter("seed", float(id % 1000) * 0.618)
			add_child(mmi)
			_zones[id] = mmi
			mmi.set_meta("r", z.radius)
		elif float(mmi.get_meta("r", z.radius)) != z.radius:
			# Aufgefrischte Fläche ist größer geworden (EffectZone.refresh).
			mmi.multimesh = _mesh_for(z, level)
			mmi.extra_cull_margin = z.radius + 40.0
			mmi.set_meta("r", z.radius)
		mmi.visible = true
		mmi.position = Vector3(z.global_position.x, z.ground_z, z.global_position.y)
		mmi.set_instance_shader_parameter("fade", z.modulate.a)
		var g := clampf(z.age() / 0.2, 0.15, 1.0)
		if z.kind == EffectZone.Kind.ICE:
			g = 1.0 - pow(1.0 - clampf(z.age() / 0.18, 0.0, 1.0), 3.0)
		mmi.set_instance_shader_parameter("grow", g)
	for id in _zones.keys():
		if not seen.has(id):
			(_zones[id] as Node).queue_free()
			_zones.erase(id)
	_sync_lights(shown, LIGHTS_BY_LEVEL[level])

# Wenige geteilte Lichter für die größten sichtbaren Flächen.
func _sync_lights(shown: Array[EffectZone], count: int) -> void:
	while _lights.size() < count:
		var light := OmniLight3D.new()
		light.omni_attenuation = 1.6
		light.shadow_enabled = false
		add_child(light)
		_lights.append(light)
	var used := 0
	for z in shown:
		if used >= count:
			break
		# Eis leuchtet nicht.
		if z.radius < LIGHT_MIN_RADIUS or z.kind == EffectZone.Kind.ICE:
			continue
		var light := _lights[used]
		used += 1
		light.visible = true
		var cols: Array[Color] = PLASMA_COLORS if z.kind == EffectZone.Kind.PLASMA else FIRE_COLORS
		light.light_color = cols[2]
		light.omni_range = z.radius * 2.4
		light.position = Vector3(z.global_position.x, z.ground_z + VOXEL * 3.0, z.global_position.y)
		var flick := 0.85 + 0.15 * sin(z.age() * 17.0 + float(z.get_instance_id() % 97))
		light.light_energy = 1.6 * z.modulate.a * flick
	for i in range(used, _lights.size()):
		_lights[i].visible = false

func _mesh_for(z: EffectZone, level: int) -> MultiMesh:
	var r := maxf(round(z.radius / RADIUS_STEP) * RADIUS_STEP, VOXEL)
	var variant := int(z.get_instance_id() % VARIANTS)
	var key := "%d_%d_%d_%d" % [int(z.kind), int(r), variant, level]
	var mm: MultiMesh = _meshes.get(key, null)
	if mm == null:
		mm = _build_mesh(z.kind, r, variant, level)
		_meshes[key] = mm
	return mm

func _build_mesh(kind: int, r: float, variant: int, level: int) -> MultiMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (variant + 1) + int(r)
	if kind == EffectZone.Kind.ICE:
		return _to_multimesh(_ice_entries(r, rng, variant))
	# Würfelgröße wächst mit der Fläche: große Flächen bekommen gröbere
	# Voxel statt immer mehr Würfel (etwa 12 Kacheln quer, nicht mehr).
	var v := clampf(r / 6.0, 9.0, 16.0)
	var cols: Array[Color] = PLASMA_COLORS if kind == EffectZone.Kind.PLASMA else FIRE_COLORS
	# Mitte höher als der Rand; große Flächen (Napalm) lodern höher.
	var center_levels := clampf(r / 18.0, 2.0, 4.0)
	# Leichter Höhenversatz je Variante, damit sich überlappende Flächen nicht flimmern.
	var lift := 0.3 + 0.45 * float(variant)
	# Anteil der Kacheln mit Flammen-Säule, je Effekt-Stufe.
	var flame_keep: float = [0.3, 0.45, 0.6][level]

	var entries: Array = []  # [Transform3D, Color, Color(custom)]
	var n := int(ceil(r / v))
	var columns: Array[Vector2] = []
	for ix in range(-n, n + 1):
		for iy in range(-n, n + 1):
			var c := Vector2(ix, iy) * v + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
			var d := c.length() / r
			if d > 1.0 - v * 0.25 / r:
				continue
			columns.append(c)
			var phase := rng.randf()
			# Glut-Kachel.
			var pool_h := v * 0.28
			var pool_col := cols[0].lerp(cols[1], rng.randf() * 0.5)
			entries.append([
				Transform3D(Basis.from_scale(Vector3(v * 0.9, pool_h, v * 0.9)), Vector3(c.x, lift, c.y)),
				pool_col, Color(phase, KIND_POOL, 0.0, 0.0)])
			# Flammen-Säule: nicht auf jeder Kachel, damit die Glut dazwischen
			# sichtbar bleibt; am Rand mehr Lücken.
			if rng.randf() > (flame_keep * 0.6 if d > 0.65 else flame_keep):
				continue
			var levels := int(round(lerpf(center_levels, 1.0, pow(d, 1.4)) + rng.randf_range(-0.6, 0.6)))
			levels = maxi(levels, 1)
			var y := lift + pool_h
			for lv in levels:
				var size := v * (0.8 - 0.12 * float(lv))
				var tcol := float(lv) / maxf(float(levels - 1), 1.0)
				var col := _ramp(cols, tcol, levels)
				entries.append([
					Transform3D(Basis.from_scale(Vector3(size, size, size)), Vector3(c.x, y, c.y)),
					col, Color(phase, KIND_FLAME, float(lv), float(levels))])
				y += size * 0.92

	# Funken über der Fläche.
	var embers := clampi(int(r / 10.0 * (0.5 + 0.25 * float(level))), 2, 8)
	for i in embers:
		var c: Vector2 = columns[rng.randi() % columns.size()] if not columns.is_empty() else Vector2.ZERO
		var size := v * rng.randf_range(0.28, 0.42)
		var rise := (r * 1.1 + 24.0) / size
		entries.append([
			Transform3D(Basis.from_scale(Vector3(size, size, size)), Vector3(c.x, lift + v, c.y)),
			cols[5], Color(rng.randf(), KIND_EMBER, 0.0, rise)])

	return _to_multimesh(entries)

func _to_multimesh(entries: Array) -> MultiMesh:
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
	return mm

# Eis: Platten je Bodenzelle, darauf schräg wachsende Kristallsäulen (unten
# dick und blau, oben schmal und weiß) und ein paar blitzende Glanzwürfel.
func _ice_entries(r: float, rng: RandomNumberGenerator, variant: int) -> Array:
	var cols := ICE_COLORS
	var lift := 0.3 + 0.45 * float(variant)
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

# Farbe der Flammenstufe: unten rot, oben gelb; niedrige Säulen bleiben orange.
static func _ramp(cols: Array[Color], t: float, levels: int) -> Color:
	var top := clampf(float(levels) / 4.0, 0.4, 1.0)
	var u := t * top * 3.0
	if u <= 1.0:
		return cols[1].lerp(cols[2], u)
	if u <= 2.0:
		return cols[2].lerp(cols[3], u - 1.0)
	return cols[3].lerp(cols[4], u - 2.0)
