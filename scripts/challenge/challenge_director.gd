class_name ChallengeDirector
extends Node2D

# Läuft eine Challenge-Runde (ChallengeDefs). Der Host simuliert Ziel, Zeit,
# Wertung und Respawns; Clients spiegeln den Zustand aus dem Snapshot
# ("challenge") und zeichnen dieselben Markierungen. Ein Kind pro Runde von
# Main, Gruppe "round_effect" (wird beim Rundenstart entfernt).
#
# Wertung: pro Team (in FFA ist jeder Slot sein eigenes Team, siehe
# Global.get_team_for_slot). Wer die Challenge gewinnt, bekommt über
# Main.challenge_finished() die normalen Rundenpunkte. Kills bringen nur 25 % (Global.current_kill_points).

const SLOT_COLORS: Array[Color] = [
	Color(1.0, 0.42, 0.42), Color(0.42, 0.7, 1.0), Color(0.5, 0.95, 0.5),
	Color(1.0, 0.85, 0.35), Color(0.85, 0.55, 1.0), Color(1.0, 0.6, 0.25),
]
## Rennen: Tor zählt, wenn die Körpermitte im Rechteck ist.
const RACE_RESPAWN_JITTER: float = 26.0
## Zufällige Respawns: Mindestabstand zu lebenden Gegnern und zur Hügel-Zone.
const RESPAWN_MIN_ENEMY_DIST: float = 220.0
const RESPAWN_ZONE_MARGIN: float = 48.0
# Powerup-Kisten auf der Strecke (Karten-Key "powerup_spots"): nach dem
# Einsammeln wächst an derselben Stelle nach RACE_POWERUP_RESPAWN s ein neues.
# Turbo kommt nur hier vor und ist häufiger als jedes einzelne andere Powerup.
const RACE_POWERUP_RESPAWN: float = 7.0
const RACE_TURBO_CHANCE: float = 0.4
## Hügel: Radius der Zone (Seitenansicht kleiner, dort steht man auf einer Plattform).
const HILL_RADIUS_SIDE: float = 96.0
const HILL_RADIUS_ARENA: float = 118.0
## Hügel wandert langsam (px/s) Kachel für Kachel über begehbaren Boden.
## HILL_KEEP_DIR: Chance, an einer Kachel die bisherige Richtung zu halten.
const HILL_WANDER_SPEED_SIDE: float = 20.0
const HILL_WANDER_SPEED_ARENA: float = 26.0
const HILL_KEEP_DIR: float = 0.8
## Draufsicht: größter Höhenunterschied zwischen Nachbarkacheln ohne Rampe.
const HILL_FLAT_STEP: float = 12.0
## Bällebad
const BALL_START: int = 26
const BALL_WAVE: int = 3
const BALL_WAVE_EVERY: float = 2.0
const BALL_CAP: int = 72
const BALL_DAMP: float = 1.4
## Gegnerische Ecken sind gesperrt: so weit (mal Körpergröße) bleibt die
## Körpermitte vor dem Rand. Bots meiden Bälle, die so nah an fremden Ecken liegen.
const PEN_BLOCK_MARGIN: float = 10.0
const PEN_BOT_AVOID: float = 34.0
## Münzjagd: verlorene Münzen verschwinden nach COIN_DROP_LIFE s.
const COIN_DROP_LIFE: float = 14.0
const COIN_SNAPSHOT_EVERY: int = 2
## Lava: Abstand zur Flagge, ab dem sie berührt ist.
const FLAG_REACH: float = 46.0
## Hordenwelle: Start-Schwierigkeit (Sekunden Hordenzeit).
const WAVE_START_TIME: float = 70.0

static var current: ChallengeDirector = null

var kind: String = ""
var def: Dictionary = {}
var is_replica: bool = false
var main_node: Node = null
var level: LevelGenerator = null
var running: bool = false
var finished: bool = false
var time_left: float = 0.0
## Teamwertung (Team-ID -> Wert). In FFA ist die Team-ID der Slot.
var scores: Dictionary = {}
## Wertung pro Slot (Runden-Tore, getragene Münzen, Bälle in der Ecke, Kills).
var slot_values: Dictionary = {}
var winner_slot: int = 0

var _rng := RandomNumberGenerator.new()
var _respawns: Array = [] # {slot, t}
## Bereits genutzte Wiederbelebungen pro Slot (für max_respawns).
var _respawns_used: Dictionary = {}
## Slots, die keine Wiederbelebung mehr haben und für die Runde raus sind.
var _out_slots: Dictionary = {}
var _slots: Array[int] = []
var _anim: float = 0.0
var _net_count: int = 0
var hud: ChallengeHud = null

# Rennen
var checkpoints: Array[Rect2] = []
var laps: int = 3
## So lange (s ab Rundenstart) leuchtet der Startpfeil kräftig.
const START_ARROW_STRONG := 10.0
var race_powerup_spots: Array[Vector2] = []
var _race_powerups: Array = [] # pro Spot: Powerup-Knoten oder null
var _race_powerup_t: Array[float] = [] # pro Spot: Zeit bis zum Nachwachsen
# Hügel
var zone_center: Vector2 = Vector2.INF
var zone_radius: float = 0.0
var zone_owner: int = 0 # Team-ID, -1 umkämpft, 0 leer
var _hill_cell: Vector2i = Vector2i(-9999, -9999) # Kachel, auf die die Zone zuläuft
var _hill_prev: Vector2i = Vector2i(-9999, -9999)
var _hill_dir: Vector2i = Vector2i.ZERO
var _hill_target: Vector2 = Vector2.INF
# Bällebad
var pens: Array[Rect2] = []
var pen_of: Dictionary = {} # slot -> Index in pens
var _ball_t: float = 0.0
# Münzjagd
var coins: Dictionary = {} # id -> BountyCoin
var _coin_life: Dictionary = {} # id -> Restzeit (nur fallengelassene)
var _next_coin_id: int = 1
var _coin_spots: Array[Vector2] = []
# Lava
var flag_pos: Vector2 = Vector2.INF
# Hordenwelle
var wave: HordeDirector = null

static func is_active() -> bool:
	return current != null and is_instance_valid(current) and not current.finished

func _ready() -> void:
	current = self
	z_index = 3
	# Nach den Spielern laufen, damit die Ecken-Sperre deren Bewegung korrigiert.
	process_physics_priority = 100
	add_to_group("round_effect")

func _exit_tree() -> void:
	if current == self:
		current = null
	if wave != null and is_instance_valid(wave):
		wave.queue_free()
	for e in get_tree().get_nodes_in_group(HordeEnemy.GROUP):
		e.queue_free()

# ============================================================
# Aufbau
# ============================================================

