class_name PixelProps
extends RefCounted
const VoxelBake := preload("res://scripts/level/voxel_bake.gd")

## Pixel-Texturen für Level-Objekte im Stil der PixelTiles: Holzkisten,
## Fässer, TNT-Fässer, zerstörbare Blöcke und Ranken je Biom.
## Zur Laufzeit erzeugt, zwischengespeichert, mit 2 Bildschirmpixeln je Texel.

const SCALE: int = 2

# Level-Grafik "voxel": Je 2 x 2 Texel werden ein Würfel mit VOXEL_PX
# Texturpixeln (gefast über VoxelBake). Eigener Zwischenspeicher je Stil.
const VOXEL_PX: int = 8

static var _pixel_cache: Dictionary = {}
static var _voxel_cache: Dictionary = {}

static func enabled() -> bool:
	return GameSettings.textured_levels() and not ArenaMode.active

static func _voxel() -> bool:
	return GameSettings.level_style == "voxel"

static func _store() -> Dictionary:
	return _voxel_cache if _voxel() else _pixel_cache

static func _finish(key: String, img: Image) -> Texture2D:
	if _voxel():
		var grid := VoxelBake.downsample(img, 2)
		var tex_v := VoxelBake.to_texture(VoxelBake.bake(grid, VOXEL_PX, {"seed": hash(key) % 997}))
		_store()[key] = tex_v
		return tex_v
	img.resize(img.get_width() * SCALE, img.get_height() * SCALE, Image.INTERPOLATE_NEAREST)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_store()[key] = tex
	return tex

## Dunkler Rand außen um alle deckenden Texel (wächst um einen Texel).
static func _outline(img: Image, dark: Color) -> void:
	if _voxel():
		# Würfel haben eigene Fasen, ein Umriss würde nur ausfransen.
		return
	var w := img.get_width()
	var h := img.get_height()
	var src := img.duplicate() as Image
	for y in range(h):
		for x in range(w):
			if src.get_pixel(x, y).a > 0.5:
				continue
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and src.get_pixel(nx, ny).a > 0.5:
					img.set_pixel(x, y, dark)
					break

## Holzkiste, 18 x 18 Texel.
static func crate() -> Texture2D:
	if _store().has("crate"):
		return _store()["crate"]
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var wood := [Color("8a5428"), Color("a8692f"), Color("c4843f"), Color("dca25c")]
	var frame := Color("6b3e1c")
	var metal := Color("b9bcc2")
	for y in range(n):
		for x in range(n):
			var plank := y / 4
			var c: Color = wood[1 + (plank % 2)]
			if y % 4 == 3:
				c = wood[0]
			elif PixelTiles.hash01(x / 3, y, plank) < 0.15:
				c = wood[0].lerp(c, 0.5)
			img.set_pixel(x, y, c)
	for i in range(n):
		for t in range(2):
			img.set_pixel(i, t, frame if t == 0 else wood[3])
			img.set_pixel(i, n - 1 - t, frame)
			img.set_pixel(t, i, frame if t == 0 else wood[3])
			img.set_pixel(n - 1 - t, i, frame)
	for i in range(2, n - 2):
		img.set_pixel(i, n - 1 - i, frame)
		img.set_pixel(mini(i + 1, n - 3), n - 1 - i, wood[3])
	for p in [Vector2i(1, 1), Vector2i(n - 3, 1), Vector2i(1, n - 3), Vector2i(n - 3, n - 3)]:
		for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			img.set_pixelv(p + d, metal if d == Vector2i(0, 0) else metal.darkened(0.3))
	_outline(img, Color("3a2210"))
	return _finish("crate", img)

