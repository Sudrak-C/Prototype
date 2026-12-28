--!nocheck
-- Every gun through a whole sprint jump and a slide jump, with the Survivor's real clips
-- (tests/clips) and the real code (tests/world). In the air both arms do what the clip does and
-- the gun stays in the right hand, points forward and touches neither the head, the torso nor
-- the legs. Nothing jumps: not taking off, not landing (sprinting on or standing), not when
-- they fire, aim or reload in the air, not when they land in a reload. A jump that isn't out of
-- a sprint is as it was. `-- Kodiak` does only that gun, `-- list` prints the numbers.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./game")
local Body = require("./body")
local GUNS = require("./guns")
local World = require("./world")
local CFrame, Vector3, Enum = Game.CFrame, roblox.Vector3, roblox.Enum

local test = Game.checks("leap")
local check = test.check
local list = table.find(process.args, "list") ~= nil

-- Small steps: what's only fast gets smaller with them, what jumps doesn't. What the clip
-- itself does in a step comes on top of these.
local DT = 1 / 240
local MOST = { turn = 11, move = 0.36 } -- of one joint in one step, degrees and studs
local FORWARD = math.cos(math.rad(20)) -- of the barrel, from where the chest or the body faces
local LANDS = { Jump = 1.05, SlideJump = 0.55 } -- seconds in the air

local WAYS = {
	{ name = "sprint jump" },
	{ name = "and stops", stops = true },
	{ name = "lets go of sprint in the air", stops = true, walks = 0.3 },
	{ name = "fires early", fire = 0.12 },
	{ name = "fires", fire = 0.4 },
	{ name = "fires falling", fire = 0.75 },
	{ name = "aims", aim = 0.4 },
	{ name = "reloads before", reload = -0.1 },
	{ name = "reloads", reload = 0.25 },
	{ name = "reload just over", reload = -99 },
	{ name = "a short hop", lands = 0.18 },
	{ name = "slide jump", clip = "SlideJump" },
	{ name = "slide jump and stops", clip = "SlideJump", stops = true },
	{ name = "slide jump, fires", clip = "SlideJump", fire = 0.25 },
	{ name = "not a sprint", normal = true },
}

-- What of the gun could touch something: boxes from Root, a little thicker than it is.
local function boxesOf(gun)
	local known, scale = GUNS[gun.Id], gun.Scale
	local back = if gun.Pose.Stock then gun.Pose.Stock.Z else 0.35
	local list = {}
	local function add(from, to)
		table.insert(list, { at = (from + to) / 2 * scale, size = (to - from) * scale })
	end
	local top = known.muzzle.Y + 0.1
	add(Vector3.new(-0.13, math.min(known.left.Y, top - 0.3), known.muzzle.Z), Vector3.new(0.13, top, back))
	add(Vector3.new(-0.1, -0.35, -0.12), Vector3.new(0.1, 0.1, 0.18)) -- the grip
	if known.mag then
		add(known.mag - Vector3.new(0.1, known.magHeight / 2, 0.15), known.mag + Vector3.new(0.1, known.magHeight / 2, 0.15))
	end
	return list
end

-- How deep two boxes are in each other; 0 or less = apart (all 15 directions).
local function depth(placeA, sizeA, placeB, sizeB)
	local a = { placeA.XVector, placeA.YVector, placeA.ZVector }
	local b = { placeB.XVector, placeB.YVector, placeB.ZVector }
	local halfA, halfB = { sizeA.X / 2, sizeA.Y / 2, sizeA.Z / 2 }, { sizeB.X / 2, sizeB.Y / 2, sizeB.Z / 2 }
	local between = placeB.Position - placeA.Position
	local least = math.huge
	local function along(way)
		if way.Magnitude < 1e-3 then
			return
		end
		way = way.Unit
		local reach = 0
		for i = 1, 3 do
			reach += halfA[i] * math.abs(a[i]:Dot(way)) + halfB[i] * math.abs(b[i]:Dot(way))
		end
		least = math.min(least, reach - math.abs(between:Dot(way)))
	end
	for i = 1, 3 do
		along(a[i])
		along(b[i])
		for j = 1, 3 do
			along(a[i]:Cross(b[j]))
		end
	end
	return least
end

-- (Only the turn of the neck is kept, and the slide jump moves it by a hair.)
local function same(a, b)
	return a.Rotation:FuzzyEq(b.Rotation, 1e-3) and (a.Position - b.Position).Magnitude < 0.02
