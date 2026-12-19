extends Node2D
## Zerstörbare Felsen in der Arena (Draufsicht). Ein Höhenfeld aus
## Voxelsäulen: 4 x 4 Säulen je Kachel, jede 0 bis 3 Höhenstufen hoch
## (ArenaMode.BAND_H je Stufe, damit Kollision und Stehen wie bei Blöcken
## funktionieren). Kugeln fressen sich in der Höhe ihres Treffers hinein,
## was darüber liegt, bricht mit ein. Explosionen sprengen Krater.
##
## Kartendaten: "rock_stamps" = [[x, y, radius, stufe], ...] in Kacheln
## (Pinselstriche aus dem Editor), "rock_mat" = "sandstone" | "granite" |
## "earth" (fehlt: nach Bodentextur). Die Form ist deterministisch aus den
## Stempeln und dem Kartennamen, damit Host und Clients gleich bauen.
##
## Netz: wie RockGrid der Seitenansicht. carved(center, radius) geht vom
## Host über LevelGenerator.rock_carved an die Clients, die carve(..., true)
## aufrufen. Kugeltreffer tragen die Höhenstufe im Radius (BAND_CODE).
## (Kein class_name, preload in ArenaBuilder.)

signal carved(center: Vector2, radius: float)
## Für die 3D-Ansicht: geänderte Chunks und Trümmer-Effekt.
signal chunks_changed(chunks: Array)
signal debris(center: Vector2, z: float, count: int, color: Color)

const VPT: int = 4            # Voxel je Kachel und Richtung
const MAX_LEVEL: int = 3
const CHUNK: int = 16         # Voxel je Chunk und Richtung
# Kugeltreffer: Radius + BAND_CODE * (Stufe + 1). Explosionen bleiben darunter.
const BAND_CODE: float = 1000.0

const MATERIALS := {
	# Farben bewusst gegen den jeweiligen Boden gesetzt (Kontrast):
	# Sandstein rötlich auf gelbem Sand, Granit kühl blaugrau auf warmem
	# Pflaster, Erde braun auf grüner Wiese.
	"sandstone": {
		"strata": [Color(0.76, 0.4, 0.22), Color(0.85, 0.53, 0.32), Color(0.6, 0.3, 0.17), Color(0.79, 0.46, 0.27)],
		"top": Color(0.78, 0.47, 0.29),
		"dust": Color(0.85, 0.62, 0.42),
	},
	"granite": {
		"strata": [Color(0.33, 0.36, 0.41), Color(0.41, 0.44, 0.5), Color(0.27, 0.3, 0.35), Color(0.37, 0.39, 0.45)],
		"top": Color(0.45, 0.48, 0.54),
		"dust": Color(0.62, 0.64, 0.68),
	},
	"earth": {
		"strata": [Color(0.4, 0.27, 0.16), Color(0.48, 0.33, 0.2), Color(0.32, 0.21, 0.13), Color(0.44, 0.3, 0.18)],
		"top": Color(0.52, 0.39, 0.24),
		"dust": Color(0.55, 0.44, 0.32),
	},
}

class RockBody extends StaticBody2D:
	var rocks: Node = null
	var band: int = 0
	func hit_rock(point: Vector2, damage: float, dir: Vector2 = Vector2.ZERO) -> void:
		if rocks != null and is_instance_valid(rocks):
			rocks.hit(point, damage, dir, band)

var vw: int = 0
var vh: int = 0
var v: float = 9.0            # Weltpixel je Voxel
var levels := PackedByteArray()
var material_id: String = "earth"
var authority: bool = true
var grid: ArenaGrid = null
var _bodies: Dictionary = {}  # Vector2i Chunk -> Array[RockBody]
var _dirty: Dictionary = {}

## Baut das Höhenfeld. Gibt false zurück, wenn die Karte keine Felsen hat.
func build(data: Dictionary, arena_grid: ArenaGrid, is_authority: bool) -> bool:
	grid = arena_grid
	authority = is_authority
	vw = grid.width * VPT
	vh = grid.height * VPT
	v = grid.tile / float(VPT)
	material_id = material_for(data)
	levels = generate(data, grid.width, grid.height)
	# Nur auf freiem Boden: keine Blöcke, Löcher, Rampen, Spawns.
	var rows: Array = data.get("rows", [])
	var any := false
	for vy in range(vh):
		for vx in range(vw):
			var i := vy * vw + vx
			if levels[i] == 0:
				continue
			var cell := Vector2i(vx / VPT, vy / VPT)
			if not _cell_allows_rock(cell, rows):
				levels[i] = 0
			else:
				any = true
	if not any:
		return false
	add_to_group("rock_grid")
	add_to_group("battle_scars")
	add_to_group("arena_rocks")
	for cy in range((vh + CHUNK - 1) / CHUNK):
		for cx in range((vw + CHUNK - 1) / CHUNK):
			_rebuild_bodies(Vector2i(cx, cy))
	return true

