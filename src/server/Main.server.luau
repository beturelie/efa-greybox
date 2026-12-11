-- 服务端入口：生成场景，统一重力。
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

workspace.Gravity = Config.Derived().Gravity

-- 摔落掉血：客户端算摔了多高，服务端扣血（单次最多 100）
local fallRemote = Instance.new("RemoteEvent")
fallRemote.Name = "EFA_FallDamage"
fallRemote.Parent = ReplicatedStorage
-- 摔伤会慢慢回来，紫雾掉的血不会：记下「还能自己回的血」，停止受伤几秒后按速度回
local fallPool: { [Player]: number } = {}
local lastHurtAt: { [Player]: number } = {}
fallRemote.OnServerEvent:Connect(function(plr, amount, kind)
	if typeof(amount) ~= "number" or amount ~= amount then
		return
	end
	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		local dmg = math.min(math.clamp(amount, 0, 1000), hum.Health)
		hum:TakeDamage(dmg)
		lastHurtAt[plr] = os.clock()
		if kind ~= "fog" then
			fallPool[plr] = (fallPool[plr] or 0) + dmg
		end
	end
end)
game:GetService("Players").PlayerRemoving:Connect(function(plr)
	fallPool[plr] = nil
	lastHurtAt[plr] = nil
end)
task.spawn(function()
	local H = Config.Health
	while true do
		local dt = task.wait(0.25)
		for plr, pool in fallPool do
			local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health <= 0 then
				fallPool[plr] = nil
			elseif pool > 0 and os.clock() - (lastHurtAt[plr] or 0) >= H.FallRegenDelay then
				local add = math.min(pool, H.FallRegenPerSec * dt, hum.MaxHealth - hum.Health)
				if add <= 0 then
					fallPool[plr] = nil
				else
					hum.Health += add
					fallPool[plr] = pool - add
				end
			end
		end
	end
end)

-- 血量上限：默认读 Config，调参面板改了会发过来
local hpRemote = Instance.new("RemoteEvent")
hpRemote.Name = "EFA_SetMaxHealth"
hpRemote.Parent = ReplicatedStorage
local wantedHP: { [Player]: number } = {}
local function applyHP(plr: Player, refill: boolean)
	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local max = wantedHP[plr] or Config.Jump.MaxHealth
	local frac = hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 1
	hum.MaxHealth = max
	hum.Health = refill and max or math.clamp(frac * max, 1, max)
end
hpRemote.OnServerEvent:Connect(function(plr, value)
	if typeof(value) ~= "number" or value ~= value then
		return
	end
	wantedHP[plr] = math.clamp(math.floor(value), 50, 1000)
	applyHP(plr, false)
end)
local function hookPlayer(plr: Player)
	plr.CharacterAdded:Connect(function(char)
		char:WaitForChild("Humanoid")
		applyHP(plr, true)
	end)
	if plr.Character then
		applyHP(plr, true)
	end
end
Players.PlayerAdded:Connect(hookPlayer)
for _, plr in Players:GetPlayers() do
	hookPlayer(plr)
end
Players.PlayerRemoving:Connect(function(plr)
	wantedHP[plr] = nil
end)
local Builders = ServerStorage:WaitForChild("Builders")
require(Builders:WaitForChild("BuildTestField"))()
require(Builders:WaitForChild("BuildRoomA"))()
require(Builders:WaitForChild("BuildCourse"))()
require(Builders:WaitForChild("BuildCourse2"))()
-- 紫雾坑测试区：面板改了深度后点「重建测试坑」
local FogTest = require(Builders:WaitForChild("BuildFogTest"))
FogTest.build(Config.Fog.TestSpringDepth, Config.Fog.TestClimbDepth)
local fogRemote = Instance.new("RemoteEvent")
fogRemote.Name = "EFA_RebuildFogTest"
fogRemote.Parent = ReplicatedStorage
fogRemote.OnServerEvent:Connect(function(_plr, springDepth, climbDepth)
	if typeof(springDepth) ~= "number" or typeof(climbDepth) ~= "number" then
		return
	end
	FogTest.build(math.clamp(math.floor(springDepth), 6, 80), math.clamp(math.floor(climbDepth), 8, 80))
end)

-- 自己搭的积木块：加进随机拼接；搭建场地里的跷跷板标记、记忆平台原地变成能玩的
local CustomBlocks = require(Builders:WaitForChild("CustomBlocks"))
local added = CustomBlocks.register()
if #added > 0 then
	print("[EFA] 你搭的积木块已加进随机地图：" .. table.concat(added, "；"))
end
require(Builders:WaitForChild("BuildSitePlay"))()

workspace:SetAttribute("EFA_Built", true)
print("[EFA] 跳跃测试场、房间 A、长赛道、机关赛道已生成（出生点在积木地图起点，由 Loot.server 放）")
