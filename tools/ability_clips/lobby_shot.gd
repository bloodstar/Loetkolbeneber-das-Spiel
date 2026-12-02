extends Node

## Screenshot der Heldenauswahl mit eingeblendetem Fähigkeits-Clip (Test).
##   godot --path . res://tools/ability_clips/lobby_shot.tscn -- hero=ignis kind=ult out=/tmp/x.png

func _ready() -> void:
	var hero_id := "ignis"
	var kind := "ult"
	var out := "/tmp/lobby_clip.png"
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			match kv[0]:
				"hero": hero_id = kv[1]
				"kind": kind = kv[1]
				"out": out = kv[1]
	Global.lobby_autosave_enabled = false
	Global.set_player_hero(1, hero_id)
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	main.main_menu.close_menu()
	main.lobby.open_lobby()
	await get_tree().create_timer(0.8).timeout
	var lobby = main.lobby
	if kind != "none":
		var hero: HeroData = Global.get_hero(hero_id)
		lobby._show_showcase_clip(hero, kind, "TEST: %s" % kind, hero.color_tint)
	await get_tree().create_timer(1.2).timeout
	get_viewport().get_texture().get_image().save_png(out)
	print("SHOT ", out)
	get_tree().quit()
