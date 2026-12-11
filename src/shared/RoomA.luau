--!strict
-- 房间 A：纯平台跳跃房。全部用 Config 里的模块尺寸拼。
-- 房间内部 x 0..120，z 0..-96（往北是 -Z），高 56。三层：地面 0、中层 16、上层 32。
--   主路（不会失败）：西侧楼梯 → 西回廊 16 → 北回廊 16
--   中等：北回廊上的台阶连跳（每级 +4、缺口 4）→ 东高台 32
--   难：东高台往西的空中平台（8×8、缺口 6、一个 4×4 小平台、一个冲刺缺口 15）→ 中央塔顶 32
--   中等：西回廊往东的台阶连跳 → 中央塔顶 32
--   捷径：地面弹跳垫 → 西回廊 16
--   下层探索区：地面。东北角被隔断墙挡住看不到；地面台阶连跳回北回廊。
-- 以后加门：北墙和东墙预留了 8×10 的门位（现在是封住的墙）。

local RoomA = {}

local OX, OZ = -180, 0 -- 房间在世界里的原点（西南角）

export type Block = { name: string, kind: string, a: Vector3, b: Vector3, attrs: { [string]: any }? }

local blocks: { Block } = {}
local function box(name: string, kind: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, attrs: { [string]: any }?)
	table.insert(blocks, {
		name = name,
		kind = kind,
		a = Vector3.new(OX + x0, y0, OZ + z0),
		b = Vector3.new(OX + x1, y1, OZ + z1),
		attrs = attrs,
	})
end

local H = 56 -- 墙高

-- 地面和外面的起点平台
box("Floor", "Floor", -2, 122, -2, 0, 2, -98)
box("StartPad", "Floor", 40, 80, -2, 0, 26, 2)

-- 外墙（厚 2）；南墙中间留 8×10 的门
box("WallW", "Wall", -2, 0, 0, H, 2, -98)
box("WallE", "Wall", 120, 122, 0, H, 2, -98)
box("WallN", "Wall", -2, 122, 0, H, -96, -98)
box("WallS_L", "Wall", -2, 56, 0, H, 2, 0)
box("WallS_R", "Wall", 64, 122, 0, H, 2, 0)
box("WallS_Top", "Wall", 56, 64, 10, H, 2, 0)

-- 主路：西侧楼梯 16 级（高 1 深 2），z -8 → -40
for k = 1, 16 do
	local z0 = -8 - (k - 1) * 2
	box("Stair" .. k, "Stair", 0, 8, 0, k, z0, z0 - 2)
end
box("WestBalcony", "Platform", 0, 16, 0, 16, -40, -84)
box("NorthBalcony", "Platform", 0, 120, 0, 16, -84, -96)

-- 中等：北回廊上往东的台阶连跳，到东高台 32
box("ClimbS1", "Platform", 72, 80, 16, 20, -84, -92)
box("ClimbS2", "Platform", 84, 92, 16, 24, -84, -92)
box("ClimbS3", "Platform", 96, 104, 16, 28, -84, -92)
box("EastLedge", "Platform", 108, 120, 0, 32, -20, -96)

-- 难：空中平台往西，厚 2，悬空
box("SkyP1", "Platform", 94, 102, 30, 32, -24, -32)
box("SkyP2", "Platform", 80, 88, 30, 32, -24, -32)
box("SkyP3", "Platform", 70, 74, 30, 32, -26, -30) -- 4×4 小平台
box("SkyP4", "Platform", 56, 64, 30, 32, -24, -32)
-- 冲刺缺口 21：SkyP4 西边 56 → 塔东边 35（走路约 120% 过不去，冲刺约 78%）
box("Tower", "Wall", 19, 35, 0, 31, -20, -36) -- 中央塔：地标 + 遮挡
box("TowerTop", "Platform", 19, 35, 31, 32, -20, -36)

-- 中等：西回廊往塔顶的台阶连跳（20 → 24 → 28 → 塔顶 32）
box("TowerS1", "Platform", 20, 26, 0, 20, -48, -54)
box("TowerS2", "Platform", 30, 38, 0, 24, -48, -54)
box("TowerS3", "Platform", 30, 38, 0, 28, -38, -44)

-- 捷径：弹跳垫 → 西回廊
box("BouncePad", "Bounce", 18, 24, 0, 0.6, -56, -62)

-- 可解锁的捷径弹簧垫：站上过对应的高台后才能用（第二次不用再爬一遍）。
-- 朝高台方向走上去，弹起后继续按前就会落到台上。
box("ShortcutEast", "Shortcut", 88, 94, 0, 0.6, -44, -50, { BounceHeight = 38, UnlockOn = "EastLedge", UnlockLabel = "东高台" })
box("ShortcutTower", "Shortcut", 48, 54, 0, 0.6, -30, -36, { BounceHeight = 38, UnlockOn = "TowerTop", UnlockLabel = "塔顶" })

-- 下层：地面台阶连跳回北回廊（4 → 8 → 12 → 16）
box("GroundG1", "Platform", 60, 68, 0, 4, -48, -56)
box("GroundG2", "Platform", 60, 68, 0, 8, -60, -68)
box("GroundG3", "Platform", 60, 68, 0, 12, -72, -80)

