class_name LevelModifierDefs
extends RefCounted

# Zentrale Quelle für alle Runden-Modifier. Manager, Lobby und Global greifen
# auf dieselben IDs, Titel und Beschreibungen zu, damit Auswahl und Anzeige
# niemals auseinanderlaufen.
const RATE_MIN_PERCENT: int = 0
const RATE_MAX_PERCENT: int = 200
const RATE_DEFAULT_PERCENT: int = 100

const MODIFIERS: Dictionary = {
	"cave": {
		"id": "cave",
		"title": "Höhle",
		"icon": "⛰",
		"description": "Feste Felswände umgeben die Arena statt der elastischen Gummiwand.",
		"color": Color(0.7, 0.7, 0.75),
	},
	"tnt_depot": {
		"id": "tnt_depot",
		"title": "TNT-Depot",
		"icon": "💣",
		"description": "Mehr TNT im Level! Alle 10 Sekunden regnen 5 TNT-Kisten herab.",
		"color": Color(1.0, 0.35, 0.15),
	},
	"wind": {
		"id": "wind",
		"title": "Sturmwind",
		"icon": "🌪",
		"description": "Alle 10s weht ein starker Windstoß (3,5s), der Spieler pustet und Projektile bremst.",
		"color": Color(0.4, 0.85, 1.0),
	},
	"laser": {
		"id": "laser",
		"title": "Orbital-Laser",
		"icon": "🔴",
		"description": "Alle 10s feuert ein warnender Riesenlaser quer über die Map (50 Schaden).",
		"color": Color(1.0, 0.15, 0.2),
	},
	"bounty": {
		"id": "bounty",
		"title": "Münzbeute",
		"icon": "🪙",
		"description": "Münzen spawnen im Level. Wer am Ende die meisten sammelt, erhält eine Extrakarte!",
		"color": Color(1.0, 0.85, 0.2),
	},
	"heal_zone": {
		"id": "heal_zone",
		"title": "Wandernde Heilzone",
		"icon": "💚",
		"description": "Ein schwebender Heilkreis gleitet sanft über die Map und heilt 16 HP/s.",
		"color": Color(0.3, 1.0, 0.5),
	},
	"pinata": {
		"id": "pinata",
		"title": "Piñata-Lama",
		"icon": "🦙",
		"description": "Ein unsterbliches Lama rennt panisch vor dem führenden Spieler weg. Der meiste Schaden bringt eine Extrakarte!",
		"color": Color(1.0, 0.3, 0.8),
	},
	"low_gravity": {
		"id": "low_gravity",
		"title": "Mondgravitation",
		"icon": "🌙",
		"description": "50 % Gravitation! Gigantische Sprünge, Schweben und enorme Rückstöße.",
		"color": Color(0.7, 0.6, 1.0),
	},
	"floor_is_lava": {
		"id": "floor_is_lava",
		"title": "Der Boden ist Lava",
		"icon": "🌋",
		"description": "Der unterste Boden brennt! Bleib auf Kisten, Plattformen und Federn.",
		"color": Color(1.0, 0.45, 0.0),
	},
	"meteor_shower": {
		"id": "meteor_shower",
		"title": "Meteoritenschauer",
		"icon": "☄",
		"description": "Alle 12s stürzen 3 glühende Meteore mit Bodenzielkreuzen explosiv herab.",
		"color": Color(1.0, 0.5, 0.1),
	},
	"ice_world": {
		"id": "ice_world",
		"title": "Glatteis-Welt",
		"icon": "❄",
		"description": "Alle Plattformen sind spiegelglatt! Rasantes Schlittern und hohes Tempo.",
		"color": Color(0.5, 0.95, 1.0),
	},
	"mini_pigs": {
		"id": "mini_pigs",
		"title": "Mini-Chaos",
		"icon": "🐷",
		"description": "Schrumpffluch! Alle Schweine sind 35 % kleiner, flinker und schwerer zu treffen.",
		"color": Color(1.0, 0.8, 0.9),
	},
	"double_damage": {
		"id": "double_damage",
		"title": "Schadensrausch",
		"icon": "💥",
		"description": "Alle Waffen richten 35 % mehr Schaden an. Kämpfe enden deutlich schneller.",
		"color": Color(1.0, 0.25, 0.25),
	},
	"high_gravity": {
		"id": "high_gravity",
		"title": "Schwerewelt",
		"icon": "🪨",
		"description": "Die Gravitation ist 60 % stärker. Sprünge werden kurz und Rückstöße schwächer.",
		"color": Color(0.65, 0.55, 0.9),
	},
	"speed_demon": {
		"id": "speed_demon",
		"title": "Turboschweine",
		"icon": "💨",
		"description": "Alle Spieler bewegen sich 30 % schneller. Volle Raserei!",
		"color": Color(1.0, 0.85, 0.2),
	},
	"air_jumps": {
		"id": "air_jumps",
		"title": "Luftakrobatik",
		"icon": "🪂",
		"description": "Jeder Spieler erhält einen zusätzlichen Sprung in der Luft.",
		"color": Color(0.4, 0.9, 1.0),
	},
	"regeneration": {
		"id": "regeneration",
		"title": "Regeneration",
		"icon": "🌿",
		"description": "Alle Spieler heilen 4 HP pro Sekunde, solange sie leben.",
		"color": Color(0.35, 1.0, 0.5),
	},
	"starting_shield": {
		"id": "starting_shield",
		"title": "Startschild",
		"icon": "🛡",
		"description": "Alle starten mit einem Bonusschild in Höhe von 30 % ihrer maximalen HP.",
		"color": Color(0.45, 0.75, 1.0),
	},
	"crate_rain": {
		"id": "crate_rain",
		"title": "Kistenregen",
		"icon": "📦",
		"description": "Alle 24 Sekunden prasseln 20 bis 80 Kisten (je nach Levelgröße) in allen Größen herab. Treffer tun weh, große Kisten mehr!",
		"color": Color(0.9, 0.65, 0.35),
	},
	"powerup_rain": {
		"id": "powerup_rain",
		"title": "Powerup-Regen",
		"icon": "🎁",
		"description": "Beim Levelaufbau erscheinen etwa drei zusätzliche Powerups.",
		"color": Color(1.0, 0.5, 0.9),
	},
	"lava_flood": {
		"id": "lava_flood",
		"title": "Lava-Flut",
		"icon": "🌊",
		"description": "Alle 30s steigt die Lava auf ein Drittel bis die Hälfte der Levelhöhe und sinkt wieder ab.",
		"color": Color(1.0, 0.4, 0.05),
	},
	"zone": {
		"id": "zone",
		"title": "Zone",
		"icon": "🌀",
		"description": "Wie in Fortnite: Ein Sturmkreis schrumpft in Stufen und wandert am Ende über die Map. Außerhalb gibt es Schaden.",
		"color": Color(0.6, 0.4, 1.0),
	},
	"night": {
		"id": "night",
		"title": "Nacht",
		"icon": "🌑",
		"description": "Stockdunkel! Jeder sieht nur einen kleinen Lichtkreis um sich herum.",
		"color": Color(0.35, 0.4, 0.8),
	},
	"ball_rain": {
		"id": "ball_rain",
		"title": "Kugelregen",
		"icon": "⚪",
		"description": "Alle 4 Sekunden fallen fünf Kugeln aus Gummi, Holz oder Eisen vom Himmel. Treffer tun weh!",
		"color": Color(0.85, 0.75, 0.55),
	},
	"ball_hail": {
		"id": "ball_hail",
		"title": "Kugelhagel",
		"icon": "🎳",
		"description": "Alle 16 Sekunden prasseln 24 Kugeln auf einmal über die ganze Arena herab.",
		"color": Color(0.7, 0.75, 0.85),
	},
	"hot_potato": {
		"id": "hot_potato",
		"title": "Heiße Kartoffel",
		"icon": "😈",
		"description": "Ein fliegendes Teufelschwein jagt den Führenden und schießt auf ihn. Triff es, um es weiterzugeben. Wer es aus Versehen trifft, wird 5 s lang sein wütendes Ziel!",
		"color": Color(1.0, 0.25, 0.15),
	},
	"brawl": {
		"id": "brawl",
		"title": "Brawl",
		"icon": "🔨",
		"description": "Nahkampf-Rausch! Nahkampfwaffen haben 50 % mehr Reichweite und halbe Abklingzeit.",
		"color": Color(0.95, 0.55, 0.25),
	},
}

