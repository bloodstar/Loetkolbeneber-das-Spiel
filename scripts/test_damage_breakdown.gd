extends Node2D

## Test Schadens-Statistik (2026-12-14): Kuchen "Schaden nach Quelle" und
## "Schaden erhalten von" im Charakterbogen / in der Match-Übersicht.

var _failed: int = 0
var shot_dir: String = ""

func _check(cond: bool, text: String) -> void:
	if cond:
		print("[OK] ", text)
	else:
		_failed += 1
		printerr("[FAIL] ", text)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _shot(name: String) -> void:
	if shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_dir + "/" + name + ".png")

func _ready() -> void:
	shot_dir = OS.get_environment("GUI_SHOTS")
	CardStats.set_persistence_enabled(false)
	CardStats.auto_evaluation_enabled = false
	Global.lobby_autosave_enabled = false
	get_tree().create_timer(40.0, true).timeout.connect(func():
		printerr("[TEST] TIMEOUT")
		get_tree().quit(1)
	)
	Global.set_match_mode(Global.MATCH_MODE_FFA)
	Global.set_player_count(3)
	Global.set_player_hero(1, "spore")
	Global.set_player_hero(2, "volt")
	Global.set_player_hero(3, "ignis")
	Global.set_selected_map("weite")
	Global.reset_match()
	var main = load("res://scenes/main.tscn").instantiate()
	main.skip_menu = true
	main.kill_cam_enabled = false
	add_child(main)
	await _wait(0.3)
	var a: Player = main.get_player(1)
	var b: Player = main.get_player(2)
	var c: Player = main.get_player(3)
	_check(a != null and b != null and c != null, "Spieler gespawnt")
	if a == null or b == null or c == null:
		get_tree().quit(1)
		return
	for p in [a, b, c]:
		p.is_bot = true
		var ai = p.get_node_or_null("AIController")
		if ai:
			ai.queue_free()
		p.max_health = 100000.0
		p.current_health = 100000.0
		p.current_shield = 0.0
		p.armor_percent = 0.0
	await _wait(0.1)
	Global.reset_damage_detail()

	# Spieler 1 trifft Spieler 2 mit Schuss, Fähigkeit, Gift; Spieler 3 trifft 2.
	b.take_damage(40.0, Vector2.ZERO, a)
	a.ability_timer = 1.0
	a._ability_hit(b, 30.0, Vector2.ZERO)
	b.apply_poison(2, 10.0, null, a)
	b._in_dot_tick = true
	b.pending_damage_cause = "poison"
	b.take_damage(10.0)
	b._in_dot_tick = false
	c.take_damage(5.0, Vector2.ZERO, a)
	b.take_damage(25.0, Vector2.ZERO, c)
	# Selbstschaden (halbiert) und Umgebung.
	b.take_damage(20.0, Vector2.ZERO, b)
	Player.damage_with_cause(b, 15.0, Vector2.ZERO, "lava")

	var d1: Dictionary = Global.get_damage_detail(1)
	var d2: Dictionary = Global.get_damage_detail(2)
	print("detail 1: ", d1)
	print("detail 2: ", d2)
	var dealt: Dictionary = d1["dealt"]
	_check(is_equal_approx(float(dealt.get("shot", 0.0)), 45.0), "Schüsse von Spieler 1 (40 + 5)")
	_check(is_equal_approx(float(dealt.get("hero:spore:ability", 0.0)), 30.0), "Fähigkeit von Spieler 1 als hero:spore:ability")
	_check(is_equal_approx(float(dealt.get("poison", 0.0)), 10.0), "Gift wird Spieler 1 zugerechnet")
	var taken: Dictionary = d2["taken"]
	_check(is_equal_approx(float(taken.get("p1", 0.0)), 80.0), "Spieler 2 erhielt 80 von Spieler 1")
	_check(is_equal_approx(float(taken.get("p3", 0.0)), 25.0), "Spieler 2 erhielt 25 von Spieler 3")
	_check(float(taken.get("p2", 0.0)) > 0.0, "Selbstschaden bei Spieler 2 (%s)" % taken.get("p2", 0.0))
	_check(is_equal_approx(float(taken.get("env", 0.0)), 15.0), "Lava als Umgebung")
	_check(not (d2["dealt"] as Dictionary).has("self"), "Selbstschaden nicht im Kuchen")

	# Online: Detail reist mit dem Match-Ende zu den Clients.
	var copy := Global.get_all_damage_detail()
	Global.set_network_match_over(0, Global.get_match_stats(), "", copy)
	_check(is_equal_approx(float(Global.get_damage_detail(2)["taken"].get("p1", 0.0)), 80.0), "Detail übersteht set_network_match_over")
	await _wait(0.3)

	# Match-Übersicht nach Matchende.
	main.hud._show_match_overview(2)
	await _wait(0.3)
	await _shot("overview_p2")
	main.hud._show_match_overview(1)
	await _wait(0.3)
	await _shot("overview_p1")
	main.hud._overview.visible = false
	Global.reset_damage_detail()
	main.hud._show_match_overview(3)
	await _wait(0.2)
	await _shot("overview_empty")

	if _failed == 0:
		print("[TEST] ALLE OK")
	get_tree().quit(1 if _failed > 0 else 0)
