--!strict
-- Drives your own character when it uses a custom rig (attribute "Rig"):
-- camera, turning to face the camera, and blended movement animations.
-- Animations played here replicate to everyone through the Animator.
--
-- How the feet stay planted: every movement clip runs on one shared step
-- cycle. Clips are weighted so the blended step points where the body is
-- really moving, and the cycle runs at (real speed / blended step length).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationConfig = require(Shared:WaitForChild("AnimationConfig"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))

type Gait = {
	clip: AnimationConfig.Clip,
	track: AnimationTrack,
	target: number, -- weight last asked for
	speed: number, -- speed last asked for
}

local RigController = {}

local WEIGHT_STEP = 0.03 -- ignore smaller weight changes (they replicate)
local SPEED_STEP = 0.03 -- same for playback speed (fraction)
local PHASE_SLACK = 0.03 -- allowed step mismatch between clips (fraction of a cycle)
-- "Off" for a clip. Never use 0: a track at weight 0 ends, and AdjustWeight
-- can't bring an ended track back, which leaves the body in its rest pose.
local MIN_WEIGHT = 0.001
local HIDDEN = 0.02 -- below this weight a clip can jump in time unseen

-- Turns the body to the camera's direction. Returns the per-frame update.
local function makeFacing(root: BasePart, responsiveness: number): (boolean) -> ()
	local attachment = Instance.new("Attachment")
	attachment.Name = "FacingAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "FaceCamera"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = math.huge
	align.Responsiveness = responsiveness
	align.CFrame = root.CFrame.Rotation
	align.Parent = root

	return function(enabled: boolean)
		align.Enabled = enabled
		local camera = workspace.CurrentCamera
		local look = if camera then camera.CFrame.LookVector * Vector3.new(1, 0, 1) else Vector3.zero
		if look.Magnitude > 0.01 then
			align.CFrame = CFrame.lookAlong(Vector3.zero, look.Unit)
		end
	end
end

-- Where the player is steering, relative to the camera: side (right = +) and
-- forward, length 0-1. Uses input only, so turning doesn't change it.
local function steering(humanoid: Humanoid): (number, number)
	local camera = workspace.CurrentCamera
	local look = if camera then camera.CFrame.LookVector * Vector3.new(1, 0, 1) else Vector3.zero
	if look.Magnitude < 0.01 then
		return 0, 0
	end
	look = look.Unit
	local move = humanoid.MoveDirection
	return move:Dot(look:Cross(Vector3.yAxis)), move:Dot(look)
end

-- Slows sideways movement. The server still decides the full speed (through
-- the attributes below, see server/Combat/Movement); this only lowers it.
local function updateStrafeSpeed(char: Model, humanoid: Humanoid, strafeMultiplier: number)
	local base = char:GetAttribute("BaseWalkSpeed") :: number?
	if not base then
		return
	end
	local full = base
		* ((char:GetAttribute("Buff_Speed") :: number?) or 1)
		* ((char:GetAttribute("SprintMultiplier") :: number?) or 1)
	if char:GetAttribute("Stunned") == true then
		full = 0
	end

	local side, forward = steering(humanoid)
	local length = math.sqrt(side * side + forward * forward)
	local sideways = if length > 0.01 then math.abs(side) / length else 0
	-- Squared, so small steering errors while turning barely matter.
	local speed = full * (1 - (1 - strafeMultiplier) * sideways * sideways)
	if math.abs(humanoid.WalkSpeed - speed) > 0.05 then
		humanoid.WalkSpeed = speed
	end
end

