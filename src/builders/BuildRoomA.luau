--!strict
-- 按 RoomA 数据生成房间 A。编辑模式下也可以在命令栏执行：
--   require(game.ServerStorage.Builders.BuildRoomA)()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Blocks = require(Shared:WaitForChild("Blocks"))
local RoomA = require(Shared:WaitForChild("RoomA"))

return function(): Folder
	local root = workspace:FindFirstChild("EFA_Greybox")
	if not root then
		root = Instance.new("Folder")
		root.Name = "EFA_Greybox"
		root.Parent = workspace
	end
	local old = root:FindFirstChild("RoomA")
	if old then
		old:Destroy()
	end
	local room = Instance.new("Folder")
	room.Name = "RoomA"
	room.Parent = root
	for _, b in RoomA.Blocks do
		local m = Blocks.box(room, b.name, b.kind, b.a, b.b, nil, b.attrs)
		if b.kind == "Shortcut" and m.PrimaryPart then
			-- 头顶的提示字
			local gui = Instance.new("BillboardGui")
			gui.Name = "ShortcutLabel"
			gui.Size = UDim2.fromScale(10, 2.5)
			gui.StudsOffset = Vector3.new(0, 4, 0)
			gui.LightInfluence = 0
			gui.MaxDistance = 120
			gui.Parent = m.PrimaryPart
			local t = Instance.new("TextLabel")
			t.Name = "Text"
			t.BackgroundTransparency = 1
			t.Size = UDim2.fromScale(1, 1)
			t.TextScaled = true
			t.Font = Enum.Font.GothamBold
			t.TextColor3 = Color3.fromRGB(220, 200, 255)
			t.TextStrokeTransparency = 0.3
			t.Text = "捷径：到过" .. tostring(b.attrs and b.attrs.UnlockLabel or "") .. "后解锁"
			t.Parent = gui
		end
	end
	return room
end
