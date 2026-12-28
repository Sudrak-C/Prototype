--!nocheck
-- The steady climb of the aim (client/Gun/Climb), with the real code around it (tests/world):
-- its speed at 30, 60 and 144 frames a second, over a whole magazine, also aiming and
-- crouching; what comes back afterwards, never to below where they started; no jump of the
-- camera from one frame to the next. And the soft kick of the shotguns.
-- `-- Kodiak` does only that gun, `-- list` prints the numbers.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./game")
local World = require("./world")
local CFrame, Vector3, Enum = Game.CFrame, roblox.Vector3, roblox.Enum

local test = Game.checks("climb")
local check = test.check
local list = table.find(process.args, "list") ~= nil

-- Degrees a second, or a shot.
local WANTED = { Warden = 0, Wasp = 0.8, Shrike = 0.8, Ranger = 1.2, Kodiak = 2.2, Hail = 3.2, Mule = 1.5, Breaker = 1.5 }
local FIRE = Enum.UserInputType.MouseButton1
local RATES = { 30, 60, 144 }

local GUNS = {}
for id in WANTED do
	table.insert(GUNS, id)
end
table.sort(GUNS)
for _, id in GUNS do
	if table.find(process.args, id) then
		GUNS = { id }
		break
	end
end

local function start(id, way)
	local world = World.new(id)
	world.placeHunter(CFrame.new(0, -400, 0))
	world.wall(CFrame.new(0, 0, -60), Vector3.new(900, 900, 2))
	world.state = if way == "crouch" then "Crouch" else "Walk"
	world.char:SetAttribute("MoveState", world.state)
	world.aim(way == "aim")
	world.look = -Vector3.zAxis
	world.settle()
	world.settle()
	return world
end

-- Where the aim is, without the shake: degrees up and to the left.
local function aimOf(world)
	local look = world.CameraShake.steady(world.camera).LookVector
	return math.deg(math.asin(look.Y)), math.deg(math.atan2(-look.X, -look.Z))
end

local function setPitch(world, pitch)
	world.look = CFrame.Angles(math.rad(pitch), 0, 0).LookVector
end

