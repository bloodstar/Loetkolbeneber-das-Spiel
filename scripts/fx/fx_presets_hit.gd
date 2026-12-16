extends RefCounted

# Partikel-Vorlagen (hit) für fx_particles.gd. Siehe dort für das Format, Hilfen in fx_util.gd.
#
# Treffer am Eber (Player._flash_hit) und an Horden-Gegnern:
#   hit_sparks       Funkenkegel in Rückstoß-Richtung, Menge/Größe nach Wucht
#   hit_flash_cube   kurzer weißer Würfel-Blitz bei großen Treffern
#   hit_shield       blaue Splitter, wenn der Schild den Treffer abfängt
#   hit_fire         Glutfunken (steigen)
#   hit_frost        Eiskristalle (fallen)
#   hit_poison       grüne Tropfen (fallen)
#   hit_shock        gelbe Zacken-Funken (Blitz/Betäubung, sehr kurz)
#   hit_sparks_small kleiner Funkenkegel für Horden-Gegner (verzichtbar)
#
# Optionen: "scale" (Wucht, ~0.6..1.6), "arena" (bool: Draufsicht, weniger
# Schwerkraft). Die Menge steuert der Aufrufer über "count_mult".

const FxUtil := preload("res://scripts/fx/fx_util.gd")

## Schwerkraft in der Arena (Draufsicht) relativ zur Seitenansicht.
const ARENA_GRAVITY_MULT: float = 0.35

static func register(reg: Dictionary) -> void:
	reg["hit_sparks"] = {
		"amount": 16, "priority": 1, "z": 7,
		"setup": _setup_sparks,
		"apply": _apply_sparks,
	}
	reg["hit_sparks_small"] = {
		"amount": 6, "priority": 0, "z": 7,
		"setup": _setup_sparks,
		"apply": _apply_sparks,
	}
	reg["hit_flash_cube"] = {
		"amount": 4, "priority": 1, "min_level": 1, "z": 8,
		"setup": _setup_flash,
		"apply": _apply_flash,
	}
	reg["hit_shield"] = {
		"amount": 12, "priority": 1, "z": 7,
		"setup": _setup_shield,
		"apply": _apply_shield,
	}
	reg["hit_fire"] = {
		"amount": 9, "priority": 1, "z": 7,
		"setup": _setup_fire,
		"apply": _apply_element,
	}
	reg["hit_frost"] = {
		"amount": 8, "priority": 1, "z": 7,
		"setup": _setup_frost,
		"apply": _apply_element,
	}
	reg["hit_poison"] = {
		"amount": 8, "priority": 1, "z": 7,
		"setup": _setup_poison,
		"apply": _apply_element,
	}
	reg["hit_shock"] = {
		"amount": 14, "priority": 1, "z": 8,
		"setup": _setup_shock,
		"apply": _apply_element,
	}

# Richtung setzen; ohne Richtung fliegen die Teilchen rundum.
static func _aim(p: CPUParticles2D, dir: Vector2, spread: float) -> void:
	if dir.length_squared() > 0.0001:
		p.direction = dir.normalized()
		p.spread = spread
	else:
		p.direction = Vector2.UP
		p.spread = 180.0

static func _gravity(p: CPUParticles2D, opts: Dictionary) -> void:
	var g: float = float(p.get_meta("gravity_y", 0.0))
	if bool(opts.get("arena", false)):
		g *= ARENA_GRAVITY_MULT
	p.gravity = Vector2(0.0, g)

static func _scale_size(p: CPUParticles2D, opts: Dictionary, lo: float, hi: float) -> void:
	var s: float = clampf(float(opts.get("scale", 1.0)), 0.4, 2.0)
	p.scale_amount_min = lo * s
	p.scale_amount_max = hi * s

# --- Funkenkegel ---

static func _setup_sparks(p: CPUParticles2D) -> void:
	p.lifetime = 0.32
	p.lifetime_randomness = 0.45
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 3.0
	p.damping_min = 260.0
	p.damping_max = 420.0
	p.set_meta("gravity_y", 420.0)
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 1.0), Vector2(0.6, 0.8), Vector2(1.0, 0.15)])
	p.color_ramp = FxUtil.ramp(Color(1.0, 1.0, 0.92, 1.0), Color(0.95, 0.32, 0.08, 0.0),
			Color(1.0, 0.78, 0.25, 1.0), 0.35)

static func _apply_sparks(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	var s: float = clampf(float(opts.get("scale", 1.0)), 0.4, 2.0)
	_aim(p, dir, 26.0)
	p.initial_velocity_min = 150.0 + 60.0 * s
	p.initial_velocity_max = 260.0 + 140.0 * s
	_scale_size(p, opts, 0.3, 0.6)
	_gravity(p, opts)

# --- Weißer Würfel-Blitz ---

static func _setup_flash(p: CPUParticles2D) -> void:
	p.lifetime = 0.13
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 4.0
	p.spread = 180.0
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 40.0
	p.gravity = Vector2.ZERO
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 1.0), Vector2(0.4, 1.15), Vector2(1.0, 0.0)])
	p.color_ramp = FxUtil.ramp(Color(1.6, 1.6, 1.6, 1.0), Color(1.0, 0.95, 0.85, 0.0))

