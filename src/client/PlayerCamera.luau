--!strict
-- Keeps Roblox's camera on the player's own body. Every new body gets it, and
-- whatever took it over (client/Round/HeliView) gives it back with restore().
-- Roblox's camera script stays where a destroyed body was last seen, so the
-- subject has to be set again each time, not only the camera type.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CameraConfig"))
local WorldStage = require(script.Parent.Armory.WorldStage)

local PlayerCamera = {}

local player = Players.LocalPlayer
local taken = false -- something else is moving the camera
local fieldOfView = 70 -- these three as the game started with them
local minZoom, maxZoom = 0.5, 128
local zoomLimits: { Min: number, Max: number }? = nil -- instead of those two
local zoomChanges = 0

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

-- The zoom can't be set, only its limits: they meet at the wanted distance until
-- Roblox's camera script has seen it.
local function resetZoom()
	zoomChanges += 1
	local change = zoomChanges
	local closest = if zoomLimits then zoomLimits.Min else minZoom
	local furthest = if zoomLimits then zoomLimits.Max else maxZoom
	local distance = math.clamp(Config.DefaultZoom, closest, furthest)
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
function PlayerCamera.limitZoom(limits: { Min: number, Max: number }?)
	if limits ~= zoomLimits then
		zoomLimits = limits
		task.spawn(resetZoom)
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
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

return PlayerCamera
