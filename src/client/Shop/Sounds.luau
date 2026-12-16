--!strict
-- The shop's sounds (ShopUiConfig.Sounds). Blank ids are skipped.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShopUiConfig"))

local Sounds = {}

local players: { [string]: AudioPlayer } = {}

-- Call once.
function Sounds.init()
	local folder = Instance.new("Folder")
	folder.Name = "ShopSounds"
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = folder
	for name, settings in Ui.Sounds do
		if settings.Id ~= "" then
			local audio = Instance.new("AudioPlayer")
			audio.Name = name
			audio.Asset = settings.Id
			audio.Volume = settings.Volume
			audio.PlaybackSpeed = settings.PlaybackSpeed
			audio.Parent = folder
			local wire = Instance.new("Wire")
			wire.SourceInstance = audio
			wire.TargetInstance = output
			wire.Parent = audio
			players[name] = audio
		end
	end
	folder.Parent = SoundService
end

function Sounds.play(name: string)
	local audio = players[name]
	if audio then
		audio.TimePosition = 0
		audio:Play()
	end
end

return Sounds
