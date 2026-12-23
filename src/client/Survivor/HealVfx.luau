--!strict
-- When anyone finishes a bandage or a medkit: green crosses burst out of their
-- torso and one ring grows around it, facing the camera. Both follow the body.
-- For the healed player the edges of the screen flash as well.

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SurvivorUiConfig"))
local Vignette = require(script.Parent.Parent.Vignette)

local H = Config.Heal
local TORSOS = { "UpperTorso", "Torso", "HumanoidRootPart" }

local HealVfx = {}

local function emitter(parent: Instance, name: string, texture: string): ParticleEmitter
	local new = Instance.new("ParticleEmitter")
	new.Name = name
	new.Enabled = false -- only Emit()
	new.Texture = texture
	new.Color = ColorSequence.new(H.Color)
	new.LightEmission = H.LightEmission
	new.LightInfluence = H.LightInfluence
	new.LockedToPart = true
	new.Orientation = Enum.ParticleOrientation.FacingCamera
	new.Parent = parent
	return new
end

local function play(char: Model, itemId: string)
	local torso: Instance? = nil
	for _, name in TORSOS do
		torso = torso or char:FindFirstChild(name)
	end
	if not torso then
		return -- streamed out
	end
	local burst = H.Burst[itemId] or { Count = 1, Size = 1, Speed = 1 }
	local at = Instance.new("Attachment")
	at.Name = "HealVfx"
	at.Parent = torso

	local C = H.Crosses
	local crosses = emitter(at, "Crosses", C.Texture)
	crosses.Size = NumberSequence.new(C.Size * burst.Size)
	crosses.Speed = NumberRange.new(C.Speed.Min * burst.Speed, C.Speed.Max * burst.Speed)
	crosses.SpreadAngle = Vector2.new(180, 180) -- every direction
	crosses.Drag = C.Drag
	crosses.Acceleration = Vector3.new(0, C.Rise, 0)
	crosses.Lifetime = C.Lifetime
	crosses.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(C.FadeFrom, 0),
		NumberSequenceKeypoint.new(1, 1),
	})

	local R = H.Ring
	local ring = emitter(at, "Ring", R.Texture)
	ring.Size = NumberSequence.new(R.StartSize, R.EndSize)
	ring.Speed = NumberRange.new(0)
	ring.Lifetime = NumberRange.new(R.Seconds)
	ring.Transparency = NumberSequence.new(R.Transparency, 1)
	ring.ZOffset = R.ZOffset

	crosses:Emit(math.round(C.Count * burst.Count))
	ring:Emit(1)
	Debris:AddItem(at, math.max(C.Lifetime.Max, R.Seconds) + 0.5)
end

function HealVfx.init()
	local effects = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Effects") :: RemoteEvent
	effects.OnClientEvent:Connect(function(action: string, char: Model?, itemId: string)
		if action ~= "Healed" or not char then
			return
		end
		play(char, itemId)
		if char == Players.LocalPlayer.Character then
			Vignette.flash(Config.HealFlash)
		end
	end)

	-- So the first heal shows them.
	task.spawn(function()
		local images: { Instance } = {}
		for _, texture in { H.Crosses.Texture, H.Ring.Texture, Config.Perks.Image } do
			local image = Instance.new("ImageLabel")
			image.Image = texture
			table.insert(images, image)
		end
		pcall(ContentProvider.PreloadAsync, ContentProvider, images)
		for _, image in images do
			image:Destroy()
		end
	end)
end

return HealVfx
