--!nocheck
-- How the guns are held (client/Gun/Pose with the numbers of shared/GunConfig): both hands
-- on the gun, the stock on the shoulder, however someone stands, walks, crouches and aims.
-- Whether it LOOKS right only pictures can say (GUNS.md). `-- list` prints the numbers.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./game")
local Body = require("./body")
local CFrame, Vector3 = Game.CFrame, roblox.Vector3

local test = Game.checks("poses")
local check = test.check
local list = table.find(process.args, "list") ~= nil

local game = Game.new()
local Config = game.load("shared/GunConfig")
local Pose = game.load("client/Gun/Pose")
local Moves = game.load("client/Gun/Moves")

local LEANS = { CFrame.identity, CFrame.Angles(math.rad(-8), 0, 0), CFrame.Angles(0, 0, math.rad(8)), CFrame.Angles(math.rad(6), 0, math.rad(-6)) }

for _, gun in Config.Guns do
	local shape = Body.shape(gun)
	local rest = Moves.rest(shape)
	local stock = Body.stock(gun)
	local most = { rightStretch = -9, leftStretch = -9, rightLeast = 9, leftLeast = 9 }
	local shoulders = {}
	for clipName, clip in Body.CLIPS do
		for leanAt, lean in LEANS do
			for aim = 0, 1, 0.5 do
				for pitch = -60, 60, 15 do
					for _, yaw in { 0, 40, -40 } do
						local what = string.format("%s %s lean %d aim %.1f pitch %d yaw %d", gun.Id, clipName, leanAt, aim, pitch, yaw)
						local input = Body.hold(gun, rest, { lean = lean, aim = aim, pitch = math.rad(pitch), yaw = math.rad(yaw), level = 1 })
						local result = Pose.solve(Body.joints(clip), gun.Pose, input)
						local at = Body.parts(result)
						-- The barrel along the aim.
						local way = CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(pitch), 0, 0)
						check(at.gun.LookVector:Dot(way.LookVector) > 0.99999, what .. ": the barrel isn't on the aim")
						-- The ends of the arms at the gun: the right one at Root, the left one at its grip.
						local rightEnd = at.rightArm * Vector3.new(0, -1, 0)
						local leftEnd = at.leftArm * Vector3.new(0, -1, 0)
						local leftGrip = at.gun * (shape.left + Vector3.new(0, 0, gun.Pose.Hold.Along))
						check((rightEnd - at.gun.Position).Magnitude < 0.75, what .. ": the right hand is off the grip")
						check((leftEnd - leftGrip).Magnitude < 0.85, what .. ": the left hand is off the front")
						if stock then
							-- Below the gun, coming from below.
							check(at.gun:PointToObjectSpace(leftEnd).Y < shape.left.Y - 0.2, what .. ": the left hand isn't under the gun")
							local shoulder = at.torso:PointToObjectSpace(at.gun * stock)
							shoulders[clipName .. aim] = shoulder
							check(shoulder.X > 0.35 and shoulder.X < 1.1, what .. ": the stock is beside the shoulder: " .. tostring(shoulder))
							check(shoulder.Y > 0.3 and shoulder.Y < 1.15, what .. ": the stock isn't at shoulder height: " .. tostring(shoulder))
							check(shoulder.Z > -0.7 and shoulder.Z < 0.05, what .. ": the stock isn't at the front of the shoulder: " .. tostring(shoulder))
						end
						most.rightStretch = math.max(most.rightStretch, result.rightStretch)
						most.leftStretch = math.max(most.leftStretch, result.leftStretch)
						most.rightLeast = math.min(most.rightLeast, result.rightStretch)
						most.leftLeast = math.min(most.leftLeast, result.leftStretch)
						-- Never more than 0.6, but for a little more while the body leans over or bends far.
						if math.abs(pitch) <= 45 and leanAt == 1 and yaw == 0 then
							check(result.leftStretch <= 0.605, what .. string.format(": the left arm is %.2f off its shoulder", result.leftStretch))
						end
						check(result.leftStretch <= 0.9 and result.rightStretch <= 0.6, what .. string.format(": arms off their shoulders %.2f %.2f", result.rightStretch, result.leftStretch))
					end
				end
			end
		end
	end
	if list then
		print(string.format("%-8s right %.2f..%.2f left %.2f..%.2f", gun.Id, most.rightLeast, most.rightStretch, most.leftLeast, most.leftStretch))
		if stock then
			print("   stock in the torso: hold", shoulders.Stand0, "aim", shoulders.Stand1)
		end
		for pitch = -60, 60, 20 do
			local r = Pose.solve(Body.joints({}), gun.Pose, Body.hold(gun, rest, { aim = 1, pitch = math.rad(pitch) }))
			print(string.format("   aim %4d: right %.2f left %.2f", pitch, r.rightStretch, r.leftStretch))
		end
	end
end
test.finish()
