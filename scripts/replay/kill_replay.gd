# Ohne class_name (per preload genutzt), damit kein Klassen-Cache-Eintrag nötig ist.
extends RefCounted

## Kill-Clips: Aufnahme der laufenden Runde und Auswahl der MVP-Clips.
##
## Aufnahme: Host und Offline-Spiel bauen alle REC_INTERVAL Spielsekunden einen
## schlanken Snapshot (main._build_snapshot(..., true)), Clients legen die
## Snapshots vom Host ab. Alles liegt zstd-komprimiert in frames, mit der
## Rundenzeit des Hosts (clock, Spielzeit seit Rundenstart). Kurze Effekte
## (NetFx) und Flächen (Zonen) kommen als Ereignisse mit Zeitstempel dazu.
##
## Clips: Aus den KillLog-Einträgen der Runde (Feld "rt" = clock beim Tod)
## werden Clips gebaut. Kills desselben Schützen im Abstand von höchstens
## MULTI_WINDOW Sekunden landen im selben Clip (bis MAX_CLIP_KILLS). Jeder
## Clip bekommt Punkte nach "Krassheit" (score_clip), der beste läuft am
## Rundenende als MVP-Clip (replay_player.gd).

const REC_INTERVAL: float = 0.05
## Ältere Aufnahme wird verworfen (Speicher), Clips brauchen nur die letzten Sekunden.
const MAX_KEEP_SECONDS: float = 60.0
const PRE_SINGLE: float = 4.0
const PRE_MULTI: float = 3.0
const POST: float = 1.0
const MAX_CLIP_KILLS: int = 5
## Wie KillLog.MULTIKILL_WINDOW, damit Clip und Multikill-Ansage übereinstimmen.
const MULTI_WINDOW: float = 4.0

## Punkte (Krassheit). Hier nachjustieren.
const SCORE := {
	"kill": 10,          # Grundwert für jeden Clip
	"multi": 40,         # je weiterem Kill im Clip
	"hp_15": 30,         # Schütze hat danach unter 15 % Leben
	"hp_30": 15,         # ... unter 30 %
	"posthum": 25,       # Schütze war beim Kill schon tot
	"clutch": 30,        # Letzter seines Teams gegen 2 oder mehr
	"burst": 15,         # Opfer verlor über 70 % Leben in 1 s
	"env": 15,           # Umgebung genutzt (Lava, Zone, Laser ...)
	"ult": 10,           # Kill mit der Ulti
	"far": 10,           # große Distanz
	"air": 10,           # beide in der Luft
	"decider": 15,       # rundenentscheidender Kill
}
## Mindestpunkte für den MVP-Clip am Rundenende; ein zweiter Clip läuft nur,
## wenn auch er MVP_SECOND_MIN erreicht.
const MVP_MIN_SCORE: int = 40
const MVP_SECOND_MIN: int = 80
const FAR_DISTANCE: float = 600.0
const BURST_FRACTION: float = 0.7
const ENV_CAUSES := ["lava", "zone", "scroll", "rubber_wall", "orbital", "meteor", "laser", "jellyfish", "abyss"]

static var active: bool = false
## Rundenzeit in Spielsekunden (Host-Zeitachse).
static var clock: float = 0.0
## [{t, b (PackedByteArray zstd), n (Rohgröße)}], zeitlich sortiert.
static var frames: Array = []
## [{t, k ("fx"/"zone"/"zone_end"), a}]
static var events: Array = []
## Slot -> Aussehen (Clients bekommen es nur mit jedem n-ten Snapshot).
static var appearance: Dictionary = {}
static var _rec_timer: float = 0.0
## Clips des ganzen Matches fürs Kill-Log: [{clip, frames, events, look, info}].
## info = Karte der Runde (seed, map, mods), damit sie wieder aufgebaut wird.
static var archive: Array = []
static var _archived_round: int = 0
const MAX_ARCHIVE_CLIPS: int = 120
## Ganze Runden fürs Match-Replay: [{round, frames, events, look, info, kills}].
## Die Snapshots sind dieselben Einträge wie in frames, nur ohne 60-s-Grenze.
static var full_rounds: Array = []
static var _full_frames: Array = []
static var _full_events: Array = []
const APPEARANCE_KEYS := ["fur", "eyes", "pants", "wand_shape", "tusks", "wand_tip", "shot"]

static func reset_match() -> void:
	archive.clear()
	full_rounds.clear()
	_full_frames.clear()
	_full_events.clear()
	_archived_round = 0
	frames.clear()
	events.clear()
	active = false

