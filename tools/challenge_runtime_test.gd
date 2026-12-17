extends Node

## Laufzeit-Test der Challenge-Runden mit Bots (ChallengeDirector).
## Aufruf: godot --headless res://tools/challenge_runtime_test.tscn [-- race hill ...]
## Feste Karte: id@karte, z. B. race@arena_lavaschleife.
## Jede Challenge läuft mit 4 Bots im Zeitraffer, bis sie entschieden ist oder
## das Zeitlimit abläuft. Geprüft: Aufbau (Tore, Ecken, Zone, Flagge, Münzen),
## Wertung, Wiedereinstieg und dass am Ende ein Sieger feststeht.

const SPEED: float = 4.0
var failures: Array[String] = []
var main: Node

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		print("  FAIL " + msg)
		failures.append(msg)

func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout

func _ready() -> void:
	var ids: Array = ChallengeDefs.ORDER.duplicate()
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		ids = args
	Global.set_player_count(4)
	for i in range(1, 5):
		Global.set_player_kind(i, Global.PlayerKind.BOT)
	main = load("res://scenes/main.tscn").instantiate()
	main.skip_menu = true
	add_child(main)
	await _wait(0.3)
	var seed := 777
	for id in ids:
		seed += 101
		await _run(str(id), seed)
	print("")
	if failures.is_empty():
		print("ALLE CHALLENGE-TESTS GRÜN")
	else:
		print("%d FEHLER:" % failures.size())
		for f in failures:
			print("  - " + f)
	get_tree().quit(0 if failures.is_empty() else 1)

## Begrenzte Wiederbelebungen: Spieler 3 stirbt max_respawns + 1 Mal und
## ist danach raus, die Runde läuft weiter.
func _check_respawn_limit(d: ChallengeDirector) -> void:
	var max_rs := ChallengeDefs.max_respawns(d.kind)
	for i in range(max_rs + 1):
		var victim: Player = main.get_player(3)
		_check(victim != null and is_instance_valid(victim) and not victim.is_dead, "Spieler 3 lebt vor Tod %d" % (i + 1))
		if victim == null or not is_instance_valid(victim):
			return
		_check(d.respawns_left(3) == max_rs - i, "noch %d Wiederbelebungen" % (max_rs - i))
		victim.take_damage(99999.0, Vector2.ZERO)
		await _wait(0.05)
		_check(Global.current_state == Global.GameState.PLAYING, "Runde läuft nach Tod %d weiter" % (i + 1))
		if i < max_rs:
			await _wait(ChallengeDefs.respawn_delay(d.kind) + 0.3)
	await _wait(ChallengeDefs.respawn_delay(d.kind) + 0.3)
	var gone: Player = main.get_player(3)
	_check(d.is_out(3) and d.respawns_left(3) == 0, "Spieler 3 ist nach %d Wiederbelebungen raus" % max_rs)
	_check(gone == null or not is_instance_valid(gone) or gone.is_dead or gone.current_health <= 0.0, "Spieler 3 kommt nicht zurück")
	_check(not d.finished, "Runde läuft für die anderen weiter")

func _run(arg: String, seed: int) -> void:
	var id := arg.get_slice("@", 0)
	var map_id := arg.get_slice("@", 1) if arg.contains("@") else ""
	print("== %s ==" % arg)
	Global.reset_match()
	main._start_fresh_round(seed, map_id, id)
	await get_tree().physics_frame
	var d: ChallengeDirector = main.challenge_director
	_check(d != null and d.kind == id, "Director läuft (Karte %s)" % main.match_map_id)
	if d == null:
		return
	match id:
		"race":
			var want := (ArenaBuilder.current_map.get("checkpoints", []) as Array).size()
			_check(want >= 2 and d.checkpoints.size() == want, "%d Tore" % want)
		"ballpit":
			_check(d.pens.size() == 6 and d.pen_of.size() == 4, "6 Ecken, 4 vergeben")
		"hill":
			_check(d.zone_center != Vector2.INF, "Zone gesetzt bei %s" % str(d.zone_center))
		"lava":
			_check(d.flag_pos != Vector2.INF, "Flagge gesetzt bei %s" % str(d.flag_pos))
			var ys: Array = []
			var top_y := INF
			for c in d.level._solid_cells.keys():
				if c.y > 1 and d.level._is_open_platform_top(c):
					top_y = minf(top_y, float(c.y) * LevelGenerator.TILE_SIZE - 30.0)
			for p in main.players:
				if is_instance_valid(p):
					ys.append(snappedf(p.global_position.y, 1.0))
			_check(ys.size() == 4 and ys.min() == ys.max(), "alle starten auf gleicher Höhe %s" % str(ys))
			_check(absf(d.flag_pos.y - top_y) <= 1.0, "Flagge ganz oben (y %.0f, Gipfel %.0f)" % [d.flag_pos.y, top_y])
	# Countdown überspringen.
	main.countdown_remaining = 0.01
	await _wait(0.2)
	_check(d.running, "gestartet nach dem Countdown")
	_check(main.sudden_death_timer.is_stopped(), "kein Sudden Death")
	if id == "race":
		await _check_race_extras(d)
	if id == "hill":
		var z0: Vector2 = d.zone_center
		var ok_cells := true
		for i in range(12):
			await _wait(0.5)
			if ArenaMode.active and ArenaMode.grid != null:
				ok_cells = ok_cells and d._hill_arena_cell_ok(d._hill_cell)
			else:
				ok_cells = ok_cells and d._hill_side_cell_ok(d._hill_cell)
		_check(d.zone_center.distance_to(z0) > 20.0, "Zone wandert (%s -> %s)" % [str(z0), str(d.zone_center)])
		_check(ok_cells, "Zone bleibt auf begehbarem Boden")
	if id == "coins":
		_check(d.coins.size() >= 5, "Münzen liegen (%d)" % d.coins.size())
	if id == "ballpit":
		_check(get_tree().get_nodes_in_group("challenge_ball").size() >= 20, "Bälle gespawnt")
	if ChallengeDefs.max_respawns(id) >= 0:
		await _check_respawn_limit(d)
	# Zeitraffer bis zum Ende.
	Engine.time_scale = SPEED
	Engine.physics_ticks_per_second = int(60 * SPEED)
	Engine.max_physics_steps_per_frame = 40
	# Abbruch nach reichlich Echtzeit, falls die Physik nicht mitkommt.
	var limit := float(d.def.get("time", 60.0)) / SPEED * 4.0 + 10.0
	var real := 0.0
	var killed_once := false
	while is_instance_valid(d) and not d.finished and real < limit:
		await _wait(0.5)
		real += 0.5
		var t := float(d.def.get("time", 60.0)) - d.time_left
		# Einmal einen Spieler sterben lassen: Wiedereinstieg prüfen.
		if not killed_once and t > 8.0 and ChallengeDefs.respawn_delay(id) >= 0.0:
			var victim: Player = main.get_player(2)
			if victim != null and is_instance_valid(victim) and not victim.is_dead:
				killed_once = true
				victim.take_damage(99999.0, Vector2.ZERO)
				await _wait(0.05)
				_check(Global.current_state == Global.GameState.PLAYING, "Runde läuft nach Tod weiter")
				await _wait(3.0 / SPEED + 0.2)
				var back: Player = main.get_player(2)
				_check(back != null and is_instance_valid(back) and not back.is_dead and back.current_health > 0.0, "Spieler 2 ist wieder da")
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	var vals := []
	if is_instance_valid(d):
		for team in d.scores.keys():
			vals.append("%s=%s" % [d.team_label(int(team)), d.value_text(int(team))])
		print("  Wertung: " + ", ".join(vals))
		print("  Spielzeit %.0f s, entschieden: %s, Sieger: %d" % [float(d.def.get("time", 60.0)) - d.time_left, str(d.finished), d.winner_slot])
	var decided: bool = (is_instance_valid(d) and d.finished) or Global.current_state != Global.GameState.PLAYING
	_check(decided, "Challenge entschieden")
	_check(Global.current_state != Global.GameState.PLAYING, "Runde beendet (Draft/Matchende)")
	main.card_draft_ui.close_draft()
	get_tree().paused = false
	Global.current_state = Global.GameState.PLAYING

