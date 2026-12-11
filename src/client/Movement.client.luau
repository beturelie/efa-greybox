--!strict
-- 跳跃手感。Roblox 默认角色负责走路和碰撞，跳跃和重力由这里接管：
-- 土狼时间、跳跃缓冲、松手矮跳、顶点减重力、下落加速、擦边上台、弹跳垫、
-- 落点阴影、落地镜头下沉、上一跳数据。所有数值读 Config，可在面板里实时改。

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Blocks = require(Shared:WaitForChild("Blocks"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local player = Players.LocalPlayer
local fallRemote = ReplicatedStorage:WaitForChild("EFA_FallDamage") :: RemoteEvent
local diedRemote = ReplicatedStorage:WaitForChild("EFA_Died") :: RemoteEvent
local roundInfo = ReplicatedStorage:WaitForChild("EFA_Round")
local P = Config.Jump
local T = Config.Toggles

-- 对外接口（调参面板和自动测试用）
type Autopilot = { dir: Vector3, sprint: boolean }
local M = {
	autopilot = nil :: Autopilot?,
	lastJump = nil :: { height: number, distance: number, time: number }?,
	grounded = false,
	floorModel = nil :: Model?,
	stamina = 4,
	exhausted = false,
	crouched = false,
	sliding = false, -- 正在滑梯管道里滑
	riding = false, -- 正在坐班次之间的滑梯
	checkpoint = nil :: Model?, -- 积木地图里最近踩过的弹簧垫
}
shared.EFAMovement = M

local state = {
	jumpHeld = false,
	jumpPressedAt = -math.huge,
	lastGroundedAt = -math.huge,
	wasGrounded = false,
	inJump = false, -- 当前这次腾空是我们触发的起跳
	cutDone = false,
	bounced = false,
	sprintHeld = false,
	takeoffPos = nil :: Vector3?,
	takeoffAt = 0,
	apexY = -math.huge,
	airTopFeet = -math.huge,
	lastSprintAt = -math.huge, -- 这次腾空中脚的最高点（含走下平台）
	lastVY = 0,
	dip = 0,
	forceVY = 0,
	forceUntil = 0,
	lastSafe = Vector3.zero,
}

local character: Model? = nil
local humanoid: Humanoid? = nil
local root: BasePart? = nil

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

-- 落点阴影
local shadow = Instance.new("Part")
shadow.Name = "EFA_DropShadow"
shadow.Shape = Enum.PartType.Cylinder
shadow.Size = Vector3.new(0.05, 3, 3)
shadow.Color = Color3.new(0, 0, 0)
shadow.Material = Enum.Material.SmoothPlastic
shadow.Anchored = true
shadow.CanCollide = false
shadow.CanQuery = false
shadow.CanTouch = false
shadow.CastShadow = false
shadow.Transparency = 1

local function pressJump()
	state.jumpHeld = true
	state.jumpPressedAt = os.clock()
end
local function releaseJump()
	state.jumpHeld = false
end
M.pressJump = pressJump
M.releaseJump = releaseJump

-- 接管跳跃键：吃掉 Roblox 默认的跳跃
ContextActionService:BindActionAtPriority("EFA_Jump", function(_, inputState)
	if inputState == Enum.UserInputState.Begin then
		pressJump()
	elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
		releaseJump()
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.ContextActionPriority.High.Value + 100, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)

local crouchHeld = false
UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		state.sprintHeld = true
	elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl or input.KeyCode == Enum.KeyCode.C then
		crouchHeld = true
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		state.sprintHeld = false
	elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl or input.KeyCode == Enum.KeyCode.C then
		crouchHeld = false
	end
end)

local function feetY(): number
	assert(root and humanoid)
	return root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight
end

local function floorHit(maxDown: number): RaycastResult?
	assert(root)
	return workspace:Raycast(root.Position, Vector3.new(0, -maxDown, 0), rayParams)
end

local function doJump(velocityY: number, isBounce: boolean)
	assert(humanoid and root)
	-- Roblox 进入 Jumping 状态时会按 JumpPower 再设一次上升速度。
	-- 弹簧垫要的速度比普通跳大，所以先把 JumpPower 设成同样的值，并在接下来几帧里
	-- 如果速度被改小了就补回来（之前「第 4 下变矮」就是被覆盖成了普通跳）。
	humanoid.JumpPower = velocityY
	state.forceVY = velocityY
	state.forceUntil = os.clock() + 0.1
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, velocityY, v.Z)
	state.inJump = true
	state.cutDone = false
	state.bounced = isBounce
	state.lastGroundedAt = -math.huge -- 防止土狼时间里二段跳
	state.jumpPressedAt = -math.huge
	state.takeoffPos = root.Position
	state.takeoffAt = os.clock()
	state.apexY = root.Position.Y
