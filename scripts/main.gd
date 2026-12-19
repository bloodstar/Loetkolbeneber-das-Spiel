class_name MainGame
extends Node2D

@export var player_scene: PackedScene = preload("res://scenes/player/player.tscn")
@export var bullet_scene: PackedScene = preload("res://scenes/player/bullet.tscn")
const LevelModifierManagerClass = preload("res://scripts/level_modifier_manager.gd")
const FloorLavaOverlayClass = preload("res://scripts/level/floor_lava_overlay.gd")
const KillLog = preload("res://scripts/kill_log.gd")
const KillReplay = preload("res://scripts/replay/kill_replay.gd")
const ReplayPlayerScript = preload("res://scripts/replay/replay_player.gd")
const FxImpact = preload("res://scripts/fx/fx_impact.gd")
const MatchHistory = preload("res://scripts/match_history.gd")
# Wird von der Testszene gesetzt, um das Hauptmenü zu überspringen.
@export var skip_menu: bool = false

@onready var level_generator: LevelGenerator = $ProceduralLevel
@onready var camera: DynamicCamera = $DynamicCamera
@onready var hud: HUD = $HUD
@onready var card_draft_ui: CardDraftUI = $CardDraftUI
@onready var lobby: GameLobby = $Lobby
@onready var main_menu: MainMenu = $MainMenu
@onready var sudden_death_timer: Timer = $SuddenDeathTimer
@onready var lava_overlay: ColorRect = $LavaOverlay
# Animierte Lava (Wellen, Blasen) für Sudden Death, Lavaturm und Lava-Flut.
# Das flache LavaOverlay aus der Szene bleibt dauerhaft versteckt.
var lava_anim: FloorLavaOverlayClass = null
# Optionen (Grafik, Audio, Tasten); im Hauptmenü per Knopf, in der Runde per ESC.
var options_menu: OptionsMenu = null
var map_editor: ArenaMapEditor = null
var side_editor: SideLevelEditor = null
var _last_editor: String = "arena"
# Testraum (Hauptmenü → TESTRAUM): eigene Oberfläche, nur solange er läuft.
var test_room: TestRoom = null

# Alle aktiven Spieler (Index 1..player_count). Slot = player_index.
var players: Array[Player] = []
# Arena-Modus: 3D-Voxel-Ansicht der aktuellen Runde (sonst null).
var arena_view: ArenaView3D = null
var modifier_manager: Node = null
var is_sudden_death: bool = false
## Sekunden vom Rundenstart (bzw. vom letzten Tod) bis Sudden Death.
const SUDDEN_DEATH_DELAY := 38.0
## Sudden-Death-Lava hält so weit über der höchsten Plattform an, dass wer
## dort steht, noch brennt, aber niemand zwischen Lava und Decke klemmt.
const SUDDEN_DEATH_LAVA_HEADROOM := 36.0
## Höchster Stand der Sudden-Death-Lava (Pixel-y), beim Start berechnet.
var sudden_death_lava_stop_y: float = -INF
var lava_y_pos: float = 900.0
# Vertikale Level (z. B. Lavaturm): Lava steigt schon kurz nach dem Start.
# rising_lava kommt aus dem Map-Profil (delay, speed, stop_y).
var rising_lava: Dictionary = {}
var rising_lava_active: bool = false
var rising_lava_wait: float = -1.0
# Reihenfolge der Tode in der aktuellen Runde (für Gleichstand bei Doppel-KO).
var round_death_order: Array[int] = []
# Verhindert doppelte Statistik-Samples, falls das Match-Ende mehrfach signalisiert wird.
var card_stats_match_recorded: bool = false
# Match-Sieger aus dem letzten match_over-Signal, für das Runden-Protokoll.
var last_match_winner: int = 0

# --- Netzwerk ---
var is_network_host: bool = false
var is_network_client: bool = false
var match_seed: int = 0
var match_map_id: String = ""
var net_snapshot_timer: float = 0.0
var net_input_timer: float = 0.0
var local_shoot_sound_timer: float = 0.0
var pending_jump: bool = false
var pending_jump_release: bool = false
var pending_dash: bool = false
var pending_ability: bool = false
# Gezielter Punkt der Fähigkeit (Vector2) oder null, geht mit an den Host.
var pending_ability_target = null
var pending_ult_target = null
var pending_block: bool = false
var pending_reload: bool = false
var pending_ult: bool = false
var pending_drop: bool = false
var remote_bullets: Dictionary = {}
var remote_towers: Dictionary = {}
var remote_mines: Dictionary = {}
var remote_druid_walls: Dictionary = {}
var remote_entities: Dictionary = {}
# Auf Clients: zuletzt gesehener Lebenszustand pro Slot. Ein leerer Snapshot
# nach einem lebenden Snapshot ist ein Tod und löst den lokalen Todeston aus.
var network_alive_slots: Dictionary = {}
const SNAPSHOT_INTERVAL: float = 1.0 / 25.0
# Aussehen (Farben, Zauberstab) ändert sich in einer Runde praktisch nie und
# macht einen Großteil der Spielerdaten aus. Es geht deshalb nur mit jedem
# n-ten Snapshot und mit dem ersten Snapshot einer Runde raus.
const SNAPSHOT_APPEARANCE_EVERY: int = 25
var net_snapshot_count: int = 0
const INPUT_INTERVAL: float = 1.0 / 30.0

# Kill-Cam: Der Tod, der die Runde entscheidet, läuft in Zeitlupe, die Kamera
# zoomt nah ran. Erst danach wird die Runde gewertet und der Draft beginnt.
const KILL_CAM_TIME_SCALE: float = 0.2
## Dauer in Echtzeit-Sekunden.
const KILL_CAM_DURATION: float = 1.6
# Die Testszene schaltet die Kill-Cam ab, damit das Rundenende sofort kommt.
var kill_cam_enabled: bool = true
var kill_cam_active: bool = false
# Jeder Start und Abbruch erhöht den Zähler; ein veralteter Timer tut dann nichts.
var kill_cam_token: int = 0
# MVP-Clip am Rundenende (scripts/replay). _replay_pending = [winner, award_survival],
# solange der Host das Replay abspielt und die Runde danach wertet.
var replay_player: Node2D = null
var _replay_pending: Array = []
# Karte der laufenden Runde (seed, map, mods) fürs Kill-Log-Replay.
var _round_info: Dictionary = {}
# Karten-IDs je Slot beim letzten Rundenstart: daraus die neu gewählten Karten.
var _prev_round_cards: Dictionary = {}
# Alle Rundeninfos des Matches (Karte, Karten-Wahl) für den Matchverlauf.
var _match_rounds: Array = []
# Kill-Log-Replay: Karte danach zurückbauen, dann on_done aufrufen.
var _log_replay_restore: bool = false
var _log_replay_done: Callable = Callable()
# Läuft ein Replay aus Kill-Log, Matchverlauf oder Match-Replay (nicht MVP-Clip).
var _log_replay_active: bool = false

# Stechen: kurze Pause mit Ansage, dann startet die Finalrunde.
const TIEBREAK_DELAY: float = 2.5
var tiebreak_token: int = 0

# Start-Countdown
const ROUND_COUNTDOWN_SECONDS: float = 3.0
var countdown_active: bool = false
var countdown_remaining: float = 0.0
var countdown_last_number: int = 3

# Bot-Test: Pause zwischen zwei Matches (Echtzeit, Siegerbildschirm bleibt so
# lange stehen) und Token, damit ein Abbruch den geplanten Neustart verwirft.
const BOT_TEST_NEXT_MATCH_DELAY: float = 4.0
var bot_test_token: int = 0
var default_physics_ticks: int = 60

# Horden-Modus (Koop gegen Schweinejäger, scripts/horde/).
var horde_director: HordeDirector = null
## Challenge-Runde (ChallengeDefs). null in normalen Runden.
var challenge_director: ChallengeDirector = null
var horde_hud: HordeHud = null

func _ready() -> void:
	print("--- MAIN.GD: _ready() – Spiel bereit, zeige Hauptmenü. ---")
	default_physics_ticks = Engine.physics_ticks_per_second
	var dmg_numbers := DamageNumberSpawner.new()
	dmg_numbers.name = "DamageNumberSpawner"
	dmg_numbers.world = self
	add_child(dmg_numbers)
	# Wire signals
	Global.round_ended.connect(_on_round_ended)
	Global.card_selected.connect(_on_card_selected)
	card_draft_ui.draft_sequence_finished.connect(_on_draft_sequence_finished)
	lobby.lobby_confirmed.connect(_on_lobby_confirmed)
	lobby.lobby_cancelled.connect(_on_lobby_cancelled)
	sudden_death_timer.timeout.connect(_start_sudden_death)
	main_menu.start_requested.connect(_on_menu_start_requested)
	Global.match_over.connect(_on_match_over)
	Global.match_reset.connect(MatchHonors.reset)
	Global.match_reset.connect(func(): KillLog.reset())
	Global.match_reset.connect(func(): KillReplay.reset_match())
	Global.match_reset.connect(func(): _prev_round_cards.clear())
	Global.match_reset.connect(func():
		_match_rounds.clear()
		MatchHistory.new_match())
	replay_player = ReplayPlayerScript.new()
	replay_player.name = "KillReplayPlayer"
	replay_player.main = self
	add_child(replay_player)
	replay_player.finished.connect(_on_replay_finished)
	Global.tiebreak_started.connect(_on_tiebreak_started)
	hud.restart_requested.connect(_on_hud_restart_requested)
	hud.continue_requested.connect(_on_hud_continue_requested)

	# Online-Multiplayer
	main_menu.host_requested.connect(_on_menu_host_requested)
	main_menu.join_requested.connect(_on_menu_join_requested)
	main_menu.host_online_requested.connect(_on_menu_host_online_requested)
	main_menu.join_online_requested.connect(_on_menu_join_online_requested)
	main_menu.network_cancel_requested.connect(_on_menu_network_cancel)
	options_menu = OptionsMenu.new()
	options_menu.name = "OptionsMenu"
	add_child(options_menu)
	options_menu.main_menu_requested.connect(_on_options_main_menu_requested)
	options_menu.editor_return_requested.connect(_return_to_editor)
	options_menu.closed.connect(func(): card_draft_ui.set_timers_paused(false))
	card_draft_ui.options_requested.connect(_open_ingame_options)
	main_menu.options_requested.connect(func(): options_menu.open_options(false))
	main_menu.test_room_requested.connect(_start_test_room)
	map_editor = ArenaMapEditor.new()
	map_editor.name = "ArenaMapEditor"
	add_child(map_editor)
	side_editor = SideLevelEditor.new()
	side_editor.name = "SideLevelEditor"
	add_child(side_editor)
	options_menu.map_editor_requested.connect(func():
		options_menu.close_options()
		if _last_editor == "side":
			side_editor.open_editor()
		else:
			map_editor.open_editor()
	)
	for ed in [map_editor, side_editor]:
		ed.closed.connect(func():
			if Global.current_state == Global.GameState.MENU:
				options_menu.open_options(false)
		)
	map_editor.test_requested.connect(_on_map_editor_test)
	side_editor.test_requested.connect(_on_side_editor_test)
	map_editor.side_editor_requested.connect(func():
		_last_editor = "side"
		side_editor.open_editor()
	)
	side_editor.arena_editor_requested.connect(func():
		_last_editor = "arena"
		map_editor.open_editor()
	)
	NetworkManager.join_succeeded.connect(_on_network_join_succeeded)
	NetworkManager.join_failed.connect(_on_network_join_failed)
	NetworkManager.host_failed.connect(_on_network_host_failed)
	NetworkManager.peer_left.connect(_on_network_peer_left)
	NetworkManager.server_closed.connect(_on_network_server_closed)
	NetworkManager.match_start_received.connect(_on_network_match_start)
	NetworkManager.round_start_received.connect(_on_network_round_start)
	NetworkManager.snapshot_received.connect(_on_network_snapshot)
	NetworkManager.input_received.connect(_on_network_input)
	NetworkManager.draft_start_received.connect(_on_network_draft_start)
	NetworkManager.draft_pick_received.connect(_on_network_draft_pick)
	NetworkManager.draft_reoffer_received.connect(_on_network_draft_reoffer)
	NetworkManager.draft_pick_requested.connect(_on_network_draft_pick_requested)
	NetworkManager.draft_gamble_flip_received.connect(_on_network_draft_gamble_flip)
	NetworkManager.draft_gamble_flip_requested.connect(_on_network_draft_gamble_flip_requested)
	NetworkManager.match_over_received.connect(_on_network_match_over)
	NetworkManager.tile_broken_received.connect(_on_network_tile_broken)
	NetworkManager.tiles_fell_received.connect(_on_network_tiles_fell)
	NetworkManager.rock_carve_received.connect(_on_network_rock_carve)
	NetworkManager.tile_regrown_received.connect(_on_network_tile_regrown)
	NetworkManager.zone_spawn_received.connect(_on_network_zone_spawn)
	NetworkManager.zone_end_received.connect(_on_network_zone_end)
	NetworkManager.zone_refresh_received.connect(_on_network_zone_refresh)
	NetworkManager.fx_received.connect(_on_network_fx)
	NetworkManager.kill_cam_received.connect(_on_network_kill_cam)
	NetworkManager.replay_received.connect(_on_network_replay)
	NetworkManager.kill_feed_received.connect(_on_network_kill_feed)
	NetworkManager.draft_finished_received.connect(_on_network_draft_finished)
	level_generator.tile_broken.connect(_on_level_tile_broken)
	level_generator.tiles_fell.connect(_on_level_tiles_fell)
	level_generator.rock_carved.connect(_on_level_rock_carved)
	level_generator.tile_regrown.connect(_on_level_tile_regrown)

	modifier_manager = LevelModifierManagerClass.new()
	add_child(modifier_manager)
	modifier_manager.modifiers_rolled.connect(hud.on_modifiers_revealed)
	modifier_manager.wind_changed.connect(hud.show_wind_notice)
	modifier_manager.coin_collected.connect(hud.update_bounty_notice)
	modifier_manager.pinata_hit.connect(hud.update_pinata_notice)
	modifier_manager.devil_target_changed.connect(hud.show_devil_notice)

	lava_overlay.visible = false
	lava_anim = FloorLavaOverlayClass.new()
	lava_anim.auto_floor = false
	lava_anim.visible = false
	add_child(lava_anim)
	# Bots und Hazards finden das Spiel über diese Gruppe (Lava-Oberfläche).
	add_to_group("main_game")

	if skip_menu:
		# Direkt in eine Runde springen (z. B. für automatisierte Tests).
		main_menu.close_menu()
		_start_fresh_round()
	else:
		Global.current_state = Global.GameState.MENU
		_leave_arena()
		main_menu.open_menu()

func _on_menu_start_requested() -> void:
	# Lokales Spiel: eine eventuell offene Online-Verbindung sauber beenden.
	if NetworkManager.is_network_active():
		NetworkManager.disconnect_peer()
	is_network_host = false
	is_network_client = false
	Global.network_mode = false
	Global.remote_connected = false
	Global.is_spectator = false
	Global.set_local_player(1)
	_start_setup_phase()

# ESC-Menü während Runde oder Kartenwahl. Im Draft kommt der Aufruf aus
# CardDraftUI (main ist dort pausiert); offline stehen dann auch die Draft-Timer.
func _open_ingame_options() -> void:
	if main_menu.visible or options_menu.is_open():
		return
	SoundManager.play_sound("click")
	options_menu.open_options(true)
	if card_draft_ui.visible and not Global.network_mode:
		card_draft_ui.set_timers_paused(true)

