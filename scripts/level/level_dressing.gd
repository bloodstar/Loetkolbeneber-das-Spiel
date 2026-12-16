class_name LevelDressing
extends Node2D

## Deko-Schicht für die Pixel-Kacheln (siehe PixelTiles): kleine Doodads auf
## den Oberseiten (Gras, Blumen, Pilze, Kakteen, Knöpfe, Bolzen ...),
## Überhänge an den Plattform-Enden, hängende Wurzeln/Eiszapfen/Kabel unter
## schwebenden Plattformen und ein weicher Kontaktschatten darunter.
##
## Rein optisch: keine Kollision, kein Zugriff auf den Karten-Zufall. Die
## Schicht wird einmal gezeichnet und danach nur noch vom Canvas gecacht.

const T_PIXEL: float = 2.0 # Pixelgröße eines Texels (36 px Kachel / 18 Texel)
# Level-Grafik "voxel": Deko aus kleinen Würfeln (3 px, 12 je Kachel), jeder
# mit heller Oberkante und dunkler Unterkante. Vor setup() setzen.
const T_VOXEL: float = 3.0
var voxel: bool = false
var T: float = T_PIXEL
var _n: int = 18 # Texel je Kachel

# Doodads pro Biom. Zeichen -> Farbe über _colors(); "." = leer.
const DOODADS: Dictionary = {
	"grass": [
		["..GG..", ".GgGG.", "GgGgGg", ".gGgd.", "..b...", "..b...", "..b..."],
		["...gGg....", ".gGGgGGg..", "gGggGggGgd", "dgdgdgdgdD"],
		["G.G..G.G", "gGg.GgGg", "dgdgdgdd"],
		["G....G", ".G..G.", "gG.Gg.", ".gGgdg", "dgdgdd"],
		[".rr.", "rYYr", "rYYr", ".rr.", ".g..", ".gG.", "Gg..", ".g.."],
		[".pp...", "pYYp..", ".pp.rr", ".g.rYr", ".gG.r.", "Gg.Gg.", ".g..g."],
		["..RRRR..", ".RRWRRR.", "RRRRRWRR", "RWRRRRRR", "..wwww..", "..wSww..", "..wSww.."],
		["..sss.", ".sSsss", "sSSsss", "SSSSsS"],
		["..gGg...", ".gGGgGg.", "gGggGggd", "dgdgdgdD"],
		["G.G.G", "gGgGg", "dgdgd"],
	],
	"desert": [
		["..C..", ".cC..", ".cC.c", "ccC.c", "c.Ccc", "c.Cc.", "..Cc.", "..Cc."],
		["..r..", ".CCC.", "cCCCc", "cCCCc", ".ccc."],
		["y...y.", ".y.y..", "y.yy.y", ".yyyy."],
		[".WWW.", "WkWkW", "WWWWW", ".W.W."],
		["..sss.", ".sSsss", "sSSsss", "SSSSsS"],
	],
	"frost": [
		["..WWW..", ".WWWWWw", "WWWWWWw"],
		["..c..", ".cC..", ".cCc.", "ccCcc"],
		["...W...", "..WgW..", ".WgggW.", "..WgW..", ".WgggW.", "WgggggW", "...b..."],
		["c...", "Cc.c", "CCcC"],
	],
	"wool": [
		["..BBB..", ".BBBBB.", "BBkBkBB", "BBBBBBB", "BBkBkBB", ".BBBBB.", "..BBB.."],
		["..ww..", ".wWWw.", "wWwWWw", "wWWwWw", ".wWWw.", "..ww.."],
		[".yyy..", "yYyYy.", "yyYyy.", "yYyYy.", ".yyy.y", "....yy"],
		["G....G", ".G..G.", "gG.Gg.", "dgdgdd"],
	],
	"foundry": [
		[".O.", "oOo", ".m.", ".m.", ".m.", "mMm"],
		[".mMm.", "mMMMm", "oOOOo", "mMMMm", "mMMMm", ".mmm."],
		[".mm.", "mMMm"],
		["mMm..", "mMm..", "mMmmm", "mMMMm"],
	],
	"circuit": [
		[".sss.", "sSsSs", "sSsSs", "sSsSs", ".g.g."],
		["g.rrrrr.g", "ggrYrYrgg"],
		[".L.", "LLL", "LLL", "g.g", "g.g"],
		["kkkkkk", "kKkkKk", "kkkkkk", "g.g.g."],
	],
}

