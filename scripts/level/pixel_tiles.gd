class_name PixelTiles
extends RefCounted

## Leicht pixelige Level-Kacheln (Stil "Feinschliff"), zur Laufzeit erzeugt.
## Jede Kachel hat 18 x 18 Texel und wird verdoppelt auf 36 px gezeichnet.
## Welche Seiten frei liegen (oben, unten, links, rechts) bestimmt, ob die
## Kachel eine Grasnarbe, eine dunkle Unterseite, Umrisse und runde Ecken
## bekommt. So entstehen aus den Rechteck-Plattformen weiche, verspielte
## Formen, ohne dass sich Kollision oder Layout ändern.
##
## Die Texturen werden pro Biom, Seitenmaske und Variante einmal gebaut und
## danach wiederverwendet. Kein Zufall aus dem Karten-Seed: Host und Clients
## bauen dieselbe Karte, auch wenn einer die klassische Grafik nutzt.

const TEX: int = 18
const SCALE: int = 2
const VARIANTS: int = 16
# Varianten ab hier tragen ein großes Merkmal (Stein, Knochen, Knopf, Chip ...).
const FEATURE_FROM: int = 12

const TOP: int = 1
const BOTTOM: int = 2
const LEFT: int = 4
const RIGHT: int = 8

## Biom-Paletten. body: dunkel/mittel/hell, cap: Schatten/mittel/hell/Glanz.
## motif: Muster im Inneren, speck: Farbe für Steinchen/Muster.
const BIOMES: Dictionary = {
	"forest": {
		"body": [Color("5c3a24"), Color("6f4730"), Color("82573a")],
		"speck": [Color("9b8676"), Color("4a2d1c")],
		"cap": [Color("2b6a33"), Color("3c8a3b"), Color("58ab44"), Color("8fd65c")],
		"motif": "dirt",
	},
	"meadow": {
		"body": [Color("6b4528"), Color("7f5632"), Color("94683d")],
		"speck": [Color("b09a82"), Color("553620")],
		"cap": [Color("3f9238"), Color("57b045"), Color("7ccf55"), Color("b5ec78")],
		"motif": "dirt",
	},
	"dusk": {
		"body": [Color("4e3030"), Color("603c38"), Color("744b42")],
		"speck": [Color("9a7d72"), Color("3a2222")],
		"cap": [Color("3d5a34"), Color("53743c"), Color("72944a"), Color("b0c56c")],
		"motif": "dirt",
	},
	"desert": {
		"body": [Color("a8703f"), Color("bd8550"), Color("cf9a62")],
		"speck": [Color("8c5a30"), Color("e0b27a")],
		"cap": [Color("caa05e"), Color("dcb571"), Color("ecca8a"), Color("fbe4b0")],
		"motif": "sandstone",
	},
	"frost": {
		"body": [Color("34617f"), Color("41779b"), Color("528db3")],
		"speck": [Color("a9dcf2"), Color("2a4f68")],
		"cap": [Color("8fb6d0"), Color("cfe4f2"), Color("eaf5fc"), Color("ffffff")],
		"motif": "ice",
	},
	"wool": {
		"body": [Color("bd6590"), Color("d17ba3"), Color("e294b8")],
		"speck": [Color("f6c9dc"), Color("a3527a")],
		"cap": [Color("c9a2c0"), Color("ead2e4"), Color("f8eaf3"), Color("ffffff")],
		"motif": "knit",
	},
	"foundry": {
		"body": [Color("1c2232"), Color("252d41"), Color("30394f")],
		"speck": [Color("56617a"), Color("12161f")],
		"cap": [Color("0d5a70"), Color("17a2bf"), Color("49e3fb"), Color("c8fbff")],
		"motif": "metal",
	},
	"circuit": {
		"body": [Color("0d3632"), Color("11443e"), Color("16544c")],
		"speck": [Color("d1aa45"), Color("0a2724")],
		"cap": [Color("16645a"), Color("238a7a"), Color("35bfa6"), Color("a2f6e3")],
		"motif": "pcb",
	},
}

