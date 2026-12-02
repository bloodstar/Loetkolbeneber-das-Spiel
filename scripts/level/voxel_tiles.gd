extends RefCounted

const VoxelBake := preload("res://scripts/level/voxel_bake.gd")

## Level-Kacheln im Stil "Voxel-Diorama": Jede 36-px-Kachel besteht aus
## 6 x 6 kleinen Würfeln (je 6 px). Die Farben kommen aus denselben Biom-
## Paletten wie die Pixel-Kacheln (PixelTiles), gezeichnet wird über
## VoxelBake (Fasen, helle Deckflächen, Würfel-Schwankung).
##
## Freie Seiten (Maske wie bei PixelTiles) bekommen Grasnarbe, Stufen an den
## Ecken und eine dunklere Unterseite. Die Seitenflächen nach hinten zeichnet
## LevelDepth im Voxel-Modus ebenfalls in Würfeln. Kein Karten-Zufall:
## Host und Clients sehen dieselbe Karte, egal welche Grafik eingestellt ist.

const N: int = 6        # Würfel pro Kachelkante
const PX: int = 12      # Texturpixel pro Würfel (Kachel = 72 px, 0.5x skaliert)
const VARIANTS: int = 16
const FEATURE_FROM: int = 12

static var _cache: Dictionary = {}

static func tile(biome: String, mask: int, variant: int, alt: bool = false) -> Texture2D:
	var v := posmod(variant, VARIANTS)
	var key := "%s|%d|%d|%s" % [biome, mask, v, alt]
	if _cache.has(key):
		return _cache[key]
	var grid := build_grid(biome, mask, v, alt)
	var img := VoxelBake.bake(grid, PX, {
		"open_top": mask & PixelTiles.TOP != 0,
		"open_bottom": mask & PixelTiles.BOTTOM != 0,
		"open_left": mask & PixelTiles.LEFT != 0,
		"open_right": mask & PixelTiles.RIGHT != 0,
		"seed": v * 13 + 5,
		"jitter": 0.05,
		"inner": 0.65,
	})
	var tex := VoxelBake.to_texture(img)
	_cache[key] = tex
	return tex

static func _organic(motif: String) -> bool:
	return motif != "metal" and motif != "pcb"

