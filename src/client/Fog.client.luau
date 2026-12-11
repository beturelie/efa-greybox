--!strict
-- 紫雾坑（本机）：
--   人在雾里：一直掉血（Config.Fog.DrainPerSec），「滋」的掉血声，心跳（血越少越快），低沉嗡嗡声，
--   屏幕蒙一层紫色，视野压到 VisibleDist。
--   面板改了雾的数值，所有坑马上跟着变。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local F = Config.Fog

local player = Players.LocalPlayer
local fallRemote = ReplicatedStorage:WaitForChild("EFA_FallDamage") :: RemoteEvent

-- 跟踪场景里的雾零件
local volumes: { [BasePart]: boolean } = {}
local layers: { [BasePart]: boolean } = {}
local emitters: { [ParticleEmitter]: boolean } = {}
local glows: { [PointLight]: boolean } = {}
local function track(d: Instance)
	if d:IsA("BasePart") then
		if d:GetAttribute("FogVolume") then
			volumes[d] = true
		elseif d:GetAttribute("FogLayer") then
			layers[d] = true
		end
	elseif d:IsA("ParticleEmitter") and d.Name == "FogSmoke" then
		emitters[d] = true
	elseif d:IsA("PointLight") and d.Name == "PitGlow" then
		glows[d] = true
	end
end
local function untrack(d: Instance)
	volumes[d :: any] = nil
	layers[d :: any] = nil
	emitters[d :: any] = nil
	glows[d :: any] = nil
end
for _, d in workspace:GetDescendants() do
	track(d)
end
workspace.DescendantAdded:Connect(track)
workspace.DescendantRemoving:Connect(untrack)

local function inside(p: Vector3): boolean
	for v in volumes do
		local lp = v.CFrame:PointToObjectSpace(p)
		local h = v.Size / 2
		if math.abs(lp.X) <= h.X and math.abs(lp.Z) <= h.Z and lp.Y <= h.Y + 0.6 and lp.Y >= -h.Y - 3 then
			return true
		end
	end
	return false
end

-- 屏幕紫色和提示
local gui = Instance.new("ScreenGui")
gui.Name = "EFA_Fog"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = -1
gui.Parent = player:WaitForChild("PlayerGui")
local tint = Instance.new("Frame")
tint.Size = UDim2.fromScale(1, 1)
tint.BorderSizePixel = 0
tint.BackgroundTransparency = 1
tint.Parent = gui
local warnLabel = Instance.new("TextLabel")
warnLabel.AnchorPoint = Vector2.new(0.5, 1)
warnLabel.Position = UDim2.new(0.5, 0, 1, -150)
warnLabel.Size = UDim2.fromOffset(620, 36)
warnLabel.BackgroundTransparency = 1
warnLabel.Font = Enum.Font.GothamBold
warnLabel.TextSize = 24
warnLabel.TextColor3 = Color3.fromRGB(255, 170, 230)
warnLabel.TextStrokeTransparency = 0.2
warnLabel.Text = ""
warnLabel.Parent = gui

-- 原来的雾（出雾时还原）
local baseFogStart, baseFogEnd, baseFogColor = Lighting.FogStart, Lighting.FogEnd, Lighting.FogColor

local lastKey = ""
local function applyLook()
	local key = string.format("%g|%g|%g|%g|%g", F.Density, F.ColorR, F.ColorG, F.ColorB, F.PadGlow)
	if key == lastKey then
		return
	end
	lastKey = key
	local col = Color3.fromRGB(F.ColorR, F.ColorG, F.ColorB)
	for l in layers do
		l.Color = col
		l.Transparency = 1 - F.Density
	end
	for e in emitters do
		e.Color = ColorSequence.new(col)
	end
	for g in glows do
		g.Brightness = F.PadGlow
	end
end

local wasIn = false
local blend = 0
local drainAcc, sendT, tickT, heartT = 0, 0, 0, 0
RunService.RenderStepped:Connect(function(dt)
	applyLook()
	local cam = workspace.CurrentCamera
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local camIn = cam ~= nil and inside(cam.CFrame.Position)
	local bodyIn = root ~= nil and hum ~= nil and hum.Health > 0 and inside(root.Position)

	-- 视野：镜头在雾里就把雾拉近
	blend = math.clamp(blend + (camIn and dt * 4 or -dt * 4), 0, 1)
	if blend > 0 then
		local col = Color3.fromRGB(F.ColorR, F.ColorG, F.ColorB)
		Lighting.FogColor = baseFogColor:Lerp(col, blend)
		Lighting.FogStart = 0
		Lighting.FogEnd = baseFogEnd + (F.VisibleDist - baseFogEnd) * blend
		tint.BackgroundColor3 = col
		tint.BackgroundTransparency = 1 - (1 - F.Tint) * blend
	elseif Lighting.FogEnd ~= baseFogEnd then
		Lighting.FogStart, Lighting.FogEnd, Lighting.FogColor = baseFogStart, baseFogEnd, baseFogColor
		tint.BackgroundTransparency = 1
	end

	-- 掉血和声音
	if bodyIn and hum then
		if not wasIn then
			tickT, heartT = 0, 0
		end
		drainAcc += F.DrainPerSec * dt
		sendT += dt
		tickT -= dt
		heartT -= dt
		if sendT >= 0.25 then
			sendT = 0
			if drainAcc > 0 then
				fallRemote:FireServer(drainAcc, "fog")
				drainAcc = 0
			end
		end
		if tickT <= 0 and F.DrainPerSec > 0 then
			tickT = 0.55
			Sfx.drainTick()
		end
		local frac = hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 1
		if heartT <= 0 then
			heartT = 0.45 + 0.65 * frac -- 血越少越快
			Sfx.heartbeat(1 + 0.25 * (1 - frac))
		end
		warnLabel.Text = "紫雾在吸你的血！快找路爬出去"
	else
		drainAcc, sendT = 0, 0
		warnLabel.Text = ""
	end
	if bodyIn ~= wasIn then
		Sfx.setHum(bodyIn)
	end
	wasIn = bodyIn
end)
