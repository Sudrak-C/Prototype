--!strict
-- What a shot looks and sounds like, for the shooter at once and for everyone else when
-- the server says so: the tracer, the flash with a short light, the casing, and puffs on
-- walls and on Hunters. Only our own textures (VfxConfig), drawn by VfxPool; tracers and
-- casings are parts that are used again. The numbers are in GunConfig.Effects.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GunConfig"))
local VfxPool = require(script.Parent.Parent.VfxPool)

local E = Config.Effects

type Mover = { part: Part, startedAt: number, seconds: number, pose: (elapsed: number) -> CFrame }
type Puff = typeof(E.Wall)

local Effects = {}

local tracers: { Mover } = {}
local casings: { Mover } = {}
local free: { Part } = {}

local AWAY = CFrame.new(0, -5000, 0) -- where unused parts wait
local MAX_FREE = 30

local function isNear(point: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - point).Magnitude <= E.MaxDistance
end

local function take(): Part
	local part = table.remove(free)
	if part and part.Parent then
		return part
	end
	return VfxPool.makePart()
end

local function release(part: Part)
	if #free >= MAX_FREE then
		part:Destroy()
		return
	end
	part.CFrame = AWAY
	part.Transparency = 1
	table.insert(free, part)
end

local function step(list: { Mover }, now: number)
	for i = #list, 1, -1 do
		local mover = list[i]
		local elapsed = now - mover.startedAt
		if elapsed >= mover.seconds then
			list[i] = list[#list]
			list[#list] = nil
			release(mover.part)
		else
			mover.part.CFrame = mover.pose(elapsed)
		end
	end
end

local function add(list: { Mover }, part: Part, seconds: number, pose: (elapsed: number) -> CFrame)
	part.CFrame = pose(0)
	table.insert(list, { part = part, startedAt = os.clock(), seconds = seconds, pose = pose })
end

-- A thin streak that flies from the muzzle to where the shot went.
function Effects.tracer(from: Vector3, to: Vector3)
	local look = E.Tracer
	local distance = (to - from).Magnitude
	if distance < look.MinDistance or not isNear(from) then
		return
	end
	local length = math.min(look.Length, distance)
	local part = take()
	part.Size = Vector3.new(look.Width, look.Width, length)
	part.Color = look.Color
	part.Material = Enum.Material.Neon
	part.Transparency = look.Transparency
	local line = CFrame.lookAt(from, to)
	local travel = distance - length
	add(tracers, part, math.max(travel / look.Speed, 1 / 60), function(elapsed)
		return line * CFrame.new(0, 0, -math.min(elapsed * look.Speed, travel) - length / 2)
	end)
end

-- At the muzzle, and stays with it. `root` is the gun's Root part, `muzzle` from there.
function Effects.flash(root: BasePart, muzzle: Vector3, gun: Config.Gun)
	local look = E.Flash
	if not isNear(root.Position) then
		return
	end
	local texture = VfxPool.pick(look.Textures)
	if texture then
		local size = if gun.Pellets > 1 then look.PelletSize else look.Size
		local roll = CFrame.Angles(0, 0, math.random() * math.pi * 2)
		VfxPool.plane(texture, look.Time, function(t)
			local at = root.CFrame:PointToWorldSpace(muzzle)
			local camera = workspace.CurrentCamera
			local eye = if camera then camera.CFrame.Position else at + Vector3.zAxis
			if (eye - at).Magnitude < 0.01 then
				eye = at + Vector3.zAxis
			end
			return CFrame.lookAt(at, eye) * roll, size * (0.7 + 0.3 * t), look.Transparency + (1 - look.Transparency) * t * t
		end, look.Tint)
	end

	local light = root:FindFirstChild("FlashLight", true) :: PointLight?
	if not light then
		local attachment = root:FindFirstChild("Muzzle")
		local new = Instance.new("PointLight")
		new.Name = "FlashLight"
		new.Color = look.LightColor
		new.Range = look.LightRange
		new.Brightness = look.LightBrightness
		new.Shadows = false
		new.Enabled = false
		new.Parent = if attachment then attachment else root
		light = new
	end
	local shown = light :: PointLight
	shown.Enabled = true
	local id = ((root:GetAttribute("Flashes") :: number?) or 0) + 1
	root:SetAttribute("Flashes", id)
	task.delay(look.LightTime, function()
		if root:GetAttribute("Flashes") == id then
			shown.Enabled = false
		end
	end)
end

-- Out of the gun to the right, and down. `from` is the gun's place at its Eject.
function Effects.casing(from: CFrame, gun: Config.Gun)
	local look = E.Casing
	if not isNear(from.Position) then
		return
	end
	if #casings >= look.Max then
		release(table.remove(casings, 1).part)
	end
	local shell = gun.Reload == "Shell"
	local part = take()
	part.Size = if shell then look.ShellSize else look.Size
	part.Color = if shell then look.ShellColor else look.Color
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = 0
	local vary = 0.8 + math.random() * 0.4
	local velocity = (from.RightVector * look.Side + Vector3.yAxis * look.Up + from.LookVector * (math.random() - 0.7) * 3) * vary
	local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 40
	add(casings, part, look.Life, function(t)
		local at = from.Position + velocity * t - Vector3.new(0, workspace.Gravity * t * t / 2, 0)
		return CFrame.new(at) * from.Rotation * CFrame.Angles(spin.X * t, spin.Y * t, spin.Z * t)
	end)
end

local function puff(at: Vector3, towards: Vector3, look: Puff)
	local texture = VfxPool.pick(look.Textures)
	if not (texture and isNear(at)) then
		return
	end
	local roll = CFrame.Angles(0, 0, math.random() * math.pi * 2)
	local drift = -towards * 1.2 + Vector3.new(0, 0.5, 0)
	VfxPool.plane(texture, look.Time, function(t)
		local open = 1 - (1 - t) * (1 - t) -- bursts, then slows down
		local place = at - towards * 0.15 + drift * open * 0.5
		local camera = workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else place - towards
		if (eye - place).Magnitude < 0.01 then
			eye = place + Vector3.zAxis
		end
		local size = look.StartSize + (look.EndSize - look.StartSize) * open
		return CFrame.lookAt(place, eye) * roll, size, look.Transparency + (1 - look.Transparency) * t * t
	end, look.Tint)
end

-- Where one shot's pellets ended: streaks to them, and a few puffs.
function Effects.ends(from: Vector3, ends: { Vector3 }, onBody: { boolean }, range: number)
	local walls, bodies = 0, 0
	for i, at in ends do
		Effects.tracer(from, at)
		local offset = at - from
		local towards = if offset.Magnitude > 0.01 then offset.Unit else -Vector3.zAxis
		if onBody[i] then
			if bodies < E.Blood.Max then
				bodies += 1
				puff(at, towards, E.Blood)
			end
		elseif offset.Magnitude < range - 1 and walls < E.Wall.Max then
			walls += 1
			puff(at, towards, E.Wall)
		end
	end
end

-- One of GunConfig's sounds at this part; "" or nil = none. `quiet` = not a shot.
function Effects.sound(part: BasePart, id: string?, quiet: boolean)
	if not id or id == "" then
		return
	end
	local look = E.Sound
	local sound = Instance.new("Sound")
	sound.Name = "GunSound"
	sound.SoundId = id
	sound.Volume = if quiet then look.Quiet else look.Volume
	sound.RollOffMaxDistance = if quiet then look.QuietDistance else look.MaxDistance
	sound.PlaybackSpeed = 1 + (math.random() * 2 - 1) * look.PitchVary
	sound.Parent = part
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(8, sound.Destroy, sound) -- in case it never loads
	sound:Play()
end

function Effects.init()
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		step(tracers, now)
		step(casings, now)
	end)
end

return Effects