## Farbraster N x N einer Kachel (Alpha 0 = kein Würfel).
static func build_grid(biome: String, mask: int, v: int, alt: bool) -> Image:
	var p := PixelTiles.palette(biome)
	var body: Array = p["body"]
	if alt:
		body = PixelTiles.ALT_BODY.get(biome, body)
	var cap: Array = p["cap"]
	var speck: Array = p["speck"]
	var motif: String = p["motif"]
	var seed := v * 7919 + hash(biome) % 1000
	var top := mask & PixelTiles.TOP != 0
	var bottom := mask & PixelTiles.BOTTOM != 0
	var left := mask & PixelTiles.LEFT != 0
	var right := mask & PixelTiles.RIGHT != 0
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)

	# 1. Körper: drei Töne, leicht fleckig.
	for y in range(N):
		for x in range(N):
			var n := PixelTiles._noise(float(x) / 2.5, float(y) / 2.5, seed) * 0.7 + PixelTiles.hash01(x, y, seed) * 0.3
			var col: Color = body[1]
			if n < 0.34:
				col = body[0]
			elif n > 0.70:
				col = body[2]
			img.set_pixel(x, y, col)

	# 2. Muster je Material.
	match motif:
		"dirt":
			for i in range(1 + int(PixelTiles.hash01(1, 1, seed) * 2.0)):
				var sx := int(PixelTiles.hash01(i, 5, seed) * N)
				var sy := 2 + int(PixelTiles.hash01(i, 6, seed) * (N - 2))
				img.set_pixel(sx, sy, speck[0] if PixelTiles.hash01(i, 7, seed) < 0.6 else speck[1])
		"sandstone":
			# Steinlagen: jede zweite Lage heller, versetzte Fugen.
			for y in range(N):
				var layer := y / 2
				var off := (layer * 3 + v) % 4
				for x in range(N):
					var c := img.get_pixel(x, y)
					if layer % 2 == 1:
						c = (body[2] as Color).lerp(c, 0.4)
					if (x + off) % 4 == 0 and y % 2 == 0:
						c = (speck[0] as Color).lerp(c, 0.3)
					img.set_pixel(x, y, c)
		"ice":
			for i in range(3):
				var ix := int(PixelTiles.hash01(i, 3, seed) * N)
				var iy := 1 + int(PixelTiles.hash01(i, 4, seed) * (N - 1))
				img.set_pixel(ix, iy, (speck[0] as Color).lerp(body[2], 0.4))
		"knit":
			for y in range(N):
				for x in range(N):
					if (x + y + v) % 2 == 0:
						img.set_pixel(x, y, (body[2] as Color).lerp(img.get_pixel(x, y), 0.4))
		"metal":
			# Platten mit Fugen und Nietenköpfen.
			for x in range(N):
				img.set_pixel(x, 3, (speck[1] as Color).lerp(body[0], 0.4))
			for y in range(N):
				img.set_pixel(N - 1, y, (body[0] as Color).darkened(0.15))
			img.set_pixel(0, 1, (speck[0] as Color))
			img.set_pixel(N - 2, 4, (speck[0] as Color))
		"pcb":
			var gold: Color = speck[0]
			var ty := 2 + int(PixelTiles.hash01(0, 2, seed) * 3.0)
			for x in range(N):
				img.set_pixel(x, ty, gold.darkened(0.3))
			var tx := int(PixelTiles.hash01(1, 2, seed) * N)
			for y in range(ty, N):
				img.set_pixel(tx, y, gold.darkened(0.3))
			img.set_pixel(tx, ty, gold)

	# 3. Seltenes Einzelmerkmal.
	if v >= FEATURE_FROM:
		var kind := v % 3
		var cx := 1 + int(PixelTiles.hash01(v, 1, seed) * 3.0)
		var cy := 2 + int(PixelTiles.hash01(v, 2, seed) * 2.0)
		match motif:
			"dirt":
				if kind == 0:
					var stone := Color("8d8a84")
					img.set_pixel(cx, cy, stone.lightened(0.15))
					img.set_pixel(cx + 1, cy, stone)
					img.set_pixel(cx, cy + 1, stone)
					img.set_pixel(cx + 1, cy + 1, stone.darkened(0.2))
				elif kind == 1:
					for x in range(3):
						img.set_pixel(cx + x, cy, Color("efe6d2"))
				else:
					var root := (body[0] as Color).darkened(0.35)
					for x in range(N):
						img.set_pixel(x, clampi(cy + (x / 2) % 2, 2, N - 1), root)
			"sandstone":
				img.set_pixel(cx, cy, Color("e8c890"))
				img.set_pixel(cx + 1, cy, Color("d8b070"))
			"ice":
				img.set_pixel(cx, cy, Color("e8f8ff"))
				img.set_pixel(cx + 1, cy + 1, Color("ffffff"))
			"knit":
				var bcol: Color = [Color("ffd84a"), Color("7fd6ff"), Color("b6f08a")][kind]
				img.set_pixel(cx, cy, bcol)
				img.set_pixel(cx + 1, cy, bcol.darkened(0.15))
				img.set_pixel(cx, cy + 1, bcol.darkened(0.15))
				img.set_pixel(cx + 1, cy + 1, bcol.darkened(0.3))
			"metal":
				for x in range(3):
					img.set_pixel(cx + x, cy, speck[1])
			"pcb":
				for x in range(2):
					for y in range(2):
						img.set_pixel(cx + x, cy + y, Color("1a1a22"))
				img.set_pixel(cx + 2, cy, speck[0])

	# 4. Oberfläche: Gras, Sand, Schnee, Metallkante.
	if top:
		for x in range(N):
			var h := PixelTiles.hash01(x, 3, seed)
			var c0: Color = cap[2] if h < 0.7 else cap[3]
			img.set_pixel(x, 0, c0)
			if _organic(motif):
				# Zweite Reihe: Narbe hängt unregelmäßig in die Erde.
				if PixelTiles.hash01(x, 4, seed) < 0.55:
					img.set_pixel(x, 1, cap[1] if PixelTiles.hash01(x, 5, seed) < 0.6 else cap[0])
	else:
		# Unter einem anderen Block: oberste Reihe etwas verdeckt.
		for x in range(N):
			img.set_pixel(x, 0, img.get_pixel(x, 0).darkened(0.1))

	# 5. Unterseite dunkler (Umgebungsverdeckung).
	if bottom:
		for x in range(N):
			img.set_pixel(x, N - 1, img.get_pixel(x, N - 1).darkened(0.18))

	# 6. Stufen an freien Ecken: Die Blöcke wirken gebaut statt gestanzt.
	var clear := Color(0, 0, 0, 0)
	if _organic(motif):
		if top and left:
			img.set_pixel(0, 0, clear)
			img.set_pixel(0, 1, cap[2])
		if top and right:
			img.set_pixel(N - 1, 0, clear)
			img.set_pixel(N - 1, 1, cap[2])
		if bottom and left:
			img.set_pixel(0, N - 1, clear)
			img.set_pixel(1, N - 1, clear)
			img.set_pixel(0, N - 2, clear)
		if bottom and right:
			img.set_pixel(N - 1, N - 1, clear)
			img.set_pixel(N - 2, N - 1, clear)
			img.set_pixel(N - 1, N - 2, clear)
	else:
		if bottom and left:
			img.set_pixel(0, N - 1, clear)
		if bottom and right:
			img.set_pixel(N - 1, N - 1, clear)
	return img
