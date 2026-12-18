class_name ArenaMaps
extends RefCounted

# Arena-Karten als Zeichenraster (eine Zeile = eine Kachelreihe, Nord oben).
#   .  Boden
#   #  hohe Mauer (3 Bänder, 108 px) – nur mit sehr viel Sprungkraft erklimmbar
#   H  halbhohe Mauer (2 Bänder, 72 px)
#   c  niedrige Deckung (1 Band, 36 px) – überspringbar, man kann draufstehen
#   x  zerstörbare Kiste (1 Band)
#   S  Spawnpunkt (Boden)
#   p  Erhöhung, 1 Band (36 px) – Gelände mit Bodentextur oben, Felswand
#   P  Erhöhung, 2 Bänder (72 px)
#   T  Erhöhung, 3 Bänder (108 px)
#   =  Steg: Holzsteg von 72 bis 108 px, darunter kann man durchlaufen
#   o  Loch (Abgrund): kein Boden, wer hineinfällt oder gestoßen wird, stürzt
#      ab. Darunter sieht man den Hintergrund der Karte ("abyss").
#   > < ^ v  Rampe, steigt nach Osten / Westen / Norden / Süden. Eine Reihe
#      gleicher Rampenzeichen bildet eine Rampe: Sie beginnt auf der Höhe der
#      Zelle vor dem unteren Ende und endet auf der Höhe der Zelle hinter dem
#      oberen Ende (z. B. Boden -> P).
#
# Optional pro Karte:
#   "boosts": Booster-Felder [x0, y0, x1, y1, "e"|"w"|"n"|"s"] (Kachel-Rechteck,
#            Richtung des Schubs), siehe ArenaBoostPads.
#   "powerup_spots": [[x, y], ...] Powerup-Kisten im Wettrennen (Kachel), die
#            nach dem Einsammeln nachwachsen (ChallengeDirector).
#   "walls": schräge Wände [x1, y1, x2, y2, Höhenzeichen] in Kachel-Koordinaten
#            (Eckpunkte, 0..Breite / 0..Höhe), Höhe wie oben (#, H, c).
#   "abyss": lava | clouds | space – Hintergrund unter Löchern und um die
#            Karte (Parallax). Mit "abyss" hat die Karte keine Randmauer: der
#            Rand ist offen, außerhalb ist Abgrund ("edge": "wall" erzwingt
#            trotzdem die Mauer).
#   "floor_tex": grass | sand | cobble   "wall_tex": brick | rock
#   "cliff": Farbe der Felswände von Erhöhungen und Rampen
#   "top", "top_tex": Farbe/Textur der Oberseite von Erhöhungen
#            (32x32-Pixeltexturen aus ArenaTextures, gefärbt mit floor/wall)

const MAP_IDS: Array[String] = [
	"arena_hof", "arena_kistenlager", "arena_ruinen",
	"arena_steppe", "arena_marktplatz", "arena_canyon",
	"arena_plateau", "arena_stegwerk", "arena_rennstrecke",
	"arena_bergrennen", "arena_hafen", "arena_festung",
	"arena_lavainsel", "arena_wolkeninseln", "arena_sternenriff",
]

const BLOCK_HEIGHTS: Dictionary = {
	"#": 108.0,
	"H": 72.0,
	"c": 36.0,
	"x": 36.0,
	"p": 36.0,
	"P": 72.0,
	"T": 108.0,
	"=": 108.0,
}

# Unterkante von Blöcken mit Luft darunter (Stege). Sonst 0.
const BLOCK_BOTTOMS: Dictionary = {
	"=": 72.0,
}

# Geländeblöcke (Bodentextur oben, Felswand seitlich).
const TERRAIN_CHARS: String = "pPT"

# Loch / Abgrund.
const HOLE_CHAR: String = "o"
const ABYSS_KINDS: Array[String] = ["lava", "clouds", "space"]

const RAMP_DIRS: Dictionary = {
	">": Vector2i(1, 0),
	"<": Vector2i(-1, 0),
	"v": Vector2i(0, 1),
	"^": Vector2i(0, -1),
}

