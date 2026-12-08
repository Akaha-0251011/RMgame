extends SceneTree

const Model = preload("res://scripts/floor_run.gd")
const Data = preload("res://scripts/floor_data.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_test")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func _cell(key: String) -> Vector2i:
	return Vector2i(key.unicode_at(0) - 65, int(key.substr(1)) - 1)

func _round(model, cell: String, move: String, cards: Array, target: int) -> void:
	var index: int = model.move_hand.find(move)
	_check(move.is_empty() or index >= 0, "missing move %s on round %d" % [move,model.round_number])
	_check(model.confirm_move(index, _cell(cell)), "move rejected on %d" % model.round_number)
	var taken: Array = []
	for i in cards.size():
		var first := -1
		for j in model.action_hand.size():
			if model.action_hand[j] == cards[i] and j not in taken:
				first = j
				break
		taken.append(first)
		_check(model.assign(i, first, target), "action rejected: %s on %d" % [cards[i], model.round_number])
	_check(model.execute(), "execute rejected")

func _play(burst: bool) -> void:
	var model := Model.new()
	model.start({"fixture": true, "chassis": 1, "terrain": 0, "weapon": 0})
	_check(model.dice == [4], "start has one die")
	for i in 3:
		_round(model, "C2", "", ["shot"], 0)
	_check(model.phase == "upgrade", "first kill should award upgrade")
	_check(model.take_reward("burst") and model.dice == [5,3], "second speed die")
	_round(model, "E2", "sprint", [], -1)
	_round(model, "F2", "advance", ["aim"], 1)
	_round(model, "F3", "advance", ["shot"], 1)
	_round(model, "H3", "sprint", ["ready"], -1)
	_round(model, "J3", "sprint", [], -1)
	_round(model, "J3", "", ["aim","guard"], 3)
	_round(model, "J2", "advance", ["shot"], 3)
	if burst:
		_round(model, "J2", "", ["burst","shot"], 3)
		_round(model, "J2", "", ["shot","burst"], 3)
	else:
		_round(model, "J2", "", ["burst"], 3)
		_round(model, "J2", "", ["shot"], 3)
		_round(model, "J3", "advance", ["aim"], 3)
		_round(model, "J3", "", ["shot"], 3)
	_check(model.phase == "supply", "first floor clear")
	_check(model.round_number == (12 if burst else 14), "expected round")
	_check(model.state.hp == 225 and model.state.ammo == 15 and model.state.gold == 26, "settlement ledger")
	_check(model.state.melt == burst, "melt status")
	_check(model.buy_ammo() and model.recruit(), "supply actions")
	_check(model.state.gold == 4 and model.state.ammo == 25 and model.state.recruit, "supply ledger")
	_check(not model.recruit() and not model.buy_ammo(), "recruit once and check funds")
	model.finish_supply()
	_check(model.phase == "complete", "supply complete")

func _test() -> void:
	_play(false)
	_play(true)
	var model := Model.new()
	model.start({"terrain": 0, "weapon": 1})
	model.state.cell = Vector2i(6,5)
	model.move_hand = ["sprint","cross"]
	_check(not model.reachable(0).has(Data.TUNNEL), "normal move cannot cross tunnel")
	_check(not model.reachable(1).has(Data.HIGH) and model.reachable(1).has(Data.TUNNEL), "cross matches terrain")
	var power: int = model.state.power
	_check(model.confirm_move(1, Data.TUNNEL) and model.state.power == power - 20, "cross expenses")
	print("AGENT_RESULT: ", JSON.stringify({"ok": failures == 0, "failures": failures, "routes": 2}))
	quit(0 if failures == 0 else 1)

