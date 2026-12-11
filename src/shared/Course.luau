--!strict
-- 长赛道：一条连续的平台跳跃路线，用来感受手感。
-- 从房间 A 门口的大厅往 +Z 方向一直跳到终点。
-- 下面是一大片地面（坠落区）：掉下去扣血、捡得到别的物资，旁边有楼梯走回赛道。
-- 尺寸按 Lydia 调好的手感：实际能上的高度约 8；算上身体宽度和土狼时间，走路能过的缺口约 17.5，冲刺约 27（冲刺速度 30，已用实测核对）。
-- 「极限」段故意贴着上限放（约 90%），用来测「差一点」的感觉。

local Course = {}

export type Block = { name: string, kind: string, a: Vector3, b: Vector3, attrs: { [string]: any }? }

local X0 = -120 -- 赛道中线
local blocks: { Block } = {}
local labels: { { pos: Vector3, title: string, note: string } } = {}
local loot: { { pos: Vector3, high: boolean } } = {}
local routes: { any } = {}

local function add(name: string, kind: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, attrs: { [string]: any }?)
	table.insert(blocks, {
		name = name,
		kind = kind,
		a = Vector3.new(x0, y0, z0),
		b = Vector3.new(x1, y1, z1),
		attrs = attrs,
	})
end

-- 平台记录（给自动测试生成路线）
type Plat = { name: string, cx: number, cz: number, hx: number, hz: number, top: number, z1: number, spring: boolean? }
local plats: { Plat } = {}
local cursor = 0 -- 上一个平台远端的 Z
local prevTop = 0
local count = 0

-- 往前放一个悬空平台：gap = 和上一个平台远端的距离，depth = Z 方向长度
local function plat(depth: number, top: number, gap: number, opts: { w: number?, xoff: number?, name: string?, solid: boolean?, attrs: { [string]: any }? }?): Plat
	local o = opts or {}
	count += 1
	local w = o.w or 8
	local cx = X0 + (o.xoff or 0)
	local z0 = cursor + gap
	local z1 = z0 + depth
	local name = o.name or ("C" .. count)
	local y0 = o.solid and 0 or (top - 2)
	add(name, "Platform", cx - w / 2, cx + w / 2, y0, top, z0, z1, o.attrs)
	cursor = z1
	prevTop = top
	local p = { name = name, cx = cx, cz = (z0 + z1) / 2, hx = w / 2, hz = depth / 2, top = top, z1 = z1 }
	table.insert(plats, p)
	return p
end

local function label(p: Plat, title: string, note: string)
	table.insert(labels, { pos = Vector3.new(p.cx + p.hx + 3, p.top + 6, p.cz), title = title, note = note })
end

local function lootOn(p: Plat, high: boolean)
	table.insert(loot, { pos = Vector3.new(p.cx, p.top, p.cz), high = high })
end

-- 从坠落区回赛道：地上一个弹簧垫 + 平台左侧伸出的一块「回程台」。
-- 朝平台方向（+X）走上弹簧垫，弹起后继续按前，就会落在回程台上。
-- 弹起高度 = 平台高 + 6；回程台的位置按走路速度 18 算出的落点区间放。
local WALK = 18
local G = 2 * 7 / (0.36 * 0.36)
function Course.returnPad(addFn: (string, string, number, number, number, number, number, number, { [string]: any }?) -> (), tag: string, edgeX: number, zc: number, top: number): Vector3
	local h = top + 6
	local v = math.sqrt(2 * G * h)
	local disc = math.sqrt(v * v - 2 * G * top)
	local tUp = (v - disc) / G
	local tDown = (v + disc) / G
	local ledgeLen = WALK * (tDown - tUp) + 2
	local l0 = edgeX - ledgeLen
	local padFar = l0 - WALK * tUp - 1 + 6
	addFn("ReturnLedge" .. tag, "Platform", l0, edgeX, top - 2, top, zc - 3, zc + 3)
	addFn("ReturnPad" .. tag, "Bounce", padFar - 6, padFar, 0, 0.6, zc - 3, zc + 3, { BounceHeight = h })
	return Vector3.new(padFar - 3, 5, zc)
end

local stairCount = 0
local function returnStair(p: Plat)
	stairCount += 1
	local pos = Course.returnPad(add, tostring(stairCount), p.cx - p.hx, p.cz, p.top)
	table.insert(labels, { pos = pos, title = "回赛道", note = "朝赛道走上橙色垫子（别冲刺）" })
end

