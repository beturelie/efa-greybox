--!strict
-- 所有可调数值和开关都在这里。调参面板改的就是这张表（只在本机生效）。
-- 调好后在面板里点「输出参数」，把输出窗口里的表贴回这里，就成了新的默认值。

local Config = {}

-- 跳跃和移动。单位：stud、秒。
Config.Jump = {
	Height = 7, -- 按满跳的高度
	TimeToApex = 0.36, -- 起跳到最高点的时间（越小越「弹」）
	FallMult = 1, -- 下落时重力倍数
	JumpCut = 0.5, -- 松手时上升速度乘这个数（矮跳）
	ApexThreshold = 5, -- 上升/下落速度小于这个值算「在顶点附近」
	ApexGravityMult = 0.5, -- 顶点附近按住跳时的重力倍数
	Coyote = 0.12, -- 走出边缘后还能起跳的时间
	JumpBuffer = 0.12, -- 落地前多久按跳也算数
	MaxFall = 150, -- 最大下落速度
	WalkSpeed = 18,
	SprintSpeed = 30,
	LedgeAssist = 1.0, -- 差多少高度会被顶上平台
	BounceHeight = 22, -- 弹跳垫弹起的高度
	LandDip = 0.5, -- 落地镜头下沉幅度
	StaminaMax = 5, -- 体力：满体力能连续冲刺几秒
	StaminaRegen = 1, -- 每秒恢复多少（秒数单位）
	StaminaRegenDelay = 0.5, -- 停止冲刺后多久开始恢复
	StaminaMinToSprint = 1, -- 体力耗尽后要恢复到多少才能再冲刺
	FallSafeHeight = 16, -- 摔落多高以内不掉血
	FallDamagePerStud = 1, -- 超出部分每 stud 掉多少血
	MaxHealth = 200, -- 血量上限
	ThirdPersonDistance = 14, -- 第三人称起始距离（之后滚轮自由调，拉到最近自动变第一人称）
}

-- 每个系统的开关
Config.Toggles = {
	Coyote = true,
	JumpBuffer = true,
	VariableJump = false, -- 低龄玩家不好理解，默认关
	ApexHang = true,
	LedgeAssist = true,
	Sprint = true,
	DropShadow = true,
	LandDip = true,
	ShowCollision = false,
	JumpStats = true,
	FallDamage = true,
	Stamina = true,
	ThirdPerson = true, -- 第三人称（V 键切换）；Lydia 选了第三人称
}

-- 面板显示用：名字、最小值、最大值、步长
Config.JumpUI = {
	{ key = "Height", label = "跳跃高度", min = 3, max = 20, step = 0.5 },
	{ key = "TimeToApex", label = "到顶时间（秒）", min = 0.15, max = 0.7, step = 0.01 },
	{ key = "FallMult", label = "下落重力倍数", min = 1, max = 3.5, step = 0.1 },
	{ key = "JumpCut", label = "松手矮跳系数", min = 0.1, max = 1, step = 0.05 },
	{ key = "ApexGravityMult", label = "顶点重力倍数", min = 0.2, max = 1, step = 0.05 },
	{ key = "ApexThreshold", label = "顶点范围（速度）", min = 0, max = 20, step = 1 },
	{ key = "Coyote", label = "土狼时间（秒）", min = 0, max = 0.3, step = 0.01 },
	{ key = "JumpBuffer", label = "跳跃缓冲（秒）", min = 0, max = 0.3, step = 0.01 },
	{ key = "WalkSpeed", label = "走路速度", min = 8, max = 40, step = 1 },
	{ key = "SprintSpeed", label = "冲刺速度", min = 10, max = 50, step = 1 },
	{ key = "LedgeAssist", label = "擦边上台容差", min = 0, max = 3, step = 0.25 },
	{ key = "BounceHeight", label = "弹跳垫高度", min = 8, max = 40, step = 1 },
	{ key = "MaxFall", label = "最大下落速度", min = 40, max = 250, step = 10 },
	{ key = "LandDip", label = "落地镜头下沉", min = 0, max = 2, step = 0.1 },
	{ key = "StaminaMax", label = "体力：冲刺秒数", min = 1, max = 15, step = 0.5 },
	{ key = "StaminaRegen", label = "体力：每秒恢复", min = 0.1, max = 5, step = 0.1 },
	{ key = "StaminaRegenDelay", label = "体力：恢复延迟", min = 0, max = 3, step = 0.1 },
	{ key = "StaminaMinToSprint", label = "体力：耗尽后再跑需要", min = 0, max = 5, step = 0.25 },
	{ key = "FallSafeHeight", label = "安全摔落高度", min = 0, max = 60, step = 1 },
	{ key = "FallDamagePerStud", label = "摔落每格掉血", min = 0, max = 20, step = 0.5 },
	{ key = "MaxHealth", label = "血量上限", min = 50, max = 1000, step = 50 },
	{ key = "ThirdPersonDistance", label = "第三人称起始距离", min = 6, max = 30, step = 1 },
}

