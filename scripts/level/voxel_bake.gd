extends RefCounted

## Werkzeug für die Level-Grafik "voxel" (Voxel-Diorama): macht aus einem
## kleinen Farbraster (ein Texel = ein Würfel) ein Bild aus kleinen Würfeln.
## Jeder Würfel bekommt eine leichte Fase (Licht von oben links), liegt seine
## Oberseite frei, eine helle Deckfläche. Dazu eine kleine Helligkeits-
## schwankung je Würfel, damit Flächen nicht wie gestempelt wirken.
##
## Alles über Image.fill_rect, also auch für große Hintergrundbilder schnell.

## Optionen für bake():
##   open_top/open_bottom/open_left/open_right: Liegt außerhalb des Rasters an
##     dieser Seite Luft (true) oder ein weiterer Block (false)?
##   jitter: Helligkeitsschwankung je Würfel (0..1).
##   edge: Stärke der Fasen (0..1).
##   seed: Zufall der Schwankung.
##   inner: Stärke der Fugen zwischen zwei benachbarten Würfeln (0 = nur
##     Außenkanten, für ferne Hintergründe).
static func bake(grid: Image, px: int, opts: Dictionary = {}) -> Image:
	var gw := grid.get_width()
	var gh := grid.get_height()
	var open_top: bool = opts.get("open_top", true)
	var open_bottom: bool = opts.get("open_bottom", true)
	var open_left: bool = opts.get("open_left", true)
	var open_right: bool = opts.get("open_right", true)
	var jitter: float = opts.get("jitter", 0.06)
	var edge: float = opts.get("edge", 1.0)
	var seed: int = opts.get("seed", 1)
	var inner: float = opts.get("inner", 1.0)
	var out := Image.create(gw * px, gh * px, false, Image.FORMAT_RGBA8)
	var band := maxi(1, int(round(float(px) * 0.26)))
	var line := maxi(1, px / 8)
	var filled := func(x: int, y: int) -> bool:
		if x < 0:
			return not open_left
		if x >= gw:
			return not open_right
		if y < 0:
			return not open_top
		if y >= gh:
			return not open_bottom
		return grid.get_pixel(x, y).a > 0.5
	for y in range(gh):
		for x in range(gw):
			var c := grid.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var j := (PixelTiles.hash01(x, y, seed) - 0.5) * 2.0 * jitter
			c = c.lightened(j) if j > 0.0 else c.darkened(-j)
			c.a = 1.0
			var x0 := x * px
			var y0 := y * px
			out.fill_rect(Rect2i(x0, y0, px, px), c)
			var up: bool = filled.call(x, y - 1)
			var down: bool = filled.call(x, y + 1)
			var right: bool = filled.call(x + 1, y)
			var left: bool = filled.call(x - 1, y)
			# Fugen zum Nachbarn: rechts und unten ein dunkler Strich.
			var ie := edge * inner
			out.fill_rect(Rect2i(x0 + px - line, y0, line, px), c.darkened(0.22 * edge if not right else 0.12 * ie))
			out.fill_rect(Rect2i(x0, y0 + px - line, px, line), c.darkened(0.32 * edge if not down else 0.16 * ie))
			# Links ein Hauch Licht.
			out.fill_rect(Rect2i(x0, y0, line, px - line), c.lightened(0.10 * edge if not left else 0.05 * ie))
			if not up:
				# Freie Oberseite: helle Deckfläche, darunter ein feiner Schatten.
				var top := c.lightened(0.24 * edge)
				out.fill_rect(Rect2i(x0, y0, px - line, band), top)
				out.fill_rect(Rect2i(x0, y0, px - line, line), top.lightened(0.18 * edge))
			else:
				out.fill_rect(Rect2i(x0 + line, y0, px - 2 * line, line), c.lightened(0.10 * ie))
			if not down:
				# Freie Unterseite: etwas dunkler (Umgebungsverdeckung).
				out.fill_rect(Rect2i(x0, y0 + px - band, px, band - line), c.darkened(0.14 * edge))
	return out

## Verkleinert ein Pixelbild um den Faktor f: Jeder f x f Block wird ein
## Würfel mit der häufigsten deckenden Farbe (leer, wenn weniger als die
## Hälfte deckt).
static func downsample(img: Image, f: int) -> Image:
	var w := int(ceil(float(img.get_width()) / float(f)))
	var h := int(ceil(float(img.get_height()) / float(f)))
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var counts := {}
			var solid := 0
			var best: Color = Color(0, 0, 0, 0)
			var best_n := 0
			for dy in range(f):
				for dx in range(f):
					var sx := x * f + dx
					var sy := y * f + dy
					if sx >= img.get_width() or sy >= img.get_height():
						continue
					var c := img.get_pixel(sx, sy)
					if c.a < 0.5:
						continue
					solid += 1
					var key := c.to_rgba32()
					var n: int = int(counts.get(key, 0)) + 1
					counts[key] = n
					if n > best_n:
						best_n = n
						best = c
			if solid * 2 >= f * f:
				out.set_pixel(x, y, best)
	return out

static func to_texture(img: Image, mipmaps: bool = true) -> ImageTexture:
	if mipmaps:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