## Fass (Holz) oder TNT-Fass, 20 x 22 Texel.
static func barrel(explosive: bool) -> Texture2D:
	var key := "barrel_%s" % explosive
	if _store().has(key):
		return _store()[key]
	var w := 20
	var h := 22
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var body: Array = [Color("8a1f17"), Color("b52a1e"), Color("d9432c"), Color("ff7a55")] if explosive else [Color("7a4520"), Color("97582a"), Color("b46f38"), Color("d69152")]
	var band := Color("2e2a2a") if explosive else Color("4a3a2c")
	for y in range(h):
		# Bauchige Form: in der Mitte breiter.
		var bulge := int(round(sin(float(y) / float(h - 1) * PI) * 2.0))
		var half := 7 + bulge
		for x in range(w / 2 - half, w / 2 + half):
			var rel := float(x - (w / 2 - half)) / float(half * 2)
			var c: Color = body[1]
			if rel < 0.18:
				c = body[0]
			elif rel > 0.28 and rel < 0.42:
				c = body[3] if (y % 5) != 0 else body[2]
			elif rel > 0.82:
				c = body[0]
			elif rel > 0.6:
				c = body[2].lerp(body[1], 0.5)
			img.set_pixel(x, y, c)
	for by in [2, 3, h - 4, h - 3]:
		for x in range(w):
			if img.get_pixel(x, by).a > 0.5:
				img.set_pixel(x, by, band if by % 2 == 0 else band.lightened(0.2))
	if explosive and _voxel():
		# Würfel sind zu grob für Schrift: gelb-schwarzes Warnband.
		for y in range(8, 14):
			for x in range(w):
				if img.get_pixel(x, y).a > 0.5:
					img.set_pixel(x, y, Color("ffd84a") if ((x + y) / 2) % 3 != 0 else Color("2a2020"))
	elif explosive:
		# "TNT" in 3x5-Pixelschrift, gelb mit Schatten.
		var glyphs := {
			"T": ["111", "010", "010", "010", "010"],
			"N": ["101", "111", "111", "111", "101"],
		}
		var x0 := 4
		var y0 := 8
		var yellow := Color("ffd84a")
		for letter in ["T", "N", "T"]:
			var rows: Array = glyphs[letter]
			for gy in range(5):
				for gx in range(3):
					if (rows[gy] as String)[gx] == "1":
						img.set_pixel(x0 + gx + 1, y0 + gy + 1, Color("4a0c08"))
						img.set_pixel(x0 + gx, y0 + gy, yellow)
			x0 += 4
	_outline(img, Color("2a120c") if explosive else Color("2e1a0c"))
	return _finish(key, img)

## Zerstörbarer Block je Biom, 18 x 18 Texel, mit Rissen.
static func destructible(biome: String, variant: int) -> Texture2D:
	var key := "destr_%s_%d" % [biome, variant % 2]
	if _store().has(key):
		return _store()[key]
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var pal := _destructible_palette(biome)
	var seed := variant * 31 + 7
	for y in range(n):
		for x in range(n):
			var v := PixelTiles.hash01(x / 2, y / 2, seed)
			var c: Color = pal[1]
			if v < 0.25:
				c = pal[0]
			elif v > 0.8:
				c = pal[2]
			img.set_pixel(x, y, c)
	# Fase: oben/links hell, unten/rechts dunkel.
	for i in range(n):
		img.set_pixel(i, 1, pal[3])
		img.set_pixel(1, i, pal[3])
		img.set_pixel(i, n - 2, pal[0].darkened(0.2))
		img.set_pixel(n - 2, i, pal[0].darkened(0.2))
	# Riss.
	var x := 5 + variant % 6
	var y := 2
	var crack: Color = (pal[0] as Color).darkened(0.45)
	while y < n - 3:
		img.set_pixel(clampi(x, 2, n - 3), y, crack)
		y += 1
		x += 1 if PixelTiles.hash01(x, y, seed) < 0.5 else -1
	# Biom-Merkmal.
	match biome:
		"forest", "meadow", "dusk":
			for i in range(n):
				if PixelTiles.hash01(i, 0, seed) < 0.7:
					img.set_pixel(i, 2, Color("58ab44"))
					if PixelTiles.hash01(i, 1, seed) < 0.4:
						img.set_pixel(i, 3, Color("3c8a3b"))
		"frost":
			for i in range(3, 9):
				img.set_pixel(i, 12 - i, Color("ffffff"))
		"foundry":
			for i in range(2, n - 2):
				if (i / 2) % 2 == 0:
					img.set_pixel(i, n - 4, Color("ffc23a"))
					img.set_pixel(i, n - 5, Color("ffc23a"))
		"circuit":
			for i in range(4, 14):
				img.set_pixel(i, 9, Color("d1aa45"))
			img.set_pixel(9, 8, Color("4de8ff"))
	_outline(img, pal[0].darkened(0.55))
	return _finish(key, img)

