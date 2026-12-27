--!strict
-- One dummy for the Survivor's movement clips, only on the tester's screen. It plays any
-- of them as the game does, leans like a Survivor who goes that way (client/Lean), and the
-- marks on the floor pass under it at the speed it goes: a foot that slides shows at once.
-- It follows the sliders of the panel's MOVEMENT section, since they change the same
-- numbers. The looks: GunLabConfig.MoveDummy.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LabConfig = require(Shared:WaitForChild("GunLabConfig"))
local LeanMath = require(Shared:WaitForChild("LeanMath"))
local Movement = require(Shared:WaitForChild("SurvivorMovementConfig"))
local Lean = require(script.Parent.Parent.Lean)
local Loop = require(script.Parent.Parent.Gun.Loop)
local Anims = require(script.Parent.Parent.SurvivorMovement.Anims)
local Props = require(script.Parent.Props)

local M = LabConfig.MoveDummy
local P = Movement.Playback

local MoveDummy = {
	way = "Forward", -- one of WAYS
	rate = 1, -- x the speed of its clips
	looped = false, -- a clip that plays once, over and over
}

local WAYS: { [string]: Vector3 } = {
	Forward = -Vector3.zAxis,
	Back = Vector3.zAxis,
	Left = -Vector3.xAxis,
	Right = Vector3.xAxis,
}
-- Which lean goes with a clip; without one it doesn't lean.
local KINDS: { [string]: LeanMath.Kind } = {
	Idle = "Walk",
	Walk = "Walk",
	Jump = "Walk",
	Fall = "Walk",
	LandSoft = "Walk",
	LandShort = "Walk",
	LandLong = "Walk",
	Sprint = "Sprint",
	CrouchIdle = "Crouch",
	CrouchWalk = "Crouch",
}
-- What's under a clip that plays once; else it's Idle.
local UNDER = { CrouchToCrawl = "CrawlIdle", CrawlToCrouch = "CrouchIdle" }
local REVERSED = { Walk = true, Sprint = true } -- played backwards when it goes back
local END_MARGIN = 0.04 -- seconds before its end a clip is let go

local folder: Folder? = nil
local body: Props.Body? = nil
local anims: Anims.Anims? = nil
local marks: { { part: Part, x: number, z: number } } = {}
local floor = CFrame.identity
local passed = Vector3.zero -- of the marks
local clip = "Idle"
local fresh = false -- it was just started
local againIn: number? = nil -- seconds
local building = 0

-- How long the game makes these last; nil = as long as they are.
local function secondsOf(name: string): number?
	if name == "CrouchToCrawl" then
		return Movement.Crawl.DownSeconds
	elseif name == "CrawlToCrouch" then
		return Movement.Crawl.UpSeconds
	elseif name == "SlideJump" then
		return Movement.SlideJump.AirTime
	elseif name == "VaultLow1" or name == "VaultLow2" then
		return Movement.Vault.Low.ClipSeconds
	elseif name == "VaultMedium" then
		return Movement.Vault.Medium.ClipSeconds
	end
	return nil
end

local function rateOf(name: string, track: AnimationTrack): number
	local seconds = secondsOf(name)
	local rate = if seconds and track.Length > 0 then track.Length / seconds else Props.rateOf(name)
	if MoveDummy.way == "Back" and REVERSED[name] then
		rate = -rate
	end
	return rate * MoveDummy.rate
end

local function read(input: LeanMath.Input)
	local speed = Props.speedOf(clip)
	local way = if speed > 0 then WAYS[MoveDummy.way] else Vector3.zero
	-- Every sprint begins out of a walk: that's when it lunges.
	input.kind = if fresh then "Walk" else KINDS[clip]
	input.walkSpeed = speed
	input.velocity = way * speed
	input.move = way
	fresh = false
end

