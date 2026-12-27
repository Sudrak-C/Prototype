--!strict
-- Keeps Roblox's camera on the player's own body. Every new body gets it, and
-- whatever took it over (client/Round/HeliView) gives it back with restore().
-- Roblox's camera script stays where a destroyed body was last seen, so the
-- subject has to be set again each time, not only the camera type.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("CameraConfig"))
local GunConfig = require(Shared:WaitForChild("GunConfig"))
local WorldStage = require(script.Parent.Armory.WorldStage)

local PlayerCamera = {}

local player = Players.LocalPlayer
local taken = false -- something else is moving the camera
local fieldOfView = 70 -- these three as the game started with them
local minZoom, maxZoom = 0.5, 128
local zoomLimits: { Min: number, Max: number }? = nil -- instead of those two
local zoomChanges = 0
-- How far away they want it. Walls bring the camera closer, so a shorter distance only
-- counts as wanted when they've just zoomed.
local wantedZoom = Config.DefaultZoom
local zoomingUntil = 0
local ZOOM_SECONDS = 0.6 -- Roblox's own zooming is smooth and takes this long
-- With a gun out the camera has a distance of its own. Roblox's stays far out meanwhile,
-- so its look for walls covers all of it, and the wheel changes ours.
local zoomHeld = false
local gunAiming = false
local gunZoom: number? = nil -- what they've zoomed to with a gun; nil = GunConfig's
local pinchedFrom = 0

local function follow()
	local camera = workspace.CurrentCamera
	-- The loadout's scene gives the camera back itself when it closes.
	if not camera or taken then
		return
	end
	if not WorldStage.isOpen() then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = fieldOfView
	end
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

local function limits(): (number, number)
	if zoomLimits then
		return zoomLimits.Min, zoomLimits.Max
	end
	return minZoom, maxZoom
end

-- The zoom can't be set, only its limits: they meet at the distance...
local function pin(distance: number)
	zoomChanges += 1
	player.CameraMinZoomDistance = minZoom
	player.CameraMaxZoomDistance = distance
	player.CameraMinZoomDistance = distance
end

-- ...until Roblox's camera script has seen it.
local function zoomTo(wanted: number)
	local closest, furthest = limits()
	local distance = math.clamp(wanted, closest, furthest)
	wantedZoom, zoomHeld = distance, false
	pin(distance)
	local change = zoomChanges
	RunService.Heartbeat:Wait()
	RunService.Heartbeat:Wait()
	if change == zoomChanges then
		player.CameraMaxZoomDistance = furthest
		player.CameraMinZoomDistance = closest
	end
end

local function resetZoom()
	zoomTo(Config.DefaultZoom)
end

-- How close and how far this player can zoom; nil = as the game started. Goes back
-- to the normal distance first.
function PlayerCamera.limitZoom(new: { Min: number, Max: number }?)
	if new ~= zoomLimits then
		zoomLimits = new
		task.spawn(resetZoom)
	end
end

-- CameraLock says each frame how far away Roblox's camera is.
function PlayerCamera.measure(distance: number)
	if not zoomHeld and (distance > wantedZoom or os.clock() < zoomingUntil) then
		wantedZoom = distance
	end
end

-- How far away they want it without a gun, and with one.
function PlayerCamera.wanted(): number
	return wantedZoom
end

function PlayerCamera.wantedWithGun(): number
	return gunZoom or GunConfig.Camera.Hold.Back
end

-- Each frame with a gun out, and once when it's away. The wheel does nothing while aiming.
function PlayerCamera.setGun(out: boolean, aiming: boolean)
	gunAiming = aiming
	if out == zoomHeld then
		return
	end
	if out then
		zoomHeld = true
		local closest, furthest = limits()
		pin(math.clamp(math.max(wantedZoom, GunConfig.Camera.Zoom.Max), closest, furthest))
	else
		task.spawn(zoomTo, wantedZoom)
	end
end

-- Back to GunConfig's distance (client/GunLab).
function PlayerCamera.resetGunZoom()
	gunZoom = nil
end

local function zoomGun(to: number)
	if not gunAiming then
		gunZoom = math.clamp(to, GunConfig.Camera.Zoom.Min, GunConfig.Camera.Zoom.Max)
	end
end

-- Call before moving the camera from a script, and restore() when done.
function PlayerCamera.take()
	taken = true
end

-- Back behind the player's body, at the normal zoom. If that body is replaced
-- after this, the new one gets the camera as well.
function PlayerCamera.restore()
	taken = false
	follow()
	task.spawn(resetZoom)
end

local function onCharacter(char: Model)
	char:WaitForChild("Humanoid", 10)
	if player.Character == char then
		follow()
	end
end

function PlayerCamera.init()
	local camera = workspace.CurrentCamera
	if camera then
		fieldOfView = camera.FieldOfView
		WorldStage.gameFieldOfView = fieldOfView
	end
	minZoom, maxZoom = player.CameraMinZoomDistance, player.CameraMaxZoomDistance
	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType ~= Enum.UserInputType.MouseWheel then
			return
		elseif not zoomHeld then
			zoomingUntil = os.clock() + ZOOM_SECONDS
		elseif not processed then
			zoomGun(PlayerCamera.wantedWithGun() - input.Position.Z * GunConfig.Camera.Zoom.Step)
		end
	end)
	UserInputService.TouchPinch:Connect(function(_, scale, _, state, processed)
		if not zoomHeld then
			zoomingUntil = os.clock() + ZOOM_SECONDS
		elseif state == Enum.UserInputState.Begin then
			pinchedFrom = PlayerCamera.wantedWithGun()
		elseif not processed and pinchedFrom > 0 then
			zoomGun(pinchedFrom / math.max(scale, 0.1))
		end
	end)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

return PlayerCamera
