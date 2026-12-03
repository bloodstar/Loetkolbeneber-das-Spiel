class_name SpecialTile
extends StaticBody2D

# Zerstörbare Tiles und Ranken.
# - DESTRUCTIBLE: bricht nach mehreren Treffern dauerhaft.
# - STRONG_VINE: stabile Rankenplattform, bricht nur durch Beschuss und wächst nach.
# - WEAK_VINE: bricht beim Darübergehen und wächst nach kurzer Zeit nach.

signal broken(tile_id: int)
signal regrown(tile_id: int)

enum Kind { DESTRUCTIBLE, STRONG_VINE, WEAK_VINE }

# Ranken-Effekte bewusst leiser als Waffen und Treffer.
const VINE_EFFECT_VOLUME_DB: float = -6.0

@export var tile_id: int = 0
@export var kind: int = Kind.DESTRUCTIBLE
@export var tile_texture: Texture2D
@export var destructible_health: int = 3
@export var regrow_time: float = 0.0

var health: int = 3
var is_broken: bool = false

## Fels: zerstörbare Kachel mit Felsoptik, die in Gruppen (Wände, Brocken)
## gebaut wird. Freie Brocken ohne Halt fallen (LevelGenerator._run_collapse).
@export var rock: bool = false
const ROCK_HEALTH: int = 3
## Fallbeschleunigung der losen Kacheln (Pixel/s²) und Schaden beim Aufprall
## auf einen Spieler. Ein Brocken, der auf einem Spieler landet, zerschellt.
const FALL_GRAVITY: float = 1900.0
const CRUSH_DAMAGE: float = 30.0
var is_falling: bool = false
var _fall_tween: Tween
var _crush_authority: bool = false

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var step_sensor: Area2D = $StepSensor
@onready var step_shape: CollisionShape2D = $StepSensor/CollisionShape2D

var regrow_timer: Timer
var grace_timer: Timer
var step_timer: Timer
var _base_sprite_scale: Vector2 = Vector2(2.0, 2.0)

## Seitenflächen für die räumliche Tiefe (nur Seitenansicht). Hängt am
## Sprite und verschwindet deshalb mit ihm, wenn die Kachel bricht.
func add_depth(base: Color, top: Color = Color(0, 0, 0, 0)) -> void:
	if sprite == null or sprite.texture == null:
		return
	var size := sprite.texture.get_size()
	if kind != Kind.DESTRUCTIBLE:
		# Ranken sind dünne Stege: nur der obere Teil hat Tiefe.
		LevelDepth.attach_box(sprite, Vector2(size.x, size.y * 0.4), base, Vector2(0.0, -size.y * 0.3), top)
	else:
		LevelDepth.attach_box(sprite, size, base, Vector2.ZERO, top)

## Felsbild setzen (RockVoxels): Skalierung auf 36 px, Tiefe hängt am Sprite.
func set_rock_texture(tex: Texture2D) -> void:
	if sprite == null:
		return
	sprite.texture = tex
	_base_sprite_scale = Vector2.ONE * (36.0 / maxf(1.0, float(tex.get_width())))
	sprite.scale = _base_sprite_scale
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _ready() -> void:
	add_to_group("net_fx_static")
	if tile_texture:
		sprite.texture = tile_texture
		var width := maxf(1.0, float(tile_texture.get_width()))
		_base_sprite_scale = Vector2.ONE * (36.0 / width)
		sprite.scale = _base_sprite_scale
		if width >= 36.0:
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	
	# Timer zuerst anlegen, damit das Step-Signal sie sicher verwenden kann.
	regrow_timer = Timer.new()
	regrow_timer.one_shot = true
	regrow_timer.timeout.connect(_on_regrow_timeout)
	add_child(regrow_timer)
	
	grace_timer = Timer.new()
	grace_timer.one_shot = true
	add_child(grace_timer)
	
	step_timer = Timer.new()
	step_timer.one_shot = true
	step_timer.timeout.connect(_on_step_delay_timeout)
	add_child(step_timer)
	
	match kind:
		Kind.DESTRUCTIBLE:
			add_to_group("destructible_tile")
			health = maxi(1, ROCK_HEALTH if rock else destructible_health)
			regrow_time = 0.0
			step_sensor.monitoring = false
		Kind.STRONG_VINE:
			health = 1
			regrow_time = maxf(regrow_time, 7.0)
			step_sensor.monitoring = false
		Kind.WEAK_VINE:
			health = 1
			regrow_time = maxf(regrow_time, 4.0)
			step_sensor.body_entered.connect(_on_step_body_entered)

