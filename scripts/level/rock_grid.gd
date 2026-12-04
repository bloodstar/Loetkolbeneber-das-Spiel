extends Node2D

## Zerstörbarer Voxel-Fels (Seitenansicht). Ein Knoten je Level hält alle
## Felsen als Voxelraster: 6 Voxel je Kachel, ein Voxel = 6 Weltpixel.
##
## - Aussehen und Anfangsform: RockVoxels (Umriss, Schichten, Schnee).
## - Darstellung, Tiefe und Kollision in Chunks zu 24 x 24 Voxeln (4 x 4
##   Kacheln); geändert wird nur, was ein Treffer berührt.
## - Kollision: exakte Rechtecke plus flache Rampen über Stufen von 1-2
##   Voxeln auf Oberseiten, damit man über den rauen Fels laufen kann.
## - Treffer (Kugeln, Schläge, Explosionen) schlagen runde Krater.
## - Einsturz: Voxel-Inseln ohne Verbindung zu festem Gelände fallen als
##   Ganzes, bis sie aufliegen, und treffen Spieler darunter.
##
## Netz: Nur der Host entscheidet über Krater (Signal carved -> RPC). Clients
## schlagen dieselben Krater; Einsturz und Fall rechnen beide Seiten gleich
## nach (gleiches Raster, gleiche Reihenfolge), nur Schaden macht der Host.
##
## Kein class_name: LevelGenerator lädt es per preload.

const RockVoxels := preload("res://scripts/level/rock_voxels.gd")
const ChunkBody := preload("res://scripts/level/rock_chunk_body.gd")

signal carved(center: Vector2, radius: float)

const V: int = 6            # Weltpixel je Voxel
const TV: int = 6           # Voxel je Kachel
const CH: int = 24          # Voxel je Chunk und Richtung
const PX: int = 12          # Texturpixel je Voxel (Sprite halb skaliert)
const FALL_GRAVITY: float = 1900.0
const CRUSH_DAMAGE: float = 30.0
const EMPTY: int = 0
const ROCK: int = 1
const PENDING: int = 2      # gelandet in der Logik, sichtbar erst nach dem Fall

var vw: int = 0
var vh: int = 0
var data := PackedByteArray()
## 1 = Eis (Eiszapfen): heller gefärbt, fällt mit.
var ice := PackedByteArray()
## Eiszapfen-Bereiche in Kacheln (Rect2i), vom Generator vor build() gesetzt.
var icicle_rects: Array = []
var biome: String = ""
var authority: bool = true
## Kachel -> fest (Halt und Hindernis für fallende Felsen). Vom Generator.
var anchor_cell: Callable

var _chunks: Dictionary = {}     # Vector2i -> {root, sprite, depth, body}
var _dirty: Dictionary = {}
var _dirty_depth: Dictionary = {}
var _collapse_seeds: Array[Vector2i] = []
var _collapse_queued: bool = false
var _pal: Array = []
var _dust: Color = Color(0, 0, 0, 0)
var _anchor_cache: Dictionary = {}

func _ready() -> void:
	add_to_group("rock_grid")

## Aufbau aus den Felskacheln. rock_cells: Vector2i -> true.
func build(map_w: int, map_h: int, rock_cells: Dictionary, closed: Callable, level_biome: String, is_authority: bool) -> void:
	vw = map_w * TV
	vh = map_h * TV
	biome = level_biome
	authority = is_authority
	_pal = RockVoxels.palette(biome)
	_dust = RockVoxels.top_color(biome)
	data = PackedByteArray()
	data.resize(vw * vh)
	data.fill(EMPTY)
	ice = PackedByteArray()
	ice.resize(vw * vh)
	ice.fill(0)
	var rock_fn := func(c: Vector2i) -> bool: return rock_cells.has(c)
	for raw in rock_cells.keys():
		var cell: Vector2i = raw
		var icicle: Rect2i = Rect2i()
		for r in icicle_rects:
			if (r as Rect2i).has_point(cell):
				icicle = r
		for ly in range(TV):
			for lx in range(TV):
				var vx := cell.x * TV + lx
				var vy := cell.y * TV + ly
				if icicle.size != Vector2i.ZERO:
					if RockVoxels.icicle_filled(vx, vy, Rect2i(icicle.position * TV, icicle.size * TV)):
						data[vy * vw + vx] = ROCK
						ice[vy * vw + vx] = 1
				elif RockVoxels.filled(vx, vy, rock_fn, closed):
					data[vy * vw + vx] = ROCK
	for raw in rock_cells.keys():
		var cell: Vector2i = raw
		_dirty[Vector2i(floori(float(cell.x * TV) / CH), floori(float(cell.y * TV) / CH))] = true
	_flush()

# --- Abfragen -----------------------------------------------------------------

func at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= vw or y >= vh:
		return EMPTY
	return data[y * vw + x]

func _solid_vis(x: int, y: int) -> bool:
	return at(x, y) == ROCK

