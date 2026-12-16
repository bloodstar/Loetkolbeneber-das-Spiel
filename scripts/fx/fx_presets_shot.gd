extends RefCounted

# Partikel-Vorlagen (shot) für fx_particles.gd. Siehe dort für das Format, Hilfen in fx_util.gd.
#
# Die kleinsten, aber häufigsten Effekte: Schuss und Bewegung.
#   "muzzle_flash"  2-3 Frames heller Würfel-Blitz an der Mündung in
#                   Schussrichtung (dir = Schussrichtung, color = Kugelfarbe)
#   "muzzle_smoke"  kleines Rauchwölkchen an der Mündung (dir = Schussrichtung)
#   "shell_casing"  Messing-Hülse, dir = Schussrichtung. Seitenansicht: fliegt
#                   nach oben/hinten und fällt; "arena": true springt seitlich
#                   weg und bleibt kurz liegen (Dämpfung > Schwerkraft)
#   "land_dust"     Staub beim Aufkommen; "scale" = Stärke (0,3..1),
#                   "arena": true = ringsum statt nur zu den Seiten
#   "dash_dust"     kurze Staubspur am Boden, dir = Dash-Richtung
# Staubfarbe über "color" (sonst Erd-/Staubbraun-grau).

const FxUtil := preload("res://scripts/fx/fx_util.gd")

const DUST_COLOR := Color(0.62, 0.56, 0.48)
const BRASS := Color(0.95, 0.76, 0.32)
const SMOKE := Color(0.62, 0.62, 0.62)

## Farbverläufe je Art und Farbe zwischenspeichern: Schüsse kommen sehr oft,
## pro Auslösung ein neuer Gradient wäre unnötiger Müll.
static var _ramps: Dictionary = {}
const RAMP_CACHE_MAX: int = 96

static func register(reg: Dictionary) -> void:
	reg["muzzle_flash"] = {
		"amount": 6, "min_level": 0, "priority": 0, "z": 12,
		"setup": _setup_flash, "apply": _apply_flash,
	}
	reg["muzzle_smoke"] = {
		"amount": 4, "min_level": 1, "priority": 0, "z": 11,
		"setup": _setup_smoke, "apply": _apply_smoke,
	}
	reg["shell_casing"] = {
		"amount": 1, "min_level": 2, "priority": 0, "z": 7,
		"setup": _setup_casing, "apply": _apply_casing,
	}
	reg["land_dust"] = {
		"amount": 12, "min_level": 1, "priority": 0, "z": 7,
		"setup": _setup_land_dust, "apply": _apply_land_dust,
	}
	reg["dash_dust"] = {
		"amount": 4, "min_level": 1, "priority": 0, "z": 7,
		"setup": _setup_dash_dust, "apply": _apply_dash_dust,
	}

# --- Mündungsblitz: wenige große, sehr kurzlebige Würfel ---

static func _setup_flash(p: CPUParticles2D) -> void:
	p.lifetime = 0.075
	p.explosiveness = 1.0
	p.spread = 22.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 70.0
	p.initial_velocity_max = 230.0
	p.damping_min = 600.0
	p.damping_max = 900.0
	p.angle_min = -30.0
	p.angle_max = 30.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 1.0), Vector2(0.5, 0.85), Vector2(1.0, 0.25)])
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.5

static func _apply_flash(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	var c: Color = opts.get("color", Color(1.0, 0.85, 0.5))
	var s := float(opts.get("scale", 1.0))
	p.direction = dir if dir.length_squared() > 0.001 else Vector2.RIGHT
	p.initial_velocity_max = 230.0 * s
	p.scale_amount_max = 1.5 * clampf(s, 0.6, 1.6)
	p.color_ramp = _cached("flash", c)

# --- Rauchwölkchen: langsam, wird größer, steigt etwas auf ---

static func _setup_smoke(p: CPUParticles2D) -> void:
	p.lifetime = 0.38
	p.explosiveness = 0.85
	p.spread = 35.0
	p.gravity = Vector2(0.0, -30.0)
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 42.0
	p.damping_min = 40.0
	p.damping_max = 70.0
	p.angle_min = 0.0
	p.angle_max = 90.0
	p.scale_amount_min = 0.55
	p.scale_amount_max = 0.9
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 0.6), Vector2(0.4, 1.0), Vector2(1.0, 1.25)])
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 2.0

