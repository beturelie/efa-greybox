--!strict
-- 物资和回合（服务端说了算，以后多人也能用）。
-- 每回合：每个区域的刷新点里随机挑 4~10 个放物资；玩家点按 E 拾取（最多 4 件）；
-- 长按 Q 丢掉选中的那件；带着物资走进交付点就自动交付。时间到了结算，然后开下一回合。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ServerStorage = game:GetService("ServerStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Dungeon = require(ServerStorage:WaitForChild("Builders"):WaitForChild("Dungeon"))
local R = Config.Round

Players.RespawnTime = 1.5

local function remote(name: string): RemoteEvent
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = ReplicatedStorage
	return r
end
local pickupRemote = remote("EFA_Pickup")
local dropRemote = remote("EFA_Drop")
local restartRemote = remote("EFA_RestartRound")
local feedbackRemote = remote("EFA_Feedback")
local diedRemote = remote("EFA_Died") -- 客户端：掉进必死坑
local regenRemote = remote("EFA_Regenerate") -- 面板：重新生成地图
local interactRemote = remote("EFA_Interact") -- 按 E：机关按钮 / 拉杆
local equipRemote = remote("EFA_EquipBackpack") -- 长按 E：穿上背包
local exitConfigRemote = remote("EFA_ExitConfig") -- 面板：改机关数值
exitConfigRemote.OnServerEvent:Connect(function(_plr, key, v)
	if (key == "LeverTime" or key == "DeliveryNeed") and typeof(v) == "number" then
		(Config.Exits :: any)[key] = math.clamp(math.floor(v), 1, 120)
	end
end)
local TweenService = game:GetService("TweenService")
local Slide = require(Shared:WaitForChild("Slide"))

-- 回合状态放在属性上，客户端直接读
local roundInfo = Instance.new("Folder")
roundInfo.Name = "EFA_Round"
roundInfo.Parent = ReplicatedStorage

local lootFolder = Instance.new("Folder")
lootFolder.Name = "EFA_Loot"
lootFolder.Parent = workspace

type Item = { id: string, name: string, value: number, challenge: number?, backpack: number? } -- challenge = 交付机关刷出来的（不能交到撤离点）
local inventories: { [Player]: { Item } } = {}

local itemById: { [string]: any } = {}
for _, it in Config.Items do
	itemById[it.id] = it
end

local function carryLimit(plr: Player): number
	return R.CarryLimit + ((plr:GetAttribute("Backpack") :: number?) or 0)
end

local function syncInventory(plr: Player)
	plr:SetAttribute("Inventory", HttpService:JSONEncode(inventories[plr] or {}))
end

local curQuota = Config.QuotaOf(1) -- 这一班的额度（档位颜色按它算）
local function itemValue(def: any, forShift: number): number
	local q = Config.QuotaOf(forShift)
	local v = def.value * (q / R.Quota) ^ R.ValueGrowth * (0.8 + math.random() * 0.4)
	return math.max(1, math.floor(math.min(v, q * R.MaxItemFrac) + 0.5))
end

local function spawnLoot(def: any, value: number, pos: Vector3)
	local part = Instance.new("Part")
	part.Name = "Loot"
	part.Shape = def.ball and Enum.PartType.Ball or Enum.PartType.Block
	part.Size = def.size
	part.Color = def.color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.CFrame = CFrame.new(pos + Vector3.new(0, def.size.Y / 2 + 0.3, 0)) * CFrame.Angles(0, math.rad(math.random(0, 359)), 0)
	part:SetAttribute("ItemId", def.id)
	part:SetAttribute("ItemName", def.name)
	part:SetAttribute("Value", value)

	-- 4 档：描边颜色区分，档越高特效越多（低：白描边；中：绿描边；高：蓝描边 + 一点微光；超高：金描边 + 少量闪光粒子 + 慢慢转）
	local tierIdx = Config.TierOf(value, curQuota)
	local tier = Config.Tiers[tierIdx]
	part:SetAttribute("Tier", tierIdx)
	local box = Instance.new("SelectionBox")
	box.Adornee = part
	box.Color3 = tier.color
	box.LineThickness = tierIdx >= 3 and 0.06 or 0.035
	box.SurfaceTransparency = 1
	box.Transparency = 0.15
	box.Parent = part
	if tierIdx >= 3 then
		local light = Instance.new("PointLight")
		light.Color = tier.color
		light.Range = tierIdx == 4 and 8 or 6
		light.Brightness = tierIdx == 4 and 0.8 or 0.5
		light.Shadows = false
		light.Parent = part
	end
	if tierIdx == 4 then
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(tier.color)
		pe.LightEmission = 0.6
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		pe.Transparency = NumberSequence.new(0.2)
		pe.Lifetime = NumberRange.new(0.8, 1.4)
		pe.Rate = 4
		pe.Speed = NumberRange.new(0.5, 1.2)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Parent = part
		part:SetAttribute("Spin", true)
	end

	-- 头顶：档位 + 名字 + 价值，颜色跟档位走
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(150, 40)
	gui.StudsOffset = Vector3.new(0, def.size.Y / 2 + 1.6, 0)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = 70
	gui.Parent = part
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 0.62)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 22
	t.TextColor3 = tier.color
	t.TextStrokeTransparency = 0.2
	t.Text = string.format("%s  %d", def.name, value)
	t.Parent = gui
	local t2 = Instance.new("TextLabel")
	t2.BackgroundTransparency = 1
	t2.Position = UDim2.fromScale(0, 0.62)
	t2.Size = UDim2.fromScale(1, 0.38)
	t2.Font = Enum.Font.Gotham
	t2.TextSize = 14
	t2.TextColor3 = tier.color
	t2.TextStrokeTransparency = 0.3
	t2.Text = tier.name
	t2.Parent = gui

	part.Parent = lootFolder
	return part
