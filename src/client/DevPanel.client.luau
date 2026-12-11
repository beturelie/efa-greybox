--!strict
-- 调参面板（按 P 打开/关闭）+ 上一跳数据 + 显示碰撞框 + 传送到各跑道 + 自动跳点测试。

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local TestField = require(Shared:WaitForChild("TestField"))
local RoomA = require(Shared:WaitForChild("RoomA"))
local Course = require(Shared:WaitForChild("Course"))
local ReachTest = require(script.Parent:WaitForChild("ReachTest"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local player = Players.LocalPlayer
local P = Config.Jump
local T = Config.Toggles

local defaults = table.clone(P)
local defaultToggles = table.clone(T)

local gui = Instance.new("ScreenGui")
gui.Name = "EFA_DevPanel"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local FONT = Enum.Font.Gotham
local BOLD = Enum.Font.GothamBold

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = FONT
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextSize = 16
	t.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in props do
		(t :: any)[k] = v
	end
	t.Parent = parent
	return t
end

local function button(parent: Instance, label: string, w: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(w, 28)
	b.BackgroundColor3 = Color3.fromRGB(60, 64, 72)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = BOLD
	b.TextSize = 15
	b.Text = label
	b.AutoButtonColor = true
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b
	b.Parent = parent
	b.MouseButton1Click:Connect(onClick)
	return b
end

-- 准星
local cross = Instance.new("Frame")
cross.AnchorPoint = Vector2.new(0.5, 0.5)
cross.Position = UDim2.fromScale(0.5, 0.5)
cross.Size = UDim2.fromOffset(6, 6)
cross.BackgroundColor3 = Color3.new(1, 1, 1)
cross.BackgroundTransparency = 0.2
local cc = Instance.new("UICorner")
cc.CornerRadius = UDim.new(1, 0)
cc.Parent = cross
cross.Parent = gui

-- 角落提示和上一跳数据
local hint = text(gui, {
	Position = UDim2.fromOffset(12, 10),
	Size = UDim2.fromOffset(300, 20),
	TextSize = 14,
	TextTransparency = 0.3,
	Text = "P：调参面板　V：切换第一/第三人称",
})
local stats = text(gui, {
	Position = UDim2.new(0, 12, 1, -64),
	Size = UDim2.fromOffset(420, 52),
	TextSize = 18,
	TextYAlignment = Enum.TextYAlignment.Bottom,
	TextStrokeTransparency = 0.5,
	Text = "",
})

-- 体力条（屏幕下方中间偏上，给以后的 4 格物品栏留位置）
local staminaBack = Instance.new("Frame")
staminaBack.AnchorPoint = Vector2.new(0.5, 1)
staminaBack.Position = UDim2.new(0.5, 0, 1, -110)
staminaBack.Size = UDim2.fromOffset(240, 8)
staminaBack.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
staminaBack.BackgroundTransparency = 0.4
staminaBack.BorderSizePixel = 0
staminaBack.Parent = gui
local staminaFill = Instance.new("Frame")
staminaFill.Size = UDim2.fromScale(1, 1)
staminaFill.BackgroundColor3 = Color3.fromRGB(240, 240, 240)
staminaFill.BorderSizePixel = 0
staminaFill.Parent = staminaBack

-- 血条：右上角红色分格条，不显示数字。掉血的格子闪一下，回血的格子亮一下。
local Health = Config.Health
local hpFrame = Instance.new("Frame")
hpFrame.AnchorPoint = Vector2.new(1, 0)
hpFrame.Position = UDim2.new(1, -16, 0, 16)
hpFrame.Size = UDim2.fromOffset(Health.Segments * 26, 18)
hpFrame.BackgroundTransparency = 1
hpFrame.Parent = gui
local hpSegs: { Frame } = {}
for i = 1, Health.Segments do
	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset((i - 1) * 26, 0)
	back.Size = UDim2.fromOffset(23, 18)
	back.BackgroundColor3 = Color3.fromRGB(40, 20, 20)
	back.BackgroundTransparency = 0.3
	back.BorderSizePixel = 0
	back.Parent = hpFrame
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(225, 45, 45)
	fill.BorderSizePixel = 0
	fill.Parent = back
	hpSegs[i] = back
end
local lastHP = -1

-- 血量低：屏幕四周慢慢出现血渍、画面偏红（血越少越明显，40% 以下开始）
local Lighting = game:GetService("Lighting")
local lowCC = Instance.new("ColorCorrectionEffect")
lowCC.Name = "EFA_LowHP"
lowCC.Parent = Lighting
local vignette = Instance.new("Frame")
vignette.Name = "LowHP"
vignette.Size = UDim2.fromScale(1, 1)
vignette.BackgroundTransparency = 1
vignette.ZIndex = 0
vignette.Parent = gui
local edges: { Frame } = {}
for i, spec in {
	{ UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.22), 90 },
	{ UDim2.fromScale(0, 0.78), UDim2.fromScale(1, 0.22), -90 },
	{ UDim2.fromScale(0, 0), UDim2.fromScale(0.18, 1), 0 },
	{ UDim2.fromScale(0.82, 0), UDim2.fromScale(0.18, 1), 180 },
} do
	local f = Instance.new("Frame")
	f.Position = spec[1]
	f.Size = spec[2]
	f.BackgroundColor3 = Color3.fromRGB(120, 0, 0)
	f.BorderSizePixel = 0
	f.ZIndex = 0
	local g = Instance.new("UIGradient")
	g.Rotation = spec[3]
	g.Transparency = NumberSequence.new(0, 1)
	g.Parent = f
	f.Parent = vignette
	edges[i] = f
end
-- 几块血渍（圆角方块，贴在屏幕边上）
local splats: { Frame } = {}
local rng = Random.new(7)
for i = 1, 14 do
	local f = Instance.new("Frame")
	local side = i % 4
	local a = rng:NextNumber(0.05, 0.95)
	local sz = rng:NextInteger(40, 120)
	local pos = ({
		UDim2.new(a, 0, 0, rng:NextInteger(-20, 30)),
		UDim2.new(a, 0, 1, -rng:NextInteger(30, 90)),
		UDim2.new(0, rng:NextInteger(-20, 40), a, 0),
		UDim2.new(1, -rng:NextInteger(40, 100), a, 0),
	})[side + 1]
	f.Position = pos
	f.Size = UDim2.fromOffset(sz, math.floor(sz * rng:NextNumber(0.6, 1.2)))
	f.Rotation = rng:NextInteger(0, 90)
	f.BackgroundColor3 = Color3.fromRGB(rng:NextInteger(90, 140), 0, 0)
	f.BorderSizePixel = 0
	f.ZIndex = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	f.Parent = vignette
	splats[i] = f
end
local function setLowHP(frac: number)
	-- frac：血量比例。0.4 以上完全没有，越低越重
	local k = math.clamp((0.4 - frac) / 0.4, 0, 1)
	local pulse = k > 0 and (0.85 + 0.15 * math.sin(os.clock() * (3 + 4 * k))) or 1
	for _, f in edges do
		f.BackgroundTransparency = 1 - 0.75 * k * pulse
	end
	for i, f in splats do
		local need = i / #splats -- 血越少，出现的血渍越多
		f.BackgroundTransparency = k >= need * 0.9 and (1 - 0.55 * k) or 1
	end
	lowCC.TintColor = Color3.new(1, 1 - 0.35 * k, 1 - 0.35 * k)
	lowCC.Saturation = -0.3 * k
end

-- 面板
local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.new(1, -12, 0, 12)
panel.Size = UDim2.new(0, 400, 1, -24)
panel.BackgroundColor3 = Color3.fromRGB(24, 26, 30)
panel.BackgroundTransparency = 0.08
panel.Visible = false
panel.Parent = gui
local pc = Instance.new("UICorner")
pc.CornerRadius = UDim.new(0, 10)
pc.Parent = panel

-- 打开面板时释放鼠标（第一人称下需要一个 Modal 按钮）
local modal = Instance.new("TextButton")
modal.Modal = true
modal.BackgroundTransparency = 1
modal.Text = ""
modal.Size = UDim2.fromOffset(0, 0)
modal.Parent = panel

local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.fromOffset(12, 12)
scroll.Size = UDim2.new(1, -24, 1, -24)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 6
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.new()
scroll.Parent = panel
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 6)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = scroll

local order = 0
local function row(height: number): Frame
	order += 1
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, -8, 0, height)
	f.LayoutOrder = order
	f.Parent = scroll
	return f
