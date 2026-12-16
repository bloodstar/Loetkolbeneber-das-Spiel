extends RefCounted

# Partikel-Effekte für Kampfereignisse (Einschlag, Explosion, Treffer, Schuss).
# Reine Optik: wird nie übers Netz geschickt. Jeder Rechner ruft burst() selbst
# aus Ereignissen auf, die er ohnehin kennt (Kugelkopie verschwindet, NetFx
# "ring", "pfx" _flash_hit, Snapshot).
#
# Alle Teilchen sind kleine Voxel-Würfel (helle Oberseite, dunkle Seiten),
# in Seitenansicht und Arena gleich. Technik: CPUParticles2D (Renderer Mobile,
# kein Shader-Kompilieren beim ersten Auslösen), wiederverwendet aus einem
# Pool pro Effektart und Eltern-Knoten.
#
# Aufruf (kein class_name, per preload laden):
#   const FxParticles := preload("res://scripts/fx/fx_particles.gd")
#   FxParticles.burst(parent, "impact_dust", pos, normal, {"color": c})
#
# Optionen in opts (alle optional):
#   "color"  Grundfarbe (Color), die Vorlage entscheidet, was sie damit macht
#   "scale"  Größe/Stärke 1.0 = normal
#   "z"      z_index des Emitters
# Weitere Schlüssel sind Sache der jeweiligen Vorlage.
#
# Hilfen für Vorlagen (Würfel-Textur, Farbverlauf, Kurve) in fx_util.gd.
# Vorlagen (presets) liegen in fx_presets_*.gd. Jede Datei hat
#   static func register(reg: Dictionary) -> void
# und trägt dort kind -> Dictionary ein:
#   "setup":    Callable(p: CPUParticles2D) einmalig beim Erzeugen des Emitters
#   "apply":    Callable(p: CPUParticles2D, dir: Vector2, opts: Dictionary)
#               vor jedem Auslösen (Richtung, Farbe, Menge)
#   "amount":   Teilchen bei voller Grafikstufe (wird skaliert)
#   "min_level" kleinste Grafikstufe (0 Niedrig, 1 Mittel, 2 Hoch), darunter aus
#   "priority"  0 = verzichtbar (Schuss, Einschlag), 1 = wichtig (Treffer,
#               Explosion): bei voller Obergrenze fallen zuerst Stufe 0 weg

const FxUtil := preload("res://scripts/fx/fx_util.gd")

const PRESET_FILES: Array = [
	preload("res://scripts/fx/fx_presets_impact.gd"),
	preload("res://scripts/fx/fx_presets_explosion.gd"),
	preload("res://scripts/fx/fx_presets_hit.gd"),
	preload("res://scripts/fx/fx_presets_shot.gd"),
]

## Emitter pro Effektart und Eltern-Knoten.
const POOL_SIZE: int = 14
## Harte Obergrenze lebender Teilchen (geschätzt über laufende Emitter).
const MAX_LIVE: int = 700
## Ab diesem Anteil der Obergrenze fallen verzichtbare Effekte weg.
const LOW_PRIORITY_SHARE: float = 0.6
const CONTAINER_NAME := "_FxParticlePool"

static var _presets: Dictionary = {}
## [end_time_msec, amount] laufender Auslösungen für die Obergrenze.
static var _live: Array = []

static func _ensure_presets() -> void:
	if not _presets.is_empty():
		return
	for f in PRESET_FILES:
		f.register(_presets)

static func has_kind(kind: String) -> bool:
	_ensure_presets()
	return _presets.has(kind)

