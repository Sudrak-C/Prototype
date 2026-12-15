--!strict
-- Grab attack: catch one target, carry it in both hands, strike, let go.
-- The attack itself is a GrabDef in the character's config.
--
-- The server owns the whole thing: who is caught, the timing, the damage and
-- letting go. The victim is stunned (through Damage.apply), owned by the
-- server and anchored while held. Clients only draw it between the attacker's
-- hands (client/GrabView), because only they can see where the hands are.
--
-- The victim is let go at Release, after MaxHoldTime, or as soon as the
-- attacker dies, is stunned, is interrupted or leaves, or the victim dies,
-- leaves or becomes immune.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Grab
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

type Held = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	player: Player?,
	wasAnchored: boolean,
	from: CFrame, -- where it was caught
	at: number, -- seconds into the attack
	stunEnds: any,
	struck: boolean,
	marker: ObjectValue,
	noCollide: Folder,
}

type Session = {
	spec: Types.GrabDef,
	offset: Vector3, -- hold point, relative to the attacker's root
	held: Held?,
}

local Grab = {}

local FLAT = Vector3.new(1, 0, 1)

local sessions: { [Model]: Session } = {}

-- Upright at the hold point, facing the attacker.
local function holdCFrame(root: BasePart, offset: Vector3): CFrame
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

local function makeMarker(attacker: Model, victim: Model, hold: Types.HoldDef): ObjectValue
	local marker = Instance.new("ObjectValue")
	marker.Name = "HeldBy"
	marker.Value = attacker
	marker:SetAttribute("LeftBone", hold.LeftBone)
	marker:SetAttribute("RightBone", hold.RightBone)
	marker:SetAttribute("Offset", hold.Offset)
	marker:SetAttribute("MaxHandGap", hold.MaxHandGap)
	marker:SetAttribute("NudgeToChest", hold.NudgeToChest)
	marker:SetAttribute("PullInTime", hold.PullInTime)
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

local function letGo(attacker: Model, attackerRoot: BasePart, session: Session, landed: boolean)
	local held = session.held
	if not held then
		return
	end
	session.held = nil

	held.marker:Destroy()
	held.model:SetAttribute("Held", nil)
	Debris:AddItem(held.noCollide, Config.CollisionGrace)

	if held.root:IsDescendantOf(workspace) then
		-- Never leave it inside a wall.
		local target = held.root.CFrame
		local path = target.Position - attackerRoot.Position
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { attacker, held.model }
		params.RespectCanCollide = true
		local wall = workspace:Raycast(attackerRoot.Position, path, params)
		if wall then
			local back = math.min(Config.WallGap, wall.Distance)
			target = target.Rotation + (wall.Position - path.Unit * back)
		end
		held.root.CFrame = target
		held.root.Anchored = held.wasAnchored
		held.root.AssemblyLinearVelocity = Vector3.zero
		held.root.AssemblyAngularVelocity = Vector3.zero
		setOwner(held.root, held.player)
	end

	-- End our own stun, but not a longer one from something else.
	if held.model:GetAttribute("StunEndsAt") == held.stunEnds then
		Status.clearStun(held.model)
	end
	if landed and held.humanoid.Health > 0 then
		Damage.apply({
			attacker = attacker,
			target = held.humanoid,
			amount = 0,
			stun = session.spec.ReleaseStun,
			knockback = session.spec.Knockback,
			parryable = false, -- it already connected
			source = "Grab",
		})
	end
end