Config.ToggleUI = {
	{ key = "Coyote", label = "土狼时间" },
	{ key = "JumpBuffer", label = "跳跃缓冲" },
	{ key = "VariableJump", label = "松手矮跳" },
	{ key = "ApexHang", label = "顶点减重力" },
	{ key = "LedgeAssist", label = "擦边上台" },
	{ key = "Sprint", label = "冲刺（Shift）" },
	{ key = "DropShadow", label = "落点阴影" },
	{ key = "LandDip", label = "落地镜头下沉" },
	{ key = "ShowCollision", label = "显示碰撞框" },
	{ key = "JumpStats", label = "显示上一跳数据" },
	{ key = "FallDamage", label = "摔落掉血" },
	{ key = "Stamina", label = "冲刺消耗体力" },
	{ key = "ThirdPerson", label = "第三人称（V）" },
}

-- 由高度和到顶时间推出重力与起跳速度（Kyle Pittman 的公式）
function Config.Derived()
	local p = Config.Jump
	local g = 2 * p.Height / (p.TimeToApex * p.TimeToApex)
	local v0 = 2 * p.Height / p.TimeToApex
	-- 同一高度起落的空中时间（按满跳）
	local fallTime = math.sqrt(2 * p.Height / (g * p.FallMult))
	local airTime = p.TimeToApex + fallTime
	return {
		Gravity = g,
		JumpVelocity = v0,
		AirTime = airTime,
		WalkReach = p.WalkSpeed * airTime,
		SprintReach = p.SprintSpeed * airTime,
	}
end

-- 模块类型的外观。白模阶段：看到的方块就是碰撞。
-- 能站的方块（平台、台阶）顶上有一层亮色「顶盖」，侧面是暗色，
-- 墙是浅灰。这样跳的时候一眼能分清「哪里能落脚」。
Config.Kinds = {
	Floor = { Color = Color3.fromRGB(96, 100, 108), Material = Enum.Material.SmoothPlastic },
	Wall = { Color = Color3.fromRGB(178, 172, 162), Material = Enum.Material.SmoothPlastic },
	Stair = { Color = Color3.fromRGB(78, 86, 100), Material = Enum.Material.SmoothPlastic, Cap = true },
	Platform = { Color = Color3.fromRGB(78, 86, 100), Material = Enum.Material.SmoothPlastic, Cap = true },
	Bounce = { Color = Color3.fromRGB(255, 120, 20), Material = Enum.Material.Neon },
	Shortcut = { Color = Color3.fromRGB(105, 85, 135), Material = Enum.Material.SmoothPlastic },
	ShortcutOn = { Color = Color3.fromRGB(190, 110, 255), Material = Enum.Material.Neon },
	Line = { Color = Color3.fromRGB(80, 83, 90), Material = Enum.Material.SmoothPlastic },
	Hazard = { Color = Color3.fromRGB(230, 40, 40), Material = Enum.Material.Neon },
	Bound = { Color = Color3.fromRGB(150, 146, 140), Material = Enum.Material.SmoothPlastic },
	Soft = { Color = Color3.fromRGB(240, 220, 90), Material = Enum.Material.Fabric }, -- 软垫：落上来不扣血
}

-- 顶盖厚度和按高度分的颜色：一楼黄、二楼绿、三楼青
Config.CapThickness = 0.4
function Config.CapColor(topY: number): Color3
	if topY <= 8.5 then
		return Color3.fromRGB(250, 205, 70)
	elseif topY <= 20.5 then
		return Color3.fromRGB(100, 215, 120)
	end
	return Color3.fromRGB(80, 195, 255)
end

