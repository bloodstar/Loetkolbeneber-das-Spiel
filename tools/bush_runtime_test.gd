extends Node

## Laufzeit-Test für Gebüsch/Rauch (LevelBush): Verstecken, Hineinsehen,
## Aufdecken durch Angriffe, Bots.
## Aufruf: godot --headless res://tools/bush_runtime_test.tscn
## Mit --shots=<ordner> (echter Renderer nötig) entstehen Bilder der Maps.

const LevelBushScript := preload("res://scripts/level/level_bush.gd")
const MAPS := ["grasarena", "weite", "wuestenruine", "eisgrotte", "neonfabrik"]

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

func _start(map_id: String) -> LevelGenerator:
	main._start_fresh_round(4242, map_id)
	await get_tree().physics_frame
	main.countdown_active = false
	Global.current_state = Global.GameState.PLAYING
	p1 = main.get_player(1)
	p2 = main.get_player(2)
	for p in [p1, p2]:
		p.is_bot = false
		p.max_health = 100000.0
		p.current_health = 100000.0
		p.control_enabled = true
		p.velocity = Vector2.ZERO
	return main.level_generator

func _bushes(level: Node) -> Array:
	var out: Array = []
	for c in level.get_children():
		if c.get_script() == LevelBushScript:
			out.append(c)
	return out

func _center(b) -> Vector2:
	return b.global_position + b.area.size * 0.5 + Vector2(0, b.area.size.y * 0.2)

func _park(p: Player, pos: Vector2) -> void:
	p.global_position = pos
	p.velocity = Vector2.ZERO

func _settle() -> void:
	for i in 3:
		await get_tree().process_frame

func _ready() -> void:
	Global.set_player_count(2)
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
		var level := await _start(map_id)
		var bushes := _bushes(level)
		_check(bushes.size() >= 2, "Gebüsche gebaut (%d)" % bushes.size())
		var styles: Dictionary = {}
		for b in bushes:
			styles[b.style] = true
		print("  Stile: ", styles.keys())
		if shots_dir != "":
			await _shot(level, map_id, shots_dir, bushes)

	print("== Regeln ==")
	var level := await _start("grasarena")
	var bushes := _bushes(level)
	var b0 = bushes[0]
	var b1 = bushes[1]
	_park(p1, _center(b0))
	_park(p2, _center(b1))
	await _settle()
	_check(p1.current_bush == b0, "Spieler 1 steht im Gebüsch")
	_check(p1.is_in_bush_cover(), "Spieler 1 ist versteckt")
	_check(p1.is_concealed_from(p2), "Gegner im anderen Gebüsch sieht ihn nicht")
	_check(not p1.is_concealed_from(p1), "man sieht sich selbst")
	_park(p2, _center(b0) + Vector2(10, 0))
	await _settle()
	_check(not p1.is_concealed_from(p2), "Gegner im selben Gebüsch sieht ihn")
	_park(p2, Vector2(b0.global_position.x - 200.0, _center(b0).y))
	await _settle()
	_check(p2.current_bush == null, "Spieler 2 steht draußen")
	_check(p1.is_concealed_from(p2), "Gegner draußen sieht ihn nicht")
	# Geteilter Bildschirm mit zwei Menschen: nur ein Hauch.
	await _wait(0.4)
	_check(p1.modulate.a <= 0.15, "geteilter Bildschirm: fast unsichtbar (%.2f)" % p1.modulate.a)
	_check(p2.modulate.a > 0.95, "Spieler draußen bleibt sichtbar")
	# Gegen einen Bot: man sieht sich halb durchsichtig.
	p2.is_bot = true
	await _wait(0.4)
	_check(absf(p1.modulate.a - Player.BUSH_SEEN_ALPHA) < 0.05, "gegen Bot: halb durchsichtig (%.2f)" % p1.modulate.a)
	# Bot im Gebüsch, Mensch draußen: ganz weg.
	p2.is_bot = false
	p1.is_bot = true
	await _wait(0.4)
	_check(p1.modulate.a < 0.02, "Bot im Gebüsch ist unsichtbar (%.2f)" % p1.modulate.a)
	p1.is_bot = false
	# Angriff verrät.
	p1.current_ammo = p1.max_ammo
	p1.fire_timer = 0.0
	p1.is_reloading = false
	p1.shoot()
	_check(p1.bush_reveal_timer > 0.0, "Schuss setzt Aufdeck-Zeit")
	_check(not p1.is_concealed_from(p2), "nach dem Schuss kurz sichtbar")
	await _wait(Player.BUSH_REVEAL_TIME + 0.2)
	_check(p1.is_concealed_from(p2), "danach wieder versteckt")
	# Bot-KI: weit weg sieht der Bot nicht hinein.
	p2.is_bot = true
	var ai = null
	for c in p2.get_children():
		if c.has_method("_in_bush"):
			ai = c
	if ai == null:
		var AiScript = load("res://scripts/ai_controller.gd")
		ai = AiScript.new()
		ai.player = p2
	_check(ai._in_bush(p1), "Bot draußen sieht nicht hinein")
	_park(p2, _center(b0) + Vector2(-80, 0))
	await _settle()
	_check(not ai._in_bush(p1), "Bot nah am Gebüsch entdeckt ihn")
	# Leere Vorderseite blendet nur aus, wenn ein Mensch drin steht.
	p2.is_bot = false
	_park(p2, Vector2(b0.global_position.x - 300.0, _center(b0).y))
	_park(p1, Vector2(b0.global_position.x - 400.0, _center(b0).y))
	await _settle()
	_check(not b0._viewer_inside(), "leeres Gebüsch: niemand sieht hinein")

	print("")
	if failures.is_empty():
		print("ALLE GEBÜSCH-TESTS OK")
	else:
		print("FEHLER: ", failures.size())
	get_tree().quit(1 if not failures.is_empty() else 0)

func _shot(level: Node, map_id: String, dir: String, bushes: Array) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	# Spieler 1 ins erste Gebüsch, Spieler 2 daneben nach draußen.
	_park(p1, _center(bushes[0]))
	_park(p2, Vector2(bushes[0].global_position.x - 90.0, _center(bushes[0]).y))
	await _wait(4.0)
	_park(p1, _center(bushes[0]))
	_park(p2, Vector2(bushes[0].global_position.x - 90.0, _center(bushes[0]).y))
	await _wait(0.5)
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [dir, map_id])
	print("  Bild: %s/%s.png" % [dir, map_id])
