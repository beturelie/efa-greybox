--!strict
-- 物资和回合的界面与操作：
--   点按 E 拾取看着的物资；1~4 选格子；长按 Q 丢掉选中的；走进交付点自动交付。
--   屏幕上方：回合剩余时间、已交付 / 配额；长赛道计时。
--   屏幕下方中间：4 格背包。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local R = Config.Round
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local player = Players.LocalPlayer
local pickupRemote = ReplicatedStorage:WaitForChild("EFA_Pickup") :: RemoteEvent
local dropRemote = ReplicatedStorage:WaitForChild("EFA_Drop") :: RemoteEvent
local carryRemote = ReplicatedStorage:WaitForChild("EFA_Carry") :: RemoteEvent
local feedbackRemote = ReplicatedStorage:WaitForChild("EFA_Feedback") :: RemoteEvent
local roundInfo = ReplicatedStorage:WaitForChild("EFA_Round")
local lootFolder = workspace:WaitForChild("EFA_Loot")

-- 关掉 Roblox 自带的背包栏和血条（我们自己画）
task.spawn(function()
	for _ = 1, 10 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		end)
		if ok then
			break
		end
		task.wait(0.5)
	end
end)

local itemColor: { [string]: Color3 } = {}
for _, it in Config.Items do
	itemColor[it.id] = it.color
end

local gui = Instance.new("ScreenGui")
gui.Name = "EFA_LootHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local function label(props: { [string]: any }): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.4
	for k, v in props do
		(t :: any)[k] = v
	end
	t.Parent = gui
	return t
end

-- 上方：回合
local roundLabel = label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 14),
	Size = UDim2.fromOffset(520, 34),
	TextSize = 26,
	Text = "",
})
local courseLabel = label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 50),
	Size = UDim2.fromOffset(520, 26),
	TextSize = 20,
	TextColor3 = Color3.fromRGB(200, 230, 255),
	Text = "",
})

local challengeLabel = label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 80),
	Size = UDim2.fromOffset(560, 32),
	TextSize = 26,
	TextColor3 = Color3.fromRGB(255, 210, 90),
	Text = "",
})
local coinLabel = label({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 44),
	Size = UDim2.fromOffset(200, 30),
	TextSize = 24,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextColor3 = Color3.fromRGB(255, 215, 80),
	Text = "金币 0",
})

-- 中间偏下：拾取提示
local prompt = label({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 60),
	Size = UDim2.fromOffset(420, 30),
	TextSize = 22,
	Text = "",
})

-- 提示条（拾取 / 交付 / 满了）
local toast = label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 140),
	Size = UDim2.fromOffset(520, 34),
	TextSize = 24,
	Text = "",
})
local toastToken = 0
local function showToast(msg: string, color: Color3?)
	toastToken += 1
	local my = toastToken
	toast.Text = msg
	toast.TextColor3 = color or Color3.new(1, 1, 1)
	task.delay(2, function()
		if toastToken == my then
			toast.Text = ""
		end
	end)
end

-- 下方：4 格背包
local selected = 1
local slots: { { frame: Frame, swatch: Frame, name: TextLabel, value: TextLabel, num: TextLabel } } = {}
local bar = Instance.new("Frame")
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -16)
bar.Size = UDim2.fromOffset(4 * 92 + 3 * 8, 84)
bar.BackgroundTransparency = 1
bar.Parent = gui
local MAX_SLOTS = R.CarryLimit + 4 -- 穿上金色背包最多 8 格
local function carryLimit(): number
	return R.CarryLimit + ((player:GetAttribute("Backpack") :: number?) or 0)