static func _apply_flash(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	_aim(p, dir, 70.0)
	_scale_size(p, opts, 1.1, 1.8)

# --- Schild-Splitter ---

static func _setup_shield(p: CPUParticles2D) -> void:
	p.lifetime = 0.5
	p.lifetime_randomness = 0.4
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 6.0
	p.damping_min = 160.0
	p.damping_max = 260.0
	p.set_meta("gravity_y", 380.0)
	p.angle_min = -45.0
	p.angle_max = 45.0
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 1.0), Vector2(0.7, 0.85), Vector2(1.0, 0.2)])
	p.color_ramp = FxUtil.ramp(Color(0.85, 0.97, 1.0, 1.0), Color(0.2, 0.45, 1.0, 0.0),
			Color(0.38, 0.72, 1.0, 1.0), 0.3)

static func _apply_shield(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	var s: float = clampf(float(opts.get("scale", 1.0)), 0.4, 2.0)
	_aim(p, dir, 55.0)
	p.initial_velocity_min = 90.0 + 40.0 * s
	p.initial_velocity_max = 190.0 + 90.0 * s
	_scale_size(p, opts, 0.45, 0.85)
	_gravity(p, opts)

# --- Elemente ---

static func _apply_element(p: CPUParticles2D, dir: Vector2, opts: Dictionary) -> void:
	# Elemente sprühen nur leicht in Schussrichtung, ihre Bewegung (steigen,
	# fallen, zucken) kommt aus der Vorlage.
	var lo: float = float(p.get_meta("size_lo", 0.4))
	var hi: float = float(p.get_meta("size_hi", 0.7))
	_aim(p, dir, float(p.get_meta("spread", 70.0)))
	_scale_size(p, opts, lo, hi)
	_gravity(p, opts)

static func _setup_fire(p: CPUParticles2D) -> void:
	p.lifetime = 0.75
	p.lifetime_randomness = 0.4
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 7.0
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 90.0
	p.damping_min = 10.0
	p.damping_max = 25.0
	p.set_meta("gravity_y", -230.0)
	p.set_meta("spread", 80.0)
	p.set_meta("size_lo", 0.3)
	p.set_meta("size_hi", 0.55)
	p.tangential_accel_min = -40.0
	p.tangential_accel_max = 40.0
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 1.0), Vector2(0.5, 0.8), Vector2(1.0, 0.1)])
	p.color_ramp = FxUtil.ramp(Color(1.0, 0.9, 0.45, 1.0), Color(0.6, 0.12, 0.04, 0.0),
			Color(1.0, 0.48, 0.1, 1.0), 0.35)

static func _setup_frost(p: CPUParticles2D) -> void:
	p.lifetime = 0.7
	p.lifetime_randomness = 0.3
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 8.0
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 130.0
	p.damping_min = 50.0
	p.damping_max = 90.0
	p.set_meta("gravity_y", 300.0)
	p.set_meta("spread", 90.0)
	p.set_meta("size_lo", 0.45)
	p.set_meta("size_hi", 0.8)
	p.angle_min = 0.0
	p.angle_max = 90.0
	p.angular_velocity_min = -180.0
	p.angular_velocity_max = 180.0
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 1.0), Vector2(0.75, 0.9), Vector2(1.0, 0.25)])
	p.color_ramp = FxUtil.ramp(Color(0.92, 1.0, 1.0, 1.0), Color(0.45, 0.75, 1.0, 0.0),
			Color(0.62, 0.9, 1.0, 1.0), 0.4)

static func _setup_poison(p: CPUParticles2D) -> void:
	p.lifetime = 0.65
	p.lifetime_randomness = 0.35
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 7.0
	p.initial_velocity_min = 50.0
	p.initial_velocity_max = 110.0
	p.damping_min = 40.0
	p.damping_max = 80.0
	p.set_meta("gravity_y", 420.0)
	p.set_meta("spread", 75.0)
	p.set_meta("size_lo", 0.45)
	p.set_meta("size_hi", 0.75)
	p.scale_amount_curve = FxUtil.curve([Vector2(0.0, 0.8), Vector2(0.3, 1.0), Vector2(1.0, 0.35)])
	p.color_ramp = FxUtil.ramp(Color(0.72, 1.0, 0.35, 1.0), Color(0.18, 0.5, 0.08, 0.0),
			Color(0.38, 0.88, 0.2, 1.0), 0.4)

static func _setup_shock(p: CPUParticles2D) -> void:
	p.lifetime = 0.2
	p.lifetime_randomness = 0.5
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 5.0
	p.initial_velocity_min = 260.0
	p.initial_velocity_max = 440.0
	p.damping_min = 900.0
	p.damping_max = 1500.0
	p.set_meta("gravity_y", 0.0)
	p.set_meta("spread", 180.0)
	p.set_meta("size_lo", 0.3)
	p.set_meta("size_hi", 0.55)
	# Starke Querbeschleunigung lässt die Funken zucken statt gerade zu fliegen.
	p.tangential_accel_min = -2600.0
	p.tangential_accel_max = 2600.0
	p.color_ramp = FxUtil.ramp(Color(1.0, 1.0, 0.85, 1.0), Color(1.0, 0.85, 0.1, 0.0),
			Color(1.0, 0.95, 0.3, 1.0), 0.3)
