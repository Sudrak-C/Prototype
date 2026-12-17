--!strict
-- Siren Head's sound waves in the world, seen by everyone: Sonic Blast (rings
-- flying down the cone) and Deafening Cry (rings growing around it). The server
-- says when one starts and stops (server/Combat/Channel) over the Effects
-- remote; everything here runs only on this client and only looks.
-- All numbers are in shared/VfxConfig. How far the waves go comes from the
-- attacks in shared/SirenHeadConfig.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SirenHeadConfig = require(Shared:WaitForChild("SirenHeadConfig"))
local Targets = require(Shared:WaitForChild("Targets"))
local VFX = require(Shared:WaitForChild("VfxConfig"))
local VfxPool = require(script.Parent.VfxPool)

type Session = {
	char: Model,
	humanoid: Humanoid,
	root: BasePart,
	mouth: Instance, -- a Bone or a part
	endsAt: number, -- it stops here even if the server's message never comes
	running: boolean,
	carrier: Part?, -- holds the smoke emitters
	emitters: { ParticleEmitter },
}

local SoundVfx = {}

local FLAT = Vector3.new(1, 0, 1)
local UP_FRONT = CFrame.Angles(math.pi / 2, 0, 0) -- turns a plane to lie flat

local sessions: { [number]: Session } = {}
local warnedBone = false

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Quad Out: fast at first.
local function easeOut(t: number): number
	return 1 - (1 - t) * (1 - t)
end

local function fade(from: number, t: number): number
	return lerp(from, 1, t ^ VFX.FadePower)
end

-- A random start angle and spin direction, as a function of time (0 to 1).
local function spinner(degreesPerSecond: number, life: number): (t: number) -> CFrame
	local start = math.random() * 2 * math.pi
	local turn = math.rad(degreesPerSecond) * life * (if math.random() < 0.5 then -1 else 1)
	return function(t)
		return CFrame.Angles(0, 0, start + turn * t)
	end
end

local function stillGoing(session: Session): boolean
	return session.running
		and os.clock() < session.endsAt
		and session.humanoid.Health > 0
		and session.root:IsDescendantOf(workspace)
end

-- Nothing new after this. What's already flying finishes by itself.
local function finish(session: Session)
	if not session.running then
		return
	end
	session.running = false
	local longest = 0
	for _, emitter in session.emitters do
		emitter.Enabled = false
		longest = math.max(longest, emitter.Lifetime.Max)
	end
	if session.carrier then
		Debris:AddItem(session.carrier, longest)
	end
end

-- Runs action now and then every `interval` seconds until the attack ends.
local function every(session: Session, interval: number, action: () -> ())
	task.spawn(function()
		local nextAt = os.clock()
		while stillGoing(session) do
			action()
			nextAt = math.max(nextAt + interval, os.clock())
			task.wait(nextAt - os.clock())
		end
		finish(session)
	end)
end

-- Flat direction the blast goes, as the server sees it.
local function lookOf(session: Session): Vector3
	local look = session.char:GetAttribute("ChannelLook")
	if typeof(look) ~= "Vector3" then
		look = session.root.CFrame.LookVector
	end
	local flat = (look :: Vector3) * FLAT
	return if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
end

-- `offset` is studs right, up and forwards.
local function mouthPosition(session: Session, look: Vector3, offset: Vector3): Vector3
	local mouth = session.mouth
	local position = session.root.Position
	if mouth:IsA("Bone") then
		position = mouth.TransformedWorldCFrame.Position
	elseif mouth:IsA("BasePart") then
		position = mouth.Position
	end
	return CFrame.lookAlong(position, look) * Vector3.new(offset.X, offset.Y, -offset.Z)
end

