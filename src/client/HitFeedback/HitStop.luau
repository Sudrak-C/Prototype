--!strict
-- Hit-stop: freezes a body's animations for a moment (AdjustSpeed(0)) and puts
-- them back at the speed they had. Only the look: the body keeps moving, and the
-- server never notices (its timings don't follow the clips).
-- Safe with many hits at once: a track that is already frozen isn't frozen again,
-- a new hit only makes it last longer (never more than HitStop.MaxTotal in all),
-- and it always gets its speed back, as soon as its time is up, it stops, its body
-- dies or leaves. If something else has changed its speed meanwhile (a movement
-- clip speeding up), that new speed is kept.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HitFeedbackConfig")).HitStop

type Entry = {
	speed: number, -- before the freeze
	startedAt: number,
	endsAt: number,
	model: Model,
}

local HitStop = {}

local frozen: { [AnimationTrack]: Entry } = {}
local connection: RBXScriptConnection? = nil

local function animatorOf(model: Model): Animator?
	local holder: Instance? = model:FindFirstChildOfClass("Humanoid")
		or model:FindFirstChildOfClass("AnimationController")
	return if holder then holder:FindFirstChildOfClass("Animator") else nil
end

local function isGone(model: Model): boolean
	if not model:IsDescendantOf(workspace) then
		return true
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health <= 0
end

local function restore(track: AnimationTrack, entry: Entry)
	frozen[track] = nil
	pcall(function()
		-- Still our freeze? Then give it its speed back.
		if track.Speed == 0 then
			track:AdjustSpeed(entry.speed)
		end
	end)
end

local function step()
	local now = os.clock()
	for track, entry in frozen do
		local ok, playing = pcall(function()
			return track.IsPlaying
		end)
		if now >= entry.endsAt or not (ok and playing) or isGone(entry.model) then
			restore(track, entry)
		end
	end
	if next(frozen) == nil and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Freezes every animation playing on these bodies for `seconds`.
function HitStop.freeze(models: { Model }, seconds: number)
	if seconds <= 0 then
		return
	end
	local now = os.clock()
	for _, model in models do
		if isGone(model) then
			continue
		end
		local animator = animatorOf(model)
		if not animator then
			continue
		end
		for _, track in animator:GetPlayingAnimationTracks() do
			local entry = frozen[track]
			if entry then
				entry.endsAt = math.max(entry.endsAt, math.min(now + seconds, entry.startedAt + Config.MaxTotal))
			elseif track.Speed ~= 0 then -- one at 0 is held on purpose (a death pose)
				frozen[track] = {
					speed = track.Speed,
					startedAt = now,
					endsAt = now + math.min(seconds, Config.MaxTotal),
					model = model,
				}
				track:AdjustSpeed(0)
			end
		end
	end
	if next(frozen) ~= nil and not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

-- Puts everything back at once.
function HitStop.releaseAll()
	for track, entry in frozen do
		restore(track, entry)
	end
end

return HitStop
