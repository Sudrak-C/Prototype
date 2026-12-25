--!strict
-- The Survivor's guns, decided here: which ones they have, which is in the hands, the
-- ammo, how fast it fires, reloading, and what a shot really hits. Their client only
-- shows a shot at once and says what it thinks it hit (client/Gun). Damage goes through
-- Damage.apply; guns never stun, push or slow, so they fill no Overload either.
-- SurvivorKit gives the guns of the loadout with every body, so the ammo is full again.
--   GunRequest (client -> server)
--      ("Equip", slot?)             nil = put it away
--      ("Fire", shotId, origin, direction, spread, hits)
--                                   hits = { { Model, pellet, head } }, checked here
--      ("Reload") | ("StopReload") | ("Aim", on)
--   GunAim (client -> server, unreliable)   (pitch, yaw) in degrees, for the others to see
--   GunShot (server -> the others, unreliable)   (character, gunId, origin, ends, onBody)
--   player attributes      Gun1, Gun2 (gun ids), GunMag1, GunSpare1, GunMag2, GunSpare2,
--                          HeldWeapon (slot), GunShotId (the last shot dealt with)
--   character attributes   GunPitch, GunYaw, GunAiming, GunReloadAt (server time it began)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.GunConfig)
local GunMath = require(ReplicatedStorage.Shared.GunMath)
local GunModel = require(ReplicatedStorage.Shared.GunModel)
local GunRay = require(ReplicatedStorage.Shared.GunRay)
local MoveRules = require(ReplicatedStorage.Shared.MoveRules)
local Targets = require(ReplicatedStorage.Shared.Targets)
local Damage = require(script.Parent.Parent.Combat.Damage)
local Movement = require(script.Parent.Parent.Combat.Movement)
local PositionHistory = require(script.Parent.Parent.Combat.PositionHistory)

type Weapon = { gun: Config.Gun, mag: number, spare: number }
type Holder = {
	player: Player,
	char: Model,
	root: BasePart,
	weapons: { [number]: Weapon }, -- by slot; empty slots are left out
	held: number?, -- slot
	model: Model?,
	readyAt: number, -- the next shot
	lastShot: number,
	wantsAim: boolean, -- the button is down...
	aiming: boolean, -- ...and it's allowed right now
	reloadAt: number?, -- when the magazine or the next shell is in; nil = not reloading
	calmAt: number, -- last seen in a state that allows firing...
	steadyAt: number, -- ...and reloading
}

local Guns = {}

-- Set by SurvivorKit: a gun was taken in the hands.
Guns.onEquip = nil :: ((player: Player) -> ())?

local LIMITS = Config.Server
local FIRE_STATES = { Walk = true, Crouch = true, Slide = true }
local AIM_STATES = { Walk = true, Crouch = true }
-- A sprint is let go before a reload, so it gets a moment.
local PASSING = { Sprint = true }
local SAMPLES = 8 -- places of a target looked at, at most

local holders: { [Player]: Holder } = {}
local request: RemoteEvent
local shown: UnreliableRemoteEvent

local function publish(holder: Holder, slot: number)
	local weapon = holder.weapons[slot]
	holder.player:SetAttribute("Gun" .. slot, if weapon then weapon.gun.Id else nil)
	holder.player:SetAttribute("GunMag" .. slot, if weapon then weapon.mag else nil)
	holder.player:SetAttribute("GunSpare" .. slot, if weapon then weapon.spare else nil)
end

local function inHands(holder: Holder): Weapon?
	return if holder.held then holder.weapons[holder.held] else nil
end

local function stateOf(holder: Holder): string
	return (holder.char:GetAttribute(MoveRules.ATTRIBUTE) :: string?) or "Blocked"
end

local function isBlocked(holder: Holder): boolean
	return holder.player.Character ~= holder.char or MoveRules.isBlocked(holder.player, holder.char)
end

-- Aims while the button is down and the state allows it.
local function updateAiming(holder: Holder)
	local weapon = inHands(holder)
	local on = holder.wantsAim and weapon ~= nil and AIM_STATES[stateOf(holder)] == true and not isBlocked(holder)
	if on == holder.aiming then
		return
	end
	holder.aiming = on
	holder.char:SetAttribute("GunAiming", if on then true else nil)
	Movement.slow(holder.char, if on and weapon then weapon.gun.AimWalk else nil, "GunAim")
end

local function stopReload(holder: Holder)
	if holder.reloadAt then
		holder.reloadAt = nil
		holder.char:SetAttribute("GunReloadAt", nil)
		Movement.slow(holder.char, nil, "GunReload")
	end
end

