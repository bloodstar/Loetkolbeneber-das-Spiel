# Ohne class_name (per preload genutzt), damit kein Klassen-Cache-Eintrag nötig ist.
extends RefCounted

## Matchverlauf: Nach jedem Match (auch nach WEITERSPIELEN erneut, gleiche ID)
## landet alles vom Win-Screen plus Kill-Log, Karten pro Runde und die
## Kill-Clips in user://match_history. Je Match zwei Dateien:
##   <id>.meta  kleine Zusammenfassung für die Liste
##   <id>.match ganzer Datensatz (store_var, Clips sind schon zstd-gepackt)
## Das Hauptmenü zeigt sie im MATCHVERLAUF (scripts/ui/match_history_screen.gd).

const DIR: String = "user://match_history"
const MAX_MATCHES: int = 30
## Ganze Runden (Match-Replay) brauchen ~1 MB pro Minute: nur in den
## neuesten Matches behalten, ältere behalten Statistik und Kill-Clips.
const MAX_FULL_MATCHES: int = 10
const VERSION: int = 1

## ID des laufenden Matches; neu bei Global.match_reset.
static var current_id: String = ""

static func new_match() -> void:
	var d := Time.get_datetime_dict_from_system()
	current_id = "%04d%02d%02d_%02d%02d%02d_%03d" % [d.year, d.month, d.day, d.hour, d.minute, d.second, randi() % 1000]

static func save(record: Dictionary) -> bool:
	if current_id.is_empty():
		new_match()
	DirAccess.make_dir_recursive_absolute(DIR)
	record["id"] = current_id
	record["v"] = VERSION
	var meta := make_meta(record)
	if not _write(DIR + "/" + current_id + ".match", record):
		return false
	_write(DIR + "/" + current_id + ".meta", meta)
	_prune()
	return true

static func make_meta(record: Dictionary) -> Dictionary:
	var players: Array = []
	for p in record.get("players", []):
		players.append({"slot": p.get("slot", 0), "name": p.get("name", ""), "hero": p.get("hero", ""),
			"score": p.get("score", 0), "color": p.get("color", Color.WHITE)})
	return {"id": record.get("id", ""), "v": record.get("v", VERSION), "time": record.get("time", ""),
		"mode": record.get("mode_name", ""), "winner_text": record.get("winner_text", ""),
		"rounds": (record.get("rounds", []) as Array).size(), "clips": (record.get("clips", []) as Array).size(),
		"players": players, "full": not (record.get("full_rounds", []) as Array).is_empty()}

static func _write(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Matchverlauf: %s nicht schreibbar (%d)" % [path, FileAccess.get_open_error()])
		return false
	f.store_var(data, false)
	f.close()
	return true

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var v = f.get_var(false)
	f.close()
	return v if v is Dictionary else {}

## Alle gespeicherten Matches (Meta), neueste zuerst.
static func list() -> Array:
	var out: Array = []
	var dir := DirAccess.open(DIR)
	if dir == null:
		return out
	for file in dir.get_files():
		if file.ends_with(".meta"):
			var m := _read(DIR + "/" + file)
			if not m.is_empty():
				out.append(m)
	out.sort_custom(func(a, b): return str(a.get("id", "")) > str(b.get("id", "")))
	return out

static func load_match(id: String) -> Dictionary:
	return _read(DIR + "/" + id + ".match")

static func delete(id: String) -> void:
	for ext in [".match", ".meta"]:
		var path: String = DIR + "/" + id + str(ext)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

static func _prune() -> void:
	var all := list()
	for i in range(MAX_MATCHES, all.size()):
		delete(str(all[i].get("id", "")))
	for i in range(MAX_FULL_MATCHES, mini(all.size(), MAX_MATCHES)):
		if not bool(all[i].get("full", false)):
			continue
		var id := str(all[i].get("id", ""))
		var rec := load_match(id)
		if rec.is_empty():
			continue
		rec.erase("full_rounds")
		_write(DIR + "/" + id + ".match", rec)
		_write(DIR + "/" + id + ".meta", make_meta(rec))