end
local function heading(s: string)
	local r = row(28)
	text(r, { Size = UDim2.fromScale(1, 1), Font = BOLD, TextSize = 18, Text = s })
end

local refreshers: { () -> () } = {}
local function refreshAll()
	for _, f in refreshers do
		f()
	end
end

-- 推导出的数字
heading("按当前数值算出来")
local derivedLabel: TextLabel
do
	local r = row(72)
	derivedLabel = text(r, { Size = UDim2.fromScale(1, 1), TextSize = 15, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	table.insert(refreshers, function()
		local d = Config.Derived()
		-- 实际能过的距离要加上身体宽度（约 2），实际能上的高度要加上擦边容差
		local effH = P.Height + (T.LedgeAssist and P.LedgeAssist or 0)
		local effW = d.WalkReach + 2
		local effS = d.SprintReach + 2
		derivedLabel.Text = string.format(
			"重力 %.0f，起跳速度 %.1f，空中 %.2f 秒\n实际能上的高度约 %.1f，走路缺口约 %.1f，冲刺缺口约 %.1f\n「要用心」上限（85%%）：高 %.1f，走路 %.1f，冲刺 %.1f",
			d.Gravity, d.JumpVelocity, d.AirTime, effH, effW, effS, effH * 0.85, effW * 0.85, effS * 0.85
		)
	end)
end

-- 高亮上次改过的那一行（黄底），找起来不用反复翻
local lastChanged: Frame? = nil
local function markChanged(r: Frame)
	if lastChanged and lastChanged ~= r then
		lastChanged.BackgroundTransparency = 1
	end
	lastChanged = r
	r.BackgroundColor3 = Color3.fromRGB(120, 100, 30)
	r.BackgroundTransparency = 0.25
end

local function numberRow(tbl: any, item: any, onSet: (() -> ())?)
	local r = row(30)
	text(r, { Size = UDim2.new(0, 170, 1, 0), Text = item.label, TextSize = 15 })
	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(210, 1)
	box.Size = UDim2.fromOffset(80, 28)
	box.BackgroundColor3 = Color3.fromRGB(44, 47, 54)
	box.TextColor3 = Color3.new(1, 1, 1)
	box.Font = FONT
	box.TextSize = 16
	box.ClearTextOnFocus = false
	box.Parent = r
	local function show()
		box.Text = string.format("%g", tbl[item.key])
	end
	local function set(v: number)
		v = math.clamp(math.round(v / item.step) * item.step, item.min, item.max)
		tbl[item.key] = v
		markChanged(r)
		if onSet then
			onSet()
		end
		refreshAll()
	end
	local minus = button(r, "−", 32, function()
		set(tbl[item.key] - item.step)
	end)
	minus.Position = UDim2.fromOffset(174, 1)
	local plus = button(r, "+", 32, function()
		set(tbl[item.key] + item.step)
	end)
	plus.Position = UDim2.fromOffset(294, 1)
	box.FocusLost:Connect(function()
		local n = tonumber(box.Text)
		if n then
			set(n)
		else
			show()
		end
	end)
	table.insert(refreshers, show)
end

heading("跳跃数值")
for _, item in Config.JumpUI do
	numberRow(P, item)
end

heading("开关")
for _, item in Config.ToggleUI do
	local r = row(30)
	text(r, { Size = UDim2.new(0, 200, 1, 0), Text = item.label, TextSize = 15 })
	local b: TextButton
	b = button(r, "", 70, function()
		(T :: any)[item.key] = not (T :: any)[item.key]
		markChanged(r)
		refreshAll()
	end)
	b.Position = UDim2.fromOffset(210, 1)
	table.insert(refreshers, function()
		local on = (T :: any)[item.key]
		b.Text = on and "开" or "关"
		b.BackgroundColor3 = on and Color3.fromRGB(46, 140, 90) or Color3.fromRGB(90, 60, 60)
	end)
end

heading("紫雾坑（只在本机生效）")
local fogDefaults = table.clone(Config.Fog)
for _, item in Config.FogUI do
	numberRow(Config.Fog, item)
end
do
	local r = row(30)
	button(r, "重建测试坑", 120, function()
		(ReplicatedStorage:WaitForChild("EFA_RebuildFogTest") :: RemoteEvent):FireServer(Config.Fog.TestSpringDepth, Config.Fog.TestClimbDepth)
	end)
	local tpb = button(r, "去紫雾坑测试区", 140, function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = CFrame.new(0, 3.5, -520)
		end
	end)
	tpb.Position = UDim2.fromOffset(124, 0)
	local rb = button(r, "雾恢复默认", 110, function()
		for k, v in fogDefaults do
			(Config.Fog :: any)[k] = v
		end
		refreshAll()
	end)
	rb.Position = UDim2.fromOffset(268, 0)
end

heading("额外撤离点机关（下次按按钮时生效）")
do
	local exitRemote = ReplicatedStorage:WaitForChild("EFA_ExitConfig") :: RemoteEvent
	for _, item in Config.ExitsUI do
		numberRow(Config.Exits, item, function()
			exitRemote:FireServer(item.key, (Config.Exits :: any)[item.key])
		end)
	end
end

heading("操作")
local status: TextLabel
do
	local r = row(30)
	button(r, "输出参数", 110, function()
		local lines = { "-- 复制到 Config.luau 的 Config.Jump / Config.Toggles" , "Config.Jump = {" }
		for _, item in Config.JumpUI do
			table.insert(lines, string.format("\t%s = %g,", item.key, (P :: any)[item.key]))
		end
		table.insert(lines, "}")
		table.insert(lines, "Config.Toggles = {")
		for _, item in Config.ToggleUI do
			table.insert(lines, string.format("\t%s = %s,", item.key, tostring((T :: any)[item.key])))
		end
		table.insert(lines, "}")
		table.insert(lines, "Config.Exits: LeverTime = " .. Config.Exits.LeverTime .. ", DeliveryNeed = " .. Config.Exits.DeliveryNeed)
		table.insert(lines, "Config.Fog = {")
		for _, item in Config.FogUI do
			table.insert(lines, string.format("\t%s = %g,", item.key, (Config.Fog :: any)[item.key]))
		end
		table.insert(lines, "}")
		print(table.concat(lines, "\n"))
		status.Text = "已输出到 Studio 的输出窗口"
	end)
	local reset = button(r, "恢复默认", 110, function()
		for k, v in defaults do
			(P :: any)[k] = v
		end
		for k, v in defaultToggles do
			(T :: any)[k] = v
		end
		refreshAll()
		status.Text = "已恢复默认"
	end)
	reset.Position = UDim2.fromOffset(118, 0)
	local test = button(r, "自动跳点测试", 140, function()
		if ReachTest.running then
			return
		end
		task.spawn(function()
			local results = ReachTest.run(function(s)
				status.Text = s
			end)
			local pass, bad = 0, {}
			for _, res in results do
				if res.ok then
					pass += 1
				else
					table.insert(bad, res.name)
				end
			end
			status.Text = string.format("测试完成：%d/%d 符合设计", pass, #results)
				.. (#bad > 0 and ("\n不符：" .. table.concat(bad, "、")) or "")
		end)
	end)
	test.Position = UDim2.fromOffset(236, 0)
	local r3 = row(30)
	button(r3, "重开回合", 110, function()
		(ReplicatedStorage:WaitForChild("EFA_RestartRound") :: RemoteEvent):FireServer()
		status.Text = "这一班已重开：地图重新生成，物资重新刷新"
	end)
	local rg = button(r3, "重新生成地图", 130, function()
		(ReplicatedStorage:WaitForChild("EFA_Regenerate") :: RemoteEvent):FireServer()
		status.Text = "积木地图已重新生成（拼法写在输出窗口里）"
	end)
	rg.Position = UDim2.fromOffset(114, 0)
	local r4 = row(30)
	button(r4, "只用我搭的积木块生成", 190, function()
		(ReplicatedStorage:WaitForChild("EFA_Regenerate") :: RemoteEvent):FireServer(true)
		status.Text = "只用你搭的积木块重新生成了地图（没搭的话还是原来的）。点「积木地图起点」过去看"
	end)
	local site = button(r4, "去搭建场地", 120, function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = CFrame.new(0, 3.5, -1110)
		end
	end)
	site.Position = UDim2.fromOffset(194, 0)
	local r2 = row(44)
	status = text(r2, { Size = UDim2.fromScale(1, 1), TextSize = 14, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "" })
end

heading("音效（贴素材库 ID，回车后自动试听）")
do
	local r0 = row(36)
	text(r0, { Size = UDim2.fromScale(1, 1), TextSize = 13, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Studio 工具箱 → 音频 → 选一个声音右键「复制素材 ID」，贴到下面。留空 = 用内置的临时声音。" })
	for _, d in Config.Sounds do
		local r = row(30)
		text(r, { Size = UDim2.new(0, 150, 1, 0), Text = d.name, TextSize = 13, TextWrapped = true })
		local box = Instance.new("TextBox")
		box.Position = UDim2.fromOffset(154, 1)
		box.Size = UDim2.fromOffset(170, 28)
		box.BackgroundColor3 = Color3.fromRGB(44, 47, 54)
		box.TextColor3 = Color3.new(1, 1, 1)
		box.PlaceholderText = "（内置）"
		box.Font = FONT
		box.TextSize = 13
		box.ClearTextOnFocus = false
		box.Text = string.gsub(d.id, "rbxassetid://", "")
		box.Parent = r
		local key = d.key
		local function apply()
			markChanged(r)
			Sfx.setSlot(key, box.Text)
			print(string.format("[EFA] 音效 %s（%s） = %s", key, d.name, d.id == "" and "内置" or d.id))
			task.delay(0.6, function()
				Sfx.preview(key)
			end)
		end
		box.FocusLost:Connect(function(enter)
			if enter then
				apply()
			end
		end)
		local b = button(r, "试听", 56, function()
			Sfx.setSlot(key, box.Text)
			Sfx.preview(key)
		end)
		b.Position = UDim2.fromOffset(330, 1)
		b.TextSize = 13
	end
end

heading("传送")
local function tp(pos: Vector3)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.new(pos + Vector3.new(0, 3.5, 0))
	end
end
do
	local r = row(30)
	button(r, "积木地图起点", 120, function()
		local sp = (ReplicatedStorage:WaitForChild("EFA_Round") :: Instance):GetAttribute("Spawn")
		if typeof(sp) == "Vector3" then
			tp(sp)
		end
	end)
end
do
	local r = row(30)
	button(r, "长赛道起点", 120, function()
		tp(Vector3.new(-120, 4, 50))
	end)
	local mb = button(r, "机关赛道起点", 120, function()
		tp(Vector3.new(200, 4, 56))
	end)
	mb.Position = UDim2.fromOffset(124, 0)
	local sb = button(r, "跷跷板", 120, function()
		tp(Vector3.new(250, 0, 64))
	end)
	sb.Position = UDim2.fromOffset(248, 0)
	local i = 0
	local rr = r
	for _, route in Course.Routes do
		if i % 3 == 0 then
			rr = row(30)
		end
		local b = button(rr, string.gsub(route.name, "长赛道 ", ""), 120, function()
			tp(route.start)
		end)
		b.Position = UDim2.fromOffset((i % 3) * 124, 0)
		b.TextSize = 13
		i += 1
	end
end
do
	local r = row(30)
	button(r, "房间 A 门口", 120, function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = CFrame.new(RoomA.Spawn + Vector3.new(0, 3.5, 0))
		end
	end)
end
do
	local per = 3
	local r: Frame? = nil
	for i, lane in TestField.Lanes do
		if (i - 1) % per == 0 then
			r = row(30)
		end
		local b = button(r :: Frame, lane.label, 120, function()
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = CFrame.new(lane.x, 3.5, 4)
			end
		end)
		b.Position = UDim2.fromOffset(((i - 1) % per) * 124, 0)
		b.TextSize = 13
	end
end

refreshAll()

local function setOpen(open: boolean)
	panel.Visible = open
	hint.Visible = not open
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.P then
		setOpen(not panel.Visible)
	elseif input.KeyCode == Enum.KeyCode.V then
		T.ThirdPerson = not T.ThirdPerson
		refreshAll()
	end
end)

-- 碰撞框显示
local boxes: { SelectionBox } = {}
local showing = false
local function updateCollision()
	if T.ShowCollision == showing then
		return
	end
	showing = T.ShowCollision
	for _, b in boxes do
		b:Destroy()
	end
	table.clear(boxes)
	if showing then
		local root = workspace:FindFirstChild("EFA_Greybox")
		if root then
			for _, d in root:GetDescendants() do
				if d:IsA("BasePart") and d.CanCollide and d.Parent and d.Parent.Name == "Collision" then
					local s = Instance.new("SelectionBox")
					s.Adornee = d
					s.LineThickness = 0.06
					s.Color3 = Color3.fromRGB(255, 60, 60)
					s.Parent = gui
					table.insert(boxes, s)
				end
			end
		end
	end
end

-- 镜头：第一人称 / 第三人称
local hpRemote = ReplicatedStorage:WaitForChild("EFA_SetMaxHealth") :: RemoteEvent
local sentHP = -1
local camMode = ""
local camDist = -1
local function updateCamera()
	local mode = T.ThirdPerson and "third" or "first"
	local dist = T.ThirdPerson and P.ThirdPersonDistance or 0.5
	if mode ~= camMode or dist ~= camDist then
		camMode = mode
		camDist = dist
		if mode == "third" then
			-- 先把镜头放到设定的距离，下一帧再放开范围：之后滚轮可以自由拉近拉远，
			-- 拉到最近会自动变成第一人称（Roblox 默认行为）
			player.CameraMode = Enum.CameraMode.Classic
			player.CameraMaxZoomDistance = math.max(dist, player.CameraMinZoomDistance)
			player.CameraMinZoomDistance = dist
			player.CameraMaxZoomDistance = dist
			task.delay(0.1, function()
				if camMode == "third" then
					player.CameraMinZoomDistance = 0.5
					player.CameraMaxZoomDistance = 40
				end
			end)
		else
			player.CameraMinZoomDistance = 0.5
			player.CameraMaxZoomDistance = 0.5
			player.CameraMode = Enum.CameraMode.LockFirstPerson
		end
	end
	local cam = workspace.CurrentCamera
	local zoomedIn = cam and player.Character and player.Character:FindFirstChild("Head")
		and (cam.CFrame.Position - (player.Character:FindFirstChild("Head") :: BasePart).Position).Magnitude < 1.5
	cross.Visible = mode == "first" or zoomedIn == true
	-- 第三人称：面板关着时锁住鼠标，移动鼠标就能转视角
	if mode == "third" and not panel.Visible then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end
end

player.CharacterAdded:Connect(function()
	sentHP = -1
	lastHP = -1
end)

RunService.RenderStepped:Connect(function()
	updateCollision()
	updateCamera()
	if P.MaxHealth ~= sentHP then
		sentHP = P.MaxHealth
		hpRemote:FireServer(P.MaxHealth)
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		local seg = math.max(hum.MaxHealth, 1) / Health.Segments
		for i, back in hpSegs do
			local fill = back:FindFirstChild("Fill") :: Frame
			local frac = math.clamp((hum.Health - (i - 1) * seg) / seg, 0, 1)
			fill.Size = UDim2.fromScale(frac, 1)
		end
		if lastHP >= 0 and math.abs(hum.Health - lastHP) > 0.5 then
			local hurt = hum.Health < lastHP
			hpFrame.Position = UDim2.new(1, -16 + (hurt and 6 or 0), 0, 16)
			for _, back in hpSegs do
				(back:FindFirstChild("Fill") :: Frame).BackgroundColor3 = hurt and Color3.new(1, 1, 1) or Color3.fromRGB(255, 120, 120)
			end
			task.delay(0.12, function()
				hpFrame.Position = UDim2.new(1, -16, 0, 16)
				for _, back in hpSegs do
					(back:FindFirstChild("Fill") :: Frame).BackgroundColor3 = Color3.fromRGB(225, 45, 45)
				end
			end)
			if not hurt then
				Sfx.heal()
			end
		end
		lastHP = hum.Health
		setLowHP(hum.Health / math.max(hum.MaxHealth, 1))
	else
		setLowHP(1)
	end
	local M = shared.EFAMovement
	if M and T.Stamina and T.Sprint then
		local frac = math.clamp(M.stamina / math.max(P.StaminaMax, 0.01), 0, 1)
		staminaBack.Visible = frac < 0.999
		staminaFill.Size = UDim2.fromScale(frac, 1)
		staminaFill.BackgroundColor3 = M.exhausted and Color3.fromRGB(230, 80, 70) or Color3.fromRGB(240, 240, 240)
	else
		staminaBack.Visible = false
	end
	if T.JumpStats and M and M.lastJump then
		local j = M.lastJump
		stats.Text = string.format("上一跳：高 %.1f　远 %.1f　空中 %.2f 秒", j.height, j.distance, j.time)
	else
		stats.Text = ""
	end
end)