## Zweites Körpermaterial je Biom, fleckweise über die Karte verteilt.
const ALT_BODY: Dictionary = {
	"forest": [Color("4d4a44"), Color("5f5b52"), Color("736e62")],
	"meadow": [Color("8a5a2e"), Color("a06a38"), Color("b67e48")],
	"dusk": [Color("463a44"), Color("574854"), Color("6a5866")],
	"desert": [Color("96583a"), Color("ab6846"), Color("c07a52")],
	"frost": [Color("2b5a8a"), Color("3a6fa6"), Color("4c86c0")],
	"wool": [Color("8f6ab8"), Color("a57fcc"), Color("ba96dc")],
	"foundry": [Color("2a2230"), Color("362c3e"), Color("44384e")],
	"circuit": [Color("12302e"), Color("183c3a"), Color("1e4a46")],
}

static var _cache: Dictionary = {}

## Biom aus Thema und Hintergrund-Variante des Levels.
static func biome_for(theme_id: String, variant: String) -> String:
	match theme_id:
		"frost":
			return "frost"
		"wool":
			return "wool"
		"neon":
			return "foundry"
		"platine":
			return "circuit"
	match variant:
		"desert", "meadow", "dusk":
			return variant
		"foundry":
			return "foundry"
		"circuit":
			return "circuit"
		"cave":
			return "frost"
		"clouds":
			return "wool"
	return "forest"

static func palette(biome: String) -> Dictionary:
	return BIOMES.get(biome, BIOMES["forest"])

## Farben für die LevelDepth-Seitenflächen: Körper und Oberseite.
static func depth_colors(biome: String) -> Array[Color]:
	var p := palette(biome)
	return [(p["body"] as Array)[1] as Color, (p["cap"] as Array)[1] as Color]

## Kachel für die Seitenmaske `mask` (TOP|BOTTOM|LEFT|RIGHT = frei).
## `variant` wählt eine von VARIANTS Mustervarianten.
## `alt`: zweites Material des Bioms (Flecken aus Lehm, Geröll, Blaueis ...).
static func tile(biome: String, mask: int, variant: int, alt: bool = false) -> Texture2D:
	var v := posmod(variant, VARIANTS)
	var key := "%s|%d|%d|%s" % [biome, mask, v, alt]
	if _cache.has(key):
		return _cache[key]
	var img := _build(biome, mask, v, alt)
	img.resize(TEX * SCALE, TEX * SCALE, Image.INTERPOLATE_NEAREST)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

static func hash01(x: int, y: int, s: int) -> float:
	var n: int = x * 374761393 + y * 668265263 + s * 982451653
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0

## Grobes Rauschen über Zellen (ca. 5 Zellen pro Fleck) für Material-
## und Helligkeitsflecken über die ganze Karte.
static func macro_noise(x: float, y: float, s: int) -> float:
	return _noise(x / 5.0, y / 4.0, s)

## Weiches Wertrauschen (für fleckige Körperfarbe).
static func _noise(x: float, y: float, s: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var fx := x - float(xi)
	var fy := y - float(yi)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := hash01(xi, yi, s)
	var b := hash01(xi + 1, yi, s)
	var c := hash01(xi, yi + 1, s)
	var d := hash01(xi + 1, yi + 1, s)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)

