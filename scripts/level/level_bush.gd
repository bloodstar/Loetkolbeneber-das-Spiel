extends Node2D

## Sichtschutz-Gebüsch (wie das hohe Gras in MOBAs) und als Variante eine
## Rauchwolke. Wer drinsteht, sieht nach draußen ganz normal, wird aber von
## Gegnern draußen nicht gesehen. Gegner im selben Gebüsch und Mitspieler
## sehen einander. Schießen, Schlagen oder eine Fähigkeit verraten einen für
## kurze Zeit (Player.BUSH_REVEAL_TIME).
##
## Gameplay steckt in Player (current_bush, is_concealed_from, Deckkraft je
## Betrachter); dieses Objekt liefert nur die Fläche und die Grafik. Ob jemand
## drinsteht, rechnet jeder Rechner aus den Positionen selbst aus, dafür
## braucht es keinen Snapshot.
##
## Layout-Key "bushes": [x Anfang, x Ende, Reihe oben, Reihe unten (, Stil)]
## Stil: "auto" (Biom entscheidet), "bush" oder "smoke".

const TILE: float = 36.0
const TEX_PER_TILE: int = 18
const PX: int = 2
# Laubkuppen ragen so viele Texel über die obere Reihe hinaus.
const CROWN_TEXELS: int = 7
# Wie weit die Fläche zum Verstecken an den Seiten nach innen schrumpft:
# Wer nur mit der Schnauze im Busch steht, ist noch zu sehen.
const SIDE_INSET: float = 6.0
# Texel links/rechts außerhalb der Fläche für überquellende Laubballen.
const SIDE_PAD: int = 3
const FRONT_ALPHA_HIDDEN: float = 1.0
const FRONT_ALPHA_INSIDE: float = 0.45

# Level-Grafik "voxel": Laub aus Würfeln wie die Voxel-Kacheln (6 px je
# Würfel, Textur 12 px je Würfel, halb skaliert).
const VoxelBake := preload("res://scripts/level/voxel_bake.gd")
const V_CUBE: float = 6.0
const V_PX: int = 12
const V_PAD: int = 2      # Würfel links/rechts außerhalb der Fläche
const V_CROWN: int = 3    # Würfel über der oberen Reihe

## Alle Gebüsche der aktuellen Karte.
static var all: Array = []

var style: String = "bush"
var biome: String = "forest"
## Fläche in Generator-Koordinaten (Pixel), gesetzt vor add_child.
var area: Rect2 = Rect2()

var _front: Sprite2D
var _back: Sprite2D
var _puffs: Array[Sprite2D] = []
var _time: float = 0.0
var _seed: int = 0
var _global_area: Rect2 = Rect2()

static func bush_at(point: Vector2, viewport: Viewport = null) -> Node:
	for b in all:
		if not is_instance_valid(b) or not b.is_inside_tree():
			continue
		# Vorschaubilder der Lobby bauen Karten in eigenen Viewports.
		if viewport != null and b.get_viewport() != viewport:
			continue
		if b.covers(point):
			return b
	return null

static func smoke_biome(b: String) -> bool:
	return b == "foundry" or b == "circuit"

func covers(point: Vector2) -> bool:
	return _global_area.has_point(point)

func _enter_tree() -> void:
	if not all.has(self):
		all.append(self)

func _exit_tree() -> void:
	all.erase(self)

func _ready() -> void:
	position = area.position
	_seed = int(area.position.x / TILE) * 131 + int(area.position.y / TILE) * 17 + int(area.size.x)
	var inner := Rect2(Vector2.ZERO, area.size).grow_individual(-SIDE_INSET, 0.0, -SIDE_INSET, 0.0)
	_global_area = Rect2(global_position + inner.position, inner.size)
	var voxel := LevelDepth.voxel
	if style == "smoke":
		if voxel:
			_build_smoke_voxel()
		else:
			_build_smoke()
	elif voxel:
		_build_bush_voxel()
	else:
		_build_bush()