const MAPS: Dictionary = {
	"arena_lavainsel": {
		# Insel über einem Lavasee: kein Randwall, rundherum und in der Mitte
		# Abgrund. Wer hineingestoßen wird, verglüht.
		"name": "Lavainsel",
		"description": "Basaltinsel über dem Lavasee: offene Ränder, Lavaschlund in der Mitte, Deckung und ein kleines Plateau.",
		"abyss": "lava",
		"floor": Color(0.44, 0.38, 0.36),
		"wall": Color(0.36, 0.31, 0.3),
		"cliff": Color(0.32, 0.23, 0.2),
		"top": Color(0.5, 0.42, 0.37),
		"top_tex": "cobble",
		"accent": Color(1.0, 0.45, 0.15, 0.95),
		"floor_tex": "cobble",
		"wall_tex": "rock",
		"rows": [
			"oooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooo.......pppppp.......oooooooooooo",
			"oooooooooo.......x.pppppp.x.......oooooooooo",
			"oooooooo....S..................S....oooooooo",
			"ooooooo..............................ooooooo",
			"oooooo................................oooooo",
			"ooooo.........cc............cc.........ooooo",
			"oooo....ooo......................ooo....oooo",
			"oooo....ooo......................ooo....oooo",
			"ooo................oooooo................ooo",
			"ooo..S......H.....oooooooo.....H......S..ooo",
			"ooo...c........S..oooooooo..S........c...ooo",
			"ooo...c...........oooooooo...........c...ooo",
			"ooo.........H.....oooooooo.....H.........ooo",
			"ooo................oooooo................ooo",
			"oooo....ooo......................ooo....oooo",
			"ooooo...ooo......................ooo...ooooo",
			"oooooo........cc............cc........oooooo",
			"ooooooo..............................ooooooo",
			"ooooooooo....S................S....ooooooooo",
			"ooooooooooo......................ooooooooooo",
			"oooooooooooooo...x........x...oooooooooooooo",
			"oooooooooooooooo............oooooooooooooooo",
			"ooooooooooooooooo..........ooooooooooooooooo",
			"oooooooooooooooooooo....oooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooo",
		],
	},
	"arena_wolkeninseln": {
		# Schwebende Grasinseln über den Wolken, verbunden über schmale Lücken
		# zum Drüberspringen. In der Mitte ein Plateau mit Rampen.
		"name": "Wolkeninseln",
		"description": "Schwebende Inseln über den Wolken: Lücken zum Drüberspringen, Plateau in der Mitte, kein Randwall.",
		"abyss": "clouds",
		"floor": Color(0.46, 0.7, 0.38),
		"wall": Color(0.86, 0.83, 0.76),
		"cliff": Color(0.6, 0.5, 0.4),
		"top": Color(0.52, 0.76, 0.42),
		"top_tex": "grass",
		"accent": Color(1.0, 0.95, 0.6, 0.95),
		"floor_tex": "grass",
		"wall_tex": "brick",
		"rows": [
			"oooooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooo",
			"ooooooo...oooooooooooooooooooooooooooo...ooooooo",
			"ooooo......oooooooooooooooooooooooooo......ooooo",
			"oooo.........oooooooooooooooooooooo.........oooo",
			"ooo...........oooooooooooooooooooo...........ooo",
			"ooo..S.........oooooooooooooooooo.........S..ooo",
			"ooo............oooooooooooooooooo............ooo",
			"ooo......S.....oooo..........oooo.....S......ooo",
			"ooo...c.......ooo..............ooo.......c...ooo",
			"ooo...........o......vvvvvv......o...........ooo",
			"oooo..........o......vvvvvv......o..........oooo",
			"ooooooo..oooooooo....PPPPPP....oooooooo..ooooooo",
			"ooooooo..oooooooo....PPPPPP....oooooooo..ooooooo",
			"ooooooooooooooooo.c..PPPPPP..c.ooooooooooooooooo",
			"ooooooo..oooooooo....PPPPPP....oooooooo..ooooooo",
			"oooooo...oooooooo....^^^^^^....oooooooo...oooooo",
			"ooooo......o..o......^^^^^^......o..o......ooooo",
			"oooo..........o..................o..........oooo",
			"ooo...c........oo..............oo........c...ooo",
			"ooo......S.....oooo..........oooo.....S......ooo",
			"ooo............oooooooooooooooooo............ooo",
			"ooo..S........oooooooooooooooooooo........S..ooo",
			"oooo..........oooooooooooooooooooo..........oooo",
			"oooo.........oooooooooooooooooooooo.........oooo",
			"ooooo.......oooooooooooooooooooooooo.......ooooo",
			"oooooo...oooooooooooooooooooooooooooooo...oooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooo",
		],
	},
	"arena_sternenriff": {
		# Ringstation im All: Ring außen, Nabe in der Mitte, vier Speichen.
		# Zwischen Ring und Nabe nur Leere.
		"name": "Sternenriff",
		"description": "Ringstation im Weltraum: Ring, Nabe und vier Speichen über dem leeren All.",
		"abyss": "space",
		"floor": Color(0.5, 0.54, 0.62),
		"wall": Color(0.38, 0.42, 0.54),
		"cliff": Color(0.3, 0.32, 0.4),
		"top": Color(0.56, 0.6, 0.68),
		"top_tex": "cobble",
		"accent": Color(0.35, 0.9, 1.0, 0.95),
		"floor_tex": "cobble",
		"wall_tex": "brick",
		"rows": [
			"oooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooo",
			"ooooooooooooooo.....x....x.....ooooooooooooooo",
			"oooooooooooo......................oooooooooooo",
			"oooooooooo...#..................#...oooooooooo",
			"oooooooo.....#..................#.....oooooooo",
			"oooooooo..S........................S..oooooooo",
			"ooooooo...........oooo..oooo...........ooooooo",
			"ooooo..........ooooooo..ooooooo..........ooooo",
			"oooo..........oooooooo..oooooooo..........oooo",
			"oooo........oooooooooo..oooooooooo........oooo",
			"ooo..S.....ooooooooooo..ooooooooooo.....S..ooo",
			"ooo........ooooooooo......ooooooooo........ooo",
			"ooo.......ooooooooo........ooooooooo.......ooo",
			"ooo.c.................cc.................c.ooo",
			"ooo.c....................................c.ooo",
			"ooo.......ooooooooo........ooooooooo.......ooo",
			"ooo........ooooooooo......ooooooooo........ooo",
			"ooo..S.....ooooooooooo..ooooooooooo.....S..ooo",
			"oooo........oooooooooo..oooooooooo........oooo",
			"oooo..........oooooooo..oooooooo..........oooo",
			"ooooo..........ooooooo..ooooooo..........ooooo",
			"ooooooo...........oooo..oooo...........ooooooo",
			"oooooooo..S........................S..oooooooo",
			"oooooooo.....#..................#.....oooooooo",
			"oooooooooo...#..................#...oooooooooo",
			"oooooooooooo......................oooooooooooo",
			"ooooooooooooooo.....x....x.....ooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooo",
		],
	},
	"arena_bergrennen": {
		# Autoscroll durch eine Felsschlucht: über den Hügel (Rampen auf ein
		# Plateau) oder außen herum, dann über die Brücke zwischen zwei Türmen
		# oder unten durch, Slalom um Felsbuckel, zum Schluss drei Spuren.
		"name": "Bergrennen",
		"description": "Autoscroll: Hügel mit Rampen, Turmbrücke zum Drüber- oder Drunterlaufen, Felsbuckel-Slalom und drei Spuren.",
		"floor": Color(0.74, 0.62, 0.44),
		"wall": Color(0.58, 0.5, 0.44),
		"cliff": Color(0.55, 0.42, 0.32),
		"top": Color(0.7, 0.6, 0.42),
		"top_tex": "sand",
		"accent": Color(1.0, 0.62, 0.25, 0.95),
		"floor_tex": "sand",
		"wall_tex": "rock",
		"autoscroll": {"speed": 60.0, "delay": 2.0, "window": 40},
		"scroll_fields": [
			[50, 7, 8, "turbo"],
			[80, 1, 7, "reverse"], [80, 14, 7, "turbo"],
			[116, 1, 4, "reverse"],
			[138, 7, 8, "turbo"],
		],
		"rows": [
			"......................................................................................................................................................",
			"......................................................................................................................................................",
			"......................................................................................................................................................",
			"..................S........................................................................................pp.............pp..........................",
			"......S.......................c............................................................................pp...pp........pp..........................",
			"......................................................................................................pp...pp...pp...pp...pp......HHHHHHHHHHHHHHHHH...",
			"..............c.........................PPPPPPPPPPPPPPPPPPP...........................................pp...pp...pp...pp...pp......HHHHHHHHHHHHHHHHH...",
			"............................S...........PPPPPPPPPPPPPPPPPPP...........................................pp........pp...pp...............................",
			"....................................>>>>PPPPPPPPPPPPPPPPPPP<<<<.......TTTT..............TTTT..........pp.............pp...............................",
			"....................................>>>>PPPPPPPPPPPPPPPPPPP<<<<.>>>>>>TTTT==============TTTT<<<<<<....................................................",
			"............S...........c...........>>>>PPPPPPPPPPPPPPPPPPP<<<<.>>>>>>TTTT==============TTTT<<<<<<......#...................#...........x.....x.......",
			"....................................>>>>PPPPPPPPPPPPPPPPPPP<<<<.>>>>>>TTTT==============TTTT<<<<<<......pp........#....pp...............x.....x.......",
			"....................................>>>>PPPPPPPPPPPPPPPPPPP<<<<.>>>>>>TTTT==============TTTT<<<<<<......pp........pp...pp.............................",
			"..........S.........................>>>>PPPPPPPPPPPPPPPPPPP<<<<.......TTTT..............TTTT............pp...pp...pp...pp...pp........................",
			"......................S.................PPPPPPPPPPPPPPPPPPP.............................................pp...pp...pp...pp...pp........................",
			"..............c.........................PPPPPPPPPPPPPPPPPPP..................................................pp...pp........pp....HHHHHHHHHHHHHHHHH...",
			".............................................................................................................pp.............pp....HHHHHHHHHHHHHHHHH...",
			"......S.......................c.......................................................................................................................",
			"..................S...................................................................................................................................",
			"......................................................................................................................................................",
			"......................................................................................................................................................",
			"......................................................................................................................................................",
		],
	},
	"arena_hafen": {
		# Sechs Lagertürme, verbunden durch Holzstege in zwei Ebenen. Rampen
		# führen auf die Ecktürme, unten Kistenstapel am Kai.
		"name": "Hafen",
		"description": "Holzstege zwischen sechs Türmen, Rampen auf die Ecktürme, unten Kistenstapel zum Verstecken.",
		"floor": Color(0.55, 0.55, 0.58),
		"wall": Color(0.6, 0.5, 0.4),
		"cliff": Color(0.45, 0.4, 0.38),
		"top": Color(0.62, 0.48, 0.32),
		"top_tex": "wood",
		"accent": Color(0.35, 0.8, 1.0, 0.95),
		"floor_tex": "cobble",
		"wall_tex": "brick",
		"rows": [
			"........................................................",
			"........................................................",
			"........................................................",
			"...S..................S..........S..................S...",
			"........................................................",
			"..........................TTTT..........................",
			"......TTTT................TTTT................TTTT......",
			"......TTTT================TTTT================TTTT......",
			"......TTTT================TTTT================TTTT......",
			"......TTTT................TTTT................TTTT......",
			".......^^.................TTTT.................^^.......",
			".......^^..................==..................^^.......",
			".......^^.....S............==............S.....^^.......",
			".......^^..................==..................^^.......",
			".......^^..................==..................^^.......",
			".......^^......xx..........==..........xx......^^.......",
			"...............xx..........==..........xx...............",
			"..HH..............c........==.......................HH..",
			"..HH.......................==........c..............HH..",
			"....................xx.....==.....xx....................",
			".......vv...........x......==......x...........vv.......",
			".......vv....xx............==............xx....vv.......",
			".......vv..................==..................vv.......",
			".......vv.....S............==............S.....vv.......",
			".......vv..................==..................vv.......",
			".......vv.................TTTT.................vv.......",
			"......TTTT................TTTT................TTTT......",
			"......TTTT================TTTT================TTTT......",
			"......TTTT================TTTT================TTTT......",
			"......TTTT................TTTT................TTTT......",
			"..........................TTTT..........................",
			"........................................................",
			"...S..................S..........S..................S...",
			"........................................................",
			"........................................................",
			"........................................................",
		],
	},
	"arena_festung": {
		# Burg mit Wehrgang (72) und vier Toren, Rampen hinauf, Ecktürme.
		# In der Mitte ein Bergfried, Stege führen von dort zu den Mauern
		# (unten läuft man darunter durch).
		"name": "Festung",
		"description": "Burg mit begehbarem Wehrgang, vier Toren, Ecktürmen und einem Bergfried mit Stegen zu den Mauern.",
		"floor": Color(0.42, 0.6, 0.32),
		"wall": Color(0.62, 0.6, 0.56),
		"cliff": Color(0.56, 0.54, 0.5),
		"top": Color(0.6, 0.58, 0.55),
		"top_tex": "cobble",
		"accent": Color(1.0, 0.85, 0.35, 0.95),
		"floor_tex": "grass",
		"wall_tex": "brick",
		"rows": [
			"........................................................",
			"........................................................",
			"........................................................",
			"...S................................................S...",
			"........................................................",
			"........................................................",
			"........TTTPPPPPPPPPPPPPP......PPPPPPPPPPPPPPTTT........",
			"........TTTPPPPPPPPPPPPPP......PPPPPPPPPPPPPPTTT........",
			"........TTT.^^.............==.............^^.TTT........",
			"........PP..^^.............==.............^^..PP........",
			"........PP..^^.............==.............^^..PP........",
			"........PP..^^.............==.............^^..PP........",
			"........PP........c........==........c........PP........",
			"........PP.................==.................PP........",
			"........PP......x..........==.................PP........",
			"........PP............c..TTTTTT........S......PP........",
			".........................TTTTTT.........................",
			"..........===============TTTTTT===============..........",
			"..........===============TTTTTT===============..........",
			".........................TTTTTT.........................",
			"........PP......S........TTTTTT..c............PP........",
			"........PP.................==..........x......PP........",
			"........PP.................==.................PP........",
			"........PP........c........==........c........PP........",
			"........PP..vv.............==.............vv..PP........",
			"........PP..vv.............==.............vv..PP........",
			"........PP..vv.............==.............vv..PP........",
			"........TTT.vv.............==.............vv.TTT........",
			"........TTTPPPPPPPPPPPPPP......PPPPPPPPPPPPPPTTT........",
			"........TTTPPPPPPPPPPPPPP......PPPPPPPPPPPPPPTTT........",
			"........................................................",
			"........................................................",
			"...S................................................S...",
			"........................................................",
			"........................................................",
			"........................................................",
		],
	},
	"arena_rennstrecke": {
		# Autoscroll-Rennstrecke (siehe AutoScroll): Das Bild fährt nach Osten,
		# wer zurückfällt, gerät an die rote Energiewand. Die Strecke teilt sich
		# mehrmals kurz (Insel, Slalom, drei Spuren) und läuft wieder zusammen.
		# Turbo- und Umkehrfelder liegen jeweils auf einer der Spuren.
		"name": "Rennstrecke",
		"description": "Autoscroll: Das Bild fährt mit, wer zurückfällt, verbrennt an der roten Wand. Kurze Abzweigungen mit Turbo- und Umkehrfeldern.",
		"floor": Color(0.36, 0.38, 0.42),
		"wall": Color(0.85, 0.82, 0.78),
		"cliff": Color(0.5, 0.46, 0.42),
		"top": Color(0.42, 0.62, 0.32),
		"top_tex": "grass",
		"accent": Color(1.0, 0.55, 0.2, 0.95),
		"floor_tex": "cobble",
		"wall_tex": "brick",
		"autoscroll": {"speed": 62.0, "delay": 2.0, "window": 40},
		# [x, y, Höhe, Art]: Feld eine Kachel breit, quer über die Spur.
		"scroll_fields": [
			[53, 1, 6, "turbo"], [53, 15, 6, "reverse"],
			[96, 8, 6, "turbo"],
			[136, 1, 5, "reverse"], [136, 16, 5, "turbo"],
		],
		"rows": [
			"......................................................................................................................................................",
			"....................................................................##................................................................................",
			"....................................................................##................................................................................",
			"..................S.................................................##..................................................c...........x.......x.........",
			"......S.........................c...................................##................................................................................",
			"....................................................................##................HHHHHHHHHHHHHHHHHHHHH.....c.....................................",
			"..............c.....................................................##................HHHHHHHHHHHHHHHHHHHHH.....................#################.....",
			"............................S...............#TTTTTTTTTTTTTTTTT#.....##................HHHHHHHHHHHHHHHHHHHHH.....................#################.....",
			"............................................#TTTTTTTTTTTTTTTTT#.....##......................................................c...#################.....",
			"............................................#TTTTTTTTTTTTTTTTT#.....##......##..................................................#################.....",
			"............S...........c...................#TTTTTTTTTTTTTTTTT#.....##......##..............x.......x...............c...........#################.....",
			"........................c...................#TTTTTTTTTTTTTTTTT#.....##......##..............x.......x...............c...........#################.....",
			"............................................#TTTTTTTTTTTTTTTTT#.....##......##..................................................#################.....",
			"..........S.................................#TTTTTTTTTTTTTTTTT#.............##..............................................c...#################.....",
			"......................S.....................#TTTTTTTTTTTTTTTTT#.............##........HHHHHHHHHHHHHHHHHHHHH.....................#################.....",
			"..............c.............................................................##........HHHHHHHHHHHHHHHHHHHHH.....................#################.....",
			"............................................................................##........HHHHHHHHHHHHHHHHHHHHH.....c.....................................",
			"......S.........................c...........................................##........................................................................",
			"..................S.........................................................##..........................................c...........x.......x.........",
			"............................................................................##........................................................................",
			"............................................................................##........................................................................",
			"......................................................................................................................................................",
		],
	},
	"arena_rundkurs": {
		# Challenge "Wettrennen" (ChallengeDefs, nicht im normalen Kartenpool):
		# Rundkurs im Uhrzeigersinn um ein hohes Innenfeld. Oben Hürden zum
		# Drüberspringen, rechts Säulen-Slalom, unten eine Schikane, links ein
		# Kistenfeld. Die Tore (checkpoints, Kachel-Rechtecke x0, y0, x1, y1)
		# müssen der Reihe nach durchfahren werden, Tor 0 ist Start und Ziel.
		"name": "Rundkurs",
		"description": "Challenge Wettrennen: 3 Runden im Uhrzeigersinn um das Innenfeld.",
		"challenge_only": true,
		"floor": Color(0.36, 0.38, 0.42),
		"wall": Color(0.85, 0.82, 0.78),
		"cliff": Color(0.5, 0.46, 0.42),
		"top": Color(0.42, 0.62, 0.32),
		"top_tex": "grass",
		"accent": Color(1.0, 0.55, 0.2, 0.95),
		"floor_tex": "cobble",
		"wall_tex": "brick",
		"checkpoints": [[29, 0, 31, 10], [47, 16, 60, 18], [29, 24, 31, 34], [0, 16, 13, 18]],
		# Booster-Felder (ArenaBoostPads) auf jeder Geraden, Richtung = Fahrtrichtung.
		"boosts": [[14, 1, 18, 5, "e"], [46, 2, 50, 6, "e"], [52, 10, 56, 13, "s"], [40, 28, 44, 31, "w"], [1, 19, 5, 23, "n"]],
		# Powerup-Kisten (Kachel x, y), wachsen nach dem Einsammeln nach.
		"powerup_spots": [[38, 3], [38, 7], [52, 19], [55, 19], [20, 27], [20, 29], [6, 8], [9, 8]],
		"walls": [[0, 5, 5, 0, "#"], [55, 0, 60, 5, "#"], [0, 29, 5, 34, "#"], [55, 34, 60, 29, "#"]],
		"rows": [
			"............................................................",
			"....................................c.......................",
			"..................x.......S.........c.......................",
			"......................S.............c.......x...............",
			"...................S................c.......................",
			"..........................S.................................",
			"......................S..........x.......c..................",
			"..................x......................c..................",
			"..........................S..............c..................",
			".........................................c..................",
			".............HTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTH.............",
			".......x.....TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT.............",
			".............TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT...HH........",
			"...x.........TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT...HH........",
			".....c..x....TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT.............",
			".....c.......TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT........HH...",
			".............TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT........HH...",
			".............TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT.............",
			".............TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT.............",
			".....x.......TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT...HH........",
			".............TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT...HH........",
			"..........x..TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT.............",
			".............TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT........HH...",
			".............HTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTH........HH...",
			"..x...................................c.....................",
			"......................................c.....................",
			".................x....................c.....................",
			".................................HH...c.....................",
			".................................HH...c.....................",
			"........................c...................................",
			"........................c...................................",
			"....................x...c...................x...............",
			"........................c...................................",
			"........................c...................................",
		],
	},
	"arena_lavaschleife": {
		# Challenge "Wettrennen": Schleife im Uhrzeigersinn um einen Lavaschlund,
		# offener Rand. Oben hinter dem Start-Tor zwei Lavaspalten zum
		# Drüberspringen (eine mit schmaler Brücke), rechts eine schmale Brücke, unten teilt eine
		# Lavainsel die Strecke in zwei Spuren, links eine Spalte quer.
		"name": "Lavaschleife",
		"description": "Challenge Wettrennen: 3 Runden um den Lavaschlund, Spalten zum Drüberspringen und eine schmale Brücke.",
		"challenge_only": true,
		"abyss": "lava",
		"floor": Color(0.44, 0.38, 0.36),
		"wall": Color(0.36, 0.31, 0.3),
		"cliff": Color(0.32, 0.23, 0.2),
		"top": Color(0.5, 0.42, 0.37),
		"top_tex": "cobble",
		"accent": Color(1.0, 0.45, 0.15, 0.95),
		"floor_tex": "cobble",
		"wall_tex": "rock",
		"checkpoints": [[28, 2, 30, 10], [48, 14, 58, 16], [28, 24, 30, 32], [2, 18, 12, 20]],
		"boosts": [[8, 3, 12, 7, "e"], [51, 6, 55, 10, "s"], [51, 23, 55, 27, "w"], [40, 24, 44, 26, "w"], [3, 23, 7, 27, "n"]],
		"powerup_spots": [[31, 3], [31, 8], [52, 13], [53, 20], [22, 28], [40, 30], [7, 10], [9, 22]],
		"rows": [
			"oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooo............................o......o............oooooo",
			"ooooo.............S..S............o......o..x..........ooooo",
			"oooo...........S..................o..c...o..............oooo",
			"ooo...............S..S............o......................ooo",
			"oo................................o.......................oo",
			"oo................S..S............o..c...o................oo",
			"oo.............S..................o......o..x.............oo",
			"oo................................o......o................oo",
			"oo..........oooooooooooooooooooooooooooooooooooo..........oo",
			"oo..........oooooooooooooooooooooooooooooooooooo..........oo",
			"oo......x...ooooooooooooooooooooooooooooooooooooooo....ooooo",
			"oo..pp......ooooooooooooooooooooooooooooooooooooooo....ooooo",
			"oo..........ooooooooooooooooooooooooooooooooooooooo....ooooo",
			"oo..........ooooooooooooooooooooooooooooooooooooooo....ooooo",
			"ooooooooooooooooooooooooooooooooooooooooooooooooooo....ooooo",
			"oo..........ooooooooooooooooooooooooooooooooooooooo....ooooo",
			"oo..........ooooooooooooooooooooooooooooooooooooooo....ooooo",
			"oo.......c..ooooooooooooooooooooooooooooooooooooooo....ooooo",
			"oo..........ooooooooooooooooooooooooooooooooooooooo....ooooo",
			"oo...xx.....ooooooooooooooooooooooooooooooooooooooo....ooooo",
			"oo..........oooooooooooooooooooooooooooooooooooo..........oo",
			"oo..........oooooooooooooooooooooooooooooooooooo..........oo",
			"oo........................................................oo",
			"oo..................c.....................................oo",
			"oo.........................oooooooo.......................oo",
			"oo............x............oooooooo.......................oo",
			"ooo........................oooooooo.........x............ooo",
			"oooo.......................oooooooo.....................oooo",
			"ooooo...............c..................................ooooo",
			"oooooo................................................oooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo",
		],
	},
	"arena_wolkenacht": {
		# Challenge "Wettrennen": Acht aus zwei Wolkenringen. Links im
		# Uhrzeigersinn, rechts gegen den Uhrzeigersinn, beide Male geht es in
		# der Mitte über den Platz nach Süden. Lücken zum Drüberspringen auf
		# dem rechten Ring und links eine Reihe mit nur einer Kachel Brücke.
		"name": "Wolkenacht",
		"description": "Challenge Wettrennen: 3 Runden auf einer Acht über den Wolken, Lücken zum Drüberspringen, Kreuzung in der Mitte.",
		"challenge_only": true,
		"abyss": "clouds",
		"floor": Color(0.46, 0.7, 0.38),
		"wall": Color(0.86, 0.83, 0.76),
		"cliff": Color(0.6, 0.5, 0.4),
		"top": Color(0.52, 0.76, 0.42),
		"top_tex": "grass",
		"accent": Color(1.0, 0.95, 0.6, 0.95),
		"floor_tex": "grass",
		"wall_tex": "brick",
		"race_dir": "E",
		"checkpoints": [[17, 2, 19, 10], [43, 28, 45, 35], [52, 17, 59, 19], [42, 2, 44, 10], [16, 28, 18, 35], [1, 17, 9, 19]],
		"boosts": [[20, 4, 23, 7, "e"], [44, 29, 47, 32, "e"], [51, 10, 54, 13, "n"], [4, 10, 7, 13, "n"], [19, 29, 22, 32, "w"]],
		"powerup_spots": [[24, 5], [36, 5], [31, 22], [52, 25], [41, 30], [6, 20], [11, 29]],
		"rows": [
			"oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo",
			"ooooooooooooo.........oooooooooooooooo.........ooooooooooooooo",
			"ooooooooooo...S.S.......oooooooooooo...........o.ooooooooooooo",
			"ooooooooo...S.............oooooooo.............o...ooooooooooo",
			"oooooooo....x.S.S..........oooooo..............o....oooooooooo",
			"ooooooo...S.S...............oooo...............o.....ooooooooo",
			"oooooo........Sooooo.........oo.........ooooo..o......oooooooo",
			"ooooo.......ooooooooooo..............ooooooooooo.......ooooooo",
			"oooo.......ooooooooooooo............ooooooooooooo.......oooooo",
			"oooo......ooooooooooooooo..........ooooooooooooooo......oooooo",
			"ooo......ooooooooooooooooo........ooooooooooooooooo......ooooo",
			"ooo......ooooooooooooooooo........ooooooooooooooooo......ooooo",
			"ooo.....ooooooooooooooooooo......ooooooooooooooooooo.....ooooo",
			"ooo.....ooooooooooooooooooo......ooooooooooooooooooo.....ooooo",
			"oo......ooooooooooooooooooo......ooooooooooooooooooo......oooo",
			"oo......ooooooooooooooooooo......ooooooooooooooooooo.....ooooo",
			"oo......ooooooooooooooooooo......oooooooooooooooooooc.....oooo",
			"oo......ooooooooooooooooooo......ooooooooooooooooooo...c..oooo",
			"ooo.....ooooooooooooooooooo......ooooooooooooooooooo.....ooooo",
			"ooo.....ooooooooooooooooooo......ooooooooooooooooooo.....ooooo",
			"ooo......ooooooooooooooooo........ooooooooooooooooo......ooooo",
			"oooooooo.ooooooooooooooooo........ooooooooooooooooo......ooooo",
			"oooo......ooooooooooooooo..........ooooooooooooooo......oooooo",
			"oooo.......ooooooooooooo............ooooooooooooo.......oooooo",
			"ooooo.......ooooooooooo..............ooooooooooo.......ooooooo",
			"oooooo.........ooooo.........oo.........ooooo.........oooooooo",
			"ooooooo.....................oooo......o..............ooooooooo",
			"oooooooo...................oooooo.....o.............oooooooooo",
			"ooooooooo....c..........x.oooooooo....o............ooooooooooo",
			"ooooooooooo.............oooooooooooo..o..........ooooooooooooo",
			"ooooooooooooo.........ooooooooooooooooo........ooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo",
			"oooooooooooooooooooooooooooooooooooooooooooooooooooooooooooooo",
		],
	},
	"arena_baellebad": {
		# Challenge "Bällebad": Sechs Ecken (pens, Kachel-Rechtecke x0, y0, x1,
		# y1) mit niedrigen Mäuerchen. Spieler springen drüber, Bälle kommen
		# nur durch die Lücke zur Mitte hinein. Gezählt wird, was nach 60 s in
		# der eigenen Ecke liegt.
		"name": "Bällebad",
		"description": "Challenge Bällebad: Bälle in die eigene Ecke schieben und schießen.",
		"challenge_only": true,
		"floor": Color(0.32, 0.55, 0.78),
		"wall": Color(0.95, 0.9, 0.82),
		"cliff": Color(0.6, 0.55, 0.5),
		"accent": Color(1.0, 0.5, 0.7, 0.95),
		"floor_tex": "cobble",
		"wall_tex": "brick",
		"pens": [[0, 0, 9, 7], [39, 25, 48, 32], [39, 0, 48, 7], [0, 25, 9, 32], [20, 0, 28, 7], [20, 25, 28, 32]],
		"rows": [
			".........c.........c........c.........c.........",
			".........c.........c........c.........c.........",
			".........c.........c........c.........c.........",
			"...S.....c.........c...S....c.........c.....S...",
			"...................c........c...................",
			"...................c........c...................",
			"...................c........c...................",
			"cccccc................cccc................cccccc",
			"................................................",
			"................................................",
			"................................................",
			".......................HH.......................",
			".......................HH.......................",
			"................................................",
			"................................................",
			"..............HH.................HH.............",
			"..............HH.................HH.............",
			"................................................",
			"................................................",
			".......................HH.......................",
			".......................HH.......................",
			"................................................",
			"................................................",
			"................................................",
			"cccccc................cccc................cccccc",
			"...................c........c...................",
			"...................c........c...................",
			"...................c........c...................",
			"...S.....c.........c....S...c.........c.....S...",
			".........c.........c........c.........c.........",
			".........c.........c........c.........c.........",
			".........c.........c........c.........c.........",
		],
	},
	"arena_stegwerk": {
		"name": "Stegwerk",
		"description": "Fünf Türme, verbunden durch Holzstege. Rampen führen hinauf, unten läuft man unter den Stegen durch.",
		"floor": Color(0.66, 0.58, 0.44),
		"wall": Color(0.62, 0.56, 0.5),
		"cliff": Color(0.55, 0.5, 0.46),
		"top": Color(0.62, 0.6, 0.58),
		"top_tex": "cobble",
		"accent": Color(1.0, 0.6, 0.25, 0.95),
		"floor_tex": "sand",
		"wall_tex": "brick",
		"rows": [
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....S............................xx............................S....",
			"....................................................................",
			"............................S.......................................",
			"....................................................................",
			"..........TTTTTT....................................TTTTTT..........",
			"..........TTTTTT....................................TTTTTT..........",
			"..........TTTTTT====================================TTTTTT..........",
			"..........TTTTTT====================================TTTTTT..........",
			"....>>>>>>TTTTTT.................==.................TTTTTT<<<<<<....",
			"....>>>>>>TTTTTT.................==.................TTTTTT<<<<<<....",
			"............==...................==...................==............",
			"............==...................==...................==............",
			"............==........cc.........==.........cc........==............",
			"............==...................==...................==............",
			"............==...................==...................==............",
			"............==.................TTTTTT.................==............",
			"............==.................TTTTTT.................==............",
			"......x.....==...S..x.....c....TTTTTT....c.....x......==............",
			"............==......x.....c....TTTTTT....c.....x..S...==.....x......",
			"............==.................TTTTTT.................==............",
			"............==.................TTTTTT.................==............",
			"............==...................==...................==............",
			"............==...................==...................==............",
			"............==........cc.........==.........cc........==............",
			"............==...................==...................==............",
			"............==...................==...................==............",
			"....>>>>>>TTTTTT.................==.................TTTTTT<<<<<<....",
			"....>>>>>>TTTTTT.................==.................TTTTTT<<<<<<....",
			"..........TTTTTT====================================TTTTTT..........",
			"..........TTTTTT====================================TTTTTT..........",
			"..........TTTTTT....................................TTTTTT..........",
			"..........TTTTTT....................................TTTTTT..........",
			"....................................................................",
			".......................................S............................",
			"....................................................................",
			"....S............................xx............................S....",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
		],
	},
	"arena_plateau": {
		"name": "Hochplateau",
		"description": "Offene Wiese mit einem großen Plateau in der Mitte, vier Rampen hinauf und einer erhöhten Randplattform rundherum.",
		"floor": Color(0.44, 0.6, 0.32),
		"wall": Color(0.56, 0.52, 0.47),
		"cliff": Color(0.5, 0.42, 0.34),
		"accent": Color(0.6, 1.0, 0.45, 0.95),
		"floor_tex": "grass",
		"wall_tex": "rock",
		"rows": [
			"pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp",
			"pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp",
			"pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp",
			"ppp..............................................................ppp",
			"ppp..............................................................ppp",
			"ppp..............................................................ppp",
			"ppp...S..........................S...........................S...ppp",
			"ppp..............................................................ppp",
			"ppp..............................................................ppp",
			"ppp..............................................................ppp",
			"ppp.............................vvvv.............................ppp",
			"ppp.............................vvvv.............................ppp",
			"ppp.............................vvvv.............................ppp",
			"ppp.............................vvvv.............................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.................>>>>PPPPPPPPPPPPPPPPPPPP<<<<.................ppp",
			"ppp.................>>>>PPPPPPPPPPPPPPPPPPPP<<<<.................ppp",
			"ppp.......S.........>>>>PPPPPPPPPPPPPPPPPPPP<<<<.........S.......ppp",
			"ppp.................>>>>PPPPPPPPPPPPPPPPPPPP<<<<.................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.....................PPPPPPPPPPPPPPPPPPPP.....................ppp",
			"ppp.............................^^^^.............................ppp",
			"ppp.............................^^^^.............................ppp",
			"ppp.............................^^^^.............................ppp",
			"ppp.............................^^^^.............................ppp",
			"ppp..............................................................ppp",
			"ppp..............................................................ppp",
			"ppp..............................................................ppp",
			"ppp...S...........................S..........................S...ppp",
			"ppp..............................................................ppp",
			"ppp..............................................................ppp",
			"ppp..............................................................ppp",
			"pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp",
			"pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp",
			"pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp",
		],
	},
	"arena_steppe": {
		"name": "Weite Steppe",
		"description": "Große offene Wiese mit Felsgruppen, schrägen Mauerresten und viel Platz zum Ausweichen. Erdhügel lassen sich wegschießen.",
		"floor": Color(0.42, 0.58, 0.33),
		"wall": Color(0.6, 0.58, 0.54),
		"accent": Color(1.0, 0.8, 0.3, 0.95),
		"floor_tex": "grass",
		"wall_tex": "brick",
		"walls": [
			[10, 12, 14, 8, "H"],
			[10, 32, 14, 36, "H"],
			[58, 12, 54, 8, "H"],
			[58, 32, 54, 36, "H"],
			[22, 14, 27, 17, "c"],
			[22, 30, 27, 27, "c"],
			[46, 14, 41, 17, "c"],
			[46, 30, 41, 27, "c"],
			[30, 7, 33, 9, "H"],
			[30, 37, 33, 35, "H"],
			[38, 7, 35, 9, "H"],
			[38, 37, 35, 35, "H"],
		],
		"rock_mat": "earth",
		"rock_stamps": [
			[10.0, 8.0, 1.8, 2],
			[58.0, 8.0, 1.8, 2],
			[10.0, 36.0, 1.8, 2],
			[58.0, 36.0, 1.8, 2],
			[28.0, 22.0, 1.7, 2],
			[40.0, 22.0, 1.7, 2],
			[34.0, 15.0, 1.6, 1],
			[34.0, 29.0, 1.6, 1],
		],
		"rows": [
			"....................................................................",
			"....................................................................",
			".................................S..................................",
			"...S............................................................S...",
			"....................ccc.........cccc.........ccc....................",
			"................................cccc................................",
			"........cc................................................cc........",
			"........cc................................................cc........",
			"....................................................................",
			"....................................................................",
			"............................xx........xx............................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"...............##..................................##...............",
			"...............##..................................##...............",
			"....................................................................",
			"....................................................................",
			"....c..........................................................c....",
			"....c...................xx................xx...................c....",
			"....c..........................................................c....",
			"..S...............S..............##.................................",
			".................................##..............S...............S..",
			"....c..........................................................c....",
			"....c...................xx................xx...................c....",
			"....c..........................................................c....",
			"....................................................................",
			"....................................................................",
			"...............##..................................##...............",
			"...............##..................................##...............",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"............................xx........xx............................",
			"....................................................................",
			"....................................................................",
			"........cc................................................cc........",
			"........cc................................................cc........",
			"................................cccc................................",
			"....................ccc.........cccc.........ccc....................",
			"...S............................................................S...",
			"..................................S.................................",
			"....................................................................",
			"....................................................................",
		],
	},
	"arena_marktplatz": {
		"name": "Marktplatz",
		"description": "Gepflasterter Platz mit einer schrägen Mauerraute in der Mitte und Marktständen aus Kisten. Granitbrocken lassen sich zerschießen.",
		"floor": Color(0.62, 0.6, 0.58),
		"wall": Color(0.7, 0.45, 0.35),
		"accent": Color(0.4, 0.9, 1.0, 0.95),
		"floor_tex": "cobble",
		"wall_tex": "brick",
		"walls": [
			[22, 22, 29, 15, "#"],
			[22, 22, 29, 29, "#"],
			[46, 22, 39, 15, "#"],
			[46, 22, 39, 29, "#"],
			[32, 12, 34, 10, "H"],
			[32, 32, 34, 34, "H"],
			[36, 12, 34, 10, "H"],
			[36, 32, 34, 34, "H"],
		],
		"rock_mat": "granite",
		"rock_stamps": [
			[16.0, 9.0, 1.8, 2],
			[52.0, 9.0, 1.8, 2],
			[16.0, 35.0, 1.8, 2],
			[52.0, 35.0, 1.8, 2],
			[19.5, 22.0, 1.5, 3],
			[48.5, 22.0, 1.5, 3],
			[6.0, 22.0, 1.4, 1],
			[62.0, 22.0, 1.4, 1],
		],
		"rows": [
			"....................................................................",
			".................................S..................................",
			"....................................................................",
			"...S............................................................S...",
			"....cc................xxx...................xxx...............cc....",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"............xxx.......................................xxx...........",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"......##....................................................##......",
			"......##..................cc............cc..................##......",
			"....................................................................",
			".................................S..................................",
			"....................................................................",
			"....................................................................",
			"................cc................................cc................",
			".S...............................HH.................................",
			".................................HH...............................S.",
			"................cc................................cc................",
			"....................................................................",
			"....................................................................",
			"..................................S.................................",
			"....................................................................",
			"......##..................cc............cc..................##......",
			"......##....................................................##......",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"............xxx.......................................xxx...........",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....cc................xxx...................xxx...............cc....",
			"...S............................................................S...",
			"....................................................................",
			"..................................S.................................",
			"....................................................................",
		],
	},
	"arena_canyon": {
		"name": "Canyon",
		"description": "Weite Sandfläche mit langen schrägen Felswänden, offene Mitte und zerschießbaren Sandsteinbuckeln.",
		"floor": Color(0.86, 0.72, 0.46),
		"wall": Color(0.72, 0.48, 0.32),
		"accent": Color(1.0, 0.4, 0.3, 0.95),
		"floor_tex": "sand",
		"wall_tex": "rock",
		"rock_mat": "sandstone",
		"rock_stamps": [
			[34.0, 15.0, 2.2, 2], [34.0, 29.0, 2.2, 2],
			[22.5, 22.0, 1.9, 3], [45.5, 22.0, 1.9, 3],
			[8.5, 22.0, 1.5, 1], [59.5, 22.0, 1.5, 1],
			[16.0, 12.5, 1.8, 2], [52.0, 12.5, 1.8, 2], [16.0, 31.5, 1.8, 2], [52.0, 31.5, 1.8, 2],
		],
		"walls": [
			[6, 10, 18, 4, "#"],
			[6, 34, 18, 40, "#"],
			[62, 10, 50, 4, "#"],
			[62, 34, 50, 40, "#"],
			[6, 10, 10, 16, "#"],
			[6, 34, 10, 28, "#"],
			[62, 10, 58, 16, "#"],
			[62, 34, 58, 28, "#"],
			[24, 8, 30, 14, "H"],
			[24, 36, 30, 30, "H"],
			[44, 8, 38, 14, "H"],
			[44, 36, 38, 30, "H"],
			[14, 22, 20, 18, "c"],
			[14, 22, 20, 26, "c"],
			[54, 22, 48, 18, "c"],
			[54, 22, 48, 26, "c"],
		],
		"rows": [
			"....................................................................",
			"....................................................................",
			"..S..............................................................S..",
			"...............................##..##...............................",
			"...............................##..##...............................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			".................................S..................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"...............................................S....................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"............xx........................................xx............",
			"....................................................................",
			"....................................................................",
			"..........................xx....cccc....xx..........................",
			"..........................xx....c##c....xx.......................S..",
			"..S.......................xx....c##c....xx..........................",
			"..........................xx....cccc....xx..........................",
			"....................................................................",
			"....................................................................",
			"............xx........................................xx............",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....................S...............................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"..................................S.................................",
			"....................................................................",
			"....................................................................",
			"....................................................................",
			"...............................##..##...............................",
			"...............................##..##...............................",
			"..S..............................................................S..",
			"....................................................................",
			"....................................................................",
		],
	},
	"arena_hof": {
		"name": "Burghof",
		"description": "Steinsäulen, ein Brunnenblock in der Mitte und niedrige Mäuerchen zum Drüberspringen.",
		"floor": Color(0.42, 0.62, 0.32),
		"wall": Color(0.62, 0.6, 0.56),
		"accent": Color(1.0, 0.75, 0.3, 0.95),
		"floor_tex": "grass",
		"wall_tex": "brick",
		"rows": [
			"..................................",
			".........xx.....S......xx.........",
			"..S............H..H............S..",
			"...............H..H...............",
			"......##.......H..H.......##......",
			"......##..................##......",
			".............x......x.............",
			"..................................",
			".....x......................x.....",
			"...........cc..####..cc...........",
			"..ccc..........####..........cccS.",
			".Sccc..........####..........ccc..",
			"...........cc..####..cc...........",
			".....x......................x.....",
			"..................................",
			".............x......x.............",
			"......##..................##......",
			"......##.......H..H.......##......",
			"...............H..H...............",
			"..S............H..H............S..",
			".........xx......S.....xx.........",
			"..................................",
		],
	},
	"arena_kistenlager": {
		"name": "Kistenlager",
		"description": "Reihen zerstörbarer Kisten: Wer schießt, macht sich den Weg frei.",
		"floor": Color(0.55, 0.5, 0.42),
		"wall": Color(0.45, 0.42, 0.4),
		"accent": Color(0.3, 0.85, 1.0, 0.95),
		"floor_tex": "cobble",
		"wall_tex": "brick",
		"rows": [
			"..................................",
			".S..............................S.",
			"................S.................",
			"....xx...xx...xx...xx...xx...xx...",
			"..................................",
			".cc......#..............#......cc.",
			".........#..............#.........",
			"..................................",
			"....xx...xx...xx...xx...xx...xx...",
			"..................................",
			".S............H.cc.H..............",
			"..............H.cc.H............S.",
			"..................................",
			"....xx...xx...xx...xx...xx...xx...",
			"..................................",
			".........#..............#.........",
			".cc......#..............#......cc.",
			"..................................",
			"....xx...xx...xx...xx...xx...xx...",
			".................S................",
			".S..............................S.",
			"..................................",
		],
	},
	"arena_ruinen": {
		"name": "Ruinen",
		"description": "Lange Mauerzüge, Gänge und eine Säule in der Mitte.",
		"floor": Color(0.78, 0.68, 0.46),
		"wall": Color(0.7, 0.58, 0.42),
		"accent": Color(1.0, 0.35, 0.55, 0.95),
		"floor_tex": "sand",
		"wall_tex": "brick",
		"rows": [
			"..................................",
			".S..............S...............S.",
			"..................................",
			".....#######.........xxxx...H.....",
			".....#......................H.....",
			".....#......................H.....",
			".....#......................H.....",
			".....#......cccccccccc......H.....",
			".....#............................",
			"................##................",
			"........HH...x..##..x...HH.....S..",
			"..S.....HH...x..##..x...HH........",
			"................##................",
			"............................#.....",
			".....H......cccccccccc......#.....",
			".....H......................#.....",
			".....H......................#.....",
			".....H......................#.....",
			".....H...xxxx.........#######.....",
			"..................................",
			".S...............S..............S.",
			"..................................",
		],
	},
}

