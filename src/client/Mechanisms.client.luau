--!strict
-- 机关（本机运行，单人测试版）：
--   旋转棍子：带 SpinPeriod 属性的模型绕 (SpinCenterX, SpinCenterZ) 旋转；碰到角色就把角色打飞
--   闪烁消失平台：带 Crumble 属性。踩上去后越闪越快、滴答越来越急，1.6 秒后消失，3 秒后回来
--   记忆桥：MemoryReal = true 的平台每 4 秒亮一下

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Sfx = require(script.Parent:WaitForChild("Sfx"))

local player = Players.LocalPlayer

local CRUMBLE_TIME = 1.6
local CRUMBLE_BACK = 3
local MEMORY_EVERY = 4
local MEMORY_SHOW = 1.2
local MEMORY_BASE = Color3.fromRGB(205, 205, 210) -- 记忆桥平时统一浅灰
local MEMORY_FLASH = Color3.fromRGB(255, 225, 0) -- 亮的时候：荧光黄

type Spin = { parts: { { part: BasePart, rel: CFrame } }, center: Vector3, period: number, model: Model, carry: boolean, lastAng: number? }
local spins: { Spin } = {}
type Crumble = { model: Model, parts: { BasePart }, colors: { Color3 }, state: string, t0: number, lastTick: number }
local crumbles: { [Model]: Crumble } = {}
type Mem = { model: Model, parts: { BasePart }, colors: { Color3 } }
local mems: { Mem } = {}
local seen: { [Instance]: boolean } = {}
-- v9 新机制
type Wind = { model: Model, zone: BasePart, vec: Vector3 }
local winds: { Wind } = {}
type Beat = { model: Model, parts: { BasePart }, colors: { Color3 }, group: number, groups: number, period: number, solid: boolean? }
local beats: { Beat } = {}
type Shrink = { model: Model, parts: { { part: BasePart, size: Vector3 } }, state: string, t0: number }
local shrinks: { [Model]: Shrink } = {}
local SHRINK_TIME = 2 -- 站上去后几秒缩没
local SHRINK_BACK = 3 -- 缩没以后几秒长回来

local function partsOf(m: Model): { BasePart }
	local out = {}
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			table.insert(out, p)
		end
	end
	return out
end

local function scan()
	-- 地图重新生成后，删掉已经不在场景里的机关（不然看不见的棍子还会打人）
	for i = #spins, 1, -1 do
		if not spins[i].model:IsDescendantOf(workspace) then
			seen[spins[i].model] = nil
			table.remove(spins, i)
		end
	end
	for m in crumbles do
		if not m:IsDescendantOf(workspace) then
			crumbles[m] = nil
			seen[m] = nil
		end
	end
	for i = #mems, 1, -1 do
		if not mems[i].model:IsDescendantOf(workspace) then
			seen[mems[i].model] = nil
			table.remove(mems, i)
		end
	end
	for i = #winds, 1, -1 do
		if not winds[i].model:IsDescendantOf(workspace) then
			seen[winds[i].model] = nil
			table.remove(winds, i)
		end
	end
	for i = #beats, 1, -1 do
		if not beats[i].model:IsDescendantOf(workspace) then
			seen[beats[i].model] = nil
			table.remove(beats, i)
		end
	end
	for m in shrinks do
		if not m:IsDescendantOf(workspace) then
			shrinks[m] = nil
			seen[m] = nil
		end
	end
	local root = workspace:FindFirstChild("EFA_Greybox")
	if not root then
		return
	end
	for _, m in root:GetDescendants() do
		if m:IsA("Model") and not seen[m] then
			if typeof(m:GetAttribute("WindY")) == "number" then
				seen[m] = true
				local zone = m:FindFirstChildWhichIsA("BasePart")
				if zone then
					table.insert(winds, { model = m, zone = zone, vec = Vector3.new(m:GetAttribute("WindX") :: number, m:GetAttribute("WindY") :: number, m:GetAttribute("WindZ") :: number) })
				end
			elseif typeof(m:GetAttribute("BeatGroup")) == "number" then
				seen[m] = true
				local ps = partsOf(m)
				local cs = {}
				for i, p in ps do
					cs[i] = p.Color
				end
				table.insert(beats, {
					model = m,
					parts = ps,
					colors = cs,
					group = m:GetAttribute("BeatGroup") :: number,
					groups = (m:GetAttribute("BeatGroups") :: number?) or 2,
					period = (m:GetAttribute("BeatPeriod") :: number?) or 1.6,
				})
			elseif m:GetAttribute("Shrink") then
				seen[m] = true
				local list = {}
				for _, p in partsOf(m) do
					table.insert(list, { part = p, size = p.Size })
				end
				shrinks[m] = { model = m, parts = list, state = "idle", t0 = 0 }
			elseif m:GetAttribute("SpinPeriod") then
				seen[m] = true
				-- 转的中心：SpinCenterX/Z 属性；没有的话找模型里叫 SpinCenter 的零件（零件库里的转盘、旋转棍子用这个，拖到哪里都对）
				local cx, cz = m:GetAttribute("SpinCenterX"), m:GetAttribute("SpinCenterZ")
				local c: Vector3
				if typeof(cx) == "number" and typeof(cz) == "number" then
					c = Vector3.new(cx, 0, cz)
				else
					local sc = m:FindFirstChild("SpinCenter", true)
					local pos = (sc and sc:IsA("BasePart")) and sc.Position or m:GetPivot().Position
					c = Vector3.new(pos.X, 0, pos.Z)
				end
				local list = {}
				for _, p in partsOf(m) do
					local pivot = CFrame.new(c.X, p.Position.Y, c.Z)
					table.insert(list, { part = p, rel = pivot:ToObjectSpace(p.CFrame) })
				end
				table.insert(spins, { parts = list, center = c, period = m:GetAttribute("SpinPeriod") :: number, model = m, carry = m:GetAttribute("SpinCarry") == true })
			elseif m:GetAttribute("Crumble") then
				seen[m] = true
				local ps = partsOf(m)
				local cs = {}
				for i, p in ps do
					cs[i] = p.Color
				end
				crumbles[m] = { model = m, parts = ps, colors = cs, state = "idle", t0 = 0, lastTick = 0 }
			elseif m:GetAttribute("MemoryReal") ~= nil then
				seen[m] = true
				if m:GetAttribute("MemoryReal") == true then
					local ps = partsOf(m)
					local cs = {}
					for i, p in ps do
						cs[i] = p.Color
					end
					table.insert(mems, { model = m, parts = ps, colors = cs })
				end
			end
		end
	end