-- 血量：分格显示，一格一格回
Config.Health = {
	Segments = 10, -- 血条分几格
	RegenDelay = 3, -- 受伤后多久开始回血（秒）
	RegenInterval = 1.2, -- 每隔多久回一格
	AutoRegen = false, -- 积木地图：扣的血不会自己回，只能回撤离点的回血装置
	HealCooldown = 60, -- 回血装置冷却（秒）
	FallRegenDelay = 4, -- 摔伤后多久开始自己回血（秒）；紫雾掉的血不会回
	FallRegenPerSec = 3, -- 摔伤每秒回多少血（只回摔掉的那部分）
}

-- 回合和物资（服务端用）
Config.Round = {
	Duration = 600, -- 一回合秒数：固定 10 分钟，不随房间数加（Lydia：不要超过 10 分钟）
	Quota = 200, -- 第 1 班的指标
	QuotaPerShift = 100, -- 每过一班指标加多少
	ValuePerShift = 0.1, -- 每往后一班，所有物资价值多 10%（时间不加，东西越来越值钱）
	DurationPerRoom = 0, -- 房间超过 2 个时，每多一个积木块多给几秒
	Lives = 3, -- 每班几条命
	EndPause = 6, -- 回合结束后停多久再开下一回合
	CarryLimit = 4,
	PickupRange = 12, -- 拾取距离（放宽：跑动中按 E 也能捡到）
	-- 每个区域每回合随机放几个物资
	MinPerArea = 4,
	MaxPerArea = 10,
	HighValueMin = 50, -- （旧）高价值点至少这么值钱；现在按额度比例：HighPointFrac
	HighPointFrac = 0.12, -- 高价值点至少值这一班额度的 12%
	MaxItemFrac = 0.25, -- 单件物资最多值额度的 25%
	ValueGrowth = 0.8, -- 物资价值随额度增长：× (额度 / 第一班额度) ^ 0.8（比额度涨得慢一点，越往后要拿得越多）
	TopTierMinDepth = 2, -- 超高价值物资离起点至少隔几个积木块（起点 0，挨着起点的 1）
}

-- 紫雾坑（面板里能调，只在本机生效；调好点「输出参数」发给 Claude）
Config.Fog = {
	Density = 0.45, -- 坑口雾层浓度（0 透明，1 实心）：从上往下看能不能看见底
	VisibleDist = 14, -- 人在雾里能看多远
	ColorR = 120,
	ColorG = 60,
	ColorB = 170,
	DrainPerSec = 12, -- 在雾里每秒掉多少血（平台上也掉）
	TickVolume = 0.35, -- 掉血「滋」声音量
	HeartVolume = 0.25, -- 心跳音量（血越少越快）；0 = 关
	HumVolume = 0.12, -- 低沉嗡嗡声音量；0 = 关
	PadGlow = 2, -- 坑底弹簧垫发光亮度
	Tint = 0.82, -- 在雾里屏幕蒙一层紫色的透明度（1 = 不蒙）
	TestSpringDepth = 16, -- 测试区：弹簧垫坑的深度
	TestClimbDepth = 26, -- 测试区：平台坑的深度
}
Config.FogUI = {
	{ key = "Density", label = "雾层浓度", min = 0, max = 1, step = 0.05 },
	{ key = "VisibleDist", label = "雾里可视距离", min = 4, max = 80, step = 1 },
	{ key = "ColorR", label = "雾颜色 红", min = 0, max = 255, step = 5 },
	{ key = "ColorG", label = "雾颜色 绿", min = 0, max = 255, step = 5 },
	{ key = "ColorB", label = "雾颜色 蓝", min = 0, max = 255, step = 5 },
	{ key = "DrainPerSec", label = "每秒掉血", min = 0, max = 60, step = 1 },
	{ key = "TickVolume", label = "掉血声音量", min = 0, max = 1, step = 0.05 },
	{ key = "HeartVolume", label = "心跳音量", min = 0, max = 1, step = 0.05 },
	{ key = "HumVolume", label = "嗡嗡声音量", min = 0, max = 1, step = 0.05 },
	{ key = "PadGlow", label = "弹簧垫亮度", min = 0, max = 10, step = 0.5 },
	{ key = "Tint", label = "屏幕紫色（越小越紫）", min = 0.3, max = 1, step = 0.02 },
	{ key = "TestSpringDepth", label = "测试：弹簧垫坑深度", min = 8, max = 40, step = 1 },
	{ key = "TestClimbDepth", label = "测试：平台坑深度", min = 10, max = 60, step = 1 },
}

