--!strict
-- Plays animations by id on a humanoid. Empty/invalid ids are silently skipped.

local Animations = {}

-- Animator -> (id -> track). Weak keys so dead characters get collected.
local cache: { [Animator]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

function Animations.play(humanoid: Humanoid, id: string?)
	if not id or id == "" then
		return
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end

	local tracks = cache[animator]
	if not tracks then
		tracks = {}
		cache[animator] = tracks
	end

	local track = tracks[id]
	if not track then
		local anim = Instance.new("Animation")
		anim.AnimationId = id
		local ok, result = pcall(animator.LoadAnimation, animator, anim)
		if not ok then
			warn(`[Animations] could not load {id}: {result}`)
			return
		end
		track = result
		tracks[id] = result
	end

	(track :: AnimationTrack):Play()
end

return Animations
