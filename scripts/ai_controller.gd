class_name AIController
extends Node

@export var player: Player
var target: Player = null

# AI Parameters
var reaction_speed: float = 8.0
var aim_spread: float = 0.08
var combat_range: float = 300.0
var jump_cooldown: float = 0.0
var hazard_jump_cooldown: float = 0.0
var dash_decision_timer: float = 0.0
var shoot_decision_timer: float = 0.0
var block_decision_timer: float = 0.0

# Lava-Flucht: Kommt steigende Lava näher als LAVA_ALERT_DISTANCE, klettert
# der Bot Ebene für Ebene nach oben, statt dem Gegner hinterherzulaufen.
const LAVA_ALERT_DISTANCE: float = 520.0
const BODY_FOOT_OFFSET: float = 12.0
var _climb_route: Dictionary = {}
var _climb_replan_timer: float = 0.0
var _climb_airborne: bool = false
var _climb_mode: String = ""          # "lava", "target" oder leer
var _climb_start_y: float = 0.0
var _climb_air_jumped: bool = false
var _climb_blocked: Dictionary = {}     # Landezelle -> Restzeit in s
# Ab so viel Höhenunterschied (Füße) klettert der Bot zum Gegner hinauf.
const CLIMB_MIN_RISE: float = 60.0
const CLIMB_BLOCK_TIME: float = 4.0
const CLIMB_RETRY_TIME: float = 0.6
var _climb_retry_timer: float = 0.0
var _ground_target: Player = null
var _target_ground_y: float = INF

# Heiße Kartoffel: Ist der Bot das Ziel, schießt er auf den Teufel, um ihn
# weiterzugeben. Sonst hält er das Feuer zurück, wenn der Teufel in der
# Schusslinie schwebt, damit er ihn nicht aus Versehen übernimmt.
const DEVIL_PASS_RANGE: float = 560.0
const DEVIL_LINE_MARGIN: float = 34.0
var _devil: Dictionary = {}
var _devil_aim: Vector2 = Vector2.INF

# Schalter: Lohnt sich ein Hebel (Falltür unter dem Gegner, Laser auf ihm,
# Tür im Weg), schießt der Bot darauf; eine lohnende Bodenplatte in der Nähe
# läuft er an. Aktive Laser und Warnlinien meidet er.
const SWITCH_SCAN_TIME: float = 0.35
const SWITCH_SHOOT_RANGE: float = 620.0
const SWITCH_MIN_VALUE: float = 0.9
const LASER_ESCAPE_DIST: float = 70.0
var _switch_aim: Vector2 = Vector2.INF
# Gegnerische Vampir-Fledermäuse: Bots schießen bzw. schlagen sie ab, sobald
# eine nah genug ist (sie beißen sonst unbegrenzt weiter).
const BAT_AIM_RANGE: float = 340.0
var _bat_aim: Vector2 = Vector2.INF
var _plate_goal: Vector2 = Vector2.INF
var _switch_scan_timer: float = 0.0

# Durchbrechen: Liegen nur Felsen, Kisten, Kettenglieder oder zerstörbare
# Kacheln zwischen Bot und Gegner, schießt (bzw. schlägt) der Bot sich den Weg
# frei, statt davor stehen zu bleiben oder das Feuer einzustellen.
const FIRE_RANGE: float = 650.0
const FIRE_RANGE_BREAKABLE: float = 900.0
const LINE_SCAN_TIME: float = 0.2
const BREACH_PROBE: float = 40.0
const BREACH_STUCK_TIME: float = 0.45
const BREACH_HOLD: float = 0.6
const BREACH_BARREL_MIN_DIST: float = 150.0
enum ShotLine { CLEAR, BREAKABLE, SOLID }
var _target_line: int = ShotLine.CLEAR
var _line_scan_timer: float = 0.0
var _breach_aim: Vector2 = Vector2.INF
var _breach_timer: float = 0.0
var _breach_stuck: float = 0.0
var _breach_last_x: float = INF
var _breach_frame: int = -10

func _ready() -> void:
	if not player:
		player = get_parent() as Player

func _physics_process(delta: float) -> void:
	if not player or not is_instance_valid(player) or not player.is_bot:
		return
	# Während des Start-Countdowns oder eines Betäubungs-Effekts nicht eingreifen.
	if not player.can_control() or player.stun_timer > 0.0:
		return
	
	if jump_cooldown > 0.0:
		jump_cooldown -= delta
	if hazard_jump_cooldown > 0.0:
		hazard_jump_cooldown -= delta
	if dash_decision_timer > 0.0:
		dash_decision_timer -= delta
	if shoot_decision_timer > 0.0:
		shoot_decision_timer -= delta
	if block_decision_timer > 0.0:
		block_decision_timer -= delta
	
	# Ziel wählen: der nächstgelegene lebende Gegner (FFA-tauglich).
	# Unsichtbare Gegner (Powerup, Phantom) werden nicht anvisiert, außer sie
	# haben einen Köder stehen: auf den fällt der Bot herein.
	if not target or not is_instance_valid(target) or target.current_health <= 0.0 or _is_hidden(target) \
			or (_in_bush(target) and _find_nearest_opponent(false, false) != null):
		target = _find_nearest_opponent()
		# Niemand zu sehen: zum Gebüsch laufen, in dem sich jemand versteckt.
		if not target:
			target = _find_nearest_opponent(true)

	if not target or not is_instance_valid(target):
		return

	_update_devil_aim()
	_update_bat_aim()
	_update_switch_goal(delta)
	_update_target_line(delta)
	_handle_aim(delta)
	_handle_navigation(delta)
	_handle_combat(delta)

# Unsichtbar und ohne Köder: für den Bot nicht zu sehen.
func _is_hidden(p: Player) -> bool:
	return p.is_invisible() and p.get_lure_target() == p

# Im Gebüsch versteckt und der Bot steht nicht nah genug, um hineinzusehen.
const BUSH_SENSE_DIST: float = 110.0
func _in_bush(p: Player) -> bool:
	return p.is_concealed_from(player) and player.global_position.distance_to(p.global_position) > BUSH_SENSE_DIST

# Wohin der Bot zielt und läuft: der Köder des Ziels, falls einer steht.
func target_pos() -> Vector2:
	return target.get_lure_target().global_position

