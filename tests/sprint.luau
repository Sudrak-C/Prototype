--!nocheck
-- How long a sprint takes to start, in frames on the player's own screen, with 0, 100 and 200 ms
-- ping (tests/sides): after everything they can do, with Shift held all along and with Shift
-- pressed right after it. 1 = in the very same frame: the speed, the state the gun goes by, the
-- lean, and the clip. Then what happens in the seconds after it: no stutter, nothing taken back by
-- the server. And what still has to stop a sprint does.
-- `-- list` prints every number.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./game")
local Sides = require("./sides")
local World = require("./world")
local Vector3, Enum, CFrame = roblox.Vector3, Sides.Enum, Game.CFrame

local test = Game.checks("sprint")
local check = test.check
local list = table.find(process.args, "list") ~= nil
local K = Enum.KeyCode
local FIRE, AIM = Enum.UserInputType.MouseButton1, Enum.UserInputType.MouseButton2
local AHEAD = Vector3.new(0, 0, -1)
local FULL = 24 -- studs/s, without a gun

local function sprints(w, speed)
	local now = w.now
	return now.state == "Sprint" and now.lean == "Sprint" and math.abs(now.speed - speed) < 0.01
end

-- Frames until they sprint, and until the clip does.
local function wait(w, speed)
	local first, clip = nil, nil
	for i = 1, 120 do
		w.frame()
		first = first or (if sprints(w, speed) then i else nil)
		clip = clip or (if w.now.clip == "Sprint" then i else nil)
		if first and clip then
			break
		end
	end
	return first or 999, clip or 999
end

-- As long as a move lasts: up to the frame in which it's over, which has to be a sprint.
local function untilOver(w, state)
	for _ = 1, 200 do
		w.frame()
		if w.now.state ~= state then
			return
		end
	end
	error("never over: " .. state)
end