-- 班次之间的滑梯手感
Config.Slide = {
	MaxSpeed = 46, -- 最快多快
	Accel = 40, -- 每秒加速多少
}

-- 音效槽：填 Roblox 素材库的声音 ID（例如 "rbxassetid://1234567"）就用它；留空用内置的临时声音。
-- 调参面板里可以直接贴 ID 试听，试好了把输出窗口里那行发给 Claude 写进来。
Config.Sounds = {
	{ key = "pickup", name = "拾取", id = "", volume = 0.25 },
	{ key = "pickupHigh", name = "拾取高价值", id = "", volume = 0.3 },
	{ key = "notify", name = "提示（解锁/复活点/换班）", id = "", volume = 0.3 },
	{ key = "deposit", name = "交付", id = "", volume = 0.35 },
	{ key = "quotaMet", name = "指标达成", id = "", volume = 0.4 },
	{ key = "boxThud", name = "重箱子落地", id = "", volume = 0.6 },
	{ key = "boxReturn", name = "重箱子出黄线", id = "", volume = 0.35 },
	{ key = "knock", name = "被打飞", id = "", volume = 0.5 },
	{ key = "drainTick", name = "紫雾掉血（滋）", id = "", volume = 0.35 },
	{ key = "heartbeat", name = "紫雾心跳", id = "", volume = 0.25 },
	{ key = "fogHum", name = "紫雾嗡嗡声（循环）", id = "", volume = 0.12 },
	{ key = "celebrate", name = "达标庆祝（全屏）", id = "", volume = 0.5 },
	{ key = "lifeLost", name = "少一条命", id = "", volume = 0.35 },
	{ key = "slide", name = "坐滑梯", id = "", volume = 0.4 },
	{ key = "gateOpen", name = "额外撤离点大门打开（欢快）", id = "", volume = 0.45 },
	{ key = "challengeStart", name = "机关开始", id = "", volume = 0.35 },
	{ key = "lever", name = "拉下拉杆", id = "", volume = 0.35 },
	{ key = "challengeFail", name = "机关失败", id = "", volume = 0.35 },
	{ key = "coin", name = "拿到金币", id = "", volume = 0.35 },
}

-- 背包（第 5 班起偶尔捡到，长按 E 穿上，不能叠穿；穿新的会把旧的丢在地上）
Config.Backpacks = {
	{ name = "白色背包", color = Color3.fromRGB(235, 235, 235), weight = 50 }, -- +1 格
	{ name = "绿色背包", color = Color3.fromRGB(90, 225, 110), weight = 32 }, -- +2 格
	{ name = "蓝色背包", color = Color3.fromRGB(80, 160, 255), weight = 18 }, -- +3 格
	{ name = "金色背包", color = Color3.fromRGB(255, 200, 50), weight = 10, minShift = 10 }, -- +4 格，第 10 班起
}
Config.BackpackFromShift = 5
Config.BackpackPerMap = { 1, 2 } -- 每张地图刷几个（最少、最多）

-- 额外撤离点和机关（面板里能调）
Config.Exits = {
	LeverTime = 35, -- 拉杆机关：按按钮后平台浮上来多少秒
	DeliveryTimes = { 20, 15, 10 }, -- 交付机关：第 1/2/3 件的倒计时（之后都用最后一个）
	DeliveryNeed = 3, -- 交付机关：要交几件指定物资
	DeliveryCount = 12, -- 交付机关：房间里一共刷出多少件
	RewardCoins = 10, -- 解开机关的人拿到的金币（现在只显示，不存档）
}
Config.ExitsUI = {
	{ key = "LeverTime", label = "拉杆机关：平台浮起秒数", min = 5, max = 120, step = 1 },
	{ key = "DeliveryNeed", label = "交付机关：要交几件", min = 1, max = 6, step = 1 },
}

