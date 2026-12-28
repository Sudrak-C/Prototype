--!strict
-- What a shot looks and sounds like, for the shooter at once and for everyone else when
-- the server says so: tracer, flash with a short light, casing, smoke, puffs on walls and
-- on bodies, and the little jerk of a body that's hit. Only our own textures (VfxConfig).
-- Nothing is made per shot: there's a fixed number of everything (shared/GunQuality), and
-- the oldest makes room. The looks are in GunConfig.Effects.
-- Runs in client/Gun/Loop, and only while something is to be seen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GunConfig"))
local GunRay = require(Shared:WaitForChild("GunRay"))
local Quality = require(Shared:WaitForChild("GunQuality"))
local SoundPool = require(script.Parent.Parent.SoundPool)
local VfxPool = require(script.Parent.Parent.VfxPool)
local Loop = require(script.Parent.Loop)

local E = Config.Effects

type Puff = typeof(E.Wall)
type Streak = { beam: Beam, tail: Attachment, tip: Attachment }
type Tracer = {
	streak: Streak,
	from: Vector3,
	way: Vector3,
	width: number,
	tipWidth: number, -- x that at the other end
	seconds: number,
	startedAt: number,
	held: number?, -- stays as it is this many seconds after the shot
}
export type Fall = {
	from: Vector3,
	velocity: Vector3,
	gravity: number,
	landsAt: number, -- seconds; math.huge = nothing below
	restsAt: number, -- the end of the bounce
	floor: number, -- its height
}
type Casing = { part: Part, fall: Fall, turn: CFrame, spin: Vector3, startedAt: number }
type Impact = { place: Attachment, wall: ParticleEmitter, blood: ParticleEmitter, pellet: ParticleEmitter }
type Flinch = { joint: any, base: CFrame, set: CFrame, axis: Vector3, angle: number, startedAt: number }
-- The emitters on one gun's muzzle.
export type Barrel = {
	flashes: { ParticleEmitter },
	fills: { number }, -- VfxConfig's Fill of each one's texture
	size: number, -- as they're set now
	smoke: ParticleEmitter?,
	light: PointLight,
}

local Effects = {}

local AWAY = CFrame.new(0, 20000, 0) -- where unused parts wait; far below they'd be destroyed
local FLOOR_REACH = 14 -- studs a casing looks for the floor below
local ALMOST_STILL = 1e-4 -- x the speed of the particles in still()

local tracers: { Tracer } = {}
local casings: { Casing } = {}
local freeTracers: { Streak } = {}
local freeCasings: { Part } = {}
local impacts: { Impact } = {}
local nextImpact = 1
local impactsUntil: { number } = {}
local lights: { { light: PointLight, startedAt: number } } = {}
local stills: { () -> () } = {} -- take away what still() shows
local flinches: { [Model]: Flinch } = {}
local folder: Folder? = nil
local anchor: Part? = nil

-- For BulkMoveTo, used again every frame.
local moving: { BasePart } = {}
local goals: { CFrame } = {}

-- 2 = close, 1 = far, 0 = too far for anything.
function Effects.detail(point: Vector3): number
	local camera = workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - point).Magnitude else math.huge
	return if distance <= Quality.Near then 2 elseif distance <= Quality.Far then 1 else 0
end

local function home(): Folder
	if not folder or not (folder :: Folder).Parent then
		local new = Instance.new("Folder")
		new.Name = "GunEffects"
		new.Parent = workspace
		folder = new
	end
	return folder :: Folder
end

