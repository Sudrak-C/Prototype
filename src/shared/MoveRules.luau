--!strict
-- What the Survivor's client and the server have to agree on about movement: what
-- stops every move, which MoveState someone is in, and when two walls are the same.

local Config = require(script.Parent.SurvivorMovementConfig)

export type State = "Walk" | "Crouch" | "Sprint" | "Slide" | "Vault" | "WallRun" | "WallJump" | "Blocked"
export type Wall = { normal: Vector3, offset: number }

-- Like workspace:Raycast(origin, direction), without the parameters.
export type Cast = (origin: Vector3, direction: Vector3) -> RaycastResult?

local MoveRules = {}

-- Character attribute, set by the server (Round/SurvivorMoves). Only the Survivor's
-- own body has it.
MoveRules.ATTRIBUTE = "MoveState"

local FLAT = Vector3.new(1, 0, 1)

local CHARACTER_BLOCKS = { "Stunned", "MoveLocked", "Busy", "Held", "UsingItem" }
local PLAYER_BLOCKS = { "PullingLever", "BoardingHeli", "InHeli" }

-- The state while each move lasts. One that isn't here has none of its own.
local STATES: { [string]: State } = {
	Slide = "Slide",
	Vault = "Vault",
	WallRun = "WallRun",
	WallRunJump = "WallJump",
	WallJump = "WallJump",
}

-- Moves with a stamina price of their own: sprinting costs nothing meanwhile.
MoveRules.PAID = { Slide = true, Vault = true, WallRun = true, WallJump = true } :: { [any]: boolean }

function MoveRules.isSurvivorBody(char: Model?): boolean
	return char ~= nil and char:GetAttribute(MoveRules.ATTRIBUTE) ~= nil
end

-- Stunned, grabbed, pushed away, locked, at a lever, on the heli, using an item or
-- dead: no moves, and any move ends.
function MoveRules.isBlocked(player: Player, char: Model): boolean
	for _, name in CHARACTER_BLOCKS do
		if char:GetAttribute(name) == true then
			return true
		end
	end
	for _, name in PLAYER_BLOCKS do
		if player:GetAttribute(name) ~= nil then
			return true
		end
	end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	return not humanoid
		or humanoid.Health <= 0
		or not (root and root:IsA("BasePart"))
		or root.Anchored
		or root:FindFirstChild("Knockback") ~= nil -- Combat/Status, while it pushes
end

function MoveRules.stateOf(blocked: boolean, move: string?, crouched: boolean, sprinting: boolean): State
	if blocked then
		return "Blocked"
	end
	local own = if move then STATES[move] else nil
	if own then
		return own
	elseif crouched then
		return "Crouch"
	end
	return if sprinting then "Sprint" else "Walk"
end

-- Sprinting for real: the server allows it and the body is being moved.
function MoveRules.isSprinting(char: Model, humanoid: Humanoid): boolean
	return char:GetAttribute("SprintMultiplier") ~= nil and humanoid.MoveDirection.Magnitude > 0.1
end

-- The wall a ray hit, as a flat plane; nil if it's no wall (or nonsense).
function MoveRules.wall(point: Vector3, normal: Vector3): Wall?
	local flat = normal * FLAT
	if not (flat.Magnitude > 0.5 and flat.Magnitude < 1.5) then
		return nil
	end
	return { normal = flat.Unit, offset = flat.Unit:Dot(point) }
end

function MoveRules.isUsed(wall: Wall, used: { Wall }): boolean
	local settings = Config.WallRun
	for _, other in used do
		if
			wall.normal:Dot(other.normal) >= math.cos(math.rad(settings.SameWallAngle))
			and math.abs(wall.offset - other.offset) <= settings.SameWallGap
		then
			return true
		end
	end
	return false
end

local function isSomeone(part: Instance): boolean
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

-- Looks for walls and floors for this body. Someone's body isn't one, and nor is
-- anything you can walk through. With a `radius` it looks with a ball that thick.
function MoveRules.caster(char: Model, radius: number?): Cast
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	params.RespectCanCollide = true
	return function(origin, direction)
		local hit = if radius
			then workspace:Spherecast(origin, radius, direction, params)
			else workspace:Raycast(origin, direction, params)
		return if hit and not isSomeone(hit.Instance) then hit else nil
	end
end

-- The upward speed with which someone `height` off the ground is back down after
-- `airTime`, if it's kept for `held` seconds and then only gravity works.
function MoveRules.jumpSpeed(airTime: number, held: number, height: number): number
	local free = math.max(airTime - held, 0)
	return (workspace.Gravity * free * free / 2 - height) / airTime
end

-- The upward speed that rises `height` in all, if it's kept for `held` seconds and
-- then only gravity works.
function MoveRules.riseSpeed(height: number, held: number): number
	local g = workspace.Gravity
	return -g * held + math.sqrt((g * held) ^ 2 + 2 * g * math.max(height, 0))
end

return MoveRules