end

-- 擦边上台：空中往前顶到平台边缘、差一点点高度时，把角色顶上去
local function tryLedgeAssist(): boolean
	assert(root and humanoid)
	local move = humanoid.MoveDirection
	if move.Magnitude < 0.1 then
		return false
	end
	local dir = Vector3.new(move.X, 0, move.Z).Unit
	local fy = feetY()
	local probeStart = Vector3.new(root.Position.X, fy + 0.2, root.Position.Z)
	local front = workspace:Raycast(probeStart, dir * 2.2, rayParams)
	if not front then
		return false
	end
	local topProbe = front.Position + dir * 0.6 + Vector3.new(0, P.LedgeAssist + 0.5, 0)
	topProbe = Vector3.new(topProbe.X, fy + P.LedgeAssist + 0.5, topProbe.Z)
	local down = workspace:Raycast(topProbe, Vector3.new(0, -(P.LedgeAssist + 0.6), 0), rayParams)
	if not down or down.Normal.Y < 0.7 then
		return false
	end
	local lift = down.Position.Y - fy
	if lift <= 0.05 or lift > P.LedgeAssist then
		return false
	end
	-- 头顶要有空间
	local head = workspace:Raycast(root.Position, Vector3.new(0, lift + 0.5, 0), rayParams)
	if head then
		return false
	end
	root.CFrame = root.CFrame + Vector3.new(0, lift + 0.05, 0) + dir * 0.3
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, 0), v.Z)
	return true
end

-- 落在弹跳垫 / 已解锁的捷径垫上：返回弹起高度；否则 nil
local function padHeight(model: Model?): number?
	if not model then
		return nil
	end
	local kind = model:GetAttribute("Kind")
	if kind == "Bounce" then
		return (model:GetAttribute("BounceHeight") :: number?) or P.BounceHeight
	elseif kind == "Shortcut" and model:GetAttribute("Unlocked") == true then
		return (model:GetAttribute("BounceHeight") :: number?) or P.BounceHeight
	end
	return nil
end

-- 捷径垫：站上过 UnlockOn 指定的高台后解锁（只在本机）
local toastGui = Instance.new("ScreenGui")
toastGui.Name = "EFA_Toast"
toastGui.ResetOnSpawn = false
toastGui.Parent = player:WaitForChild("PlayerGui")
local toast = Instance.new("TextLabel")
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Position = UDim2.new(0.5, 0, 0, 90)
toast.Size = UDim2.fromOffset(520, 44)
toast.BackgroundColor3 = Color3.fromRGB(60, 30, 90)
toast.BackgroundTransparency = 0.2
toast.TextColor3 = Color3.new(1, 1, 1)
toast.Font = Enum.Font.GothamBold
toast.TextSize = 22
toast.Visible = false
toast.Parent = toastGui
local toastToken = 0
local function showToast(msg: string)
	toastToken += 1
	local my = toastToken
	toast.Text = msg
	toast.Visible = true
	task.delay(2.5, function()
		if toastToken == my then
			toast.Visible = false
		end
	end)
end

