--!strict
-- Left click -> ask the server for an M1 and run the hit locally.
-- The server decides the combo step and all damage. For characters with their
-- own `Combo` the server also says when the hit happens (M1Swing).
-- A click that comes slightly too early is kept for ClickBuffer seconds and
-- used as soon as it's allowed. With /hitboxes on, every click that does
-- nothing prints why.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CameraConfig = require(Shared:WaitForChild("CameraConfig"))
local Config = require(Shared:WaitForChild("CombatConfig"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local Targets = require(Shared:WaitForChild("Targets"))
local Types = require(Shared:WaitForChild("CombatTypes"))
local CameraLock = require(script.Parent.CameraLock)
local ClientHitbox = require(script.Parent.ClientHitbox)
local LocalState = require(script.Parent.LocalState)

type Click = { at: number, look: Vector3? } -- look = the camera's, at that moment

local M1Input = {}

local player = Players.LocalPlayer
local remote: RemoteEvent
local lastSent = -math.huge
local waiting: Click? = nil
-- The last attack's aim. The server sends M1Swing long before the next click.
local lastSeq = 0
local lastAim: Types.AimState? = nil

local function logIgnored(reason: string)
	if ReplicatedStorage:GetAttribute("HitboxDebug") == true then
		print(`[M1] click ignored: {reason}`)
	end
end

local function attackSpeed(char: Model): number
	return (char:GetAttribute("Buff_AttackSpeed") :: number?) or 1
end

-- Why an attack can't start right now, or nil if it can.
local function blockedBy(char: Model): string?
	local blocked = LocalState.blockedBy()
	if blocked then
		return blocked
	end
	local wait = ((player:GetAttribute("M1ReadyAt") :: number?) or 0) - LocalState.now()
	if wait > 0 then
		return string.format("the last hit isn't over for another %.2f s", wait)
	end
	-- Don't ask again before the server has answered.
	local mult = ((char:GetAttribute("Buff_AttackCooldown") :: number?) or 1) / attackSpeed(char)
	if os.clock() - lastSent < Config.M1.HitCooldown * mult * Config.Melee.ClientThrottleScale then
		return "another click was just sent"
	end
	return nil
end

-- Free camera: aim at whoever the camera looked at and turn to them. While
-- the body is held to the camera, the hit simply goes where it faces.
local function startAim(char: Model, root: BasePart, combo: Types.ComboDef?, look: Vector3?): Types.AimState?
	local config = combo and combo.Aim
	if not (config and look) or CameraLock.isFacingCamera() or CameraConfig.FaceCameraOnM1 then
		return nil
	end
	local aim: Types.AimState = { look = look, config = config, target = nil }
	local target = Targets.aimed(char, root.Position, aim)
	if target then
		CameraLock.turnTo(target.root, config, config.AimHoldTime / attackSpeed(char))
	end
	return aim
end

-- Returns why not, or nil if the attack started.
local function attack(click: Click): string?
	local char, _, root = LocalState.character()
	if not (char and root) then
		return "no living character"
	end
	local blocked = blockedBy(char)
	if blocked then
		return blocked
	end
	lastSent = os.clock()

	if CameraConfig.FaceCameraOnM1 then
		CameraLock.faceCamera(Config.M1.Hitbox.ActiveTime)
	end
	local combo = Registry.get(player:GetAttribute("Character")).Combo
	local seq = LocalState.nextSeq()
	lastSeq, lastAim = seq, startAim(char, root, combo, click.look)
	remote:FireServer(seq, lastAim and lastAim.look)
	if not combo then
		ClientHitbox.run(seq, Config.M1.Hitbox, Config.M1.MaxTargets)
	end
	return nil
end

local function onSwing(seq: number, delay: number, handIndex: number)
	local char = LocalState.character()
	local combo = Registry.get(player:GetAttribute("Character")).Combo
	local hand = combo and combo.Hands[handIndex]
	if not (combo and hand) then
		return
	end
	local aim = if seq == lastSeq then lastAim else nil
	task.delay(delay, function()
		if LocalState.character() ~= char or not LocalState.canAct() then
			return
		end
		if CameraConfig.FaceCameraOnM1 then
			CameraLock.faceCamera(hand.Hitbox.ActiveTime)
		end
		ClientHitbox.run(seq, hand.Hitbox, combo.Punch.MaxTargets, combo.Punch.Cone, aim)
	end)
end

function M1Input.init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("M1Request") :: RemoteEvent

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		if gameProcessed then
			logIgnored("it landed on the UI")
			return
		end
		local click: Click = { at = os.clock(), look = CameraLock.cameraLook() }
		waiting = if attack(click) then click else nil
	end)

	RunService.Heartbeat:Connect(function()
		local click = waiting
		if not click then
			return
		end
		local reason = attack(click)
		if not reason then
			waiting = nil
		elseif os.clock() - click.at >= Config.M1.ClickBuffer then
			waiting = nil
			logIgnored(reason)
		end
	end)

	local swing = ReplicatedStorage.Remotes:WaitForChild("M1Swing") :: RemoteEvent
	swing.OnClientEvent:Connect(onSwing)
end

return M1Input