func _is_ice(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= vw or y >= vh:
		return false
	return ice[y * vw + x] != 0

## Farbe eines Voxels: Gestein, bei Eis heller und bläulich.
func _vcolor(vx: int, vy: int, is_ice: bool) -> Color:
	var c := RockVoxels.color(vx, vy, _pal)
	if is_ice:
		c = c.lerp(Color("e4f5ff"), 0.6 + PixelTiles.hash01(vx, vy, 41) * 0.15)
	return c

## Kachel zu mindestens der Hälfte Fels? (Bots, Kisten-Einsturz)
func cell_mostly_rock(cell: Vector2i) -> bool:
	var n := 0
	for ly in range(TV):
		for lx in range(TV):
			if at(cell.x * TV + lx, cell.y * TV + ly) != EMPTY:
				n += 1
	return n * 2 >= TV * TV

func _is_anchor_voxel(x: int, y: int) -> bool:
	if x < 0 or x >= vw:
		return y >= 0 and y < vh
	if y < 0 or y >= vh:
		return false
	var cell := Vector2i(floori(float(x) / TV), floori(float(y) / TV))
	if _anchor_cache.has(cell):
		return _anchor_cache[cell]
	var a: bool = anchor_cell.call(cell)
	_anchor_cache[cell] = a
	return a

## Der Generator meldet geänderte Kacheln (zerstörte Blöcke): Halt neu prüfen.
func cell_changed(cell: Vector2i) -> void:
	_anchor_cache.erase(cell)
	for ly in range(-1, TV + 1):
		for lx in range(-1, TV + 1):
			var x := cell.x * TV + lx
			var y := cell.y * TV + ly
			if at(x, y) != EMPTY:
				_collapse_seeds.append(Vector2i(x, y))
	_queue_collapse()

# --- Treffer ------------------------------------------------------------------

## Kugel oder Schlag an einem Punkt (Weltkoordinaten).
func hit(point: Vector2, damage: float, dir: Vector2 = Vector2.ZERO) -> void:
	var r := clampf(7.0 + damage * 0.22, 8.0, 18.0)
	carve(point + dir.normalized() * 3.0, r)

## Explosion (TNT, Granaten): großer Krater.
func apply_blast(blast_position: Vector2, radius: float, _force: float = 0.0, _attacker: Node = null) -> void:
	carve(blast_position, clampf(radius * 0.5, 14.0, 70.0))

static func blast_all(tree: SceneTree, pos: Vector2, radius: float) -> void:
	for g in tree.get_nodes_in_group("rock_grid"):
		if is_instance_valid(g):
			g.apply_blast(pos, radius)

## Krater schlagen. from_network: vom Host gemeldet (Client). Lokale Aufrufe
## auf Clients werden ignoriert, dort zählt nur, was der Host schickt.
func carve(center: Vector2, radius: float, from_network: bool = false) -> void:
	if not authority and not from_network:
		return
	var local := center - global_position
	var cx := local.x / V
	var cy := local.y / V
	var rv := radius / V
	var x0 := maxi(0, floori(cx - rv - 1.0))
	var x1 := mini(vw - 1, ceili(cx + rv + 1.0))
	var y0 := maxi(0, floori(cy - rv - 1.0))
	var y1 := mini(vh - 1, ceili(cy + rv + 1.0))
	var removed := 0
	var debris_col := Color(0, 0, 0, 0)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var i := y * vw + x
			if data[i] == EMPTY:
				continue
			var d := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy).length()
			if d <= rv:
				data[i] = EMPTY
				ice[i] = 0
				removed += 1
				if debris_col.a == 0.0:
					debris_col = _vcolor(x, y, ice[i] != 0)
				_mark_dirty(x, y)
	if removed == 0:
		return
	if authority:
		carved.emit(center, radius)
	_spawn_debris(center, mini(10, 2 + removed / 4), debris_col)
	SoundManager.play_sound("bounce", 0.3, -14.0)
	# Nachbarn des Kraters auf Halt prüfen.
	for y in range(y0 - 1, y1 + 2):
		for x in range(x0 - 1, x1 + 2):
			if at(x, y) != EMPTY:
				var d := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy).length()
				if d <= rv + 1.6:
					_collapse_seeds.append(Vector2i(x, y))
	_queue_collapse()

func _mark_dirty(x: int, y: int) -> void:
	var c := Vector2i(floori(float(x) / CH), floori(float(y) / CH))
	_dirty[c] = true
	# Nachbar-Chunks am Rand: Fasen und Rampen hängen am Nachbarvoxel.
	var lx := x - c.x * CH
	var ly := y - c.y * CH
	if lx <= 4:
		_dirty[c + Vector2i.LEFT] = true
	if lx >= CH - 5:
		_dirty[c + Vector2i.RIGHT] = true
	if ly <= 4:
		_dirty[c + Vector2i.UP] = true
	if ly >= CH - 5:
		_dirty[c + Vector2i.DOWN] = true
	# Diagonal: die abgewitterte Vorderseite reicht ein paar Voxel weit.
	if (lx <= 4 or lx >= CH - 5) and (ly <= 4 or ly >= CH - 5):
		_dirty[c + Vector2i(-1 if lx <= 4 else 1, -1 if ly <= 4 else 1)] = true
	# Die Felsdicke reicht DEPTH_REACH Voxel weit: dort nur die Tiefe neu.
	var r := DEPTH_REACH + 1
	for p in [Vector2i(x - r, y - r), Vector2i(x + r, y - r), Vector2i(x - r, y + r), Vector2i(x + r, y + r)]:
		_dirty_depth[Vector2i(floori(float(p.x) / CH), floori(float(p.y) / CH))] = true

func _queue_collapse() -> void:
	if _collapse_queued:
		return
	_collapse_queued = true
	call_deferred("_run_collapse")

func _process(_delta: float) -> void:
	if not _dirty.is_empty():
		_flush()

# --- Einsturz -----------------------------------------------------------------

func _run_collapse() -> void:
	_collapse_queued = false
	if _collapse_seeds.is_empty():
		return
	var seeds := _collapse_seeds.duplicate()
	_collapse_seeds.clear()
	# Feste Reihenfolge: Host und Client müssen gleich rechnen.
	seeds.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var supported_seen: Dictionary = {}
	var islands: Array = []
	var taken: Dictionary = {}   # Voxel schon in einer losen Insel
	for s in seeds:
		if at(s.x, s.y) == EMPTY or supported_seen.has(s):
			continue
		if taken.has(s):
			continue
		var res := _flood(s, supported_seen)
		if not res.is_empty():
			islands.append(res)
			for c in res:
				taken[c] = true
	# Gehaltene Teile: liegt der Schwerpunkt weit neben der Auflage, kippt
	# das ganze Stück um (nur Halt von unten zählt, seitlich/oben = verankert).
	var assessed: Dictionary = {}
	for s in seeds:
		if at(s.x, s.y) == EMPTY or assessed.has(s) or not supported_seen.has(s):
			continue
		var tip := _unstable_component(s, assessed)
		if not tip.is_empty():
			islands.append(tip)
	if islands.is_empty():
		return
	# Unterste Inseln zuerst, damit obere auf ihnen landen können.
	islands.sort_custom(func(a, b): return _max_y(a) > _max_y(b))
	for island in islands:
		_drop_island(island)