func _input(event: InputEvent) -> void:
	# ESC öffnet während der Runde das Optionsmenü. Geschlossen wird es von
	# OptionsMenu selbst (läuft auch bei pausiertem Spiel).
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_ESCAPE \
			and Global.current_state == Global.GameState.PLAYING \
			and not main_menu.visible and not options_menu.is_open():
		get_viewport().set_input_as_handled()
		# Läuft gerade eine Zielvorschau, bricht Esc nur diese ab.
		if _cancel_ability_aim():
			return
		_open_ingame_options()
		return
	# Die Bot-Steuerung wird ausschließlich in der Lobby gewählt. Während einer
	# Runde gibt es bewusst keinen F1-Umschalter mehr.
	if event.is_action_pressed("restart_game") and not event.is_echo():
		if Global.network_mode:
			return
		if Global.test_room_active:
			test_room.reload_map()
			return
		# Laufende Runde komplett aufräumen (Spieler, Overlays, Countdown, Draft,
		# ESC-Menü), dann den gesamten Setup-Prozess neu starten (inkl. Lobby).
		_clear_running_round()
		_start_setup_phase()

# --- Setup Phase Management ---

func _start_setup_phase() -> void:
	_cancel_kill_cam()
	# Neues Match: Punktestand und Karten zurücksetzen, dann Lobby öffnen.
	Global.reset_match()
	Global.current_state = Global.GameState.LOBBY
	_apply_game_speed()
	get_tree().paused = false
	_leave_arena()
	lobby.open_lobby()

func _on_lobby_confirmed() -> void:
	if Global.is_bot_test_active():
		Global.roll_bot_test_loadouts()
	if is_network_host:
		NetworkManager.send_start_match(_build_network_config())
	if Global.pre_draft_picks > 0:
		_start_pre_draft()
		return
	_start_fresh_round()

# Pre-Draft: Vor der ersten Runde draften alle Spieler ihre Startkarten. Danach
# startet _on_draft_sequence_finished wie nach jedem Draft die Runde.
func _start_pre_draft() -> void:
	_cancel_kill_cam()
	Global.current_state = Global.GameState.CARD_DRAFT
	lobby.close_lobby()
	card_draft_ui.start_pre_draft(Global.get_active_player_indices())

func _on_lobby_cancelled() -> void:
	if is_network_host or is_network_client or NetworkManager.is_network_active():
		_abort_network_match("")
		return
	# Zurück ins Hauptmenü, ohne eine Runde zu starten.
	Global.current_state = Global.GameState.MENU
	_leave_arena()
	main_menu.open_menu()

func _start_fresh_round(forced_seed: int = 0, forced_map_id: String = "", forced_challenge: String = "") -> void:
	_cancel_kill_cam()
	# Clips der vorigen Runde fürs Kill-Log aufheben, bevor die Aufnahme neu beginnt.
	KillReplay.archive_round(KillLog.round_index, KillLog.entries, _round_info)
	Global.current_state = Global.GameState.PLAYING
	_apply_game_speed()
	get_tree().paused = false
	lobby.close_lobby()
	card_draft_ui.close_draft()

	# Gemeinsamer Level-Seed: Host und alle Clients bauen dieselbe Karte.
	var level_seed := forced_seed
	if level_seed <= 0:
		level_seed = maxi(1, randi())
	match_seed = level_seed
	# Challenge-Runde? Würfelt nur der Host; Clients bekommen sie mitgeschickt.
	var challenge := forced_challenge
	if not is_network_client and forced_map_id.is_empty() and challenge.is_empty():
		challenge = Global.roll_challenge(level_seed)
	var map_id := forced_map_id
	if map_id.is_empty():
		map_id = _resolve_round_map(level_seed, challenge)
	match_map_id = map_id
	Global.note_round_view(map_id)
	Global.note_round_challenge(challenge)
	if is_network_host and NetworkManager.has_clients():
		if ArenaMaps.is_custom(map_id):
			NetworkManager.send_arena_map(map_id, ArenaMaps.to_json(ArenaMaps.get_map(map_id)))
		elif SideLevels.has(map_id):
			NetworkManager.send_side_level(map_id, SideLevels.entry_json(map_id))
		NetworkManager.send_round_start(level_seed, map_id, Global.points_to_win, Global.tiebreak_slots, challenge)

	_clear_remote_bullets()
	_clear_remote_towers()
	_clear_round_effects()
	hud.reset_for_round()
	round_death_order.clear()
	card_stats_match_recorded = false

	# 1. Level-Modifier deterministisch bestimmen (im Testraum keine).
	var active_mods: Array[String] = []
	var horde := Global.is_horde_mode()
	# Challenge-Runden laufen ohne Level-Modifier (das Ziel ist Abwechslung genug).
	if modifier_manager != null and not horde and not Global.test_room_active and challenge.is_empty():
		active_mods = modifier_manager.roll_configured_modifiers(level_seed, map_id)
	elif modifier_manager != null and horde:
		active_mods = _roll_horde_modifiers(level_seed)

	# 2. Level regenerieren. Erst danach die Modifier-Hazards spawnen, damit
	#    Münzen, Meteore und Heilzonen die neue Karte als Grundlage nutzen.
	level_generator.generate_level(level_seed, map_id, active_mods)
	_update_arena_view()
	_round_info = {"seed": level_seed, "map": map_id, "mods": active_mods.duplicate(),
		"cards": _round_card_picks()}
	# Hintergrundmusik passend zum Tileset; gleiches Thema läuft einfach weiter.
	SoundManager.play_music(level_generator.current_theme_id)
	if modifier_manager != null:
		modifier_manager.is_replica = is_network_client
		modifier_manager.start_round_modifiers(active_mods, self, level_generator)
	PlayerProfile.begin_round(map_id)
	KillLog.begin_round(Global.get_map_name(map_id))
	_round_info["round"] = KillLog.round_index
	_round_info["map_name"] = KillLog.map_name(KillLog.round_index)
	_match_rounds.append(_round_info)
	# Kill-Replay: Aufnahme der Runde (nicht in Horde, Testraum, Bot-Test).
	KillReplay.begin_round(not horde and not Global.test_room_active and not Global.is_bot_test_active())
	if not is_network_client and not horde and not Global.test_room_active:
		RoundStats.begin_round(level_seed, map_id, active_mods)
		AchievementManager.begin_round(active_mods)
		MatchHonors.begin_round(Global.get_round_player_indices())
		CardStats.record_round_start()

	# 3. Reset Sudden Death. Der Timer startet erst nach dem Start-Countdown.
	is_sudden_death = false
	rising_lava = level_generator.get_rising_lava()
	rising_lava_active = false
	rising_lava_wait = -1.0
	lava_y_pos = (LevelGenerator.map_h * level_generator.TILE_SIZE)
	lava_anim.visible = false
	sudden_death_timer.stop()
	hud.set_sudden_death(false)

	_spawn_players()
	_setup_horde(level_seed)
	_setup_challenge(challenge, level_seed)
	if Global.is_tiebreak():
		hud.show_tiebreak_notice(Global.tiebreak_slots)
	_start_level_build_anim()
	_start_round_countdown()
	if Global.test_room_active:
		# Kein Countdown, kein Sudden Death: Testraum läuft sofort und endlos.
		_end_round_countdown()
		sudden_death_timer.stop()
		rising_lava_wait = -1.0
		test_room.on_round_started()

	if is_network_host and NetworkManager.has_clients():
		net_snapshot_count = 0
		_send_snapshot()

## Baut die 3D-Ansicht für Arena-Karten auf bzw. entfernt sie wieder.
func _update_arena_view() -> void:
	if arena_view != null and is_instance_valid(arena_view):
		arena_view.queue_free()
	arena_view = null
	if not ArenaMode.active:
		return
	arena_view = ArenaView3D.new()
	arena_view.name = "ArenaView3D"
	add_child(arena_view)
	arena_view.setup(ArenaBuilder.current_map, ArenaMode.grid, camera)

## Match verlassen (Menü/Lobby): 3D-Ansicht weg, normale Schwerkraft zurück.
## Eine Editor-Testrunde endet damit ebenfalls.
func _leave_arena() -> void:
	_teardown_horde()
	ArenaBuilder.deactivate(level_generator)
	if LevelGenerator.zero_g:
		LevelGenerator.zero_g = false
		ArenaBuilder.set_world_gravity(level_generator, true)
	_update_arena_view()
	ArenaMaps.test_map_id = ""
	SideLevels.test_map_id = ""

## Karteneditor → TESTEN: lokales Match in der Arena, jede Runde auf dieser
## Karte, mit den Spielern und Bots aus der letzten Lobby. ESC → Hauptmenü
## beendet den Test, Optionen → KARTENEDITOR öffnet die Karte wieder.
## Karteneditor (Seitenansicht) → TESTEN: wie beim Arena-Test, nur in der
## Seitenansicht auf dem bearbeiteten Level.
func _on_side_editor_test(map_id: String) -> void:
	_prepare_editor_test()
	Global.set_game_mode(Global.GAME_MODE_SIDE)
	_leave_arena()
	SideLevels.test_map_id = map_id
	main_menu.close_menu()
	_start_fresh_round(0, map_id)

func _prepare_editor_test() -> void:
	if NetworkManager.is_network_active():
		NetworkManager.disconnect_peer()
	is_network_host = false
	is_network_client = false
	Global.network_mode = false
	Global.remote_connected = false
	Global.is_spectator = false
	Global.set_local_player(1)
	Global.reset_match()

func _on_map_editor_test(map_id: String) -> void:
	if NetworkManager.is_network_active():
		NetworkManager.disconnect_peer()
	is_network_host = false
	is_network_client = false
	Global.network_mode = false
	Global.remote_connected = false
	Global.is_spectator = false
	Global.set_local_player(1)
	Global.reset_match()
	Global.set_game_mode(Global.GAME_MODE_ARENA)
	_leave_arena()
	ArenaMaps.test_map_id = map_id
	main_menu.close_menu()
	# Karte mit Toren: gleich als Wettrennen testen (Startpfeil, Tore, Runden).
	_start_fresh_round(0, map_id, Global.roll_challenge(1))

# --- Testraum ---

## Hauptmenü → TESTRAUM: lokal Slot 1 (du) gegen Slot 2 (Dummy). Die Lobby-
## Einstellungen werden gesichert und beim Verlassen wiederhergestellt, damit
## "Last" und das nächste normale Match unberührt bleiben.
func _start_test_room() -> void:
	_prepare_editor_test()
	if test_room == null:
		test_room = TestRoom.new()
		test_room.name = "TestRoom"
		add_child(test_room)
	test_room.begin(self)
	main_menu.close_menu()
	_leave_arena()
	_start_fresh_round(0, test_room.map_id)

## Startet die Testraum-Karte neu (Kartenwahl, F9). Karten bleiben erhalten.
func restart_test_room_round(map_id: String) -> void:
	_cancel_kill_cam()
	_cancel_round_countdown()
	_clear_players()
	_clear_remote_bullets()
	_clear_remote_towers()
	_clear_round_effects()
	_leave_arena()
	_start_fresh_round(0, map_id)

## Ersetzt die Figur eines Slots durch eine frische Instanz (neue Karten oder
## neuer Held wirken so vollständig). at = Vector2.INF → Spawnpunkt.
func respawn_test_player(slot: int, at: Vector2 = Vector2.INF) -> Player:
	var old := get_player(slot)
	if old != null:
		players.erase(old)
		if old.died.is_connected(_on_player_died):
			old.died.disconnect(_on_player_died)
		old.queue_free()
	var p: Player = player_scene.instantiate()
	p.player_index = slot
	p.team_id = Global.get_team_for_slot(slot)
	p.is_bot = Global.is_bot_slot(slot)
	p.position = at if at != Vector2.INF else level_generator.get_spawn_position(slot, 2)
	add_child(p)
	p.died.connect(_on_player_died)
	players.append(p)
	for q in players:
		if is_instance_valid(q):
			q.opponent = _nearest_other(q)
	_update_bot_controllers()
	camera.targets.clear()
	for q in players:
		camera.add_target(q)
	_configure_camera_world()
	hud.setup_players(players)
	hud.update_all()
	p.control_enabled = true
	return p

func _end_test_room() -> void:
	if not Global.test_room_active:
		return
	if test_room != null:
		test_room.end()

# Liefert den Spieler mit dem gegebenen Slot-Index (1..6) oder null.
func get_player(index: int) -> Player:
	for p in players:
		if is_instance_valid(p) and p.player_index == index:
			return p
	return null

func _spawn_players() -> void:
	_clear_players()
	network_alive_slots.clear()

	# Im Stechen spawnen nur die Finalisten, verteilt auf die ersten Spawnpunkte.
	var active_indices := Global.get_round_player_indices()
	var total := active_indices.size()
	var tiebreak := Global.is_tiebreak()
	for i in active_indices:
		var p: Player = player_scene.instantiate()
		p.player_index = i
		p.team_id = Global.get_team_for_slot(i)
		p.is_bot = Global.is_bot_slot(i)
		p.is_replica = is_network_client
		# Auf dem Host werden menschliche Slots außer Slot 1 von Clients gesteuert.
		p.is_remote = is_network_host and Global.is_human_slot(i) and i != 1
		# Position vor dem Einfügen in den Baum setzen: Sonst registriert die
		# Physik den Körper kurz bei (0, 0) und die Gummiwände schleudern ihn
		# beim Rundenstart scheinbar grundlos durch die Arena.
		var spawn_slot := active_indices.find(i) + 1 if tiebreak else i
		p.position = level_generator.get_spawn_position(spawn_slot, total)
		add_child(p)
		# Große Figuren (Karten) etwas höher setzen, damit die Füße nicht im
		# Einweg-Steg stecken und hindurchfallen.
		p.position.y -= p.spawn_lift()
		p.died.connect(_on_player_died)
		players.append(p)
		if modifier_manager != null:
			modifier_manager.apply_player_modifiers(p)

	# Gegner-Zuordnung: jeweils der nächste andere Spieler (für KI und Homing).
	for p in players:
		p.opponent = _nearest_other(p)

	_update_bot_controllers()

	# Kamera folgt allen Spielern. In Scroll-Levels folgt sie nur den
	# lokalen Spielern und zeigt die übrigen per Randpfeil an.
	camera.targets.clear()
	for p in players:
		camera.add_target(p)
	_configure_camera_world()
	_start_camera_round_intro()

	hud.setup_players(players)
	hud.update_all()

func _configure_camera_world() -> void:
	# Arena: Kamera folgt wie in Scroll-Levels den lokalen Spielern (fester Zoom).
	var scrolling := level_generator.is_scrolling_map() or ArenaMode.active
	var local_targets: Array[Node2D] = []
	# Auch ohne Scrollen: Auf großen Karten folgt die Kamera den eigenen
	# Spielern, wenn nicht alle ins Bild passen.
	if not Global.is_spectator:
		for p in players:
			if not is_instance_valid(p):
				continue
			if Global.network_mode:
				if p.player_index == Global.local_player_index:
					local_targets.append(p)
			elif not p.is_bot:
				local_targets.append(p)
	camera.configure_world(Rect2(Vector2.ZERO, level_generator.get_map_pixel_size()), scrolling, local_targets)

# Startet die Kamera nah am eigenen Charakter. Anschließend zoomt sie während
# des Countdowns zur normalen Übersicht über alle Spieler heraus.
func _start_camera_round_intro() -> void:
	if Global.is_spectator:
		camera.cancel_round_intro()
		return
	var focus := get_player(Global.local_player_index)
	if focus == null:
		focus = get_player(1)
	if focus == null or not is_instance_valid(focus):
		camera.cancel_round_intro()
		return
	camera.start_round_intro(focus, ROUND_COUNTDOWN_SECONDS * 0.72, 1.65)

func _nearest_other(origin: Player) -> Player:
	var best: Player = null
	var best_dist := INF
	for other in players:
		if other == origin or not is_instance_valid(other):
			continue
		if other.team_id == origin.team_id:
			continue
		var d := origin.global_position.distance_to(other.global_position)
		if d < best_dist:
			best_dist = d
			best = other
	return best

