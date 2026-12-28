--!strict
-- The Survivor's guns, decided here: which ones they have, which is in the hands, the
-- ammo, how fast it fires, reloading, and what a shot really hits. Their client only
-- shows a shot at once and says what it thinks it hit (client/Gun). Damage goes through
-- Damage.apply; guns never stun, push or slow, so they fill no Overload either.
-- SurvivorKit gives the guns of the loadout with every body, so the ammo is full again.
-- There's no gun model here: every client builds the one that's held (client/Gun/View).
--   GunRequest (client -> server)
--      ("Equip", slot?)             nil = put it away
--      ("Fire", shotId, origin, direction, spread, hits)
--                                   hits = { { Model, pellet, head } }, checked here
--      ("Reload") | ("StopReload") | ("Aim", on)
--      ("Leap", on)                 a sprint jump: only for how the others see the gun held
--      (server -> client)  "Ammo", lastShotId, slot, mag, spare: only their own, so nobody
--                          else gets a message for every bullet
--   GunAim (client -> server, unreliable)   (pitch, yaw) in degrees, for the others to see
--   GunShot (server -> the others, unreliable)   (character, buffer), GunPacket.shots; the
--                          shots of a fast gun together, and nothing to who's far away
--   player attributes      Gun1, Gun2 (gun ids), HeldWeapon (slot)
--   character attributes   HeldGun (gun id), GunLook (pitch, yaw), GunAiming,
--                          GunReloadAt (server time it began), GunLeap

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.GunConfig)
local GunMath = require(ReplicatedStorage.Shared.GunMath)
local GunPacket = require(ReplicatedStorage.Shared.GunPacket)
local GunQuality = require(ReplicatedStorage.Shared.GunQuality)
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
	readyAt: number, -- the next shot
	lastShot: number,
	ammoAt: number?, -- when to tell the client its ammo; nil = it knows
	shots: { GunPacket.Shot }, -- not told to the others yet
	firstShot: number, -- when the first of those was
	wantsAim: boolean, -- the button is down...
	aiming: boolean, -- ...and it's allowed right now
	reloadAt: number?, -- when the magazine or the next shell is in; nil = not reloading
	reloadSliding: boolean, -- it began in the slide they're still in
	calmAt: number, -- last seen in a state that allows firing
}

-- What the test panel (server/GunLab) changes for one player.
export type Dev = { infinite: boolean, noReload: boolean, slow: number }
-- One pellet that was dealt with, for the test panel.
export type Landed = { at: Vector3, claimed: boolean, model: Model?, area: string?, damage: number }

local Guns = {}

-- Set by SurvivorKit: a gun was taken in the hands.
Guns.onEquip = nil :: ((player: Player) -> ())?
-- Set by GunLab while someone tests: every shot, after its damage.
Guns.onShot = nil :: ((player: Player, gun: Config.Gun, pellets: { Landed }, dealt: { [Model]: number }) -> ())?

local LIMITS = Config.Server
-- (And in a crawl, but only lying still.)
local FIRE_STATES = { Walk = true, Crouch = true, Slide = true }
local AIM_STATES = { Walk = true, Crouch = true }
-- A reload, besides what allows firing.
local RELOAD_STATES = { Sprint = true }
local SAMPLES = 8 -- places of a target looked at, at most
local NORMAL: Dev = { infinite = false, noReload = false, slow = 1 }
local NET = GunQuality.Network

local holders: { [Player]: Holder } = {}
local devs: { [Player]: Dev } = {}
local lastShots: { [Player]: number } = {} -- shot ids go on with the next body
local stepping: RBXScriptConnection? = nil
local request: RemoteEvent
local shown: UnreliableRemoteEvent

local function devOf(holder: Holder): Dev
	return devs[holder.player] or NORMAL
end

-- Tells their client this slot's ammo, and up to which shot that counts.
local function tellAmmo(holder: Holder, slot: number)
	local weapon = holder.weapons[slot]
	if slot == holder.held then
		holder.ammoAt = nil
	end
	request:FireClient(
		holder.player,
		"Ammo",
		holder.lastShot,
		slot,
		if weapon then weapon.mag else nil,
		if weapon then weapon.spare else nil
	)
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

-- Crawling along takes both hands.
local function isLyingStill(holder: Holder, state: string): boolean
	return state == "Crawl" and holder.root.AssemblyLinearVelocity.Magnitude < LIMITS.CrawlStill
