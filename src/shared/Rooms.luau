--!strict
-- 积木地图的积木块（每块自己的局部坐标）。
-- 坐标：x 0..W（西→东），z 0..D（南→北），y 0 是地面。外墙厚 2，在范围内侧。
-- 积木块里面是手工做好、固定不变的；每一班随机的只是积木块之间怎么拼。
--
-- connectors：积木接口。
--   type "door"（宽 8 高 10）/ "vent"（宽 4 高 3.6，必须蹲着钻；两个积木块之间隔一段，中间是可能拐弯的长管道）：face = S/N/W/E，c = 沿墙位置，y = 洞口底部高度
--   type "hatch"：face = U（天花板）或 D（地板），c = x，c2 = z，洞口 12×12。U 和 D 对接 = 积木块上下叠。
--   同类型、朝向相对才能接（门和管道还要同高度）。没接上的封成墙 / 封成地板天花板。
-- walls：内部隔墙（围出弯弯绕绕的走廊和小房间），从地面到天花板。
-- pits：紫雾坑（见 FogPit）。kind = "spring" 坑底发光弹簧垫；kind = "climb" 沿坑壁的平台爬出去。
-- Soft：黄色软垫，从高处跳下来落在上面不扣血（每个小房间最深处的捷径）。
-- seesaws：跷跷板 + 重箱子。

local Rooms = {}

export type Connector = { id: string, type: string, face: string, c: number, y: number, c2: number? }
export type Room = any

Rooms.DoorW, Rooms.DoorH = 8, 10
Rooms.VentW, Rooms.VentH = 4, 3.6 -- 3.6：站着躯干就过不去，必须蹲
Rooms.HatchW = 12
Rooms.Wall = 2

local function B(name: string, kind: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, attrs: { [string]: any }?)
	return { name = name, kind = kind, a = Vector3.new(x0, y0, z0), b = Vector3.new(x1, y1, z1), attrs = attrs }
end
-- 悬空平台（厚 2）
local function P(name: string, x0: number, x1: number, top: number, z0: number, z1: number, attrs: { [string]: any }?)
	return B(name, "Platform", x0, x1, top - 2, top, z0, z1, attrs)
end
local function S(name: string, shape: string, x: number, top: number, z: number, d: number, thick: number?, attrs: { [string]: any }?)
	return { name = name, shape = shape, top = Vector3.new(x, top, z), diameter = d, thick = thick or 1.2, attrs = attrs }
end
local function L(x: number, y: number, z: number, high: boolean?)
	return { pos = Vector3.new(x, y, z), high = high == true }
end
local function T(x: number, y: number, z: number, title: string, note: string)
	return { pos = Vector3.new(x, y, z), title = title, note = note }
end
local function Wl(x0: number, x1: number, z0: number, z1: number)
	return { x0 = x0, x1 = x1, z0 = z0, z1 = z1 }
end
-- 软垫（黄色，落上去不扣血）
local function Soft(name: string, x0: number, x1: number, z0: number, z1: number)
	return B(name, "Soft", x0, x1, 0, 0.6, z0, z1)
end

-- 弯钢丝：沿 +Z 方向，左右按正弦摆
local function rope(beams: { any }, shapes: { any }, name: string, x: number, y: number, z0: number, length: number, width: number, amp: number, waves: number, segs: number)
	local prev: Vector3? = nil
	for i = 0, segs do
		local t = i / segs
		local pt = Vector3.new(x + amp * math.sin(t * waves * 2 * math.pi), y, z0 + t * length)
		if prev then
			table.insert(beams, { name = name .. "_" .. i, a = prev, b = pt, width = width })
		end
		if i > 0 and i < segs then
			table.insert(shapes, S(name .. "_J" .. i, "Cylinder", pt.X, y, pt.Z, width + 0.5, 1))
		end
		prev = pt
	end
end
-- 沿圆弧的钢丝
local function arcRope(beams: { any }, shapes: { any }, name: string, cx: number, cz: number, r: number, y: number, a0: number, a1: number, width: number, segs: number)
	local prev: Vector3? = nil
	for i = 0, segs do
		local a = math.rad(a0 + (a1 - a0) * i / segs)
		local pt = Vector3.new(cx + r * math.cos(a), y, cz + r * math.sin(a))
		if prev then
			table.insert(beams, { name = name .. "_" .. i, a = prev, b = pt, width = width })
		end
		if i > 0 and i < segs then
			table.insert(shapes, S(name .. "_J" .. i, "Cylinder", pt.X, y, pt.Z, width + 0.5, 1))
		end
		prev = pt
	end
end

---------------------------------------------------------------------------
-- 起点：交付点在中间，回血装置在东南。四个接口：南门、北门、东门、西管道。
-- 两个角落（东北 / 西北）轮流放滑梯入口和上一层滑下来的出口（见 Slide.luau）。
---------------------------------------------------------------------------
Rooms.Start = {
	id = "Start",
	name = "起点",
	W = 48,
	D = 48,
	H = 24,
	weight = 0,
	highValue = false,
	isStart = true,
	connectors = {
		{ id = "起点 南门", type = "door", face = "S", c = 24, y = 0 },
		{ id = "起点 北门", type = "door", face = "N", c = 24, y = 0 },
		{ id = "起点 东门", type = "door", face = "E", c = 24, y = 0 },
		{ id = "起点 西门", type = "door", face = "W", c = 24, y = 0 }, -- 撤离点只用门，不接管道
	},
	walls = {},
	blocks = {},
	shapes = {},
	beams = {},
	pits = {},
	seesaws = {},
	loot = {},
	labels = { T(24, 14, 24, "起点", "交付点在中间，带着物资走进去") },
	spawn = Vector3.new(24, 0, 12),
	deposit = { a = Vector3.new(19, 0, 19), b = Vector3.new(29, 10, 29) },
	heal = Vector3.new(40, 0, 9),
}