# Wohin der Bot läuft: in Challenges zum Ziel (Zone, Münze, Flagge), sonst
# zum Gegner. Gezielt wird weiter auf target_pos().
func nav_pos() -> Vector2:
	var goal := ChallengeDirector.bot_goal(player)
	return goal if goal != Vector2.INF else target_pos()

## include_bush: auch Gegner im Gebüsch (der Bot sucht dort, schießt aber
## erst, wenn er nah dran ist). set_opponent false = nur nachsehen.
func _find_nearest_opponent(include_bush: bool = false, set_opponent: bool = true) -> Player:
	var best: Player = null
	var best_dist := INF
	for p in get_tree().get_nodes_in_group("player"):
		if p == player or not is_instance_valid(p) or p.current_health <= 0.0 or _is_hidden(p):
			continue
		if not include_bush and _in_bush(p):
			continue
		if p.team_id == player.team_id:
			continue
		var d: float = player.global_position.distance_to(p.global_position)
		if d < best_dist:
			best_dist = d
			best = p
	if best and set_opponent:
		player.opponent = best
	return best

func _handle_aim(delta: float) -> void:
	var goal: Vector2 = target_pos()
	if _devil_aim != Vector2.INF:
		goal = _devil_aim
	elif _bat_aim != Vector2.INF:
		goal = _bat_aim
	elif _switch_aim != Vector2.INF:
		# Kleine Ziele: von der Waffe aus zielen, nicht von der Körpermitte,
		# sonst geht die Kugel knapp über den Hebel hinweg.
		goal = _switch_aim
		if player.muzzle != null:
			goal += player.global_position - player.muzzle.get_parent().global_position
	elif _breach_point() != Vector2.INF:
		# Hindernis direkt vor dem Bot: gerade hineinschießen (kurze Strecke,
		# kein Vorhalt für den Fall nötig).
		var dir := _breach_point() - player.global_position
		player.aim_direction = player.aim_direction.lerp(dir.normalized(), minf(1.0, reaction_speed * 2.0 * delta)).normalized()
		return
	var to_target = (_drop_compensated_aim_point(goal) - player.global_position).normalized()
	# Add slight noisy deviation
	var noise = Vector2(randf_range(-aim_spread, aim_spread), randf_range(-aim_spread, aim_spread))
	var desired_aim = (to_target + noise).normalized()
	player.aim_direction = player.aim_direction.lerp(desired_aim, reaction_speed * delta).normalized()

# Projektile fallen unter Schwerkraft. Der Bot zielt deshalb um den erwarteten
# Fall über das Ziel; die Flugzeit wird aus Entfernung und Schussgeschwindigkeit
# geschätzt und einmal nachgerechnet, weil der höhere Zielpunkt weiter weg liegt.
func _drop_compensated_aim_point(goal: Vector2) -> Vector2:
	var aim_point: Vector2 = goal
	if ArenaMode.active or LevelGenerator.zero_g:
		return aim_point # Kugeln fliegen in der Arena und im All flach
	var speed: float = maxf(player.bullet_speed, 1.0)
	var gravity: float = Bullet.BULLET_GRAVITY * maxf(0.0, player.projectile_gravity_mult)
	if gravity <= 0.0:
		return aim_point
	# Steht das Ziel klar höher, steigt die Kugel fast den ganzen Flug und
	# wird dabei stärker gebremst (Bullet.BULLET_RISE_GRAVITY_MULT).
	if goal.y < player.global_position.y - 72.0:
		gravity *= Bullet.BULLET_RISE_GRAVITY_MULT
	for i in range(2):
		var t: float = minf(player.global_position.distance_to(aim_point) / speed, 1.5)
		aim_point = goal + Vector2(0.0, -0.5 * gravity * t * t)
	return aim_point

func _devil_state() -> Dictionary:
	var main := player.get_parent()
	var manager = main.get("modifier_manager") if main != null else null
	if manager == null or not manager.has_method("get_devil_state"):
		return {}
	return manager.call("get_devil_state")

func _update_devil_aim() -> void:
	_devil_aim = Vector2.INF
	_devil = _devil_state()
	if _devil.is_empty() or bool(_devil["angry"]) or int(_devil["target_slot"]) != player.player_index:
		return
	var pos: Vector2 = _devil["pos"]
	if player.global_position.distance_to(pos) > DEVIL_PASS_RANGE:
		return
	var ray := PhysicsRayQueryParameters2D.create(player.global_position, pos, 1)
	ray.exclude = [player.get_rid()]
	if not player.get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
		return
	_devil_aim = pos

# Nächste gegnerische Fledermaus in Reichweite mit freier Schusslinie. Wird
# nur gewählt, wenn sie näher ist als das eigentliche Ziel; Nahkämpfer nehmen
# nur Fledermäuse in Schlagweite, damit sie nicht in die Luft hinterherlaufen.
func _update_bat_aim() -> void:
	_bat_aim = Vector2.INF
	if _devil_aim != Vector2.INF:
		return
	var range_limit := BAT_AIM_RANGE
	if player.is_melee:
		range_limit = player.get_melee_reach() * 1.1
	var target_dist := player.global_position.distance_to(target_pos()) if is_instance_valid(target) else INF
	var best: VampireBat = null
	var best_dist := minf(range_limit, target_dist)
	for node in get_tree().get_nodes_in_group(VampireBat.GROUP):
		var bat := node as VampireBat
		if bat == null or not bat.is_active() or bat.is_friendly_attacker(player):
			continue
		var d := player.global_position.distance_to(bat.global_position)
		if d >= best_dist or not _bat_line_clear(bat):
			continue
		best = bat
		best_dist = d
	if best == null:
		return
	# Fledermäuse sind schnell: etwas vorhalten.
	var lead := 0.0 if player.is_melee else best_dist / maxf(player.bullet_speed, 1.0)
	_bat_aim = best.global_position + best.velocity * minf(lead, 0.4)

func _bat_line_clear(bat: VampireBat) -> bool:
	if ArenaMode.active:
		return ArenaBot.has_line_of_sight(player, bat)
	var ray := PhysicsRayQueryParameters2D.create(player.global_position, bat.global_position, 1)
	ray.exclude = [player.get_rid()]
	return player.get_world_2d().direct_space_state.intersect_ray(ray).is_empty()