# Booster-Felder und Powerup-Kisten im Wettrennen.
func _check_race_extras(d: ChallengeDirector) -> void:
	var pads: ArenaBoostPads = null
	for c in main.level_generator.get_children():
		if c is ArenaBoostPads:
			pads = c
	var want_pads := (ArenaBuilder.current_map.get("boosts", []) as Array).size()
	_check(pads != null and pads.pads.size() == want_pads, "%d Booster-Felder" % want_pads)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var boxes := 0
	for pu in d._race_powerups:
		if pu != null and is_instance_valid(pu):
			boxes += 1
	var want_boxes := (ArenaBuilder.current_map.get("powerup_spots", []) as Array).size()
	_check(boxes == d.race_powerup_spots.size() and boxes == want_boxes, "Powerup-Kisten liegen (%d)" % boxes)
	# Spieler 1 auf ein Booster-Feld stellen: Schub in Pfeilrichtung.
	var p: Player = main.get_player(1)
	if pads != null and p != null:
		var pad: Dictionary = pads.pads[1]
		# Bot-Steuerung kurz anhalten, sonst lenkt der Bot gegen den Schub.
		var ai := p.get_node_or_null("AIController")
		if ai != null:
			ai.process_mode = Node.PROCESS_MODE_DISABLED
		# Nicht mitten im Sprung oder Abprall aus einem Loch testen.
		var settle := 0.0
		while settle < 3.0 and (not p.arena_grounded or float(p.get_meta("abyss_bounce", 0.0)) > 0.0):
			await get_tree().physics_frame
			settle += 1.0 / 60.0
		var normal_speed := p._current_ground_speed()
		p.boost_pad_timer = 0.0
		# Laufende Fähigkeit (Ansturm, Dash) hält sonst ihr eigenes Tempo.
		if p.has_method("interrupt_rush"):
			p.interrupt_rush()
		p.global_position = (pad["rect"] as Rect2).get_center()
		p.velocity = Vector2.ZERO
		await get_tree().physics_frame
		await get_tree().physics_frame
		_check(p.boost_pad_timer > 0.0, "Booster löst aus")
		_check(p.velocity.dot(pad["dir"]) > normal_speed * 1.2, "Schub in Pfeilrichtung (%.0f, normal %.0f)" % [p.velocity.dot(pad["dir"]), normal_speed])
		if ai != null:
			ai.process_mode = Node.PROCESS_MODE_INHERIT
	# Turbo einsammeln.
	if p != null:
		var before := p._current_ground_speed()
		p.apply_powerup("turbo")
		_check(p.powerup_turbo_timer > 3.5 and p._current_ground_speed() > before * 1.2, "Turbo macht schneller")
		p.powerup_turbo_timer = 0.0
		p.boost_pad_timer = 0.0
	# Eine Kiste einsammeln: nach der Wartezeit wächst sie nach.
	var first = d._race_powerups[0]
	if first != null and is_instance_valid(first) and p != null:
		first._collect(p)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_check(d._race_powerups[0] == null, "Kiste weg nach dem Einsammeln")
		await _wait(ChallengeDirector.RACE_POWERUP_RESPAWN + 0.3)
		var again = d._race_powerups[0]
		_check(again != null and is_instance_valid(again), "Kiste wächst nach")