end

local function isReady(holder: Holder, state: string): boolean
	return FIRE_STATES[state] == true or isLyingStill(holder, state)
end

-- Aims while the button is down and the state allows it.
local function updateAiming(holder: Holder)
	local weapon = inHands(holder)
	local state = stateOf(holder)
	local on = holder.wantsAim
		and weapon ~= nil
		and holder.reloadAt == nil
		and (AIM_STATES[state] == true or isLyingStill(holder, state))
		and not isBlocked(holder)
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
	if not (isReady(holder, state) or RELOAD_STATES[state]) then
		return
	end
	local now = workspace:GetServerTimeNow()
	local gun = weapon.gun
	holder.reloadSliding = state == "Slide"
	local seconds = GunMath.reloadSeconds(gun, 1)
	holder.reloadAt = now + seconds / devOf(holder).slow
	holder.char:SetAttribute("GunReloadAt", now)
	Movement.slow(holder.char, if gun.ReloadWalk ~= 1 then gun.ReloadWalk else nil, "GunReload")
end

-- The shots that weren't told yet, to everyone close enough.
local function tellOthers(holder: Holder, gun: Config.Gun)
	local shots = holder.shots
	if #shots == 0 then
		return
	end
	holder.shots = {}
	local from = holder.root.Position
	local index = table.find(Config.Guns, gun)
	local data: buffer? = nil
	for _, other in Players:GetPlayers() do
		if other == holder.player or not index then
			continue
		end
		local char = other.Character
		local distance = if char then (char:GetPivot().Position - from).Magnitude else math.huge
		if distance > GunQuality.Far + 30 then -- their camera is somewhere near their body
			continue
		end
		data = data or GunPacket.shots(index, from, shots, gun.Pellets)
		shown:FireClient(other, holder.char, data)
	end
end

-- Takes the gun of `slot` in the hands; nil = puts it away.
local function equip(holder: Holder, slot: number?)
	stopReload(holder)
	holder.char:SetAttribute("GunLeap", nil)
	holder.wantsAim = false
	updateAiming(holder)
	local old = inHands(holder)
	if old and holder.held then
		tellOthers(holder, old.gun)
		tellAmmo(holder, holder.held)
	end
	local weapon = if slot then holder.weapons[slot] else nil
	holder.held = if weapon then slot else nil
	holder.player:SetAttribute("HeldWeapon", holder.held)
	holder.char:SetAttribute("HeldGun", if weapon then weapon.gun.Id else nil)
	Movement.slow(
		holder.char,
		if weapon and weapon.gun.HoldWalk ~= 1 then weapon.gun.HoldWalk else nil,
		"GunHold"
	)
	if weapon then
		holder.readyAt = workspace:GetServerTimeNow() + Config.EquipSeconds
		if Guns.onEquip then
			Guns.onEquip(holder.player)
		end
	end
	Guns.wake()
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
		and (isReady(holder, stateOf(holder)) or now - holder.calmAt <= LIMITS.StateSeconds)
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

-- Whether this pellet can really have hit the target, as the server knows it: `shape` is
-- the body now, `spots` where its root was lately.
local function check(
	shape: GunRay.Shape,
	root: Vector3,
	spots: { Vector3 },
	origin: Vector3,
	direction: Vector3,
	range: number,
	wantsHead: boolean
): GunRay.Hit?
	local found: GunRay.Hit? = nil
	for _, spot in spots do
		local hit = GunRay.hits(shape, origin, direction, range, spot - root, LIMITS.LagSlack, LIMITS.HeadSlack)
		if hit and (hit.head or not wantsHead) then
			hit.head = hit.head and wantsHead
			return hit
		end
		if hit and not found then
			found = hit
			hit.head = false
		end
	end
	return found
end

type Claim = { target: Targets.Target, shape: GunRay.Shape, root: Vector3, spots: { Vector3 }, head: boolean }

