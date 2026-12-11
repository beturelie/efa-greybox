--!strict
-- 紫雾坑测试区：一排 4 个坑，深度和雾的数值都能在面板里调。
-- 运行时由服务端脚本调用；编辑模式下也可以在命令栏执行：
--   require(game.ServerStorage.Builders.BuildFogTest).build(16, 26)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Blocks = require(Shared:WaitForChild("Blocks"))
local FogPit = require(Shared:WaitForChild("FogPit"))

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
	gui.Size = UDim2.fromScale(14, 4)
	gui.LightInfluence = 0
	gui.MaxDistance = dist or 150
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
	n.TextColor3 = Color3.fromRGB(230, 230, 230)
	n.TextStrokeTransparency = 0.4
	n.Text = note
	n.Parent = gui
end

local M = {}
M.Origin = Vector3.new(0, 0, -500)

-- 4 个坑：x 范围、z 范围、种类、深度怎么算、名字
local PITS = {
	{ x0 = -100, x1 = -72, z0 = 0, z1 = 24, kind = "spring", extra = 0, title = "1. 弹簧垫坑", note = "次高难度：找到发光的弹簧垫弹出去" },
	{ x0 = -50, x1 = -22, z0 = 0, z1 = 24, kind = "spring", extra = 10, title = "2. 弹簧垫坑（更深）", note = "次高难度：比 1 深 10 格" },
	{ x0 = 0, x1 = 28, z0 = 0, z1 = 24, kind = "climb", extra = 0, title = "3. 平台坑", note = "最高难度：沿坑壁的平台跳出去，没有弹簧垫" },
	{ x0 = 50, x1 = 90, z0 = 0, z1 = 32, kind = "climb", extra = 14, title = "4. 平台坑（大、更深）", note = "最高难度：比 3 深 14 格" },
}

local current: Folder? = nil

function M.build(springDepth: number, climbDepth: number): Folder
	if current then
		current:Destroy()
	end
	local root = workspace:FindFirstChild("EFA_Greybox") or Instance.new("Folder")
	root.Name = "EFA_Greybox"
	root.Parent = workspace
	local folder = Instance.new("Folder")
	folder.Name = "FogTest"
	local model = Instance.new("Model")
	model.Name = "FogTestArea"
	model.Parent = folder
	local X0, X1, Z0, Z1 = -112, 102, -30, 50
	-- 地面：坑之间、坑前后都铺上
	Blocks.box(model, "FloorFront", "Floor", Vector3.new(X0, -2, Z0), Vector3.new(X1, 0, 0))
	Blocks.box(model, "FloorBack", "Floor", Vector3.new(X0, -2, 32), Vector3.new(X1, 0, Z1))
	local x = X0
	for i, p in PITS do
		Blocks.box(model, "FloorGap" .. i, "Floor", Vector3.new(x, -2, 0), Vector3.new(p.x0, 0, 32))
		if p.z1 < 32 then
			Blocks.box(model, "FloorBehind" .. i, "Floor", Vector3.new(p.x0, -2, p.z1), Vector3.new(p.x1, 0, 32))
		end
		x = p.x1
	end
	Blocks.box(model, "FloorEnd", "Floor", Vector3.new(x, -2, 0), Vector3.new(X1, 0, 32))
	-- 四面围墙
	Blocks.box(model, "WallS", "Wall", Vector3.new(X0 - 2, 0, Z0 - 2), Vector3.new(X1 + 2, 16, Z0))
	Blocks.box(model, "WallN", "Wall", Vector3.new(X0 - 2, 0, Z1), Vector3.new(X1 + 2, 16, Z1 + 2))
	Blocks.box(model, "WallW", "Wall", Vector3.new(X0 - 2, 0, Z0), Vector3.new(X0, 16, Z1))
	Blocks.box(model, "WallE", "Wall", Vector3.new(X1, 0, Z0), Vector3.new(X1 + 2, 16, Z1))
	for i, p in PITS do
		local depth = (p.kind == "spring" and springDepth or climbDepth) + p.extra
		FogPit.build(model, { x0 = p.x0, x1 = p.x1, z0 = p.z0, z1 = p.z1, depth = depth, kind = p.kind, seed = i }, tostring(i))
		label(model, Vector3.new((p.x0 + p.x1) / 2, 7, p.z0 - 4), p.title, string.format("%s（深 %d）", p.note, depth))
	end
	label(model, Vector3.new(0, 10, -22), "紫雾坑测试区", "面板「紫雾坑」里调数值；改深度后点「重建测试坑」", 200)
	model.WorldPivot = CFrame.new()
	model:PivotTo(CFrame.new(M.Origin))
	folder.Parent = root
	current = folder
	return folder
end

M.Spawn = M.Origin + Vector3.new(0, 0, -20)

return M