static func _build(biome: String, mask: int, v: int, alt: bool = false) -> Image:
	var p := palette(biome)
	var body: Array = p["body"]
	if alt:
		body = ALT_BODY.get(biome, body)
	var cap: Array = p["cap"]
	var speck: Array = p["speck"]
	var motif: String = p["motif"]
	var img := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
	var seed := v * 7919 + hash(biome) % 1000
	var top := mask & TOP != 0
	var bottom := mask & BOTTOM != 0
	var left := mask & LEFT != 0
	var right := mask & RIGHT != 0

	# 1. Körper: fleckige Grundfarbe in drei Stufen.
	for y in range(TEX):
		for x in range(TEX):
			var n := _noise(float(x) / 6.0, float(y) / 6.0, seed) * 0.82 + hash01(x, y, seed) * 0.18
			var col: Color = body[1]
			if n < 0.30:
				col = body[0]
			elif n > 0.72:
				col = body[2]
			img.set_pixel(x, y, col)

	# 2. Muster je Material.
	_motif(img, motif, speck, body, seed)
	if v >= FEATURE_FROM:
		_feature(img, motif, speck, body, v, seed)

	# 3. Grasnarbe / Sand / Schnee oben, mit welliger Unterkante.
	if top:
		for x in range(TEX):
			var depth := _cap_depth(motif, x, v, seed)
			for y in range(depth):
				var c: Color = cap[1]
				if y == 0:
					c = cap[3]
				elif y == 1:
					c = cap[2]
				elif y == depth - 1:
					c = cap[0]
				elif hash01(x, y, seed + 11) < 0.18:
					c = cap[2]
				img.set_pixel(x, y, c)
			# Einzelne Halme/Tropfen hängen tiefer in den Körper.
			if hash01(x, 9, seed) < 0.22:
				img.set_pixel(x, depth, cap[0])
		# Weicher Übergang unter der Narbe: leicht abgedunkelte Reihe.
	else:
		# Innen: oben ein Hauch Verdeckung durch die Kachel darüber.
		for x in range(TEX):
			img.set_pixel(x, 0, (img.get_pixel(x, 0) as Color).darkened(0.12))

	# 4. Unterseite dunkler (Umgebungsverdeckung).
	if bottom:
		for x in range(TEX):
			for y in range(TEX - 4, TEX):
				var f := float(y - (TEX - 5)) / 4.0
				img.set_pixel(x, y, (img.get_pixel(x, y) as Color).darkened(0.28 * f))

	# 5. Runde Ecken: oben klein, unten größer (verspielte Unterseite).
	var clear := Color(0, 0, 0, 0)
	var corner_top := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]
	var corner_bottom := [Vector2i(0, 17), Vector2i(1, 17), Vector2i(2, 17), Vector2i(3, 17), Vector2i(0, 16), Vector2i(1, 16), Vector2i(0, 15), Vector2i(0, 14)]
	if top and left:
		for c in corner_top:
			img.set_pixelv(c, clear)
	if top and right:
		for c in corner_top:
			img.set_pixel(TEX - 1 - c.x, c.y, clear)
	if bottom and left:
		for c in corner_bottom:
			img.set_pixelv(c, clear)
	if bottom and right:
		for c in corner_bottom:
			img.set_pixel(TEX - 1 - c.x, c.y, clear)

	# 6. Umriss an allen freien Kanten (auch entlang der runden Ecken).
	var outline := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
	outline.copy_from(img)
	for y in range(TEX):
		for x in range(TEX):
			if img.get_pixel(x, y).a < 0.5:
				continue
			if _is_edge(img, x, y, top, bottom, left, right):
				var c := img.get_pixel(x, y)
				outline.set_pixel(x, y, c.darkened(0.5))
	# Randlicht: Licht von oben links, die linke Kante wird einen Hauch heller.
	if left:
		for y in range(TEX):
			var x := 1
			if outline.get_pixel(x, y).a > 0.5 and not _is_edge(img, x, y, top, bottom, left, right):
				outline.set_pixel(x, y, (outline.get_pixel(x, y) as Color).lightened(0.12))
	return outline

## Dicke der Oberflächen-Schicht je Spalte: Gras zackig, Schnee und Wolle
## in runden Bögen, Sand in sanften Wellen, Metall und Platine gerade.
static func _cap_depth(motif: String, x: int, v: int, seed: int) -> int:
	match motif:
		"dirt":
			return 5 + int(hash01(x, 3, seed) * 3.0)
		"ice", "knit":
			var phase := float((x + v * 2) % 6) / 6.0
			return 5 + int(round(sin(phase * PI) * 2.5))
		"sandstone":
			return 4 + int(round(sin(float(x) * 0.7 + float(v)) * 1.2 + 0.6))
		"metal":
			return 3
		"pcb":
			return 2
	return 4

static func _is_edge(img: Image, x: int, y: int, top: bool, bottom: bool, left: bool, right: bool) -> bool:
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var nx: int = x + d.x
		var ny: int = y + d.y
		if nx < 0:
			if left:
				return true
		elif nx >= TEX:
			if right:
				return true
		elif ny < 0:
			if top:
				return true
		elif ny >= TEX:
			if bottom:
				return true
		elif img.get_pixel(nx, ny).a < 0.5:
			return true
	return false