---------------------------------------------------------------------------
-- 积木块 A「仓库回廊」120×120，高 60
--   南门进来是一条绕着小房间 4 转一大圈的走廊：北 → 东 → 北 → 西 → 北，到西门。
--   小房间 1（走廊东边）：电梯 → 闪烁平台 → 钢丝
--   小房间 2（固定难点，东南）：旋转棍子 → 记忆桥 → 电梯，下面是掉血坑；最深处有东门（高处）
--   小房间 3（东北）：跷跷板 + 重箱子 → 弹簧垫 → 移动平台
--   小房间 4（走廊绕着它）：几步小跳
--   跳跃井（北边，走廊旁边）：一路往上跳到天花板，顶上弹簧垫对着天花板口
---------------------------------------------------------------------------
do
	local blocks, shapes, beams = {}, {}, {}
	local walls = {
		Wl(10, 12, 2, 92), -- 走廊西侧（西边一条是死角）
		Wl(2, 10, 90, 92),
		Wl(12, 40, 52, 54), -- 走廊北侧 / 小房间 4 南墙（中间留门）
		Wl(48, 58, 52, 54),
		Wl(12, 58, 76, 78), -- 小房间 4 北墙
		Wl(56, 58, 54, 76), -- 小房间 4 东墙
		Wl(26, 28, 54, 76), -- 小房间 4 西墙
		Wl(26, 28, 2, 12), -- 小房间 1 西墙（中间留门）
		Wl(26, 28, 20, 38),
		Wl(26, 72, 36, 38), -- 走廊南侧 / 小房间 1 北墙
		Wl(56, 58, 2, 36), -- 小房间 1 东墙
		Wl(72, 74, 2, 42), -- 小房间 2、3 西墙（留两个门）
		Wl(72, 74, 50, 82),
		Wl(72, 74, 90, 118),
		Wl(74, 118, 52, 54), -- 小房间 2 / 3 之间
	}
	-- 走廊里的小障碍
	table.insert(blocks, B("CrateA1", "Platform", 62, 68, 0, 3, 60, 64))
	table.insert(blocks, B("CrateA2", "Platform", 40, 46, 0, 2.5, 82, 88))

	-- 小房间 1：电梯 → 闪烁平台 → 钢丝 → 最深处
	table.insert(blocks, B("R1Lift", "Platform", 40, 46, 1, 3, 4, 10, { MoveAxis = "Y", MoveDist = 13, MovePeriod = 5 }))
	table.insert(blocks, P("R1B", 48, 56, 16, 2, 12))
	table.insert(blocks, P("R1Crumble1", 50, 55, 17, 15, 19, { Crumble = true }))
	table.insert(blocks, P("R1Crumble2", 50, 55, 18, 22, 26, { Crumble = true }))
	table.insert(blocks, P("R1Crumble3", 50, 55, 19, 29, 33, { Crumble = true }))
	table.insert(blocks, P("R1C", 42, 48, 21, 28, 36))
	table.insert(beams, { name = "R1Rope1", a = Vector3.new(42, 21, 32), b = Vector3.new(38, 21, 29), width = 1 })
	table.insert(beams, { name = "R1Rope2", a = Vector3.new(38, 21, 29), b = Vector3.new(34, 21, 32), width = 1 })
	table.insert(shapes, S("R1RopeJ", "Cylinder", 38, 21, 29, 1.5, 1))
	table.insert(blocks, P("R1D", 28, 34, 21, 28, 36))
	table.insert(blocks, Soft("R1Soft", 28, 36, 18, 27.5))

	-- 小房间 2（固定难点）：坑上面 旋转棍子 → 记忆桥 → 电梯 → 最深处（东门在这里）
	table.insert(shapes, S("R2Disc", "Cylinder", 84, 4, 26, 14, 1.2))
	table.insert(blocks, B("R2Post", "Wall", 83, 85, 4, 8, 25, 27))
	table.insert(blocks, B("R2Arm", "Hazard", 83.4, 84.6, 5, 6.4, 27, 33, { SpinCenterX = 84, SpinCenterZ = 26, SpinPeriod = 3.2 }))
	table.insert(blocks, P("R2B", 78, 86, 9, 8, 14))
	for row = 1, 3 do
		local x = 90 + (row - 1) * 8
		for col = 1, 3 do
			local z = 7 + (col - 1) * 7
			table.insert(blocks, B(string.format("R2Mem%d_%d", row, col), "Platform", x, x + 6, 7, 9, z, z + 5, { MemoryRow = row, MemoryCol = col }))
		end
	end
	table.insert(blocks, P("R2C", 114, 118, 9, 4, 20))
	table.insert(blocks, B("R2Lift", "Platform", 110, 116, 7, 9, 22, 28, { MoveAxis = "Y", MoveDist = 20, MovePeriod = 6 }))
	table.insert(blocks, P("R2D", 108, 118, 30, 30, 40))
	table.insert(blocks, Soft("R2Soft", 104, 118, 40, 50))

	-- 小房间 3：跷跷板 + 重箱子 → 弹簧垫 → 移动平台 → 最深处
	table.insert(blocks, P("R3B", 90, 102, 16, 104, 112))
	table.insert(blocks, B("R3Spring", "Bounce", 96, 102, 16, 16.6, 105, 111, { BounceHeight = 18 }))
	table.insert(blocks, P("R3C", 76, 90, 30, 104, 116))
	table.insert(blocks, P("R3Mover", 80, 88, 30, 96, 102, { MoveAxis = "Z", MoveDist = -26, MovePeriod = 7 }))
	table.insert(blocks, P("R3D", 92, 116, 32, 58, 76))
	table.insert(blocks, Soft("R3Soft", 82, 92, 58, 72))

	-- 小房间 4：几步小跳
	table.insert(blocks, B("R4P1", "Platform", 30, 36, 0, 5, 66, 72))
	table.insert(blocks, P("R4P2", 38, 44, 10, 66, 72, { Crumble = true }))
	table.insert(blocks, B("R4Mezz", "Platform", 46, 56, 0, 14, 62, 76))

	-- 跳跃井：沿着井壁一路往上
	local steps = {
		{ 28, 34, 96, 102, 4.5 },
		{ 38, 44, 96, 102, 9 },
		{ 48, 54, 96, 102, 13.5 },
		{ 58, 64, 96, 102, 18 },
		{ 64, 70, 106, 112, 22.5 },
		{ 54, 60, 110, 116, 27 },
		{ 44, 50, 110, 116, 31.5 },
		{ 34, 40, 110, 116, 36 },
		{ 28, 34, 100, 106, 40.5 },
		{ 38, 44, 100, 106, 45 },
	}
	for i, s in steps do
		table.insert(blocks, P("ShaftStep" .. i, s[1], s[2], s[5], s[3], s[4], i == 6 and { Crumble = true } or nil))
	end
	table.insert(blocks, P("ShaftTop", 48, 58, 49.5, 100, 110))
	-- 天花板口正下方：一根小柱子（顶 55），从竖井顶站在洞口下面跳上柱子，再一跳钻出天窗。不放弹簧垫：楼上的人也能从天窗跳下来。
	table.insert(blocks, B("HatchPost", "Platform", 51.75, 54.25, 49.5, 55, 103.75, 106.25))

	Rooms.BlockA = {
		id = "BlockA",
		name = "仓库回廊",
		W = 120,
		D = 120,
		H = 60,
		weight = 10,
		highValue = false,
		connectors = {
			{ id = "A 南门", type = "door", face = "S", c = 20, y = 0 },
			{ id = "A 西门", type = "door", face = "W", c = 105, y = 0 },
			{ id = "A 东门（高处）", type = "door", face = "E", c = 34, y = 30 },
			{ id = "A 北管道", type = "vent", face = "N", c = 100, y = 0 },
			{ id = "A 天花板口", type = "hatch", face = "U", c = 53, c2 = 105, y = 0 },
			{ id = "A 地板口", type = "hatch", face = "D", c = 40, c2 = 45, y = 0 },
		},
		walls = walls,
		blocks = blocks,
		shapes = shapes,
		beams = beams,
		pits = {
			{ x0 = 76, x1 = 116, z0 = 6, z1 = 38, depth = 22, kind = "climb" },
		},
		seesaws = {
			{ pivot = Vector3.new(96, 5.5, 84), half = 18, width = 6, tilt = math.rad(17.8), box = Vector3.new(82, 0, 100), zoneA = Vector3.new(74, 0, 54), zoneB = Vector3.new(118, 40, 118) },
		},
		loot = {
			L(52, 16, 7), L(45, 21, 32), L(31, 21, 32, true), L(50, 0, 30),
			L(88, 4, 22), L(82, 9, 11), L(116, 9, 12), L(113, 30, 35, true), L(96, 0, 46),
			L(93, 16, 108), L(83, 30, 110), L(110, 32, 64, true), L(110, 0, 92),
			L(51, 14, 70), L(33, 5, 69),
			L(31, 40.5, 103), L(57, 49.5, 101, true),
			L(18, 0, 30), L(65, 0, 85),
		},
		labels = {
			T(19, 12, 10, "仓库回廊", "顺着走廊走，两边都有房间"),
			T(34, 8, 16, "小房间 1", "电梯 → 闪烁平台 → 钢丝"),
			T(84, 12, 46, "小房间 2（难）", "旋转棍子 → 记忆桥 → 电梯，下面是掉血坑"),
			T(80, 12, 86, "小房间 3", "跷跷板：把重箱子放到高的那头"),
			T(44, 8, 58, "小房间 4", ""),
			T(30, 10, 94, "跳跃井", "一直跳到天花板"),
			T(31, 25, 32, "最深处", "黄色软垫：跳下去不扣血"),
			T(113, 34, 35, "最深处", "黄色软垫：跳下去不扣血"),
			T(104, 36, 67, "最深处", "黄色软垫：跳下去不扣血"),
		},
	}