end

local lastScan = 0
local hitCooldown = 0

-- 点到线段的水平距离
local function segDist(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local t = math.clamp(ap:Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	return (ap - ab * t).Magnitude
end

local spinStart = os.clock()
local lastWindT: number? = nil
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	if now - lastScan > 1 then
		lastScan = now
		scan()
	end
	local t = workspace:GetServerTimeNow()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	-- 旋转棍子：每帧按时间连续转
	for _, sp in spins do
		local w = 2 * math.pi / sp.period
		local ang = w * (now - spinStart)
		for _, e in sp.parts do
			local pivot = CFrame.new(sp.center.X, e.part.Position.Y, sp.center.Z) * CFrame.Angles(0, ang, 0)
			e.part.CFrame = pivot * e.rel
			e.part.AssemblyAngularVelocity = Vector3.new(0, w, 0)
		end
		-- 转盘（SpinCarry）：站在上面的人跟着转，不会被打飞
		if sp.carry then
			local M0 = shared.EFAMovement
			if hrp and sp.lastAng and M0 and M0.grounded and M0.floorModel == sp.model then
				local da = ang - sp.lastAng
				local rel = hrp.Position - Vector3.new(sp.center.X, hrp.Position.Y, sp.center.Z)
				local turned = CFrame.Angles(0, da, 0) * rel
				hrp.CFrame = CFrame.new(Vector3.new(sp.center.X, hrp.Position.Y, sp.center.Z) + turned) * CFrame.Angles(0, da, 0) * hrp.CFrame.Rotation
			end
			sp.lastAng = ang
		elseif hrp and hum and now > hitCooldown then
			for _, e in sp.parts do
				local p = e.part
				local half = p.Size / 2
				local a = (p.CFrame * CFrame.new(0, 0, -half.Z)).Position
				local b = (p.CFrame * CFrame.new(0, 0, half.Z)).Position
				local feet = hrp.Position.Y - hrp.Size.Y / 2 - hum.HipHeight
				local overlapY = feet < p.Position.Y + half.Y and feet + 5 > p.Position.Y - half.Y
				if overlapY and segDist(hrp.Position, a, b) < 1.4 + half.X then
					-- 沿旋转方向打飞
					local r = Vector3.new(hrp.Position.X - sp.center.X, 0, hrp.Position.Z - sp.center.Z)
					local tangent = Vector3.new(-r.Z, 0, r.X).Unit * (w >= 0 and -1 or 1)
					-- 短暂进入物理状态，不让行走控制把速度吃掉，才能真的被打飞
					hum:ChangeState(Enum.HumanoidStateType.Physics)
					hrp.AssemblyLinearVelocity = tangent * 75 + r.Unit * 25 + Vector3.new(0, 45, 0)
					hitCooldown = now + 0.8
					Sfx.knock()
					task.delay(0.45, function()
						if hum.Parent then
							hum:ChangeState(Enum.HumanoidStateType.Freefall)
						end
					end)
					break
				end
			end
		end
	end

	-- 闪烁消失
	local M = shared.EFAMovement
	local floor = M and M.grounded and M.floorModel or nil
	for m, c in crumbles do
		if c.state == "idle" and floor == m then
			c.state = "shaking"
			c.t0 = now
			c.lastTick = 0
		end
		if c.state == "shaking" then
			local k = math.clamp((now - c.t0) / CRUMBLE_TIME, 0, 1)
			-- 闪烁频率 3 → 14 次/秒
			local freq = 3 + 11 * k
			local on = math.floor((now - c.t0) * freq * 2) % 2 == 0
			for i, p in c.parts do
				p.Color = on and c.colors[i] or Color3.new(1, 1, 1)
				p.Transparency = on and 0 or 0.35
			end
			if now - c.lastTick > 1 / freq then
				c.lastTick = now
				Sfx.tick(k)
			end
			if k >= 1 then
				c.state = "gone"
				c.t0 = now
				for _, p in c.parts do
					p.CanCollide = false
					p.CanQuery = false
					p.Transparency = 0.92
				end
			end
		elseif c.state == "gone" and now - c.t0 > CRUMBLE_BACK then
			c.state = "idle"
			for i, p in c.parts do
				p.CanCollide = true
				p.CanQuery = true
				p.Transparency = 0
				p.Color = c.colors[i]
			end
		end
	end

	-- 风：只在空中推人（站在平台上不会被吹下去）。侧风直接挪位置；上升气流把往上的速度顶到 WindY
	if hrp and hum then
		local inAir = hum.FloorMaterial == Enum.Material.Air
		local dt = math.min(now - (lastWindT or now), 0.05)
		lastWindT = now
		for _, w in winds do
			local l = w.zone.CFrame:PointToObjectSpace(hrp.Position)
			local h = w.zone.Size / 2
			if math.abs(l.X) <= h.X and math.abs(l.Y) <= h.Y and math.abs(l.Z) <= h.Z then
				if w.vec.Y > 0 then
					local v = hrp.AssemblyLinearVelocity
					if v.Y < w.vec.Y then
						hrp.AssemblyLinearVelocity = Vector3.new(v.X, math.min(w.vec.Y, v.Y + 90 * dt), v.Z)
					end
					if not inAir then
						hum:ChangeState(Enum.HumanoidStateType.Freefall)
					end
				elseif inAir then
					hrp.CFrame += Vector3.new(w.vec.X, 0, w.vec.Z) * dt
				end
			end
		end
	end

	-- 节拍平台：几组轮流出现（用服务器时间，大家看到的一样）；消失前 0.4 秒闪
	for _, b in beats do
		local cycle = b.period * b.groups
		local ph = t % cycle
		local active = math.floor(ph / b.period) == b.group
		local left = b.period - (ph % b.period)
		local warn = active and left < 0.4 and math.floor(left * 12) % 2 == 0
		if active ~= b.solid then
			b.solid = active
			for _, p in b.parts do
				p.CanCollide = active
				p.CanQuery = active
			end
		end
		for i, p in b.parts do
			p.Transparency = active and (warn and 0.5 or 0) or 0.85
			p.Color = active and b.colors[i] or Color3.fromRGB(120, 200, 255)
		end
	end

	-- 缩小平台：站上去开始缩，SHRINK_TIME 秒缩没，过一会长回来
	for m, c in shrinks do
		if c.state == "idle" and floor == m then
			c.state = "shrinking"
			c.t0 = now
		end
		if c.state == "shrinking" then
			local k = math.clamp((now - c.t0) / SHRINK_TIME, 0, 1)
			local sc = 1 - k * 0.85
			for _, e in c.parts do
				local cf = e.part.CFrame
				e.part.Size = Vector3.new(e.size.X * sc, e.size.Y, e.size.Z * sc)
				e.part.CFrame = cf
			end
			if k >= 1 then
				c.state = "gone"
				c.t0 = now
				for _, e in c.parts do
					e.part.CanCollide = false
					e.part.CanQuery = false
					e.part.Transparency = 1
				end
			end
		elseif c.state == "gone" and now - c.t0 > SHRINK_BACK then
			c.state = "idle"
			for _, e in c.parts do
				e.part.Size = e.size
				e.part.CanCollide = true
				e.part.CanQuery = true
				e.part.Transparency = 0
			end
		end
	end

	-- 记忆桥
	local phase = t % MEMORY_EVERY
	local show = phase < MEMORY_SHOW and not (phase > MEMORY_SHOW - 0.4 and math.floor(phase * 10) % 2 == 0)
	for _, mm in mems do
		for _, p in mm.parts do
			p.Color = show and MEMORY_FLASH or MEMORY_BASE
			p.Material = show and Enum.Material.Neon or Enum.Material.SmoothPlastic
		end
	end
end)