func _update_bot_controllers() -> void:
	# Auf Clients laufen alle Figuren als Replikate; KI ist dort unnötig.
	if is_network_client:
		return
	for p in players:
		if not is_instance_valid(p):
			continue
		var existing := p.get_node_or_null("AIController")
		if Global.is_horde_mode():
			if existing:
				existing.queue_free()
			if p.is_bot and p.get_node_or_null("HordeBotController") == null:
				var hb := HordeBotController.new()
				hb.name = "HordeBotController"
				p.add_child(hb)
			continue
		# Testraum-Dummy im Stand-Modus hat seine eigene Steuerung.
		if p.is_bot and not p.has_node("TestDummyController"):
			if not existing:
				var ai := AIController.new()
				ai.name = "AIController"
				p.add_child(ai)
		elif existing:
			existing.queue_free()

## Rundenstart: Blöcke fallen auf ihren Platz (nur Optik, läuft lokal im
## Countdown, kein Netz). Nicht im Testraum, Bot-Test und in der Arena.
func _start_level_build_anim() -> void:
	if not GameSettings.level_build_anim or Global.test_room_active or Global.is_bot_test_active():
		return
	if ArenaMode.active:
		return
	var supports: Array[Vector2] = []
	for p in players:
		if is_instance_valid(p):
			supports.append(p.global_position)
	level_generator.play_build_anim(supports)

func _start_round_countdown() -> void:
	countdown_active = true
	countdown_remaining = ROUND_COUNTDOWN_SECONDS
	countdown_last_number = 3
	sudden_death_timer.stop()

	for p in players:
		if is_instance_valid(p):
			p.control_enabled = false
			p.velocity.x = 0.0

	_play_local_spawn_intro()
	hud.show_countdown_number(3)

func _update_round_countdown(delta: float) -> void:
	if not countdown_active:
		return
	if Global.current_state != Global.GameState.PLAYING:
		_cancel_round_countdown()
		return

	countdown_remaining -= delta
	var number := int(ceil(countdown_remaining))
	if number > 0 and number != countdown_last_number:
		countdown_last_number = number
		hud.show_countdown_number(number)

	if countdown_remaining <= 0.0:
		_end_round_countdown()

func _end_round_countdown() -> void:
	if not countdown_active:
		return
	countdown_active = false
	countdown_remaining = 0.0

	for p in players:
		if is_instance_valid(p):
			p.control_enabled = true

	hud.show_countdown_go()
	if Global.is_horde_mode():
		sudden_death_timer.stop()
	if horde_director != null and is_instance_valid(horde_director):
		if not is_network_client:
			horde_director.start(self, match_seed, players.size())
	elif not is_network_client:
		# Challenges haben ihr eigenes Zeitlimit, kein Sudden Death.
		if not _challenge_running():
			sudden_death_timer.start(SUDDEN_DEATH_DELAY)
		RoundStats.mark_fight_started()
		if not rising_lava.is_empty():
			rising_lava_wait = float(rising_lava.get("delay", 4.0))
		level_generator.start_auto_scroll()

	if _challenge_running():
		challenge_director.start()

	var hide_timer := get_tree().create_timer(0.8)
	hide_timer.timeout.connect(_hide_countdown_after_start)

func _hide_countdown_after_start() -> void:
	if Global.current_state == Global.GameState.PLAYING:
		hud.hide_countdown()

func _cancel_round_countdown() -> void:
	countdown_active = false
	countdown_remaining = 0.0
	hud.hide_countdown()

func _play_local_spawn_intro() -> void:
	# Der eigene Charakter und alle menschlichen Mitspieler erscheinen aus
	# einem Portal, online auf jedem Rechner gleich. Bots bleiben außen vor.
	var own_index := Global.local_player_index if Global.network_mode else 1
	for p in players:
		if is_instance_valid(p) and (p.player_index == own_index or not p.is_bot):
			p.play_spawn_intro()

func _process(delta: float) -> void:
	if countdown_active:
		_update_round_countdown(delta)
	if Global.current_state == Global.GameState.PLAYING:
		_record_replay_frame(delta)

	if is_network_client:
		_process_network_client(delta)
	elif Global.current_state == Global.GameState.PLAYING:
		if not countdown_active and modifier_manager != null:
			modifier_manager.update_physics_modifiers(delta, players)

		if rising_lava_wait >= 0.0 and not countdown_active:
			rising_lava_wait -= delta
			if rising_lava_wait <= 0.0:
				rising_lava_wait = -1.0
				_start_rising_lava()

		if is_sudden_death or rising_lava_active:
			# Lava steigt stetig. Die Turm-Lava hält vor dem Sudden Death unter
			# der Gipfel-Arena an und zieht danach schneller an.
			var rise_speed := 35.0
			if rising_lava_active:
				var tower_speed := float(rising_lava.get("speed", 20.0))
				if is_sudden_death:
					rise_speed = maxf(35.0, tower_speed * 1.5)
				elif lava_y_pos > float(rising_lava.get("stop_y", 0.0)):
					rise_speed = tower_speed
				else:
					rise_speed = 0.0
			if is_sudden_death:
				if lava_y_pos > sudden_death_lava_stop_y:
					lava_y_pos = maxf(lava_y_pos - rise_speed * delta, sudden_death_lava_stop_y)
			else:
				lava_y_pos -= rise_speed * delta

		# Sudden-Death-, Turm- und Flut-Lava teilen sich ein Overlay; es zählt
		# immer die höchste Oberfläche.
		_update_lava_overlay()
		var lava_surface := get_lava_surface_y()
		if lava_surface < INF:
			for p in players:
				if is_instance_valid(p) and p.global_position.y > lava_surface:
					Player.damage_with_cause(p, 40.0 * delta, Vector2(0, -100.0), "lava")

	if is_network_host and NetworkManager.has_clients() and Global.current_state == Global.GameState.PLAYING:
		# Echtzeit, damit Clients in der Zeitlupe nicht seltener Updates bekommen.
		net_snapshot_timer += delta / maxf(Engine.time_scale, 0.001)
		if net_snapshot_timer >= SNAPSHOT_INTERVAL:
			net_snapshot_timer = 0.0
			_send_snapshot()

## Höchste aktive Lava-Oberfläche in Pixeln (kleineres y = höher). INF, wenn
## gerade keine Lava im Level ist. Berücksichtigt Sudden Death, die steigende
## Lava vertikaler Karten und den Modifier "Lava-Flut".
func get_lava_surface_y() -> float:
	var y := INF
	if is_sudden_death or rising_lava_active:
		y = lava_y_pos
	if modifier_manager != null:
		y = minf(y, modifier_manager.get_lava_flood_y())
	return y

func _start_rising_lava() -> void:
	rising_lava_active = true
	_update_lava_overlay()

func _start_sudden_death() -> void:
	# Nach Runden- oder Matchende (Draft, Statistik) kein Sudden Death mehr.
	if Global.current_state != Global.GameState.PLAYING:
		return
	# Horden-Modus: nie Sudden Death (die Jagd endet über Bosse oder Tod).
	if Global.is_horde_mode():
		sudden_death_timer.stop()
		return
	is_sudden_death = true
	# Im Lavaturm steigt die Lava schon; sie zieht nur an, statt neu zu starten.
	if not rising_lava_active:
		lava_y_pos = (LevelGenerator.map_h * level_generator.TILE_SIZE)
	sudden_death_lava_stop_y = _compute_sudden_death_lava_stop_y()
	if level_generator.auto_scroll != null and is_instance_valid(level_generator.auto_scroll):
		level_generator.auto_scroll.sudden = true
	_update_lava_overlay()
	hud.set_sudden_death(true)
	SoundManager.play_sound("sudden_death", 0.0, 0.0)
	RoundStats.mark_sudden_death()

## Lava-Endhöhe im Sudden Death: knapp über der höchsten Plattform bzw. der
## höchsten Kiste (Kistenfestung). Ohne Plattformen steigt sie unbegrenzt.
func _compute_sudden_death_lava_stop_y() -> float:
	var top := level_generator.get_highest_platform_top_y()
	for crate in get_tree().get_nodes_in_group("crate"):
		# Kisten in Kistenketten hängen frei in der Luft und zählen nicht.
		if crate is PhysicsCrate and is_instance_valid(crate) and not crate.has_meta("chain_crate"):
			var half: float = PhysicsCrate.BASE_SIZE * crate.crate_size * 0.5
			top = minf(top, crate.global_position.y - half)
	if top == INF:
		return -INF
	return top - SUDDEN_DEATH_LAVA_HEADROOM

func _on_player_died(dead_player_index: int) -> void:
	if Global.current_state != Global.GameState.PLAYING:
		return
	# Testraum: keine Runden und Punkte, die Figur steht einfach wieder auf.
	if Global.test_room_active:
		camera.shake(0.3)
		test_room.on_player_died(dead_player_index)
		return
	camera.shake(0.55)
	if not is_network_client:
		_report_kill_feed(dead_player_index)
	if horde_director != null and is_instance_valid(horde_director):
		Global.add_match_stat(dead_player_index, "deaths", 1.0)
		if not is_network_client:
			horde_director.on_player_died(dead_player_index)
		return
	round_death_order.append(dead_player_index)
	Global.add_match_stat(dead_player_index, "deaths", 1.0)

	# Jeder Tod startet den Countdown bis Sudden Death neu. Ein bereits
	# laufendes Sudden Death bleibt aktiv. Nur der Host zählt; Clients
	# bekommen den Beginn über den Snapshot ("sudden").
	if not is_network_client and not is_sudden_death and not sudden_death_timer.is_stopped():
		sudden_death_timer.start(SUDDEN_DEATH_DELAY)

	# Kill-Punkte sofort gutschreiben. Der Schütze wird über die letzte
	# Schadensquelle am gestorbenen Spieler ermittelt.
	var dead_player := get_player(dead_player_index)
	if dead_player != null and is_instance_valid(dead_player):
		var killer := dead_player.last_damage_source
		if killer != null and is_instance_valid(killer) and killer.player_index != dead_player_index and killer.team_id != dead_player.team_id:
			Global.award_kill(killer.player_index, dead_player_index)
			Global.add_match_stat(killer.player_index, "kills", 1.0)
			CardStats.record_kill(killer.player_index)
			RoundStats.record_kill(killer.player_index, dead_player_index)
			if not is_network_client:
				MatchHonors.record_death(dead_player_index, killer.player_index)
		elif not is_network_client:
			MatchHonors.record_death(dead_player_index, 0)

	# Während der Kill-Cam steht der Rundensieger schon fest. Weitere Tode
	# zählen nur noch für Punkte und Statistik.
	if kill_cam_active:
		return

	# Challenge mit Wiedereinstieg: Die Runde läuft weiter, der Spieler kommt
	# nach kurzer Zeit zurück. Kill-Punkte sind oben schon gutgeschrieben.
	if _challenge_running() and challenge_director.on_player_died(dead_player_index):
		return

	# Runde endet in FFA, wenn höchstens noch ein Spieler lebt. In Team-Modi
	# endet sie, sobald nur noch ein Team lebende Mitglieder hat.
	var alive: Array[int] = []
	var alive_teams: Array[int] = []
	for p in players:
		# Wer per Unsterblichkeit gleich wieder aufsteht, zählt als lebend.
		# is_dead zuerst: Ein gerade gestorbener Eber ist bis zum Frame-Ende
		# noch gültig und darf nicht mehr als lebend zählen.
		if is_instance_valid(p) and not p.is_dead and (p.current_health > 0.0 or p.is_reviving()):
			alive.append(p.player_index)
			if not alive_teams.has(p.team_id):
				alive_teams.append(p.team_id)

	var team_mode := Global.is_team_mode()
	if team_mode:
		if alive_teams.size() > 1:
			return
	else:
		if alive.size() > 1:
			return

	var winner := 0
	var award_survival := false
	if team_mode:
		if alive_teams.size() == 1:
			winner = _best_team_member(alive_teams[0], alive)
			award_survival = true
		elif not round_death_order.is_empty():
			# Doppel-KO: das Team des zuletzt gestorbenen Spielers gewinnt.
			var last_dead := round_death_order[round_death_order.size() - 1]
			winner = _best_team_member(Global.get_team_for_slot(last_dead), [])
	elif alive.size() == 1:
		winner = alive[0]
		award_survival = true
	elif not round_death_order.is_empty():
		# Doppel-KO: der zuletzt gestorbene Spieler gewinnt die Runde.
		winner = round_death_order[round_death_order.size() - 1]

	if winner <= 0:
		return
	# Im Bot-Test ohne Zeitlupe: schaut eh niemand gezielt hin, und so läuft es schneller.
	if not kill_cam_enabled or Global.is_bot_test_active():
		_finish_round(winner, award_survival)
		return
	var death_point: Vector2 = camera.global_position
	if dead_player != null and is_instance_valid(dead_player):
		death_point = dead_player.global_position
	var killer_node: Player = null
	if dead_player != null and is_instance_valid(dead_player):
		var source := dead_player.last_damage_source
		if source != null and is_instance_valid(source) and source.player_index != dead_player_index:
			killer_node = source
	_start_kill_cam(winner, award_survival, death_point, killer_node)

func _finish_round(winner: int, award_survival: bool) -> void:
	last_match_winner = 0
	# Vor award_round: Endet damit das Match, gehört diese Runde schon zu den Ehrungen.
	if not is_network_client:
		MatchHonors.end_round(winner, _survivor_hp_ratios())
	# Vor award_round: Endet damit das Match, ist die letzte Runde schon gebucht.
	PlayerProfile.finish_round(winner, round_death_order)
	Global.award_round(winner, award_survival)
	# Nach award_round, damit Rundensieg und Punkte schon verbucht sind.
	# Endet damit das Match, hat _on_match_over last_match_winner gesetzt.
	RoundStats.end_round(winner, round_death_order, last_match_winner)
	AchievementManager.end_round(winner, round_death_order, last_match_winner, is_sudden_death)

# HP-Anteil aller Überlebenden (für die Ehrung "Haarscharf").
func _survivor_hp_ratios() -> Dictionary:
	var result := {}
	for p in players:
		if is_instance_valid(p) and p.current_health > 0.0:
			result[p.player_index] = p.current_health / maxf(1.0, p.max_health)
	return result

# --- Kill-Cam ---

# Killfeed-Eintrag für einen Tod (Host/offline), Clients bekommen ihn per RPC.
func _report_kill_feed(dead_player_index: int) -> void:
	var killer_slot := 0
	var cause := ""
	var dead_player := get_player(dead_player_index)
	var entry := {}
	var t := snappedf(KillLog.round_time(), 0.1)
	if dead_player != null and is_instance_valid(dead_player):
		cause = dead_player.last_hit_cause
		var killer := dead_player.last_damage_source
		if killer != null and is_instance_valid(killer) and killer.player_index != dead_player_index:
			killer_slot = killer.player_index
			cause = _killer_specific_cause(killer, cause)
		entry = _kill_details(dead_player)
	entry["round"] = KillLog.round_index
	entry["t"] = t
	entry["map"] = KillLog.map_name(KillLog.round_index)
	entry["killer"] = killer_slot
	entry["victim"] = dead_player_index
	entry["cause"] = cause
	entry["streak"] = KillLog.streak_for(killer_slot, KillLog.round_index, t)
	entry["revenge"] = KillLog.is_revenge(killer_slot, dead_player_index)
	entry["run"] = KillLog.run_of(killer_slot) + 1 if killer_slot > 0 else 0
	entry["ended_run"] = KillLog.run_of(dead_player_index)
	_add_assists(entry, killer_slot, dead_player_index)
	_replay_kill_fields(entry, get_player(killer_slot) if killer_slot > 0 else null, dead_player)
	KillLog.add(entry)
	hud.add_kill_feed_entry(entry)
	if Global.network_mode:
		NetworkManager.send_kill_feed(entry)