end

local function shuffle<T>(t: { T })
	for i = #t, 2, -1 do
		local j = math.random(1, i)
		t[i], t[j] = t[j], t[i]
	end
end

local function fillArea(points: { any }, forShift: number, depth: number?)
	local list = table.clone(points)
	shuffle(list)
	-- 每个房间：刷新点里随机挑一半到全部
	local n = math.random(math.ceil(#list / 2), #list)
	local high, any = {}, {}
	-- 只放这一班已经解锁的物品（班次越高，越值钱的越多）
	for _, it in Config.Items do
		if (it.minShift or 1) <= forShift then
			table.insert(any, it)
			if it.value >= 60 then
				table.insert(high, it)
			end
		end
	end
	if #high == 0 then
		high = any
	end
	for i = 1, n do
		local pt = list[i]
		local pool = pt.high and high or any
		local def = pool[math.random(1, #pool)]
		-- 同一种东西价值上下浮动 20%
		local q = Config.QuotaOf(forShift)
		local value = itemValue(def, forShift)
		if pt.high then
			value = math.max(value, math.floor(q * R.HighPointFrac))
		end
		-- 超高价值的不放在起点附近（离起点不到 2 个积木块的，最多到「高价值」）
		if (depth or 99) < R.TopTierMinDepth then
			value = math.min(value, math.floor(q * Config.Tiers[4].min) - 1)
		end
		spawnLoot(def, value, pt.pos)
	end
end

-- 背包：长得像个小书包（方块 + 背带），颜色 = 档位
local function spawnBackpack(tier: number, pos: Vector3): BasePart
	local bt = Config.Backpacks[tier]
	local part = Instance.new("Part")
	part.Name = "Loot"
	part.Size = Vector3.new(1.8, 2.2, 1.1)
	part.Color = bt.color
	part.Material = Enum.Material.Fabric
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.CFrame = CFrame.new(pos + Vector3.new(0, 1.4, 0)) * CFrame.Angles(0, math.rad(math.random(0, 359)), 0)
	part:SetAttribute("ItemId", "backpack")
	part:SetAttribute("ItemName", bt.name)
	part:SetAttribute("Value", 0)
	part:SetAttribute("Backpack", tier)
	part:SetAttribute("Tier", math.min(tier, 4))
	local pocket = Instance.new("Part")
	pocket.Name = "Pocket"
	pocket.Size = Vector3.new(1.3, 0.9, 0.35)
	pocket.Color = bt.color:Lerp(Color3.new(0, 0, 0), 0.25)
	pocket.Material = Enum.Material.Fabric
	pocket.Anchored = true
	pocket.CanCollide = false
	pocket.CanQuery = false
	pocket.CFrame = part.CFrame * CFrame.new(0, -0.4, -0.7)
	pocket.Parent = part
	local box = Instance.new("SelectionBox")
	box.Adornee = part
	box.Color3 = bt.color
	box.LineThickness = 0.05
	box.SurfaceTransparency = 1
	box.Parent = part
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(180, 26)
	gui.StudsOffset = Vector3.new(0, 2.2, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 70
	gui.Parent = part
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 20
	t.TextColor3 = bt.color
	t.TextStrokeTransparency = 0.2
	t.Text = string.format("%s（+%d 格）", bt.name, tier)
	t.Parent = gui
	part.Parent = lootFolder
	return part
end

local function rollBackpackTier(forShift: number): number
	local total, list = 0, {}
	for i, bt in Config.Backpacks do
		if (bt.minShift or 1) <= forShift then
			total += bt.weight
			table.insert(list, i)
		end
	end
	local r = math.random() * total
	for _, i in list do
		r -= Config.Backpacks[i].weight
		if r <= 0 then
			return i
		end
	end
	return 1
end

-- 交付点范围（由地图生成结果决定）
local depLo, depHi = Vector3.zero, Vector3.zero
local function inDeposit(p: Vector3): boolean
	return p.X >= depLo.X and p.X <= depHi.X and p.Z >= depLo.Z and p.Z <= depHi.Z and p.Y >= depLo.Y - 1 and p.Y <= depHi.Y
end

local shift = 1
local mapCount = 0
local floorY = 0 -- 当前这一层的地面高度；每坐一次滑梯往下 Slide.Drop
local current: Dungeon.Result? = nil
local healPos: Vector3? = nil -- 撤离点回血装置的位置
local nextFloor: Dungeon.Result? = nil -- 达标后提前建好的下一层

local setupExits: (result: Dungeon.Result) -> ()
local exitDeposits: { { lo: Vector3, hi: Vector3 } } = {} -- 已经解锁的额外撤离点
local healList: { Vector3 } = {}

-- 让一张已经建好的地图成为「当前这一班」：刷物资、命回满、开始计时
local function activate(result: Dungeon.Result, newShift: number, reason: string?, viaSlide: boolean)
	shift = math.max(1, newShift)
	current = result
	floorY = result.floorY
	mapCount += 1
	depLo, depHi = result.depositLo, result.depositHi
	local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
	if spawn then
		spawn.CFrame = CFrame.new(result.spawn + Vector3.new(0, 0.1, 0))
	end
	lootFolder:ClearAllChildren()
	curQuota = Config.QuotaOf(shift)
	for _, room in result.rooms do
		fillArea(room.loot, shift, room.depth)
	end
	-- 第 5 班起：随机挑几个物资换成背包（不放在起点）
	if shift >= Config.BackpackFromShift then
		local spots = {}
		for _, part in lootFolder:GetChildren() do
			if part:IsA("BasePart") then
				table.insert(spots, part)
			end
		end
		shuffle(spots)
		local n = math.random(Config.BackpackPerMap[1], Config.BackpackPerMap[2])
		for i = 1, math.min(n, #spots) do
			local p = spots[i]
			local pos = p.Position - Vector3.new(0, p.Size.Y / 2 + 0.3, 0)
			p:Destroy()
			spawnBackpack(rollBackpackTier(shift), pos)
		end
	end
	for _, plr in Players:GetPlayers() do
		inventories[plr] = {}
		syncInventory(plr)
		plr:SetAttribute("Deposited", 0)
		plr:SetAttribute("Lives", R.Lives)
		plr:SetAttribute("HealReadyAt", 0)
		-- 新的一班：血回满
		local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			hum.Health = hum.MaxHealth
		end
	end
	healPos = result.heal
	setupExits(result)
	local nRooms = #result.rooms - 1
	roundInfo:SetAttribute("Shift", shift)
	roundInfo:SetAttribute("Rooms", nRooms)
	roundInfo:SetAttribute("Spawn", result.spawn)
	roundInfo:SetAttribute("FloorY", floorY)
	roundInfo:SetAttribute("DepositLo", depLo)
	roundInfo:SetAttribute("DepositHi", depHi)
	roundInfo:SetAttribute("HealPos", result.heal)
	roundInfo:SetAttribute("DungeonLo", result.boundsLo)
	roundInfo:SetAttribute("DungeonHi", result.boundsHi)
	roundInfo:SetAttribute("ViaSlide", viaSlide)
	roundInfo:SetAttribute("Notice", reason or "")
	roundInfo:SetAttribute("Quota", R.Quota + R.QuotaPerShift * (shift - 1))
	roundInfo:SetAttribute("Phase", "playing")
	roundInfo:SetAttribute("EndsAt", workspace:GetServerTimeNow() + R.Duration + R.DurationPerRoom * math.max(0, nRooms - 2))
	roundInfo:SetAttribute("Theme", shift >= 10 and "dream" or (shift >= 5 and "night" or "day"))
	roundInfo:SetAttribute("MapId", mapCount) -- 最后设：客户端看到它变了，就知道上面这些都已更新
	print(string.format("[EFA] 第 %d 班（地面高度 %d），%d 个房间：%s", shift, floorY, nRooms, result.summary))
end

-- 在当前这一层重新拼一张地图（失败重来 / 重新生成按钮）
local function resetRound(newShift: number, reason: string?)
	if current then
		current.folder:Destroy()
		current = nil
	end
	if nextFloor then
		nextFloor.folder:Destroy()
		nextFloor = nil
	end
	activate(Dungeon.build(math.max(1, newShift), floorY), newShift, reason, false)
end

-- 达到指标：这一班结束，打开滑梯口，并在正下方建好下一层（滑梯管道连着两层）
local function openSlide()
	local cur = current
	if not cur then
		return
	end
	-- v9：不坐滑梯了。达标后，起点和已经解开的额外撤离点的交付区变成蓝色的撤离点，走进去就传送到下一层
	roundInfo:SetAttribute("Phase", "slide")
	for plr in inventories do
		inventories[plr] = {}
		syncInventory(plr)
	end
	lootFolder:ClearAllChildren()
	nextFloor = Dungeon.build(shift + 1, floorY - Slide.Drop)
	for _, d in cur.folder:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "DepositPad" or d.Name == "DepositBeam") then
			d.Color = Color3.fromRGB(70, 150, 255)
		end
	end
end

local function inBox(p: Vector3, lo: Vector3, hi: Vector3): boolean
	return p.X >= lo.X and p.X <= hi.X and p.Z >= lo.Z and p.Z <= hi.Z and p.Y >= lo.Y and p.Y <= hi.Y
end

---------------------------------------------------------------------------
-- 额外撤离点：机关解开 → 大门打开 → 里面能交付、能回血；解开的人拿 1 件随机档位的物资 + 金币
---------------------------------------------------------------------------
type ExitState = {
	info: Dungeon.Exit,
	unlocked: boolean,
	active: boolean,
	endsAt: number,
	pulled: { boolean },
	risers: { { m: Model, up: CFrame } },
	target: any?,
	need: number,
	got: number,
	step: number,
	runner: Player?,
}
local exitStates: { ExitState } = {}
local HIDE = Vector3.new(0, -40, 0) -- 平台沉下去藏在坑底下

local function setNote(anchor: Instance?, title: string?, note: string?)
	local gui = anchor and anchor:FindFirstChildOfClass("BillboardGui")
	if not gui then
		return
	end
	local t, n = gui:FindFirstChild("Title") :: TextLabel?, gui:FindFirstChild("Note") :: TextLabel?
	if t and title then
		t.Text = title
	end
	if n and note then
		n.Text = note
	end
end

local function setCollide(m: Instance, on: boolean)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = on
			d.CanQuery = on
		end
	end
end

-- 平滑移动一组模型（锚定的，所以用 PivotTo 一帧一帧挪）
local function glide(list: { { m: Model, from: CFrame, to: CFrame } }, seconds: number, done: (() -> ())?)
	task.spawn(function()
		local t0 = os.clock()
		while true do
			local a = math.min(1, (os.clock() - t0) / seconds)
			local e = a * a * (3 - 2 * a)
			for _, it in list do
				if it.m.Parent then
					it.m:PivotTo(it.from:Lerp(it.to, e))
				end
			end
			if a >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		if done then
			done()
		end
	end)
end

local function setRisers(st: ExitState, up: boolean)
	local list = {}
	for _, r in st.risers do
		local cur = r.m:GetPivot()
		local to = up and r.up or (r.up + HIDE)
		table.insert(list, { m = r.m, from = cur, to = to })
		if up then
			setCollide(r.m, true)
		end
	end
	glide(list, up and 1.6 or 2.2, function()
		if not up then
			for _, r in st.risers do
				setCollide(r.m, false)
			end
		end
	end)
end

local function lever(st: ExitState, i: number): BasePart?
	return st.info.model:FindFirstChild("Lever" .. i) :: BasePart?
end
local function setLever(st: ExitState, i: number, down: boolean)
	local h = lever(st, i)
	if not h then
		return
	end
	local base = st.info.model:FindFirstChild("LeverBase" .. i) :: BasePart?
	local p = base and base.Position or h.Position
	h.CFrame = CFrame.new(p + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(down and -25 or 25))
	h.Color = down and Color3.fromRGB(80, 230, 120) or Color3.fromRGB(255, 80, 60)
	setNote(st.info.model:FindFirstChild("LeverLabel" .. i), nil, down and "已拉下 ✓" or "按 E 拉下")
end

local function pickTierItem(): (any, number)
	local ti = math.random(1, #Config.Tiers)
	local q = curQuota
	local lo = math.floor(Config.Tiers[ti].min * q) + 1
	local hi = Config.Tiers[ti + 1] and math.floor(Config.Tiers[ti + 1].min * q) - 1 or math.floor(q * R.MaxItemFrac)
	local def = Config.Items[math.random(1, #Config.Items)]
	return def, math.random(lo, math.max(lo, hi))
end

-- 交付机关结束（成功或失败）：刷出来的东西全部消失，背包里的也收走
local function purgeChallenge(st: ExitState)
	for _, part in lootFolder:GetChildren() do
		if part:GetAttribute("Challenge") == st.info.id then
			part:Destroy()
		end
	end
	for plr, inv in inventories do
		local changed = false
		for i = #inv, 1, -1 do
			if inv[i].challenge == st.info.id then
				table.remove(inv, i)
				changed = true
			end
		end
		if changed then
			syncInventory(plr)
		end
	end
end

local function publishExits()
	local list = {}
	for _, st in exitStates do
		if st.unlocked then
			local c = (st.info.depositLo + st.info.depositHi) / 2
			table.insert(list, { x = c.X, y = st.info.depositLo.Y, z = c.Z, name = st.info.name })
		end
	end
	roundInfo:SetAttribute("Exits", HttpService:JSONEncode(list))
end

-- 机关解开后，这个积木块里的紫雾慢慢往下沉、变淡，最后消失（不再掉血）
local function clearFog(m: Model)
	local layers, vols, smokes = {}, {}, {}
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "FogLayer" then
			table.insert(layers, { p = d, cf = d.CFrame })
		elseif d:IsA("BasePart") and d:GetAttribute("FogVolume") then
			table.insert(vols, { p = d, cf = d.CFrame, size = d.Size })
		elseif d:IsA("ParticleEmitter") and d.Name == "FogSmoke" then
			table.insert(smokes, { e = d, rate = d.Rate, part = d.Parent :: BasePart, cf = (d.Parent :: BasePart).CFrame })
		end
	end
	local DUR = 8
	task.spawn(function()
		local t0 = os.clock()
		while true do
			local k = math.min(1, (os.clock() - t0) / DUR)
			for _, l in layers do
				if l.p.Parent then
					local depth = 6 + 18 * k
					l.p.CFrame = l.cf - Vector3.new(0, depth * k, 0)
					l.p.Transparency = 1 - Config.Fog.Density * (1 - k)
				end
			end
			for _, v in vols do
				if v.p.Parent then
					-- 雾的上沿跟着往下沉
					local h = math.max(0.2, v.size.Y * (1 - k))
					v.p.Size = Vector3.new(v.size.X, h, v.size.Z)
					v.p.CFrame = v.cf - Vector3.new(0, (v.size.Y - h) / 2, 0)
				end
			end
			for _, sm in smokes do
				if sm.e.Parent then
					sm.e.Rate = sm.rate * (1 - k)
					sm.part.CFrame = sm.cf - Vector3.new(0, 20 * k, 0)
				end
			end
			if k >= 1 then
				break
			end
			task.wait(0.05)
		end
		for _, l in layers do
			l.p:Destroy()
		end
		for _, v in vols do
			v.p:Destroy()
		end
		task.wait(6)
		for _, sm in smokes do
			if sm.part.Parent then
				sm.part:Destroy()
			end
		end
	end)
end

local function unlock(st: ExitState, plr: Player?)
	if st.unlocked then
		return
	end
	st.unlocked = true
	st.active = false
	local m = st.info.model
	-- 大门慢慢沉进地里
	local gate = m:FindFirstChild("ExitGate") :: Model?
	if gate then
		local from = gate:GetPivot()
		glide({ { m = gate, from = from, to = from + Vector3.new(0, -12.5, 0) } }, 2.5, function()
			setCollide(gate, false)
		end)
	end
	clearFog(m)
	table.insert(exitDeposits, { lo = st.info.depositLo, hi = st.info.depositHi })
	table.insert(healList, st.info.heal)
	publishExits()
	setNote(m:FindFirstChild("ButtonLabel", true), "机关已解开", "大门开了：里面能交付、能回血")
	-- 奖励：给解开的人
	if plr then
		local def, value = pickTierItem()
		local part = spawnLoot(def, value, st.info.rewardPos + Vector3.new(0, 1.5, 0))
		part:SetAttribute("Owner", plr.UserId)
		local coins = ((plr:GetAttribute("Coins") :: number?) or 0) + Config.Exits.RewardCoins
		plr:SetAttribute("Coins", coins)
		feedbackRemote:FireClient(plr, "reward", def.name, value, Config.Exits.RewardCoins)
	end
	feedbackRemote:FireAllClients("gateOpen", st.info.name)
end

local function failChallenge(st: ExitState, why: string)
	st.active = false
	if st.info.kind == "lever" then
		for i = 1, #st.pulled do
			st.pulled[i] = false
			setLever(st, i, false)
		end
		setRisers(st, false)
		setNote(st.info.model:FindFirstChild("ButtonLabel", true), "开始按钮", "按 E 再来一次")
	else
		purgeChallenge(st)
		setNote(st.info.model:FindFirstChild("DeliveryLabel", true), "交付台", "按开始按钮后才会要东西")
		setNote(st.info.model:FindFirstChild("ButtonLabel", true), "开始按钮", "按 E 再来一次")
	end
	if st.runner then
		feedbackRemote:FireClient(st.runner, "challengeFail", why)
	end
end

local function startChallenge(st: ExitState, plr: Player)
	if st.unlocked or st.active then
		return
	end
	local now = workspace:GetServerTimeNow()
	st.active = true
	st.runner = plr
	if st.info.kind == "lever" then
		st.endsAt = now + Config.Exits.LeverTime
		setRisers(st, true)
		feedbackRemote:FireClient(plr, "challengeStart", string.format("平台浮上来了！%d 秒内拉下 4 个拉杆", Config.Exits.LeverTime))
	else
		-- 选一种这一班出现的东西当目标，刷 3 件目标 + 其他杂物
		local pool = {}
		for _, it in Config.Items do
			if (it.minShift or 1) <= shift then
				table.insert(pool, it)
			end
		end
		local target = pool[math.random(1, #pool)]
		st.target = target
		st.need = Config.Exits.DeliveryNeed
		st.got = 0
		st.step = 1
		st.endsAt = now + Config.Exits.DeliveryTimes[1]
		local spots = table.clone(st.info.spawns)
		shuffle(spots)
		local count = math.min(Config.Exits.DeliveryCount, #spots)
		for i = 1, count do
			local def = target
			if i > st.need then
				repeat
					def = pool[math.random(1, #pool)]
				until def ~= target or #pool == 1
			end
			local part = spawnLoot(def, itemValue(def, shift), spots[i])
			part:SetAttribute("Challenge", st.info.id)
		end
		feedbackRemote:FireClient(plr, "challengeStart", string.format("找到 %d 件「%s」交到交付台！", st.need, target.name))
	end
end

setupExits = function(result: Dungeon.Result)
	for _, st in exitStates do
		if st.active and st.info.kind == "delivery" then
			purgeChallenge(st)
		end
	end
	table.clear(exitStates)
	table.clear(exitDeposits)
	healList = { result.heal }
	for _, info in result.exits do
		local st: ExitState = { info = info, unlocked = false, active = false, endsAt = 0, pulled = {}, risers = {}, need = 0, got = 0, step = 1 }
		for i = 1, info.leverCount do
			st.pulled[i] = false
		end
		for _, m in info.model:GetDescendants() do
			if m:IsA("Model") and m:GetAttribute("Riser") then
				local up = m:GetPivot()
				table.insert(st.risers, { m = m, up = up })
				m:PivotTo(up + HIDE)
				setCollide(m, false)
			end
		end
		table.insert(exitStates, st)
	end
	publishExits()
	local names = {}
	for _, info in result.exits do
		table.insert(names, info.name)
	end
	print(string.format("[EFA] 额外撤离点 %d 个：%s", #result.exits, table.concat(names, "、")))
end

interactRemote.OnServerEvent:Connect(function(plr, part)
	if roundInfo:GetAttribute("Phase") ~= "playing" then
		return
	end
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		return
	end
	local kind = part:GetAttribute("Interact")
	local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not kind or not root or (root.Position - part.Position).Magnitude > 12 then
		return
	end
	for _, st in exitStates do
		if part:IsDescendantOf(st.info.model) then
			if kind == "button" then
				startChallenge(st, plr)
			elseif kind == "lever" and st.active and not st.unlocked then
				local i = part:GetAttribute("LeverIndex") :: number
				if st.pulled[i] == false then
					st.pulled[i] = true
					setLever(st, i, true)
					local n = 0
					for _, v in st.pulled do
						if v then
							n += 1
						end
					end
					feedbackRemote:FireClient(plr, "lever", "", n, #st.pulled)
					if n >= #st.pulled then
						unlock(st, plr)
					end
				end
			end
			return
		end
	end
end)

-- 每 0.15 秒：机关倒计时、交付台收东西
local function tickExits(now: number)
	for _, st in exitStates do
		if not st.active then
			continue
		end
		local left = math.max(0, st.endsAt - now)
		if st.info.kind == "lever" then
			local n = 0
			for _, v in st.pulled do
				if v then
					n += 1
				end
			end
			setNote(st.info.model:FindFirstChild("ButtonLabel", true), string.format("拉杆 %d/%d", n, #st.pulled), string.format("还剩 %d 秒", math.ceil(left)))
			roundInfo:SetAttribute("Challenge", string.format("拉杆机关  %d/%d  剩 %d 秒", n, #st.pulled, math.ceil(left)))
		else
			local pad = st.info.model:FindFirstChild("DeliveryPad") :: BasePart?
			if pad then
				for plr, inv in inventories do
					local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root then
						local d = root.Position - pad.Position
						if math.abs(d.X) <= pad.Size.X / 2 + 1 and math.abs(d.Z) <= pad.Size.Z / 2 + 1 and d.Y > -1 and d.Y < 8 then
							local changed = false
							for i = #inv, 1, -1 do
								local it = inv[i]
								if it.challenge == st.info.id and st.target and it.id == st.target.id and st.got < st.need then
									table.remove(inv, i)
									st.got += 1
									st.step += 1
									changed = true
									local times = Config.Exits.DeliveryTimes
									st.endsAt = now + times[math.min(st.step, #times)]
									feedbackRemote:FireClient(plr, "delivered", st.target.name, st.got, st.need)
								end
							end
							if changed then
								syncInventory(plr)
								if st.got >= st.need then
									purgeChallenge(st)
									unlock(st, plr)
									break
								end
							end
						end
					end
				end
			end
			if st.active and st.target then
				left = math.max(0, st.endsAt - now)
				setNote(st.info.model:FindFirstChild("DeliveryLabel", true), string.format("%s %d/%d", st.target.name, st.got, st.need), string.format("还剩 %d 秒", math.ceil(left)))
				roundInfo:SetAttribute("Challenge", string.format("交付机关  %s %d/%d  剩 %d 秒", st.target.name, st.got, st.need, math.ceil(left)))
			end
		end
		if st.active and now >= st.endsAt then
			failChallenge(st, "时间到了，机关重置")
		end
	end
	local any = false
	for _, st in exitStates do
		any = any or st.active
	end
	if not any and roundInfo:GetAttribute("Challenge") ~= "" then
		roundInfo:SetAttribute("Challenge", "")
	end
end

local function inAnyDeposit(p: Vector3): boolean
	if inDeposit(p) then
		return true
	end
	for _, d in exitDeposits do
		if p.X >= d.lo.X and p.X <= d.hi.X and p.Z >= d.lo.Z and p.Z <= d.hi.Z and p.Y >= d.lo.Y - 1 and p.Y <= d.hi.Y then
			return true
		end
	end
	return false
end

pickupRemote.OnServerEvent:Connect(function(plr, part)
	if roundInfo:GetAttribute("Phase") ~= "playing" then
		return
	end
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") or part.Parent ~= lootFolder then
		return
	end
	local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or (root.Position - part.Position).Magnitude > R.PickupRange + 6 or math.abs(root.Position.Y - part.Position.Y) > 7 then
		return -- 高处平台上的东西必须真的上去才能拿
	end
	local inv = inventories[plr]
	if not inv or #inv >= carryLimit(plr) then
		feedbackRemote:FireClient(plr, "full")
		return
	end
	local owner = part:GetAttribute("Owner")
	if owner and owner ~= plr.UserId then
		feedbackRemote:FireClient(plr, "notYours")
		return
	end
	local item: Item = {
		id = part:GetAttribute("ItemId") :: string,
		name = part:GetAttribute("ItemName") :: string,
		value = part:GetAttribute("Value") :: number,
		challenge = part:GetAttribute("Challenge") :: number?,
		backpack = part:GetAttribute("Backpack") :: number?,
	}
	part:Destroy()
	table.insert(inv, item)
	syncInventory(plr)
	feedbackRemote:FireClient(plr, "pickup", item.name, item.value)
end)

dropRemote.OnServerEvent:Connect(function(plr, slot)
	local inv = inventories[plr]
	if not inv or typeof(slot) ~= "number" or not inv[slot] then
		return
	end
	local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local item = table.remove(inv, slot) :: Item
	syncInventory(plr)
	local def = itemById[item.id]
	if item.backpack then
		local look = root.CFrame.LookVector
		spawnBackpack(item.backpack, root.Position + Vector3.new(look.X, 0, look.Z).Unit * 3 - Vector3.new(0, 3, 0))
	elseif def then
		local look = root.CFrame.LookVector
		local from = root.Position + Vector3.new(look.X, 0, look.Z).Unit * 3
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { plr.Character :: Model, lootFolder }
		local hit = workspace:Raycast(from, Vector3.new(0, -60, 0), params)
		local part = spawnLoot(def, item.value, hit and hit.Position or (from - Vector3.new(0, 3, 0)))
		if item.challenge then
			part:SetAttribute("Challenge", item.challenge)
		end
	end
	feedbackRemote:FireClient(plr, "drop", item.name, item.value)
end)

equipRemote.OnServerEvent:Connect(function(plr, slot)
	local inv = inventories[plr]
	if not inv or typeof(slot) ~= "number" or not inv[slot] or not inv[slot].backpack then
		return
	end
	local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local item = table.remove(inv, slot) :: Item
	local old = plr:GetAttribute("Backpack") :: number?
	if old and old > 0 and root then
		-- 不能叠穿：旧的丢在脚边
		local look = root.CFrame.LookVector
		spawnBackpack(old, root.Position + Vector3.new(look.X, 0, look.Z).Unit * 3 - Vector3.new(0, 3, 0))
	end
	plr:SetAttribute("Backpack", item.backpack)
	-- 格子变少了（换了个小的）：多出来的东西丢在地上
	while #inv > carryLimit(plr) do
		local extra = table.remove(inv) :: Item
		local def = itemById[extra.id]
		if def and root then
			spawnLoot(def, extra.value, root.Position - Vector3.new(0, 3, 0))
		end
	end
	syncInventory(plr)
	feedbackRemote:FireClient(plr, "equip", item.name, item.backpack)
end)

restartRemote.OnServerEvent:Connect(function()
	resetRound(shift, "重新开始这一班")
end)
regenRemote.OnServerEvent:Connect(function(_plr, onlyCustom)
	Dungeon.OnlyCustom = onlyCustom == true
	resetRound(shift, onlyCustom == true and "只用你搭的积木块重新生成了地图" or "地图已重新生成")
end)

-- 扣命：掉进必死坑（客户端报告）或者血量归零
local lastLifeLoss: { [Player]: number } = {}
local function loseLife(plr: Player, why: string)
	local now = os.clock()
	if now - (lastLifeLoss[plr] or 0) < 1 or roundInfo:GetAttribute("Phase") ~= "playing" then
		return
	end
	lastLifeLoss[plr] = now
	local lives = ((plr:GetAttribute("Lives") :: number?) or R.Lives) - 1
	plr:SetAttribute("Lives", math.max(lives, 0))
	feedbackRemote:FireClient(plr, "life", why, math.max(lives, 0))
	if lives <= 0 then
		task.delay(1.2, function()
			resetRound(shift, "命用完了，这一班重来")
		end)
	end
end
diedRemote.OnServerEvent:Connect(function(plr)
	loseLife(plr, "pit")
end)
local function hookDeath(plr: Player)
	plr.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid") :: Humanoid
		hum.Died:Connect(function()
			loseLife(plr, "hp")
		end)
	end)
end

Players.PlayerAdded:Connect(function(plr)
	inventories[plr] = {}
	syncInventory(plr)
	plr:SetAttribute("Deposited", 0)
	plr:SetAttribute("Lives", R.Lives)
	hookDeath(plr)
end)
for _, plr in Players:GetPlayers() do
	inventories[plr] = inventories[plr] or {}
	syncInventory(plr)
	plr:SetAttribute("Deposited", 0)
	plr:SetAttribute("Lives", R.Lives)
	hookDeath(plr)
	if plr.Character then
		local hum = plr.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Died:Connect(function()
				loseLife(plr, "hp")
			end)
		end
	end
end
Players.PlayerRemoving:Connect(function(plr)
	inventories[plr] = nil
end)

-- 等其他测试区建完（它们会创建出生点），再拼第一张地图，并把已经进来的人送到起点
while not workspace:GetAttribute("EFA_Built") do
	task.wait(0.1)
end
resetRound(1)
for _, plr in Players:GetPlayers() do
	if plr.Character then
		plr.Character:PivotTo(CFrame.new((roundInfo:GetAttribute("Spawn") :: Vector3) + Vector3.new(0, 4, 0)))
	end
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.15 then
		return
	end
	acc = 0
	local phase = roundInfo:GetAttribute("Phase")
	local now = workspace:GetServerTimeNow()
	-- 回血装置：站上去回满血，每人冷却 60 秒
	if healPos and (phase == "playing" or phase == "slide") then
		for _, plr in Players:GetPlayers() do
			local char = plr.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if root and hum and hum.Health > 0 and hum.Health < hum.MaxHealth then
				local best = healPos
				for _, hp in healList do
					if (root.Position - hp).Magnitude < (root.Position - best).Magnitude then
						best = hp
					end
				end
				local d = root.Position - best
				if Vector3.new(d.X, 0, d.Z).Magnitude <= 4 and d.Y > -1 and d.Y < 8 then
					local readyAt = (plr:GetAttribute("HealReadyAt") :: number?) or 0
					if now >= readyAt then
						hum.Health = hum.MaxHealth
						plr:SetAttribute("HealReadyAt", now + Config.Health.HealCooldown)
						feedbackRemote:FireClient(plr, "heal")
					end
				end
			end
		end
	end
	if phase == "playing" then
		tickExits(now)
		for plr, inv in inventories do
			local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and #inv > 0 and inAnyDeposit(root.Position) then
				local sum, n = 0, 0
				for i = #inv, 1, -1 do
					local it = inv[i]
					if not it.challenge and not it.backpack then -- 机关刷出来的东西、背包都不交
						sum += it.value
						n += 1
						table.remove(inv, i)
					end
				end
				if n == 0 then
					continue
				end
				syncInventory(plr)
				plr:SetAttribute("Deposited", ((plr:GetAttribute("Deposited") :: number?) or 0) + sum)
				feedbackRemote:FireClient(plr, "deposit", "", sum)
			end
		end
		-- 达到指标：这一班马上结束，不能再多交；打开滑梯口
		local total = 0
		for _, plr in Players:GetPlayers() do
			total += (plr:GetAttribute("Deposited") :: number?) or 0
		end
		if total >= ((roundInfo:GetAttribute("Quota") :: number?) or math.huge) then
			openSlide()
			return
		end
		if now >= ((roundInfo:GetAttribute("EndsAt") :: number?) or math.huge) then
			roundInfo:SetAttribute("Phase", "ended")
			roundInfo:SetAttribute("NextAt", now + R.EndPause)
			local total = 0
			for _, plr in Players:GetPlayers() do
				total += (plr:GetAttribute("Deposited") :: number?) or 0
			end
			local passed = total >= ((roundInfo:GetAttribute("Quota") :: number?) or 0)
			roundInfo:SetAttribute("Passed", passed)
			-- 时间到还拿在手上的不算
			for plr in inventories do
				inventories[plr] = {}
				syncInventory(plr)
			end
		end
	elseif phase == "slide" then
		-- 有人走进撤离点：下一班开始，所有人传送到下一层的起点，上一层删掉
		local nf = nextFloor
		if nf then
			for _, plr in Players:GetPlayers() do
				local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and inAnyDeposit(root.Position) then
					local old = current
					nextFloor = nil
					activate(nf, shift + 1, string.format("第 %d 班开始", shift + 1), true)
					for _, p2 in Players:GetPlayers() do
						local r2 = p2.Character and p2.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
						if r2 then
							r2.AssemblyLinearVelocity = Vector3.zero
							p2.Character:PivotTo(CFrame.new(nf.spawn + Vector3.new(0, 4, 0)))
						end
					end
					feedbackRemote:FireAllClients("extracted")
					if old then
						task.delay(0.5, function()
							old.folder:Destroy()
						end)
					end
					break
				end
			end
		end
	elseif phase == "ended" then
		if now >= ((roundInfo:GetAttribute("NextAt") :: number?) or 0) then
			if roundInfo:GetAttribute("Passed") then
				resetRound(shift + 1, string.format("第 %d 班开始：房间更多，指标更高", shift + 1))
			else
				resetRound(shift, "没达到指标，这一班重来")
			end
		end
	end
end)
