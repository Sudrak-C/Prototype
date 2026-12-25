--!strict
-- Left click -> ask the server for an M1 and run the hit locally.
-- The server decides the combo step and all damage. For characters with their
-- own `Combo` the server also says when the hit happens (M1Swing).
-- A click that comes slightly too early is kept for ClickBuffer seconds and
-- used as soon as it's allowed (InputBuffer).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CameraConfig = require(Shared:WaitForChild("CameraConfig"))
local Config = require(Shared:WaitForChild("CombatConfig"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local Types = require(Shared:WaitForChild("CombatTypes"))
local AimInput = require(script.Parent.AimInput)
local CameraLock = require(script.Parent.CameraLock)
local ClientHitbox = require(script.Parent.ClientHitbox)
local InputBuffer = require(script.Parent.InputBuffer)
local LocalState = require(script.Parent.LocalState)

local M1Input = {}

local player = Players.LocalPlayer
local remote: RemoteEvent
local lastSent = -math.huge
-- The last attack's aim. The server sends M1Swing long before the next click.
local lastSeq = 0
local lastAim: Types.AimState? = nil

local function attackSpeed(char: Model): number
	return (char:GetAttribute("Buff_AttackSpeed") :: number?) or 1
end

-- Why an attack can't start right now, or nil if it can.
local function blockedBy(char: Model): string?
	local blocked = LocalState.blockedBy()
	if blocked then
		return blocked
	end
	if LocalState.heldItem ~= nil then
		return "an item is in the hand"
	elseif LocalState.heldWeapon ~= nil then
		return "a gun is in the hand"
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

-- The aim settings of the hit the server will do next.
local function nextAim(combo: Types.ComboDef): Types.AimDef?
	local step = ((player:GetAttribute("ComboStep") :: number?) or 0) + 1
	if step > #combo.Hits or LocalState.now() > ((player:GetAttribute("ComboExpiresAt") :: number?) or 0) then
		step = 1
	end
	return combo.Hits[step].Aim or combo.Aim
end

-- Returns why not, or nil if the attack started.
-- `look` is the camera's direction at the click.
local function attack(look: Vector3?): string?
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
	-- Free camera only: in lock mode the hit goes to whoever the dot is on when it
	-- lands, or else where the body faces (AimInput.frame).
	local free = not CameraLock.isFacingCamera() and not CameraConfig.FaceCameraOnM1
	lastSeq = seq
	lastAim = if combo and free then AimInput.start(char, root, nextAim(combo), look, true, attackSpeed(char)) else nil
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

	local buffer = InputBuffer.new("M1", Config.M1.ClickBuffer)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		if gameProcessed then
			InputBuffer.logIgnored("M1", "the click landed on the UI")
			return
		end
		local look = CameraLock.cameraLook()
		buffer(function()
			return attack(look)
		end)
	end)

	local swing = ReplicatedStorage.Remotes:WaitForChild("M1Swing") :: RemoteEvent
	swing.OnClientEvent:Connect(onSwing)
end

return M1Input
