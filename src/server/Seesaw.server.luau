--!strict
-- 跷跷板 + 重箱子（服务端，通用版：场景里每一个 SeesawRig 都按同样的规则工作）。
-- 重箱子：E 搬起（拿在身体右前方），再按 E 放下（直接往下掉，落稳后固定）。
-- 箱子放在木板「-Z 那头」10 格以内 → 木板翻过来：-Z 那头着地，+Z 那头翘起。箱子拿走 → 翻回去。
-- 箱子带出黄线（活动范围）或者搬的人死了 → 箱子回原处。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local carryRemote = Instance.new("RemoteEvent")
carryRemote.Name = "EFA_Carry"
carryRemote.Parent = ReplicatedStorage

type Rig = {
	model: Model,
	box: BasePart,
	plank: BasePart,
	pivot: BasePart,
	zone: BasePart,
	start: BasePart,
	half: number,
	width: number,
	tilt: number,
	carrier: Player?,
	flipped: boolean,
	weld: WeldConstraint?,
	settleSince: number?,
	droppedAt: number,
}
local rigs: { [Model]: Rig } = {}

local function scan()
	for m in rigs do
		if not m:IsDescendantOf(workspace) then
			local r = rigs[m]
			if r.carrier then
				r.carrier:SetAttribute("CarryingHeavy", false)
			end
			rigs[m] = nil
		end
	end
	local root = workspace:FindFirstChild("EFA_Greybox")
	if not root then
		return
	end
	for _, m in root:GetDescendants() do
		if m:IsA("Model") and m.Name == "SeesawRig" and not rigs[m] then
			local box = m:FindFirstChild("HeavyBox") :: BasePart?
			local sm = m:FindFirstChild("Seesaw")
			local plank = sm and sm:FindFirstChild("SeesawPlank", true) :: BasePart?
			local pivot = m:FindFirstChild("Pivot") :: BasePart?
			local zone = m:FindFirstChild("HeavyZone") :: BasePart?
			local start = m:FindFirstChild("HeavyStart") :: BasePart?
			if box and plank and pivot and zone and start then
				rigs[m] = {
					model = m,
					box = box,
					plank = plank,
					pivot = pivot,
					zone = zone,
					start = start,
					half = (m:GetAttribute("Half") :: number?) or 18,
					width = (m:GetAttribute("Width") :: number?) or 6,
					tilt = (m:GetAttribute("Tilt") :: number?) or math.rad(17.8),
					carrier = nil,
					flipped = false,
					weld = nil,
					settleSince = nil,
					droppedAt = 0,
				}
			end
		end
	end
end

local function setFlipped(r: Rig, on: boolean)
	if on == r.flipped then
		return
	end
	r.flipped = on
	local goal = r.pivot.CFrame * CFrame.Angles(on and -r.tilt or r.tilt, 0, 0)
	local tw = TweenService:Create(r.plank, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = goal })
	tw:Play()
	if on then
		-- 箱子跟着木板一起落下去
		tw.Completed:Once(function()
			if r.carrier == nil and r.box.Anchored then
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Include
				params.FilterDescendantsInstances = { r.plank }
				local hit = workspace:Raycast(r.box.Position + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), params)
				if hit then
					r.box.CFrame = CFrame.new(hit.Position + Vector3.new(0, 1.3, 0)) * (r.box.CFrame - r.box.CFrame.Position)
				end
			end
		end)
	end
end

-- 箱子是否在木板 -Z 那头 10 格以内
local function onHeavyEnd(r: Rig, p: Vector3): boolean
	local l = r.pivot.CFrame:PointToObjectSpace(p)
	-- 放到大致靠近那一头就算（那一半木板的外侧 65%，左右各多 2 格）
	return math.abs(l.X) <= r.width / 2 + 2 and l.Z >= -r.half - 3 and l.Z <= -r.half * 0.35
end

local function inZone(r: Rig, p: Vector3): boolean
	local l = r.zone.CFrame:PointToObjectSpace(p)
	return math.abs(l.X) <= r.zone.Size.X / 2 and math.abs(l.Z) <= r.zone.Size.Z / 2
end

local function unweld(r: Rig)
	if r.weld then
		r.weld:Destroy()
		r.weld = nil
	end