func _max_y(cells: Array) -> int:
	var m := -1
	for c in cells:
		m = maxi(m, (c as Vector2i).y)
	return m

## Tiefensuche ab s. Erreicht sie Halt, werden alle besuchten Voxel als
## gehalten gemerkt und [] zurückgegeben; sonst die ganze Insel.
func _flood(s: Vector2i, supported_seen: Dictionary) -> Array:
	var seen: Dictionary = {s: true}
	var stack: Array[Vector2i] = [s]
	var cells: Array = []
	# Reihenfolge: nach unten zuletzt einlegen = zuerst prüfen, damit die
	# Suche schnell den Boden findet.
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		cells.append(c)
		for d in dirs:
			var n: Vector2i = c + d
			if n.x < 0 or n.x >= vw or n.y < 0 or n.y >= vh:
				if _is_anchor_voxel(n.x, n.y):
					return _mark_supported(seen, supported_seen)
				continue
			if data[n.y * vw + n.x] != EMPTY:
				if supported_seen.has(n):
					return _mark_supported(seen, supported_seen)
				if not seen.has(n):
					seen[n] = true
					stack.append(n)
			elif _is_anchor_voxel(n.x, n.y):
				return _mark_supported(seen, supported_seen)
	return cells

const STABLE_MAX_VOXELS: int = 5000   # größere Stücke gelten als Gelände
const TIP_GRIP: float = 45.0          # Haftung je Auflagevoxel (Voxel-Masse * Hebel)

## Ganze gehaltene Komponente ab s. Kippt sie (Schwerpunkt neben der Auflage,
## Drehmoment größer als die Haftung), kommt sie zurück, sonst [].
func _unstable_component(s: Vector2i, assessed: Dictionary) -> Array:
	var seen: Dictionary = {s: true}
	var stack: Array[Vector2i] = [s]
	var cells: Array = []
	var anchored := false
	var sup_lo := 1 << 30
	var sup_hi := -1
	var sup_n := 0
	var sum_x := 0.0
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		cells.append(c)
		sum_x += float(c.x) + 0.5
		if cells.size() > STABLE_MAX_VOXELS:
			anchored = true
		for d in dirs:
			var nb: Vector2i = c + d
			var inside := nb.x >= 0 and nb.x < vw and nb.y >= 0 and nb.y < vh
			if inside and data[nb.y * vw + nb.x] != EMPTY:
				if not seen.has(nb):
					seen[nb] = true
					stack.append(nb)
				continue
			if not _is_anchor_voxel(nb.x, nb.y):
				continue
			if d == Vector2i.DOWN:
				sup_lo = mini(sup_lo, c.x)
				sup_hi = maxi(sup_hi, c.x + 1)
				sup_n += 1
			else:
				anchored = true
	assessed.merge(seen)
	if anchored or sup_n == 0:
		return []
	var cx := sum_x / float(cells.size())
	var lever := 0.0
	if cx < float(sup_lo):
		lever = float(sup_lo) - cx
	elif cx > float(sup_hi):
		lever = cx - float(sup_hi)
	if lever <= 0.0:
		return []
	if float(cells.size()) * lever <= TIP_GRIP * float(sup_n):
		return []
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return cells

func _mark_supported(seen: Dictionary, supported_seen: Dictionary) -> Array:
	supported_seen.merge(seen)
	return []

func _blocked(x: int, y: int) -> bool:
	if y >= vh:
		return false
	if x < 0 or x >= vw or y < 0:
		return true
	if data[y * vw + x] != EMPTY:
		return true
	return _is_anchor_voxel(x, y)

## Insel aus dem Raster nehmen, ihren Fall als starren Körper vorausrechnen
## (Schwerpunkt, Kippen über Kanten, Drehen, Abrutschen), das Ergebnis logisch
## sofort an die Landestelle setzen (PENDING) und den Fall zeigen.
## Rein deterministisch: Host und Clients rechnen dasselbe.
func _drop_island(cells: Array) -> void:
	var ice_cells := {}
	var occ := {}
	for c in cells:
		var v: Vector2i = c
		var i := v.y * vw + v.x
		if ice[i] != 0:
			ice_cells[v] = true
		occ[v] = true
		data[i] = EMPTY
		ice[i] = 0
		_mark_dirty(v.x, v.y)
	var sim := _simulate_body(cells, occ)
	var frames: Array = sim.frames
	var moved: bool = sim.moved
	if not moved:
		for c in cells:
			var v: Vector2i = c
			data[v.y * vw + v.x] = ROCK
			if ice_cells.has(v):
				ice[v.y * vw + v.x] = 1
		return
	var landed: Array = []
	if not sim.out:
		landed = _rasterize_body(occ, ice_cells, sim.com, sim.p, sim.a)
	_animate_body(cells, ice_cells, sim.com, frames, landed, sim.out)

# --- Starrkörper ------------------------------------------------------------------

const SIM_DT: float = 1.0 / 180.0
const SIM_MAX_STEPS: int = 180 * 6
const SIM_FRAME_EVERY: int = 3
const SIM_RESTITUTION: float = 0.12
const SIM_FRICTION: float = 0.65
const SIM_MAX_SPEED: float = 190.0   # Voxel/s