-- `run(w, shift)` does the thing up to the moment it ends. `shift()` presses it, for those that
-- hold it all along; the others press it right after. `over`: it ended by itself, in the frame
-- that was just shown. `speed`: with that gun. `only`: "held" or "press".
local ACTIONS = {
	{ name = "standing", run = function(w, shift) w.walk() shift() w.frames(30) w.walk(AHEAD) end },
	{ name = "walking", only = "press", run = function() end },
	{ name = "aiming", gun = 1, run = function(w, shift) shift() w.mouse(AIM, true) w.frames(40) w.mouse(AIM, false) end },
	{ name = "aiming, shotgun", gun = 2, speed = FULL * 0.95, run = function(w, shift) shift() w.mouse(AIM, true) w.frames(40) w.mouse(AIM, false) end },
	{ name = "aiming, not let go of", only = "press", gun = 1, run = function(w) w.mouse(AIM, true) w.frames(40) end },
	{ name = "aiming, crouched", only = "press", gun = 1, run = function(w) w.tap(K.C) w.mouse(AIM, true) w.frames(40) end },
	{ name = "one shot", gun = 1, over = true, run = function(w, shift)
		shift()
		w.frames(20)
		w.mouse(FIRE, true) w.frame() w.mouse(FIRE, false)
		for _ = 1, 30 do
			if w.shots > 0 then return end
			w.frame()
		end
		error("no shot")
	end },
	{ name = "firing, automatic", gun = 1, id = "Kodiak", speed = FULL * 0.95, run = function(w, shift) shift() w.mouse(FIRE, true) w.frames(60) w.mouse(FIRE, false) end },
	{ name = "firing until it's empty", gun = 1, id = "Shrike", only = "held", speed = FULL * 0.95, over = true, run = function(w, shift)
		shift()
		w.mouse(FIRE, true)
		for _ = 1, 400 do
			w.frame()
			if w.client.player:GetAttribute("GunMag1") == 0 or w.now.state == "Sprint" and w.shots > 5 then return end
		end
	end },
	{ name = "reloading", gun = 1, id = "Kodiak", speed = FULL * 0.95 * 0.85, run = function(w, shift)
		w.mouse(FIRE, true) w.frames(30) w.mouse(FIRE, false) w.frames(20)
		shift()
		w.tap(K.R) w.frames(30)
	end },
	{ name = "taking a gun out", run = function(w, shift) shift() w.tap(K.One) end },
	{ name = "switching guns", gun = 2, run = function(w, shift) shift() w.tap(K.One) end },
	{ name = "putting a gun away", gun = 2, run = function(w, shift) shift() w.tap(K.Two) end },
	{ name = "crouching, C again", run = function(w, shift) w.walk() shift() w.frames(5) w.tap(K.C) w.frames(30) w.walk(AHEAD) w.frames(10) w.tap(K.C) end },
	{ name = "crouching", only = "press", run = function(w) w.tap(K.C) w.frames(30) end },
	{ name = "crawling", only = "press", run = function(w) w.tap(K.Z) w.frames(60) end },
	{ name = "lying down", only = "press", run = function(w) w.tap(K.Z) w.frames(10) end },
	{ name = "getting up", only = "press", run = function(w) w.tap(K.Z) w.frames(60) w.tap(K.Z) w.frames(10) end },
	{ name = "crawling, Z again", only = "held", run = function(w, shift) shift() w.frames(20) w.tap(K.Z) w.frames(60) w.tap(K.Z) end },
	{ name = "sliding", over = true, run = function(w, shift) shift() w.frames(20) w.tap(K.C) untilOver(w, "Slide") end },
	{ name = "vaulting", over = true, run = function(w, shift)
		w.box(w.client.root.Position + Vector3.new(0, -1, -14), Vector3.new(12, 4, 6))
		shift()
		for _ = 1, 100 do
			w.frame()
			if w.now.state == "Vault" then return untilOver(w, "Vault") end
		end
		error("no vault")
	end },
	{ name = "a wall run", over = true, run = function(w, shift)
		w.box(w.client.root.Position + Vector3.new(3, 6, -15), Vector3.new(2, 24, 40))
		shift()
		w.frames(10) w.jump()
		for _ = 1, 100 do
			w.frame()
			if w.now.state == "WallRun" then return untilOver(w, "WallRun") end
		end
		error("no wall run")
	end },
	{ name = "a wall jump", over = true, run = function(w, shift)
		w.box(w.client.root.Position + Vector3.new(4, 6, -15), Vector3.new(2, 24, 300))
		w.jump() w.frames(12) w.tap(K.Space)
		shift()
		w.frame()
		check(w.now.state == "WallJump", "a wall jump: there's none")
		untilOver(w, "WallJump")
	end },
	{ name = "landing", over = true, run = function(w, shift)
		w.jump() w.frames(5)
		shift()
		for _ = 1, 100 do
			w.frame()
			if w.client.humanoid.FloorMaterial ~= Enum.Material.Air then return w.frame() end
		end
	end },
	{ name = "cancelling an item", run = function(w, shift) shift() w.key(K.Three, true) w.frames(60) w.key(K.Three, false) end },
	{ name = "cancelling it at once", run = function(w, shift) shift() w.key(K.Three, true) w.frames(3) w.key(K.Three, false) end },
	{ name = "using an item up", over = true, run = function(w, shift)
		shift()
		w.key(K.Three, true) w.frame()
		untilOver(w, "Blocked")
		w.key(K.Three, false)
	end },
	{ name = "a lever", run = function(w, shift) shift() w.key(K.E, true) w.frames(60) check(w.now.speed == 0, "a lever: they can walk") w.key(K.E, false) end },
	{ name = "a lever, let go at once", run = function(w, shift) shift() w.key(K.E, true) w.frames(2) w.key(K.E, false) end },
}

local function newWorld(ping, action)
	local w = Sides.new({ ping = ping, gun = action and action.id })
	w.shots = 0
	local View = w.client.game.replaced["client/Gun/View"]
	View.shot = function() w.shots += 1 end
	if action and string.find(action.name, "lever") then
		w.lever = { IsA = function() return true end, GetAttribute = function() return nil end, GetPivot = function() return w.client.root.CFrame end }
	end
	w.walk(AHEAD)
	w.frames(30)
	if action and action.gun then
		w.tap(if action.gun == 1 then K.One else K.Two)
		w.frames(60)
	end
	return w
end