func setup(main: Node, lg: LevelGenerator, id: String, seed_value: int, replica: bool) -> void:
	main_node = main
	level = lg
	kind = id
	def = ChallengeDefs.get_def(id)
	is_replica = replica
	_rng.seed = hash([maxi(1, seed_value), "challenge_run", id])
	time_left = float(def.get("time", 60.0))
	_slots = Global.get_round_player_indices()
	for s in _slots:
		slot_values[s] = 0.0
		scores[Global.get_team_for_slot(s)] = 0.0
	match kind:
		"race":
			laps = int(def.get("laps", 3))
			for r in ArenaBuilder.current_map.get("checkpoints", []):
				checkpoints.append(_tile_rect(r))
			var t := LevelGenerator.TILE_SIZE
			for sp in ArenaBuilder.current_map.get("powerup_spots", []):
				if sp is Array and (sp as Array).size() >= 2:
					race_powerup_spots.append(Vector2(float(sp[0]) + 0.5, float(sp[1]) + 0.5) * t)
			for i in range(race_powerup_spots.size()):
				_race_powerups.append(null)
				_race_powerup_t.append(0.0)
		"ballpit":
			for r in ArenaBuilder.current_map.get("pens", []):
				pens.append(_tile_rect(r))
			for i in range(_slots.size()):
				if pens.is_empty():
					break
				pen_of[_slots[i]] = i % pens.size()
			if not is_replica:
				_place_players_in_pens()
		"hill":
			if not is_replica:
				_pick_zone()
		"coins":
			if not is_replica:
				_collect_coin_spots()
		"lava":
			if not is_replica:
				flag_pos = _highest_spot()
				_place_players_same_height()
			# Die Turm-Lava hält in der Challenge nicht unter dem Gipfel an.
			var lava: Dictionary = main.get("rising_lava")
			if not lava.is_empty():
				lava["stop_y"] = -INF
				lava["speed"] = float(def.get("lava_speed", 26.0))
				lava["delay"] = 3.0
		"wave":
			wave = HordeDirector.new()
			wave.name = "ChallengeWave"
			wave.pvp_wave = true
			wave.is_replica = is_replica
			wave.main_node = main
			wave.player_count = maxi(1, _slots.size())
			main.add_child(wave)
	hud = ChallengeHud.new()
	hud.name = "ChallengeHud"
	add_child(hud)
	hud.bind(self)
	queue_redraw()

func _tile_rect(r: Array) -> Rect2:
	var t := LevelGenerator.TILE_SIZE
	var a := Vector2(float(r[0]), float(r[1])) * t
	var b := Vector2(float(r[2]), float(r[3])) * t
	return Rect2(a, b - a)

## Nach dem Countdown (Main._end_round_countdown).
func start() -> void:
	if is_replica:
		running = true
		return
	running = true
	match kind:
		"ballpit":
			for i in range(BALL_START):
				_spawn_ball(true)
		"coins":
			for i in range(int(def.get("coins_alive", 7))):
				_spawn_coin(Vector2.INF)
		"wave":
			if wave != null:
				wave.start(main_node, _rng.randi(), _slots.size())
				wave.run_time = WAVE_START_TIME

# ============================================================
# Host-Simulation
# ============================================================

func _physics_process(delta: float) -> void:
	_anim += delta
	queue_redraw()
	if is_replica or not running or finished:
		return
	if Global.current_state != Global.GameState.PLAYING:
		return
	time_left = maxf(0.0, time_left - delta)
	_update_respawns(delta)
	match kind:
		"race":
			_update_race_powerups(delta)
			_update_race()
		"hill":
			_update_hill(delta)
		"ballpit":
			_keep_out_of_enemy_pens()
			_update_ballpit(delta)
		"coins":
			_update_coins(delta)
		"lava":
			_update_lava()
		"wave":
			_update_wave()
	if finished:
		return
	if time_left <= 0.0 or _everyone_out():
		_finish(_leader_team())

func _alive_players() -> Array[Player]:
	var out: Array[Player] = []
	if main_node == null:
		return out
	for p in main_node.players:
		if is_instance_valid(p) and not p.is_dead and p.current_health > 0.0:
			out.append(p)
	return out

func _recount_teams() -> void:
	for k in scores.keys():
		scores[k] = 0.0
	for s in slot_values.keys():
		var team := Global.get_team_for_slot(int(s))
		scores[team] = float(scores.get(team, 0.0)) + float(slot_values[s])

## Team mit der höchsten Wertung. Gleichstand: das Team mit den meisten
## Rundenpunkten im Match, dann die kleinere Team-ID.
func _leader_team() -> int:
	var best := 0
	var best_v := -INF
	for k in scores.keys():
		var v := float(scores[k])
		var team := int(k)
		if v > best_v or (is_equal_approx(v, best_v) and Global.get_team_score(team) > Global.get_team_score(best)):
			best_v = v
			best = team
	return best

func _finish(team: int) -> void:
	if finished or team <= 0:
		return
	finished = true
	running = false
	winner_slot = _best_slot_of_team(team)
	if wave != null and is_instance_valid(wave):
		wave.running = false
	SoundManager.play_sound("match_win", 0.0, -4.0)
	if main_node != null and main_node.has_method("challenge_finished"):
		main_node.challenge_finished(winner_slot)

func _best_slot_of_team(team: int) -> int:
	var best := 0
	var best_v := -INF
	for s in _slots:
		if Global.get_team_for_slot(s) != team:
			continue
		var v := float(slot_values.get(s, 0.0))
		if v > best_v:
			best_v = v
			best = s
	return best

# --- Respawn -----------------------------------------------------------------

## Main ruft das nach Kill-Gutschrift auf. true = Runde läuft weiter
## (Respawn), false = normales Ausscheiden.
func on_player_died(slot: int) -> bool:
	if finished:
		return true
	var delay := ChallengeDefs.respawn_delay(kind)
	if delay < 0.0:
		return false
	if is_replica:
		return true
	if kind == "coins":
		_drop_coins_of(slot)
	var max_rs := ChallengeDefs.max_respawns(kind)
	if max_rs >= 0:
		var used := int(_respawns_used.get(slot, 0))
		if used >= max_rs:
			# Keine Wiederbelebung mehr: raus, die Runde läuft weiter.
			# Sind alle raus, endet sie in _physics_process nach Wertung.
			_out_slots[slot] = true
			return true
		_respawns_used[slot] = used + 1
	_respawns.append({"slot": slot, "t": delay})
	return true

## Verbleibende Wiederbelebungen eines Slots (-1 = unbegrenzt).
func respawns_left(slot: int) -> int:
	var max_rs := ChallengeDefs.max_respawns(kind)
	if max_rs < 0:
		return -1
	if is_replica:
		for k in _replica_lives.keys():
			if int(k) == slot:
				return int(_replica_lives[k])
		return max_rs
	if _out_slots.has(slot):
		return 0
	return maxi(0, max_rs - int(_respawns_used.get(slot, 0)))

## Hat der Slot keine Wiederbelebung mehr und ist für die Runde raus?
func is_out(slot: int) -> bool:
	return _replica_out.has(slot) if is_replica else _out_slots.has(slot)