## Rechnet den Fall einer Voxelinsel. Einheiten: Voxel, y nach unten.
## Rückgabe: {moved, out, com, p, a, frames:[Vector3(px, py, a)]}.
func _simulate_body(cells: Array, occ: Dictionary) -> Dictionary:
	var n := cells.size()
	var com := Vector2.ZERO
	for c in cells:
		com += Vector2(c) + Vector2(0.5, 0.5)
	com /= float(n)
	# Randvoxel als Kontaktpunkte, Trägheitsmoment über alle Voxel.
	var pts: Array[Vector2] = []
	var inertia := 0.0
	var reach := 0.0
	for c in cells:
		var v: Vector2i = c
		var r := Vector2(v) + Vector2(0.5, 0.5) - com
		inertia += r.length_squared() + 1.0 / 6.0
		reach = maxf(reach, r.length())
		if not (occ.has(v + Vector2i.UP) and occ.has(v + Vector2i.DOWN) and occ.has(v + Vector2i.LEFT) and occ.has(v + Vector2i.RIGHT)):
			pts.append(r)
			# Ecken mitnehmen, damit Kanten sauber aufsetzen.
			if not occ.has(v + Vector2i.DOWN):
				if not occ.has(v + Vector2i.LEFT):
					pts.append(r + Vector2(-0.45, 0.45))
				if not occ.has(v + Vector2i.RIGHT):
					pts.append(r + Vector2(0.45, 0.45))
	var mass := float(n)
	var inv_m := 1.0 / mass
	var inv_i := 1.0 / maxf(inertia, 0.01)
	var g := FALL_GRAVITY / V
	var p := com
	var a := 0.0
	var vel := Vector2.ZERO
	var w := 0.0
	var frames: Array = [Vector3(p.x, p.y, a)]
	var rest := 0
	var out := false
	var max_disp := 0.0
	for step in range(SIM_MAX_STEPS):
		vel.y += g * SIM_DT
		if vel.length() > SIM_MAX_SPEED:
			vel = vel.normalized() * SIM_MAX_SPEED
		w = clampf(w, -12.0, 12.0)
		p += vel * SIM_DT
		a += w * SIM_DT
		var cs := cos(a)
		var sn := sin(a)
		# Kontakte sammeln.
		var contacts: Array = []
		var corr := Vector2.ZERO
		for r0 in pts:
			var r := Vector2(r0.x * cs - r0.y * sn, r0.x * sn + r0.y * cs)
			var q := p + r
			var cx := floori(q.x)
			var cy := floori(q.y)
			if not _blocked(cx, cy):
				continue
			var nd := _contact_normal(q, cx, cy)
			var nrm: Vector2 = nd[0]
			contacts.append([r, nrm])
			corr += nrm * float(nd[1])
		if not contacts.is_empty():
			# Lage korrigieren (gemittelt), dann Stoß-Impulse.
			p += corr / float(contacts.size()) * 0.8
			for _it in range(6):
				for ct in contacts:
					var r: Vector2 = ct[0]
					var nrm: Vector2 = ct[1]
					var u := vel + Vector2(-w * r.y, w * r.x)
					var vn := u.dot(nrm)
					if vn >= 0.0:
						continue
					var rn := r.x * nrm.y - r.y * nrm.x
					var j := -(1.0 + SIM_RESTITUTION) * vn / (inv_m + rn * rn * inv_i)
					vel += nrm * j * inv_m
					w += rn * j * inv_i
					# Reibung
					var t := Vector2(-nrm.y, nrm.x)
					var vt := (vel + Vector2(-w * r.y, w * r.x)).dot(t)
					var rt := r.x * t.y - r.y * t.x
					var jt := -vt / (inv_m + rt * rt * inv_i)
					jt = clampf(jt, -SIM_FRICTION * j, SIM_FRICTION * j)
					vel += t * jt * inv_m
					w += rt * jt * inv_i
		max_disp = maxf(max_disp, (p - com).length() + absf(a) * reach)
		if (step + 1) % SIM_FRAME_EVERY == 0:
			frames.append(Vector3(p.x, p.y, a))
		if p.y - reach > float(vh) + 2.0:
			out = true
			break
		if not contacts.is_empty() and vel.length() < 2.5 and absf(w) < 0.12:
			rest += 1
			if rest >= 20:
				break
		else:
			rest = 0
	frames.append(Vector3(p.x, p.y, a))
	return {"moved": max_disp >= 0.6, "out": out, "com": com, "p": p, "a": a, "frames": frames}

## Normale und Eindringtiefe für einen Punkt q in der festen Zelle (cx, cy):
## zur nächsten freien Seite hinaus.
func _contact_normal(q: Vector2, cx: int, cy: int) -> Array:
	var fx := q.x - float(cx)
	var fy := q.y - float(cy)
	var best := Vector2(0, -1)
	var depth := 9.0
	if not _blocked(cx, cy - 1) and fy < depth:
		best = Vector2(0, -1)
		depth = fy
	if not _blocked(cx - 1, cy) and fx < depth:
		best = Vector2(-1, 0)
		depth = fx
	if not _blocked(cx + 1, cy) and 1.0 - fx < depth:
		best = Vector2(1, 0)
		depth = 1.0 - fx
	if not _blocked(cx, cy + 1) and 1.0 - fy < depth:
		best = Vector2(0, 1)
		depth = 1.0 - fy
	if depth > 1.0:
		depth = fy
	return [best, depth]

## Endlage ins Raster schreiben: jede Zielzelle prüft rückwärts, welches
## Ursprungsvoxel dort liegt. Belegte Zellen bleiben frei.
func _rasterize_body(occ: Dictionary, ice_cells: Dictionary, com: Vector2, p: Vector2, a: float) -> Array:
	var cs := cos(a)
	var sn := sin(a)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for raw in occ.keys():
		var v: Vector2i = raw
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var r: Vector2 = Vector2(v) + corner - com
			var q := p + Vector2(r.x * cs - r.y * sn, r.x * sn + r.y * cs)
			lo = lo.min(q)
			hi = hi.max(q)
	var landed: Array = []
	for y in range(maxi(0, floori(lo.y)), mini(vh - 1, ceili(hi.y)) + 1):
		for x in range(maxi(0, floori(lo.x)), mini(vw - 1, ceili(hi.x)) + 1):
			var d := Vector2(float(x) + 0.5, float(y) + 0.5) - p
			var o := com + Vector2(d.x * cs + d.y * sn, -d.x * sn + d.y * cs)
			var src := Vector2i(floori(o.x), floori(o.y))
			if not occ.has(src):
				continue
			var i := y * vw + x
			if data[i] != EMPTY or _is_anchor_voxel(x, y):
				continue
			data[i] = PENDING
			if ice_cells.has(src):
				ice[i] = 1
			landed.append(Vector2i(x, y))
	return landed