func hit_tile(_amount: float = 0.0) -> void:
	if is_broken:
		return
	if is_falling:
		return
	health -= 1
	if health <= 0:
		break_tile()
	else:
		_flash_hit()
		_show_damage()
		NetFx.send("static", NetFx.static_args(self, "flash"))

# Client: Treffer-Blitz einer noch nicht zerstörten Kachel.
func play_network_fx(_method: String) -> void:
	if not is_broken:
		health = maxi(1, health - 1)
		_flash_hit()
		_show_damage()

## Explosionen (TNT-Fässer) beschädigen zerstörbare Kacheln und Felsen.
## Nur der Host ruft das auf; Brüche gehen über das tile_broken-RPC raus.
func apply_blast(blast_position: Vector2, radius: float, _force: float = 0.0, _attacker: Node = null) -> void:
	if is_broken or is_falling or kind != Kind.DESTRUCTIBLE:
		return
	var distance := blast_position.distance_to(global_position)
	if distance > radius:
		return
	# Nah an der Explosion zerbricht alles, am Rand gibt es einen Treffer.
	var hits := 1 + int(round((1.0 - distance / maxf(1.0, radius)) * 3.0))
	for i in range(hits):
		if is_broken:
			break
		hit_tile(0.0)

# Angeschlagene Felsen werden dunkler, damit man sieht, was bald bricht.
func _show_damage() -> void:
	if not rock or sprite == null:
		return
	var frac := clampf(float(health) / float(ROCK_HEALTH), 0.0, 1.0)
	sprite.self_modulate = Color(1, 1, 1).lerp(Color(0.62, 0.58, 0.55), 1.0 - frac)

func _flash_hit() -> void:
	var tw = create_tween()
	tw.tween_property(sprite, "modulate", Color(2.0, 1.4, 1.0), 0.06)
	tw.tween_property(sprite, "modulate", Color.WHITE, 0.12)

func _on_step_body_entered(body: Node2D) -> void:
	if is_broken or kind != Kind.WEAK_VINE:
		return
	if grace_timer and grace_timer.time_left > 0.0:
		return
	if step_timer and step_timer.time_left > 0.0:
		return
	if body is CharacterBody2D:
		# Kurze Verzögerung, damit der Spieler noch auf das Tile treten kann.
		step_timer.start(0.10)

func _on_step_delay_timeout() -> void:
	if not is_broken and kind == Kind.WEAK_VINE:
		break_tile()

func break_tile(from_network: bool = false, start_regrow: bool = true) -> void:
	if is_broken:
		return
	is_broken = true
	is_falling = false
	if _fall_tween and _fall_tween.is_valid():
		_fall_tween.kill()
	# Gebrochene Kacheln sollen NetFx-Treffer nicht abfangen, wenn ein
	# Brocken in dieselbe Zelle fällt (NetFx sucht über die Position).
	remove_from_group("net_fx_static")
	collision_shape.set_deferred("disabled", true)
	step_shape.set_deferred("disabled", true)
	_animate_break()
	if start_regrow and regrow_time > 0.0:
		regrow_timer.start(regrow_time)
	if not from_network:
		broken.emit(tile_id)

func _animate_break() -> void:
	if kind == Kind.WEAK_VINE:
		SoundManager.play_sound("poison", 0.15, VINE_EFFECT_VOLUME_DB)
	elif rock:
		SoundManager.play_sound("bounce", 0.2, VINE_EFFECT_VOLUME_DB)
		_spawn_debris(6)
	else:
		SoundManager.play_sound("bounce", 0.15, VINE_EFFECT_VOLUME_DB)
	sprite.scale = _base_sprite_scale
	var tw = create_tween()
	tw.tween_property(sprite, "scale", _base_sprite_scale * Vector2(1.25, 0.15), 0.12)
	tw.parallel().tween_property(sprite, "modulate:a", 0.0, 0.12)
	tw.tween_callback(func(): sprite.visible = false)

func _on_regrow_timeout() -> void:
	regrow_tile(false)

func regrow_tile(from_network: bool = false) -> void:
	if not is_broken:
		return
	# Nicht direkt unter einem Spieler nachwachsen. Dann kurz warten.
	if kind == Kind.WEAK_VINE:
		for player in get_tree().get_nodes_in_group("player"):
			if is_instance_valid(player) and player is Node2D:
				if player.global_position.distance_to(global_position) < 42.0:
					regrow_timer.start(0.8)
					return
	is_broken = false
	add_to_group("net_fx_static")
	sprite.visible = true
	sprite.modulate = Color.WHITE
	sprite.scale = _base_sprite_scale * Vector2(0.1, 1.0)
	var tw = create_tween()
	tw.tween_property(sprite, "scale", _base_sprite_scale, 0.18)
	collision_shape.set_deferred("disabled", false)
	step_shape.set_deferred("disabled", false)
	if kind == Kind.WEAK_VINE:
		grace_timer.start(0.9)
	if not from_network:
		regrown.emit(tile_id)

