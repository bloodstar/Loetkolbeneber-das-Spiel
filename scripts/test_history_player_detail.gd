extends Node2D

## Test Matchverlauf (2026-12-16): Pro Spieler Statistik, die zwei
## Schadens-Kuchen und die Karten auch beim Ansehen eines alten Matches.

const HistoryScreenScript := preload("res://scripts/ui/match_history_screen.gd")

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

func _count_pies(node: Node) -> int:
	var n := 0
	if node.get_script() == preload("res://scripts/ui/damage_breakdown.gd") and node is Control and (node as Control).custom_minimum_size.x > 0.0 and not (node is HBoxContainer):
		n += 1
	for c in node.get_children():
		n += _count_pies(c)
	return n

func _has_text(node: Node, text: String) -> bool:
	if node is Label and (node as Label).text.contains(text):
		return true
	if node is Button and (node as Button).text.contains(text):
		return true
	for c in node.get_children():
		if _has_text(c, text):
			return true
	return false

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
	b.take_damage(40.0, Vector2.ZERO, a)
	a.ability_timer = 1.0
	a._ability_hit(b, 30.0, Vector2.ZERO)
	c.take_damage(15.0, Vector2.ZERO, a)
	b.take_damage(25.0, Vector2.ZERO, c)
	a.take_damage(12.0, Vector2.ZERO, b)
	a.take_damage(6.0, Vector2.ZERO, a)
	var given := 0
	for card in CardDatabase.get_random_cards(12, [], "spore"):
		if given >= 5:
			break
		if Global.add_card_to_player(1, card):
			given += 1

	var record: Dictionary = main.build_match_record(1)
	var p1: Dictionary = {}
	for p in record["players"]:
		if int(p["slot"]) == 1:
			p1 = p
	_check(p1.has("damage_detail"), "Datensatz enthält Schadens-Aufschlüsselung pro Spieler")
	_check(float((p1.get("damage_detail", {}) as Dictionary).get("dealt", {}).size()) > 0, "Spieler 1 hat Schaden nach Quelle")

	# Nach dem Speichern ist das laufende Match weg: alte Daten dürfen nicht aus Global kommen.
	Global.reset_damage_detail()
	var screen = HistoryScreenScript.new()
	add_child(screen)
	screen._record = record
	screen.visible = true
	screen._build_detail()
	await _wait(0.3)
	_check(_has_text(screen, "SPIELER-STATISTIK"), "Abschnitt Spieler-Statistik da")
	_check(_count_pies(screen._player_box) == 2, "Zwei Kuchen für Spieler 1 (%d)" % _count_pies(screen._player_box))
	_check(_has_text(screen._player_box, "KARTEN (%d)" % given), "Karten von Spieler 1 gelistet")
	_check(_has_text(screen._player_box, "Selbst"), "Selbstschaden im Kuchen 'erhalten von'")
	await _shot("history_player1")
	screen._detail_scroll.scroll_vertical = 420
	await _wait(0.1)
	await _shot("history_player1_scrolled")

	screen._show_player(2)
	await _wait(0.2)
	_check(_count_pies(screen._player_box) == 2, "Umschalten auf Spieler 2 zeigt Kuchen")
	await _shot("history_player2")

	# Altes Match ohne Aufschlüsselung: Hinweis statt Absturz.
	for p in record["players"]:
		p.erase("damage_detail")
	screen._build_detail()
	await _wait(0.2)
	_check(_has_text(screen._player_box, "nach diesem Update"), "Altes Match zeigt Hinweis")

	if _failed == 0:
		print("[TEST] ALLE OK")
	get_tree().quit(1 if _failed > 0 else 0)