# --- Fall-Animation -------------------------------------------------------------

func _animate_body(cells: Array, ice_cells: Dictionary, com: Vector2, frames: Array, landed: Array, out: bool) -> void:
	var min_v := Vector2i(1 << 30, 1 << 30)
	var max_v := Vector2i(-1, -1)
	var occ: Dictionary = {}
	for c in cells:
		var v: Vector2i = c
		min_v = Vector2i(mini(min_v.x, v.x), mini(min_v.y, v.y))
		max_v = Vector2i(maxi(max_v.x, v.x), maxi(max_v.y, v.y))
		occ[v] = true
	var size := max_v - min_v + Vector2i.ONE
	var img := Image.create(size.x * PX, size.y * PX, false, Image.FORMAT_RGBA8)
	for raw in occ.keys():
		var v: Vector2i = raw
		_paint_voxel(img, (v.x - min_v.x) * PX, (v.y - min_v.y) * PX, v.x, v.y,
			occ.has(v + Vector2i.UP), occ.has(v + Vector2i.DOWN), occ.has(v + Vector2i.LEFT), occ.has(v + Vector2i.RIGHT), occ.has(v + Vector2i(0, -2)), ice_cells.has(v))
	var spr := Sprite2D.new()
	spr.centered = false
	spr.texture = ImageTexture.create_from_image(img)
	spr.scale = Vector2.ONE * (float(V) / float(PX))
	# Drehpunkt = Schwerpunkt.
	spr.offset = (Vector2(min_v) - com) * float(PX)
	spr.position = com * V
	add_child(spr)
	var player := RockFallPlayer.new()
	player.frames = frames
	player.frame_time = SIM_DT * SIM_FRAME_EVERY
	player.sprite = spr
	player.voxel = V
	player.fade = out
	player.finished.connect(func():
		spr.queue_free()
		if not out:
			_land(landed))
	spr.add_child(player)

## Spielt die vorausberechneten Lagen eines fallenden Felsstücks ab.
class RockFallPlayer extends Node:
	signal finished
	var frames: Array = []
	var frame_time: float = 1.0 / 60.0
	var sprite: Sprite2D
	var voxel: float = 6.0
	var fade: bool = false
	var _t: float = 0.0
	var _done: bool = false

	func _process(delta: float) -> void:
		if _done or sprite == null:
			return
		_t += delta
		var f := _t / frame_time
		var i := floori(f)
		if i >= frames.size() - 1:
			_apply(frames[frames.size() - 1])
			_done = true
			finished.emit()
			return
		var a: Vector3 = frames[i]
		var b: Vector3 = frames[i + 1]
		_apply(a.lerp(b, f - float(i)))
		if fade:
			sprite.modulate.a = 1.0 - float(i) / float(frames.size())

	func _apply(fr: Vector3) -> void:
		sprite.position = Vector2(fr.x, fr.y) * voxel
		sprite.rotation = fr.z

func _land(landed: Array) -> void:
	var count := 0
	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	for c in landed:
		var v: Vector2i = c
		var i := v.y * vw + v.x
		if data[i] == PENDING:
			data[i] = ROCK
			count += 1
			_mark_dirty(v.x, v.y)
			min_p = min_p.min(Vector2(v * V))
			max_p = max_p.max(Vector2((v + Vector2i.ONE) * V))
	if count == 0:
		return
	var center := global_position + (min_p + max_p) * 0.5
	_spawn_debris(center + Vector2(0, (max_p.y - min_p.y) * 0.5), mini(12, 3 + count / 8), RockVoxels.color(0, 0, _pal))
	SoundManager.play_sound("bounce", 0.25, -8.0)
	if authority:
		_crush_players(landed, count)

## Host: Spieler unter gelandetem Fels nehmen Schaden; um sie herum wird ein
## Krater geschlagen, damit niemand im Fels steckt.
func _crush_players(landed: Array, count: int) -> void:
	var cells: Dictionary = {}
	for c in landed:
		cells[c] = true
	for player in get_tree().get_nodes_in_group("player"):
		if not is_instance_valid(player) or not (player is Node2D) or not player.has_method("take_damage"):
			continue
		var hp = player.get("current_health")
		if hp != null and float(hp) <= 0.0:
			continue
		var p := (player as Node2D).global_position - global_position
		var x0 := floori((p.x - 13.0) / V)
		var x1 := floori((p.x + 13.0) / V)
		var y0 := floori((p.y - 16.0) / V)
		var y1 := floori((p.y + 16.0) / V)
		var hit := false
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				if cells.has(Vector2i(x, y)) and at(x, y) == ROCK:
					hit = true
					break
			if hit:
				break
		if not hit:
			continue
		var side := signf(p.x - (float(x0 + x1) * 0.5 * V))
		if side == 0.0:
			side = 1.0
		player.take_damage(CRUSH_DAMAGE * clampf(float(count) / 30.0, 0.4, 1.0), Vector2(side * 220.0, -140.0))
		carve((player as Node2D).global_position, 24.0)

# --- Darstellung, Tiefe, Kollision ---------------------------------------------

func _flush() -> void:
	var keys := _dirty.keys()
	_dirty.clear()
	for k in keys:
		var c: Vector2i = k
		_dirty_depth.erase(c)
		if c.x < 0 or c.y < 0 or c.x * CH >= vw or c.y * CH >= vh:
			continue
		_rebuild_chunk(c)
	for k in _dirty_depth.keys():
		var c: Vector2i = k
		if _chunks.has(c):
			_build_depth(_chunks[c], c.x * CH, c.y * CH)
	_dirty_depth.clear()

