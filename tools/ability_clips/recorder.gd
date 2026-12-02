extends Node

## Nimmt einen kurzen Clip einer Heldenfähigkeit auf (für die Lobby-Vorschau).
## Läuft mit dem Movie Maker von Godot, damit jeder Frame exakt 1/30 s ist:
##   godot --path . --write-movie /tmp/clip/f.png --fixed-fps 30 \
##     --resolution 1280x720 res://tools/ability_clips/recorder.tscn -- hero=ignis kind=ult
## kind = ability | dash | ult. Ausgabe: Zeile "CLIP_RANGE <start> <end>" mit den
## Frame-Nummern, die tools/ability_clips/build_clips.py zum Video schneidet.

const MAP_ID := "side_custom_ability_clip"
const FOE_HERO := "bastion"
const FOE_DISTANCE := 230.0
const PRE_SECONDS := 0.5
const CLIP_SECONDS := 3.0
const CAM_ZOOM := 3.3
const CAM_ZOOM_ULT := 2.6

var hero_id := "ignis"
var kind := "ability"
var keep_hud := false
var main: Node = null
var caster: Player = null
var foe: Player = null
var cam: Camera2D = null
var _frame := 0
var _start_frame := -1
var _end_frame := -1
var _focus := Vector2.ZERO
var _walk := 0
var _attack_cd := 0.0
# Fähigkeiten, die erst mit Bewegung/Angriffen danach gut aussehen.
const FOLLOW_UP: Array[String] = ["druid_ult", "phantom_ult", "volt_ult", "klinge_ult",
	"vampire_melee_dash", "zeitschlaeger_ult", "phantom_ability"]
const FOE_DISTANCE_OVERRIDE: Dictionary = {
	"nova_ability": 120.0, "vampire_melee_ability": 110.0, "klinge_ult": 150.0,
	"bastion_ult": 160.0, "zeitschlaeger_ability": 170.0, "spore_ult": 150.0, "zeitschlaeger_dash": 330.0,
}

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2 and kv[0] == "hero":
			hero_id = kv[1]
		elif kv.size() == 2 and kv[0] == "kind":
			kind = kv[1]
		elif kv.size() == 2 and kv[0] == "hud":
			keep_hud = kv[1] == "1"
	CardStats.set_persistence_enabled(false)
	CardStats.auto_evaluation_enabled = false
	Global.lobby_autosave_enabled = false
	_register_level()
	Global.set_player_hero(1, hero_id)
	Global.set_player_hero(2, FOE_HERO if hero_id != FOE_HERO else "ignis")
	main = load("res://scenes/main.tscn").instantiate()
	main.kill_cam_enabled = false
	add_child(main)
	var room := TestRoom.new()
	room.name = "TestRoom"
	room.dummy_mode = TestRoom.DUMMY_AIM
	main.test_room = room
	main.add_child(room)
	main._prepare_editor_test()
	room.begin(main)
	room.map_id = MAP_ID
	Global.set_game_mode(Global.GAME_MODE_SIDE)
	main.main_menu.close_menu()
	main._leave_arena()
	main._start_fresh_round(4242, MAP_ID)
	room.visible = false
	_run()

func _register_level() -> void:
	SideLevels._ensure()
	SideLevels.custom[MAP_ID] = {
		"id": MAP_ID, "name": "Clip", "based_on": "grasarena", "extras": false,
		"layout": {"mirror": false, "platforms": [], "pipes": []},
	}
	var p: Dictionary = SideLevels.profile(MAP_ID).duplicate()
	for k in ["vines", "seesaws", "chains", "barrels", "tnt_barrels", "crate_stacks", "powerups",
			"destructibles", "random_platforms", "ice_patches"]:
		if p.has(k):
			p[k] = 0 if not (p[k] is bool) else false
	SideLevels._profile_cache[MAP_ID] = p

## Fässer, Kisten, Powerups usw. lenken im Clip nur ab.
func _clear_props(n: Node) -> void:
	for c in n.get_children():
		if c is Barrel or c is PhysicsCrate or c is Powerup or c is MysteryBlock or c is Seesaw:
			c.queue_free()
		else:
			_clear_props(c)

