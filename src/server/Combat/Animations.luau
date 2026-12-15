--!strict
-- Plays one-shot animations (attacks) by id on a humanoid, on top of movement.
-- A new one replaces the last. Empty/invalid ids are silently skipped.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FADE = require(ReplicatedStorage.Shared.CombatConfig).AttackAnimationFade
local AnimationTiming = require(script.Parent.AnimationTiming)

local Animations = {}

-- Animator -> (id -> track). Weak keys so dead characters get collected.
local cache: { [Animator]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any
-- Animator -> the last track played, and a count so old timers do nothing.
local latest: { [Animator]: { track: AnimationTrack, count: number } } = setmetatable({}, { __mode = "k" }) :: any

local function load(animator: Animator, id: string): AnimationTrack?
	local tracks = cache[animator]
	if not tracks then
		tracks = {}
		cache[animator] = tracks
	end
	if tracks[id] then
		return tracks[id]
	end

	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local ok, result = pcall(animator.LoadAnimation, animator, anim)
	if not ok then
		warn(`[Animations] could not load {id}: {result}`)
		return nil
	end
	tracks[id] = result
	return result
end

-- The last one-shot played on this humanoid, unless it was stopped.
function Animations.current(humanoid: Humanoid): AnimationTrack?
	local animator = humanoid:FindFirstChildOfClass("Animator")
	local entry = animator and latest[animator]
	return if entry then entry.track else nil
end

function Animations.stop(humanoid: Humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	local entry = animator and latest[animator]
	if animator and entry then
		latest[animator] = nil
		entry.track:Stop(FADE)
	end
end

function Animations.play(humanoid: Humanoid, id: string?, speed: number?): AnimationTrack?
	if not id or id == "" then
		return nil
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	local track = animator and load(animator, id)
	if not (animator and track) then
		return nil
	end

	local last = latest[animator]
	if last and last.track ~= track then
		last.track:Stop(FADE)
	end
	local count = if last then last.count + 1 else 1
	latest[animator] = { track = track, count = count }

	-- Published clips are often saved as looping or with another priority.
	-- Attacks must play once and override movement clips.
	track.Looped = false
	track.Priority = Enum.AnimationPriority.Action
	track:Play(FADE, 1, speed or 1)

	-- Also stop it at its end, in case a client still treats it as looping.
	local length = AnimationTiming.length({
		Animation = id,
		PlaybackSpeed = speed or 1,
		FallbackLength = 0,
	})
	if length > 0 then
		task.delay(math.max(0, length - FADE), function()
			local now = latest[animator]
			if now and now.track == track and now.count == count then
				track:Stop(FADE)
			end
		end)
	end
	return track
end

return Animations