func _process(delta: float) -> void:
	_time += delta
	var inside := _viewer_inside()
	var target := FRONT_ALPHA_INSIDE if inside else FRONT_ALPHA_HIDDEN
	if style == "smoke":
		for i in _puffs.size():
			var s := _puffs[i]
			var ph := float(i) * 1.7 + float(_seed % 7)
			s.position = s.get_meta("base") + Vector2(sin(_time * 0.7 + ph) * 3.0, cos(_time * 0.9 + ph) * 2.0)
			s.modulate.a = move_toward(s.modulate.a, target * (0.9 + 0.1 * sin(_time * 1.3 + ph)), delta * 2.5)
	elif _front != null:
		# Leichtes Wiegen im Wind, unten verankert.
		_front.skew = sin(_time * 1.4 + float(_seed % 11)) * 0.035
		_front.modulate.a = move_toward(_front.modulate.a, target, delta * 2.5)

## Darf der Betrachter dieses Bildschirms hineinsehen? Online: der eigene
## Spieler steht drin. Geteilter Bildschirm: irgendein Mensch steht drin
## (sonst findet er sich selbst nicht mehr).
func _viewer_inside() -> bool:
	for p in get_tree().get_nodes_in_group("player"):
		if not (p is Player) or not is_instance_valid(p) or not p.visible or p.current_health <= 0.0:
			continue
		if p.current_bush != self:
			continue
		if Global.network_mode:
			if p.player_index == Global.local_player_index:
				return true
		elif not p.is_bot:
			return true
	return false

# --- Grafik: Gebüsch ------------------------------------------------------------

const BUSH_COLORS: Dictionary = {
	# Umriss, dunkel, mittel, hell, Glanz, Akzent (Beeren/Blüten)
	"forest": ["173f1f", "245c2b", "347d36", "4f9e40", "86cf58", "d8434f"],
	"meadow": ["1f4a1c", "357f30", "4fa343", "74c752", "b2ea78", "f3df52"],
	"dusk": ["1e2f22", "33503a", "4a6d45", "6a8f55", "a9c172", "c98ad8"],
	"desert": ["3e3a1c", "5c5a2b", "7a7836", "9a9644", "c9c172", "e2794a"],
	"frost": ["1f3e4c", "2f5f6e", "41808c", "6aa5ad", "e6f4fa", "ffffff"],
	"wool": ["7a3a5a", "a3527a", "c46c97", "dc8fb4", "f6c9dc", "fff4d6"],
	"foundry": ["0c2a30", "12434c", "1a6470", "2a90a0", "8ce9f5", "f5d04a"],
	"circuit": ["0a2522", "10403a", "185c52", "23806f", "8ce8cf", "e0b84a"],
}

func _colors() -> Array[Color]:
	var raw: Array = BUSH_COLORS.get(biome, BUSH_COLORS["forest"])
	var out: Array[Color] = []
	for h in raw:
		out.append(Color(str(h)))
	return out

