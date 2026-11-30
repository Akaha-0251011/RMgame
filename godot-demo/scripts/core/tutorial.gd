extends RefCounted

const Units := preload("res://scripts/core/units.gd")
const Catalog := preload("res://scripts/core/catalog.gd")
const Board := preload("res://scripts/core/board.gd")

const LESSONS := {
	"infantry": "认识步兵",
	"movement": "移动与地形",
	"combat": "攻击与规避",
	"reactor": "热量与功率",
	"economy": "金币与弹药",
	"roles": "认识哨兵",
	"heavy": "重装与发射单元装配",
	"capture": "争夺控制区",
	"final_battle": "模拟实战 · 3V3",
}
const MOVE_CHECKPOINT := "B3"
const TARGET_CELL := "C3"
const MOVE_PRACTICE_SEED := 14
const SUPPLY_CELL := "B2"
const FIELD_CELL := "B3"
const COMBAT_SEED := 42
const BLIND_FIRST_STAGE := 3
const BLIND_CASES := ["B3", "C1", "B4"]
const BLIND_SHOTS := [1, 1, 10]
const BLIND_SEED := 42
const HEAVY_BENCH := "A1"
const HEAVY_TARGET := "A4"
const REACTOR_TARGET := "F3"
const SENTRY_TARGET := "A5"
const SENTRY_PRACTICE_AMMO := 3
const CAPTURE_ZONE := "中央占领区"
const CAPTURE_ALLY_TILE := "D4"
const CAPTURE_ENEMY_TILE := "E4"
const FULL_BOARD := Rect2i(0, 0, Board.SIZE, Board.SIZE)

static func board_area(lesson: String, stage: int) -> Rect2i:
	match lesson:
		"infantry", "movement": return Rect2i(0, 1, 3, 3)
		"economy": return Rect2i(0, 0, 2, 3)
		"reactor": return Rect2i(3, 1, 3, 3)
		"roles": return Rect2i(0, 1, 3, 4)
		"heavy": return Rect2i(0, 0, 2, 4)
		"capture": return Rect2i(3, 2, 2, 3)
		"combat":
			return Rect2i(1, 0, 4, 4) if is_blind_lesson(lesson, stage) else Rect2i(3, 1, 3, 3)
		_: return FULL_BOARD

static func is_blind_lesson(lesson: String, stage: int) -> bool:
	return lesson == "combat" and stage >= BLIND_FIRST_STAGE and stage < BLIND_FIRST_STAGE + BLIND_CASES.size()

static func blind_roster(stage: int, power: int) -> Array:
	var index := stage - BLIND_FIRST_STAGE
	var shooter := Units.make("P1", "ally", "infantry", "D3", power)
	shooter["ammo"] = BLIND_SHOTS[index]
	var units := [shooter]
	if index >= 1:
		units.append(Units.make("E1", "enemy", "infantry", BLIND_CASES[index], power))
	if index == 2:
		units.append(Units.make("E2", "enemy", "heavy", BLIND_CASES[index], power))
	return units

static func roster(lesson: String, power: int) -> Array:
	match lesson:
		"capture":
			var infantry := Units.make("P1", "ally", "infantry", "D3", power)
			infantry["ammo"] = 1
			var defender := Units.make("E1", "enemy", "infantry", CAPTURE_ENEMY_TILE, power)
			defender["hp"] = 20
			return [infantry, defender]
		"roles":
			var sentry := Units.make("P2", "ally", "sentry", "A2", power)
			sentry["spec"] = "dogleg"
			sentry["ammo"] = SENTRY_PRACTICE_AMMO
			return [sentry, _target(SENTRY_TARGET, 100)]
		"final_battle":
			var squad := Units.roster(power)
			squad[3]["cell"] = Vector2i(4, 1)
			squad[4]["cell"] = Vector2i(4, 3)
			squad[5]["cell"] = Vector2i(5, 2)
			squad[5]["dmg"] = 60
			return squad
		"infantry":
			var infantry := Units.make("P1", "ally", "infantry", "B2", power)
			Units.configure_infantry(infantry, Catalog.DEFAULT_INFANTRY_CHASSIS, Catalog.DEFAULT_INFANTRY_LAUNCHER)
			return [infantry]
		"heavy":
			var unit := Units.make("P1", "ally", "heavy", "B2", power)
			unit["no_fire"] = true
			return [unit, _target(HEAVY_TARGET, 200)]
		"movement":
			var unit := Units.make("P1", "ally", "infantry", "B2", power)
			unit["spec"] = "dogleg"
			return [unit]
		"economy":
			return [
				Units.make("P1", "ally", "infantry", FIELD_CELL, power),
			]
		"reactor":
			var unit := Units.make("P1", "ally", "infantry", "D3", 25)
			Units.configure_infantry(unit, Catalog.DEFAULT_INFANTRY_CHASSIS, Catalog.DEFAULT_INFANTRY_LAUNCHER)
			unit["heat"] = unit["heat_max"] - 3
			return [unit, _target(REACTOR_TARGET, 250)]
		"combat":
			return [
				Units.make("P1", "ally", "infantry", "D3", power),
				Units.make("E1", "enemy", "infantry", "F3", power),
				Units.make("E2", "enemy", "infantry", "F4", power),
			]
		_:
			return Units.alive_of(Units.roster(power), "ally")

static func _target(cell: String, hp: int) -> Dictionary:
	var unit := Units.make("T1", "enemy", "infantry", cell, 0)
	unit["name"] = "靶车"
	unit["glyph"] = "靶"
	unit["hp"] = hp
	unit["max_hp"] = hp
	return unit