# Wird auf dem Client angewendet, wenn der Host ein Tile zerstört/nachwachsen lässt.
func apply_network_break() -> void:
	break_tile(true, false)

func apply_network_regrow() -> void:
	regrow_tile(true)

# --- Fallen ---------------------------------------------------------------

## Kachel fällt senkrecht auf target (Weltkoordinaten der neuen Zelle).
## Die Kollision ist im Fall aus; beim Aufschlag wird sie wieder an. Der Host
## (authority) prüft beim Aufschlag, ob ein Spieler getroffen wurde.
## out_of_map: Die Kachel fällt aus der Karte (Grube) und verschwindet.
func fall_to(target: Vector2, authority: bool, out_of_map: bool = false) -> void:
	if is_broken:
		return
	if _fall_tween and _fall_tween.is_valid():
		_fall_tween.kill()
	is_falling = true
	_crush_authority = authority
	collision_shape.set_deferred("disabled", true)
	var dist := maxf(1.0, target.y - position.y)
	var duration := sqrt(2.0 * dist / FALL_GRAVITY)
	# Kleines Wackeln vor dem Absturz, damit man sieht, was gleich fällt.
	var shake := 0.12
	_fall_tween = create_tween()
	_fall_tween.tween_property(sprite, "position:x", 1.5, shake * 0.25)
	_fall_tween.tween_property(sprite, "position:x", -1.5, shake * 0.5)
	_fall_tween.tween_property(sprite, "position:x", 0.0, shake * 0.25)
	_fall_tween.tween_property(self, "position:y", target.y, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if out_of_map:
		_fall_tween.parallel().tween_property(sprite, "modulate:a", 0.0, duration)
		_fall_tween.tween_callback(func():
			is_falling = false
			is_broken = true
			remove_from_group("net_fx_static")
			sprite.visible = false)
	else:
		_fall_tween.tween_callback(_land)

func _land() -> void:
	is_falling = false
	if is_broken:
		return
	collision_shape.set_deferred("disabled", false)
	sprite.position = Vector2.ZERO
	var tw := create_tween()
	tw.tween_property(sprite, "scale", _base_sprite_scale * Vector2(1.12, 0.86), 0.05)
	tw.tween_property(sprite, "scale", _base_sprite_scale, 0.1)
	_spawn_debris(3)
	SoundManager.play_sound("bounce", 0.25, VINE_EFFECT_VOLUME_DB - 4.0)
	if _crush_authority:
		_crush_players()

## Host: Ein Brocken, der auf einem Spieler landet, macht Schaden, schubst
## ihn zur Seite und zerschellt (sonst steckte der Spieler im Fels fest).
func _crush_players() -> void:
	var rect := Rect2(global_position - Vector2(18, 18), Vector2(36, 36)).grow(-3.0)
	var hit := false
	for player in get_tree().get_nodes_in_group("player"):
		if not is_instance_valid(player) or not (player is Node2D) or not player.has_method("take_damage"):
			continue
		var health_now = player.get("current_health")
		if health_now != null and float(health_now) <= 0.0:
			continue
		var p := player as Node2D
		var body := Rect2(p.global_position - Vector2(15, 18), Vector2(30, 37))
		if not rect.intersects(body):
			continue
		var side := signf(p.global_position.x - global_position.x)
		if side == 0.0:
			side = 1.0
		player.take_damage(CRUSH_DAMAGE, Vector2(side * 260.0, -140.0))
		hit = true
	if hit:
		break_tile()

## Gesteinsbrocken als kurze Partikel (rein optisch, ohne Physik).
func _spawn_debris(count: int) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var col := LevelDepth.average_color(sprite.texture) if sprite.texture else Color(0.6, 0.55, 0.5)
	for i in range(count):
		var bit := Polygon2D.new()
		var s := randf_range(3.0, 6.0)
		bit.polygon = PackedVector2Array([Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)])
		bit.color = col.darkened(randf_range(0.0, 0.3))
		bit.position = position + Vector2(randf_range(-14, 14), randf_range(-10, 14))
		bit.z_index = z_index + 1
		parent.add_child(bit)
		var target := bit.position + Vector2(randf_range(-40, 40), randf_range(10, 40))
		var tw := bit.create_tween()
		tw.tween_property(bit, "position", target, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(bit, "rotation", randf_range(-4, 4), 0.45)
		tw.parallel().tween_property(bit, "modulate:a", 0.0, 0.45)
		tw.tween_callback(bit.queue_free)
