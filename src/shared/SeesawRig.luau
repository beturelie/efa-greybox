--!strict
-- 跷跷板 + 重箱子的通用搭法（机关赛道和积木块里都用这一份）。
-- 搭出来是一个叫 SeesawRig 的 Model：
--   Pivot（看不见的支点）、Seesaw（木板，能站）、HeavyZone（看不见的活动范围）、HeavyStart（箱子原位）、HeavyBox（重箱子）
-- 积木块会整体旋转，所以服务端只看这些零件的 CFrame，不看写死的坐标。

local Blocks = require(script.Parent:WaitForChild("Blocks"))

local SeesawRig = {}

export type Spec = { pivot: Vector3, half: number, width: number, tilt: number, box: Vector3, zoneA: Vector3, zoneB: Vector3 }

local function anchor(parent: Instance, name: string, cf: CFrame, size: Vector3?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = size or Vector3.new(1, 1, 1)
	p.CFrame = cf
	p.Parent = parent
	return p
end

-- frame：把 spec 里的坐标放到 parent 的坐标里（机关赛道用 CFrame.identity）
function SeesawRig.build(parent: Instance, spec: Spec, frame: CFrame?): Model
	local f = frame or CFrame.identity
	local rig = Instance.new("Model")
	rig.Name = "SeesawRig"
	rig:SetAttribute("Half", spec.half)
	rig:SetAttribute("Width", spec.width)
	rig:SetAttribute("Tilt", spec.tilt)

	local pivotCF = f * CFrame.new(spec.pivot)
	anchor(rig, "Pivot", pivotCF)

	local plank = Instance.new("Part")
	plank.Name = "SeesawPlank"
	plank.Anchored = true
	plank.Size = Vector3.new(spec.width, 1, spec.half * 2)
	plank.CFrame = pivotCF * CFrame.Angles(spec.tilt, 0, 0) -- 初始：+Z 那头着地
	plank.Color = Color3.fromRGB(100, 215, 120)
	plank.Material = Enum.Material.SmoothPlastic
	plank:SetAttribute("Kind", "Platform")
	local pm = Instance.new("Model")
	pm.Name = "Seesaw"
	pm:SetAttribute("Kind", "Platform")
	local col = Instance.new("Folder")
	col.Name = "Collision"
	col.Parent = pm
	plank.Parent = col
	pm.PrimaryPart = plank
	pm.Parent = rig

	local lo, hi = spec.zoneA:Min(spec.zoneB), spec.zoneA:Max(spec.zoneB)
	anchor(rig, "HeavyZone", f * CFrame.new((lo + hi) / 2), hi - lo)
	anchor(rig, "HeavyStart", f * CFrame.new(spec.box))
	-- 拿起箱子后才显示的提示：箱子要放到跷跷板翘起来的那一头
	do
		local hint = anchor(rig, "DropHint", f * CFrame.new(spec.pivot + Vector3.new(0, 5, -spec.half * 0.65)))
		local g = Instance.new("BillboardGui")
		g.Name = "DropHintGui"
		g.Size = UDim2.fromOffset(260, 60)
		g.AlwaysOnTop = true
		g.LightInfluence = 0
		g.Enabled = false
		g.Parent = hint
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.Font = Enum.Font.GothamBold
		t.TextSize = 24
		t.TextColor3 = Color3.fromRGB(255, 220, 60)
		t.TextStrokeTransparency = 0.2
		t.Text = "箱子放到这一头\n↓"
		t.Parent = g
	end

	-- 活动范围：地上画一圈黄线
	local function line(n: string, a: Vector3, b: Vector3)
		local m = Blocks.box(rig, n, "Line", a, b, false)
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.Color = Color3.fromRGB(255, 210, 40)
				p.Material = Enum.Material.Neon
				p.CFrame = f * p.CFrame
			end
		end
	end
	line("ZoneS", Vector3.new(lo.X, lo.Y + 0.02, lo.Z), Vector3.new(hi.X, lo.Y + 0.07, lo.Z + 0.4))
	line("ZoneN", Vector3.new(lo.X, lo.Y + 0.02, hi.Z - 0.4), Vector3.new(hi.X, lo.Y + 0.07, hi.Z))
	line("ZoneW", Vector3.new(lo.X, lo.Y + 0.02, lo.Z), Vector3.new(lo.X + 0.4, lo.Y + 0.07, hi.Z))
	line("ZoneE", Vector3.new(hi.X - 0.4, lo.Y + 0.02, lo.Z), Vector3.new(hi.X, lo.Y + 0.07, hi.Z))

	local box = Instance.new("Part")
	box.Name = "HeavyBox"
	box.Anchored = true
	box.Size = Vector3.new(2.4, 2.4, 2.4)
	box.CFrame = f * CFrame.new(spec.box + Vector3.new(0, 1.2, 0))
	box.Color = Color3.fromRGB(140, 90, 50)
	box.Material = Enum.Material.WoodPlanks
	box:SetAttribute("Heavy", true)
	box:SetAttribute("ItemName", "重箱子")
	box.CustomPhysicalProperties = PhysicalProperties.new(20, 0.8, 0, 1, 1)
	box.Parent = rig
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, 30)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 60
	gui.Parent = box
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 20
	t.TextColor3 = Color3.fromRGB(255, 220, 160)
	t.TextStrokeTransparency = 0.2
	t.Text = "重箱子（E 搬起 / 放下）"
	t.Parent = gui

	rig.Parent = parent
	return rig
end

return SeesawRig
