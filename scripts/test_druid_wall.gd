extends Node2D

## Test Wurzelwall: Erscheinungsschaden + Verlangsamung, Elementarwand-Berührung,
## Screenshots von Wachstum und Element-Optik (Seitenansicht und Arena).
## Start: godot --path . scenes/test_druid_wall.tscn (mit Fenster für Bilder)

var _failed: int = 0
var main = null
var shots := "/tmp/dw_shots/"

func _check(cond: bool, text: String) -> void:
	if cond:
		print("[OK] ", text)
	else:
		_failed += 1
		printerr("[FAIL] ", text)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _shot(name: String, center: Vector2, size := Vector2(420, 300)) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var cam := get_viewport().get_camera_2d()
	var xf := get_viewport().get_canvas_transform()
	var sp := xf * center
	var r := Rect2i(Vector2i(sp - size * 0.5), Vector2i(size))
	r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if r.size.x > 10 and r.size.y > 10:
		img = img.get_region(r)
	img.save_png(shots + name + ".png")

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(shots)
	CardStats.set_persistence_enabled(false)
	CardStats.auto_evaluation_enabled = false
	Global.lobby_autosave_enabled = false
	get_tree().create_timer(120.0, true).timeout.connect(func():
		printerr("[TEST] TIMEOUT")
		get_tree().quit(1))
	var pair := await _start_match(Global.GAME_MODE_SIDE)
	await _test_side(pair[0], pair[1])
	pair = await _start_match(Global.GAME_MODE_ARENA)
	await _test_arena(pair[0], pair[1])
	print("[TEST] Fertig, Fehler: %d" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)

func _start_match(mode: String) -> Array:
	if main != null:
		main.queue_free()
		await _wait(0.3)
	Global.set_match_mode(Global.MATCH_MODE_FFA)
	Global.set_player_count(2)
	Global.set_player_hero(1, "druid")
	Global.set_player_hero(2, "bastion")
	Global.set_game_mode(mode)
	Global.reset_match()
	SideLevels.test_map_id = "weite"
	ArenaMaps.test_map_id = "arena_hafen" if mode == Global.GAME_MODE_ARENA else ""
	main = load("res://scenes/main.tscn").instantiate()
	main.skip_menu = true
	main.kill_cam_enabled = false
	add_child(main)
	await _wait(0.5)
	var p1: Player = main.get_player(1)
	var p2: Player = main.get_player(2)
	for p in [p1, p2]:
		p.is_bot = false
		p.control_enabled = true
		p.is_invulnerable = false
		p.max_health = 3000.0
		p.current_health = 3000.0
		var ai = p.get_node_or_null("AIController")
		if ai != null:
			ai.queue_free()
	await _wait(1.5)
	return [p1, p2]

func _cast(druid: Player, dir: Vector2) -> DruidWall:
	druid.aim_direction = dir
	druid._cast_has_target = false
	druid._place_druid_wall()
	var newest: DruidWall = null
	for w in get_tree().get_nodes_in_group("druid_wall"):
		if not w.is_queued_for_deletion():
			newest = w
	return newest