# true, wenn ein Schuss auf den Gegner den Teufel streifen und ihn so zum
# eigenen (wütenden) Ziel machen würde.
func _devil_in_line_of_fire() -> bool:
	if _devil.is_empty() or _devil_aim != Vector2.INF or bool(_devil["angry"]) \
			or int(_devil["target_slot"]) == player.player_index:
		return false
	var pos: Vector2 = _devil["pos"]
	var closest := Geometry2D.get_closest_point_to_segment(pos, player.global_position, target_pos())
	return closest.distance_to(pos) < DEVIL_LINE_MARGIN

## Dash, aber in der Arena nicht in ein Loch (Dash folgt der Laufrichtung).
func _bot_dash() -> void:
	if ArenaMode.active:
		var dir := player.velocity if player.velocity.length() > 20.0 else player.aim_direction
		if not ArenaBot.path_safe(player, dir, 200.0):
			return
	player.dash()

func _handle_navigation(_delta: float) -> void:
	# Während des kurzen Rückstoßfensters nicht sofort gegensteuern, damit
	# Treffer auch bei Bots sichtbar und spürbar bleiben.
	if player.knockback_timer > 0.0:
		return

	# Arena (Draufsicht): eigene Wegsuche im Höhenraster.
	if ArenaMode.active:
		ArenaBot.navigate(self, _delta)
		return
	# Weltraum: frei schweben, Asteroiden und Monstern ausweichen.
	if LevelGenerator.zero_g:
		_handle_space_navigation(_delta)
		return

	if _handle_lava_escape(_delta):
		return
	if _handle_zone_escape():
		return
	if _handle_autoscroll():
		return
	if _handle_laser_escape():
		return
	if _handle_plate_goal():
		return
	if _handle_target_climb(_delta):
		return

	var diff = nav_pos() - player.global_position
	var dist_x = diff.x
	var dist_y = diff.y
	var current_spd = player._current_ground_speed()
	var challenge_goal := ChallengeDirector.bot_goal(player) != Vector2.INF
	
	# Horizontal pursuit / spacing. Nahkämpfer gehen auf Schlagdistanz und
	# weichen bei wenig Leben nicht zurück.
	var move_input = 0.0
	var keep_range: float = player.get_melee_reach() * 0.6 if player.is_melee else combat_range
	if challenge_goal:
		keep_range = 14.0
	if abs(dist_x) > keep_range:
		move_input = signf(dist_x)
	elif not player.is_melee and abs(dist_x) < 80.0 and player.current_health < player.max_health * 0.4:
		# Low health kite away
		move_input = -signf(dist_x)
	else:
		# Strafe / reposition
		move_input = signf(dist_x) * 0.7
	
	# Stacheln früh erkennen und überspringen bzw. rechtzeitig abdrehen.
	move_input = _avoid_ground_hazards(move_input)
	player.velocity.x = move_toward(player.velocity.x, move_input * current_spd, current_spd * 0.2)

	# Fels/Kiste/Kette im Weg und Springen hilft nicht: hindurchschießen.
	var breaching := _update_breach(_delta, move_input)

	# Jumping logic
	if jump_cooldown <= 0.0 and not breaching:
		# Jump over walls
		if player.is_on_wall():
			player.jump()
			jump_cooldown = 0.4
		# Jump towards higher opponent
		elif dist_y < -60.0 and randf() < 0.05:
			player.jump()
			jump_cooldown = 0.5
		# Gegner deutlich tiefer: durch einen Einweg-Steg nach unten fallen.
		elif dist_y > 90.0 and absf(dist_x) < 260.0 and randf() < 0.04 and player.drop_through():
			jump_cooldown = 0.5
		# Random unpredictable platform hops
		elif randf() < 0.015:
			player.jump()
			jump_cooldown = 0.6

# --- Durchbrechen ---------------------------------------------------------------

## Hindernisse, die Schüsse und Schläge zerstören: Felsen (RockGrid-Chunks),
## Kisten, Kettenglieder, zerstörbare Kacheln, Druidenwände. Fässer nur mit
## Abstand (TNT).
func _is_breakable(collider: Object) -> bool:
	return is_breakable_obstacle(collider, player.global_position)

static func is_breakable_obstacle(collider: Object, from: Vector2) -> bool:
	if collider == null or not is_instance_valid(collider) or not (collider is Node):
		return false
	var node := collider as Node
	if node.has_method("hit_rock") or node.has_method("hit_crate") or node.has_method("hit_tile_at"):
		return true
	if node is SpecialTile:
		return not (node as SpecialTile).is_broken
	if node is ChainLink:
		return true
	if node is Barrel:
		return from.distance_to((node as Node2D).global_position) > BREACH_BARREL_MIN_DIST
	return false

## Was zwischen zwei Punkten liegt: frei, nur Zerstörbares oder feste Wand.
## Einweg-Stege zählen nicht (Kugeln fliegen von unten hindurch).
func _shot_line(from: Vector2, to: Vector2) -> int:
	var space := player.get_world_2d().direct_space_state
	var exclude: Array[RID] = [player.get_rid()]
	var result: int = ShotLine.CLEAR
	for i in range(10):
		var ray := PhysicsRayQueryParameters2D.create(from, to, 1)
		ray.exclude = exclude
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			return result
		var collider = hit.get("collider")
		if collider is Node and (collider as Node).is_in_group("one_way_platform"):
			exclude.append(hit["rid"])
			continue
		if _is_breakable(collider):
			result = ShotLine.BREAKABLE
			exclude.append(hit["rid"])
			continue
		return ShotLine.SOLID
	return result

func _update_target_line(delta: float) -> void:
	_line_scan_timer -= delta
	if _line_scan_timer > 0.0:
		return
	_line_scan_timer = LINE_SCAN_TIME * randf_range(0.8, 1.25)
	if ArenaMode.active or not is_instance_valid(target):
		_target_line = ShotLine.CLEAR
		return
	_target_line = _shot_line(player.global_position, target_pos())

## Erstes Hindernis in Laufrichtung (Brust- und Kniehöhe). Leer, wenn frei.
func _obstacle_ahead(dir: float) -> Dictionary:
	var space := player.get_world_2d().direct_space_state
	var half_w := 9.0 * player.scale.x
	for dy in [0.0, 7.0 * player.scale.y, -7.0 * player.scale.y, 10.5 * player.scale.y]:
		var from := player.global_position + Vector2(0.0, dy)
		var ray := PhysicsRayQueryParameters2D.create(from, from + Vector2(dir * (half_w + BREACH_PROBE), 0.0), 1)
		ray.exclude = [player.get_rid()]
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		var collider = hit.get("collider")
		if collider is Node and (collider as Node).is_in_group("one_way_platform"):
			continue
		return hit
	return {}

