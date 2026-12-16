extends RefCounted

# Einschlag-Effekte von Kugeln (Funken, Staub, Brocken; Vorlagen in
# fx_presets_impact.gd). Reine Optik, nichts davon geht übers Netz:
#   - Host/Offline: bullet.gd ruft wall()/ground() beim Einschlag in Gelände,
#     Kiste, Fels, Turm ... (nicht bei Spielertreffern, nicht bei Ablauf der
#     Lebenszeit).
#   - Clients (und Kill-Replay): Kugelkopien kennen keine Kollision. Fehlt
#     eine Kopie im Snapshot, rät replica_removed() aus letzter Position und
#     Geschwindigkeit, ob sie in einer Wand/am Boden verschwunden ist.
# Die Kugel wird nur gelesen (velocity, scale, modulate, arena_z ...), ohne
# Typ-Bezug auf Bullet, damit sich bullet.gd und diese Datei nicht
# gegenseitig laden.

const FxParticles := preload("res://scripts/fx/fx_particles.gd")
const Presets := preload("res://scripts/fx/fx_presets_impact.gd")

const WOOD := Color(0.63, 0.39, 0.19)
const BARK := Color(0.42, 0.29, 0.17)
const ROCK := Color(0.47, 0.46, 0.44)
const METAL := Color(0.52, 0.54, 0.58)
const GOLD := Color(0.86, 0.62, 0.22)
const FALLBACK := Color(0.42, 0.37, 0.32)
const TERRAIN_LAYER: int = 1
const PLAYER_LAYER: int = 2
const TOWER_LAYER: int = 16
## Wie Bullet.ARENA_GROUND_STEP (Stufe, die als Boden gilt).
const ARENA_GROUND_STEP: float = 6.0
## Client: höchstens so hoch über dem Boden gilt eine verschwundene Kugel
## als gelandet (letzter Snapshot liegt kurz vor dem Aufschlag).
const REPLICA_GROUND_SLACK: float = 14.0
## Client: so nah an einem Spieler war es wohl ein Treffer, kein Einschlag.
const REPLICA_PLAYER_RADIUS: float = 40.0
## Client: verschwinden mehr Kopien auf einmal, wurde geräumt (Rundenende).
const REPLICA_MASS_REMOVAL: int = 12

## Element der Kugel für die Funkenfarbe ("" = Kugelfarbe). Kopien auf
## Clients kennen nur den Blitz-Schweif.
static func element_of(bullet: Object) -> String:
	if bullet.has_method("impact_elements") and not bool(bullet.get("is_replica")):
		var els: Array = bullet.call("impact_elements")
		if not els.is_empty():
			return str(els[0])
		return ""
	if bool(bullet.get("lightning_trail")):
		return "lightning"
	return ""

static func _size_of(bullet: Object) -> float:
	var sc = bullet.get("scale")
	var s := absf((sc as Vector2).x) if sc is Vector2 else 1.0
	return clampf(s, 0.6, 2.2)

static func _arena_lift(bullet: Object, z: float) -> Vector2:
	if not ArenaMode.active:
		return Vector2.ZERO
	return ArenaMode.height_offset(maxf(z, 0.0))

## Einschlag an einer Fläche: Funken (abprallend), Staub, Brocken.
## normal darf Vector2.ZERO sein (dann gegen die Flugrichtung).
static func wall(bullet: Node2D, point: Vector2, normal: Vector2, collider: Object) -> void:
	var parent := bullet.get_parent()
	if parent == null:
		return
	var vel: Vector2 = bullet.get("velocity")
	var in_dir := vel.normalized() if vel.length_squared() > 1.0 else Vector2.RIGHT.rotated(bullet.rotation)
	var n := normal.normalized() if normal.length_squared() > 0.01 else -in_dir
	# An der Normalen gespiegelt; etwas zur Normalen hin, damit die Funken
	# auch bei streifenden Treffern sichtbar von der Fläche wegspritzen.
	var refl := in_dir.bounce(n) if in_dir.dot(n) < 0.0 else n
	var spark_dir := (refl + n * 0.5).normalized()
	var s := _size_of(bullet)
	var arena := ArenaMode.active
	var pos := point + n * 2.0 + _arena_lift(bullet, float(bullet.get("arena_z")))
	var surface := surface_color(collider, point, n)
	_sound(bullet)
	FxParticles.burst(parent, "impact_spark", pos, spark_dir, {
		"color": bullet.modulate, "element": element_of(bullet), "scale": s,
		"arena": arena, "count_mult": clampf(0.45 + 0.4 * s, 0.6, 1.15)})
	FxParticles.burst(parent, "impact_dust", pos, n, {"surface": surface, "scale": s, "arena": arena})
	FxParticles.burst(parent, "impact_debris", pos, (n * 1.4 + refl).normalized(), {
		"color": surface, "scale": s, "arena": arena})

## Arena: Kugel landet auf dem Boden (Höhe floor_z) bei pos (Bodenebene).
static func ground(bullet: Node2D, pos: Vector2, floor_z: float) -> void:
	var parent := bullet.get_parent()
	if parent == null:
		return
	var s := _size_of(bullet)
	var col: Color = ArenaBuilder.current_map.get("floor", Color(0.4, 0.6, 0.3))
	var p := pos + _arena_lift(bullet, floor_z)
	_sound(bullet)
	FxParticles.burst(parent, "impact_dust", p, Vector2.UP, {"surface": col, "scale": s, "arena": true})
	FxParticles.burst(parent, "impact_debris", p, Vector2.UP, {"color": col.darkened(0.1), "scale": s, "arena": true})