func _rebuild_chunk(c: Vector2i) -> void:
	var ox := c.x * CH
	var oy := c.y * CH
	var any := false
	for y in range(CH):
		for x in range(CH):
			if _solid_vis(ox + x, oy + y):
				any = true
				break
		if any:
			break
	var ch: Dictionary = _chunks.get(c, {})
	if not any:
		if not ch.is_empty():
			(ch["root"] as Node).queue_free()
			_chunks.erase(c)
		return
	if ch.is_empty():
		var root := Node2D.new()
		root.name = "RockChunk_%d_%d" % [c.x, c.y]
		root.position = Vector2(ox * V, oy * V)
		add_child(root)
		var spr := Sprite2D.new()
		spr.centered = false
		spr.scale = Vector2.ONE * (float(V) / float(PX))
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		root.add_child(spr)
		var body: StaticBody2D = ChunkBody.new()
		body.grid = self
		body.collision_layer = 1
		body.collision_mask = 0
		body.add_to_group("solid")
		root.add_child(body)
		ch = {"root": root, "sprite": spr, "body": body, "depth": []}
		_chunks[c] = ch
	# Bild: nur Voxel, deren Vorderseite ganz vorne liegt; zurückgewichene
	# zeichnet die Tiefe (_build_depth).
	var prof := _depth_profile(ox, oy)
	var front: PackedByteArray = prof["front"]
	var img := Image.create(CH * PX, CH * PX, false, Image.FORMAT_RGBA8)
	for y in range(CH):
		for x in range(CH):
			var vx := ox + x
			var vy := oy + y
			if not _solid_vis(vx, vy) or front[(y + 1) * (CH + 2) + x + 1] > 0:
				continue
			_paint_voxel(img, x * PX, y * PX, vx, vy, _solid_vis(vx, vy - 1), _solid_vis(vx, vy + 1),
				_solid_vis(vx - 1, vy), _solid_vis(vx + 1, vy), _solid_vis(vx, vy - 2), _is_ice(vx, vy))
	img.generate_mipmaps()
	(ch["sprite"] as Sprite2D).texture = ImageTexture.create_from_image(img)
	# Rechtecke (gierig zusammengefasst) für Tiefe und Kollision.
	var rects := _greedy_rects(ox, oy)
	_build_depth(ch, ox, oy, prof)
	_build_collision(ch, rects, ox, oy)

func _paint_voxel(img: Image, px0: int, py0: int, vx: int, vy: int, up: bool, down: bool, left: bool, right: bool, up2: bool, is_ice: bool = false) -> void:
	var c := _vcolor(vx, vy, is_ice)
	if _dust.a > 0.0 and not is_ice:
		if not up and PixelTiles.hash01(vx, vy, 57) < 0.85:
			c = _dust
		elif up and not up2 and biome == "frost" and PixelTiles.hash01(vx, vy, 58) < 0.4:
			c = _dust.darkened(0.08)
	var j := (PixelTiles.hash01(vx, vy, 77) - 0.5) * 0.12
	c = c.lightened(j) if j > 0.0 else c.darkened(-j)
	c.a = 1.0
	var band := maxi(1, int(round(float(PX) * 0.26)))
	var line := maxi(1, PX / 8)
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

## Rechtecke [x0, x1, y0, y1] (Voxel, chunk-lokal, x1/y1 exklusiv).
func _greedy_rects(ox: int, oy: int) -> Array:
	var used := PackedByteArray()
	used.resize(CH * CH)
	used.fill(0)
	var rects: Array = []
	for y in range(CH):
		var x := 0
		while x < CH:
			if used[y * CH + x] != 0 or not _solid_vis(ox + x, oy + y):
				x += 1
				continue
			var x1 := x
			while x1 < CH and used[y * CH + x1] == 0 and _solid_vis(ox + x1, oy + y):
				x1 += 1
			var y1 := y + 1
			var grow := true
			while grow and y1 < CH:
				for xx in range(x, x1):
					if used[y1 * CH + xx] != 0 or not _solid_vis(ox + xx, oy + y1):
						grow = false
						break
				if grow:
					y1 += 1
			for yy in range(y, y1):
				for xx in range(x, x1):
					used[yy * CH + xx] = 1
			rects.append([x, x1, y, y1])
			x = x1
	return rects

## Tiefe nach hinten: Der Fels ist kein glatt extrudierter Block, sondern
## wird zum Rand hin dünner (wie ein gewachsener Felsen). Jeder Voxel hat
## eine Dicke in DEPTH_STEPS Stufen; am offenen Umriss dünn, innen bis zur
## vollen Tiefe des Levels. Zwischen Nachbarn mit unterschiedlicher Dicke
## entsteht eine Stufe (Terrasse), gezeichnet von hinten nach vorne.
const DEPTH_STEPS: int = 6
const DEPTH_REACH: int = 4     # Voxel bis zur vollen Dicke
const DEPTH_Z_LEVELS: int = 5  # Zeichenebenen für die Reihenfolge
const FRONT_RECESS: int = 3    # So weit weicht die Vorderseite am Rand höchstens zurück

