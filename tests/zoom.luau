--!nocheck
-- Aiming makes the world bigger, but not the own body: where its parts are on a 16:9 screen
-- is the same as with the wide view it was made for (Camera.Aim.BackFov), all the way into
-- aiming and out of it, with any "aim zoom" of the test panel. And the camera, which is
-- further back for that, never goes through a wall behind them, and doesn't tremble there.
-- `-- Kodiak` does only that gun, `-- list` prints the numbers.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./game")
local Body = require("./body")
local World = require("./world")
local CFrame, Vector3 = Game.CFrame, roblox.Vector3

local test = Game.checks("zoom")
local check = test.check
local list = table.find(process.args, "list") ~= nil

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

-- Percent of the screen from its left and its top.
local function onScreen(camera, fov, at)
	local place = camera:PointToObjectSpace(at)
	local tall = math.tan(math.rad(fov / 2)) * -place.Z
	return 50 + place.X / tall / (16 / 9) * 50, 50 - place.Y / tall * 50
end

local function placesOf(world)
	local parts = world.parts()
	return {
		head = parts.head.Position,
		torso = parts.torso.Position,
		["left shoulder"] = parts.torso * Vector3.new(-1, 1, 0),
		["right shoulder"] = parts.torso * Vector3.new(1, 1, 0),
		["left hand"] = parts.leftArm * Vector3.new(0, -1, 0),
		["right hand"] = parts.rightArm * Vector3.new(0, -1, 0),
		muzzle = parts.gun * Body.muzzle(world.gun),
	}
end

for _, id in GUNS do
	local world = World.new(id)
	world.placeHunter(CFrame.new(0, -400, 0))
	world.wall(CFrame.new(0, 0, -60), Vector3.new(400, 400, 2))
	world.settle()
	local C = world.Config.Camera
	local plain = world.seen
	check(math.abs(plain.fov - C.Hold.Fov) < 1e-6, id .. ": another view without aiming")
	check(math.abs((plain.camera.Position - world.camera.Focus.Position).Magnitude - C.Hold.Back) < 1e-3, id .. ": the camera isn't where it was without aiming")

	-- The old camera at this moment: closer and wider, from the same focus.
	local function compare(share, limit, what)
		local focus = world.camera.Focus.Position
		local back = C.Hold.Back + (C.Aim.Back - C.Hold.Back) * share
		local fov = C.Hold.Fov + (C.Aim.BackFov - C.Hold.Fov) * share
		local look = world.seen.camera.LookVector
		local old = CFrame.lookAlong(focus - look * back, look)
		for name, at in placesOf(world) do
			local x0, y0 = onScreen(old, fov, at)
			local x1, y1 = onScreen(world.seen.camera, world.seen.fov, at)
			local off = math.max(math.abs(x1 - x0), math.abs(y1 - y0))
			if name == "head" or name == "torso" then
				check(off <= limit, string.format("%s %s: the %s moves %.1f%% of the screen", id, what, name, off))
			end
			if list and share == 1 and what == "aiming" then
				print(string.format("%-8s %-15s %5.1f %5.1f  ->  %5.1f %5.1f   off by %.1f", id, name, x0, y0, x1, y1, off))
			end
		end
	end

	for _, aiming in { true, false } do
		world.aim(aiming)
		local last = nil
		for frame = 1, 30 do
			world.frame()
			-- How far into it, from the view's width.
			local share = (world.seen.fov - C.Hold.Fov) / (C.Aim.Fov - C.Hold.Fov)
			compare(share, 2.05, string.format("%s, frame %d", if aiming then "into aiming" else "out of aiming", frame))
			local back = (world.seen.camera.Position - world.camera.Focus.Position).Magnitude
			check(not last or math.abs(back - last) < 0.6, string.format("%s: the camera jumps %.2f back", id, math.abs(back - (last or back))))
			last = back
		end
	end
	world.aim(true)
	world.settle()
	compare(1, 2.05, "aiming")
	local back = (world.seen.camera.Position - world.camera.Focus.Position).Magnitude
	check(world.seen.fov == 55, id .. ": not a view of 55 while aiming")
	check(math.abs(back - 2.2 * math.tan(math.rad(43.5)) / math.tan(math.rad(27.5))) < 1e-3, string.format("%s: %.2f studs back", id, back))
	if list then
		print(string.format("%-8s %.2f studs back", id, back))
	end
	for _, fov in { 40, 70, 87 } do
		C.Aim.Fov = fov
		world.settle()
		check(math.abs(world.seen.fov - fov) < 1e-6, id .. ": the aim zoom doesn't count")
		compare(1, 3, "zoom " .. fov)
	end
	C.Aim.Fov = 55

	-- Walls behind them, at every distance, straight and at an angle, while they turn.
	for distance = 0.8, 6, 0.4 do
		world.walls = {}
		world.wall(CFrame.new(0, 0, -60), Vector3.new(400, 400, 2))
		world.wall(CFrame.new(0, 0, distance + 0.5), Vector3.new(60, 60, 1))
		world.look = -Vector3.zAxis
		world.settle()
		local last = nil
		for frame = 1, 40 do
			local angle = math.rad(frame * 0.5)
			world.look = Vector3.new(math.sin(angle), 0.1, -math.cos(angle)).Unit
			world.frame()
			local at = world.seen.camera.Position
			check(at.Z < distance, string.format("%s: the camera is in the wall %.1f behind", id, distance))
			check(not last or (at - last).Magnitude < 0.25, string.format("%s: it trembles at the wall %.1f behind, %.2f", id, distance, if last then (at - last).Magnitude else 0))
			last = at
		end
	end
end
test.finish()
