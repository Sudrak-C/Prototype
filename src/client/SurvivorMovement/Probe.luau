--!strict
-- Finds the ledges and walls the Survivor can use, around their body.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SurvivorMovementConfig"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local Moves = require(script.Parent.Moves)

type Body = Moves.Body
export type Side = "Left" | "Right"

local Probe = {}

local FLAT = Vector3.new(1, 0, 1)

-- The vault for the ledge in front ("Low" | "Medium" | "High") and the height of its
-- top, if there is one.
function Probe.vault(body: Body): (string?, number)
	local settings = Config.Vault
	local from = body.root.Position
	local look = body.root.CFrame.LookVector
	if body.humanoid.MoveDirection:Dot(look) <= settings.MinForward then
		return nil, 0
	end
	local wall = body.castBall(from, look * settings.Reach)
	if not wall or math.abs(wall.Normal.Y) > settings.MaxNormalY then
		return nil, 0
	end

	-- Its top: nothing above the wall, and a floor just behind it.
	local up = Vector3.new(0, settings.MaxHeight, 0)
	local inwards = look * 0.5
	if body.cast(wall.Position, up) or body.cast(wall.Position + up, inwards) then
		return nil, 0
	end
	local top = body.cast(wall.Position + up + inwards, Vector3.new(0, -settings.MaxHeight - 1, 0))
	if not top then
		return nil, 0
	end

	local kind = "Low"
	if top.Distance < settings.HighBelow and settings.High.Enabled then
		kind = "High"
	elseif top.Distance < settings.MediumBelow then
		kind = "Medium"
	end
	local vault = (settings :: any)[kind] :: Config.Vault
	local clear = vault.Clear
	if not vault.Enabled or body.cast(from + Vector3.new(0, clear.Height, 0), look * clear.Length) then
		return nil, 0
	end
	local solid = body.cast(from + Vector3.new(0, settings.WallCheckHeight, 0), look * settings.WallCheckLength)
	return if solid then kind else nil, top.Position.Y
end

-- The closest wall on this side of the body.
function Probe.wall(body: Body, side: Side): RaycastResult?
	local settings = Config.WallRun
	local frame = body.root.CFrame
	local reach = frame.RightVector * (if side == "Right" then settings.Reach else -settings.Reach)
	local best: RaycastResult? = nil
	for _, offset in { settings.RaySpread, 0, -settings.RaySpread } do
		local hit = body.cast(frame.Position + frame.LookVector * offset, reach)
		if hit and math.abs(hit.Normal.Y) <= settings.MaxNormalY and (not best or hit.Distance < best.Distance) then
			best = hit
		end
	end
	return best
end

-- A wall to run along: the side it's on, the wall, and the way along it.
function Probe.wallRun(body: Body): (Side?, RaycastResult?, Vector3?)
	local settings = Config.WallRun
	if body.cast(body.root.Position, Vector3.new(0, -settings.MinHeight, 0)) then
		return nil, nil, nil -- too low
	end
	local left, right = Probe.wall(body, "Left"), Probe.wall(body, "Right")
	local side: Side, hit = "Right", right
	if left and (not right or left.Distance <= right.Distance) then
		side, hit = "Left", left
	end
	local along = if hit then Moves.along(body, hit.Normal) else nil
	if hit and along and body.humanoid.MoveDirection:Dot(along) > settings.MinAlong then
		return side, hit, along
	end
	return nil, nil, nil
end

-- A wall to jump off, left or right of where `look` (flat) goes.
function Probe.wallJump(body: Body, look: Vector3): (Side?, RaycastResult?)
	local settings = Config.WallJump
	local from = body.root.Position + Vector3.new(0, settings.RayHeight, 0)
	local reach = (look * FLAT).Unit:Cross(Vector3.yAxis) * settings.Reach
	local function find(direction: Vector3): RaycastResult?
		local hit = body.cast(from, direction)
		return if hit and math.abs(hit.Normal.Y) < settings.MaxNormalY then hit else nil
	end
	local right, left = find(reach), find(-reach)
	if right and (not left or right.Distance <= left.Distance) then
		return "Right", right
	elseif left then
		return "Left", left
	end
	return nil, nil
end

function Probe.isGrounded(body: Body): boolean
	return body.humanoid.FloorMaterial ~= Enum.Material.Air
end

function Probe.asWall(hit: RaycastResult): MoveRules.Wall?
	return MoveRules.wall(hit.Position, hit.Normal)
end

return Probe
