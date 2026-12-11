--!strict
-- 机关赛道：在大厅东边，沿着一条地面走道过去。
--   1 螺旋上升：绕着中间的柱子一圈圈往上跳，平台是圆盘 / 五角星 / 球 / 十字 / 小方块
--   2 旋转棍子：圆盘上一根棍子在转，跳过去或者躲开
--   3 走钢丝：1 格宽，然后 0.6 格宽
--   4 闪烁消失：踩上去开始闪，越闪越快，然后消失，几秒后回来
--   5 记忆桥：每排三块只有一块是真的，每 5 秒真的会亮一下（绿色）
--   旁边地上：跷跷板解谜（把重箱子搬到高的那头，另一头翘起来，去新平台）
-- 全部机关都是单人能完成的。

local Course = require(script.Parent:WaitForChild("Course"))

local Course2 = {}

export type Block = { name: string, kind: string, a: Vector3, b: Vector3, attrs: { [string]: any }? }
export type Shape = { name: string, shape: string, top: Vector3, diameter: number, thick: number, attrs: { [string]: any }? }
export type Beam = { name: string, a: Vector3, b: Vector3, width: number }

local X = 200 -- 赛道中线
local blocks: { Block } = {}
local shapes: { Shape } = {}
local beams: { Beam } = {}

-- 弯弯绕绕的钢丝：沿 +Z 走，左右按正弦摆动；每个拐点放一个小圆盘把接缝补上
local function rope(name: string, z0: number, length: number, width: number, amp: number, waves: number, segs: number)
	local prev: Vector3? = nil
	for i = 0, segs do
		local t = i / segs
		local x = X + amp * math.sin(t * waves * 2 * math.pi)
		local pt = Vector3.new(x, 60, z0 + t * length)
		if prev then
			table.insert(beams, { name = name .. "_" .. i, a = prev, b = pt, width = width })
		end
		if i > 0 and i < segs then
			table.insert(shapes, { name = name .. "_J" .. i, shape = "Cylinder", top = pt, diameter = width + 0.5, thick = 1 })
		end
		prev = pt
	end
end
local labels: { { pos: Vector3, title: string, note: string } } = {}
local loot: { { pos: Vector3, high: boolean } } = {}
local routes: { any } = {}

local function add(name: string, kind: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, attrs: { [string]: any }?)
	table.insert(blocks, { name = name, kind = kind, a = Vector3.new(x0, y0, z0), b = Vector3.new(x1, y1, z1), attrs = attrs })
end
local function label(pos: Vector3, title: string, note: string)
	table.insert(labels, { pos = pos, title = title, note = note })
end

-- 走道：大厅东边 → 机关赛道起点
add("Walkway", "Floor", -90, X + 6, -2, 0, 26, 44)

-- 起点
for k = 1, 4 do
	add("C2Step" .. k, "Stair", X - 4, X + 4, 0, k, 42 + (k - 1) * 2, 44 + (k - 1) * 2)
end
add("C2Start", "Platform", X - 4, X + 4, 0, 4, 50, 62)
label(Vector3.new(X + 8, 10, 56), "机关赛道", "螺旋 → 旋转棍 → 钢丝 → 闪烁 → 记忆桥")