-- 物资（白模：用颜色和形状区分）
-- 物资分 4 档（按这一件的实际价值）：颜色 = 描边和价格文字的颜色
-- 档位按「占这一班额度的比例」算（Lydia：最值钱的东西也不能一件就交完额度）
--   低 < 6%　中 6%~12%　高 12%~20%　超高 ≥ 20%（单件最多 25%）
Config.Tiers = {
	{ name = "低价值", min = 0, color = Color3.fromRGB(235, 235, 235) },
	{ name = "中价值", min = 0.06, color = Color3.fromRGB(90, 225, 110) },
	{ name = "高价值", min = 0.12, color = Color3.fromRGB(80, 160, 255) },
	{ name = "超高价值", min = 0.2, color = Color3.fromRGB(255, 200, 50) },
}
function Config.QuotaOf(shift: number): number
	return Config.Round.Quota + Config.Round.QuotaPerShift * (math.max(1, shift) - 1)
end
function Config.TierOf(value: number, quota: number?): number
	local frac = value / math.max(quota or Config.Round.Quota, 1)
	local t = 1
	for i, tier in Config.Tiers do
		if frac >= tier.min then
			t = i
		end
	end
	return t
end

-- minShift：从第几班开始出现。班次越高，越值钱的东西越多。
Config.Items = {
	{ id = "crayon", name = "蜡笔", value = 10, minShift = 1, color = Color3.fromRGB(255, 90, 90), size = Vector3.new(0.6, 0.6, 2) },
	{ id = "marbles", name = "弹珠", value = 15, minShift = 1, color = Color3.fromRGB(90, 160, 255), size = Vector3.new(1.2, 1.2, 1.2), ball = true },
	{ id = "blocks", name = "积木", value = 18, minShift = 1, color = Color3.fromRGB(255, 200, 60), size = Vector3.new(1.6, 1.6, 1.6) },
	{ id = "rope", name = "跳绳", value = 25, minShift = 1, color = Color3.fromRGB(220, 120, 255), size = Vector3.new(2, 0.5, 2) },
	{ id = "ball", name = "沙滩球", value = 30, minShift = 1, color = Color3.fromRGB(255, 150, 60), size = Vector3.new(2, 2, 2), ball = true },
	{ id = "thermos", name = "保温杯", value = 38, minShift = 1, color = Color3.fromRGB(160, 200, 210), size = Vector3.new(0.9, 2.2, 0.9) },
	{ id = "bag", name = "书包", value = 45, minShift = 1, color = Color3.fromRGB(70, 110, 200), size = Vector3.new(2, 2.4, 1) },
	{ id = "car", name = "玩具车", value = 60, minShift = 2, color = Color3.fromRGB(80, 200, 120), size = Vector3.new(2.4, 1, 1.4) },
	{ id = "camera", name = "相机", value = 65, minShift = 2, color = Color3.fromRGB(60, 60, 70), size = Vector3.new(1.8, 1.2, 1) },
	{ id = "doll", name = "玩偶", value = 75, minShift = 2, color = Color3.fromRGB(255, 160, 190), size = Vector3.new(1.2, 2.2, 0.9) },
	{ id = "musicbox", name = "音乐盒", value = 110, minShift = 3, color = Color3.fromRGB(230, 190, 120), size = Vector3.new(1.6, 1.2, 1.6) },
	{ id = "robot", name = "机器人", value = 130, minShift = 3, color = Color3.fromRGB(170, 180, 200), size = Vector3.new(1.4, 2.6, 1.2) },
	{ id = "plane", name = "遥控飞机", value = 150, minShift = 3, color = Color3.fromRGB(240, 80, 60), size = Vector3.new(3, 0.8, 2.6) },
	{ id = "trophy", name = "金奖杯", value = 180, minShift = 4, color = Color3.fromRGB(255, 215, 0), size = Vector3.new(1.2, 2.4, 1.2) },
	{ id = "console", name = "游戏机", value = 220, minShift = 4, color = Color3.fromRGB(50, 50, 60), size = Vector3.new(2, 0.6, 1.2) },
	{ id = "globe", name = "水晶球", value = 280, minShift = 6, color = Color3.fromRGB(170, 220, 255), size = Vector3.new(1.6, 1.6, 1.6), ball = true },
	{ id = "tv", name = "老电视", value = 340, minShift = 8, color = Color3.fromRGB(110, 90, 70), size = Vector3.new(2.4, 2, 2) },
	{ id = "watch", name = "金怀表", value = 420, minShift = 10, color = Color3.fromRGB(255, 200, 60), size = Vector3.new(1, 0.4, 1) },
}

return Config
