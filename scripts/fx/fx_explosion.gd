extends RefCounted

# Explosion mit Rauch und Trümmern: Zusatz zur Druckwelle (fx_burst.gd).
#   - Glutschwall, Rauchsäule, Trümmer (Partikel, fx_presets_explosion.gd)
#   - glühender Brandfleck am Boden, der über ~10 s ausgeht (fx_burn_marks.gd)
# Reine Optik. Wird aus NetFx._ring ausgelöst, das auf Host, Clients und im
# Kill-Replay gleichermaßen läuft (kein neues Netzfeld). Fässer und Meteore
# haben eigene Explosions-Optik und rufen spawn() direkt auf.
# Kein class_name, per preload laden.

const FxParticles := preload("res://scripts/fx/fx_particles.gd")
const FxBurnMarks := preload("res://scripts/fx/fx_burn_marks.gd")
const FX_BURST := preload("res://scripts/fx_burst.gd")

## Kleinere Feuerringe (Glut, Turm-Zerstörung) bekommen nichts davon.
const MIN_RADIUS: float = 24.0
## Physik-Ebene der Welt (Boden) für die Suche nach dem Brandfleck-Platz.
const FLOOR_MASK: int = 1
## Mehrere Feuerringe derselben Explosion (gleiche Stelle, gleicher Moment)
## lösen nur einmal aus.
const DEDUPE_MS: int = 60

static var _last_ms: int = -100000
static var _last_pos: Vector2 = Vector2.INF

## NetFx "ring": nur wachsende, große Ringe im Feuer-Stil (Explosionen), nicht
## die kleinen Glut-Ringe ("m") und keine schrumpfenden (Sog).
static func from_ring(parent: Node, args: Dictionary) -> void:
	if bool(args.get("m", false)):
		return
	var s0 := float(args.get("s0", 1.0))
	var s1 := float(args.get("s1", 4.0))
	if s1 <= s0:
		return
	var radius := s1 * FX_BURST.BASE_RADIUS
	if radius < MIN_RADIUS:
		return
	var c: Color = args.get("c", Color.WHITE)
	if FX_BURST._style_for(c) != FX_BURST.Style.FIRE:
		return
	var pos: Vector2 = args.get("p", Vector2.ZERO)
	spawn(parent, pos, radius)

## Explosion an pos mit sichtbarem Radius radius (Pixel).
static func spawn(parent: Node, pos: Vector2, radius: float) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var now := Time.get_ticks_msec()
	if now - _last_ms < DEDUPE_MS and pos.distance_to(_last_pos) < maxf(16.0, radius * 0.3):
		return
	_last_ms = now
	_last_pos = pos
	var s := clampf(radius / 64.0, 0.45, 3.0)
	var cm := clampf(sqrt(s), 0.75, 1.6)
	FxParticles.burst(parent, "explosion_smoke", pos + Vector2(0.0, -radius * 0.15), Vector2.UP,
		{"scale": s, "radius": radius, "count_mult": cm})
	FxParticles.burst(parent, "explosion_glow", pos, Vector2.UP,
		{"scale": s, "radius": radius, "count_mult": cm})
	# 6-10 Trümmer je nach Größe.
	FxParticles.burst(parent, "explosion_debris", pos, Vector2.UP,
		{"scale": s, "radius": radius, "count_mult": clampf(sqrt(s), 0.75, 1.25)})
	var ground := _ground_point(parent, pos, radius)
	if ground.is_finite():
		FxBurnMarks.add(parent, ground, radius)

## Bodenpunkt für den Brandfleck. Arena: die Explosionsstelle selbst (die
## Aufrufer setzen den Ring schon auf die Bodenhöhe). Seitenansicht: Boden
## direkt darunter, sonst kein Fleck (Vector2.INF).
static func _ground_point(parent: Node, pos: Vector2, radius: float) -> Vector2:
	if ArenaMode.active:
		return pos
	var ci := parent as CanvasItem
	if ci == null:
		return Vector2.INF
	var space := ci.get_world_2d().direct_space_state
	if space == null:
		return Vector2.INF
	var query := PhysicsRayQueryParameters2D.create(pos + Vector2(0.0, -6.0),
		pos + Vector2(0.0, maxf(48.0, radius * 0.9)), FLOOR_MASK)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return Vector2.INF
	return hit["position"] as Vector2
