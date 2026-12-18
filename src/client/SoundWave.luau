--!strict
-- What a sound attack feels like for this player. Only looks and camera.
--   Caught in one: rings from the middle of the screen, blur and, depending on
--   your role, a shaking and widening view.
--   It's your own: no rings, but the weight of it in the camera.
--   Close to one: a light rumble.
-- The server sets the character attribute "SoundHit" to an attack's strength
-- while you're caught in it, and "SoundHitBy" to which attack that is
-- (server/Combat/SoundWave); client/SoundVfx says which attacks are going on.
-- Numbers are in shared/VfxConfig.Roles and .Screen; an attack can have its own
-- Roles that replace some of them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local VFX = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VfxConfig"))
local CameraShake = require(script.Parent.CameraShake)
local LocalState = require(script.Parent.LocalState)
local VfxPool = require(script.Parent.VfxPool)

type Ring = { image: ImageLabel, fill: number, fadeFrom: number, startedAt: number, from: number, turn: number }

-- One sound attack that's going on.
export type Source = {
	char: Model, -- who does it
	root: BasePart,
	reach: number, -- studs
	scale: number, -- x the shake of everyone who isn't caught in it
	roles: { [string]: VFX.Feel }?, -- the attack's own, in place of VfxConfig.Roles
	isMine: boolean, -- feels like your own even if it's someone else's (/vfxtest)
	startedAt: number, -- os.clock()
}

local SoundWave = {}

local Screen = VFX.Screen
local HOLD = "SoundWave" -- its name in CameraShake
-- Seconds before one nearby is felt. By then "SoundHit" has arrived if you're
-- caught in it, so a caught Survivor's view never moves.
local NEARBY_WAIT = 0.12

local player = Players.LocalPlayer
local gui: ScreenGui
local sources: { [Source]: boolean } = {}
local rings: { Ring } = {}
local blur: BlurEffect? = nil
local connection: RBXScriptConnection? = nil
local strength = 0 -- of the attack you're caught in; 0 = none
local role: VFX.Feel? = nil -- yours, while caught or fading out
local peak = 0 -- strength, or the last one while it fades out
local level = 0 -- 0 to 1, eases in and out
local nextRingAt = 0

-- A role's feel in an attack: its own if it has one, else VfxConfig.Roles.
local function feelIn(roles: { [string]: VFX.Feel }?, name: string): VFX.Feel?
	return (roles and roles[name]) or VFX.Roles[name]
end

local function isCaster(source: Source): boolean
	return source.isMine or source.char == player.Character
end

-- What this attack does to you, and x how much.
local function feelOf(source: Source): (VFX.Feel?, number)
	if isCaster(source) then
		return feelIn(source.roles, "Caster"), source.scale
	elseif strength > 0 then
		return role, strength
	elseif level > 0 then
		return role, peak * level -- it just ended or you just got out
	end
	local _, _, root = LocalState.character()
	local isNew = os.clock() - source.startedAt < NEARBY_WAIT
	if isNew or not root or not source.root:IsDescendantOf(workspace) then
		return nil, 0
	end
	-- From 0 at its reach to 1 where it can't be felt any more.
	local distance = (root.Position - source.root.Position).Magnitude
	local far = (distance - source.reach) / (source.reach * math.max(VFX.NearbyRange - 1, 0.01))
	if far > 1 then
		return nil, 0
	end
	return feelIn(source.roles, "Nearby"), source.scale * (1 + (VFX.NearbyFarStrength - 1) * math.max(far, 0))
end

local function addRing(now: number)
	local look = Screen.Rings
	local texture = VfxPool.pick(look.Textures)
	if not texture then
		return
	end
	local image = Instance.new("ImageLabel")
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromOffset(0, 0)
	image.BackgroundTransparency = 1
	image.Image = texture.Id
	image.ImageColor3 = VFX.Tint
	image.Parent = gui
	local clear = peak * (if role then role.Rings else 1)
	table.insert(rings, {
		image = image,
		fill = texture.Fill,
		fadeFrom = math.clamp(look.FaintFadeFrom + (look.FadeFrom - look.FaintFadeFrom) * clear, 0, 1),
		startedAt = now,
		from = math.random() * 360,
		turn = look.Spin * (if math.random() < 0.5 then -1 else 1),
	})
end

