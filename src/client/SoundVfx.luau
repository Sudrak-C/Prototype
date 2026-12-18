--!strict
-- Siren Head's sound waves in the world, seen by everyone. The server says when
-- an attack starts and stops (server/Combat/Channel) over the Effects remote;
-- everything here runs only on this client and only looks.
-- What an attack looks like is a list of layers in shared/VfxConfig, which
-- explains them. KINDS below has one function per Kind of layer. The bubbles that
-- bend the view between them are in client/DistortionBubble. How far the
-- waves go comes from the attacks in shared/SirenHeadConfig.
-- The waves come from a bone as the animation moves it, every frame.
-- An attack stops at whichever comes first: the server's message, the caster's
-- clip stopping on this client, or its time running out. From then on nothing new
-- appears, not even what was still waiting; what's in the air finishes by itself.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SirenHeadConfig = require(Shared:WaitForChild("SirenHeadConfig"))
local Targets = require(Shared:WaitForChild("Targets"))
local VFX = require(Shared:WaitForChild("VfxConfig"))
local DistortionBubble = require(script.Parent.DistortionBubble)
local SoundWave = require(script.Parent.SoundWave)
local VfxPool = require(script.Parent.VfxPool)

-- A place smoke comes out of. Without a direction it's at the origin.
type Spot = {
	emitter: ParticleEmitter,
	attachment: Attachment,
	angle: number?, -- degrees to the right of the attack's direction
	splay: number, -- degrees further that way it blows
	distance: number, -- studs from the body
	share: number, -- of the attack's reach
	settings: any,
	placedFor: Vector3?, -- the direction it was last put on the floor for
	hasFloor: boolean,
}

type Session = {
	char: Model,
	humanoid: Humanoid?, -- the /vfxtest copy has none
	root: BasePart,
	settings: any, -- the attack's group in VfxConfig
	reach: number, -- studs, of the real hitbox
	width: number, -- studs across, at the end of the waves
	angle: number, -- degrees, of the cone
	bone: Bone?,
	head: BasePart, -- used without a bone
	origin: CFrame,
	look: Vector3,
	floorParams: RaycastParams,
	startedAt: number,
	endsAt: number, -- never later than the end of the clip
	seconds: number, -- how long the server said it lasts, for the Beats
	clip: string, -- its animation id
	track: AnimationTrack?, -- that clip on the caster, once it plays here
	position: number, -- where the clip was last frame
	nextPulse: number,
	nextKick: number, -- of the PulseKick, when the attack has its own KickInterval
	nextBubble: number,
	beats: number, -- how many have been
	nextAt: { [any]: number }, -- of each Stream layer
	isRunning: boolean,
	carrier: Part,
	smoke: { [string]: { Spot } },
	longest: number, -- seconds a puff can live
	feel: SoundWave.Source,
}

local SoundVfx = {}

local FLAT = Vector3.new(1, 0, 1)
local LIE = CFrame.Angles(math.pi / 2, 0, 0) -- turns an upright image to lie flat
-- An emitter can ignore Emit in the frame it's made.
local SMOKE_WAIT = 1 / 30

-- By Attack.Id, which is also the name of its group in VfxConfig.
local ATTACKS: { [string]: any } = {
	SonicBlast = SirenHeadConfig.SonicBlast,
	DeafeningCry = SirenHeadConfig.DeafeningCry,
}

local sessions: { [number]: Session } = {}
local connection: RBXScriptConnection? = nil
local reported: { [string]: boolean } = {} -- bones already printed or warned about

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- From -1 to 1.
local function anyway(): number
	return math.random() * 2 - 1
end

local function eitherWay(): number
	return if math.random() < 0.5 then -1 else 1
end

local function turned(direction: Vector3, degrees: number): Vector3
	return CFrame.Angles(0, -math.rad(degrees), 0) * direction -- right = +
end

-- Where it comes from -------------------------------------------------------

-- "mixamorig:Head", "mixamorig1:Head" and "Head" are the same bone.
local function plainName(name: string): string
	return (string.gsub(string.lower(name), "^mixamorig%d*[:_]?", ""))
end