# Schlachtfeld-Deko im Voxel-Stil (statt eines Teils der Natur-Doodads).
# t/T Rinde, a/A Sandsack, x/X Stahl, n Rost, e/E Fass, q Messing.
const WAR_DOODADS: Array = [
	["t.....t.", ".t...t..", "..t.tt.t", "t..tt.t.", ".t.tt...", "..ttt...", "...tt...", "...tt..t", "...ttTt.", "...tT...", "...TT...", "...TT...", "...TT...", "..TTTt..", ".TTtTTt."],
	["..t..", "t.t.t", ".ttt.", "..tt.", "..TT.", "..TT.", ".TTTt"],
	["...aAa....", "..aAaAaA..", ".aAaAaAaA.", "aAaAaAaAaA", "AaAaAaAaAa"],
	["X.....X", ".x...x.", "..X.X..", "...X...", "..n.x..", ".x...X.", "X.....n"],
	[".eeee.", "EeeeeE", ".eeee.", ".kkkk.", "EeeeeE", ".eeee.", "EeeeeE"],
	["q..q.q", "dqdqdd"],
]
const WAR_BARREL: int = 4
# Anteil der Doodads, der im Voxel-Stil zu Schlachtfeld-Deko wird.
const WAR_SHARE: float = 0.55

var _rects: Array = [] # [Rect2, Color]
var _fires: Array = [] # Vector2 (Oberkante brennender Fässer)
var _solid: Dictionary = {}
var _tile: float = 36.0
var _map_w: int = 0
var _map_h: int = 0
var _scars: _ScarLayer = null

## Ruß und Krater (Einschläge, Schlachtfeld-Spuren) über den Kacheln.
class _ScarLayer extends Node2D:
	var cells: Dictionary = {} # Vector2i (Zelle à size px) -> Color
	var order: Array[Vector2i] = []
	var size: float = 6.0
	const MAX_CELLS: int = 9000
	func put(k: Vector2i, c: Color) -> void:
		if not cells.has(k):
			order.append(k)
		cells[k] = c
	func trim() -> void:
		while order.size() > MAX_CELLS:
			cells.erase(order.pop_front())
	func _draw() -> void:
		for k in order:
			if cells.has(k):
				draw_rect(Rect2(Vector2(k) * size, Vector2(size, size)), cells[k])
var _shadow: Node2D = null

class _ShadowLayer extends Node2D:
	var strips: Array = [] # [Rect2]
	func _draw() -> void:
		for r in strips:
			var rect: Rect2 = r
			var top := Color(0.0, 0.0, 0.0, 0.30)
			var bottom := Color(0.0, 0.0, 0.0, 0.0)
			draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]),
				PackedColorArray([top, top, bottom, bottom]))

static func _group(biome: String) -> String:
	match biome:
		"forest", "meadow", "dusk":
			return "grass"
	return biome

func _colors(biome: String, rng: RandomNumberGenerator) -> Dictionary:
	var p := PixelTiles.palette(biome)
	var cap: Array = p["cap"]
	var speck: Array = p["speck"]
	var petals := [Color("ff8fb8"), Color("ffffff"), Color("ffd84a"), Color("b48cff"), Color("ff6b5a")]
	return {
		"G": cap[3], "g": cap[2], "d": cap[1], "D": cap[0],
		"r": petals[rng.randi() % petals.size()], "p": petals[rng.randi() % petals.size()],
		"Y": Color("ffd23f"), "R": Color("e0453a"), "W": Color("fbf7ef"), "w": Color("efe3cf"), "S": Color("c9b79c"),
		"s": (speck[0] as Color), "k": Color("3a2a2a"),
		"c": Color("4f9a45"), "C": Color("7fc767"), "y": Color("d9b46a"),
		"b": Color("6b4a33"),
		"B": [Color("ffd84a"), Color("7fd6ff"), Color("ff7fa8"), Color("b6f08a")][rng.randi() % 4],
		"m": Color("4b5670"), "M": Color("6a7894"), "o": Color("c25a1c"), "O": Color("ffb03a"),
		"L": [Color("4de8ff"), Color("ff5cc4"), Color("b6ff5a")][rng.randi() % 3],
		"t": Color("3e2e22"), "T": Color("57412f"), "a": Color("a08a5e"), "A": Color("bba371"),
		"x": Color("55585c"), "X": Color("6c7075"), "n": Color("7a4a2e"),
		"e": [Color("4f5a3a"), Color("6a3a2a"), Color("4a4e55")][rng.randi() % 3], "E": Color("2e2a27"),
		"q": Color("d9a63c"),
	}

