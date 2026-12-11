--!strict
-- 按 Play 时，让搭建场地里摆的东西直接能玩：
--   跷跷板标记 → 真的跷跷板 + 重箱子；记忆平台每排随机一块是真的；平台顶盖按高度上色（一楼黄、二楼绿、三楼青）。
-- 紫雾坑标记在场地里只是个紫色方块（场地地板挖不了洞），要看效果就用面板「只用我搭的积木块生成地图」。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SeesawRig = require(Shared:WaitForChild("SeesawRig"))

return function()
	local root = workspace:FindFirstChild("EFA_Greybox")
	local site = root and root:FindFirstChild("BuildSite")
	if not site then
		return
	end
	local floorY = 0
	local sf = site:FindFirstChild("SiteFloor", true)
	if sf and sf:IsA("BasePart") then
		floorY = sf.Position.Y + sf.Size.Y / 2
	end
	local rows: { [Instance]: { [number]: { Model } } } = {}
	for _, d in site:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("SeesawMarker") then
			local s = d.Size
			local half = math.max(s.X, s.Z) / 2
			local width = math.min(s.X, s.Z)
			local py = (d:GetAttribute("PivotHeight") :: number?) or 5.5
			local p = d.Position
			local base = Vector3.new(p.X, floorY, p.Z)
			SeesawRig.build(d.Parent :: Instance, {
				pivot = base + Vector3.new(0, py, 0),
				half = half,
				width = width,
				tilt = math.asin(math.clamp(py / half, 0, 0.9)),
				box = base + Vector3.new(width / 2 + 5, 0, -half + 4),
				zoneA = base + Vector3.new(-width / 2 - 14, 0, -half - 8),
				zoneB = base + Vector3.new(width / 2 + 14, 40, half + 8),
			})
			d.Transparency = 1
		elseif d:IsA("BasePart") and d.Name == "Cap" then
			d.Color = Config.CapColor(d.Position.Y + d.Size.Y / 2 - floorY)
		elseif d:IsA("Model") and typeof(d:GetAttribute("MemoryRow")) == "number" then
			local parent = d.Parent :: Instance
			rows[parent] = rows[parent] or {}
			local r = d:GetAttribute("MemoryRow") :: number
			rows[parent][r] = rows[parent][r] or {}
			table.insert(rows[parent][r], d)
		end
	end
	for _, byRow in rows do
		for _, list in byRow do
			local real = math.random(1, #list)
			for i, m in list do
				m:SetAttribute("MemoryReal", i == real)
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
	end
end
