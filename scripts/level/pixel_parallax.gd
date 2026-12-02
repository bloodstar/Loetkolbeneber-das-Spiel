class_name PixelParallax
extends Node2D
const VoxelBake := preload("res://scripts/level/voxel_bake.gd")

## Pixeliger Parallax-Hintergrund für die Seitenansicht (Level-Grafik "pixel").
## Drei Ebenen je Biom (fern, mitte, nah), zur Laufzeit als Pixelbilder
## erzeugt, horizontal endlos gekachelt. Ferne Ebenen bewegen sich mit der
## Kamera fast mit, nahe kaum: so entsteht Tiefe beim Folgen und Wackeln.
##
## Liegt als Kind im ThemeBackdrop, der selbst schon mit LevelDepth.
## BACKDROP_FOLLOW mitläuft. Die Bilder hängen nur vom Biom ab und werden
## einmal pro Spielsitzung gebaut.

const PX: int = 3            # Bildschirmpixel pro Texel
const W: int = 512           # Breite einer Kachel in Texeln (nahtlos)
const BASE_FOLLOW: float = 0.3

static var _cache: Dictionary = {}

class Layer:
	var sprite: Sprite2D
	var follow: float
	var home: Vector2

var _layers: Array = []
# Level-Grafik "voxel": Ebenen aus Würfeln (2 x 2 Texel je Würfel, gefast).
var voxel: bool = false
var _map_center: Vector2 = Vector2.ZERO

## Ebenen je Biom: [Art, Höhe in Texeln, Mitlauf, Nebel 0..1].
const SPECS: Dictionary = {
	"forest": [["mountains", 130, 0.80, 0.60], ["hills_trees", 90, 0.55, 0.45], ["bushes", 50, 0.18, 0.25]],
	"meadow": [["soft_hills", 110, 0.80, 0.55], ["hills_trees", 80, 0.55, 0.40], ["flowers", 40, 0.18, 0.20]],
	"dusk": [["mountains", 140, 0.80, 0.55], ["hills_pines", 95, 0.55, 0.42], ["bushes", 50, 0.18, 0.25]],
	"desert": [["mesas", 110, 0.80, 0.55], ["dunes_ruins", 90, 0.55, 0.40], ["dunes_cacti", 50, 0.18, 0.20]],
	"frost": [["mountains", 140, 0.80, 0.55], ["ice_spires", 85, 0.55, 0.45], ["snow_pines", 60, 0.18, 0.25]],
	"wool": [["clouds", 100, 0.85, 0.35], ["yarn_hills", 80, 0.55, 0.30], ["cloud_puffs", 45, 0.18, 0.10]],
	"foundry": [["skyline", 130, 0.80, 0.55], ["chimneys", 100, 0.55, 0.45], ["girders", 50, 0.18, 0.20]],
	"circuit": [["chips", 110, 0.80, 0.60], ["capacitors", 80, 0.55, 0.45]],
}

## Grundfarben je Biom und Ebenenart: [Körper, Kante/Licht, Akzent].
const COLORS: Dictionary = {
	"forest": {"mountains": ["4f7486", "dfe9ee", "6a8f9e"], "hills_trees": ["2c5841", "3d7351", "21452f"], "bushes": ["17352a", "24503a", "0f261d"]},
	"meadow": {"soft_hills": ["82ad94", "a9cca0", "6f9a84"], "hills_trees": ["4f9050", "6db35f", "3a7340"], "flowers": ["3c7a3e", "ffd84a", "ff8fb8"]},
	"dusk": {"mountains": ["5d4e72", "8a6f8a", "4a3e5e"], "hills_pines": ["3d3450", "524566", "2c2540"], "bushes": ["221c30", "2f2742", "171222"]},
	"desert": {"mesas": ["a8644f", "c9806a", "8c4f40"], "dunes_ruins": ["c4844f", "dba66c", "8f5a44"], "dunes_cacti": ["d39a5e", "eabd80", "4f7a3a"]},
	"frost": {"mountains": ["4e7ea0", "d8eef8", "6c9cbc"], "ice_spires": ["6fb0d0", "bfe8f8", "4f90b4"], "snow_pines": ["1c4556", "eaf6fc", "2c6070"]},
	"wool": {"clouds": ["fbeef5", "ffffff", "e9cfe0"], "yarn_hills": ["dc9cc0", "f0bcd8", "ffd84a"], "cloud_puffs": ["ffffff", "fff6fb", "f1dbe8"]},
	"foundry": {"skyline": ["1a2440", "4de8ff", "ff5cc4"], "chimneys": ["121a2e", "26324e", "ff9a3a"], "girders": ["0b1120", "1c2840", "4de8ff"]},
	"circuit": {"chips": ["0e3632", "1d5a52", "d1aa45"], "capacitors": ["114640", "2a7a6c", "d1aa45"]},
}

