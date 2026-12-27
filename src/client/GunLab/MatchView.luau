--!strict
-- Holds the tester and the camera in one moment, to put next to a picture: standing,
-- aiming, a shot so many seconds old, or somewhere in a reload (GunLabConfig.Views). The
-- real camera, pose and effects are what's held, so what it shows is what the game does.
-- hold() is only the reload; everything else goes on.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LabConfig = require(Shared:WaitForChild("GunLabConfig"))
local CameraLock = require(script.Parent.Parent.CameraLock)
local CameraShake = require(script.Parent.Parent.CameraShake)
local Gun = require(script.Parent.Parent.Gun)
local LocalState = require(script.Parent.Parent.LocalState)
local PlayerCamera = require(script.Parent.Parent.PlayerCamera)
local View = require(script.Parent.Parent.Gun.View)

local MatchView = {}

local player = Players.LocalPlayer

local SETTLE = 0.5 -- seconds until the pose and the camera are there
local TARGET = 24 -- studs to what the shot hits, or to a wall before that

type Held = { char: Model, root: BasePart, look: Vector3, watch: { RBXScriptConnection } }

local held: Held? = nil
local reload: number? = nil -- 0 to 1
local turn = 0 -- another number for every change

local function letGoOfBody()
	local last = held
	held = nil
	if not last then
		return
	end
	for _, connection in last.watch do
		connection:Disconnect()
	end
	last.root.Anchored = false
	View.still(last.char, nil)
	CameraShake.holdPunch(nil, 0, 1)
	CameraLock.holdLook(nil)
end

-- Shows one of GunLabConfig.Views. Needs a gun in the hands; false without one.
function MatchView.show(index: number): boolean
	local char, _, root = LocalState.character()
	local gun = if char then View.gunOf(char) else nil
	if not (char and root and gun) then
		return false
	end
	local look = if held and held.char == char then held.look else root.CFrame.LookVector * Vector3.new(1, 0, 1)
	MatchView.stop()
	turn += 1
	local mine = turn
	local view = LabConfig.Views[index]
	local body: Held = {
		char = char,
		root = root,
		look = if look.Magnitude > 0.01 then look.Unit else -Vector3.zAxis,
		-- With another body the mouse and the gun are the player's again.
		watch = {
			player.CharacterRemoving:Connect(MatchView.stop),
			player.CharacterAdded:Connect(MatchView.stop),
		},
	}
	held, reload = body, view.Reload
	root.Anchored = true
	PlayerCamera.resetGunZoom()
	CameraLock.holdLook(body.look)
	Gun.held = { aiming = view.Aiming, reload = view.Reload, still = true }
	task.delay(SETTLE, function()
		if turn ~= mine or not char.Parent then
			return
		end
		local age = view.Shot
		if not age then
			return
		end
		Gun.held = { aiming = view.Aiming, shot = age, still = true }
		CameraShake.holdPunch(age, gun.Recoil.Punch, gun.Recoil.Slower)
		local muzzle = View.muzzle(char)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { char }
		local wall = if muzzle then workspace:Raycast(muzzle, body.look * TARGET, params) else nil
		View.still(char, age, if wall then wall.Distance else TARGET)
	end)
	return true
end

-- Holds a reload at this share of it, 0 to 1; nil lets it go.
function MatchView.hold(share: number?)
	reload = share
	local body = held
	if body then
		-- Nothing of a shot that was held, or is about to be.
		turn += 1
		View.still(body.char, nil)
		CameraShake.holdPunch(nil, 0, 1)
		Gun.held = { reload = share, still = true }
	else
		Gun.held = if share then { reload = share } else nil
	end
end

function MatchView.reloadShare(): number?
	return reload
end

function MatchView.stop()
	turn += 1
	letGoOfBody()
	reload = nil
	Gun.held = nil
end

return MatchView