-- The floor under a point, or nil if there's none.
local function floorUnder(session: Session, point: Vector3): Vector3?
	local ignore: { Instance } = {}
	for _, target in Targets.list() do
		table.insert(ignore, target.model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local from = Vector3.new(point.X, session.root.Position.Y, point.Z)
	local hit = workspace:Raycast(from, Vector3.new(0, -VFX.GroundSearch, 0), params)
	return hit and hit.Position
end

-- An image at `center` that grows and turns to face the camera.
local function burst(settings: any, center: Vector3)
	local texture = VfxPool.pick(settings.Textures)
	if not texture then
		return
	end
	local spin = spinner(settings.Spin or 0, settings.Time)
	VfxPool.plane(texture, settings.Time, function(t)
		local camera = workspace.CurrentCamera
		local away = if camera then center - camera.CFrame.Position else Vector3.zAxis
		local facing = if away.Magnitude > 0.01 then CFrame.lookAlong(center, away) else CFrame.new(center)
		return facing * spin(t), lerp(settings.StartSize, settings.EndSize, easeOut(t)), fade(settings.FadeFrom, t)
	end)
end

-- A ring that stays in place, grows to `width` and spins.
local function growRing(settings: any, place: CFrame, width: number)
	local texture = VfxPool.pick(settings.Textures)
	if not texture then
		return
	end
	local spin = spinner(settings.Spin, settings.Time)
	VfxPool.plane(texture, settings.Time, function(t)
		return place * spin(t), lerp(settings.StartSize, width, easeOut(t)), fade(settings.FadeFrom, t)
	end)
end

-- Smoke sources, not running yet. Each uses the next of the textures.
local function addEmitters(session: Session, settings: any, amount: number)
	local carrier = VfxPool.makePart()
	carrier.Name = "Smoke"
	carrier.Size = Vector3.one
	carrier.Position = session.root.Position
	session.carrier = carrier
	for i = 1, amount do
		local texture = VfxPool.pick({ settings.Textures[(i - 1) % #settings.Textures + 1] })
		if not texture then
			continue
		end
		local attachment = Instance.new("Attachment")
		attachment.Parent = carrier
		local emitter = Instance.new("ParticleEmitter")
		emitter.Enabled = false
		emitter:SetAttribute("Index", i)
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
		emitter.Size = NumberSequence.new(settings.StartSize, settings.EndSize)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, settings.FadeFrom),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Parent = attachment
		table.insert(session.emitters, emitter)
	end
end

-- Puts a source on the floor `distance` studs along `direction`, blowing that
-- way. Returns false if there's no floor.
local function placeEmitter(
	session: Session,
	emitter: ParticleEmitter,
	direction: Vector3,
	distance: number,
	liftAngle: number
): boolean
	local floor = floorUnder(session, session.root.Position + direction * distance)
	if not floor then
		return false
	end
	local attachment = emitter.Parent :: Attachment
	attachment.WorldCFrame = CFrame.lookAlong(floor + Vector3.new(0, VFX.GroundGap, 0), direction)
		* CFrame.Angles(math.rad(liftAngle), 0, 0)
	return true
end

local function turned(direction: Vector3, degrees: number): Vector3
	return CFrame.Angles(0, -math.rad(degrees), 0) * direction -- right = +
end

-- Sonic Blast --------------------------------------------------------------

local function blastSmoke(session: Session, cone: any)
	local settings = VFX.SonicBlast.Smoke
	local sides = #settings.Sides
	addEmitters(session, settings, #settings.Distances * sides)
	for _, emitter in session.emitters do
		emitter.Rate = settings.Rate / (#settings.Distances * sides)
	end

	local placedFor: Vector3? = nil
	-- Again whenever the blast turns.
	return function(look: Vector3)
		if placedFor and placedFor:Dot(look) > 0.999 then
			return
		end
		placedFor = look
		for _, emitter in session.emitters do
			local index = (emitter:GetAttribute("Index") :: number) - 1
			local distance = settings.Distances[index // sides + 1] * cone.Radius
			local direction = turned(look, settings.Sides[index % sides + 1] * cone.Angle / 2)
			emitter.Enabled = placeEmitter(session, emitter, direction, distance, settings.LiftAngle)
		end
	end
end

local function sonicBlast(session: Session)
	local settings = VFX.SonicBlast
	local cone = SirenHeadConfig.SonicBlast.Attack.Cone
	local coneWidth = 2 * cone.Radius * math.sin(math.rad(math.min(cone.Angle, 180) / 2))

	burst(settings.StartBurst, mouthPosition(session, lookOf(session), settings.Mouth.Offset))

	local light = settings.MouthLight
	every(session, light.Time, function()
		local texture = VfxPool.pick(light.Textures)
		if not texture then
			return
		end
		local spin = spinner(light.Spin, light.Time)
		VfxPool.plane(texture, light.Time, function(t)
			local look = lookOf(session)
			local pulse = math.sin(t * math.pi) -- up and down again
			local place = CFrame.lookAlong(mouthPosition(session, look, settings.Mouth.Offset), look)
			return place * spin(t), lerp(light.StartSize, light.EndSize, pulse), lerp(1, light.FadeFrom, pulse)
		end)
	end)

	local placeSmoke = blastSmoke(session, cone)
	local wave = 0
	every(session, settings.WaveInterval, function()
		wave += 1
		local look = lookOf(session)
		placeSmoke(look)

		local rings = settings.Rings
		local aside = Vector3.new(math.random() * 2 - 1, math.random() * 2 - 1, 0) * rings.Jitter
		local jitter = CFrame.lookAlong(Vector3.zero, look) * aside
		local from = mouthPosition(session, look, settings.Mouth.Offset) + jitter
		local to = session.root.Position + look * cone.Radius + Vector3.new(0, rings.EndHeight, 0) + jitter

		-- Flies from the mouth to the end of the cone, growing on the way.
		local function flight(layer: any, lead: number)
			local ahead = look * lead
			return function(t: number): (CFrame, number, number)
				local along = easeOut(t)
				return CFrame.lookAlong(from:Lerp(to, along) + ahead, look),
					lerp(layer.StartSize, coneWidth * layer.EndScale, along),
					fade(layer.FadeFrom, t)
			end
		end
		local function fly(layer: any, lead: number)
			local texture = VfxPool.pick(layer.Textures)
			if not texture then
				return
			end
			local pose, spin = flight(layer, lead), spinner(layer.Spin, layer.Time)
			VfxPool.plane(texture, layer.Time, function(t)
				local place, size, transparency = pose(t)
				return place * spin(t), size, transparency
			end)
		end

		fly(rings, 0)
		if wave % settings.Fronts.Every == 0 then
			fly(settings.Fronts, settings.Fronts.Lead)
		end
		local glass = settings.Glass
		if wave % glass.Every == 0 then
			local pose = flight(rings, 0)
			VfxPool.glass(glass.Shape :: VfxPool.GlassShape, glass.Thickness, rings.Time, function(t)
				local place, size = pose(t)
				return place, size * glass.SizeScale, fade(VFX.Glass.Transparency, t)
			end)
		end
	end)
end

-- Deafening Cry ------------------------------------------------------------

local function crySmoke(session: Session, radius: number)
	local settings = VFX.DeafeningCry.Smoke
	addEmitters(session, settings, settings.Points)
	-- It can't walk while it cries, so they're only placed once.
	local ready: { ParticleEmitter } = {}
	for _, emitter in session.emitters do
		local index = emitter:GetAttribute("Index") :: number
		local direction = turned(Vector3.zAxis, 360 * index / settings.Points)
		if placeEmitter(session, emitter, direction, radius * settings.Edge, settings.LiftAngle) then
			table.insert(ready, emitter)
		end
	end
	-- From the next frame: an emitter can ignore Emit in the frame it's made.
	task.delay(0, every, session, settings.Interval, function()
		for _, emitter in ready do
			emitter:Emit(settings.Count)
		end
	end)
end

local function deafeningCry(session: Session)
	local settings = VFX.DeafeningCry
	local radius = SirenHeadConfig.DeafeningCry.Attack.Radius
	local width = radius * 2

	local mouth = mouthPosition(session, lookOf(session), settings.Mouth.Offset)
	burst(settings.StartBurst, mouth)
	burst(settings.StartLight, mouth)
	crySmoke(session, radius)

	local wave = 0
	every(session, settings.WaveInterval, function()
		wave += 1
		local center = session.root.Position
		local feet = center - Vector3.new(0, session.root.Size.Y / 2 + session.humanoid.HipHeight, 0)
		local floor = (floorUnder(session, center) or feet) + Vector3.new(0, VFX.GroundGap, 0)
		growRing(settings.GroundRings, CFrame.new(floor) * UP_FRONT, width * settings.GroundRings.EndScale)

		local tilted = settings.TiltedRings
		for _ = 1, math.random(tilted.MinCount, tilted.MaxCount) do
			local tilt = lerp(tilted.MinTilt, tilted.MaxTilt, math.random())
			local place = CFrame.new(center + Vector3.new(0, tilted.Height, 0))
				* CFrame.Angles(0, math.random() * 2 * math.pi, 0)
				* CFrame.Angles(math.rad(tilt), 0, 0)
				* UP_FRONT
			growRing(tilted, place, width * tilted.EndScale)
		end

		local glass = settings.Glass
		if wave % glass.Every == 0 then
			local function ripple(place: CFrame): VfxPool.Pose
				return function(t)
					return place,
						lerp(glass.StartSize, width * glass.EndScale, easeOut(t)),
						fade(VFX.Glass.Transparency, t)
				end
			end
			VfxPool.glass("Sphere", 0, glass.Time, ripple(CFrame.new(center)))
			VfxPool.glass("Disc", glass.GroundThickness, glass.Time, ripple(CFrame.new(floor) * UP_FRONT))
		end
	end)
end

-- By Attack.Id.
local EFFECTS: { [string]: (session: Session) -> () } = {
	SonicBlast = sonicBlast,
	DeafeningCry = deafeningCry,
}

-- `seconds` is how long it lasts. Without a name it's over.
local function onEffect(id: number, char: Model?, name: string?, seconds: number?)
	local old = sessions[id]
	if old then
		sessions[id] = nil
		finish(old)
	end
	local effect = name and EFFECTS[name]
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (effect and seconds and char and humanoid and root and root:IsA("BasePart")) then
		return -- over, or too far away to be loaded here
	end
	local boneName = (VFX :: any)[name].Mouth.Bone
	local bone = char:FindFirstChild(boneName, true)
	if not bone and not warnedBone then
		warnedBone = true
		warn(`[Vfx] {char.Name} has no bone "{boneName}"; its waves start at the Head instead`)
	end
	local session: Session = {
		char = char,
		humanoid = humanoid,
		root = root,
		mouth = bone or char:FindFirstChild("Head") or root,
		endsAt = os.clock() + seconds,
		running = true,
		carrier = nil,
		emitters = {},
	}
	sessions[id] = session
	effect(session)
end

function SoundVfx.init()
	VfxPool.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Effects") :: RemoteEvent
	remote.OnClientEvent:Connect(onEffect)
end

return SoundVfx