## Großes Einzelmerkmal in seltenen Varianten.
static func _feature(img: Image, motif: String, speck: Array, body: Array, v: int, seed: int) -> void:
	var kind := v % 3
	var cx := 5 + int(hash01(v, 1, seed) * 7.0)
	var cy := 8 + int(hash01(v, 2, seed) * 5.0)
	match motif:
		"dirt":
			if kind == 0:
				# Großer Feldstein.
				var stone := Color("8d8a84")
				for y in range(-2, 3):
					for x in range(-3, 4):
						if absi(x) + absi(y) < 5:
							img.set_pixel(cx + x, cy + y, stone if y > -1 else stone.lightened(0.25))
				img.set_pixel(cx + 2, cy + 2, stone.darkened(0.35))
				img.set_pixel(cx + 3, cy + 1, stone.darkened(0.35))
			elif kind == 1:
				# Knochen.
				var bone := Color("efe6d2")
				for x in range(-3, 4):
					img.set_pixel(cx + x, cy, bone)
				for d in [Vector2i(-4, -1), Vector2i(-4, 1), Vector2i(4, -1), Vector2i(4, 1)]:
					img.set_pixel(cx + d.x, cy + d.y, bone)
			else:
				# Wurzel quer durch die Erde.
				var root := (body[0] as Color).darkened(0.35)
				var y := cy - 3
				for x in range(TEX):
					img.set_pixel(x, clampi(y, 5, TEX - 2), root)
					if hash01(x, 7, seed) < 0.3:
						y += 1 if hash01(x, 8, seed) < 0.5 else -1
		"sandstone":
			if kind == 0:
				# Versteinerte Schnecke.
				var shell := Color("e8c890")
				for a in range(10):
					var r := 1.0 + float(a) * 0.3
					var ang := float(a) * 0.9
					img.set_pixel(cx + int(round(cos(ang) * r)), cy + int(round(sin(ang) * r)), shell)
			else:
				for x in range(TEX):
					img.set_pixel(x, cy, (body[0] as Color).darkened(0.15))
					img.set_pixel(x, cy + 1, (body[2] as Color))
		"ice":
			# Eingefrorene Luftblasen / Kristall.
			for i in range(4):
				var bx := cx + int(hash01(i, 3, seed) * 5.0) - 2
				var by := cy + int(hash01(i, 4, seed) * 5.0) - 2
				img.set_pixel(bx, by, Color("e8f8ff"))
				img.set_pixel(bx + 1, by + 1, (speck[0] as Color))
		"knit":
			# Aufgenähter Knopf oder Flicken.
			var col: Color = [Color("ffd84a"), Color("7fd6ff"), Color("b6f08a")][kind]
			for y in range(-2, 3):
				for x in range(-2, 3):
					if absi(x) + absi(y) < 4:
						img.set_pixel(cx + x, cy + y, col)
			img.set_pixel(cx - 1, cy, col.darkened(0.5))
			img.set_pixel(cx + 1, cy, col.darkened(0.5))
		"metal":
			# Lüftungsgitter.
			for y in range(cy - 2, cy + 3):
				for x in range(cx - 3, cx + 4):
					img.set_pixel(x, y, (speck[1] as Color) if y % 2 == 0 else (body[2] as Color))
		"pcb":
			# Kleiner Chip mit Beinchen.
			for y in range(cy - 2, cy + 3):
				for x in range(cx - 3, cx + 4):
					img.set_pixel(x, y, Color("1a1a22"))
			for x in range(cx - 3, cx + 4, 2):
				img.set_pixel(x, cy - 3, (speck[0] as Color))
				img.set_pixel(x, cy + 3, (speck[0] as Color))
			img.set_pixel(cx - 2, cy - 1, Color("4a4a58"))

