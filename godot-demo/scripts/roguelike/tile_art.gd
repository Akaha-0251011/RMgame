extends RefCounted

const Layout = preload("res://scripts/roguelike/floor_layout.gd")
const ATLAS = preload("res://assets/arena/roguelike_tiles.png")
const TILE := 256
const COLUMNS := 4
const ROWS := 3
const QUAD_SLOT := 7
const TUNNEL_LR_SLOT := 8
const TUNNEL_CROSS_SLOT := 9
const MEMORY_TINT := Color("#6f8da8")


static func draw_tile(canvas: CanvasItem, dest: Rect2, kind: int, visible: bool, cell := Vector2i.ZERO) -> void:
	var slot := kind
	if kind == Layout.RAMP:
		slot = QUAD_SLOT
	elif kind == Layout.HIGH_TALL:
		slot = Layout.HIGH
	elif kind == Layout.TUNNEL_LR:
		slot = TUNNEL_LR_SLOT
	elif kind == Layout.TUNNEL_CROSS:
		slot = TUNNEL_CROSS_SLOT
	if kind == Layout.DECK and posmod(cell.x * 13 + cell.y * 23 + cell.x * cell.y * 7, 11) in [1, 4, 6]:
		slot = QUAD_SLOT
	var source := Rect2((slot % COLUMNS) * TILE, (slot >> 2) * TILE, TILE, TILE).grow(-0.5)
	canvas.draw_texture_rect_region(ATLAS, dest, source, Color.WHITE if visible else MEMORY_TINT)
	canvas.draw_rect(dest, Color("#0c1520"), false, 1)