## Löst einen Partikel-Effekt aus. Gibt den Emitter zurück (oder null, wenn
## er wegen Grafikstufe/Obergrenze entfällt).
static func burst(parent: Node, kind: String, pos: Vector2, dir: Vector2 = Vector2.ZERO, opts: Dictionary = {}) -> CPUParticles2D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	_ensure_presets()
	var preset: Dictionary = _presets.get(kind, {})
	if preset.is_empty():
		push_warning("FxParticles: unbekannte Art %s" % kind)
		return null
	var level := effects_level()
	if level < int(preset.get("min_level", 0)):
		return null
	var full_amount := int(preset.get("amount", 8))
	var amount := GameSettings.scaled_count(full_amount, 1)
	amount = maxi(1, int(round(float(amount) * float(opts.get("count_mult", 1.0)))))
	var live := _live_count()
	var prio := int(preset.get("priority", 0))
	if prio <= 0 and live + amount > int(MAX_LIVE * LOW_PRIORITY_SHARE):
		return null
	if live + amount > MAX_LIVE:
		return null
	var p := _take_emitter(parent, kind, preset)
	if p == null:
		return null
	p.emitting = false
	p.amount = amount
	p.z_index = int(opts.get("z", preset.get("z", 6)))
	p.global_position = pos
	var apply = preset.get("apply", null)
	if apply is Callable and (apply as Callable).is_valid():
		(apply as Callable).call(p, dir, opts)
	p.restart()
	p.emitting = true
	var life_ms := int((p.lifetime + 0.1) * 1000.0 / maxf(0.01, p.speed_scale))
	_live.append([Time.get_ticks_msec() + life_ms, amount])
	return p

## 0 Niedrig, 1 Mittel, 2 Hoch.
static func effects_level() -> int:
	return clampi(int(GameSettings.get_graphics_value("effects")), 0, 2)

static func _live_count() -> int:
	var now := Time.get_ticks_msec()
	var total := 0
	var keep: Array = []
	for e in _live:
		if int(e[0]) > now:
			keep.append(e)
			total += int(e[1])
	_live = keep
	return total

static func _container(parent: Node) -> Node2D:
	var c := parent.get_node_or_null(CONTAINER_NAME) as Node2D
	if c != null and not c.is_queued_for_deletion():
		return c
	c = Node2D.new()
	c.name = CONTAINER_NAME
	# Wird mit den Rundeneffekten geräumt und beim nächsten Aufruf neu angelegt.
	c.add_to_group("round_effect")
	parent.add_child(c)
	return c

static func _take_emitter(parent: Node, kind: String, preset: Dictionary) -> CPUParticles2D:
	var c := _container(parent)
	var pool: Array = c.get_meta("pool_" + kind, [])
	# Freien Emitter suchen, sonst den ältesten nehmen.
	var oldest: CPUParticles2D = null
	var oldest_t := 1 << 62
	for e in pool:
		if not is_instance_valid(e):
			continue
		var em := e as CPUParticles2D
		if not em.emitting and int(em.get_meta("end", 0)) <= Time.get_ticks_msec():
			em.set_meta("end", Time.get_ticks_msec() + int(em.lifetime * 1000.0) + 100)
			return em
		var started := int(em.get_meta("start", 0))
		if started < oldest_t:
			oldest_t = started
			oldest = em
	if pool.size() < POOL_SIZE:
		var p := _new_emitter(preset)
		c.add_child(p)
		pool.append(p)
		c.set_meta("pool_" + kind, pool)
		p.set_meta("start", Time.get_ticks_msec())
		p.set_meta("end", Time.get_ticks_msec() + int(p.lifetime * 1000.0) + 100)
		return p
	if oldest != null:
		oldest.set_meta("start", Time.get_ticks_msec())
		oldest.set_meta("end", Time.get_ticks_msec() + int(oldest.lifetime * 1000.0) + 100)
	return oldest

static func _new_emitter(preset: Dictionary) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 1.0
	p.local_coords = false
	p.texture = FxUtil.cube_texture()
	p.lifetime = 0.5
	var setup = preset.get("setup", null)
	if setup is Callable and (setup as Callable).is_valid():
		(setup as Callable).call(p)
	return p