-- Tries to catch the closest allowed target in front.
local function tryGrab(attacker: Model, root: BasePart, session: Session, at: number, holdTime: number): boolean
	local spec = session.spec
	local target = Hitbox.closestInFront(attacker, root, spec.Hitbox.Size, spec.Hitbox.Offset, spec.Range, {
		quiet = true,
		accept = function(model)
			return spec.TargetRoles[model:GetAttribute("Role") :: any] == true
				and model:GetAttribute("Held") ~= true
				and not Overload.isImmune(model)
		end,
	})
	local model = target and target.Parent
	local victimRoot = model and model:FindFirstChild("HumanoidRootPart")
	if not (target and model and model:IsA("Model") and victimRoot and victimRoot:IsA("BasePart")) then
		return false
	end

	local parried = spec.Parryable and Parry.isParrying(model)
	Damage.apply({
		attacker = attacker,
		target = target,
		amount = 0,
		stun = holdTime,
		parryable = spec.Parryable,
		source = "Grab",
	})
	if parried or not Status.isStunned(model) then
		return true -- used up, but nobody is held
	end

	target.Sit = false
	local wasAnchored = victimRoot.Anchored
	if victimRoot:CanSetNetworkOwnership() then
		victimRoot:SetNetworkOwner(nil)
	end
	victimRoot.Anchored = true
	model:SetAttribute("Held", true)

	session.held = {
		model = model,
		humanoid = target,
		root = victimRoot,
		player = Players:GetPlayerFromCharacter(model),
		wasAnchored = wasAnchored,
		from = victimRoot.CFrame,
		at = at,
		stunEnds = model:GetAttribute("StunEndsAt"),
		struck = false,
		marker = makeMarker(attacker, model, spec.Hold),
		noCollide = makeNoCollide(attacker, model),
	}
	return true
end

function Grab.start(attacker: Model, spec: Types.GrabDef)
	local foundHumanoid = attacker:FindFirstChildOfClass("Humanoid")
	local foundRoot = attacker:FindFirstChild("HumanoidRootPart")
	if not (foundHumanoid and foundRoot and foundRoot:IsA("BasePart")) or sessions[attacker] then
		return
	end
	local humanoid: Humanoid, root: BasePart = foundHumanoid, foundRoot

	local length = AnimationTiming.length(spec)
	local grabStart = AnimationTiming.at(spec, spec.Markers.GrabStart, spec.GrabStart)
	local hitTime = AnimationTiming.at(spec, spec.Markers.HitTime, spec.HitTime)
	local release = math.max(hitTime, AnimationTiming.at(spec, spec.Markers.Release, spec.Release))

	local session: Session = { spec = spec, offset = spec.Hold.ServerOffset, held = nil }
	sessions[attacker] = session
	Status.setBusy(attacker, true)
	if spec.LockMovement then
		Movement.lock(attacker, length)
	end
	local track = Animations.play(humanoid, spec.Animation, spec.PlaybackSpeed)

	local startedAt = os.clock()
	local shown = false
	local used = false -- caught something, or was parried
	local connection: RBXScriptConnection

	local function finish(interrupted: boolean)
		if sessions[attacker] ~= session then
			return
		end
		sessions[attacker] = nil
		connection:Disconnect()
		Status.setBusy(attacker, false)
		letGo(attacker, root, session, false)
		if interrupted and Animations.current(humanoid) == track then
			Animations.stop(humanoid)
		end
	end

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
		local held = session.held

		if held then
			local lost = not held.root:IsDescendantOf(workspace)
				or held.humanoid.Health <= 0
				or Overload.isImmune(held.model)
			if lost or t - held.at >= spec.MaxHoldTime then
				letGo(attacker, root, session, false)
				return
			end
			local pulled = math.clamp((t - held.at) / math.max(spec.Hold.PullInTime, 0.001), 0, 1)
			held.root.CFrame = held.from:Lerp(holdCFrame(root, session.offset), pulled)

			if t >= hitTime and not held.struck then
				held.struck = true
				Damage.apply({
					attacker = attacker,
					target = held.humanoid,
					amount = spec.Damage,
					parryable = false, -- already caught
					source = "Grab",
				})
			end
			if t >= release then
				letGo(attacker, root, session, true)
			end
		elseif not used and t >= grabStart and t <= grabStart + spec.GrabWindow then
			if not shown then
				shown = true
				HitboxDebug.show(root.CFrame * CFrame.new(0, 0, -spec.Hitbox.Offset), spec.Hitbox.Size)
			end
			used = tryGrab(attacker, root, session, t, math.clamp(release - t, 0, spec.MaxHoldTime) + 0.1)
		elseif t >= length then
			finish(false)
		end
	end)

	-- Last resort, in case an error above ever stops the normal release.
	local latestEnd = math.max(length, grabStart + spec.GrabWindow + spec.MaxHoldTime)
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