func _cell_allows_rock(cell: Vector2i, rows: Array) -> bool:
	if grid.blocks.has(cell) or grid.holes.has(cell) or grid.ramps.has(cell) or grid.segment_cells.has(cell):
		return false
	if cell.y < rows.size():
		var row := str(rows[cell.y])
		if cell.x < row.length() and row[cell.x] == "S":
			return false
	return true

static func material_for(data: Dictionary) -> String:
	var m := str(data.get("rock_mat", ""))
	if MATERIALS.has(m):
		return m
	match str(data.get("floor_tex", "grass")):
		"sand":
			return "sandstone"
		"cobble":
			return "granite"
	return "earth"

## Höhenfeld aus den Pinsel-Stempeln. Statisch, damit der Editor dieselbe
## Form als Vorschau zeichnen kann.
static func generate(data: Dictionary, w: int, h: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(w * VPT * h * VPT)
	var seed_v := int(data.get("rock_seed", 7)) & 0xFFFF
	var nvw := w * VPT
	for st in data.get("rock_stamps", []):
		if (st as Array).size() < 4:
			continue
		var cx := float(st[0])
		var cy := float(st[1])
		var r := maxf(0.3, float(st[2]))
		var lvl := clampi(int(st[3]), 1, MAX_LEVEL)
		var reach := r * 1.35
		var x0 := maxi(0, int(floor((cx - reach) * VPT)))
		var x1 := mini(nvw - 1, int(ceil((cx + reach) * VPT)))
		var y0 := maxi(0, int(floor((cy - reach) * VPT)))
		var y1 := mini(h * VPT - 1, int(ceil((cy + reach) * VPT)))
		for vy in range(y0, y1 + 1):
			for vx in range(x0, x1 + 1):
				var p := Vector2((float(vx) + 0.5) / VPT, (float(vy) + 0.5) / VPT)
				var d := p.distance_to(Vector2(cx, cy)) / r
				# Rauer Rand: weiches Rauschen + etwas Körnung je Voxel.
				var n := _vnoise(p * 1.4, seed_v) - 0.5
				var g := _hash01(vx * 7919 + vy * 104729 + seed_v) - 0.5
				var e := d + n * 0.55 + g * 0.12
				if e >= 1.0:
					continue
				var frac := clampf((1.0 - e) * 2.2, 0.0, 1.0)
				var l := clampi(int(ceil(float(lvl) * frac)), 1, lvl)
				var i := vy * nvw + vx
				if l > out[i]:
					out[i] = l
	return out

static func _hash01(n: int) -> float:
	var x := (n * 0x27d4eb2d) ^ (n >> 15)
	x = (x * 0x165667b1) & 0x7FFFFFFF
	return float(x % 100003) / 100003.0

static func _vnoise(p: Vector2, s: int) -> float:
	var ix := int(floor(p.x))
	var iy := int(floor(p.y))
	var fx := p.x - floorf(p.x)
	var fy := p.y - floorf(p.y)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := _hash01(ix * 374761 + iy * 668265 + s)
	var b := _hash01((ix + 1) * 374761 + iy * 668265 + s)
	var c := _hash01(ix * 374761 + (iy + 1) * 668265 + s)
	var d := _hash01((ix + 1) * 374761 + (iy + 1) * 668265 + s)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)

func level_at(vx: int, vy: int) -> int:
	if vx < 0 or vy < 0 or vx >= vw or vy >= vh:
		return 0
	return levels[vy * vw + vx]

## Höchste Felsoberkante einer Kachel (Bots, Spawns, Sicht).
func cell_top(cell: Vector2i) -> float:
	var best := 0
	for y in range(cell.y * VPT, cell.y * VPT + VPT):
		for x in range(cell.x * VPT, cell.x * VPT + VPT):
			best = maxi(best, level_at(x, y))
	return float(best) * ArenaMode.BAND_H

## Höchste Felsoberkante unter einer Fußfläche, höchstens limit.
func top_under(pos: Vector2, half: Vector2, limit: float) -> float:
	var x0 := int(floor((pos.x - half.x) / v))
	var x1 := int(floor((pos.x + half.x) / v))
	var y0 := int(floor((pos.y - half.y) / v))
	var y1 := int(floor((pos.y + half.y) / v))
	var best := 0.0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var top := float(level_at(x, y)) * ArenaMode.BAND_H
			if top <= limit and top > best:
				best = top
	return best

func color_of(level: int) -> Color:
	var m: Dictionary = MATERIALS[material_id]
	var s: Array = m["strata"]
	return s[clampi(level - 1, 0, s.size() - 1)]

# --- Treffer -------------------------------------------------------------

## Kugel oder Schlag trifft den Fels in Höhenstufe band (0 = Boden).
func hit(point: Vector2, damage: float, dir: Vector2 = Vector2.ZERO, band: int = 0) -> void:
	var r := clampf(8.0 + damage * 0.25, 10.0, 22.0)
	carve(point + dir.normalized() * 3.0, r + BAND_CODE * float(band + 1))