local function findBone(char: Model, name: string): Bone?
	local wanted = plainName(name)
	for _, item in char:GetDescendants() do
		if item:IsA("Bone") and plainName(item.Name) == wanted then
			if not reported[name] then
				reported[name] = true
				print(`[Vfx] "{name}" is the bone {item:GetFullName()}`)
			end
			return item
		end
	end
	if not reported[name] then
		reported[name] = true
		warn(`[Vfx] {char.Name} has no bone "{name}"; its waves come from the Head part instead`)
	end
	return nil
end

-- The clip with this id that the character is playing right now.
local function trackOf(char: Model, id: string): AnimationTrack?
	local animator = char:FindFirstChildWhichIsA("Animator", true)
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			if track.IsPlaying and track.Animation and track.Animation.AnimationId == id then
				return track
			end
		end
	end
	return nil
end

-- Whether the caster's clip has stopped here. Also keeps endsAt within the clip.
local function clipIsOver(session: Session, now: number): boolean
	local track = session.track or trackOf(session.char, session.clip)
	if not track then
		return false -- it hasn't arrived or loaded yet
	end
	session.track = track
	if not track.IsPlaying then
		return true
	end
	local position, length = track.TimePosition, track.Length
	if length > 0 then
		if position < session.position - length / 2 then
			return true -- it went round: this client still treats it as looping
		end
		if track.Speed > 0 then
			session.endsAt = math.min(session.endsAt, now + (length - position) / track.Speed)
		end
	end
	session.position = position
	return false
end

-- Flat direction the attack goes, as the server sees it.
local function lookOf(char: Model, root: BasePart): Vector3
	local look = char:GetAttribute("ChannelLook")
	if typeof(look) ~= "Vector3" then
		look = root.CFrame.LookVector
	end
	local flat = (look :: Vector3) * FLAT
	return if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
end

-- The bone's place right now, facing the way the attack goes. The parts of a
-- skinned mesh never move, and Bone.WorldCFrame is its rest pose; only
-- TransformedWorldCFrame follows the animation.
local function originOf(session: Session): CFrame
	if session.root:IsDescendantOf(workspace) then
		local settings = session.settings.Origin
		local bone = session.bone
		local position = if bone then bone.TransformedWorldCFrame.Position else session.head.Position
		local fix, offset = settings.AxisFix, settings.Offset
		session.origin = CFrame.lookAlong(position, session.look)
			* CFrame.Angles(math.rad(fix.X), math.rad(fix.Y), math.rad(fix.Z))
			* CFrame.new(offset.X, offset.Y, -offset.Z)
	end
	return session.origin
end

-- The middle of the end of the cone.
local function endOf(session: Session, origin: CFrame): Vector3
	return session.root.Position
		+ origin.LookVector * session.reach
		+ Vector3.new(0, session.settings.EndHeight, 0)
end

-- The floor under a point, or nil if there's none.
local function floorUnder(session: Session, point: Vector3): Vector3?
	local from = Vector3.new(point.X, session.root.Position.Y, point.Z)
	local hit = workspace:Raycast(from, Vector3.new(0, -VFX.GroundSearch, 0), session.floorParams)
	return hit and hit.Position
end

-- The floor under the middle of the body, where the hitbox is.
local function feetOf(session: Session): Vector3
	local root = session.root
	return floorUnder(session, root.Position) or root.Position - Vector3.new(0, root.Size.Y, 0)
end

-- Where rings lie on it. The height differs a little each time, so two rings never
-- flicker.
local function floorCentre(session: Session): Vector3
	return feetOf(session) + Vector3.new(0, VFX.GroundGap * (1 + math.random()), 0)
end

-- Layers --------------------------------------------------------------------

-- Nothing that's still waiting comes out after the attack has stopped.
local function later(session: Session, seconds: number, action: () -> ())
	if seconds <= 0 then
		action()
		return
	end
	task.delay(seconds, function()
		if session.isRunning and session.root:IsDescendantOf(workspace) then
			action()
		end
	end)
end

-- Where it is, from the time and how much it has grown, both 0 to 1.
type Place = (t: number, grown: number) -> CFrame

