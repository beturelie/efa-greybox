--!strict
-- 跳跃测试场的数据：每条跑道摆什么方块，以及自动测试怎么跳。
-- 服务端按这份数据生成场景，客户端的自动测试按这份数据跑。
-- 前进方向是 -Z。每条跑道宽 16，间隔 24。

local TestField = {}

export type Block = { name: string, kind: string, a: Vector3, b: Vector3 }
export type Case = {
	name: string,
	start: Vector3, -- 脚下地面的点
	sprint: boolean,
	jumpAt: { number }, -- 角色 Z 坐标小于等于这些值时依次按跳
	landAt: { number }?, -- 第 i 跳在空中过了这个 Z 就松开前进（防止冲过小平台）
	holdJump: number?, -- 每次按跳按住多久（秒），默认一直按住到落地
	stopAt: number?, -- 角色 Z 小于等于这个值时松开前进
	target: string, -- 应该站到的模块名
	expect: boolean, -- 设计上应该能到吗
	timeout: number,
}
export type Lane = {
	id: string,
	label: string,
	note: string,
	x: number,
	blocks: { Block },
	cases: { Case },
}

local LANE_SPACING = 24
local HALF = 8 -- 跑道半宽

local function laneX(i: number): number
	return (i - 1) * LANE_SPACING
end

-- z0 靠近起点（数值大），z1 远（数值小）
local function blk(name: string, kind: string, x: number, halfW: number, z0: number, z1: number, y0: number, y1: number): Block
	return { name = name, kind = kind, a = Vector3.new(x - halfW, y0, z0), b = Vector3.new(x + halfW, y1, z1) }
end

-- 从地面走上去的楼梯：每级高 1、深 2
local function stairs(list: { Block }, x: number, zStart: number, steps: number)
	for k = 1, steps do
		local z0 = zStart - (k - 1) * 2
		table.insert(list, blk("Step" .. k, "Stair", x, HALF, z0, z0 - 2, 0, k))
	end
end

local lanes: { Lane } = {}

local function add(lane: Lane)
	table.insert(lanes, lane)
end

local function riseLane(i: number, h: number, label: string, note: string, expect: boolean)
	local x = laneX(i)
	add({
		id = string.format("Lane%02d", i),
		label = label,
		note = note,
		x = x,
		blocks = { blk("Target", h >= 10 and "Wall" or "Platform", x, HALF, -30, -42, 0, h) },
		cases = {
			{
				name = label,
				start = Vector3.new(x, 0, 0),
				sprint = false,
				jumpAt = { -27 },
				target = "Target",
				expect = expect,
				timeout = 3,
			},
		},
	})
end

local function gapLane(i: number, gap: number, label: string, note: string, cases: { { sprint: boolean, expect: boolean } })
	local x = laneX(i)
	local blocks = {}
	stairs(blocks, x, -6, 4)
	table.insert(blocks, blk("Launch", "Platform", x, HALF, -14, -30, 0, 4))
	table.insert(blocks, blk("Target", "Platform", x, HALF, -30 - gap, -30 - gap - 12, 0, 4))
	local cs = {}
	for _, c in cases do
		table.insert(cs, {
			name = label .. (c.sprint and "（冲刺）" or "（走路）"),
			start = Vector3.new(x, 4, -16),
			sprint = c.sprint,
			jumpAt = { -29.8 },
			target = "Target",
			expect = c.expect,
			timeout = 3,
		})
	end
	add({ id = string.format("Lane%02d", i), label = label, note = note, x = x, blocks = blocks, cases = cs })
end

-- 1 楼梯到二楼高度
do
	local x = laneX(1)
	local blocks = {}
	stairs(blocks, x, -6, 16)
	table.insert(blocks, blk("Target", "Platform", x, HALF, -38, -46, 0, 16))
	add({
		id = "Lane01",
		label = "楼梯 → 16",
		note = "主路，不用跳",
		x = x,
		blocks = blocks,
		cases = {
			{ name = "楼梯走到 16", start = Vector3.new(x, 0, 0), sprint = false, jumpAt = {}, target = "Target", expect = true, timeout = 6 },
		},
	})
end