## Alle Spieler ohne Wiederbelebung tot und keiner wartet auf Wiedereinstieg?
func _everyone_out() -> bool:
	if ChallengeDefs.max_respawns(kind) < 0 or _out_slots.is_empty():
		return false
	return _respawns.is_empty() and _alive_players().is_empty()

func _update_respawns(delta: float) -> void:
	var i := _respawns.size() - 1
	while i >= 0:
		var r: Dictionary = _respawns[i]
		r["t"] = float(r["t"]) - delta
		if float(r["t"]) <= 0.0:
			var slot := int(r["slot"])
			main_node.horde_respawn_player(slot, respawn_position(slot))
			_respawns.remove_at(i)
		i -= 1

func respawn_left(slot: int) -> float:
	for r in _respawns:
		if int(r["slot"]) == slot:
			return float(r["t"])
	return -1.0

func respawn_position(slot: int) -> Vector2:
	match kind:
		"race":
			var passed := int(slot_values.get(slot, 0))
			if passed > 0 and not checkpoints.is_empty():
				var rect := checkpoints[(passed - 1) % checkpoints.size()]
				return _free_point_near(rect.get_center())
			# Noch kein Tor: an der Startlinie bleiben, nicht irgendwo auf der Strecke.
			var start_idx := _slots.find(slot) + 1
			return level.get_spawn_position(maxi(1, start_idx), _slots.size())
		"ballpit":
			if pen_of.has(slot):
				return _free_point_near(pens[int(pen_of[slot])].get_center())
	return _random_respawn_point(slot)

## Zufälliger gültiger Spawnplatz (Jochen 2026-12-11: Respawns auf Event-Maps
## wie König des Hügels nicht mehr immer am selben Platz). Bevorzugt Plätze
## mit Abstand zu lebenden Gegnern und außerhalb der Hügel-Zone; findet sich
## keiner, zählt nur der Abstand, zuletzt der feste Platz des Slots.
func _random_respawn_point(slot: int) -> Vector2:
	var idx := _slots.find(slot) + 1
	var fixed := level.get_spawn_position(maxi(1, idx), _slots.size())
	var cands := level.get_all_spawn_positions()
	if cands.is_empty():
		return fixed
	var team := Global.get_team_for_slot(slot)
	var enemies: Array[Vector2] = []
	for p in _alive_players():
		if p.player_index != slot and Global.get_team_for_slot(p.player_index) != team:
			enemies.append(p.global_position)
	var good: Array[Vector2] = []
	var best := fixed
	var best_dist := -1.0
	for c in cands:
		var nearest := INF
		for e in enemies:
			nearest = minf(nearest, c.distance_to(e))
		if nearest > best_dist:
			best_dist = nearest
			best = c
		if nearest < RESPAWN_MIN_ENEMY_DIST:
			continue
		if zone_center != Vector2.INF and c.distance_to(zone_center) < zone_radius + RESPAWN_ZONE_MARGIN:
			continue
		good.append(c)
	if not good.is_empty():
		return good[_rng.randi() % good.size()]
	return best

func _free_point_near(p: Vector2) -> Vector2:
	var grid := ArenaMode.grid
	var jitter := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * RACE_RESPAWN_JITTER
	if grid == null:
		return p + jitter
	for ring in range(0, 6):
		for k in range(8):
			var q := p + jitter + Vector2.from_angle(TAU * float(k) / 8.0) * LevelGenerator.TILE_SIZE * float(ring)
			if grid.is_free_cell(grid.cell_of(q)):
				return q
	return p

# --- Rennen ------------------------------------------------------------------

func _update_race() -> void:
	if checkpoints.is_empty():
		return
	var n := checkpoints.size()
	var need := 1 + laps * n
	for p in _alive_players():
		var slot := p.player_index
		var passed := int(slot_values.get(slot, 0))
		var next := passed % n
		if checkpoints[next].has_point(p.global_position):
			passed += 1
			slot_values[slot] = float(passed)
			if next == 0 and passed > 1:
				var lap_done := (passed - 1) / n
				if passed >= need:
					_recount_teams()
					_finish(Global.get_team_for_slot(slot))
					return
				NetFx.emit(main_node, "ring", NetFx.with_sound(NetFx.ring_args(p.global_position,
					Color(1.0, 0.85, 0.3, 0.9), 0.6, 14.0, 0.3, 0.3), "coin", 0.1, 0.0))
				if hud != null:
					hud.flash("%s: Runde %d/%d" % [Global.get_player_name(slot), mini(lap_done + 1, laps), laps])
			else:
				SoundManager.play_sound("coin", 0.25, -6.0)
	_recount_teams()

# Powerup-Kisten: leere Spots füllen sich nach RACE_POWERUP_RESPAWN wieder.
# Der Host erzeugt sie über den LevelGenerator (bewegliche Objekte), Clients
# bekommen sie per Snapshot.
func _update_race_powerups(delta: float) -> void:
	if level == null:
		return
	for i in range(race_powerup_spots.size()):
		var node = _race_powerups[i]
		if node != null and is_instance_valid(node) and not node.is_queued_for_deletion():
			continue
		if node != null:
			_race_powerups[i] = null
			_race_powerup_t[i] = RACE_POWERUP_RESPAWN
		_race_powerup_t[i] = maxf(0.0, _race_powerup_t[i] - delta)
		if _race_powerup_t[i] > 0.0:
			continue
		var kind := _race_powerup_kind()
		var pu := level.powerup_scene.instantiate()
		pu.set("kind", kind)
		pu.position = race_powerup_spots[i]
		level._register_moving_object(pu)
		level.add_child(pu)
		_race_powerups[i] = pu

func _race_powerup_kind() -> String:
	var kinds: Array[String] = Global.get_active_powerup_kinds()
	# Rache und Unsterblichkeit bringen im Rennen wenig.
	kinds.erase("revenge")
	kinds.erase("undying")
	if kinds.is_empty() or _rng.randf() < RACE_TURBO_CHANCE:
		return Powerup.KIND_TURBO
	return kinds[_rng.randi() % kinds.size()]

## Fortschritt eines Slots: [Runde (1..laps), Tore in der Runde].
func race_lap(slot: int) -> int:
	var passed := int(slot_values.get(slot, 0))
	if checkpoints.is_empty() or passed <= 0:
		return 1
	return clampi((passed - 1) / checkpoints.size() + 1, 1, laps)

func next_checkpoint(slot: int) -> int:
	if checkpoints.is_empty():
		return -1
	return int(slot_values.get(slot, 0)) % checkpoints.size()

# --- Hügel -------------------------------------------------------------------

