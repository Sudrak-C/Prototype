--!strict
-- The physics of each parkour move. Every function here starts one on the body and
-- returns it as a Move; SurvivorMovement decides when, steps it before physics and
-- stops it. Nothing here sets WalkSpeed: a LinearVelocity carries the body, and an
-- AlignOrientation turns it in the moves that are `free` of CameraLock.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SurvivorMovementConfig"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local Anims = require(script.Parent.Anims)

export type Body = {
	char: Model,
	humanoid: Humanoid,
	root: BasePart,
	attachment: Attachment,
	align: AlignOrientation,
	cast: MoveRules.Cast,
	castBall: MoveRules.Cast, -- as thick as Vault.Radius
	anims: Anims.Anims,
}

export type Move = {
	name: string,
	free: boolean, -- it turns the body itself
	open: boolean?, -- any other move may start out of it (now)
	step: (dt: number) -> boolean, -- false = it's over
	stop: () -> (),
	-- What Space does during it.
	jump: { name: string, start: () -> Move }?,
}

local Moves = {}

local FLAT = Vector3.new(1, 0, 1)
local DOWN = Vector3.new(0, -5, 0)
local STAND_HEIGHT = 3 -- from an R6 body's middle to the floor
local LANDS_LATE = 0.05 -- seconds a slide jump's last pose waits for the ground
local CLEARANCE = 0.05 -- a vault ends this far above the ledge, so nothing scrapes
local MISSED_LEDGE = 0.1 -- seconds without a floor after a vault's way up: carried over it

local function newMover(body: Body, velocity: Vector3): LinearVelocity
	local mover = Instance.new("LinearVelocity")
	mover.Name = "ParkourMover"
	mover.Attachment0 = body.attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.VectorVelocity = velocity
	return mover
end

local function face(body: Body, look: Vector3, tilt: number?)
	body.align.CFrame = CFrame.lookAlong(Vector3.zero, look) * CFrame.Angles(0, 0, math.rad(tilt or 0))
end

-- The way along a wall that the body is facing.
function Moves.along(body: Body, normal: Vector3): Vector3?
	local flat = normal * FLAT
	if flat.Magnitude < 0.001 then
		return nil
	end
	local along = flat.Unit:Cross(Vector3.yAxis)
	return if along:Dot(body.root.CFrame.LookVector) < 0 then -along else along
end

-- Off the ground (or a wall) at this velocity, held for `seconds`.
local function launch(body: Body, name: string, velocity: Vector3, seconds: number, busySeconds: number): Move
	local mover = newMover(body, velocity)
	mover.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	mover.MaxAxesForce = Config.SlideJump.Force
	mover.Parent = body.root
	body.root.AssemblyLinearVelocity = velocity
	body.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	local elapsed = 0
	return {
		name = name,
		free = false,
		step = function(dt)
			elapsed += dt
			if elapsed >= seconds then
				mover:Destroy()
				if body.humanoid.FloorMaterial ~= Enum.Material.Air then
					return false -- landed already
				end
			end
			return elapsed < busySeconds
		end,
		stop = function()
			mover:Destroy()
		end,
	}
end

-- In the air until they land or start another move. On flat ground that's AirTime, and
-- the clip's last frame is when the feet touch down.
local function slideJump(body: Body, direction: Vector3): Move
	local settings = Config.SlideJump
	local root, humanoid = body.root, body.humanoid
	local move = body.humanoid.MoveDirection * FLAT
	if move.Magnitude > 0.1 then
		local steered = direction:Lerp(move.Unit, settings.Steer)
		direction = if steered.Magnitude > 0.01 then steered.Unit else direction
	end
	body.anims:playFor("SlideJump", Config.Playback.MoveBlend, settings.AirTime, true)
	local ground = root.Position.Y
	root.CFrame += Vector3.new(0, settings.Lift, 0)
	local up = MoveRules.jumpSpeed(settings.AirTime, settings.LaunchSeconds, settings.Lift)
	local jump = launch(
		body,
		"SlideJump",
		direction * settings.Speed + Vector3.new(0, up, 0),
		settings.LaunchSeconds,
		math.huge
	)

	local launchStep, launchStop = jump.step, jump.stop
	local elapsed = 0
	jump.step = function(dt)
		elapsed += dt
		launchStep(dt)
		if elapsed < settings.LaunchSeconds then
			return true
		end
		if not jump.open then
			jump.open = true
			-- The hold ends on a frame, a bit late: this still lands them on time.
			local rest = MoveRules.jumpSpeed(settings.AirTime - elapsed, 0, root.Position.Y - ground)
			root.AssemblyLinearVelocity = root.AssemblyLinearVelocity * FLAT + Vector3.new(0, rest, 0)
		end
		if elapsed >= settings.AirTime + LANDS_LATE then
			body.anims:release("SlideJump") -- off something high: they fall on
		elseif elapsed + dt > settings.AirTime then
			body.anims:hold("SlideJump")
		end
		local state = humanoid:GetState()
		return humanoid.FloorMaterial == Enum.Material.Air
			and state ~= Enum.HumanoidStateType.Climbing
			and state ~= Enum.HumanoidStateType.Swimming
	end
	jump.stop = function()
		launchStop()
		body.anims:release("SlideJump")
	end
	return jump