end
for i = 1, MAX_SLOTS do
	local f = Instance.new("Frame")
	f.Position = UDim2.fromOffset((i - 1) * 100, 0)
	f.Size = UDim2.fromOffset(92, 84)
	f.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
	f.BackgroundTransparency = 0.25
	f.Parent = bar
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Stroke"
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Parent = f
	local sw = Instance.new("Frame")
	sw.AnchorPoint = Vector2.new(0.5, 0)
	sw.Position = UDim2.new(0.5, 0, 0, 10)
	sw.Size = UDim2.fromOffset(30, 30)
	sw.BorderSizePixel = 0
	sw.Parent = f
	local sc = Instance.new("UICorner")
	sc.CornerRadius = UDim.new(0, 6)
	sc.Parent = sw
	local nm = Instance.new("TextLabel")
	nm.BackgroundTransparency = 1
	nm.Position = UDim2.fromOffset(0, 42)
	nm.Size = UDim2.new(1, 0, 0, 18)
	nm.Font = Enum.Font.GothamBold
	nm.TextSize = 15
	nm.TextColor3 = Color3.new(1, 1, 1)
	nm.Parent = f
	local vl = Instance.new("TextLabel")
	vl.BackgroundTransparency = 1
	vl.Position = UDim2.fromOffset(0, 60)
	vl.Size = UDim2.new(1, 0, 0, 18)
	vl.Font = Enum.Font.Gotham
	vl.TextSize = 14
	vl.TextColor3 = Color3.fromRGB(255, 220, 80)
	vl.Parent = f
	local n = Instance.new("TextLabel")
	n.BackgroundTransparency = 1
	n.Position = UDim2.fromOffset(6, 2)
	n.Size = UDim2.fromOffset(14, 14)
	n.Font = Enum.Font.GothamBold
	n.TextSize = 13
	n.TextColor3 = Color3.fromRGB(180, 180, 180)
	n.Text = tostring(i)
	n.Parent = f
	slots[i] = { frame = f, swatch = sw, name = nm, value = vl, num = n }
end

-- 长按 Q 的进度
local dropBar = Instance.new("Frame")
dropBar.AnchorPoint = Vector2.new(0, 1)
dropBar.Size = UDim2.fromOffset(0, 4)
dropBar.BackgroundColor3 = Color3.fromRGB(255, 120, 90)
dropBar.BorderSizePixel = 0
dropBar.Parent = gui

local function inventory(): { any }
	local raw = player:GetAttribute("Inventory")
	if typeof(raw) ~= "string" then
		return {}
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	return ok and data or {}
end