-- 一段的自动测试路线：从这段第一个平台中间出发，依次跳到最后一个平台
-- walkOnly：不按跳，只往前走（弹簧垫段）
local function sectionRoute(name: string, first: number, last: number, sprint: boolean, walkOnly: boolean?)
	local path = {}
	for i = first + 1, last do
		local a = plats[i - 1]
		local b = plats[i]
		local dx, dz = b.cx - a.cx, b.cz - a.cz
		local len = math.sqrt(dx * dx + dz * dz)
		local ux, uz = dx / len, dz / len
		-- 沿方向走到 A 的边缘前 0.3 起跳
		local t = math.min(math.abs(ux) > 1e-3 and a.hx / math.abs(ux) or math.huge, math.abs(uz) > 1e-3 and a.hz / math.abs(uz) or math.huge)
		local jx, jz = a.cx + ux * (t - 0.3), a.cz + uz * (t - 0.3)
		-- 有弹簧垫的平台靠弹；往下走的直接走下去；其余在边缘起跳
		if not walkOnly and not a.spring and b.top >= a.top - 2 then
			table.insert(path, { pos = Vector3.new(jx, 0, jz), jump = true, sprint = sprint, stop = false })
		end
		if b.hx <= 2 or b.hz <= 2 then
			-- 小平台：过了中心前 0.5 就松开方向
			table.insert(path, { pos = Vector3.new(b.cx - ux * 0.5, 0, b.cz - uz * 0.5), jump = false, sprint = false, stop = true })
		end
		table.insert(path, { pos = Vector3.new(b.cx, 0, b.cz), jump = false, sprint = sprint, stop = false })
	end
	local s = plats[first]
	table.insert(routes, {
		name = "长赛道 " .. name,
		start = Vector3.new(s.cx, s.top, s.cz),
		path = path,
		target = plats[last].name,
		expect = true,
		timeout = 4 + 2.5 * (last - first),
	})
end

-- 起点：从大厅走 4 级台阶上来
for k = 1, 4 do
	add("StartStep" .. k, "Stair", X0 - 4, X0 + 4, 0, k, 36 + (k - 1) * 2, 38 + (k - 1) * 2)
end
cursor = 44
local start = plat(12, 4, 0, { name = "CourseStart", solid = true })
label(start, "长赛道起点", "离开这块平台开始计时")

