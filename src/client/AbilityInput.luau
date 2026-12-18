--!strict
-- Q / E / R -> ask the server to use an ability of the current character and
-- run its Client part right away (e.g. a leap + hitbox). The server checks
-- everything again and decides all damage.
-- A key pressed slightly too early is kept for a moment (InputBuffer), and
-- abilities with `Aim` go towards whoever the camera looks at (AimInput).
-- An ability with `Hold = true` ends when the key is let go: the server is told
-- with the press's seq (AbilityRequest(key, seq, nil, true)). It also lets go when
-- the window loses focus or the character changes. The server never lets it run past
-- its clip, so a lost message can't leave it stuck.

local Debris = game:GetService("Debris")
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

local AbilityInput = {}

local KEYS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Q] = "Q",
	[Enum.KeyCode.E] = "E",
	[Enum.KeyCode.R] = "R",
}

local function makeLeap(char: Model, root: BasePart, humanoid: Humanoid, aim: Types.AimState?)
	return function(forwardSpeed: number, upSpeed: number, duration: number)
		local look = AimInput.frame(char, root, aim).LookVector * Vector3.new(1, 0, 1)
		local dir = if look.Magnitude > 0 then look.Unit else Vector3.zAxis

		local attachment = Instance.new("Attachment")
		attachment.Parent = root
		local velocity = Instance.new("LinearVelocity")
		velocity.Attachment0 = attachment
		velocity.RelativeTo = Enum.ActuatorRelativeTo.World
		velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane -- horizontal only
		velocity.PrimaryTangentAxis = Vector3.xAxis
		velocity.SecondaryTangentAxis = Vector3.zAxis
		velocity.PlaneVelocity = Vector2.new(dir.X, dir.Z) * forwardSpeed
		velocity.MaxForce = Config.AbilityMovement.MaxForce
		velocity.Parent = root

		if upSpeed > 0 then
			humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, upSpeed, v.Z)
		end

		Debris:AddItem(velocity, duration)
		Debris:AddItem(attachment, duration)
	end
end

local player = Players.LocalPlayer
local remote: RemoteEvent
-- When each key was last sent, until the server's cooldown attribute arrives.
-- Stops double presses running the client part twice.
local sentAt: { [string]: number } = {}
-- The held ability that hasn't been let go yet.
local holding: { key: string, seq: number }? = nil

local function letGo()
	local hold = holding
	holding = nil
	if hold then
		remote:FireServer(hold.key, hold.seq, nil, true)
	end
end

-- Returns why not, or nil if the ability started. `look` is
-- CameraLock.aimLook() at the key press.
local function use(key: string, keyCode: Enum.KeyCode, ability: any, look: Vector3?): string?
	local char, humanoid, root = LocalState.character()
	if not (char and humanoid and root) then
		return "no living character"
	end
	local blocked = LocalState.blockedBy()
	if blocked then
		return blocked
	end
	local wait = ((player:GetAttribute("CD_" .. key) :: number?) or 0) - LocalState.now()
	if wait > 0 then
		return string.format("on cooldown for another %.1f s", wait)
	end
	if os.clock() - (sentAt[key] or -math.huge) < Config.Abilities.AnswerTime then
		return "it was just used"
	end
	if player:GetAttribute("NoCooldowns") ~= true then
		sentAt[key] = os.clock()
	end

	local faceCamera = CameraConfig.FaceCameraOnAbility
	if faceCamera then
		CameraLock.faceCamera()
	end
	-- Also while the body is held to the camera, because the body is still
	-- catching up right after a flick.
	local aim = AimInput.start(char, root, ability.Aim, look, not faceCamera, 1)
	local seq = LocalState.nextSeq()
	remote:FireServer(key, seq, aim and aim.look)
	if ability.Hold then
		letGo() -- an older one, if a message got lost
		holding = { key = key, seq = seq }
		-- Let go before it came out of the buffer: it lasts MinHoldTime.
		if not UserInputService:IsKeyDown(keyCode) then
			letGo()
		end
	end

	if ability.Client then
		local ctx: Types.ClientContext = {
			player = player,
			character = char,
			humanoid = humanoid,
			root = root,
			ability = ability,
			seq = seq,
			startHitbox = function(attack)
				if faceCamera then
					CameraLock.faceCamera(attack.Hitbox.ActiveTime)
				end
				ClientHitbox.run(seq, attack.Hitbox, attack.MaxTargets, attack.Cone, aim)
			end,
			leap = makeLeap(char, root, humanoid, aim),
		}
		task.spawn(ability.Client, ctx)
	end
	return nil
end

function AbilityInput.init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AbilityRequest") :: RemoteEvent

	local function resetSent()
		table.clear(sentAt)
		letGo()
	end
	player.CharacterAdded:Connect(resetSent)
	player:GetAttributeChangedSignal("Character"):Connect(resetSent)
	player:GetAttributeChangedSignal("NoCooldowns"):Connect(resetSent)

	local buffers: { [string]: (action: () -> string?) -> () } = {}
	for _, key in KEYS do
		buffers[key] = InputBuffer.new(key, Config.Abilities.InputBuffer)
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		local key = KEYS[input.KeyCode]
		if gameProcessed or not key then
			return
		end
		local def = Registry.get(player:GetAttribute("Character"))
		local ability = (def.Abilities :: any)[key]
		if not ability or not ability.Server or (key == "R" and def.Role ~= "Hunter") then
			return
		end
		local look = CameraLock.aimLook()
		buffers[key](function()
			return use(key, input.KeyCode, ability, look)
		end)
	end)

	-- Also when the key goes up over the chat or a menu.
	UserInputService.InputEnded:Connect(function(input)
		local hold = holding
		if hold and KEYS[input.KeyCode] == hold.key then
			letGo()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(letGo)
end

return AbilityInput