local function refreshSlots()
	local inv = inventory()
	local lim = carryLimit()
	bar.Size = UDim2.fromOffset(lim * 92 + (lim - 1) * 8, 84)
	for i, sl in slots do
		sl.frame.Visible = i <= lim
	end
	if selected > math.max(#inv, 1) then
		selected = math.max(#inv, 1)
	end
	for i, s in slots do
		local it = inv[i]
		s.swatch.Visible = it ~= nil
		if it then
			s.swatch.BackgroundColor3 = itemColor[it.id] or Color3.new(1, 1, 1)
			s.name.Text = it.name
			if it.backpack then
				local bt = Config.Backpacks[it.backpack]
				s.swatch.BackgroundColor3 = bt and bt.color or Color3.new(1, 1, 1)
				s.value.Text = string.format("长按 E 穿上 +%d格", it.backpack)
				s.value.TextColor3 = bt and bt.color or Color3.new(1, 1, 1)
			else
				s.value.Text = tostring(it.value)
				s.value.TextColor3 = Config.Tiers[Config.TierOf(it.value, roundInfo:GetAttribute("Quota") :: number?)].color
			end
		else
			s.name.Text = ""
			s.value.Text = ""
		end
		local stroke = s.frame:FindFirstChild("Stroke") :: UIStroke
		stroke.Transparency = i == selected and 0 or 0.85
		stroke.Thickness = i == selected and 3 or 1
	end
end
player:GetAttributeChangedSignal("Inventory"):Connect(refreshSlots)
player:GetAttributeChangedSignal("Backpack"):Connect(refreshSlots)
refreshSlots()

-- 看着的物资
local highlight = Instance.new("Highlight")
highlight.FillTransparency = 0.6
highlight.FillColor = Color3.new(1, 1, 1)
highlight.OutlineColor = Color3.new(1, 1, 1)
highlight.DepthMode = Enum.HighlightDepthMode.Occluded
highlight.Parent = gui
local target: BasePart? = nil

-- 所有重箱子（测试区和积木地图里的跷跷板都有），每秒重新找一次
local heavyParts: { BasePart } = {}
task.spawn(function()
	while true do
		local list = {}
		local g = workspace:FindFirstChild("EFA_Greybox")
		if g then
			for _, d in g:GetDescendants() do
				if d:IsA("BasePart") and d:GetAttribute("Heavy") then
					table.insert(list, d)
				end
			end
		end
		heavyParts = list
		task.wait(1)
	end
end)

local function findTarget(): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = workspace.CurrentCamera
	if not root or not cam then
		return nil
	end
	local best: BasePart? = nil
	local bestScore = -math.huge
	local candidates = lootFolder:GetChildren()
	for _, hb in heavyParts do
		if hb.Parent then
			table.insert(candidates, hb)
		end
	end
	for _, p in candidates do
		if p:IsA("BasePart") and not p:GetAttribute("LocalTaken") then
			local dist = (p.Position - root.Position).Magnitude
			if dist <= R.PickupRange and math.abs(p.Position.Y - root.Position.Y) <= 6 then
				local dir = (p.Position - cam.CFrame.Position).Unit
				local dot = dir:Dot(cam.CFrame.LookVector)
				-- 大致朝着就算（跑动中按 E 不用对得很准）；身边 6 格内的不看朝向
				if dot > 0.4 or dist < 6 then
					local score = dot * 2 - dist / R.PickupRange
					if score > bestScore then
						bestScore = score
						best = p
					end
				end
			end
		end
	end
	return best
end

-- 机关按钮 / 拉杆：带 Interact 属性的零件
local interactParts: { BasePart } = {}
local function trackInteract(d: Instance)
	if d:IsA("BasePart") and d:GetAttribute("Interact") then
		table.insert(interactParts, d)
	end
end
for _, d in workspace:GetDescendants() do
	trackInteract(d)
end
workspace.DescendantAdded:Connect(trackInteract)
local interactRemote = ReplicatedStorage:WaitForChild("EFA_Interact") :: RemoteEvent
local interactTarget: BasePart? = nil
local function findInteract(): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local best, bestD = nil, 9
	for i = #interactParts, 1, -1 do
		local p = interactParts[i]
		if not p.Parent then
			table.remove(interactParts, i)
		else
			local d = (p.Position - root.Position).Magnitude
			if d < bestD then
				best, bestD = p, d
			end
		end
	end
	return best
end

-- 输入
local qDownAt: number? = nil
local eDownAt: number? = nil -- 长按 E：穿上选中的背包
local equipRemote = ReplicatedStorage:WaitForChild("EFA_EquipBackpack") :: RemoteEvent
local HOLD_Q = 0.5
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local k = input.KeyCode
	if k == Enum.KeyCode.E then
		eDownAt = os.clock()
		local it = interactTarget
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if it and root and not player:GetAttribute("CarryingHeavy") and (not target or (it.Position - root.Position).Magnitude < (target.Position - root.Position).Magnitude) then
			interactRemote:FireServer(it)
			return
		end
		if player:GetAttribute("CarryingHeavy") then
			carryRemote:FireServer() -- 放下重箱子
		elseif target and target:GetAttribute("Heavy") then
			carryRemote:FireServer(target)
		elseif target then
			-- 不等服务器：本机立刻出声、物体立刻消失，手感才跟手
			if #inventory() < carryLimit() then
				local tier = (target:GetAttribute("Tier") :: number?) or 1
				if tier >= 4 then
					Sfx.pickupSuper()
				elseif tier >= 3 then
					Sfx.pickupHigh()
				else
					Sfx.pickup()
				end
				local function showFx(t: BasePart, on: boolean)
					for _, d in t:GetChildren() do
						if d:IsA("BillboardGui") then
							d.Enabled = on
						elseif d:IsA("SelectionBox") then
							d.Visible = on
						elseif d:IsA("ParticleEmitter") or d:IsA("PointLight") then
							d.Enabled = on
						end
					end
				end
				target.Transparency = 1
				showFx(target, false)
				target:SetAttribute("LocalTaken", true)
				-- 服务器没收（比如回合刚结束）：1 秒后还在就显示回来
				local t = target
				task.delay(1, function()
					if t.Parent then
						t.Transparency = 0
						showFx(t, true)
						t:SetAttribute("LocalTaken", nil)
					end
				end)
			end
			pickupRemote:FireServer(target)
		end
	elseif k == Enum.KeyCode.Q then
		qDownAt = os.clock()
	else
		local n = ({ [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5, [Enum.KeyCode.Six] = 6, [Enum.KeyCode.Seven] = 7, [Enum.KeyCode.Eight] = 8 })[k]
		if n and n <= carryLimit() then
			selected = n
			refreshSlots()
		end
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Q then
		qDownAt = nil
	elseif input.KeyCode == Enum.KeyCode.E then
		eDownAt = nil
	end
end)

local Confetti = require(script.Parent:WaitForChild("Confetti"))
feedbackRemote.OnClientEvent:Connect(function(kind: string, name: string?, value: number?, extra: number?)
	if kind == "extracted" then
		Sfx.celebrate()
		showToast("撤离成功！", Color3.fromRGB(120, 200, 255))
	elseif kind == "gateOpen" then
		Sfx.gateOpen()
		Confetti.small()
		showToast(string.format("「%s」的大门打开了！M 键能看到红色箭头", name or "额外撤离点"), Color3.fromRGB(255, 220, 90))
	elseif kind == "reward" then
		Sfx.coin()
		task.delay(1.2, function()
			local tier = Config.Tiers[Config.TierOf(value or 0, roundInfo:GetAttribute("Quota") :: number?)]
			showToast(string.format("奖励：%s（%d）在奖励台上，只有你能拿　金币 +%d", name or "", value or 0, extra or 0), tier.color)
		end)
	elseif kind == "challengeStart" then
		Sfx.challengeStart()
		showToast(name or "机关开始", Color3.fromRGB(255, 200, 90))
	elseif kind == "challengeFail" then
		Sfx.challengeFail()
		showToast(name or "机关失败", Color3.fromRGB(255, 120, 100))
	elseif kind == "lever" then
		Sfx.lever()
		showToast(string.format("拉杆 %d / %d", value or 0, extra or 0), Color3.fromRGB(120, 240, 150))
	elseif kind == "delivered" then
		Sfx.deposit()
		showToast(string.format("交了 %s　%d / %d　倒计时重置", name or "", value or 0, extra or 0), Color3.fromRGB(255, 190, 80))
	elseif kind == "equip" then
		Sfx.unlock()
		local bt = Config.Backpacks[value or 1]
		showToast(string.format("穿上了%s：背包现在 %d 格", name or "背包", carryLimit()), bt and bt.color)
	elseif kind == "notYours" then
		Sfx.denied()
		showToast("这是别人解开机关拿到的奖励", Color3.fromRGB(255, 160, 120))
	elseif kind == "pickup" then
		local ti = Config.TierOf(value or 0, roundInfo:GetAttribute("Quota") :: number?)
		local tier = Config.Tiers[ti]
		if (value or 0) <= 0 then
			showToast(string.format("拾取 %s（选中它，长按 E 穿上）", name or ""), Color3.new(1, 1, 1))
		elseif ti >= 3 then
			showToast(string.format("%s！%s  +%d", tier.name, name or "", value or 0), tier.color)
		else
			showToast(string.format("拾取 %s  +%d", name or "", value or 0), tier.color)
		end
	elseif kind == "deposit" then
		local dep = (player:GetAttribute("Deposited") :: number?) or 0
		local quota = (roundInfo:GetAttribute("Quota") :: number?) or R.Quota
		if dep >= quota and dep - (value or 0) < quota then
			showToast(string.format("交付 +%d", value or 0), Color3.fromRGB(90, 240, 140))
		else
			Sfx.deposit()
			Confetti.small()
			showToast(string.format("交付 +%d", value or 0), Color3.fromRGB(90, 240, 140))
		end
	elseif kind == "drop" then
		Sfx.drop()
		showToast(string.format("丢下 %s", name or ""), Color3.fromRGB(255, 170, 140))
	elseif kind == "life" then
		local left = value or 0
		if name == "hp" then
			showToast(left > 0 and string.format("血量归零，少一条命（还剩 %d 条）", left) or "命用完了", Color3.fromRGB(255, 110, 110))
		elseif left <= 0 then
			showToast("命用完了", Color3.fromRGB(255, 110, 110))
		end
		Sfx.lifeLost()
	elseif kind == "heal" then
		Sfx.heal()
		showToast("血回满了（回血装置冷却 60 秒）", Color3.fromRGB(255, 140, 170))
	elseif kind == "full" then
		Sfx.denied()
		showToast("背包满了（4 件），先去交付或长按 Q 丢掉", Color3.fromRGB(255, 120, 100))
	end
end)

carryRemote.OnClientEvent:Connect(function(kind: string)
	if kind == "outOfZone" then
		Sfx.boxReturn()
		showToast("重箱子不能带出黄线，已经放回原处", Color3.fromRGB(255, 200, 120))
	end
end)

-- 指标达成：全屏庆祝（大字 + 彩带 + 庆祝音效），然后提示去滑梯
local celebrate = Instance.new("Frame")
celebrate.Name = "QuotaMet"
celebrate.Size = UDim2.fromScale(1, 1)
celebrate.BackgroundColor3 = Color3.fromRGB(20, 60, 35)
celebrate.BackgroundTransparency = 1
celebrate.BorderSizePixel = 0
celebrate.Visible = false
celebrate.ZIndex = 20
celebrate.Parent = gui
local celTitle = label({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.42),
	Size = UDim2.fromOffset(900, 110),
	TextSize = 84,
	Text = "指标达成！",
	TextColor3 = Color3.fromRGB(120, 255, 160),
	ZIndex = 21,
})
celTitle.Parent = celebrate
local celSub = label({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.55),
	Size = UDim2.fromOffset(900, 50),
	TextSize = 30,
	Text = "这一班完成了！回到撤离点（起点，或者已经解开的额外撤离点），走进蓝色区域就离开",
	ZIndex = 21,
})
celSub.Parent = celebrate
local TweenService = game:GetService("TweenService")
local function showCelebrate()
	celebrate.Visible = true
	celebrate.BackgroundTransparency = 1
	celTitle.TextTransparency = 1
	celSub.TextTransparency = 1
	celTitle.Size = UDim2.fromOffset(500, 60)
	Sfx.celebrate()
	Confetti.big()
	local ti = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(celebrate, TweenInfo.new(0.3), { BackgroundTransparency = 0.45 }):Play()
	TweenService:Create(celTitle, ti, { TextTransparency = 0, Size = UDim2.fromOffset(900, 110) }):Play()
	TweenService:Create(celSub, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	task.delay(0.9, function()
		Confetti.big()
	end)
	task.delay(3.2, function()
		local out = TweenInfo.new(0.6)
		TweenService:Create(celebrate, out, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(celTitle, out, { TextTransparency = 1 }):Play()
		TweenService:Create(celSub, out, { TextTransparency = 1 }):Play()
		task.wait(0.65)
		celebrate.Visible = false
	end)
end
local lastPhase = roundInfo:GetAttribute("Phase")
roundInfo:GetAttributeChangedSignal("Phase"):Connect(function()
	local ph = roundInfo:GetAttribute("Phase")
	if ph == "slide" and lastPhase == "playing" then
		showCelebrate()
	end
	lastPhase = ph
end)

-- 换地图 / 换班次时的提示
roundInfo:GetAttributeChangedSignal("MapId"):Connect(function()
	local note = roundInfo:GetAttribute("Notice")
	if typeof(note) == "string" and note ~= "" then
		Sfx.notify()
		showToast(string.format("%s（第 %d 班，%d 个房间）", note, (roundInfo:GetAttribute("Shift") :: number?) or 1, (roundInfo:GetAttribute("Rooms") :: number?) or 2), Color3.fromRGB(150, 200, 255))
	end
end)

-- 长赛道计时：离开起点平台开始，站上终点停
local courseStart: number? = nil
local courseBest: number? = nil
local courseLast: number? = nil
local wasOnStart = false

local function fmt(sec: number): string
	sec = math.max(0, sec)
	return string.format("%d:%02d", math.floor(sec / 60), math.floor(sec % 60))
end

-- 重箱子落地闷响：本机看箱子的下落速度，从「在掉」变成「停住」的那一帧出声
local boxVY: { [BasePart]: number } = {}
local updateCompass: () -> ()

-- 撤离点箭头：按 M 唤出 / 收起。角色前方浮着一个 3D 箭头，直线指向撤离点（不绕路，故意让人有点迷路），
-- 上下层也会斜着指；箭头上写还有多少米、在上面还是下面。
local arrowOn = false
type Arrow = { model: Model, parts: { { part: BasePart, rel: CFrame } }, anchor: BasePart, text: TextLabel }
local function makeArrow(color: Color3, textColor: Color3): Arrow
	local model = Instance.new("Model")
	model.Name = "EFA_ExitArrow"
	local parts = {}
	local function arrowPart(cls: string, size: Vector3, rel: CFrame)
		local p = Instance.new(cls) :: BasePart
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Size = size
		p.Parent = model
		table.insert(parts, { part = p, rel = rel })
	end
	-- 箭杆（往 -Z 指）
	arrowPart("Part", Vector3.new(0.5, 0.5, 2.6), CFrame.new(0, 0, 0.9))
	-- 箭头：两对楔形，十字交叉，从哪个角度看都是三角形
	for _, roll in { 0, math.pi / 2 } do
		arrowPart("WedgePart", Vector3.new(0.35, 0.9, 1.6), CFrame.Angles(0, 0, roll) * CFrame.new(0, 0.45, -1.2))
		arrowPart("WedgePart", Vector3.new(0.35, 0.9, 1.6), CFrame.Angles(0, 0, roll + math.pi) * CFrame.new(0, 0.45, -1.2))
	end
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Parent = model
	local bg = Instance.new("BillboardGui")
	bg.Size = UDim2.fromOffset(220, 56)
	bg.StudsOffset = Vector3.new(0, 1.8, 0)
	bg.AlwaysOnTop = true
	bg.LightInfluence = 0
	bg.Enabled = false -- 距离改成屏幕下方的大字，箭头上不再写小字
	bg.Parent = anchor
	local text = label({ Size = UDim2.fromScale(1, 1), TextSize = 20, Text = "", TextColor3 = textColor })
	text.Parent = bg
	return { model = model, parts = parts, anchor = anchor, text = text }
end
-- 绿箭头 = 起点撤离点；红箭头 = 已经解锁的额外撤离点（没解锁的不指）
local greenArrow = makeArrow(Color3.fromRGB(60, 235, 120), Color3.fromRGB(200, 255, 215))
local redArrows: { Arrow } = {}

local function placeArrow(ar: Arrow, pos: Vector3, goal: Vector3, what: string)
	local d = goal - pos
	local dist = Vector3.new(d.X, 0, d.Z).Magnitude
	local cf = d.Magnitude < 0.5 and CFrame.new(pos) or CFrame.lookAt(pos, goal)
	for _, ap in ar.parts do
		ap.part.CFrame = cf * ap.rel
	end
	ar.anchor.CFrame = CFrame.new(pos)
	local lines = {}
	if dist < 8 and math.abs(d.Y) < 8 then
		table.insert(lines, what .. "就在这里")
	else
		table.insert(lines, string.format("%s %d 米", what, math.floor(d.Magnitude + 0.5)))
		if d.Y < -6 then
			table.insert(lines, string.format("在你下面 %d", math.floor(-d.Y + 0.5)))
		elseif d.Y > 6 then
			table.insert(lines, string.format("在你上面 %d", math.floor(d.Y + 0.5)))
		end
	end
	ar.text.Text = table.concat(lines, "\n")
	ar.model.Parent = workspace.CurrentCamera
	local s = string.format("%s %d 米", what, math.floor(d.Magnitude + 0.5))
	if d.Y < -6 then
		s ..= string.format(" ↓%d", math.floor(-d.Y + 0.5))
	elseif d.Y > 6 then
		s ..= string.format(" ↑%d", math.floor(d.Y + 0.5))
	end
	return s
end

local distLabel = label({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -132),
	Size = UDim2.fromOffset(700, 36),
	TextSize = 30,
	Text = "",
	RichText = true,
})

local mHint = label({
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -16, 1, -16),
	Size = UDim2.fromOffset(260, 24),
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Right,
	Text = "M  撤离点方向",
	TextColor3 = Color3.fromRGB(200, 255, 215),
})
mHint.Parent = gui

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.M then
		arrowOn = not arrowOn
	end