func _build_bush() -> void:
	# Etwas Rand links und rechts, damit Ballen über die Fläche hinausquellen.
	var w := int(round(area.size.x / TILE)) * TEX_PER_TILE + SIDE_PAD * 2
	var h := int(round(area.size.y / TILE)) * TEX_PER_TILE + CROWN_TEXELS
	var col := _colors()
	# Der Busch besteht aus runden Laubballen in versetzten Reihen. Obere
	# Reihen liegen hinten, untere davor; jeder Ballen bekommt oben links
	# Licht und unten rechts Schatten, so entsteht der Comic-Busch-Look.
	var clumps: Array = []
	var row := 0
	var cy := 7.0
	while cy - 7.0 < float(h):
		var top := row == 0
		var cx := 6.0 + (3.5 if row % 2 == 1 else 0.0)
		var i := 0
		# Seiten: nach unten etwas breiter, oben eingezogen (runde Silhouette).
		var inset := float(SIDE_PAD) + (4.0 if top else (1.5 if row == 1 else -1.0))
		while cx < float(w) - 4.0:
			var r := (7.5 if top else 6.5) + PixelTiles.hash01(i, row, _seed) * (3.0 if top else 2.5)
			var jy := (PixelTiles.hash01(i, row + 50, _seed) - (0.75 if top else 0.5)) * (6.0 if top else 3.0)
			var x := clampf(cx, inset + r * 0.6, float(w) - inset - r * 0.6)
			var y := cy + jy
			if top:
				# Kuppen ragen unterschiedlich hoch auf, bleiben aber im Bild.
				y = r + 0.5 + PixelTiles.hash01(i, 77, _seed) * 5.0
			clumps.append([Vector2(x, y), r, row])
			cx += r * (1.45 if top else 1.25)
			i += 1
		cy += 7.0 if row > 0 else 9.0
		row += 1
	var rows := row
	var owner := PackedInt32Array()
	owner.resize(w * h)
	owner.fill(-1)
	for ci in clumps.size():
		var c: Array = clumps[ci]
		var cpos: Vector2 = c[0]
		var r: float = c[1]
		for py in range(maxi(0, int(cpos.y - r) - 1), mini(h, int(cpos.y + r) + 2)):
			for px in range(maxi(0, int(cpos.x - r) - 1), mini(w, int(cpos.x + r) + 2)):
				if (Vector2(px, py) + Vector2(0.5, 0.5) - cpos).length() <= r:
					owner[py * w + px] = ci
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var light_dir := Vector2(-0.55, -0.83)
	for py in h:
		for px in w:
			var ci := owner[py * w + px]
			if ci < 0:
				continue
			var c: Array = clumps[ci]
			var cpos: Vector2 = c[0]
			var r: float = c[1]
			var d := Vector2(px, py) + Vector2(0.5, 0.5) - cpos
			var rel := d.length() / r
			var facing := d.normalized().dot(light_dir) if d.length() > 0.01 else 0.0
			# Hintere (obere) Reihen heller, untere dunkler.
			var depth_shift := 1 if int(c[2]) >= rows - 2 else 0
			var tone := 2
			if rel > 0.45 and facing > 0.35:
				tone = 3
			if rel > 0.7 and facing > 0.6:
				tone = 4
			if rel > 0.72 and facing < -0.3:
				tone = 1
			tone = maxi(1, tone - depth_shift)
			var n := PixelTiles.hash01(px, py, _seed)
			if n > 0.94 and tone < 4:
				tone += 1
			elif n < 0.05 and tone > 1:
				tone -= 1
			var color: Color = col[tone]
			# Umriss nach außen und als Trennlinie zum dahinterliegenden Ballen.
			var edge := false
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var nx: int = px + o.x
				var ny: int = py + o.y
				if ny >= h:
					continue
				if nx < 0 or ny < 0 or nx >= w:
					edge = true
					break
				var other := owner[ny * w + nx]
				if other < 0:
					edge = true
					break
				# Grenze zu einem Ballen weiter hinten (kleinerer Index).
				if other < ci and o.y <= 0 and rel > 0.8:
					color = col[1] if facing > 0.0 else col[0]
			if edge:
				color = col[0]
			img.set_pixel(px, py, color)
	# Beeren / Blüten / Schneeflocken auf der Lichtseite der Ballen.
	var dots := int(w / 10)
	for k in dots:
		var c: Array = clumps[int(PixelTiles.hash01(k, 11, _seed) * float(clumps.size())) % clumps.size()]
		var cpos: Vector2 = c[0]
		var bx := int(cpos.x - 2.0 + PixelTiles.hash01(k, 13, _seed) * 3.0)
		var by := int(cpos.y - 2.0 + PixelTiles.hash01(k, 15, _seed) * 3.0)
		if bx >= 1 and by >= 1 and bx < w - 2 and by < h - 2 and owner[by * w + bx] >= 0:
			img.set_pixel(bx, by, col[5])
			img.set_pixel(bx + 1, by, col[5].darkened(0.2))
			img.set_pixel(bx, by + 1, col[5].darkened(0.35))
	var tex := ImageTexture.create_from_image(img)
	var size_px := Vector2(w, h) * PX
	# Rückseite: dunkler, hinter den Spielern, damit der Busch auch beim
	# Durchsehen (halb durchsichtige Vorderseite) Volumen behält.
	_back = _make_sprite(tex, size_px, -1)
	_back.modulate = Color(0.55, 0.6, 0.55, 1.0)
	_front = _make_sprite(tex, size_px, 6)

func _make_sprite(tex: Texture2D, size_px: Vector2, z: int, px: float = PX, voxel: bool = false) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if voxel else CanvasItem.TEXTURE_FILTER_NEAREST
	s.scale = Vector2(px, px)
	s.centered = false
	# Ursprung unten Mitte, damit das Wiegen am Boden verankert ist.
	s.offset = Vector2(-size_px.x / px * 0.5, -size_px.y / px)
	s.position = Vector2(area.size.x * 0.5, area.size.y)
	s.z_index = z
	add_child(s)
	return s

