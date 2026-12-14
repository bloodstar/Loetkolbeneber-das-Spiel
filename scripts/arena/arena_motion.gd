class_name ArenaMotion
extends RefCounted

# Bewegung im Arena-Modus. Player.gd ruft diese Funktionen nur auf, wenn
# ArenaMode.active ist. velocity bleibt die 2D-Bodengeschwindigkeit (x und y
# sind jetzt beide horizontal), die Höhe läuft über player.arena_z/arena_vz.

# Fußfläche relativ zur Kollisionsbox (etwas kleiner, damit man an Kanten
# nicht an Nachbarzellen "hängen" bleibt).
const FOOT_SCALE: float = 0.7
# Abgrund (Löcher, offener Kartenrand): Unter dieser Höhe steckt man im Loch,
# kann nicht mehr laufen oder springen und landet nirgends mehr.
const ABYSS_SLIP_Z: float = -4.0
# Abgrund wie die Gummiwand der Seitenansicht: So tief gefallen, prallt man
# ab, nimmt Schaden (über take_damage, also blockbar) und fliegt im Bogen
# zurück auf den nächsten Boden. Tot ist man nur, wenn die Treffer reichen.
const ABYSS_BOUNCE_Z: float = -40.0
const ABYSS_BOUNCE_DAMAGE: float = 15.0
# Scheitel des Rücksprungs über Bodenhöhe.
const ABYSS_BOUNCE_APEX: float = 60.0
const ABYSS_BOUNCE_MAX_SPEED: float = 900.0
# Notbremse: so tief (z. B. Rücksprung ins Nichts) -> zurück an die letzte
# sichere Stelle.
const ABYSS_RESCUE_Z: float = -400.0

static func foot_half(p: Player) -> Vector2:
	var half := Vector2(9, 11)
	if p.collision_shape and p.collision_shape.shape is RectangleShape2D:
		half = (p.collision_shape.shape as RectangleShape2D).size * 0.5
	return half * absf(p.scale.x) * FOOT_SCALE

## Schwerkraft auf die Höhe, Landen, Herunterfallen von Kanten und die
## passende Kollisionsmaske für die Höhen-Schichten.
static func vertical_step(p: Player, delta: float) -> void:
	var grid := ArenaMode.grid
	var pos := p.global_position
	var half := foot_half(p)
	var support := 0.0
	if grid:
		support = grid.support_height(pos, p.arena_z, half, ArenaMode.STEP_UP, ArenaMode.RAMP_SIDE_STEP)
		support = _abyss_support(p, grid, pos, support)
	if p.arena_grounded:
		# Kleine Absätze (Rampe abwärts) bleiben am Boden, höhere Kanten: fallen.
		if support < p.arena_z - ArenaMode.STEP_UP:
			# Über die Kante gelaufen: fallen.
			p.arena_grounded = false
			p.arena_vz = 0.0
		else:
			p.arena_z = support
			p.jumps_remaining = p.max_jumps
	if not p.arena_grounded:
		var grav := Player.GRAVITY * ArenaMode.Z_GRAVITY_MULT * p.gravity_mult
		# Standfläche aus der Höhe VOR dem Schritt: Auch bei schnellem Fall
		# wird eine durchquerte Oberkante sicher als Landung erkannt.
		if grid:
			support = grid.support_height(pos, maxf(p.arena_z, 0.0), half, 2.0)
			support = _abyss_support(p, grid, pos, support)
		p.arena_vz -= grav * delta
		p.arena_z += p.arena_vz * delta
		# Decke (Steg darüber): Kopf stößt an.
		if grid and p.arena_vz > 0.0:
			var ceil_z := grid.ceiling_height(pos, p.arena_z - p.arena_vz * delta, half)
			if p.arena_z + ArenaMode.BODY_H > ceil_z:
				p.arena_z = maxf(support, ceil_z - ArenaMode.BODY_H)
				p.arena_vz = 0.0
		if p.arena_z <= support and p.arena_vz <= 0.0:
			p.arena_z = support
			p.arena_vz = 0.0
			p.arena_grounded = true
			p.jumps_remaining = p.max_jumps
	var bounce_t: float = p.get_meta("abyss_bounce", 0.0)
	if bounce_t > 0.0:
		p.set_meta("abyss_bounce", bounce_t - delta)
		# Der Rücksprung hält seine Bahn: Treffer in der Luft machen Schaden,
		# lenken aber nicht zurück ins Loch.
		p.velocity = p.get_meta("abyss_bounce_v", p.velocity)
	if p.arena_grounded:
		p.set_meta("arena_safe_pos", pos)
		# Nach dem Rücksprung aus dem Abgrund stehen bleiben, statt mit dem
		# Flugtempo über schmale Stege gleich ins nächste Loch zu rutschen.
		if bounce_t != 0.0:
			p.velocity = Vector2.ZERO
		p.set_meta("abyss_bounce", 0.0)
	elif p.arena_z < ABYSS_RESCUE_Z:
		_rescue_from_abyss(p)
	elif p.arena_z < ABYSS_BOUNCE_Z and p.arena_vz < 0.0:
		_bounce_from_abyss(p)
	update_masks(p)