local function shortcuts(): { Model }
	local out = {}
	local root0 = workspace:FindFirstChild("EFA_Greybox")
	if root0 then
		for _, d in root0:GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("Kind") == "Shortcut" then
				table.insert(out, d)
			end
		end
	end
	return out
end

local function setShortcut(m: Model, on: boolean)
	m:SetAttribute("Unlocked", on)
	local look = on and Config.Kinds.ShortcutOn or Config.Kinds.Shortcut
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Color = look.Color
			d.Material = look.Material
		elseif d:IsA("TextLabel") and d.Parent and d.Parent.Name == "ShortcutLabel" then
			local where = tostring(m:GetAttribute("UnlockLabel") or "")
			d.Text = on and ("捷径 → " .. where) or ("捷径：到过" .. where .. "后解锁")
		end
	end
end

function M.setShortcutsUnlocked(on: boolean)
	for _, m in shortcuts() do
		setShortcut(m, on)
	end
end

local function checkUnlock(floor: Model?)
	if not floor then
		return
	end
	for _, m in shortcuts() do
		if m:GetAttribute("Unlocked") ~= true and m:GetAttribute("UnlockOn") == floor.Name then
			setShortcut(m, true)
			if M.autopilot == nil then
				Sfx.unlock()
				showToast("捷径已解锁：下次可以从紫色弹簧垫直接弹上" .. tostring(m:GetAttribute("UnlockLabel") or ""))
			end
		end
	end
end

-- 积木地图 ---------------------------------------------------------------
local standHip = 2
local slideSpeed = 0
local lastSlideTouch = 0
local CROUCH_DROP = 1.8 -- 蹲下时身体降低多少
local CROUCH_SPEED = 8

local function inDungeon(p: Vector3): boolean
	local lo = roundInfo:GetAttribute("DungeonLo")
	local hi = roundInfo:GetAttribute("DungeonHi")
	if typeof(lo) ~= "Vector3" or typeof(hi) ~= "Vector3" then
		return false
	end
	return p.X >= lo.X and p.X <= hi.X and p.Z >= lo.Z and p.Z <= hi.Z and p.Y >= lo.Y - 20 and p.Y <= hi.Y
end
M.inDungeon = inDungeon

local function startSpawn(): Vector3
	local sp = roundInfo:GetAttribute("Spawn")
	if typeof(sp) == "Vector3" then
		return sp
	end
	local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
	return spawn and spawn.Position or Vector3.zero
end

-- 复活点：最近踩过的弹簧垫旁边（不是垫子上面）。四个方向找一块平地
local function checkpointPos(): Vector3
	local cp = M.checkpoint
	if cp and cp:IsDescendantOf(workspace) and cp.PrimaryPart then
		local pad = cp.PrimaryPart :: BasePart
		local c = pad.Position
		local r = math.max(pad.Size.X, pad.Size.Z) / 2 + 3
		for _, dir in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			local probe = c + dir * r + Vector3.new(0, 6, 0)
			local hit = workspace:Raycast(probe, Vector3.new(0, -12, 0), rayParams)
			if hit and hit.Normal.Y > 0.7 then
				local m = Blocks.modelOf(hit.Instance)
				local kind = m and m:GetAttribute("Kind")
				if kind ~= "Bounce" and kind ~= "Hazard" and math.abs(hit.Position.Y - c.Y) < 3 then
					-- 头顶要有空间
					if not workspace:Raycast(hit.Position + Vector3.new(0, 0.5, 0), Vector3.new(0, 6, 0), rayParams) then
						return hit.Position
					end
				end
			end
		end
	end
	M.checkpoint = nil
	return startSpawn()
end

local function teleportTo(p: Vector3)
	if not root then
		return
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.new(p + Vector3.new(0, 3.5, 0)) * (root.CFrame - root.CFrame.Position)
	state.airTopFeet = -math.huge
	state.inJump = false
	state.wasGrounded = false
end
M.teleportTo = teleportTo