-- 隔断墙：挡住东北角地面（高 12，跳不过）
box("Partition", "Wall", 76, 106, 0, 12, -60, -62)

RoomA.Blocks = blocks

-- 物资刷新点（每回合随机选几个放东西）。high = 高价值点。
local function L(x: number, y: number, z: number, high: boolean?)
	return { pos = Vector3.new(OX + x, y, OZ + z), high = high == true }
end
RoomA.Loot = {
	L(8, 16, -60), -- 西回廊
	L(50, 16, -90), -- 北回廊
	L(100, 28, -88), -- 台阶顶
	L(114, 32, -60, true), -- 东高台
	L(27, 32, -28, true), -- 塔顶
	L(72, 32, -28, true), -- 4×4 小平台
	L(92, 0, -74, true), -- 隔断墙后面的地上（平地也有高价值）
	L(30, 0, -8),
	L(64, 8, -64), -- 地面台阶中间那级
	L(50, 0, -60),
	L(110, 0, -10),
}
RoomA.Origin = Vector3.new(OX, 0, OZ)
RoomA.Spawn = Vector3.new(OX + 60, 0, OZ + 14)

-- 自动测试路线：按顺序走到每个点；jump=true 表示到这个点时起跳
-- stop=true：过了这个点就松开方向键，等落地再继续（跳小平台用）
local function p(x: number, z: number, opts: { jump: boolean?, sprint: boolean?, stop: boolean? }?)
	local o = opts or {}
	return { pos = Vector3.new(OX + x, 0, OZ + z), jump = o.jump == true, sprint = o.sprint == true, stop = o.stop == true }
end

RoomA.Routes = {
	{
		name = "房间A 主路：楼梯到北回廊",
		start = Vector3.new(OX + 60, 0, OZ + 10),
		path = { p(60, -4), p(4, -6), p(4, -44), p(8, -88) },
		target = "NorthBalcony",
		expect = true,
		timeout = 12,
	},
	{
		name = "房间A 捷径：弹跳垫到西回廊",
		start = Vector3.new(OX + 30, 0, OZ - 59),
		path = { p(21, -59), p(10, -59) },
		target = "WestBalcony",
		expect = true,
		timeout = 8,
	},
	{
		name = "房间A 中等：台阶连跳到东高台",
		start = Vector3.new(OX + 64, 16, OZ - 88),
		path = { p(68, -88, { jump = true }), p(78, -88), p(79.3, -88, { jump = true }), p(90, -88), p(91.3, -88, { jump = true }), p(102, -88), p(103.3, -88, { jump = true }), p(114, -88) },
		target = "EastLedge",
		expect = true,
		timeout = 8,
	},
	{
		name = "房间A 难：空中平台到塔顶",
		start = Vector3.new(OX + 114, 32, OZ - 28),
		path = {
			p(108.3, -28, { jump = true }), p(98, -28),
			p(94.3, -28, { jump = true }), p(84, -28),
			p(80.3, -28, { jump = true }), p(72.5, -28, { stop = true }),
			p(70.3, -28, { jump = true }), p(62.5, -28, { stop = true }), p(60, -28, { sprint = true }),
			p(56.3, -28, { jump = true, sprint = true }), p(27, -28, { sprint = true }),
		},
		target = "TowerTop",
		expect = true,
		timeout = 10,
	},
	{
		name = "房间A 中等：西回廊台阶连跳到塔顶",
		start = Vector3.new(OX + 8, 16, OZ - 51),
		path = {
			p(13, -51, { jump = true }), p(24, -51),
			p(25.3, -51, { jump = true }), p(33, -51),
			p(33, -48.7, { jump = true }), p(33, -41),
			p(33, -38.7, { jump = true }), p(33, -28),
		},
		target = "TowerTop",
		expect = true,
		timeout = 10,
	},
	{
		name = "房间A 捷径未解锁：弹不上东高台",
		start = Vector3.new(OX + 80, 0, OZ - 47),
		path = { p(114, -47) },
		target = "EastLedge",
		expect = false,
		unlock = false,
		timeout = 4,
	},
	{
		name = "房间A 捷径解锁后：弹到东高台",
		start = Vector3.new(OX + 80, 0, OZ - 47),
		path = { p(114, -47) },
		target = "EastLedge",
		expect = true,
		unlock = true,
		timeout = 6,
	},
	{
		name = "房间A 捷径解锁后：弹到塔顶",
		start = Vector3.new(OX + 64, 0, OZ - 33),
		path = { p(27, -33) },
		target = "TowerTop",
		expect = true,
		unlock = true,
		timeout = 6,
	},
	{
		name = "房间A 下层：地面台阶连跳回北回廊",
		start = Vector3.new(OX + 64, 0, OZ - 40),
		path = { p(64, -45, { jump = true }), p(64, -54), p(64, -55.7, { jump = true }), p(64, -66), p(64, -67.7, { jump = true }), p(64, -78), p(64, -79.7, { jump = true }), p(64, -90) },
		target = "NorthBalcony",
		expect = true,
		timeout = 8,
	},
}

return RoomA