end

---------------------------------------------------------------------------
-- 积木块 B「下沉庭院」120×120，高 56（高价值）
--   南门进来是大厅，大厅两个口通向一圈环形走廊，走廊绕着中间的庭院。
--   庭院（固定难点）：围着中间柱子螺旋往上：闪烁平台 → 旋转棍子 → 弧形钢丝 → 弹簧垫 → 柱顶；
--     下面是掉血坑，柱顶的弹簧垫对着天花板口。
--   西边小房间：方块 → 移动平台 → 弹簧垫 → 高台（西门在这里）→ 长钢丝 → 最深处
--   北边小房间：台阶 → 冲刺长跳（18 格）/ 往西是一串闪烁平台
--   东边小房间：几步异形平台
---------------------------------------------------------------------------
do
	local blocks, shapes, beams = {}, {}, {}
	local walls = {
		-- 庭院四面（南墙留门）
		Wl(42, 44, 42, 78),
		Wl(76, 78, 42, 78),
		Wl(44, 56, 42, 44),
		Wl(64, 76, 42, 44),
		Wl(44, 76, 76, 78),
		-- 环形走廊外圈（留口）
		Wl(2, 32, 26, 28),
		Wl(40, 80, 26, 28),
		Wl(88, 118, 26, 28),
		Wl(2, 52, 92, 94),
		Wl(60, 118, 92, 94),
		Wl(26, 28, 28, 52),
		Wl(26, 28, 60, 92),
		Wl(92, 94, 28, 56),
		Wl(92, 94, 64, 92),
	}
	-- 大厅和走廊里的小障碍
	table.insert(blocks, B("CrateB1", "Platform", 20, 26, 0, 2.5, 10, 16))
	table.insert(blocks, B("CrateB2", "Platform", 32, 38, 0, 3, 66, 72))
	table.insert(blocks, B("CrateB3", "Platform", 82, 88, 0, 3, 48, 54))
	-- v8：大厅和环形走廊不再空荡荡（坐标还没乘 1.6；乘完以后空隙 4 → 6.4）
	-- 大厅：两根柱子挡视线，西边木箱 → 台阶 → 小平台（上面有物资）
	table.insert(blocks, B("LCol1", "Wall", 44, 47, 0, 54, 8, 11))
	table.insert(blocks, B("LCol2", "Wall", 73, 76, 0, 54, 8, 11))
	table.insert(blocks, B("LSt1", "Platform", 12, 16, 0, 5.5, 18, 22))
	table.insert(blocks, P("LMezz", 2, 8, 10, 10, 22))
	-- 南走廊：两道矮墙（高 3，得跳过去）
	table.insert(blocks, B("SBar1", "Platform", 46, 47.5, 0, 3, 28, 42))
	table.insert(blocks, B("SBar2", "Platform", 72.5, 74, 0, 3, 28, 42))
	-- 西走廊：木箱 → 靠墙的长台（上面有物资），再往北两根柱子绕着走
	table.insert(blocks, B("WCr1", "Platform", 34, 38, 0, 4, 36, 40))
	table.insert(blocks, P("WLedge", 28, 32, 9, 44, 60))
	table.insert(blocks, B("WPil1", "Wall", 36, 39, 0, 14, 52, 55))
	table.insert(blocks, B("WPil2", "Wall", 30, 33, 0, 14, 78, 81))
	-- 北走廊：两个木箱一个比一个高 → 靠墙的架子（物资），东边一道矮墙
	table.insert(blocks, B("NCrA", "Platform", 30, 34, 0, 3, 82, 86))
	table.insert(blocks, B("NCrB", "Platform", 36, 40, 0, 6, 80, 84))
	table.insert(blocks, P("NShelf", 44, 52, 10, 86, 92))
	table.insert(blocks, B("NBar", "Platform", 66, 67.5, 0, 3, 78, 92))
	-- 东走廊：木箱 → 叠起来的箱子 → 靠墙的高台（物资）
	table.insert(blocks, B("EStack", "Platform", 86, 90, 0, 6, 58, 62))
	table.insert(blocks, P("ELedge", 88, 92, 10, 64, 76))

	-- 庭院：螺旋往上
	local cx, cz, r = 60, 60, 13
	local function at(deg: number): (number, number)
		return cx + r * math.cos(math.rad(deg)), cz + r * math.sin(math.rad(deg))
	end
	table.insert(blocks, B("Pillar", "Platform", 56, 64, -14, 40, 56, 64))
	local spiral = {
		{ "Cylinder", 4, 4.5, nil },
		{ "Star", 7.5, 6, nil },
		{ "Cylinder", 11, 4.5, { Crumble = true } },
		{ "Cross", 14.5, 5, { Crumble = true } },
		{ "Star", 18, 6, nil },
	}
	for i, s in spiral do
		local x, z = at(-90 + 40 * i)
		table.insert(shapes, S("Spiral" .. i, s[1], x, s[2], z, s[3], 1.2, s[4]))
	end
	-- 第 6 步：带旋转棍子的圆台
	do
		local x, z = at(-90 + 40 * 6)
		table.insert(shapes, S("SpinDisc", "Cylinder", x, 21.5, z, 9, 1.2))
		table.insert(blocks, B("SpinPost", "Wall", x - 0.6, x + 0.6, 21.5, 24.5, z - 0.6, z + 0.6))
		table.insert(blocks, B("SpinArm", "Hazard", x - 0.6, x + 0.6, 22.5, 23.9, z, z + 4.3, { SpinCenterX = x, SpinCenterZ = z, SpinPeriod = 2.8 }))
	end
	do
		local x, z = at(-90 + 40 * 7)
		table.insert(shapes, S("Spiral7", "Cross", x, 25, z, 5))
		x, z = at(-90 + 40 * 8)
		table.insert(shapes, S("Spiral8", "Star", x, 28.5, z, 6))
	end
	-- 弧形钢丝：沿着圆周从第 8 步到第 10 步
	arcRope(beams, shapes, "ArcRope", cx, cz, r, 28.5, 240, 300, 1, 6)
	do
		local x, z = at(310)
		table.insert(blocks, B("SpiralSpring", "Bounce", x - 2.5, x + 2.5, 27.9, 28.5, z - 2.5, z + 2.5, { BounceHeight = 16 }))
	end
	-- 柱顶（40）到天花板口：洞口正下方三块小台阶往上绕，最后一跳钻出天窗。不放弹簧垫。
	table.insert(blocks, P("HatchStep1", 56.5, 59.5, 44.5, 56.5, 59.5))
	table.insert(blocks, P("HatchStep2", 60.5, 63.5, 48.5, 60.5, 63.5))
	table.insert(blocks, P("HatchStep3", 56.5, 59.5, 52, 60.5, 63.5))
	table.insert(blocks, B("AtriumSoft", "Soft", 52, 62, -14, -13.4, 50, 56))

	-- 西边小房间
	table.insert(blocks, B("WP1", "Platform", 6, 12, 0, 5, 56, 62))
	table.insert(blocks, B("WP2", "Platform", 14, 20, 0, 9.5, 64, 70))
	table.insert(blocks, P("WMover", 8, 16, 12, 72, 78, { MoveAxis = "Z", MoveDist = 6, MovePeriod = 4 }))
	table.insert(blocks, P("WP3", 4, 14, 16, 84, 90))
	table.insert(blocks, B("WSpring", "Bounce", 8, 14, 16, 16.6, 86, 90, { BounceHeight = 15 }))
	table.insert(blocks, P("WD", 2, 14, 30, 74, 86))
	rope(beams, shapes, "WRope", 10, 30, 40, 34, 1, 3, 1, 10)
	table.insert(blocks, P("WE", 4, 16, 30, 30, 40))
	table.insert(blocks, Soft("WSoft", 16, 24, 30, 40))

	-- 北边小房间
	table.insert(blocks, B("NSt1", "Platform", 52, 58, 0, 4.5, 96, 102))
	table.insert(blocks, B("NSt2", "Platform", 60, 66, 0, 9, 100, 106))
	table.insert(blocks, B("NSt3", "Platform", 68, 74, 0, 13.5, 104, 110))
	table.insert(blocks, P("NL1", 76, 86, 18, 98, 116))
	table.insert(blocks, P("NL2", 100, 112, 18, 100, 114))
	table.insert(blocks, Soft("NSoft", 100, 112, 95, 99))
	table.insert(blocks, P("NCr1", 54, 58, 9.5, 106, 112, { Crumble = true }))
	table.insert(blocks, P("NCr2", 47, 51, 10, 106, 112, { Crumble = true }))
	table.insert(blocks, P("NCr3", 40, 44, 10.5, 106, 112, { Crumble = true }))
	table.insert(blocks, P("NCr4", 33, 37, 11, 106, 112, { Crumble = true }))
	table.insert(blocks, P("NWL", 4, 30, 12, 100, 116))

	-- 东边小房间
	table.insert(blocks, B("EP1", "Platform", 98, 104, 0, 4, 70, 76))
	table.insert(shapes, S("EStar", "Star", 110, 8.5, 78, 6))
	table.insert(shapes, S("ECross", "Cross", 102, 13, 88, 6))
	table.insert(blocks, P("EMezz", 110, 118, 17, 84, 92))

	Rooms.BlockB = {
		id = "BlockB",
		name = "下沉庭院",
		W = 120,
		D = 120,
		H = 56,
		weight = 6,
		highValue = true,
		connectors = {
			{ id = "B 南门", type = "door", face = "S", c = 60, y = 0 },
			{ id = "B 东门", type = "door", face = "E", c = 40, y = 0 },
			{ id = "B 西门（高处）", type = "door", face = "W", c = 80, y = 30 },
			{ id = "B 北管道", type = "vent", face = "N", c = 30, y = 0 },
			{ id = "B 天花板口", type = "hatch", face = "U", c = 60, c2 = 60, y = 0 },
			{ id = "B 地板口", type = "hatch", face = "D", c = 100, c2 = 14, y = 0 },
		},
		walls = walls,
		blocks = blocks,
		shapes = shapes,
		beams = beams,
		pits = {
			{ x0 = 46, x1 = 74, z0 = 50, z1 = 74, depth = 14, kind = "spring", pad = { x0 = 46, x1 = 52, z0 = 50, z1 = 56 }, fixedDepth = true },
		},
		seesaws = {},
		loot = {
			L(14, 0, 14), L(110, 0, 8), L(35, 0, 60), L(85, 0, 35),
			L(73, 7.5, 58), L(48, 21.5, 69), L(57, 40, 63, true), L(63, 40, 57, true),
			L(17, 9.5, 67), L(8, 30, 80, true), L(10, 30, 35, true), L(20, 0, 36),
			L(81, 18, 107), L(106, 18, 107, true), L(10, 12, 108), L(24, 12, 112),
			L(114, 17, 88), L(106, 0, 40), L(100, 4, 73),
			L(5, 10, 14), L(30, 9, 57), L(48, 10, 89), L(90, 10, 73),
		},
		labels = {
			T(60, 12, 10, "下沉庭院（高价值）", "大厅两边的口通向环形走廊"),
			T(60, 12, 46, "庭院（难）", "绕着柱子往上，下面是掉血坑"),
			T(14, 8, 56, "西边小房间", "移动平台 → 弹簧垫 → 长钢丝"),
			T(56, 8, 97, "北边小房间", "东边冲刺长跳，西边闪烁平台"),
			T(100, 8, 66, "东边小房间", ""),
			T(10, 34, 35, "最深处", "黄色软垫：跳下去不扣血"),
			T(106, 22, 107, "最深处", "黄色软垫：跳下去不扣血"),
		},
	}
