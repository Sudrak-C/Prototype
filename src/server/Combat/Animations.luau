--!strict
-- Plays one-shot animations (attacks) by id on a humanoid, on top of movement.
-- A new one replaces the last. Empty/invalid ids are silently skipped.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local FADE = CombatConfig.AttackAnimationFade
local Preload = CombatConfig.AnimationPreload
local AnimationTiming = require(script.Parent.AnimationTiming)

local Animations = {}

export type Options = {
	fadeIn: number?, -- seconds, default AttackAnimationFade
	fadeOut: number?, -- at the clip's end
	startOffset: number?, -- seconds of the clip to skip
	holdMargin: number?, -- freeze in the last pose, this many seconds before the end
}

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

-- Published clips are often saved as looping or with another priority. Attacks
-- must play once and override movement clips.
local function setUp(track: AnimationTrack)
	track.Looped = false
	track.Priority = Enum.AnimationPriority.Action
end

-- Loads a new body's clips, takes their real lengths and plays each one
-- invisibly for a moment, so the first real play is like every other. The
-- tracks are kept and reused by play(). Yields, at most about Timeout seconds.
function Animations.prepare(humanoid: Humanoid, ids: { string })
	if #ids == 0 then
		return
	end
	local deadline = os.clock() + Preload.Timeout
	local animator = humanoid:WaitForChild("Animator", Preload.Timeout) :: Animator?
	if not animator then
		return
	end
	while not humanoid:IsDescendantOf(workspace) and os.clock() < deadline do
		task.wait() -- a new body can arrive a moment before it's in the world
	end
	local function waitFor(isDone: () -> boolean)
		while not isDone() and os.clock() < deadline and humanoid:IsDescendantOf(workspace) do
			task.wait()
		end
	end

	local downloaded = false
	task.spawn(function()
		local animations = {}
		for _, id in ids do
			task.spawn(AnimationTiming.preload, id) -- event markers
			local animation = Instance.new("Animation")
			animation.AnimationId = id
			table.insert(animations, animation)
		end
		ContentProvider:PreloadAsync(animations)
		downloaded = true
	end)
	waitFor(function()
		return downloaded
	end)

	local known = cache[animator] or {}
	local new: { AnimationTrack } = {}
	for _, id in ids do
		local isNew = known[id] == nil
		local track = load(animator, id)
		if not track then
			continue
		end
		waitFor(function()
			return track.Length > 0 and AnimationTiming.isSettled(id)
		end)
		if track.Length > 0 then
			AnimationTiming.setLength(id, track.Length)
		else
			warn(`[Animations] {id} didn't load in time`)
		end
		setUp(track) -- after loading, which can overwrite these
		if isNew then
			table.insert(new, track)
		end
	end

	for _, track in new do
		track:Play(0, 0, 1)
	end
	for _ = 1, Preload.PrimeFrames do
		RunService.Heartbeat:Wait()
	end
	for _, track in new do
		track:Stop(0)
	end
end

-- The last one-shot played on this humanoid, unless it was stopped.
function Animations.current(humanoid: Humanoid): AnimationTrack?
	local animator = humanoid:FindFirstChildOfClass("Animator")
	local entry = animator and latest[animator]
	return if entry then entry.track else nil
end

function Animations.stop(humanoid: Humanoid, fadeTime: number?)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	local entry = animator and latest[animator]
	if animator and entry then
		latest[animator] = nil
		entry.track:Stop(fadeTime or FADE)
	end
end

function Animations.play(humanoid: Humanoid, id: string?, speed: number?, options: Options?): AnimationTrack?
	if not id or id == "" then
		return nil
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	local track = animator and load(animator, id)
	if not (animator and track) then
		return nil
	end

	local fadeIn = options and options.fadeIn or FADE
	local fadeOut = options and options.fadeOut or FADE
	local offset = options and options.startOffset or 0
	local holdMargin = options and options.holdMargin

	local last = latest[animator]
	if last and last.track ~= track then
		last.track:Stop(fadeIn)
	elseif track.IsPlaying then
		track:Stop(0) -- start the same clip over
	end
	local count = if last then last.count + 1 else 1
	latest[animator] = { track = track, count = count }

	setUp(track)
	track:Play(fadeIn, 1, speed or 1)
	if offset > 0 then
		track.TimePosition = offset
	end

	-- Also stop it at its end, in case a client still treats it as looping.
	local length = AnimationTiming.length({
		Animation = id,
		PlaybackSpeed = speed or 1,
		FallbackLength = 0,
	}) - offset / (speed or 1)
	if length > 0 then
		task.delay(math.max(0, length - (holdMargin or fadeOut)), function()
			local now = latest[animator]
			if now and now.track == track and now.count == count then
				if holdMargin then
					track:AdjustSpeed(0)
				else
					track:Stop(fadeOut)
				end
			end
		end)
	end
	return track
end

return Animations
