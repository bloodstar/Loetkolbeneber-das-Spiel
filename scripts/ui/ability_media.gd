# Ohne class_name (per preload genutzt), damit kein Klassen-Cache-Eintrag nötig ist.
extends RefCounted

## Icons und Vorschau-Clips der Heldenfähigkeiten.
##  - Icons: assets/icons/abilities/<held>_<art>.svg (tools/build_ability_icons.py)
##  - Clips: assets/clips/abilities/<held>_<art>.ogv, im Spiel aufgenommen mit
##    tools/ability_clips/ (Godot Movie Maker → ffmpeg, siehe README dort).
## art = passive | ability | dash | ult. Clips gibt es nur für die aktiven
## Fähigkeiten (ability, dash, ult).

const ICON_PATH: String = "res://assets/icons/abilities/%s_%s.svg"
const CLIP_PATH: String = "res://assets/clips/abilities/%s_%s.ogv"
const KINDS: Array[String] = ["passive", "ability", "dash", "ult"]
const CLIP_KINDS: Array[String] = ["ability", "dash", "ult"]

static var _icon_cache: Dictionary = {}

static func icon(hero_id: String, kind: String) -> Texture2D:
	if hero_id.is_empty() or kind.is_empty():
		return null
	var key := "%s_%s" % [hero_id, kind]
	if _icon_cache.has(key):
		return _icon_cache[key]
	var texture: Texture2D = CardMechanics.load_svg_texture(ICON_PATH % [hero_id, kind])
	_icon_cache[key] = texture
	return texture

static func has_clip(hero_id: String, kind: String) -> bool:
	return CLIP_KINDS.has(kind) and FileAccess.file_exists(CLIP_PATH % [hero_id, kind])

## Theora-Stream des Clips oder null. .ogv braucht keinen Import, daher
## klappt das auch, wenn der Editor neue Dateien noch nicht importiert hat.
static func clip(hero_id: String, kind: String) -> VideoStream:
	if not has_clip(hero_id, kind):
		return null
	var path := CLIP_PATH % [hero_id, kind]
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path) as VideoStream
		if res != null:
			return res
	var stream := VideoStreamTheora.new()
	stream.file = path
	return stream