# Letzter Treffer und Rückblick aus dem Trefferverlauf des Opfers.
func _kill_details(victim: Player) -> Dictionary:
	var out := {"recap": []}
	var log: Array = victim.hit_log
	if log.is_empty():
		return out
	var now := Time.get_ticks_msec()
	var recap: Array = []
	for hit in log:
		var src := int(hit["src"])
		var hit_cause := str(hit["cause"])
		var src_player := get_player(src) if src > 0 else null
		if src_player != null and is_instance_valid(src_player):
			hit_cause = _killer_specific_cause(src_player, hit_cause)
		recap.append({
			"ago": snappedf(float(now - int(hit["ms"])) / 1000.0, 0.1),
			"src": src,
			"cause": hit_cause,
			"dmg": snappedf(float(hit["dmg"]), 0.1),
		})
	out["recap"] = recap
	var last: Dictionary = log[log.size() - 1]
	out["hp"] = snappedf(float(last["hp"]), 0.1)
	out["sh"] = snappedf(float(last["sh"]), 0.1)
	out["dmg"] = snappedf(float(last["raw"]), 0.1)
	out["over"] = snappedf(maxf(0.0, float(last["raw"]) - float(last["dmg"])), 0.1)
	return out

# Mithilfe: Schadensanteile aller Spieler im Rückblick. Der Schütze bekommt
# killer_pct, alle anderen (nicht das Opfer selbst) landen in assists.
func _add_assists(entry: Dictionary, killer_slot: int, victim_slot: int) -> void:
	var total := 0.0
	var by_slot := {}
	for hit in entry.get("recap", []):
		var dmg := float(hit.get("dmg", 0.0))
		total += dmg
		var src := int(hit.get("src", 0))
		if src > 0 and src != victim_slot:
			by_slot[src] = float(by_slot.get(src, 0.0)) + dmg
	var assists: Array = []
	if total > 0.0:
		for slot in by_slot.keys():
			var pct := roundi(float(by_slot[slot]) / total * 100.0)
			if int(slot) == killer_slot:
				entry["killer_pct"] = pct
			elif pct > 0:
				assists.append({"slot": int(slot), "pct": pct})
	assists.sort_custom(func(a, b): return int(a["pct"]) > int(b["pct"]))
	entry["assists"] = assists

# Client: Eintrag vom Host ablegen und anzeigen.
func _on_network_kill_feed(entry: Dictionary) -> void:
	KillLog.add(entry)
	hud.add_kill_feed_entry(entry)

# Angriff/Fähigkeit des Schützen genauer benennen: Name der zuletzt
# gezündeten Fähigkeit bzw. Ulti; "attack" je nach Held Schuss oder Nahkampf.
func _killer_specific_cause(killer: Player, cause: String) -> String:
	return Player.specific_cause(killer, cause)

func _start_kill_cam(winner: int, award_survival: bool, point: Vector2, killer: Player) -> void:
	kill_cam_active = true
	kill_cam_token += 1
	var token := kill_cam_token
	Engine.time_scale = KILL_CAM_TIME_SCALE
	camera.start_kill_cam(point, killer)
	hud.show_deciding_kill()
	if is_network_host and NetworkManager.has_clients():
		NetworkManager.send_kill_cam(point, killer.player_index if killer != null else 0, KILL_CAM_DURATION)
	# Echtzeit-Timer (ignore_time_scale), sonst dauerte die Zeitlupe fünfmal so lang.
	var timer := get_tree().create_timer(KILL_CAM_DURATION, true, false, true)
	timer.timeout.connect(_on_kill_cam_finished.bind(token, winner, award_survival))

func _on_kill_cam_finished(token: int, winner: int, award_survival: bool) -> void:
	if token != kill_cam_token or not kill_cam_active:
		return
	_cancel_kill_cam()
	if Global.current_state != Global.GameState.PLAYING:
		return
	if _start_mvp_replay(winner, award_survival):
		return
	_finish_round(winner, award_survival)

## Beendet Zeitlupe und Kill-Cam sofort. Wird auch bei Neustart, Abbruch und
## Rundenstart aufgerufen, damit das Spiel nie verlangsamt hängen bleibt.
## Ein laufendes Kill-Replay endet ebenfalls (ohne die Runde zu werten).
func _cancel_kill_cam() -> void:
	kill_cam_token += 1
	kill_cam_active = false
	_apply_game_speed()
	if camera != null:
		camera.stop_kill_cam()
	_replay_pending = []
	_log_replay_restore = false
	_log_replay_done = Callable()
	_log_replay_active = false
	_restore_menu_after_replay()
	if replay_player != null and replay_player.is_playing():
		replay_player.stop()

# --- Kill-Replay (scripts/replay) ---

## Host/offline: alle KillReplay.REC_INTERVAL einen schlanken Snapshot
## aufnehmen. Clients nehmen die Snapshots vom Host auf (_on_network_snapshot).
func _record_replay_frame(delta: float) -> void:
	# Erst ab "Los!" aufnehmen, damit kein Clip im Countdown beginnt.
	if not KillReplay.active or countdown_active:
		return
	if is_network_client:
		KillReplay.advance_client(delta)
		return
	if KillReplay.advance(delta):
		var with_look := KillReplay.frames.size() % SNAPSHOT_APPEARANCE_EVERY == 0
		KillReplay.add_frame(_build_snapshot(with_look, true))

## Nach der Kill-Cam: bester Clip der Runde. true = Replay läuft, die Runde
## wird erst danach gewertet (_on_replay_finished).
func _start_mvp_replay(winner: int, award_survival: bool) -> bool:
	if not GameSettings.mvp_replay or not KillReplay.active or replay_player == null:
		return false
	if _challenge_running() or Global.is_bot_test_active() or Global.test_room_active:
		return false
	var entries: Array = []
	for e in KillLog.entries:
		if int(e.get("round", 0)) == KillLog.round_index:
			entries.append(e)
	var clips := KillReplay.pick_mvp(KillReplay.build_clips(entries))
	if clips.is_empty():
		return false
	if is_network_host and NetworkManager.has_clients():
		NetworkManager.send_replay(clips)
	if not replay_player.play(clips):
		return false
	# Die Runde ist vorbei; nichts mehr aufnehmen (die Aufnahme bleibt erhalten).
	KillReplay.stop()
	_replay_pending = [winner, award_survival]
	return true

func _on_replay_finished() -> void:
	if _log_replay_active or _log_replay_restore or _log_replay_done.is_valid():
		_finish_log_replay()
		return
	if _replay_pending.is_empty():
		return
	var pending := _replay_pending
	_replay_pending = []
	if Global.current_state != Global.GameState.PLAYING:
		return
	_finish_round(int(pending[0]), bool(pending[1]))

## Kill-Log (Endbildschirm): Replay eines Kills aus einer beliebigen Runde.
## Die Karte jener Runde wird aus Seed und Name neu gebaut (Gelände wie zum
## Rundenstart) und danach die aktuelle wiederhergestellt. Jeder Rechner
## spielt seine eigene Aufnahme ab.
func play_kill_log_replay(round_no: int, rt: float, on_done: Callable = Callable()) -> bool:
	if replay_player == null or replay_player.is_playing() or Global.current_state == Global.GameState.PLAYING:
		return false
	var item := KillReplay.find_archived(round_no, rt)
	if item.is_empty():
		return false
	var info: Dictionary = item.get("info", {})
	var same_map := int(info.get("seed", -1)) == int(_round_info.get("seed", -2)) \
		and str(info.get("map", "")) == str(_round_info.get("map", ""))
	# Im Hauptmenü (Matchverlauf) ist die Arena abgebaut: immer neu aufbauen.
	if Global.current_state == Global.GameState.MENU:
		same_map = false
	if not same_map and not info.is_empty():
		_load_map_for_replay(info)
	_log_replay_restore = not same_map and not _round_info.is_empty()
	_log_replay_done = on_done
	_log_replay_active = true
	_hide_menu_for_replay()
	if not replay_player.play([item["clip"]]):
		_finish_log_replay()
		return false
	return true

## Fürs Replay: je Slot die seit dem letzten Rundenstart gewählten Karten
## ({"<slot>": {"new": [ids], "n": Gesamtzahl}}). Doppelte Karten zählen einzeln.
func _round_card_picks() -> Dictionary:
	var out := {}
	for slot in Global.get_active_player_indices():
		var ids: Array = []
		for value in Global.get_player_cards(slot):
			var card := value as CardData
			if card != null:
				ids.append(card.id)
		var before: Array = (_prev_round_cards.get(slot, []) as Array).duplicate()
		var fresh: Array = []
		for id in ids:
			var i := before.find(id)
			if i >= 0:
				before.remove_at(i)
			else:
				fresh.append(id)
		_prev_round_cards[slot] = ids
		out[str(slot)] = {"new": fresh, "n": ids.size()}
	return out

func has_kill_log_replay(round_no: int, rt: float) -> bool:
	return not KillReplay.find_archived(round_no, rt).is_empty()

## Matchverlauf: Hauptmenü und Verlauf liegen über dem Replay, also ausblenden.
var _menu_layers_hidden: Array = []

func _hide_menu_for_replay() -> void:
	_menu_layers_hidden.clear()
	if Global.current_state != Global.GameState.MENU:
		return
	var layers: Array = [main_menu, main_menu.get_node_or_null("MatchHistoryScreen")]
	for layer in layers:
		if layer is CanvasLayer and (layer as CanvasLayer).visible:
			(layer as CanvasLayer).visible = false
			_menu_layers_hidden.append(layer)

func _restore_menu_after_replay() -> void:
	for layer in _menu_layers_hidden:
		if is_instance_valid(layer):
			layer.visible = true
	_menu_layers_hidden.clear()

## Ganzes Match (oder ab einer Runde) als Replay: jede Runde komplett, mit
## Zeitleiste. Die Karten der Runden baut der ReplayPlayer selbst auf.
func play_full_match_replay(start_round: int = 0, on_done: Callable = Callable()) -> bool:
	if replay_player == null or replay_player.is_playing() or Global.current_state == Global.GameState.PLAYING:
		return false
	var clips: Array = []
	for i in range(KillReplay.full_rounds.size()):
		if int(KillReplay.full_rounds[i].get("round", 0)) >= start_round:
			clips.append(KillReplay.full_clip(i))
	if clips.is_empty():
		return false
	_log_replay_restore = not _round_info.is_empty()
	_log_replay_done = on_done
	_log_replay_active = true
	_hide_menu_for_replay()
	if not replay_player.play_full(clips):
		_finish_log_replay()
		return false
	return true

func has_full_match_replay() -> bool:
	return not KillReplay.full_rounds.is_empty()

func _finish_log_replay() -> void:
	_log_replay_active = false
	_restore_menu_after_replay()
	# Aus dem Matchverlauf im Hauptmenü: Arena/Level wieder abbauen.
	if Global.current_state == Global.GameState.MENU:
		_log_replay_restore = false
		_leave_arena()
	if _log_replay_restore:
		_load_map_for_replay(_round_info)
		_configure_camera_world()
	_log_replay_restore = false
	var done := _log_replay_done
	_log_replay_done = Callable()
	if done.is_valid():
		done.call()

func _load_map_for_replay(info: Dictionary) -> void:
	var mods: Array[String] = []
	for m in info.get("mods", []):
		mods.append(str(m))
	level_generator.generate_level(int(info.get("seed", 1)), str(info.get("map", "")), mods)
	_update_arena_view()
	lava_anim.visible = false
	var no_targets: Array[Node2D] = []
	camera.configure_world(Rect2(Vector2.ZERO, level_generator.get_map_pixel_size()),
		level_generator.is_scrolling_map() or ArenaMode.active, no_targets)

# --- Matchverlauf (scripts/match_history.gd) ---

## Nach dem Win-Screen alles fürs Hauptmenü speichern: Ergebnis, Statistik,
## Ehrungen, Kill-Log, Karten pro Runde und die archivierten Kill-Clips.
func _save_match_history(winner_index: int) -> void:
	if Global.is_bot_test_active() or Global.test_room_active or Global.is_horde_mode():
		return
	MatchHistory.save(build_match_record(winner_index))

func build_match_record(winner_index: int) -> Dictionary:
	var stats := Global.get_match_stats()
	var players: Array = []
	for slot in Global.get_active_player_indices():
		var ids: Array = []
		for value in Global.get_player_cards(slot):
			var card := value as CardData
			if card != null:
				ids.append(card.id)
		players.append({
			"slot": slot,
			"name": Global.get_player_name(slot),
			"display": hud._player_display_name(slot) if hud != null else Global.get_player_name(slot),
			"title": Global.get_player_title_text(slot),
			"hero": Global.get_player_hero_id(slot),
			"bot": Global.is_bot_slot(slot),
			"team": Global.get_team_for_slot(slot),
			"color": HUD.player_color(slot),
			"score": Global.player_scores[slot - 1],
			"stats": stats[slot - 1] if slot - 1 < stats.size() else {},
			"cards": ids,
			"damage_detail": Global.get_damage_detail(slot).duplicate(true),
		})
	var honors: Array = []
	for honor in MatchHonors.get_honors():
		var slot := int(honor.get("slot", 0))
		var who: String = hud._player_display_name(slot) if hud != null and slot > 0 else "—"
		honors.append({"honor": honor, "info": MatchHonors.describe(honor), "who": who})
	var rounds: Array = []
	for info in _match_rounds:
		rounds.append((info as Dictionary).duplicate(true))
	var d := Time.get_datetime_dict_from_system()
	return {
		"time": "%02d.%02d.%04d %02d:%02d" % [d.day, d.month, d.year, d.hour, d.minute],
		"mode_name": "%s · %s" % [Global.get_match_mode_name(), Global.get_game_mode_name()],
		"team_mode": Global.is_team_mode(),
		"winner": winner_index,
		"winner_text": hud.winner_label.text if hud != null else "",
		"reason": Global.match_end_reason,
		"mvp": Global.get_match_mvp_index(),
		"online": Global.network_mode,
		"players": players,
		"honors": honors,
		"rounds": rounds,
		"kill_log": KillLog.entries.duplicate(true),
		"round_maps": KillLog._round_maps.duplicate(true),
		"clips": KillReplay.archive.duplicate(true),
		"full_rounds": KillReplay.full_rounds.duplicate(),
	}

## Gespeichertes Match zum Ansehen laden: Kill-Log und Clips kommen in die
## statischen Speicher, Namen/Helden/Farben über Global.view_roster.
func load_history_view(record: Dictionary) -> void:
	KillLog.entries.clear()
	for e in record.get("kill_log", []):
		KillLog.entries.append(e)
	KillLog._round_maps = (record.get("round_maps", {}) as Dictionary).duplicate(true)
	KillLog.round_index = (record.get("rounds", []) as Array).size()
	KillReplay.archive = (record.get("clips", []) as Array).duplicate(true)
	KillReplay.full_rounds = (record.get("full_rounds", []) as Array).duplicate()
	var roster := {}
	for p in record.get("players", []):
		roster[int(p.get("slot", 0))] = {"name": str(p.get("name", "")), "hero": str(p.get("hero", "ignis")),
			"bot": bool(p.get("bot", false)), "color": p.get("color", Color.WHITE)}
	Global.view_roster = roster

func clear_history_view() -> void:
	Global.view_roster = {}
	KillLog.reset()
	KillReplay.reset_match()

## Client: Der Host zeigt den MVP-Clip; abgespielt wird die eigene Aufnahme.
## Beendet wird er spätestens durch den Draft vom Host (_cancel_kill_cam).
func _on_network_replay(clips: Array) -> void:
	if not is_network_client or Global.current_state != Global.GameState.PLAYING:
		return
	_cancel_kill_cam()
	KillReplay.stop()
	if GameSettings.mvp_replay:
		replay_player.play(clips)