## Berührung des Körpers mit Zerstörbarem vorn oder über dem Kopf (aus der
## letzten Bewegung), z. B. eine zu niedrige Tunneldecke. Leer, wenn keine.
func _blocking_contact(dir: float) -> Dictionary:
	var best := {}
	var best_score := -INF
	for i in range(player.get_slide_collision_count()):
		var c := player.get_slide_collision(i)
		var collider := c.get_collider()
		if not _is_breakable(collider):
			continue
		var n := c.get_normal()
		if n.y < -0.7:
			continue # Boden, auf dem er steht
		var pos := c.get_position()
		var ahead := (pos.x - player.global_position.x) * dir
		if ahead < -4.0:
			continue
		var score := ahead - absf(pos.y - player.global_position.y) * 0.2
		if score > best_score:
			best_score = score
			best = {"position": pos, "collider": collider}
	return best

## Steht der Bot vor einem zerstörbaren Hindernis und kommt trotz Laufen und
## Springen nicht weiter, zielt er hinein und feuert (siehe _handle_combat).
## Liefert true, solange er durchbricht (dann nicht gegen die Wand springen).
func _update_breach(delta: float, move_input: float) -> bool:
	_breach_timer -= delta
	var dir := signf(move_input)
	# Nur wenn der Weg zum Gegner wirklich zu ist: Sieht der Bot ihn frei,
	# kämpft er normal weiter.
	if dir == 0.0 or _target_line == ShotLine.CLEAR or _devil_aim != Vector2.INF \
			or _bat_aim != Vector2.INF or _switch_aim != Vector2.INF:
		_end_breach()
		return false
	var x := player.global_position.x
	if _breach_last_x == INF or absf(x - _breach_last_x) > 10.0:
		_breach_last_x = x
		_breach_stuck = 0.0
	else:
		_breach_stuck += delta
	var hit := _obstacle_ahead(dir)
	if hit.is_empty() or not _is_breakable(hit.get("collider")):
		hit = _blocking_contact(dir)
	if hit.is_empty() or not _is_breakable(hit.get("collider")):
		_breach_aim = Vector2.INF
		_breach_timer = 0.0
		# Hängt in einer selbst geschossenen Mulde (Kante unter Fußhöhe):
		# hinüberhüpfen.
		if _breach_stuck >= BREACH_STUCK_TIME and player.is_on_floor() and jump_cooldown <= 0.0:
			player.jump()
			jump_cooldown = 0.4
			_breach_stuck = 0.0
		return false
	if _breach_stuck >= BREACH_STUCK_TIME:
		_breach_timer = BREACH_HOLD
	if _breach_timer <= 0.0:
		_breach_aim = Vector2.INF
		return false
	# Etwas hinter die Trefferstelle und knapp unter Körpermitte zielen: so
	# wird der Tunnel so hoch wie der Eber und der Boden bleibt eben.
	# Zielhöhe wechselt zwischen Kopf, Mitte und Füßen, damit der Tunnel so
	# hoch wird wie der Eber (ein Krater allein ist zu niedrig).
	var hit_pos: Vector2 = hit["position"]
	var heights := [-12.0, 0.0, 9.0, INF]
	var phase := int(Time.get_ticks_msec() / 300 + player.player_index) % heights.size()
	_breach_aim = Vector2(hit_pos.x + dir * 8.0, player.global_position.y + float(heights[phase % 3]) * player.scale.y)
	if float(heights[phase]) == INF:
		# Jeder vierte Schuss auf die Stelle, an der der Körper wirklich hängt
		# (Decke über dem Kopf, Kante an den Füßen).
		var contact := _blocking_contact(dir)
		if not contact.is_empty():
			_breach_aim = (contact["position"] as Vector2) + Vector2(dir * 6.0, 0.0)
	# Kommt er lange nicht vom Fleck: zwischendurch hüpfen (Stufe im Tunnel).
	if _breach_stuck >= BREACH_STUCK_TIME * 4.0 and player.is_on_floor() and jump_cooldown <= 0.0:
		player.jump()
		jump_cooldown = 0.6
		_breach_stuck = BREACH_STUCK_TIME
	_breach_frame = Engine.get_physics_frames()
	return true

## Durchbruchziel nur, solange die Navigation es diesen oder letzten Frame
## bestätigt hat (Lava-Flucht, Klettern usw. übernehmen sonst).
func _breach_point() -> Vector2:
	if _breach_aim == Vector2.INF or Engine.get_physics_frames() - _breach_frame > 1:
		return Vector2.INF
	return _breach_aim

func _end_breach() -> void:
	_breach_aim = Vector2.INF
	_breach_timer = 0.0
	_breach_stuck = 0.0
	_breach_last_x = INF

func _lava_y() -> float:
	var main := player.get_parent()
	if main == null or not main.has_method("get_lava_surface_y"):
		return INF
	return float(main.call("get_lava_surface_y"))

# Liefert true, solange der Bot vor der Lava flieht (Navigation übernommen).
func _handle_lava_escape(delta: float) -> bool:
	_tick_climb_blocked(delta)
	var lava_y := _lava_y()
	if lava_y == INF or lava_y - player.global_position.y > LAVA_ALERT_DISTANCE:
		if _climb_mode == "lava":
			_reset_climb()
		return false
	if _climb_mode != "lava":
		_reset_climb()
		_climb_mode = "lava"
	return _run_climb(delta, INF)