local function setCrouch(on: boolean)
	if not (humanoid and root) or on == M.crouched then
		return
	end
	if not on then
		-- 站起来之前看头顶有没有空间（通风管道里站不起来）
		local head = workspace:Raycast(root.Position, Vector3.new(0, CROUCH_DROP + 2.8, 0), rayParams)
		if head then
			return
		end
	end
	M.crouched = on
	humanoid.HipHeight = on and math.max(standHip - CROUCH_DROP, 0.1) or standHip
	humanoid.CameraOffset = Vector3.zero
end

-- 地图换了：清掉复活点；人在积木地图里就送回起点
local lastMap = roundInfo:GetAttribute("MapId")
roundInfo:GetAttributeChangedSignal("MapId"):Connect(function()
	local id = roundInfo:GetAttribute("MapId")
	if id == lastMap then
		return
	end
	lastMap = id
	M.checkpoint = nil
	-- 坐滑梯下来的不用送（本来就站在新的起点房间里）
	if roundInfo:GetAttribute("ViaSlide") == true then
		return
	end
	if root and (inDungeon(root.Position) or root.Position.Y < -20) then
		task.defer(function()
			teleportTo(startSpawn())
		end)
	end
end)

local function onLand(impactVY: number)
	assert(root)
	local fall = state.airTopFeet - feetY()
	state.airTopFeet = -math.huge
	checkUnlock(M.floorModel)
	-- 积木地图：踩过的弹簧垫成为复活点
	local fm = M.floorModel
	if fm and fm:GetAttribute("Kind") == "Bounce" and fm:GetAttribute("NoCheckpoint") ~= true and root and inDungeon(root.Position) and M.checkpoint ~= fm then
		M.checkpoint = fm
		if M.autopilot == nil then
			showToast("复活点已更新：死了会回到这个弹簧垫旁边")
		end
	end
	-- 落在弹跳垫上不掉血
	local onPad = padHeight(M.floorModel) ~= nil or (M.floorModel ~= nil and (M.floorModel:GetAttribute("Kind") == "Shortcut" or M.floorModel:GetAttribute("Kind") == "Slide" or M.floorModel:GetAttribute("Kind") == "Soft"))
	if T.FallDamage and fall > P.FallSafeHeight and not onPad and not (M.autopilot ~= nil) then
		fallRemote:FireServer((fall - P.FallSafeHeight) * P.FallDamagePerStud)
	end
	if state.takeoffPos and state.inJump then
		local fromPos = state.takeoffPos
		local flat = Vector3.new(root.Position.X - fromPos.X, 0, root.Position.Z - fromPos.Z)
		M.lastJump = {
			height = state.apexY - fromPos.Y,
			distance = flat.Magnitude,
			time = os.clock() - state.takeoffAt,
		}
	end
	state.inJump = false
	state.bounced = false
	if T.LandDip then
		state.dip = math.clamp(-impactVY / 80, 0.2, 1) * P.LandDip
	end
end