-- Shows one image of this layer.
local function show(session: Session, layer: any, place: Place)
	local texture = VfxPool.pick(layer.Textures)
	if not texture then
		return
	end
	local vary = layer.Vary or 0
	local life = layer.Time * (1 + anyway() * vary)
	local big = (layer.EndSize or session.width * layer.EndScale) * (1 - math.random() * vary)
	local ease = layer.Ease or 1
	local fadeIn, fadeOut = layer.FadeIn or VFX.FadeIn, layer.FadeOut or VFX.FadeOut
	local start = math.random() * 2 * math.pi
	local turn = math.rad(layer.Spin or 0) * life * eitherWay()
	VfxPool.plane(texture, life, function(t)
		local grown = 1 - (1 - t) ^ ease
		return place(t, grown) * CFrame.Angles(0, 0, start + turn * t),
			lerp(layer.StartSize, big, grown),
			lerp(1, layer.FadeFrom, VfxPool.visibility(t, fadeIn, fadeOut))
	end, session.settings.Tint)
end

-- Puts a spot where its smoke has to come out. Returns false if there's no floor.
local function aimSpot(session: Session, spot: Spot): boolean
	local angle = spot.angle
	if not angle then
		spot.attachment.WorldCFrame = originOf(session)
		return true
	end
	if spot.placedFor and spot.placedFor:Dot(session.look) > 0.999 then
		return spot.hasFloor
	end
	spot.placedFor = session.look
	local out = turned(session.look, angle)
	local floor = floorUnder(session, session.root.Position + out * spot.distance)
	spot.hasFloor = floor ~= nil
	if floor then
		spot.attachment.WorldCFrame = CFrame.lookAlong(
			floor + Vector3.new(0, spot.settings.Height, 0),
			turned(out, spot.splay)
		) * CFrame.Angles(math.rad(spot.settings.LiftAngle), 0, 0)
	end
	return spot.hasFloor
end

local KINDS: { [string]: (session: Session, layer: any) -> () } = {}

function KINDS.Fly(session, layer)
	local origin = originOf(session)
	local jitter = layer.Jitter or 0
	local from = origin * Vector3.new(anyway() * jitter, anyway() * jitter, 0)
	local to = origin.Position:Lerp(endOf(session, origin), layer.Reach or 1) + (from - origin.Position)
	local wobble = math.rad(layer.Wobble or 0)
	local facing = CFrame.lookAlong(Vector3.zero, to - from)
		* CFrame.Angles(anyway() * wobble, anyway() * wobble, 0)
	show(session, layer, function(_, grown)
		return facing + from:Lerp(to, grown)
	end)
end

function KINDS.Skid(session, layer)
	local from = CFrame.new(floorCentre(session))
	local move = session.look * session.reach * (layer.Reach or 1)
	show(session, layer, function(_, grown)
		return (from + move * grown) * LIE
	end)
end

function KINDS.Ground(session, layer)
	local place = CFrame.new(floorCentre(session)) * LIE
	show(session, layer, function()
		return place
	end)
end

function KINDS.Orbit(session, layer)
	local start = math.random() * 2 * math.pi
	local orbit = math.rad(layer.Orbit) * layer.Time * eitherWay()
	local tilt = CFrame.Angles(math.rad(lerp(layer.MinTilt, layer.MaxTilt, math.random())), 0, 0) * LIE
	show(session, layer, function(t)
		return CFrame.new(originOf(session).Position) * CFrame.Angles(0, start + orbit * t, 0) * tilt
	end)
end

function KINDS.Face(session, layer)
	local height = Vector3.new(0, layer.Height or 0, 0)
	show(session, layer, function()
		local centre = originOf(session).Position + height
		local camera = workspace.CurrentCamera
		local away = if camera then centre - camera.CFrame.Position else Vector3.zero
		return if away.Magnitude > 0.01 then CFrame.lookAlong(centre, away) else CFrame.new(centre)
	end)
end

function KINDS.Smoke(session, layer)
	local ready = session.startedAt + SMOKE_WAIT - os.clock()
	for _, spot in session.smoke[layer.Source] or {} do
		if math.random() > (layer.Chance or 1) then
			continue
		end
		later(session, math.max(spot.share * (layer.Sweep or 0), ready), function()
			if aimSpot(session, spot) then
				spot.emitter:Emit(layer.Count)
			end
		end)
	end
end

