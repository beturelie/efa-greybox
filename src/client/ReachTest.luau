--!strict
-- 自动跳点测试：让角色按 TestField 里写好的方式一条条跑道去跳，
-- 记录有没有站到目标平台上，和设计预期对比。
-- 能证明「跳得上去 / 跳不上去」，证明不了「好不好玩」。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TestField = require(Shared:WaitForChild("TestField"))
local RoomA = require(Shared:WaitForChild("RoomA"))
local Course = require(Shared:WaitForChild("Course"))
local Course2 = require(Shared:WaitForChild("Course2"))

local player = Players.LocalPlayer

local ReachTest = {}
ReachTest.running = false

local function controls()
	local ok, pm = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any)
	end)
	if ok and pm then
		return pm:GetControls()
	end
	return nil
end

local function runCase(case: any, lane: any): (boolean, string)
	local laneId = lane.id
	-- 目标方块的中心 Z：按完所有跳、走过这里就松开前进，避免冲过目标
	local targetZ = -math.huge
	for _, b in lane.blocks do
		if b.name == case.target then
			targetZ = (b.a.Z + b.b.Z) / 2
		end
	end
	local M = shared.EFAMovement
	local char = player.Character
	if not (M and char) then
		return false, "没有角色"
	end
	local root = char:WaitForChild("HumanoidRootPart") :: BasePart
	-- 放到起点，面朝 -Z
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.new(case.start + Vector3.new(0, 3.2, 0)) * CFrame.Angles(0, 0, 0)
	M.autopilot = { dir = Vector3.zero, sprint = case.sprint }
	task.wait(0.6)

	local jumps = table.clone(case.jumpAt)
	local lands = case.landAt and table.clone(case.landAt) or {}
	local landZ: number? = nil
	local t0 = os.clock()
	local holdUntil = -1
	local sawAir = false
	local landedAt = -1
	local stuckSince = -1
	local lastPos = root.Position
	while os.clock() - t0 < case.timeout do
		local z = root.Position.Z
		local moving = true
		if case.stopAt and z <= case.stopAt then
			moving = false
		end
		if #jumps == 0 and z <= targetZ then
			moving = false
		end
		-- 空中过了这一跳的落点就松开前进；落地后恢复
		if landZ and not M.grounded and z <= landZ then
			moving = false
		end
		M.autopilot = { dir = moving and Vector3.new(0, 0, -1) or Vector3.zero, sprint = case.sprint }
		if #jumps > 0 and z <= jumps[1] then
			table.remove(jumps, 1)
			landZ = table.remove(lands, 1)
			M.pressJump()
			holdUntil = case.holdJump and (os.clock() + case.holdJump) or math.huge
			sawAir = false
		elseif not M.grounded then
			sawAir = true
		end
		if os.clock() > holdUntil then
			M.releaseJump()
		end
		if sawAir and M.grounded then
			-- 起跳后落地了，松开跳
			M.releaseJump()
			sawAir = false
		end
		-- 结束条件：所有跳都按过，且已在目标上站稳 0.4 秒
		local onTarget = M.grounded
			and M.floorModel ~= nil
			and M.floorModel.Name == case.target
			and M.floorModel.Parent ~= nil
			and (M.floorModel.Parent :: Instance).Name == laneId
		if #jumps == 0 and onTarget then
			if landedAt < 0 then
				landedAt = os.clock()
			elseif os.clock() - landedAt > 0.4 then
				break
			end
		else
			landedAt = -1
		end
		-- 卡住检测
		if (root.Position - lastPos).Magnitude < 0.05 and moving then
			if stuckSince < 0 then
				stuckSince = os.clock()
			end
		else
			stuckSince = -1
		end
		lastPos = root.Position
		RunService.Heartbeat:Wait()
	end
	M.releaseJump()
	M.autopilot = { dir = Vector3.zero, sprint = false }

	local reached = M.grounded and M.floorModel ~= nil and M.floorModel.Name == case.target
	local where = M.floorModel and M.floorModel.Name or "空中"
	local detail = string.format("停在 %s，位置 (%.1f, %.1f, %.1f)", where, root.Position.X, root.Position.Y, root.Position.Z)
	if M.lastJump then
		detail ..= string.format("，最后一跳 高 %.1f 远 %.1f", M.lastJump.height, M.lastJump.distance)
	end
	if stuckSince > 0 and os.clock() - stuckSince > 0.5 then
		detail ..= "，中途卡住"
	end
	return reached, detail
end