end

function Moves.slide(body: Body, direction: Vector3): Move
	local settings = Config.Slide
	local anims = body.anims
	local elapsed, airTime = 0, 0
	local looping = false
	anims:play("SlideStart", 0.06)
	face(body, direction)

	local mover = newMover(body, direction * settings.StartSpeed)
	mover.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	mover.MaxAxesForce = Vector3.new(settings.Force, 0, settings.Force)
	mover.Parent = body.root

	return {
		name = "Slide",
		free = true,
		step = function(dt)
			elapsed += dt
			local grounded = body.humanoid.FloorMaterial ~= Enum.Material.Air
			airTime = if grounded then 0 else airTime + dt
			if elapsed >= settings.Seconds or airTime > settings.MaxAirTime then
				return false
			end
			if elapsed >= settings.LoopAfter and not looping then
				looping = true
				anims:play("SlideLoop", 0.12)
			end

			local move = body.humanoid.MoveDirection * FLAT
			if move.Magnitude > 0.1 then
				local steered = direction:Lerp(move.Unit, math.clamp(settings.TurnRate * dt, 0, 1))
				if steered.Magnitude > 0.01 then
					direction = steered.Unit
				end
			end
			face(body, direction)

			local left = (1 - elapsed / settings.Seconds) ^ settings.Curve
			local speed = settings.EndSpeed + (settings.StartSpeed - settings.EndSpeed) * left
			local velocity = direction * speed
			local upForce = 0
			local ground = if grounded then body.cast(body.root.Position, DOWN) else nil
			if ground then
				local slope = direction - ground.Normal * direction:Dot(ground.Normal)
				if slope.Magnitude > 0.01 then
					slope = slope.Unit
					local effect = 1 - slope.Y * settings.SlopeEffect
					velocity = slope * speed * math.clamp(effect, settings.SlopeMin, settings.SlopeMax)
					if math.abs(slope.Y) > 0.02 then
						upForce = settings.Force
					end
				end
			end
			mover.MaxAxesForce = Vector3.new(settings.Force, upForce, settings.Force)
			mover.VectorVelocity = velocity
			return true
		end,
		stop = function()
			mover:Destroy()
			anims:stop("SlideStart", 0.12)
			anims:stop("SlideLoop", 0.12)
			-- Runs on at once instead of speeding up from the slide's last speed.
			local move = body.humanoid.MoveDirection * FLAT
			if move.Magnitude > 0.1 then
				local onwards = move.Unit * body.humanoid.WalkSpeed
				body.root.AssemblyLinearVelocity =
					Vector3.new(onwards.X, body.root.AssemblyLinearVelocity.Y, onwards.Z)
			end
		end,
		jump = {
			name = "SlideJump",
			start = function()
				return slideJump(body, direction)
			end,
		},
	}
end

