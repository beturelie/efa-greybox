--!strict
-- 替换 Roblox 默认的角色音效（默认那套每次起跳都响、下落有风声，很吵）。
-- 做法参考常见平台跳跃游戏：起跳不出声；落地按落差给一声轻的；脚步很轻。
-- 同名脚本放在 StarterPlayerScripts 里，Roblox 就不会再插入默认的那份。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local function bind(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local root = char:WaitForChild("HumanoidRootPart") :: BasePart

	local land = Instance.new("Sound")
	land.Name = "EFA_Land"
	land.SoundId = "rbxasset://sounds/action_jump_land.mp3"
	land.Volume = 0
	land.Parent = root

	local steps = Instance.new("Sound")
	steps.Name = "EFA_Steps"
	steps.SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3"
	steps.Looped = true
	steps.Volume = 0.32
	steps.Parent = root

	local airTop = -math.huge
	local wasAir = false
	local conn = RunService.Heartbeat:Connect(function()
		if not char.Parent then
			return
		end
		local inAir = hum.FloorMaterial == Enum.Material.Air
		if inAir then
			airTop = math.max(airTop, root.Position.Y)
		elseif wasAir then
			-- 落地：落差 3 以下不响；越高越响，但始终偏轻
			local drop = airTop - root.Position.Y
			if drop > 3 then
				land.Volume = math.clamp(0.08 + drop / 120, 0.08, 0.35)
				land.PlaybackSpeed = math.clamp(1.15 - drop / 200, 0.85, 1.15)
				land:Play()
			end
			airTop = -math.huge
		end
		wasAir = inAir
		local moving = not inAir and hum.MoveDirection.Magnitude > 0.1
		if moving then
			steps.PlaybackSpeed = hum.WalkSpeed / 16
			if not steps.IsPlaying then
				steps:Play()
			end
		elseif steps.IsPlaying then
			steps:Stop()
		end
	end)
	char.AncestryChanged:Connect(function()
		if not char.Parent then
			conn:Disconnect()
		end
	end)
end

if player.Character then
	task.spawn(bind, player.Character)
end
player.CharacterAdded:Connect(bind)
