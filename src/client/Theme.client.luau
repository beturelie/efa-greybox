--!strict
-- 大更新：第 5 班、第 10 班换一套画面氛围（灯光颜色、整体色调），并在进入时放一个大标题。
--   第 1~4 班：白天（原样）
--   第 5~9 班：夜班——偏冷的蓝，屋里的灯更显眼；风之工厂开始出现，背包开始掉，额外撤离点 2 个
--   第 10 班起：梦核——偏粉、偏亮、有点不真实；金色背包出现
-- 只改灯光和色调，不改任何平台。

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local roundInfo = ReplicatedStorage:WaitForChild("EFA_Round")
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local cc = Instance.new("ColorCorrectionEffect")
cc.Name = "EFA_Theme"
cc.Parent = Lighting

local base = { Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, Brightness = Lighting.Brightness }
local THEMES = {
	day = { Ambient = base.Ambient, OutdoorAmbient = base.OutdoorAmbient, Brightness = base.Brightness, Tint = Color3.new(1, 1, 1), Sat = 0, Contrast = 0 },
	night = { Ambient = Color3.fromRGB(60, 70, 100), OutdoorAmbient = Color3.fromRGB(50, 60, 95), Brightness = 1.2, Tint = Color3.fromRGB(205, 220, 255), Sat = -0.05, Contrast = 0.12 },
	dream = { Ambient = Color3.fromRGB(150, 120, 160), OutdoorAmbient = Color3.fromRGB(170, 140, 180), Brightness = 2.4, Tint = Color3.fromRGB(255, 225, 240), Sat = 0.18, Contrast = -0.05 },
}
local BANNERS = {
	night = { "第 5 班：夜班", "新区域「风之工厂」开放　会捡到背包　每张地图有 2 个额外撤离点" },
	dream = { "第 10 班：梦里", "一切都有点不对劲　金色背包出现了" },
}

local gui = Instance.new("ScreenGui")
gui.Name = "EFA_Theme"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")
local function text(y: number, size: number): TextLabel
	local t = Instance.new("TextLabel")
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Position = UDim2.fromScale(0.5, y)
	t.Size = UDim2.fromOffset(1000, size + 20)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextSize = size
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.3
	t.TextTransparency = 1
	t.TextStrokeColor3 = Color3.new(0, 0, 0)
	t.Parent = gui
	return t
end
local title = text(0.34, 72)
local sub = text(0.43, 28)

local current = ""
local function apply(name: string, announce: boolean)
	local th = THEMES[name] or THEMES.day
	local info = TweenInfo.new(announce and 3 or 0.1)
	TweenService:Create(Lighting, info, { Ambient = th.Ambient, OutdoorAmbient = th.OutdoorAmbient, Brightness = th.Brightness }):Play()
	TweenService:Create(cc, info, { TintColor = th.Tint, Saturation = th.Sat, Contrast = th.Contrast }):Play()
	local b = BANNERS[name]
	if announce and b then
		title.Text, sub.Text = b[1], b[2]
		Sfx.celebrate()
		for _, t in { title, sub } do
			t.TextTransparency = 1
			TweenService:Create(t, TweenInfo.new(0.8), { TextTransparency = 0, TextStrokeTransparency = 0.3 }):Play()
		end
		task.delay(5, function()
			for _, t in { title, sub } do
				TweenService:Create(t, TweenInfo.new(1.2), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			end
		end)
	end
end

local function check()
	local name = roundInfo:GetAttribute("Theme")
	if typeof(name) ~= "string" or name == current then
		return
	end
	local first = current == ""
	current = name
	apply(name, not first)
end
roundInfo:GetAttributeChangedSignal("Theme"):Connect(check)
check()