## Alle Clips einer beendeten Runde aus der Aufnahme ausschneiden und für das
## Kill-Log aufheben. Mehrfachaufrufe für dieselbe Runde tun nichts.
static func archive_round(round_no: int, all_entries: Array, info: Dictionary) -> void:
	if round_no <= 0 or round_no == _archived_round or frames.is_empty():
		return
	_archived_round = round_no
	var entries: Array = []
	for e in all_entries:
		if int(e.get("round", 0)) == round_no:
			entries.append(e)
	if _full_frames.size() >= 2:
		var kills: Array = []
		for e in entries:
			if e.has("rt"):
				kills.append({"rt": float(e["rt"]), "killer": int(e.get("killer", 0)),
					"victim": int(e.get("victim", 0)), "cause": str(e.get("cause", ""))})
		full_rounds.append({"round": round_no, "frames": _full_frames.duplicate(),
			"events": _full_events.duplicate(), "look": appearance.duplicate(true),
			"info": info.duplicate(true), "kills": kills})
	for c in build_clips(entries):
		if not has_frames_for(c):
			continue
		var t0 := float(c["t0"]) - REC_INTERVAL * 2.0
		var t1 := float(c["t1"]) + REC_INTERVAL
		var fr: Array = []
		for f in frames:
			var t := float(f["t"])
			if t >= t0 and t <= t1:
				fr.append(f)
		var ev: Array = []
		for e in events:
			var et := float(e["t"])
			if et >= t0 and et <= t1:
				ev.append(e)
		var stored: Dictionary = c.duplicate(true)
		stored["_arch"] = archive.size()
		archive.append({"clip": stored, "frames": fr, "events": ev,
			"look": appearance.duplicate(true), "info": info.duplicate(true)})
	while archive.size() > MAX_ARCHIVE_CLIPS:
		archive.pop_front()
		for i in range(archive.size()):
			archive[i]["clip"]["_arch"] = i

## Archivierter Clip, der den Kill (Runde, rt) enthält, sonst {}.
static func find_archived(round_no: int, rt: float) -> Dictionary:
	for item in archive:
		var c: Dictionary = item["clip"]
		if int(c.get("round", 0)) != round_no:
			continue
		for kt in c.get("kills_rt", []):
			if absf(float(kt) - rt) < 0.02:
				return item
	return {}

static func begin_round(enabled: bool) -> void:
	frames.clear()
	events.clear()
	_full_frames = []
	_full_events = []
	appearance.clear()
	clock = 0.0
	_rec_timer = REC_INTERVAL
	active = enabled

static func stop() -> void:
	active = false

## Host/offline: Uhr weiterdrehen. true = jetzt einen Snapshot aufnehmen.
static func advance(delta: float) -> bool:
	if not active:
		return false
	clock += delta
	_rec_timer += delta
	if _rec_timer < REC_INTERVAL:
		return false
	# Rest behalten (gleichmäßiger Takt), aber nach Rucklern nicht nachholen.
	_rec_timer = minf(_rec_timer - REC_INTERVAL, REC_INTERVAL)
	return true

## Client: zwischen zwei Snapshots läuft die Uhr lokal weiter (für Ereignisse).
static func advance_client(delta: float) -> void:
	if active:
		clock += delta

static func add_frame(data: Dictionary) -> void:
	if not active:
		return
	var t := float(data.get("rt", clock))
	# Client: die Host-Zeit ist maßgeblich (auf dem Host ist t == clock).
	clock = t
	_cache_appearance(data)
	if not frames.is_empty() and t <= float(frames[frames.size() - 1]["t"]):
		return
	var raw := var_to_bytes(data)
	var f := {"t": t, "b": raw.compress(FileAccess.COMPRESSION_ZSTD), "n": raw.size()}
	frames.append(f)
	_full_frames.append(f)
	_trim(t)

static func record_event(kind: String, args: Dictionary) -> void:
	if not active:
		return
	var e := {"t": clock, "k": kind, "a": args.duplicate(true)}
	events.append(e)
	_full_events.append(e)

static func _trim(now: float) -> void:
	var cut := 0
	while cut < frames.size() and now - float(frames[cut]["t"]) > MAX_KEEP_SECONDS:
		cut += 1
	if cut > 0:
		frames = frames.slice(cut)
	cut = 0
	while cut < events.size() and now - float(events[cut]["t"]) > MAX_KEEP_SECONDS:
		cut += 1
	if cut > 0:
		events = events.slice(cut)