local worst = {}
for _, action in ACTIONS do
	for _, how in { "held", "press" } do
		if action.only and action.only ~= how then
			continue
		end
		for _, ping in { 0, 0.1, 0.2 } do
			local what = string.format("%s, Shift %s, %d ms", action.name, if how == "held" then "held" else "pressed after", ping * 1000)
			local w = newWorld(ping, action)
			local down = false
			local function shift()
				down = true
				w.shift(true)
			end
			-- What needs a sprint to begin gets one, and Shift again right after.
			local needs = action.name == "sliding" or action.name == "vaulting" or action.name == "a wall run"
			local ok, problem = pcall(action.run, w, if how == "held" or needs then shift else function() end)
			if not check(ok, what .. ": " .. tostring(problem)) then
				continue
			end
			local speed = action.speed or FULL
			local frames, clip
			local inAir = w.client.humanoid.FloorMaterial == Enum.Material.Air
			if how == "held" and action.over then
				-- The frame in which it was over.
				frames = if sprints(w, speed) then 1 else 1 + wait(w, speed)
				clip = if w.now.clip == "Sprint" then 1 else 1 + select(2, wait(w, speed))
			else
				if down and how == "press" then
					w.shift(false)
					w.frame()
				end
				if how == "press" then
					w.shift(true)
				end
				frames, clip = wait(w, speed)
			end
			check(frames == 1, string.format("%s: the sprint starts in frame %s", what, tostring(frames)))
			check(inAir or clip == 1, string.format("%s: the clip starts in frame %s", what, tostring(clip)))
			if list then
				print(string.format("  %-52s %s frame(s), clip %s", what, tostring(frames), if inAir then "falling" else tostring(clip)))
			end
			worst[ping] = math.max(worst[ping] or 0, frames)

			-- The next second and a half: it goes on, and the server comes to the same.
			w.walk(AHEAD)
			w.cancels = 0
			local lost, slowest = 0, math.huge
			for _ = 1, 90 do
				w.frame()
				lost += if w.now.state == "Sprint" or w.now.state == "Vault" or w.now.state == "WallRun" then 0 else 1
				slowest = math.min(slowest, w.now.speed)
			end
			check(lost == 0, string.format("%s: it stutters, %d frames without it", what, lost))
			check(slowest >= speed - 0.01, string.format("%s: down to %.1f studs/s after it", what, slowest))
			check(w.cancels == 0, what .. ": the server takes something back")
			w.frames(math.ceil(ping * 60) + 2)
			check(w.server.char:GetAttribute("SprintMultiplier") ~= nil, what .. ": the server doesn't have them sprinting")
			check(math.abs(w.server.humanoid.WalkSpeed - w.client.humanoid.WalkSpeed) < 0.01, string.format("%s: %.1f studs/s here, %.1f on the server", what, w.client.humanoid.WalkSpeed, w.server.humanoid.WalkSpeed))
		end
	end
end