## `solid`: feste Zellen, `blocked`: Zellen mit Objekten/Spezialblöcken (keine
## Doodads), `oneway`: Einwegplattformen (bekommen keine Deko).
func setup(biome: String, solid: Dictionary, blocked: Dictionary, map_w: int, map_h: int, tile: float, seed_value: int) -> void:
	z_index = -1
	T = T_VOXEL if voxel else T_PIXEL
	_n = int(round(tile / T))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x5EED
	var group := _group(biome)
	var pal := PixelTiles.palette(biome)
	var cap: Array = pal["cap"]
	var body: Array = pal["body"]
	var sprites: Array = DOODADS.get(group, [])
	var shadow_strips: Array = []
	var solid_at := func(x: int, y: int) -> bool:
		if x < 0 or x >= map_w or y >= map_h:
			return true
		if y < 0:
			return false
		return solid.has(Vector2i(x, y))
	for raw in solid.keys():
		var cell: Vector2i = raw
		var x0 := float(cell.x) * tile
		var y0 := float(cell.y) * tile
		var top_free: bool = not solid_at.call(cell.x, cell.y - 1)
		var bottom_free: bool = not solid_at.call(cell.x, cell.y + 1)
		var left_free: bool = not solid_at.call(cell.x - 1, cell.y)
		var right_free: bool = not solid_at.call(cell.x + 1, cell.y)
		if top_free:
			# Überhang der Narbe an den Enden.
			if left_free:
				_lip(x0, y0, -1, cap, rng)
			if right_free:
				_lip(x0 + tile, y0, 1, cap, rng)
			if group != "foundry" and group != "circuit" and not left_free and not right_free and rng.randf() < 0.3:
				_hillock(x0, y0, cap, rng)
			_fringe(group, x0, y0, cap, rng)
			# Doodads auf der Oberseite.
			if not sprites.is_empty() and not blocked.has(cell) and not blocked.has(cell + Vector2i(0, -1)):
				var n := 1 if rng.randf() < 0.55 else 0
				if rng.randf() < 0.18:
					n += 1
				for i in range(n):
					var spr: Array = sprites[rng.randi() % sprites.size()]
					var war_idx := -1
					if voxel and rng.randf() < WAR_SHARE:
						war_idx = rng.randi() % WAR_DOODADS.size()
						spr = WAR_DOODADS[war_idx]
					var cols := _colors(biome, rng)
					var w := (spr[0] as String).length()
					var tx := rng.randi_range(0, maxi(0, _n - w))
					_stamp(spr, x0 + float(tx) * T, y0 + T, cols)
					if war_idx == WAR_BARREL and rng.randf() < 0.4:
						_fires.append(Vector2(x0 + (float(tx) + 2.5) * T, y0 + T - float(spr.size()) * T))
		if bottom_free and cell.y < map_h - 1:
			shadow_strips.append(Rect2(x0 + (6.0 if left_free else 0.0), y0 + tile, tile - (6.0 if left_free else 0.0) - (6.0 if right_free else 0.0), tile * 0.55))
			if not solid_at.call(cell.x, cell.y + 2) and rng.randf() < 0.6:
				_hang(group, x0 + float(rng.randi_range(3, _n - 4)) * T, y0 + tile - T, rng, cap, body)
	_bulges(group, solid, solid_at, map_h, tile, rng, body)
	_shadow = _ShadowLayer.new()
	_shadow.z_index = -54
	_shadow.z_as_relative = false
	_shadow.strips = shadow_strips
	add_child(_shadow)
	_solid = solid
	_tile = tile
	_map_w = map_w
	_map_h = map_h
	if voxel:
		_scars = _ScarLayer.new()
		_scars.size = T * 2.0
		_scars.z_as_relative = false
		_scars.z_index = 0
		add_child(_scars)
		add_to_group("battle_scars")
		# Schon vorhandene Spuren früherer Gefechte.
		var keys := solid.keys()
		for i in range(clampi(keys.size() / 25, 2, 14)):
			var cell: Vector2i = keys[rng.randi() % keys.size()]
			if solid_at.call(cell.x, cell.y - 1):
				continue
			add_scar(Vector2((cell.x + rng.randf()) * tile, cell.y * tile), tile * rng.randf_range(0.5, 1.0), rng)
		_build_war_fx(rng, solid_at)
	queue_redraw()