-- 1 热身
local s1 = #plats
plat(8, 4, 6)
plat(8, 6, 6)
plat(8, 8, 7)
plat(8, 8, 8)
label(plats[s1 + 1], "1 热身", "缺口 6~8")
sectionRoute("1 热身", s1, #plats, false)

-- 2 上台阶
local s2 = #plats
plat(8, 11, 4)
plat(8, 14, 4)
plat(8, 17, 5)
plat(8, 20, 5)
plat(10, 24, 4)
label(plats[s2 + 1], "2 上台阶", "每级 +3~4")
sectionRoute("2 上台阶", s2, #plats, false)

-- 3 走路远跳（越来越远，最后两个贴近极限）
local s3 = #plats
returnStair(plats[s3])
plat(8, 24, 12)
plat(8, 24, 14)
local p13 = plat(8, 24, 15.5)
local p14 = plat(8, 24, 16.5)
plat(10, 24, 10)
label(plats[s3 + 1], "3 走路远跳", "缺口 12 / 14 / 15.5 / 16.5（极限）")
label(p13, "缺口 15.5", "约 89%")
label(p14, "缺口 16.5", "约 94%，走路极限")
lootOn(p14, true)
sectionRoute("3 走路远跳", s3, #plats, false)

-- 4 弹簧垫
local s4 = #plats
local sp1 = plat(12, 24, 4)
add("Spring1", "Bounce", sp1.cx - 3, sp1.cx + 3, 24, 24.6, sp1.z1 - 6, sp1.z1)
sp1.spring = true
local up40 = plat(10, 40, 6)
lootOn(up40, false)
local sp2 = plat(12, 28, 4)
add("Spring2", "Bounce", sp2.cx - 3, sp2.cx + 3, 28, 28.6, sp2.z1 - 6, sp2.z1)
sp2.spring = true
plat(10, 40, 10)
label(sp1, "4 弹簧垫", "踩上去自动弹，继续按前")
label(sp2, "弹簧跨越", "缺口 10 + 高 12，只能靠弹")
sectionRoute("4 弹簧垫", s4, #plats, false)

-- 5 移动平台（客户端本地移动，见 Movers.client）
local s5 = #plats
returnStair(plats[s5])
local launch5 = plats[s5]
-- 左右移动：从中线左 8 到右 8，5 秒一个来回
local m1 = plat(8, 40, 6, { name = "Mover1", xoff = -8, attrs = { MoveAxis = "X", MoveDist = 16, MovePeriod = 5 } })
plat(8, 40, 6)
local r1 = plats[#plats]
-- 前后移动：离上一块 2 → 12，4 秒一个来回
local m2 = plat(8, 40, 2, { name = "Mover2", attrs = { MoveAxis = "Z", MoveDist = 10, MovePeriod = 4 } })
cursor += 10
plat(8, 40, 2)
-- 升降台：40 → 56，6 秒一个来回
local lift = plat(8, 40, 4, { name = "Lift1", attrs = { MoveAxis = "Y", MoveDist = 16, MovePeriod = 6 } })
local r3 = plat(10, 56, 4)
lootOn(r3, true)
label(m1, "5 移动平台", "左右 / 前后 / 升降，看准时机")
label(lift, "升降台", "到顶再跳过去")
local _ = launch5
local _ = r1
local _ = m2

-- 6 冲刺远跳（按住 Shift）
local s6 = #plats
plat(20, 48, 4)
returnStair(plats[#plats])
plat(20, 48, 20)
plat(20, 48, 23)
local p19 = plat(12, 48, 25)
lootOn(p19, true)
label(plats[s6 + 1], "6 冲刺远跳", "缺口 20 / 23 / 25（极限），按住 Shift")
label(p19, "缺口 25", "约 92%，冲刺极限")
sectionRoute("6 冲刺远跳", s6 + 1, #plats, true)

-- 7 小平台
local s7 = #plats
plat(4, 48, 6, { w = 4, xoff = 3 })
plat(4, 48, 6, { w = 4, xoff = -3 })
plat(4, 48, 6, { w = 4, xoff = 3 })
plat(3, 48, 5, { w = 3 })
local tiny = plat(3, 48, 5, { w = 3 })
lootOn(tiny, true)
plat(8, 48, 5)
label(plats[s7 + 1], "7 小平台", "4×4 和 3×3，落脚要准")
sectionRoute("7 小平台", s7, #plats, false)

-- 8 极限高台：+6.5 / +7 / +7.5
local s8 = #plats
returnStair(plats[s8])
plat(8, 54.5, 3)
plat(8, 61.5, 3)
local top69 = plat(8, 69, 3)
plat(8, 69, 4)
lootOn(top69, true)
label(plats[s8 + 1], "8 极限高台", "+6.5 / +7 / +7.5（极限）")
sectionRoute("8 极限高台", s8, #plats, false)

-- 9 跳下去落在弹簧垫上（不掉血），弹到终点
local s9 = #plats
local drop = plat(12, 30, 6)
add("Spring3", "Bounce", drop.cx - 4, drop.cx + 4, 30, 30.6, drop.z1 - 12, drop.z1)
drop.spring = true
local goal = plat(16, 40, 4, { name = "CourseGoal" })
lootOn(goal, false)
label(drop, "9 信仰之跃", "从 69 跳下去，落在弹簧垫上不掉血")
label(goal, "终点", "停表")
sectionRoute("9 信仰之跃", s9, #plats, false)

-- 坠落区地面 + 地上的物资
local zEnd = cursor + 24
add("FallZone", "Floor", -232, -60, -2, 0, 44, zEnd)
Course.FallZoneEnd = zEnd
for i, z in { 90, 170, 250, 330, 410 } do
	table.insert(loot, { pos = Vector3.new(i % 2 == 0 and -90 or -150, 0, z), high = i == 3 })
end

Course.Blocks = blocks
Course.Labels = labels
Course.Loot = loot
Course.Routes = routes
Course.Length = zEnd

-- 大厅（房间 A 门口那块地的两侧和后方）和交付点
Course.Hub = {
	{ name = "HubBack", a = Vector3.new(-150, -2, 26), b = Vector3.new(-90, 0, 44) },
	{ name = "HubWest", a = Vector3.new(-150, -2, 2), b = Vector3.new(-140, 0, 26) },
	{ name = "HubEast", a = Vector3.new(-100, -2, 2), b = Vector3.new(-90, 0, 26) },
}
-- 交付点：走进去就交付（只看 XZ 范围和高度）
Course.Deposit = { a = Vector3.new(-99, 0, 8), b = Vector3.new(-91, 10, 18) }

return Course