static func _motif(img: Image, motif: String, speck: Array, body: Array, seed: int) -> void:
	match motif:
		"dirt":
			# Kieselsteine (2x1 / 2x2) mit Glanzpunkt.
			var count := 2 + int(hash01(1, 1, seed) * 3.0)
			for i in range(count):
				var x := 1 + int(hash01(i, 5, seed) * 14.0)
				var y := 5 + int(hash01(i, 6, seed) * 11.0)
				var big := hash01(i, 7, seed) < 0.4
				img.set_pixel(x, y, speck[0])
				img.set_pixel(x + 1, y, speck[0])
				if big:
					img.set_pixel(x, y + 1, (speck[0] as Color).darkened(0.25))
					img.set_pixel(x + 1, y + 1, (speck[0] as Color).darkened(0.25))
				img.set_pixel(x, y - 1 if big else y, (speck[0] as Color).lightened(0.3))
			# Dunkle Krümel.
			for i in range(5):
				img.set_pixel(int(hash01(i, 8, seed) * 18.0), int(hash01(i, 9, seed) * 18.0), speck[1])
		"sandstone":
			# Versetzte Steinfugen.
			# Große Quader: Fuge unten dunkel, darüber eine helle Kante.
			var off := int(hash01(2, 2, seed) * 9.0)
			for y in [8, 17]:
				for x in range(TEX):
					img.set_pixel(x, y, speck[0])
					img.set_pixel(x, y - 7 if y == 17 else 0, (body[2] as Color).lightened(0.08))
			for row in range(2):
				var jx := (off + row * 9) % TEX
				for y in range(row * 9, row * 9 + 8):
					img.set_pixel(jx, y, speck[0])
					if jx + 1 < TEX:
						img.set_pixel(jx + 1, y, (body[2] as Color).lightened(0.08))
			for i in range(3):
				img.set_pixel(int(hash01(i, 3, seed) * 18.0), int(hash01(i, 4, seed) * 18.0), speck[1])
		"ice":
			# Helle Risse quer durchs Eis und Luftbläschen.
			var x := int(hash01(0, 1, seed) * 18.0)
			var y := 6
			for i in range(7):
				if x >= 0 and x < TEX and y < TEX and hash01(i, 9, seed) < 0.8:
					img.set_pixel(x, y, (speck[0] as Color).lerp(body[2], 0.45))
				x += 1 if hash01(i, 2, seed) < 0.5 else -1
				y += 1
			for i in range(3):
				img.set_pixel(int(hash01(i, 5, seed) * 16.0) + 1, 5 + int(hash01(i, 6, seed) * 11.0), (speck[0] as Color).lightened(0.4))
		"knit":
			# Strickmaschen: V-Muster in Spalten zu 3 Texeln.
			for y in range(TEX):
				for x in range(TEX):
					var cx := x % 3
					var cy := (y + (x / 3) % 2) % 3
					var base := img.get_pixel(x, y)
					if (cx == 0 and cy == 0) or (cx == 2 and cy == 0):
						img.set_pixel(x, y, base.darkened(0.14))
					elif cx == 1 and cy == 1:
						img.set_pixel(x, y, base.lightened(0.10))
		"metal":
			# Plattenfugen und Nieten.
			for x in range(TEX):
				img.set_pixel(x, 9, speck[1])
				img.set_pixel(x, 10, (body[2] as Color).lightened(0.08))
			for y in range(TEX):
				img.set_pixel(17, y, speck[1])
			for r in [Vector2i(2, 6), Vector2i(14, 6), Vector2i(2, 14), Vector2i(14, 14)]:
				img.set_pixelv(r, (speck[0] as Color).lightened(0.25))
				img.set_pixel(r.x + 1, r.y + 1, speck[1])
		"pcb":
			# Leiterbahnen mit Lötaugen.
			var gold: Color = speck[0]
			var ty := 6 + int(hash01(0, 2, seed) * 8.0)
			for x in range(TEX):
				img.set_pixel(x, ty, gold.darkened(0.25))
			var tx := 3 + int(hash01(1, 2, seed) * 12.0)
			for y in range(ty, TEX):
				img.set_pixel(tx, y, gold.darkened(0.25))
			if hash01(3, 3, seed) < 0.6:
				var px := 2 + int(hash01(4, 4, seed) * 13.0)
				var py := 5 + int(hash01(5, 5, seed) * 10.0)
				for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					img.set_pixel(px + d.x, py + d.y, gold)
