--!strict
-- The sound wave on your screen when a sound attack reaches you: rings from the
-- centre, a pulsing and shaking view, and a little blur. Only looks.
-- The server sets the character attribute "SoundHit" (server/Combat/SoundWave);
-- strengths are in SoundWaveConfig and the ability's own Distortion table.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SoundWaveConfig"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local Types = require(Shared:WaitForChild("CombatTypes"))

type Ring = { frame: Frame, startedAt: number }
type Wave = { settings: Types.DistortionDef, startedAt: number, made: number }

local SoundWave = {}

local STEP = "SoundWave"
local REFERENCE_HEIGHT = 720 -- Rings.Thickness is for this screen height

local gui: ScreenGui
local waves: { Wave } = {}
local rings: { Ring } = {}
local blur: BlurEffect? = nil
-- The camera being pulsed and its own field of view, while a wave runs.
local pulsed: Camera? = nil
local normalFov = 70

local function addRing(wave: Wave, startedAt: number)
	local look = Config.Rings
	local intensity = wave.settings.Intensity
	local thickness = math.max(look.MinThickness, look.Thickness * intensity) * gui.AbsoluteSize.Y / REFERENCE_HEIGHT

	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(0, 0)
	frame.BackgroundTransparency = 1
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = frame
	local line = Instance.new("UIStroke")
	line.Thickness = thickness
	line.Color = look.Colors[wave.made % #look.Colors + 1]
	line.Transparency = look.FaintTransparency + (look.Transparency - look.FaintTransparency) * intensity
	line.Parent = frame
	frame.Parent = gui

	wave.made += 1
	table.insert(rings, { frame = frame, startedAt = startedAt })
end

local function updateRings(now: number)
	local look = Config.Rings
	for _, wave in waves do
		-- The last ring still reaches the corners before the effect is over.
		local lastAt = math.max(0, wave.settings.Duration - look.GrowTime)
		local due = wave.made * look.Interval
		if due <= lastAt and now - wave.startedAt >= due then
			addRing(wave, now)
		end
	end
	local full = gui.AbsoluteSize.Magnitude -- the corners
	for i = #rings, 1, -1 do
		local ring = rings[i]
		local t = (now - ring.startedAt) / look.GrowTime
		if t >= 1 then
			ring.frame:Destroy()
			table.remove(rings, i)
		else
			ring.frame.Size = UDim2.fromOffset(full * t, full * t)
		end
	end
end

-- How strong the wobble is right now: the strongest wave counts.
local function strength(now: number): number
	local most = 0
	for _, wave in waves do
		local age = now - wave.startedAt
		local rise = math.min(age / Config.AttackTime, 1)
		local fall = math.clamp(1 - age / wave.settings.Duration, 0, 1)
		most = math.max(most, wave.settings.Intensity * rise * fall)
	end
	return most
end

local function stop()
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
local function update()
	local now = os.clock()
	for i = #waves, 1, -1 do
		if now - waves[i].startedAt >= waves[i].settings.Duration then
			table.remove(waves, i)
		end
	end
	updateRings(now)
	if #waves == 0 and #rings == 0 then
		stop()
		return
	end

	local amount = strength(now)
	if blur then
		blur.Size = Config.Blur * amount
	end
	local camera = workspace.CurrentCamera
	if not camera or camera ~= pulsed or GuiService.ReducedMotionEnabled then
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

local function play(settings: Types.DistortionDef)
	local running = #waves > 0 or #rings > 0
	table.insert(waves, { settings = settings, startedAt = os.clock(), made = 0 })
	if running then
		return
	end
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

local function onHit(value: any)
	if typeof(value) ~= "string" then
		return
	end
	local parts = string.split(value, "/")
	local def = Registry.find(parts[1])
	local ability = def and (def.Abilities :: any)[parts[2]]
	if ability and ability.Distortion then
		play(ability.Distortion)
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
		char:GetAttributeChangedSignal("SoundHit"):Connect(function()
			onHit(char:GetAttribute("SoundHit"))
		end)
	end
	player.CharacterAdded:Connect(watch)
	if player.Character then
		watch(player.Character)
	end
end

return SoundWave