# --- Grafik: Gebüsch im Voxel-Stil -------------------------------------------
#
# Lesbarkeit: Der Busch darf weder wie eine feste Kachel noch wie freie Fläche
# wirken. Deshalb runde, unruhige Silhouette aus Laubballen (Kacheln sind
# gerade), Lücken und abstehende Blattwürfel am Rand, kein Grasdeckel, unten
# sichtbare Stämmchen statt einer Bodenkante und Beeren als Pflanzen-Signal.

func _build_bush_voxel() -> void:
	var tiles_x := int(round(area.size.x / TILE))
	var tiles_y := int(round(area.size.y / TILE))
	var cubes := int(TILE / V_CUBE)
	var w := tiles_x * cubes + V_PAD * 2
	var h := tiles_y * cubes + V_CROWN
	var col := _colors()
	# Laubballen in versetzten Reihen; spätere Ballen liegen weiter vorn.
	var clumps: Array = []
	var row := 0
	var cy := 3.6
	while cy < float(h) - 1.5:
		var top := row == 0
		var cx := 3.0 + (1.6 if row % 2 == 1 else 0.0)
		var i := 0
		var inset := float(V_PAD) + (1.6 if top else (0.6 if row == 1 else -0.4))
		while cx < float(w) - 2.0:
			var r := (3.4 if top else 3.0) + PixelTiles.hash01(i, row, _seed) * (1.2 if top else 0.9)
			var x := clampf(cx, inset + r * 0.55, float(w) - inset - r * 0.55)
			var y := cy + (PixelTiles.hash01(i, row + 50, _seed) - 0.5) * 1.4
			if top:
				y = r + 0.2 + PixelTiles.hash01(i, 77, _seed) * 2.0
			clumps.append([Vector2(x, y), r, row])
			cx += r * (1.5 if top else 1.3)
			i += 1
		cy += 3.2 if row > 0 else 3.8
		row += 1
	var rows := row
	# Unterste Würfelreihe gehört den Stämmchen.
	var leaf_h := h - 1
	var owner := PackedInt32Array()
	owner.resize(w * h)
	owner.fill(-1)
	for ci in clumps.size():
		var c: Array = clumps[ci]
		var cpos: Vector2 = c[0]
		var r: float = c[1]
		for py in range(maxi(0, int(cpos.y - r) - 1), mini(leaf_h, int(cpos.y + r) + 2)):
			for px in range(maxi(0, int(cpos.x - r) - 1), mini(w, int(cpos.x + r) + 2)):
				if (Vector2(px, py) + Vector2(0.5, 0.5) - cpos).length() <= r:
					owner[py * w + px] = ci
	var grid := Image.create(w, h, false, Image.FORMAT_RGBA8)
	grid.fill(Color(0, 0, 0, 0))
	var light_dir := Vector2(-0.55, -0.83)
	var is_edge := func(px: int, py: int) -> bool:
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			var nx: int = px + o.x
			var ny: int = py + o.y
			if ny >= leaf_h:
				continue
			if nx < 0 or ny < 0 or nx >= w or owner[ny * w + nx] < 0:
				return true
		return false
	for py in leaf_h:
		for px in w:
			var ci := owner[py * w + px]
			if ci < 0:
				continue
			var c: Array = clumps[ci]
			var cpos: Vector2 = c[0]
			var r: float = c[1]
			var d := Vector2(px, py) + Vector2(0.5, 0.5) - cpos
			var rel := d.length() / r
			var facing := d.normalized().dot(light_dir) if d.length() > 0.01 else 0.0
			var edge: bool = is_edge.call(px, py)
			# Lücken im Rand: Hintergrund blitzt durch, wirkt nicht wie Mauer.
			if edge and py < leaf_h - 1 and PixelTiles.hash01(px, py, _seed + 3) < 0.2:
				continue
			# Bewusst dunkler als die Grasnarbe der Kacheln (die bekommt beim
			# Backen helle Deckflächen), damit Busch und Boden nicht verschwimmen.
			var tone := 1
			if rel > 0.45 and facing > 0.35:
				tone = 2
			if rel > 0.7 and facing > 0.65:
				tone = 3
			if rel > 0.6 and facing < -0.3:
				tone = 0
			# Untere (vordere) Reihen etwas dunkler, der Busch wird unten dicht.
			if int(c[2]) >= rows - 1 and tone > 0:
				tone -= 1
			# Grenze zu einem Ballen weiter hinten: dunkle Fuge trennt die Ballen.
			if not edge and rel > 0.82 and facing < 0.2:
				for o in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
					var nx: int = px + o.x
					var ny: int = py + o.y
					if nx >= 0 and ny >= 0 and nx < w and owner[ny * w + nx] >= 0 and owner[ny * w + nx] < ci:
						tone = 0
						break
			var n := PixelTiles.hash01(px, py, _seed)
			if n > 0.93 and tone < 3 and tone > 0:
				tone += 1
			grid.set_pixel(px, py, col[tone])
	# Abstehende Blattwürfel oben und an den Seiten.
	for py in range(1, leaf_h - 1):
		for px in range(1, w - 1):
			if owner[py * w + px] >= 0:
				continue
			var below := owner[(py + 1) * w + px] >= 0
			var side := owner[py * w + px - 1] >= 0 or owner[py * w + px + 1] >= 0
			if (below or side) and PixelTiles.hash01(px, py, _seed + 9) < 0.14:
				grid.set_pixel(px, py, col[2] if below else col[1])
	# Beeren/Blüten: einzelne Würfel in der Akzentfarbe auf der Lichtseite.
	var berries := maxi(2, w / 7)
	for k in berries:
		var c: Array = clumps[int(PixelTiles.hash01(k, 11, _seed) * float(clumps.size())) % clumps.size()]
		var cpos: Vector2 = c[0]
		var bx := int(cpos.x - 1.0 + PixelTiles.hash01(k, 13, _seed) * 1.5)
		var by := int(cpos.y - 1.0 + PixelTiles.hash01(k, 15, _seed) * 1.5)
		if bx >= 0 and by >= 0 and bx < w and by < leaf_h and grid.get_pixel(bx, by).a > 0.5:
			grid.set_pixel(bx, by, col[5])
	# Stämmchen unten: der Boden bleibt dazwischen sichtbar.
	var stem := Color(0.27, 0.19, 0.12)
	var sx := V_PAD + 1 + int(PixelTiles.hash01(3, 3, _seed) * 2.0)
	while sx < w - V_PAD - 1:
		grid.set_pixel(sx, h - 1, stem)
		if PixelTiles.hash01(sx, 21, _seed) < 0.4 and sx + 1 < w - V_PAD:
			grid.set_pixel(sx + 1, h - 1, stem.darkened(0.15))
		sx += 3 + int(PixelTiles.hash01(sx, 23, _seed) * 3.0)
	var img := VoxelBake.bake(grid, V_PX, {"seed": _seed, "jitter": 0.07, "inner": 0.55, "edge": 0.8})
	var tex := VoxelBake.to_texture(img)
	var size_px := Vector2(w, h) * V_CUBE
	var px_scale := V_CUBE / float(V_PX)
	_back = _make_sprite(tex, size_px, -1, px_scale, true)
	_back.modulate = Color(0.5, 0.56, 0.52, 1.0)
	_front = _make_sprite(tex, size_px, 6, px_scale, true)