# Gegner steht eine Ebene höher: über Einweg-Stege (von unten durchspringen)
# oder Plattform-Enden zu ihm hinaufklettern, statt nur zufällig zu hüpfen.
func _handle_target_climb(delta: float) -> bool:
	_climb_retry_timer -= delta
	var feet := _feet()
	# Springt der Gegner nur kurz hoch, zählt seine letzte Standhöhe.
	var challenge_goal := ChallengeDirector.bot_goal(player)
	if challenge_goal != Vector2.INF:
		# Ziele der Challenge schweben knapp über einer Standfläche.
		_ground_target = null
		_target_ground_y = challenge_goal.y + 28.0
	elif target != _ground_target or target.is_on_floor() or _target_ground_y == INF:
		_ground_target = target
		_target_ground_y = target_pos().y + BODY_FOOT_OFFSET * target.scale.y
	var above := feet.y - _target_ground_y
	if _climb_mode == "target":
		# Laufenden Sprung zu Ende führen; am Boden neu entscheiden.
		if not player.is_on_floor():
			return _run_climb(delta, nav_pos().x)
		if above < CLIMB_MIN_RISE * 0.5:
			_reset_climb()
			return false
	elif above < CLIMB_MIN_RISE or not player.is_on_floor() or _climb_retry_timer > 0.0:
		return false
	if _climb_mode != "target":
		_reset_climb()
		_climb_mode = "target"
	if not _run_climb(delta, nav_pos().x):
		# Kein Weg nach oben: kurz normal weiterkämpfen, dann neu suchen.
		_reset_climb()
		_climb_retry_timer = CLIMB_RETRY_TIME
		return false
	return true

func _feet() -> Vector2:
	# Heldengröße skaliert den Körper (18 x 22 px Grundmaß).
	return player.global_position + Vector2(0.0, BODY_FOOT_OFFSET * player.scale.y)

func _reset_climb() -> void:
	_climb_route = {}
	_climb_airborne = false
	_climb_mode = ""
	_climb_replan_timer = 0.0

func _tick_climb_blocked(delta: float) -> void:
	for key in _climb_blocked.keys():
		_climb_blocked[key] = float(_climb_blocked[key]) - delta
		if float(_climb_blocked[key]) <= 0.0:
			_climb_blocked.erase(key)

# Höchste Kachelzahl, die der Bot mit Sprung (und Doppelsprung) schafft.
func _climb_max_rise() -> int:
	var grav := 980.0 * maxf(player.gravity_mult, 0.05)
	var v0 := absf(player.jump_force)
	var height := v0 * v0 / (2.0 * grav)
	if player.max_jumps > 0:
		var v1 := v0 * 0.9
		# Doppelsprung kurz vor dem Scheitel: nicht ganz die volle Höhe.
		height += v1 * v1 / (2.0 * grav) * 0.85 * float(player.max_jumps)
	return clampi(int(floor((height - 10.0) / 36.0)), 2, 6)

# Führt eine Kletterroute aus (gemeinsam für Lava-Flucht und Gegner oben).
# prefer_x != INF bevorzugt Landeplätze nahe diesem x. false = kein Weg.
func _run_climb(delta: float, prefer_x: float) -> bool:
	var main := player.get_parent()
	var level = main.get("level_generator") if main != null else null
	if level == null or not level.has_method("find_climb_route"):
		return false

	var feet := _feet()
	var speed := player.move_speed
	_climb_replan_timer -= delta
	if player.is_on_floor():
		if _climb_airborne:
			_climb_airborne = false
			# Sprung misslungen (wieder auf der Startebene gelandet): diese
			# Landezelle kurz meiden, sonst springt der Bot ewig dagegen.
			if absf(feet.y - _climb_start_y) < 12.0 and _climb_route.has("cell"):
				_climb_blocked[_climb_route["cell"]] = CLIMB_BLOCK_TIME
				_climb_route = {}
		if _climb_route.is_empty() or _climb_replan_timer <= 0.0:
			var max_rise := 4 if prefer_x == INF else _climb_max_rise()
			_climb_route = level.call("find_climb_route", feet, prefer_x, max_rise, _climb_blocked)
			_climb_replan_timer = 0.35
		if _climb_route.is_empty():
			# Kein Weg nach oben bekannt (z. B. schon auf dem Gipfel): normal
			# weiterkämpfen, aber nicht nach unten Richtung Lava laufen.
			return false
		var takeoff_x := float(_climb_route["takeoff_x"])
		var dx := takeoff_x - player.global_position.x
		if bool(_climb_route.get("pad", false)):
			player.velocity.x = move_toward(player.velocity.x, signf(dx) * speed, speed * 0.25)
			return true
		if absf(dx) > 8.0:
			player.velocity.x = move_toward(player.velocity.x, clampf(dx / 30.0, -1.0, 1.0) * speed, speed * 0.3)
		else:
			player.velocity.x = 0.0
			player.jump()
			_climb_start_y = feet.y
			_climb_airborne = true
			_climb_air_jumped = false
		return true

	# In der Luft: erst steigen, bis die Füße über der Zielkante sind, dann
	# auf die Plattform hinübersteuern.
	if _climb_route.is_empty():
		return true
	var land_y := float(_climb_route["land_y"])
	var target_x := float(_climb_route["land_x"])
	# Reicht der erste Sprung nicht bis über die Kante: Doppelsprung am Scheitel.
	if _climb_airborne and not _climb_air_jumped and player.velocity.y > -60.0 \
			and feet.y > land_y - 4.0 and player.jumps_remaining > 0 \
			and not bool(_climb_route.get("pad", false)):
		player.jump()
		_climb_air_jumped = true
	if bool(_climb_route.get("pad", false)):
		# Erst im Schacht steigen, kurz vor dem Scheitel zur Landefläche.
		if player.velocity.y < -220.0:
			target_x = float(_climb_route["takeoff_x"])
	elif feet.y > land_y - 2.0 and _climb_route.has("edge_x"):
		# Noch unter der Kante: nur so weit hinüber, dass der Kopf nicht von
		# unten gegen die Plattform stößt.
		var dir := float(_climb_route["dir"])
		var safe_x := float(_climb_route["edge_x"]) + dir * (9.0 * player.scale.x + 4.0)
		if (player.global_position.x - safe_x) * dir < 0.0:
			target_x = safe_x
		else:
			target_x = player.global_position.x if absf(player.global_position.x - safe_x) < 4.0 else safe_x
	var ax := target_x - player.global_position.x
	player.velocity.x = move_toward(player.velocity.x, clampf(ax / 24.0, -1.0, 1.0) * speed, speed * 0.35)
	return true

const ZONE_SAFE_MARGIN: float = 30.0

func _zone_state() -> Dictionary:
	var main := player.get_parent()
	var manager = main.get("modifier_manager") if main != null else null
	if manager == null or not manager.has_method("get_zone_state"):
		return {}
	return manager.call("get_zone_state")

