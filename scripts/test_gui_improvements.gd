extends Node2D

## Test GUI-Verbesserungen 2026-12-04: Ausgrauen beim Blutritter, Zahlen auf
## den Feldern, Schadenszahlen, Killfeed, Warnung bei wenig Leben.

const ID := "vampire_melee"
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
	GameSettings.show_damage_numbers = true
	GameSettings.show_kill_feed = true
	GameSettings.low_hp_warning = true
	Global.set_match_mode(Global.MATCH_MODE_FFA)
	Global.set_player_count(2)
	Global.set_player_hero(1, ID)
	Global.set_player_hero(2, "volt")
	Global.set_selected_map("weite")
	Global.reset_match()
	var main = load("res://scenes/main.tscn").instantiate()
	main.skip_menu = true
	main.kill_cam_enabled = false
	add_child(main)
	await _wait(0.3)
	var vamp: Player = main.get_player(1)
	var foe: Player = main.get_player(2)
	_check(vamp != null and foe != null, "Spieler gespawnt")
	if vamp == null or foe == null:
		get_tree().quit(1)
		return
	vamp.is_bot = false
	vamp.control_enabled = true
	foe.is_bot = true
	for p in [vamp, foe]:
		var ai = p.get_node_or_null("AIController")
		if ai:
			ai.queue_free()
	main.hud.setup_players(main.players)
	await _wait(0.2)
	for o in get_tree().get_nodes_in_group("blood_orb"):
		o.queue_free()
	await _wait(0.05)

	var bar: AbilityBar = main.hud.ability_bars.get(1, null)
	_check(bar != null, "Fähigkeitenleiste für den Blutritter")
	if bar == null:
		get_tree().quit(1)
		return
	var ability: AbilityBarSlot = bar._slots["ability"]
	var ult: AbilityBarSlot = bar._slots["ult"]

	# Ohne Schild ausgegraut
	vamp.current_shield = 0.0
	vamp.ability_timer = 0.0
	vamp.ult_timer = 0.0
	bar.refresh(0.0, true)
	_check(ability.is_disabled, "Blutbersten ohne Schild ausgegraut")
	_check(ability.tooltip_text.contains("Kein Schild"), "Tooltip nennt den Grund")
	_check(ult.is_disabled, "Blutruf ohne Kugeln ausgegraut")
	await _shot("1_kein_schild")

	# Mit Schild nutzbar, Zahl = Schaden
	vamp.current_shield = 75.0
	var orb := vamp.spawn_blood_orb(vamp.global_position + Vector2(120.0, -20.0))
	await _wait(0.05)
	bar.refresh(0.0, true)
	_check(not ability.is_disabled, "Blutbersten mit Schild nutzbar")
	_check(ability.corner_text == "%d" % roundi(75.0 * vamp.ability_damage_mult), "Zahl zeigt Blutbersten-Schaden (%s)" % ability.corner_text)
	_check(orb != null and not ult.is_disabled and ult.corner_text == "1", "Blutruf mit 1 Kugel nutzbar (%s)" % ult.corner_text)
	ability.flash_denied()
	await _shot("2_mit_schild")

	# Schadenszahl
	foe.take_damage(23.0, Vector2.ZERO, vamp)
	await _wait(0.05)
	var numbers: Array = main.get_children().filter(func(n): return n is DamageNumber)
	_check(numbers.size() >= 1, "Schadenszahl erscheint (%d)" % numbers.size())
	if numbers.size() >= 1:
		_check(absf((numbers[0] as DamageNumber).amount - 23.0) < 0.5, "Schadenszahl = 23 (%.1f)" % (numbers[0] as DamageNumber).amount)
	GameSettings.show_damage_numbers = false
	foe.take_damage(10.0, Vector2.ZERO, vamp)
	await _wait(0.05)
	var numbers2: Array = main.get_children().filter(func(n): return n is DamageNumber and not n.is_queued_for_deletion())
	_check(numbers2.size() == numbers.size(), "Abgeschaltet: keine neue Zahl")
	GameSettings.show_damage_numbers = true

	# Wenig Leben
	vamp.current_health = vamp.max_health * 0.2
	await _wait(0.1)
	_check(main.hud._low_hp_vignette.visible, "Roter Rand bei wenig Leben")
	await _shot("3_wenig_leben")
	vamp.current_health = vamp.max_health
	await _wait(0.1)
	_check(not main.hud._low_hp_vignette.visible, "Kein roter Rand bei vollem Leben")

	# Killfeed (Darstellung)
	main.hud.add_kill_feed(1, 2)
	main.hud.add_kill_feed(0, 1)
	await _wait(0.1)
	await _shot("5_killfeed_eintraege")
	main.hud.clear_kill_feed()
	await _wait(0.05)
	# Todesursachen
	foe.last_hit_cause = ""
	Player.damage_with_cause(foe, 1.0, Vector2.ZERO, "lava")
	_check(foe.last_hit_cause == "lava", "Lava-Ursache gemerkt (%s)" % foe.last_hit_cause)
	Player.damage_with_cause(foe, 1.0, Vector2.ZERO, "laser")
	_check(foe.last_hit_cause == "laser", "Laser-Ursache gemerkt")
	foe.take_damage(1.0, Vector2.ZERO, vamp)
	_check(foe.last_hit_cause == "attack", "Angriff ohne Ursache = attack (%s)" % foe.last_hit_cause)
	vamp._ability_hit(foe, 1.0, Vector2.ZERO)
	_check(foe.last_hit_cause == "ability", "Fähigkeit erkannt (%s)" % foe.last_hit_cause)
	foe.pending_damage_cause = "poison"
	foe.take_damage(1.0)
	_check(foe.last_hit_cause == "poison", "Gift erkannt")
	_check(foe.pending_damage_cause == "", "Ursache wird nach dem Treffer gelöscht")
	_check(HUD.kill_cause_sentence("lava") == "ist in der Lava verglüht", "Lava-Satz")
	_check(HUD.kill_cause_sentence("obj:crate").contains("Kiste"), "Kisten-Satz")
	_check(HUD.kill_cause_sentence("horde:wolf").contains("Wolf"), "Horden-Satz")
	_check(main._killer_specific_cause(vamp, "attack") == "melee", "Nahkämpfer: attack = Nahkampf")
	Player.deal_side_damage_with_cause(foe, 1.0, Vector2.ZERO, vamp, "card:minenleger")
	_check(foe.last_hit_cause == "card:minenleger", "Mine als Karte erkannt (%s)" % foe.last_hit_cause)
	vamp.dealing_ability_damage = true
	Player.damage_with_cause(foe, 1.0, Vector2.ZERO, "card:turm", vamp)
	vamp.dealing_ability_damage = false
	_check(foe.last_hit_cause == "card:turm", "Karte schlägt Fähigkeit (%s)" % foe.last_hit_cause)
	_check(main._killer_specific_cause(vamp, "ability").begins_with("hero:%s:" % ID), "Fähigkeit wird hero:<held>:<art>")
	_check(HUD.kill_cause_short("card:turm") == "Turm", "Kartenname Turm")
	_check(HUD.kill_cause_short("hero:%s:ult" % ID) == Global.get_hero(ID).ult_name, "Ulti-Name")
	main.hud.add_kill_feed(1, 2, "hero:%s:ult" % ID)
	main.hud.add_kill_feed(1, 2, "hero:%s:ability" % ID)
	main.hud.add_kill_feed(1, 2, "card:turm")
	main.hud.add_kill_feed(0, 1, "card:minenleger")
	await _wait(0.1)
	await _shot("7_icons")
	main.hud.clear_kill_feed()
	await _wait(0.05)
	main.hud.add_kill_feed(1, 2, "lava")
	main.hud.add_kill_feed(0, 1, "laser")
	main.hud.add_kill_feed(1, 2, "name:Blutbersten")
	main.hud.add_kill_feed(0, 2, "obj:crate")
	await _wait(0.1)
	await _shot("6_ursachen")
	main.hud.clear_kill_feed()
	await _wait(0.05)
	# Killfeed
	foe.current_shield = 0.0
	foe.is_invulnerable = false
	foe.take_damage(foe.current_health + 50.0, Vector2.ZERO, vamp)
	await _wait(0.1)
	_check(main.hud._kill_feed.get_child_count() >= 1, "Killfeed-Eintrag nach Kill")
	await _shot("4_killfeed")

	# Kill-Log: echter Kill hat Details
	var KL = load("res://scripts/kill_log.gd")
	_check(KL.entries.size() >= 1, "Kill-Log hat den Kill (%d)" % KL.entries.size())
	if KL.entries.size() >= 1:
		var real: Dictionary = KL.entries[KL.entries.size() - 1]
		_check(real.has("dmg") and real.has("hp") and real.has("recap"), "Eintrag mit letztem Treffer und Rückblick")
		_check(int(real.get("killer", 0)) == 1 and int(real.get("victim", 0)) == 2, "Schütze/Opfer im Log")
		_check(HUD.kill_tooltip(real).contains("LETZTER TREFFER"), "Tooltip mit letztem Treffer")
	_check(KL.streak_for(1, 7, 10.0) == 1, "Serie startet bei 1")
	# Beispiel-Log für die Zeitleiste
	KL.reset()
	KL.begin_round("Grasarena")
	var cid := "hero:%s:ult" % ID
	KL.add({"round": 1, "t": 6.2, "killer": 1, "victim": 2, "cause": "melee", "streak": 1, "hp": 30.0, "sh": 0.0, "dmg": 42.0, "over": 12.0,
		"recap": [{"ago": 2.1, "src": 1, "cause": "shot", "dmg": 20.0}, {"ago": 0.0, "src": 1, "cause": "melee", "dmg": 30.0}]})
	KL.add({"round": 1, "t": 9.0, "killer": 1, "victim": 2, "cause": cid, "streak": 2, "hp": 12.0, "sh": 0.0, "dmg": 45.0, "over": 33.0, "recap": []})
	KL.add({"round": 1, "t": 21.5, "killer": 0, "victim": 1, "cause": "lava", "streak": 0, "recap": []})
	_check(KL.is_revenge(2, 1), "Rache möglich: P1 hatte BOT2 zuletzt besiegt")
	_check(not KL.is_revenge(1, 2), "Keine Rache: P1 starb zuletzt in Lava")
	KL.begin_round("Laserlabor")
	KL.add({"round": 2, "t": 4.0, "killer": 2, "victim": 1, "cause": "card:turm", "streak": 1, "recap": []})
	_check(KL.is_revenge(1, 2), "Rache: P1 besiegt BOT2, der ihn zuletzt besiegt hat")
	var assist_entry := {"recap": [{"src": 1, "dmg": 30.0}, {"src": 2, "dmg": 10.0}, {"src": 0, "dmg": 10.0}]}
	main._add_assists(assist_entry, 1, 3)
	_check(int(assist_entry.get("killer_pct", 0)) == 60 and assist_entry["assists"].size() == 1 and int(assist_entry["assists"][0]["pct"]) == 20, "Mithilfe-Anteile 60/20")
	main.hud.add_kill_feed_entry({"killer": 1, "victim": 2, "cause": "shot", "assists": [{"slot": 2, "pct": 30}], "revenge": true, "streak": 2})
	await _wait(0.1)
	await _shot("11_feed_assist")
	# Ein Angriff, zwei Opfer: oben ein Täter-Marker, unten zwei Opfer nebeneinander.
	KL.add({"round": 2, "t": 11.0, "killer": 1, "victim": 2, "cause": cid, "streak": 1, "recap": []})
	KL.add({"round": 2, "t": 11.1, "killer": 1, "victim": 3, "cause": cid, "streak": 2, "recap": []})
	KL.add({"round": 2, "t": 17.0, "killer": 0, "victim": 2, "cause": "laser", "streak": 0, "recap": []})
	KL.begin_round("Wüstenruine")
	KL.add({"round": 3, "t": 12.0, "killer": 1, "victim": 2, "cause": "obj:crate", "streak": 1, "recap": [], "revenge": true, "assists": [{"slot": 2, "pct": 10}]})
	main.hud.game_over_panel.visible = true
	main.hud.show_kill_log(0)
	await _wait(0.2)
	main.hud._kill_log_view.select_entry(1)
	await _wait(0.1)
	_check(main.hud._kill_log_view.visible, "Kill-Log-Zeitleiste offen")
	await _shot("8_killlog_alle")
	var inside := true
	for tr in main.hud._kill_log_view._tracks:
		for m in tr._markers:
			var c: Control = m[0]
			if c.position.x + c.size.x > tr.size.x + 0.5:
				inside = false
	_check(inside, "Marker am Rundenende passen in die Zeitleiste")
	main.hud._kill_log_view._set_focus(1)
	await _wait(0.2)
	await _shot("9_killlog_p1")
	var tracks: Array = main.hud._kill_log_view._tracks
	var r2 = tracks[1] if tracks.size() > 1 else null
	var tops := 0
	var bottoms := 0
	if r2 != null:
		for m in r2._markers:
			if int(m[1] * 10) in [110, 111]:
				if int(m[2]) == 0: tops += 1
				else: bottoms += 1
	_check(tops == 1 and bottoms == 2, "Mehrfach-Kill: 1 Täter oben, 2 Opfer unten (%d/%d)" % [tops, bottoms])
	if r2 != null:
		var victims: Array = []
		for m in r2._markers:
			if int(m[2]) == 1 and float(m[1]) > 10.9 and float(m[1]) < 11.2:
				victims.append(m[0])
		_check(victims.size() == 2 and not Rect2(victims[0].position, victims[0].size).intersects(Rect2(victims[1].position, victims[1].size)), "Opfer-Marker überlappen nicht")
	main.hud._kill_log_view._set_category("env")
	await _wait(0.1)
	_check(main.hud._kill_log_view._visible_indices().size() == 2, "Filter P1 + Umgebung = 2 Einträge (Lava, Kiste)")
	await _shot("10_killlog_filter")

	# Kill-Ansagen
	KL.reset()
	KL.begin_round("Grasarena")
	for k in range(3):
		_check(KL.run_of(1) == k, "Serie P1 vor Kill %d = %d" % [k + 1, k])
		KL.add({"round": 1, "t": 2.0 + k * 10.0, "killer": 1, "victim": 2, "cause": "shot", "streak": 1, "run": k + 1})
	_check(KL.streak_for(1, 1, 24.0) == 2 and KL.streak_for(1, 1, 26.5) == 1, "Multikill-Fenster %.0f s" % KL.MULTIKILL_WINDOW)
	_check(KL.run_of(2) == 0, "BOT2 ohne Serie")
	var ann: Array = HUD.kill_announcement_lines({"killer": 1, "victim": 2, "streak": 2, "run": 3, "ended_run": 0})
	_check(ann.size() == 4 and str(ann[1][0]) == "DOPPELKILL!" and str(ann[2][0]) == "KILL-SERIE!", "Ansage Doppelkill + Serie")
	_check(HUD.kill_announcement_lines({"killer": 1, "victim": 2, "streak": 1, "run": 2}).is_empty(), "Keine Ansage bei normalem Kill")
	var shut: Array = HUD.kill_announcement_lines({"killer": 2, "victim": 1, "streak": 1, "run": 1, "ended_run": KL.run_of(1)})
	_check(shut.size() == 3 and str(shut[1][0]) == "SERIE BEENDET!", "Ansage Serie beendet")
	main.hud.game_over_panel.visible = false
	main.hud._kill_log_view.visible = false
	main.hud.announce_kill({"killer": 1, "victim": 2, "streak": 3, "run": 5, "ended_run": 4})
	_check(main.hud._announce_box != null and main.hud._announce_box.visible and main.hud._announce_box.get_child_count() == 6, "Ansage gebaut")

	print("[TEST] %s" % ("ALLE OK" if _failed == 0 else "%d FEHLER" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)
