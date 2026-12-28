--!nocheck
-- Every shot goes exactly where the crosshair is, and the barrel points there: from the hip
-- and aiming, near, middle and far, against walls and bodies, at every zoom distance, up
-- and down, with walls right beside or in front of the player, and while a burst shakes the
-- view. Also that nothing of the own body is in front of the crosshair. Runs the real code
-- (tests/world). `-- Kodiak` does only that gun, `-- list` prints the numbers.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./game")
local World = require("./world")
local CFrame, Vector3 = Game.CFrame, roblox.Vector3

local test = Game.checks("shots")
local check = test.check
local list = table.find(process.args, "list") ~= nil
local worst = { miss = 0, server = 0, barrel = 0, pixels = 0, head = 9, gun = 9 }

local SCREEN = 1080
local ZOOMS = { -3, 0, 3, 6 } -- turns of the wheel: 3.5, 5.3, 7.1 and 8.9 studs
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

local function nearestHit(world, from, way)
	local wall = world.cast(from, way * 1000)
	return if wall then wall.Position else nil
end

-- The place the crosshair is on, past the own body. (That it's drawn there, also while a shot
-- shakes the view, is part 3.)
local function crosshair(world)
	local view = world.CameraShake.steady(world.camera)
	local look = view.LookVector
	local start = view.Position + look * math.max((world.root.Position - view.Position):Dot(look), 0)
	return nearestHit(world, start, look), start, look
end

-- How far a place is from the crosshair's line, seen from the camera: degrees from it to
-- the nearest corner or edge of a box. 0 = in front of it.
local function covers(world, frame, size, to)
	local view = world.seen.camera
	local from, way = frame:PointToObjectSpace(view.Position), frame:VectorToObjectSpace(view.LookVector)
	local distance = (to - view.Position).Magnitude
	local least = 90
	for i = 0, 200 do
		local at = from + way * (distance * i / 200)
		local off = Vector3.new(
			math.max(math.abs(at.X) - size.X / 2, 0),
			math.max(math.abs(at.Y) - size.Y / 2, 0),
			math.max(math.abs(at.Z) - size.Z / 2, 0)
		)
		least = math.min(least, math.deg(math.atan2(off.Magnitude, distance * i / 200 + 0.01)))
	end
	return least
end

local function clear(world, what, to)
	local parts = world.parts()
	local one = Vector3.new(1, 2, 1)
	for name, size in { head = Vector3.new(1.25, 1.25, 1.25), torso = Vector3.new(2, 2, 1), rightArm = one, leftArm = one } do
		local angle = covers(world, parts[name], size, to)
		if name == "head" then
			worst.head = math.min(worst.head, angle)
		end
		check(angle > 2, string.format("%s: the own %s is in front of the crosshair (%.1f)", what, name, angle))
	end
	-- The gun as a bar from its stock to the muzzle, half a stud high.
	local muzzle = world.gunRoot.CFrame:PointToObjectSpace(world.muzzleNow())
	local bar = world.gunRoot.CFrame * CFrame.new(0, muzzle.Y - 0.05, muzzle.Z / 2 + 0.4)
	local angle = covers(world, bar, Vector3.new(0.25, 0.5, math.abs(muzzle.Z) + 0.8), to)
	worst.gun = math.min(worst.gun, angle)
	check(angle > 1, string.format("%s: the own gun is in front of the crosshair (%.1f)", what, angle))
end