local function start()
	local a = anims
	if not a then
		return
	end
	againIn, fresh = nil, true
	for _, entry in M.Clips do
		local name = entry[1]
		if not Anims.isLooped(name) then
			a:release(name, P.MoveBlend)
		end
	end
	local track = a.tracks[clip]
	if not Anims.isLooped(clip) then
		a:setLoop((UNDER :: any)[clip] or "Idle", P.FadeLow)
		if track then
			a:play(clip, 0.1, rateOf(clip, track))
		end
	elseif a.loop ~= clip then
		a:setLoop(clip, P.FadeLow)
	elseif track then
		track.TimePosition = 0
	end
end

local function update(dt: number)
	local a = anims
	if not a then
		return
	end
	a:update()
	local track = a.tracks[clip]
	if track and track.IsPlaying and track.WeightTarget > 0 then
		if not Anims.isLooped(clip) and track.Length > 0 and track.TimePosition >= track.Length - END_MARGIN * math.max(track.Speed, 1) then
			a:release(clip, P.MoveBlend)
		else
			a:setSpeed(clip, rateOf(clip, track))
		end
	elseif track and MoveDummy.looped and not Anims.isLooped(clip) then
		againIn = (againIn or M.Pause) - dt * MoveDummy.rate
		if againIn :: number <= 0 then
			start()
		end
	end

	local speed = Props.speedOf(clip) * MoveDummy.rate
	if speed > 0 then
		passed -= WAYS[MoveDummy.way] * speed * dt
		local x, z = passed.X % M.MarkGap, passed.Z % M.MarkGap
		passed = Vector3.new(x, 0, z)
		for _, mark in marks do
			mark.part.CFrame = floor * CFrame.new(mark.x + x, 0.01, mark.z + z)
		end
	end
end

function MoveDummy.isShown(): boolean
	return folder ~= nil
end

function MoveDummy.remove()
	building += 1
	Loop.remove("Render", "GunLabMoveDummy")
	if body then
		Lean.remove(body.model)
	end
	if anims then
		anims:destroy()
	end
	if folder then
		folder:Destroy()
	end
	folder, body, anims, againIn = nil, nil, nil, nil
	table.clear(marks)
end

-- Puts it in front of the player, its side to them. False without a place for it.
function MoveDummy.show(): boolean
	MoveDummy.remove()
	local place = Props.before(M.Forward)
	if not place then
		return false
	end
	local into = Instance.new("Folder")
	into.Name = "GunLabMoveDummy"
	into.Parent = workspace
	folder = into
	local mine = building
	local size = Vector2.one * M.Floor
	place *= CFrame.Angles(0, math.rad(-90), 0)
	floor = place.Rotation + Vector3.new(place.X, Props.height(place, size, into) + 0.5, place.Z)
	Props.floor(into, size, floor)
	Props.lamp(into, floor * CFrame.new(6, 11, 0)) -- on the player's side
	for x = 0, M.Marks - 1 do
		for z = 0, M.Marks - 1 do
			local mark = {
				part = Props.part(into, Vector3.new(0.12, 0.05, 0.5), floor, LabConfig.Display.Body),
				x = (x - M.Marks / 2) * M.MarkGap,
				z = (z - M.Marks / 2) * M.MarkGap,
			}
			mark.part.CFrame = floor * CFrame.new(mark.x, 0.01, mark.z)
			table.insert(marks, mark)
		end
	end
	task.spawn(function()
		local made = Props.body(floor)
		if not made then
			return
		elseif mine ~= building then
			made.model:Destroy()
			return
		end
		body = made
		made.model.Name = "MoveDummy"
		made.model.Parent = into
		anims = Anims.new(made.animator)
		Lean.add(made.model, read)
		start()
	end)
	Loop.add("Render", "GunLabMoveDummy", update)
	return true
end

-- One of GunLabConfig.MoveDummy.Clips; the same one again starts over.
function MoveDummy.play(name: string)
	clip = name
	start()
end

function MoveDummy.now(): string
	return clip
end

-- What the camera looks at.
function MoveDummy.at(): CFrame?
	local root = if body then body.root else nil
	return if root and root.Parent then root.CFrame * CFrame.new(0, -0.6, 0) else nil
end

return MoveDummy
