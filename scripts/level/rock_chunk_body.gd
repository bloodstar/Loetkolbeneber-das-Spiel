extends StaticBody2D

## Kollisionskörper eines Fels-Chunks (RockGrid). Kugeln und Schläge rufen
## hit_rock mit dem Trefferpunkt auf; der Krater entsteht im ganzen Raster.

var grid: Node = null

func hit_rock(point: Vector2, damage: float, dir: Vector2 = Vector2.ZERO) -> void:
	if grid != null and is_instance_valid(grid):
		grid.hit(point, damage, dir)
