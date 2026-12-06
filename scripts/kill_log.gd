# Ohne class_name (per preload genutzt), damit kein Klassen-Cache-Eintrag nötig ist.
extends RefCounted

## Kill-Log eines Matches: jeder Tod als Eintrag, für Killfeed-Tooltip und die
## Zeitleiste im Endbildschirm (kill_log_view.gd). Der Host (bzw. offline das
## Spiel) baut die Einträge in main._report_kill_feed und schickt sie per
## NetworkManager.receive_kill_feed an die Clients, die sie nur ablegen.
##
## Eintrag: round, t (s seit Rundenstart), map, killer (0 = keiner), victim,
## cause, hp/sh (Leben/Schild vor dem letzten Treffer), dmg (Schaden des
## letzten Treffers), over (Überschaden), recap (Array {ago, src, cause, dmg},
## ältester zuerst), streak (Kills des Schützen in Folge, je <= STREAK_GAP s),
## killer_pct (Schadensanteil des Schützen), assists (Array {slot, pct}: andere
## Spieler mit Schaden im Rückblick), revenge (Opfer hatte den Schützen zuletzt
## besiegt).

const STREAK_GAP: float = 4.0

static var entries: Array = []
static var round_index: int = 0
static var _round_start_ms: int = 0
static var _round_maps: Dictionary = {}   # Runde -> Kartenname

static func reset() -> void:
	entries.clear()
	round_index = 0
	_round_maps.clear()

static func begin_round(map_name: String) -> void:
	round_index += 1
	_round_start_ms = Time.get_ticks_msec()
	_round_maps[round_index] = map_name

static func round_time() -> float:
	return float(Time.get_ticks_msec() - _round_start_ms) / 1000.0

static func map_name(round_no: int) -> String:
	return str(_round_maps.get(round_no, ""))

## Serienlänge für einen neuen Kill von killer zur Zeit t in Runde round_no.
static func streak_for(killer: int, round_no: int, t: float) -> int:
	if killer <= 0:
		return 0
	for i in range(entries.size() - 1, -1, -1):
		var e: Dictionary = entries[i]
		if int(e.get("round", 0)) != round_no:
			break
		if int(e.get("killer", 0)) == killer:
			if t - float(e.get("t", 0.0)) <= STREAK_GAP:
				return int(e.get("streak", 1)) + 1
			return 1
	return 1

## Rache: Der letzte Tod des Schützen in diesem Match ging auf das Opfer.
static func is_revenge(killer: int, victim: int) -> bool:
	if killer <= 0 or victim <= 0 or killer == victim:
		return false
	for i in range(entries.size() - 1, -1, -1):
		var e: Dictionary = entries[i]
		if int(e.get("victim", 0)) == killer:
			return int(e.get("killer", 0)) == victim
	return false

static func add(entry: Dictionary) -> void:
	if entry.has("map") and int(entry.get("round", 0)) > 0:
		_round_maps[int(entry["round"])] = str(entry["map"])
	entries.append(entry)

## Alle Runden mit Kartennamen, auch solche ohne Tod (aufsteigend).
static func rounds() -> Array:
	var out: Array = []
	for r in _round_maps.keys():
		out.append(int(r))
	for e in entries:
		var r := int(e.get("round", 0))
		if r > 0 and not out.has(r):
			out.append(r)
	out.sort()
	return out

## Länge einer Runde für die Zeitleiste: letzter Tod + etwas Luft, mindestens 20 s.
static func round_length(round_no: int) -> float:
	var top := 20.0
	for e in entries:
		if int(e.get("round", 0)) == round_no:
			top = maxf(top, float(e.get("t", 0.0)) + 4.0)
	return top

static func streak_label(streak: int) -> String:
	match streak:
		0, 1:
			return ""
		2:
			return "Doppelkill"
		3:
			return "Dreifachkill"
		4:
			return "Vierfachkill"
	return "%der-Serie" % streak
