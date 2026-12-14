extends Node

## Laufzeit-Test für Löcher/offenen Rand in der Arena (ArenaMaps "o", "abyss").
## Aufruf: godot --headless res://tools/abyss_runtime_test.tscn
## Mit --shots=<ordner> (echter Renderer) entstehen Bilder der Karten.

const MAPS := ["arena_lavainsel", "arena_wolkeninseln", "arena_sternenriff"]

var failures: Array[String] = []
var main: Node
var p1: Player
var p2: Player

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		print("  FAIL " + msg)
		failures.append(msg)

func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout

func _start(map_id: String) -> void:
	main._start_fresh_round(4242, map_id)
	await get_tree().physics_frame
	main.countdown_active = false
	Global.current_state = Global.GameState.PLAYING
	p1 = main.get_player(1)
	p2 = main.get_player(2)
	for p in [p1, p2]:
		p.is_bot = false
		p.control_enabled = true
		p.velocity = Vector2.ZERO

func _cell_center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * LevelGenerator.TILE_SIZE

func _park(p: Player, pos: Vector2) -> void:
	p.global_position = pos
	p.velocity = Vector2.ZERO
	p.arena_z = 0.0
	p.arena_vz = 0.0
	p.arena_grounded = true

func _ready() -> void:
	Global.set_player_count(2)
	Global.set_game_mode("arena")
	main = load("res://scenes/main.tscn").instantiate()
	main.skip_menu = true
	add_child(main)
	await _wait(0.3)
	var shots_dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)

	for map_id in MAPS:
		print("== %s ==" % map_id)
		await _start(map_id)
		var grid := ArenaMode.grid
		_check(ArenaMode.active and grid != null, "Arena aktiv")
		_check(grid.open_edge, "offener Rand")
		_check(grid.holes.size() > 20, "Löcher (%d)" % grid.holes.size())
		_check(grid.is_hole(Vector2i(-1, 3)), "außerhalb = Abgrund")
		for c in ArenaBuilder.spawn_cells:
			var ok := true
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					if grid.is_hole(c + Vector2i(dx, dy)):
						ok = false
			_check(ok, "Spawn %s nicht am Loch" % [c])
		_check(main.arena_view != null and main.arena_view.get_node_or_null("AbyssBackground") != null, "Abgrund-Hintergrund gebaut")
		if shots_dir != "":
			await _shot(map_id, shots_dir)

	# Abprallen: Spieler läuft in den Lavaschlund, prallt ab und landet
	# wieder auf dem Boden, mit Schaden. Mit wenig Leben stirbt er.
	print("== Abprallen ==")
	await _start("arena_lavainsel")
	var grid2 := ArenaMode.grid
	_check(not grid2.is_hole(Vector2i(16, 13)) and grid2.is_hole(Vector2i(19, 13)), "Testzellen")
	for dirv in [Vector2(300, 0), Vector2(0, 300), Vector2(212, 212)]:
		var startc := Vector2i(16, 13) if dirv.x > 0.0 else Vector2i(22, 9)
		if dirv.y > 0.0 and dirv.x > 0.0:
			startc = Vector2i(16, 9)
		_park(p1, _cell_center(startc))
		p1.current_health = 100.0
		p1.current_shield = 0.0
		var fell := false
		var landed_ok := false
		var bounces := 0
		var was_in := false
		for i in 240:
			if not fell:
				p1.velocity = dirv
			await get_tree().physics_frame
			var inside := p1.arena_z < -4.0
			if inside and not was_in:
				bounces += 1
			was_in = inside
			if inside:
				fell = true
			if fell and p1.arena_grounded and not grid2.hole_at(p1.global_position):
				landed_ok = true
				break
		_check(fell and landed_ok and bounces == 1, "Richtung %s: abgeprallt, wieder auf Boden (Stürze %d, HP %.0f)" % [dirv, bounces, p1.current_health])
		_check(p1.current_health < 100.0 and p1.current_health > 50.0, "Abprall-Schaden (HP %.0f)" % p1.current_health)
	# Mit wenig Leben: tot, Ursache Abgrund.
	_park(p1, _cell_center(Vector2i(16, 13)))
	p1.current_health = 5.0
	p1.current_shield = 0.0
	var died := [false]
	p1.died.connect(func(_i): died[0] = true)
	for i in 120:
		if is_instance_valid(p1):
			p1.velocity = Vector2(300, 0)
		await get_tree().physics_frame
		if died[0] or not is_instance_valid(p1):
			break
	_check(died[0], "mit wenig Leben stirbt man beim Abprallen")
	_check(not is_instance_valid(p1) or p1.last_hit_cause == "abyss", "Todesursache Abgrund")

	# Sprung über eine Lücke (Wolkeninseln: (14, 11) ist Loch, 13 und 15 Boden).
	print("== Sprung über Lücke ==")
	await _start("arena_wolkeninseln")
	var g3 := ArenaMode.grid
	_check(g3.is_hole(Vector2i(14, 11)) and not g3.is_hole(Vector2i(13, 11)) and not g3.is_hole(Vector2i(15, 11)), "Lücke 1 Kachel")
	_park(p1, _cell_center(Vector2i(13, 11)) + Vector2(4, 0))
	p1.current_health = 100.0
	var spd := p1._current_ground_speed()
	print("  Laufgeschwindigkeit ", spd)
	ArenaMotion.jump(p1)
	var landed := false
	for i in 60:
		p1.velocity = Vector2(spd, 0)
		await get_tree().physics_frame
		if not is_instance_valid(p1) or p1.is_dead:
			break
		if p1.arena_grounded and p1.global_position.x > 15 * 36:
			landed = true
			break
	_check(landed and is_instance_valid(p1) and p1.arena_z >= 0.0, "Sprung über die Lücke landet drüben")

	# Unverwundbar: prallt ohne Schaden ab und steht wieder.
	print("== Unverwundbar ==")
	_park(p2, _cell_center(Vector2i(13, 12)))
	await get_tree().physics_frame
	p2.powerup_invuln_timer = 10.0
	p2.is_invulnerable = true
	var hp2 := p2.current_health
	var fell := false
	for i in 150:
		if not fell:
			p2.velocity = Vector2(300, 0)
		await get_tree().physics_frame
		if p2.arena_z < -20.0:
			fell = true
	_check(fell, "Unverwundbarer ist gefallen")
	_check(is_instance_valid(p2) and not p2.is_dead and p2.current_health == hp2, "ohne Schaden zurück (HP %.0f)" % p2.current_health)
	_check(is_instance_valid(p2) and p2.arena_grounded and not ArenaMode.grid.hole_at(p2.global_position), "wieder auf dem Boden")
	p2.powerup_invuln_timer = 0.0
	p2.is_invulnerable = false

	# Bot-Wegsuche springt über die Lücke.
	var path := ArenaBot._bfs(Vector2i(10, 11), Vector2i(20, 11), 0.0)
	_check(not path.is_empty(), "Bot-Weg über die Lücke (%d)" % path.size())

	print("")
	if failures.is_empty():
		print("ALLE TESTS OK")
	else:
		print("FEHLER: %d" % failures.size())
		for f in failures:
			print("  - " + f)
	get_tree().quit(1 if not failures.is_empty() else 0)

func _shot(map_id: String, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var cam: Camera2D = main.camera
	for p in [p1, p2]:
		p.control_enabled = false
	_park(p1, _cell_center(ArenaBuilder.spawn_cells[0]))
	_park(p2, _cell_center(ArenaBuilder.spawn_cells[1]))
	await _wait(4.0)
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [dir, map_id])
	# Kamera an einen Rand schieben (Parallax sichtbar).
	var g := ArenaMode.grid
	_park(p1, _cell_center(Vector2i(g.width / 2, g.height - 5)))
	_park(p2, _cell_center(Vector2i(g.width / 2 + 2, g.height - 5)))
	await _wait(1.0)
	img = get_viewport().get_texture().get_image()
	img.save_png("%s/%s_rand.png" % [dir, map_id])
