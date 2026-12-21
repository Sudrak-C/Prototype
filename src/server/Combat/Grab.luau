--!strict
-- Grab attack. The attack itself is a GrabDef in the character's config.
--   Start      the hitbox decides who is caught; the victim is only slowed
--   GrabStart  it is pulled into both hands and carried
--   Release    it takes the damage and knockback and is let go
-- The attacker can act again HeadbuttRecovery after Release. Until the clip
-- ends it is still watched, so a stun stops it and a new action replaces it.
--
-- The server owns the whole thing. While carried, the victim is stunned
-- (through Damage.apply), owned by the server and anchored. Clients only draw it between the attacker's
-- hands (client/GrabView), because only they can see where the hands are.
--
-- The victim is freed at Release, after MaxHoldTime, or as soon as the
-- attacker dies, is stunned, is interrupted or leaves, or the victim dies,
-- leaves or becomes immune.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Config = CombatConfig.Grab
local Targets = require(ReplicatedStorage.Shared.Targets)
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Animations = require(script.Parent.Animations)
local AnimationTiming = require(script.Parent.AnimationTiming)
local Damage = require(script.Parent.Damage)
local Hitbox = require(script.Parent.Hitbox)
local HitboxDebug = require(script.Parent.HitboxDebug)
local Movement = require(script.Parent.Movement)
local Overload = require(script.Parent.Overload)
local Parry = require(script.Parent.Parry)
local Status = require(script.Parent.Status)

-- Only while carried.
type Hold = {
	wasAnchored: boolean,
	from: CFrame, -- where it was pulled from
	at: number, -- seconds into the attack
	stunEnds: any,
	marker: ObjectValue,
	noCollide: Folder,
}

type Victim = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	hold: Hold?, -- nil = caught, but not in the hands yet
}

type Session = {
	spec: Types.GrabDef,
	offset: Vector3, -- hold point, relative to the attacker's root
	pullInTime: number, -- real seconds, like the next one
	maxHoldTime: number,
	recovered: boolean, -- the attacker may act again; the clip is only finishing
	finish: (interrupted: boolean) -> (),
	victim: Victim?,
}

local Grab = {}

local FLAT = Vector3.new(1, 0, 1)

local sessions: { [Model]: Session } = {}

-- Upright at the hold point, facing the attacker.
local function holdCFrame(root: BasePart, session: Session): CFrame
	local offset = session.offset
	offset = Vector3.new(offset.X, offset.Y, math.min(offset.Z, -session.spec.Hold.MinForward))
	local look = root.CFrame.LookVector * FLAT
	local facing = if look.Magnitude > 0.01 then -look.Unit else Vector3.zAxis
	return CFrame.lookAlong(root.CFrame * offset, facing)
end

-- Stops the two bodies pushing each other while one is carried.
local function makeNoCollide(attacker: Model, victim: Model): Folder
	local folder = Instance.new("Folder")
	folder.Name = "GrabNoCollide"
	for _, a in attacker:GetChildren() do
		if a:IsA("BasePart") and a.CanCollide then
			for _, b in victim:GetChildren() do
				if b:IsA("BasePart") then
					local pair = Instance.new("NoCollisionConstraint")
					pair.Part0 = a
					pair.Part1 = b
					pair.Parent = folder
				end
			end
		end
	end
	folder.Parent = victim
	return folder
end

local function makeMarker(attacker: Model, victim: Model, session: Session): ObjectValue
	local hold = session.spec.Hold
	local marker = Instance.new("ObjectValue")
	marker.Name = "HeldBy"
	marker.Value = attacker
	marker:SetAttribute("LeftBone", hold.LeftBone)
	marker:SetAttribute("RightBone", hold.RightBone)
	marker:SetAttribute("Offset", hold.Offset)
	marker:SetAttribute("MaxHandGap", hold.MaxHandGap)
	marker:SetAttribute("NudgeToChest", hold.NudgeToChest)
	marker:SetAttribute("MinForward", hold.MinForward)
	marker:SetAttribute("PullInTime", session.pullInTime)
	CollectionService:AddTag(marker, "Held")
	marker.Parent = victim
	return marker
end