## Standfläche über einem Loch: keine (außer ein Block/Rampe ragt hinein).
## Wer schon unter Bodenhöhe ist, landet nirgends mehr.
static func _abyss_support(p: Player, grid: ArenaGrid, pos: Vector2, support: float) -> float:
	if p.arena_z < ABYSS_SLIP_Z:
		return -INF
	if support <= 0.0 and grid.hole_at(pos):
		return -INF
	return support

## true, solange der Spieler im Loch steckt (unter Bodenhöhe).
static func in_abyss(p: Player) -> bool:
	return p.arena_z < ABYSS_SLIP_Z and float(p.get_meta("abyss_bounce", 0.0)) <= 0.0

## Im Loch unten angekommen: Abprallen wie an der Gummiwand (Host/offline).
## Schaden geht über take_damage (Barriere/Schild blocken wie sonst), dann
## ein Bogen zurück auf die nächste Bodenkachel.
static func _bounce_from_abyss(p: Player) -> void:
	if p.is_replica or p.is_dead:
		return
	var grid := ArenaMode.grid
	var target := _nearest_floor(grid, p.global_position, p.get_meta("arena_safe_pos", p.global_position))
	var to := target - p.global_position
	var dir := to.normalized() if to.length_squared() > 1.0 else Vector2.UP
	if p.has_method("interrupt_rush"):
		p.interrupt_rush()
	NetFx.emit(p.get_parent(), "plasma", NetFx.with_sound({"p": p.global_position, "d": dir}, "bounce", 0.15, -2.0))
	Player.damage_with_cause(p, ABYSS_BOUNCE_DAMAGE, Vector2.ZERO, "abyss")
	if not is_instance_valid(p) or p.is_dead:
		return
	# Flugbahn: von der aktuellen Tiefe bis zum Scheitel und zurück auf 0.
	var grav := Player.GRAVITY * ArenaMode.Z_GRAVITY_MULT * p.gravity_mult
	var rise := ABYSS_BOUNCE_APEX - p.arena_z
	var vz := sqrt(2.0 * grav * rise)
	var t_flight := (vz + sqrt(2.0 * grav * ABYSS_BOUNCE_APEX)) / grav
	p.arena_vz = vz
	p.velocity = dir * minf(to.length() / maxf(t_flight, 0.05), ABYSS_BOUNCE_MAX_SPEED)
	p.set_meta("abyss_bounce", t_flight + 0.1)
	p.set_meta("abyss_bounce_v", p.velocity)