for _, ping in { 0, 0.1, 0.2 } do
	local at = string.format(" (%d ms)", ping * 1000)
	-- Aiming and firing still stop it.
	local w = newWorld(ping, { name = "", gun = 1 })
	w.shift(true)
	w.frames(30)
	w.mouse(AIM, true)
	w.frame()
	check(w.now.state == "Walk" and w.now.speed < 16, "aiming doesn't stop a sprint" .. at)
	w.frames(60)
	check(w.now.state == "Walk" and math.abs(w.now.speed - 16 * 0.8) < 0.01, "a sprint comes back while aiming" .. at)
	w.shift(false)
	w.shift(true)
	w.frame()
	check(w.now.state == "Sprint", "Shift doesn't end aiming" .. at)
	w.frames(60)
	check(w.server.char:GetAttribute("GunAiming") == nil, "the server still has them aiming" .. at)
	w.mouse(AIM, false)
	w.mouse(AIM, true)
	w.frame()
	check(w.now.state == "Walk", "aiming again doesn't stop it" .. at)

	-- Shift held, tapping fire: every shot counts on the server too, and only the first has to
	-- wait for the gun. The later ones never slow them.
	for _, gun in { { slot = 1, gap = 0.22, id = "Warden" }, { slot = 2, gap = 1, id = "Mule" }, { slot = 1, gap = 0.45, id = "Breaker" } } do
		w = newWorld(ping, { name = "", gun = gun.slot, id = gun.id })
		w.shift(true)
		w.frames(30)
		w.shotsTaken, w.shots = 0, 0
		local slowed, late = 0, 0
		for tap = 1, 4 do
			local before = w.shots
			w.mouse(FIRE, true)
			w.frame()
			w.mouse(FIRE, false)
			late += if tap > 1 and w.shots == before then 1 else 0
			-- (The first has to raise the gun.)
			for i = 1, math.floor(gun.gap * 60) - 1 + (if tap == 1 then 10 else 0) do
				slowed += if tap > 1 and w.now.state ~= "Sprint" then 1 else 0
				w.frame()
			end
		end
		w.frames(30)
		check(w.shots == 4, string.format("%s: %d of 4 taps fire%s", gun.id, w.shots, at))
		check(w.shotsTaken == w.shots, string.format("%s: the server takes %d of %d shots%s", gun.id, w.shotsTaken, w.shots, at))
		check(slowed == 0, string.format("%s: tapping fire slows them for %d frames%s", gun.id, slowed, at))
		check(late == 0, string.format("%s: %d taps wait for the gun%s", gun.id, late, at))
	end

	-- A slide in the frame after Shift: the server only just knows of the sprint.
	for frames = 0, 3 do
		w = newWorld(ping)
		w.shift(true)
		w.frames(frames)
		w.tap(K.C)
		w.frames(30)
		check(w.now.state == (if frames == 0 then w.now.state else "Slide") and w.cancels == 0, string.format("a slide %d frames after Shift is taken back%s", frames, at))
	end

	-- Slows end when what they're for ends.
	w = newWorld(ping, { name = "", gun = 1, id = "Kodiak" })
	w.mouse(AIM, true)
	w.frames(40)
	check(math.abs(w.now.speed - 16 * 0.95 * 0.7) < 0.01, "aiming doesn't slow them" .. at)
	w.mouse(AIM, false)
	w.frame()
	check(math.abs(w.now.speed - 16 * 0.95) < 0.01, "the slow of aiming goes on after it" .. at)
	w.mouse(FIRE, true)
	w.frames(30)
	w.mouse(FIRE, false)
	w.frames(20)
	w.tap(K.R)
	local slow = 0
	for _ = 1, 400 do
		w.frame()
		slow += if w.now.speed < 16 * 0.95 - 0.01 then 1 else 0
	end
	check(math.abs(slow / 60 - w.GunConfig.Guns[4].ReloadSeconds) < 0.05, string.format("a reload of %.1f s slows them for %.2f%s", w.GunConfig.Guns[4].ReloadSeconds, slow / 60, at))
	w.tap(K.One)
	w.frame()
	check(w.now.speed == 16, "the slow of a gun goes on after it's away" .. at)

	-- What still stops it.
	for _, block in { "Stunned", "MoveLocked" } do
		w = newWorld(ping)
		w.shift(true)
		w.frames(30)
		w.server.char:SetAttribute(block, true)
		w.Movement.refresh(w.server.char)
		w.frames(30)
		check(w.now.speed == 0 and w.now.state == "Blocked", block .. " doesn't stop them" .. at)
		w.server.char:SetAttribute(block, nil)
		w.Movement.refresh(w.server.char)
		w.frames(math.ceil(ping * 30) + 2)
		check(sprints(w, FULL), "no sprint after " .. block .. at)
	end
	for _, block in { "Held", "Busy" } do
		w = newWorld(ping)
		w.shift(true)
		w.server.char:SetAttribute(block, true)
		w.frames(30)
		check(w.now.state == "Blocked", block .. " doesn't block them" .. at)
	end

	-- Under something low: down there, and up by itself once they're out, with Shift still held.
	w = newWorld(ping)
	w.tap(K.Z)
	w.frames(60)
	local from = w.client.root.Position
	local roof = w.box(from + Vector3.new(0, 1.5, 0), Vector3.new(20, 3, 20))
	w.shift(true)
	w.frames(30)
	check(w.now.state == "Crawl" and w.now.speed == 4, "they stand up into what's above" .. at)
	local up = nil
	for _ = 1, 400 do
		w.frame()
		if not up and w.now.state ~= "Crawl" then
			up = w.client.root.Position.Z
			check(sprints(w, FULL), "out from under it they don't sprint at once" .. at)
		end
	end
	check(up and up < from.Z - 9.9, "they never come up again" .. at)

	-- Stamina: the server's bar empties as fast as before, then there's no sprint until it's back.
	w = newWorld(ping)
	w.shift(true)
	local ran = 0
	for _ = 1, 60 * 60 do
		w.frame()
		if w.now.state ~= "Sprint" then
			break
		end
		ran += 1 / 60
	end
	local S = w.client.game.load("shared/MatchConfig").Sprint
	check(math.abs(ran - S.MaxStamina / S.DrainPerSecond) < 0.1 + ping, string.format("the stamina lasts %.2f s, not %.2f%s", ran, S.MaxStamina / S.DrainPerSecond, at))
	w.frames(30)
	check(w.now.speed == 16 and w.client.player:GetAttribute("Exhausted") == true, "they sprint without stamina" .. at)
	local rest = 0
	while w.now.state ~= "Sprint" and rest < 1200 do
		rest += 1
		w.frame()
	end
	check(rest < 1200, "the held key doesn't work again after a rest" .. at)

	-- A server that says no is believed after a second.
	w = newWorld(ping)
	w.server.remotes.SprintRequest.OnServerEvent = { fire = function() end }
	w.shift(true)
	w.frames(30)
	check(w.now.state == "Sprint", "they wait for the server" .. at)
	w.frames(40)
	check(w.now.state == "Walk" and w.now.speed == 16, "they go on sprinting though the server says no" .. at)

	-- Shift still held in a new body.
	w = newWorld(ping)
	w.shift(true)
	w.frames(10)
	w.client.player.CharacterAdded.fire(w.client.char)
	w.frame()
	check(sprints(w, FULL), "a held Shift is forgotten in a new body" .. at)