func _px(x: float, y: float, c: Color, w: float = 1.0, h: float = 1.0) -> void:
	_rects.append([Rect2(x, y, T * w, T * h), c])

func _stamp(spr: Array, x: float, bottom_y: float, cols: Dictionary) -> void:
	var h := spr.size()
	for row in range(h):
		var line: String = spr[row]
		for i in range(line.length()):
			var ch := line[i]
			if ch == "." or not cols.has(ch):
				continue
			_px(x + float(i) * T, bottom_y - float(h - row) * T, cols[ch])

## Narbe ragt zwei Texel über die Kante und tropft ein wenig.
func _lip(edge_x: float, y0: float, side: int, cap: Array, rng: RandomNumberGenerator) -> void:
	var x := edge_x if side > 0 else edge_x - 2.0 * T
	var outline := (cap[0] as Color).darkened(0.45)
	_px(x - (0.0 if side > 0 else T), y0, outline, 3.0, 4.0)
	_px(x, y0, cap[3], 2.0, 1.0)
	_px(x, y0 + T, cap[2], 2.0, 1.0)
	_px(x, y0 + 2.0 * T, cap[0], 2.0, 1.0)
	var drip_x := x + (0.0 if side > 0 else T)
	var drip := 1 + rng.randi() % 3
	_px(drip_x, y0 + 3.0 * T, cap[0], 1.0, float(drip))
	_px(drip_x, y0 + (3.0 + float(drip)) * T, outline)

## Unter schwebenden Plattformen hängt ein unregelmäßiger Brocken aus dem
## Körpermaterial (wie bei einer schwebenden Insel), damit die Unterseite
## nicht wie mit dem Lineal gezogen aussieht. Nur ein paar Texel tief, damit
## man darunter noch sieht, wo die Kollision endet.
func _bulges(group: String, solid: Dictionary, solid_at: Callable, map_h: int, tile: float, rng: RandomNumberGenerator, body: Array) -> void:
	if group == "foundry" or group == "circuit":
		return
	var seen := {}
	for raw in solid.keys():
		var cell: Vector2i = raw
		if seen.has(cell) or cell.y >= map_h - 1 or solid_at.call(cell.x, cell.y + 1):
			continue
		# Lauf nach links bis zum Anfang, dann nach rechts sammeln.
		var start := cell
		while solid.has(start + Vector2i(-1, 0)) and not solid_at.call(start.x - 1, start.y + 1):
			start += Vector2i(-1, 0)
		var run: Array[Vector2i] = []
		var c := start
		while solid.has(c) and not solid_at.call(c.x, c.y + 1):
			run.append(c)
			seen[c] = true
			c += Vector2i(1, 0)
		var texels := run.size() * _n
		if texels < _n:
			continue
		var x0 := float(start.x) * tile
		var y0 := float(start.y + 1) * tile
		if group == "frost":
			# Eis: keine Schneebeule, sondern eine Reihe spitzer Eiszapfen.
			_icicle_row(x0, y0, texels, rng)
			continue
		var max_d := 2.0 + minf(5.0, float(run.size()) * 1.2)
		var outline := (body[0] as Color).darkened(0.5)
		var phase := rng.randf() * TAU
		for i in range(3, texels - 3):
			var t := float(i) / float(texels)
			var d := int(round(pow(sin(t * PI), 0.6) * max_d + sin(float(i) * 0.45 + phase) * 1.2))
			if d <= 0:
				continue
			var x := x0 + float(i) * T
			for k in range(d):
				var col: Color = body[0] if k < d - 1 else (body[0] as Color).darkened(0.25)
				if group == "frost":
					col = Color("dff4ff") if k < d - 1 else Color("a9dcf2")
				elif group == "wool":
					col = (body[1] as Color) if k < d - 1 else (body[0] as Color)
				_px(x, y0 + float(k) * T, col)
			_px(x, y0 + float(d) * T, outline)
			if d > 2 and rng.randf() < 0.08:
				_px(x, y0 + float(d / 2) * T, Color("8d8a84"))