-- The attack's next bubble, from its origin: down the cone if it has a Reach, else
-- staying round the body. The one after it comes when this one is NextAt through its
-- life, already big and fading, so they never sit inside each other.
local function blowBubble(session: Session)
	local bubble = session.settings.Bubble
	session.nextBubble = os.clock() + bubble.Time * bubble.NextAt
	local origin = originOf(session)
	local from = origin.Position
	local to = if bubble.Reach then from:Lerp(endOf(session, origin), bubble.Reach) else from
	DistortionBubble.create(from, to, session.width * bubble.EndScale, bubble.Time, bubble.StartTransparency)
end

local function play(session: Session, layer: any)
	local kind = KINDS[layer.Kind]
	if not kind then
		warn(`[Vfx] unknown Kind "{layer.Kind}" in VfxConfig`)
		return
	end
	later(session, layer.Delay or 0, function()
		-- For smoke, Count is how many puffs each spot gives.
		local times = if layer.Kind == "Smoke" then 1 else layer.Count or 1
		for _ = 1, times do
			kind(session, layer)
		end
	end)
end

local function playAll(session: Session, set: { any })
	for _, layer in set do
		play(session, layer)
	end
end

-- Smoke ---------------------------------------------------------------------

local function makeEmitter(settings: any, texture: VfxPool.Texture): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false -- only Emit
	emitter.Texture = texture.Id
	emitter.Color = ColorSequence.new(VFX.Tint)
	emitter.LightEmission = VFX.LightEmission
	emitter.LightInfluence = VFX.LightInfluence
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Lifetime = settings.Lifetime
	emitter.Speed = settings.Speed
	emitter.Drag = settings.Drag
	emitter.SpreadAngle = Vector2.new(settings.Spread, settings.Spread)
	emitter.Acceleration = Vector3.new(0, settings.Rise, 0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = settings.RotSpeed
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, settings.StartSize),
		NumberSequenceKeypoint.new(0.3, lerp(settings.StartSize, settings.EndSize, 0.6)),
		NumberSequenceKeypoint.new(1, settings.EndSize),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.06, settings.FadeFrom),
		NumberSequenceKeypoint.new(0.4, lerp(settings.FadeFrom, 1, 0.35)),
		NumberSequenceKeypoint.new(1, 1),
	})
	return emitter
end

