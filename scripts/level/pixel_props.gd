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

## Malt einen Block aus 2 x 2 Texeln (= ein Würfel im Voxel-Stil).
static func _block(img: Image, vx: int, vy: int, c: Color) -> void:
	img.fill_rect(Rect2i(vx * 2, vy * 2, 2, 2), c)

## Stachelfalle: vier Stahlspitzen auf einer Leiste, 12 x 7 Blöcke.
static func spikes() -> Texture2D:
	if _store().has("spikes"):
		return _store()["spikes"]
	var img := Image.create(24, 14, false, Image.FORMAT_RGBA8)
	var steel := [Color("59606b"), Color("8a929e"), Color("b9c1cb"), Color("e9eef3")]
	for i in range(4):
		var x0 := i * 3
		# Von unten: zwei Reihen 3 breit, darüber die Spitze 1 breit.
		for row in range(6):
			var vy := 5 - row
			if row < 2:
				_block(img, x0, vy, steel[2])
				_block(img, x0 + 1, vy, steel[1])
				_block(img, x0 + 2, vy, steel[0])
			elif row < 5:
				_block(img, x0 + 1, vy, steel[3] if row == 4 else steel[2])
	for x in range(12):
		_block(img, x, 6, Color("3d3a3a") if x % 3 != 1 else Color("55504c"))
	_outline(img, Color("23262b"))
	return _finish("spikes", img)

## Sprungfeder: rote Platte, Zickzack-Stahlspirale, Sockel, 12 x 12 Blöcke.
## Die Spirale läuft im Zickzack: aufsteigende Stränge hell (vorne),
## absteigende dunkel (hinten).
static func spring() -> Texture2D:
	if _store().has("spring"):
		return _store()["spring"]
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	var red := [Color("8f1d1d"), Color("c9352b"), Color("ef6a4f")]
	var front := Color("dde3e9")
	var back := Color("6c7480")
	# Zickzack zwischen Spalte 1 und 10, zwei Reihen je Strang.
	var pts := [Vector2i(1, 2), Vector2i(10, 3), Vector2i(1, 5), Vector2i(10, 7), Vector2i(1, 9)]
	for i in range(pts.size() - 1):
		var a: Vector2i = pts[i]
		var b: Vector2i = pts[i + 1]
		var col := back if i % 2 == 0 else front
		var rows := b.y - a.y
		for r in range(rows + 1):
			var y := a.y + r
			var x0 := int(round(lerpf(float(a.x), float(b.x), float(r) / float(maxi(1, rows + 1)))))
			var x1 := int(round(lerpf(float(a.x), float(b.x), float(r + 1) / float(maxi(1, rows + 1)))))
			for x in range(mini(x0, x1), maxi(x0, x1) + 1):
				_block(img, x, y, col)
	for x in range(12):
		_block(img, x, 0, red[2] if x < 11 else red[1])
		_block(img, x, 1, red[1] if x > 0 else red[2])
	for x in range(1, 11):
		_block(img, x, 10, Color("3f4650"))
		_block(img, x, 11, Color("2c3139"))
	_outline(img, Color("2a1414"))
	return _finish("spring", img)
