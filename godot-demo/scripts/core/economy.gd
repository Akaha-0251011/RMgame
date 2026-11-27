extends RefCounted
# 经济：补给资格、弹丸价格、补给包大小。
# 只看单位所在格与 settings，不改金币（金币由流程层扣）。

const Board := preload("res://scripts/core/board.gd")

static func can_buy_ammo(unit: Dictionary) -> bool:
	return not unit.is_empty() and unit["alive"] and unit["type"] != "sentry" and Board.on_supply(unit["side"], unit["cell"])

static func ammo_kind(unit: Dictionary) -> String:
	return "big" if unit.get("type") == "heavy" else "small"

static func pack_size(kind: String) -> int:
	return 10 if kind == "small" else 1

static func base_price(kind: String, st: Dictionary) -> int:
	return int(st["smallPrice"] if kind == "small" else st["bigPrice"])

