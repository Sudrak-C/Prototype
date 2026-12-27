--!strict
-- Plays the Survivor's animations. Everyone else sees them through the Animator.
-- Which clips: SurvivorMovementConfig.Animations. Looping and priority are set here,
-- whatever the uploaded clips say.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SurvivorMovementConfig"))

local LOOPED = {
	Idle = true,
	Walk = true,
	Sprint = true,
	Fall = true,
	SlideLoop = true,
	WallRunLeft = true,
	WallRunRight = true,
	CrouchIdle = true,
	CrouchWalk = true,
}
-- Everything else is Action.
local PRIORITY = {
	Idle = Enum.AnimationPriority.Idle,
	Walk = Enum.AnimationPriority.Movement,
	Fall = Enum.AnimationPriority.Movement,
	Sprint = Enum.AnimationPriority.Movement,
	SprintStart = Enum.AnimationPriority.Movement,
	CrouchIdle = Enum.AnimationPriority.Movement,
	CrouchWalk = Enum.AnimationPriority.Movement,
}
-- These go on after their move, until they're done or the feet touch the ground.
local AIR = { "WallJumpLeft", "WallJumpRight" }
local END_MARGIN = 0.04 -- seconds; a clip is let go this long before it runs out
local LAST_FRAME = 0.005 -- the same for one that has to show its last frame
local LOOP_FADE = 0.1
local SPEED_STEP = 0.03 -- smaller speed changes aren't worth sending to everyone

local Anims = {}
Anims.__index = Anims

export type Anims = typeof(setmetatable(
	{} :: {
		tracks: { [string]: AnimationTrack },
		loading: { [string]: AnimationTrack }, -- not downloaded yet
		loop: string?,
	},
	Anims
))

local function setUp(name: string, track: AnimationTrack)
	track.Looped = LOOPED[name] == true
	track.Priority = PRIORITY[name] or Enum.AnimationPriority.Action
end

-- `names`: only these clips; nil = all.
function Anims.new(animator: Animator, names: { string }?): Anims
	local self = setmetatable({ tracks = {}, loading = {}, loop = nil }, Anims)
	for name, id in Config.Animations do
		if id ~= "" and (not names or table.find(names, name)) then
			local animation = Instance.new("Animation")
			animation.Name = name
			animation.AnimationId = id
			local track = animator:LoadAnimation(animation)
			setUp(name, track)
			self.tracks[name] = track
			self.loading[name] = track
		end
	end
	return self
end

-- Every frame. A clip brings its own looping and priority when it has downloaded.
function Anims.update(self: Anims)
	for name, track in self.loading do
		if track.Length > 0 then
			setUp(name, track)
			self.loading[name] = nil
		end
	end
	for _, name in AIR do
		local track = self.tracks[name]
		if track and track.IsPlaying and track.Length > 0 and track.TimePosition >= track.Length - END_MARGIN then
			self:release(name)
		end
	end
end

function Anims.play(self: Anims, name: string, fade: number?, speed: number?)
	local track = self.tracks[name]
	if track then
		track:Play(fade, 1, speed or 1)
	end
end

-- Plays a clip so that it's done after `seconds`; `whole`: up to its very last frame.
function Anims.playFor(self: Anims, name: string, fade: number, seconds: number, whole: boolean?)
	local track = self.tracks[name]
	local length = if track then track.Length - (if whole then LAST_FRAME else END_MARGIN) else 0
	self:play(name, fade, if length > 0 then length / seconds else 1)
end

-- Stops it at the pose it's in.
function Anims.hold(self: Anims, name: string)
	local track = self.tracks[name]
	if track and track.IsPlaying and track.Speed ~= 0 then
		track:AdjustSpeed(0)
	end
end

-- Blends a move's clip into whatever is under it. It stands still meanwhile: a clip
-- that runs out while it fades would snap.
function Anims.release(self: Anims, name: string)
	local track = self.tracks[name]
	if track and track.IsPlaying then
		track:AdjustSpeed(0)
		track:Stop(Config.Playback.MoveBlend)
	end
end

-- They landed, or something stopped them.
function Anims.releaseAir(self: Anims)
	for _, name in AIR do
		self:release(name)
	end
end

function Anims.stop(self: Anims, name: string, fade: number?)
	local track = self.tracks[name]
	if track and track.IsPlaying then
		track:Stop(fade)
	end
end

function Anims.isPlaying(self: Anims, name: string): boolean
	local track = self.tracks[name]
	return track ~= nil and track.IsPlaying
end

-- Seconds until a clip that's playing is over; 0 if it isn't playing.
function Anims.timeLeft(self: Anims, name: string): number
	local track = self.tracks[name]
	if not track or not track.IsPlaying or track.Speed <= 0 then
		return 0
	end
	return (track.Length - track.TimePosition) / track.Speed
end

function Anims.setSpeed(self: Anims, name: string, speed: number)
	local track = self.tracks[name]
	if track and track.IsPlaying and math.abs(track.Speed - speed) > SPEED_STEP then
		track:AdjustSpeed(speed)
	end
end

-- The one clip under all others; nil = none.
function Anims.setLoop(self: Anims, name: string?, fade: number?)
	if self.loop == name then
		return
	end
	if self.loop then
		self:stop(self.loop, fade or LOOP_FADE)
	end
	self.loop = name
	if name then
		self:play(name, fade or LOOP_FADE)
	end
end

function Anims.destroy(self: Anims)
	for _, track in self.tracks do
		track:Stop(0)
		track:Destroy()
	end
	table.clear(self.tracks)
	table.clear(self.loading)
end

-- Downloads the clips early, so none hitches the first time. Nothing waits for it.
function Anims.preload()
	local clips: { Instance } = {}
	for _, id in Config.Animations do
		if id ~= "" then
			local animation = Instance.new("Animation")
			animation.AnimationId = id
			table.insert(clips, animation)
		end
	end
	task.spawn(function()
		ContentProvider:PreloadAsync(clips)
	end)
end

return Anims