local function updateRings(now: number)
	local look = Screen.Rings
	if strength > 0 and role and role.Rings > 0 and now >= nextRingAt then
		nextRingAt = now + look.Interval
		addRing(now)
	end
	local full = gui.AbsoluteSize.Magnitude * look.EndScale
	for i = #rings, 1, -1 do
		local ring = rings[i]
		local t = (now - ring.startedAt) / look.GrowTime
		if t >= 1 or level == 0 then
			ring.image:Destroy()
			table.remove(rings, i)
		else
			local width = full * t / ring.fill
			ring.image.Size = UDim2.fromOffset(width, width)
			ring.image.Rotation = ring.from + ring.turn * t
			-- With level, so they're also gone ReleaseTime after the attack.
			local visible = VfxPool.visibility(t, VFX.FadeIn, VFX.FadeOut) * level
			ring.image.ImageTransparency = 1 - (1 - ring.fadeFrom) * visible
		end
	end
end

-- The steady shake: the strongest of everything going on.
local function updateHold(now: number)
	local amount, turn, fov = 0, 0, 0
	local swing = math.sin(now * Screen.FovPulseRate * 2 * math.pi)
	local function include(feel: VFX.Feel?, scale: number)
		if feel and feel.Rumble * scale > amount then
			amount, turn = feel.Rumble * scale, feel.Turn
			fov = (feel.FovHold + feel.FovPulse * swing) * scale
		end
	end
	if strength > 0 then
		include(role, strength)
	end
	for source in sources do
		include(feelOf(source))
	end
	CameraShake.hold(HOLD, amount, turn, fov)
end

local function update(dt: number)
	local now = os.clock()
	if strength > 0 then
		level = math.min(level + dt / Screen.AttackTime, 1)
	else
		level = math.max(level - dt / Screen.ReleaseTime, 0)
	end
	updateRings(now)
	updateHold(now)
	if blur then
		blur.Size = (if role then role.Blur else 0) * math.min(peak, 1) * level
	end

	if strength == 0 and level == 0 and #rings == 0 and next(sources) == nil then
		CameraShake.release(HOLD)
		if blur then
			blur:Destroy()
			blur = nil
		end
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end
end

local function run()
	if not connection then
		connection = RunService.RenderStepped:Connect(update)
	end
end

local function kick(feel: VFX.Feel?, kind: string, scale: number)
	if feel then
		CameraShake.kick((feel :: any)[kind] * scale, feel.Turn, if kind == "Kick" then feel.FovPunch * scale else 0)
	end
end

-- Call with the same table when it starts and stops.
function SoundWave.add(source: Source)
	sources[source] = true
	run()
	local feel, scale = feelOf(source)
	if isCaster(source) then
		kick(feel, "Kick", scale)
		return
	end
	task.delay(NEARBY_WAIT, function()
		if sources[source] and strength == 0 then -- else setStrength already did
			SoundWave.kick(source, "Kick")
		end
	end)
end

function SoundWave.remove(source: Source)
	sources[source] = nil
end

-- One of the kicks in VfxConfig.Roles: "PulseKick" or "BeatKick".
function SoundWave.kick(source: Source, kind: string)
	local feel, scale = feelOf(source)
	kick(feel, kind, scale)
end

-- nil = not caught in any. `attack` is its Attack.Id, also its group in VfxConfig.
local function setStrength(value: any, attack: any)
	local before = strength
	strength = if typeof(value) == "number" then value else 0
	if strength == 0 then
		return
	end
	local settings = if typeof(attack) == "string" then (VFX :: any)[attack] else nil
	local roles = if typeof(settings) == "table" then settings.Roles else nil
	role, peak = feelIn(roles, LocalState.role()), strength
	if not blur then
		local effect = Instance.new("BlurEffect")
		effect.Name = "SoundWave"
		effect.Size = 0
		effect.Parent = workspace.CurrentCamera
		blur = effect
	end
	if before == 0 then
		kick(role, "Kick", strength)
	end
	run()
end

function SoundWave.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "SoundWave"
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -9 -- behind the HUD, in front of the Vignette
	gui.Parent = player:WaitForChild("PlayerGui")

	local function watch(char: Model)
		local function changed()
			if player.Character == char then
				setStrength(char:GetAttribute("SoundHit"), char:GetAttribute("SoundHitBy"))
			end
		end
		-- The server sets SoundHitBy first, so the kick is already the right one.
		char:GetAttributeChangedSignal("SoundHit"):Connect(changed)
		char:GetAttributeChangedSignal("SoundHitBy"):Connect(changed)
		changed()
	end
	player.CharacterAdded:Connect(watch)
	if player.Character then
		watch(player.Character)
	end
end

return SoundWave