end

local SOLID = {
	head = Vector3.new(1.2, 1.2, 1.2),
	torso = Vector3.new(2, 2, 1),
	rightLeg = Vector3.new(1, 2, 1),
	leftLeg = Vector3.new(1, 2, 1),
}

for id in GUNS do
	if #process.args > (if list then 1 else 0) and not table.find(process.args, id) then
		continue
	end
	local worst = { turn = 0, move = 0, forward = 1, aside = 1, deep = {}, at = "" }
	for _, way in WAYS do
		local what = id .. ", " .. way.name
		local world = World.new(id, { pausing = true })
		local gun = world.gun
		local boxes = boxesOf(gun)
		world.wall(CFrame.new(0, 0, -200), Vector3.new(400, 400, 2))
		world.placeHunter(CFrame.new(0, -400, 0))

		-- The clips, blended into each other like Locomotion has them.
		local now, sprints = nil, true
		local layers = { { clip = if way.normal then "Stand" else "Sprint", at = 0, fade = 0.001, weight = 1 } }
		local function go(clip, fade)
			table.insert(layers, { clip = clip, at = 0, fade = fade, weight = 0 })
		end
		local function pose()
			local all = nil
			for _, layer in layers do
				layer.at += DT
				layer.weight = math.min(layer.weight + DT / layer.fade, 1)
				local own
				if layer.clip == "Stand" then
					own = {}
					for name in Body.REST do
						own[name] = CFrame.identity
					end
				else
					own = Body.moment(layer.clip, layer.at)
				end
				if not all then
					all = own
				else
					for name, place in own do
						all[name] = all[name]:Lerp(place, layer.weight)
					end
				end
			end
			while layers[2] and layers[2].weight >= 1 do
				table.remove(layers, 1)
			end
			return all
		end
		local clipNow
		local function step()
			local state = if way.normal or not sprints then "Walk" else "Sprint"
			world.state = if state == "Sprint" and world.clock < world.pausedUntil then "Walk" else state
			world.char:SetAttribute("MoveState", world.state)
			clipNow = pose()
			for name, joint in world.joints do
				joint.Transform = clipNow[name]
			end
			world.frame(DT)
		end
		local function snapshot()
			local all = {}
			for name, joint in world.joints do
				all[name] = joint.C0 * joint.Transform * joint.C1:Inverse()
			end
			local at = world.parts()
			all.gun = at.torso:ToObjectSpace(at.gun)
			return all
		end

		for _ = 1, 240 do
			step()
		end
		world.refill()
		if way.reload then
			for _ = 1, 3 do
				world.click()
				for _ = 1, 170 do
					step()
				end
			end
		end
		local reloadFor = world.Config.ShellStart + (gun.ShellSeconds or 0) * 3
		local reloadAt = way.reload
		if reloadAt == -99 then
			reloadAt = -(if gun.Reload == "Shell" then reloadFor else gun.ReloadSeconds) + 0.02
		end
		local clip = way.clip or "Jump"
		local lands = way.lands or LANDS[clip]
		local start = math.min((reloadAt or 0) - 0.1, -0.3)
		local last, lastClip = snapshot(), clipNow
		local pressed, loaded, carried = false, false, 0
		local _, length = Body.moment(clip, 0)
		local fell, landed, took = false, false, false
		for i = 0, math.ceil((lands + 1 - start) / DT) do
			local t = start + i * DT
			if t >= 0 and not took then
				took = true
				world.leaping = not way.normal
				go(clip, if clip == "Jump" then 0.1 else 0.1)
			end
			if took and not fell and t >= length and t < lands then
				fell = true
				go("Fall", 0.3)
			end
			if took and not landed and t >= lands then
				landed = true
				world.leaping = false
				sprints = not way.stops
				go(if way.stops or way.normal then "Stand" else "Sprint", 0.2)
			end
			if way.walks and t >= way.walks then
				sprints = false
			end
			if way.fire and t >= way.fire and not pressed then
				pressed = true
				world.last = nil
				world.press(Enum.UserInputType.MouseButton1, true)
			elseif way.fire and pressed and t >= way.fire + 0.08 then
				world.press(Enum.UserInputType.MouseButton1, false)
			end
			if way.aim and t >= way.aim and not pressed then
				pressed = true
				world.aim(true)
			elseif way.aim and pressed and t >= way.aim + 0.25 then
				world.aim(false)
			end
			if reloadAt and t >= reloadAt and not pressed then
				pressed = true
				world.key(Enum.KeyCode.R)
			end
			step()

			local text = string.format("%s at %.2f s", what, t)
			local joints = snapshot()
			for name, place in joints do
				local turn = math.deg(select(2, (last[name]:Inverse() * place):ToAxisAngle()))
				local move = (place.Position - last[name].Position).Magnitude
				local arm = if name == "gun" then "rightArm" else name
				local a, b = lastClip[arm], clipNow[arm]
				turn = math.max(turn - math.deg(select(2, (a:Inverse() * b):ToAxisAngle())), 0)
				if name ~= "gun" then
					move = math.max(move - (a.Position - b.Position).Magnitude, 0)
				end
				check(turn <= MOST.turn, string.format("%s: %s turns %.1f degrees in 1/240 s", text, name, turn))
				check(move <= MOST.move, string.format("%s: %s moves %.2f studs in 1/240 s", text, name, move))
				if turn > worst.turn then
					worst.turn, worst.at = turn, text .. " " .. name
				end
				worst.move = math.max(worst.move, move)
			end
			last, lastClip = joints, clipNow

			local loading = world.char:GetAttribute("GunReloadAt") ~= nil
			loaded = loaded or loading
			if world.leaping and not loading then
				check(way.fire or way.aim or world.char:GetAttribute("GunLeap") == true, text .. ": the others aren't told")
			end
			-- All the way in it: nothing done for a moment.
			local quiet = took and not landed and not way.normal and t > 0.12 and not (way.fire and t > way.fire - 0.01) and not (way.aim and t > way.aim - 0.01) and not reloadAt
			local at = world.parts()
			if quiet then
				carried += 1
				for _, name in { "root", "neck", "rightArm", "leftArm", "rightLeg", "leftLeg" } do
					check(same(world.joints[name].Transform, clipNow[name]), text .. ": " .. name .. " doesn't do what the clip does")
				end
				local hand = at.rightArm:PointToObjectSpace(at.gun.Position)
				check(math.abs(hand.Y + 1) < 0.1 and math.abs(hand.X) <= 0.5 and math.abs(hand.Z) <= 0.5, text .. ": the gun isn't on the end of the right arm")
				local look = world.root.CFrame:VectorToObjectSpace(at.gun.LookVector)
				local chest = (world.root.CFrame:VectorToObjectSpace(at.torso.LookVector) * Vector3.new(1, 0, 1)).Unit
				local forward = math.max(-look.Z, look:Dot(chest))
				worst.forward = math.min(worst.forward, forward)
				worst.aside = math.min(worst.aside, -look.Z)
				check(forward >= FORWARD and look.Y < 0.02 and look.Y > -0.45, string.format("%s: the barrel points %.2f %.2f %.2f", text, look.X, look.Y, look.Z))
			elseif way.normal and took and not landed then
				check(world.char:GetAttribute("GunLeap") == nil, text .. ": carried in a normal jump")
			end
			if took and not way.normal and not loading and t < lands + 0.15 then
				for part, size in SOLID do
					for _, box in boxes do
						local deep = depth(at[part], size, at.gun * CFrame.new(box.at), box.size)
						local key = part .. (if quiet then "" else " (going over)")
						if deep > (worst.deep[key] or { 0 })[1] then
							worst.deep[key] = { deep, text }
						end
						check(part ~= "head" or deep <= 0.15, string.format("%s: the gun goes %.2f studs through the head", text, deep))
						if quiet then
							check(deep <= 0.02, string.format("%s: the gun is %.2f studs in the %s", text, deep, part))
						end
					end
				end
			end
		end
		if way.fire then
			check(world.last ~= nil, what .. ": no shot")
		elseif reloadAt then
			check(loaded, what .. ": no reload")
		elseif not way.normal and not way.aim then
			check(carried > 0, what .. ": never carried")
		end
	end
	if list then
		print(string.format("%-8s fastest %.1f degrees (%s), %.2f studs a step; barrel at most %.0f degrees off, %.0f with the chest in the slide jump", id, worst.turn, worst.at, worst.move, math.deg(math.acos(worst.forward)), math.deg(math.acos(worst.aside))))
		for part, deep in worst.deep do
			print(string.format("   %-24s %.2f  %s", part, deep[1], deep[2]))
		end
	end
end
test.finish()
