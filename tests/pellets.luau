--!nocheck
-- The shotguns' pellets, with the real code (tests/world): every shot fires 9, shows 9 (a
-- tracer and a puff on the wall each), has 9 checked by the server and tells the others about
-- 9, in one message. They're spread over the circle, differently each time, and land inside
-- the real spread on every screen, zoom and field of view, of which the crosshair is a smaller
-- picture (Hud.Ring.Size). The damage of all of them is one
-- hit. And the crosshairs of all guns: small, white, without an outline, the same on every side.
-- `-- list` prints the numbers.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./game")
local World = require("./world")
local CFrame, Vector3, Vector2 = Game.CFrame, roblox.Vector3, roblox.Vector2

local test = Game.checks("pellets")
local check = test.check
local list = table.find(process.args, "list") ~= nil

local COUNT = 9
local SCREENS = { Vector2.new(1920, 1080), Vector2.new(1366, 768), Vector2.new(3440, 1440), Vector2.new(667, 375), Vector2.new(1281, 801) }

local function crosshairOf(world)
	for _, gui in world.game.services.Players.LocalPlayer:FindFirstChild("PlayerGui").children do
		if gui.Name == "GunCrosshair" then
			local all = gui.children[1]
			local parts = { gui = gui, all = all, lines = {}, marks = {}, rings = {} }
			for _, child in all.children do
				if child.Name == "Line" then
					table.insert(parts.lines, child)
				elseif child.Name == "Mark" then
					table.insert(parts.marks, child)
				else
					if child.Name == "Ring" then
						table.insert(parts.rings, child)
					end
					parts[child.Name] = child
				end
			end
			return parts
		end
	end
	return nil
end