# --- Grafik: Rauch --------------------------------------------------------------

func _smoke_colors() -> Array[Color]:
	if biome == "foundry":
		return [Color("2f3a4a"), Color("4a5a6c"), Color("6f8296"), Color("a3b6c8")]
	if biome == "circuit":
		return [Color("2c3d3a"), Color("465c57"), Color("6a837c"), Color("9fb8b0")]
	return [Color("3c3f48"), Color("5a5e6a"), Color("80848f"), Color("b0b3bb")]

func _build_smoke() -> void:
	var col := _smoke_colors()
	var cols := maxi(2, int(round(area.size.x / TILE)))
	var rows := maxi(1, int(round(area.size.y / TILE)))
	var textures: Array[Texture2D] = []
	for v in 3:
		textures.append(_puff_texture(col, v))
	# Wolkenballen in einem Raster mit Versatz, groß genug, dass sie sich
	# überlappen und keine Lücken lassen.
	for ry in rows + 1:
		for cx in cols + 1:
			var k := ry * 31 + cx
			var s := Sprite2D.new()
			s.texture = textures[k % textures.size()]
			s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			s.scale = Vector2(PX, PX)
			var jitter := Vector2(PixelTiles.hash01(k, 5, _seed) - 0.5, PixelTiles.hash01(k, 9, _seed) - 0.5) * 10.0
			var base := Vector2((float(cx) + 0.0) * area.size.x / float(cols), (float(ry) + 0.15) * area.size.y / float(rows)) + jitter
			base.x = clampf(base.x, 12.0, area.size.x - 12.0)
			base.y = clampf(base.y, 4.0, area.size.y - 14.0)
			s.position = base
			s.set_meta("base", base)
			s.z_index = 6
			add_child(s)
			_puffs.append(s)
	# Dunkler Dunst hinter den Spielern.
	var haze := ColorRect.new()
	haze.color = Color(col[0], 0.55)
	haze.position = Vector2(6, 6)
	haze.size = area.size - Vector2(12, 6)
	haze.z_index = -1
	add_child(haze)