-- What the client says its pellets hit. A body is only read, and its last places only
-- looked up, once the shot is known to pass close to it; all pellets share that.
local function readClaims(
	holder: Holder,
	gun: Config.Gun,
	pellets: { Vector3 },
	origin: Vector3,
	direction: Vector3,
	hits: any
): { [number]: Claim }
	local claims: { [number]: Claim } = {}
	if typeof(hits) ~= "table" or hits[1] == nil then
		return claims
	end
	local targets: { [Model]: Targets.Target } = {}
	for _, target in GunRay.targets(holder.char) do
		targets[target.model] = target
	end
	local known: { [Model]: Claim } = {}
	for i = 1, gun.Pellets do
		local claim = hits[i]
		local target = if typeof(claim) == "table" then targets[claim[1]] else nil
		local pellet = if target then claim[2] else nil
		if not (target and typeof(pellet) == "number" and pellets[pellet]) or claims[pellet] then
			continue
		end
		local model = target.model
		local base = known[model]
		if not base then
			-- (Shotguns spread, and it may have moved.)
			if not GunRay.passes(target.root.Position, origin, direction, gun.Range, LIMITS.PassSlack) then
				targets[model] = nil
				continue
			end
			base = {
				target = target,
				shape = GunRay.read(model, target.root),
				root = target.root.Position,
				spots = places(target),
				head = false,
			}
			known[model] = base
		end
		local own = table.clone(base)
		own.head = claim[3] == true
		claims[pellet] = own
	end
	return claims
end

-- After every check but the hits themselves.
local function shoot(holder: Holder, gun: Config.Gun, id: number, origin: Vector3, direction: Vector3, spread: number, hits: any)
	local cast = GunRay.caster(holder.char)
	local state = stateOf(holder)
	local least = GunMath.leastSpread(gun, holder.wantsAim, state)
	local pellets = GunMath.pellets(gun, direction, math.clamp(spread, least, 45), id)
	local chest = GunMath.chest(holder.root.Position, state)
	local covered = cast(chest, origin - chest) -- the muzzle is behind a wall
	local claims = if covered then {} else readClaims(holder, gun, pellets, origin, direction, hits)

	local ends, onBody = {}, {}
	local landed: { Landed } = {}
	local totals: { [Model]: { target: Targets.Target, damage: number, head: boolean } } = {}
	for i, way in pellets do
		local claim = claims[i]
		local hit = if claim then check(claim.shape, claim.root, claim.spots, origin, way, gun.Range, claim.head) else nil
		if claim and hit and not cast(origin, way * math.max(hit.distance - LIMITS.WallSlack, 0)) then
			local at = origin + way * hit.distance
			local model = claim.target.model
			local total = totals[model] or { target = claim.target, damage = 0, head = false }
			totals[model] = total
			local damage = GunMath.damageAt(gun, hit.distance) * (if hit.head then gun.Head else 1)
			total.damage += damage
			total.head = total.head or hit.head
			ends[i], onBody[i] = at, true
			landed[i] = {
				at = at,
				claimed = true,
				model = model,
				area = if hit.head then "Head" elseif hit.area == "Head" then "Torso" else hit.area,
				damage = damage,
			}
		else
			local wall = if covered then covered else cast(origin, way * gun.Range)
			ends[i], onBody[i] = if wall then wall.Position else origin + way * gun.Range, false
			landed[i] = { at = ends[i], claimed = claim ~= nil, damage = 0 }
		end
	end

	if #holder.shots == 0 then
		holder.firstShot = workspace:GetServerTimeNow()
	end
	table.insert(holder.shots, {
		after = workspace:GetServerTimeNow() - holder.firstShot,
		ends = ends,
		onBody = onBody,
	})
	if gun.FireRate < NET.GroupFrom then
		tellOthers(holder, gun)
	end

	-- All pellets that hit someone are one hit.
	local dealt: { [Model]: number } = {}
	for model, total in totals do
		dealt[model] = Damage.apply({
			attacker = holder.char,
			target = total.target.humanoid,
			amount = total.damage,
			source = gun.Id,
			parryable = false,
			feedback = { Profile = "Gun", Headshot = total.head },
		})
	end
	if Guns.onShot then
		Guns.onShot(holder.player, gun, landed, dealt)
	end
end

local function onFire(holder: Holder, id: any, origin: any, direction: any, spread: any, hits: any)
	if typeof(id) ~= "number" or id ~= math.floor(id) or not (id > holder.lastShot and id < 2 ^ 31) then
		return
	end
	holder.lastShot = id
	lastShots[holder.player] = id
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
		local dev = devOf(holder)
		if not dev.noReload then
			weapon.mag -= 1
		end
		local rate = holder.char:GetAttribute("Buff_FireRate") :: number?
		holder.readyAt = math.max(holder.readyAt, now - LIMITS.RateSlack) + GunMath.interval(weapon.gun, rate) / dev.slow
	end
	-- Also for a shot that didn't count, so their client gives the bullet back.
	holder.ammoAt = holder.ammoAt or now + NET.AmmoSeconds
	if allowed and weapon then
		shoot(holder, weapon.gun, id, origin, direction, spread, hits)
	end
