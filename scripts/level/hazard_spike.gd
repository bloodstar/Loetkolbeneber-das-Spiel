class_name HazardSpike
extends Area2D

func _ready() -> void:
	add_to_group("hazard_spike")
	if PixelProps.enabled():
		_build_props_visual()
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if body is CharacterBody2D and body.has_method("take_damage"):
		Player.damage_with_cause(body, 25.0, Vector2(0, -350.0), "spikes")
		NetFx.emit(get_parent(), "sound", {"snd": ["hit", 0.2, 0.0]})

## Level-Grafik "pixel"/"voxel": eigene Stahlspitzen statt Kenney-Kachel,
## dazu Tiefe für jede Spitze (der Knoten ist zweifach skaliert).
func _build_props_visual() -> void:
	var sp := get_node_or_null("Sprite2D") as Sprite2D
	if sp == null:
		return
	var tex := PixelProps.spikes()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var s := 18.0 / float(tex.get_width())
	sp.scale = Vector2(s, s)
	var h := float(tex.get_height()) * s
	sp.position = Vector2(0, -h * 0.5)
	var steel := Color("8a929e")
	var top := Color("d5dbe2")
	# Leiste und vier Spitzen (je 4,5 breit lokal, Leiste 1,5 hoch).
	LevelDepth.attach_mid(self, PackedVector2Array([Vector2(-9, -1.5), Vector2(9, -1.5), Vector2(9, 0), Vector2(-9, 0)]), Color("3d3a3a"), Color("55504c"))
	for i in range(4):
		var cx := -6.75 + 4.5 * i
		LevelDepth.attach_mid(self, PackedVector2Array([Vector2(cx - 2.25, -1.5), Vector2(cx, -h * 0.9), Vector2(cx + 2.25, -1.5)]), steel, top, LevelDepth.OBJECT_FRONT + 0.06, LevelDepth.OBJECT_FRONT + 0.22)
	LevelDepth.to_object_plane(self)