end

-- 放大：积木块按 1.6 倍水平放大（高度不变）。房间更大、平台之间的距离更远，
-- 每一下都得认真跳，不会一跳就越过好几个平台。门和管道的洞口大小不变。
local SCALE = 1.6
local function scaleRoom(room: any, k: number)
	local function v(p: Vector3): Vector3
		return Vector3.new(p.X * k, p.Y, p.Z * k)
	end
	room.W *= k
	room.D *= k
	for _, c in room.connectors do
		c.c *= k
		if c.c2 then
			c.c2 *= k
		end
	end
	for _, w in room.walls do
		-- 墙的位置放大，厚度保持 2
		local cx, cz = (w.x0 + w.x1) / 2, (w.z0 + w.z1) / 2
		local hx, hz = (w.x1 - w.x0) / 2, (w.z1 - w.z0) / 2
		if hx <= 1.01 then
			w.x0, w.x1 = cx * k - 1, cx * k + 1
		else
			w.x0, w.x1 = w.x0 * k, w.x1 * k
		end
		if hz <= 1.01 then
			w.z0, w.z1 = cz * k - 1, cz * k + 1
		else
			w.z0, w.z1 = w.z0 * k, w.z1 * k
		end
	end
	for _, b in room.blocks do
		b.a, b.b = v(b.a), v(b.b)
		local at = b.attrs
		if at then
			if (at.MoveAxis == "X" or at.MoveAxis == "Z") and at.MoveDist then
				at.MoveDist *= k
			end
			if at.SpinCenterX then
				at.SpinCenterX *= k
				at.SpinCenterZ *= k
			end
		end
	end
	for _, sh in room.shapes do
		sh.top = v(sh.top)
		sh.diameter *= k
	end
	for _, bm in room.beams do
		bm.a, bm.b = v(bm.a), v(bm.b)
	end
	for _, pt in room.pits do
		pt.x0 *= k
		pt.x1 *= k
		pt.z0 *= k
		pt.z1 *= k
		if pt.pad then
			pt.pad.x0 *= k
			pt.pad.x1 *= k
			pt.pad.z0 *= k
			pt.pad.z1 *= k
		end
	end
	for _, ss in room.seesaws do
		ss.pivot = v(ss.pivot)
		ss.box = v(ss.box)
		ss.zoneA, ss.zoneB = v(ss.zoneA), v(ss.zoneB)
		ss.half *= k
		ss.width *= k
		ss.tilt = math.asin(ss.pivot.Y / ss.half) -- 两头高度不变
	end
	for _, l in room.loot do
		l.pos = v(l.pos)
	end
	for _, l in room.labels do
		l.pos = v(l.pos)
	end
