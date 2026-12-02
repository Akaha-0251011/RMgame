extends RefCounted

const START := Vector2i(1, 1)
const GUARD_START := Vector2i(1, 2)
const EVENT := Vector2i(3, 5)

const HOSTILES := [
	{"label": "前哨巡逻兵", "hp": 40, "cell": Vector2i(4, 1), "lock": 3, "reach": 4, "gold": 4, "die": 3, "art": "infantry-dogleg", "cycle": ["shot", "patrol"], "shot": 10},
	{"label": "侧翼巡逻兵", "hp": 40, "cell": Vector2i(8, 1), "lock": 3, "reach": 4, "gold": 4, "die": 3, "art": "infantry-dogleg", "cycle": ["patrol", "shot"], "shot": 10},
	{"label": "精英守卫", "hp": 120, "cell": Vector2i(9, 5), "lock": 3, "reach": 4, "gold": 15, "die": 4, "art": "sentry", "cycle": ["guard", "shot"], "shot": 25},
	{"label": "边缘首领", "hp": 200, "cell": Vector2i(11, 2), "lock": 4, "reach": 4, "gold": 14, "die": 4, "art": "heavy", "cycle": ["rest", "area", "shot"], "shot": 30, "area": 25},
]