# Rauch im Voxel-Stil: dieselben Wolkenballen, aber aus grauen Würfeln mit
# ausgefranstem Rand (fehlende Würfel statt Schachbrett-Dither).
func _build_smoke_voxel() -> void:
	_build_smoke()
	var col := _smoke_colors()
	var textures: Array[Texture2D] = []
	for v in 3:
		textures.append(_puff_texture_voxel(col, v))
	for i in _puffs.size():
		var s := _puffs[i]
		s.texture = textures[i % textures.size()]
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		s.scale = Vector2.ONE * (V_CUBE / float(V_PX))

func _puff_texture_voxel(col: Array[Color], v: int) -> Texture2D:
	var size := 10
	var grid := Image.create(size, size, false, Image.FORMAT_RGBA8)
	grid.fill(Color(0, 0, 0, 0))
	var c := Vector2(size, size) * 0.5
	var r := 4.6 - float(v) * 0.3
	for py in size:
		for px in size:
			var p := Vector2(px, py) + Vector2(0.5, 0.5)
			var d := (p - c).length()
			var d2 := (p - c - Vector2(-2.0 + v * 0.7, -1.0)).length()
			var d3 := (p - c - Vector2(2.0 - v * 0.4, 0.7)).length()
			var m := minf(d / r, minf(d2 / (r * 0.62), d3 / (r * 0.66)))
			if m > 1.0:
				continue
			var n := PixelTiles.hash01(px + v * 40, py, _seed)
			if m > 0.8 and n < 0.3:
				continue
			var light := (p - c + Vector2(1.0, 1.4)).length() / r
			var color: Color = col[2]
			if m > 0.85 or light > 0.95:
				color = col[1]
			elif light < 0.6 and n > 0.25:
				color = col[3]
			grid.set_pixel(px, py, color)
	var img := VoxelBake.bake(grid, V_PX, {"seed": _seed + v, "jitter": 0.05, "inner": 0.3, "edge": 0.7})
	return VoxelBake.to_texture(img)

func _puff_texture(col: Array[Color], v: int) -> Texture2D:
	var size := 30
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(size, size) * 0.5
	var r := 13.0 - float(v)
	for py in size:
		for px in size:
			var p := Vector2(px, py) + Vector2(0.5, 0.5)
			# Unregelmäßiger Rand durch zwei Nebenballen.
			var d := (p - c).length()
			var d2 := (p - c - Vector2(-6 + v * 2, -3)).length()
			var d3 := (p - c - Vector2(6 - v, 2)).length()
			var m := minf(d / r, minf(d2 / (r * 0.6), d3 / (r * 0.65)))
			if m > 1.0:
				continue
			var n := PixelTiles.hash01(px + v * 40, py, _seed)
			var light := (p - c + Vector2(3, 4)).length() / r
			var color: Color
			if m > 0.88:
				# Ausgefranster Rand: Schachbrett-Dither.
				if (px + py) % 2 == 0:
					continue
				color = col[1]
			elif light > 0.95:
				color = col[1]
			elif light > 0.6:
				color = col[2]
			else:
				color = col[3] if n > 0.25 else col[2]
			img.set_pixel(px, py, Color(color, 0.96))
	return ImageTexture.create_from_image(img)
