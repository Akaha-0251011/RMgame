extends RefCounted

const ATLAS = preload("res://assets/arena/roguelike_tiles.png")
const TILE := 128

static func draw_tile(canvas: CanvasItem, dest: Rect2, kind: int, visible: bool) -> void:
	var source := Rect2((kind % 4) * TILE, (kind >> 2) * TILE, TILE, TILE).grow(-0.5)
	canvas.draw_texture_rect_region(ATLAS, dest, source, Color.WHITE if visible else Color("#65748c"))
	canvas.draw_rect(dest, Color("#0c1520"), false, 1)