-- 1 螺旋上升
local SC = Vector3.new(X, 0, 92) -- 柱子中心
local R = 18
add("SpiralPillar", "Wall", SC.X - 7, SC.X + 7, 0, 58, SC.Z - 7, SC.Z + 7)
add("PillarTop", "Platform", SC.X - 7, SC.X + 7, 58, 60, SC.Z - 7, SC.Z + 7)
local kinds = { "Cylinder", "Star", "Ball", "Cross", "Block" }
local sizes = { Cylinder = 6, Star = 8, Ball = 6, Cross = 7, Block = 5 }
local spiralPts = {}
for k = 0, 15 do
	local phi = math.rad(k * 28)
	local y = 7 + 3.3 * k
	local pos = Vector3.new(SC.X + R * math.sin(phi), y, SC.Z - R * math.cos(phi))
	local shape = kinds[k % #kinds + 1]
	table.insert(shapes, { name = "Spiral" .. (k + 1), shape = shape, top = pos, diameter = sizes[shape], thick = 1.2 })
	table.insert(spiralPts, pos)
end
label(Vector3.new(SC.X + 12, 12, SC.Z - 26), "1 螺旋上升", "圆盘 / 星形 / 球 / 十字，绕柱子往上")
table.insert(loot, { pos = spiralPts[9], high = false })
-- 螺旋的自动测试：每块起跳点在本块中心往下一块方向 1.5 格
do
	local path = {}
	local function pt(v: Vector3, jump: boolean, stop: boolean)
		table.insert(path, { pos = Vector3.new(v.X, 0, v.Z), jump = jump, sprint = false, stop = stop })
	end
	for k = 1, #spiralPts - 1 do
		local a, b = spiralPts[k], spiralPts[k + 1]
		local dir = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
		pt(a + dir * 1.5, true, false)
		pt(b - dir * 0.8, false, true)
		pt(b, false, false)
	end
	table.insert(routes, {
		name = "机关赛道 1 螺旋上升",
		start = spiralPts[1],
		path = path,
		target = "Spiral16",
		expect = true,
		timeout = 45,
	})
end

-- 2 旋转棍子：圆盘直径 30，中间一根柱子，棍子离盘面 1~2.4 高，3.5 秒转一圈
local DC = Vector3.new(X, 60, SC.Z + 7 + 6 + 15) -- z = 120
table.insert(shapes, { name = "SweepDisc", shape = "Cylinder", top = DC, diameter = 30, thick = 2 })
add("SweepPost", "Wall", DC.X - 1, DC.X + 1, 60, 64, DC.Z - 1, DC.Z + 1)
add("SweepArm", "Hazard", DC.X - 0.6, DC.X + 0.6, 61, 62.4, DC.Z - 14.5, DC.Z - 1, {
	SpinCenterX = DC.X,
	SpinCenterZ = DC.Z,
	SpinPeriod = 3.5,
})
label(DC + Vector3.new(18, 6, 0), "2 旋转棍子", "被扫到会被打飞，跳过去")

-- 3 走钢丝
local z = DC.Z + 15 + 4
add("RopeStart", "Platform", X - 4, X + 4, 58, 60, z, z + 6)
local ropeStart = z
local rp = Course.returnPad(add, "C2a", X - 4, z + 3, 60)
label(rp, "回机关赛道", "朝赛道走上橙色垫子（别冲刺）")
z += 6
rope("Rope1", z, 40, 1, 4, 1, 10)
z += 40
add("RopeMid", "Platform", X - 4, X + 4, 58, 60, z, z + 6)
z += 6
rope("Rope2", z, 30, 0.7, 3, 1.5, 9)
z += 30
add("RopeEnd", "Platform", X - 4, X + 4, 58, 60, z, z + 8)
table.insert(loot, { pos = Vector3.new(X, 60, z + 4), high = true })
label(Vector3.new(X + 10, 66, ropeStart + 10), "3 走钢丝", "弯弯绕绕：1 格宽，后面 0.7 格")
z += 8

-- 4 闪烁消失平台：踩上去 1.6 秒后消失，3 秒后回来
local crumbleStart = z
for i = 1, 6 do
	z += 5
	add("Crumble" .. i, "Platform", X - 3, X + 3, 58, 60, z, z + 6, { Crumble = true })
	z += 6
end
label(Vector3.new(X + 8, 66, crumbleStart + 10), "4 闪烁平台", "踩上去会越闪越快然后消失，别停")
z += 5
add("CrumbleEnd", "Platform", X - 4, X + 4, 58, 60, z, z + 8)
local rp2 = Course.returnPad(add, "C2b", X - 4, z + 4, 60)
label(rp2, "回机关赛道", "朝赛道走上橙色垫子（别冲刺）")
z += 8

-- 5 记忆桥：6 排，每排 3 块（x = 192 / 200 / 208），只有一块是真的。真假在服务端随机。
local memoryStart = z
for row = 1, 6 do
	z += 4
	for col = 1, 3 do
		local cx = X + (col - 2) * 8
		add(string.format("Memory%d_%d", row, col), "Platform", cx - 3, cx + 3, 58, 60, z, z + 6, { MemoryRow = row, MemoryCol = col })
	end
	z += 6
end
label(Vector3.new(X + 14, 66, memoryStart + 10), "5 记忆桥", "每 5 秒真的平台会亮绿，记住再跳")
z += 4
add("C2Goal", "Platform", X - 6, X + 6, 58, 60, z, z + 12)
table.insert(loot, { pos = Vector3.new(X, 60, z + 6), high = true })
label(Vector3.new(X + 10, 66, z + 6), "机关赛道终点", "往右边跳下去，落在橙色垫子上不掉血")
-- 终点旁边地上的大弹簧垫（安全下来）
add("SafeDrop", "Bounce", X + 8, X + 24, 0, 0.6, z, z + 12)
z += 12

-- 跷跷板解谜（在走道和机关赛道东边的地上）
local SS = { pivot = Vector3.new(262, 5.5, 84), half = 18, width = 6, tilt = math.rad(17.8) }
add("SeesawBase", "Wall", 260, 264, 0, 5, 82, 86)
add("SeesawLedge", "Platform", 256, 268, 0, 16, 104, 122)
table.insert(loot, { pos = Vector3.new(262, 16, 114), high = true })
label(Vector3.new(262, 14, 70), "跷跷板", "把重箱子搬到翘起来的那头，另一头就会翘起来")
label(Vector3.new(262, 24, 113), "新区域", "")

-- 机关赛道下面的地上也有物资
for i, zz in { 110, 180, 260, 330 } do
	table.insert(loot, { pos = Vector3.new(i % 2 == 0 and 175 or 225, 0, zz), high = i == 2 })
end

Course2.Blocks = blocks
Course2.Shapes = shapes
Course2.Beams = beams
Course2.Labels = labels
Course2.Loot = loot
Course2.Routes = routes
Course2.End = z
Course2.Seesaw = SS
Course2.HeavyBoxStart = Vector3.new(250, 0, 70)
-- 重箱子只能在这个范围里（防呆）：带出去就消失，回到原处
Course2.HeavyZone = { a = Vector3.new(236, 0, 56), b = Vector3.new(286, 30, 126) }

return Course2
