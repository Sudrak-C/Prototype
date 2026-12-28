--!nocheck
-- Every gun's whole reload at 60 frames a second, with the real code (tests/world): standing,
-- walking, crouching, sprinting and with aim held, with a sprint that starts or ends in the
-- middle of it, and stopped halfway. No joint jumps from one frame to
-- the next, not at the start and the end either; the upper body keeps its direction; the old
-- magazine comes out and a new one goes in; the sounds come once each, in their order.
-- `-- Kodiak` does only that gun, `-- list` prints the numbers.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./game")
local Body = require("./body")
local World = require("./world")
local CFrame, Vector3, Enum = Game.CFrame, roblox.Vector3, roblox.Enum

local test = Game.checks("reload")
local check = test.check
local list = table.find(process.args, "list") ~= nil

local DT = 1 / 60
-- Of one joint in one frame: degrees and studs, and how much more or less than in the frame
-- before (that's what a jerk is). An arm to the belt and back is the fastest there is.
local MOST = { turn = 14.5, move = 0.32, turnMore = 9, moveMore = 0.14 }
local BODY = { turn = 3, move = 0.1 } -- of the torso and the head
local TWIST = 2 -- degrees the upper body may leave its direction

local function between(a, b)
	local turn = (a.Rotation:Inverse() * b.Rotation)
	local _, angle = turn:ToAxisAngle()
	return math.deg(math.abs(angle)), (a.Position - b.Position).Magnitude
end

-- Which way the upper body faces, degrees, from its right side.
local function facing(place)
	local right = place.RightVector
	return math.deg(math.atan2(-right.Z, right.X))
end

local GUNS = {}
for id in require("./guns") do
	table.insert(GUNS, id)
end
table.sort(GUNS)
for _, id in GUNS do
	if table.find(process.args, id) then
		GUNS = { id }
		break
	end
end

local WAYS = {
	{ name = "standing", clip = "Stand", state = "Walk" },
	{ name = "walking", clip = "Walk", state = "Walk" },
	{ name = "crouching", clip = "Crouch", state = "Crouch" },
	{ name = "crouch walking", clip = "CrouchWalk", state = "Crouch" },
	{ name = "aiming", clip = "Stand", state = "Walk", aim = true },
	{ name = "sprinting", clip = "Sprint", state = "Sprint" },
	{ name = "sprint starts", clip = "Walk", state = "Walk", sprint = 0.4 },
	{ name = "sprint starts early", clip = "Walk", state = "Walk", sprint = 0.05 },
	{ name = "sprint ends", clip = "Sprint", state = "Sprint", walk = 0.5 },
	{ name = "sprint ends late", clip = "Sprint", state = "Sprint", walk = 0.98 },
	{ name = "sprint and back", clip = "Walk", state = "Walk", sprint = 0.3, walk = 0.6 },
	{ name = "slide out of a sprint", clip = "Sprint", state = "Sprint", stop = 0.4, slide = true },
	{ name = "stopped halfway", clip = "Stand", state = "Walk", stop = 0.45 },
	{ name = "stopped and again", clip = "Stand", state = "Walk", stop = 0.3, again = true },
}

for _, id in GUNS do
	local most = {}
	for _, way in WAYS do
		local world = World.new(id)
		local gun = world.gun
		local what = id .. " " .. way.name
		world.state = way.state
		world.char:SetAttribute("MoveState", way.state)
		world.wall(CFrame.new(0, 0, -60), Vector3.new(400, 400, 2))
		world.placeHunter(CFrame.new(0, -400, 0))

		-- The clip: slowly there and back, so that what jumps is the reload. A sprint leans
		-- forward, and goes over to a walk and back like the game's own clips do.
		local moves = way.clip == "Walk" or way.clip == "CrouchWalk" or way.clip == "Sprint"
		local clip = Body.joints(Body.CLIPS[way.clip])
		local walking, sprinting = Body.joints(Body.CLIPS.Walk), Body.joints(Body.CLIPS.Sprint)
		local sprints = way.sprint or way.walk or way.clip == "Sprint"
		local fast = if way.clip == "Sprint" then 1 else 0
		local time = 0
		local function go(state)
			world.state = state
			world.char:SetAttribute("MoveState", state)
		end
		local function frame()
			time += DT
			local share = if moves then 0.85 + 0.15 * math.sin(time * 6) else 1
			local goal = if world.state == "Sprint" then 1 else 0
			fast += math.clamp(goal - fast, -DT / 0.25, DT / 0.25)
			for name, joint in world.joints do
				local played = clip[name].Transform
				if sprints then
					played = walking[name].Transform:Lerp(sprinting[name].Transform, fast)
				end
				joint.Transform = CFrame.identity:Lerp(played, share)
			end
			world.lean = if sprints then CFrame.Angles(math.rad(-3 - 9 * fast), 0, 0) else nil
			world.frame(DT)
		end
		local function frames(count)
			for _ = 1, count do
				frame()
			end
		end

		go("Walk")
		frames(40)
		for _ = 1, 3 do
			world.press(Enum.UserInputType.MouseButton1, true)
			frame()
			world.press(Enum.UserInputType.MouseButton1, false)
			frames(70)
		end
		if way.aim then
			world.aim(true)
		end
		frames(30)
		local held = facing(world.parts().torso) -- as they walk
		go(way.state)
		frames(60)

		local function now()
			local joints = { gun = world.gunRoot:FindFirstChild("GunJoint").Transform }
			for name, joint in world.joints do
				joints[name] = joint.Transform
			end
			return joints
		end
		local last, lastTurn, lastMove = now(), {}, {}
		local furthest, magOut = 0, 0
		local seconds = if gun.Reload == "Shell" then world.Config.ShellStart + gun.ShellSeconds * 3 else gun.ReloadSeconds
		local fired = world.clock
		world.sounds, world.paused = {}, 0
		world.key(Enum.KeyCode.R)
		local began, ended = false, nil
		for at = 1, math.ceil((seconds + 1.2) / DT) do
			if way.stop and at == math.ceil(seconds * way.stop / DT) then
				go(if way.slide then "Slide" else "Blocked")
				frame()
				check(world.char:GetAttribute("GunReloadAt") == nil, what .. ": the reload goes on")
				if not way.slide then
					go("Walk")
				end
				if way.again then
					-- ...and the key once more while the hands are still on their way back.
					frame()
					world.key(Enum.KeyCode.R)
				end
			end
			if way.sprint and at == math.ceil(seconds * way.sprint / DT) then
				go("Sprint")
			elseif way.walk and at == math.ceil(seconds * way.walk / DT) then
				go("Walk")
			end
			frame()
			local loading = world.char:GetAttribute("GunReloadAt") ~= nil
			local share = at * DT / seconds
			began = began or loading
			if began and not loading and not ended then
				ended = world.clock - fired
			end
			local joints = now()
			for name, place in joints do
				local turn, move = between(last[name], place)
				local steady = name == "root" or name == "neck"
				local walks = if moves then 1.5 else 1
				-- (Into a sprint's reload and out of it the body turns behind the gun and back.)
				local limits = if steady and not sprints then BODY else MOST
				local text = string.format("%s, %s at %.0f%%", what, name, at * DT / seconds * 100)
				check(turn <= limits.turn * walks, string.format("%s: turns %.1f degrees in one frame", text, turn))
				check(move <= limits.move * walks, string.format("%s: moves %.2f studs in one frame", text, move))
				local before, moved = lastTurn[name] or turn, lastMove[name] or move
				check(math.abs(turn - before) <= MOST.turnMore * (if sprints then 1.5 else 1), string.format("%s: jerks, %.1f then %.1f degrees", text, before, turn))
				check(math.abs(move - moved) <= MOST.moveMore, string.format("%s: jerks, %.2f then %.2f studs", text, moved, move))
				local m = most[name] or { 0, 0, 0, 0, "" }
				most[name] = m
				if turn > m[1] then m[5] = text end
				m[1], m[2] = math.max(m[1], turn), math.max(m[2], move)
				m[3], m[4] = math.max(m[3], math.abs(turn - before)), math.max(m[4], math.abs(move - moved))
				lastTurn[name], lastMove[name] = turn, move
			end
			last = joints
			if not sprints or (way.clip == "Walk" and share < 1) or (share > 0.3 and share < 1) then
				furthest = math.max(furthest, math.abs(facing(world.parts().torso) - held))
			end
			if world.Mag then
				magOut = math.max(magOut, world.Mag.Transform.Position.Magnitude)
			end
		end
		most.twist = { math.max(most.twist and most.twist[1] or 0, furthest), 0, 0, 0, what }
		-- (Out of aiming it goes over to Hold's own direction, 2 degrees further.)
		local allowed = TWIST + (if way.aim then 2.5 elseif moves then 4 else 0)
		if not way.stop then
			check(furthest <= allowed, string.format("%s: the upper body turns %.1f degrees away", what, furthest))
		end
		check(began, what .. ": no reload")
		check(way.aim or world.paused == 0, what .. ": the reload stops the sprint")
		if way.state == "Sprint" and not way.walk and not way.stop then
			-- Lowered again: as far to the left as Sprint has it.
			local turned = (world.parts().torso.Rotation:Inverse() * world.gunRoot.CFrame.Rotation).LookVector
			check(-turned.X > (if gun.Id == "Warden" then 0.1 else 0.5), what .. ": the gun isn't lowered again after it")
		end

		if not way.stop then
			check(ended and math.abs(ended - seconds) < 0.1, string.format("%s: took %.2f seconds, not %.2f", what, ended or -1, seconds))
			local names = if gun.Reload == "Shell"
				then { "Shell", "Shell", "Shell" }
				else { "Release", "MagOut", "MagIn", "Bolt", "BoltHome" }
			local wanted, heard = {}, {}
			for _, name in names do
				if gun.Sounds[name] then
					table.insert(wanted, gun.Sounds[name])
				end
			end
			for _, sound in world.sounds do
				if sound.id and #heard < #wanted then
					table.insert(heard, sound.id)
				end
			end
			check(table.concat(heard, " ") == table.concat(wanted, " "), what .. ": the sounds aren't in order")
			if world.Mag then
				check(magOut > 0.8, string.format("%s: the magazine only comes %.2f out", what, magOut))
				check(world.Mag.Transform.Position.Magnitude < 1e-3, what .. ": the new magazine isn't in")
			end
		end
	end
	if list then
		print(id)
		for name, m in most do
			print(string.format("   %-9s %5.1f deg %.3f studs   more by %5.1f %.3f   %s", name, m[1], m[2], m[3], m[4], m[5]))
		end
	end
end
test.finish()