## Spitze Eiszapfen unter einer Plattform-Unterkante (x0, y0) über `texels`
## Texel: unterschiedlich lang, oben 2-3 Texel breit, unten ein Texel Spitze.
func _icicle_row(x0: float, y0: float, texels: int, rng: RandomNumberGenerator) -> void:
	var i := rng.randi_range(2, 4)
	while i < texels - 3:
		var w := rng.randi_range(2, 3)
		var len := rng.randi_range(3, 9) if rng.randf() < 0.7 else rng.randi_range(2, 3)
		for k in range(len):
			var t := float(k) / float(len)
			var ww := maxi(1, int(round(float(w) * (1.0 - t))))
			var col := Color("f4fbff") if k == 0 else (Color("dff4ff") if t < 0.6 else Color("bfe6f7"))
			_px(x0 + float(i) * T + floor(float(w - ww) * 0.5) * T, y0 + float(k) * T, col, float(ww), 1.0)
			# Schattenseite rechts.
			if ww > 1:
				_px(x0 + float(i) * T + floor(float(w - ww) * 0.5) * T + float(ww - 1) * T, y0 + float(k) * T, Color("9fd2ea"))
		_px(x0 + float(i) * T + floor(float(w) * 0.5) * T, y0 + float(len) * T, Color("a9dcf2"))
		i += w + rng.randi_range(1, 5)

## Kleine Hügel auf langen Oberseiten: Die Kante wird uneben.
func _hillock(x0: float, y0: float, cap: Array, rng: RandomNumberGenerator) -> void:
	var w := rng.randi_range(4, 9)
	var start := rng.randi_range(0, _n - w)
	var h := 1 if w < 6 else 2
	for i in range(w):
		var edge := mini(i, w - 1 - i)
		var hh := mini(h, edge + 1)
		for k in range(hh):
			_px(x0 + float(start + i) * T, y0 - float(k + 1) * T, cap[3] if k == hh - 1 else cap[2])

## Halme, Schneekissen oder Flusen direkt über der Oberkante, damit die
## Kante nicht wie mit dem Lineal gezogen aussieht.
func _fringe(group: String, x0: float, y0: float, cap: Array, rng: RandomNumberGenerator) -> void:
	match group:
		"grass", "wool":
			for i in range(_n):
				var r := rng.randf()
				if r < 0.32:
					var h := 1 + (1 if r < 0.12 else 0)
					_px(x0 + float(i) * T, y0 - float(h) * T, cap[3] if r < 0.16 else cap[2], 1.0, float(h))
		"frost":
			var i := rng.randi_range(0, 6)
			while i < _n - 2:
				var w := rng.randi_range(3, 6)
				_px(x0 + float(i) * T, y0 - T, cap[3], float(mini(w, _n - i)), 1.0)
				if w > 3:
					_px(x0 + float(i + 1) * T, y0 - 2.0 * T, cap[3], float(mini(w - 2, _n - 1 - i)), 1.0)
				i += w + rng.randi_range(2, 6)
		"desert":
			for i in range(_n):
				if rng.randf() < 0.12:
					_px(x0 + float(i) * T, y0 - T, cap[2])

## Hängende Deko unter schwebenden Plattformen.
func _hang(group: String, x: float, y: float, rng: RandomNumberGenerator, cap: Array, body: Array) -> void:
	match group:
		"grass":
			var len := rng.randi_range(3, 8)
			var vine := rng.randf() < 0.5
			var col: Color = (cap[0] as Color) if vine else (body[0] as Color).darkened(0.2)
			var cx := x
			for i in range(len):
				_px(cx, y + float(i) * T, col)
				if vine and i % 2 == 1:
					_px(cx + (T if i % 4 == 1 else -T), y + float(i) * T, cap[2])
				elif i % 3 == 2:
					cx += T if rng.randf() < 0.5 else -T
		"desert":
			for i in range(rng.randi_range(3, 7)):
				_px(x, y + float(i) * T * 1.6, (cap[2] as Color), 1.0, 0.8)
		"frost":
			var w := rng.randi_range(2, 3)
			var len := rng.randi_range(3, 6)
			for i in range(len):
				var ww := maxf(1.0, float(w) - float(i) * float(w) / float(len))
				_px(x - floor(ww * 0.5) * T, y + float(i) * T, Color("dff4ff") if i > 0 else Color("ffffff"), ww, 1.0)
			_px(x, y + float(len) * T, Color("a9dcf2"))
		"wool":
			var len := rng.randi_range(3, 6)
			var col: Color = [Color("ffd84a"), Color("7fd6ff"), Color("fff4fa")][rng.randi() % 3]
			for i in range(len):
				_px(x, y + float(i) * T, col)
			_px(x - T, y + float(len) * T, col, 3.0, 2.0)
		"foundry":
			var len := rng.randi_range(4, 7)
			for i in range(len):
				var dx: float = round(sin(float(i) / float(len) * PI) * 2.0) * T
				_px(x + dx, y + float(i) * T, Color("12161f"))
				_px(x + dx + T, y + float(i) * T, Color("2c3446"))
			_px(x, y + float(len) * T, Color("ff5cc4"))
		"circuit":
			for i in range(3):
				_px(x + float(i) * 3.0 * T, y, Color("b38f30"), 1.0, 3.0)