-- 尺寸按 Lydia 调好的手感（跳高 7、到顶 0.36 秒、走 18、冲刺 30）算，并用她的实测核对过：
-- 实际能上的高度约 8（7 + 擦边 1）；算上身体宽度和土狼时间，走路能过的缺口约 17.5，冲刺约 27
riseLane(2, 4, "矮台 4", "轻松", true)
riseLane(3, 5.5, "中台 5.5", "轻松", true)
riseLane(4, 6.5, "高台 6.5", "要用心", true)
riseLane(5, 10, "墙 10", "上不去", false)

gapLane(6, 6, "缺口 6", "轻松", { { sprint = false, expect = true } })
gapLane(7, 14, "缺口 14", "要用心", { { sprint = false, expect = true } })
gapLane(8, 21, "冲刺缺口 21", "必须冲刺", { { sprint = true, expect = true }, { sprint = false, expect = false } })
gapLane(9, 31, "缺口 31", "过不去", { { sprint = true, expect = false } })

-- 10 弹跳垫到 16
do
	local x = laneX(10)
	add({
		id = "Lane10",
		label = "弹跳垫 → 16",
		note = "踩上去就弹",
		x = x,
		blocks = {
			blk("BouncePad", "Bounce", x, 3, -18, -24, 0, 0.6),
			blk("Target", "Platform", x, HALF, -24, -36, 0, 16),
		},
		cases = {
			{ name = "弹跳垫上 16", start = Vector3.new(x, 0, 0), sprint = false, jumpAt = {}, target = "Target", expect = true, timeout = 5 },
		},
	})
end

-- 11 标准平台连跳（8×8，缺口 6）
do
	local x = laneX(11)
	local blocks = {}
	stairs(blocks, x, -6, 4)
	table.insert(blocks, blk("Launch", "Platform", x, HALF, -14, -20, 0, 4))
	table.insert(blocks, blk("P1", "Platform", x, 4, -26, -34, 0, 4))
	table.insert(blocks, blk("P2", "Platform", x, 4, -40, -48, 0, 4))
	table.insert(blocks, blk("P3", "Platform", x, 4, -54, -62, 0, 4))
	table.insert(blocks, blk("Target", "Platform", x, HALF, -68, -80, 0, 4))
	add({
		id = "Lane11",
		label = "平台连跳 8×8",
		note = "缺口 6，轻松",
		x = x,
		blocks = blocks,
		cases = {
			{
				name = "平台连跳 8×8",
				start = Vector3.new(x, 4, -15),
				sprint = false,
				jumpAt = { -19.3, -33.3, -47.3, -61.3 },
				landAt = { -30, -44, -58, -72 },
				target = "Target",
				expect = true,
				timeout = 6,
			},
		},
	})
end

-- 12 小平台 4×4，要收着跳
do
	local x = laneX(12)
	local blocks = {}
	stairs(blocks, x, -6, 4)
	table.insert(blocks, blk("Launch", "Platform", x, HALF, -14, -20, 0, 4))
	table.insert(blocks, blk("Target", "Platform", x, 2, -24, -28, 0, 4))
	add({
		id = "Lane12",
		label = "小平台 4×4",
		note = "缺口 4，落脚要准",
		x = x,
		blocks = blocks,
		cases = {
			{
				name = "小平台 4×4",
				start = Vector3.new(x, 4, -15),
				sprint = false,
				jumpAt = { -19.3 },
				stopAt = -25,
				target = "Target",
				expect = true,
				timeout = 3,
			},
		},
	})
end

-- 13 台阶式连跳 4 → 8 → 12 → 16
do
	local x = laneX(13)
	add({
		id = "Lane13",
		label = "台阶连跳 → 16",
		note = "每级高 4、缺口 4",
		x = x,
		blocks = {
			blk("B1", "Platform", x, 4, -20, -28, 0, 4),
			blk("B2", "Platform", x, 4, -32, -40, 0, 8),
			blk("B3", "Platform", x, 4, -44, -52, 0, 12),
			blk("Target", "Platform", x, 4, -56, -64, 0, 16),
		},
		cases = {
			{
				name = "台阶连跳到 16",
				start = Vector3.new(x, 0, 0),
				sprint = false,
				jumpAt = { -17, -27.3, -39.3, -51.3 },
				landAt = { -24, -36, -48, -60 },
				target = "Target",
				expect = true,
				timeout = 6,
			},
		},
	})
end

TestField.Lanes = lanes
TestField.Width = laneX(#lanes) + 2 * LANE_SPACING
TestField.CenterX = laneX(#lanes) / 2

return TestField