static func _cache_appearance(data: Dictionary) -> void:
	var list = data.get("players", [])
	if not (list is Array):
		return
	for i in range((list as Array).size()):
		var p = list[i]
		if p is Dictionary and p.has("fur"):
			var look := {}
			for key in APPEARANCE_KEYS:
				if p.has(key):
					look[key] = p[key]
			appearance[i + 1] = look

static func decode(frame: Dictionary) -> Dictionary:
	var raw: PackedByteArray = (frame["b"] as PackedByteArray).decompress(int(frame["n"]), FileAccess.COMPRESSION_ZSTD)
	var data = bytes_to_var(raw)
	return data if data is Dictionary else {}

## Snapshots und Ereignisse eines Clips, Snapshots schon entpackt.
static func extract(clip: Dictionary) -> Dictionary:
	var src_frames: Array = frames
	var src_events: Array = events
	var look: Dictionary = appearance
	var item := _archived_item(clip)
	if item.is_empty():
		item = _full_item(clip)
	if not item.is_empty():
		src_frames = item["frames"]
		src_events = item["events"]
		look = item["look"]
	var t0 := float(clip.get("t0", 0.0))
	var t1 := float(clip.get("t1", 0.0))
	var out_frames: Array = []
	for i in range(src_frames.size()):
		var t := float(src_frames[i]["t"])
		# Ein Snapshot vor t0 dazu, damit der Anfang nicht leer ist.
		if t < t0 and i + 1 < src_frames.size() and float(src_frames[i + 1]["t"]) < t0:
			continue
		if t > t1 + REC_INTERVAL:
			break
		var d := decode(src_frames[i])
		if not d.is_empty():
			d["rt"] = t
			out_frames.append(d)
	var out_events: Array = []
	for e in src_events:
		var et := float(e["t"])
		if et >= t0 and et <= t1:
			out_events.append(e)
	return {"frames": out_frames, "events": out_events, "look": look.duplicate(true)}

static func _archived_item(clip: Dictionary) -> Dictionary:
	if not clip.has("_arch"):
		return {}
	var i := int(clip["_arch"])
	return archive[i] if i >= 0 and i < archive.size() else {}

## Ganze Runde als Clip fürs Match-Replay (ReplayPlayer.play_full).
static func full_clip(index: int) -> Dictionary:
	if index < 0 or index >= full_rounds.size():
		return {}
	var item: Dictionary = full_rounds[index]
	var fr: Array = item["frames"]
	var kills_rt: Array = []
	for k in item.get("kills", []):
		kills_rt.append(float(k["rt"]))
	return {"_full": index, "round": int(item.get("round", 0)), "killer": 0, "victims": [],
		"kills_rt": kills_rt, "kills": item.get("kills", []), "tags": [],
		"t0": float(fr[0]["t"]), "t1": float(fr[fr.size() - 1]["t"])}

static func _full_item(clip: Dictionary) -> Dictionary:
	if not clip.has("_full"):
		return {}
	var i := int(clip["_full"])
	return full_rounds[i] if i >= 0 and i < full_rounds.size() else {}

## Rundeninfo (Karte, Karten-Wahl) eines archivierten Clips oder einer ganzen Runde.
static func clip_info(clip: Dictionary) -> Dictionary:
	var item := _archived_item(clip)
	if item.is_empty():
		item = _full_item(clip)
	return item.get("info", {}) if not item.is_empty() else {}

static func has_frames_for(clip: Dictionary) -> bool:
	if not _archived_item(clip).is_empty() or not _full_item(clip).is_empty():
		return true
	if frames.is_empty():
		return false
	return float(frames[0]["t"]) <= float(clip.get("t0", 0.0)) + 0.5 \
		and float(frames[frames.size() - 1]["t"]) >= float(clip.get("kills_rt", [0.0]).back()) - 0.2

# --- Clips und Bewertung ---

## Clips einer Runde aus ihren KillLog-Einträgen (zeitlich sortiert).
static func build_clips(entries: Array) -> Array:
	var clips: Array = []
	var open := {}   # Schütze -> offener Clip
	var last_entry: Dictionary = entries.back() if not entries.is_empty() else {}
	for e in entries:
		if not e.has("rt"):
			continue
		var killer := int(e.get("killer", 0))
		var victim := int(e.get("victim", 0))
		if killer <= 0 or killer == victim:
			continue
		var rt := float(e["rt"])
		var c = open.get(killer, null)
		if c != null and rt - float(c["last_rt"]) <= MULTI_WINDOW and (c["kills"] as Array).size() < MAX_CLIP_KILLS:
			(c["kills"] as Array).append(e)
			c["last_rt"] = rt
		else:
			c = {"killer": killer, "kills": [e], "last_rt": rt}
			clips.append(c)
			open[killer] = c
	var out: Array = []
	for c in clips:
		out.append(_finish_clip(c, last_entry))
	return out