end
scaleRoom(Rooms.BlockA, SCALE)
scaleRoom(Rooms.BlockB, SCALE)


---------------------------------------------------------------------------
-- 额外撤离点积木块（不进普通随机池，由地图生成器专门放在深处）。
-- 北边是撤离室：大门（Gate）关着，里面有交付点、回血装置、奖励台。机关解开 → 大门打开。
-- 排平台用 Lydia 在 Studio 里量的冲刺极限（4×4 平台，Studio 里的移动距离 = 前沿到前沿）：
--   往高跳 23 格 / 高 8，平跳 29 格（最最最极限 24 / 9、30）。普通跳用 75%~85%。
-- 下面的坐标是平台中心 (x, z) 和顶面高度。4×4 平台：中心距 = 空隙 + 4。
---------------------------------------------------------------------------
local function P4(name: string, x: number, z: number, top: number, attrs: { [string]: any }?)
	return P(name, x - 2, x + 2, top, z - 2, z + 2, attrs)
end

-- 撤离室（两种机关共用）：z 118~158，x 48~112；大门在 x 72~88
local function exitRoomParts(walls: { any }, blocks: { any }, labels: { any })
	table.insert(walls, { x0 = 48, x1 = 72, z0 = 126, z1 = 128, y1 = 20 })
	table.insert(walls, { x0 = 88, x1 = 112, z0 = 126, z1 = 128, y1 = 20 })
	table.insert(blocks, B("GateTop", "Wall", 72, 88, 12, 20, 126, 128))
	table.insert(walls, { x0 = 48, x1 = 50, z0 = 128, z1 = 158, y1 = 20 })
	table.insert(walls, { x0 = 110, x1 = 112, z0 = 128, z1 = 158, y1 = 20 })
	table.insert(blocks, B("ExitRoof", "Wall", 48, 112, 20, 22, 126, 158))
	table.insert(labels, T(80, 16, 124, "额外撤离点", "解开这里的机关，大门才会打开"))