## Seitenansicht: nicht auf dem Boden; Arena: nicht auf dem Boden der Höhe.
func _is_airborne(p: Player) -> bool:
	if ArenaMode.active:
		return not p.arena_grounded
	return not p.is_on_floor()

## Zusatzwerte für die Bewertung der Kill-Clips (KillReplay._finish_clip).
func _replay_kill_fields(entry: Dictionary, killer: Player, victim: Player) -> void:
	entry["rt"] = snappedf(KillReplay.clock, 0.01)
	if victim == null or not is_instance_valid(victim):
		return
	entry["vmax"] = victim.max_health
	if killer == null or not is_instance_valid(killer):
		return
	var killer_alive := killer.current_health > 0.0 or killer.is_reviving()
	entry["khp"] = snappedf(killer.current_health / maxf(1.0, killer.max_health), 0.01) if killer_alive else -1.0
	entry["dist"] = roundf(killer.global_position.distance_to(victim.global_position))
	entry["air"] = _is_airborne(killer) and _is_airborne(victim)
	# Clutch (nur Teams): Schütze ist der Letzte seines Teams, gegen mindestens
	# zwei Gegner (das Opfer mitgezählt).
	if Global.is_team_mode() and killer_alive:
		var team_size := 0
		var allies_alive := 0
		var enemies_alive := 0
		for p in players:
			if not is_instance_valid(p) or p == killer:
				continue
			var alive := p.current_health > 0.0 or p.is_reviving()
			if p.team_id == killer.team_id:
				team_size += 1
				if alive:
					allies_alive += 1
			elif alive:
				enemies_alive += 1
		entry["clutch"] = team_size >= 1 and allies_alive == 0 and enemies_alive + 1 >= 2

func _on_network_kill_cam(point: Vector2, killer_slot: int, duration: float) -> void:
	if not is_network_client or Global.current_state != Global.GameState.PLAYING:
		return
	kill_cam_active = true
	kill_cam_token += 1
	var token := kill_cam_token
	Engine.time_scale = KILL_CAM_TIME_SCALE
	var killer: Player = null
	if killer_slot > 0:
		killer = get_player(killer_slot)
	camera.start_kill_cam(point, killer)
	hud.show_deciding_kill()
	# Fallback: Der Draft vom Host beendet die Kill-Cam normalerweise vorher.
	var timer := get_tree().create_timer(maxf(0.1, duration), true, false, true)
	timer.timeout.connect(_on_client_kill_cam_timeout.bind(token))

# --- Bot-Test ---

## Normales Tempo, außer im Bot-Test während Match, Draft und Siegerbildschirm.
## Der Physik-Schritt bleibt 1/60 s: Bei doppeltem Tempo laufen doppelt so viele
## Physik-Schritte pro Sekunde, damit Sprünge und Treffer gleich bleiben.
func _apply_game_speed() -> void:
	var speed := 1.0
	if Global.is_bot_test_active() and Global.current_state in [
			Global.GameState.PLAYING, Global.GameState.CARD_DRAFT, Global.GameState.GAME_OVER]:
		speed = maxf(1.0, Global.bot_test_speed)
	Engine.time_scale = speed
	Engine.physics_ticks_per_second = int(round(default_physics_ticks * speed))
	Engine.max_physics_steps_per_frame = maxi(8, int(ceil(8.0 * speed)))

func _schedule_bot_test_next_match() -> void:
	bot_test_token += 1
	var token := bot_test_token
	# Echtzeit, pausiert aber mit dem ESC-Menü.
	var timer := get_tree().create_timer(BOT_TEST_NEXT_MATCH_DELAY, false, false, true)
	timer.timeout.connect(_on_bot_test_next_match.bind(token))

func _on_bot_test_next_match(token: int) -> void:
	if token != bot_test_token or not Global.is_bot_test_active():
		return
	if Global.current_state != Global.GameState.GAME_OVER or main_menu.visible:
		return
	_clear_running_round()
	Global.reset_match()
	if Global.bot_test_random_loadouts:
		Global.roll_bot_test_loadouts()
	else:
		Global.randomize_bot_melee_weapons()
	if Global.pre_draft_picks > 0:
		_start_pre_draft()
		return
	_start_fresh_round()

func _on_client_kill_cam_timeout(token: int) -> void:
	if token == kill_cam_token:
		_cancel_kill_cam()

func _best_team_member(team: int, candidates: Array = []) -> int:
	var pool: Array = candidates
	if pool.is_empty():
		pool = Global.get_team_members(team)
	var best := 0
	var best_score := -1
	for slot in pool:
		var i := int(slot)
		if i < 1 or i > Global.MAX_PLAYERS:
			continue
		if Global.player_scores[i - 1] > best_score:
			best_score = Global.player_scores[i - 1]
			best = i
	return best

func _on_round_ended(winner_index: int) -> void:
	_cancel_kill_cam()
	sudden_death_timer.stop()
	SoundManager.play_sound("round_end", 0.0, 0.0)
	_cancel_round_countdown()
	camera.cancel_round_intro()
	if is_network_client:
		return
	# Letzten Spielstand (inkl. Tod) an alle Clients schicken, bevor pausiert wird.
	if is_network_host and NetworkManager.has_clients():
		_send_snapshot()
	# Alle Verlierer draften nacheinander öffentlich. In Team-Modi erhält das
	# gesamte Verliererteam Karten, nicht nur einzelne Spieler.
	var losers: Array[int] = []
	var winner_team := Global.get_team_for_slot(winner_index)
	for i in Global.get_active_player_indices():
		if Global.get_team_for_slot(i) != winner_team:
			losers.append(i)

	# Modifier-Boni (z.B. Beute-Münzen & Piñata): Beste Sammler/Klopfer erhalten Extrakarte!
	# Die Quelle wird im Draft als "Bonus Zug (Pinata/Gold)" angezeigt.
	var draft_sources: Array[String] = []
	for _i in losers:
		draft_sources.append("")
	if modifier_manager != null:
		for entry in modifier_manager.get_bonus_card_draft_entries():
			losers.append(int(entry["slot"]))
			draft_sources.append(str(entry["source"]))

	card_draft_ui.start_draft_sequence(losers, draft_sources)

func _on_match_over(winner_index: int) -> void:
	_cancel_kill_cam()
	KillReplay.archive_round(KillLog.round_index, KillLog.entries, _round_info)
	last_match_winner = winner_index
	_cancel_round_countdown()
	sudden_death_timer.stop()
	if is_network_host and NetworkManager.has_clients():
		_send_snapshot()
		NetworkManager.send_match_over(winner_index, Global.get_scores(), Global.get_match_stats(), Global.match_end_reason, MatchHonors.get_honors(), Global.get_all_damage_detail())
	call_deferred("_save_match_history", winner_index)
	# Abgebrochene Matches verfälschen die Karten-Siegquoten nicht.
	if Global.match_end_reason != "early":
		_record_card_statistics(winner_index)
		if Global.is_bot_test_active():
			Global.bot_test_matches_played += 1
			_schedule_bot_test_next_match()

# Gleichstand am Ziel: Nach kurzer Ansage starten nur die Finalisten eine
# neue Runde, ohne Draft. Clients bekommen die Finalisten mit dem Rundenstart.
func _on_tiebreak_started(slots: Array) -> void:
	_cancel_kill_cam()
	sudden_death_timer.stop()
	_cancel_round_countdown()
	camera.cancel_round_intro()
	if is_network_client:
		return
	SoundManager.play_sound("round_end", 0.0, 0.0)
	if is_network_host and NetworkManager.has_clients():
		_send_snapshot()
	hud.show_tiebreak_notice(slots, TIEBREAK_DELAY + 0.5)
	tiebreak_token += 1
	# Pausiert mit dem Spiel (lokales ESC-Menü), läuft aber in Echtzeit.
	var timer := get_tree().create_timer(TIEBREAK_DELAY, false, false, true)
	timer.timeout.connect(_on_tiebreak_delay_finished.bind(tiebreak_token))

func _on_tiebreak_delay_finished(token: int) -> void:
	if token != tiebreak_token or not Global.is_tiebreak():
		return
	if Global.current_state != Global.GameState.CARD_DRAFT:
		return
	_start_fresh_round()

# --- Vorzeitiges Match-Ende ---

func _is_match_running() -> bool:
	return Global.current_state == Global.GameState.PLAYING \
			or Global.current_state == Global.GameState.CARD_DRAFT

# ESC → "Zum Hauptmenü"/"Spiel verlassen": Läuft ein Match, kommt erst der
# Win-Screen (Sieger nach Punkten), von dort geht es ins Hauptmenü.
func _on_options_main_menu_requested() -> void:
	if _is_match_running() and Global.has_match_progress():
		if is_network_client:
			# Wer online verlässt, trennt sofort und sieht den Win-Screen lokal.
			_disconnect_network_quietly()
		_end_match_early()
		return
	_on_hud_restart_requested()

func _end_match_early() -> void:
	tiebreak_token += 1
	_cancel_kill_cam()
	_cancel_round_countdown()
	camera.cancel_round_intro()
	sudden_death_timer.stop()
	card_draft_ui.close_draft()
	get_tree().paused = false
	Global.end_match_early(Global.get_early_end_winner())

# Trennt die Online-Verbindung, ohne den Bildschirm zu wechseln (Win-Screen bleibt).
func _disconnect_network_quietly() -> void:
	is_network_host = false
	is_network_client = false
	NetworkManager.disconnect_peer()
	Global.network_mode = false
	Global.remote_connected = false
	Global.is_spectator = false

func _record_card_statistics(winner_index: int) -> void:
	if card_stats_match_recorded:
		return
	card_stats_match_recorded = true
	# Clients haben keine lokalen Todesereignisse; der Host liefert die
	# autoritativen Kill-Zähler mit dem Match-Ende.
	if is_network_client:
		CardStats.record_kill_totals(Global.get_match_stats())
	CardStats.record_match(winner_index)

# --- Spezial-Tiles: Host ist autoritativ, Client übernimmt per RPC ---

func _on_level_tile_broken(tile_id: int) -> void:
	if is_network_host and NetworkManager.has_clients():
		NetworkManager.send_tile_broken(tile_id)

func _on_level_tile_regrown(tile_id: int) -> void:
	if is_network_host and NetworkManager.has_clients():
		NetworkManager.send_tile_regrown(tile_id)

func _on_level_tiles_fell(old_ids: PackedInt32Array, drops: PackedInt32Array) -> void:
	if is_network_host and NetworkManager.has_clients():
		NetworkManager.send_tiles_fell(old_ids, drops)

func _on_level_rock_carved(center: Vector2, radius: float) -> void:
	if is_network_host and NetworkManager.has_clients():
		NetworkManager.send_rock_carve(center, radius)

func _on_network_rock_carve(center: Vector2, radius: float) -> void:
	if is_network_client:
		level_generator.apply_network_rock_carve(center, radius)

func _on_network_tiles_fell(old_ids: PackedInt32Array, drops: PackedInt32Array) -> void:
	if is_network_client:
		level_generator.apply_network_tiles_fell(old_ids, drops)

func _on_network_tile_broken(tile_id: int) -> void:
	if is_network_client:
		level_generator.apply_network_tile_broken(tile_id)

func _on_network_tile_regrown(tile_id: int) -> void:
	if is_network_client:
		level_generator.apply_network_tile_regrown(tile_id)

func _on_card_selected(_p_idx: int, _card: CardData) -> void:
	pass

func _on_draft_sequence_finished() -> void:
	if horde_director != null and is_instance_valid(horde_director) and horde_director.over == 0 \
			and Global.current_state == Global.GameState.PLAYING:
		_horde_after_levelup()
		return
	if is_network_client:
		# Der Client wartet auf das Signal des Hosts für die nächste Runde.
		return
	# Nächste Runde mit frischem Level starten.
	_start_fresh_round()

# ============================================================
# Online-Multiplayer
# ============================================================

func _build_network_config() -> Dictionary:
	return {
		"points_to_win": Global.points_to_win,
		"survival_points": Global.survival_points,
		"kill_points": Global.kill_points,
		"draft_picks": Global.draft_picks,
		"cards_per_draft": Global.cards_per_draft,
		"blind_pick_enabled": Global.blind_pick_enabled,
		"random_pick_enabled": Global.random_pick_enabled,
		"gamble_enabled": Global.gamble_enabled,
		"pre_draft_picks": Global.pre_draft_picks,
		"pre_draft_random": Global.pre_draft_random,
		"element_reactions_enabled": Global.element_reactions_enabled,
		"draft_catchup_enabled": Global.draft_catchup_enabled,
		"level_modifier_rate_percent": Global.level_modifier_rate_percent,
		"enabled_level_modifiers": Global.get_enabled_level_modifiers(),
		"bans": Global.banned_card_ids.duplicate(),
		"pool_unlocks": Global.pool_unlocked_card_ids.duplicate(),
		"player_count": Global.player_count,
		"heroes": Global.player_hero_ids.duplicate(),
		"kinds": Global.player_kind.duplicate(),
		"base_hp_percent": Global.base_hp_percent,
		"base_damage": Global.base_damage,
		"rarity_percentages": Global.rarity_percentages.duplicate(),
		"card_pools": Global.enabled_card_pools.duplicate(),
		"disabled_maps": Global.disabled_map_ids.duplicate(),
		"disabled_powerups": Global.disabled_powerup_kinds.duplicate(),
		"handicaps": Global.get_handicaps(),
		"map_id": Global.selected_map_id,
		"match_mode": Global.match_mode,
		"game_mode": Global.game_mode,
	}

func _apply_network_config(config: Dictionary) -> void:
	Global.set_match_mode(str(config.get("match_mode", Global.MATCH_MODE_FFA)))
	Global.set_player_count(int(config.get("player_count", Global.player_count)))
	Global.set_game_mode(str(config.get("game_mode", Global.GAME_MODE_SIDE)))
	var heroes: Array = config.get("heroes", [])
	for i in range(mini(heroes.size(), Global.MAX_PLAYERS)):
		Global.player_hero_ids[i] = str(heroes[i])
	var kinds: Array = config.get("kinds", [])
	for i in range(mini(kinds.size(), Global.MAX_PLAYERS)):
		Global.player_kind[i] = int(kinds[i])
	Global.set_scoring_config(
		int(config.get("points_to_win", Global.points_to_win)),
		int(config.get("survival_points", Global.survival_points)),
		int(config.get("kill_points", Global.kill_points))
	)
	Global.set_draft_config(
		int(config.get("draft_picks", Global.draft_picks)),
		int(config.get("cards_per_draft", Global.cards_per_draft))
	)
	Global.set_blind_pick_enabled(bool(config.get("blind_pick_enabled", Global.blind_pick_enabled)))
	Global.set_random_pick_enabled(bool(config.get("random_pick_enabled", Global.random_pick_enabled)))
	Global.set_gamble_enabled(bool(config.get("gamble_enabled", Global.gamble_enabled)))
	Global.set_pre_draft_picks(int(config.get("pre_draft_picks", Global.pre_draft_picks)))
	Global.set_pre_draft_random(bool(config.get("pre_draft_random", Global.pre_draft_random)))
	Global.set_element_reactions_enabled(bool(config.get("element_reactions_enabled", Global.element_reactions_enabled)))
	Global.set_draft_catchup_enabled(bool(config.get("draft_catchup_enabled", Global.draft_catchup_enabled)))
	Global.set_level_modifier_rate_percent(
		int(config.get("level_modifier_rate_percent", Global.level_modifier_rate_percent))
	)
	var level_mods: Variant = config.get("enabled_level_modifiers", null)
	if level_mods is Array:
		Global.set_enabled_level_modifiers(level_mods)
	var rarity_data: Dictionary = config.get("rarity_percentages", {})
	for rarity in Global.RARITY_ORDER:
		if rarity_data.has(rarity):
			Global.set_rarity_percent(rarity, float(rarity_data[rarity]))
	if config.has("card_pools"):
		Global.set_enabled_card_pools(config.get("card_pools", []))
	if config.has("disabled_maps"):
		Global.set_disabled_maps(config.get("disabled_maps", []))
	if config.has("disabled_powerups"):
		Global.set_disabled_powerups(config.get("disabled_powerups", []))
	if config.has("handicaps"):
		Global.set_handicaps(config.get("handicaps", {}))
	if config.has("map_id"):
		Global.set_selected_map(str(config.get("map_id", Global.MAP_RANDOM)))
	Global.banned_card_ids.clear()
	for card_id in config.get("bans", []):
		Global.banned_card_ids.append(str(card_id))
	Global.set_pool_unlocked_cards(config.get("pool_unlocks", []))
	Global.banned_cards_changed.emit()
	Global.set_base_hp_percent(int(config.get("base_hp_percent", Global.base_hp_percent)))
	Global.set_base_damage(float(config.get("base_damage", Global.base_damage)))
	Global.reset_match()
	Global.current_state = Global.GameState.PLAYING

