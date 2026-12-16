extends RefCounted

# Hilfen für die Partikel-Vorlagen (fx_presets_*.gd). Keine Abhängigkeiten,
# damit Vorlagen und fx_particles.gd sich nicht gegenseitig laden.

static var _cube_tex: Texture2D = null

## Kleiner Voxel-Würfel (8x8): helle Oberseite, mittlere Front, dunkle
## rechte Seite. Weiß/Grau, damit color/color_ramp ihn einfärben.
static func cube_texture() -> Texture2D:
	if _cube_tex != null:
		return _cube_tex
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			var v := 0.82
			if y < 2:
				v = 1.0
			elif x >= 6:
				v = 0.6
			if y == 7:
				v = minf(v, 0.55)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	_cube_tex = ImageTexture.create_from_image(img)
	return _cube_tex

## Farbverlauf von a nach b (Alpha mit eingerechnet).
static func ramp(a: Color, b: Color, mid: Variant = null, mid_at: float = 0.5) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	if mid is Color:
		g.add_point(mid_at, mid)
	return g

## Kurve für scale_amount_curve: Größe über die Lebenszeit.
static func curve(points: Array) -> Curve:
	var c := Curve.new()
	var mx := 1.0
	for pt in points:
		mx = maxf(mx, float(pt.y))
	c.max_value = mx
	for pt in points:
		c.add_point(pt)
	return c