local function makePart(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = AWAY
	part.Parent = home()
	return part
end

-- An invisible part at the middle of the world, for everything that hangs on a place.
local function getAnchor(): Part
	if not anchor or not (anchor :: Part).Parent then
		local part = makePart()
		part.Name = "Impacts"
		part.Size = Vector3.one * 0.1
		part.Transparency = 1
		part.CFrame = CFrame.identity
		anchor = part
		-- What hung on the last one is gone with it.
		impacts, nextImpact = {}, 1
		table.clear(tracers)
		table.clear(freeTracers)
	end
	return anchor :: Part
end

-- How far along its way the end and the tip of a streak are, `age` seconds after the
-- shot. 0 to 1. `seconds` = until all of it is gone.
function Effects.streakAt(age: number, seconds: number): (number, number)
	local look = E.Tracer
	local tip = math.min(look.First + (1 - look.First) * age / look.Arrive, 1)
	local tail = 1 - (1 - math.clamp(age / seconds, 0, 1)) ^ 3
	return tail, tip
end

-- The light of a flash fades until it's gone.
local function lightAt(age: number): number
	return E.Flash.LightBrightness * math.clamp(1 - age / E.Flash.LightTime, 0, 1)
end

local function drawTracer(tracer: Tracer, age: number)
	local look = E.Tracer
	local tail, tip = Effects.streakAt(age, tracer.seconds)
	local streak = tracer.streak
	streak.tail.Position = tracer.from + tracer.way * tail
	streak.tip.Position = tracer.from + tracer.way * tip
	local function colorAt(share: number): Color3
		return look.Near:Lerp(look.Far, math.min(share / look.First, 1))
	end
	local function widthAt(share: number): number
		return tracer.width * (1 + (tracer.tipWidth - 1) * share)
	end
	streak.beam.Color = ColorSequence.new(colorAt(tail), colorAt(tip))
	streak.beam.Width0, streak.beam.Width1 = widthAt(tail), widthAt(tip)
end

local function step()
	local now = os.clock()
	local count = 0
	local function move(part: BasePart, goal: CFrame)
		count += 1
		moving[count], goals[count] = part, goal
	end

	for i = #tracers, 1, -1 do
		local tracer = tracers[i]
		local age = tracer.held or now - tracer.startedAt
		if age >= tracer.seconds and not tracer.held then
			table.remove(tracers, i)
			tracer.streak.beam.Enabled = false
			table.insert(freeTracers, tracer.streak)
		else
			drawTracer(tracer, age)
		end
	end
	for i = #casings, 1, -1 do
		local casing = casings[i]
		local t = now - casing.startedAt
		if t >= E.Casing.Life then
			table.remove(casings, i)
			table.insert(freeCasings, casing.part)
			move(casing.part, AWAY)
		else
			local turning = math.min(t, casing.fall.restsAt)
			local spin = casing.spin * turning
			move(
				casing.part,
				CFrame.new(Effects.fallAt(casing.fall, t)) * casing.turn * CFrame.Angles(spin.X, spin.Y, spin.Z)
			)
		end
	end
	if count > 0 then
		for i = #moving, count + 1, -1 do
			moving[i], goals[i] = nil :: any, nil :: any
		end
		workspace:BulkMoveTo(moving, goals, Enum.BulkMoveMode.FireCFrameChanged)
	end

	for i = #lights, 1, -1 do
		local brightness = lightAt(now - lights[i].startedAt)
		lights[i].light.Brightness = brightness
		if brightness <= 0 then
			lights[i].light.Enabled = false
			table.remove(lights, i)
		end
	end
	if #tracers == 0 and #casings == 0 and #lights == 0 then
		Loop.remove("Render", "Effects")
	end
end

local function run()
	Loop.add("Render", "Effects", step)
end

local function makeStreak(): Streak
	local home = getAnchor()
	local tail, tip = Instance.new("Attachment"), Instance.new("Attachment")
	tail.Parent, tip.Parent = home, home
	local beam = Instance.new("Beam")
	beam.Name = "Tracer"
	beam.Attachment0, beam.Attachment1 = tail, tip
	beam.FaceCamera = true
	beam.Segments = 1
	beam.LightInfluence = 0
	beam.LightEmission = 1
	beam.Brightness = E.Tracer.Brightness
	beam.Transparency = NumberSequence.new(E.Tracer.Transparency)
	beam.Parent = home
	return { beam = beam, tail = tail, tip = tip }
end

-- A streak from the muzzle to where the shot went, most of the way long at once and gone a
-- moment later.
function Effects.tracer(from: Vector3, to: Vector3, gun: Config.Gun, held: number?)
	local look = if gun.Pellets > 1 then E.Pellet else E.Tracer
	if not Quality.On.Tracers or (to - from).Magnitude < look.MinDistance then
		return
	end
	getAnchor()
	local streak: Streak
	if #tracers >= Quality.Max.Tracers then
		streak = (table.remove(tracers, 1) :: Tracer).streak
	else
		streak = table.remove(freeTracers) or makeStreak()
	end
	local tracer: Tracer = {
		streak = streak,
		from = from,
		way = to - from,
		width = gun.Fx.TracerWidth,
		tipWidth = look.TipWidth,
		seconds = look.Seconds,
		startedAt = os.clock(),
		held = held,
	}
	drawTracer(tracer, held or 0) -- at once
	streak.beam.Enabled = true
	table.insert(tracers, tracer)
	run()
end

local function sequence(from: number, to: number): NumberSequence
	return NumberSequence.new(from, to)
end

-- The flash, smoke and light of one gun. Everything on `muzzle` goes with the gun.
function Effects.barrel(muzzle: Instance): Barrel
	local look = E.Flash
	local barrel: Barrel = { flashes = {}, fills = {}, size = -1, smoke = nil, light = Instance.new("PointLight") }
	for _, name in look.Textures do
		local texture = VfxPool.pick({ name })
		if texture then
			local flash = Instance.new("ParticleEmitter")
			flash.Name = "Flash"
			flash.Enabled = false
			flash.Texture = texture.Id
			flash.Color = ColorSequence.new(look.Tint)
			flash.Brightness = look.Brightness
			flash.LightInfluence = 0
			flash.LightEmission = 0.6
			flash.Lifetime = NumberRange.new(look.Time)
			flash.Speed = NumberRange.new(0)
			flash.Rotation = NumberRange.new(0, 360)
			flash.Transparency = sequence(look.Transparency, 1)
			flash.LockedToPart = true
			flash.ZOffset = 0.2
			flash.Parent = muzzle
			table.insert(barrel.flashes, flash)
			table.insert(barrel.fills, texture.Fill)
		end
	end
	local haze = E.Smoke
	local texture = VfxPool.pick(haze.Textures)
	if texture then
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "Smoke"
		smoke.Enabled = false
		smoke.Texture = texture.Id
		smoke.Color = ColorSequence.new(haze.Tint)
		smoke.LightInfluence = 1
		smoke.Lifetime = NumberRange.new(haze.Time * 0.7, haze.Time)
		smoke.Speed = NumberRange.new(0.4, 1.2)
		smoke.SpreadAngle = Vector2.new(25, 25)
		smoke.Acceleration = Vector3.new(0, 2, 0)
		smoke.Rotation = NumberRange.new(0, 360)
		smoke.RotSpeed = NumberRange.new(-40, 40)
		smoke.Size = sequence(haze.StartSize / texture.Fill, haze.EndSize / texture.Fill)
		smoke.Transparency = sequence(haze.Transparency, 1)
		smoke.Parent = muzzle
		barrel.smoke = smoke
	end
	local light = barrel.light
	light.Name = "FlashLight"
	light.Color = look.LightColor
	light.Range = look.LightRange
	light.Brightness = look.LightBrightness
	light.Shadows = false
	light.Enabled = false
	light.Parent = muzzle
	return barrel
end

local function sizeFlash(barrel: Barrel, size: number)
	if barrel.size == size then
		return
	end
	barrel.size = size
	for i, flash in barrel.flashes do
		local middle = size / barrel.fills[i] -- the picture has an empty margin
		local vary = middle * E.Flash.Vary
		flash.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, middle, vary),
			NumberSequenceKeypoint.new(1, middle, vary),
		})
	end
