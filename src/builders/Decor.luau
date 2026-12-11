--!strict
-- 装饰（只为了画面，不碰平台跳跃）：
--   1. 换材质：每个积木块一种风格，只换「墙」和「地板/天花板」的颜色和材质；平台、顶盖、弹簧垫一律不动，落脚点还是一眼能认出来。
--   2. 摆装饰：只贴在墙上（离墙很薄）、挂在天花板上、或者是贴地的薄片。全部不能碰、射线也打不到，
--      不会被当成落脚点，也不会挡镜头。墙上的东西都放在 9 格以上或者贴墙 0.3 格以内，不像能站的台子。
--   以后换正式美术，只要改这一个文件。

local Decor = {}

type Style = {
	wall: Color3,
	wallMat: Enum.Material,
	floor: Color3,
	floorMat: Enum.Material,
	ceil: Color3,
	trim: Color3, -- 墙脚踢脚线 / 腰线
	lamp: Color3, -- 灯光颜色
	kind: string, -- 装饰种类
}

Decor.Styles = {
	-- 起点：旧学校的大厅
	lobby = { wall = Color3.fromRGB(226, 214, 190), wallMat = Enum.Material.Plaster, floor = Color3.fromRGB(92, 112, 140), floorMat = Enum.Material.Carpet, ceil = Color3.fromRGB(235, 232, 225), trim = Color3.fromRGB(120, 150, 110), lamp = Color3.fromRGB(255, 236, 200), kind = "school" },
	-- 仓库回廊
	warehouse = { wall = Color3.fromRGB(150, 140, 128), wallMat = Enum.Material.Concrete, floor = Color3.fromRGB(110, 98, 84), floorMat = Enum.Material.WoodPlanks, ceil = Color3.fromRGB(120, 115, 108), trim = Color3.fromRGB(200, 170, 60), lamp = Color3.fromRGB(255, 210, 150), kind = "warehouse" },
	-- 下沉庭院
	courtyard = { wall = Color3.fromRGB(176, 110, 90), wallMat = Enum.Material.Brick, floor = Color3.fromRGB(214, 210, 198), floorMat = Enum.Material.CeramicTiles, ceil = Color3.fromRGB(200, 196, 186), trim = Color3.fromRGB(70, 120, 80), lamp = Color3.fromRGB(255, 225, 180), kind = "courtyard" },
	-- 风之工厂
	factory = { wall = Color3.fromRGB(96, 104, 112), wallMat = Enum.Material.CorrodedMetal, floor = Color3.fromRGB(70, 74, 80), floorMat = Enum.Material.DiamondPlate, ceil = Color3.fromRGB(60, 62, 68), trim = Color3.fromRGB(235, 190, 40), lamp = Color3.fromRGB(200, 225, 255), kind = "factory" },
	-- 额外撤离点
	exit = { wall = Color3.fromRGB(196, 222, 206), wallMat = Enum.Material.Plaster, floor = Color3.fromRGB(230, 228, 222), floorMat = Enum.Material.Marble, ceil = Color3.fromRGB(240, 240, 236), trim = Color3.fromRGB(240, 190, 90), lamp = Color3.fromRGB(255, 240, 210), kind = "exit" },
} :: { [string]: Style }

local function styleOf(room: any): Style?
	if room.style then
		return Decor.Styles[room.style]
	elseif room.isStart then
		return Decor.Styles.lobby
	elseif room.exit then
		return Decor.Styles.exit
	elseif room.id == "BlockA" then
		return Decor.Styles.warehouse
	elseif room.id == "BlockB" then
		return Decor.Styles.courtyard
	end
	return nil -- 自己搭的积木块不动
end

