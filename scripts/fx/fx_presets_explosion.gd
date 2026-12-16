extends RefCounted

# Partikel-Vorlagen (explosion) für fx_particles.gd. Siehe dort für das Format, Hilfen in fx_util.gd.
#
# Ausgelöst von fx_explosion.gd (NetFx "ring" im Feuer-Stil, Fass, Meteor):
#   "explosion_glow"   Glutschwall: helle gelb-orange Würfel fliegen schnell
#                      nach außen/oben und erlöschen
#   "explosion_smoke"  Rauchsäule: dunkelgraue Würfel steigen langsam auf,
#                      werden größer und verblassen (Farben wie der Rauch der
#                      brennenden Fässer in arena_diorama.gd _build_fires)
#   "explosion_debris" Trümmer: dunkle Erd-/Stein-Würfel fliegen im Bogen und
#                      fallen mit Schwerkraft
# opts: "scale" Stärke aus der Ringgröße (1.0 = Radius 64 px), "radius" Radius
# der Explosion in Pixeln (Austrittsfläche).

const FxUtil := preload("res://scripts/fx/fx_util.gd")

static var _smoke_ramp: Gradient = null

static func register(reg: Dictionary) -> void:
	reg["explosion_glow"] = {
		"setup": _setup_glow, "apply": _apply_glow,
		"amount": 22, "min_level": 0, "priority": 1, "z": 7,
	}
	reg["explosion_smoke"] = {
		"setup": _setup_smoke, "apply": _apply_smoke,
		"amount": 16, "min_level": 1, "priority": 1, "z": 5,
	}
	reg["explosion_debris"] = {
		"setup": _setup_debris, "apply": _apply_debris,
		"amount": 8, "min_level": 0, "priority": 1, "z": 6,
	}

static func _strength(opts: Dictionary) -> float:
	return clampf(float(opts.get("scale", 1.0)), 0.3, 3.0)

# --- Glutschwall ---

static func _setup_glow(p: CPUParticles2D) -> void:
	p.lifetime = 0.55
	p.lifetime_randomness = 0.45
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.spread = 180.0
	p.damping_min = 140.0
	p.damping_max = 240.0
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 1.0), Vector2(0.6, 0.75), Vector2(1.0, 0.2)])
	var g := FxUtil.ramp(Color(1.0, 0.95, 0.5, 1.0), Color(0.55, 0.1, 0.03, 0.0), Color(1.0, 0.5, 0.08, 1.0), 0.45)
	g.add_point(0.15, Color(1.0, 0.78, 0.22, 1.0))
	p.color_ramp = g

static func _apply_glow(p: CPUParticles2D, _dir: Vector2, opts: Dictionary) -> void:
	var s := _strength(opts)
	var k := sqrt(s)
	var r := float(opts.get("radius", 64.0))
	p.emission_sphere_radius = r * 0.15
	p.direction = Vector2.UP
	# Heiße Luft zieht die Glut leicht nach oben (Arena: über den Boden).
	p.gravity = Vector2(0.0, -90.0)
	p.initial_velocity_min = 200.0 * k
	p.initial_velocity_max = 420.0 * k
	p.scale_amount_min = 1.0 * k
	p.scale_amount_max = 1.9 * k

# --- Rauchsäule ---

static func _setup_smoke(p: CPUParticles2D) -> void:
	p.lifetime = 2.0
	p.lifetime_randomness = 0.35
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.direction = Vector2.UP
	p.spread = 18.0
	p.damping_min = 6.0
	p.damping_max = 14.0
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.angle_min = -15.0
	p.angle_max = 15.0
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 0.45), Vector2(0.25, 1.0), Vector2(1.0, 1.7)])
	if _smoke_ramp == null:
		# Wie der Rauch der brennenden Fässer (arena_diorama.gd _build_fires),
		# nur am Anfang kurz eingeblendet, damit er aus dem Feuerball quillt.
		var g := Gradient.new()
		g.set_color(0, Color(0.16, 0.15, 0.15, 0.0))
		g.set_color(1, Color(0.42, 0.38, 0.36, 0.0))
		g.add_point(0.1, Color(0.16, 0.15, 0.15, 0.9))
		g.add_point(0.5, Color(0.3, 0.28, 0.27, 0.6))
		_smoke_ramp = g
	p.color_ramp = _smoke_ramp

static func _apply_smoke(p: CPUParticles2D, _dir: Vector2, opts: Dictionary) -> void:
	var s := _strength(opts)
	var k := sqrt(s)
	var r := float(opts.get("radius", 64.0))
	p.emission_sphere_radius = r * 0.25
	p.gravity = Vector2(0.0, -30.0 * k)
	p.initial_velocity_min = 30.0 * k
	p.initial_velocity_max = 75.0 * k
	p.scale_amount_min = 1.8 * k
	p.scale_amount_max = 3.0 * k

# --- Trümmer ---

static func _setup_debris(p: CPUParticles2D) -> void:
	p.lifetime = 0.8
	p.lifetime_randomness = 0.2
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.direction = Vector2.UP
	p.spread = 50.0
	p.angular_velocity_min = -420.0
	p.angular_velocity_max = 420.0
	p.angle_min = 0.0
	p.angle_max = 90.0
	# Erd- und Steinfarben, pro Würfel zufällig.
	var g := Gradient.new()
	g.set_color(0, Color(0.2, 0.15, 0.11))
	g.set_color(1, Color(0.44, 0.41, 0.38))
	g.add_point(0.45, Color(0.36, 0.26, 0.17))
	p.color_initial_ramp = g
	# Erst am Ende ausblenden.
	p.color_ramp = FxUtil.ramp(Color(1, 1, 1, 1), Color(1, 1, 1, 0), Color(1, 1, 1, 1), 0.7)

static func _apply_debris(p: CPUParticles2D, _dir: Vector2, opts: Dictionary) -> void:
	var s := _strength(opts)
	var k := sqrt(s)
	var r := float(opts.get("radius", 64.0))
	p.emission_sphere_radius = r * 0.2
	p.gravity = Vector2(0.0, 980.0)
	p.initial_velocity_min = 230.0 * k
	p.initial_velocity_max = 400.0 * k
	p.scale_amount_min = 0.8 * k
	p.scale_amount_max = 1.4 * k
