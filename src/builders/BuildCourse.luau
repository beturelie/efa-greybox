--!strict
-- 按 Course 数据生成长赛道、大厅和交付点。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Blocks = require(Shared:WaitForChild("Blocks"))
local Course = require(Shared:WaitForChild("Course"))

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
	local old = root:FindFirstChild("Course")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Course"
	folder.Parent = root

	for _, h in Course.Hub do
		Blocks.box(folder, h.name, "Floor", h.a, h.b)
	end
	for _, b in Course.Blocks do
		Blocks.box(folder, b.name, b.kind, b.a, b.b, nil, b.attrs)
	end
	for _, l in Course.Labels do
		label(folder, l.pos, l.title, l.note)
	end

	-- 交付点已搬到积木地图的起点房间

	return folder
end
