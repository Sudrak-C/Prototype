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
type Tracer = { part: Part, line: CFrame, travel: number, speed: number, startedAt: number, length: number }
export type Fall = {
	from: Vector3,
	velocity: Vector3,
	gravity: number,
	landsAt: number, -- seconds; math.huge = nothing below
	restsAt: number, -- the end of the bounce
	floor: number, -- its height
}
type Casing = { part: Part, fall: Fall, turn: CFrame, spin: Vector3, startedAt: number }
type Impact = { place: Attachment, wall: ParticleEmitter, blood: ParticleEmitter }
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

local tracers: { Tracer } = {}
local casings: { Casing } = {}
local freeTracers: { Part } = {}
local freeCasings: { Part } = {}
local impacts: { Impact } = {}
local nextImpact = 1
local impactsUntil: { number } = {}
local lights: { { light: PointLight, offAt: number } } = {}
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

local function step()
	local now = os.clock()
	local count = 0
	local function move(part: BasePart, goal: CFrame)
		count += 1
		moving[count], goals[count] = part, goal
	end

	for i = #tracers, 1, -1 do
		local tracer = tracers[i]
		local done = (now - tracer.startedAt) * tracer.speed
		if done > tracer.travel and now > tracer.startedAt then
			table.remove(tracers, i)
			table.insert(freeTracers, tracer.part)
			move(tracer.part, AWAY)
		else
			move(tracer.part, tracer.line * CFrame.new(0, 0, -math.min(done, tracer.travel) - tracer.length / 2))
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
		if now >= lights[i].offAt then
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

-- A thin streak that flies from the muzzle to where the shot went.
function Effects.tracer(from: Vector3, to: Vector3, gun: Config.Gun)
	local look = E.Tracer
	local distance = (to - from).Magnitude
	if not Quality.On.Tracers or distance < look.MinDistance then
		return
	end
	local part: Part
	if #tracers >= Quality.Max.Tracers then
		part = (table.remove(tracers, 1) :: Tracer).part
	else
		part = table.remove(freeTracers) or makePart()
	end
	local width = gun.Fx.TracerWidth
	local length = math.min(look.Length, distance)
	part.Size = Vector3.new(width, width, length)
	part.Color = look.Color
	part.Material = Enum.Material.Neon
	part.Transparency = look.Transparency
	local line = CFrame.lookAt(from, to)
	part.CFrame = line * CFrame.new(0, 0, -length / 2) -- at once
	table.insert(tracers, {
		part = part,
		line = line,
		travel = distance - length,
		speed = gun.Fx.TracerSpeed,
		startedAt = os.clock(),
		length = length,
	})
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

-- `size` in studs across. A different picture, size and turn every time.
function Effects.flash(barrel: Barrel, size: number, detail: number)
	if Quality.On.Flash and #barrel.flashes > 0 and size > 0 then
		if barrel.size ~= size then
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
		barrel.flashes[math.random(#barrel.flashes)]:Emit(1)
	end
	if Quality.On.Light and detail == 2 then
		local offAt = os.clock() + E.Flash.LightTime
		for _, lit in lights do
			if lit.light == barrel.light then
				lit.offAt = offAt
				return
			end
		end
		if #lights >= Quality.Max.Lights then
			(table.remove(lights, 1) :: any).light.Enabled = false
		end
		barrel.light.Enabled = true
		table.insert(lights, { light = barrel.light, offAt = offAt })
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
	emitter.LightInfluence = 1
	emitter.Lifetime = NumberRange.new(look.Time * 0.8, look.Time)
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(30, 30)
	emitter.Drag = 4
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Size = NumberSequence.new(look.StartSize / fill, look.EndSize / fill)
	emitter.Transparency = sequence(look.Transparency, 1)
	emitter.Parent = place
	return emitter
end

local function puff(at: Vector3, towards: Vector3, onBody: boolean)
	if not anchor or not (anchor :: Part).Parent then
		local part = makePart()
		part.Name = "Impacts"
		part.Size = Vector3.one * 0.1
		part.Transparency = 1
		part.CFrame = CFrame.identity
		anchor = part
		impacts, nextImpact = {}, 1
	end
	local impact = impacts[nextImpact]
	if not impact then
		local place = Instance.new("Attachment")
		place.Parent = anchor
		impact = { place = place, wall = puffer(place, E.Wall, "Wall"), blood = puffer(place, E.Blood, "Blood") }
		impacts[nextImpact] = impact
	end
	impactsUntil[nextImpact] = os.clock() + E.Wall.Time
	nextImpact = nextImpact % Quality.Max.Impacts + 1
	impact.place.CFrame = CFrame.lookAlong(at - towards * 0.15, -towards)
	local emitter = if onBody then impact.blood else impact.wall
	emitter:Emit(2)
end

-- Where one shot's pellets ended: streaks to them, and a few puffs.
function Effects.ends(from: Vector3, ends: { Vector3 }, onBody: { boolean }, gun: Config.Gun)
	local detail = Effects.detail(from)
	if detail == 0 then
		return
	end
	local streaks = if detail == 2 then Quality.PerShot.Tracers else 1
	local puffs = if detail == 2 and Quality.On.Impacts then Quality.PerShot.Impacts else 0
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
			if puffs > 0 and offset.Magnitude > 0.01 and (body or offset.Magnitude < gun.Range - 1) then
				puffs -= 1
				puff(at, offset.Unit, body)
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