for _, id in { "Mule", "Breaker" } do
	local world = World.new(id, { spread = true, effects = true, others = { 40, 150 } })
	local gun = world.gun
	local Effects = world.game.load("client/Gun/Effects")
	local Packet = world.game.load("shared/GunPacket")
	local hair = crosshairOf(world)
	world.placeHunter(CFrame.new(0, -400, 0))
	check(gun.Pellets == COUNT, id .. ": GunConfig doesn't say 9 pellets")
	local shots, lastPattern, widest, middle, circles = 0, nil, 0, 0, {}

	for _, screen in SCREENS do
		hair.gui.AbsoluteSize = screen
		for _, notches in { 0, 3, -6 } do
			world.wheel(notches)
			for _, way in { "hip", "aim", "crouch", "just aiming", "just not aiming" } do
				for _, distance in { 12, 25, 60 } do
					local what = string.format("%s %s, %dx%d, zoom %d, wall %d", id, way, screen.X, screen.Y, notches, distance)
					world.walls = {}
					world.wall(CFrame.new(0, 0, -distance - 1), Vector3.new(400, 400, 2))
					world.state = if way == "crouch" then "Crouch" else "Walk"
					world.char:SetAttribute("MoveState", world.state)
					world.aim(way == "aim" or way == "just not aiming")
					world.look = -Vector3.zAxis -- (the shots before made the aim climb)
					world.settle()
					world.settle()
					world.refill()
					if way == "just aiming" or way == "just not aiming" then
						world.aim(way == "just aiming")
						world.frames(2) -- halfway there
					end
					world.last, world.landed, world.told, world.hits = nil, {}, {}, {}
					world.click()
					if not check(world.last ~= nil, what .. ": no shot") then
						continue
					end
					shots += 1

					-- Shown.
					local count = Effects.count()
					check(count.tracers == COUNT, string.format("%s: %d tracers", what, count.tracers))
					check(count.impacts == COUNT, string.format("%s: %d puffs", what, count.impacts))
					-- Checked by the server.
					check(#world.landed == COUNT, string.format("%s: the server has %d pellets", what, #world.landed))
					-- Told to the others, near and far: one message each.
					check(#world.told == 2, string.format("%s: %d messages for 2 others", what, #world.told))
					for _, message in world.told do
						local _, _, told = Packet.readShots(message.data)
						check(#told == 1 and #told[1].ends == COUNT, what .. ": the others don't get 9 pellets")
						for i, at in told[1].ends do
							check((at - world.landed[i].at).Magnitude < 0.05, what .. ": the others see a pellet elsewhere")
						end
					end

					-- Spread: over the whole circle, never in one spot, another pattern each time.
					local _, origin, direction, spread = table.unpack(world.last)
					local frame = Game.CFrame.lookAlong(origin, direction)
					local size = math.tan(math.rad(spread))
					local quarters, pattern, out = {}, {}, 0
					for i, pellet in world.landed do
						local place = frame:PointToObjectSpace(pellet.at)
						local flat = Vector2.new(place.X, place.Y) / -place.Z / size
						pattern[i] = flat
						out = math.max(out, flat.Magnitude)
						quarters[(if flat.X > 0 then 1 else 0) + (if flat.Y > 0 then 2 else 0)] = true
						check(flat.Magnitude <= 1.001, what .. ": a pellet is outside the spread")
						for j = 1, i - 1 do
							check((flat - pattern[j]).Magnitude > 0.02, what .. ": two pellets in one spot")
						end
					end
					local sides = 0
					for _ in quarters do
						sides += 1
					end
					check(sides >= 3 and out > 0.9, string.format("%s: they don't fill the circle (%d sides, %.2f)", what, sides, out))
					local same = 0
					for i, flat in pattern do
						same += if lastPattern and (flat - lastPattern[i]).Magnitude < 0.02 then 1 else 0
					end
					check(same < 3, what .. ": the same pattern as before")
					lastPattern = pattern

					-- Inside the real circle on the screen: the drawn one is Ring.Size of that.
					local radius = hair.Ring.Size.X.Offset / 2 + world.Config.Hud.Ring.Thickness
					circles[string.format("%s %d", way, screen.Y)] = radius
					local real = (radius + 0.5) / world.Config.Hud.Ring.Size
					local scale = screen.Y / 2 / math.tan(math.rad(world.seen.fov / 2))
					for _, pellet in world.landed do
						local place = world.seen.camera:PointToObjectSpace(pellet.at)
						local x = place.X / -place.Z * scale - hair.all.Position.X.Offset
						local y = -place.Y / -place.Z * scale - hair.all.Position.Y.Offset
						local share = math.sqrt(x * x + y * y) / real
						widest = math.max(widest, share)
						middle += share
						check(share <= 1.03, string.format("%s: a pellet lands outside the spread, %.2f", what, share))
					end
					local shown = math.tan(math.rad(spread)) * scale * world.Config.Hud.Ring.Size
					check(radius >= shown - 1 and radius <= math.max(shown * 1.35, world.Config.Hud.Ring.Least) + 2, string.format("%s: the circle is %d px, not %.1f", what, radius, shown))
				end
			end
			world.wheel(-notches)
		end
	end
	world.aim(false)

	-- Damage: per pellet, dealt as one hit.
	local near, far = {}, {}
	for _, case in { { 5, near }, { 70, far } } do
		for _ = 1, 20 do
			world.walls = {}
			world.wall(CFrame.new(0, 0, -200), Vector3.new(400, 400, 2))
			world.look = -Vector3.zAxis
			world.settle()
			world.settle()
			world.refill()
			local view = world.CameraShake.steady(world.camera)
			local start = view.Position + view.LookVector * math.max((world.root.Position - view.Position):Dot(view.LookVector), 0)
			world.placeHunter(CFrame.new(start + view.LookVector * case[1]))
			world.frames(3)
			world.hits, world.landed = {}, {}
			world.click()
			local hit, sum = 0, 0
			for _, pellet in world.landed do
				hit += if pellet.model then 1 else 0
				sum += pellet.damage
				check(pellet.damage <= gun.Damage * gun.Head + 1e-6, id .. ": a pellet does too much")
			end
			table.insert(case[2], hit)
			local what = string.format("%s at %d studs, %d pellets", id, case[1], hit)
			check(#world.hits == (if hit > 0 then 1 else 0), string.format("%s: %d hits instead of one", what, #world.hits))
			if world.hits[1] then
				check(math.abs(world.hits[1].amount - sum) < 1e-6, what .. ": the total isn't the sum of the pellets")
			end
			world.placeHunter(CFrame.new(0, -400, 0))
		end
	end
	local function average(of)
		local sum = 0
		for _, value in of do
			sum += value
		end
		return sum / #of
	end
	check(average(near) >= 6, string.format("%s: only %.1f pellets hit up close", id, average(near)))
	check(average(far) <= 3, string.format("%s: %.1f pellets hit far away", id, average(far)))
	if list then
		print(string.format("%s: %d shots, close %.1f and far %.1f of 9 hit; on the screen at %.2f of the circle on average, %.2f at most", id, shots, average(near), average(far), middle / shots / COUNT, widest))
		for name, radius in circles do
			print(string.format("   %-22s %d px", name, radius))
		end
	end
end

-- The crosshairs.
for id in require("./guns") do
	local world = World.new(id)
	local gun, H = world.gun, world.Config.Hud
	local hair = crosshairOf(world)
	world.wall(CFrame.new(0, 0, -40), Vector3.new(400, 400, 2))
	world.settle()
	local function strokes(of)
		local count = 0
		for _, child in of.children do
			count += (if child.ClassName == "UIStroke" and of.Name ~= "Ring" then 1 else 0) + strokes(child)
		end
		return count
	end
	check(strokes(hair.all) == 0, id .. ": something has an outline")
	for _, frame in { hair.Dot, hair.Reload, table.unpack(hair.lines) } do
		check(frame.BackgroundColor3 == H.Color, id .. ": something isn't white")
	end
	local function gap()
		local out = nil
		for _, line in hair.lines do
			local at = line.Position
			local far = math.abs(at.X.Offset) + math.abs(at.Y.Offset)
			out = out or far
			check(far == out and at.X.Scale == 0 and at.Y.Scale == 0, id .. ": the lines aren't equally far out")
			check(line.Size.X.Offset + line.Size.Y.Offset == H.Cross.Length + H.Cross.Thickness, id .. ": the lines aren't the same size")
		end
		return out
	end
	if gun.Pellets > 1 then
		check(hair.Ring.Visible and not hair.lines[1].Visible, id .. ": not only the curved lines")
		-- Four of them: two rings, each showing its left and its right end, turned to the corners.
		check(#hair.rings == 2 and hair.rings[1].Rotation == 45 and hair.rings[2].Rotation == -45, id .. ": the curved lines aren't in the corners")
		local wide = hair.Ring.Size.X.Offset + 2 * H.Ring.Thickness
		check(wide >= 36 and wide <= 50, string.format("%s: the crosshair is %d px wide, standing", id, wide))
		for _, ring in hair.rings do
			local size, stroke = ring.Size, ring:FindFirstChildOfClass("UIStroke")
			check(ring.Visible and size == hair.Ring.Size and size.X.Offset == size.Y.Offset and size.X.Offset % 2 == 0, id .. ": the circle isn't exactly in the middle")
			check(stroke.Thickness == 2 and stroke.Color == H.Color and ring.BackgroundTransparency == 1, id .. ": the curved lines aren't 2 px of white")
			-- How long: where the gradient, from top to bottom, shows it.
			local seen = 0
			for i = 0, 1799 do
				local y = 0.5 + math.sin(math.rad(i / 5)) / 2
				local keys = stroke:FindFirstChildOfClass("UIGradient").Transparency.Keypoints
				for k = 2, #keys do
					if y >= keys[k - 1].Time and y <= keys[k].Time then
						local t = (y - keys[k - 1].Time) / (keys[k].Time - keys[k - 1].Time)
						seen += if keys[k - 1].Value + (keys[k].Value - keys[k - 1].Value) * t < 0.5 then 1 else 0
						break
					end
				end
			end
			check(math.abs(seen / 5 / 2 - 28) < 1, string.format("%s: the curved lines are %.0f degrees long", id, seen / 10))
		end
		check(hair.Dot.Size.X.Offset == H.Ring.Dot and hair.Dot.Visible ~= false, id .. ": no dot")
	else
		check(not hair.Ring.Visible and hair.lines[1].Visible, id .. ": not only the straight lines")
		local rest, most = gap(), 0
		check(rest == H.Cross.Rest, string.format("%s: %.1f pixels wide at rest", id, rest))
		-- A long burst, sliding: it opens, never far, and never by more than a few pixels at once.
		world.state = "Slide"
		world.char:SetAttribute("MoveState", "Slide")
		world.press(roblox.Enum.UserInputType.MouseButton1, true)
		local last = rest
		for _ = 1, 60 do
			world.frame()
			local wide = gap()
			check(math.abs(wide - last) <= 5, string.format("%s: the crosshair jumps from %.1f to %.1f", id, last, wide))
			last, most = wide, math.max(most, wide)
		end
		world.press(roblox.Enum.UserInputType.MouseButton1, false)
		check(most > rest and most <= H.Cross.Most, string.format("%s: %.1f pixels wide in a burst", id, most))
		world.state = "Walk"
		world.char:SetAttribute("MoveState", "Walk")
		world.settle()
		world.settle()
		world.aim(true)
		world.settle()
		check(not hair.lines[1].Visible and hair.Dot.BackgroundTransparency == 0, id .. ": more than the dot while aiming")
		world.aim(false)
		world.settle()
	end
	-- It can't fire while the gun is lowered: only fainter.
	local before = if gun.Pellets > 1 then hair.Ring.Size.X.Offset else gap()
	world.state = "Vault"
	world.char:SetAttribute("MoveState", "Vault")
	world.settle()
	local after = if gun.Pellets > 1 then hair.Ring.Size.X.Offset else gap()
	check(before == after and hair.Dot.BackgroundTransparency == H.Blocked, id .. ": not just fainter while it can't fire")
end
test.finish()
