--!strict
-- 第三人称镜头不穿墙：Roblox 默认镜头算完以后，从头部往镜头位置打一条射线，
-- 中间碰到墙 / 地板 / 天花板（会挡人的方块）就把镜头拉到墙这一边。
-- 雾层、标签之类不挡人的东西不算。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
params.IgnoreWater = true

-- 紫雾坑：人在坑里的时候，镜头也锁在坑里（看不到坑外面，才有被困住的感觉）
local volumes: { BasePart } = {}
local function track(d: Instance)
	if d:IsA("BasePart") and d:GetAttribute("FogVolume") then
		table.insert(volumes, d)
	end
end
for _, d in workspace:GetDescendants() do
	track(d)
end
workspace.DescendantAdded:Connect(track)

local function fogVolumeAt(p: Vector3): BasePart?
	for i = #volumes, 1, -1 do
		local v = volumes[i]
		if not v.Parent then
			table.remove(volumes, i)
		else
			local l = v.CFrame:PointToObjectSpace(p)
			local h = v.Size / 2
			if math.abs(l.X) <= h.X and math.abs(l.Z) <= h.Z and l.Y <= h.Y + 0.5 and l.Y >= -h.Y - 1 then
				return v
			end
		end
	end
	return nil
end

RunService:BindToRenderStep("EFA_CameraGuard", Enum.RenderPriority.Camera.Value + 1, function()
	local cam = workspace.CurrentCamera
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not cam or not head then
		return
	end
	local from = head.Position
	local to = cam.CFrame.Position
	local d = to - from
	if d.Magnitude < 1.5 then
		return -- 第一人称
	end
	params.FilterDescendantsInstances = { char }
	local hit = workspace:Raycast(from, d, params)
	local pos = to
	if hit then
		local back = math.max(0, (hit.Position - from).Magnitude - 0.6)
		pos = from + d.Unit * back
	end
	local vol = fogVolumeAt(from)
	if vol then
		-- 镜头不出坑：坑壁里面留 0.8，顶上压在雾层下面
		local l = vol.CFrame:PointToObjectSpace(pos)
		local h = vol.Size / 2
		local top = math.max(h.Y - 3.2, vol.CFrame:PointToObjectSpace(from).Y + 0.5)
		l = Vector3.new(math.clamp(l.X, -h.X + 0.8, h.X - 0.8), math.clamp(l.Y, -h.Y + 0.5, top), math.clamp(l.Z, -h.Z + 0.8, h.Z - 0.8))
		pos = vol.CFrame:PointToWorldSpace(l)
	end
	if pos ~= to then
		cam.CFrame = CFrame.new(pos) * cam.CFrame.Rotation
	end
end)
