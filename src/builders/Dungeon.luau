--!strict
-- 积木地图生成器：从起点开始，把积木块一块一块接上去。
-- 规则（Lydia 定的）：
--   门、管道：同类型、同高度、朝向相对才能接。天花板口 ↔ 地板口：积木块上下叠。
--   一个接口只接一次；同一种积木块可以出现多次。积木块直接贴着接，没有额外走廊。
--   会和已有积木块（立体地看）重叠的就跳过。没接上的接口封成墙 / 封成地板天花板。
--   所有积木块都从起点长出去，所以一定都能走到。
--   积木块数量 = 1 + 班次（至少 2）；高价值积木块的出现概率随班次变高。
--   起点正上方留空（下一层滑梯要从那里穿过来）。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Blocks = require(Shared:WaitForChild("Blocks"))
local Rooms = require(Shared:WaitForChild("Rooms"))
local Slide = require(Shared:WaitForChild("Slide"))
local SeesawRig = require(Shared:WaitForChild("SeesawRig"))
local FogPit = require(Shared:WaitForChild("FogPit"))
local Config = require(Shared:WaitForChild("Config"))
local CustomBlocks = require(script.Parent:WaitForChild("CustomBlocks"))
local Decor = require(script.Parent:WaitForChild("Decor"))

local Dungeon = {}
Dungeon.OnlyCustom = false -- 面板「只用我搭的积木块生成」：随机地图里只放 Lydia 自己搭的积木块

Dungeon.Origin = Vector3.new(0, 0, 4000) -- 离其他测试区很远
Dungeon.MaxRooms = 8
Dungeon.FlowerChance = 0.75 -- 有蓝花引路的地图比例
Dungeon.PitShallowMin, Dungeon.PitDeepMax = 0.7, 1.4 -- 紫雾坑深度在设计深度的 70%~140% 之间随机
local WALL = Rooms.Wall
local STACK_MAX = 150 -- 叠起来最高到地面以上多少（再高会碰到上一层）

local FACE_N: { [string]: Vector3 } = {
	S = Vector3.new(0, 0, -1),
	N = Vector3.new(0, 0, 1),
	W = Vector3.new(-1, 0, 0),
	E = Vector3.new(1, 0, 0),
	U = Vector3.new(0, 1, 0),
	D = Vector3.new(0, -1, 0),
}

-- 和 CFrame.Angles(0, k*90°, 0) 一致的旋转
local function rot(k: number, v: Vector3): Vector3
	k %= 4
	if k == 0 then
		return v
	elseif k == 1 then
		return Vector3.new(v.Z, v.Y, -v.X)
	elseif k == 2 then
		return Vector3.new(-v.X, v.Y, -v.Z)
	else
		return Vector3.new(-v.Z, v.Y, v.X)
	end
end

-- 接口在积木块局部坐标里的位置（墙面上洞口底部中点 / 天花板地板洞口中心）
local function connPoint(room: any, c: any): Vector3
	if c.face == "S" then
		return Vector3.new(c.c, c.y, 0)
	elseif c.face == "N" then
		return Vector3.new(c.c, c.y, room.D)
	elseif c.face == "W" then
		return Vector3.new(0, c.y, c.c)
	elseif c.face == "E" then
		return Vector3.new(room.W, c.y, c.c)
	elseif c.face == "U" then
		return Vector3.new(c.c, room.H, c.c2)
	else
		return Vector3.new(c.c, 0, c.c2)
	end
end

type Box = { lo: Vector3, hi: Vector3 }
type Placed = {
	room: any,
	k: number,
	t: Vector3, -- 世界坐标里积木块局部原点的位置
	lo: Vector3, -- 主体（不含坑）
	hi: Vector3,
	boxes: { Box },
	links: { [string]: { other: Placed, conn: any } },
	index: number,
	depth: number,
}

local function toWorld(p: { k: number, t: Vector3 }, v: Vector3): Vector3
	return p.t + rot(p.k, v)
end

local function worldRect(k: number, t: Vector3, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number): Box
	local a = t + rot(k, Vector3.new(x0, y0, z0))
	local b = t + rot(k, Vector3.new(x1, y1, z1))
	return { lo = a:Min(b), hi = a:Max(b) }
end

-- 一个积木块占的立体空间：主体 + 每个坑
local function roomBoxes(room: any, k: number, t: Vector3): (Box, { Box })
	local main = worldRect(k, t, 0, room.W, -2, room.H + 2, 0, room.D)
	local list = { main }
	for _, pit in room.pits do
		local maxDepth = pit.fixedDepth and pit.depth or math.ceil(pit.depth * Dungeon.PitDeepMax)
		table.insert(list, worldRect(k, t, pit.x0 - 2, pit.x1 + 2, -maxDepth - 2, 0, pit.z0 - 2, pit.z1 + 2))
	end
	return main, list
end

local function boxesOverlap(a: Box, b: Box): boolean
	local s, sy = 0.5, 4.1 -- 每个盒子上下各多留了 2，所以叠起来的两层正好差 4
	return a.lo.X + s < b.hi.X and a.hi.X - s > b.lo.X and a.lo.Z + s < b.hi.Z and a.hi.Z - s > b.lo.Z and a.lo.Y + sy < b.hi.Y and a.hi.Y - sy > b.lo.Y
end

local function collides(list: { Box }, taken: { Box }): boolean
	for _, a in list do
		for _, b in taken do
			if boxesOverlap(a, b) then
				return true
			end
		end
	end
	return false
end