func _pick_zone() -> void:
	var size := level.get_map_pixel_size()
	var mid := size * 0.5
	if ArenaMode.active and ArenaMode.grid != null:
		zone_radius = HILL_RADIUS_ARENA
		zone_center = _free_point_near(mid)
		_hill_cell = ArenaMode.grid.cell_of(zone_center)
		return
	zone_radius = HILL_RADIUS_SIDE
	var best := Vector2.INF
	var best_d := INF
	for raw in level._solid_cells.keys() + level._object_cells.keys():
		var cell: Vector2i = raw
		if not _hill_side_cell_ok(cell):
			continue
		var p := _hill_cell_pos(cell)
		var d := absf(p.x - mid.x) + absf(p.y - mid.y) * 0.6
		if d < best_d:
			best_d = d
			best = p
			_hill_cell = cell
	zone_center = best if best != Vector2.INF else mid

## Weltposition der Zonenmitte für eine Kachel (Seitenansicht: knapp über
## der Plattform, Draufsicht: Kachelmitte).
func _hill_cell_pos(cell: Vector2i) -> Vector2:
	var t := LevelGenerator.TILE_SIZE
	if ArenaMode.active and ArenaMode.grid != null:
		return (Vector2(cell) + Vector2(0.5, 0.5)) * t
	return Vector2((float(cell.x) + 0.5) * t, float(cell.y) * t - 30.0)

## Seitenansicht: Kachel ist eine begehbare Plattformoberkante.
func _hill_side_cell_ok(cell: Vector2i) -> bool:
	if cell.y <= 3 or cell.y >= LevelGenerator.map_h - 2:
		return false
	if cell.x < 1 or cell.x >= LevelGenerator.map_w - 1:
		return false
	if not level._solid_cells.has(cell) and not level._object_cells.has(cell):
		return false
	for dy in range(1, 3):
		var above := Vector2i(cell.x, cell.y - dy)
		if level._solid_cells.has(above) or level._object_cells.has(above):
			return false
	return true

## Draufsicht: begehbare Kachel (keine Wand, kein Loch), mit einer Kachel
## Abstand zum Kartenrand. Plateaus zählen, die Höhe prüft _hill_arena_step.
func _hill_arena_cell_ok(cell: Vector2i) -> bool:
	var grid := ArenaMode.grid
	if grid == null or not grid.in_bounds(cell) or grid.is_hole(cell):
		return false
	if grid.segment_cells.has(cell):
		return false
	return grid.in_bounds(cell + Vector2i(-1, -1)) and grid.in_bounds(cell + Vector2i(1, 1))

## Draufsicht: Schritt von a nach b ohne Sprung (flach, Rampe hinauf/hinab).
func _hill_arena_step(a: Vector2i, b: Vector2i) -> bool:
	if not _hill_arena_cell_ok(b):
		return false
	var grid := ArenaMode.grid
	var dh := absf(grid.stand_height(b) - grid.stand_height(a))
	if dh <= HILL_FLAT_STEP:
		return true
	return (grid.ramps.has(a) or grid.ramps.has(b)) and dh <= ArenaMode.RAMP_SIDE_STEP