for _, id in GUNS do
	local wanted = WANTED[id]
	local totals = {}
	for _, way in { "hip", "aim", "crouch" } do
		for _, fps in RATES do
			local what = string.format("%s %s at %d fps", id, way, fps)
			local world = start(id, way)
			local gun = world.gun
			local dt = 1 / fps
			local automatic = gun.Mode == "Auto"
			local share = if way == "crouch" then 0.8 else 1
			local from, middle = aimOf(world)
			local times, last, lastSpeed = {}, from, 0
			local mostTurn, mostSide, highest = 0, 0, from
			local fullAt, fullPitch, endAt, endPitch = nil, nil, nil, nil
			local function frame(firing)
				world.last = nil
				world.frame(dt)
				local pitch, side = aimOf(world)
				local speed = (pitch - last) / dt
				if wanted > 0 then
					local most = if automatic then wanted * share * 1.02 + 0.01 else wanted / 0.15 * 1.55
					if firing then
						check(speed <= most, string.format("%s: climbs %.2f degrees a second for a moment", what, speed))
						check(speed >= -1e-3 or not automatic, string.format("%s: goes down by itself while firing", what))
						if automatic and #times > 4 then
							check(speed > wanted * share * 0.97, string.format("%s: stops climbing after shot %d", what, #times))
						end
					end
					-- (Coming back it's at most this fast, from the whole climb.)
					check(math.abs(pitch - last) < 0.3 + 40 * dt, string.format("%s: jumps %.2f degrees", what, pitch - last))
				end
				mostTurn, mostSide = math.max(mostTurn, math.abs(pitch - last)), math.max(mostSide, math.abs(side - middle))
				last, lastSpeed, highest = pitch, speed, math.max(highest, pitch)
				if world.last then
					table.insert(times, world.clock)
				end
				return pitch
			end

			if automatic then
				world.press(FIRE, true)
				while #times < gun.Mag and #times < 1000 and world.clock < 200 do
					local pitch = frame(true)
					if #times == 5 and not fullAt then
						fullAt, fullPitch = world.clock, pitch
					end
				end
				endAt, endPitch = world.clock, last
				world.press(FIRE, false)
				local speed = (endPitch - fullPitch) / (endAt - fullAt)
				check(math.abs(speed - wanted * share) < 0.01 * wanted, string.format("%s: climbs %.3f degrees a second, not %.2f", what, speed, wanted * share))
				-- The first shots less.
				local early = (fullPitch - from) / (fullAt - times[1])
				check(early < speed * 0.85, what .. ": no softer start")
			else
				for shot = 1, gun.Mag do
					local before = last
					world.press(FIRE, true)
					frame(true)
					world.press(FIRE, false)
					check(#times == shot, what .. ": no shot")
					local seconds = world.Config.Climb.RiseSeconds
					local until_ = world.clock + seconds + dt
					while world.clock < until_ do
						frame(true)
					end
					if wanted > 0 then
						check(math.abs(last - before - wanted * share) < 0.01, string.format("%s: climbs %.2f with shot %d", what, last - before, shot))
					end
					while world.clock < times[shot] + 1 / gun.FireRate do
						frame(false)
					end
				end
			end
			-- And back.
			local top = last
			for _ = 1, math.ceil(0.8 * fps) do
				frame(false)
				top = math.max(top, last)
			end
			totals[way] = totals[way] or {}
			table.insert(totals[way], { top - from, last - from })
			if wanted > 0 then
				check(mostSide < 0.3, string.format("%s: drifts %.2f degrees sideways", what, mostSide))
				if automatic then
					local left = (last - from) / (top - from)
					check(left > 0.63 and left < 0.71, string.format("%s: %.0f%% of it stays", what, left * 100))
				end
			else
				check(highest - from < 1, string.format("%s: climbs %.2f", what, highest - from))
			end
		end
		for i = 2, #RATES do
			for k = 1, 2 do
				local one, other = totals[way][1][k], totals[way][i][k]
				check(math.abs(one - other) < 0.02 * one + 0.12, string.format("%s %s: %.2f degrees at 30 fps, %.2f at %d", id, way, one, other, RATES[i]))
			end
		end
	end
	if list then
		for _, way in { "hip", "aim", "crouch" } do
			local text = {}
			for i, t in totals[way] do
				table.insert(text, string.format("%d fps: %.2f, then %.2f", RATES[i], t[1], t[2]))
			end
			print(string.format("%-8s %-7s %s", id, way, table.concat(text, "   ")))
		end
	end

	-- The player pulls the mouse down: it never goes to below where they started, or to
	-- below where they pulled it to.
	for _, pulled in { -3, -0.5, 0, 0.1, 0.6 } do
		local world = start(id, "hip")
		setPitch(world, 2)
		world.frame()
		local from = aimOf(world)
		world.press(FIRE, true)
		for _ = 1, 40 do
			world.frame()
		end
		world.press(FIRE, false)
		world.frames(3)
		setPitch(world, from + pulled)
		world.frame()
		local least = 90
		for _ = 1, 60 do
			world.frame()
			least = math.min(least, (aimOf(world)))
		end
		if wanted > 0 then
			check(least >= from + math.min(pulled, 0) - 0.02, string.format("%s, pulled to %.1f: it goes %.2f below the start", id, pulled, from - least))
		end
	end
	-- Looking far up: the shot doesn't pull the view down to its own limit.
	do
		local world = start(id, "hip")
		setPitch(world, 79)
		world.frames(2)
		local from = aimOf(world)
		world.press(FIRE, true)
		world.frames(30)
		check(aimOf(world) > from - 0.5, string.format("%s: looking up it drops from %.1f to %.1f", id, from, aimOf(world)))
	end

	-- The shotguns' kick: up in one move, back in one, and nothing at the start or the end.
	local world = start(id, "hip")
	local smooth = world.gun.Recoil.Smooth
	if smooth then
		world.press(FIRE, true)
		world.frame(1 / 240)
		world.press(FIRE, false)
		local fired = world.clock
		local lastUp, lastPush, falling, turns, peak, peakAt = 0, nil, false, 0, 0, 0
		local steps, body = {}, 0
		local rest = world.parts().torso
		local pumpAt = nil
		while world.clock < fired + 0.7 do
			world.frame(1 / 240)
			local up = math.deg(math.asin(world.seen.camera.LookVector.Y)) - aimOf(world)
			local step = up - lastUp
			if math.abs(step) > 1e-3 and (step < 0) ~= falling then
				falling = step < 0
				turns += 1
			end
			if up > peak then
				peak, peakAt = up, world.clock - fired
			end
			table.insert(steps, step)
			lastUp = up
			body = math.max(body, (world.parts().torso.Position - rest.Position).Magnitude)
			if world.Pump and world.Pump.Transform.Position.Magnitude > 1e-3 and not pumpAt then
				pumpAt = world.clock - fired
				if id == "Mule" then
					check(up < peak * 0.25, string.format("%s: pumps with %.0f%% of the kick left", id, up / peak * 100))
				end
			end
			if world.clock > fired + smooth.Peak + smooth.Settle + 0.01 then
				check(math.abs(up) < 0.02, string.format("%s: still %.2f degrees up after it", id, up))
			end
		end
		check(turns == 1, string.format("%s: the kick changes its direction %d times", id, turns))
		check(math.abs(peakAt - 0.05) < 0.01, string.format("%s: the top is after %.3f seconds", id, peakAt))
		check(math.abs(peak - 1.5 * world.gun.Recoil.Punch) < 0.3, string.format("%s: kicks %.1f degrees", id, peak))
		check(steps[1] < peak * 0.05, string.format("%s: jumps %.2f degrees at the start", id, steps[1]))
		check(body > 0.06, string.format("%s: the body moves %.2f studs", id, body))
		if list then
			print(string.format("%-8s kick %.1f degrees after %.3f s, body %.2f studs back, pump after %.2f s", id, peak, peakAt, body, pumpAt or -1))
		end
	end

	-- "camera shake" at 0: no kick at all, but the same climb.
	if wanted > 0 then
		local still = start(id, "hip")
		still.Config.Punch.Share = 0
		still.press(FIRE, true)
		still.frames(40)
		check(still.seen.camera.LookVector:FuzzyEq(still.CameraShake.steady(still.camera).LookVector, 1e-5), id .. ": shakes with camera shake at 0")
		check(aimOf(still) > wanted * 0.4, id .. ": no climb with camera shake at 0")
	end
end
test.finish()
