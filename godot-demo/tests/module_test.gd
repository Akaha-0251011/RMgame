extends RefCounted

const Vision := preload("res://scripts/core/vision.gd")
# 模块自测：每个 core 模块的纯函数单独验证，不启动对局、不依赖 UI。
# 用 --modtest 运行；任何一项失败都会打印明细并返回非零项数。

const Board := preload("res://scripts/core/board.gd")
const Units := preload("res://scripts/core/units.gd")
const Settings := preload("res://scripts/core/settings.gd")
const Combat := preload("res://scripts/core/combat.gd")
const AI := preload("res://scripts/core/ai.gd")
const Resolver := preload("res://scripts/core/resolver.gd")
const Movement := preload("res://scripts/core/movement.gd")
const Qte := preload("res://scripts/core/qte.gd")
const Economy := preload("res://scripts/core/economy.gd")
const Capture := preload("res://scripts/core/capture.gd")
const Victory := preload("res://scripts/core/victory.gd")
const RoundRules := preload("res://scripts/core/round_rules.gd")

static var passed := 0
static var failed := 0
static var failures: Array = []

static func _ok(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		failures.append("%s %s" % [name, detail])

static func run() -> Dictionary:
	passed = 0
	failed = 0
	failures = []
	var st: Dictionary = Settings.fresh()
	var roster := Units.roster(int(st["powerStart"]))
	var allies := Units.alive_of(roster, "ally")
	var enemies := Units.alive_of(roster, "enemy")
	_ok("mirrored roster counts", allies.size() == 3 and enemies.size() == 3)
	for i in mini(allies.size(), enemies.size()):
		var ally: Dictionary = allies[i]
		var enemy: Dictionary = enemies[i]
		_ok("mirrored initial position and stats", enemy["cell"] == Board.opposite(ally["cell"])
			and enemy["type"] == ally["type"] and enemy["hp"] == ally["hp"]
			and enemy["ammo"] == ally["ammo"] and enemy["power"] == ally["power"])
	var ally_heavy := Units.make("H1", "ally", "heavy", "B2", 60)
	var enemy_heavy := Units.make("H2", "enemy", "heavy", "G7", 60)
	var heavy_pair := [ally_heavy, enemy_heavy]
	var ally_balance := AI.buy(heavy_pair, "ally", 45, st)
	var enemy_balance := AI.buy(heavy_pair, "enemy", 45, st)
	_ok("mirrored heavy ammo and supply prices", ally_balance == 25 and enemy_balance == 25
		and ally_heavy["ammo"] == 4 and enemy_heavy["ammo"] == 4)
	for side in ["ally", "enemy"]:
		var cell := "A2" if side == "ally" else "H7"
		var sentry := Units.make("S", side, "sentry", cell, 60)
		_ok("sentry opens with 60 rounds and can declare at most 12", sentry["ammo"] == 60
			and Combat.declare(sentry, st, 15) == 12 and sentry["ammo"] == 48)
		sentry["ammo"] = 0
		_ok("AI cannot replenish sentry ammo", AI.buy([sentry], side, 200, st) == 200 and sentry["ammo"] == 0)
	var sentry_heat := Units.make("SH", "ally", "sentry", "B3", 60)
	var sustained_shots := []
	for round_no in range(1, 6):
		sustained_shots.append(Combat.declare(sentry_heat, st))
		RoundRules.apply([sentry_heat], {"round": round_no, "settings": st})
	_ok("sentry heat caps consecutive fire and forces a cooling round",
		sentry_heat["heat_max"] == 18 and sustained_shots == [12, 12, 10, 0, 12], str(sustained_shots))
	var tunnel_sentry := Units.make("TS", "ally", "sentry", "B1", 100)
	tunnel_sentry["spec"] = "tunnel"
	_ok("sentry obtains two rounds of boosted cooling on crossing the tunnel",
		Movement.advance([tunnel_sentry], tunnel_sentry, Board.cell("C1"), st, [])
		and Movement.advance([tunnel_sentry], tunnel_sentry, Board.cell("D1"), st, [])
		and tunnel_sentry["heat_buff"] == 2 and Combat.cooling_of(tunnel_sentry, st) == 12
		and Combat.shot_capacity(tunnel_sentry, st) == 14)
	var idle := tunnel_sentry.duplicate()
	for round_no in [1, 2]:
		RoundRules.apply([idle], {"round": round_no, "settings": st})
	_ok("two idle rounds still end sentry tunnel cooling and the shot bonus",
		idle["heat_buff"] == 0 and Combat.cooling_of(idle, st) == 8 and Combat.shot_capacity(idle, st) == 12)
	var tunnel_target := Units.make("TT", "enemy", "infantry", "E1", 60)
	tunnel_sentry["heat"] = 10
	AI.declare_side([tunnel_sentry, tunnel_target], "ally", st, "sentry")
	_ok("boosted sentry leaves one heat point to stay able to fire",
		tunnel_sentry["fired"] == 7 and tunnel_sentry["heat"] == 17 and tunnel_sentry["overheat"] == 0)
	RoundRules.apply([tunnel_sentry], {"round": 3, "settings": st})
	_ok("sentry gains shot room and has one round of tunnel cooling left",
		tunnel_sentry["heat"] == 5 and tunnel_sentry["heat_buff"] == 1 and Combat.shot_capacity(tunnel_sentry, st) == 13)
	AI.declare_side([tunnel_sentry, tunnel_target], "ally", st, "sentry")
	RoundRules.apply([tunnel_sentry], {"round": 4, "settings": st})
	_ok("sentry returns to baseline after two boosted rounds",
		tunnel_sentry["heat_buff"] == 0 and Combat.cooling_of(tunnel_sentry, st) == 8)
	var ally_goal := Board.cell("D3")
	var enemy_goal := Board.opposite(ally_goal)
	_ok("mirrored shortest-path tie-break", Movement.step_toward([enemy_heavy], enemy_heavy, [enemy_goal])
		== Board.opposite(Movement.step_toward([ally_heavy], ally_heavy, [ally_goal])))

	# board：坐标互转、地形、边界、视线
	_ok("board cell A1", Board.cell("A1") == Vector2i(0, 0), str(Board.cell("A1")))
	_ok("board cid H8", Board.cid(Vector2i(7, 7)) == "H8", Board.cid(Vector2i(7, 7)))
	for y in Board.SIZE:
		for x in Board.SIZE:
			var c := Vector2i(x, y)
			_ok("board roundtrip", Board.cell(Board.cid(c)) == c, "%s" % c)
	_ok("terrain highland C2", Board.terrain(Board.cell("C2")) == "highland")
	_ok("terrain tunnel C1", Board.terrain(Board.cell("C1")) == "tunnel")
	_ok("terrain workbench H8", Board.terrain(Board.cell("H8")) == "workbench")
	_ok("terrain supply B1", Board.terrain(Board.cell("B1")) == "supply_ally")
	_ok("terrain workbench wins over supply", Board.terrain(Board.cell("A1")) == "workbench")
	_ok("terrain supply G7", Board.terrain(Board.cell("G7")) == "supply_enemy")
	_ok("terrain capture D4", Board.terrain(Board.cell("D4")) == "capture")
	_ok("terrain plain D3", Board.terrain(Board.cell("D3")) == "plain")
	_ok("bounds", Board.in_board(Vector2i(-1, 0)) == false and Board.in_board(Vector2i(8, 0)) == false and Board.in_board(Vector2i(7, 7)))
	_ok("los clear column B", Board.los_clear(Board.cell("B3"), Board.cell("B6")))
	_ok("los blocked by tunnel C1", Board.los_clear(Board.cell("A1"), Board.cell("H1")) == false)
	_ok("los diagonal blocked by C5", Board.los_clear(Board.cell("B4"), Board.cell("D6")) == false)
	var scout := Units.make("V1", "ally", "infantry", "D1", 60)
	var sentry_scout := Units.make("V2", "ally", "sentry", "D1", 60)
	var heavy_scout := Units.make("V3", "ally", "heavy", "D1", 60)
	_ok("both light units have range four", Vision.in_range(scout, Board.cell("D5")) and Vision.in_range(sentry_scout, Board.cell("D5")) and not Vision.in_range(scout, Board.cell("D6")) and not Vision.in_range(sentry_scout, Board.cell("D6")))
	_ok("heavy range and sight extend to six along a clear lane", Vision.visible_cells([heavy_scout], "ally").has(Board.cell("D7")) and not Vision.in_range(heavy_scout, Board.cell("D8")))
	var ally_spots := Units.make("V4", "ally", "infantry", "B4", 60)
	_ok("highland blocks sight past C4", not Vision.visible_cells([ally_spots], "ally").has(Board.cell("D4")) and Vision.visible_cells([ally_spots], "ally").has(Board.cell("C4")))
	_ok("a teammate can reveal the blocked cell", Vision.visible_cells([ally_spots, scout], "ally").has(Board.cell("D4")))
	var tunnel_scout := Units.make("VT", "ally", "infantry", "B1", 100)
	tunnel_scout["spec"] = "tunnel"
	var tunnel_moves := []
	_ok("entering tunnel records eastward facing", Movement.advance([tunnel_scout], tunnel_scout, Board.cell("C1"), st, tunnel_moves) and Units.facing(tunnel_scout) == Vector2i.RIGHT)
	var tunnel_sight := Vision.visible_cells([tunnel_scout], "ally")
	_ok("tunnel sight is forward only", tunnel_sight.has(Board.cell("G1")) and tunnel_sight.has(Board.cell("C1"))
		and not tunnel_sight.has(Board.cell("B1")) and not tunnel_sight.has(Board.cell("D2")) and not tunnel_sight.has(Board.cell("C2")))
	_ok("tunnel preserves range limit along facing", Vision.in_range(tunnel_scout, Board.cell("G1")) and not Vision.in_range(tunnel_scout, Board.cell("H1"))
		and not Vision.in_range(tunnel_scout, Board.cell("C1")))
	var off_axis := Units.make("VX", "enemy", "infantry", "C2", 60)
	var on_axis := Units.make("VY", "enemy", "infantry", "E1", 60)
	_ok("shared sight cannot bypass tunnel shooting arc", Vision.visible_cells([tunnel_scout, scout], "ally").has(off_axis["cell"])
		and Resolver.pick_target([tunnel_scout, scout, off_axis, on_axis], tunnel_scout) == 3)
	var sight_target := Units.make("V5", "enemy", "infantry", "D2", 60)
	var near_chance := Combat.effective_hit(scout, sight_target, st)
	sight_target["cell"] = Board.cell("D4")
	_ok("distance three applies two decay steps", is_equal_approx(Combat.effective_hit(scout, sight_target, st), near_chance * 0.64))
	_ok("automatic fire uses ally shared vision and shooter range", Resolver.pick_target([ally_spots, scout, sight_target], ally_spots) == 2 and Resolver.pick_target([ally_spots, sight_target], ally_spots) == -1)

	# combat：命中/伤害/发弹上限
	var infantry := Units.make("T1", "ally", "infantry", "D3", 60)
	var target := Units.make("T2", "enemy", "sentry", "E3", 60)
	_ok("dodge 0.2 + power 60*0.0015", absf(Combat.dodge_of(target, st) - 0.29) < 0.0001, str(Combat.dodge_of(target, st)))
	_ok("hit chance 0.568", absf(Combat.hit_chance(infantry, target, st) - 0.568) < 0.0001, str(Combat.hit_chance(infantry, target, st)))
	for terrain_cell in ["C4", "C1"]:
		target["cell"] = Board.cell(terrain_cell)
		_ok("no terrain dodge at " + terrain_cell, is_equal_approx(Combat.dodge_of(target, st), 0.29))
	target["cell"] = Board.cell("E3")
	target["def_buff"] = 1
	_ok("def buff 20->17", Combat.pellet_damage(infantry, target, st) == 17)
	var heavy_attacker := Units.make("TH", "ally", "heavy", "D3", 60)
	_ok("def buff 200->170", Combat.pellet_damage(heavy_attacker, target, st) == 170)
	target["def_buff"] = 0
	infantry["heat"] = 5
	infantry["ammo"] = 100
	_ok("shot capacity 10", Combat.shot_capacity(infantry, st) == 10, str(Combat.shot_capacity(infantry, st)))
	infantry["heat"] = 28
	_ok("shot capacity heat room 2", Combat.shot_capacity(infantry, st) == 2, str(Combat.shot_capacity(infantry, st)))
	infantry["overheat"] = 2
	_ok("shot capacity overheated 0", Combat.shot_capacity(infantry, st) == 0)

	# movement：预算、通行、可达与地形跨越
	var mobile_infantry := Units.make("MB", "ally", "infantry", "B1", 92)
	var stable_infantry := Units.make("DG", "enemy", "infantry", "D3", 60)
	mobile_infantry["spec"] = "balance"
	stable_infantry["spec"] = "dogleg"
	var mobile_budgets := []
	var stable_budgets := []
	for power in [39, 40, 59, 60, 74, 75, 90, 91, 92, 100]:
		mobile_infantry["power"] = power
		stable_infantry["power"] = power
		mobile_budgets.append(Movement.move_budget(mobile_infantry, st))
		stable_budgets.append(Movement.move_budget(stable_infantry, st))
	_ok("balance reaches four steps at 92 and dogleg retains standard thresholds",
		mobile_budgets == [1, 2, 2, 2, 2, 3, 3, 3, 4, 4]
		and stable_budgets == [1, 1, 1, 2, 2, 2, 2, 3, 3, 3])
	_ok("balance can plan four steps",
		Movement.reachable([mobile_infantry], mobile_infantry, st).get(Board.cell("B5")) == 4)
	_ok("both infantry profiles enter highland, including actual movement",
		Movement.advance([stable_infantry], stable_infantry, Board.cell("C3"), st, [])
		and Movement.advance([mobile_infantry], mobile_infantry, Board.cell("B2"), st, [])
		and Movement.advance([mobile_infantry], mobile_infantry, Board.cell("C2"), st, [])
		and stable_infantry["def_buff"] > 0 and mobile_infantry["def_buff"] > 0)
	mobile_infantry["power"] = 60
	stable_infantry["power"] = 60
	_ok("dogleg is more accurate with equal base dodge",
		is_equal_approx(Combat.dodge_of(mobile_infantry, st), 0.29)
		and is_equal_approx(Combat.dodge_of(stable_infantry, st), 0.29)
		and is_equal_approx(Combat.hit_chance(mobile_infantry, stable_infantry, st), 0.5254)
		and is_equal_approx(Combat.hit_chance(stable_infantry, mobile_infantry, st), 0.6106))
	mobile_infantry["evading"] = true
	stable_infantry["evading"] = true
	mobile_infantry["power"] = 30
	stable_infantry["power"] = 30
	_ok("balance spends the same power for a smaller evade bonus",
		is_equal_approx(Combat.dodge_of(mobile_infantry, st), 0.465)
		and is_equal_approx(Combat.dodge_of(stable_infantry, st), 0.545))
	var inf_t := Units.make("T3", "ally", "infantry", "D3", 60)
	var inf_d := Units.make("T4", "ally", "infantry", "D3", 60)
	var hv := Units.make("T5", "ally", "heavy", "H7", 60)
	inf_t["spec"] = "tunnel"
	inf_d["spec"] = "dogleg"
	_ok("budget p60 -> 2", Movement.move_budget(inf_t, st) == 2, str(Movement.move_budget(inf_t, st)))
	inf_t["power"] = 91
	_ok("budget p91 -> 3", Movement.move_budget(inf_t, st) == 3)
	inf_t["power"] = 59
	_ok("budget p59 -> 1", Movement.move_budget(inf_t, st) == 1)
	hv["power"] = 51
	_ok("budget heavy 51 -> 2", Movement.move_budget(hv, st) == 2)
	hv["power"] = 50
	_ok("budget heavy 50 -> 1", Movement.move_budget(hv, st) == 1)
	_ok("enter tunnel with tunnel spec", Movement.can_enter(inf_t, "tunnel"))
	_ok("enter highland with tunnel spec false", Movement.can_enter(inf_t, "highland") == false)
	_ok("enter highland with dogleg spec", Movement.can_enter(inf_d, "highland"))
	_ok("enter tunnel with dogleg spec false", Movement.can_enter(inf_d, "tunnel") == false)
	_ok("heavy cannot enter highland", Movement.can_enter(hv, "highland") == false)
	_ok("all types can enter own workbench", Movement.can_stand([], inf_t, Board.cell("A1"))
		and Movement.can_stand([], sentry_scout, Board.cell("A1")) and Movement.can_stand([], hv, Board.cell("A1")))
	inf_t["spec"] = "tunnel"
	var units := [inf_t]
	var reach := Movement.reachable(units, inf_t, st)
	_ok("reachable excludes start", not reach.has(inf_t["cell"]))
	_ok("reachable radius <= budget", reach.values().max() <= Movement.budget_left(inf_t, st), str(reach.values()))
	_ok("no roll for plain steps", not Movement.needs_crossing(Board.cell("D3"), Board.cell("D2")))
	_ok("roll on entering highland or tunnel", Movement.needs_crossing(Board.cell("D3"), Board.cell("C3")) and Movement.needs_crossing(Board.cell("D1"), Board.cell("C1")))
	_ok("no repeat roll between highland tiles", not Movement.needs_crossing(Board.cell("C3"), Board.cell("C4")))
	_ok("crossing chance scales to certainty", is_equal_approx(Movement.crossing_rate(60), 0.76) and is_equal_approx(Movement.crossing_rate(90), 0.94) and Movement.crossing_rate(100) == 1.0)
	var crossing := Units.make("M1", "ally", "infantry", "D1", 95)
	crossing["spec"] = "dogleg"
	var move_rng := RandomNumberGenerator.new()
	move_rng.seed = 14
	var route_lines := []
	_ok("normal steps succeed before crossing", Movement.advance([crossing], crossing, Board.cell("D2"), st, route_lines, move_rng) and Movement.advance([crossing], crossing, Board.cell("D3"), st, route_lines, move_rng))
	_ok("failed third step leaves the unit at its last valid tile", not Movement.advance([crossing], crossing, Board.cell("C3"), st, route_lines, move_rng) and crossing["cell"] == Board.cell("D3") and crossing["moves_used"] == 3 and crossing["def_buff"] == 0)
	crossing["power"] = 100
	crossing["moves_used"] = 0
	move_rng.seed = 14
	_ok("full power succeeds with the same roll", Movement.advance([crossing], crossing, Board.cell("C3"), st, route_lines, move_rng) and crossing["cell"] == Board.cell("C3") and crossing["def_buff"] == 2)
	var mover := Units.make("M2", "ally", "infantry", "D3", 60)
	var fallen := Units.make("M3", "enemy", "infantry", "E3", 60)
	fallen["alive"] = false
	var fallen_roster := [mover, fallen]
	_ok("a fallen robot blocks movement but cannot be selected", not Movement.can_stand(fallen_roster, mover, fallen["cell"]) and Units.index_at(fallen_roster, fallen["cell"]) == -1)
	_ok("reachable paths cannot use a fallen robot as a shortcut", not Movement.reachable(fallen_roster, mover, st).has(Board.cell("F3")))
	_ok("advancing onto a fallen robot stops at the previous cell", not Movement.advance(fallen_roster, mover, fallen["cell"], st, route_lines) and mover["cell"] == Board.cell("D3"))
	var detour := Movement.step_toward(fallen_roster, mover, [Board.cell("G3")])
	_ok("AI takes a legal detour around a fallen robot", detour != mover["cell"] and detour != fallen["cell"] and Movement.can_stand(fallen_roster, mover, detour))
	_ok("a fallen robot can revive in its own reserved cell", Movement.can_stand(fallen_roster, fallen, fallen["cell"]))

	# 重装装配的游标判定
	var calibration := Qte.begin({}, false)
	_ok("assembly waits for input", Qte.advance(calibration, 3.0, false).is_empty() and calibration["elapsed"] == 0.0)
	calibration["started"] = true
	var starting_progress: float = calibration["progress"]
	Qte.advance(calibration, 0.10, true)
	_ok("tracking for one tap raises assembly progress without completing", calibration["progress"] > starting_progress and calibration["progress"] < 1.0)
	_ok("constant hold cannot finish practice calibration", Qte.advance(calibration, Qte.ATTEMPT_TIME, true) == "failed")
	var rookie := Qte.begin({}, true, false, "rookie")
	var standard := Qte.begin({}, true, false, "standard")
	var veteran := Qte.begin({}, true, false, "veteran")
	_ok("assembly band shrinks with difficulty", rookie["width"] > standard["width"] and standard["width"] > veteran["width"])
	_ok("assembly signal speeds up with difficulty", rookie["speed"] < standard["speed"] and standard["speed"] < veteran["speed"])
	_ok("assembly misses cost more progress at higher difficulty", rookie["loss"] < standard["loss"] and standard["loss"] < veteran["loss"])
	var demonstration := Qte.begin({}, false, true)
	_ok("assembly demo fills the progress meter", Qte.advance(demonstration, 3.0, false) == "success")

	# economy：仅允许在己方补给区兑换
	var at_supply := Units.make("B1", "ally", "infantry", "A1", 60)
	var outside := Units.make("B2", "ally", "infantry", "D4", 60)
	var enemy_supply := Units.make("B3", "ally", "infantry", "G7", 60)
	_ok("supply ammo prices", Economy.base_price("small", st) == 10 and Economy.base_price("big", st) == 10)
	_ok("purchase requires own supply", Economy.can_buy_ammo(at_supply) and not Economy.can_buy_ammo(outside) and not Economy.can_buy_ammo(enemy_supply))
	_ok("enemy supply is blocked", not Movement.can_stand([outside], outside, Board.cell("G7")))
	_ok("pack small 10", Economy.pack_size("small") == 10 and Economy.pack_size("big") == 1)

	# capture：按整区计算进度，争夺冻结，易手必须先清空对方进度
	var zones := Capture.initial_zones()
	var cap_unit := Units.make("T6", "ally", "infantry", "D4", 60)
	var cap_ally := Units.make("T9", "ally", "infantry", "E4", 60)
	var cap_enemy := Units.make("T10", "enemy", "infantry", "E5", 60)
	var center: Dictionary = zones["中央占领区"]
	var progress: Dictionary = center["progress"]
	cap_enemy["invincible"] = 1
	var first := Capture.resolve(zones, [cap_unit, cap_ally, cap_enemy])
	_ok("multiple allies advance center once and invincibility does not contest", progress["ally"] == 1 and first["held"]["ally"] == 0)
	var captured := Capture.resolve(zones, [cap_unit])
	_ok("center scores once when fully captured", captured["changes"].size() == 1 and captured["held"]["ally"] == 1 and progress["ally"] == 2)
	cap_enemy["invincible"] = 0
	cap_enemy["weak"] = true
	var weak_zones := Capture.initial_zones()
	Capture.resolve(weak_zones, [cap_unit, cap_enemy])
	_ok("weak unit cannot contest after protection expires", weak_zones["中央占领区"]["progress"]["ally"] == 1)
	cap_enemy["weak"] = false
	var contested := Capture.resolve(zones, [cap_unit, cap_enemy])
	_ok("contested center freezes progress and scores prior owner", contested["changes"].is_empty() and contested["held"]["ally"] == 1 and progress["ally"] == 2)
	_ok("first enemy tick clears a step without gaining progress", Capture.resolve(zones, [cap_enemy])["held"]["ally"] == 1 and progress["ally"] == 1 and progress["enemy"] == 0)
	_ok("clearing a controlled zone hands it over immediately", Capture.resolve(zones, [cap_enemy])["held"]["enemy"] == 1 and center["owner"] == "enemy" and progress["enemy"] == 2)
	var neutral_zones := Capture.initial_zones()
	Capture.resolve(neutral_zones, [cap_enemy])
	_ok("neutral partial progress persists when vacant", Capture.resolve(neutral_zones, [])["held"]["enemy"] == 0 and neutral_zones["中央占领区"]["progress"]["enemy"] == 1)
	_ok("clearing unfinished progress does not transfer control", Capture.resolve(neutral_zones, [cap_unit])["held"]["ally"] == 0 and neutral_zones["中央占领区"]["owner"] == "none")
	_ok("first vacant tick decays but still scores", Capture.resolve(zones, [])["held"]["enemy"] == 1 and progress["enemy"] == 1)
	cap_unit["alive"] = false
	_ok("second vacant tick clears ownership and dead units do not contest", Capture.resolve(zones, [cap_unit])["held"]["enemy"] == 0 and center["owner"] == "none")

	# resolver：逐发交替、阵亡停火、实际伤害和控制度归零
	var shooter := Units.make("R1", "ally", "infantry", "D3", 0)
	var defender := Units.make("R2", "enemy", "infantry", "E3", 0)
	shooter["hp"] = 21
	defender["hp"] = 21
	shooter["fired"] = 3
	defender["fired"] = 2
	var reserve := Units.make("R3", "ally", "infantry", "G3", 0)
	var other_target := Units.make("R4", "enemy", "infantry", "H3", 0)
	reserve["fired"] = 1
	var resolve_st := Settings.fresh()
	resolve_st.merge({"baseHit": 100.0, "baseDodge": 0.0}, true)
	var fight := {
		"units": [shooter, defender, reserve, other_target], "settings": resolve_st, "round_no": 4,
		"ctl": {"ally": 10, "enemy": 1}, "damage": {"ally": 0, "enemy": 0}, "tracers": [],
	}
	seed(42)
	Resolver.resolve(fight)
	_ok("pellets alternate before defender dies", shooter["hp"] == 1 and not defender["alive"] and defender["died_round"] == 4 and defender["deaths"] == 1)
	_ok("damage is capped at remaining HP", fight["damage"] == {"ally": 21, "enemy": 20})
	_ok("death subtracts from victim control", fight["ctl"] == {"ally": 10, "enemy": 0})
	_ok("control zero stops remaining plans", other_target["hp"] == other_target["max_hp"] and fight["tracers"].size() == 3)
	var shot_sides: Array = fight["tracers"].map(func(trace: Dictionary) -> String: return trace["side"])
	_ok("each fired pellet is recorded in resolution order", shot_sides == ["ally", "enemy", "ally"])
	_ok("resolve clears fired counts", shooter["fired"] == 0 and defender["fired"] == 0)

	# victory：归零与计分
	_ok("victory ally zero despite higher damage", Victory.check(0, 10, 100, 0)["winner"] == "enemy")
	_ok("victory enemy zero despite higher damage", Victory.check(10, 0, 0, 100)["winner"] == "ally")
	_ok("victory none", Victory.check(10, 10, 10, 100)["over"] == false)
	_ok("same-tick control zero with equal damage draws", Victory.check(0, 0, 100, 100)["winner"] == "draw")
	_ok("same-tick control zero with higher ally damage", Victory.check(0, 0, 101, 100)["winner"] == "ally")
	_ok("same-tick control zero with higher enemy damage", Victory.check(0, 0, 100, 101)["winner"] == "enemy")
	_ok("control before damage and health", Victory.by_score(20, 17, 0, 100, 10, 100)["winner"] == "ally")
	_ok("damage before health", Victory.by_score(20, 20, 10, 20, 100, 10)["winner"] == "enemy")
	_ok("health breaks tied damage", Victory.by_score(20, 20, 100, 100, 11, 10)["winner"] == "ally")
	_ok("score draw", Victory.by_score(20, 20, 100, 100, 10, 10)["winner"] == "draw")

	# round_rules：复活、增益衰减、补给回血
	for deaths in [1, 2, 3]:
		var dead := Units.make("T7", "ally", "infantry", "D3", 60)
		dead["alive"] = false
		dead["hp"] = 0
		dead["ammo"] = 7
		dead["died_round"] = 1
		dead["deaths"] = deaths
		RoundRules.apply([dead], {"round": deaths, "settings": st})
		_ok("still dead before wait expires (%d deaths)" % deaths, not dead["alive"])
		RoundRules.apply([dead], {"round": deaths + 1, "settings": st})
		_ok("revive with original ammo and 20%% HP (%d deaths)" % deaths, dead["alive"] and dead["hp"] == 60 and dead["invincible"] == 2 and dead["weak"] and dead["ammo"] == 7)
	var respawning := Units.make("T11", "ally", "infantry", "D3", 60)
	var blocker := Units.make("T12", "enemy", "infantry", "D3", 60)
	respawning["alive"] = false
	respawning["died_round"] = 1
	respawning["deaths"] = 1
	RoundRules.apply([respawning, blocker], {"round": 2, "settings": st})
	_ok("revival uses legal adjacent tile when death cell is occupied", respawning["alive"] and respawning["cell"] == Board.cell("D2") and blocker["cell"] == Board.cell("D3"))
	var returning_sentry := Units.make("S1", "ally", "sentry", "A3", 60)
	returning_sentry["ammo"] = 7
	returning_sentry["weak"] = true
	_ok("weak unit with no invincibility cannot fire", Combat.shot_capacity(returning_sentry, st) == 0)
	AI.move_side([returning_sentry], "ally", st)
	_ok("revived sentry returns to supply", Board.on_supply("ally", returning_sentry["cell"]))
	RoundRules.apply([returning_sentry], {"round": 4, "settings": st})
	_ok("supply clears weakness after invincibility expires without refilling", not returning_sentry["weak"] and returning_sentry["ammo"] == 7 and Combat.shot_capacity(returning_sentry, st) > 0)
	var buffed := Units.make("T8", "ally", "infantry", "B3", 60)
	buffed["def_buff"] = 2
	Movement.apply_terrain(buffed, "tunnel")
	buffed["heat"] = 30
	buffed["ammo"] = 30
	var unbuffed := Units.make("T8B", "ally", "infantry", "B3", 60)
	unbuffed["heat"] = 30
	unbuffed["ammo"] = 30
	_ok("cooling buff does not expand capacity immediately", Combat.shot_capacity(buffed, st) == 0)
	RoundRules.apply([buffed, unbuffed], {"round": 1, "settings": st})
	_ok("retained heat constrains next volley", unbuffed["heat"] == 25 and Combat.shot_capacity(unbuffed, st) == 5)
	_ok("tunnel opens three more shots next round", buffed["heat"] == 22 and Combat.shot_capacity(buffed, st) == 8)
	RoundRules.apply([buffed], {"round": 2, "settings": st})
	_ok("second buffed cooling before expiry", buffed["heat"] == 14 and buffed["def_buff"] == 0 and buffed["heat_buff"] == 0)
	RoundRules.apply([buffed], {"round": 3, "settings": st})
	_ok("cooling returns to baseline after expiry", buffed["heat"] == 9)
	var hurt := Units.make("T9", "ally", "infantry", "A2", 60)
	hurt["hp"] = 100
	RoundRules.apply([hurt], {"round": 2, "settings": st})
	_ok("supply heal 50%", hurt["hp"] == 250, str(hurt["hp"]))
	_ok("base power recovery per round", hurt["power"] == 69)
	hurt["power"] = 100
	RoundRules.apply([hurt], {"round": 2, "settings": st})
	_ok("power cap 100", hurt["power"] == 100)

	return {"passed": passed, "failed": failed, "failures": failures}