# Eigene Karten aus dem Karteneditor (user://arena_maps/*.json) und Karten,
# die der Host online geschickt hat. id -> Kartendaten wie in MAPS.
const CUSTOM_DIR: String = "user://arena_maps"
const CUSTOM_PREFIX: String = "arena_custom_"
const COLOR_KEYS: Array[String] = ["floor", "wall", "cliff", "top", "accent"]
static var custom: Dictionary = {}
static var _custom_loaded: bool = false
## Karte des Horden-Modus (nicht im normalen Arena-Pool).
const HORDE_MAP_ID: String = "arena_wildnis"
## Editor-Test: Solange gesetzt, spielt jede Runde auf dieser Karte.
static var test_map_id: String = ""

static func is_arena_map(map_id: String) -> bool:
	_ensure_custom()
	return MAPS.has(map_id) or custom.has(map_id) or is_horde_map(map_id)

static func is_custom(map_id: String) -> bool:
	_ensure_custom()
	return custom.has(map_id)

static func get_map(map_id: String) -> Dictionary:
	_ensure_custom()
	if MAPS.has(map_id):
		return MAPS[map_id]
	if is_horde_map(map_id):
		return horde_map(map_id)
	return custom.get(map_id, {})

## Hintergrund unter Löchern/um die Karte: "lava", "clouds", "space" oder
## leer (klassische Karte mit Randmauer, keine Löcher).
static func abyss_kind(data: Dictionary) -> String:
	var kind := str(data.get("abyss", ""))
	if ABYSS_KINDS.has(kind):
		return kind
	for r in data.get("rows", []):
		if str(r).contains(HOLE_CHAR):
			return "space"
	return ""