local function setOwner(root: BasePart, player: Player?)
	if not root:IsDescendantOf(workspace) or not root:CanSetNetworkOwnership() then
		return
	end
	if player and player.Parent == Players then
		root:SetNetworkOwner(player)
	else
		root:SetNetworkOwnershipAuto()
	end
end

-- Puts a carried victim back into the world.
local function drop(attacker: Model, attackerRoot: BasePart, victim: Victim, hold: Hold)
	hold.marker:Destroy()
	Debris:AddItem(hold.noCollide, Config.CollisionGrace)

	local root = victim.root
	if root:IsDescendantOf(workspace) then
		-- Never leave it inside a wall.
		local target = root.CFrame
		local path = target.Position - attackerRoot.Position
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { attacker, victim.model }
		params.RespectCanCollide = true
		local wall = workspace:Raycast(attackerRoot.Position, path, params)
		if wall then
			local back = math.min(Config.WallGap, wall.Distance)
			target = target.Rotation + (wall.Position - path.Unit * back)
		end
		root.CFrame = target
		root.Anchored = hold.wasAnchored
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		setOwner(root, Players:GetPlayerFromCharacter(victim.model))
	end

	-- End our own stun, but not a longer one from something else.
	if victim.model:GetAttribute("StunEndsAt") == hold.stunEnds then
		Status.clearStun(victim.model)
	end
end

-- Frees the victim, whether it was only caught or already carried. With
-- `landed` it then takes the headbutt.
local function free(attacker: Model, attackerRoot: BasePart, session: Session, landed: boolean)
	local victim = session.victim
	if not victim then
		return
	end
	session.victim = nil

	Movement.slow(victim.model, nil)
	victim.model:SetAttribute("Held", nil)
	if victim.hold then
		drop(attacker, attackerRoot, victim, victim.hold)
	end
	if landed then
		local spec = session.spec
		Damage.apply({
			attacker = attacker,
			target = victim.humanoid,
			amount = spec.Damage,
			stun = spec.ReleaseStun,
			knockback = spec.Knockback,
			parryable = false, -- it was already caught
			source = "Grab",
			feedback = spec.Feedback,
		})
	end
end

-- Catches the closest allowed target in front, if any, and slows it.
local function catch(attacker: Model, root: BasePart, session: Session, aim: Types.AimState?)
	local spec = session.spec
	local frame = Targets.hitFrame(attacker, root, aim)
	local range = spec.Range + CombatConfig.Melee.DistanceTolerance
	local target = Hitbox.closestInShape(attacker, frame, spec.Hitbox, spec.Cone, range, function(model)
		return spec.TargetRoles[model:GetAttribute("Role") :: any] == true
			and model:GetAttribute("Held") ~= true
			and model:GetAttribute("Invulnerable") ~= true
			and not Overload.isImmune(model)
	end)
	if not target then
		HitboxDebug.log(`[Grab] {attacker.Name} caught nobody; {Targets.describeNearest(attacker, frame)}`)
		return
	end
	local model = target.model
	session.victim = { model = model, humanoid = target.humanoid, root = target.root, hold = nil }
	model:SetAttribute("Held", true)
	Movement.slow(model, spec.CaughtSlowMultiplier)
end

-- Takes the caught victim into the hands. Returns false if it got away.
local function pullIn(attacker: Model, session: Session, victim: Victim, at: number, holdTime: number): boolean
	local spec, model, root = session.spec, victim.model, victim.root
	local parried = spec.Parryable and Parry.isParrying(model)
	Damage.apply({
		attacker = attacker,
		target = victim.humanoid,
		amount = 0,
		stun = holdTime,
		parryable = spec.Parryable,
		source = "Grab",
		feedback = spec.CatchFeedback,
	})
	if parried or not Status.isStunned(model) then
		return false
	end

	victim.humanoid.Sit = false
	local wasAnchored = root.Anchored
	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
	root.Anchored = true
	victim.hold = {
		wasAnchored = wasAnchored,
		from = root.CFrame,
		at = at,
		stunEnds = model:GetAttribute("StunEndsAt"),
		marker = makeMarker(attacker, model, session),
		noCollide = makeNoCollide(attacker, model),
	}
	return true
