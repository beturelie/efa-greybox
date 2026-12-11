--!strict
-- 移动平台：在本机按时间移动（单人测试版）。
-- 平台模型带属性 MoveAxis（X/Y/Z）、MoveDist、MovePeriod。
-- 同时设置零件速度，角色站在上面会被带着走。

local RunService = game:GetService("RunService")

type Mover = { model: Model, parts: { { part: BasePart, base: CFrame } }, axis: Vector3, dist: number, period: number, phase: number }
local movers: { Mover } = {}
local scanned: { [Instance]: boolean } = {}

local function scan()
	-- 地图重新生成后，旧平台已经被删掉，从列表里拿掉
	for i = #movers, 1, -1 do
		if not movers[i].model:IsDescendantOf(workspace) then
			scanned[movers[i].model] = nil
			table.remove(movers, i)
		end
	end
	local root = workspace:FindFirstChild("EFA_Greybox")
	if not root then
		return
	end
	for _, m in root:GetDescendants() do
		if m:IsA("Model") and m:GetAttribute("MoveAxis") and not scanned[m] then
			scanned[m] = true
			local axisName = m:GetAttribute("MoveAxis")
			local axis = axisName == "X" and Vector3.xAxis or axisName == "Y" and Vector3.yAxis or Vector3.zAxis
			local parts = {}
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") then
					table.insert(parts, { part = p, base = p.CFrame })
				end
			end
			table.insert(movers, {
				model = m,
				phase = (m:GetAttribute("MovePhase") :: number?) or 0,
				parts = parts,
				axis = axis,
				dist = (m:GetAttribute("MoveDist") :: number?) or 8,
				period = math.max((m:GetAttribute("MovePeriod") :: number?) or 4, 0.5),
			})
		end
	end
end

local lastScan = 0
RunService.PreSimulation:Connect(function()
	local now = os.clock()
	if now - lastScan > 2 then
		lastScan = now
		scan()
	end
	local t = os.clock() -- 单人版用本机时钟，保证每帧连续
	for _, mv in movers do
		local w = 2 * math.pi / mv.period
		local t = t + mv.phase * mv.period
		-- 0 → dist → 0 的平滑往返
		local offset = mv.dist * (0.5 - 0.5 * math.cos(w * t))
		local speed = mv.dist * 0.5 * w * math.sin(w * t)
		for _, e in mv.parts do
			if e.part.Parent then
				e.part.CFrame = e.base + mv.axis * offset
				e.part.AssemblyLinearVelocity = mv.axis * speed
			end
		end
	end
end)
