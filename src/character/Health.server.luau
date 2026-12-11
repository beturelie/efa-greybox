--!strict
-- 替换 Roblox 默认的回血脚本（默认是每秒回 1%，太慢、也看不出来）。
-- 规则：受伤后停 RegenDelay 秒，然后每 RegenInterval 秒回一整格。
-- 同名脚本放在 StarterCharacterScripts 里，Roblox 就不会再插入默认的那份。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local H = Config.Health

local char = script.Parent
local hum = char:WaitForChild("Humanoid") :: Humanoid

-- 积木地图：扣的血不会自己回，只能回撤离点的回血装置（这个脚本还得留着，不然 Roblox 会塞默认回血脚本）
if not H.AutoRegen then
	return
end

local lastHealth = hum.Health
local lastHurt = 0
hum.HealthChanged:Connect(function(h)
	if h < lastHealth - 0.01 then
		lastHurt = os.clock()
	end
	lastHealth = h
end)

while char.Parent and hum.Health > 0 do
	task.wait(0.1)
	if hum.Health > 0 and hum.Health < hum.MaxHealth and os.clock() - lastHurt >= H.RegenDelay then
		local seg = hum.MaxHealth / H.Segments
		-- 回到下一整格
		local nextSeg = (math.floor(hum.Health / seg + 1e-3) + 1) * seg
		hum.Health = math.min(hum.MaxHealth, nextSeg)
		lastHealth = hum.Health
		task.wait(H.RegenInterval)
	end
end