end

local function exitBlock(id: string, name: string, kind: string): any
	local walls, blocks, labels = {}, {}, {}
	exitRoomParts(walls, blocks, labels)
	return {
		id = id,
		name = name,
		W = 160,
		D = 160,
		H = 60,
		weight = 0,
		highValue = false,
		exit = kind,
		connectors = {
			{ id = name .. " 南门", type = "door", face = "S", c = 80, y = 0 },
			{ id = name .. " 西门", type = "door", face = "W", c = 60, y = 0 },
			{ id = name .. " 东门", type = "door", face = "E", c = 60, y = 0 },
		},
		walls = walls,
		blocks = blocks,
		shapes = {},
		beams = {},
		pits = {},
		seesaws = {},
		loot = {},
		labels = labels,
		gate = { a = Vector3.new(72, 0, 126), b = Vector3.new(88, 12, 128) },
		deposit = { a = Vector3.new(56, 0, 140), b = Vector3.new(68, 10, 152) },
		heal = Vector3.new(102, 0, 136),
		rewardPos = Vector3.new(80, 0, 150),
	}
end

-- 拉杆机关：中间一个大紫雾坑（平台坑），坑里 4 根柱子上各有一个拉杆。
-- 按南边坑沿上的按钮，坑里的平台浮上来 35 秒（面板可调），平台之间没有明显路线，中间有隔墙挡视线；
-- 拉满 4 个，大门打开。至少一跳是极限跳（L2 → L4 平跳 29）。
do
	local r = exitBlock("ExitLever", "拉杆撤离点", "lever")
	r.pits = { { x0 = 20, x1 = 140, z0 = 40, z1 = 116, depth = 22, kind = "climb", seed = 3, fixedDepth = true } }
	local b = r.blocks
	-- 坑里的隔墙（从坑底一直到坑沿上 20，挡视线）
	table.insert(b, B("Divider1", "Wall", 75, 77, -22, 20, 50, 100))
	table.insert(b, B("Divider2", "Wall", 100, 124, -22, 20, 88, 90))
	-- 4 根柱子（拉杆在柱顶）
	local function pillar(n: string, x: number, z: number, top: number)
		table.insert(b, B(n, "Platform", x - 2, x + 2, -22, top, z - 2, z + 2))
	end
	pillar("LeverPillar1", 34, 74, 6)
	pillar("LeverPillar2", 92, 110, 16)
	pillar("LeverPillar3", 130, 104, 10)
	pillar("LeverPillar4", 130, 75, 10)
	r.levers = { Vector3.new(34, 6, 74), Vector3.new(92, 16, 110), Vector3.new(130, 10, 104), Vector3.new(130, 10, 75) }
	-- 会浮上来的平台（平时沉在坑底下面看不见）。括号里是中心距
	local R = { Riser = true }
	table.insert(b, P4("Riser1", 34, 56, 2, R)) -- 坑沿 → R1：空隙 14，升 2
	-- R1 → 柱1：18，升 4
	table.insert(b, P4("Riser2", 54, 76, 8, R)) -- 柱1 → R2：20，升 2
	table.insert(b, P4("Riser3", 54, 96, 10, R)) -- R2 → R3：20，升 2（隔墙挡着东边）
	table.insert(b, P4("Riser4", 70, 110, 12, R)) -- R3 → R4：斜跳 21
	-- R4 → 柱2：22，升 4
	table.insert(b, P4("Riser5", 112, 108, 12, R)) -- 柱2 → R5：20，降 4
	-- R5 → 柱3：18；柱3 → 柱4：平跳 29（极限，隔墙后面才看得到柱4）
	table.insert(b, P4("Riser6", 128, 52, 4, R)) -- 柱4 → R6：23，降 6；R6 → 坑沿：空隙 10
	r.button = Vector3.new(80, 0, 34)
	table.insert(r.labels, T(80, 8, 30, "拉杆机关", "按 E 开始：坑里的平台浮上来 35 秒，拉下 4 个拉杆"))
	Rooms.ExitLever = r