end

local function resetBox(r: Rig, plr: Player?)
	unweld(r)
	r.carrier = nil
	if plr then
		plr:SetAttribute("CarryingHeavy", false)
	end
	r.box.Anchored = true
	r.box.CanCollide = true
	r.box.Massless = false
	r.box.CFrame = r.start.CFrame + Vector3.new(0, r.box.Size.Y / 2, 0)
	setFlipped(r, false)
end

-- 放下：松开焊接，交给物理直接往下掉（由玩家本机模拟，所以没有延迟），落稳后再固定住
local function drop(r: Rig, plr: Player)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	unweld(r)
	r.carrier = nil
	plr:SetAttribute("CarryingHeavy", false)
	r.box.Massless = false
	r.box.CanCollide = true
	if not hrp then
		r.box.Anchored = true
		return
	end
	local look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
	if look.Magnitude < 0.1 then
		look = Vector3.zAxis
	end
	look = look.Unit
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char :: Model, r.box }
	local ahead = workspace:Raycast(hrp.Position, look * 4, params)
	local dist = ahead and math.max((ahead.Position - hrp.Position).Magnitude - 1.4, 0.5) or 2.8
	local pos = Vector3.new(hrp.Position.X, r.box.Position.Y, hrp.Position.Z) + look * dist
	r.box.CFrame = CFrame.lookAt(pos, pos + look)
	r.box.AssemblyLinearVelocity = Vector3.new(0, -4, 0)
	r.box.AssemblyAngularVelocity = Vector3.zero
	r.box.Anchored = false
	pcall(function()
		r.box:SetNetworkOwner(plr)
	end)
	r.settleSince = nil
	r.droppedAt = os.clock()
end

carryRemote.OnServerEvent:Connect(function(plr, part)
	scan()
	-- 正拿着：放下
	for _, r in rigs do
		if r.carrier == plr then
			drop(r, plr)
			return
		end
	end
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") or not part.Parent then
		return
	end
	local r = rigs[part.Parent :: Model]
	if not r or r.box ~= part or r.carrier ~= nil then
		return
	end
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp or (hrp.Position - r.box.Position).Magnitude > 12 then
		return
	end
	r.carrier = plr
	plr:SetAttribute("CarryingHeavy", true)
	setFlipped(r, false)
	-- 拿在身体右前方偏下，第一人称时在屏幕右下角，不挡视线
	r.box.CanCollide = false
	r.box.Massless = true
	r.box.CFrame = hrp.CFrame * CFrame.new(1.9, -0.4, -2.0)
	r.box.Anchored = false
	local w = Instance.new("WeldConstraint")
	w.Part0 = hrp
	w.Part1 = r.box
	w.Parent = r.box
	r.weld = w
	pcall(function()
		r.box:SetNetworkOwner(plr)
	end)
end)

Players.PlayerRemoving:Connect(function(plr)
	for _, r in rigs do
		if r.carrier == plr then
			resetBox(r, nil)
		end
	end
end)

local lastScan = 0
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now - lastScan > 1 then
		lastScan = now
		scan()
	end
	for _, r in rigs do
		if not r.box.Parent then
			continue
		end
		-- 放下后：落稳（几乎不动 0.25 秒）或者 3 秒后固定，再判断跷跷板
		if r.carrier == nil and not r.box.Anchored then
			local still = r.box.AssemblyLinearVelocity.Magnitude < 0.6
			if still then
				r.settleSince = r.settleSince or now
			else
				r.settleSince = nil
			end
			if (r.settleSince and now - r.settleSince > 0.25) or now - r.droppedAt > 3 then
				r.box.Anchored = true
				r.settleSince = nil
				if not inZone(r, r.box.Position) or r.box.Position.Y < r.start.Position.Y - 20 then
					resetBox(r, nil)
				else
					setFlipped(r, onHeavyEnd(r, r.box.Position))
				end
			end
		end
		local plr = r.carrier
		if plr then
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if not hrp or not hum or hum.Health <= 0 then
				resetBox(r, plr)
			elseif not inZone(r, hrp.Position) then
				resetBox(r, plr)
				carryRemote:FireClient(plr, "outOfZone")
			end
		end
	end
end)