# --- Menü-Aktionen ---

func _on_menu_host_requested(port: int) -> void:
	var err := NetworkManager.host_game(port)
	if err != OK:
		main_menu.set_network_status("Host konnte nicht gestartet werden. Anderen Port versuchen.", true)
		return
	_open_host_lobby()

# Online über Epic: Fehler kommen per host_failed ins Menü.
func _on_menu_host_online_requested() -> void:
	if await NetworkManager.host_online():
		_open_host_lobby()

func _on_menu_join_online_requested(code: String, as_spectator: bool) -> void:
	await NetworkManager.join_online(code, as_spectator)

func _open_host_lobby() -> void:
	is_network_host = true
	is_network_client = false
	main_menu.close_menu()
	Global.reset_match()
	Global.current_state = Global.GameState.LOBBY
	Global.network_mode = true
	Global.remote_connected = false
	Global.is_spectator = false
	Global.set_local_player(1)
	# Beim Hosten ist Slot 2 standardmäßig für einen Mitspieler (Mensch) reserviert.
	if Global.player_count >= 2 and Global.is_bot_slot(2):
		Global.set_player_kind(2, Global.PlayerKind.HUMAN)
	lobby.open_lobby()

func _on_menu_join_requested(address: String, port: int, as_spectator: bool) -> void:
	var err := NetworkManager.join_game(address, port, as_spectator)
	if err != OK:
		main_menu.set_network_status("Verbindung konnte nicht gestartet werden.", true)

func _on_menu_network_cancel() -> void:
	NetworkManager.disconnect_peer()
	is_network_host = false
	is_network_client = false
	Global.network_mode = false
	Global.remote_connected = false
	Global.is_spectator = false
	Global.set_local_player(1)

func _on_network_host_failed(reason: String) -> void:
	main_menu.set_network_status(reason, true)

func _on_network_join_failed(reason: String) -> void:
	main_menu.set_network_status(reason, true)

func _on_network_join_succeeded() -> void:
	if is_network_client:
		return
	is_network_client = true
	is_network_host = false
	main_menu.close_menu()
	Global.reset_match()
	Global.current_state = Global.GameState.LOBBY
	Global.network_mode = true
	Global.remote_connected = true
	lobby.open_lobby()

# --- Verbindungsabbruch ---

func _on_network_peer_left() -> void:
	if not is_network_host:
		return
	if Global.current_state == Global.GameState.LOBBY:
		return
	# Auf dem Win-Screen bleiben, aber ohne den Spieler nicht weiterspielen.
	if Global.current_state == Global.GameState.GAME_OVER:
		hud.lock_continue("MITSPIELER HAT VERLASSEN")
		return
	if _is_match_running() and Global.has_match_progress():
		_end_match_early()
		return
	_abort_network_match("Mitspieler hat das Spiel verlassen.")

func _on_network_server_closed() -> void:
	if not is_network_client:
		return
	# Win-Screen bleibt stehen; ein laufendes Match endet vorzeitig mit den
	# zuletzt vom Host gespiegelten Punkten.
	if Global.current_state == Global.GameState.GAME_OVER:
		_disconnect_network_quietly()
		return
	if _is_match_running() and Global.has_match_progress():
		_disconnect_network_quietly()
		_end_match_early()
		return
	_abort_network_match("Verbindung zum Host verloren.")

func _abort_network_match(reason: String) -> void:
	_cancel_kill_cam()
	if options_menu != null:
		options_menu.close_options()
	is_network_host = false
	is_network_client = false
	NetworkManager.disconnect_peer()
	Global.network_mode = false
	Global.remote_connected = false
	Global.is_spectator = false
	Global.set_local_player(1)
	Global.current_state = Global.GameState.MENU
	get_tree().paused = false
	lobby.close_lobby()
	card_draft_ui.close_draft()
	_cancel_round_countdown()
	_clear_players()
	_clear_remote_bullets()
	_clear_remote_towers()
	_clear_round_effects()
	hud.reset_for_round()
	main_menu.open_menu(reason)

# --- Match-Start ---

func _on_network_match_start(config: Dictionary) -> void:
	if not is_network_client:
		return
	_apply_network_config(config)

func _on_network_round_start(level_seed: int, map_id: String, points_to_win: int = 0, tiebreak_slots: Array = [], challenge_id: String = "") -> void:
	if not is_network_client:
		return
	if points_to_win > 0:
		Global.set_match_target(points_to_win)
	Global.set_tiebreak_slots(tiebreak_slots)
	lobby.close_lobby()
	main_menu.close_menu()
	_start_fresh_round(level_seed, map_id, challenge_id)

# --- Laufendes Spiel: Eingaben & Snapshots ---

func _process_network_client(delta: float) -> void:
	if Global.is_spectator:
		return
	if Global.current_state != Global.GameState.PLAYING:
		return
	if countdown_active:
		pending_jump = false
		pending_jump_release = false
		pending_dash = false
		pending_ability = false
		pending_block = false
		pending_reload = false
		pending_ult = false
		pending_drop = false
		return

	if local_shoot_sound_timer > 0.0:
		local_shoot_sound_timer -= delta

	# Optionsmenü offen: die Runde läuft weiter, die eigene Figur steht still.
	if GameSettings.gameplay_input_blocked:
		pending_jump = false
		pending_jump_release = false
		pending_dash = false
		pending_ability = false
		pending_block = false
		pending_reload = false
		pending_ult = false
		pending_drop = false
		net_input_timer += delta
		if net_input_timer >= INPUT_INTERVAL:
			net_input_timer = 0.0
			NetworkManager.send_input({
				"move_x": 0.0, "move_y": 0.0, "aim": Vector2.ZERO, "shoot": false, "jump": false,
				"jump_release": false, "dash": false, "ability": false, "block": false, "reload": false,
				"ult": false, "drop": false,
			})
		return

	var local := get_player(Global.local_player_index)

	if Input.is_action_just_pressed("p1_jump"):
		pending_jump = true
		SoundManager.play_sound("jump", 0.08, 0.0)
	if Input.is_action_just_released("p1_jump"):
		pending_jump_release = true
	if Input.is_action_just_pressed("p1_dash"):
		pending_dash = true
	if Input.is_action_just_pressed("p1_block"):
		pending_block = true
	if Input.is_action_just_pressed("p1_reload"):
		pending_reload = true
	if local and is_instance_valid(local) and local.has_targeted_ability():
		# Zielen läuft lokal (Vorschau), der Host bekommt nur den Zielpunkt.
		var cast_point = local.tick_ability_aim(true)
		if cast_point is Vector2:
			pending_ability = true
			pending_ability_target = cast_point
	elif Input.is_action_just_pressed("p1_ability"):
		pending_ability = true
		pending_ability_target = null
	if local and is_instance_valid(local) and local.has_targeted_ult():
		var ult_point = local.tick_ult_aim(true)
		if ult_point is Vector2:
			pending_ult = true
			pending_ult_target = ult_point
	elif Input.is_action_just_pressed("p1_ult"):
		pending_ult = true
		pending_ult_target = null
	if Input.is_action_just_pressed("p1_down"):
		pending_drop = true
	if Input.is_action_pressed("p1_shoot") and local_shoot_sound_timer <= 0.0:
		if _can_local_shoot(local):
			SoundManager.play_sound("shoot", 0.15, 0.0)
			# Mündungsblitz wie der Ton vorhersagen; die Kugelkopie aus dem
			# Snapshot löst für den eigenen Slot keinen zweiten aus.
			var shot_cam := get_viewport().get_camera_2d()
			if shot_cam:
				var shot_dir := (shot_cam.get_global_mouse_position() - local.global_position).normalized()
				local.play_muzzle_fx(local.muzzle_point_for(shot_dir), shot_dir, local.shot_color)
			var sound_interval := maxf(0.08, local.fire_rate_cooldown)
			if local.powerup_rapid_fire_timer > 0.0:
				sound_interval = minf(sound_interval, 0.09)
			local_shoot_sound_timer = sound_interval

	net_input_timer += delta
	if net_input_timer < INPUT_INTERVAL:
		return
	net_input_timer = 0.0

	# Zielrichtung aus der Maus (Weltkoordinate) für den eigenen Slot.
	var aim := Vector2.RIGHT
	if local and is_instance_valid(local):
		var cam := get_viewport().get_camera_2d()
		if cam:
			aim = (cam.get_global_mouse_position() - local.global_position).normalized()

	NetworkManager.send_input({
		"move_x": Input.get_axis("p1_left", "p1_right"),
		"move_y": Input.get_axis("p1_up", "p1_down"),
		"aim": aim,
		"shoot": Input.is_action_pressed("p1_shoot"),
		"jump": pending_jump,
		"jump_release": pending_jump_release,
		"dash": pending_dash,
		"ability": pending_ability,
		"ability_target": pending_ability_target if pending_ability else null,
		"block": pending_block,
		"reload": pending_reload,
		"ult": pending_ult,
		"ult_target": pending_ult_target if pending_ult else null,
		"drop": pending_drop,
	})
	pending_jump = false
	pending_jump_release = false
	pending_dash = false
	pending_ability = false
	pending_ability_target = null
	pending_block = false
	pending_reload = false
	pending_ult = false
	pending_ult_target = null
	pending_drop = false

# Bricht die Zielvorschau des lokalen Spielers ab. true = es lief eine.
func _cancel_ability_aim() -> bool:
	var cancelled := false
	for p in get_tree().get_nodes_in_group("player"):
		if p is Player and p.ability_aiming:
			p.cancel_ability_aim()
			cancelled = true
		if p is Player and p.ult_aiming:
			p.cancel_ult_aim()
			cancelled = true
	return cancelled

# Verhindert Schussgeräusche, während der lokale Spieler nachlädt oder kein
# Magazin mehr hat.
func _can_local_shoot(local: Player) -> bool:
	if local == null or not is_instance_valid(local):
		return false
	return local.visible and local.current_health > 0.0 \
		and local.can_control() and not local.is_melee \
		and (local.overcharge_timer > 0.0 or (local.current_ammo > 0 and not local.is_reloading))

func _on_network_input(slot: int, data: Dictionary) -> void:
	if not is_network_host or Global.current_state != Global.GameState.PLAYING:
		return
	if countdown_active:
		return
	var p := get_player(slot)
	if p and is_instance_valid(p) and p.is_remote and p.control_enabled:
		p.set_remote_input(data)

func _send_snapshot() -> void:
	if not is_network_host or not NetworkManager.has_clients():
		return
	var with_appearance := net_snapshot_count % SNAPSHOT_APPEARANCE_EVERY == 0
	net_snapshot_count += 1
	NetworkManager.send_snapshot(_build_snapshot(with_appearance))

## Zustand der Runde für Clients und für das Kill-Replay. "rt" ist die
## Rundenzeit des Hosts (KillReplay.clock), damit Clients ihre Aufnahme
## auf dieselbe Zeitachse legen.
func _build_snapshot(with_appearance: bool, replay_only: bool = false) -> Dictionary:
	var snap_list: Array = []
	for i in range(Global.MAX_PLAYERS):
		snap_list.append({})
	for p in players:
		if is_instance_valid(p):
			snap_list[p.player_index - 1] = _player_snapshot(p, with_appearance)
	var data := {
		"rt": KillReplay.clock,
		"players": snap_list,
		"bullets": _bullet_snapshots(),
		"towers": _tower_snapshots(),
		"mines": _mine_snapshots(),
		"dwalls": _druid_wall_snapshots(),
		"ents": _entity_snapshots(),
		# Höchste Lava-Oberfläche (INF = keine), fürs Kill-Replay.
		"lv": get_lava_surface_y(),
	}
	# Das Replay braucht nur Figuren, Geschosse und Fähigkeits-Objekte.
	if replay_only:
		return data
	data.merge({
		"map_objects": level_generator.get_moving_object_snapshots(),
		"statics": level_generator.get_static_object_snapshot(),
		"scores": Global.get_scores(),
		"sudden": is_sudden_death,
		"lava": lava_y_pos,
		"lava_rising": rising_lava_active,
		"scroll": level_generator.get_auto_scroll_snapshot(),
		"modifiers": modifier_manager.get_network_snapshot() if modifier_manager != null else {},
		"horde": horde_director.get_network_state() if horde_director != null and is_instance_valid(horde_director) else {},
		"challenge": challenge_director.get_network_state() if challenge_director != null and is_instance_valid(challenge_director) else {},
	})
	return data

func _player_snapshot(player: Player, with_appearance: bool = true) -> Dictionary:
	if not player or not is_instance_valid(player) or not player.visible:
		return {}
	if player.current_health <= 0.0 and not player.is_reviving() and not player.is_detonating():
		return {}
	var data := {
		"pos": player.global_position,
		"vel": player.velocity,
		"hp": player.current_health,
		"max_hp": player.max_health,
		"armor": player.armor_percent,
		"reflect": player.damage_reflect_percent,
		"poison": player.poison_ticks_left,
		"stn": snappedf(player.stun_visual_time(), 0.01),
		"vsn": snappedf(player.vine_snare_timer, 0.05),
		"shield": player.current_shield,
		"max_shield": player.max_shield,
		"vorbs": player.vampire_orbs,
		"ammo": player.current_ammo,
		"max_ammo": player.max_ammo,
		"aim": player.aim_direction,
		"ability": player.ability_timer,
		"ability_max": player.ability_max_cooldown,
		"reload": player.is_reloading,
		"reload_timer": player.reload_timer,
		"reload_time": player.reload_time,
		"dash_cd": player.dash_cooldown_timer,
		"dash_cd_max": player.dash_cooldown,
		"dash_n": player.dash_charges,
		"dash_n_max": player.dash_charges_max,
		"ult": player.ult_timer,
		"ult_max": player.ult_max_cooldown,
		"ovc": player.overcharge_timer,
		"stealth": player.stealth_timer,
		"flicker": player.stealth_flicker_timer,
		"bushrv": player.bush_reveal_timer,
		"hunt": player.hunt_timer,
		"boar": player.boar_timer,
		"storm": player.blade_storm_timer,
		"tfrz": player.time_frozen_timer,
		"tslow": player.time_slow_timer,
		"tstop": player.zeit_stop_timer,
		"blocking": player.is_blocking,
		"block_cd": player.block_cooldown_timer,
		"block_cd_max": player.block_cooldown,
		"powerup_invuln": player.powerup_invuln_timer,
		"powerup_damage": player.powerup_damage_timer,
		"powerup_damage_mult": player.powerup_damage_mult,
		"powerup_rapid": player.powerup_rapid_fire_timer,
		"melee_cd": player.melee_cooldown_timer,
		"melee_cd_max": player.melee_cooldown,
		"melee_rmult": player.melee_range_mult,
		"powerup_auto": player.powerup_auto_attack_timer,
		"powerup_multi": player.powerup_multishot_timer,
		"powerup_turbo": player.powerup_turbo_timer,
		"powerup_undying": player.powerup_undying_timer,
		"powerup_revenge": player.powerup_revenge_timer,
		"powerup_invis": player.powerup_invisible_timer,
		"revive": player.revive_timer,
		"martyr": player.martyr_timer,
		"melee_seq": player.melee_swing_seq,
		# Raketensprung und Dash: Clients zeigen Funken- und Geisterspur selbst.
		"leap": player.is_leaping,
		"dash": player.is_dashing,
		"melee_aim": player.melee_swing_dir,
	}
	if ArenaMode.active:
		data["az"] = player.arena_z
		data["ag"] = player.arena_grounded
	if with_appearance:
		var pig_colors := player.get_pig_colors()
		if pig_colors.is_empty():
			pig_colors = Global.get_pig_appearance(player.player_index)
		data["fur"] = pig_colors["fur"]
		data["eyes"] = pig_colors["eyes"]
		data["pants"] = pig_colors["pants"]
		data["wand_shape"] = str(pig_colors.get("wand_tip_shape", "orb"))
		data["tusks"] = str(pig_colors.get("tusk_shape", "small"))
		data["wand_tip"] = pig_colors.get("wand_tip_color", Color.WHITE)
		data["shot"] = pig_colors.get("shot_color", Color.WHITE)
	return data

