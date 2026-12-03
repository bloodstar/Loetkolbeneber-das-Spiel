extends RefCounted

## Felsen als ein zusammenhängender Voxel-Körper (Seitenansicht).
##
## Jede Felskachel (SpecialTile, rock = true) ist 6 x 6 Voxel groß, ein Voxel
## = 6 Weltpixel, so groß wie die Würfel der Voxel-Level-Grafik. Ob ein Voxel
## da ist und welche Farbe er hat, hängt nur von seiner Weltposition ab:
## - Umriss: An Seiten, an denen kein Fels und kein festes Gelände anschließt,
##   frisst ein Rauschen 0-2 Voxel weg (oben höchstens 1, sonst stünde man
##   sichtbar in der Luft), Außenecken werden abgerundet. So entsteht ein
##   unregelmäßiger, gewachsener Umriss statt Kachelkanten.
## - Farbe: Gesteinsschichten laufen gewellt über die ganze Wand, darin
##   Flecken und Löcher; freie Oberseiten bekommen Schnee, Sand oder Moos.
## Gezeichnet wird weiter je Kachel (eigenes Bild, eigene Tiefe am Sprite),
## damit Bruch und Einsturz einfach bleiben. Weil alles aus Weltkoordinaten
## kommt, sind die Kachelgrenzen unsichtbar. Nach jedem Bruch werden die
## Nachbarn neu gebacken, ihr Umriss passt sich der neuen Lücke an.
##
## Kein class_name: wird per preload benutzt.

const V: int = 6           # Voxel je Kachel und Richtung
const PX: int = 12         # Texturpixel je Voxel (Sprite halb skaliert)
const TILE: float = 36.0

static var _noise: FastNoiseLite
static var _noise_seed: int = -1

static func setup(seed: int) -> void:
	if _noise != null and _noise_seed == seed:
		return
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = seed
	_noise.frequency = 0.11
	_noise_seed = seed

static func _n(x: float, y: float) -> float:
	if _noise == null:
		setup(1)
	return clampf(_noise.get_noise_2d(x, y) * 0.5 + 0.5, 0.0, 1.0)

## Liegt der Voxel (Weltvoxel vx, vy) im Fels? rock(cell) = intakter Fels,
## closed(cell) = Fels oder festes Gelände (dort wird nichts abgetragen).
static func filled(vx: int, vy: int, rock: Callable, closed: Callable) -> bool:
	var cell := Vector2i(floori(float(vx) / V), floori(float(vy) / V))
	if not rock.call(cell):
		return false
	var lx := vx - cell.x * V
	var ly := vy - cell.y * V
	var o_t: bool = not closed.call(cell + Vector2i.UP)
	var o_b: bool = not closed.call(cell + Vector2i.DOWN)
	var o_l: bool = not closed.call(cell + Vector2i.LEFT)
	var o_r: bool = not closed.call(cell + Vector2i.RIGHT)
	if o_t and ly < int(_n(vx * 1.0, vy * 1.0 - 300.0) * 1.99):
		return false
	if o_b and V - 1 - ly < int(_n(vx * 1.0 + 300.0, vy * 1.0) * 2.99):
		return false
	if o_l and lx < int(_n(vx * 1.0, vy * 1.0 + 600.0) * 2.99):
		return false
	if o_r and V - 1 - lx < int(_n(vx * 1.0 - 600.0, vy * 1.0) * 2.99):
		return false
	# Außenecken abrunden (Abstand zur Ecke kleiner als die Rundung).
	var r := 2.0 + _n(vx * 0.7 + 900.0, vy * 0.7) * 2.2
	if o_t and o_l and _corner(lx, ly) < r:
		return false
	if o_t and o_r and _corner(V - 1 - lx, ly) < r:
		return false
	if o_b and o_l and _corner(lx, V - 1 - ly) < r:
		return false
	if o_b and o_r and _corner(V - 1 - lx, V - 1 - ly) < r:
		return false
	return true

static func _corner(dx: int, dy: int) -> float:
	return Vector2(float(dx) + 0.5, float(dy) + 0.5).length()

## Farbe eines Voxels: gewellte Gesteinsschichten über die ganze Wand.
static func color(vx: int, vy: int, pal: Array) -> Color:
	var s := float(vy) + sin(float(vx) * 0.19) * 1.6 + _n(vx * 0.5, vy * 0.5 + 1200.0) * 2.5
	var band := floori(s / 3.0)
	var h := PixelTiles.hash01(band, 7, 91)
	var c: Color = pal[1]
	if h < 0.3:
		c = (pal[1] as Color).lerp(pal[2], 0.6)
	elif h < 0.55:
		c = (pal[0] as Color).lerp(pal[1], 0.55)
	elif h > 0.88:
		c = (pal[2] as Color).lerp(pal[3], 0.3)
	var spot := _n(vx * 1.7 + 50.0, vy * 1.7 - 80.0)
	if spot < 0.22:
		c = c.darkened(0.12)
	elif spot > 0.8:
		c = c.lightened(0.06)
	if PixelTiles.hash01(vx, vy, 133) < 0.015:
		c = (pal[0] as Color).darkened(0.35)
	return c

static func top_color(biome: String) -> Color:
	match biome:
		"forest", "meadow", "dusk":
			return Color("58ab44")
		"frost":
			return Color("f2f9ff")
		"desert":
			return Color("eccb86")
	return Color(0, 0, 0, 0)