## Explosion (Gruppe rock_grid wie in der Seitenansicht).
func apply_blast(blast_position: Vector2, radius: float, _force: float = 0.0, _attacker: Node = null) -> void:
	carve(blast_position, minf(radius, BAND_CODE - 1.0))

## Sichtbare Explosionen (NetFx, Gruppe battle_scars): kleinere Krater.
func add_scar(pos: Vector2, radius: float) -> void:
	if authority:
		carve(pos, clampf(radius * 0.7, 10.0, BAND_CODE - 1.0))

## Krater schlagen. Radius >= BAND_CODE: Kugeltreffer in einer Höhenstufe,
## alles in Reichweite sinkt auf diese Stufe (darüber bricht ein).
## Sonst Explosion: innen bis zum Boden, außen eine Stufe weniger.
func carve(center: Vector2, radius: float, from_network: bool = false) -> void:
	if not authority and not from_network:
		return
	var band := -1
	var r := radius
	if radius >= BAND_CODE:
		band = int(floor(radius / BAND_CODE)) - 1
		r = radius - BAND_CODE * float(band + 1)
	var rv := r / v
	var cx := center.x / v
	var cy := center.y / v
	var x0 := maxi(0, floori(cx - rv - 1.0))
	var x1 := mini(vw - 1, ceili(cx + rv + 1.0))
	var y0 := maxi(0, floori(cy - rv - 1.0))
	var y1 := mini(vh - 1, ceili(cy + rv + 1.0))
	var removed := 0
	var top_removed := 0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var i := y * vw + x
			var l: int = levels[i]
			if l == 0:
				continue
			var d := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy).length()
			if d > rv:
				continue
			var nl := l
			if band >= 0:
				nl = mini(l, band)
			elif d <= rv * 0.6:
				nl = 0
			else:
				nl = l - 1
			if nl < l:
				removed += l - nl
				top_removed = maxi(top_removed, l)
				levels[i] = nl
				_dirty[Vector2i(x / CHUNK, y / CHUNK)] = true
	if removed == 0:
		return
	if authority:
		carved.emit(center, radius)
	var z := float(maxi(0, band)) * ArenaMode.BAND_H + ArenaMode.BAND_H * 0.5
	debris.emit(center, z, mini(40, 4 + removed * 2), color_of(top_removed))
	SoundManager.play_sound("bounce", 0.3, -14.0)
	_flush_dirty()

func _flush_dirty() -> void:
	var list: Array = _dirty.keys()
	_dirty.clear()
	for c in list:
		_rebuild_bodies(c)
	chunks_changed.emit(list)

# --- Kollision -----------------------------------------------------------

## Je Höhenstufe ein Körper pro Chunk aus zusammengefassten Rechtecken.
func _rebuild_bodies(chunk: Vector2i) -> void:
	for b in _bodies.get(chunk, []):
		if is_instance_valid(b):
			b.queue_free()
	var made: Array = []
	var bx := chunk.x * CHUNK
	var by := chunk.y * CHUNK
	var cw := mini(CHUNK, vw - bx)
	var chh := mini(CHUNK, vh - by)
	for band in range(MAX_LEVEL):
		var used := PackedByteArray()
		used.resize(cw * chh)
		var body: RockBody = null
		for y in range(chh):
			for x in range(cw):
				if used[y * cw + x] != 0 or level_at(bx + x, by + y) <= band:
					continue
				# Gierig: nach rechts, dann so weit nach unten wie möglich.
				var x_end := x
				while x_end + 1 < cw and used[y * cw + x_end + 1] == 0 and level_at(bx + x_end + 1, by + y) > band:
					x_end += 1
				var y_end := y
				var ok := true
				while ok and y_end + 1 < chh:
					for xx in range(x, x_end + 1):
						if used[(y_end + 1) * cw + xx] != 0 or level_at(bx + xx, by + y_end + 1) <= band:
							ok = false
							break
					if ok:
						y_end += 1
				for yy in range(y, y_end + 1):
					for xx in range(x, x_end + 1):
						used[yy * cw + xx] = 1
				if body == null:
					body = RockBody.new()
					body.rocks = self
					body.band = band
					body.add_to_group("solid")
					body.add_to_group("arena_block")
					body.add_to_group("arena_rock")
					body.collision_layer = ArenaMode.band_bit(band)
					body.collision_mask = 7
					add_child(body)
					made.append(body)
				var col := CollisionShape2D.new()
				var rect := RectangleShape2D.new()
				rect.size = Vector2(float(x_end - x + 1), float(y_end - y + 1)) * v
				col.shape = rect
				col.position = (Vector2(bx + x, by + y) + Vector2(float(x_end - x + 1), float(y_end - y + 1)) * 0.5) * v
				body.add_child(col)
	_bodies[chunk] = made

# Seitenansicht-Schnittstelle (LevelGenerator ruft das bei Kachel-Änderungen).
func cell_changed(_cell: Vector2i) -> void:
	pass

func cell_mostly_rock(cell: Vector2i) -> bool:
	return cell_top(cell) > 0.0
