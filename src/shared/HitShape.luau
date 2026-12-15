--!strict
-- The geometry of melee hits, the same on client and server. `frame` is where
-- the attacker stands and which way the hit goes (see Targets.hitFrame).

local Types = require(script.Parent.CombatTypes)

local HitShape = {}

local FLAT = Vector3.new(1, 0, 1)

-- Where an attack's box is.
function HitShape.box(frame: CFrame, hitbox: { Offset: number, Height: number? }): CFrame
	return frame * CFrame.new(0, hitbox.Height or 0, -hitbox.Offset)
end

-- Horizontal degrees between straight ahead and `point`.
function HitShape.angleTo(frame: CFrame, point: Vector3): number
	local offset = (point - frame.Position) * FLAT
	if offset.Magnitude < 0.01 then
		return 0
	end
	return math.deg((frame.LookVector * FLAT):Angle(offset))
end

function HitShape.inCone(frame: CFrame, cone: Types.ConeDef, point: Vector3): boolean
	local offset = point - frame.Position
	return (offset * FLAT).Magnitude <= cone.Radius
		and math.abs(offset.Y) <= cone.Height
		and HitShape.angleTo(frame, point) <= cone.Angle / 2
end

-- `grow` is half the size of the thing at `point`.
function HitShape.inBox(box: CFrame, size: Vector3, point: Vector3, grow: Vector3): boolean
	local offset = box:PointToObjectSpace(point)
	local reach = size / 2 + grow
	return math.abs(offset.X) <= reach.X and math.abs(offset.Y) <= reach.Y and math.abs(offset.Z) <= reach.Z
end

return HitShape