## Nächste Bodenkachel (kein Loch, kein hoher Block) um pos, sonst fallback.
static func _nearest_floor(grid: ArenaGrid, pos: Vector2, fallback: Vector2) -> Vector2:
	if grid == null:
		return fallback
	var c0 := grid.cell_of(pos)
	var best := fallback
	var best_d := INF
	for r in range(1, 9):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := c0 + Vector2i(dx, dy)
				if not grid.in_bounds(c) or grid.is_hole(c) or grid.top_at(c) > 0.0 or grid.ramps.has(c):
					continue
				var center := (Vector2(c) + Vector2(0.5, 0.5)) * grid.tile
				var d := center.distance_squared_to(pos)
				if d < best_d:
					best_d = d
					best = center
		if best_d < INF:
			return best
	return fallback

## Notbremse: an die letzte sichere Stelle zurück.
static func _rescue_from_abyss(p: Player) -> void:
	if p.is_replica or p.is_dead:
		return
	var safe: Vector2 = p.get_meta("arena_safe_pos", p.global_position)
	p.global_position = safe
	p.velocity = Vector2.ZERO
	p.arena_z = 0.0
	p.arena_vz = 0.0
	p.arena_grounded = true

static func update_masks(p: Player) -> void:
	p.collision_mask = ArenaMode.with_bands(p.collision_mask, ArenaMode.body_band_mask(p.arena_z))

## Sprung: am Boden voll, in der Luft mit Luftsprüngen (Karten) etwas schwächer.
static func jump(p: Player) -> void:
	if in_abyss(p):
		return
	if p.arena_grounded:
		p.arena_vz = -p.jump_force
		p.arena_grounded = false
		p._fx("sound", {"snd": ["jump", 0.08, 0.0], "x": p.player_index})
	elif p.jumps_remaining > 0:
		p.jumps_remaining -= 1
		p.arena_vz = -p.jump_force * 0.9
		p._fx("sound", {"snd": ["jump_air", 0.08, 0.0], "x": p.player_index})

## Sprungtaste losgelassen: Sprung abkürzen (wie in der Seitenansicht).
static func cut_jump(p: Player) -> void:
	if p.arena_vz > 0.0:
		p.arena_vz *= 0.5

## Laufen in 8 Richtungen. Gleiche Beschleunigung/Bremse wie die
## Seitenansicht, nur auf beiden Achsen.
static func apply_planar(p: Player, input: Vector2) -> void:
	if input.length() > 1.0:
		input = input.normalized()
	var spd := p._current_ground_speed()
	var accel := 0.25
	var decel := 0.2
	if not p.arena_grounded:
		accel = 0.18
		decel = 0.06
	# Rücksprung aus dem Abgrund: ballistisch, keine Steuerung.
	if float(p.get_meta("abyss_bounce", 0.0)) > 0.0:
		return
	# Im Loch: keine Steuerung mehr, nur Restschwung bremst aus.
	if in_abyss(p):
		p.velocity *= 0.8
		return
	var kb := p._knockback_control_scale()
	# Booster-Feld: ohne Eingabe weiter in Pfeilrichtung, Tempo hält länger.
	if p.boost_pad_timer > 0.0:
		if input == Vector2.ZERO:
			input = p.boost_pad_dir
		accel = maxf(accel, 0.35)
	if input != Vector2.ZERO:
		p.velocity = p.velocity.move_toward(input * spd, spd * accel * kb)
	else:
		p.velocity = p.velocity.move_toward(Vector2.ZERO, spd * decel * kb)

static func input_vector(p: Player) -> Vector2:
	return Vector2(
		Input.get_axis(p._act("left"), p._act("right")),
		Input.get_axis(p._act("up"), p._act("down"))
	)

## Abschusshöhe für Kugeln dieses Spielers.
static func muzzle_height(p: Player) -> float:
	return p.arena_z + ArenaMode.MUZZLE_H * clampf(absf(p.scale.x) / Player.BASE_CHARACTER_SCALE, 0.5, 2.0)