-- Up to `top`, the height of the ledge, and onto it. `kind` is "Low", "Medium" or
-- "High". Past the far side of a thin ledge they just go on and fall.
function Moves.vault(body: Body, kind: string, top: number): Move
	local settings = (Config.Vault :: any)[kind] :: Config.Vault
	local root = body.root
	local look = (root.CFrame.LookVector * FLAT).Unit
	local goal = top + STAND_HEIGHT + CLEARANCE -- for the middle of the body
	local rise = goal - root.Position.Y
	local clip = settings.Clips[math.random(1, #settings.Clips)]
	body.anims:playFor(clip, 0.1, settings.ClipSeconds)
	face(body, look)

	local mover = newMover(body, Vector3.zero)
	mover.MaxForce = Config.Vault.Force
	local index = 0
	local phaseEndsAt = 0
	local upAt = math.huge -- when it was up there
	local elapsed = 0
	local function nextPhase()
		index += 1
		local phase = settings.Phases[index]
		if phase then
			phaseEndsAt += phase.Seconds
			mover.VectorVelocity = look * phase.Forward + Vector3.new(0, rise * phase.Rise / phase.Seconds, 0)
		else
			upAt = phaseEndsAt
			phaseEndsAt = math.huge
			mover:Destroy()
			-- No more way up, or they'd fly on above the ledge.
			root.AssemblyLinearVelocity *= FLAT
		end
	end
	nextPhase()
	mover.Parent = body.root

	return {
		name = "Vault",
		free = true,
		step = function(dt)
			elapsed += dt
			while elapsed >= phaseEndsAt do
				nextPhase()
			end
			if upAt == math.huge then
				-- Not past it in this frame, however long the frame is.
				local velocity, most = mover.VectorVelocity, (goal - root.Position.Y) / math.max(dt, 0.001)
				mover.VectorVelocity = Vector3.new(velocity.X, math.min(velocity.Y, most), velocity.Z)
			end
			if elapsed >= settings.ClipSeconds then
				body.anims:release(clip)
			end
			local missed = elapsed > upAt + MISSED_LEDGE and body.humanoid.FloorMaterial == Enum.Material.Air
			return elapsed < settings.BusySeconds and not missed
		end,
		stop = function()
			mover:Destroy()
			body.anims:release(clip)
		end,
	}
end

local function wallRunJump(body: Body, side: string, normal: Vector3, along: Vector3): Move
	local settings = Config.WallRunJump
	body.anims:play("WallJump" .. side, 0.15)
	local up = MoveRules.riseSpeed(settings.Height, settings.LaunchSeconds)
	local velocity = (normal * FLAT).Unit * settings.Away + along * settings.Forward + Vector3.new(0, up, 0)
	return launch(body, "WallRunJump", velocity, settings.LaunchSeconds, settings.BusySeconds)
end

-- `find` looks for the wall again, `goOn` says whether they still want to, and
-- `onWall` hears about every bit of wall they pass.
function Moves.wallRun(
	body: Body,
	side: string,
	first: RaycastResult,
	along: Vector3,
	find: () -> RaycastResult?,
	goOn: () -> boolean,
	onWall: (RaycastResult) -> ()
): Move
	local settings = Config.WallRun
	local root = body.root
	local normal = first.Normal
	local height = root.Position.Y
	local tilt = if side == "Right" then -settings.Tilt else settings.Tilt
	local elapsed = 0
	body.anims:play("WallRun" .. side, 0.15)
	face(body, along, tilt)

	root.AssemblyLinearVelocity = along * settings.Speed
	local mover = newMover(body, along * settings.Speed)
	mover.ForceLimitsEnabled = false
	mover.Parent = root
	body.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)

	return {
		name = "WallRun",
		free = true,
		step = function(dt)
			elapsed += dt
			local hit = find()
			if not hit or elapsed >= settings.Seconds or not goOn() then
				return false
			elseif
				elapsed > settings.GroundGrace
				and body.cast(root.Position, Vector3.new(0, -settings.GroundCheck, 0))
			then
				return false
			end
			onWall(hit)
			normal = hit.Normal
			along = Moves.along(body, normal) or along
			local flat = (normal * FLAT).Unit
			local gap = flat:Dot(hit.Position + normal * settings.Distance - root.Position)
			local pull = math.clamp(gap * settings.PullStrength, -settings.MaxPull, settings.MaxPull)
			local lift =
				math.clamp((height - root.Position.Y) * settings.LiftStrength, -settings.MaxLift, settings.MaxLift)
			mover.VectorVelocity = along * settings.Speed + flat * pull + Vector3.new(0, lift, 0)
			face(body, along, tilt)
			return true
		end,
		stop = function()
			mover:Destroy()
			body.anims:stop("WallRun" .. side, 0.15)
		end,
		jump = {
			name = "WallRunJump",
			start = function()
				return wallRunJump(body, side, normal, along)
			end,
		},
	}
end

-- First onto the wall, then off it. `look` (flat) is ahead.
function Moves.wallJump(body: Body, side: string, look: Vector3): Move
	local settings = Config.WallJump
	local press, push = settings.Press, settings.Push
	local toWall = look:Cross(Vector3.yAxis) * (if side == "Right" then 1 else -1)
	body.anims:play("WallJump" .. side, 0.15)

	local mover = newMover(body, toWall * press.Side + Vector3.new(0, press.Up, 0))
	mover.MaxForce = press.Force
	mover.Parent = body.root
	local elapsed = 0
	local off: Vector3? = nil

	return {
		name = "WallJump",
		free = false,
		step = function(dt)
			elapsed += dt
			local pushed = elapsed - press.Seconds
			if pushed >= push.Seconds then
				mover:Destroy()
				if body.humanoid.FloorMaterial ~= Enum.Material.Air then
					return false -- landed already
				end
			elseif pushed >= 0 then
				if not off then
					local facing = body.cast(body.root.Position, look * push.FacingWallReach)
					local up = if facing then push.FacingWallUp else push.Up
					off = toWall * -push.Side + look * push.Forward + Vector3.new(0, up, 0)
					mover.MaxForce = push.Force
				end
				mover.VectorVelocity = (off :: Vector3) * (1 + (push.EndShare - 1) * pushed / push.Seconds)
			end
			return elapsed < settings.BusySeconds
		end,
		stop = function()
			mover:Destroy()
		end,
	}
end

return Moves
