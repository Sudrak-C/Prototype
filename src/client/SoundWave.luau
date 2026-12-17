--!strict
-- The sound wave on your screen while a sound attack reaches you: rings from
-- the centre, a little blur and, depending on your role, a pulsing and shaking
-- view. Only looks.
-- The server sets the character attribute "SoundHit" to its strength while
-- you're in the area (server/Combat/SoundWave). Numbers are in
-- shared/VfxConfig.Screen.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local VFX = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VfxConfig"))
local Config = VFX.Screen
local LocalState = require(script.Parent.LocalState)
local VfxPool = require(script.Parent.VfxPool)

type Ring = { image: ImageLabel, fill: number, fadeFrom: number, startedAt: number }

local SoundWave = {}

local STEP = "SoundWave"

local gui: ScreenGui
local rings: { Ring } = {}
local blur: BlurEffect? = nil
local running = false
local target = 0 -- strength it's going to; 0 = not in any area
local shakes = false -- this role's view moves too
local peak = 0 -- target, or the last one while it fades out
local level = 0 -- 0 to 1, eases in and out
local nextRingAt = 0
-- The camera being pulsed and its own field of view, while it runs.
local pulsed: Camera? = nil
local normalFov = 70

local function addRing(now: number)
	local look = Config.Rings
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
	image.Rotation = math.random(0, 359)
	image.Parent = gui
	table.insert(rings, {
		image = image,
		fill = texture.Fill,
		fadeFrom = math.clamp(look.FaintFadeFrom + (look.FadeFrom - look.FaintFadeFrom) * target, 0, 1),
		startedAt = now,
	})
end

local function updateRings(now: number)
	local look = Config.Rings
	if target > 0 and now >= nextRingAt then
		nextRingAt = now + look.Interval
		addRing(now)
	end
	local full = gui.AbsoluteSize.Magnitude * look.EndScale
	for i = #rings, 1, -1 do
		local ring = rings[i]
		local t = (now - ring.startedAt) / look.GrowTime
		if t >= 1 then
			ring.image:Destroy()
			table.remove(rings, i)
		else
			local width = full * t / ring.fill
			ring.image.Size = UDim2.fromOffset(width, width)
			ring.image.ImageTransparency = ring.fadeFrom + (1 - ring.fadeFrom) * t ^ VFX.FadePower
		end
	end
end

local function stop()
	running = false
	RunService:UnbindFromRenderStep(STEP)
	if pulsed then
		pulsed.FieldOfView = normalFov
		pulsed = nil
	end
	if blur then
		blur:Destroy()
		blur = nil
	end
end

-- Runs after Roblox's camera script and CameraLock. They place the camera from
-- scratch every frame, so the shake never adds up or changes where you look.
local function update(dt: number)
	local now = os.clock()
	if target > 0 then
		level = math.min(level + dt / Config.AttackTime, 1)
	else
		level = math.max(level - dt / Config.ReleaseTime, 0)
	end
	updateRings(now)
	if target == 0 and level == 0 and #rings == 0 then
		stop()
		return
	end

	local amount = peak * level
	if blur then
		blur.Size = Config.Blur * amount
	end
	local camera = workspace.CurrentCamera
	if not shakes or not camera or camera ~= pulsed or GuiService.ReducedMotionEnabled then
		return
	end
	camera.FieldOfView = normalFov + math.sin(now * Config.FovPulseRate * 2 * math.pi) * Config.FovPulse * amount
	if camera.CameraType == Enum.CameraType.Custom then
		local t = now * Config.ShakeRate
		-- math.noise stays within about -0.5 to 0.5.
		local x, y, roll = math.noise(t, 0.5) * 2, math.noise(t, 10.5) * 2, math.noise(t, 20.5) * 2
		camera.CFrame *= CFrame.new(x * Config.ShakeOffset * amount, y * Config.ShakeOffset * amount, 0)
			* CFrame.Angles(0, 0, math.rad(roll * Config.ShakeRoll * amount))
	end
end

local function start()
	running = true
	local camera = workspace.CurrentCamera
	pulsed = camera
	if camera then
		normalFov = camera.FieldOfView
	end
	local effect = Instance.new("BlurEffect")
	effect.Name = "SoundWave"
	effect.Size = 0
	effect.Parent = camera
	blur = effect
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 2, update)
end

-- nil = out of the area.
local function setStrength(value: any)
	local role = Config.Roles[LocalState.role()]
	target = if typeof(value) == "number" and role then value * role.Strength else 0
	if target > 0 then
		peak = target
		shakes = role.Shake
		if not running then
			start()
		end
	end
end

function SoundWave.init()
	local player = Players.LocalPlayer
	gui = Instance.new("ScreenGui")
	gui.Name = "SoundWave"
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -9 -- behind the HUD, in front of the Vignette
	gui.Parent = player:WaitForChild("PlayerGui")

	local function watch(char: Model)
		local function changed()
			if player.Character == char then
				setStrength(char:GetAttribute("SoundHit"))
			end
		end
		char:GetAttributeChangedSignal("SoundHit"):Connect(changed)
		changed()
	end
	player.CharacterAdded:Connect(watch)
	if player.Character then
		watch(player.Character)
	end
end

return SoundWave