static func palette(biome: String) -> Array:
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

## Bild und Tiefe einer Felskachel neu erzeugen.
static func apply(tile: SpecialTile, cell: Vector2i, biome: String, rock: Callable, closed: Callable) -> void:
	# Belegung inkl. eines Rands von einem Voxel (für Fasen und Deckflächen).
	var x0 := cell.x * V
	var y0 := cell.y * V
	var occ := {}
	for y in range(-2, V + 1):
		for x in range(-1, V + 1):
			occ[Vector2i(x, y)] = filled(x0 + x, y0 + y, rock, closed)
	var pal := palette(biome)
	var dust := top_color(biome)
	var img := Image.create(V * PX, V * PX, false, Image.FORMAT_RGBA8)
	var band := maxi(1, int(round(float(PX) * 0.26)))
	var line := maxi(1, PX / 8)
	var sum := Color(0, 0, 0, 0)
	var count := 0
	for y in range(V):
		for x in range(V):
			if not occ[Vector2i(x, y)]:
				continue
			var vx := x0 + x
			var vy := y0 + y
			var c := color(vx, vy, pal)
			var up: bool = occ[Vector2i(x, y - 1)]
			var down: bool = occ[Vector2i(x, y + 1)]
			var left: bool = occ[Vector2i(x - 1, y)]
			var right: bool = occ[Vector2i(x + 1, y)]
			# Schnee/Sand/Moos auf freien Oberseiten, beim Schnee auch eine
			# zweite Lage darunter.
			if dust.a > 0.0:
				if not up and PixelTiles.hash01(vx, vy, 57) < 0.85:
					c = dust
				elif up and not occ[Vector2i(x, y - 2)] and biome == "frost" and PixelTiles.hash01(vx, vy, 58) < 0.4:
					c = dust.darkened(0.08)
			var j := (PixelTiles.hash01(vx, vy, 77) - 0.5) * 0.12
			c = c.lightened(j) if j > 0.0 else c.darkened(-j)
			c.a = 1.0
			sum += c
			count += 1
			var px0 := x * PX
			var py0 := y * PX
			img.fill_rect(Rect2i(px0, py0, PX, PX), c)
			img.fill_rect(Rect2i(px0 + PX - line, py0, line, PX), c.darkened(0.22 if not right else 0.1))
			img.fill_rect(Rect2i(px0, py0 + PX - line, PX, line), c.darkened(0.32 if not down else 0.13))
			img.fill_rect(Rect2i(px0, py0, line, PX - line), c.lightened(0.1 if not left else 0.04))
			if not up:
				var top := c.lightened(0.22)
				img.fill_rect(Rect2i(px0, py0, PX - line, band), top)
				img.fill_rect(Rect2i(px0, py0, PX - line, line), top.lightened(0.15))
			else:
				img.fill_rect(Rect2i(px0 + line, py0, PX - 2 * line, line), c.lightened(0.08))
			if not down:
				img.fill_rect(Rect2i(px0, py0 + PX - band, PX, band - line), c.darkened(0.14))
	img.generate_mipmaps()
	tile.set_rock_texture(ImageTexture.create_from_image(img))
	var base := (sum / float(maxi(1, count))) if count > 0 else (pal[1] as Color)
	base.a = 1.0
	_build_depth(tile, occ, base, dust if dust.a > 0.0 else base.lightened(0.12))

## Tiefe: je Voxelreihe ein Rechteck (gleiche Reihen zusammengefasst), alles
## in einem Mesh am Sprite, damit es mitfällt. Ganz eingeschlossene Kacheln
## brauchen keine Tiefe (sie wäre vom Fels davor verdeckt).
static func _build_depth(tile: SpecialTile, occ: Dictionary, base: Color, top: Color) -> void:
	var sprite := tile.sprite
	var old := sprite.get_node_or_null("RockDepth")
	if old:
		old.free()
	var inner := true
	for k in occ.keys():
		var p: Vector2i = k
		if p.y >= -1 and not occ[p]:
			inner = false
			break
	if inner:
		return
	var rects: Array = []  # [x0, x1, y0, y1] in Voxeln
	for y in range(V):
		var x := 0
		while x < V:
			if not occ[Vector2i(x, y)]:
				x += 1
				continue
			var s := x
			while x < V and occ[Vector2i(x, y)]:
				x += 1
			var merged := false
			for r in rects:
				if r[0] == s and r[1] == x and r[3] == y:
					r[3] = y + 1
					merged = true
					break
			if not merged:
				rects.append([s, x, y, y + 1])
	if rects.is_empty():
		return
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var half := float(V * PX) * 0.5
	for r in rects:
		var a := Vector2(float(r[0] * PX) - half, float(r[2] * PX) - half)
		var b := Vector2(float(r[1] * PX) - half, float(r[3] * PX) - half)
		LevelDepth._append_faces(verts, colors, uvs, PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), base, LevelDepth.fog, top)
	var mi := MeshInstance2D.new()
	mi.name = "RockDepth"
	mi.mesh = LevelDepth._make_mesh(verts, colors, uvs)
	# Gleiche Perspektive wie das feste Gelände (ohne Tiefendeckel).
	mi.material = LevelDepth.shared_material()
	mi.z_index = LevelDepth.Z_DEPTH + 1
	mi.z_as_relative = false
	sprite.add_child(mi)