end

-- `size` in studs across. A different size and turn every time.
function Effects.flash(barrel: Barrel, size: number, detail: number)
	if Quality.On.Flash and #barrel.flashes > 0 and size > 0 then
		sizeFlash(barrel, size)
		barrel.flashes[math.random(#barrel.flashes)]:Emit(1)
	end
	if Quality.On.Light and detail == 2 then
		local now = os.clock()
		barrel.light.Brightness = lightAt(0)
		barrel.light.Enabled = true
		for _, lit in lights do
			if lit.light == barrel.light then
				lit.startedAt = now
				return
			end
		end
		if #lights >= Quality.Max.Lights then
			(table.remove(lights, 1) :: any).light.Enabled = false
		end
		table.insert(lights, { light = barrel.light, startedAt = now })
		run()
	end
end

-- Out of the barrel after a longer burst.
function Effects.smoke(barrel: Barrel)
	if Quality.On.Smoke and barrel.smoke then
		barrel.smoke:Emit(E.Smoke.Count)
	end
end

-- How a casing that starts here flies, lands on `floor` (nil = nothing there) and
-- bounces once.
function Effects.fall(from: Vector3, velocity: Vector3, gravity: number, floor: number?): Fall
	local landsAt, restsAt = math.huge, math.huge
	if floor and from.Y > floor then
		local up = velocity.Y
		landsAt = (up + math.sqrt(up * up + 2 * gravity * (from.Y - floor))) / gravity
		local back = (gravity * landsAt - up) * E.Casing.Bounce
		restsAt = landsAt + 2 * back / gravity
	end
	return {
		from = from,
		velocity = velocity,
		gravity = gravity,
		landsAt = landsAt,
		restsAt = restsAt,
		floor = floor or 0,
	}
end

function Effects.fallAt(fall: Fall, t: number): Vector3
	local flat = fall.velocity * Vector3.new(1, 0, 1)
	if t <= fall.landsAt then
		local up = fall.velocity.Y * t - fall.gravity * t * t / 2
		return fall.from + flat * t + Vector3.new(0, up, 0)
	end
	local after = math.min(t, fall.restsAt) - fall.landsAt
	local back = (fall.restsAt - fall.landsAt) * fall.gravity / 2
	local at = fall.from + flat * (fall.landsAt + after * E.Casing.Bounce)
	return Vector3.new(at.X, fall.floor + back * after - fall.gravity * after * after / 2, at.Z)
end

-- Out of the gun to the right, and down. `from` is the gun's place at its Eject, `owner`
-- the body it belongs to.
function Effects.casing(from: CFrame, gun: Config.Gun, owner: Model)
	local look = E.Casing
	if not Quality.On.Casings then
		return
	end
	local part: Part
	if #casings >= Quality.Max.Casings then
		part = (table.remove(casings, 1) :: Casing).part
	else
		part = table.remove(freeCasings) or makePart()
	end
	local shell = gun.Reload == "Shell"
	part.Size = if shell then look.ShellSize else look.Size
	part.Color = if shell then look.ShellColor else look.Color
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = 0
	part.CFrame = from
	local vary = 0.8 + math.random() * 0.4
	local velocity = (from.RightVector * look.Side + Vector3.yAxis * look.Up + from.LookVector * (math.random() - 0.7) * 3)
		* vary
	local below = GunRay.caster(owner)(from.Position, Vector3.new(0, -FLOOR_REACH, 0))
	table.insert(casings, {
		part = part,
		fall = Effects.fall(from.Position, velocity, workspace.Gravity, if below then below.Position.Y + 0.05 else nil),
		turn = from.Rotation,
		spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 40,
		startedAt = os.clock(),
	})
	run()
end

local function puffer(place: Attachment, look: Puff, name: string): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Enabled = false
	local texture = VfxPool.pick(look.Textures)
	local fill = 1
	if texture then
		emitter.Texture = texture.Id
		fill = texture.Fill
	end
	emitter.Color = ColorSequence.new(look.Tint)
	emitter.LightInfluence = look.LightInfluence
	emitter.Lifetime = NumberRange.new(look.Time * 0.9, look.Time)
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Speed = NumberRange.new(look.Speed * 0.5, look.Speed * 1.5)
	emitter.SpreadAngle = Vector2.new(30, 30)
	emitter.Drag = 4
	emitter.Rotation = NumberRange.new(0, 360)
	-- Grows first, then only fades.
	local grown = math.clamp(look.Grow / look.Time, 0.01, 1)
	local first, last = look.StartSize / fill, look.EndSize / fill
	emitter.Size = if grown == 1
		then NumberSequence.new(first, last)
		else NumberSequence.new({
			NumberSequenceKeypoint.new(0, first),
			NumberSequenceKeypoint.new(grown, last),
			NumberSequenceKeypoint.new(1, last),
		})
	emitter.Transparency = if grown == 1
		then sequence(look.Transparency, 1)
		else NumberSequence.new({
			NumberSequenceKeypoint.new(0, look.Transparency),
			NumberSequenceKeypoint.new(grown, look.Transparency),
			NumberSequenceKeypoint.new(1, 1),
		})
	emitter.Parent = place
	return emitter
end

local function puff(at: Vector3, towards: Vector3, kind: "Wall" | "Pellet" | "Blood")
	local home = getAnchor()
	local impact = impacts[nextImpact]
	if not impact then
		local place = Instance.new("Attachment")
		place.Parent = home
		impact = {
			place = place,
			wall = puffer(place, E.Wall, "Wall"),
			blood = puffer(place, E.Blood, "Blood"),
			pellet = puffer(place, E.Pellet.Wall, "Pellet"),
		}
		impacts[nextImpact] = impact
	end
	local look: Puff = if kind == "Blood" then E.Blood elseif kind == "Pellet" then E.Pellet.Wall else E.Wall
	impactsUntil[nextImpact] = os.clock() + look.Time
	nextImpact = nextImpact % Quality.Max.Impacts + 1
	impact.place.CFrame = CFrame.lookAlong(at - towards * 0.15, -towards)
	local emitter = if kind == "Blood" then impact.blood elseif kind == "Pellet" then impact.pellet else impact.wall
	emitter:Emit(look.Count)
end

-- One moment of a shot, `age` seconds after it, that stays until this is called again;
-- without a barrel nothing is left of it. For the test panel's pictures.
function Effects.still(barrel: Barrel?, gun: Config.Gun?, from: Vector3?, to: Vector3?, age: number)
	for _, remove in stills do
		remove()
	end
	table.clear(stills)
	if not (barrel and gun and from and to) then
		return
	end
	if age < (if gun.Pellets > 1 then E.Pellet.Seconds else E.Tracer.Seconds) then
		Effects.tracer(from, to, gun, age)
		table.insert(stills, function()
			for _, tracer in tracers do
				tracer.held = nil -- which ends it
			end
		end)
	end
	local flash = barrel.flashes[1]
	if flash and age < E.Flash.Time then
		sizeFlash(barrel, gun.Fx.Flash)
		flash.TimeScale = ALMOST_STILL
		flash:Emit(1)
		table.insert(stills, function()
			flash:Clear()
			flash.TimeScale = 1
		end)
	end
	if age < E.Flash.LightTime then
		barrel.light.Brightness = lightAt(age)
		barrel.light.Enabled = true
		table.insert(stills, function()
			barrel.light.Enabled = false
		end)
	end
	if age > E.Tracer.Arrive then
		local place = Instance.new("Attachment")
		place.CFrame = CFrame.new(to)
		place.Parent = getAnchor()
		local look = table.clone(E.Blood)
		local size = look.StartSize + (look.EndSize - look.StartSize) * math.min(age / look.Grow, 1)
		look.StartSize, look.EndSize = size, size
		local blood = puffer(place, look, "Still")
		blood.TimeScale = ALMOST_STILL
		blood:Emit(1)
		table.insert(stills, function()
			place:Destroy()
		end)
	end
end

-- Where one shot's pellets ended: a streak to each, and up close a puff.
function Effects.ends(from: Vector3, ends: { Vector3 }, onBody: { boolean }, gun: Config.Gun)
	local detail = Effects.detail(from)
	if detail == 0 then
		return
	end
	local streaks = Quality.PerShot.Tracers
	local close = detail == 2 and Quality.On.Impacts
	local puffs = {
		[true] = if close then Quality.PerShot.Bodies else 0,
		[false] = if close then Quality.PerShot.Walls else 0,
	}
	local onWall: "Pellet" | "Wall" = if gun.Pellets > 1 then "Pellet" else "Wall"
	-- What hit someone first.
	for _, body in { true, false } do
		for i, at in ends do
			if (onBody[i] == true) ~= body then
				continue
			end
			if streaks > 0 then
				streaks -= 1
				Effects.tracer(from, at, gun)
			end
			local offset = at - from
			if puffs[body] > 0 and offset.Magnitude > 0.01 and (body or offset.Magnitude < gun.Range - 1) then
				puffs[body] -= 1
				puff(at, offset.Unit, if body then "Blood" else onWall)
			end
		end
	end
end

local joints: { [Model]: any } = setmetatable({}, { __mode = "k" }) :: any

-- What a hit moves: the lowest bone of a monster's back, or an R6 body's waist.
local function jointToMove(model: Model): any
	local known = joints[model]
	if known and known.Parent then
		return known
	end
	local found: any = nil
	for _, object in model:GetDescendants() do
		if object:IsA("Bone") then
			local name = string.lower(object.Name)
			if string.find(name, "spine", 1, true) or string.find(name, "chest", 1, true) then
				found = object
				break
			end
		elseif object:IsA("Motor6D") and object.Name == "Neck" and not found then
			found = object
		end
	end
	joints[model] = found
	return found
end

local function restore(flinch: Flinch)
	if flinch.joint.Parent and flinch.joint.Transform == flinch.set then
		flinch.joint.Transform = flinch.base
	end
end

-- After the animations. Theirs is taken fresh each frame, so nothing adds up.
local function stepFlinches()
	local now = os.clock()
	for model, flinch in flinches do
		local t = (now - flinch.startedAt) / E.Flinch.Seconds
		if t >= 1 or not flinch.joint.Parent then
			restore(flinch)
			flinches[model] = nil
			continue
		end
		local current = flinch.joint.Transform
		if current ~= flinch.set then
			flinch.base = current
		end
		local angle = flinch.angle * (1 - t) * (1 - t)
		flinch.joint.Transform = flinch.base * CFrame.fromAxisAngle(flinch.axis, angle)
		flinch.set = flinch.joint.Transform
	end
	if next(flinches) == nil then
		Loop.remove("Pose", "Flinch")
	end
end

-- The body jerks away from the shot for a moment, only on this screen.
function Effects.flinch(model: Model, direction: Vector3, head: boolean)
	if not Quality.On.Impacts then
		return
	end
	local joint = jointToMove(model)
	if not joint then
		return
	end
	local last = flinches[model]
	local base = joint.Transform
	if last and last.joint == joint and base == last.set then
		base = last.base
	end
	local frame: CFrame
	if joint:IsA("Bone") then
		frame = joint.TransformedWorldCFrame
	elseif joint.Part1 then
		frame = joint.Part1.CFrame * joint.C1
	else
		return
	end
	local side = Vector3.yAxis:Cross(direction)
	if side.Magnitude < 0.05 then
		return -- from straight above or below
	end
	flinches[model] = {
		joint = joint,
		base = base,
		set = joint.Transform,
		axis = frame:VectorToObjectSpace(side.Unit).Unit,
		angle = math.rad(if head then E.Flinch.HeadDegrees else E.Flinch.Degrees),
		startedAt = os.clock(),
	}
	Loop.add("Pose", "Flinch", stepFlinches)
end

-- One of GunConfig's sounds; "" or nil = none. `at` = where, nil for our own gun, which
-- is just as loud whatever the camera does.
function Effects.sound(id: string?, at: Vector3?)
	local look = E.Sound
	SoundPool.play(id, {
		volume = look.Quiet,
		pitch = 1,
		vary = look.PitchVary,
		distance = look.QuietDistance,
		at = at,
	})
end

function Effects.shotSound(gun: Config.Gun, at: Vector3?)
	local look = E.Sound
	SoundPool.play(gun.Sounds.Fire, {
		volume = look.Volume * gun.Fx.Volume,
		pitch = gun.Fx.Pitch,
		vary = look.PitchVary,
		distance = look.MaxDistance,
		at = at,
	})
end

-- How many effects there are right now, for the test panel.
function Effects.count(): { [string]: number }
	local now = os.clock()
	local puffs = 0
	for _, untilThen in impactsUntil do
		if untilThen > now then
			puffs += 1
		end
	end
	return { tracers = #tracers, casings = #casings, lights = #lights, impacts = puffs, sounds = SoundPool.count() }
end

-- Every gun is away: the parts go too.
function Effects.clear()
	Loop.remove("Render", "Effects")
	Loop.remove("Pose", "Flinch")
	Effects.still(nil, nil, nil, nil, 0)
	for _, flinch in flinches do
		restore(flinch)
	end
	for _, lit in lights do
		lit.light.Enabled = false
	end
	for _, list in { tracers, casings, freeTracers, freeCasings, impacts, impactsUntil, lights, flinches, moving, goals } :: { any } do
		table.clear(list)
	end
	nextImpact = 1
	if folder then
		folder:Destroy()
		folder = nil
	end
	anchor = nil
	SoundPool.trim()
end

return Effects