local function makeLocomotion(char: Model, humanoid: Humanoid, root: BasePart, set: AnimationConfig.AnimationSet)
	local animator = humanoid:WaitForChild("Animator") :: Animator
	local scale = char:GetScale() / set.MeasuredScale

	local gaits: { [string]: Gait } = {}
	for name, clip in set.Clips :: any do
		local animation = Instance.new("Animation")
		animation.Name = name
		animation.AnimationId = clip.Id
		local track = animator:LoadAnimation(animation)
		track.Priority = clip.Priority
		track.Looped = clip.Looped
		local weight = if name == "Idle" then 1 else MIN_WEIGHT
		track:Play(0, weight, if name == "Idle" then clip.Speed else 0)
		gaits[name] = { clip = clip, track = track, target = weight, speed = track.Speed }
	end

	local cycle = 0 -- shared step cycle, 0-1; 0 = right foot planted

	-- Studs the body travels in one full step cycle of this clip.
	local function stride(gait: Gait): number
		return (gait.clip.GroundSpeed or 0) * scale * gait.track.Length
	end

	local function setWeight(gait: Gait, weight: number)
		weight = math.max(weight, MIN_WEIGHT)
		local settled = weight == MIN_WEIGHT or weight == 1
		if math.abs(weight - gait.target) > WEIGHT_STEP or (settled and weight ~= gait.target) then
			gait.target = weight
			gait.track:AdjustWeight(weight, set.FadeTime)
		end
	end

	local function setSpeed(gait: Gait, speed: number)
		local settled = speed == 0 and gait.speed ~= 0
		if settled or math.abs(speed - gait.speed) > math.abs(speed) * SPEED_STEP then
			gait.speed = speed
			gait.track:AdjustSpeed(speed)
		end
	end

	-- Never exactly 0: a reversed clip starting at 0 ends instead of looping.
	local function seek(gait: Gait, phase: number)
		gait.track.TimePosition = math.max(phase * gait.track.Length, 0.001)
	end

	-- Where this clip should be right now to step in time with the others.
	local function phaseNow(gait: Gait): number
		return ((gait.clip.Phase or 0) + math.sign(gait.clip.Speed) * cycle) % 1
	end

	-- Every clip must keep playing. If anything ended one, start it again.
	local function keepPlaying(gait: Gait)
		if not gait.track.IsPlaying then
			gait.speed = 0
			gait.track:Play(set.FadeTime, gait.target, 0)
			seek(gait, phaseNow(gait))
		end
	end

	-- Plays a movement clip at `cadence` cycles/second, in step with the rest.
	local function follow(gait: Gait, cadence: number)
		local length = gait.track.Length
		local direction = math.sign(gait.clip.Speed)
		local wanted = phaseNow(gait)
		local off = (wanted - gait.track.TimePosition / length + 0.5) % 1 - 0.5

		local speed = cadence * length * gait.clip.Speed
		if math.abs(off) > PHASE_SLACK then
			if gait.track.WeightCurrent < HIDDEN then
				seek(gait, wanted)
			else
				-- Visible: catch up gently instead of jumping.
				speed *= 1 + math.clamp(off * direction * 2, -0.25, 0.25)
			end
		end
		setSpeed(gait, speed)
	end

	local ready = false
	return function(dt: number)
		if not ready then
			for _, gait in gaits do
				if gait.track.Length == 0 then
					return -- still loading
				end
			end
			ready = true
			for _, gait in gaits do
				seek(gait, gait.clip.Phase or 0)
			end
		end

		local weights: { [string]: number } = {}
		local cadence = 0

		local forced = char:GetAttribute("ForceAnim")
		if typeof(forced) == "string" and gaits[forced] then
			weights[forced] = 1
			cadence = 1 / gaits[forced].track.Length
		else
			local velocity = root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
			local forward, side = -velocity.Z, velocity.X
			local speed = math.sqrt(forward * forward + side * side)
			if char:GetAttribute("Stunned") == true then
				speed = 0 -- knockback isn't walking
			end

			local moving = math.clamp(speed / set.FullMoveSpeed, 0, 1)
			if speed < 0.1 then
				moving = 0
			end
			weights.Idle = 1 - moving

			if moving > 0 then
				-- Sprint and Frenzy both use Run.
				local sprinting = char:GetAttribute("SprintMultiplier") ~= nil
					or ((char:GetAttribute("Buff_Speed") :: number?) or 1) > 1
				local main = if forward < 0 then "Back" elseif sprinting then "Run" else "Walk"
				local strafe = if side < 0 then "StrafeLeft" else "StrafeRight"
				local mainStride, strafeStride = stride(gaits[main]), stride(gaits[strafe])

				-- Longer steps need less weight to cover the same ground.
				local mainWeight = math.abs(forward) / mainStride * (gaits[main].clip.DiagonalBias or 1)
				local strafeWeight = math.abs(side) / strafeStride * (gaits[strafe].clip.DiagonalBias or 1)
				local total = mainWeight + strafeWeight
				mainWeight /= total
				strafeWeight /= total

				local step = Vector2.new(mainWeight * mainStride, strafeWeight * strafeStride).Magnitude
				cadence = math.min(speed / step, set.MaxStepsPerSecond)
				if humanoid.FloorMaterial == Enum.Material.Air then
					cadence *= set.AirSpeed
				end
				weights[main] = mainWeight * moving
				weights[strafe] = strafeWeight * moving
			end
		end

		cycle = (cycle + cadence * dt) % 1
		for name, gait in gaits do
			setWeight(gait, weights[name] or 0)
			keepPlaying(gait)
			if name == "Idle" then
				setSpeed(gait, gait.clip.Speed)
			else
				follow(gait, cadence)
			end
		end
	end
end

local function start(char: Model)
	local rigName = char:GetAttribute("Rig")
	if rigName == nil then
		return
	end
	local humanoid = char:WaitForChild("Humanoid", 10)
	local root = char:WaitForChild("HumanoidRootPart", 10)
	if not (humanoid and humanoid:IsA("Humanoid") and root and root:IsA("BasePart")) then
		warn("[RigController] character is missing a Humanoid or HumanoidRootPart")
		return
	end

	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraSubject = humanoid
		camera.CameraType = Enum.CameraType.Custom
	end

	local def = Registry.get(Players.LocalPlayer:GetAttribute("Character"))
	local set = def.Rig and AnimationConfig[def.Rig.Animations]
	if not set then
		warn(`[RigController] no animations configured for rig "{rigName}"`)
		return
	end

	local updateFacing = makeFacing(root, set.TurnResponsiveness)
	local updateLocomotion = makeLocomotion(char, humanoid, root, set)

	local connection: RBXScriptConnection
	connection = RunService.PreAnimation:Connect(function(dt)
		if not char:IsDescendantOf(workspace) then
			connection:Disconnect()
			return
		end
		local alive = humanoid.Health > 0
		updateFacing(alive and not humanoid.Sit and not humanoid.PlatformStand)
		if alive then
			updateStrafeSpeed(char, humanoid, set.StrafeMultiplier)
			updateLocomotion(dt)
		end
	end)
end

function RigController.init()
	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(start)
	if player.Character then
		task.spawn(start, player.Character)
	end
end

return RigController