# Modifier "Zone": Außerhalb oder knapp am Rand läuft der Bot zur Kreismitte
# statt zum Gegner. Schießen läuft in _handle_combat weiter.
func _handle_zone_escape() -> bool:
	var zone := _zone_state()
	if zone.is_empty():
		return false
	var center: Vector2 = zone["center"]
	var radius := float(zone["radius"])
	if player.global_position.distance_to(center) < radius - ZONE_SAFE_MARGIN:
		return false
	var speed := player.move_speed
	var dx := center.x - player.global_position.x
	var move_input := signf(dx) if absf(dx) > 12.0 else 0.0
	move_input = _avoid_ground_hazards(move_input)
	player.velocity.x = move_toward(player.velocity.x, move_input * speed, speed * 0.25)
	if jump_cooldown <= 0.0 and (player.is_on_wall() or center.y < player.global_position.y - 60.0):
		player.jump()
		jump_cooldown = 0.45
	return true

# --- Autoscroll & Weltraum ---------------------------------------------------

const SCROLL_BEHIND_FRACTION: float = 0.12
const SPACE_PREFERRED_MIN: float = 220.0
const SPACE_PREFERRED_MAX: float = 430.0
const SPACE_HAZARD_RANGE: float = 150.0
const SPACE_EDGE_MARGIN: float = 130.0

## Autoscroll: Liegt der Bot zu weit hinten im Fenster, läuft er nach vorn
## und springt über Gruben und Wände, statt dem Gegner zu folgen.
func _handle_autoscroll() -> bool:
	var s := AutoScroll.current
	if s == null or not is_instance_valid(s) or not s.running:
		return false
	if s.relative_x(player.global_position.x) > -s.window_w * SCROLL_BEHIND_FRACTION:
		return false
	var speed := player.move_speed
	var move_input := _avoid_ground_hazards(s.dir)
	player.velocity.x = move_toward(player.velocity.x, move_input * speed, speed * 0.25)
	if jump_cooldown <= 0.0 and player.is_on_floor() and (player.is_on_wall() or _gap_ahead(s.dir)):
		player.jump()
		jump_cooldown = 0.35
	elif jump_cooldown <= 0.0 and player.is_on_wall():
		player.jump()
		jump_cooldown = 0.35
	return true

## Kein Boden kurz vor dem Bot (Grube).
func _gap_ahead(facing: float) -> bool:
	var space := player.get_world_2d().direct_space_state
	var from := player.global_position + Vector2(facing * 46.0, 0.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 140.0), 1)
	query.exclude = [player.get_rid()]
	return space.intersect_ray(query).is_empty()

## Bots in Schwerelosigkeit: Abstand zum Ziel halten, seitlich kreisen,
## Asteroiden, Monstern und dem Kartenrand ausweichen. Schubstoß bei
## naher Gefahr.
func _handle_space_navigation(delta: float) -> void:
	var pos := player.global_position
	var to_target := target.global_position - pos
	var dist := to_target.length()
	var strafe := 1.0 if int(Time.get_ticks_msec() / 1700 + player.player_index) % 2 == 0 else -1.0
	var dir := Vector2.ZERO
	if dist > SPACE_PREFERRED_MAX:
		dir = to_target.normalized()
	elif dist < SPACE_PREFERRED_MIN or player.current_health < player.max_health * 0.35:
		dir = -to_target.normalized() + to_target.orthogonal().normalized() * strafe * 0.5
	else:
		dir = to_target.orthogonal().normalized() * strafe + to_target.normalized() * 0.1
	var s := AutoScroll.current
	if s != null and is_instance_valid(s) and s.running:
		var rel := s.relative_x(pos.x)
		if rel < -s.window_w * SCROLL_BEHIND_FRACTION:
			dir = Vector2(s.dir, 0.0) * 1.5 + dir * 0.3
		elif rel > s.window_w * 0.3:
			dir += Vector2(-s.dir, 0.0)
	var danger := 0.0
	for node in get_tree().get_nodes_in_group("space_hazard"):
		var hazard := node as Node2D
		if hazard == null or not is_instance_valid(hazard):
			continue
		var away := pos - hazard.global_position
		var reach := SPACE_HAZARD_RANGE + float(hazard.get("hazard_radius") if hazard.get("hazard_radius") != null else 30.0)
		var d := away.length()
		if d < reach and d > 0.01:
			var w := 1.0 - d / reach
			dir += away / d * w * 2.2
			danger = maxf(danger, w)
	var map_px := Vector2(float(LevelGenerator.map_w), float(LevelGenerator.map_h)) * LevelGenerator.TILE_SIZE
	if pos.x < SPACE_EDGE_MARGIN:
		dir.x += 1.5
	elif pos.x > map_px.x - SPACE_EDGE_MARGIN:
		dir.x -= 1.5
	if pos.y < SPACE_EDGE_MARGIN:
		dir.y += 1.5
	elif pos.y > map_px.y - SPACE_EDGE_MARGIN:
		dir.y -= 1.5
	if player.is_on_wall() or player.is_on_floor() or player.is_on_ceiling():
		dir += player.get_wall_normal() * 0.5 if player.is_on_wall() else Vector2.ZERO
	dir = dir.normalized() if dir.length() > 0.01 else Vector2.ZERO
	SpaceMotion.apply_thrust(player, dir, delta)
	if jump_cooldown <= 0.0 and danger > 0.55 and player.jumps_remaining > 0:
		player.velocity = player.velocity.move_toward(dir * player.move_speed, player.move_speed)
		player.jump()
		jump_cooldown = 0.9

# Sucht den nächsten Bodenstachel in Laufrichtung. Die KI springt rechtzeitig
# darüber; falls das nicht mehr möglich ist, weicht sie zurück.
func _avoid_ground_hazards(move_input: float) -> float:
	var facing := signf(move_input)
	if facing == 0.0:
		facing = signf(target_pos().x - player.global_position.x)
	if facing == 0.0:
		facing = 1.0

	var nearest_dist := 130.0
	var nearest_found := false
	for hazard in get_tree().get_nodes_in_group("hazard_spike"):
		if not is_instance_valid(hazard):
			continue
		var hazard_node := hazard as Node2D
		if hazard_node == null:
			continue
		var diff: Vector2 = hazard_node.global_position - player.global_position
		# Nur Hindernisse auf derselben Ebene berücksichtigen.
		if absf(diff.y) > 70.0:
			continue
		# Stacheln hinter dem Spieler ignorieren, direkt darunter aber erkennen.
		if absf(diff.x) > 18.0 and signf(diff.x) != facing:
			continue
		var dist_x := absf(diff.x)
		if dist_x < nearest_dist:
			nearest_dist = dist_x
			nearest_found = true

	if not nearest_found:
		return move_input

	if player.is_on_floor() and hazard_jump_cooldown <= 0.0 and nearest_dist < 115.0:
		player.jump()
		hazard_jump_cooldown = 0.7
		# Bei einem bereits fast erreichten Stachel zusätzlich vom Hindernis
		# wegspringen, statt weiter hineinzulaufen.
		if nearest_dist < 48.0:
			return -facing
		return move_input

	# Kein Sprung mehr möglich: von einem sehr nahen Stachel weggehen.
	if nearest_dist < 48.0 and player.is_on_floor():
		return -facing

	return move_input

