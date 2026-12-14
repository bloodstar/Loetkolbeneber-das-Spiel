extends Node

## Laufzeit-Test: Feuer, Eis und Giftwolke stapeln sich nicht an einer Stelle,
## eine neue Fläche frischt die alte auf (EffectZone.refresh_host).
## Aufruf: godot --headless res://tools/zone_merge_test.tscn

var failures: Array[String] = []
var main: Node

func _check(cond: bool, msg: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + msg)
	if not cond:
		failures.append(msg)

func _zones(k: int) -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("effect_zone"):
		var z := n as EffectZone
		if z != null and int(z.kind) == k and not z.is_queued_for_deletion():
			out.append(z)
	return out

func _ready() -> void:
	Global.set_player_count(2)
	main = load("res://scenes/main.tscn").instantiate()
	main.skip_menu = true
	add_child(main)
	await get_tree().create_timer(0.3).timeout
	main._start_fresh_round(4242, "grasarena")
	await get_tree().physics_frame
	main.countdown_active = false
	Global.current_state = Global.GameState.PLAYING
	var p1: Player = main.get_player(1)
	var p2: Player = main.get_player(2)
	for p in [p1, p2]:
		p.is_bot = false
		p.max_health = 100000.0
		p.current_health = 100000.0
	await get_tree().physics_frame

	for k in [EffectZone.Kind.POISON, EffectZone.Kind.ICE, EffectZone.Kind.FIRE]:
		var base := p1.global_position + Vector2(0, -20)
		var before := _zones(k).size()
		p1.spawn_effect_zone(k, base, 50.0, 2.0, {})
		var after_first := _zones(k)
		_check(after_first.size() == before + 1, "Kind %d: erste Zone entsteht" % k)
		if after_first.size() == before:
			continue
		var z: EffectZone = after_first[after_first.size() - 1]
		await get_tree().create_timer(1.0).timeout
		var rest0 := z.remaining()
		for i in 10:
			p1.spawn_effect_zone(k, base + Vector2(randf_range(-10, 10), 0), 60.0, 2.0, {"damage": 3.0})
		_check(_zones(k).size() == before + 1, "Kind %d: 10 weitere an gleicher Stelle stapeln nicht (%d Zonen)" % [k, _zones(k).size()])
		_check(z.remaining() > rest0 + 0.5, "Kind %d: Dauer aufgefrischt (%.2f -> %.2f)" % [k, rest0, z.remaining()])
		_check(is_equal_approx(z.radius, 60.0), "Kind %d: Radius übernommen (%.0f)" % [k, z.radius])
		_check(z.damage >= 3.0, "Kind %d: stärkere Werte übernommen" % k)
		# Andere Stelle: neue Zone (Feuer nur, wenn dort Boden ist).
		var n := _zones(k).size()
		var far := base + Vector2(200, 0)
		p1.spawn_effect_zone(k, far, 50.0, 2.0, {})
		var no_floor: bool = k == EffectZone.Kind.FIRE and EffectZone.floor_hit(p1.get_world_2d().direct_space_state, far).is_empty()
		_check(_zones(k).size() == n + (0 if no_floor else 1), "Kind %d: entfernte Stelle gibt eigene Zone" % k)
		n = _zones(k).size()
		# Anderer Spieler: eigene Zone (anderes Ziel).
		p2.spawn_effect_zone(k, base, 50.0, 2.0, {})
		_check(_zones(k).size() == n + 1, "Kind %d: Gegner-Zone bleibt getrennt" % k)
		# Nur-Optik und echte Zone nicht mischen.
		p1.spawn_effect_zone(k, base, 50.0, 2.0, {"visual_only": true})
		_check(_zones(k).size() == n + 2, "Kind %d: Nur-Optik-Zone bleibt getrennt" % k)
		for zz in _zones(k):
			zz.queue_free()
		await get_tree().physics_frame

	# Blitz stapelt weiter (direkter Schaden je Zone).
	var lb := _zones(EffectZone.Kind.LIGHTNING).size()
	p1.spawn_effect_zone(EffectZone.Kind.LIGHTNING, p1.global_position, 50.0, 2.0, {})
	p1.spawn_effect_zone(EffectZone.Kind.LIGHTNING, p1.global_position, 50.0, 2.0, {})
	_check(_zones(EffectZone.Kind.LIGHTNING).size() == lb + 2, "Blitz unverändert")

	# Client-Seite: Replik per Daten auffrischen.
	var rep := EffectZone.new()
	rep.is_replica = true
	rep.kind = EffectZone.Kind.POISON
	rep.radius = 40.0
	rep.duration = 1.0
	main.add_child(rep)
	rep.global_position = Vector2(123, 456)
	EffectZone.apply_refresh(get_tree().get_nodes_in_group("effect_zone"),
			{"kind": int(EffectZone.Kind.POISON), "pos": Vector2(125, 456), "radius": 70.0, "rest": 3.0})
	_check(is_equal_approx(rep.radius, 70.0) and rep.remaining() > 2.9, "Client-Replik aufgefrischt")

	print("RESULT: %s (%d Fehler)" % ["PASS" if failures.is_empty() else "FAIL", failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