local function shoot(world, what, bodies)
	local goal, start, look = crosshair(world)
	if not check(goal ~= nil, what .. ": no goal") then
		return
	end
	world.ends, world.landed, world.last, world.damage = nil, {}, nil, 0
	world.click()
	if not check(world.last ~= nil and world.ends ~= nil, what .. ": no shot") then
		return
	end
	local _, origin, direction = table.unpack(world.last)
	-- The middle of the spread goes through the crosshair's place.
	local offset = goal - origin
	local miss = (offset - direction * offset:Dot(direction)).Magnitude
	worst.miss = math.max(worst.miss, miss)
	check(miss < 0.03 and offset:Dot(direction) > -0.01, string.format("%s: the shot misses the crosshair by %.2f", what, miss))
	if world.gun.Pellets == 1 and not bodies then
		local shown = (world.ends[1] - goal).Magnitude
		check(shown < 0.12, string.format("%s: the client's bullet lands %.2f off", what, shown))
		local landed = (world.landed[1].at - goal).Magnitude
		worst.server = math.max(worst.server, landed)
		check(landed < 0.12, string.format("%s: the server's bullet lands %.2f off", what, landed))
	end
	-- The barrel, once it's up: at the same place, if that's not right in front of it.
	if (goal - start).Magnitude >= 6 then
		-- (Once the gun has come back from the kick.)
		local smooth = world.gun.Recoil.Smooth
		local seconds = if smooth then smooth.Peak + smooth.Settle else world.Config.Kick.Seconds
		world.frames(math.ceil(seconds * world.gun.Recoil.Slower * 60) + 3)
		local muzzle, barrel = world.muzzleNow(), world.gunRoot.CFrame.LookVector
		local now, from = crosshair(world)
		local way = if now then (now - muzzle).Unit else barrel
		-- Lying down it doesn't go into the floor, and the crosshair may have climbed on to
		-- something else in the meantime.
		local floor = world.state == "Crawl" and way.Y < -0.09
		if now and not floor and math.abs((now - from).Magnitude - (goal - start).Magnitude) < 0.5 then
			local angle = math.deg(math.acos(math.clamp(way:Dot(barrel), -1, 1)))
			worst.barrel = math.max(worst.barrel, angle)
			check(angle < 0.5, string.format("%s: the barrel points %.2f degrees beside it", what, angle))
		end
	end
	world.settle()
	world.refill()
end

local function newWorld(id)
	local world = World.new(id)
	local Muzzle = require("./body").muzzle(world.gun)
	function world.muzzleNow()
		return world.gunRoot.CFrame:PointToWorldSpace(Muzzle)
	end
	world.placeHunter(CFrame.new(0, -400, 0))
	world.settle()
	return world
end

local function look(pitch, yaw)
	return (CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(pitch), 0, 0)).LookVector
end

