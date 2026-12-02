extends RefCounted

# 收集词条结算时符合条件的单体攻击援护候选。
# 候选按调用者传入的 attacks 顺序追加。
static func collect(effect: Dictionary, attacks: Array, legal: Callable) -> Array[Dictionary]:
	var result: Array[Dictionary] = []

	var effect_id: String = effect["id"]
	var kind: String = effect["kind"]
	var source: String = effect["source"]
	var target: String = effect["target"]

	for item in attacks:
		var attack: Dictionary = item

		# 仅单体攻击可被迁移。
		if attack["kind"] != "single":
			continue

		# 原本就攻击 source 的攻击不生成候选。
		if attack["target"] == source:
			continue

		var matches: bool = false
		if kind == "cover":
			# target 为友军：保护正被攻击的友军。
			matches = attack["target"] == target
		elif kind == "taunt":
			# target 为敌人：该敌人的单体攻击被吸引到 source。
			matches = attack["attacker"] == target
		else:
			continue

		if matches and legal.call(attack["attacker"], source):
			result.append({
				"attack_id": attack["id"],
				"effect_id": effect_id,
				"kind": kind,
				"source": source,
			})

	return result


# 执行攻击时按候选原顺序再次验证，选中第一个有效援护。
static func resolve(attack: Dictionary, candidates: Array, legal: Callable, spent: Dictionary) -> Dictionary:
	var original_target: String = attack["target"]

	# area 攻击永不迁移。
	if attack["kind"] != "single":
		return {"target": original_target, "effect_id": ""}

	var attacker: String = attack["attacker"]

	for item in candidates:
		var candidate: Dictionary = item

		if candidate["attack_id"] != attack["id"]:
			continue

		var kind: String = candidate["kind"]
		var effect_id: String = candidate["effect_id"]

		if kind == "cover":
			# 已消耗的援护不再生效。
			if spent.get(effect_id, false):
				continue
		elif kind != "taunt":
			continue

		# 执行时重新检查存活、射程与视线。
		if not legal.call(attacker, candidate["source"]):
			continue

		# 只有选中 cover 才消耗共享状态；taunt 不消耗。
		if kind == "cover":
			spent[effect_id] = true

		return {"target": candidate["source"], "effect_id": effect_id}

	return {"target": original_target, "effect_id": ""}