static func _apply_smoke(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	var c: Color = opts.get("color", Color.WHITE)
	p.direction = dir if dir.length_squared() > 0.001 else Vector2.RIGHT
	p.gravity = Vector2.ZERO if bool(opts.get("arena", false)) else Vector2(0.0, -30.0)
	p.color_ramp = _cached("smoke", c)

# --- Hülse: ein kleiner Messingwürfel, der sich dreht ---

static func _setup_casing(p: CPUParticles2D) -> void:
	p.lifetime = 0.45
	p.explosiveness = 1.0
	p.spread = 14.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -720.0
	p.angular_velocity_max = 720.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 0.6
	p.color_ramp = FxUtil.ramp(BRASS, Color(BRASS.r * 0.8, BRASS.g * 0.7, BRASS.b * 0.6, 0.0),
		BRASS.darkened(0.12), 0.8)

static func _apply_casing(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	var aim := dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	if bool(opts.get("arena", false)):
		# Draufsicht: quer zur Schussrichtung wegspringen. Dämpfung knapp über
		# der Schwerkraft, so bleibt die Hülse nach dem Hüpfer liegen. Auswurf
		# immer zur rechten Hand (im Bild im Uhrzeigersinn neben dem Lauf).
		var side := Vector2(-aim.y, aim.x)
		var v := side * 190.0 + Vector2(0.0, -110.0)
		p.lifetime = 0.8
		p.direction = v.normalized()
		p.initial_velocity_min = v.length() * 0.85
		p.initial_velocity_max = v.length() * 1.05
		p.gravity = Vector2(0.0, 600.0)
		p.damping_min = 640.0
		p.damping_max = 660.0
		p.angular_velocity_min = -540.0
		p.angular_velocity_max = 540.0
	else:
		# Seitenansicht: nach oben und gegen die Schussrichtung, dann fallen.
		var back := Vector2(-signf(aim.x) if absf(aim.x) > 0.05 else 1.0, 0.0)
		var v2 := back * 70.0 + Vector2(0.0, -150.0)
		p.lifetime = 0.45
		p.direction = v2.normalized()
		p.initial_velocity_min = v2.length() * 0.85
		p.initial_velocity_max = v2.length() * 1.1
		p.gravity = Vector2(0.0, 900.0)
		p.damping_min = 0.0
		p.damping_max = 10.0
		p.angular_velocity_min = -720.0
		p.angular_velocity_max = 720.0

# --- Landestaub: flacher Fächer zu beiden Seiten, Wölkchen wachsen kurz ---

static func _setup_land_dust(p: CPUParticles2D) -> void:
	p.lifetime = 0.5
	p.explosiveness = 0.95
	p.direction = Vector2.UP
	p.spread = 88.0
	p.gravity = Vector2(0.0, 40.0)
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 120.0
	p.damping_min = 160.0
	p.damping_max = 240.0
	p.angle_min = 0.0
	p.angle_max = 90.0
	p.scale_amount_min = 0.45
	p.scale_amount_max = 0.85
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 0.6), Vector2(0.3, 1.0), Vector2(1.0, 0.5)])
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(9.0, 1.0)

static func _apply_land_dust(p: CPUParticles2D, _dir: Vector2, opts: Dictionary) -> void:
	var s := clampf(float(opts.get("scale", 1.0)), 0.2, 1.5)
	if bool(opts.get("arena", false)):
		p.direction = Vector2.RIGHT
		p.spread = 180.0
		p.gravity = Vector2.ZERO
		p.emission_rect_extents = Vector2(6.0, 3.0)
	else:
		p.direction = Vector2.UP
		# Flacher Fächer: die meisten Würfel fliegen seitlich am Boden entlang.
		p.spread = 88.0
		p.gravity = Vector2(0.0, 40.0)
		p.emission_rect_extents = Vector2(9.0, 1.0)
	p.initial_velocity_min = 40.0 * (0.6 + 0.4 * s)
	p.initial_velocity_max = 130.0 * s
	p.scale_amount_max = 0.6 + 0.35 * s
	p.color_ramp = _cached("dust", opts.get("color", DUST_COLOR))

# --- Dash-Staub: wenige Würfel hinter dem Eber ---

static func _setup_dash_dust(p: CPUParticles2D) -> void:
	p.lifetime = 0.4
	p.explosiveness = 0.9
	p.spread = 28.0
	p.gravity = Vector2(0.0, -25.0)
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 70.0
	p.damping_min = 90.0
	p.damping_max = 140.0
	p.angle_min = 0.0
	p.angle_max = 90.0
	p.scale_amount_min = 0.4
	p.scale_amount_max = 0.75
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 0.7), Vector2(0.35, 1.0), Vector2(1.0, 0.45)])
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(5.0, 1.0)

static func _apply_dash_dust(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	var back := -d
	if bool(opts.get("arena", false)):
		p.gravity = Vector2.ZERO
	else:
		# Seitenansicht: nach hinten und ein wenig hoch, nie in den Boden.
		back = Vector2(signf(back.x) if absf(back.x) > 0.05 else 1.0, -0.45).normalized()
		p.gravity = Vector2(0.0, -25.0)
	p.direction = back
	p.color_ramp = _cached("dust", opts.get("color", DUST_COLOR))

static func _cached(kind: String, c: Color) -> Gradient:
	var key := "%s%s" % [kind, c.to_html()]
	var g: Gradient = _ramps.get(key, null)
	if g != null:
		return g
	if _ramps.size() >= RAMP_CACHE_MAX:
		_ramps.clear()
	match kind:
		"flash":
			# Weißer Kern, dann leicht in der Kugelfarbe, dann aus.
			var tint := Color.WHITE.lerp(c, 0.6)
			tint.a = 1.0
			var f_end := c
			f_end.a = 0.0
			g = FxUtil.ramp(Color(1.0, 1.0, 0.95, 1.0), f_end, tint, 0.45)
		"smoke":
			var grey := SMOKE.lerp(c, 0.12)
			var s_start := grey.lightened(0.25)
			s_start.a = 0.55
			var s_mid := grey
			s_mid.a = 0.35
			var s_end := grey.darkened(0.1)
			s_end.a = 0.0
			g = FxUtil.ramp(s_start, s_end, s_mid, 0.4)
		_:
			var start := c.lightened(0.12)
			start.a = 0.8
			var mid := c
			mid.a = 0.55
			var end := c.darkened(0.05)
			end.a = 0.0
			g = FxUtil.ramp(start, end, mid, 0.45)
	_ramps[key] = g
	return g
