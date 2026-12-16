extends RefCounted

# Partikel-Vorlagen (impact) für fx_particles.gd. Siehe dort für das Format, Hilfen in fx_util.gd.
#
# Einschlag einer Kugel in Wand, Boden, Kiste, Fels oder Turm:
#   impact_spark   Funken, die von der Fläche abprallen (dir = Abprallrichtung)
#   impact_dust    kleines graues Staubwölkchen (dir = Flächennormale)
#   impact_debris  Brocken in der Farbe der getroffenen Fläche, mit Schwerkraft
#   crate_splinter Holzsplitter einer zerbrechenden Kiste (rundum, mehr Wucht)
# Auslösen über fx_impact.gd (Farbe der Fläche, Arena-Höhe, Kugelkopien).
#
# Optionen (opts) zusätzlich zu color/scale:
#   "element"  "fire"/"poison"/"frost"/"lightning" färbt die Funken
#   "arena"    true: Draufsicht, wenig Schwerkraft (kurzer Hüpfer nach unten
#              auf dem Bildschirm statt Fallen wie in der Seitenansicht)
# Farben kommen über p.color, die Verläufe (color_ramp) sind weiß mit Alpha.
# So wird pro Auslösung nichts Neues angelegt.

const FxUtil := preload("res://scripts/fx/fx_util.gd")

## Funkenfarbe pro Element (hell, leuchtend).
const ELEMENT_SPARK: Dictionary = {
	"fire": Color(1.0, 0.62, 0.18),
	"poison": Color(0.55, 1.0, 0.3),
	"frost": Color(0.62, 0.9, 1.0),
	"lightning": Color(1.0, 0.95, 0.45),
}
const DUST_COLOR := Color(0.66, 0.64, 0.6)

static func register(reg: Dictionary) -> void:
	reg["impact_spark"] = {
		"amount": 7,
		"priority": 0,
		"z": 7,
		"setup": _setup_spark,
		"apply": _apply_spark,
	}
	reg["impact_dust"] = {
		"amount": 5,
		"priority": 0,
		"min_level": 1,
		"z": 6,
		"setup": _setup_dust,
		"apply": _apply_dust,
	}
	reg["impact_debris"] = {
		"amount": 3,
		"priority": 0,
		"z": 6,
		"setup": _setup_debris,
		"apply": _apply_debris,
	}
	reg["crate_splinter"] = {
		"amount": 12,
		"priority": 1,
		"z": 6,
		"setup": _setup_splinter,
		"apply": _apply_splinter,
	}

## Funkenfarbe: Element vor Kugelfarbe. Die Kugelfarbe wird aufgehellt und
## leicht ins Warme gezogen, damit auch dunkle Schüsse sichtbar funken.
static func spark_color(base: Color, element: String = "") -> Color:
	if ELEMENT_SPARK.has(element):
		return ELEMENT_SPARK[element]
	var c := Color(base.r, base.g, base.b, 1.0)
	return c.lerp(Color(1.0, 0.86, 0.5), 0.35).lightened(0.25)

static func _size_of(opts: Dictionary) -> float:
	return clampf(float(opts.get("scale", 1.0)), 0.6, 2.2)

# --- Funken ---

static func _setup_spark(p: CPUParticles2D) -> void:
	p.lifetime = 0.4
	p.randomness = 0.3
	p.lifetime_randomness = 0.4
	p.spread = 38.0
	p.damping_min = 90.0
	p.damping_max = 200.0
	# Anfangs weißglühend, dann Funkenfarbe, am Ende aus.
	p.color_ramp = FxUtil.ramp(Color(2.2, 2.2, 2.2, 1.0), Color(1, 1, 1, 0.0), Color(1.1, 1.1, 1.1, 1.0), 0.35)
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 1.0), Vector2(0.7, 0.8), Vector2(1.0, 0.3)])

static func _apply_spark(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	var s := _size_of(opts)
	p.direction = dir.normalized() if dir != Vector2.ZERO else Vector2.UP
	p.initial_velocity_min = 150.0 * sqrt(s)
	p.initial_velocity_max = 300.0 * sqrt(s)
	p.scale_amount_min = 0.45 * s
	p.scale_amount_max = 0.7 * s
	p.gravity = Vector2(0.0, 140.0) if bool(opts.get("arena", false)) else Vector2(0.0, 520.0)
	p.color = spark_color(opts.get("color", Color(1.0, 0.85, 0.5)), str(opts.get("element", "")))

# --- Staubwölkchen ---

static func _setup_dust(p: CPUParticles2D) -> void:
	p.lifetime = 0.6
	p.explosiveness = 0.9
	p.randomness = 0.4
	p.lifetime_randomness = 0.3
	p.spread = 75.0
	p.damping_min = 40.0
	p.damping_max = 70.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 4.0
	p.color_ramp = FxUtil.ramp(Color(1, 1, 1, 0.65), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.42), 0.45)
	p.color_initial_ramp = FxUtil.ramp(Color(0.85, 0.85, 0.85), Color(1.1, 1.1, 1.1))
	# Wölkchen quillt kurz auf und schrumpft beim Verblassen.
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 0.55), Vector2(0.3, 1.0), Vector2(1.0, 0.75)])