func _bullet_snapshots() -> Array:
	var result: Array = []
	for b in get_tree().get_nodes_in_group("bullet"):
		if not is_instance_valid(b) or b.is_replica:
			continue
		result.append({
			"id": b.net_id,
			"pos": b.global_position,
			"vel": b.velocity,
			"rot": b.rotation,
			"scale": b.scale.x,
			"color": b.modulate,
			"z": b.arena_z,
		})
	return result

func _tower_snapshots() -> Array:
	var result: Array = []
	for t in get_tree().get_nodes_in_group("tower"):
		if not is_instance_valid(t) or t.is_replica:
			continue
		var owner_index := 0
		if is_instance_valid(t.owner_player):
			owner_index = t.owner_player.player_index
		result.append({
			"id": t.net_id,
			"pos": t.global_position,
			"owner": owner_index,
			"hp": t.current_health,
			"max_hp": t.max_health,
			"aim": t.aim_angle,
		})
	return result

func _on_network_snapshot(data: Dictionary) -> void:
	if not is_network_client:
		return
	if replay_player != null and replay_player.is_playing():
		return
	KillReplay.add_frame(data)
	var snap_list: Array = data.get("players", [])
	for i in range(snap_list.size()):
		_apply_player_snapshot(i + 1, snap_list[i])
	_sync_remote_bullets(data.get("bullets", []))
	_sync_remote_towers(data.get("towers", []))
	_sync_remote_mines(data.get("mines", []))
	_sync_remote_druid_walls(data.get("dwalls", []))
	_sync_remote_entities(data.get("ents", []))
	level_generator.apply_moving_object_snapshots(data.get("map_objects", []))
	var statics = data.get("statics", {})
	if statics is Dictionary:
		level_generator.apply_static_object_snapshot(statics)
	var scroll_data = data.get("scroll", {})
	if scroll_data is Dictionary:
		level_generator.apply_auto_scroll_snapshot(scroll_data)
	var mod_data = data.get("modifiers", {})
	if modifier_manager != null and mod_data is Dictionary:
		modifier_manager.apply_network_snapshot(mod_data)
	var horde_data = data.get("horde", {})
	if horde_data is Dictionary and not horde_data.is_empty() and horde_director != null and is_instance_valid(horde_director):
		horde_director.apply_network_state(horde_data)
	var challenge_data = data.get("challenge", {})
	if challenge_data is Dictionary and not challenge_data.is_empty() and challenge_director != null and is_instance_valid(challenge_director):
		challenge_director.apply_network_state(challenge_data)

	var scores = data.get("scores", [])
	if scores is Array:
		Global.set_network_scores(scores)

	var sudden := bool(data.get("sudden", false))
	if sudden != is_sudden_death:
		is_sudden_death = sudden
		hud.set_sudden_death(sudden)
	lava_y_pos = float(data.get("lava", lava_y_pos))
	rising_lava_active = bool(data.get("lava_rising", false))
	_update_lava_overlay()

func _apply_player_snapshot(index: int, data: Dictionary) -> void:
	var player := get_player(index)
	if not player or not is_instance_valid(player):
		return
	if data.is_empty():
		if bool(network_alive_slots.get(index, false)):
			SoundManager.play_sound("death", 0.08, -1.0)
		network_alive_slots[index] = false
		player.visible = false
		camera.remove_target(player)
		return
	network_alive_slots[index] = true
	if not player.visible:
		player.visible = true
		camera.add_target(player)
	player.apply_network_state(data)

func _sync_remote_bullets(list: Array) -> void:
	_sync_bullets_into(list, remote_bullets, self)

# Auch für das Kill-Replay (eigene Liste, eigener Elternknoten).
func _sync_bullets_into(list: Array, registry: Dictionary, parent: Node) -> void:
	var seen := {}
	for entry in list:
		var bullet_id := int(entry.get("id", 0))
		if bullet_id == 0:
			continue
		seen[bullet_id] = true
		var b = registry.get(bullet_id, null)
		if b == null or not is_instance_valid(b):
			b = bullet_scene.instantiate()
			b.is_replica = true
			b.net_id = bullet_id
			# Position vor add_child setzen: _ready() startet dort den Schweif,
			# sonst beginnt er beim Client im Ursprung (links oben).
			b.position = entry.get("pos", Vector2.ZERO)
			parent.add_child(b)
			registry[bullet_id] = b
			if registry == remote_bullets:
				_muzzle_fx_for_new_bullet(entry)
		b.apply_network_state(entry)

	# Verschwundene Kopien: Einschlag-Partikel lokal raten (FxImpact), außer
	# es fehlen viele auf einmal (Räumen beim Rundenende).
	var gone := registry.size() - seen.size()
	var impact_fx := gone > 0 and gone <= FxImpact.REPLICA_MASS_REMOVAL
	for bullet_id in registry.keys():
		if not seen.has(bullet_id):
			var b = registry[bullet_id]
			if is_instance_valid(b):
				if impact_fx:
					FxImpact.replica_removed(b)
				b.queue_free()
			registry.erase(bullet_id)

# Neue Kugel im Snapshot: Mündungseffekt beim Schützen. Der Snapshot nennt
# den Schützen nicht; genommen wird der nächste Eber, wenn die Kugel noch
# nah bei ihm ist, von ihm wegfliegt und etwa auf seiner Schusslinie liegt
# (frisch abgefeuert). Kugeln, die nach Paketverlust wieder auftauchen, sowie
# Splitter und Streubomben entstehen weiter weg und bleiben so außen vor.
# Den eigenen Schuss zeigt der Client schon selbst (Vorhersage wie der Ton).
const NEW_BULLET_MUZZLE_RANGE: float = 46.0
const NEW_BULLET_MUZZLE_SIDE: float = 26.0

func _muzzle_fx_for_new_bullet(entry: Dictionary) -> void:
	var pos: Vector2 = entry.get("pos", Vector2.ZERO)
	var vel: Vector2 = entry.get("vel", Vector2.ZERO)
	if vel.length_squared() < 400.0:
		return
	var dir := vel.normalized()
	# Höchstens anderthalb Snapshot-Abstände Flug seit dem Abfeuern.
	var best_d := NEW_BULLET_MUZZLE_RANGE + vel.length() * SNAPSHOT_INTERVAL * 1.5
	var best: Player = null
	for p in players:
		if not is_instance_valid(p) or not p.visible or p.current_health <= 0.0:
			continue
		var rel := pos - p.global_position
		if rel.dot(dir) < -8.0 or absf(rel.cross(dir)) > NEW_BULLET_MUZZLE_SIDE * absf(p.scale.x) / Player.BASE_CHARACTER_SCALE:
			continue
		var d := rel.length()
		if d < best_d:
			best_d = d
			best = p
	if best == null or best.is_melee or best.player_index == Global.local_player_index:
		return
	var col: Color = entry.get("color", best.shot_color)
	best.play_muzzle_fx(best.muzzle_point_for(dir), dir, col)

func _clear_remote_bullets() -> void:
	for b in remote_bullets.values():
		if is_instance_valid(b):
			b.queue_free()
	remote_bullets.clear()

func _sync_remote_towers(list: Array) -> void:
	_sync_towers_into(list, remote_towers, self)

# Auch für das Kill-Replay (eigene Liste, eigener Elternknoten).
func _sync_towers_into(list: Array, registry: Dictionary, parent: Node) -> void:
	var seen := {}
	for entry in list:
		var tower_id := int(entry.get("id", 0))
		if tower_id == 0:
			continue
		seen[tower_id] = true
		var tower = registry.get(tower_id, null)
		if tower == null or not is_instance_valid(tower):
			tower = Companion.new()
			tower.mode = Companion.Mode.TOWER
			tower.is_replica = true
			var owner_index := int(entry.get("owner", 1))
			tower.owner_player = parent.call("get_player", owner_index)
			parent.add_child(tower)
			registry[tower_id] = tower
		tower.apply_network_state(
			entry.get("pos", tower.global_position),
			float(entry.get("hp", -1.0)),
			float(entry.get("max_hp", -1.0)),
			float(entry.get("aim", 0.0))
		)

	for tower_id in registry.keys():
		if not seen.has(tower_id):
			var tower = registry[tower_id]
			if is_instance_valid(tower):
				tower.queue_free()
			registry.erase(tower_id)

# Minen (Karte Minenleger): Clients zeigen nur die Optik; ob sie für den
# lokalen Spieler sichtbar sind, entscheidet BlockMine selbst.
func _mine_snapshots() -> Array:
	var result: Array = []
	for m in get_tree().get_nodes_in_group("block_mine"):
		if not is_instance_valid(m) or m.is_replica or m.is_queued_for_deletion():
			continue
		result.append(m.get_network_state())
	return result

func _sync_remote_mines(list: Array) -> void:
	_sync_mines_into(list, remote_mines, self)

# Auch für das Kill-Replay (eigene Liste, eigener Elternknoten).
func _sync_mines_into(list: Array, registry: Dictionary, parent: Node) -> void:
	var seen := {}
	for entry in list:
		var mine_id := int(entry.get("id", 0))
		if mine_id == 0:
			continue
		seen[mine_id] = true
		var mine = registry.get(mine_id, null)
		if mine == null or not is_instance_valid(mine):
			mine = BlockMine.new()
			mine.is_replica = true
			mine.net_id = mine_id
			mine.position = entry.get("pos", Vector2.ZERO)
			parent.add_child(mine)
			registry[mine_id] = mine
		mine.apply_network_state(entry)

	for mine_id in registry.keys():
		if not seen.has(mine_id):
			var mine = registry[mine_id]
			if is_instance_valid(mine):
				mine.remove_replica()
			registry.erase(mine_id)

# Wände des Druiden: Clients bekommen Lage, Zustand und Kollision, die
# Lebensdauer und alle Berührungseffekte simuliert der Host.
func _druid_wall_snapshots() -> Array:
	var result: Array = []
	for w in get_tree().get_nodes_in_group("druid_wall"):
		if not is_instance_valid(w) or w.is_replica or w.is_queued_for_deletion():
			continue
		result.append(w.get_network_state())
	return result

func _sync_remote_druid_walls(list: Array) -> void:
	_sync_druid_walls_into(list, remote_druid_walls, self)

# Auch für das Kill-Replay (eigene Liste, eigener Elternknoten).
func _sync_druid_walls_into(list: Array, registry: Dictionary, parent: Node) -> void:
	var seen := {}
	for entry in list:
		var wall_id := int(entry.get("id", 0))
		if wall_id == 0:
			continue
		seen[wall_id] = true
		var wall = registry.get(wall_id, null)
		if wall == null or not is_instance_valid(wall):
			wall = DruidWall.new()
			wall.is_replica = true
			wall.net_id = wall_id
			wall.length = float(entry.get("len", wall.length))
			wall.thickness = float(entry.get("th", wall.thickness))
			wall.position = entry.get("pos", Vector2.ZERO)
			wall.rotation = float(entry.get("rot", 0.0))
			wall.base_z = float(entry.get("bz", 0.0))
			parent.add_child(wall)
			registry[wall_id] = wall
		wall.apply_network_state(entry)
	for wall_id in registry.keys():
		if not seen.has(wall_id):
			var wall = registry[wall_id]
			if is_instance_valid(wall):
				wall.remove_replica()
			registry.erase(wall_id)

# Fähigkeits-Objekte (Köder, Kugelblitz): der Host simuliert, Clients bauen
# sie nach ihrer Art ("k") nach. Siehe NetEntity.
func _entity_snapshots() -> Array:
	var result: Array = []
	for e in get_tree().get_nodes_in_group(NetEntity.GROUP):
		if not is_instance_valid(e) or e.is_replica or e.is_queued_for_deletion():
			continue
		result.append(e.get_network_state())
	return result

func _sync_remote_entities(list: Array) -> void:
	_sync_entities_into(list, remote_entities, self)

# Auch für das Kill-Replay (eigene Liste, eigener Elternknoten).
func _sync_entities_into(list: Array, registry: Dictionary, parent: Node) -> void:
	var seen := {}
	for entry in list:
		var ent_id := int(entry.get("id", 0))
		if ent_id == 0:
			continue
		seen[ent_id] = true
		var ent = registry.get(ent_id, null)
		if ent == null or not is_instance_valid(ent):
			ent = NetEntity.create_replica(str(entry.get("k", "")))
			if ent == null:
				continue
			ent.is_replica = true
			ent.net_id = ent_id
			if "owner_index" in ent:
				ent.owner_index = int(entry.get("o", 0))
			ent.position = entry.get("pos", Vector2.ZERO)
			parent.add_child(ent)
			registry[ent_id] = ent
		ent.apply_network_state(entry)
	for ent_id in registry.keys():
		if not seen.has(ent_id):
			var ent = registry[ent_id]
			if is_instance_valid(ent):
				ent.remove_replica()
			registry.erase(ent_id)

func _clear_remote_towers() -> void:
	for t in remote_towers.values():
		if is_instance_valid(t):
			t.queue_free()
	remote_towers.clear()

# Entfernt alle Effekte der vorherigen Runde: Projektile, Türme, Flächeneffekte
# und die kurzen visuellen Effekte (Explosionen, Blitze, Schockwellen usw.).
# Drones hängen an den Spielern und werden mit diesen neu erzeugt.
func _clear_round_effects() -> void:
	for bullet in get_tree().get_nodes_in_group("bullet"):
		if is_instance_valid(bullet):
			bullet.queue_free()
	for tower in get_tree().get_nodes_in_group("tower"):
		if is_instance_valid(tower):
			tower.queue_free()
	for zone in get_tree().get_nodes_in_group("effect_zone"):
		if is_instance_valid(zone):
			zone.queue_free()
	for effect in get_tree().get_nodes_in_group("round_effect"):
		if is_instance_valid(effect):
			effect.queue_free()
	remote_bullets.clear()
	remote_towers.clear()
	remote_mines.clear()
	remote_druid_walls.clear()
	remote_entities.clear()
	if modifier_manager != null:
		modifier_manager.clear_round()

func _on_network_zone_spawn(data: Dictionary) -> void:
	if not is_network_client:
		return
	KillReplay.record_event("zone", data)
	var owner_index := int(data.get("owner_index", 1))
	var owner := get_player(owner_index)
	if owner and is_instance_valid(owner):
		owner.spawn_network_zone(data)

func _on_network_zone_refresh(data: Dictionary) -> void:
	if not is_network_client:
		return
	KillReplay.record_event("zone_refresh", data)
	EffectZone.apply_refresh(get_tree().get_nodes_in_group("effect_zone"), data)