func _draw() -> void:
	if not voxel:
		for r in _rects:
			draw_rect(r[0], r[1])
		return
	# Würfel: erst alle belegten Zellen sammeln, dann je Zelle mit Fase
	# zeichnen (Oberkante hell, wenn darüber frei; Unterkante dunkel).
	var cells := {}
	var order: Array = []
	for r in _rects:
		var rect: Rect2 = r[0]
		var cw := maxi(1, int(round(rect.size.x / T)))
		var ch := maxi(1, int(round(rect.size.y / T)))
		for j in range(ch):
			for i in range(cw):
				var key := Vector2i(int(round(rect.position.x / T)) + i, int(round(rect.position.y / T)) + j)
				if not cells.has(key):
					order.append(key)
				cells[key] = r[1]
	var line := 1.0
	for raw in order:
		var k: Vector2i = raw
		var c: Color = cells[k]
		var j := (PixelTiles.hash01(k.x, k.y, 3) - 0.5) * 0.1
		c = c.lightened(j) if j > 0.0 else c.darkened(-j)
		var pos := Vector2(float(k.x) * T, float(k.y) * T)
		draw_rect(Rect2(pos, Vector2(T, T)), c)
		if not cells.has(k + Vector2i(0, -1)):
			draw_rect(Rect2(pos, Vector2(T, line)), c.lightened(0.28))
		if not cells.has(k + Vector2i(0, 1)):
			draw_rect(Rect2(pos + Vector2(0.0, T - line), Vector2(T, line)), c.darkened(0.3))
		if not cells.has(k + Vector2i(1, 0)):
			draw_rect(Rect2(pos + Vector2(T - line, 0.0), Vector2(line, T)), c.darkened(0.18))

# ------------------------------------------------------------ Schlachtfeld

## Ruß/Krater an einer Explosion (aus NetFx, Gruppe "battle_scars"): dunkle
## Würfel auf allen festen Kacheln im Radius, zum Rand hin lückig.
func add_scar(pos: Vector2, radius: float, rng: RandomNumberGenerator = null) -> void:
	if _scars == null:
		return
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(pos))
	var s := _scars.size
	var r := clampf(radius * 0.8, 10.0, 80.0)
	var n := int(ceil(r / s))
	var base := Vector2i(floori(pos.x / s), floori(pos.y / s))
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var k := base + Vector2i(i, j)
			var center := (Vector2(k) + Vector2(0.5, 0.5)) * s
			var d := center.distance_to(pos) / r
			if d > 1.0:
				continue
			var cell := Vector2i(floori(center.x / _tile), floori(center.y / _tile))
			var spr = _solid.get(cell, null)
			if spr == null or not is_instance_valid(spr) or not (spr as CanvasItem).visible:
				continue
			if d > 0.45 and rng.randf() < (d - 0.45) * 1.7:
				continue
			var a := lerpf(0.78, 0.35, d)
			_scars.put(k, Color(0.1, 0.08, 0.07, a) if d < 0.5 else Color(0.18, 0.15, 0.12, a))
	_scars.trim()
	_scars.queue_redraw()

