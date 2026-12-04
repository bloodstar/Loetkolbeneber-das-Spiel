extends RefCounted

# Fadenkreuz-Mauszeiger für die laufende Runde (Jochen 2026-12-04: der
# Windows-Pfeil ging auf bunten Leveln unter). Das Bild wird zur Laufzeit
# gezeichnet: Ring, vier Striche nach außen und ein Punkt in der Mitte, alles mit dunklem
# Umriss, damit es auf hellem und dunklem Hintergrund sichtbar bleibt.
# GameSettings setzt es als Hardware-Zeiger (Input.set_custom_mouse_cursor),
# der reagiert so direkt wie der normale Pfeil. Kein class_name, damit der
# Klassen-Cache des Editors nicht nachgetragen werden muss.

const OUTLINE_COLOR := Color(0.04, 0.04, 0.06, 0.95)

# Zeichnet ein quadratisches Fadenkreuz mit size_px Kantenlänge.
static func make_image(size_px: int, color: Color) -> Image:
	var s := clampi(size_px, 16, 128)
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var half := float(s) * 0.5
	# Strichstärke und Umriss wachsen mit der Größe mit.
	var thick := maxf(2.0, float(s) / 14.0)
	var outline := maxf(1.5, float(s) / 22.0)
	var outer := half - outline - 0.5
	var ring_r := outer * 0.55
	var arm_in := ring_r
	var dot_r := thick * 0.6
	for y in range(s):
		for x in range(s):
			var p := Vector2(float(x) + 0.5 - half, float(y) + 0.5 - half)
			var d := _shape_distance(p, ring_r, arm_in, outer, thick, dot_r)
			var fill_a := clampf(0.5 - d, 0.0, 1.0)
			var line_a := clampf(0.5 - (d - outline), 0.0, 1.0)
			if line_a <= 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var c := OUTLINE_COLOR.lerp(color, fill_a)
			c.a = maxf(fill_a * color.a, line_a * OUTLINE_COLOR.a)
			img.set_pixel(x, y, c)
	return img

# Kleinster vorzeichenbehafteter Abstand zu Ring, Strichen und Punkt
# (negativ = innerhalb der Linie).
static func _shape_distance(p: Vector2, ring_r: float, arm_in: float, arm_out: float,
		thick: float, dot_r: float) -> float:
	var ring := absf(p.length() - ring_r) - thick * 0.5
	var ax := absf(p.x)
	var ay := absf(p.y)
	# Waagerechte und senkrechte Striche als Kapseln von arm_in bis arm_out.
	var horiz := Vector2(ax - clampf(ax, arm_in, arm_out), ay).length() - thick * 0.5
	var vert := Vector2(ax, ay - clampf(ay, arm_in, arm_out)).length() - thick * 0.5
	var dot := p.length() - dot_r
	return minf(minf(ring, dot), minf(horiz, vert))
