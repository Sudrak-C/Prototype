--!strict
-- Plays a sound from a body. Empty ids are skipped.

local SoundFx = {}

function SoundFx.play(root: Instance?, id: string?)
	if not root or not id or id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Parent = root
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
end

return SoundFx