## Nachbarkacheln, auf die die Zone weiterlaufen darf. Sie springt nie:
## Draufsicht nur über freie Nachbarkacheln (diagonal nur ohne Ecke zu
## schneiden), Seitenansicht über zusammenhängenden Boden und Stufen; erst
## an einer Kante eine Lücke, die man auch springend schafft.
func _hill_neighbors(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if ArenaMode.active and ArenaMode.grid != null:
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var c := cell + Vector2i(dx, dy)
				if not _hill_arena_step(cell, c):
					continue
				if dx != 0 and dy != 0:
					if not _hill_arena_step(cell, cell + Vector2i(dx, 0)) or not _hill_arena_step(cell, cell + Vector2i(0, dy)):
						continue
				out.append(c)
		return out
	for dx in [-1, 1]:
		var found := false
		for dy in [0, -1, 1]:
			var c := cell + Vector2i(dx, dy)
			if _hill_side_cell_ok(c):
				out.append(c)
				found = true
				break
		if found:
			continue
		# Kante: nächste erreichbare Plattform in dieser Richtung (max. 4 weit, 3 hoch).
		var best := Vector2i(-9999, -9999)
		var best_d := INF
		for step in range(2, 5):
			for dy in range(-3, 4):
				var c := cell + Vector2i(dx * step, dy)
				if not _hill_side_cell_ok(c):
					continue
				var d := float(step) + absf(float(dy)) * 0.7
				if d < best_d:
					best_d = d
					best = c
		if best_d < INF:
			out.append(best)
	return out

func _hill_pick_next() -> void:
	var opts := _hill_neighbors(_hill_cell)
	if opts.is_empty():
		_hill_target = Vector2.INF
		return
	var fresh: Array[Vector2i] = []
	for c in opts:
		if c != _hill_prev:
			fresh.append(c)
	if fresh.is_empty():
		fresh = opts # Sackgasse: umkehren
	var next: Vector2i = fresh[_rng.randi() % fresh.size()]
	if _hill_dir != Vector2i.ZERO and _rng.randf() < HILL_KEEP_DIR:
		for c in fresh:
			var d := c - _hill_cell
			if Vector2i(signi(d.x), signi(d.y)) == _hill_dir:
				next = c
				break
	var step := next - _hill_cell
	_hill_dir = Vector2i(signi(step.x), signi(step.y))
	_hill_prev = _hill_cell
	_hill_cell = next
	_hill_target = _hill_cell_pos(next)

## Host: Zone gleitet langsam zur nächsten Kachel; Clients bekommen die
## Position über den Snapshot ("z").
func _wander_hill(delta: float) -> void:
	if _hill_cell.x <= -9999:
		return
	if _hill_target == Vector2.INF or zone_center.distance_to(_hill_target) < 0.5:
		if _hill_target != Vector2.INF:
			zone_center = _hill_target
		_hill_pick_next()
		if _hill_target == Vector2.INF:
			return
	var speed := float(def.get("wander_speed", HILL_WANDER_SPEED_ARENA if ArenaMode.active else HILL_WANDER_SPEED_SIDE))
	zone_center = zone_center.move_toward(_hill_target, speed * delta)

func _update_hill(delta: float) -> void:
	if zone_center == Vector2.INF:
		return
	_wander_hill(delta)
	var teams: Array[int] = []
	for p in _alive_players():
		if p.global_position.distance_to(zone_center) <= zone_radius:
			if not teams.has(p.team_id):
				teams.append(p.team_id)
	if teams.size() == 1:
		zone_owner = teams[0]
		var hold := float(def.get("hold", 10.0))
		# Wert pro Slot: die Zeit geht an alle Mitglieder in der Zone.
		var inside: Array[int] = []
		for p in _alive_players():
			if p.team_id == zone_owner and p.global_position.distance_to(zone_center) <= zone_radius:
				inside.append(p.player_index)
		for s in inside:
			slot_values[s] = float(slot_values.get(s, 0.0)) + delta / float(inside.size())
		_recount_teams()
		if float(scores.get(zone_owner, 0.0)) >= hold:
			_finish(zone_owner)
	elif teams.is_empty():
		zone_owner = 0
	else:
		zone_owner = -1

# --- Bällebad ----------------------------------------------------------------

func _place_players_in_pens() -> void:
	for p in main_node.players:
		if is_instance_valid(p) and pen_of.has(p.player_index):
			p.global_position = pens[int(pen_of[p.player_index])].get_center()

func _spawn_ball(initial: bool) -> void:
	var size := level.get_map_pixel_size()
	var mid := size * 0.5
	var pos: Vector2
	if initial:
		pos = mid + Vector2(_rng.randf_range(-size.x * 0.3, size.x * 0.3), _rng.randf_range(-size.y * 0.22, size.y * 0.22))
	else:
		# Neue Bälle rollen aus der Mitte oder von den Seiten herein.
		var side := _rng.randi() % 3
		if side == 0:
			pos = mid + Vector2(_rng.randf_range(-80, 80), _rng.randf_range(-60, 60))
		else:
			var x := 60.0 if side == 1 else size.x - 60.0
			pos = Vector2(x, mid.y + _rng.randf_range(-size.y * 0.15, size.y * 0.15))
	pos = _free_point_near(pos)
	var roll := _rng.randf()
	var mat := "rubber" if roll < 0.5 else ("wood" if roll < 0.85 else "iron")
	var ball_size := RollingBall.random_size(_rng, 0.12, 0.25)
	var vel := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(40.0, 160.0)
	var ball := level.spawn_ball(pos, mat, ball_size, vel)
	ball.harmless = true
	ball.linear_damp = maxf(ball.linear_damp, BALL_DAMP)
	ball.add_to_group("challenge_ball")

func _update_ballpit(delta: float) -> void:
	_ball_t -= delta
	if _ball_t <= 0.0:
		_ball_t = BALL_WAVE_EVERY
		var count := get_tree().get_nodes_in_group("challenge_ball").size()
		for i in range(mini(BALL_WAVE, BALL_CAP - count)):
			_spawn_ball(false)
	# Bälle pro Ecke zählen.
	var per_pen: Array[int] = []
	per_pen.resize(pens.size())
	for b in get_tree().get_nodes_in_group("challenge_ball"):
		var ball := b as RollingBall
		if ball == null or not is_instance_valid(ball) or ball.is_queued_for_deletion():
			continue
		for i in range(pens.size()):
			if pens[i].has_point(ball.global_position):
				per_pen[i] += 1
				break
	for s in pen_of.keys():
		slot_values[s] = float(per_pen[int(pen_of[s])])
	_recount_teams()

## Ecke i ist für diesen Slot gesperrt: sie gehört jemandem, aber niemandem
## aus dem eigenen Team. Freie Ecken (weniger Spieler als Ecken) sind offen.
func pen_blocked_for(slot: int, i: int) -> bool:
	var owned := false
	var team := Global.get_team_for_slot(slot)
	for s in pen_of.keys():
		if int(pen_of[s]) != i:
			continue
		if Global.get_team_for_slot(int(s)) == team:
			return false
		owned = true
	return owned

## Schiebt Spieler (auch Bots) aus gegnerischen Ecken heraus und nimmt ihnen
## die Geschwindigkeit in die Ecke hinein. Bälle rollen weiter frei hinein.
func _keep_out_of_enemy_pens() -> void:
	for p in _alive_players():
		for i in range(pens.size()):
			if not pen_blocked_for(p.player_index, i):
				continue
			var r := pens[i].grow(PEN_BLOCK_MARGIN * absf(p.scale.x))
			var pos := p.global_position
			if not r.has_point(pos):
				continue
			var out := _pen_exit(r, pos)
			var n := (out - pos).normalized()
			p.global_position = out
			var into := -p.velocity.dot(n)
			if into > 0.0:
				p.velocity += n * into

## Nächster Punkt knapp außerhalb von r, der in der Karte und nicht in einer Wand liegt.
func _pen_exit(r: Rect2, pos: Vector2) -> Vector2:
	var cands: Array[Vector2] = [
		Vector2(r.position.x - 0.5, pos.y), Vector2(r.end.x + 0.5, pos.y),
		Vector2(pos.x, r.position.y - 0.5), Vector2(pos.x, r.end.y + 0.5),
	]
	var size := level.get_map_pixel_size()
	var grid := ArenaMode.grid
	var best := Vector2.INF
	var best_d := INF
	var fallback := cands[0]
	var fallback_d := INF
	for c in cands:
		var d := pos.distance_squared_to(c)
		if d < fallback_d:
			fallback_d = d
			fallback = c
		if c.x < 0.0 or c.y < 0.0 or c.x > size.x or c.y > size.y:
			continue
		if grid != null and not grid.is_free_cell(grid.cell_of(c)):
			continue
		if d < best_d:
			best_d = d
			best = c
	return best if best != Vector2.INF else fallback

func _in_blocked_pen(slot: int, pos: Vector2, margin: float) -> bool:
	for i in range(pens.size()):
		if pen_blocked_for(slot, i) and pens[i].grow(margin).has_point(pos):
			return true
	return false

func pen_color(i: int) -> Color:
	for s in pen_of.keys():
		if int(pen_of[s]) == i:
			return color_for_slot(int(s))
	return Color(0.7, 0.7, 0.7)

# --- Münzjagd ----------------------------------------------------------------

func _collect_coin_spots() -> void:
	_coin_spots.clear()
	var t := LevelGenerator.TILE_SIZE
	if ArenaMode.active and ArenaMode.grid != null:
		var grid := ArenaMode.grid
		for y in range(2, grid.height - 2):
			for x in range(2, grid.width - 2):
				if grid.is_free_cell(Vector2i(x, y)):
					_coin_spots.append((Vector2(x, y) + Vector2(0.5, 0.5)) * t)
		return
	for raw in level._solid_cells.keys():
		var cell: Vector2i = raw
		if cell.y <= 3 or cell.y >= LevelGenerator.map_h - 2 or not level._is_open_platform_top(cell):
			continue
		_coin_spots.append(Vector2((float(cell.x) + 0.5) * t, float(cell.y) * t - 28.0))

func _spawn_coin(at: Vector2, life: float = -1.0) -> void:
	var pos := at
	if pos == Vector2.INF:
		if _coin_spots.is_empty():
			return
		# Nicht direkt neben einer anderen Münze.
		for attempt in range(8):
			pos = _coin_spots[_rng.randi() % _coin_spots.size()]
			var close := false
			for c in coins.values():
				if is_instance_valid(c) and (c as Node2D).global_position.distance_to(pos) < 140.0:
					close = true
					break
			if not close:
				break
	var coin := BountyCoin.new()
	coin.position = pos
	var id := _next_coin_id
	_next_coin_id += 1
	coin.collected.connect(_on_coin_collected.bind(id))
	main_node.add_child(coin)
	coin.add_to_group("round_effect")
	coins[id] = coin
	if life > 0.0:
		_coin_life[id] = life

func _on_coin_collected(player: Node2D, id: int) -> void:
	coins.erase(id)
	var refill := not _coin_life.has(id)
	_coin_life.erase(id)
	if finished or not (player is Player):
		return
	var slot: int = (player as Player).player_index
	slot_values[slot] = float(slot_values.get(slot, 0.0)) + 1.0
	_recount_teams()
	# Feste Münzen kommen sofort an anderer Stelle wieder.
	if refill:
		call_deferred("_spawn_coin", Vector2.INF)

func _drop_coins_of(slot: int) -> void:
	var have := int(slot_values.get(slot, 0.0))
	var lost := have / 2
	if lost <= 0:
		return
	slot_values[slot] = float(have - lost)
	_recount_teams()
	var p: Player = main_node.get_player(slot)
	var origin: Vector2 = p.global_position if p != null and is_instance_valid(p) else zone_center
	if origin == Vector2.INF:
		return
	for i in range(lost):
		var off := Vector2.from_angle(TAU * float(i) / float(lost) + _rng.randf()) * _rng.randf_range(30.0, 90.0)
		var pos := origin + off
		if ArenaMode.active:
			pos = _free_point_near(pos)
		else:
			pos.y = minf(pos.y, origin.y) - 10.0
		call_deferred("_spawn_coin", pos, COIN_DROP_LIFE)

func _update_coins(delta: float) -> void:
	for id in _coin_life.keys():
		_coin_life[id] = float(_coin_life[id]) - delta
		if float(_coin_life[id]) <= 0.0:
			var c: Node = coins.get(id, null)
			if c != null and is_instance_valid(c):
				c.queue_free()
			coins.erase(id)
			_coin_life.erase(id)

# --- Lava --------------------------------------------------------------------

func _highest_spot() -> Vector2:
	var t := LevelGenerator.TILE_SIZE
	var mid_x := float(LevelGenerator.map_w) * t * 0.5
	var tops: Array[Vector2] = []
	var best := Vector2.INF
	for raw in level._solid_cells.keys():
		var cell: Vector2i = raw
		if cell.y <= 1 or not level._is_open_platform_top(cell):
			continue
		var p := Vector2((float(cell.x) + 0.5) * t, float(cell.y) * t - 30.0)
		tops.append(p)
		if best == Vector2.INF or p.y < best.y - 1.0 or (absf(p.y - best.y) <= 1.0 and absf(p.x - mid_x) < absf(best.x - mid_x)):
			best = p
	# Jochen 2026-12-14: Runde halb so lang -> Flagge auf halber Kletterhöhe
	# (flag_height, gemessen vom tiefsten Spawn bis zum Gipfel).
	var frac := clampf(float(def.get("flag_height", 1.0)), 0.1, 1.0)
	if best == Vector2.INF or frac >= 0.999:
		return best
	var base_y := -INF
	for sp in level.get_all_spawn_positions():
		base_y = maxf(base_y, sp.y)
	if base_y == -INF or base_y <= best.y:
		return best
	var target_y := base_y - (base_y - best.y) * frac
	var flag := best
	for p in tops:
		if p.y < target_y - 1.0:
			continue
		if flag == best or p.y < flag.y - 1.0 or (absf(p.y - flag.y) <= 1.0 and absf(p.x - mid_x) < absf(flag.x - mid_x)):
			flag = p
	return flag

## Jochen 2026-12-17: Beim Lava-Aufstieg starten alle auf derselben Höhe.
## Alle Eber kommen auf die tiefste Spawn-Reihe (Turmboden), gleichmäßig
## über die Breite verteilt, damit keiner einen Kletter-Vorsprung hat.
func _place_players_same_height() -> void:
	var cands := level.get_all_spawn_positions()
	if cands.is_empty():
		return
	var low_y := -INF
	for c in cands:
		low_y = maxf(low_y, c.y)
	var row: Array[Vector2] = []
	for c in cands:
		if absf(c.y - low_y) <= 1.0:
			row.append(c)
	row.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var players: Array = []
	for p in main_node.players:
		if is_instance_valid(p):
			players.append(p)
	if players.is_empty():
		return
	players.sort_custom(func(a, b) -> bool: return a.player_index < b.player_index)
	var n := players.size()
	for i in range(n):
		# Mittelpunkte von n gleich breiten Abschnitten der Reihe.
		var idx := clampi(int((float(i) + 0.5) / float(n) * float(row.size())), 0, row.size() - 1)
		var p = players[i]
		p.global_position = row[idx]
		if "velocity" in p:
			p.velocity = Vector2.ZERO

func _update_lava() -> void:
	if flag_pos == Vector2.INF:
		return
	for p in _alive_players():
		if p.global_position.distance_to(flag_pos) <= FLAG_REACH + 10.0 * p.scale.y:
			slot_values[p.player_index] = 1.0
			_recount_teams()
			_finish(p.team_id)
			return
	# Wertung für das Zeitlimit: Höhe (je höher, desto besser).
	var h := float(LevelGenerator.map_h) * LevelGenerator.TILE_SIZE
	for p in _alive_players():
		var v := clampf(1.0 - p.global_position.y / maxf(1.0, h), 0.0, 0.99)
		slot_values[p.player_index] = maxf(float(slot_values.get(p.player_index, 0.0)), v)
	_recount_teams()

# --- Hordenwelle -------------------------------------------------------------

func _update_wave() -> void:
	if wave == null or not is_instance_valid(wave):
		return
	for s in _slots:
		var st: Dictionary = wave.slot_stats.get(s, {})
		slot_values[s] = float(st.get("kills", 0))
	_recount_teams()

# ============================================================
# Bots
# ============================================================

## Wohin ein Bot in der Challenge läuft. INF = normal kämpfen.
static func bot_goal(p: Player) -> Vector2:
	if not is_active() or not current.running:
		return Vector2.INF
	return current._bot_goal(p)

func _bot_goal(p: Player) -> Vector2:
	match kind:
		"race":
			var n := next_checkpoint(p.player_index)
			if n >= 0:
				return checkpoints[n].get_center()
		"hill":
			return zone_center
		"lava":
			return flag_pos
		"coins":
			var best := Vector2.INF
			var best_d := INF
			for c in coins.values():
				if not is_instance_valid(c):
					continue
				var cp: Vector2 = (c as Node2D).global_position
				var d := p.global_position.distance_squared_to(cp)
				if d < best_d:
					best_d = d
					best = cp
			return best
		"ballpit":
			return _ballpit_bot_goal(p)
	return Vector2.INF

## Bällebad: zum nächsten Ball außerhalb der eigenen Ecke, dahinter stellen
## und ihn Richtung Ecke schieben.
func _ballpit_bot_goal(p: Player) -> Vector2:
	if not pen_of.has(p.player_index):
		return Vector2.INF
	var pen := pens[int(pen_of[p.player_index])]
	var home := pen.get_center()
	var best: RollingBall = null
	var best_d := INF
	for b in get_tree().get_nodes_in_group("challenge_ball"):
		var ball := b as RollingBall
		if ball == null or not is_instance_valid(ball) or pen.has_point(ball.global_position):
			continue
		# Bälle in oder dicht an gegnerischen Ecken sind unerreichbar.
		if _in_blocked_pen(p.player_index, ball.global_position, PEN_BOT_AVOID):
			continue
		var d := p.global_position.distance_to(ball.global_position) + ball.global_position.distance_to(home) * 0.5
		if d < best_d:
			best_d = d
			best = ball
	if best == null:
		return home
	var to_home := (home - best.global_position).normalized()
	var behind := best.global_position - to_home * (RollingBall.radius_for(best.ball_size) + 26.0)
	if p.global_position.distance_to(behind) > 30.0:
		return behind
	return best.global_position + to_home * 80.0

# ============================================================
# Netzwerk
# ============================================================

func get_network_state() -> Dictionary:
	_net_count += 1
	var data := {
		"k": kind, "t": snappedf(time_left, 0.1), "r": running, "f": finished,
		"v": slot_values, "rs": _respawn_snapshot(),
	}
	if ChallengeDefs.max_respawns(kind) >= 0:
		var lives := {}
		for sl in _slots:
			lives[sl] = respawns_left(sl)
		data["lv"] = lives
		data["out"] = _out_slots.keys()
	match kind:
		"hill":
			data["z"] = [zone_center.x, zone_center.y, zone_radius, zone_owner]
		"lava":
			data["fl"] = [flag_pos.x, flag_pos.y]
		"coins":
			if _net_count % COIN_SNAPSHOT_EVERY == 1:
				var rows: Array = []
				for id in coins.keys():
					var c: BountyCoin = coins[id]
					if is_instance_valid(c) and not c.is_queued_for_deletion():
						var cp := c.get_base_position()
						rows.append([int(id), int(cp.x), int(cp.y)])
				data["c"] = rows
		"wave":
			if wave != null and is_instance_valid(wave):
				data["w"] = wave.get_network_state()
	return data

func _respawn_snapshot() -> Dictionary:
	var out := {}
	for r in _respawns:
		out[int(r["slot"])] = snappedf(float(r["t"]), 0.1)
	return out

var _replica_respawns: Dictionary = {}
var _replica_lives: Dictionary = {}
var _replica_out: Dictionary = {}

func apply_network_state(data: Dictionary) -> void:
	time_left = float(data.get("t", time_left))
	running = bool(data.get("r", running))
	finished = bool(data.get("f", finished))
	var v = data.get("v", null)
	if v is Dictionary:
		slot_values.clear()
		for s in v.keys():
			slot_values[int(s)] = float(v[s])
		_recount_teams()
	var rs = data.get("rs", null)
	if rs is Dictionary:
		_replica_respawns = rs
	var lv = data.get("lv", null)
	if lv is Dictionary:
		_replica_lives = lv
	var out = data.get("out", null)
	if out is Array:
		_replica_out.clear()
		for sl in out:
			_replica_out[int(sl)] = true
	var z = data.get("z", null)
	if z is Array and z.size() >= 4:
		zone_center = Vector2(float(z[0]), float(z[1]))
		zone_radius = float(z[2])
		zone_owner = int(z[3])
	var fl = data.get("fl", null)
	if fl is Array and fl.size() >= 2:
		flag_pos = Vector2(float(fl[0]), float(fl[1]))
	var c = data.get("c", null)
	if c is Array:
		_sync_coin_replicas(c)
	var w = data.get("w", null)
	if w is Dictionary and wave != null and is_instance_valid(wave):
		wave.apply_network_state(w)

func replica_respawn_left(slot: int) -> float:
	if not is_replica:
		return respawn_left(slot)
	for k in _replica_respawns.keys():
		if int(k) == slot:
			return float(_replica_respawns[k])
	return -1.0

func _sync_coin_replicas(rows: Array) -> void:
	var seen := {}
	for row in rows:
		if not (row is Array) or row.size() < 3:
			continue
		var id := int(row[0])
		seen[id] = true
		var coin: BountyCoin = coins.get(id, null)
		if coin == null or not is_instance_valid(coin):
			coin = BountyCoin.new()
			coin.is_replica = true
			main_node.add_child(coin)
			coin.add_to_group("round_effect")
			coins[id] = coin
		coin.set_base_position(Vector2(float(row[1]), float(row[2])))
	for id in coins.keys():
		if not seen.has(id):
			var old: BountyCoin = coins[id]
			if is_instance_valid(old):
				old.play_collect_effect()
				old.queue_free()
			coins.erase(id)

# ============================================================
# Anzeige
# ============================================================

func color_for_slot(slot: int) -> Color:
	if Global.is_team_mode():
		return Global.get_team_color(Global.get_team_for_slot(slot))
	return SLOT_COLORS[clampi(slot - 1, 0, SLOT_COLORS.size() - 1)]

func color_for_team(team: int) -> Color:
	if Global.is_team_mode():
		return Global.get_team_color(team)
	return color_for_slot(team)

func team_label(team: int) -> String:
	if Global.is_team_mode():
		return Global.get_team_name(team)
	return Global.get_player_name(team)

## Anzeige-Wert eines Teams für das HUD.
func value_text(team: int) -> String:
	var v := float(scores.get(team, 0.0))
	match kind:
		"race":
			var best_slot := _best_slot_of_team(team)
			var passed := int(slot_values.get(best_slot, 0))
			var n := maxi(1, checkpoints.size())
			if passed <= 0:
				return "Start"
			return "Runde %d/%d · Tor %d/%d" % [race_lap(best_slot), laps, ((passed - 1) % n) + 1, n]
		"hill":
			return "%d/%d s" % [int(v), int(def.get("hold", 10.0))]
		"ballpit":
			return "%d Bälle" % int(v)
		"coins":
			return "%d Münzen" % int(v)
		"lava":
			return "%d %%" % int(v * 100.0) if v < 1.0 else "Flagge!"
		"wave":
			return "%d Gegner" % int(v)
	return str(v)

func _local_slot() -> int:
	return Global.local_player_index if Global.network_mode else 1

## Slot, aus dessen Sicht gesperrte Ecken schraffiert werden. Am geteilten
## Bildschirm mit mehreren Menschen gibt es keine eindeutige Sicht: 0.
func _single_viewer_slot() -> int:
	if Global.network_mode:
		return Global.local_player_index
	if main_node == null:
		return 0
	var human := 0
	for p in main_node.players:
		if is_instance_valid(p) and not p.is_bot:
			if human != 0:
				return 0
			human = p.player_index
	return human

func _draw() -> void:
	var font := ThemeDB.fallback_font
	match kind:
		"race":
			var own_next := next_checkpoint(_local_slot())
			for i in range(checkpoints.size()):
				var r := checkpoints[i]
				var is_next := i == own_next
				var col := Color(1.0, 0.85, 0.3, 0.55) if is_next else Color(1.0, 1.0, 1.0, 0.16)
				if i == 0:
					_draw_checker(r)
				draw_rect(r, col if is_next else Color(col.r, col.g, col.b, 0.08), true)
				draw_rect(r, col, false, 3.0 if is_next else 1.5)
				draw_string(font, r.get_center() + Vector2(-10, 8), "Z" if i == 0 else str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, col)
			_draw_start_arrow()
		"hill":
			if zone_center == Vector2.INF:
				return
			var col := Color(1.0, 1.0, 1.0, 0.8)
			if zone_owner > 0:
				col = color_for_team(zone_owner)
			elif zone_owner < 0:
				col = Color(1.0, 0.3, 0.3) if int(_anim * 6.0) % 2 == 0 else Color(1.0, 1.0, 1.0)
			var pulse := 1.0 + sin(_anim * 3.0) * 0.03
			draw_circle(zone_center, zone_radius * pulse, Color(col.r, col.g, col.b, 0.16))
			draw_arc(zone_center, zone_radius * pulse, 0.0, TAU, 64, Color(col.r, col.g, col.b, 0.9), 4.0)
			draw_arc(zone_center, zone_radius * 0.35, _anim, _anim + PI * 1.4, 24, Color(col.r, col.g, col.b, 0.7), 3.0)
		"ballpit":
			var hatch_slot := _single_viewer_slot()
			for i in range(pens.size()):
				var r := pens[i]
				var col := pen_color(i)
				draw_rect(r, Color(col.r, col.g, col.b, 0.2), true)
				if hatch_slot > 0 and pen_blocked_for(hatch_slot, i):
					_draw_hatch(r, Color(col.r, col.g, col.b, 0.35))
				draw_rect(r, Color(col.r, col.g, col.b, 0.85), false, 3.0)
				var count := 0
				for s in pen_of.keys():
					if int(pen_of[s]) == i:
						count = int(slot_values.get(s, 0.0))
				if pen_of.values().has(i):
					draw_string(font, r.get_center() + Vector2(-14, 10), str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 1, 1, 0.9))
		"lava":
			if flag_pos == Vector2.INF:
				return
			var base := flag_pos + Vector2(0, 28)
			draw_line(base, base + Vector2(0, -78), Color(0.85, 0.85, 0.9), 4.0)
			var wave_off := sin(_anim * 5.0) * 5.0
			var cloth := PackedVector2Array([base + Vector2(2, -78), base + Vector2(48, -66 + wave_off), base + Vector2(2, -52)])
			draw_colored_polygon(cloth, Color(1.0, 0.85, 0.2))
			draw_circle(flag_pos, FLAG_REACH, Color(1.0, 0.85, 0.2, 0.12))
			draw_arc(flag_pos, FLAG_REACH, 0.0, TAU, 40, Color(1.0, 0.85, 0.2, 0.6), 2.0)