func _handle_combat(_delta: float) -> void:
	var dist = player.global_position.distance_to(target_pos())
	var hero_id: String = Global.get_player_hero_id(player.player_index)
	
	# Hauptangriff: Fernkämpfer schießen, Nahkämpfer schlagen in Reichweite.
	var breach := _breach_point()
	if player.is_melee:
		var swing_dist: float = dist
		if _bat_aim != Vector2.INF:
			swing_dist = player.global_position.distance_to(_bat_aim)
		elif breach != Vector2.INF:
			swing_dist = player.global_position.distance_to(breach)
		if player.melee_cooldown_timer <= 0.0 and swing_dist < player.get_melee_reach() and randf() < 0.5:
			player.attack()
	elif shoot_decision_timer <= 0.0:
		# Schnellere Klassen sollen ihre höhere Feuerrate auch als Bots nutzen.
		shoot_decision_timer = maxf(0.06, player.fire_rate_cooldown * randf_range(1.0, 2.0))
		var shot_dist: float = dist
		if _devil_aim != Vector2.INF:
			shot_dist = player.global_position.distance_to(_devil_aim)
		elif _bat_aim != Vector2.INF:
			shot_dist = player.global_position.distance_to(_bat_aim)
		elif _switch_aim != Vector2.INF:
			shot_dist = player.global_position.distance_to(_switch_aim)
		elif breach != Vector2.INF:
			shot_dist = player.global_position.distance_to(breach)
		# Arena: Kisten und Felsen in der Schusslinie halten das Feuer nicht
		# auf, die Kugel räumt sie weg.
		var line_clear := not ArenaMode.active or _devil_aim != Vector2.INF or _bat_aim != Vector2.INF \
			or ArenaBot.has_fire_line(player, target)
		# Gegner im Gebüsch: erst schießen, wenn der Bot nah genug ist.
		var bush_blind := _in_bush(target) and _devil_aim == Vector2.INF and _switch_aim == Vector2.INF \
			and _bat_aim == Vector2.INF and breach == Vector2.INF
		# Nur Zerstörbares zwischen Bot und Gegner: auch auf größere Distanz
		# draufhalten, die Kugeln brechen den Weg frei.
		var fire_range := FIRE_RANGE
		if breach != Vector2.INF or _target_line == ShotLine.BREAKABLE:
			fire_range = FIRE_RANGE_BREAKABLE
		if shot_dist < fire_range and line_clear and not bush_blind and not _devil_in_line_of_fire():
			player.attack()
	
	# Dash: Fernkämpfer weichen aus, Nahkämpfer schließen damit die Lücke.
	if dash_decision_timer <= 0.0:
		dash_decision_timer = randf_range(1.5, 3.0)
		if hero_id == "zeitschlaeger":
			# Rückspul lohnt sich, wenn viel Schaden zurückkäme oder es eng wird.
			if player.zeit_rewind_heal_amount() >= 25.0 or (player.current_health < player.max_health * 0.35 and randf() < 0.6):
				player.dash()
		elif player.is_melee:
			if dist > player.get_melee_reach() * 1.2 and dist < 420.0 and randf() < 0.7:
				_bot_dash()
		elif dist < 150.0 or (player.current_health < player.max_health * 0.5 and randf() < 0.6):
			_bot_dash()

	# Standard-Block: bei Druck oder niedriger HP gelegentlich hochhalten.
	if block_decision_timer <= 0.0:
		block_decision_timer = randf_range(0.8, 1.6)
		if dist < 380.0 and (player.current_health < player.max_health * 0.7 or randf() < 0.30):
			player.start_block()
		# Minenleger: auch ohne Druck ab und zu blocken, um Minen zu legen.
		elif player.block_mine and player.is_on_floor() and randf() < 0.35:
			player.start_block()

	# Ulti: einsetzen, sobald der Gegner in sinnvoller Nähe ist.
	if player.has_ult() and player.ult_timer <= 0.0 and randf() < 0.05:
		var ult_range := 450.0
		match hero_id:
			"klinge":
				ult_range = 200.0
			"spore":
				ult_range = 260.0
			"druid":
				ult_range = 400.0
			"zeitschlaeger":
				ult_range = 260.0
			"bastion":
				# Festung bei Druck oder wenig Leben.
				ult_range = 420.0 if player.current_health < player.max_health * 0.6 else 220.0
		if dist < ult_range:
			# Meteorschauer und Singularität landen auf dem Gegner.
			if player.has_targeted_ult() and is_instance_valid(target):
				player.use_ultimate(target_pos())
			else:
				player.use_ultimate()

	# Ability Usage
	if player.ability_timer <= 0.0:
		var wants: bool = dist < 220.0 or player.current_health < player.max_health * 0.6
		match hero_id:
			"volt":
				# Kugelblitz dem Gegner in den Weg schicken.
				wants = dist < 380.0
			"phantom":
				# Köder zum Anschleichen oder zum Entkommen.
				wants = dist < 320.0
			"vampire":
				# Blutgeschosse mit mindestens 3 Kugeln im Vorrat (oder vollem
				# Vorrat bzw. in Not) auf einen Gegner in Reichweite.
				wants = is_instance_valid(target) and dist < 700.0 and player.vampire_orbs > 0 \
					and (player.vampire_orbs >= 3 or player.current_health < player.max_health * 0.4)
			"vampire_melee":
				# Blutbersten erst mit genug Schild und nah am Gegner.
				wants = player.current_shield >= 30.0 and dist < Player.VAMP_MELEE_BURST_RADIUS * 0.85
			"nova":
				wants = dist < 160.0
			"spore":
				wants = dist < 240.0
			"klinge":
				wants = dist < 300.0 and dist > player.get_melee_reach()
			"bastion":
				wants = dist < Player.BASTION_HOOK_RANGE * player.ability_range_mult * 0.9 \
					and dist > player.get_melee_reach() * 1.3 and _hook_line_clear()
			"flocke":
				# Gletscherlanze, sobald der Gegner in Reichweite des Strahls ist.
				wants = dist < Player.FLOCKE_LANCE_RANGE * player.ability_range_mult * 0.85
			"zeitschlaeger":
				# Zeitblase mitten im Nahkampf aufziehen.
				wants = dist < Player.ZEIT_BUBBLE_RADIUS * player.ability_radius_mult * 0.8
		if wants:
			# Giftpilz-Bots werfen den Pilz direkt vor den Gegner.
			if hero_id == "spore" and is_instance_valid(target):
				player.use_ability(target_pos())
			else:
				if hero_id == "bastion":
					# Der Haken fliegt gerade: direkt (mit Vorhalt) zielen statt
					# mit der trägen Schussausrichtung.
					player.aim_direction = _hook_lead_dir()
				player.use_ability()

