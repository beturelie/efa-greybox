--!strict
-- Lydia 自己搭的积木块：把 Studio 里摆好的模型读成积木块数据，放进随机拼接。
-- 一个积木块 = 一个 Model，里面要有：
--   「范围」方块（属性 BlockFrame = true）：积木块的长宽高。地板、外墙、天花板由游戏自动生成。
--   接口标记（属性 Connector = door / vent / hatch）：贴着范围的哪面墙，就是哪面墙上的门 / 管道口；
--     hatch 放在顶上 = 天花板口，放在底下 = 地板口（也可以用属性 Face = U / D 指定）。
--   物资点（属性 LootPoint = true，High = true 是高价值）。
--   紫雾坑标记（属性 FogPit = spring / climb，Depth = 深度）。
--   跷跷板标记（属性 SeesawMarker = true）。
--   其他所有东西（平台、弹簧垫、墙、机关……）原样复制进积木块。
-- 来源：Workspace.EFA_Greybox.BuildSite.MyBlocks 里的模型（在 Studio 里直接搭，按 Play 就生效），
--      以及 ServerStorage.CustomBlocks 里的模型（她发给 Claude 的 .rbxm 文件，写进工程后放这里）。

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rooms = require(Shared:WaitForChild("Rooms"))

local CustomBlocks = {}

local function r2(x: number): number
	return math.round(x * 2) / 2
end

local function isMarker(p: Instance): boolean
	return p:GetAttribute("BlockFrame") ~= nil
		or p:GetAttribute("Connector") ~= nil
		or p:GetAttribute("LootPoint") ~= nil
		or p:GetAttribute("FogPit") ~= nil
		or p:GetAttribute("SeesawMarker") ~= nil
end
CustomBlocks.isMarker = isMarker

-- 读一个模型；不合格返回 nil 和原因
function CustomBlocks.parse(model: Model): (any?, string?)
	local frame: BasePart? = nil
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("BlockFrame") then
			frame = d
			break
		end
	end
	if not frame then
		return nil, "找不到「范围」方块"
	end
	local fs = frame.Size
	local W, H, D = math.round(fs.X), math.round(fs.Y), math.round(fs.Z)
	if H > 150 then
		return nil, "太高了（范围高度最多 150）"
	end
	local origin = frame.Position - fs / 2
	local name = frame:GetAttribute("名字")
	local room: any = {
		id = "Custom_" .. model.Name,
		name = typeof(name) == "string" and name ~= "" and name or model.Name,
		W = W,
		D = D,
		H = H,
		weight = (frame:GetAttribute("权重") :: number?) or 8,
		highValue = frame:GetAttribute("高价值") == true,
		connectors = {},
		walls = {},
		blocks = {},
		shapes = {},
		beams = {},
		pits = {},
		seesaws = {},
		labels = {},
		loot = {},
		template = model,
		templateOrigin = origin,
	}
	local n = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= frame and isMarker(d) then
			local lp = d.Position - origin
			local s = d.Size
			local conn = d:GetAttribute("Connector")
			if typeof(conn) == "string" then
				n += 1
				local id = string.format("%s %s%d", room.name, conn == "door" and "门" or conn == "vent" and "管道" or "天窗", n)
				if conn == "hatch" then
					local face = d:GetAttribute("Face")
					if face ~= "U" and face ~= "D" then
						face = lp.Y > H / 2 and "U" or "D"
					end
					table.insert(room.connectors, { id = id, type = "hatch", face = face, c = r2(lp.X), c2 = r2(lp.Z), y = 0 })
				elseif conn == "door" or conn == "vent" then
					local dS, dN, dW, dE = lp.Z, D - lp.Z, lp.X, W - lp.X
					local m = math.min(dS, dN, dW, dE)
					local face = m == dS and "S" or m == dN and "N" or m == dW and "W" or "E"
					local c = (face == "S" or face == "N") and lp.X or lp.Z
					-- 标记的底部就是门 / 管道口的底部
					local y = math.max(0, r2(lp.Y - s.Y / 2))
					table.insert(room.connectors, { id = id, type = conn, face = face, c = r2(c), y = y })
				end
			elseif d:GetAttribute("LootPoint") then
				table.insert(room.loot, { pos = Vector3.new(lp.X, lp.Y - s.Y / 2, lp.Z), high = d:GetAttribute("High") == true })
			elseif typeof(d:GetAttribute("FogPit")) == "string" then
				local x0, x1 = lp.X - s.X / 2, lp.X + s.X / 2
				local z0, z1 = lp.Z - s.Z / 2, lp.Z + s.Z / 2
				table.insert(room.pits, { x0 = x0, x1 = x1, z0 = z0, z1 = z1, depth = (d:GetAttribute("Depth") :: number?) or 16, kind = d:GetAttribute("FogPit") == "climb" and "climb" or "spring" })
			elseif d:GetAttribute("SeesawMarker") then
				local half = math.max(s.X, s.Z) / 2
				local width = math.min(s.X, s.Z)
				local py = (d:GetAttribute("PivotHeight") :: number?) or 5.5
				local pivot = Vector3.new(lp.X, py, lp.Z)
				table.insert(room.seesaws, {
					pivot = pivot,
					half = half,
					width = width,
					tilt = math.asin(math.clamp(py / half, 0, 0.9)),
					box = Vector3.new(lp.X + width / 2 + 5, 0, lp.Z - half + 4),
					zoneA = Vector3.new(lp.X - width / 2 - 14, 0, lp.Z - half - 8),
					zoneB = Vector3.new(lp.X + width / 2 + 14, 40, lp.Z + half + 8),
				})
			end
		end
	end
	if #room.connectors == 0 then
		return nil, "没有任何接口（至少放一个门接口）"
	end
	return room, nil
end

-- 把所有自己搭的积木块加进随机拼接的池子；返回加进去的名字
function CustomBlocks.register(): { string }
	local added = {}
	local sources = {}
	local site = workspace:FindFirstChild("EFA_Greybox") and (workspace :: any).EFA_Greybox:FindFirstChild("BuildSite")
	local mine = site and site:FindFirstChild("MyBlocks")
	if mine then
		table.insert(sources, mine)
	end
	local stored = ServerStorage:FindFirstChild("CustomBlocks")
	if stored then
		table.insert(sources, stored)
	end
	CustomBlocks.rooms = {}
	for _, src in sources do
		for _, m in src:GetChildren() do
			if m:IsA("Model") then
				-- 先复制一份存起来（场地里的那份按 Play 后会被改成能玩的样子）
				local copy = m:Clone()
				local room, why = CustomBlocks.parse(copy)
				if room then
					table.insert(Rooms.Pool, room)
					table.insert(CustomBlocks.rooms, room)
					table.insert(added, string.format("%s（%d×%d×%d，%d 个接口，%d 个物资点）", room.name, room.W, room.D, room.H, #room.connectors, #room.loot))
				else
					warn(string.format("[EFA] 积木块「%s」没加进地图：%s", m.Name, why or "?"))
				end
			end
		end
	end
	return added
end
CustomBlocks.rooms = {} :: { any }

return CustomBlocks
