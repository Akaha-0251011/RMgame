extends RefCounted
# 重装装配的游标是否命中判定区。

# pos ∈ [0,1]，判定区以 0.5 为中心
static func hit(pos: float, width_pct: float) -> bool:
	var diff: float = absf(pos - 0.5) * 100.0
	return diff <= width_pct / 2.0