local function startReload(holder: Holder)
	local weapon = inHands(holder)
	if not weapon or holder.reloadAt or weapon.mag >= weapon.gun.Mag or weapon.spare <= 0 or isBlocked(holder) then
		return
	end
	local state = stateOf(holder)
	if not (FIRE_STATES[state] or PASSING[state]) then
		return
	end
	local now = workspace:GetServerTimeNow()
	local gun = weapon.gun
	holder.steadyAt = now
	holder.reloadAt = now + (if gun.Reload == "Shell" then Config.ShellStart + (gun.ShellSeconds or 1) else gun.ReloadSeconds)
	holder.char:SetAttribute("GunReloadAt", now)
	Movement.slow(holder.char, if gun.ReloadWalk ~= 1 then gun.ReloadWalk else nil, "GunReload")
end

local function putInHands(holder: Holder, weapon: Weapon): Model?
	local torso = holder.char:FindFirstChild("Torso")
	local model = GunModel.make(weapon.gun)
	local root = model.PrimaryPart
	if not (torso and torso:IsA("BasePart") and root) then
		model:Destroy()
		return nil
	end
	model.Name = "HeldGun"
	-- On the torso, so both hands can go to it; client/Gun/View moves it every frame.
	local joint = Instance.new("Motor6D")
	joint.Name = "GunJoint"
	joint.Part0 = torso
	joint.Part1 = root
	joint.C0 = CFrame.new(weapon.gun.Pose.Hip)
	joint.Parent = root
	model:PivotTo(torso.CFrame * joint.C0)
	model:SetAttribute("Gun", weapon.gun.Id)
	model:SetAttribute("Pieces", #model:GetDescendants()) -- so a client knows it has all of it
	model.Parent = holder.char
	return model
end

-- Takes the gun of `slot` in the hands; nil = puts it away.
local function equip(holder: Holder, slot: number?)
	stopReload(holder)
	holder.wantsAim = false
	updateAiming(holder)
	if holder.model then
		holder.model:Destroy()
		holder.model = nil
	end
	local weapon = if slot then holder.weapons[slot] else nil
	holder.held = if weapon then slot else nil
	holder.player:SetAttribute("HeldWeapon", holder.held)
	Movement.slow(
		holder.char,
		if weapon and weapon.gun.HoldWalk ~= 1 then weapon.gun.HoldWalk else nil,
		"GunHold"
	)
	if weapon then
		holder.readyAt = workspace:GetServerTimeNow() + Config.EquipSeconds
		holder.model = putInHands(holder, weapon)
		if Guns.onEquip then
			Guns.onEquip(holder.player)
		end
	end
end

local function onEquip(holder: Holder, slot: any)
	if slot == nil then
		if holder.held then
			equip(holder, nil)
		end
	elseif typeof(slot) == "number" and holder.weapons[slot] and slot ~= holder.held and not isBlocked(holder) then
		equip(holder, slot)
	end
end

local function isVector(value: any): boolean
	return typeof(value) == "Vector3" and value.X == value.X and value.Y == value.Y and value.Z == value.Z
end

-- Whether they may be firing right now, or could a moment ago.
local function mayFire(holder: Holder, now: number): boolean
	return not isBlocked(holder)
		and (FIRE_STATES[stateOf(holder)] == true or now - holder.calmAt <= LIMITS.StateSeconds)
end

-- Where the target is now and was a moment ago, not every single place.
local function places(target: Targets.Target): { Vector3 }
	local all = PositionHistory.of(target.model, target.root, LIMITS.LagSeconds)
	local list = {}
	local step = math.max(math.ceil(#all / SAMPLES), 1)
	for i = 1, #all, step do
		table.insert(list, all[i])
	end
	return list
end

-- Whether this pellet can really have hit the target, as the server knows it.
local function check(
	target: Targets.Target,
	spots: { Vector3 },
	origin: Vector3,
	direction: Vector3,
	range: number,
	wantsHead: boolean
): GunRay.Hit?
	local found: GunRay.Hit? = nil
	for _, spot in spots do
		local hit = GunRay.body(
			target.model,
			target.root,
			origin,
			direction,
			range,
			spot - target.root.Position,
			LIMITS.LagSlack,
			LIMITS.HeadSlack
		)
		if hit and (hit.head or not wantsHead) then
			return { distance = hit.distance, head = hit.head and wantsHead }
		end
		found = found or (if hit then { distance = hit.distance, head = false } else nil)
	end
	return found
end

local function tellOthers(holder: Holder, gun: Config.Gun, origin: Vector3, ends: { Vector3 }, onBody: { boolean })
	for _, other in Players:GetPlayers() do
		if other ~= holder.player then
			shown:FireClient(other, holder.char, gun.Id, origin, ends, onBody)
		end
	end
end

-- After every check but the hits themselves.
local function shoot(holder: Holder, gun: Config.Gun, id: number, origin: Vector3, direction: Vector3, spread: number, hits: any)
	local cast = GunRay.caster(holder.char)
	local least = GunMath.leastSpread(gun, holder.wantsAim)
	local pellets = GunMath.pellets(gun, direction, math.clamp(spread, least, 45), id)
	local chest = holder.root.Position + Vector3.new(0, 1, 0)
	local covered = cast(chest, origin - chest) -- the muzzle is behind a wall

	local claimed: { [number]: { target: Targets.Target, spots: { Vector3 }, head: boolean } } = {}
	if typeof(hits) == "table" and not covered then
		local byModel: { [Model]: { target: Targets.Target, spots: { Vector3 } } } = {}
		for _, target in GunRay.targets(holder.char) do
			byModel[target.model] = { target = target, spots = {} }
		end
		for i = 1, gun.Pellets do
			local claim = hits[i]
			local known = if typeof(claim) == "table" then byModel[claim[1]] else nil
			local pellet = if known then claim[2] else nil
			if known and typeof(pellet) == "number" and pellets[pellet] and not claimed[pellet] then
				if #known.spots == 0 then
					known.spots = places(known.target)
				end
				claimed[pellet] = { target = known.target, spots = known.spots, head = claim[3] == true }
			end
		end
	end

	local ends, onBody = {}, {}
	local totals: { [Model]: { target: Targets.Target, damage: number, head: boolean, at: Vector3 } } = {}
	for i, way in pellets do
		local claim = claimed[i]
		local hit = if claim then check(claim.target, claim.spots, origin, way, gun.Range, claim.head) else nil
		if claim and hit and not cast(origin, way * math.max(hit.distance - LIMITS.WallSlack, 0)) then
			local at = origin + way * hit.distance
			local model = claim.target.model
			local total = totals[model] or { target = claim.target, damage = 0, head = false, at = at }
			totals[model] = total
			total.damage += GunMath.damageAt(gun, hit.distance) * (if hit.head then gun.Head else 1)
			total.head = total.head or hit.head
			ends[i], onBody[i] = at, true
		else
			local wall = if covered then covered else cast(origin, way * gun.Range)
			ends[i], onBody[i] = if wall then wall.Position else origin + way * gun.Range, false
		end
	end
	tellOthers(holder, gun, origin, ends, onBody)

	-- All pellets that hit someone are one hit.
	for _, total in totals do
		Damage.apply({
			attacker = holder.char,
			target = total.target.humanoid,
			amount = total.damage,
			source = gun.Id,
			parryable = false,
			feedback = { Profile = "Gun", Headshot = total.head, At = total.at },
		})
	end
end

local function onFire(holder: Holder, id: any, origin: any, direction: any, spread: any, hits: any)
	if typeof(id) ~= "number" or id ~= math.floor(id) or not (id > holder.lastShot and id < 2 ^ 31) then
		return
	end
	holder.lastShot = id
	local weapon = inHands(holder)
	local slot = holder.held
	local now = workspace:GetServerTimeNow()
	local allowed = weapon ~= nil
		and weapon.mag > 0
		and now >= holder.readyAt - LIMITS.RateSlack
		and not (holder.reloadAt and weapon.gun.Reload ~= "Shell")
		and mayFire(holder, now)
		and isVector(origin)
		and isVector(direction)
		and math.abs(direction.Magnitude - 1) < 0.01
		and typeof(spread) == "number"
		and spread == spread
		and (origin - holder.root.Position).Magnitude <= LIMITS.MuzzleReach
	if allowed and weapon and slot then
		stopReload(holder) -- between two shells
		weapon.mag -= 1
		local rate = holder.char:GetAttribute("Buff_FireRate") :: number?
		holder.readyAt = math.max(holder.readyAt, now - LIMITS.RateSlack) + GunMath.interval(weapon.gun, rate)
		publish(holder, slot)
	end
	-- Also for a shot that didn't count, so their client gives the bullet back.
	holder.player:SetAttribute("GunShotId", id)
	if allowed and weapon then
		shoot(holder, weapon.gun, id, origin, direction, spread, hits)
	end
end

local function onAimAt(holder: Holder, pitch: any, yaw: any)
	if typeof(pitch) == "number" and typeof(yaw) == "number" and pitch == pitch and yaw == yaw then
		holder.char:SetAttribute("GunPitch", math.round(math.clamp(pitch, -90, 90)))
		holder.char:SetAttribute("GunYaw", math.round(math.clamp(yaw, -180, 180)))
	end
end

-- The magazine is in, or one more shell.
local function finishReload(holder: Holder, weapon: Weapon, slot: number, now: number)
	local gun = weapon.gun
	local amount = math.min(if gun.Reload == "Shell" then 1 else gun.Mag - weapon.mag, weapon.spare)
	weapon.mag += amount
	weapon.spare -= amount
	if gun.Reload == "Shell" and weapon.mag < gun.Mag and weapon.spare > 0 then
		holder.reloadAt = (holder.reloadAt :: number) + (gun.ShellSeconds or 1)
	else
		stopReload(holder)
		if gun.Mode == "Pump" then
			holder.readyAt = math.max(holder.readyAt, now + Config.PumpSeconds)
		end
	end
	publish(holder, slot)
end

local function step()
	local now = workspace:GetServerTimeNow()
	for player, holder in holders do
		local slot, weapon = holder.held, inHands(holder)
		if not (slot and weapon) then
			continue
		elseif not holder.char:IsDescendantOf(workspace) then
			holders[player] = nil
			continue
		end
		local state = stateOf(holder)
		local calm = FIRE_STATES[state] == true and not isBlocked(holder)
		if calm then
			holder.calmAt, holder.steadyAt = now, now
		end
		updateAiming(holder)
		-- Anything but a sprint that's just ending puts an end to a reload.
		if not calm and (not PASSING[state] or now - holder.steadyAt > LIMITS.StateSeconds) then
			stopReload(holder)
		end
		if holder.reloadAt and now >= holder.reloadAt then
			finishReload(holder, weapon, slot, now)
		end
	end
end

-- Puts the gun away, for something else in the hands (Items).
function Guns.putAway(player: Player)
	local holder = holders[player]
	if holder and holder.held then
		equip(holder, nil)
	end
end

-- A full gun in this slot instead of what was there. False without a Survivor's body.
function Guns.set(player: Player, slot: number, gun: Config.Gun): boolean
	local holder = holders[player]
	if not holder or slot < 1 or slot > Config.Slots then
		return false
	end
	local wasHeld = holder.held == slot
	holder.weapons[slot] = { gun = gun, mag = gun.Mag, spare = gun.Spare }
	publish(holder, slot)
	if wasHeld then
		equip(holder, slot)
	end
	return true
end

-- Every gun full again. False without a Survivor's body.
function Guns.refill(player: Player): boolean
	local holder = holders[player]
	if not holder then
		return false
	end
	stopReload(holder)
	for slot, weapon in holder.weapons do
		weapon.mag, weapon.spare = weapon.gun.Mag, weapon.gun.Spare
		publish(holder, slot)
	end
	return true
end

function Guns.clear(player: Player)
	local holder = holders[player]
	if holder then
		equip(holder, nil)
		holders[player] = nil
	end
	for slot = 1, Config.Slots do
		for _, name in { "Gun", "GunMag", "GunSpare" } do
			player:SetAttribute(name .. slot, nil)
		end
	end
end

-- Full guns for this body, by slot.
function Guns.give(player: Player, char: Model, ids: { [number]: string })
	Guns.clear(player)
	local root = char:FindFirstChild("HumanoidRootPart")
	if not (MoveRules.isSurvivorBody(char) and root and root:IsA("BasePart")) then
		return
	end
	holders[player] = {
		player = player,
		char = char,
		root = root,
		weapons = {},
		held = nil,
		model = nil,
		readyAt = 0,
		lastShot = (player:GetAttribute("GunShotId") :: number?) or 0,
		wantsAim = false,
		aiming = false,
		reloadAt = nil,
		calmAt = -math.huge,
		steadyAt = -math.huge,
	}
	for slot, id in ids do
		local gun = GunMath.get(id)
		if gun then
			Guns.set(player, slot, gun)
		end
	end
end

function Guns.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	request = remotes:WaitForChild("GunRequest") :: RemoteEvent
	shown = remotes:WaitForChild("GunShot") :: UnreliableRemoteEvent
	local aim = remotes:WaitForChild("GunAim") :: UnreliableRemoteEvent

	request.OnServerEvent:Connect(function(player, kind, ...)
		local holder = holders[player]
		if not holder then
			return
		elseif kind == "Equip" then
			onEquip(holder, (...))
		elseif kind == "Fire" then
			onFire(holder, ...)
		elseif kind == "Reload" then
			startReload(holder)
		elseif kind == "StopReload" then
			stopReload(holder)
		elseif kind == "Aim" then
			holder.wantsAim = (...) == true
			updateAiming(holder)
		end
	end)
	aim.OnServerEvent:Connect(function(player, pitch, yaw)
		local holder = holders[player]
		if holder and holder.held then
			onAimAt(holder, pitch, yaw)
		end
	end)
	RunService.Heartbeat:Connect(step)
	Players.PlayerRemoving:Connect(function(player)
		holders[player] = nil
	end)
end

return Guns