end)

local function inBox3(p: Vector3, lo: Vector3?, hi: Vector3?): boolean
	if not lo or not hi then
		return false
	end
	return p.X >= lo.X and p.X <= hi.X and p.Y >= lo.Y and p.Y <= hi.Y and p.Z >= lo.Z and p.Z <= hi.Z
end

updateCompass = function()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = workspace.CurrentCamera
	local lo = roundInfo:GetAttribute("DepositLo") :: Vector3?
	local hi = roundInfo:GetAttribute("DepositHi") :: Vector3?
	local inMap = root ~= nil and lo ~= nil and inBox3(root.Position, roundInfo:GetAttribute("DungeonLo") :: Vector3?, roundInfo:GetAttribute("DungeonHi") :: Vector3?)
	mHint.Visible = inMap
	mHint.Text = arrowOn and "M  收起箭头" or "M  撤离点方向"
	-- 回血冷却也显示在这里
	local readyAt = (player:GetAttribute("HealReadyAt") :: number?) or 0
	local wait = readyAt - workspace:GetServerTimeNow()
	if inMap and wait > 0 then
		mHint.Text ..= string.format("　回血冷却 %d 秒", math.ceil(wait))
	end
	local exits = {}
	local raw = roundInfo:GetAttribute("Exits")
	if typeof(raw) == "string" and raw ~= "" then
		local ok, list = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and typeof(list) == "table" then
			exits = list
		end
	end
	if not (arrowOn and inMap and root and cam and lo and hi) then
		distLabel.Text = ""
		greenArrow.model.Parent = nil
		for _, ar in redArrows do
			ar.model.Parent = nil
		end
		return
	end
	local look = cam.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 1e-3 and flat.Unit or Vector3.new(0, 0, -1)
	local right = Vector3.new(-flat.Z, 0, flat.X)
	local bob = math.sin(os.clock() * 3) * 0.12
	-- 第一人称：箭头放低到腰的位置、往前一点，不挡视线；第三人称：头顶前方
	local head = char and char:FindFirstChild("Head") :: BasePart?
	local firstPerson = head ~= nil and (cam.CFrame.Position - head.Position).Magnitude < 1.5
	local base = firstPerson and (root.Position + flat * 6 + Vector3.new(0, -1.2 + bob, 0)) or (root.Position + flat * 4.5 + Vector3.new(0, 2.6 + bob, 0))
	local texts = { '<font color="#5ef08a">' .. placeArrow(greenArrow, base, (lo + hi) / 2 + Vector3.new(0, 2, 0), "起点") .. "</font>" }
	for i, e in exits do
		local ar = redArrows[i]
		if not ar then
			ar = makeArrow(Color3.fromRGB(255, 60, 60), Color3.fromRGB(255, 200, 200))
			redArrows[i] = ar
		end
		local side = (i % 2 == 1) and 1 or -1
		local pos = base + right * side * 3.2 * math.ceil(i / 2) + Vector3.new(0, 0.6, 0)
		table.insert(texts, '<font color="#ff7070">' .. placeArrow(ar, pos, Vector3.new(e.x, e.y + 2, e.z), "额外撤离点") .. "</font>")
	end
	distLabel.Text = table.concat(texts, "　　")
	for i = #exits + 1, #redArrows do
		redArrows[i].model.Parent = nil
	end