func setup(biome: String, horizon: Color, canvas_size: Vector2, map_rect: Rect2) -> void:
	z_index = 0
	show_behind_parent = false
	_map_center = map_rect.get_center()
	var specs: Array = SPECS.get(biome, SPECS["forest"])
	var ground_y := map_rect.end.y - 36.0
	for spec in specs:
		var kind: String = spec[0]
		var h: int = spec[1]
		var tex := _texture(biome, kind, h, horizon, float(spec[3]), voxel)
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.centered = false
		sp.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.region_enabled = true
		var margin := 1400.0
		sp.region_rect = Rect2(0.0, 0.0, canvas_size.x + margin * 2.0, float(h * PX))
		var layer := Layer.new()
		layer.sprite = sp
		layer.follow = float(spec[2])
		# Unterkante knapp unter dem Boden der Karte; ferne Ebenen etwas höher.
		var lift := (float(spec[2]) - 0.18) * 80.0
		layer.home = Vector2(-margin, ground_y - float(h * PX) - lift + 40.0)
		sp.position = layer.home
		# Unter der Ebene bis zum Bildrand mit der Körperfarbe auffüllen.
		var fill := ColorRect.new()
		fill.color = _fogged(Color(COLORS[biome][kind][0]), horizon, float(spec[3]))
		fill.position = Vector2(0.0, float(h * PX) - 1.0)
		fill.size = Vector2(canvas_size.x + margin * 2.0, canvas_size.y)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sp.add_child(fill)
		add_child(sp)
		_layers.append(layer)
	set_process(true)

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var d := cam.get_screen_center_position() - _map_center
	for raw in _layers:
		var layer: Layer = raw
		var f := layer.follow - BASE_FOLLOW
		layer.sprite.position = layer.home + Vector2(d.x * f, d.y * f * 0.5)

static func _fogged(c: Color, horizon: Color, fog: float) -> Color:
	return c.lerp(horizon, fog)

