--!strict
-- Keeps Roblox's camera on the player's own body. Every new body gets it, and
-- whatever took it over (client/Round/HeliView) gives it back with restore().
-- Roblox's camera script stays where a destroyed body was last seen, so the
-- subject has to be set again each time, not only the camera type.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CameraConfig"))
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
local zoomHeld = false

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

-- The zoom can't be set, only its limits: they meet at the wanted distance until
-- Roblox's camera script has seen it.
local function resetZoom()
	zoomChanges += 1
	local change = zoomChanges
	local closest, furthest = limits()
	local distance = math.clamp(Config.DefaultZoom, closest, furthest)
	wantedZoom, zoomHeld = distance, false
	player.CameraMinZoomDistance = minZoom
	player.CameraMaxZoomDistance = distance
	player.CameraMinZoomDistance = distance
	RunService.Heartbeat:Wait()
	RunService.Heartbeat:Wait()
	if change == zoomChanges then
		player.CameraMaxZoomDistance = furthest
		player.CameraMinZoomDistance = closest
	end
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

-- Keeps the zoom as it is, whatever the mouse wheel does (while aiming a gun).
function PlayerCamera.holdZoom(on: boolean)
	if on == zoomHeld then
		return
	end
	zoomHeld = on
	zoomChanges += 1 -- a reset that's still waiting has nothing to do any more
	local closest, furthest = limits()
	if on then
		local distance = math.clamp(wantedZoom, closest, furthest)
		player.CameraMinZoomDistance = closest
		player.CameraMaxZoomDistance = distance
		player.CameraMinZoomDistance = distance
	else
		player.CameraMaxZoomDistance = furthest
		player.CameraMinZoomDistance = closest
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
	end
	minZoom, maxZoom = player.CameraMinZoomDistance, player.CameraMaxZoomDistance
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			zoomingUntil = os.clock() + ZOOM_SECONDS
		end
	end)
	UserInputService.TouchPinch:Connect(function()
		zoomingUntil = os.clock() + ZOOM_SECONDS
	end)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

return PlayerCamera