-- 房间路线：按顺序走向每个点。过了点就前往下一个；点带 jump 时等站稳后起跳；
-- 点带 stop 时过了就松开方向，等落地。
local function runRoute(route: any): (boolean, string)
	local M = shared.EFAMovement
	local char = player.Character
	if not (M and char) then
		return false, "没有角色"
	end
	local root = char:WaitForChild("HumanoidRootPart") :: BasePart
	if route.unlock ~= nil and M.setShortcutsUnlocked then
		M.setShortcutsUnlocked(route.unlock)
	end
	root.AssemblyLinearVelocity = Vector3.zero
	local first = route.path[1].pos
	local look = Vector3.new(first.X, route.start.Y + 3.2, first.Z)
	root.CFrame = CFrame.lookAt(route.start + Vector3.new(0, 3.2, 0), look)
	M.autopilot = { dir = Vector3.zero, sprint = false }
	task.wait(0.6)

	local i = 1
	local prev = Vector3.new(route.start.X, 0, route.start.Z)
	local stopped = false
	local sawAir = false
	local landedAt = -1
	local t0 = os.clock()
	while os.clock() - t0 < route.timeout do
		local pos = Vector3.new(root.Position.X, 0, root.Position.Z)
		local wp = route.path[i]
		if not M.grounded then
			sawAir = true
		elseif sawAir then
			M.releaseJump()
			sawAir = false
			stopped = false
		end
		if wp then
			local seg = Vector3.new(wp.pos.X - prev.X, 0, wp.pos.Z - prev.Z)
			local segDir = seg.Magnitude > 0.01 and seg.Unit or Vector3.new(0, 0, -1)
			local passed = (pos - wp.pos):Dot(segDir) >= 0
			if passed then
				if wp.jump then
					if M.grounded then
						M.pressJump()
						sawAir = false
						prev = wp.pos
						i += 1
					end
				else
					if wp.stop then
						stopped = true
					end
					prev = wp.pos
					i += 1
				end
			end
			local target = route.path[i] and route.path[i].pos or wp.pos
			local d = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
			local sprint = route.path[i] and route.path[i].sprint or false
			M.autopilot = { dir = (stopped or d.Magnitude < 0.1) and Vector3.zero or d.Unit, sprint = sprint }
		else
			M.autopilot = { dir = Vector3.zero, sprint = false }
			local onTarget = M.grounded and M.floorModel ~= nil and M.floorModel.Name == route.target
			if onTarget then
				if landedAt < 0 then
					landedAt = os.clock()
				elseif os.clock() - landedAt > 0.4 then
					break
				end
			else
				landedAt = -1
			end
		end
		RunService.Heartbeat:Wait()
	end
	M.releaseJump()
	M.autopilot = { dir = Vector3.zero, sprint = false }
	local reached = i > #route.path and M.grounded and M.floorModel ~= nil and M.floorModel.Name == route.target
	local where = M.floorModel and M.floorModel.Name or "空中"
	local detail = string.format("走到第 %d/%d 个点，停在 %s，位置 (%.1f, %.1f, %.1f)", math.min(i - 1, #route.path), #route.path, where, root.Position.X, root.Position.Y, root.Position.Z)
	return reached, detail
end

-- 返回结果列表，每项 {name, expect, reached, ok, detail}
function ReachTest.run(onProgress: ((string) -> ())?): { any }
	if ReachTest.running then
		return {}
	end
	ReachTest.running = true
	local ctl = controls()
	if ctl then
		ctl:Disable()
	end
	local results = {}
	for _, lane in TestField.Lanes do
		for _, case in lane.cases do
			if onProgress then
				onProgress("测试中：" .. case.name)
			end
			local reached, detail = runCase(case, lane)
			local ok = reached == case.expect
			table.insert(results, { name = case.name, expect = case.expect, reached = reached, ok = ok, detail = detail })
			print(string.format("[EFA 跳点测试] %s %s | 预期%s，实际%s | %s",
				ok and "通过" or "不符", case.name, case.expect and "能到" or "到不了", reached and "到了" or "没到", detail))
		end
	end
	local allRoutes = table.clone(RoomA.Routes)
	for _, r in Course.Routes do
		table.insert(allRoutes, r)
	end
	for _, r in Course2.Routes do
		table.insert(allRoutes, r)
	end
	for _, route in allRoutes do
		if onProgress then
			onProgress("测试中：" .. route.name)
		end
		local reached, detail = runRoute(route)
		local ok = reached == route.expect
		table.insert(results, { name = route.name, expect = route.expect, reached = reached, ok = ok, detail = detail })
		print(string.format("[EFA 跳点测试] %s %s | 预期%s，实际%s | %s",
			ok and "通过" or "不符", route.name, route.expect and "能到" or "到不了", reached and "到了" or "没到", detail))
	end
	local M = shared.EFAMovement
	if M then
		M.autopilot = nil
		if M.setShortcutsUnlocked then
			M.setShortcutsUnlocked(false) -- 测试完把捷径锁回去
		end
	end
	if ctl then
		ctl:Enable()
	end
	ReachTest.running = false
	local pass = 0
	for _, r in results do
		if r.ok then
			pass += 1
		end
	end
	print(string.format("[EFA 跳点测试] 完成：%d/%d 符合设计", pass, #results))
	return results
end

return ReachTest
