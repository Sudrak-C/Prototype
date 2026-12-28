--!strict
-- What the Survivor's client and the server have to agree on about movement: what
-- stops every move, which MoveState someone is in, and when two walls are the same.

local Config = require(script.Parent.SurvivorMovementConfig)

export type State = "Walk" | "Crouch" | "Crawl" | "Sprint" | "Slide" | "Vault" | "WallRun" | "WallJump" | "Blocked"
-- How low they are, besides any move.
export type Posture = "Stand" | "Crouch" | "Crawl"
export type Wall = { normal: Vector3, offset: number }

-- Like workspace:Raycast(origin, direction), without the parameters.
export type Cast = (origin: Vector3, direction: Vector3) -> RaycastResult?

local MoveRules = {}

-- Character attribute, set by the server (Round/SurvivorMoves). Only the Survivor's
-- own body has it.
MoveRules.ATTRIBUTE = "MoveState"

-- True during a slide jump, which has no MoveState of its own.
MoveRules.LEAPING = "Leaping"

local FLAT = Vector3.new(1, 0, 1)
local STAND_HEIGHT = 3 -- from an R6 body's middle to the floor
MoveRules.STAND_HEIGHT = STAND_HEIGHT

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
-- dead: no moves, and any move ends. `over`: attributes that don't count, because their own
-- client knows it's over before the server has said so.
function MoveRules.isBlocked(player: Player, char: Model, over: { [string]: boolean }?): boolean
	for _, name in CHARACTER_BLOCKS do
		if char:GetAttribute(name) == true and not (over and over[name]) then
			return true
		end
	end
	for _, name in PLAYER_BLOCKS do
		if player:GetAttribute(name) ~= nil and not (over and over[name]) then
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

function MoveRules.stateOf(blocked: boolean, move: string?, posture: Posture, sprinting: boolean): State
	if blocked then
		return "Blocked"
	end
	local own = if move then STATES[move] else nil
	if own then
		return own
	elseif posture ~= "Stand" then
		return posture
	end
	return if sprinting then "Sprint" else "Walk"
end

-- The posture the server has them in. Crouching is also set while they crawl.
function MoveRules.postureOf(char: Model): Posture
	if char:GetAttribute("Crawling") == true then
		return "Crawl"
	end
	return if char:GetAttribute("Crouching") == true then "Crouch" else "Stand"
end


-- Whether nothing solid is over them within `height` of the floor. `ball` is a caster()
-- with Posture.RoomRadius; `middle` is where their root is.
function MoveRules.hasRoom(ball: Cast, middle: Vector3, height: number): boolean
	local radius = Config.Posture.RoomRadius
	local above = radius + 0.3 -- where the look starts, clear of the floor
	return ball(middle + Vector3.new(0, above - STAND_HEIGHT, 0), Vector3.new(0, height - radius - above, 0)) == nil
end

-- Sprinting for real, as the server has it: it allows it and the body is being moved. Their own
-- client doesn't wait for that (client/SurvivorMovement).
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