## Fels: zerstörbare Felskachel, 18 x 18 Texel. mask = offene Seiten
## (PixelTiles.TOP/BOTTOM/LEFT/RIGHT, Bit gesetzt = dort kein Fels daneben).
## Gesteinsschichten laufen waagrecht über die Kacheln (layer = Reihe der
## Kachel), offene Seiten sind unregelmäßig ausgefranst (immer 2 Texel = ein
## Voxel tief), so wirkt ein Massiv aus vielen Kacheln wie gewachsener Fels.
static func rock(biome: String, mask: int, variant: int, layer: int = 0) -> Texture2D:
	var key := "rock_%s_%d_%d_%d" % [biome, mask, variant % 4, layer % 2]
	if _store().has(key):
		return _store()[key]
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var pal := _rock_palette(biome)
	var seed := variant * 53 + 11
	var open_t := mask & PixelTiles.TOP != 0
	var open_b := mask & PixelTiles.BOTTOM != 0
	var open_l := mask & PixelTiles.LEFT != 0
	var open_r := mask & PixelTiles.RIGHT != 0
	# Schichten: 2 breite Bänder je Kachel, gewellt, darin große Flecken
	# (je 3 x 3 Texel) und vereinzelte dunkle Löcher wie verwitterter Stein.
	var band_cols: Array = [pal[1], (pal[1] as Color).lerp(pal[2], 0.55), pal[1], (pal[0] as Color).lerp(pal[1], 0.5)]
	for y in range(n):
		for x in range(n):
			var wave := int(round(sin(float(x) * TAU / 18.0) * 1.5))
			var band := int(floor(float(y + wave + (layer % 2) * 9) / 9.0)) % band_cols.size()
			var c: Color = band_cols[band]
			var v := PixelTiles.hash01(x / 3, y / 3, seed)
			if v < 0.22:
				c = c.darkened(0.12)
			elif v > 0.8:
				c = c.lightened(0.07)
			if PixelTiles.hash01(x / 2, y / 2, seed + 17) < 0.035:
				c = (pal[0] as Color).darkened(0.35)
			img.set_pixel(x, y, c)
	# Eine feine Fuge je Schicht, mit Lücken.
	var seam: Color = (pal[0] as Color).darkened(0.25)
	for x in range(n):
		var wave := int(round(sin(float(x) * TAU / 18.0) * 1.5))
		for k in range(2):
			var yy := posmod(k * 9 - wave, n)
			if PixelTiles.hash01(x / 2, k, seed + 13) < 0.55:
				img.set_pixel(x, yy, seam)
	# Ausgefranste offene Seiten: je Spalte/Reihe 0, 2 oder 4 Texel weg.
	var clear := Color(0, 0, 0, 0)
	var lit: Color = pal[3]
	var shade: Color = (pal[0] as Color).darkened(0.3)
	for i in range(0, n, 2):
		var d_t := _rock_bite(i, 1, seed)
		var d_b := _rock_bite(i, 2, seed)
		var d_l := _rock_bite(i, 3, seed)
		var d_r := _rock_bite(i, 4, seed)
		for j in range(2):
			var k := i + j
			if open_t:
				for y in range(d_t):
					img.set_pixel(k, y, clear)
				img.set_pixel(k, d_t, lit)
			if open_b:
				for y in range(d_b):
					img.set_pixel(k, n - 1 - y, clear)
				img.set_pixel(k, n - 1 - d_b, shade)
			if open_l:
				for x in range(d_l):
					img.set_pixel(x, k, clear)
				if img.get_pixel(d_l, k).a > 0.5:
					img.set_pixel(d_l, k, (lit as Color).lerp(pal[2], 0.4))
			if open_r:
				for x in range(d_r):
					img.set_pixel(n - 1 - x, k, clear)
				if img.get_pixel(n - 1 - d_r, k).a > 0.5:
					img.set_pixel(n - 1 - d_r, k, shade)
	# Biom-Merkmal auf der Oberseite (Schnee, Moos, Sand).
	if open_t:
		var top_col := Color(0, 0, 0, 0)
		match biome:
			"forest", "meadow", "dusk":
				top_col = Color("58ab44")
			"frost":
				top_col = Color("f4fbff")
			"desert":
				top_col = Color("f0d08a")
		if top_col.a > 0.0:
			for x in range(n):
				var d := 0
				while d < n and img.get_pixel(x, d).a < 0.5:
					d += 1
				if d < n and PixelTiles.hash01(x / 2, variant, seed + 21) < 0.75:
					img.set_pixel(x, d, top_col)
					if d + 1 < n and PixelTiles.hash01(x / 2, variant, seed + 22) < 0.4:
						img.set_pixel(x, d + 1, top_col.darkened(0.1))
	return _finish(key, img)