func _process(_delta: float) -> void:
	_frame += 1
	if cam != null and is_instance_valid(cam):
		var want := _focus
		if caster != null and is_instance_valid(caster) and _start_frame >= 0:
			want = _focus.lerp(caster.global_position + Vector2(0, -50), 0.45)
		cam.global_position = cam.global_position.lerp(want, 0.1)
	if _end_frame > 0 and _frame >= _end_frame:
		print("CLIP_RANGE %d %d" % [_start_frame, _end_frame])
		get_tree().quit(0)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _run() -> void:
	await _wait(0.6)
	caster = main.get_player(1)
	foe = main.get_player(2)
	if caster == null or foe == null:
		printerr("CLIP_ERROR no players")
		get_tree().quit(1)
		return
	for p in [caster, foe]:
		p.is_bot = true
		for n in ["AIController", "TestDummyController"]:
			var c = p.get_node_or_null(n)
			if c != null:
				p.remove_child(c)
				c.queue_free()
		p.max_health = 100000.0
		p.current_health = 100000.0
		p.velocity = Vector2.ZERO
	main.hud.visible = keep_hud
	_clear_props(main)
	await _wait(0.1)
	var floor_y: float = caster.global_position.y
	var mid_x: float = main.level_generator.get_map_pixel_size().x * 0.5
	var dist: float = float(FOE_DISTANCE_OVERRIDE.get(_clip_id(), FOE_DISTANCE))
	caster.global_position = Vector2(mid_x - dist * 0.5, floor_y)
	foe.global_position = Vector2(mid_x + dist * 0.5, floor_y)
	caster.aim_direction = Vector2.RIGHT
	foe.aim_direction = Vector2.LEFT
	await _wait(0.6)
	_focus = (caster.global_position + foe.global_position) * 0.5 + Vector2(0, -50)
	cam = main.camera
	cam.set_process(false)
	cam.set_physics_process(false)
	cam.offset = Vector2.ZERO
	var z: float = CAM_ZOOM_ULT if kind == "ult" else CAM_ZOOM
	cam.zoom = Vector2(z, z)
	cam.global_position = _focus
	cam.position_smoothing_enabled = false
	cam.reset_smoothing()
	await _wait(0.3)
	_start_frame = _frame
	await _setup_special()
	await _wait(PRE_SECONDS)
	_cast()
	_end_frame = _frame + int((CLIP_SECONDS - PRE_SECONDS) * 30.0)
	if kind == "ult":
		_end_frame += 15

func _clip_id() -> String:
	return "%s_%s" % [hero_id, kind]

## Vorbereitung, damit die Fähigkeit überhaupt etwas zeigt (Schild,
## Blutkugeln, Anlauf ...).
func _setup_special() -> void:
	match _clip_id():
		"vampire_melee_ability":
			caster.max_shield = maxf(caster.max_shield, 60.0)
			caster.current_shield = 60.0
		"vampire_melee_ult":
			# Hinter dem Gegner, damit die Kugeln auf dem Rückweg durch ihn fliegen.
			for off in [Vector2(70, -10), Vector2(110, -30), Vector2(150, -8), Vector2(95, -50)]:
				foe.spawn_blood_orb(foe.global_position + off)
		"vampire_ability":
			caster.vampire_orbs = Player.VAMPIRE_ORBIT_MAX
		"zeitschlaeger_dash":
			# Rückspul braucht eine Strecke, die er zurückspulen kann.
			_walk = 1
			await _wait(1.5)
			_walk = 0
	await get_tree().process_frame

func _physics_process(_delta: float) -> void:
	if caster == null or not is_instance_valid(caster) or foe == null or not is_instance_valid(foe):
		return
	if _walk == 1:
		caster.velocity.x = caster.move_speed * 0.45
	elif _walk == 2:
		var dx: float = foe.global_position.x - caster.global_position.x
		caster.aim_direction = (foe.global_position - caster.global_position).normalized()
		if absf(dx) > 34.0:
			caster.velocity.x = signf(dx) * caster.move_speed
		else:
			caster.velocity.x = 0.0
		if absf(dx) < 120.0 or not caster.is_melee:
			_attack_cd -= _delta
			if _attack_cd <= 0.0:
				_attack_cd = 0.3
				caster.attack()

func _cast() -> void:
	var target: Vector2 = foe.global_position
	caster.aim_direction = (target - caster.global_position).normalized()
	match kind:
		"ability":
			caster.ability_timer = 0.0
			caster.use_ability(target)
		"dash":
			caster.dash_charges = maxi(1, caster.dash_charges_max)
			caster.dash_cooldown_timer = 0.0
			caster.velocity = Vector2(200.0, 0.0)
			caster.dash()
		"ult":
			caster.ult_timer = 0.0
			caster.use_ultimate(target)
	if FOLLOW_UP.has(_clip_id()):
		await _wait(0.25)
		_walk = 2