# Bastions Magnethaken: freie Linie zum Ziel (Einweg-Stege zählen nicht).
func _hook_line_clear() -> bool:
	if not is_instance_valid(target):
		return false
	if ArenaMode.active:
		return ArenaBot.has_line_of_sight(player, target)
	var ray := PhysicsRayQueryParameters2D.create(player.global_position, target.global_position, 1)
	ray.exclude = [player.get_rid()]
	var hit := player.get_world_2d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return true
	var collider = hit.get("collider")
	return collider is Node and (collider as Node).is_in_group("one_way_platform")

# Zielrichtung mit Vorhalt: dorthin, wo das Ziel beim Eintreffen des Hakens ist.
func _hook_lead_dir() -> Vector2:
	var goal := target_pos()
	var flight := player.global_position.distance_to(goal) / Player.BASTION_HOOK_SPEED
	if is_instance_valid(target):
		goal += target.velocity * flight
	var dir := goal - player.global_position
	return dir.normalized() if dir.length_squared() > 1.0 else player.aim_direction

# --- Schalter ------------------------------------------------------------------

func _switch_network() -> SwitchNetwork:
	var main := player.get_parent()
	var level = main.get("level_generator") if main != null else null
	if level == null or not is_instance_valid(level):
		return null
	return level.get("switch_network") as SwitchNetwork

func _update_switch_goal(delta: float) -> void:
	if ArenaMode.active:
		_switch_aim = Vector2.INF
		_plate_goal = Vector2.INF
		return
	_switch_scan_timer -= delta
	if _switch_scan_timer > 0.0:
		return
	_switch_scan_timer = SWITCH_SCAN_TIME * randf_range(0.8, 1.3)
	_switch_aim = Vector2.INF
	_plate_goal = Vector2.INF
	var net := _switch_network()
	if net == null:
		return
	var best_score := -INF
	var best_plate := -INF
	var space := player.get_world_2d().direct_space_state
	for sw in net.get_switches():
		var value := float(sw.bot_value(player, target))
		if value < SWITCH_MIN_VALUE:
			continue
		var point: Vector2 = sw.get_aim_point()
		var d := player.global_position.distance_to(point)
		if sw.kind == "lever":
			if d > SWITCH_SHOOT_RANGE:
				continue
			var ray := PhysicsRayQueryParameters2D.create(player.global_position, point, 1)
			ray.exclude = [player.get_rid()]
			if not space.intersect_ray(ray).is_empty():
				continue
			var score := value - d / 600.0
			if score > best_score:
				best_score = score
				_switch_aim = point
		else:
			var dy := point.y - (player.global_position.y + BODY_FOOT_OFFSET * player.scale.y)
			if absf(point.x - player.global_position.x) > 340.0 or absf(dy) > 50.0:
				continue
			var plate_score := value - d / 400.0
			if plate_score > best_plate:
				best_plate = plate_score
				_plate_goal = point

## Läuft zu einer lohnenden Bodenplatte (gleiche Ebene, nicht zu weit).
func _handle_plate_goal() -> bool:
	if _plate_goal == Vector2.INF or not player.is_on_floor():
		return false
	var dx := _plate_goal.x - player.global_position.x
	if absf(dx) < 10.0:
		player.velocity.x = move_toward(player.velocity.x, 0.0, player.move_speed * 0.3)
		return true
	var move_input := _avoid_ground_hazards(signf(dx))
	player.velocity.x = move_toward(player.velocity.x, move_input * player.move_speed, player.move_speed * 0.25)
	if player.is_on_wall() and jump_cooldown <= 0.0:
		player.jump()
		jump_cooldown = 0.4
	return true

## Weicht aktiven Lasern und Warnlinien aus: von senkrechten Strahlen
## seitlich weg, aus waagrechten zum näheren Ende hinaus (und hoch, wenn der
## Strahl unter dem Bot liegt).
func _handle_laser_escape() -> bool:
	var pos := player.global_position
	for laser in get_tree().get_nodes_in_group("switch_laser"):
		if not is_instance_valid(laser) or not laser.is_dangerous():
			continue
		if laser.distance_to(pos) > LASER_ESCAPE_DIST:
			continue
		var a: Vector2 = laser.point_a
		var b: Vector2 = laser.point_b
		var dir := (b - a).normalized()
		var speed := player.move_speed
		var move_input := 0.0
		if absf(dir.y) > 0.7:
			var closest := Geometry2D.get_closest_point_to_segment(pos, a, b)
			move_input = signf(pos.x - closest.x)
			if move_input == 0.0:
				move_input = 1.0 if randf() < 0.5 else -1.0
		else:
			var to_a := absf(pos.x - a.x)
			var to_b := absf(pos.x - b.x)
			move_input = signf((a.x if to_a < to_b else b.x) - pos.x)
			var beam_y := Geometry2D.get_closest_point_to_segment(pos, a, b).y
			if beam_y > pos.y and player.is_on_floor() and jump_cooldown <= 0.0:
				player.jump()
				jump_cooldown = 0.4
		move_input = _avoid_ground_hazards(move_input)
		player.velocity.x = move_toward(player.velocity.x, move_input * speed, speed * 0.3)
		return true
	return false
