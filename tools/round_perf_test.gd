extends Node

## Leistungstest Rundenende: 4 Bots mit vielen Karten (Multishot, Abpraller,
## Zellteilung, Gummiwand + zufällige Draft-Karten), unverwundbar, ~160 Kugeln.
## Misst je 4 s: Frame-Zeit, Skript-Physik pro Takt, Physik-Takte pro Frame,
## Draw Calls, Knoten und Kugeln. Ergebnis in der Konsole und in
## user://round_perf.txt.
## Aufruf: godot --path . res://tools/round_perf_test.tscn -- seconds=24
## Optionen nach "--": cards=N (zusätzliche Draft-Karten je Bot, Standard 14),
## seconds=S, map=ID, style=voxel|pixel|classic,
## off=a.gd,b.gd (schaltet _process/_physics_process dieser Skripte ab, zum Eingrenzen).

const FORCED := ["splitterladung", "shotgun_spread", "leichte_schrotflinte", "splittergeschoss",
	"bouncy_balls", "abpraller", "flipper_modus", "ricochet_frenzy", "zellteilung", "gummiwand"]
const HEROES := ["ignis", "volt", "nova", "spore"]

var main: Node
var args := {}
var _t := 0.0
var _win_t := 0.0
var _measuring := false
var _frames: Array[float] = []
var _proc: Array[float] = []
var _phys: Array[float] = []
var _rcpu: Array[float] = []
var _draws: Array[float] = []
var _last_us := 0
var _win := 0
var _all_frames: Array[float] = []
var _off: PackedStringArray = PackedStringArray()
var _ticks: Array[float] = []
var _last_pf := 0

func _on_node_added(n: Node) -> void:
	var s = n.get_script()
	if s == null:
		return
	if _off.has(s.resource_path.get_file()):
		n.set_process.call_deferred(false)
		n.set_physics_process.call_deferred(false)

class TickProbe extends Node:
	var owner_test
	var is_start := true
	func _physics_process(_d: float) -> void:
		owner_test._probe(is_start)

var _tick_start := 0

func _probe(is_start: bool) -> void:
	if is_start:
		_tick_start = Time.get_ticks_usec()
	elif _measuring:
		_phys.append(float(Time.get_ticks_usec() - _tick_start) / 1000.0)

func _ready() -> void:
	var pa := TickProbe.new()
	pa.owner_test = self
	pa.process_physics_priority = -1000000
	add_child(pa)
	var pb := TickProbe.new()
	pb.owner_test = self
	pb.is_start = false
	pb.process_physics_priority = 1000000
	add_child(pb)
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	GameSettings.level_style = args.get("style", "voxel")
	if args.has("off"):
		_off = args["off"].split(",")
		get_tree().node_added.connect(_on_node_added)
	Global.set_match_mode(Global.MATCH_MODE_FFA)
	Global.set_player_count(4)
	for i in range(1, 5):
		Global.set_player_kind(i, Global.PlayerKind.BOT)
	Global.set_bot_test_mode(true)
	for i in range(1, 5):
		Global.set_player_hero(i, HEROES[i - 1])
	var n_cards := int(args.get("cards", "14"))
	seed(777)
	for i in range(1, 5):
		for id in FORCED:
			Global.add_card_to_player(i, CardDatabase.get_card(id))
		var tries := 0
		while Global.get_player_cards(i).size() < FORCED.size() + n_cards and tries < 200:
			tries += 1
			var owned := Global.get_owned_card_ids(i)
			var offer: Array[CardData] = CardDatabase.get_draft_offer(3, owned, HEROES[i - 1], owned)
			if offer.is_empty():
				continue
			Global.add_card_to_player(i, offer[randi() % offer.size()])
	main = load("res://scenes/main.tscn").instantiate()
	main.skip_menu = true
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	main._start_fresh_round(4242, args.get("map", "sonnentempel"))
	Global.current_state = Global.GameState.PLAYING
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for i in range(1, 5):
		var ids := []
		for c in Global.get_player_cards(i):
			ids.append(c.id)
		_log("cards P%d (%s): %s" % [i, HEROES[i - 1], ", ".join(ids)])
	_log("renderer %s, GPU %s, preset %s, style %s" % [ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		RenderingServer.get_video_adapter_name(), GameSettings.graphics_preset, GameSettings.level_style])

func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := float(now - _last_us) / 1000.0
	_last_us = now
	if main == null or main.players.is_empty():
		return
	for p in main.players:
		if is_instance_valid(p):
			p.max_health = 100000.0
			p.current_health = 100000.0
	_t += delta
	if not _measuring:
		if _t > 3.0:
			_measuring = true
			_win_t = 0.0
		return
	_frames.append(dt)
	var pf := Engine.get_physics_frames()
	_ticks.append(float(pf - _last_pf))
	_last_pf = pf
	_all_frames.append(dt)
	_proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu())
	_draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_win_t += delta
	if _win_t >= 4.0:
		_win += 1
		_report()
		_win_t = 0.0
		if _win * 4.0 >= float(args.get("seconds", "24")):
			_final()

func _avg(a: Array[float]) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s / maxf(1.0, a.size())

var _lines := PackedStringArray()

func _log(t: String) -> void:
	print("PERF " + t)
	_lines.append(t)

func _report() -> void:
	var counts := {}
	var scripts := {}
	_walk(get_tree().root, counts, scripts)
	var bullets := get_tree().get_nodes_in_group("bullet").size()
	_log("win%d: frame %.1f ms (%.0f fps), process %.1f ms, script-physics/tick %.2f ms, render-cpu %.1f ms, ticks/frame %.2f, draws %.0f, nodes %d, bullets %d" % [
		_win, _avg(_frames), 1000.0 / maxf(0.01, _avg(_frames)), _avg(_proc), _avg(_phys), _avg(_rcpu), _avg(_ticks), _avg(_draws),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), bullets])
	var keys := counts.keys()
	keys.sort_custom(func(a, b): return counts[a] > counts[b])
	var parts := []
	for k in keys.slice(0, 14):
		parts.append("%s=%d" % [k, counts[k]])
	_log("  classes: " + ", ".join(parts))
	keys = scripts.keys()
	keys.sort_custom(func(a, b): return scripts[a] > scripts[b])
	parts = []
	for k in keys.slice(0, 14):
		parts.append("%s=%d" % [k, scripts[k]])
	_log("  scripts: " + ", ".join(parts))
	_frames.clear(); _proc.clear(); _phys.clear(); _rcpu.clear(); _draws.clear(); _ticks.clear()

func _walk(n: Node, counts: Dictionary, scripts: Dictionary) -> void:
	var c := n.get_class()
	counts[c] = counts.get(c, 0) + 1
	var s = n.get_script()
	if s != null:
		var p: String = s.resource_path.get_file()
		scripts[p] = scripts.get(p, 0) + 1
	for ch in n.get_children():
		_walk(ch, counts, scripts)

func _final() -> void:
	var s := _all_frames.duplicate()
	s.sort()
	_log("TOTAL: avg %.1f ms, p95 %.1f ms, p99 %.1f ms, max %.1f ms" % [_avg(_all_frames), s[int(s.size() * 0.95)], s[int(s.size() * 0.99)], s[s.size() - 1]])
	var f := FileAccess.open("user://round_perf.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_lines))
	print("PERF Datei: " + ProjectSettings.globalize_path("user://round_perf.txt"))
	get_tree().quit()