func _on_network_zone_end(kind: int, pos: Vector2) -> void:
	if not is_network_client:
		return
	KillReplay.record_event("zone_end", {"kind": kind, "pos": pos})
	var best: EffectZone = null
	var best_d := 24.0
	for node in get_tree().get_nodes_in_group("effect_zone"):
		var z := node as EffectZone
		if z == null or not z.is_replica or int(z.kind) != kind or z.is_queued_for_deletion():
			continue
		var d := z.global_position.distance_to(pos)
		if d < best_d:
			best_d = d
			best = z
	if best != null:
		best.queue_free()

# Optik und Ton von Fähigkeiten und Explosionen, die der Host abgespielt hat.
func _on_network_fx(fx: String, args: Dictionary) -> void:
	if not is_network_client:
		return
	KillReplay.record_event("fx", {"fx": fx, "args": args})
	# Eigene Schüsse und Sprünge spielt der Client schon selbst ab.
	if int(args.get("x", 0)) == Global.local_player_index:
		return
	if args.has("o") and int(args["o"]) != Global.local_player_index:
		return
	NetFx.play(self, fx, args)

func _update_lava_overlay() -> void:
	var surface := get_lava_surface_y()
	lava_anim.visible = surface < INF
	if lava_anim.visible:
		lava_anim.set_surface_y(surface)

# --- Draft / Match-Ende ---

func _on_network_draft_start(drafter: int, card_ids: Array, picks_total: int, bonus_source: String) -> void:
	if not is_network_client:
		return
	_cancel_kill_cam()
	# Pre-Draft: Die Lobby ist beim Client noch offen.
	if lobby.visible:
		lobby.close_lobby()
	if main_menu.visible:
		main_menu.close_menu()
	card_draft_ui.start_network_draft(drafter, card_ids, picks_total, bonus_source)

func _on_network_draft_pick(card_id: String) -> void:
	if not is_network_client or not card_draft_ui.visible:
		return
	card_draft_ui.apply_network_pick(card_id)

func _on_network_draft_reoffer(card_ids: Array) -> void:
	if not is_network_client or not card_draft_ui.visible:
		return
	card_draft_ui.apply_network_reoffer(card_ids)

func _on_network_draft_gamble_flip(revealed: int) -> void:
	if not is_network_client or not card_draft_ui.visible:
		return
	card_draft_ui.apply_network_gamble_flip(revealed)

# Gamble: Nur der Slot am Zug darf die nächste Karte umdrehen.
func _on_network_draft_gamble_flip_requested(slot: int, revealed: int) -> void:
	if not is_network_host or not card_draft_ui.visible:
		return
	if card_draft_ui.current_drafter != slot:
		return
	card_draft_ui.apply_network_gamble_request(revealed)

func _on_network_draft_pick_requested(slot: int, card_id: String) -> void:
	if not is_network_host or not card_draft_ui.visible:
		return
	# Random pick wird ausschließlich vom Host gezogen; Client-Wahlen werden ignoriert.
	if Global.random_pick_enabled:
		return
	# Nur der Slot, der gerade am Zug ist, darf wählen.
	if card_draft_ui.current_drafter != slot:
		return
	card_draft_ui.apply_network_pick(card_id)

func _on_network_match_over(winner_index: int, scores: Array, stats: Array, reason: String = "", honors: Array = [], damage_detail: Array = []) -> void:
	if not is_network_client:
		return
	_cancel_kill_cam()
	KillReplay.archive_round(KillLog.round_index, KillLog.entries, _round_info)
	card_draft_ui.close_draft()
	Global.set_network_scores(scores)
	MatchHonors.set_received(honors)
	Global.set_network_match_over(winner_index, stats, reason, damage_detail)
	call_deferred("_save_match_history", winner_index)

func _clear_players() -> void:
	for p in players:
		if is_instance_valid(p):
			p.queue_free()
	players.clear()
	camera.targets.clear()
	camera.cancel_round_intro()

# --- "Nochmal" / Zurück ins Menü ohne Szenenwechsel ---

func _on_hud_continue_requested() -> void:
	# Nur der Host entscheidet über die Verlängerung. Im lokalen Spiel ist der
	# lokale Spieler automatisch Host.
	if Global.network_mode and not is_network_host:
		return
	if Global.current_state != Global.GameState.GAME_OVER:
		return
	# Ziel um rund 30 % erhöhen. Punkte, Decks und Match-Statistik bleiben
	# erhalten; die nächste Runde startet direkt ohne neuen Draft.
	Global.clear_tiebreak()
	Global.match_end_reason = ""
	Global.advance_match_target(0.30)
	_start_fresh_round()

func _on_hud_restart_requested() -> void:
	if Global.network_mode or NetworkManager.is_network_active():
		_abort_network_match("")
		return
	# In-Place-Neustart: kein reload_current_scene(), sondern sauberes Aufräumen.
	bot_test_token += 1
	_end_test_room()
	Global.reset_match()
	Global.current_state = Global.GameState.MENU
	_clear_running_round()
	_apply_game_speed()
	_leave_arena()
	main_menu.open_menu()

## ESC → ZURÜCK ZUM EDITOR während einer Editor-Testrunde: Runde abbauen,
## ohne Win-Screen und Hauptmenü, und den Editor mit der Karte wieder öffnen.
func _return_to_editor() -> void:
	var side := SideLevels.test_map_id != ""
	bot_test_token += 1
	_end_test_room()
	Global.reset_match()
	Global.current_state = Global.GameState.MENU
	_clear_running_round()
	_apply_game_speed()
	_leave_arena()
	# Wie beim normalen Weg liegt das Hauptmenü unter dem Editor.
	main_menu.open_menu()
	if side:
		_last_editor = "side"
		side_editor.open_editor()
	else:
		_last_editor = "arena"
		map_editor.open_editor()

# Räumt eine laufende Runde vollständig ab (Zeitlupe, Overlays, Countdown,
# Draft, Spieler, Effekte). Genutzt von "Zurück ins Menü" und F9-Neustart.
func _clear_running_round() -> void:
	_cancel_kill_cam()
	_teardown_horde()
	get_tree().paused = false
	if options_menu != null:
		options_menu.close_options()
	lobby.close_lobby()
	card_draft_ui.close_draft()
	_cancel_round_countdown()
	_clear_players()
	_clear_remote_bullets()
	_clear_remote_towers()
	_clear_round_effects()
	hud.reset_for_round()


# ============================================================
# Horden-Modus
# ============================================================

## Neue Horden-Runde: Director (Host simuliert, Client spiegelt) und HUD.
## Läuft nach dem Spawnen der Spieler; gestartet wird nach dem Countdown.
func _setup_horde(level_seed: int) -> void:
	_teardown_horde()
	if not Global.is_horde_mode() or not ArenaMode.active:
		return
	horde_director = HordeDirector.new()
	horde_director.name = "HordeDirector"
	horde_director.is_replica = is_network_client
	horde_director.main_node = self
	horde_director.player_count = maxi(1, players.size())
	add_child(horde_director)
	horde_director.levelup_ready.connect(_horde_start_levelup)
	horde_director.run_over.connect(_on_horde_run_over)
	horde_hud = HordeHud.new()
	horde_hud.name = "HordeHud"
	add_child(horde_hud)
	horde_hud.bind(horde_director)
	horde_hud.again_requested.connect(_on_horde_again)
	horde_hud.menu_requested.connect(_on_hud_restart_requested)
	horde_director.notice.emit("Überlebt die Jagd! Bosse alle 3 Minuten.", Color(0.75, 1.0, 0.8))

func _teardown_horde() -> void:
	if horde_director != null and is_instance_valid(horde_director):
		horde_director.queue_free()
	horde_director = null
	if horde_hud != null and is_instance_valid(horde_hud):
		horde_hud.queue_free()
	horde_hud = null
	for e in get_tree().get_nodes_in_group(HordeEnemy.GROUP):
		e.queue_free()

## Stufenaufstieg: Jeder Eber (auch gefallene) wählt eine Karte. Das Spiel
## pausiert dafür (CardDraftUI), online über den normalen Netzwerk-Draft.
## Jagd vorbei: offene Kartenwahl schließen, damit der Endbildschirm frei ist.
func _on_horde_run_over(_victory: bool) -> void:
	if card_draft_ui.visible:
		card_draft_ui.close_draft()

func _horde_start_levelup() -> void:
	if horde_director == null or is_network_client:
		return
	var slots: Array[int] = []
	var sources: Array[String] = []
	var source := CardDraftUI.HORDE_BONUS_SOURCE if horde_director.pending_bonus > 0 else CardDraftUI.HORDE_SOURCE
	for i in Global.get_active_player_indices():
		slots.append(i)
		sources.append(source)
	SoundManager.play_sound("reload_done", 0.0, 0.0)
	card_draft_ui.start_draft_sequence(slots, sources)

## Nach der Kartenwahl: Karten auf die lebenden Eber anwenden (Leben-Anteil
## bleibt), dann geht die Jagd weiter.
func _horde_after_levelup() -> void:
	for p in players:
		if is_instance_valid(p) and not p.is_dead:
			_horde_reapply_cards(p)
	if is_network_client:
		return
	horde_director.on_levelup_finished()

func _horde_reapply_cards(p: Player) -> void:
	var ratio := clampf(p.current_health / maxf(1.0, p.max_health), 0.05, 1.0)
	var cam_target := camera.targets.has(p)
	var shield_ratio := clampf(p.current_shield / maxf(1.0, p.max_shield), 0.0, 1.0) if p.max_shield > 0.0 else 1.0
	p.apply_stats()
	# Level-Modifier des Gebiets wieder drauf (apply_stats setzt alles zurück).
	if modifier_manager != null:
		modifier_manager.apply_player_modifiers(p)
	p.current_shield = p.max_shield * shield_ratio
	p.current_health = p.max_health * ratio
	p.emit_signal("health_changed", p.current_health, p.max_health, p.current_shield, p.max_shield)
	if ArenaMode.active and not p.is_replica:
		ArenaMotion.update_masks(p)
	if cam_target and not camera.targets.has(p):
		camera.add_target(p)

## Client: Der Host hat die Kartenwahl beendet (Netzwerk-Draft).
func _on_network_draft_finished() -> void:
	if not is_network_client:
		return
	if horde_director != null and is_instance_valid(horde_director):
		card_draft_ui.close_draft()
		for p in players:
			if is_instance_valid(p):
				_horde_reapply_cards(p)

## Wiederbelebung: neuer Eber im Slot an der Stelle eines Teamkollegen.
func horde_respawn_player(slot: int, pos: Vector2) -> void:
	if is_network_client:
		return
	var old := get_player(slot)
	if old != null and is_instance_valid(old):
		players.erase(old)
		old.queue_free()
	var p: Player = player_scene.instantiate()
	p.player_index = slot
	p.team_id = Global.get_team_for_slot(slot)
	p.is_bot = Global.is_bot_slot(slot)
	p.is_replica = false
	p.is_remote = is_network_host and Global.is_human_slot(slot) and slot != 1
	p.position = pos
	add_child(p)
	# Seitenansicht (Challenges): Füße nicht im Einweg-Steg.
	if not ArenaMode.active:
		p.position.y -= p.spawn_lift()
	p.died.connect(_on_player_died)
	players.append(p)
	p.opponent = _nearest_other(p)
	if modifier_manager != null:
		modifier_manager.apply_player_modifiers(p)
	p.control_enabled = true
	p.play_spawn_intro()
	_update_bot_controllers()
	camera.targets.clear()
	for q in players:
		if is_instance_valid(q):
			camera.add_target(q)
	_configure_camera_world()
	hud.setup_players(players)
	hud.update_all()

# ============================================================
# Challenge-Runden (ChallengeDefs / ChallengeDirector)
# ============================================================

## Karte der Runde. Challenges mit fester Karte nehmen diese; sonst die
## normale Karte, bei Hügel und Münzjagd aber keine Scroll- oder Lavaturm-Karte.
func _resolve_round_map(level_seed: int, challenge: String) -> String:
	if not challenge.is_empty():
		var fixed := ChallengeDefs.pick_map(challenge, level_seed)
		if not fixed.is_empty():
			return fixed
	var map_id := Global.resolve_map_id(level_seed)
	if challenge.is_empty():
		return map_id
	var tries := 0
	while not ChallengeDefs.map_suitable(challenge, map_id) and tries < 12:
		tries += 1
		map_id = Global.resolve_map_id(level_seed + tries * 7919)
	if not ChallengeDefs.map_suitable(challenge, map_id):
		map_id = "arena_hof" if ArenaMaps.is_arena_map(map_id) else "grasarena"
	return map_id

func _setup_challenge(challenge: String, level_seed: int) -> void:
	challenge_director = null
	if challenge.is_empty() or not ChallengeDefs.DEFS.has(challenge):
		return
	var d := ChallengeDirector.new()
	d.name = "ChallengeDirector"
	add_child(d)
	d.setup(self, level_generator, challenge, level_seed, is_network_client)
	challenge_director = d

func _challenge_running() -> bool:
	return challenge_director != null and is_instance_valid(challenge_director) and not challenge_director.finished

## Der ChallengeDirector (Host) meldet den Sieger: normale Rundenwertung.
func challenge_finished(winner: int) -> void:
	if is_network_client or winner <= 0:
		return
	if Global.current_state != Global.GameState.PLAYING or kill_cam_active:
		return
	_finish_round(winner, true)

## Level-Modifier für ein Horden-Gebiet: Lobby-Auswahl und -Rate, aber nur
## die Modifier aus HordeDefs.MODIFIERS. Host und Clients würfeln gleich.
func _roll_horde_modifiers(seed_value: int) -> Array[String]:
	var ids: Array[String] = []
	for m in Global.get_enabled_level_modifiers():
		if HordeDefs.MODIFIERS.has(str(m)):
			ids.append(str(m))
	if ids.is_empty() or modifier_manager == null:
		return ids
	return modifier_manager._roll_with_config(seed_value, Global.level_modifier_rate_percent, ids)

## Host: Nach einem Boss geht es in ein neues Gebiet. Clients folgen über
## den Horden-Snapshot (horde_apply_map).
func horde_change_map(map_id: String, seed_value: int) -> void:
	if is_network_client:
		return
	_horde_build_stage(map_id, seed_value)
	if horde_director != null and is_instance_valid(horde_director):
		horde_director.on_map_changed()

func horde_apply_map(map_id: String, seed_value: int) -> void:
	if not is_network_client:
		return
	_horde_build_stage(map_id, seed_value)

func _horde_build_stage(map_id: String, seed_value: int) -> void:
	SceneFader.fade_from_black(0.7)
	match_map_id = map_id
	for group in ["bullet", "tower", "effect_zone", "powerup_pickup"]:
		for node in get_tree().get_nodes_in_group(group):
			if is_instance_valid(node):
				node.queue_free()
	_clear_remote_bullets()
	_clear_remote_towers()
	var mods := _roll_horde_modifiers(seed_value)
	level_generator.generate_level(seed_value, map_id, mods)
	_update_arena_view()
	if modifier_manager != null:
		modifier_manager.is_replica = is_network_client
		modifier_manager.start_round_modifiers(mods, self, level_generator)
	var total := players.size()
	var idx := 0
	for p in players:
		if not is_instance_valid(p):
			continue
		idx += 1
		p.global_position = level_generator.get_spawn_position(idx, total)
		p.global_position.y -= p.spawn_lift()
		p.velocity = Vector2.ZERO
		p.arena_z = 0.0
		p.arena_vz = 0.0
		if not p.is_dead:
			_horde_reapply_cards(p)
	_configure_camera_world()
	if hud != null:
		hud.update_all()

## Endbildschirm → NOCHMAL JAGEN: frische Runde mit denselben Einstellungen.
func _on_horde_again() -> void:
	if Global.network_mode and not is_network_host:
		return
	if is_network_host and NetworkManager.has_clients():
		NetworkManager.send_start_match(_build_network_config())
	Global.reset_match()
	_start_fresh_round()