end

function Grab.start(attacker: Model, spec: Types.GrabDef, aim: Types.AimState?)
	local foundHumanoid = attacker:FindFirstChildOfClass("Humanoid")
	local foundRoot = attacker:FindFirstChild("HumanoidRootPart")
	if not (foundHumanoid and foundRoot and foundRoot:IsA("BasePart")) then
		return
	end
	local previous = sessions[attacker]
	if previous then
		if not previous.recovered then
			return
		end
		previous.finish(false)
	end
	local humanoid: Humanoid, root: BasePart = foundHumanoid, foundRoot

	local length = AnimationTiming.length(spec)
	local grabStart = AnimationTiming.at(spec, spec.Markers.GrabStart, spec.GrabStart)
	local release = math.max(grabStart, AnimationTiming.at(spec, spec.Markers.Release, spec.Release))

	local session: Session = {
		spec = spec,
		offset = spec.Hold.ServerOffset,
		pullInTime = math.max(spec.Hold.PullInTime / spec.PlaybackSpeed, 0.001),
		maxHoldTime = spec.MaxHoldTime / spec.PlaybackSpeed,
		recovered = false,
		finish = function() end, -- set below
		victim = nil,
	}
	sessions[attacker] = session
	Status.setBusy(attacker, true)
	if spec.LockMovement then
		Movement.lock(attacker, length)
	end
	local track = Animations.play(humanoid, spec.Animation, spec.PlaybackSpeed)

	local startedAt = os.clock()
	local connection: RBXScriptConnection

	local function finish(interrupted: boolean)
		if sessions[attacker] ~= session then
			return
		end
		sessions[attacker] = nil
		connection:Disconnect()
		Status.setBusy(attacker, false)
		free(attacker, root, session, false)
		if interrupted and Animations.current(humanoid) == track then
			Animations.stop(humanoid)
		end
	end

	session.finish = finish

	local function wasInterrupted(): boolean
		return not attacker:IsDescendantOf(workspace)
			or humanoid.Health <= 0
			or Status.isStunned(attacker)
			or (track ~= nil and Animations.current(humanoid) ~= track) -- something else played
	end

	connection = RunService.Heartbeat:Connect(function()
		if wasInterrupted() then
			finish(true)
			return
		end
		local t = os.clock() - startedAt
		local victim = session.victim
		if not victim then
			if not session.recovered and t >= release + spec.HeadbuttRecovery then
				session.recovered = true
				Status.setBusy(attacker, false)
			end
			if t >= length and session.recovered then
				finish(false)
			end
			return
		end

		local hold = victim.hold
		local lost = not victim.root:IsDescendantOf(workspace)
			or victim.humanoid.Health <= 0
			or Overload.isImmune(victim.model)
		if lost or (hold and t - hold.at >= session.maxHoldTime) then
			free(attacker, root, session, false)
		elseif hold then
			local pulled = math.clamp((t - hold.at) / session.pullInTime, 0, 1)
			victim.root.CFrame = hold.from:Lerp(holdCFrame(root, session), pulled)
			if t >= release then
				free(attacker, root, session, true)
			end
		elseif t >= grabStart then
			local holdTime = math.clamp(release - t, 0, session.maxHoldTime) + 0.1
			if not pullIn(attacker, session, victim, t, holdTime) then
				free(attacker, root, session, false)
			end
		end
	end)

	catch(attacker, root, session, aim)

	-- Last resort, in case an error above ever stops the normal release.
	local latestEnd = math.max(length, grabStart + session.maxHoldTime)
	task.delay(latestEnd + 1, finish, false)
end

function Grab.init()
	-- The attacker's client reports where its hands really are.
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GrabHold") :: RemoteEvent
	remote.OnServerEvent:Connect(function(player, offset: any)
		local session = player.Character and sessions[player.Character]
		if not session or typeof(offset) ~= "Vector3" then
			return
		end
		local hold = session.spec.Hold
		if (offset - hold.ServerOffset).Magnitude <= hold.ReportTolerance then -- also refuses NaN
			session.offset = offset
		end
	end)
end

return Grab