# Zusatzzeilen mit Zahlen für den Tooltip (Lobby und HUD). Live-Werte wie
# Lama-Schaden pro Spieler liefert LevelModifierManager.get_live_tooltip_lines.
const DETAILS: Dictionary = {
	"cave": ["Kein Gummiwand-Rückstoß: Wer an den Rand fliegt, prallt an Fels."],
	"tnt_depot": ["Alle 10 s fallen 5 TNT-Kisten vom Himmel (mit Warnton)."],
	"wind": ["Alle 10 s eine Böe: 1,3 s anschwellen, 2,4 s volle Stärke.", "Volle Böe schiebt Spieler mit 230 px/s (Laufen: 300 px/s)."],
	"laser": ["Alle 10 s ein Laser quer über die Map.", "Treffer: 50 Schaden plus starker Rückstoß."],
	"bounty": ["Immer genau eine Münze im Level, nach dem Einsammeln erscheint die nächste.", "Rundenende: Wer die meisten Münzen hat, bekommt eine Extrakarte (bei Gleichstand alle)."],
	"heal_zone": ["Heilt 16 HP pro Sekunde, solange du im Kreis stehst."],
	"pinata": ["Rundenende: Wer den meisten Schaden am Lama gemacht hat (mehr als 5), bekommt eine Extrakarte."],
	"low_gravity": ["Schwerkraft ×0,45 für alle Spieler."],
	"floor_is_lava": ["Am Boden: 16 Schaden alle 0,5 s (32 pro Sekunde) plus Hochwurf."],
	"meteor_shower": ["Alle 12 s 3 Meteore.", "Bis zu 40 Schaden im Einschlag, nach außen weniger."],
	"ice_world": ["Kaum Bodenreibung: Bremsen und Wenden dauern deutlich länger."],
	"mini_pigs": ["Größe ×0,65, Laufgeschwindigkeit +25 %."],
	"double_damage": ["Schussschaden ×1,35 für alle."],
	"high_gravity": ["Schwerkraft ×1,6 für alle Spieler."],
	"speed_demon": ["Laufgeschwindigkeit ×1,3 für alle."],
	"air_jumps": ["+1 Sprung in der Luft (stapelt mit Karten)."],
	"regeneration": ["4 HP pro Sekunde für alle Lebenden."],
	"starting_shield": ["Bonusschild = 30 % der max. HP, z. B. 30 Schild bei 100 HP."],
	"crate_rain": ["Erste Welle nach 6 s, dann alle 24 s.", "Aufprall: bis zu 14 Schaden je Kistengröße, riesige Kisten treffen am härtesten.", "Kisten zerfallen nach 18 s."],
	"powerup_rain": ["Ca. 3 Powerups zusätzlich beim Levelaufbau."],
	"lava_flood": ["Zyklus 30 s: 11 s Ruhe (3 s Warnung), 7 s Anstieg, 5 s Halten, 7 s Absinken."],
	"zone": ["Schaden außerhalb pro Sekunde: Stufe 1: 6, Stufe 2: 10, Stufe 3: 14, Endkreis: 16.", "Jede Stufe: erst warten, dann schrumpfen (Warnton)."],
	"night": ["Nur ein kleiner Lichtkreis um jeden Spieler."],
	"ball_rain": ["Alle 4 s 5 Kugeln, höchstens 60 gleichzeitig."],
	"ball_hail": ["Erster Hagel nach 6 s, dann alle 16 s 24 Kugeln."],
	"hot_potato": ["Teufelsschuss: 8 Schaden, alle 1,2 s (wütend: alle 0,5 s, 1,5× schneller).", "Wütend-Phase: 5 s."],
	"brawl": ["Nahkampf-Reichweite ×1,5, Abklingzeit ×0,5."],
}