## Wettrennen: großer Pfeil direkt hinter dem Start-Tor in Laufrichtung
## (ArenaMaps.race_start_dir). Die ersten Sekunden leuchtet er kräftig und
## schiebt Lauflichter nach vorn, danach bleibt er dezent sichtbar.
func _draw_start_arrow() -> void:
	if checkpoints.is_empty():
		return
	var gate := checkpoints[0]
	var dir := ArenaMaps.race_start_dir(ArenaBuilder.current_map)
	var side := Vector2(-dir.y, dir.x)
	var t := LevelGenerator.TILE_SIZE
	var half_len := absf(dir.x) * gate.size.x * 0.5 + absf(dir.y) * gate.size.y * 0.5
	var cross := absf(dir.x) * gate.size.y + absf(dir.y) * gate.size.x
	var length := t * 3.2
	var head_w := clampf(cross * 0.55, t * 1.6, t * 3.0)
	var shaft_w := head_w * 0.42
	var head_len := length * 0.45
	var tail := gate.get_center() + dir * (half_len + t * 0.5)
	var tip := tail + dir * length
	var neck := tip - dir * head_len
	var strong := _anim < START_ARROW_STRONG or int(slot_values.get(_local_slot(), 0)) == 0
	var pulse := 0.5 + 0.5 * sin(_anim * 6.0)
	var alpha := lerpf(0.7, 1.0, pulse) if strong else 0.45
	var fill := Color(1.0, 0.85, 0.25, alpha)
	var poly := PackedVector2Array([
		tail + side * shaft_w * 0.5, neck + side * shaft_w * 0.5, neck + side * head_w * 0.5, tip,
		neck - side * head_w * 0.5, neck - side * shaft_w * 0.5, tail - side * shaft_w * 0.5,
	])
	var shadow := PackedVector2Array()
	for q in poly:
		shadow.append(q + Vector2(4, 5))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.35 * alpha))
	draw_colored_polygon(poly, fill)
	var outline := poly.duplicate()
	outline.append(poly[0])
	draw_polyline(outline, Color(0.35, 0.2, 0.05, alpha), 3.0, true)
	if strong:
		# Lauflichter: drei Winkel wandern vom Schaft zur Spitze.
		for k in range(3):
			var f := fmod(_anim * 1.4 + float(k) / 3.0, 1.0)
			var c := tail + dir * (length * 0.15 + (length * 0.7) * f)
			var w := shaft_w * 0.38
			draw_polyline(PackedVector2Array([c - dir * w + side * w, c, c - dir * w - side * w]),
				Color(1, 1, 1, 0.85 * (1.0 - f)), 4.0, true)
		var font := ThemeDB.fallback_font
		var label := "START"
		var fs := 22
		var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, tail + dir * length * 0.5 - side * (head_w * 0.5 + 14.0) - Vector2(lw * 0.5, -8.0),
			label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.95, 0.7, alpha))

## Diagonale Schraffur: gesperrte (gegnerische) Ecke.
func _draw_hatch(r: Rect2, col: Color) -> void:
	var step := 22.0
	var k := 0.0
	while k < r.size.x + r.size.y:
		# Linie x + y = r.position.x + r.position.y + k, auf r beschnitten.
		var a := Vector2(r.position.x + k, r.position.y)
		if a.x > r.end.x:
			a = Vector2(r.end.x, r.position.y + (a.x - r.end.x))
		var b := Vector2(r.position.x, r.position.y + k)
		if b.y > r.end.y:
			b = Vector2(r.position.x + (b.y - r.end.y), r.end.y)
		draw_line(a, b, col, 3.0)
		k += step

func _draw_checker(r: Rect2) -> void:
	var s := 18.0
	var y := r.position.y
	var row := 0
	while y < r.end.y:
		var x := r.position.x
		var colm := row % 2
		while x < r.end.x:
			if colm % 2 == 0:
				draw_rect(Rect2(Vector2(x, y), Vector2(minf(s, r.end.x - x), minf(s, r.end.y - y))), Color(1, 1, 1, 0.35), true)
			x += s
			colm += 1
		y += s
		row += 1
