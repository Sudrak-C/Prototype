--!strict
-- Who is inside a sound attack right now. Sets the character attribute
-- "SoundHit" to its strength and "SoundHitBy" to which attack that is (its
-- Attack.Id), which client/SoundWave shows on their screen and in their camera.
-- Only looks: damage and slows are the attack's own business.

local SoundWave = {}

type Reach = { intensity: number, attack: string? }

-- Character -> the sound attacks it's in, and how strong each one is.
local reached: { [Model]: { [number]: Reach } } = {}

local function refresh(model: Model)
	local strongest: Reach? = nil
	for _, reach in reached[model] do
		if not strongest or reach.intensity > strongest.intensity then
			strongest = reach
		end
	end
	if not strongest then
		reached[model] = nil
	end
	-- SoundHitBy first, so the client already knows which one when SoundHit arrives.
	model:SetAttribute("SoundHitBy", strongest and strongest.attack)
	model:SetAttribute("SoundHit", strongest and strongest.intensity)
end

-- `source` (a number for one attack) now reaches exactly these characters.
-- `attack` is its Attack.Id.
function SoundWave.set(source: number, intensity: number, models: { Model }, attack: string?)
	for model, sources in reached do
		if sources[source] and not table.find(models, model) then
			sources[source] = nil
			refresh(model)
		end
	end
	for _, model in models do
		local sources = reached[model] or {}
		reached[model] = sources
		local now = sources[source]
		if not now or now.intensity ~= intensity or now.attack ~= attack then
			sources[source] = { intensity = intensity, attack = attack }
			refresh(model)
		end
	end
end

function SoundWave.clear(source: number)
	SoundWave.set(source, 0, {})
end

return SoundWave