end

-- 指定物资交付：按按钮后，房间里刷出 12 件东西，其中 3 件是指定的那种；
-- 把指定的那种全部交到交付台，每交一件倒计时重置并变短（20 → 15 → 10 秒）。
do
	local r = exitBlock("ExitDelivery", "交付撤离点", "delivery")
	r.H = 40
	local b = r.blocks
	-- 挡视线的墙
	table.insert(r.walls, { x0 = 30, x1 = 32, z0 = 40, z1 = 72, y1 = 12 })
	table.insert(r.walls, { x0 = 128, x1 = 130, z0 = 46, z1 = 90, y1 = 12 })
	table.insert(r.walls, { x0 = 58, x1 = 102, z0 = 72, z1 = 74, y1 = 12 })
	table.insert(r.walls, { x0 = 14, x1 = 44, z0 = 96, z1 = 98, y1 = 10 })
	-- 简单平台跳跃：西边一串、东边一串、中间一座小塔
	table.insert(b, P4("W1", 16, 80, 4))
	table.insert(b, P4("W2", 22, 100, 8))
	table.insert(b, P4("W3", 40, 110, 12))
	table.insert(b, P("WTop", 50, 62, 14, 104, 116))
	table.insert(b, P4("E1", 144, 30, 4))
	table.insert(b, P4("E2", 146, 50, 8))
	table.insert(b, P4("E3", 144, 70, 12))
	table.insert(b, P("ETop", 136, 152, 14, 82, 96))
	table.insert(b, P("Mid1", 76, 84, 5, 88, 96))
	table.insert(b, P("Mid2", 92, 100, 10, 100, 108))
	table.insert(b, P("Mid3", 74, 86, 14, 108, 116))
	r.spawns = {
		Vector3.new(16, 4, 80), Vector3.new(40, 12, 110), Vector3.new(56, 14, 110),
		Vector3.new(144, 4, 30), Vector3.new(144, 12, 70), Vector3.new(144, 14, 89),
		Vector3.new(80, 14, 112), Vector3.new(96, 10, 104), Vector3.new(80, 5, 92),
		Vector3.new(24, 0, 56), Vector3.new(138, 0, 60), Vector3.new(80, 0, 64),
		Vector3.new(36, 0, 104), Vector3.new(118, 0, 100), Vector3.new(10, 0, 20), Vector3.new(150, 0, 112),
	}
	r.button = Vector3.new(64, 0, 22)
	r.deliveryPad = { a = Vector3.new(90, 0, 16), b = Vector3.new(100, 8, 26) }
	table.insert(r.labels, T(80, 9, 12, "交付机关", "按 E 开始：把指定的物资全部交到交付台"))
	Rooms.ExitDelivery = r
