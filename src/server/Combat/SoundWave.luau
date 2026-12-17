--!strict
-- Who is inside a sound attack right now. Sets the character attribute
-- "SoundHit" to its strength, which client/SoundWave shows on their screen.
-- Only looks: damage and slows are the attack's own business.

local SoundWave = {}

-- Character -> the sound attacks it's in, and how strong each one is.
local reached: { [Model]: { [number]: number } } = {}

local function refresh(model: Model)
	local strongest: number? = nil
	for _, intensity in reached[model] do
		strongest = math.max(strongest or 0, intensity)
	end
	if not strongest then
		reached[model] = nil
	end
	model:SetAttribute("SoundHit", strongest)
end

-- `source` (a number for one attack) now reaches exactly these characters.
function SoundWave.set(source: number, intensity: number, models: { Model })
	for model, sources in reached do
		if sources[source] and not table.find(models, model) then
			sources[source] = nil
			refresh(model)
		end
	end
	for _, model in models do
		local sources = reached[model] or {}
		reached[model] = sources
		if sources[source] ~= intensity then
			sources[source] = intensity
			refresh(model)
		end
	end
end

function SoundWave.clear(source: number)
	SoundWave.set(source, 0, {})
end

return SoundWave