local function shuffle<T>(t: { T }): { T }
	local out = table.clone(t)
	for i = #out, 2, -1 do
		local j = math.random(1, i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

local function pickRoomTypes(shift: number): { any }
	-- 按权重排一个尝试顺序：高价值积木块权重 × (1 + 0.5 × (班次 - 1))
	local pool = {}
	local total = 0
	local hasCustom = false
	for _, r in Rooms.Pool do
		if r.template then
			hasCustom = true
		end
	end
	for _, r in Rooms.Pool do
		if Dungeon.OnlyCustom and hasCustom and not r.template then
			continue
		end
		if (r.minShift or 1) > shift then
			continue
		end
		local w = r.weight * (r.highValue and (1 + 0.5 * (shift - 1)) or 1)
		table.insert(pool, { r = r, w = w })
		total += w
	end
	local order = {}
	while #pool > 0 do
		local x = math.random() * total
		local idx = #pool
		for i, e in pool do
			x -= e.w
			if x <= 0 then
				idx = i
				break
			end
		end
		table.insert(order, pool[idx].r)
		total -= pool[idx].w
		table.remove(pool, idx)
	end
	return order
end

local function compatible(a: any, b: any): boolean
	if a.type ~= b.type then
		return false
	end
	if a.type == "hatch" then
		return a.face ~= b.face
	end
	return a.y == b.y
end

-- 通风管道：从一个积木块墙上的管道口往外伸，穿过积木块之间的空白区域，可能拐 0~2 个弯，
-- 接到远处另一个积木块的管道口。管道按 4×4 的格子走，总长 16~48。
local CELL = 4
export type Duct = { cells: { Vector3 }, y: number, startDir: Vector3, endDir: Vector3, loot: Vector3? }

local function turn(d: Vector3, left: boolean): Vector3
	-- 水平方向左转 / 右转 90°
	if left then
		return Vector3.new(d.Z, 0, -d.X)
	end
	return Vector3.new(-d.Z, 0, d.X)
end

-- 随机一条管道路线：返回格子中心列表、最后的方向
local function randomDuctPath(wp: Vector3, dir: Vector3): ({ Vector3 }, Vector3, Vector3?)
	local n = math.random(4, 12) -- 格子数 → 长 16~48
	local bends = math.random(0, 2)
	if n < 6 then
		bends = math.min(bends, 1)
	end
	local legs: { number }
	if bends == 0 then
		legs = { n }
	elseif bends == 1 then
		local a = math.random(2, n - 2)
		legs = { a, n - a }
	else
		local a = math.random(2, n - 4)
		local b = math.random(2, n - a - 2)
		legs = { a, b, n - a - b }
	end
	local left = math.random() < 0.5
	local cells = {}
	local d = dir
	local cur = wp + dir * (CELL / 2) -- 第一个格子的中心
	local bendCell: Vector3? = nil
	for li, len in legs do
		if li == 2 then
			d = turn(dir, left)
		elseif li == 3 then
			d = dir -- 之字形：转回原来的方向
		end
		for k = 1, len do
			if li > 1 and k == 1 then
				cur += d * CELL
				bendCell = bendCell or cells[#cells]
			elseif not (li == 1 and k == 1) then
				cur += d * CELL
			end
			table.insert(cells, cur)
		end
	end
	return cells, d, bendCell
end

local function ductBoxes(cells: { Vector3 }, y: number): { Box }
	local out = {}
	local h = CELL / 2 + 0.5 -- 管壁 1 厚，这里只算半格，免得和两头的积木块墙重叠
	for _, c in cells do
		table.insert(out, { lo = Vector3.new(c.X - h, y - 3, c.Z - h), hi = Vector3.new(c.X + h, y + Rooms.VentH + 3, c.Z + h) })
	end
	return out
end

-- 生成布局（只算位置，不建模型）
function Dungeon.layout(shift: number, origin: Vector3): ({ Placed }, { Duct })
	local target = math.clamp(1 + shift, 2, Dungeon.MaxRooms) -- 时间固定 10 分钟，积木块数量也封顶
	local start: Placed = {
		room = Rooms.Start,
		k = 0,
		t = origin,
		lo = Vector3.zero,
		hi = Vector3.zero,
		boxes = {},
		links = {},
		index = 1,
		depth = 0,
	}
	local sMain, sList = roomBoxes(Rooms.Start, 0, origin)
	start.lo, start.hi, start.boxes = sMain.lo, sMain.hi, sList
	local placed = { start }
	local taken: { Box } = table.clone(sList)
	-- 起点正上方留空（下一层的滑梯从上面穿下来）
	table.insert(taken, { lo = Vector3.new(sMain.lo.X, origin.Y + Rooms.Start.H + 2.5, sMain.lo.Z), hi = Vector3.new(sMain.hi.X, origin.Y + 400, sMain.hi.Z) })

	type Open = { p: Placed, c: any }
	local open: { Open } = {}
	for _, c in Rooms.Start.connectors do
		table.insert(open, { p = start, c = c })
	end

	local ducts: { Duct } = {}
	local tries = 0
	while #placed - 1 < target and #open > 0 and tries < 400 do
		tries += 1
		local oi = math.random(1, #open)
		local o = open[oi]
		local wp0 = toWorld(o.p, connPoint(o.p.room, o.c))
		local wn0 = rot(o.p.k, FACE_N[o.c.face])
		local done = false
		-- 管道口：先随机一条管道路线（不能撞到已有的东西），新积木块接在管道另一头
		local attempts = o.c.type == "vent" and 6 or 1
		for _attempt = 1, attempts do
		local wp, wn = wp0, wn0
		local duct: Duct? = nil
		local dBoxes: { Box } = {}
		if o.c.type == "vent" then
			local cells, endDir, bendCell = randomDuctPath(wp0, wn0)
			dBoxes = ductBoxes(cells, wp0.Y)
			if collides(dBoxes, taken) then
				continue
			end
			local last = cells[#cells]
			wp = last + endDir * (CELL / 2)
			wn = endDir
			duct = { cells = cells, y = wp0.Y, startDir = wn0, endDir = endDir, loot = (bendCell and math.random() < 0.3) and bendCell or nil }
		end
		for _, room in pickRoomTypes(shift) do
			for _, c in shuffle(room.connectors) do
				if compatible(c, o.c) then
					for _, k in shuffle({ 0, 1, 2, 3 }) do
						local n = rot(k, FACE_N[c.face])
						if (n + wn).Magnitude < 0.01 then
							local t = wp - rot(k, connPoint(room, c))
							if t.Y >= origin.Y - 0.01 and t.Y + room.H <= origin.Y + STACK_MAX then
								local main, list = roomBoxes(room, k, t)
								if not collides(list, taken) and not collides(list, dBoxes) then
									local p: Placed = { room = room, k = k, t = t, lo = main.lo, hi = main.hi, boxes = list, links = {}, index = #placed + 1, depth = (o.p.depth or 0) + 1 }
									table.insert(placed, p)
									for _, b in list do
										table.insert(taken, b)
									end
									if duct then
										for _, b in dBoxes do
											table.insert(taken, b)
										end
										table.insert(ducts, duct)
									end
									p.links[c.id] = { other = o.p, conn = o.c }
									o.p.links[o.c.id] = { other = p, conn = c }
									for _, c2 in room.connectors do
										if c2 ~= c then
											table.insert(open, { p = p, c = c2 })
										end
									end
									done = true
									break
								end
							end
						end
					end
				end
				if done then
					break
				end
			end
			if done then
				break
			end
		end
		if done then
			break
		end
		end -- attempts
		-- 这个接口接好了，或者接不上任何积木块：从待选里拿掉（接不上的会封住）
		table.remove(open, oi)
	end

	-- 额外撤离点：接在还空着的门上，离起点至少隔一个积木块（父块深度 ≥ 1），尽量放最深处
	local want = shift >= 5 and 2 or 1
	local kinds = shuffle(table.clone(Rooms.Exits or {}))
	local cands: { Open } = {}
	for _, pp in placed do
		if (pp.depth or 0) >= 1 and not pp.room.exit then
			for _, c in pp.room.connectors do
				if c.type == "door" and not pp.links[c.id] and c.face ~= "U" and c.face ~= "D" then
					table.insert(cands, { p = pp, c = c })
				end
			end
		end
	end
	cands = shuffle(cands)
	table.sort(cands, function(a, b)
		return a.p.depth > b.p.depth
	end)
	local made = 0
	for ei = 1, want do
		local room = kinds[((ei - 1) % math.max(1, #kinds)) + 1]
		if not room then
			break
		end
		local ok = false
		for ci, o in cands do
			if not o.p.links[o.c.id] then
				local wp = toWorld(o.p, connPoint(o.p.room, o.c))
				local wn = rot(o.p.k, FACE_N[o.c.face])
				for _, c in shuffle(table.clone(room.connectors)) do
					if compatible(c, o.c) then
						for _, k in shuffle({ 0, 1, 2, 3 }) do
							local n = rot(k, FACE_N[c.face])
							if (n + wn).Magnitude < 0.01 then
								local t = wp - rot(k, connPoint(room, c))
								if t.Y >= origin.Y - 0.01 and t.Y + room.H <= origin.Y + STACK_MAX then
									local main, list = roomBoxes(room, k, t)
									if not collides(list, taken) then
										local p: Placed = { room = room, k = k, t = t, lo = main.lo, hi = main.hi, boxes = list, links = {}, index = #placed + 1, depth = o.p.depth + 1 }
										table.insert(placed, p)
										for _, b in list do
											table.insert(taken, b)
										end
										p.links[c.id] = { other = o.p, conn = o.c }
										o.p.links[o.c.id] = { other = p, conn = c }
										ok = true
										break
									end
								end
							end
						end
					end
					if ok then
						break
					end
				end
			end
			if ok then
				break
			end
		end
		if ok then
			made += 1
		end
	end

	-- 碰巧对上的接口也打通
	for i, a in placed do
		for j = i + 1, #placed do
			local b = placed[j]
			for _, ca in a.room.connectors do
				if not a.links[ca.id] then
					for _, cb in b.room.connectors do
						if not b.links[cb.id] and ca.type ~= "vent" and compatible(ca, cb) then
							local pa = toWorld(a, connPoint(a.room, ca))
							local pb = toWorld(b, connPoint(b.room, cb))
							local na = rot(a.k, FACE_N[ca.face])
							local nb = rot(b.k, FACE_N[cb.face])
							if (pa - pb).Magnitude < 0.1 and (na + nb).Magnitude < 0.01 then
								a.links[ca.id] = { other = b, conn = cb }
								b.links[cb.id] = { other = a, conn = ca }
							end
						end
					end
				end
			end
		end
	end
	return placed, ducts
end

---------------------------------------------------------------------------
-- 建模型
---------------------------------------------------------------------------

local function label(parent: Instance, pos: Vector3, title: string, note: string, dist: number?)
	local anchor = Instance.new("Part")
	anchor.Name = "LabelAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(pos)
	anchor.Parent = parent
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(14, 3.5)
	gui.LightInfluence = 0
	gui.MaxDistance = dist or 120
	gui.Parent = anchor
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 0.6)
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.3
	t.Text = title
	t.Name = "Title"
	t.Parent = gui
	local n = Instance.new("TextLabel")
	n.BackgroundTransparency = 1
	n.Position = UDim2.fromScale(0, 0.6)
	n.Size = UDim2.fromScale(1, 0.4)
	n.TextScaled = true
	n.Font = Enum.Font.Gotham
	n.TextColor3 = Color3.fromRGB(235, 235, 235)
	n.TextStrokeTransparency = 0.4
	n.Text = note
	n.Name = "Note"
	n.Parent = gui
	return anchor
end

local function recolor(m: Instance, color: Color3, material: Enum.Material?, transparency: number?)
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Color = color
			if material then
				p.Material = material
			end
			if transparency then
				p.Transparency = transparency
				p.CastShadow = false
			end
		end
	end
end

type Rect = { x0: number, x1: number, z0: number, z1: number }

-- 矩形 [0,W]×[0,D] 去掉若干个洞，切成不重叠的小矩形
local function rectMinus(W: number, D: number, holes: { Rect }): { Rect }
	local xs, zs = { 0, W }, { 0, D }
	for _, h in holes do
		table.insert(xs, math.clamp(h.x0, 0, W))
		table.insert(xs, math.clamp(h.x1, 0, W))
		table.insert(zs, math.clamp(h.z0, 0, D))
		table.insert(zs, math.clamp(h.z1, 0, D))
	end
	table.sort(xs)
	table.sort(zs)
	local out = {}
	for j = 1, #zs - 1 do
		local z0, z1 = zs[j], zs[j + 1]
		if z1 - z0 > 0.01 then
			local runStart: number? = nil
			local function flush(xEnd: number)
				if runStart and xEnd - runStart > 0.01 then
					table.insert(out, { x0 = runStart, x1 = xEnd, z0 = z0, z1 = z1 })
				end
				runStart = nil
			end
			for i = 1, #xs - 1 do
				local x0, x1 = xs[i], xs[i + 1]
				if x1 - x0 > 0.01 then
					local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
					local inHole = false
					for _, h in holes do
						if cx > h.x0 and cx < h.x1 and cz > h.z0 and cz < h.z1 then
							inHole = true
							break
						end
					end
					if inHole then
						flush(x0)
					elseif not runStart then
						runStart = x0
					end
				end
			end
			flush(xs[#xs])
		end
	end
	return out
end

-- 一面墙：沿墙方向 0..len，高 0..H，按洞口切开
type Hole = { c0: number, c1: number, y0: number, y1: number }
local function buildWall(len: number, H: number, holes: { Hole }, place: (u0: number, u1: number, y0: number, y1: number, n: string) -> (), name: string)
	table.sort(holes, function(a, b)
		return a.c0 < b.c0
	end)
	local u = 0
	for i, h in holes do
		if h.c0 > u then
			place(u, h.c0, 0, H, name .. "_" .. i .. "a")
		end
		if h.y0 > 0 then
			place(h.c0, h.c1, 0, h.y0, name .. "_" .. i .. "b")
		end
		if h.y1 < H then
			place(h.c0, h.c1, h.y1, H, name .. "_" .. i .. "c")
		end
		u = h.c1
	end
	if u < len then
		place(u, len, 0, H, name .. "_end")
	end
end

-- 墙面局部坐标 (u 沿墙, d 往房间里, y) → 积木块局部坐标
local function faceToLocal(room: any, face: string, u: number, y: number, d: number): Vector3
	if face == "S" then
		return Vector3.new(u, y, d)
	elseif face == "N" then
		return Vector3.new(u, y, room.D - d)
	elseif face == "W" then
		return Vector3.new(d, y, u)
	else
		return Vector3.new(room.W - d, y, u)
	end
end

local function buildRoom(p: Placed, parent: Instance, leaveCorner: string)
	local room = p.room
	local W, D, H = room.W, room.D, room.H
	local model = Instance.new("Model")
	model.Name = string.format("%d_%s", p.index, room.id)
	model:SetAttribute("RoomId", room.id)
	model:SetAttribute("RoomName", room.name)
	model:SetAttribute("HighValue", room.highValue)

	-- 地板：扣掉坑、接上的地板口、起点的滑梯入口
	local floorHoles: { Rect } = {}
	for _, pit in room.pits do
		table.insert(floorHoles, { x0 = pit.x0, x1 = pit.x1, z0 = pit.z0, z1 = pit.z1 })
	end
	local ceilHoles: { Rect } = {}
	local hw = Rooms.HatchW / 2
	for _, c in room.connectors do
		if c.type == "hatch" and p.links[c.id] then
			local r = { x0 = c.c - hw, x1 = c.c + hw, z0 = c.c2 - hw, z1 = c.c2 + hw }
			if c.face == "D" then
				table.insert(floorHoles, r)
			else
				table.insert(ceilHoles, r)
			end
			local up = c.face == "U"
			local other = p.links[c.id].other.room.name
			label(model, Vector3.new(c.c, up and H - 3 or 3, c.c2), (up and "↑ " or "↓ ") .. other, up and "天花板口：爬上去" or "地板口：跳下去", 80)
		end
	end
	if room.isStart then
		local hx, hz = Slide.holeCenter(leaveCorner)
		local r = Slide.HoleHalf
		table.insert(floorHoles, { x0 = hx - r, x1 = hx + r, z0 = hz - r, z1 = hz + r })
		local lid = Blocks.box(model, "SlideHatch", "Floor", Vector3.new(hx - r, -0.4, hz - r), Vector3.new(hx + r, 0.15, hz + r))
		recolor(lid, Color3.fromRGB(110, 110, 125))
		label(model, Vector3.new(hx, 7, hz), "滑梯口", "达到指标后盖子打开，跳下去滑到下一层", 120)
	end
	for i, r in rectMinus(W, D, floorHoles) do
		Blocks.box(model, "Floor" .. i, "Floor", Vector3.new(r.x0, -2, r.z0), Vector3.new(r.x1, 0, r.z1))
	end

	-- 紫雾坑（弹簧垫坑 / 平台坑）
	for i, pit in room.pits do
		-- 每张地图的坑深都随机：有的深一点，有的浅一点（坑里有固定摆设的不变）
		local pp = table.clone(pit)
		if not pit.fixedDepth then
			pp.depth = math.floor(pit.depth * (Dungeon.PitShallowMin + math.random() * (Dungeon.PitDeepMax - Dungeon.PitShallowMin)) + 0.5)
			if pp.pad then
				pp.pad = table.clone(pit.pad)
			end
		end
		FogPit.build(model, pp, tostring(i))
	end

	-- 四面外墙，接上的门和管道开洞；接上的管道往房间里伸一段，真的像一条管道
	local holes: { [string]: { Hole } } = { S = {}, N = {}, W = {}, E = {} }
	for _, c in room.connectors do
		local link = p.links[c.id]
		if link and c.type ~= "hatch" then
			local w = c.type == "door" and Rooms.DoorW or Rooms.VentW
			local h = c.type == "door" and Rooms.DoorH or Rooms.VentH
			table.insert(holes[c.face], { c0 = c.c - w / 2, c1 = c.c + w / 2, y0 = c.y, y1 = c.y + h })
			local inward = -FACE_N[c.face]
			if c.type == "door" then
				label(model, connPoint(room, c) + inward * 3 + Vector3.new(0, h + 2.5, 0), "→ " .. link.other.room.name, "门", 60)
			else
				-- 墙里侧一圈黄框，标出管道口
				local u0, u1 = c.c - w / 2, c.c + w / 2
				local function frame(n: string, a: Vector3, bb: Vector3)
					local m = Blocks.box(model, n, "Line", a, bb, false)
					recolor(m, Color3.fromRGB(230, 180, 40), Enum.Material.SmoothPlastic)
				end
				frame("VentFrameTop", faceToLocal(room, c.face, u0 - 0.6, c.y + h, WALL), faceToLocal(room, c.face, u1 + 0.6, c.y + h + 0.6, WALL + 0.2))
				frame("VentFrameL", faceToLocal(room, c.face, u0 - 0.6, c.y, WALL), faceToLocal(room, c.face, u0, c.y + h, WALL + 0.2))
				frame("VentFrameR", faceToLocal(room, c.face, u1, c.y, WALL), faceToLocal(room, c.face, u1 + 0.6, c.y + h, WALL + 0.2))
				local mouth = faceToLocal(room, c.face, c.c, c.y, WALL)
				label(model, mouth + inward * 2 + Vector3.new(0, h + 3, 0), "通风管道", "按住 Ctrl 蹲下才钻得进去", 50)
			end
		end
	end
	local function wallPlacer(face: string)
		return function(u0: number, u1: number, y0: number, y1: number, n: string)
			local a, b
			if face == "S" then
				a, b = Vector3.new(u0, y0, 0), Vector3.new(u1, y1, WALL)
			elseif face == "N" then
				a, b = Vector3.new(u0, y0, D - WALL), Vector3.new(u1, y1, D)
			elseif face == "W" then
				a, b = Vector3.new(0, y0, u0), Vector3.new(WALL, y1, u1)
			else
				a, b = Vector3.new(W - WALL, y0, u0), Vector3.new(W, y1, u1)
			end
			Blocks.box(model, n, "Wall", a, b)
		end
	end
	buildWall(W, H, holes.S, wallPlacer("S"), "WallS")
	buildWall(W, H, holes.N, wallPlacer("N"), "WallN")
	buildWall(D, H, holes.W, wallPlacer("W"), "WallW")
	buildWall(D, H, holes.E, wallPlacer("E"), "WallE")

	-- 天花板：全部封上（有压迫感）。放在 H-2..H，正好和叠在上面的积木块的地板重合。
	-- 不投影子，所以屋里还是亮的。起点房间的天花板不挡人，两个角落开洞让上一层的滑梯管道穿下来。
	if room.isStart then
		for _, corner in { "NE", "NW" } do
			local lo, hi = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
			for j = 0, 40 do
				local pt = Slide.point(Vector3.zero, corner, j / 40)
				lo = lo:Min(pt)
				hi = hi:Max(pt)
			end
			local r = Slide.TubeR + 1
			table.insert(ceilHoles, { x0 = lo.X - r, x1 = hi.X + r, z0 = lo.Z - r, z1 = hi.Z + r })
		end
	end
	for i, r in rectMinus(W, D, ceilHoles) do
		local ceil = Blocks.box(model, "Ceiling" .. i, "Floor", Vector3.new(r.x0, H - 2, r.z0), Vector3.new(r.x1, H, r.z1), not room.isStart)
		for _, part in ceil:GetDescendants() do
			if part:IsA("BasePart") then
				part.CastShadow = false
			end
		end
	end

	-- 内部隔墙
	for i, w in room.walls do
		Blocks.box(model, "Inner" .. i, "Wall", Vector3.new(w.x0, 0, w.z0), Vector3.new(w.x1, w.y1 or H, w.z1))
	end

	-- 积木块里的东西
	for _, b in room.blocks do
		if b.kind == "Wind" then
			-- 风：看不见的范围 + 顺着风向飘的白色细烟（本机脚本按 WindX/Y/Z 推人）
			local lo, hi = b.a:Min(b.b), b.a:Max(b.b)
			local zone = Instance.new("Part")
			zone.Name = b.name
			zone.Anchored = true
			zone.CanCollide = false
			zone.CanQuery = false
			zone.CanTouch = false
			zone.Transparency = 1
			zone.Size = hi - lo
			zone.CFrame = CFrame.new((lo + hi) / 2)
			local wm = Instance.new("Model")
			wm.Name = b.name
			for k, v in b.attrs do
				wm:SetAttribute(k, v)
			end
			zone.Parent = wm
			local dir = Vector3.new(b.attrs.WindX, b.attrs.WindY, b.attrs.WindZ)
			local pe = Instance.new("ParticleEmitter")
			pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
			pe.Color = ColorSequence.new(Color3.fromRGB(235, 240, 255))
			pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.85), NumberSequenceKeypoint.new(1, 1) })
			pe.Size = NumberSequence.new(1.2, 2.5)
			pe.Lifetime = NumberRange.new(2.5, 3.5)
			pe.Rate = math.clamp(zone.Size.X * zone.Size.Z / 120, 6, 30)
			pe.Speed = NumberRange.new(dir.Magnitude * 1.2)
			pe.SpreadAngle = Vector2.new(4, 4)
			pe.LightInfluence = 0
			pe.EmissionDirection = Enum.NormalId.Top
			pe.Parent = zone
			-- 粒子朝风的方向飘：把零件转过去让它的「上」对着风
			if dir.Magnitude > 0.01 then
				local up = dir.Unit
				local ref = math.abs(up.Y) > 0.9 and Vector3.xAxis or Vector3.yAxis
				local right = ref:Cross(up).Unit
				local back = right:Cross(up).Unit
				zone.CFrame = CFrame.fromMatrix((lo + hi) / 2, right, up, back)
				local sz = hi - lo
				-- 转过之后尺寸也要对应
				local function along(v: Vector3): number
					return math.abs(v.X) * sz.X + math.abs(v.Y) * sz.Y + math.abs(v.Z) * sz.Z
				end
				zone.Size = Vector3.new(along(right), along(up), along(back))
			end
			wm.Parent = model
			continue
		end
		local collide = b.kind ~= "Hazard"
		local bm = Blocks.box(model, b.name, b.kind, b.a, b.b, collide, b.attrs)
		if b.attrs and b.attrs.Fan then
			-- 风扇：深色金属格栅
			recolor(bm, Color3.fromRGB(70, 76, 86), Enum.Material.DiamondPlate)
		end
		if b.kind == "Soft" then
			label(model, (b.a + b.b) / 2 + Vector3.new(0, 4, 0), "软垫", "落上来不扣血", 50)
		end
	end
	for _, sh in room.shapes do
		Blocks.shape(model, sh.name, sh.shape, sh.top, sh.diameter, sh.thick, nil, sh.attrs)
	end
	for _, bm in room.beams do
		Blocks.beam(model, bm.name, bm.a, bm.b, bm.width, 1)
	end
	for _, ss in room.seesaws do
		SeesawRig.build(model, ss)
	end
	for _, l in room.labels do
		label(model, l.pos, l.title, l.note)
	end
	-- 自己搭的积木块：把里面摆的东西原样复制进来（标记方块不复制），顶盖按高度重新上色
	if room.template then
		local inv = CFrame.new(-(room.templateOrigin :: Vector3))
		for _, ch in (room.template :: Instance):GetChildren() do
			if ch:IsA("BasePart") and CustomBlocks.isMarker(ch) then
				continue
			end
			local cl = ch:Clone()
			for _, d in cl:GetDescendants() do
				if d:IsA("BasePart") and CustomBlocks.isMarker(d) then
					d:Destroy()
				end
			end
			if cl:IsA("PVInstance") then
				cl:PivotTo(inv * cl:GetPivot())
			else
				for _, d in cl:GetDescendants() do
					if d:IsA("BasePart") then
						d.CFrame = inv * d.CFrame
					end
				end
			end
			for _, d in { cl, table.unpack(cl:GetDescendants()) } do
				if d:IsA("BasePart") and d.Name == "Cap" then
					d.Color = Config.CapColor(d.Position.Y + d.Size.Y / 2)
				end
			end
			cl.Parent = model
		end
	end
	label(model, Vector3.new(W / 2, math.min(H - 4, 40), D / 2), room.name .. (room.highValue and "（高价值）" or ""), string.format("%d×%d", W, D), 260)

	-- 记忆桥：每排随机一块是真的
	local rows: { [number]: { Model } } = {}
	for _, m in model:GetChildren() do
		local row = m:GetAttribute("MemoryRow")
		if m:IsA("Model") and typeof(row) == "number" then
			rows[row] = rows[row] or {}
			table.insert(rows[row], m)
		end
	end
	for _, list in rows do
		local real = math.random(1, #list)
		for i, m in list do
			m:SetAttribute("MemoryReal", i == real)
			recolor(m, Color3.fromRGB(205, 205, 210))
			if i ~= real then
				for _, part in m:GetDescendants() do
					if part:IsA("BasePart") then
						part.CanCollide = false
						part.CanQuery = false
					end
				end
			end
		end
	end

	-- 起点：交付点、回血装置
	if room.deposit then
		local lo, hi = room.deposit.a:Min(room.deposit.b), room.deposit.a:Max(room.deposit.b)
		local size, mid = hi - lo, (lo + hi) / 2
		local pad = Instance.new("Part")
		pad.Name = "DepositPad"
		pad.Anchored = true
		pad.CanCollide = false
		pad.CanQuery = false
		pad.CanTouch = false
		pad.Size = Vector3.new(size.X, 0.1, size.Z)
		pad.CFrame = CFrame.new(mid.X, lo.Y + 0.06, mid.Z)
		pad.Color = Color3.fromRGB(60, 230, 120)
		pad.Material = Enum.Material.Neon
		pad.Parent = model
		local beam = Instance.new("Part")
		beam.Name = "DepositBeam"
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanQuery = false
		beam.CanTouch = false
		beam.CastShadow = false
		beam.Size = size
		beam.CFrame = CFrame.new(mid)
		beam.Color = Color3.fromRGB(60, 230, 120)
		beam.Material = Enum.Material.ForceField
		beam.Transparency = 0.3
		beam.Parent = model
	end
	if room.heal then
		local hp = room.heal :: Vector3
		local st = Instance.new("Part")
		st.Name = "HealStation"
		st.Anchored = true
		st.CanCollide = false
		st.CanQuery = false
		st.Size = Vector3.new(6, 0.2, 6)
		st.CFrame = CFrame.new(hp + Vector3.new(0, 0.1, 0))
		st.Color = Color3.fromRGB(255, 90, 110)
		st.Material = Enum.Material.Neon
		st.Parent = model
		for i, size in { Vector3.new(1, 1, 3), Vector3.new(1, 3, 1) } do
			local cr = Instance.new("Part")
			cr.Name = "HealCross" .. i
			cr.Anchored = true
			cr.CanCollide = false
			cr.CanQuery = false
			cr.Size = size
			cr.CFrame = CFrame.new(hp + Vector3.new(0, 4, 0))
			cr.Color = Color3.new(1, 1, 1)
			cr.Material = Enum.Material.Neon
			cr.Parent = model
		end
		local lab = label(model, hp + Vector3.new(0, 7, 0), "回血装置", "站上来回满血（冷却 60 秒）", 80)
		lab.Name = "HealLabel"
	end

	-- 额外撤离点：大门、开始按钮、拉杆、交付台、奖励台
	if room.exit then
		model:SetAttribute("ExitKind", room.exit)
		model:SetAttribute("ExitId", p.index)
		local g = room.gate
		local gate = Blocks.box(model, "ExitGate", "Wall", g.a, g.b, true, { ExitGate = true })
		recolor(gate, Color3.fromRGB(120, 90, 60), Enum.Material.WoodPlanks)
		local function part(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
			local q = Instance.new("Part")
			q.Name = name
			q.Anchored = true
			q.Size = size
			q.CFrame = cf
			q.Color = color
			q.Material = mat or Enum.Material.SmoothPlastic
			q.TopSurface = Enum.SurfaceType.Smooth
			q.BottomSurface = Enum.SurfaceType.Smooth
			if shape then
				q.Shape = shape
			end
			q.Parent = model
			return q
		end
		-- 开始按钮：很显眼的大红按钮，放在一根矮柱子上
		local bp = room.button :: Vector3
		part("ButtonPost", Vector3.new(3, 3, 3), CFrame.new(bp + Vector3.new(0, 1.5, 0)), Color3.fromRGB(60, 60, 70))
		local btn = part("StartButton", Vector3.new(1, 3.2, 3.2), CFrame.new(bp + Vector3.new(0, 3.4, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(255, 50, 50), Enum.Material.Neon, Enum.PartType.Cylinder)
		btn:SetAttribute("Interact", "button")
		btn:SetAttribute("Prompt", "按 E 开始机关")
		local bl = label(model, bp + Vector3.new(0, 7, 0), room.exit == "lever" and "开始按钮" or "开始按钮", "按 E 开始", 120)
		bl.Name = "ButtonLabel"
		-- 拉杆
		if room.levers then
			for i, lp in room.levers :: { Vector3 } do
				part("LeverBase" .. i, Vector3.new(1.6, 0.6, 1.6), CFrame.new(lp + Vector3.new(0, 0.3, 0)), Color3.fromRGB(70, 70, 80))
				local h = part("Lever" .. i, Vector3.new(0.5, 3, 0.5), CFrame.new(lp + Vector3.new(0, 1.8, 0)) * CFrame.Angles(0, 0, math.rad(25)), Color3.fromRGB(255, 80, 60), Enum.Material.Neon)
				h.CanCollide = false
				h:SetAttribute("Interact", "lever")
				h:SetAttribute("LeverIndex", i)
				h:SetAttribute("Prompt", "按 E 拉下拉杆")
				local ll = label(model, lp + Vector3.new(0, 5, 0), "拉杆 " .. i, "按 E 拉下", 60)
				ll.Name = "LeverLabel" .. i
			end
		end
		-- 交付台
		if room.deliveryPad then
			local lo, hi = room.deliveryPad.a:Min(room.deliveryPad.b), room.deliveryPad.a:Max(room.deliveryPad.b)
			local mid = (lo + hi) / 2
			local pad = part("DeliveryPad", Vector3.new(hi.X - lo.X, 0.2, hi.Z - lo.Z), CFrame.new(mid.X, lo.Y + 0.1, mid.Z), Color3.fromRGB(255, 160, 40), Enum.Material.Neon)
			pad.CanCollide = false
			pad.CanQuery = false
			local dl = label(model, Vector3.new(mid.X, lo.Y + 6, mid.Z), "交付台", "按开始按钮后才会要东西", 120)
			dl.Name = "DeliveryLabel"
		end
		-- 奖励台
		local rp = room.rewardPos :: Vector3
		part("RewardPedestal", Vector3.new(4, 1.5, 4), CFrame.new(rp + Vector3.new(0, 0.75, 0)), Color3.fromRGB(230, 190, 60), Enum.Material.SmoothPlastic)
	end

	-- 换材质、加装饰（不碰平台）
	if not room.template then
		Decor.apply(model, room, WALL)
	end

	-- 摆到世界里
	model.WorldPivot = CFrame.new()
	model:PivotTo(CFrame.new(p.t) * CFrame.Angles(0, p.k * math.pi / 2, 0))

	-- 机关的属性是世界坐标，要跟着转
	for _, m in model:GetDescendants() do
		if m:IsA("Model") then
			local cx, cz = m:GetAttribute("SpinCenterX"), m:GetAttribute("SpinCenterZ")
			if typeof(cx) == "number" and typeof(cz) == "number" then
				local w = toWorld(p, Vector3.new(cx, 0, cz))
				m:SetAttribute("SpinCenterX", w.X)
				m:SetAttribute("SpinCenterZ", w.Z)
			end
			local wx, wz = m:GetAttribute("WindX"), m:GetAttribute("WindZ")
			if typeof(wx) == "number" and typeof(wz) == "number" then
				local w = rot(p.k, Vector3.new(wx, 0, wz))
				m:SetAttribute("WindX", w.X)
				m:SetAttribute("WindZ", w.Z)
			end
			local axis = m:GetAttribute("MoveAxis")
			if axis == "X" or axis == "Z" then
				local v = rot(p.k, axis == "X" and Vector3.xAxis or Vector3.zAxis)
				local dist = (m:GetAttribute("MoveDist") :: number?) or 8
				if math.abs(v.X) > 0.5 then
					m:SetAttribute("MoveAxis", "X")
					m:SetAttribute("MoveDist", dist * math.sign(v.X))
				else
					m:SetAttribute("MoveAxis", "Z")
					m:SetAttribute("MoveDist", dist * math.sign(v.Z))
				end
			end
		end
	end
	model.Parent = parent
end

-- 通风管道：每个格子铺地板和顶，旁边不是管道的方向砌墙。里面是暗的，只有两头洞口透光。
local function buildDuct(parent: Instance, duct: Duct, index: number)
	local m = Instance.new("Model")
	m.Name = "Duct" .. index
	local set: { [string]: boolean } = {}
	local function key(v: Vector3): string
		return string.format("%d,%d", math.round(v.X * 2), math.round(v.Z * 2))
	end
	for _, c in duct.cells do
		set[key(c)] = true
	end
	local y, VH, h = duct.y, Rooms.VentH, CELL / 2
	local dark = Color3.fromRGB(58, 60, 66)
	local function slab(n: string, a: Vector3, b: Vector3, collide: boolean?)
		local part = Instance.new("Part")
		part.Name = n
		part.Anchored = true
		part.CanCollide = collide ~= false
		local lo, hi = a:Min(b), a:Max(b)
		part.Size = hi - lo
		part.CFrame = CFrame.new((lo + hi) / 2)
		part.Color = dark
		part.Material = Enum.Material.DiamondPlate
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = m
		return part
	end
	local first, last = duct.cells[1], duct.cells[#duct.cells]
	for i, c in duct.cells do
		slab("Floor" .. i, Vector3.new(c.X - h - 1, y - 1, c.Z - h - 1), Vector3.new(c.X + h + 1, y, c.Z + h + 1))
		local top = slab("Top" .. i, Vector3.new(c.X - h - 1, y + VH, c.Z - h - 1), Vector3.new(c.X + h + 1, y + VH + 1, c.Z + h + 1))
		top.CastShadow = true
		for _, d in { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) } do
			local open = set[key(c + d * CELL)]
				or (c == first and (d + duct.startDir).Magnitude < 0.01)
				or (c == last and (d - duct.endDir).Magnitude < 0.01)
			if not open then
				local mid = c + d * (h + 0.5)
				local side = Vector3.new(math.abs(d.Z), 0, math.abs(d.X)) * h + Vector3.new(math.abs(d.X), 0, math.abs(d.Z)) * 0.5
				slab("Side" .. i, Vector3.new(mid.X - side.X, y, mid.Z - side.Z), Vector3.new(mid.X + side.X, y + VH, mid.Z + side.Z))
			end
		end
	end
	m.Parent = parent
	return m
end

-- 两层之间的滑梯管道：正八边形截面，一段一段沿螺旋接起来，全部有碰撞。颜色压暗，不刺眼。
function Dungeon.buildSlide(parent: Instance, origin: Vector3, corner: string)
	local folder = Instance.new("Folder")
	folder.Name = "SlideTube"
	local N = Slide.Turns * Slide.SegPerTurn
	local ap = Slide.TubeR * math.cos(math.rad(22.5))
	local side = 2 * Slide.TubeR * math.sin(math.rad(22.5)) + 0.5
	local stripes = { Color3.fromRGB(190, 160, 90), Color3.fromRGB(110, 150, 180), Color3.fromRGB(180, 120, 140) }
	local function panelCF(cf: CFrame, k: number, out: number): CFrame
		return cf * CFrame.Angles(0, 0, math.rad(k * 45)) * CFrame.new(0, -out, 0)
	end
	for i = 0, N - 1 do
		local a = Slide.point(origin, corner, i / N)
		local b = Slide.point(origin, corner, (i + 1) / N)
		local mid = (a + b) / 2
		local len = (b - a).Magnitude + 0.9
		local cf = CFrame.lookAt(mid, b)
		local m = Instance.new("Model")
		m.Name = "Slide" .. i
		m:SetAttribute("Kind", "Slide")
		local col = Instance.new("Folder")
		col.Name = "Collision"
		col.Parent = m
		local stripe = i % 6 == 0
		for k = 0, 7 do
			local open = i < Slide.OpenSegments and (k == 3 or k == 4 or k == 5)
			if not open then
				local pp = Instance.new("Part")
				pp.Name = "Panel" .. k
				pp.Anchored = true
				pp.Size = Vector3.new(side, 0.6, len)
				pp.CFrame = panelCF(cf, k, ap + 0.3)
				pp.Material = Enum.Material.SmoothPlastic
				pp.Color = stripe and stripes[(i // 6) % #stripes + 1] or (k == 0 and Color3.fromRGB(150, 150, 158) or Color3.fromRGB(120, 124, 132))
				pp.CastShadow = false
				pp.TopSurface = Enum.SurfaceType.Smooth
				pp.BottomSurface = Enum.SurfaceType.Smooth
				pp:SetAttribute("Kind", "Slide")
				pp.Parent = col
			end
		end
		m.PrimaryPart = col:FindFirstChild("Panel0") :: BasePart?
		m.Parent = folder
	end
	-- 圆形出口：一圈淡绿色的环
	do
		local a = Slide.point(origin, corner, (N - 1) / N)
		local b = Slide.point(origin, corner, 1)
		local cf = CFrame.lookAt(b, b + (b - a))
		for k = 0, 15 do
			local pp = Instance.new("Part")
			pp.Name = "ExitRing"
			pp.Anchored = true
			pp.CanCollide = false
			pp.CanQuery = false
			pp.Size = Vector3.new(1.9, 0.5, 0.5)
			pp.CFrame = cf * CFrame.Angles(0, 0, math.rad(k * 22.5)) * CFrame.new(0, -(Slide.TubeR + 0.4), 0)
			pp.Material = Enum.Material.SmoothPlastic
			pp.Color = Color3.fromRGB(120, 200, 140)
			pp.Parent = folder
		end
		label(folder, b + Vector3.new(0, 7, 0), "滑梯出口", "从上一层滑下来的地方", 120)
	end
	-- 管子里几盏暗灯，看得见路就行
	for j = 0, 10 do
		local lamp = Instance.new("Part")
		lamp.Name = "Lamp"
		lamp.Anchored = true
		lamp.CanCollide = false
		lamp.CanQuery = false
		lamp.Transparency = 1
		lamp.Size = Vector3.new(0.5, 0.5, 0.5)
		lamp.CFrame = CFrame.new(Slide.point(origin, corner, j / 10))
		local light = Instance.new("PointLight")
		light.Range = 16
		light.Brightness = 0.6
		light.Color = Color3.fromRGB(255, 230, 200)
		light.Parent = lamp
		lamp.Parent = folder
	end
	folder.Parent = parent
	return folder
end

---------------------------------------------------------------------------
-- 蓝色花花：75% 的地图会有一串小蓝花，从起点一路长到其中一个额外撤离点（只引一个）。
-- 起点附近很稀，越靠近撤离点越密；每个门口两边都有。花可以长在平台上（顺便指路）。
-- 被引到的那个撤离点里还有一段很轻的音乐盒声（本机脚本 MusicBox.client 播放）。
---------------------------------------------------------------------------
local FLOWER_BLUE = Color3.fromRGB(70, 140, 255)
local function flower(parent: Instance, pos: Vector3, rng: Random)
	local m = Instance.new("Model")
	m.Name = "BlueFlower"
	local s = rng:NextNumber(0.8, 1.3)
	local rot = rng:NextNumber(0, math.pi * 2)
	local function disc(name: string, d: number, off: Vector3, color: Color3)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(0.06, d, d)
		p.CFrame = CFrame.new(pos + off) * CFrame.Angles(0, 0, math.pi / 2)
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Parent = m
	end
	for i = 0, 4 do
		local a = rot + i * math.pi * 2 / 5
		disc("Petal", 0.7 * s, Vector3.new(math.cos(a) * 0.42 * s, 0.05, math.sin(a) * 0.42 * s), FLOWER_BLUE)
	end
	disc("Center", 0.38 * s, Vector3.new(0, 0.08, 0), Color3.fromRGB(255, 235, 140))
	m.Parent = parent
end

local function plantTrail(folder: Folder, placed: { Placed })
	-- 选最深的那个额外撤离点
	local goal: Placed? = nil
	for _, p in placed do
		if p.room.exit and (not goal or p.depth > goal.depth) then
			goal = p
		end
	end
	if not goal then
		return
	end
	-- 从起点往撤离点找一条路（按接口走）
	local prev: { [Placed]: { p: Placed, myConn: any, otherConn: any } } = {}
	local queue = { placed[1] }
	local seen = { [placed[1]] = true }
	while #queue > 0 do
		local cur = table.remove(queue, 1)
		if cur == goal then
			break
		end
		for cid, link in cur.links do
			local o = link.other
			if not seen[o] then
				seen[o] = true
				local myConn
				for _, c in cur.room.connectors do
					if c.id == cid then
						myConn = c
					end
				end
				prev[o] = { p = cur, myConn = myConn, otherConn = link.conn }
				table.insert(queue, o)
			end
		end
	end
	if not prev[goal] then
		return
	end
	-- 倒推出每个积木块里「从哪进、从哪出」
	type Leg = { p: Placed, from: Vector3, to: Vector3 }
	local legs: { Leg } = {}
	local function inside(p: Placed, c: any): Vector3
		local w = toWorld(p, connPoint(p.room, c))
		if c.face == "U" then
			return w - Vector3.new(0, p.room.H, 0) -- 天花板口：花长在正下方的地上
		elseif c.face == "D" then
			return w
		end
		return w - rot(p.k, FACE_N[c.face]) * 4
	end
	local nodeTo = toWorld(goal, (goal.room.deposit.a + goal.room.deposit.b) / 2)
	local node = goal
	while prev[node] do
		local pr = prev[node]
		table.insert(legs, 1, { p = node, from = inside(node, pr.otherConn), to = nodeTo })
		nodeTo = inside(pr.p, pr.myConn)
		node = pr.p
	end
	table.insert(legs, 1, { p = placed[1], from = toWorld(placed[1], Rooms.Start.spawn), to = nodeTo })

	local trail = Instance.new("Folder")
	trail.Name = "FlowerTrail"
	trail.Parent = folder
	local rng = Random.new()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }
	params.RespectCanCollide = true
	for li, leg in legs do
		-- 第一段很稀，最后两段很密
		local spacing = li == 1 and 30 or (li >= #legs - 1 and 9 or 16)
		local d = leg.to - leg.from
		local len = Vector3.new(d.X, 0, d.Z).Magnitude
		local n = math.max(1, math.floor(len / spacing))
		for i = (li == 1 and 1 or 0), n do
			local t = i / n
			local p = leg.from + d * t
			local side = Vector3.new(-d.Z, 0, d.X)
			side = side.Magnitude > 0.01 and side.Unit or Vector3.xAxis
			p += side * rng:NextNumber(-2.5, 2.5)
			local hit = workspace:Raycast(p + Vector3.new(0, 8, 0), Vector3.new(0, -30, 0), params)
			if hit and hit.Normal.Y > 0.7 and hit.Position.Y > p.Y - 6 and hit.Position.Y < p.Y + 7 then
				flower(trail, hit.Position, rng)
			end
		end
		-- 门口两边各一朵（一定会有），提示从这里出去
		if li < #legs then
			for _, sgn in { -1, 1 } do
				local side = Vector3.new(-d.Z, 0, d.X)
				side = side.Magnitude > 0.01 and side.Unit or Vector3.xAxis
				local p = leg.to + side * sgn * 4
				local hit = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), params)
				if hit then
					flower(trail, hit.Position, rng)
				end
			end
		end
	end
	-- 音乐盒声的位置
	local spot = Instance.new("Part")
	spot.Name = "MusicBoxSpot"
	spot.Anchored = true
	spot.CanCollide = false
	spot.CanQuery = false
	spot.CanTouch = false
	spot.Transparency = 1
	spot.Size = Vector3.new(1, 1, 1)
	spot.Position = toWorld(goal, goal.room.rewardPos) + Vector3.new(0, 3, 0)
	spot.Parent = trail
end

export type Result = {
	folder: Folder,
	rooms: { { id: string, name: string, highValue: boolean, loot: { { pos: Vector3, high: boolean } }, depth: number } },
	spawn: Vector3,
	depositLo: Vector3,
	depositHi: Vector3,
	heal: Vector3,
	startOrigin: Vector3,
	startLo: Vector3,
	startHi: Vector3,
	floorY: number,
	leaveCorner: string,
	boundsLo: Vector3,
	boundsHi: Vector3,
	summary: string,
	exits: { Exit },
}

export type Exit = {
	id: number,
	kind: string,
	name: string,
	model: Model,
	depositLo: Vector3,
	depositHi: Vector3,
	heal: Vector3,
	rewardPos: Vector3,
	center: Vector3,
	spawns: { Vector3 },
	leverCount: number,
}

-- 在 floorY 这一层拼一张新地图（不会删掉别的层）
function Dungeon.build(shift: number, floorY: number): Result
	local root = workspace:FindFirstChild("EFA_Greybox")
	if not root then
		root = Instance.new("Folder")
		root.Name = "EFA_Greybox"
		root.Parent = workspace
	end
	local origin = Vector3.new(Dungeon.Origin.X, floorY, Dungeon.Origin.Z)
	local leaveCorner = Slide.leaveCorner(shift)
	-- 额外撤离点：第 1~4 班至少 1 个，第 5 班起至少 2 个；放不下就重新拼（最多 8 次）
	local wantExits = shift >= 5 and 2 or 1
	local placed, ducts
	for _ = 1, 8 do
		placed, ducts = Dungeon.layout(shift, origin)
		local n = 0
		for _, p in placed do
			if p.room.exit then
				n += 1
			end
		end
		if n >= wantExits then
			break
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = string.format("Dungeon_Floor%d", math.floor(-floorY / Slide.Drop) + 1)
	local rooms = {}
	local blo, bhi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	local parts = {}
	for _, p in placed do
		buildRoom(p, folder, leaveCorner)
		for _, b in p.boxes do
			blo = blo:Min(b.lo)
			bhi = bhi:Max(b.hi)
		end
		local loot = {}
		for _, l in p.room.loot do
			table.insert(loot, { pos = toWorld(p, l.pos), high = l.high })
		end
		table.insert(rooms, { id = p.room.id, name = p.room.name, highValue = p.room.highValue, loot = loot, depth = p.depth })
		local linkNames = {}
		for cid, link in p.links do
			table.insert(linkNames, cid .. "→" .. link.other.index .. "." .. link.other.room.name)
		end
		table.sort(linkNames)
		table.insert(parts, string.format("%d.%s(高%d)[%s]", p.index, p.room.name, p.t.Y - floorY, table.concat(linkNames, "，")))
	end
	local exits: { Exit } = {}
	for _, p in placed do
		if p.room.exit then
			local m = folder:FindFirstChild(string.format("%d_%s", p.index, p.room.id)) :: Model
			local a, b = toWorld(p, p.room.deposit.a), toWorld(p, p.room.deposit.b)
			local spawns = {}
			for _, sp in (p.room.spawns or {}) :: { Vector3 } do
				table.insert(spawns, toWorld(p, sp))
			end
			table.insert(exits, {
				id = p.index,
				kind = p.room.exit,
				name = p.room.name,
				model = m,
				depositLo = a:Min(b),
				depositHi = a:Max(b),
				heal = toWorld(p, p.room.heal),
				rewardPos = toWorld(p, p.room.rewardPos),
				center = toWorld(p, Vector3.new(p.room.W / 2, 0, p.room.D / 2)),
				spawns = spawns,
				leverCount = p.room.levers and #p.room.levers or 0,
			})
		end
	end
	for i, d in ducts do
		buildDuct(folder, d, i)
		for _, c in d.cells do
			blo = blo:Min(Vector3.new(c.X - 3, d.y - 2, c.Z - 3))
			bhi = bhi:Max(Vector3.new(c.X + 3, d.y + 6, c.Z + 3))
		end
		if d.loot and #rooms > 1 then
			table.insert(rooms[#rooms].loot, { pos = d.loot :: Vector3, high = false })
		end
	end
	if #ducts > 0 then
		table.insert(parts, string.format("  管道 %d 条", #ducts))
	end
	folder.Parent = root
	if math.random() < Dungeon.FlowerChance then
		local ok, err = pcall(plantTrail, folder, placed)
		if not ok then
			warn("[EFA] 蓝花引路失败：", err)
		end
	end
	local start = placed[1]
	local dep = Rooms.Start.deposit
	local a, b = toWorld(start, dep.a), toWorld(start, dep.b)
	return {
		folder = folder,
		rooms = rooms,
		spawn = toWorld(start, Rooms.Start.spawn),
		depositLo = a:Min(b),
		depositHi = a:Max(b),
		heal = toWorld(start, Rooms.Start.heal),
		startOrigin = origin,
		startLo = start.lo,
		startHi = Vector3.new(start.hi.X, floorY + Rooms.Start.H, start.hi.Z),
		floorY = floorY,
		leaveCorner = leaveCorner,
		boundsLo = blo - Vector3.new(0, 4, 0),
		boundsHi = bhi + Vector3.new(0, 20, 0),
		summary = table.concat(parts, "  "),
		exits = exits,
	}
end

return Dungeon