static func _finish_clip(c: Dictionary, last_entry: Dictionary) -> Dictionary:
	var kills: Array = c["kills"]
	var n := kills.size()
	var first_rt := float(kills[0]["rt"])
	var last_rt := float(kills[n - 1]["rt"])
	var score := int(SCORE["kill"]) + int(SCORE["multi"]) * (n - 1)
	var tags: Array = []
	if n > 1:
		tags.append(_multi_label(n))
	var victims: Array = []
	var kill_rts: Array = []
	var flags := {}
	for e in kills:
		victims.append(int(e.get("victim", 0)))
		kill_rts.append(float(e["rt"]))
		var khp := float(e.get("khp", 1.0))
		if khp < 0.0:
			flags["posthum"] = true
		elif khp < 0.15:
			flags["hp_15"] = true
		elif khp < 0.30:
			flags["hp_30"] = true
		if bool(e.get("clutch", false)):
			flags["clutch"] = true
		if _is_burst(e):
			flags["burst"] = true
		if ENV_CAUSES.has(str(e.get("cause", ""))):
			flags["env"] = true
		if str(e.get("cause", "")).ends_with(":ult"):
			flags["ult"] = true
		if float(e.get("dist", 0.0)) >= FAR_DISTANCE:
			flags["far"] = true
		if bool(e.get("air", false)):
			flags["air"] = true
		if e == last_entry:
			flags["decider"] = true
	if flags.has("hp_15"):
		flags.erase("hp_30")
	var labels := {
		"posthum": "aus dem Grab", "hp_15": "knapp überlebt", "hp_30": "knapp überlebt",
		"clutch": "Clutch", "burst": "Burst", "env": "Umgebung genutzt", "ult": "Ulti",
		"far": "Fernschuss", "air": "Luftkampf", "decider": "rundenentscheidend",
	}
	for key in ["posthum", "hp_15", "hp_30", "clutch", "burst", "env", "ult", "far", "air", "decider"]:
		if flags.has(key):
			score += int(SCORE[key])
			tags.append(labels[key])
	var pre := PRE_MULTI if n > 1 else PRE_SINGLE
	return {
		"killer": int(c["killer"]),
		"victims": victims,
		"kills_rt": kill_rts,
		"t0": maxf(0.0, first_rt - pre),
		"t1": last_rt + POST,
		"score": score,
		"tags": tags,
		"decider": flags.has("decider"),
		"round": int(kills[0].get("round", 0)),
	}

static func _is_burst(e: Dictionary) -> bool:
	var vmax := float(e.get("vmax", 0.0))
	if vmax <= 0.0:
		return false
	var dmg := 0.0
	for hit in e.get("recap", []):
		if float(hit.get("ago", 99.0)) <= 1.0:
			dmg += float(hit.get("dmg", 0.0))
	return dmg >= vmax * BURST_FRACTION

static func _multi_label(n: int) -> String:
	match n:
		2: return "DOPPELKILL"
		3: return "TRIPLEKILL"
		4: return "QUADRAKILL"
		_: return "PENTAKILL"

## MVP-Clips einer Runde: der beste ab MVP_MIN_SCORE, ein zweiter nur, wenn
## beide MVP_SECOND_MIN erreichen. Reihenfolge: zeitlich.
## Ein einzelner rundenentscheidender Kill lief gerade in der Kill-Cam und
## wird nicht noch einmal gezeigt (Jochen 2026-12-14).
static func pick_mvp(clips: Array) -> Array:
	var sorted: Array = []
	for c in clips:
		if bool(c.get("decider", false)) and (c.get("kills_rt", []) as Array).size() <= 1:
			continue
		sorted.append(c)
	sorted.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	var out: Array = []
	if sorted.is_empty() or int(sorted[0]["score"]) < MVP_MIN_SCORE:
		return out
	out.append(sorted[0])
	if sorted.size() > 1 and int(sorted[0]["score"]) >= MVP_SECOND_MIN and int(sorted[1]["score"]) >= MVP_SECOND_MIN:
		out.append(sorted[1])
	out.sort_custom(func(a, b): return float(a["t0"]) < float(b["t0"]))
	return out