## Offener Rand (keine Randmauer, außerhalb Abgrund): Karten mit "abyss".
static func has_open_edge(data: Dictionary) -> bool:
	if not ABYSS_KINDS.has(str(data.get("abyss", ""))):
		return false
	return str(data.get("edge", "open")) != "wall"

static func display_name(map_id: String) -> String:
	return str(get_map(map_id).get("name", map_id))

## Zufällige Arena-Karte, deterministisch aus dem Runden-Seed. Eigene Karten
## mit "in_pool" kommen dazu (nur der Host würfelt, Clients bekommen die id).
static func pick_random(level_seed: int) -> String:
	if not test_map_id.is_empty() and is_arena_map(test_map_id):
		return test_map_id
	var pool: Array[String] = MAP_IDS.duplicate()
	for id in custom_ids():
		if bool(custom[id].get("in_pool", false)):
			pool.append(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = maxi(1, level_seed)
	return pool[rng.randi() % pool.size()]

static func custom_ids() -> Array[String]:
	_ensure_custom()
	var ids: Array[String] = []
	for id in custom.keys():
		ids.append(str(id))
	ids.sort()
	return ids

static func _ensure_custom() -> void:
	if _custom_loaded:
		return
	_custom_loaded = true
	var dir := DirAccess.open(CUSTOM_DIR)
	if dir == null:
		return
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var text := FileAccess.get_file_as_string(CUSTOM_DIR + "/" + f)
		var data := from_json(text)
		if data.is_empty():
			continue
		custom[CUSTOM_PREFIX + f.get_basename()] = data

## Neue id aus einem Namen (Kleinbuchstaben, Ziffern, _).
static func make_custom_id(map_name: String) -> String:
	var slug := ""
	for ch in map_name.to_lower().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss"):
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			slug += ch
		elif not slug.ends_with("_"):
			slug += "_"
	slug = slug.strip_edges().trim_prefix("_").trim_suffix("_")
	if slug.is_empty():
		slug = "karte"
	return CUSTOM_PREFIX + slug.left(40)

static func save_custom(map_id: String, data: Dictionary) -> Error:
	_ensure_custom()
	DirAccess.make_dir_recursive_absolute(CUSTOM_DIR)
	var f := FileAccess.open(CUSTOM_DIR + "/" + map_id.trim_prefix(CUSTOM_PREFIX) + ".json", FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_json(data))
	f.close()
	custom[map_id] = data.duplicate(true)
	return OK

static func delete_custom(map_id: String) -> void:
	_ensure_custom()
	custom.erase(map_id)
	DirAccess.remove_absolute(CUSTOM_DIR + "/" + map_id.trim_prefix(CUSTOM_PREFIX) + ".json")

## Online: Karte des Hosts für diese Sitzung übernehmen (nicht gespeichert).
static func register_remote(map_id: String, json_text: String) -> void:
	_ensure_custom()
	var data := from_json(json_text)
	if not data.is_empty():
		custom[map_id] = data

static func to_json(data: Dictionary) -> String:
	var out := {}
	for k in data.keys():
		var v = data[k]
		out[k] = ("#" + (v as Color).to_html(true)) if v is Color else v
	return JSON.stringify(out, "\t")

static func from_json(text: String) -> Dictionary:
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {}
	var data: Dictionary = parsed
	for k in COLOR_KEYS:
		if data.get(k) is String:
			data[k] = Color.html(str(data[k]))
	# Wände: Zahlen aus JSON sind float, Zeichen bleiben String.
	var rows: Array = []
	for r in data.get("rows", []):
		rows.append(str(r))
	data["rows"] = rows
	if rows.is_empty():
		return {}
	return data


## Karten des Horden-Modus. Jede wird aus einem festen Seed erzeugt, damit
## Host und Clients dieselbe Karte bauen. Nur hohe Hindernisse (#, H) und
## zerstörbare Kisten (x), damit man sich nicht dauerhaft auf eine niedrige
## Deckung retten kann. HordeDefs.STAGE_MAPS legt die Reihenfolge fest.
const HORDE_MAP_SPECS: Dictionary = {
	"arena_wildnis": {
		"name": "Wildnis", "description": "Weite Wildnis für die Horden-Jagd.",
		"w": 110, "h": 80, "seed": 7741, "rocks": 46, "walls": 18, "crates": 0,
		"floor": Color(0.4, 0.56, 0.3), "wall": Color(0.55, 0.53, 0.5),
		"accent": Color(1.0, 0.55, 0.3, 0.95), "floor_tex": "grass", "wall_tex": "rock",
	},
	"arena_horde_steppe": {
		"name": "Dürresteppe", "description": "Trockene Steppe mit Felsnadeln und Viehgattern.",
		"w": 120, "h": 84, "seed": 9182, "rocks": 30, "walls": 30, "crates": 14,
		"floor": Color(0.74, 0.6, 0.36), "wall": Color(0.62, 0.42, 0.3),
		"accent": Color(1.0, 0.7, 0.3, 0.95), "floor_tex": "sand", "wall_tex": "rock",
	},
	"arena_horde_treibjagd": {
		"name": "Treibjagd", "description": "Lange Strecke: Die Feuerwalze treibt alle nach Osten.",
		"w": 240, "h": 44, "seed": 5507, "rocks": 70, "walls": 26, "crates": 20,
		"floor": Color(0.36, 0.48, 0.26), "wall": Color(0.45, 0.4, 0.34),
		"accent": Color(1.0, 0.45, 0.2, 0.95), "floor_tex": "grass", "wall_tex": "rock",
		"start": "west", "scroll": {"speed": 40.0, "delay": 6.0, "end_room": 1900.0},
	},
	"arena_horde_ruinen": {
		"name": "Burgruinen", "description": "Zerfallene Mauern, Kistenlager, letzter Halt vor dem Endboss.",
		"w": 110, "h": 80, "seed": 3319, "rocks": 12, "walls": 44, "crates": 40,
		"floor": Color(0.66, 0.6, 0.5), "wall": Color(0.58, 0.5, 0.44),
		"accent": Color(0.8, 0.5, 1.0, 0.95), "floor_tex": "cobble", "wall_tex": "brick",
	},
}
static var _horde_maps: Dictionary = {}

static func is_horde_map(map_id: String) -> bool:
	return HORDE_MAP_SPECS.has(map_id) or HordeLevelMaps.MAPS.has(map_id)

static func horde_map(map_id: String = HORDE_MAP_ID) -> Dictionary:
	if _horde_maps.has(map_id):
		return _horde_maps[map_id]
	var spec: Dictionary = HordeLevelMaps.MAPS[map_id] if HordeLevelMaps.MAPS.has(map_id) \
			else HORDE_MAP_SPECS.get(map_id, HORDE_MAP_SPECS[HORDE_MAP_ID])
	# Handgebaute Horden-Karte (z. B. mit Höhenebenen): Zeilen direkt nehmen.
	if spec.has("rows"):
		_horde_maps[map_id] = spec
		return spec
	var w := int(spec["w"])
	var h := int(spec["h"])
	var grid: Array = []
	for y in range(h):
		var row: Array = []
		row.resize(w)
		row.fill(".")
		grid.append(row)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec["seed"])
	var west := str(spec.get("start", "")) == "west"
	var cx := 9 if west else w / 2
	var cy := h / 2
	var free_zone := func(x: int, y: int) -> bool:
		return absi(x - cx) < 9 and absi(y - cy) < 7
	# Felsgruppen
	for i in range(int(spec["rocks"])):
		var fx := rng.randi_range(4, w - 5)
		var fy := rng.randi_range(4, h - 5)
		var r := rng.randf_range(0.8, 2.3)
		for oy in range(-3, 4):
			for ox in range(-3, 4):
				var x := fx + ox
				var y := fy + oy
				if x < 2 or y < 2 or x >= w - 2 or y >= h - 2 or free_zone.call(x, y):
					continue
				if Vector2(ox, oy * 1.2).length() <= r + rng.randf_range(-0.3, 0.3):
					grid[y][x] = "#"
	# Mauerreste (gerade Stücke mit Lücken)
	for i in range(int(spec["walls"])):
		var mx := rng.randi_range(6, w - 12)
		var my := rng.randi_range(6, h - 12)
		var horizontal := rng.randf() < 0.5
		var length := rng.randi_range(4, 9)
		for k in range(length):
			if rng.randf() < 0.18:
				continue
			var x := mx + (k if horizontal else 0)
			var y := my + (0 if horizontal else k)
			if x < 2 or y < 2 or x >= w - 2 or y >= h - 2 or free_zone.call(x, y):
				continue
			grid[y][x] = "H"
	# Kistenstapel (zerstörbar)
	for i in range(int(spec["crates"])):
		var kx := rng.randi_range(4, w - 6)
		var ky := rng.randi_range(4, h - 6)
		for oy in range(rng.randi_range(1, 2)):
			for ox in range(rng.randi_range(1, 3)):
				var x := kx + ox
				var y := ky + oy
				if free_zone.call(x, y) or grid[y][x] != ".":
					continue
				grid[y][x] = "x"
	# Spawnpunkte dicht beisammen (Koop: alle starten zusammen).
	for o in [Vector2i(-2, -1), Vector2i(2, -1), Vector2i(-2, 1), Vector2i(2, 1), Vector2i(0, -2), Vector2i(0, 2)]:
		grid[cy + o.y][cx + o.x] = "S"
	var rows: Array = []
	for y in range(h):
		rows.append("".join(PackedStringArray(grid[y])))
	var data := {
		"name": spec["name"],
		"description": spec["description"],
		"floor": spec["floor"],
		"wall": spec["wall"],
		"accent": spec["accent"],
		"floor_tex": spec["floor_tex"],
		"wall_tex": spec["wall_tex"],
		"rows": rows,
	}
	if spec.has("scroll"):
		data["scroll"] = spec["scroll"]
	_horde_maps[map_id] = data
	return data