func _build_war_fx(rng: RandomNumberGenerator, solid_at: Callable) -> void:
	var level := int(GameSettings.get_graphics_value("effects"))
	for p in _fires:
		_fire_at(p, level, false)
	# Ferne Rauchsäulen hinter dem Level (über Bodenstellen am Rand verteilt).
	var keys := _solid.keys()
	var columns := 0
	for tries in range(40):
		if columns >= (3 if level >= 1 else 1) or keys.is_empty():
			break
		var cell: Vector2i = keys[rng.randi() % keys.size()]
		if solid_at.call(cell.x, cell.y - 1):
			continue
		_fire_at(Vector2((cell.x + 0.5) * _tile, cell.y * _tile), level, true)
		columns += 1
	# Knistern der Fässer und fernes Grollen der Rauchsäulen als leise Atmo.
	SoundManager.set_ambience_source(self, {"fire": _fires.size(), "smoke": columns + _fires.size()})
	if level >= 1:
		var em := CPUParticles2D.new()
		em.amount = 50 if level >= 2 else 25
		em.lifetime = 7.0
		em.preprocess = 7.0
		em.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		em.emission_rect_extents = Vector2(_map_w * _tile * 0.5, _map_h * _tile * 0.5)
		em.position = Vector2(_map_w * _tile * 0.5, _map_h * _tile * 0.5)
		em.direction = Vector2(0.3, -1)
		em.spread = 30.0
		em.gravity = Vector2(6, -4)
		em.initial_velocity_min = 8.0
		em.initial_velocity_max = 22.0
		em.scale_amount_min = 2.0
		em.scale_amount_max = 3.0
		var ec := Gradient.new()
		ec.set_color(0, Color(1.0, 0.75, 0.3, 0.0))
		ec.set_color(1, Color(1.0, 0.35, 0.1, 0.0))
		ec.add_point(0.15, Color(1.0, 0.7, 0.25, 0.9))
		ec.add_point(0.8, Color(1.0, 0.4, 0.12, 0.7))
		em.color_ramp = ec
		em.z_as_relative = false
		em.z_index = 3
		add_child(em)

## Feuer + Rauch. far = große, langsame Säule hinter dem Level.
func _fire_at(p: Vector2, level: int, far: bool) -> void:
	if not far:
		var fire := CPUParticles2D.new()
		fire.amount = 14
		fire.lifetime = 0.6
		fire.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		fire.emission_rect_extents = Vector2(4, 1)
		fire.direction = Vector2(0, -1)
		fire.spread = 12.0
		fire.gravity = Vector2(0, -30)
		fire.initial_velocity_min = 16.0
		fire.initial_velocity_max = 30.0
		fire.scale_amount_min = 3.0
		fire.scale_amount_max = 5.0
		var fc := Gradient.new()
		fc.set_color(0, Color(1.0, 0.92, 0.5, 1.0))
		fc.set_color(1, Color(0.9, 0.25, 0.05, 0.0))
		fc.add_point(0.45, Color(1.0, 0.55, 0.12, 1.0))
		fire.color_ramp = fc
		fire.position = p
		fire.z_as_relative = false
		fire.z_index = 1
		add_child(fire)
	var smoke := CPUParticles2D.new()
	smoke.amount = (40 if far else 22) if level >= 1 else (16 if far else 10)
	smoke.lifetime = 9.0 if far else 4.5
	smoke.preprocess = smoke.lifetime
	smoke.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	smoke.emission_rect_extents = Vector2(10 if far else 3, 2)
	smoke.direction = Vector2(0.2, -1)
	smoke.spread = 10.0
	smoke.gravity = Vector2(10, -4) if far else Vector2(8, -3)
	smoke.initial_velocity_min = 24.0 if far else 20.0
	smoke.initial_velocity_max = 36.0 if far else 30.0
	smoke.angular_velocity_min = -30.0
	smoke.angular_velocity_max = 30.0
	var sc := Curve.new()
	sc.max_value = 60.0
	sc.add_point(Vector2(0.0, 12.0 if far else 5.0))
	sc.add_point(Vector2(1.0, 60.0 if far else 22.0))
	smoke.scale_amount_curve = sc
	var gc := Gradient.new()
	gc.set_color(0, Color(0.16, 0.15, 0.15, 0.75 if far else 0.85))
	gc.set_color(1, Color(0.42, 0.38, 0.36, 0.0))
	gc.add_point(0.5, Color(0.3, 0.28, 0.27, 0.45 if far else 0.55))
	smoke.color_ramp = gc
	smoke.position = p
	smoke.z_as_relative = false
	smoke.z_index = -58 if far else -2
	add_child(smoke)
