--!strict
-- The roll screen's sounds (RollConfig.Sounds). Blank ids are skipped.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RollConfig"))

export type Sounds = { play: (name: string) -> (), destroy: () -> () }

local Sounds = {}

function Sounds.new(): Sounds
	local folder = Instance.new("Folder")
	folder.Name = "RollSounds"
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = folder

	local players: { [string]: AudioPlayer } = {}
	for name, settings in Config.Sounds do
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

	local lastTick = 0
	return {
		play = function(name)
			local audio = players[name]
			if not audio then
				return
			end
			if name == "Tick" then
				if os.clock() - lastTick < Config.TickMinGap then
					return
				end
				lastTick = os.clock()
			end
			audio.TimePosition = 0
			audio:Play()
		end,
		destroy = function()
			folder:Destroy()
		end,
	}
end

return Sounds