static func _texture(biome: String, kind: String, h: int, horizon: Color, fog: float, vox: bool = false) -> Texture2D:
	var key := "%s|%s|%s|%s" % [biome, kind, horizon.to_html(), vox]
	if _cache.has(key):
		return _cache[key]
	var cols: Array = COLORS.get(biome, COLORS["forest"]).get(kind, ["444444", "666666", "222222"])
	var c0 := _fogged(Color(cols[0]), horizon, fog)
	var c1 := _fogged(Color(cols[1]), horizon, fog * 0.8)
	var c2 := _fogged(Color(cols[2]), horizon, fog)
	var img := Image.create(W, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(biome + kind)
	_paint(img, kind, h, c0, c1, c2, rng)
	if vox:
		# Würfel aus 2 x 2 Texeln, in der Ferne flacher gefast (Nebel).
		var grid := VoxelBake.downsample(img, 2)
		var baked := VoxelBake.bake(grid, PX * 2, {"open_bottom": false, "open_left": false, "open_right": false, "edge": 1.0 - fog * 0.8, "jitter": 0.03, "inner": 0.0, "seed": hash(kind) % 1000})
		# Unten ggf. auf die Pixelhöhe beschneiden/auffüllen (ungerade Höhen).
		img = Image.create(W * PX, h * PX, false, Image.FORMAT_RGBA8)
		img.blit_rect(baked, Rect2i(0, 0, mini(baked.get_width(), W * PX), mini(baked.get_height(), h * PX)), Vector2i.ZERO)
	else:
		img.resize(W * PX, h * PX, Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

# --- Zeichenhilfen (Texelraum) -------------------------------------------------

static func _col(img: Image, x: int, top: int, c: Color) -> void:
	var xx := posmod(x, W)
	var t := clampi(top, 0, img.get_height())
	if t < img.get_height():
		img.fill_rect(Rect2i(xx, t, 1, img.get_height() - t), c)

static func _dot(img: Image, x: int, y: int, c: Color) -> void:
	if y >= 0 and y < img.get_height():
		img.set_pixel(posmod(x, W), y, c)

static func _rect(img: Image, x: int, y: int, w: int, hh: int, c: Color) -> void:
	for i in range(w):
		var xx := posmod(x + i, W)
		var y0 := clampi(y, 0, img.get_height())
		var y1 := clampi(y + hh, 0, img.get_height())
		if y1 > y0:
			img.fill_rect(Rect2i(xx, y0, 1, y1 - y0), c)

static func _disc(img: Image, cx: int, cy: int, r: int, c: Color) -> void:
	for dy in range(-r, r + 1):
		var half := int(sqrt(float(r * r - dy * dy)) + 0.3)
		for dx in range(-half, half + 1):
			_dot(img, cx + dx, cy + dy, c)

## Periodische Höhenlinie: Summe von Sinuswellen mit ganzzahligen Perioden.
static func _wave(x: int, waves: Array) -> float:
	var v := 0.0
	for w in waves:
		v += float(w[1]) * sin(TAU * float(w[0]) * float(x) / float(W) + float(w[2]))
	return v

static func _ridge(img: Image, h: int, base: float, waves: Array, c0: Color, c1: Color) -> PackedInt32Array:
	var tops := PackedInt32Array()
	tops.resize(W)
	for x in range(W):
		var top := int(round(float(h) - base - _wave(x, waves)))
		tops[x] = top
		_col(img, x, top, c0)
		_dot(img, x, top, c1)
	return tops

static func _pine(img: Image, x: int, ground: int, size: int, c: Color, snow: Color = Color(0, 0, 0, 0)) -> void:
	_rect(img, x, ground - 2, 1, 3, c.darkened(0.3))
	for layer in range(3):
		var y := ground - 2 - layer * (size / 2) - size / 2
		for row in range(size / 2 + 2):
			var half := row / 2 + 1 + (2 - layer)
			_rect(img, x - half, y + row, half * 2 + 1, 1, c)
			if snow.a > 0.0 and row == 0:
				_rect(img, x - half, y + row, half * 2 + 1, 1, snow)
	_dot(img, x, ground - 2 - 3 * (size / 2) - 1, snow if snow.a > 0.0 else c)

static func _round_tree(img: Image, x: int, ground: int, r: int, c: Color, light: Color) -> void:
	_rect(img, x, ground - r, 2, r + 1, c.darkened(0.35))
	_disc(img, x, ground - r - r / 2, r, c)
	_disc(img, x - r / 3, ground - r - r / 2 - r / 3, maxi(1, r / 2), light)

static func _paint(img: Image, kind: String, h: int, c0: Color, c1: Color, c2: Color, rng: RandomNumberGenerator) -> void:
	match kind:
		"mountains":
			# Zackige Gipfel mit Schneekappen.
			var tops := PackedInt32Array()
			tops.resize(W)
			for x in range(W):
				tops[x] = h
			var peaks := 7
			for p in range(peaks):
				var px := int(float(p) / float(peaks) * W) + rng.randi_range(-20, 20)
				var ph := rng.randi_range(int(h * 0.55), h - 6)
				var slope := rng.randf_range(0.9, 1.6)
				for dx in range(-int(ph / slope) - 2, int(ph / slope) + 3):
					var hh := float(ph) - absf(float(dx)) * slope + _wave(px + dx, [[37, 1.2, 0.3]])
					var top := h - int(hh)
					var xx := posmod(px + dx, W)
					if top < tops[xx]:
						tops[xx] = top
			for x in range(W):
				_col(img, x, tops[x], c0)
				# Licht von links: Westflanken heller.
				var left: int = tops[posmod(x - 1, W)]
				if left > tops[x]:
					_col(img, x, tops[x], c2)
					_col(img, x, tops[x] + 6, c0)
				if tops[x] < int(h * 0.42):
					_rect(img, x, tops[x], 1, int(h * 0.42) - tops[x] + rng.randi_range(-1, 1), c1)
		"soft_hills":
			_ridge(img, h, h * 0.55, [[2, 14.0, 0.5], [5, 6.0, 1.3], [11, 2.0, 0.2]], c0, c1)
		"hills_trees", "hills_pines":
			var tops := _ridge(img, h, h * 0.35, [[3, 10.0, 0.4], [7, 4.0, 1.1]], c0, c1)
			var x := 0
			while x < W:
				var gx := x
				var ground: int = tops[posmod(gx, W)] + 2
				if kind == "hills_pines" or rng.randf() < 0.35:
					_pine(img, gx, ground, rng.randi_range(8, 14), c2)
				else:
					_round_tree(img, gx, ground, rng.randi_range(5, 9), c2, c1)
				x += rng.randi_range(6, 22)
		"bushes", "flowers":
			var tops := _ridge(img, h, h * 0.45, [[6, 4.0, 0.2], [13, 2.0, 1.0]], c0, c1)
			for i in range(70):
				var bx := rng.randi_range(0, W - 1)
				var g: int = tops[bx] + 3
				_disc(img, bx, g - 2, rng.randi_range(3, 6), c0 if kind == "flowers" else c2)
			if kind == "flowers":
				for i in range(160):
					var fx := rng.randi_range(0, W - 1)
					_dot(img, fx, tops[fx] + rng.randi_range(-3, 4), c1 if rng.randf() < 0.5 else c2)
			else:
				for x in range(0, W, 3):
					_dot(img, x, tops[x] - 1, c1)
		"mesas":
			var tops := PackedInt32Array()
			tops.resize(W)
			for x in range(W):
				tops[x] = h - 8 + int(_wave(x, [[4, 2.0, 0.1]]))
			for m in range(5):
				var mx := rng.randi_range(0, W - 1)
				var mw := rng.randi_range(30, 70)
				var mh := rng.randi_range(int(h * 0.45), int(h * 0.85))
				for dx in range(mw):
					var edge := mini(dx, mw - 1 - dx)
					var top := h - mh + maxi(0, 6 - edge * 2)
					var xx := posmod(mx + dx, W)
					tops[xx] = mini(tops[xx], top)
			for x in range(W):
				_col(img, x, tops[x], c0)
				_dot(img, x, tops[x], c1)
				# Gesteinsbänder.
				for band in [0.25, 0.5]:
					var by := tops[x] + int((h - tops[x]) * band)
					_dot(img, x, by, c2)
		"dunes_ruins":
			var tops := _ridge(img, h, h * 0.25, [[3, 9.0, 0.8], [8, 3.0, 0.2]], c0, c1)
			for r in range(4):
				var rx := int(float(r) / 4.0 * W) + rng.randi_range(0, 60)
				var g: int = tops[posmod(rx, W)] + 2
				var ch := rng.randi_range(22, 40)
				_rect(img, rx, g - ch, 5, ch, c2)
				_rect(img, rx + 18, g - ch + 4, 5, ch - 4, c2)
				for a in range(10):
					var ang := PI + PI * float(a) / 9.0
					_rect(img, rx + 11 + int(cos(ang) * 9.0), g - ch + int(sin(ang) * 6.0), 2, 3, c2)
				if r % 2 == 0:
					_rect(img, rx + 30, g - ch / 2, 4, ch / 2, c2)
		"dunes_cacti":
			var tops := _ridge(img, h, h * 0.4, [[5, 6.0, 0.5], [11, 2.0, 1.4]], c0, c1)
			for i in range(14):
				var cx := rng.randi_range(0, W - 1)
				var g: int = tops[cx] + 2
				var ch := rng.randi_range(8, 15)
				_rect(img, cx, g - ch, 2, ch, c2)
				_rect(img, cx - 3, g - ch + 4, 3, 1, c2)
				_rect(img, cx - 3, g - ch + 1, 1, 4, c2)
				_rect(img, cx + 2, g - ch + 6, 3, 1, c2)
				_rect(img, cx + 4, g - ch + 3, 1, 4, c2)
		"ice_spires":
			var tops := _ridge(img, h, h * 0.2, [[4, 5.0, 0.3]], c0, c1)
			for i in range(22):
				var sx := rng.randi_range(0, W - 1)
				var g: int = tops[sx] + 2
				var sh := rng.randi_range(25, h - 15)
				var sw := rng.randi_range(4, 8)
				for row in range(sh):
					var half := int(float(sw) * float(row) / float(sh)) + 1
					_rect(img, sx - half, g - sh + row, half * 2, 1, c0)
					_dot(img, sx - half, g - sh + row, c1)
		"snow_pines":
			var tops := _ridge(img, h, h * 0.4, [[5, 4.0, 0.2], [12, 2.0, 0.9]], c1, c1)
			var x := 0
			while x < W:
				_pine(img, x, tops[posmod(x, W)] + 2, rng.randi_range(12, 20), c0, c1)
				x += rng.randi_range(9, 26)
		"clouds":
			for i in range(18):
				var cx := rng.randi_range(0, W - 1)
				var cy := rng.randi_range(int(h * 0.2), int(h * 0.65))
				for b in range(5):
					_disc(img, cx + b * 7 - 14, cy + (2 if b % 2 == 0 else -3), rng.randi_range(6, 11), c0)
			_ridge(img, h, h * 0.22, [[3, 4.0, 0.6], [9, 2.0, 0.2]], c0, c1)
		"yarn_hills":
			var tops := _ridge(img, h, h * 0.35, [[3, 9.0, 1.0], [7, 3.0, 0.5]], c0, c1)
			var ball := [Color("ffd84a"), Color("7fd6ff"), Color("ff7fa8"), Color("b6f08a")]
			var x := 0
			while x < W:
				var g: int = tops[posmod(x, W)] + 2
				var th := rng.randi_range(10, 18)
				_rect(img, x, g - th, 1, th, c2.darkened(0.4))
				var bc: Color = ball[rng.randi() % ball.size()].lerp(c0, 0.35)
				_disc(img, x, g - th - 4, rng.randi_range(4, 6), bc)
				_dot(img, x - 2, g - th - 6, bc.lightened(0.3))
				x += rng.randi_range(14, 34)
		"cloud_puffs":
			var tops := PackedInt32Array()
			tops.resize(W)
			for x in range(W):
				tops[x] = int(h * 0.55 - _wave(x, [[9, 6.0, 0.4], [17, 4.0, 1.2], [29, 2.0, 0.3]]))
				_col(img, x, tops[x], c0)
				_dot(img, x, tops[x] + 6, c2)
		"skyline":
			var x := 0
			while x < W:
				var bw := rng.randi_range(10, 26)
				var bh := rng.randi_range(int(h * 0.3), h - 10)
				_rect(img, x, h - bh, bw, bh, c0)
				for wy in range(h - bh + 4, h - 2, 5):
					for wx in range(x + 2, x + bw - 2, 4):
						if rng.randf() < 0.28:
							_rect(img, wx, wy, 2, 2, (c1 if rng.randf() < 0.7 else c2).lerp(c0, 0.45))
				if rng.randf() < 0.3:
					_rect(img, x + bw / 2, h - bh - 8, 1, 8, c0)
					_dot(img, x + bw / 2, h - bh - 9, c2)
				x += bw + rng.randi_range(0, 4)
		"chimneys":
			_rect(img, 0, h - 22, W, 22, c0)
			var x := 0
			while x < W:
				var ch := rng.randi_range(40, h - 8)
				var cw := rng.randi_range(5, 9)
				_rect(img, x, h - ch, cw, ch, c0)
				_rect(img, x - 1, h - ch, cw + 2, 2, c1)
				for s in range(3):
					_rect(img, x, h - ch + 8 + s * 10, cw, 1, c1)
				_dot(img, x + cw / 2, h - ch + 4, c2)
				# Rohre zwischen den Schornsteinen.
				_rect(img, x + cw, h - 30 - rng.randi_range(0, 20), rng.randi_range(8, 20), 2, c1)
				x += rng.randi_range(18, 40)
		"girders":
			_rect(img, 0, h - 26, W, 3, c1)
			_rect(img, 0, h - 8, W, 8, c0)
			for x in range(0, W, 16):
				for i in range(16):
					_dot(img, x + i, h - 23 + int(float(i) * 15.0 / 16.0), c1)
					_dot(img, x + i, h - 8 - int(float(i) * 15.0 / 16.0), c1)
				_rect(img, x, h - 26, 2, 26, c0)
			for x in range(0, W, 8):
				_dot(img, x, h - 27, c2)
		"chips":
			var x := 0
			while x < W:
				var cw := rng.randi_range(24, 50)
				var ch := rng.randi_range(int(h * 0.35), h - 12)
				_rect(img, x, h - ch, cw, ch, c0)
				_rect(img, x, h - ch, cw, 1, c1)
				for p in range(x + 3, x + cw - 2, 4):
					_rect(img, p, h - ch - 3, 2, 3, c2.lerp(c0, 0.5))
				_rect(img, x + cw / 2 - 3, h - ch + 6, 6, 6, c1)
				x += cw + rng.randi_range(6, 20)
		"capacitors":
			_rect(img, 0, h - 10, W, 10, c0)
			var x := 0
			while x < W:
				var cw := rng.randi_range(6, 12)
				var ch := rng.randi_range(20, h - 20)
				_rect(img, x, h - ch, cw, ch, c0)
				_rect(img, x + 1, h - ch, 1, ch, c1)
				_rect(img, x, h - ch, cw, 2, c1)
				if rng.randf() < 0.5:
					_rect(img, x + cw + 3, h - 14, 10, 4, c2.lerp(c0, 0.4))
				x += cw + rng.randi_range(10, 30)