end

-- The gun itself, with the real View: up while they tap fire, down smoothly afterwards.
for _, tap in { { id = "Warden", gap = 0.3 }, { id = "Mule", gap = 1 }, { id = "Breaker", gap = 0.5 } } do
	local world = World.new(tap.id)
	world.wall(CFrame.new(0, 0, -60), Vector3.new(400, 400, 2))
	world.placeHunter(CFrame.new(0, -400, 0))
	local function low() -- degrees the barrel is turned away to the side or down
		local look = (world.root.CFrame.Rotation:Inverse() * world.gunRoot.CFrame.Rotation).LookVector
		return math.deg(math.acos(math.clamp(-look.Z, -1, 1)))
	end
	local function frame(count)
		for _ = 1, count or 1 do
			world.frame()
			world.char:SetAttribute("MoveState", world.state)
		end
	end
	frame(60)
	local up = low()
	world.state = "Sprint"
	frame(60)
	local down = low()
	check(down > up + 15, string.format("%s: isn't lowered in a sprint (%.0f and %.0f degrees)", tap.id, up, down))
	local most, shots = 0, #world.hits
	for i = 1, 5 do
		world.press(FIRE, true)
		frame()
		world.press(FIRE, false)
		for _ = 1, math.floor(tap.gap * 60) - 1 do
			frame()
			-- (A shot itself throws it up for a moment.)
			most = math.max(most, if i > 1 then low() else 0)
		end
	end
	local jolt = 0
	world.state = "Walk"
	frame(60)
	world.press(FIRE, true)
	frame()
	world.press(FIRE, false)
	for _ = 1, 80 do
		frame()
		jolt = math.max(jolt, low())
	end
	check(most < jolt + (down - up) / 10, string.format("%s: bounces while tapping, %.0f degrees away (%.0f standing)", tap.id, most, jolt))
	-- Down again, in steps.
	frame(90)
	world.state = "Sprint"
	local last, step, took = low(), 0, nil
	for i = 1, 60 do
		frame()
		step = math.max(step, math.abs(low() - last))
		last = low()
		took = took or (if math.abs(last - down) < 1 then i else nil)
	end
	check(took and took >= 5 and step < (down - up) / 3, string.format("%s: goes down in %s frames, up to %.0f degrees in one", tap.id, tostring(took), step))
	if list then
		print(string.format("  %s: up %.0f, down %.0f, tapping at most %.0f (standing %.0f), down in %s frames", tap.id, up, down, most, jolt, tostring(took)))
	end
end
print(string.format("  frames until a sprint starts, at most: %d (0 ms), %d (100 ms), %d (200 ms)", worst[0] or -1, worst[0.1] or -1, worst[0.2] or -1))
test.finish()
