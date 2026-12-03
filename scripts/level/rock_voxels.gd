extends RefCounted

## Anfangsform und Farben der Voxel-Felsen (Seitenansicht), siehe RockGrid.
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
## Gezeichnet, getroffen und eingestürzt wird im RockGrid.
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

## Eiszapfen: Im Bereich r (Weltvoxel) hängen mehrere spitze Zapfen von
## der Oberkante. Oben ein durchgehendes Band (hält an der Plattform), darunter
## je Zapfen eine Spitze, die nach unten auf einen Voxel zuläuft. Längen und
## Abstände aus dem Runden-Seed, gleich auf allen Rechnern.
static func icicle_filled(vx: int, vy: int, r: Rect2i) -> bool:
	var ly := vy - r.position.y
	var lx := vx - r.position.x
	if ly < 0 or lx < 0 or ly >= r.size.y or lx >= r.size.x:
		return false
	if ly == 0:
		return lx > 0 and lx < r.size.x - 1
	var x := int(_n(float(r.position.x), float(r.position.y) + 40.0) * 2.0)
	var k := 0
	while x < r.size.x - 2:
		var h := PixelTiles.hash01(r.position.x + x, r.position.y, 71 + _noise_seed % 97)
		var w := 7 if h < 0.5 else 6
		var main := (k % 2 == 0)
		var len := float(r.size.y) * (0.85 + h * 0.15 if main else 0.45 + h * 0.25)
		var c := minf(float(x) + float(w) * 0.5, float(r.size.x) - float(w) * 0.5)
		# Oben breit, schnell schmaler, lange dünne Spitze.
		var half := float(w) * 0.5 * pow(maxf(0.0, 1.0 - float(ly) / len), 1.6)
		if float(ly) < len and absf(float(lx) + 0.5 - c) < maxf(half, 0.5) + 0.01:
			return true
		x += w - 1 + int(h * 2.0)
		k += 1
	return false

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
			return [Color("4f7fa6"), Color("6c9cc4"), Color("8fbcdd"), Color("cfe8f7")]
		"wool":
			return [Color("6e5466"), Color("876a7f"), Color("a28499"), Color("cdb3c6")]
		"foundry":
			return [Color("3a3a40"), Color("4c4c54"), Color("5f5f69"), Color("8c8c98")]
		"circuit":
			return [Color("2e3b3a"), Color("3d4d4b"), Color("4f625f"), Color("7d948f")]
	return [Color("5b5650"), Color("726c64"), Color("8a837a"), Color("b5ada2")]
