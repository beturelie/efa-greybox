--!strict
-- 模块方块。每个模块是一个 Model：
--   Collision/  碰撞块（白模阶段就是看到的方块）
--   Visual/     外观模型（白模阶段为空）
-- 以后换美术：把模型放进 Visual 并关掉它的碰撞，再把 Collision 里的块设成透明。
-- 碰撞形状永远不变，手感就不会被美术改坏。

local Config = require(script.Parent.Config)

local Blocks = {}

export type BlockSpec = {
	name: string,
	kind: string,
	size: Vector3,
	pos: Vector3, -- 中心点
	collide: boolean?,
	attrs: { [string]: any }?,
}

function Blocks.make(parent: Instance, spec: BlockSpec): Model
	local model = Instance.new("Model")
	model.Name = spec.name
	model:SetAttribute("Kind", spec.kind)

	local collision = Instance.new("Folder")
	collision.Name = "Collision"
	collision.Parent = model

	local visual = Instance.new("Folder")
	visual.Name = "Visual"
	visual.Parent = model

	local look = Config.Kinds[spec.kind] or Config.Kinds.Wall
	local collide = spec.collide ~= false
	local function piece(name: string, size: Vector3, pos: Vector3, color: Color3, material: Enum.Material): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Size = size
		part.CFrame = CFrame.new(pos)
		part.Color = color
		part.Material = material
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CanCollide = collide
		part.CanQuery = collide
		part.CanTouch = collide
		part:SetAttribute("Kind", spec.kind)
		part.Parent = collision
		return part
	end

	local part: Part
	local capT = Config.CapThickness
	if (look :: any).Cap and spec.size.Y > capT * 2 then
		-- 暗色主体 + 亮色顶盖（两块都参与碰撞）
		local bodyH = spec.size.Y - capT
		local bottomY = spec.pos.Y - spec.size.Y / 2
		piece("Block", Vector3.new(spec.size.X, bodyH, spec.size.Z), Vector3.new(spec.pos.X, bottomY + bodyH / 2, spec.pos.Z), look.Color, look.Material)
		local topY = spec.pos.Y + spec.size.Y / 2
		part = piece("Cap", Vector3.new(spec.size.X, capT, spec.size.Z), Vector3.new(spec.pos.X, topY - capT / 2, spec.pos.Z), Config.CapColor(topY), Enum.Material.SmoothPlastic)
	else
		part = piece("Block", spec.size, spec.pos, look.Color, look.Material)
	end
	if spec.attrs then
		for k, v in spec.attrs do
			model:SetAttribute(k, v)
		end
	end

	model.PrimaryPart = part
	model.Parent = parent
	return model
end

-- 用两个角（任意顺序）定义一个方块
function Blocks.box(parent: Instance, name: string, kind: string, a: Vector3, b: Vector3, collide: boolean?, attrs: { [string]: any }?): Model
	local lo = a:Min(b)
	local hi = a:Max(b)
	return Blocks.make(parent, {
		name = name,
		kind = kind,
		size = hi - lo,
		pos = (lo + hi) / 2,
		collide = collide,
		attrs = attrs,
	})
end

-- 异形平台：圆柱 / 球 / 五角星 / 十字。cf 是顶面中心，size 是外接尺寸（直径、厚度）。
-- 碰撞块放在 Collision 里，和方块平台一样能被识别为落脚点。
function Blocks.shape(parent: Instance, name: string, shape: string, top: Vector3, diameter: number, thick: number, color: Color3?, attrs: { [string]: any }?): Model
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Kind", "Platform")
	model:SetAttribute("Shape", shape)
	local collision = Instance.new("Folder")
	collision.Name = "Collision"
	collision.Parent = model
	local visual = Instance.new("Folder")
	visual.Name = "Visual"
	visual.Parent = model
	local col = color or Config.CapColor(top.Y)
	local function part(n: string, size: Vector3, cf: CFrame, ptype: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = n
		p.Anchored = true
		p.Size = size
		p.CFrame = cf
		p.Color = col
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if ptype then
			p.Shape = ptype
		end
		p:SetAttribute("Kind", "Platform")
		p.Parent = collision
		return p
	end
	local center = top - Vector3.new(0, thick / 2, 0)
	local primary: Part
	if shape == "Cylinder" then
		-- 圆柱默认沿 X 轴，转 90° 变成竖着的圆盘
		primary = part("Disc", Vector3.new(thick, diameter, diameter), CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
	elseif shape == "Ball" then
		primary = part("Ball", Vector3.new(diameter, diameter, diameter), CFrame.new(top - Vector3.new(0, diameter / 2, 0)), Enum.PartType.Ball)
	elseif shape == "Star" then
		-- 五条胳膊 + 中间一个小圆盘
		local arm = diameter / 2
		for i = 0, 4 do
			local a = math.rad(i * 72)
			part("Arm" .. i, Vector3.new(arm * 0.42, thick, arm), CFrame.new(center) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -arm / 2))
		end
		primary = part("Hub", Vector3.new(thick, arm * 0.9, arm * 0.9), CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
	elseif shape == "Cross" then
		part("Bar1", Vector3.new(diameter, thick, diameter * 0.34), CFrame.new(center))
		primary = part("Bar2", Vector3.new(diameter * 0.34, thick, diameter), CFrame.new(center))
	else
		primary = part("Block", Vector3.new(diameter, thick, diameter), CFrame.new(center))
	end
	if attrs then
		for k, v in attrs do
			model:SetAttribute(k, v)
		end
	end
	model.PrimaryPart = primary
	model.Parent = parent
	return model
end

-- 斜着放的长条（钢丝的一段）：a、b 是顶面中线的两端
function Blocks.beam(parent: Instance, name: string, a: Vector3, b: Vector3, width: number, thick: number, color: Color3?): Model
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Kind", "Platform")
	local collision = Instance.new("Folder")
	collision.Name = "Collision"
	collision.Parent = model
	local visual = Instance.new("Folder")
	visual.Name = "Visual"
	visual.Parent = model
	local mid = (a + b) / 2 - Vector3.new(0, thick / 2, 0)
	local len = (Vector3.new(b.X, 0, b.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude
	local p = Instance.new("Part")
	p.Name = "Beam"
	p.Anchored = true
	p.Size = Vector3.new(width, thick, len)
	p.CFrame = CFrame.lookAt(mid, mid + Vector3.new(b.X - a.X, 0, b.Z - a.Z))
	p.Color = color or Config.CapColor(a.Y)
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("Kind", "Platform")
	p.Parent = collision
	model.PrimaryPart = p
	model.Parent = parent
	return model
end

-- 从命中的 Part 找到它所属的模块 Model
function Blocks.modelOf(part: Instance?): Model?
	if part and part.Parent and part.Parent.Name == "Collision" then
		local m = part.Parent.Parent
		if m and m:IsA("Model") then
			return m
		end
	end
	return nil
end

return Blocks