local function step(dt: number)
	if not (character and humanoid and root) or humanoid.Health <= 0 or M.riding then
		return
	end
	-- 滑梯：脚下是滑梯管道就坐下，顺着管子往下冲（真的在管子里滑，不是传送）
	local now0 = os.clock()
	local slideHit = workspace:Raycast(root.Position, Vector3.new(0, -6, 0), rayParams)
	local slideModel = slideHit and Blocks.modelOf(slideHit.Instance)
	if slideHit and slideModel and slideModel:GetAttribute("Kind") == "Slide" then
		if not M.sliding then
			M.sliding = true
			slideSpeed = math.max(18, root.AssemblyLinearVelocity.Magnitude)
			Sfx.slide()
		end
		lastSlideTouch = now0
		humanoid.Sit = true
		slideSpeed = math.min(Config.Slide.MaxSpeed, slideSpeed + Config.Slide.Accel * dt)
		local dir = (slideHit.Instance :: BasePart).CFrame.LookVector
		root.AssemblyLinearVelocity = dir * slideSpeed
		state.airTopFeet = -math.huge
		state.inJump = false
		return
	elseif M.sliding then
		state.airTopFeet = -math.huge
		if now0 - lastSlideTouch > 0.4 then
			M.sliding = false
			humanoid.Sit = false
			slideSpeed = 0
		else
			return
		end
	end

	local floorY0 = (roundInfo:GetAttribute("FloorY") :: number?) or 0
	local playing = roundInfo:GetAttribute("Phase") == "playing"
	-- 保险：万一从哪里掉出地图，送回出生点，并在输出窗口记下位置方便查漏洞
	if root.Position.Y < math.min(-30, floorY0 - 60) and (playing or root.Position.Y < floorY0 - 300) then
		warn(string.format("[EFA] 掉出地图了！最后位置大约 (%.0f, %.0f, %.0f)，请把这行发给 Claude", state.lastSafe.X, state.lastSafe.Y, state.lastSafe.Z))
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.new(startSpawn() + Vector3.new(0, 4, 0))
		return
	end
	if humanoid.FloorMaterial ~= Enum.Material.Air then
		state.lastSafe = root.Position
	end
	local d = Config.Derived()
	local g = d.Gravity
	workspace.Gravity = g
	humanoid.UseJumpPower = true
	if os.clock() > state.forceUntil then
		humanoid.JumpPower = d.JumpVelocity
	else
		-- 起跳后的几帧：速度被引擎改小了就补回来（扣掉这段时间重力该减的）
		local vNow = root.AssemblyLinearVelocity
		local expected = state.forceVY - g * (0.1 - (state.forceUntil - os.clock()))
		if vNow.Y < expected - 3 then
			root.AssemblyLinearVelocity = Vector3.new(vNow.X, expected, vNow.Z)
		end
	end

	-- 速度和体力。体力只在地面冲刺时消耗，空中保持起跳时的速度。
	local wantSprint = T.Sprint and (state.sprintHeld or (M.autopilot ~= nil and M.autopilot.sprint))
	local moving = humanoid.MoveDirection.Magnitude > 0.1
	local onGround = humanoid.FloorMaterial ~= Enum.Material.Air
	if not T.Stamina or M.autopilot ~= nil then
		M.stamina = P.StaminaMax
		M.exhausted = false
	end
	if M.stamina <= 0 then
		M.exhausted = true
	elseif M.exhausted and M.stamina >= math.min(P.StaminaMinToSprint, P.StaminaMax) then
		M.exhausted = false
	end
	local sprinting = wantSprint and not M.exhausted
	if sprinting and moving and onGround then
		M.stamina = math.max(0, M.stamina - dt)
		state.lastSprintAt = os.clock()
	elseif os.clock() - state.lastSprintAt > P.StaminaRegenDelay then
		M.stamina = math.min(P.StaminaMax, M.stamina + P.StaminaRegen * dt)
	end
	M.stamina = math.min(M.stamina, P.StaminaMax)
	-- 蹲下（按住 Ctrl 或 C）：走得慢，不能跳，头顶有东西时站不起来
	if crouchHeld ~= M.crouched then
		setCrouch(crouchHeld)
	end
	if M.crouched then
		humanoid.WalkSpeed = CROUCH_SPEED
		sprinting = false
	elseif onGround then
		humanoid.WalkSpeed = sprinting and P.SprintSpeed or P.WalkSpeed
	end

	-- 自动测试：直接给移动方向
	if M.autopilot then
		humanoid:Move(M.autopilot.dir, false)
	end

	local now = os.clock()
	local v = root.AssemblyLinearVelocity
	local vy = v.Y
	-- 站在移动平台上时，按相对平台的速度判断是否着地
	local under = floorHit(root.Size.Y / 2 + humanoid.HipHeight + 1)
	local floorVY = under and under.Instance:IsA("BasePart") and (under.Instance :: BasePart).AssemblyLinearVelocity.Y or 0
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air and (vy - floorVY) < 2
	M.grounded = grounded

	if grounded then
		state.lastGroundedAt = now
		M.floorModel = under and Blocks.modelOf(under.Instance) or nil
		if not state.wasGrounded then
			onLand(state.lastVY)
		end
	end
	state.wasGrounded = grounded

	-- 弹跳垫 / 已解锁的捷径垫
	local padH = grounded and padHeight(M.floorModel) or nil
	if padH then
		doJump(math.sqrt(2 * g * padH), true)
		vy = root.AssemblyLinearVelocity.Y
		grounded = false
	end

	-- 起跳：缓冲 + 土狼
	local bufferWindow = T.JumpBuffer and P.JumpBuffer or (1 / 30)
	local coyoteWindow = T.Coyote and P.Coyote or 0
	local wantJump = (now - state.jumpPressedAt) <= bufferWindow
	local canJump = (grounded or (now - state.lastGroundedAt) <= coyoteWindow) and not M.crouched
	if wantJump and canJump then
		doJump(d.JumpVelocity, false)
		vy = root.AssemblyLinearVelocity.Y
		grounded = false
	end

	if not grounded then
		local newVY = vy
		-- 松手矮跳
		if T.VariableJump and state.inJump and not state.bounced and not state.jumpHeld and not state.cutDone and newVY > 0 then
			newVY *= P.JumpCut
			state.cutDone = true
		end
		-- 顶点减重力（只在按住跳时）
		if T.ApexHang and state.inJump and state.jumpHeld and math.abs(newVY) < P.ApexThreshold then
			newVY += g * (1 - P.ApexGravityMult) * dt
		end
		-- 下落加速
		if newVY < 0 then
			newVY -= g * (P.FallMult - 1) * dt
		end
		newVY = math.max(newVY, -P.MaxFall)
		if newVY ~= vy then
			root.AssemblyLinearVelocity = Vector3.new(v.X, newVY, v.Z)
		end
		if root.Position.Y > state.apexY then
			state.apexY = root.Position.Y
		end
		state.airTopFeet = math.max(state.airTopFeet, feetY())
		if T.LedgeAssist and P.LedgeAssist > 0 then
			tryLedgeAssist()
		end
		state.lastVY = root.AssemblyLinearVelocity.Y
	end

	-- 落点阴影
	if T.DropShadow then
		local hit = floorHit(200)
		if hit then
			local height = feetY() - hit.Position.Y
			shadow.Transparency = grounded and 0.85 or math.clamp(0.35 + height / 60, 0.35, 0.8)
			local s = math.clamp(2.6 - height / 40, 1.2, 2.6)
			shadow.Size = Vector3.new(0.05, s, s)
			shadow.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, 0, math.rad(90))
			shadow.Parent = workspace.CurrentCamera
		else
			shadow.Transparency = 1
		end
	else
		shadow.Transparency = 1
	end

	-- 落地镜头下沉（指数回弹）
	if state.dip > 0.001 then
		humanoid.CameraOffset = Vector3.new(0, -state.dip, 0)
		state.dip *= math.exp(-dt * 12)
	else
		state.dip = 0
		humanoid.CameraOffset = Vector3.zero
	end
end

local function bindCharacter(char: Model)
	character = char
	humanoid = char:WaitForChild("Humanoid") :: Humanoid
	root = char:WaitForChild("HumanoidRootPart") :: BasePart
	rayParams.FilterDescendantsInstances = { char, shadow }
	state.wasGrounded = false
	state.inJump = false
	M.crouched = false
	standHip = humanoid.HipHeight > 0.5 and humanoid.HipHeight or 2
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		warn("[EFA] 角色是 R6，蹲下要 R15（游戏设置 → 头像 → R15）")
	end
	-- 血量归零后重生：有复活点就回到复活点旁边
	if M.checkpoint then
		task.delay(0.2, function()
			if character == char then
				teleportTo(checkpointPos())
			end
		end)
	end
end

if player.Character then
	bindCharacter(player.Character)
end
player.CharacterAdded:Connect(bindCharacter)

RunService.Stepped:Connect(function(_, dt)
	step(dt)
end)
