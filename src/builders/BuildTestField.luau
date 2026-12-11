--!strict
-- 按 TestField 数据生成跳跃测试场。
-- 运行时由服务端脚本调用；编辑模式下也可以在命令栏执行：
--   require(game.ServerStorage.Builders.BuildTestField)()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Blocks = require(Shared:WaitForChild("Blocks"))
local TestField = require(Shared:WaitForChild("TestField"))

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
	gui.Size = UDim2.fromScale(14, 4)
	gui.LightInfluence = 0
	gui.MaxDistance = 150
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

return function(): Folder
	local root = workspace:FindFirstChild("EFA_Greybox")
	if root then
		local old = root:FindFirstChild("TestField")
		if old then
			old:Destroy()
		end
	else
		root = Instance.new("Folder")
		root.Name = "EFA_Greybox"
		root.Parent = workspace
	end

	local field = Instance.new("Folder")
	field.Name = "TestField"
	field.Parent = root

	local w = TestField.Width
	local cx = TestField.CenterX
	-- 地面：顶面 y = 0
	Blocks.box(field, "Ground", "Floor", Vector3.new(cx - w / 2, -2, 16), Vector3.new(cx + w / 2, 0, -96))

	-- 地面刻度线：每 4 stud 一条，每 8 stud 加粗（不参与碰撞）
	local lines = Instance.new("Folder")
	lines.Name = "GroundLines"
	lines.Parent = field
	for z = 12, -92, -4 do
		local thick = (z % 8 == 0) and 0.3 or 0.12
		Blocks.box(lines, "Line", "Line", Vector3.new(cx - w / 2, 0, z - thick / 2), Vector3.new(cx + w / 2, 0.02, z + thick / 2), false)
	end

	for _, lane in TestField.Lanes do
		local f = Instance.new("Folder")
		f.Name = lane.id
		f.Parent = field
		for _, b in lane.blocks do
			Blocks.box(f, b.name, b.kind, b.a, b.b)
		end
		label(f, Vector3.new(lane.x, 9, 6), lane.label, lane.note)
	end

	local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
	if not spawn then
		spawn = Instance.new("SpawnLocation")
		spawn.Parent = workspace
	end
	spawn.Anchored = true
	spawn.Size = Vector3.new(6, 0.2, 6)
	spawn.CFrame = CFrame.new(TestField.Lanes[1].x, 0.1, 8)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 0.5
	spawn.CanCollide = false

	local base = workspace:FindFirstChild("Baseplate")
	if base then
		base:Destroy()
	end

	return field
end