-- 1. Walls straight ahead, floors and ceilings, and a Hunter.
for _, id in GUNS do
	local world = newWorld(id)
	local at = 0
	for _, turns in ZOOMS do
		world.wheel(at - turns) -- (towards the screen's top is closer)
		at = turns
		for _, aiming in { false, true } do
			world.aim(aiming)
			for _, distance in { 1.2, 2, 3, 4.5, 7, 15, 45, math.min(180, world.gun.Range * 0.85) } do
				for _, pitch in { 0, 35, -35 } do
					if pitch ~= 0 and distance > 20 then
						continue
					end
					local what = string.format("%s zoom %d %s wall %.1f pitch %d", id, turns, if aiming then "aim" else "hip", distance, pitch)
					local way = look(pitch, 0)
					world.look = way
					world.walls = {}
					local middle = world.root.Position + Vector3.new(0, 1.5, 0)
					world.wall(CFrame.lookAlong(middle + way * (distance + 1), way), Vector3.new(60, 60, 2))
					world.settle()
					local goal = crosshair(world)
					if goal and pitch == 0 then
						clear(world, what, goal)
					end
					shoot(world, what)
				end
			end
			-- A Hunter in the crosshair: the server takes the hit.
			world.walls = {}
			world.wall(CFrame.new(0, 0, -300), Vector3.new(400, 400, 2))
			for _, distance in { 2.5, 5, 12, 40, 80 } do
				local what = string.format("%s zoom %d %s Hunter %.1f", id, turns, if aiming then "aim" else "hip", distance)
				if world.gun.Pellets > 1 and distance > 12 then
					continue -- the pellets fly around him
				end
				world.look = look(0, 0)
				world.settle()
				local _, start, way = crosshair(world)
				-- His chest is on the crosshair's line.
				world.placeHunter(CFrame.new(start + way * distance))
				world.frames(3)
				world.damage, world.headshots = 0, 0
				world.click()
				check(world.damage > 0, what .. ": no hit")
				world.settle()
				world.refill()
				world.placeHunter(CFrame.new(0, -400, 0))
			end
		end
	end
end

-- 2. Close to walls on every side, in corners and behind low cover, standing and low.
for _, id in GUNS do
	local world = newWorld(id)
	local root = world.root.Position
	local scenes = {
		["wall on the right"] = { { CFrame.new(1.6, 3, 0), Vector3.new(1, 12, 30) } },
		["wall on the left"] = { { CFrame.new(-1.6, 3, 0), Vector3.new(1, 12, 30) } },
		["corner on the right ahead"] = { { CFrame.new(3.4, 3, -2.2), Vector3.new(4, 12, 1) } },
		["corner on the left ahead"] = { { CFrame.new(-1.4, 3, -2.2), Vector3.new(4, 12, 1) } },
		["low cover ahead"] = { { CFrame.new(0, 1.6, -2), Vector3.new(8, 4, 1) } },
		["low ceiling"] = { { CFrame.new(0, 7, 0), Vector3.new(30, 1, 30) } },
		["pillar ahead"] = { { CFrame.new(0.6, 3, -3), Vector3.new(1, 12, 1) } },
		["wall behind"] = { { CFrame.new(0, 3, 2.2), Vector3.new(30, 12, 1) } },
		["in a corridor"] = { { CFrame.new(2, 3, 0), Vector3.new(1, 12, 30) }, { CFrame.new(-2, 3, 0), Vector3.new(1, 12, 30) } },
	}
	for name, boxes in scenes do
		for _, aiming in { false, true } do
			for _, stance in { "Walk", "Crouch", "Crawl" } do
				for _, yaw in { 0, 25, -25 } do
					for _, pitch in { 0, -12, 12 } do
						world.walls = {}
						for _, box in boxes do
							world.wall(box[1], box[2])
						end
						world.wall(CFrame.new(0, 0, -30), Vector3.new(400, 400, 2))
						world.state = stance
						world.char:SetAttribute("MoveState", stance)
						world.CameraLock.setHeight(if stance == "Walk" then 0 elseif stance == "Crouch" then -0.6 else -2.4, 0)
						world.aim(aiming)
						world.look = look(pitch, yaw)
						world.settle()
						local what = string.format("%s, %s, %s %s yaw %d pitch %d", id, name, if aiming then "aim" else "hip", stance, yaw, pitch)
						-- Where there's no room beside the player the camera goes over the head,
						-- so only looking down can the head be in the way then.
						local goal = crosshair(world)
						if goal and stance == "Walk" and yaw == 0 and pitch >= 0 and not aiming then
							clear(world, what, goal)
						end
						shoot(world, what)
					end
				end
			end
		end
	end
end

-- 3. The crosshair on the screen, while a burst shakes the view and the aim climbs: on what's
-- being shot at, near and far.
for _, id in GUNS do
	for _, case in { { false, 40 }, { true, 8 }, { true, 40 }, { true, 140 } } do
		local aiming, away = table.unpack(case)
		local world = newWorld(id)
		away = math.min(away, world.gun.Range * 0.85)
		world.wall(CFrame.new(0, 0, -away), Vector3.new(400, 400, 2))
		world.aim(aiming)
		world.look = look(5, 10)
		world.settle()
		local all = nil
		for _, gui in world.game.services.Players.LocalPlayer:FindFirstChild("PlayerGui").children do
			if gui.Name == "GunCrosshair" then
				all = gui.children[1]
				check(gui.ScreenInsets == roblox.Enum.ScreenInsets.None, "the crosshair isn't laid out over the whole screen")
			end
		end
		world.press(roblox.Enum.UserInputType.MouseButton1, true)
		for frame = 1, 90 do
			world.last = nil
			world.frame()
			if world.last then
				local _, origin, direction = table.unpack(world.last)
				local wall = world.cast(origin, direction * 500)
				local place = world.seen.camera:PointToObjectSpace(wall.Position)
				local scale = SCREEN / 2 / math.tan(math.rad(world.seen.fov / 2)) / -place.Z
				local shown = all.Position
				local off = math.sqrt((place.X * scale - shown.X.Offset) ^ 2 + (-place.Y * scale - shown.Y.Offset) ^ 2)
				worst.pixels = math.max(worst.pixels, off)
				check(off < 2, string.format("%s %s wall %.0f frame %d: the crosshair is %.1f pixels beside the bullet", id, if aiming then "aim" else "hip", away, frame, off))
			end
		end
	end
end

if list then
	for name, value in worst do
		print(string.format("   worst %-7s %.3f", name, value))
	end
end
test.finish()
