--!strict
-- 班次之间的滑梯（真的能滑）：
--   达到指标后，起点房间角落地上的盖子打开，露出一个洞。跳进去就掉进一条有碰撞的圆管，
--   圆管在起点房间正下方绕螺旋往下，一直通到下一层起点房间的另一个角落，从圆形出口滑出来。
--   下一层就在这一层正下方 Drop 格。每一层从哪个角落离开轮流换（东北 / 西北），
--   这样一层的「出口」和「下一个入口」不会挤在同一个角落。

local Slide = {}

Slide.Drop = 200 -- 上下两层地面的高差
Slide.Turns = 12 -- 螺旋转几圈
Slide.Radius = 5.5 -- 螺旋半径（管子中心线）
Slide.TubeR = 4 -- 管子内径的一半（正八边形）
Slide.SegPerTurn = 20
Slide.MaxSpeed = 46 -- 滑行最快速度
Slide.Accel = 40

-- 起点房间里两个角落（房间局部坐标）：螺旋中心、出口朝向（角度）
Slide.Corners = {
	NE = { cx = 37.5, cz = 37.5, endAngle = 135 },
	NW = { cx = 10.5, cz = 37.5, endAngle = 225 },
}

-- 第几班离开时用哪个角落
function Slide.leaveCorner(shift: number): string
	return shift % 2 == 1 and "NE" or "NW"
end

Slide.OpenSegments = 4 -- 入口这几段管子顶上是开着的
Slide.HoleHalf = 2.5 -- 地上入口洞的半宽（洞是 5×5）

-- 入口洞在起点房间里的位置（局部坐标，xz）：对准开口那几段的中间
function Slide.holeCenter(corner: string): (number, number)
	local c = Slide.Corners[corner]
	local t = (Slide.OpenSegments / 2) / (Slide.Turns * Slide.SegPerTurn)
	local a = math.rad(c.endAngle) - Slide.Turns * 2 * math.pi * (1 - t)
	return c.cx + Slide.Radius * math.cos(a), c.cz + Slide.Radius * math.sin(a)
end

-- 管子中心线上的点。origin = 上面那一层起点房间的局部原点（世界坐标，Y = 那一层的地面）。t = 0（入口）..1（出口）
function Slide.point(origin: Vector3, corner: string, t: number): Vector3
	local c = Slide.Corners[corner]
	local a = math.rad(c.endAngle) - Slide.Turns * 2 * math.pi * (1 - t)
	local top = origin.Y - 5
	local bottom = origin.Y - Slide.Drop + 3.9 -- 出口处管底和下一层地面齐平
	-- 上面陡、下面平，出口那一段几乎是平的，滑出去不会撞地
	local y = top - (top - bottom) * (1 - (1 - t) ^ 1.4)
	return Vector3.new(origin.X + c.cx + Slide.Radius * math.cos(a), y, origin.Z + c.cz + Slide.Radius * math.sin(a))
end

return Slide