## Mehrzeiliger Tooltip: Titel, Beschreibung, Zahlen und optional Live-Werte.
static func tooltip_text(id: String, live_lines: Array = []) -> String:
	if not MODIFIERS.has(id):
		return ""
	var def: Dictionary = MODIFIERS[id]
	var lines: Array[String] = []
	lines.append("%s  %s" % [str(def.get("icon", "")), str(def.get("title", id)).to_upper()])
	lines.append(_wrap(str(def.get("description", "")), ""))
	var details: Array = DETAILS.get(id, [])
	if not details.is_empty():
		lines.append("")
		for d in details:
			lines.append(_wrap(str(d), "• "))
	if not live_lines.is_empty():
		lines.append("")
		lines.append("AKTUELL")
		for l in live_lines:
			lines.append("• " + str(l))
	return "\n".join(lines)

# Stabile Reihenfolge für UI, Loadouts und Netzwerk-Snapshots.
static func modifier_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in MODIFIERS.keys():
		ids.append(str(key))
	return ids

static func default_ids() -> Array[String]:
	return modifier_ids()

static func is_valid_id(id: String) -> bool:
	return MODIFIERS.has(id)

# Tooltips brechen nicht von selbst um: lange Zeilen an Wortgrenzen teilen.
const TOOLTIP_WRAP: int = 58

static func _wrap(text: String, bullet: String) -> String:
	var out: Array[String] = []
	var line := bullet
	var indent := " ".repeat(bullet.length() + 1) if not bullet.is_empty() else ""
	for word in text.split(" ", false):
		var base := bullet if out.is_empty() else indent
		if line.length() > base.length() and line.length() + 1 + word.length() > TOOLTIP_WRAP:
			out.append(line)
			line = indent + word
		elif line.length() > base.length():
			line += " " + word
		else:
			line += word
	out.append(line)
	return "\n".join(out)

