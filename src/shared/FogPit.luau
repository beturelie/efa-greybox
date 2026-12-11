--!strict
-- 紫雾坑（积木块里和测试区共用一份）。
-- 坑的数据：{ x0, x1, z0, z1, depth, kind = "spring" | "climb", pad = { x0, x1, z0, z1 }? }
--   spring（次高难度）：坑底一个发光的弹簧垫，弹出去。没有平台。
--   climb（最高难度）：沿坑壁一圈往上的平台，跳出去。没有弹簧垫。
-- 雾只填在坑里面：坑口有几层半透明紫色雾层（从上往下看不见底），外加缓慢翻滚的烟。
-- 看不见的 FogVolume 方块标出雾的范围：本机脚本（Fog.client）在里面就掉血、出声、把视野压短。

local Blocks = require(script.Parent:WaitForChild("Blocks"))
local Config = require(script.Parent:WaitForChild("Config"))

local FogPit = {}

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local LAYERS = { -0.5, -1.3, -2.1, -2.9 }

local function fogColor(): Color3
	local f = Config.Fog
	return Color3.fromRGB(f.ColorR, f.ColorG, f.ColorB)
end

local function plain(parent: Instance, name: string, cf: CFrame, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

-- 沿坑壁一圈（往里缩 inset）走 s 这么长，返回那里的位置
local function perimeterPoint(pit: any, inset: number, s: number): (number, number)
	local x0, x1, z0, z1 = pit.x0 + inset, pit.x1 - inset, pit.z0 + inset, pit.z1 - inset
	local w, d = x1 - x0, z1 - z0
	local L = 2 * (w + d)
	s = s % L
	if s < w then
		return x0 + s, z0
	end
	s -= w
	if s < d then
		return x1, z0 + s
	end
	s -= d
	if s < w then
		return x1 - s, z1
	end
	s -= w
	return x0, z1 - s
end

-- 平台坑：第一块从坑底跳得上去，每一级升 ≤ 4.5（走路就能跳上），最后一块顶在 -4.5，再一跳回到坑边
function FogPit.climbPlatforms(pit: any): { { x: number, z: number, top: number } }
	local depth = pit.depth
	local first, last = -depth + 3.5, -4.5
	local n = math.max(1, math.ceil((last - first) / 4.5) + 1)
	local step = n > 1 and (last - first) / (n - 1) or 0
	local out = {}
	local start = (pit.seed or 0) * 7
	for i = 0, n - 1 do
		local x, z = perimeterPoint(pit, 3, start + i * 9)
		table.insert(out, { x = x, z = z, top = first + i * step })
	end
	return out
end

function FogPit.build(model: Instance, pit: any, tag: string)
	local b = -pit.depth
	local x0, x1, z0, z1 = pit.x0, pit.x1, pit.z0, pit.z1
	local W, D = x1 - x0, z1 - z0
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	-- 坑壁和坑底
	Blocks.box(model, "PitWallS" .. tag, "Wall", Vector3.new(x0 - 2, b - 2, z0 - 2), Vector3.new(x1 + 2, -0.01, z0))
	Blocks.box(model, "PitWallN" .. tag, "Wall", Vector3.new(x0 - 2, b - 2, z1), Vector3.new(x1 + 2, -0.01, z1 + 2))
	Blocks.box(model, "PitWallW" .. tag, "Wall", Vector3.new(x0 - 2, b - 2, z0), Vector3.new(x0, -0.01, z1))
	Blocks.box(model, "PitWallE" .. tag, "Wall", Vector3.new(x1, b - 2, z0), Vector3.new(x1 + 2, -0.01, z1))
	local fl = Blocks.box(model, "PitFloor" .. tag, "Floor", Vector3.new(x0, b - 2, z0), Vector3.new(x1, b, z1))
	for _, p in fl:GetDescendants() do
		if p:IsA("BasePart") then
			p.Color = Color3.fromRGB(55, 35, 70)
		end
	end

	if pit.kind == "climb" then
		for i, pl in FogPit.climbPlatforms(pit) do
			Blocks.box(model, string.format("PitStep%s_%d", tag, i), "Platform", Vector3.new(pl.x - 2, pl.top - 2, pl.z - 2), Vector3.new(pl.x + 2, pl.top, pl.z + 2))
		end
	else
		local pad = pit.pad or { x0 = x1 - 6, x1 = x1, z0 = z1 - 6, z1 = z1 }
		local pm = Blocks.box(model, "PitSpring" .. tag, "Bounce", Vector3.new(pad.x0, b, pad.z0), Vector3.new(pad.x1, b + 0.6, pad.z1), true, { BounceHeight = pit.depth + 6, NoCheckpoint = true })
		local pp = pm:FindFirstChildWhichIsA("BasePart", true)
		if pp then
			local light = Instance.new("PointLight")
			light.Name = "PitGlow"
			light.Range = 14
			light.Brightness = Config.Fog.PadGlow
			light.Color = Color3.fromRGB(255, 170, 90)
			light.Parent = pp
		end
	end

	-- 雾的范围（看不见）
	local vol = plain(model, "FogVolume", CFrame.new(cx, b / 2 - 0.2, cz), Vector3.new(W, pit.depth - 0.4, D))
	vol.Transparency = 1
	vol:SetAttribute("FogVolume", true)
	-- 坑口几层雾
	local col = fogColor()
	for i, y in LAYERS do
		local l = plain(model, "FogLayer", CFrame.new(cx, y, cz), Vector3.new(W, 0.2, D))
		l.Material = Enum.Material.SmoothPlastic
		l.Color = col
		l.Transparency = 1 - Config.Fog.Density
		l:SetAttribute("FogLayer", i)
	end
	-- 翻滚的烟
	local em = plain(model, "FogSmoke", CFrame.new(cx, -1.6, cz), Vector3.new(W, 1, D))
	em.Transparency = 1
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "FogSmoke"
	pe.Texture = SMOKE
	pe.Color = ColorSequence.new(col)
	pe.LightEmission = 0.15
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(1, 12) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.55), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(4, 7)
	pe.Rate = math.clamp(W * D / 60, 4, 40)
	pe.Speed = NumberRange.new(0.3, 1)
	pe.SpreadAngle = Vector2.new(80, 80)
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-12, 12)
	pe.Acceleration = Vector3.new(0, -0.15, 0)
	pe.Parent = em
end

return FogPit