end
---------------------------------------------------------------------------
-- 积木块 C「风之工厂」176×176，高 64（第 5 班起出现，难）
--   南边是一条长走廊，往北分三个区：
--   西：侧风沟——紫雾坑上的小平台（3×3、2×2），整片区域有往东吹的风，跳的时候要往西（逆风）瞄。
--        东边远处有一根高柱子，只有顺风才跳得到（物资）。
--   东：上升气流——节拍平台（两组轮流出现，消失前闪）爬到 12 高，走进气流柱被托到 40 高，在空中拐到高台上。
--   北：缩小平台——紫雾坑上一串平台，站上去就开始缩，2 秒缩没；中间几跳接近极限。
-- 跳跃距离按 Lydia 量的：平台挪动格数（中心距）平跳 29 极限，普通 22~25。
---------------------------------------------------------------------------
do
	local blocks, labels, loot = {}, {}, {}
	local function P2(name: string, x: number, z: number, top: number, w: number?, attrs: { [string]: any }?)
		local h = (w or 2) / 2
		return P(name, x - h, x + h, top, z - h, z + h, attrs)
	end
	local walls = {
		-- 南走廊北墙（三个口）
		Wl(0, 20, 16, 18),
		Wl(32, 140, 16, 18),
		Wl(152, 176, 16, 18),
		-- 西区和东区之间
		Wl(86, 88, 18, 100),
		-- 北区南墙（两个口）
		Wl(0, 6, 100, 102),
		Wl(18, 160, 100, 102),
		Wl(172, 176, 100, 102),
	}
	-- 西：侧风沟
	local WIND = 9 -- 往东吹，每秒推几格
	table.insert(blocks, B("SideWind", "Wind", 6, 80, -18, 30, 30, 90, { WindX = WIND, WindY = 0, WindZ = 0 }))
	table.insert(blocks, B("FanWall", "Wall", 2, 6, 2, 26, 40, 80, { Fan = true }))
	table.insert(blocks, P2("WindA", 30, 40, 2, 3))
	table.insert(blocks, P2("WindB", 20, 57, 4, 3)) -- 逆风斜跳
	table.insert(blocks, P2("WindC", 36, 72, 6, 2)) -- 2×2
	table.insert(blocks, P2("WindD", 24, 84, 6, 2)) -- 再逆风一跳到北边沿
	table.insert(blocks, B("WindTower", "Platform", 62, 66, -18, 9, 60, 64)) -- 从 WindC 顺风跳，中心距约 30，没有风跳不到
	table.insert(loot, L(64, 9, 62, true))
	table.insert(loot, L(30, 2, 40))
	table.insert(labels, T(43, 14, 24, "侧风沟", "风往东吹：往西瞄着跳"))
	-- 东：节拍平台 + 上升气流
	local function beat(name: string, x: number, z: number, top: number, g: number)
		table.insert(blocks, P2(name, x, z, top, 3, { BeatGroup = g, BeatGroups = 2, BeatPeriod = 1.6 }))
	end
	beat("Beat1", 98, 30, 3, 0)
	beat("Beat2", 108, 46, 6, 1)
	beat("Beat3", 98, 60, 9, 0)
	beat("Beat4", 110, 70, 12, 1)
	table.insert(blocks, P2("UpLedge", 120, 66, 12, 4))
	-- 气流柱：12 高以上把人往上托，到顶上 6 格会悬停（Hover），人可以在空中慢慢挪出去，落到旁边的高台上
	table.insert(blocks, B("Updraft", "Wind", 126, 138, 12, 48, 53, 65, { WindX = 0, WindY = 30, WindZ = 0, Hover = 6 }))
	table.insert(blocks, B("UpFan", "Wall", 126, 138, 0, 1, 53, 65, { Fan = true, FanUp = true }))
	table.insert(blocks, P("HighW", 112, 122, 40, 74, 88)) -- 离气流柱 4 格，悬停时往西北挪出去
	table.insert(blocks, P("HighE", 142, 152, 34, 52, 64)) -- 离气流柱 4 格，往东挪出去落 6~8 格
	table.insert(loot, L(117, 40, 81, true))
	table.insert(loot, L(147, 34, 58, true))
	table.insert(loot, L(120, 12, 66))
	table.insert(labels, T(130, 18, 30, "上升气流", "踩着节拍上去，走进气流柱，在空中拐到高台"))
	-- 北：缩小平台
	local SH = { Shrink = true }
	table.insert(blocks, P2("Shrink1", 30, 130, 2, 3, SH))
	table.insert(blocks, P2("Shrink2", 52, 141, 4, 3, SH))
	table.insert(blocks, P2("Shrink3", 75, 128, 6, 3, SH))
	table.insert(blocks, P2("Rest", 86, 158, 6, 2)) -- 唯一不会缩的小落脚点
	table.insert(blocks, P2("Shrink4", 99, 140, 8, 3, SH)) -- 中心距约 26（接近极限）
	table.insert(blocks, P2("Shrink5", 121, 151, 8, 3, SH))
	table.insert(blocks, P2("Shrink6", 141, 137, 10, 3, SH))
	-- 终点：紫雾中间的孤岛（四周都是雾，坑沿离它 8 格以上、低 12 格，只能从缩小平台跳过来）
	table.insert(blocks, B("NEnd", "Platform", 150, 162, -20, 12, 128, 144))
	table.insert(loot, L(156, 12, 136, true))
	table.insert(loot, L(86, 6, 158))
	table.insert(loot, L(10, 0, 172))
	table.insert(labels, T(88, 16, 112, "缩小平台", "站上去就开始缩：别停"))
	-- 走廊
	table.insert(loot, L(40, 0, 8))
	table.insert(loot, L(150, 0, 8))
	table.insert(labels, T(88, 10, 8, "风之工厂（难）", "西：侧风　东：上升气流　北：缩小平台"))

	Rooms.BlockC = {
		id = "BlockC",
		name = "风之工厂",
		W = 176,
		D = 176,
		H = 64,
		weight = 5,
		highValue = true,
		minShift = 5,
		style = "factory",
		connectors = {
			{ id = "C 南门", type = "door", face = "S", c = 88, y = 0 },
			{ id = "C 西门", type = "door", face = "W", c = 140, y = 0 },
			{ id = "C 东门", type = "door", face = "E", c = 40, y = 0 },
			{ id = "C 北管道", type = "vent", face = "N", c = 88, y = 0 },
		},
		walls = walls,
		blocks = blocks,
		shapes = {},
		beams = {},
		pits = {
			{ x0 = 6, x1 = 80, z0 = 30, z1 = 90, depth = 18, kind = "spring", pad = { x0 = 6, x1 = 12, z0 = 84, z1 = 90 }, fixedDepth = true },
			{ x0 = 20, x1 = 170, z0 = 110, z1 = 170, depth = 20, kind = "climb", fixedDepth = true },
		},
		seesaws = {},
		loot = loot,
		labels = labels,
	}
end

Rooms.Exits = { Rooms.ExitLever, Rooms.ExitDelivery }

Rooms.Pool = { Rooms.BlockA, Rooms.BlockB, Rooms.BlockC }

return Rooms