end

RunService.RenderStepped:Connect(function()
	for _, hb in heavyParts do
		local vy = hb.Anchored and 0 or hb.AssemblyLinearVelocity.Y
		local last = boxVY[hb] or 0
		if last < -6 and vy > -1.5 and not hb:FindFirstChildWhichIsA("WeldConstraint") then
			Sfx.boxThud(math.clamp(-last / 30, 0.3, 1))
		end
		boxVY[hb] = vy
	end
	updateCompass()
	-- 超高价值物资慢慢转
	local spinNow = os.clock()
	for _, it in lootFolder:GetChildren() do
		if it:IsA("BasePart") and it:GetAttribute("Spin") and not it:GetAttribute("LocalTaken") then
			local base = it:GetAttribute("BaseCF") :: CFrame?
			if not base then
				base = it.CFrame
				it:SetAttribute("BaseCF", base)
			end
			it.CFrame = CFrame.new((base :: CFrame).Position + Vector3.new(0, math.sin(spinNow * 1.6) * 0.15, 0)) * CFrame.Angles(0, spinNow * 0.9, 0)
		end
	end
	-- 回合
	local now = workspace:GetServerTimeNow()
	local phase = roundInfo:GetAttribute("Phase")
	local quota = (roundInfo:GetAttribute("Quota") :: number?) or R.Quota
	local dep = (player:GetAttribute("Deposited") :: number?) or 0
	if phase == "playing" then
		local left = ((roundInfo:GetAttribute("EndsAt") :: number?) or now) - now
		local lives = (player:GetAttribute("Lives") :: number?) or R.Lives
		roundLabel.Text = string.format("第 %d 班　剩余 %s　已交付 %d / %d　命 %s", (roundInfo:GetAttribute("Shift") :: number?) or 1, fmt(left), dep, quota, string.rep("♥", lives) .. string.rep("♡", math.max(0, R.Lives - lives)))
		roundLabel.TextColor3 = left < 20 and Color3.fromRGB(255, 120, 100) or Color3.new(1, 1, 1)
	elseif phase == "slide" or phase == "riding" then
		roundLabel.Text = string.format("第 %d 班完成！走进蓝色撤离点（起点或额外撤离点）就去下一班", (roundInfo:GetAttribute("Shift") :: number?) or 1)
		roundLabel.TextColor3 = Color3.fromRGB(90, 240, 140)
	elseif phase == "ended" then
		local nextIn = ((roundInfo:GetAttribute("NextAt") :: number?) or now) - now
		roundLabel.Text = string.format("这一班结束：交付 %d / %d　%s　%d 秒后%s", dep, quota, dep >= quota and "达标" or "未达标", math.ceil(nextIn), dep >= quota and "进入下一班" or "重来这一班")
		roundLabel.TextColor3 = dep >= quota and Color3.fromRGB(90, 240, 140) or Color3.fromRGB(255, 160, 120)
	end

	-- 跷跷板提示：拿着重箱子时才显示
	local carrying = player:GetAttribute("CarryingHeavy") == true
	for _, hb in heavyParts do
		local rig = hb.Parent
		local hint = rig and rig:FindFirstChild("DropHint")
		local g = hint and hint:FindFirstChild("DropHintGui") :: BillboardGui?
		if g then
			g.Enabled = carrying
		end
	end

	-- 拾取目标
	target = findTarget()
	highlight.Adornee = target
	if player:GetAttribute("CarryingHeavy") then
		highlight.Adornee = nil
		prompt.Text = "E  放下重箱子（放到跷跷板翘起来那一头的黄色提示下面）"
		prompt.TextColor3 = Color3.fromRGB(255, 220, 160)
	elseif target and target:GetAttribute("Heavy") then
		prompt.Text = "E  搬起重箱子"
		prompt.TextColor3 = Color3.fromRGB(255, 220, 160)
	elseif target then
		local inv = inventory()
		local full = #inv >= carryLimit()
		prompt.Text = full and "背包满了" or string.format("E  拾取 %s（%d）", tostring(target:GetAttribute("ItemName")), (target:GetAttribute("Value") :: number?) or 0)
		prompt.TextColor3 = full and Color3.fromRGB(255, 120, 100) or Color3.new(1, 1, 1)
	else
		prompt.Text = ""
	end
	interactTarget = findInteract()
	if interactTarget and not player:GetAttribute("CarryingHeavy") then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not target or (root and (interactTarget.Position - root.Position).Magnitude < (target.Position - root.Position).Magnitude) then
			prompt.Text = (interactTarget:GetAttribute("Prompt") :: string?) or "按 E"
			prompt.TextColor3 = Color3.fromRGB(255, 220, 90)
		end
	end
	-- 金币和机关倒计时
	coinLabel.Text = string.format("金币 %d", (player:GetAttribute("Coins") :: number?) or 0)
	local ch = roundInfo:GetAttribute("Challenge")
	challengeLabel.Text = typeof(ch) == "string" and ch or ""

	-- 长按 E 穿背包
	do
		local inv = inventory()
		local it = inv[selected]
		if it and it.backpack then
			if not target and not interactTarget then
				prompt.Text = string.format("长按 E  穿上%s（多 %d 格）", it.name, it.backpack)
				prompt.TextColor3 = Config.Backpacks[it.backpack].color
			end
			if eDownAt and os.clock() - eDownAt >= 0.5 then
				eDownAt = nil
				equipRemote:FireServer(selected)
			end
		end
	end

	-- 长按 Q 丢弃
	if qDownAt then
		local frac = math.clamp((os.clock() - qDownAt) / HOLD_Q, 0, 1)
		local s = slots[selected]
		dropBar.Visible = true
		dropBar.Position = UDim2.fromOffset(s.frame.AbsolutePosition.X, s.frame.AbsolutePosition.Y + s.frame.AbsoluteSize.Y + 4)
		dropBar.Size = UDim2.fromOffset(92 * frac, 4)
		if frac >= 1 then
			qDownAt = nil
			if inventory()[selected] then
				dropRemote:FireServer(selected)
			end
		end
	else
		dropBar.Visible = false
	end

	-- 长赛道计时
	local M = shared.EFAMovement
	if M and M.autopilot == nil then
		local floor = M.grounded and M.floorModel and M.floorModel.Name or nil
		if floor == "CourseStart" then
			-- 站在起点上：准备好，离开就开始计时
			courseStart = nil
			wasOnStart = true
		elseif wasOnStart then
			wasOnStart = false
			courseStart = os.clock()
		end
		if courseStart and floor == "CourseGoal" then
			courseLast = os.clock() - courseStart
			if not courseBest or courseLast < courseBest then
				courseBest = courseLast
			end
			courseStart = nil
		end
	end
	if courseStart then
		courseLabel.Text = string.format("长赛道 %.1f 秒", os.clock() - courseStart)
	elseif courseLast then
		courseLabel.Text = string.format("长赛道 上次 %.1f 秒　最好 %.1f 秒", courseLast, courseBest or courseLast)
	else
		courseLabel.Text = ""
	end
end)
