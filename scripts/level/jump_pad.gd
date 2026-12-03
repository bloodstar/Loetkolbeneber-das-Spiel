class_name JumpPad
extends Area2D

@export var launch_force: float = -750.0

@onready var sprite: Sprite2D = $Sprite2D
var is_bouncing: bool = false
var _base_scale := Vector2.ONE

func _ready() -> void:
	add_to_group("net_fx_static")
	if PixelProps.enabled():
		_build_props_visual()
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if body is CharacterBody2D and body.has_method("apply_jump_pad_boost"):
		body.apply_jump_pad_boost(launch_force)
		_trigger_animation()
		NetFx.send("static", NetFx.static_args(self, "bounce"))

# Client: Der Host meldet einen Sprung über das Feld.
func play_network_fx(_method: String) -> void:
	_trigger_animation()

func _trigger_animation() -> void:
	if is_bouncing:
		return
	is_bouncing = true
	SoundManager.play_sound("spring", 0.2, -2.0)
	var tween = create_tween()
	tween.tween_property(sprite, "scale", _base_scale * Vector2(1.4, 0.6), 0.08)
	tween.tween_property(sprite, "scale", _base_scale * Vector2(0.8, 1.3), 0.12)
	tween.tween_property(sprite, "scale", _base_scale, 0.1)
	tween.tween_callback(func(): is_bouncing = false)

## Level-Grafik "pixel"/"voxel": eigene Feder statt Kenney-Kachel. Der
## Drehpunkt liegt am Sockel, damit sie beim Federn unten stehen bleibt;
## die Tiefe hängt am Sprite und federt mit.
func _build_props_visual() -> void:
	var tex := PixelProps.spring()
	sprite.texture = tex
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.centered = false
	var s := 18.0 / float(tex.get_width())
	_base_scale = Vector2(s, s)
	sprite.scale = _base_scale
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	sprite.offset = Vector2(-tw * 0.5, -th)
	sprite.position = Vector2.ZERO
	var plate := th * 0.25
	LevelDepth.attach_mid(sprite, PackedVector2Array([Vector2(-tw * 0.5, -th), Vector2(tw * 0.5, -th), Vector2(tw * 0.5, -th + plate), Vector2(-tw * 0.5, -th + plate)]), Color("c9352b"), Color("ef6a4f"))
	LevelDepth.attach_mid(sprite, PackedVector2Array([Vector2(-tw * 0.34, -th + plate), Vector2(tw * 0.34, -th + plate), Vector2(tw * 0.34, -th * 0.25), Vector2(-tw * 0.34, -th * 0.25)]), Color("8a929e"), Color("b9c1cb"))
	LevelDepth.attach_mid(sprite, PackedVector2Array([Vector2(-tw * 0.42, -th * 0.25), Vector2(tw * 0.42, -th * 0.25), Vector2(tw * 0.42, 0), Vector2(-tw * 0.42, 0)]), Color("3f4650"), Color("59606b"))
	LevelDepth.to_object_plane(self)