## Wie tief eine offene Felskante an Stelle i ausgefranst ist (0, 2 oder 4).
static func _rock_bite(i: int, side: int, seed: int) -> int:
	var h := PixelTiles.hash01(i / 2, side, seed + 31)
	if h < 0.45:
		return 0
	if h < 0.85:
		return 2
	return 4

static func _rock_palette(biome: String) -> Array:
	match biome:
		"desert":
			return [Color("8a4f33"), Color("a8653e"), Color("c07c4c"), Color("e3a874")]
		"frost":
			return [Color("4d6178"), Color("667d96"), Color("8aa3bb"), Color("c8dceb")]
		"wool":
			return [Color("6e5466"), Color("876a7f"), Color("a28499"), Color("cdb3c6")]
		"foundry":
			return [Color("3a3a40"), Color("4c4c54"), Color("5f5f69"), Color("8c8c98")]
		"circuit":
			return [Color("2e3b3a"), Color("3d4d4b"), Color("4f625f"), Color("7d948f")]
	return [Color("5b5650"), Color("726c64"), Color("8a837a"), Color("b5ada2")]

static func _destructible_palette(biome: String) -> Array:
	match biome:
		"desert":
			return [Color("a8703f"), Color("c48a52"), Color("d8a66c"), Color("f0c890")]
		"frost":
			return [Color("4f9cc8"), Color("7cc4e8"), Color("a8e0f6"), Color("e8f8ff")]
		"wool":
			return [Color("c26a96"), Color("dc88b0"), Color("eeaacb"), Color("ffe0f0")]
		"foundry":
			return [Color("2a3248"), Color("3a4560"), Color("4c5a78"), Color("7a8aa8")]
		"circuit":
			return [Color("0f3a36"), Color("17524a"), Color("21695e"), Color("3fa892")]
	return [Color("5e6458"), Color("767c6c"), Color("8e9482"), Color("b4b9a6")]

## Rankenbrücke: geflochtenes Seil mit Blättern. weak = dünner und blasser.
static func vine(strong: bool, variant: int) -> Texture2D:
	var key := "vine_%s_%d" % [strong, variant % 3]
	if _store().has(key):
		return _store()[key]
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rope := [Color("3d6a2a"), Color("4f8a34"), Color("6caf45")] if strong else [Color("6b7a3a"), Color("8a9a48"), Color("a8b860")]
	var leaf := [Color("2f7a34"), Color("58b04a"), Color("9be070")]
	var thick := 3 if strong else 2
	for x in range(n):
		var sag := int(round(sin(float(x) / float(n) * PI) * 1.0))
		for k in range(thick):
			var y := 2 + sag + k
			var c: Color = rope[1]
			if (x + k * 2 + variant) % 4 == 0:
				c = rope[0]
			elif k == 0:
				c = rope[2]
			img.set_pixel(x, y, c)
	# Blätter oben und unten am Seil.
	var seed := variant * 13 + (5 if strong else 9)
	for i in range(5 if strong else 3):
		var lx := 1 + int(PixelTiles.hash01(i, 1, seed) * 15.0)
		var up := PixelTiles.hash01(i, 2, seed) < 0.5
		var ly := 1 if up else 6
		img.set_pixel(lx, ly, leaf[1])
		img.set_pixel(lx + 1, ly, leaf[2])
		img.set_pixel(lx, ly + (-1 if up else 1), leaf[0])
	# Hängende Ranke.
	var hx := 4 + variant * 5 % 10
	for y in range(5, 5 + (6 if strong else 3)):
		img.set_pixel(hx, y, rope[0])
	img.set_pixel(hx + 1, 5 + (6 if strong else 3), leaf[1])
	_outline(img, Color("1e3a16"))
	return _finish(key, img)
