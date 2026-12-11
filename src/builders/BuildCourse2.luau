--!strict
-- 生成机关赛道、跷跷板、重箱子，以及包住整张地图的地面和围墙。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Blocks = require(Shared:WaitForChild("Blocks"))
local Course = require(Shared:WaitForChild("Course"))
local Course2 = require(Shared:WaitForChild("Course2"))
local SeesawRig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SeesawRig"))

local function label(parent: Instance, pos: Vector3, title: string, note: string)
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
	gui.Size = UDim2.fromScale(16, 4)
	gui.LightInfluence = 0
	gui.MaxDistance = 140
	gui.Parent = anchor
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 0.6)
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.3
	t.Text = title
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
	n.Parent = gui
end

return function(): Folder
	local root = workspace:FindFirstChild("EFA_Greybox")
	if not root then
		root = Instance.new("Folder")
		root.Name = "EFA_Greybox"
		root.Parent = workspace
	end
	for _, n in { "Course2", "World" } do
		local old = root:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = "Course2"
	folder.Parent = root

	for _, b in Course2.Blocks do
		local collide = b.kind ~= "Hazard"
		Blocks.box(folder, b.name, b.kind, b.a, b.b, collide, b.attrs)
	end
	for _, sh in Course2.Shapes do
		Blocks.shape(folder, sh.name, sh.shape, sh.top, sh.diameter, sh.thick, nil, sh.attrs)
	end
	for _, bm in Course2.Beams do
		Blocks.beam(folder, bm.name, bm.a, bm.b, bm.width, 1)
	end
	for _, l in Course2.Labels do
		label(folder, l.pos, l.title, l.note)
	end

	-- 记忆桥：每排随机一块是真的；假的没有碰撞，踩上去会掉下去
	local rows: { [number]: { Model } } = {}
	for _, m in folder:GetChildren() do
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
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") then
					p.Color = Color3.fromRGB(205, 205, 210) -- 真假都一样的浅灰
				end
			end
			if i ~= real then
				for _, p in m:GetDescendants() do
					if p:IsA("BasePart") then
						p.CanCollide = false
						p.CanQuery = false
					end
				end
			end
		end
	end

	-- 跷跷板 + 重箱子（和积木块里用的是同一份通用搭法，由 Seesaw.server 控制）
	do
		local ss = Course2.Seesaw
		local z = Course2.HeavyZone
		SeesawRig.build(folder, { pivot = ss.pivot, half = ss.half, width = ss.width, tilt = ss.tilt, box = Course2.HeavyBoxStart, zoneA = z.a, zoneB = z.b })
		local lo = z.a:Min(z.b)
		label(folder, Vector3.new(lo.X + 4, 6, lo.Z + 2), "黄线内", "重箱子带出黄线会回到原处")
	end

	-- 整张地图：铺满地面 + 四面围墙，不留能掉进虚空的地方
	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = root
	local x0, x1 = -240, 320
	local z0, z1 = -112, math.max(Course.Length, Course2.End) + 20
	local H = 160
	Blocks.box(world, "WorldFloor", "Floor", Vector3.new(x0, -3, z0), Vector3.new(x1, -0.2, z1))
	Blocks.box(world, "BoundW", "Bound", Vector3.new(x0 - 2, -3, z0), Vector3.new(x0, H, z1))
	Blocks.box(world, "BoundE", "Bound", Vector3.new(x1, -3, z0), Vector3.new(x1 + 2, H, z1))
	Blocks.box(world, "BoundS", "Bound", Vector3.new(x0 - 2, -3, z0 - 2), Vector3.new(x1 + 2, H, z0))
	Blocks.box(world, "BoundN", "Bound", Vector3.new(x0 - 2, -3, z1), Vector3.new(x1 + 2, H, z1 + 2))
	Blocks.box(world, "Ceiling", "Bound", Vector3.new(x0 - 2, H, z0 - 2), Vector3.new(x1 + 2, H + 2, z1 + 2))
	-- 天花板做成半透明，不挡天光
	local ceil = world:FindFirstChild("Ceiling")
	if ceil then
		for _, p in ceil:GetDescendants() do
			if p:IsA("BasePart") then
				p.Transparency = 0.85
				p.CastShadow = false
			end
		end
	end

	return folder
end