local function deco(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p:SetAttribute("Decor", true)
	p.Parent = parent
	return p
end

-- 墙面坐标：face 上 u（沿墙）、y（高度）→ 贴着墙里侧 off 格的位置，和朝屋里的方向
local function wallFrame(room: any, face: string, u: number, y: number, off: number, wall: number): CFrame
	local W, D = room.W, room.D
	if face == "S" then
		return CFrame.lookAt(Vector3.new(u, y, wall + off), Vector3.new(u, y, wall + off + 1))
	elseif face == "N" then
		return CFrame.lookAt(Vector3.new(u, y, D - wall - off), Vector3.new(u, y, D - wall - off - 1))
	elseif face == "W" then
		return CFrame.lookAt(Vector3.new(wall + off, y, u), Vector3.new(wall + off + 1, y, u))
	else
		return CFrame.lookAt(Vector3.new(W - wall - off, y, u), Vector3.new(W - wall - off - 1, y, u))
	end
end

-- 一面墙上避开门口 / 管道口的一段段区间
local function freeSpans(room: any, face: string, len: number): { { number } }
	local cuts = {}
	for _, c in room.connectors do
		if c.face == face then
			table.insert(cuts, { c.c - 10, c.c + 10 })
		end
	end
	table.sort(cuts, function(a, b)
		return a[1] < b[1]
	end)
	local out, x = {}, 6
	for _, cut in cuts do
		if cut[1] > x + 4 then
			table.insert(out, { x, cut[1] })
		end
		x = math.max(x, cut[2])
	end
	if len - 6 > x + 4 then
		table.insert(out, { x, len - 6 })
	end
	return out
end

function Decor.apply(model: Model, room: any, wall: number)
	local st = styleOf(room)
	if not st then
		return
	end
	local style = st :: Style
	local H = room.H
	-- 1. 换材质（只换墙、地板、天花板）
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local kind = d:GetAttribute("Kind")
			local owner = d:FindFirstAncestorWhichIsA("Model")
			local special = owner ~= nil and owner ~= model and (owner:GetAttribute("Fan") or owner:GetAttribute("ExitGate"))
			if kind == "Wall" and not special then
				d.Color = style.wall
				d.Material = style.wallMat
			elseif kind == "Floor" then
				local isCeil = d.Position.Y > H - 3
				d.Color = isCeil and style.ceil or style.floor
				d.Material = isCeil and Enum.Material.Plaster or style.floorMat
			end
		end
	end

	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	folder.Parent = model
	local rng = Random.new(math.random(1, 1e6))
	local lights = 0
	local faces = { S = room.W, N = room.W, W = room.D, E = room.D }
	for face, len in faces do
		for _, span in freeSpans(room, face, len) do
			local a, b = span[1], span[2]
			-- 踢脚线（贴墙，高 0.8，厚 0.15：太薄站不上去）
			local mid = (a + b) / 2
			deco(folder, "Trim", Vector3.new(b - a, 0.8, 0.15), wallFrame(room, face, mid, 0.4, 0.08, wall), style.trim)
			-- 腰线
			deco(folder, "Stripe", Vector3.new(b - a, 0.5, 0.1), wallFrame(room, face, mid, 9.5, 0.05, wall), style.trim:Lerp(style.wall, 0.4))
			-- 每隔一段一个装饰
			local step = style.kind == "factory" and 18 or 22
			local u = a + rng:NextNumber(4, step)
			while u < b - 4 do
				local k = style.kind
				if k == "school" then
					-- 海报 / 告示板（贴墙 0.1 厚）
					local w, h = rng:NextNumber(3, 6), rng:NextNumber(3, 5)
					local col = ({ Color3.fromRGB(240, 120, 110), Color3.fromRGB(120, 180, 240), Color3.fromRGB(250, 220, 110), Color3.fromRGB(150, 210, 140) })[rng:NextInteger(1, 4)]
					deco(folder, "Poster", Vector3.new(w, h, 0.1), wallFrame(room, face, u, rng:NextNumber(12, 15), 0.06, wall), col, Enum.Material.Fabric)
				elseif k == "warehouse" then
					-- 墙上的编号牌 + 黄色警示条
					deco(folder, "Sign", Vector3.new(4, 2, 0.1), wallFrame(room, face, u, 14, 0.06, wall), Color3.fromRGB(240, 200, 60))
					deco(folder, "SignDark", Vector3.new(3.2, 1.2, 0.12), wallFrame(room, face, u, 14, 0.07, wall), Color3.fromRGB(40, 40, 44))
				elseif k == "courtyard" then
					-- 爬墙的藤蔓（一串细长绿条，从高处垂下来）
					local top = math.min(H - 3, rng:NextNumber(20, 34))
					local len2 = rng:NextNumber(6, 14)
					deco(folder, "Vine", Vector3.new(0.6, len2, 0.12), wallFrame(room, face, u, top - len2 / 2, 0.06, wall), Color3.fromRGB(70, 130, 70), Enum.Material.Grass)
					deco(folder, "Vine2", Vector3.new(0.5, len2 * 0.7, 0.12), wallFrame(room, face, u + 1.2, top - len2 * 0.35, 0.06, wall), Color3.fromRGB(90, 150, 80), Enum.Material.Grass)
				elseif k == "factory" then
					-- 竖着的管子 + 警示牌
					deco(folder, "PipeV", Vector3.new(H - 4, 1.2, 1.2), wallFrame(room, face, u, (H - 4) / 2, 0.15, wall) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(150, 70, 50), Enum.Material.Metal, Enum.PartType.Cylinder)
					if rng:NextNumber() < 0.5 then
						deco(folder, "Warn", Vector3.new(2.4, 2.4, 0.1), wallFrame(room, face, u + 3, 12, 0.06, wall) * CFrame.Angles(0, 0, math.pi / 4), Color3.fromRGB(240, 190, 40))
					end
				elseif k == "exit" then
					deco(folder, "Garland", Vector3.new(0.5, 0.5, 0.5), wallFrame(room, face, u, 16 + math.sin(u) * 0.6, 0.3, wall), Color3.fromHSV(rng:NextNumber(), 0.5, 1), Enum.Material.Neon, Enum.PartType.Ball)
				end
				-- 壁灯（真的有光，偶尔一盏，营造局部光）
				if lights < 8 and rng:NextNumber() < 0.35 then
					lights += 1
					local lamp = deco(folder, "WallLamp", Vector3.new(1.4, 0.9, 0.5), wallFrame(room, face, u + 6, 17, 0.25, wall), style.lamp, Enum.Material.Neon)
					local pl = Instance.new("PointLight")
					pl.Color = style.lamp
					pl.Range = 26
					pl.Brightness = 1.2
					pl.Shadows = false
					pl.Parent = lamp
				end
				u += step + rng:NextNumber(-4, 6)
			end
		end
		-- 工厂：高处横着一根长管子
		if style.kind == "factory" then
			for _, span in freeSpans(room, face, len) do
				local a, b = span[1], span[2]
				deco(folder, "PipeH", Vector3.new(b - a, 1.6, 1.6), wallFrame(room, face, (a + b) / 2, H - 8, 0.9, wall) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(110, 115, 120), Enum.Material.Metal, Enum.PartType.Cylinder)
			end
		end
	end
	-- 天花板吊灯：几盏，灯罩是扁的、挂在很高的地方
	local n = math.clamp(math.floor(room.W * room.D / 4000), 2, 8)
	for _ = 1, n do
		local x, z = rng:NextNumber(10, room.W - 10), rng:NextNumber(10, room.D - 10)
		local cord = rng:NextNumber(3, 6)
		deco(folder, "Cord", Vector3.new(0.15, cord, 0.15), CFrame.new(x, H - 2 - cord / 2, z), Color3.fromRGB(40, 40, 40))
		local shade = deco(folder, "Lamp", Vector3.new(0.8, 3, 3), CFrame.new(x, H - 2 - cord - 0.4, z) * CFrame.Angles(0, 0, math.pi / 2), style.lamp, Enum.Material.Neon, Enum.PartType.Cylinder)
		if lights < 12 then
			lights += 1
			local pl = Instance.new("PointLight")
			pl.Color = style.lamp
			pl.Range = 40
			pl.Brightness = 1.4
			pl.Shadows = false
			pl.Parent = shade
		end
	end
	-- 地上的贴片（厚 0.04，和地板齐平：水渍 / 油漆 / 地砖拼花）
	for _ = 1, math.clamp(math.floor(room.W * room.D / 1500), 3, 14) do
		local x, z = rng:NextNumber(8, room.W - 8), rng:NextNumber(8, room.D - 8)
		local sz = rng:NextNumber(2, 6)
		local inPit = false
		for _, pit in room.pits do
			if x > pit.x0 - 4 and x < pit.x1 + 4 and z > pit.z0 - 4 and z < pit.z1 + 4 then
				inPit = true
			end
		end
		if inPit then
			continue
		end
		local col = style.kind == "factory" and Color3.fromRGB(40, 40, 46) or style.floor:Lerp(Color3.new(0, 0, 0), 0.15)
		deco(folder, "Stain", Vector3.new(0.04, sz, sz * rng:NextNumber(0.6, 1.3)), CFrame.new(x, 0.03, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.pi / 2), col, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	end
end

return Decor