func _thickness_map(ox: int, oy: int) -> Dictionary:
	var m := DEPTH_REACH + 1
	var w := CH + 2 * m
	var dist := PackedFloat32Array()
	dist.resize(w * w)
	for y in range(w):
		for x in range(w):
			var vx := ox - m + x
			var vy := oy - m + y
			var inside := at(vx, vy) != EMPTY or _is_anchor_voxel(vx, vy)
			dist[y * w + x] = 99.0 if inside else 0.0
	# Abstand zum offenen Umriss (Chamfer, zwei Durchläufe).
	for y in range(w):
		for x in range(w):
			var i := y * w + x
			var d := dist[i]
			if d == 0.0:
				continue
			if x > 0:
				d = minf(d, dist[i - 1] + 1.0)
			if y > 0:
				d = minf(d, dist[i - w] + 1.0)
				if x > 0:
					d = minf(d, dist[i - w - 1] + 1.4)
				if x < w - 1:
					d = minf(d, dist[i - w + 1] + 1.4)
			dist[i] = d
	for y in range(w - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			var d := dist[i]
			if d == 0.0:
				continue
			if x < w - 1:
				d = minf(d, dist[i + 1] + 1.0)
			if y < w - 1:
				d = minf(d, dist[i + w] + 1.0)
				if x < w - 1:
					d = minf(d, dist[i + w + 1] + 1.4)
				if x > 0:
					d = minf(d, dist[i + w - 1] + 1.4)
			dist[i] = d
	return {"dist": dist, "w": w, "m": m}

## Dicke in Stufen (1..DEPTH_STEPS) eines Voxels aus seinem Randabstand.
func _thickness(vx: int, vy: int, d: float) -> int:
	var t := 3.2 + (d - 1.0) * 1.4
	t += (RockVoxels._n(vx * 0.7 + 2000.0, vy * 0.7 - 700.0) - 0.5) * 4.5
	return clampi(int(round(t)), 1, DEPTH_STEPS)

## Vorder- (front) und Hinterkante (back) jedes Voxels in Tiefenstufen für
## den Chunk plus einen Voxel Rand. back aus _thickness; front > 0 nahe am
## offenen Umriss: Dort ist der Fels nach vorne abgewittert und beginnt erst
## etwas weiter hinten (Kollision bleibt vorne, nur die Optik weicht zurück).
## Festes Gelände nebenan gilt als 0..voll (keine Flächen dorthin).
func _depth_profile(ox: int, oy: int) -> Dictionary:
	var tm := _thickness_map(ox, oy)
	var dist: PackedFloat32Array = tm["dist"]
	var w: int = tm["w"]
	var m: int = tm["m"]
	var tw := CH + 2
	var front := PackedByteArray()
	var back := PackedByteArray()
	front.resize(tw * tw)
	back.resize(tw * tw)
	for y in range(tw):
		for x in range(tw):
			var vx := ox - 1 + x
			var vy := oy - 1 + y
			var v := at(vx, vy)
			var f := 0
			var t := 0
			if v == ROCK:
				var d := dist[(vy - oy + m) * w + (vx - ox + m)]
				t = _thickness(vx, vy, d)
				f = mini(_recess(vx, vy, d), t - 1)
			elif v == EMPTY and _is_anchor_voxel(vx, vy):
				t = DEPTH_STEPS
			front[y * tw + x] = f
			back[y * tw + x] = t
	return {"front": front, "back": back, "tw": tw}

## Wie weit die Vorderseite eines Voxels zurückweicht (0..FRONT_RECESS).
func _recess(vx: int, vy: int, d: float) -> int:
	var f := (float(FRONT_RECESS) + 0.4 - d) * 1.1
	f += (RockVoxels._n(vx * 0.9 - 1500.0, vy * 0.9 + 333.0) - 0.5) * 2.2
	return clampi(int(round(f)), 0, FRONT_RECESS)

func _build_depth(ch: Dictionary, ox: int, oy: int, prof: Dictionary = {}) -> void:
	for old in ch.get("depth", []):
		if old != null and is_instance_valid(old):
			(old as Node).queue_free()
	ch["depth"] = []
	if prof.is_empty():
		prof = _depth_profile(ox, oy)
	var front: PackedByteArray = prof["front"]
	var back: PackedByteArray = prof["back"]
	var tw: int = prof["tw"]
	# Flächen je Zeichenebene sammeln: [verts, colors, uvs].
	var layers: Array = []
	for i in range(DEPTH_Z_LEVELS):
		layers.append([PackedVector2Array(), PackedColorArray(), PackedVector2Array()])
	var fog: Color = LevelDepth.fog
	var dirs := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	for y in range(CH):
		for x in range(CH):
			var vx := ox + x
			var vy := oy + y
			if not _solid_vis(vx, vy):
				continue
			var i0 := (y + 1) * tw + x + 1
			var f: int = front[i0]
			var t: int = back[i0]
			var c := _vcolor(vx, vy, _is_ice(vx, vy))
			var x0 := float(x * V)
			var y0 := float(y * V)
			# Zurückgewichene Vorderseite: Würfelfläche weiter hinten.
			if f > 0:
				var df := float(f) / DEPTH_STEPS
				var fc := c
				# Schnee/Sand/Moos auf der obersten Reihe wie im Sprite.
				if _dust.a > 0.0 and not _is_ice(vx, vy) and not _solid_vis(vx, vy - 1) and PixelTiles.hash01(vx, vy, 57) < 0.85:
					fc = _dust
				fc = fc.darkened(0.04 * f).lerp(fog, 0.1 * df)
				fc.a = 1.0
				var li_f := DEPTH_Z_LEVELS - 1 - clampi(f, 0, DEPTH_Z_LEVELS - 1)
				_add_quad(layers[li_f], [Vector2(x0, y0), Vector2(x0 + V, y0), Vector2(x0 + V, y0 + V), Vector2(x0, y0 + V)], df, fc.darkened(0.2))
				_add_quad(layers[li_f], [Vector2(x0 + 0.8, y0 + 0.8), Vector2(x0 + V - 0.8, y0 + 0.8), Vector2(x0 + V - 0.8, y0 + V - 0.8), Vector2(x0 + 0.8, y0 + V - 0.8)], df, fc)
			for dir in dirs:
				var ni: int = (y + 1 + dir.y) * tw + x + 1 + dir.x
				var fn: int = front[ni]
				var tn: int = back[ni]
				# Freiliegende Tiefenabschnitte dieser Seite.
				var segs: Array = []
				if tn == 0:
					segs.append([f, t])
				else:
					if fn > f:
						segs.append([f, mini(t, fn)])
					if tn < t:
						segs.append([maxi(f, tn), t])
				if segs.is_empty():
					continue
				var a: Vector2
				var b: Vector2
				match dir:
					Vector2i.UP:
						a = Vector2(x0, y0); b = Vector2(x0 + V, y0)
					Vector2i.DOWN:
						a = Vector2(x0 + V, y0 + V); b = Vector2(x0, y0 + V)
					Vector2i.LEFT:
						a = Vector2(x0, y0 + V); b = Vector2(x0, y0)
					_:
						a = Vector2(x0 + V, y0); b = Vector2(x0 + V, y0 + V)
				var shade: Color
				if dir == Vector2i.UP:
					var top := _dust if (_dust.a > 0.0 and tn == 0 and not _is_ice(vx, vy)) else c.lightened(0.16)
					shade = top.darkened(0.06)
				elif dir == Vector2i.DOWN:
					shade = c.darkened(0.5)
				else:
					shade = c.darkened(0.3)
				shade.a = 1.0
				var fog_k := 0.12 if dir == Vector2i.UP else 0.3
				var ang := Vector2(dir).angle()
				for sg in segs:
					if sg[1] <= sg[0]:
						continue
					var d0 := float(sg[0]) / DEPTH_STEPS
					var d1 := float(sg[1]) / DEPTH_STEPS
					var near := shade.lerp(fog, fog_k * d0)
					var far := shade.darkened(0.0 if dir == Vector2i.UP else 0.12 * d1).lerp(fog, fog_k * d1)
					# Tiefe Flächen zuerst: Ebene nach der vorderen Kante der Fläche.
					var li := DEPTH_Z_LEVELS - 1 - clampi(sg[0], 0, DEPTH_Z_LEVELS - 1)
					var L: Array = layers[li]
					var vs: PackedVector2Array = L[0]
					var cs: PackedColorArray = L[1]
					var us: PackedVector2Array = L[2]
					for item in [[a, d0, near], [b, d0, near], [b, d1, far], [a, d0, near], [b, d1, far], [a, d1, far]]:
						vs.append(item[0])
						cs.append(item[2])
						us.append(Vector2(item[1], ang))
					L[0] = vs
					L[1] = cs
					L[2] = us
	var list: Array = []
	for i in range(DEPTH_Z_LEVELS):
		var L: Array = layers[i]
		if (L[0] as PackedVector2Array).is_empty():
			continue
		var mi := MeshInstance2D.new()
		mi.name = "Depth%d" % i
		mi.mesh = LevelDepth._make_mesh(L[0], L[1], L[2])
		mi.material = LevelDepth.shared_material()
		# Ebene 0 = tiefste Flächen, ganz hinten.
		mi.z_index = LevelDepth.Z_DEPTH + 1 + i
		mi.z_as_relative = false
		(ch["root"] as Node).add_child(mi)
		list.append(mi)
	ch["depth"] = list

## Flache Fläche parallel zur Vorderseite in der Tiefe d (ohne Kantenmuster).
func _add_quad(L: Array, pts: Array, d: float, col: Color) -> void:
	var vs: PackedVector2Array = L[0]
	var cs: PackedColorArray = L[1]
	var us: PackedVector2Array = L[2]
	for k in [0, 1, 2, 0, 2, 3]:
		vs.append(pts[k])
		cs.append(col)
		us.append(Vector2(d, 100.0))
	L[0] = vs
	L[1] = cs
	L[2] = us

func _build_collision(ch: Dictionary, rects: Array, ox: int, oy: int) -> void:
	var body := ch["body"] as StaticBody2D
	for child in body.get_children():
		child.free()
	for r in rects:
		var shape := RectangleShape2D.new()
		shape.size = Vector2(float((r[1] - r[0]) * V), float((r[3] - r[2]) * V))
		var cs := CollisionShape2D.new()
		cs.shape = shape
		cs.position = Vector2(float(r[0] + r[1]) * 0.5 * V, float(r[2] + r[3]) * 0.5 * V)
		body.add_child(cs)
	# Rampen über kleine Stufen auf Oberseiten (1-2 Voxel hoch, doppelt so
	# breit): Godot läuft sie als Boden hoch, ohne Stufen-Code.
	for y in range(CH):
		for x in range(CH):
			var vx := ox + x
			var vy := oy + y
			if not _solid_vis(vx, vy) or _solid_vis(vx, vy - 1):
				continue
			for dir in [1, -1]:
				var h := _step_height(vx + dir, vy)
				if h == 0:
					continue
				# Flache Strecke vor der Stufe (Richtung -dir).
				var flat := 0
				while flat < h * 2 and _solid_vis(vx - dir * flat, vy) and not _solid_vis(vx - dir * flat, vy - 1):
					flat += 1
				if flat < h:
					continue
				var w := mini(flat, h * 2)
				var edge_x := float((x + 1) * V) if dir == 1 else float(x * V)
				var top_y := float(y * V)
				var pts := PackedVector2Array([
					Vector2(edge_x, top_y),
					Vector2(edge_x, top_y - float(h * V)),
					Vector2(edge_x - float(dir * w * V), top_y),
				])
				var poly := ConvexPolygonShape2D.new()
				poly.points = pts
				var cs2 := CollisionShape2D.new()
				cs2.shape = poly
				body.add_child(cs2)

## Höhe einer Stufe in Spalte x über der Oberfläche in Reihe y: 1 oder 2,
## wenn dort Fels bis 1-2 Voxel höher steht und darüber Luft ist; sonst 0.
func _step_height(x: int, y: int) -> int:
	if not _solid_vis(x, y):
		return 0
	if not _solid_vis(x, y - 1):
		return 0
	if not _solid_vis(x, y - 2):
		return 1
	if not _solid_vis(x, y - 3):
		return 2
	return 0

func _spawn_debris(center: Vector2, count: int, col: Color) -> void:
	var parent := get_parent()
	if parent == null or col.a == 0.0:
		return
	for i in range(count):
		var bit := Polygon2D.new()
		var s := randf_range(2.5, 4.5)
		bit.polygon = PackedVector2Array([Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)])
		bit.color = col.darkened(randf_range(0.0, 0.3))
		bit.global_position = center + Vector2(randf_range(-8, 8), randf_range(-8, 8))
		bit.z_index = 5
		parent.add_child(bit)
		var target := bit.position + Vector2(randf_range(-45, 45), randf_range(15, 55))
		var tw := bit.create_tween()
		tw.tween_property(bit, "position", target, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(bit, "rotation", randf_range(-5, 5), 0.5)
		tw.parallel().tween_property(bit, "modulate:a", 0.0, 0.5)
		tw.tween_callback(bit.queue_free)