## Einschlag-Ton (SoundManager "impact"), lokal wie die Optik. Explosive
## Kugeln haben ihren eigenen Knall; größere Kugeln klingen etwas lauter.
static func _sound(bullet: Object) -> void:
	if float(bullet.get("explosion_radius")) > 0.0:
		return
	SoundManager.play_sound("impact", 0.12, clampf((_size_of(bullet) - 1.0) * 4.0, -2.0, 3.0))

## Client/Replay: Kopie fehlt im Snapshot. Zeigt den Einschlag, wenn die Kugel
## vermutlich in Gelände (oder am Arena-Boden) verschwunden ist.
static func replica_removed(bullet: Node2D) -> void:
	if not is_instance_valid(bullet) or not bullet.is_inside_tree() or bullet.is_queued_for_deletion():
		return
	var pos: Vector2 = bullet.get("net_target_pos")
	if pos == Vector2.ZERO:
		pos = bullet.global_position
	var vel: Vector2 = bullet.get("velocity")
	var s := _size_of(bullet)
	# Spieler in der Nähe: eher ein Treffer (den zeigt der Treffer-Effekt).
	var r := REPLICA_PLAYER_RADIUS + 6.0 * s
	for pl in bullet.get_tree().get_nodes_in_group("player"):
		if pl is Node2D and (pl as Node2D).visible and (pl as Node2D).global_position.distance_squared_to(pos) < r * r:
			return
	var z: float = float(bullet.get("arena_z"))
	if vel.length_squared() > 1.0:
		var dir := vel.normalized()
		var mask := TERRAIN_LAYER | PLAYER_LAYER | TOWER_LAYER
		if ArenaMode.active:
			mask = ArenaMode.with_bands(mask, ArenaMode.point_band_mask(maxf(z, 0.0)))
		# Strecke bis etwa zum nächsten Snapshot (25/s) plus Kugelradius.
		var reach := vel.length() * 0.07 + 18.0 * s
		var q := PhysicsRayQueryParameters2D.create(pos - dir * 10.0, pos + dir * reach, mask)
		q.hit_from_inside = true
		var hit := bullet.get_world_2d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var col = hit.get("collider")
			# Spieler, Gegner, Begleiter: kein Wandeinschlag.
			if col is CharacterBody2D or (col is Node and (col as Node).is_in_group("player")):
				return
			wall(bullet, hit.get("position", pos), hit.get("normal", Vector2.ZERO), col)
			return
		# Kistenkopien haben keine Kollision: nah an einer Kiste zählt als Treffer.
		for c in bullet.get_tree().get_nodes_in_group("crate"):
			if c is Node2D and (c as Node2D).global_position.distance_squared_to(pos + dir * 12.0) < pow(30.0 + 6.0 * s, 2.0):
				wall(bullet, pos, -dir, c)
				return
	if ArenaMode.active and ArenaMode.grid != null:
		var floor_z: float = ArenaMode.grid.support_height(pos, z, Vector2(2.0, 2.0), ARENA_GROUND_STEP)
		if floor_z <= 0.0 and ArenaMode.grid.hole_at(pos):
			return
		if z - floor_z <= REPLICA_GROUND_SLACK:
			ground(bullet, pos, floor_z)

## Farbe der getroffenen Fläche für die Brocken: Kachel/Biom, Kiste Holz,
## Fels grau ... Kachelfarben kommen aus den Biom-Paletten (PixelTiles) bzw.
## aus der gemittelten Kacheltextur (LevelDepth, zwischengespeichert).
static func surface_color(collider: Object, point: Vector2, normal: Vector2) -> Color:
	if collider == null or not is_instance_valid(collider) or not (collider is Node):
		return _arena_wall() if ArenaMode.active else FALLBACK
	var node := collider as Node
	if node.has_method("hit_crate"):
		return WOOD
	if node.has_method("hit_rock"):
		return ROCK
	if node.has_method("hit_tower"):
		return METAL
	if node is DruidWall:
		return BARK
	if node is MysteryBlock:
		return GOLD
	if node is Barrel:
		return Color(0.72, 0.16, 0.12) if bool(node.get("explosive")) else Color(0.6, 0.35, 0.18)
	if ArenaMode.active:
		return _arena_wall()
	var lg := node.get_parent() as LevelGenerator
	if lg != null:
		var top := normal.y < -0.5
		if not lg.pixel_biome.is_empty():
			var pal := PixelTiles.palette(lg.pixel_biome)
			return (pal["cap"] as Array)[1] if top else (pal["body"] as Array)[1]
		# Klassische Kacheln: Farbe der Kachel ein Stück hinter dem Trefferpunkt.
		var local := lg.to_local(point - normal * 6.0)
		var cell := Vector2i(floori(local.x / LevelGenerator.TILE_SIZE), floori(local.y / LevelGenerator.TILE_SIZE))
		var sp = lg._tile_sprites.get(cell, null)
		if sp is Sprite2D and is_instance_valid(sp) and (sp as Sprite2D).texture != null:
			return LevelDepth.average_color((sp as Sprite2D).texture, top)
	return FALLBACK

static func _arena_wall() -> Color:
	return ArenaBuilder.current_map.get("wall", ROCK)