func _test_side(druid: Player, foe: Player) -> void:
	druid.velocity = Vector2.ZERO
	await _wait(0.3)
	# Gegner genau dort, wo die Wand erscheint.
	foe.global_position = druid.global_position + Vector2(Player.DRUID_WALL_DISTANCE + 11.0, 0.0)
	foe.velocity = Vector2.ZERO
	await _wait(0.1)
	var hp0 := foe.current_health + foe.current_shield
	var w := _cast(druid, Vector2.RIGHT)
	await _wait(0.05)
	var dmg := hp0 - (foe.current_health + foe.current_shield)
	_check(absf(dmg - 20.0) < 0.5, "Erscheinen macht 20 Schaden (%.1f)" % dmg)
	_check(foe.time_slow_timer > 2.5 and absf(foe.time_slow_mult - 0.8) < 0.01, "Verlangsamt 20 %% für 3 s (%.2f, %.2f)" % [foe.time_slow_timer, foe.time_slow_mult])
	_check(foe.vine_snare_timer > 2.5, "Ranken-Optik am Gegner läuft")
	await _shot("side_snare", foe.global_position, Vector2(200, 160))
	await _wait(1.0)
	await _shot("side_snare_b", foe.global_position, Vector2(200, 160))
	# Mehr Fähigkeitsschaden zählt mit.
	druid.ability_damage_mult = 1.5
	for o in get_tree().get_nodes_in_group("druid_wall"):
		o.queue_free()
	await _wait(0.1)
	foe.global_position = druid.global_position + Vector2(Player.DRUID_WALL_DISTANCE + 11.0, 0.0)
	await _wait(0.1)
	hp0 = foe.current_health + foe.current_shield
	_cast(druid, Vector2.RIGHT)
	await _wait(0.05)
	dmg = hp0 - (foe.current_health + foe.current_shield)
	_check(absf(dmg - 30.0) < 0.5, "Kraftkarten: 30 Schaden bei x1.5 (%.1f)" % dmg)
	druid.ability_damage_mult = 1.0
	# Weit weg: kein Schaden.
	for o in get_tree().get_nodes_in_group("druid_wall"):
		o.queue_free()
	foe.global_position = druid.global_position + Vector2(400.0, 0.0)
	await _wait(0.4)
	hp0 = foe.current_health + foe.current_shield
	_cast(druid, Vector2.RIGHT)
	await _wait(0.05)
	_check(is_equal_approx(hp0, foe.current_health + foe.current_shield), "Gegner weit weg bleibt heil")
	# Wachstum (Bilder) mit schräger Wand in der Luft.
	for o in get_tree().get_nodes_in_group("druid_wall"):
		o.queue_free()
	await _wait(0.2)
	w = _cast(druid, Vector2(0.6, -0.8).normalized())
	var c := w.global_position
	for t in [0.06, 0.14, 0.24, 0.5]:
		await _wait(t - w.age() if t > w.age() else 0.0)
		await _shot("side_grow_%03d" % int(t * 1000.0), c)
	# Elementarwand mit allen vier Elementen nacheinander.
	druid.ability_evolutions.append("druid_elemental")
	var kinds := {"poison": {}, "fire": {"fire_shot": true}, "frost": {"freeze_duration": 0.5}, "shock": {"lightning_shot": true}}
	for k in kinds:
		for o in get_tree().get_nodes_in_group("druid_wall"):
			o.queue_free()
		druid.fire_shot = false
		druid.freeze_duration = 0.0
		druid.lightning_shot = false
		for prop in kinds[k]:
			druid.set(prop, kinds[k][prop])
		foe.global_position = druid.global_position + Vector2(400.0, 0.0)
		await _wait(0.2)
		w = _cast(druid, Vector2(0.6, -0.8).normalized())
		_check(w.element_kinds.has(k), "Elementarwand zeigt %s (%s)" % [k, w.element_kinds])
		await _wait(0.9)
		await _shot("side_element_%s" % k, w.global_position)
	druid.fire_shot = false
	druid.freeze_duration = 0.0
	druid.lightning_shot = false
	# Berührung: ohne Waffenelement Dornengift.
	for o in get_tree().get_nodes_in_group("druid_wall"):
		o.queue_free()
	foe.global_position = druid.global_position + Vector2(400.0, 0.0)
	await _wait(0.2)
	w = _cast(druid, Vector2.RIGHT)
	await _wait(0.5)
	foe.poison_ticks_left = 0
	foe.global_position = w.global_position + Vector2(w.thickness * 0.5 + 14.0, 0.0)
	foe.velocity = Vector2.ZERO
	await _wait(0.4)
	_check(foe.poison_ticks_left > 0, "Berührung vergiftet (%d Stapel)" % foe.poison_ticks_left)
	druid.ability_evolutions.erase("druid_elemental")

func _test_arena(druid: Player, foe: Player) -> void:
	await _wait(2.5)
	foe.global_position = druid.global_position + Vector2(400.0, 0.0)
	var dir := Vector2(1, 0.3).normalized()
	var w := _cast(druid, dir)
	_check(w != null, "Arena: Wand steht")
	var c := w.global_position
	for t in [0.08, 0.18, 0.3, 0.9]:
		await _wait(t - w.age() if t > w.age() else 0.0)
		await _shot("arena_grow_%03d" % int(t * 1000.0), c + Vector2(0, -60), Vector2(520, 380))
	# Elementarwand Feuer in der Arena.
	druid.ability_evolutions.append("druid_elemental")
	druid.fire_shot = true
	for o in get_tree().get_nodes_in_group("druid_wall"):
		o.queue_free()
	await _wait(0.2)
	w = _cast(druid, dir)
	await _wait(1.0)
	await _shot("arena_element_fire", w.global_position + Vector2(0, -60), Vector2(520, 380))
	# Erscheinen trifft auch in der Arena.
	for o in get_tree().get_nodes_in_group("druid_wall"):
		o.queue_free()
	druid.ability_evolutions.erase("druid_elemental")
	druid.fire_shot = false
	await _wait(0.2)
	foe.global_position = druid.global_position + dir * (Player.DRUID_WALL_DISTANCE + 11.0)
	foe.arena_z = druid.arena_z
	await _wait(0.1)
	var hp0 := foe.current_health + foe.current_shield
	_cast(druid, dir)
	await _wait(0.05)
	var dmg := hp0 - (foe.current_health + foe.current_shield)
	_check(dmg > 19.0, "Arena: Erscheinen trifft (%.1f)" % dmg)
	await _wait(0.2)
	await _shot("arena_snare", foe.global_position + Vector2(0, -30), Vector2(300, 240))