-- All the spots of one smoke source. Each uses the next of its textures.
local function makeSpots(session: Session, settings: any): { Spot }
	local spots: { Spot } = {}
	local function add(angle: number?, splay: number, distance: number)
		local texture = VfxPool.pick({ settings.Textures[#spots % #settings.Textures + 1] })
		if not texture then
			return
		end
		local attachment = Instance.new("Attachment")
		attachment.Parent = session.carrier
		local emitter = makeEmitter(settings, texture)
		emitter.Parent = attachment
		table.insert(spots, {
			emitter = emitter,
			attachment = attachment,
			angle = angle,
			splay = splay,
			distance = distance,
			share = distance / session.reach,
			settings = settings,
			placedFor = nil,
			hasFloor = false,
		})
	end

	if settings.Distances then
		for _, distance in settings.Distances do
			for _, side in settings.Sides do
				add(side * session.angle / 2, math.sign(side) * (settings.Splay or 0), distance * session.reach)
			end
		end
	elseif settings.Points then
		for i = 1, settings.Points do
			add(360 * i / settings.Points, 0, settings.Radius or settings.Edge * session.reach)
		end
	else
		add(nil, 0, 0)
	end
	session.longest = math.max(session.longest, settings.Lifetime.Max)
	return spots
end

-- Sessions ------------------------------------------------------------------

-- Nothing new after this. What's already in the air finishes by itself.
local function finish(id: number)
	local session = sessions[id]
	if not session then
		return
	end
	sessions[id] = nil
	session.isRunning = false
	SoundWave.remove(session.feel)
	Debris:AddItem(session.carrier, session.longest + 0.5)
end

local function step(dt: number)
	local now = os.clock()
	for id, session in sessions do
		local humanoid = session.humanoid
		if
			not session.root:IsDescendantOf(workspace)
			or (humanoid and humanoid.Health <= 0)
			or clipIsOver(session, now)
			or now >= session.endsAt
		then
			finish(id)
			continue
		end

		local goal = lookOf(session.char, session.root)
		local look = session.look:Lerp(goal, 1 - math.exp(-VFX.TurnSpeed * dt))
		session.look = if look.Magnitude > 0.01 then look.Unit else goal

		local settings = session.settings
		local beat = settings.Beats[session.beats + 1]
		if beat and now >= session.startedAt + session.seconds * beat then
			session.beats += 1
			SoundWave.kick(session.feel, "BeatKick")
			playAll(session, settings.Beat)
		end
		if now >= session.nextPulse then
			session.nextPulse = math.max(session.nextPulse + settings.PulseInterval, now)
			if not settings.KickInterval then
				SoundWave.kick(session.feel, "PulseKick")
			end
			playAll(session, settings.Pulse)
		end
		if settings.KickInterval and now >= session.nextKick then
			session.nextKick = math.max(session.nextKick + settings.KickInterval, now)
			SoundWave.kick(session.feel, "PulseKick")
		end
		if now >= session.nextBubble then
			blowBubble(session)
		end
		for _, layer in settings.Stream do
			if now >= session.nextAt[layer] then
				local wait = layer.Interval * (1 + anyway() * (layer.Uneven or 0))
				session.nextAt[layer] = math.max(session.nextAt[layer] + wait, now)
				play(session, layer)
			end
		end
	end
	if next(sessions) == nil and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function start(id: number, char: Model?, name: string, seconds: number, isTest: boolean?)
	local settings, ability = (VFX :: any)[name], ATTACKS[name]
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (settings and ability and char and root and root:IsA("BasePart")) then
		return -- no waves for it, or too far away to be loaded here
	end
	local attack = ability.Attack
	local cone = attack.Cone
	local reach = if cone then cone.Radius else attack.Radius
	local ignore: { Instance } = { char }
	for _, target in Targets.list() do
		table.insert(ignore, target.model)
	end
	local floorParams = RaycastParams.new()
	floorParams.FilterType = Enum.RaycastFilterType.Exclude
	floorParams.FilterDescendantsInstances = ignore
	floorParams.RespectCanCollide = true

	local carrier = VfxPool.makePart()
	carrier.Name = "Smoke"
	carrier.Size = Vector3.one
	carrier.Position = root.Position

	local head = char:FindFirstChild("Head")
	local now = os.clock()
	local session: Session = {
		char = char,
		humanoid = char:FindFirstChildOfClass("Humanoid"),
		root = root,
		settings = settings,
		reach = reach,
		width = if cone then 2 * reach * math.sin(math.rad(math.min(cone.Angle, 180) / 2)) else 2 * reach,
		angle = if cone then cone.Angle else 360,
		bone = findBone(char, settings.Origin.Bone),
		head = if head and head:IsA("BasePart") then head else root,
		origin = root.CFrame,
		look = lookOf(char, root),
		floorParams = floorParams,
		startedAt = now,
		endsAt = now + seconds,
		seconds = seconds,
		clip = ability.Cast.Animation,
		track = nil,
		position = 0,
		nextPulse = now + settings.PulseInterval,
		nextKick = now + (settings.KickInterval or 0),
		nextBubble = now, -- set by blowBubble
		beats = 0,
		nextAt = {},
		isRunning = true,
		carrier = carrier,
		smoke = {},
		longest = 0,
		feel = {
			char = char,
			root = root,
			reach = reach,
			scale = settings.ShakeScale,
			roles = settings.Roles,
			isMine = isTest == true and VFX.Test.ShakeLikeCaster,
			startedAt = now,
		},
	}
	for source, smoke in settings.Smoke or {} do
		session.smoke[source] = makeSpots(session, smoke)
	end
	for _, layer in settings.Stream do
		session.nextAt[layer] = now + layer.Interval -- the Release layers are first
	end
	finish(id) -- should never be there already
	sessions[id] = session

	SoundWave.add(session.feel)
	playAll(session, settings.Release)
	blowBubble(session) -- the first one; step makes the same one again and again
	if not connection then
		connection = RunService.RenderStepped:Connect(step)
	end
end

function SoundVfx.init()
	VfxPool.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Effects") :: RemoteEvent
	-- What these are is explained in server/Combat/Channel. The last one is only
	-- sent by /vfxtest.
	remote.OnClientEvent:Connect(function(action: string, id: number, ...: any)
		if action == "Start" then
			start(id, ...)
		elseif action == "Stop" then
			finish(id)
		end
	end)
end

return SoundVfx