static func _apply_dust(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	var s := _size_of(opts)
	p.direction = dir.normalized() if dir != Vector2.ZERO else Vector2.UP
	p.initial_velocity_min = 18.0 * s
	p.initial_velocity_max = 45.0 * s
	p.scale_amount_min = 1.1 * s
	p.scale_amount_max = 1.7 * s
	p.emission_sphere_radius = 4.0 * s
	# Staub steigt leicht auf (Seitenansicht) bzw. bleibt fast liegen (Arena).
	p.gravity = Vector2(0.0, -6.0) if bool(opts.get("arena", false)) else Vector2(0.0, -18.0)
	# Grau, ein Hauch der Flächenfarbe (opts "surface").
	var base: Color = opts.get("surface", DUST_COLOR)
	p.color = DUST_COLOR.lerp(Color(base.r, base.g, base.b), 0.25)

# --- Brocken ---

static func _setup_debris(p: CPUParticles2D) -> void:
	p.lifetime = 0.65
	p.randomness = 0.3
	p.lifetime_randomness = 0.25
	p.spread = 48.0
	p.angle_min = -30.0
	p.angle_max = 30.0
	p.angular_velocity_min = -240.0
	p.angular_velocity_max = 240.0
	p.color_ramp = FxUtil.ramp(Color(1, 1, 1, 1), Color(1, 1, 1, 0.0), Color(1, 1, 1, 1), 0.75)
	p.color_initial_ramp = FxUtil.ramp(Color(0.78, 0.78, 0.78), Color(1.12, 1.12, 1.12))

static func _apply_debris(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	var s := _size_of(opts)
	var arena := bool(opts.get("arena", false))
	p.direction = dir.normalized() if dir != Vector2.ZERO else Vector2.UP
	p.scale_amount_min = 0.6 * s
	p.scale_amount_max = 0.85 * s
	# Arena-Bodentreffer (dir nach oben): rundum gestreut, kurzer Hüpfer, der
	# schnell wieder „aufsetzt“, statt wie in der Seitenansicht wegzufallen.
	if arena:
		p.lifetime = 0.42
		p.spread = 180.0 if dir.y < -0.9 else 60.0
		p.initial_velocity_min = 55.0 * sqrt(s)
		p.initial_velocity_max = 110.0 * sqrt(s)
		p.gravity = Vector2(0.0, 300.0)
		p.damping_min = 80.0
		p.damping_max = 140.0
	else:
		p.lifetime = 0.55
		p.spread = 48.0
		p.initial_velocity_min = 90.0 * sqrt(s)
		p.initial_velocity_max = 170.0 * sqrt(s)
		p.gravity = Vector2(0.0, 760.0)
		p.damping_min = 0.0
		p.damping_max = 20.0
	var c: Color = opts.get("color", Color(0.45, 0.4, 0.35))
	p.color = Color(c.r, c.g, c.b, 1.0)

# --- Kisten-Splitter ---

static func _setup_splinter(p: CPUParticles2D) -> void:
	p.lifetime = 0.8
	p.randomness = 0.3
	p.lifetime_randomness = 0.3
	p.spread = 180.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(12.0, 12.0)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -420.0
	p.angular_velocity_max = 420.0
	p.damping_min = 10.0
	p.damping_max = 40.0
	p.color_ramp = FxUtil.ramp(Color(1, 1, 1, 1), Color(1, 1, 1, 0.0), Color(1, 1, 1, 1), 0.7)
	# Helles und dunkles Holz gemischt.
	p.color_initial_ramp = FxUtil.ramp(Color(0.62, 0.6, 0.58), Color(1.25, 1.2, 1.15))

static func _apply_splinter(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	var s := _size_of(opts)
	var arena := bool(opts.get("arena", false))
	p.direction = dir.normalized() if dir != Vector2.ZERO else Vector2.UP
	p.emission_rect_extents = Vector2(12.0, 12.0) * s
	p.initial_velocity_min = 140.0 * sqrt(s)
	p.initial_velocity_max = 300.0 * sqrt(s)
	p.scale_amount_min = 0.6 * s
	p.scale_amount_max = 1.1 * s
	p.gravity = Vector2(0.0, 380.0) if arena else Vector2(0.0, 820.0)
	var c: Color = opts.get("color", Color(0.63, 0.39, 0.19))
	p.color = Color(c.r, c.g, c.b, 1.0)
