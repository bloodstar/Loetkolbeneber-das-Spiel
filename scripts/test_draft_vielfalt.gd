extends Node2D

# Draft-Gewichtung Variante B (Jochen 2026-12-07): Aufholbonus, Ausbaukarten
# doppelt gewichtet, keine automatischen Seltenheits-Aufstiege mehr.
# Start: godot --headless --path . res://scenes/test_draft_vielfalt.tscn

func _ready() -> void:
	print("[TEST] Draft-Vielfalt")
	Global.lobby_autosave_enabled = false
	Global.set_match_mode(Global.MATCH_MODE_FFA)
	Global.set_player_count(4)
	for slot in range(1, 5):
		Global.set_player_kind(slot, Global.PlayerKind.HUMAN)
	Global.points_to_win = 500

	# --- Rückstand und Faktor ---
	Global.set_draft_catchup_enabled(true)
	_set_scores([300, 250, 190, 90])
	assert(is_equal_approx(Global.get_draft_catchup_factor(1), 1.0), "Leader gets no bonus")
	assert(is_equal_approx(Global.get_draft_catchup_factor(2), 1.0), "10 % gap: no bonus")
	assert(is_equal_approx(Global.get_draft_catchup_factor(3), 1.25), "22 % gap: x1.25")
	assert(is_equal_approx(Global.get_draft_catchup_factor(4), 1.5), "42 % gap: x1.5")
	Global.set_draft_catchup_enabled(false)
	assert(is_equal_approx(Global.get_draft_catchup_factor(4), 1.0), "Toggle off: no bonus")
	Global.set_draft_catchup_enabled(true)
	var preset := Global.get_current_lobby_settings()
	assert(preset.has("draft_catchup_enabled"), "Presets carry the catch-up toggle")
	assert(NetworkManager.build_lobby_sync().has("draft_catchup_enabled"), "Lobby sync carries the catch-up toggle")

	# --- Anteile ---
	var normal := CardDatabase.get_catchup_rarity_percents(1.0)
	assert(normal.is_empty(), "No bonus = lobby values")
	var boosted := CardDatabase.get_catchup_rarity_percents(1.5)
	assert(is_equal_approx(float(boosted["Epic"]), Global.get_rarity_percent("Epic") * 1.5), "Epic x1.5")
	assert(is_equal_approx(float(boosted["Common"]), Global.get_rarity_percent("Common")), "Common unchanged")

	# --- Häufigkeit über viele Angebote ---
	var base_share := _epic_share({}, 3000)
	var boost_share := _epic_share(boosted, 3000)
	print("[TEST] Epic+Legendary pro Karte: normal %.3f, Bonus x1,5 %.3f" % [base_share, boost_share])
	assert(boost_share > base_share * 1.2, "Catch-up bonus raises the Epic/Legendary share")

	# --- Ausbaukarten eigener Karten doppelt gewichtet ---
	var parent := CardDatabase.get_card("abpraller")
	assert(parent != null, "Abpraller exists")
	var upgrade_hits := 0
	var runs := 3000
	for i in range(runs):
		for c in CardDatabase.get_draft_offer(5, ["abpraller"], "ignis", ["abpraller"]):
			if c.parent_card_id == "abpraller":
				upgrade_hits += 1
				break
	print("[TEST] Abpraller-Ausbau in %d von %d Angeboten" % [upgrade_hits, runs])
	assert(upgrade_hits > 0, "Upgrades of owned cards appear")

	# --- Keine automatischen Aufstiege ---
	assert(not CardStats.rarity_promotion_enabled, "Rarity promotion is off")
	assert(CardStats.evaluate_rarity(true).is_empty(), "evaluate_rarity changes nothing")
	for card in CardDatabase.all_cards:
		assert(card.rarity == CardStats.get_base_rarity(card.id), "Old overrides are not applied: %s" % card.id)

	_set_scores([0, 0, 0, 0])
	print("[TEST] Draft-Vielfalt OK")
	get_tree().quit(0)

func _set_scores(values: Array) -> void:
	for i in range(values.size()):
		Global.player_scores[i] = int(values[i])

func _epic_share(percents: Dictionary, runs: int) -> float:
	var hits := 0
	var total := 0
	for i in range(runs):
		for c in CardDatabase.get_draft_offer(5, [], "ignis", [], percents):
			total += 1
			if c.rarity == "Epic" or c.rarity == "Legendary":
				hits += 1
	return float(hits) / float(maxi(1, total))
