extends RefCounted
# 可调参数的唯一来源。改平衡只动这里，规则模块只读不写。
# 用法：var st := Settings.fresh()

const DEFAULTS := {
	"baseHit": 80.0,       # 双方基础命中 %
	"baseDodge": 0.20,     # 双方基础闪避
	"goldStart": 50,
	"goldRate": 40,
	"smallPrice": 10,      # 小弹丸单价（1 包 10 发）
	"bigPrice": 10,        # 大弹丸单价（1 发）
	"reviveWait": 1,       # 首次阵亡后第 N 个回合结束复活
	"reviveWaitStep": 1,   # 每多阵亡一次追加的等待回合
	"defBuffMul": 0.85,    # 高地防御增益：受伤 ×0.85
	"heatBuffMul": 1.5,    # 隧道回合末冷却倍率
	"powerStart": 60,      # 原型调试值（文档从低功率起步）
	"powerRegen": 9,        # 哨兵与重装每轮恢复，步兵使用底盘数值
	"evadeCost": 30,       # 规避消耗功率
	"evadeDodge": 0.30,    # 规避附加闪避
	"powerDodge": 0.0015,  # 每点功率附加闪避
	"supplyHeal": 0.5,     # 补给区每回合回复最大血量的比例
}

static func fresh() -> Dictionary:
	return DEFAULTS.duplicate(true)
