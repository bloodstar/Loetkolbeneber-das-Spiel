extends Node2D
## Prüft das Aufheben von Kugeln (Bullet._resolve_projectile_clashes):
## frontal gleich stark -> beide weg, gleicher Schütze -> beide bleiben,
## sehr schnell stark gegen schwach -> schwache weg, starke schrumpft.
## Aufruf: godot --headless --path . res://tools/bullet_clash_test.tscn
func _ready() -> void:
	var scene: PackedScene = load(Bullet.BULLET_SCENE_PATH)
	var s1 := StaticBody2D.new(); add_child(s1)
	var s2 := StaticBody2D.new(); add_child(s2)
	var mk := func(shooter, pos: Vector2, vel: Vector2, dmg: float) -> Bullet:
		var b: Bullet = scene.instantiate()
		b.shooter = shooter
		b.damage = dmg
		b.velocity = vel
		b.projectile_gravity_mult = 0.0
		add_child(b)
		b.global_position = pos
		return b
	var a1: Bullet = mk.call(s1, Vector2(1000, 3000), Vector2(900, 0), 10.0)
	var a2: Bullet = mk.call(s2, Vector2(1200, 3000), Vector2(-900, 0), 10.0)
	var b1: Bullet = mk.call(s1, Vector2(1000, 3400), Vector2(900, 0), 10.0)
	var b2: Bullet = mk.call(s1, Vector2(1200, 3400), Vector2(-900, 0), 10.0)
	var c1: Bullet = mk.call(s1, Vector2(1000, 3800), Vector2(4000, 0), 30.0)
	var c2: Bullet = mk.call(s2, Vector2(1100, 3800), Vector2(-4000, 0), 5.0)
	for i in 150:
		mk.call(s1 if i % 2 == 0 else s2, Vector2(200 + i * 40, 600 + (i % 7) * 90), Vector2(0, 0.001), 5.0)
	for i in 12:
		await get_tree().physics_frame
	print("CLASH A both gone: ", not is_instance_valid(a1) and not is_instance_valid(a2))
	print("CLASH B both alive: ", is_instance_valid(b1) and is_instance_valid(b2))
	print("CLASH C weak gone, strong alive+shrunk: ", not is_instance_valid(c2), " ", is_instance_valid(c1) and c1.damage < 30.0)
	print("CLASH idle alive: ", get_tree().get_nodes_in_group("bullet").size())
	get_tree().quit()