# --- Wettrennen (Challenge "race") ---------------------------------------------
# Jede Arena-Karte mit mindestens 2 Toren ("checkpoints", Kachel-Rechtecke
# [x0, y0, x1, y1], Tor 0 = Start/Ziel) ist eine Rennstrecke. Eigene Karten aus
# dem Karteneditor mit "race": true ersetzen den Standard-Rundkurs. Optional
# "race_dir" ("E"/"W"/"N"/"S"): Richtung des Startpfeils, sonst automatisch.

const RACE_DIRS: Dictionary = {"E": Vector2.RIGHT, "W": Vector2.LEFT, "N": Vector2.UP, "S": Vector2.DOWN}
const RACE_DEFAULT_MAP: String = "arena_rundkurs"
## Eingebaute Rennstrecken (Jochen 2026-12-14: mehr Strecken, auch mit Löchern).
const RACE_BUILTIN_MAPS: Array[String] = ["arena_rundkurs", "arena_lavaschleife", "arena_wolkenacht"]

static func is_race_data(data: Dictionary) -> bool:
	return (data.get("checkpoints", []) as Array).size() >= 2

static func is_race_map(map_id: String) -> bool:
	return is_arena_map(map_id) and is_race_data(get_map(map_id))

## Karten für das Wettrennen: Editor-Test auf einer Rennstrecke spielt nur
## diese, sonst die eingebauten Strecken plus eigene Karten mit "race": true.
static func race_map_ids() -> Array[String]:
	var ids: Array[String] = []
	if not test_map_id.is_empty() and is_race_map(test_map_id):
		ids.append(test_map_id)
		return ids
	for id in RACE_BUILTIN_MAPS:
		if is_race_map(id):
			ids.append(id)
	for id in custom_ids():
		if id.begins_with("__"):
			continue
		if bool(custom[id].get("race", false)) and is_race_data(custom[id]):
			ids.append(id)
	if ids.is_empty():
		ids.append(RACE_DEFAULT_MAP)
	return ids

static func _race_rect(r: Array) -> Rect2:
	var a := Vector2(float(r[0]), float(r[1]))
	var b := Vector2(float(r[2]), float(r[3]))
	return Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())

## Laufrichtung am Start (Einheitsvektor, Kachel- und Weltachsen gleich).
## Automatisch: quer durch das schmale Start-Tor, zur Seite, auf der Tor 1 liegt.
static func race_start_dir(data: Dictionary) -> Vector2:
	var forced := str(data.get("race_dir", "")).to_upper()
	if RACE_DIRS.has(forced):
		return RACE_DIRS[forced]
	var cps: Array = data.get("checkpoints", [])
	if cps.is_empty():
		return Vector2.RIGHT
	var start := _race_rect(cps[0])
	var nxt := _race_rect(cps[1]) if cps.size() > 1 else Rect2(start.get_center() + Vector2.RIGHT, Vector2.ZERO)
	var d := nxt.get_center() - start.get_center()
	if start.size.x <= start.size.y:
		return Vector2.RIGHT if d.x >= 0.0 else Vector2.LEFT
	return Vector2.DOWN if d.y >= 0.0 else Vector2.UP
