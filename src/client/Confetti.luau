--!strict
-- 彩带（屏幕上的 2D 彩纸）。物理模型照搬 canvas-confetti（github.com/catdad/canvas-confetti）：
--   每片纸：起始速度带随机、每帧速度 × decay、加重力、
--   wobble（左右飘）和 tilt（翻面：高度随 sin 变化，看起来像纸片在翻）。
-- 用法：Confetti.burst({ origin = Vector2(0~1), angle = 度, spread = 度, count = n })

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Confetti = {}

local gui: ScreenGui? = nil
local function layer(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local g = Instance.new("ScreenGui")
	g.Name = "EFA_Confetti"
	g.IgnoreGuiInset = true
	g.ResetOnSpawn = false
	g.DisplayOrder = 50
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = g
	return g
end

local COLORS = {
	Color3.fromRGB(38, 204, 255), Color3.fromRGB(162, 90, 252), Color3.fromRGB(255, 94, 126),
	Color3.fromRGB(136, 255, 90), Color3.fromRGB(252, 255, 66), Color3.fromRGB(255, 166, 45),
	Color3.fromRGB(255, 54, 255),
}

type P = {
	f: Frame, x: number, y: number, vel: number, ang: number, wobble: number, wobbleSpeed: number,
	tilt: number, tick: number, total: number, decay: number, gravity: number, drift: number, size: number,
}
local live: { P } = {}
local conn: RBXScriptConnection? = nil

local function step(dt: number)
	local k = dt * 60 -- 参数按 60 帧标定
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local scale = vp.Y / 720
	for i = #live, 1, -1 do
		local p = live[i]
		p.x += math.cos(p.ang) * p.vel * k * scale + p.drift * k
		p.y += math.sin(p.ang) * p.vel * k * scale + p.gravity * k * scale
		p.vel *= p.decay ^ k
		p.wobble += p.wobbleSpeed * k
		p.tilt += 0.1 * k
		p.tick += k
		local wx = 10 * math.cos(p.wobble) * scale
		local alpha = 1 - p.tick / p.total
		local flip = math.abs(math.sin(p.tilt))
		p.f.Position = UDim2.fromOffset(p.x + wx, p.y)
		p.f.Size = UDim2.fromOffset(p.size * scale, math.max(1, p.size * scale * (0.25 + 0.75 * flip)))
		p.f.Rotation = math.deg(p.wobble) * 0.6
		p.f.BackgroundTransparency = 1 - math.clamp(alpha * 1.4, 0, 1)
		if p.tick >= p.total then
			p.f:Destroy()
			table.remove(live, i)
		end
	end
	if #live == 0 and conn then
		conn:Disconnect()
		conn = nil
	end
end

export type Opts = { origin: Vector2, angle: number, spread: number, count: number, startVelocity: number?, ticks: number? }

function Confetti.burst(o: Opts)
	local g = layer()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local sv = o.startVelocity or 45
	for _ = 1, o.count do
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = COLORS[math.random(1, #COLORS)]
		if math.random() < 0.4 then
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(1, 0)
			c.Parent = f
		end
		f.Parent = g
		local rad = -math.rad(o.angle) + math.rad(0.5 * o.spread - math.random() * o.spread)
		table.insert(live, {
			f = f,
			x = o.origin.X * vp.X,
			y = o.origin.Y * vp.Y,
			vel = sv * 0.5 + math.random() * sv,
			ang = rad,
			wobble = math.random() * 10,
			wobbleSpeed = math.min(0.11, math.random() * 0.1 + 0.05),
			tilt = (math.random() * 0.5 + 0.25) * math.pi,
			tick = 0,
			total = (o.ticks or 200) * (0.8 + math.random() * 0.4),
			decay = 0.9,
			gravity = 3,
			drift = 0,
			size = 9 + math.random() * 5,
		})
	end
	if not conn then
		conn = RunService.RenderStepped:Connect(step)
	end
end

-- 小庆祝：屏幕下方中间往上喷一小把
function Confetti.small()
	Confetti.burst({ origin = Vector2.new(0.5, 0.95), angle = 90, spread = 60, count = 45, startVelocity = 40 })
end

-- 大庆祝：左右两门「彩带炮」往中间斜上方喷，连续三波
function Confetti.big()
	task.spawn(function()
		for _ = 1, 3 do
			Confetti.burst({ origin = Vector2.new(0, 0.9), angle = 60, spread = 55, count = 70, startVelocity = 55, ticks = 260 })
			Confetti.burst({ origin = Vector2.new(1, 0.9), angle = 120, spread = 55, count = 70, startVelocity = 55, ticks = 260 })
			task.wait(0.25)
		end
	end)
end

return Confetti
