extends Node2D

# Seltene Karten mit ungewöhnlichen Effekten (Jochen 2026-12-07, Variante B):
# Zweites Herz, Steinform, Dornenthron, Sonic Dash, Chronos Drive,
# Gatling Surge, Spiegelkoloss, Meteor Cannon, Meister der Werkbank.
# Start: godot --headless --path . res://scenes/test_seltene_karten.tscn

func _ready() -> void:
	print("[TEST] Seltene Karten")
	Global.lobby_autosave_enabled = false
	Global.set_match_mode(Global.MATCH_MODE_FFA)
	Global.reset_handicaps()
	for slot in range(1, Global.MAX_PLAYERS + 1):
		Global.set_barrier_auto(slot, false)
	get_tree().create_timer(30.0, true).timeout.connect(func():
		print("[TEST] TIMEOUT – breche ab.")
		get_tree().quit(1)
	)
	var main = load("res://scenes/main.tscn").instantiate()
	main.skip_menu = true
	main.kill_cam_enabled = false
	add_child(main)
	await get_tree().create_timer(0.3).timeout
	var p1: Player = main.get_player(1)
	var p2: Player = main.get_player(2)
	assert(p1 != null and p2 != null, "Two players spawned")

	# Karten setzen die Werte in apply_stats.
	_give(2, ["zweites_herz", "dornenthron"])
	p2.apply_stats()
	assert(p2.second_wind and p2.reflect_aoe, "Card flags reach the player")
	_give(2, [])
	p2.apply_stats()
	assert(not p2.second_wind and not p2.reflect_aoe, "Flags reset without cards")

	# Zweites Herz: tödlicher Treffer -> 1 HP, einmal pro Runde.
	_reset(p2)
	p2.second_wind = true
	p2.current_health = 20.0
	p2.take_damage(50.0, Vector2.ZERO, p1)
	assert(is_equal_approx(p2.current_health, 1.0) and not p2.is_dead, "Second wind survives with 1 HP")
	assert(p2.is_invulnerable, "Second wind grants short invulnerability")
	assert(not p2._try_second_wind(), "Second wind works only once per round")
	p2.apply_stats()
	assert(not p2._second_wind_used, "New round resets second wind")
	p2.second_wind = false

	# Ewige Bastion: unter 30 % -> Steinform.
	_reset(p2)
	p2.stone_form = true
	p2.current_health = p2.max_health * 0.4
	p2.take_damage(p2.max_health * 0.2, Vector2.ZERO, p1)
	assert(p2.is_invulnerable and p2.stun_timer >= 1.9, "Stone form: invulnerable and rooted")
	p2.stone_form = false
	p2.stun_timer = 0.0

	# Gatling Surge: Dauerfeuer verkürzt die Abklingzeit.
	_reset(p1)
	p1.spin_up_fire = true
	p1.current_ammo = 50
	p1.max_ammo = 50
	p1.control_enabled = true
	p1.aim_direction = Vector2.UP
	assert(p1.can_control(), "Player 1 can shoot")
	var first := 0.0
	var last := 0.0
	for i in range(6):
		p1.fire_timer = 0.0
		p1.shoot()
		if i == 0:
			first = p1.fire_timer
		last = p1.fire_timer
	assert(last < first * 0.75, "Spin-up shortens the fire cooldown (%.3f -> %.3f)" % [first, last])
	p1.spin_up_fire = false
	for b in get_tree().get_nodes_in_group("bullet"):
		b.queue_free()

	# Chronos Drive: Zeitblase am Dash-Start.
	p1.dash_time_bubble = true
	p1._spawn_dash_time_bubble(p1.global_position)
	await get_tree().process_frame
	assert(get_tree().get_nodes_in_group(TimeBubble.GROUP).size() >= 1, "Dash leaves a time bubble")
	p1.dash_time_bubble = false

	# Sonic Dash: Berührung betäubt einmal pro Dash.
	_reset(p2)
	p1.dash_stun = 0.6
	p1._dash_stunned.clear()
	p2.global_position = p1.global_position + Vector2(10, 0)
	p1._dash_stun_tick()
	assert(p2.stun_timer > 0.0, "Dash touch stuns")
	p2.stun_timer = 0.0
	p1._dash_stun_tick()
	assert(p2.stun_timer <= 0.0, "Only once per dash")
	p1.dash_stun = 0.0

	# Werte der umgebauten Karten.
	assert(CardDatabase.get_card("meteor_cannon").impact_breaks_tiles, "Meteor Cannon breaks tiles")
	assert(CardDatabase.get_card("tank_spiegelkoloss").bullet_mirror, "Spiegelkoloss mirrors bullets")
	assert(CardDatabase.get_card("nk_werkbankmeister").melee_wall_slam_add > 0.0, "Werkbankmeister wall slam")
	assert(CardDatabase.get_card("glass_cannon").rarity == "Rare", "Glass Cannon is Rare now")
	assert(CardDatabase.get_card("quick_draw").rarity == "Uncommon", "Quick Draw is Uncommon now")

	print("[TEST] Seltene Karten OK")
	get_tree().quit(0)

func _give(slot: int, ids: Array) -> void:
	Global.get_player_cards(slot).clear()
	for id in ids:
		Global.add_card_to_player(slot, CardDatabase.get_card(id))

func _reset(p: Player) -> void:
	p.is_invulnerable = false
	p.ability_invuln_timer = 0.0
	p.is_blocking = false
	p.armor_percent = 0.0
	p.current_shield = 0.0
	p.is_dead = false
	p.stun_timer = 0.0
	p.current_health = p.max_health
