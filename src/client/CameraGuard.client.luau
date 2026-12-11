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
	if hit then
		local back = math.max(0, (hit.Position - from).Magnitude - 0.6)
		local pos = from + d.Unit * back
		cam.CFrame = CFrame.new(pos) * cam.CFrame.Rotation
	end
end)
