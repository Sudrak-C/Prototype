--!strict
-- The Survivor's animations between the parkour moves: standing, walking, sprinting,
-- crouching, jumping, falling and landing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SurvivorMovementConfig"))
local Moves = require(script.Parent.Moves)

local P = Config.Playback
local SETTLE = 0.25 -- on the ground this long, a move is really over
-- Seconds before a slide jump lands that the next clip starts, unseen under it. The
-- sprint's arms are then closest to where the jump leaves them, so none of them jerks.
local STRIDE_BEFORE_LANDING = 0.42

-- What plays under a move's own clip, ready for when that ends.
local UNDER: { [string]: string } = {
	Vault = "Sprint",
	WallRun = "Fall",
	WallRunJump = "Fall",
	WallJump = "Fall",
}

local Locomotion = {}
Locomotion.__index = Locomotion

export type Locomotion = typeof(setmetatable(
	{} :: {
		body: Moves.Body,
		sprinting: boolean,
		crouched: boolean,
		busy: boolean, -- in a move
		settleLeft: number, -- seconds on the ground until the last move is over
		startLeft: number, -- seconds of SprintStart left
		fallSpeed: number, -- the fastest since the last landing
		hardLandedAt: number,
	},
	Locomotion
))

function Locomotion.new(body: Moves.Body): Locomotion
	return setmetatable({
		body = body,
		sprinting = false,
		crouched = false,
		busy = false,
		settleLeft = 0,
		startLeft = 0,
		fallSpeed = 0,
		hardLandedAt = -math.huge,
	}, Locomotion)
end

-- A parkour move begins; its own clip takes over.
function Locomotion.onMove(self: Locomotion)
	local anims = self.body.anims
	self.startLeft = 0
	self.fallSpeed = 0
	self.settleLeft = SETTLE
	for _, name in { "SprintStart", "Jump", "LandHard" } do
		anims:stop(name, 0.1)
	end
	anims:releaseAir()
end

function Locomotion.onState(self: Locomotion, state: Enum.HumanoidStateType)
	local anims = self.body.anims
	if state == Enum.HumanoidStateType.Jumping then
		if not self.busy and not self.sprinting then
			anims:play("Jump")
		end
	elseif state == Enum.HumanoidStateType.Landed then
		anims:stop("Jump", 0.1)
		if self.fallSpeed >= P.HardLandSpeed and not self.busy then
			self.hardLandedAt = os.clock()
			anims:play("LandHard", 0.075)
		end
		self.fallSpeed = 0
	end
end

function Locomotion.setSprinting(self: Locomotion, on: boolean)
	local anims = self.body.anims
	if on and not self.sprinting then
		self.sprinting = true
		self.startLeft = P.SprintStartSeconds
		anims:setLoop(nil)
		anims:play("SprintStart")
	elseif not on and self.sprinting then
		self.sprinting = false
		anims:stop("SprintStart", P.SprintEndBlend)
	end
end

-- Every frame. `move` is the parkour move they're in.
function Locomotion.update(self: Locomotion, dt: number, move: string?, sprinting: boolean, crouched: boolean)
	local body = self.body
	local anims, humanoid, root = body.anims, body.humanoid, body.root
	local held = root.Anchored -- carried, or in the heli
	local grounded = held or humanoid.FloorMaterial ~= Enum.Material.Air
	local moving = not held and humanoid.MoveDirection.Magnitude > 0 and humanoid.WalkSpeed > 0

	self.busy = move ~= nil
	if not grounded then
		self.fallSpeed = math.max(self.fallSpeed, -root.AssemblyLinearVelocity.Y)
		anims:stop("LandHard")
	end
	if move == "SlideJump" or (not grounded and anims:isPlaying("SlideJump")) then
		-- Its clip ends as they land, in what they'll do there. Only if it ends in the
		-- air do they go on to fall.
		self.sprinting = self.sprinting and sprinting
		if anims:timeLeft("SlideJump") > STRIDE_BEFORE_LANDING then
			anims:setLoop(nil)
		else
			anims:setLoop(if sprinting then "Sprint" elseif moving then "Walk" else "Idle", P.MoveBlend)
		end
		return
	elseif move then
		anims:setLoop(UNDER[move])
		return
	end

	local fade: number? = nil
	if self.settleLeft > 0 then
		if not grounded then
			-- Out of a move, or over a thin ledge: they fall, also with sprint held.
			self.settleLeft = SETTLE
			self.sprinting = self.sprinting and sprinting
			anims:stop("SprintStart", P.MoveBlend)
			anims:setLoop("Fall", P.MoveBlend)
			return
		end
		self.settleLeft -= dt
		anims:releaseAir()
		fade = P.MoveBlend
	end
	if self.sprinting and not sprinting then
		fade = P.SprintEndBlend
	end
	self:setSprinting(sprinting)

	if moving and os.clock() - self.hardLandedAt > P.HardLandCancel then
		anims:stop("LandHard", 0.25)
	end
	if sprinting then
		local speed = if grounded then 1 else P.AirSprint
		if self.startLeft > 0 then
			self.startLeft -= dt * speed
			anims:setSpeed("SprintStart", speed)
		end
		if self.startLeft <= 0 then
			anims:stop("SprintStart", 0.1)
			anims:setLoop("Sprint", fade)
			anims:setSpeed("Sprint", speed)
		end
	elseif not grounded then
		anims:setLoop(if anims:isPlaying("Jump") then nil else "Fall", fade)
	elseif crouched then
		anims:setLoop(if moving then "CrouchWalk" else "CrouchIdle", fade)
	elseif moving then
		anims:setLoop("Walk", fade)
		local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		anims:setSpeed("Walk", math.min(speed / P.WalkSpeedAtOne, P.WalkMax))
	else
		anims:setLoop("Idle", fade)
	end
end

return Locomotion