end

local function onAimAt(holder: Holder, pitch: any, yaw: any)
	if typeof(pitch) == "number" and typeof(yaw) == "number" and pitch == pitch and yaw == yaw then
		holder.char:SetAttribute(
			"GunLook",
			Vector2.new(math.round(math.clamp(pitch, -90, 90)), math.round(math.clamp(yaw, -180, 180)))
		)
	end
end

-- The magazine is in, or one more shell.
local function finishReload(holder: Holder, weapon: Weapon, slot: number, now: number)
	local gun = weapon.gun
	local amount = math.min(if gun.Reload == "Shell" then 1 else gun.Mag - weapon.mag, weapon.spare)
	weapon.mag += amount
	local dev = devOf(holder)
	if not dev.infinite then
		weapon.spare -= amount
	end
	if gun.Reload == "Shell" and weapon.mag < gun.Mag and weapon.spare > 0 then
		holder.reloadAt = (holder.reloadAt :: number) + (gun.ShellSeconds or 1) / dev.slow
	else
		stopReload(holder)
		if gun.Mode == "Pump" then
			holder.readyAt = math.max(holder.readyAt, now + Config.PumpSeconds / dev.slow)
		end
	end
	tellAmmo(holder, slot)
end

-- Only runs while someone has a gun out.
local function step()
	local now = workspace:GetServerTimeNow()
	local busy = false
	for player, holder in holders do
		local slot, weapon = holder.held, inHands(holder)
		if not (slot and weapon) then
			continue
		elseif not holder.char:IsDescendantOf(workspace) then
			holders[player] = nil
			continue
		end
		busy = true
		local state = stateOf(holder)
		local calm = isReady(holder, state) and not isBlocked(holder)
		if calm then
			holder.calmAt = now
		end
		updateAiming(holder)
		-- A reload goes on through a sprint. Any other move ends it, and so does a new slide.
		holder.reloadSliding = holder.reloadSliding and state == "Slide"
		local steady = calm or (RELOAD_STATES[state] == true and not isBlocked(holder))
		if not steady or (state == "Slide" and not holder.reloadSliding) then
			stopReload(holder)
		end
		if holder.reloadAt and now >= holder.reloadAt then
			finishReload(holder, weapon, slot, now)
		end
		if #holder.shots > 0 and now - holder.firstShot >= NET.ShotSeconds then
			tellOthers(holder, weapon.gun)
		end
		if holder.ammoAt and now >= holder.ammoAt then
			tellAmmo(holder, slot)
		end
	end
	if not busy and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

function Guns.wake()
	if not stepping then
		stepping = RunService.Heartbeat:Connect(step)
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
	player:SetAttribute("Gun" .. slot, gun.Id)
	tellAmmo(holder, slot)
	if wasHeld then
		equip(holder, slot)
	end
	return true
end

-- Takes the gun of this slot in the hands, as if they had pressed its key.
function Guns.takeOut(player: Player, slot: number): boolean
	local holder = holders[player]
	if not holder or not holder.weapons[slot] or isBlocked(holder) then
		return false
	elseif holder.held ~= slot then
		equip(holder, slot)
	end
	return true
end

-- For the test panel; nil = back to normal.
function Guns.setDev(player: Player, dev: Dev?)
	devs[player] = dev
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
		tellAmmo(holder, slot)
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
		player:SetAttribute("Gun" .. slot, nil)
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
		readyAt = 0,
		lastShot = lastShots[player] or 0,
		ammoAt = nil,
		shots = {},
		firstShot = 0,
		wantsAim = false,
		aiming = false,
		reloadAt = nil,
		reloadSliding = false,
		calmAt = -math.huge,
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
		elseif kind == "Leap" then
			holder.char:SetAttribute("GunLeap", if (...) == true and holder.held then true else nil)
		end
	end)
	aim.OnServerEvent:Connect(function(player, pitch, yaw)
		local holder = holders[player]
		if holder and holder.held then
			onAimAt(holder, pitch, yaw)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		holders[player], devs[player], lastShots[player] = nil, nil, nil
	end)
end

return Guns
