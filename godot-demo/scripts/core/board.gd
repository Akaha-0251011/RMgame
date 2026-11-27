extends RefCounted
# 地图与几何：坐标换算、地形表、补给/占领判定、视线。
# 纯函数、无状态；不依赖任何其它模块。

const SIZE := 8
const COLS := "ABCDEFGH"
const MAX_ROUND := 15
const CTL_MAX := 60
const DEATH_CONTROL_COST := 2

const HIGHLAND := ["C2", "C3", "C4", "C5", "F4", "F5", "F6", "F7"]
const TUNNEL := ["C1", "F8"]
const WORKBENCH := ["A1", "H8"]
const SUPPLY_ALLY := ["A1", "B1", "A2", "B2"]
const SUPPLY_ENEMY := ["G7", "H7", "G8", "H8"]
const CAPTURE_ZONES := {
	"中央占领区": ["D4", "E4", "D5", "E5"],
	"C4 高地": ["C4"],
	"F5 高地": ["F5"],
}

const NEIGHBORS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static func cell(cell_id: String) -> Vector2i:
	return Vector2i(COLS.find(cell_id.substr(0, 1)), int(cell_id.substr(1)) - 1)

static func cid(c: Vector2i) -> String:
	if not in_board(c):
		return "??"
	return COLS[c.x] + str(c.y + 1)

static func in_board(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < SIZE and c.y < SIZE

static func distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

static func opposite(c: Vector2i) -> Vector2i:
	return Vector2i.ONE * (SIZE - 1) - c

static func terrain(c: Vector2i) -> String:
	var k := cid(c)
	if k in HIGHLAND:
		return "highland"
	if k in TUNNEL:
		return "tunnel"
	if k in WORKBENCH:
		return "workbench"
	if k in SUPPLY_ALLY:
		return "supply_ally"
	if k in SUPPLY_ENEMY:
		return "supply_enemy"
	if is_capture(c):
		return "capture"
	return "plain"

static func is_capture(c: Vector2i) -> bool:
	return not capture_zone(c).is_empty()

static func capture_zone(c: Vector2i) -> String:
	var k := cid(c)
	for zone in CAPTURE_ZONES:
		if k in CAPTURE_ZONES[zone]:
			return zone
	return ""

static func on_supply(side: String, c: Vector2i) -> bool:
	var k := cid(c)
	return k in (SUPPLY_ALLY if side == "ally" else SUPPLY_ENEMY)

static func in_enemy_supply(side: String, c: Vector2i) -> bool:
	return on_supply("enemy" if side == "ally" else "ally", c)

static func neighbors(c: Vector2i) -> Array:
	var out := []
	for d in NEIGHBORS:
		var n: Vector2i = c + d
		if in_board(n):
			out.append(n)
	return out

static func tile_name(t: String) -> String:
	match t:
		"tunnel": return "隧道"
		"highland": return "高地"
		"workbench": return "工作台"
		"supply_ally", "supply_enemy": return "补给区"
		"capture": return "占领区"
		_: return "平地"

# 仅同行/同列/同对角，且中间格不是高地/隧道
static func los_clear(a: Vector2i, b: Vector2i) -> bool:
	var d := b - a
	if d.x != 0 and d.y != 0 and absi(d.x) != absi(d.y):
		return false
	var step := Vector2i(signi(d.x), signi(d.y))
	var cur := a + step
	while cur != b:
		var t := terrain(cur)
		if t == "highland" or t == "tunnel":
			return false
		cur += step
	return true
