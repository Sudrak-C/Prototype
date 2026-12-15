--!strict
-- Our own shift lock, and the only thing that turns your character.
--   Free (default): orbit freely; the body faces the way it moves.
--   Locked (Ctrl, or the button on phones): mouse held in the centre; the body
--   faces the camera. Paused while a menu, chat or text box is open.
-- In free mode attacks go where the body faces, unless FaceCameraOnM1 or
-- FaceCameraOnAbility is on in CameraConfig. A click can also turn the body to
-- its target for a moment (turnTo).
-- A menu made by this game should call setMenuOpen("Name", true / false).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CameraConfig"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatTypes"))

type Body = {
	humanoid: Humanoid,
	root: BasePart,
	align: AlignOrientation,
	baseOffset: Vector3,
}

local CameraLock = {}

local FLAT = Vector3.new(1, 0, 1)

local body: Body? = nil
local wanted = false -- what the player chose
local locked = false -- wanted, and nothing is pausing it
local firstPerson = false
local holdingMouse = false
local hidingCursor = false
local easeStart = -math.huge -- when lock was last entered or left
local lastLook: Vector3? = nil -- camera direction on the last frame
local yaw: number? = nil -- smoothed body yaw while held to the camera
local yawVelocity = 0 -- radians/s, left = +
local offset, offsetVelocity = Vector3.zero, Vector3.zero -- smoothed, camera space
local attackUntil = 0
-- Turning to a target, in free mode.
local aimTurn: {
	target: BasePart,
	from: number, -- yaw it started at
	difference: number, -- how far round the target is from there
	startedAt: number,
	turnTime: number,
	endsAt: number,
	maxAngle: number,
}? = nil
local openMenus: { [string]: boolean } = {}

local crosshair: ImageLabel
local button: TextButton

-- The camera's direction, flat.
function CameraLock.cameraLook(): Vector3?
	local camera = workspace.CurrentCamera
	local look = if camera then camera.CFrame.LookVector * FLAT else Vector3.zero
	return if look.Magnitude > 0.01 then look.Unit else nil
end

local function isFirstPerson(): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil
		and (camera.CFrame.Position - camera.Focus.Position).Magnitude < Config.FirstPersonDistance
end

local function uiOpen(): boolean
	if next(openMenus) or GuiService.MenuIsOpen or GuiService.SelectedObject then
		return true
	end
	if UserInputService:GetFocusedTextBox() then
		return true
	end
	local chat = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	return chat ~= nil and chat.IsFocused
end

local function canTurn(b: Body): boolean
	return b.humanoid.Health > 0
		and not b.humanoid.Sit
		and not b.humanoid.PlatformStand
		and not b.root.Anchored -- being carried
end

-- True while the body is held to the camera, so it can strafe and back up.
function CameraLock.isFacingCamera(): boolean
	return locked or firstPerson
end

-- How fast the body is turning with the camera, degrees/s. Right = +.
-- 0 in free mode.
function CameraLock.turnRate(): number
	return -math.deg(yawVelocity)
end

-- Call when a menu opens or closes. The lock comes back once all are closed.
function CameraLock.setMenuOpen(name: string, isOpen: boolean)
	openMenus[name] = if isOpen then true else nil
end

-- Free mode: turns the body to the camera at once, and keeps it there for
-- `seconds` (at least AttackFaceTime). Does nothing while locked, where the
-- body already follows the camera.
function CameraLock.faceCamera(seconds: number?)
	local b = body
	local look = CameraLock.cameraLook()
	if not (b and look) or not canTurn(b) or CameraLock.isFacingCamera() then
		return
	end
	aimTurn = nil
	attackUntil = math.max(attackUntil, os.clock() + math.max(Config.AttackFaceTime, seconds or 0))
	b.align.CFrame = CFrame.lookAlong(Vector3.zero, look)
	b.root.CFrame = CFrame.lookAlong(b.root.Position, look)
end

local function yawOf(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

-- The same angle, as the shortest way round.
local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

-- Free mode: turns the body smoothly to `target` and keeps it facing there
-- until `holdTime` is over. Never moves the camera or enters lock mode.
function CameraLock.turnTo(target: BasePart, config: Types.AimDef, holdTime: number)
	local b = body
	if not b or not canTurn(b) or CameraLock.isFacingCamera() then
		return
	end
	local from = yawOf(b.root.CFrame.LookVector)
	local now = os.clock()
	aimTurn = {
		target = target,
		from = from,
		difference = wrap(yawOf(target.Position - b.root.Position) - from),
		startedAt = now,
		turnTime = math.max(config.AimTurnTime, 0.001),
		endsAt = now + math.max(config.AimTurnTime, holdTime),
		maxAngle = math.rad(config.AimTurnMaxAngle),
	}
end

function CameraLock.stopTurn()
	aimTurn = nil
end

-- Returns false when there's no target to turn to (any more).
local function followTarget(b: Body): boolean
	local turn = aimTurn
	if not turn then
		return false
	end
	local now = os.clock()
	-- Once it's carried it follows the body instead (server/Combat/Grab).
	local model = turn.target.Parent
	local carried = model ~= nil and model:FindFirstChild("HeldBy") ~= nil
	if now >= turn.endsAt or carried or not turn.target:IsDescendantOf(workspace) then
		aimTurn = nil
		return false
	end
	local offset = (turn.target.Position - b.root.Position) * FLAT
	if offset.Magnitude > 0.01 then
		-- Keep going the same way round if it passes behind.
		turn.difference += wrap(yawOf(offset) - turn.from - turn.difference)
	end
	local t = math.clamp((now - turn.startedAt) / turn.turnTime, 0, 1)
	local angle = math.clamp(turn.difference, -turn.maxAngle, turn.maxAngle) * t * t * (3 - 2 * t)
	b.align.Responsiveness = 200 -- the line above does the smoothing
	b.align.CFrame = CFrame.Angles(0, turn.from + angle, 0)
	return true
end

-- Held to the camera: follow its yaw on a spring.
local function followCamera(b: Body, dt: number)
	local look = CameraLock.cameraLook()
	if not look then
		return
	end
	local from = yaw or yawOf(b.root.CFrame.LookVector)
	local difference = wrap(yawOf(look) - from)
	local value, velocity = TweenService:SmoothDamp(
		from,
		from + difference,
		yawVelocity,
		Config.Turn.LockedTime,
		math.rad(Config.Turn.LockedMaxSpeed),
		dt
	)
	yaw, yawVelocity = value, velocity
	b.align.Responsiveness = 200 -- the spring above does the smoothing
	b.align.CFrame = CFrame.Angles(0, value, 0)
end

local function updateBody(b: Body, dt: number)
	local turning = canTurn(b)
	if turning and not b.align.Enabled then
		-- Start again from where it faces now.
		b.align.CFrame = CFrame.Angles(0, yawOf(b.root.CFrame.LookVector), 0)
	end
	b.align.Enabled = turning

	if turning and CameraLock.isFacingCamera() then
		aimTurn = nil
		followCamera(b, dt)
		return
	end
	yaw, yawVelocity = nil, 0
	if not turning then
		aimTurn = nil
		return
	end
	if followTarget(b) then
		return
	end

	local direction: Vector3?
	if os.clock() < attackUntil then
		direction = CameraLock.cameraLook()
	else
		local move = b.humanoid.MoveDirection * FLAT
		direction = if move.Magnitude > 0.01 then move.Unit else nil -- idle: stay as it is
	end
	b.align.Responsiveness = Config.Turn.Free
	if direction then
		b.align.CFrame = CFrame.lookAlong(Vector3.zero, direction)
	end
end

-- Catching or freeing the mouse can make it jump, which would twist the camera.
-- So mouse look eases from nothing to full strength after each change.
local function easeCamera()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local look = camera.CFrame.LookVector
	local t = (os.clock() - easeStart) / Config.Lock.EaseTime
	if t < 1 and lastLook and camera.CameraType == Enum.CameraType.Custom then
		local eased = lastLook:Lerp(look, t * t * (3 - 2 * t))
		if eased.Magnitude > 0.1 then
			look = eased.Unit
			local focus = camera.Focus.Position
			local distance = (camera.CFrame.Position - focus).Magnitude
			camera.CFrame = CFrame.lookAlong(focus - look * distance, look)
		end
	end
	lastLook = look
end

local function updateOffset(b: Body, dt: number)
	local target = if locked then Config.Lock.CameraOffset else Vector3.zero
	if target == Vector3.zero and offset == Vector3.zero then
		return
	end
	offset, offsetVelocity =
		TweenService:SmoothDamp(offset, target, offsetVelocity, Config.Lock.OffsetTime, math.huge, dt)
	if target == Vector3.zero and offset.Magnitude < 0.005 then
		offset, offsetVelocity = Vector3.zero, Vector3.zero
	end
	-- CameraOffset is relative to the body. Convert, so the camera doesn't
	-- swing while the body is still turning.
	local look = CameraLock.cameraLook()
	local world = if look then CFrame.lookAlong(Vector3.zero, look) * offset else offset
	b.humanoid.CameraOffset = b.baseOffset + b.root.CFrame:VectorToObjectSpace(world)
end

local function updateMouse()
	-- Phones have no mouse to hold.
	if locked and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
		holdingMouse = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	elseif holdingMouse then
		holdingMouse = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end

	if locked then
		hidingCursor = true
		UserInputService.MouseIconEnabled = false
	elseif hidingCursor then
		hidingCursor = false
		UserInputService.MouseIconEnabled = true
	end
end

-- Runs just after Roblox's camera script, so our settings win.
local function update(dt: number)
	local b = body
	local wasLocked = locked
	locked = wanted and b ~= nil and b.humanoid.Health > 0 and not uiOpen()
	firstPerson = isFirstPerson()
	if locked ~= wasLocked then
		easeStart = os.clock()
	end

	easeCamera()
	updateMouse()

	crosshair.Visible = locked
	button.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	button.Text = if wanted then Config.TouchButton.TextOn else Config.TouchButton.TextOff

	if b then
		updateOffset(b, dt)
		updateBody(b, dt)
	end
end

local function onCharacter(char: Model)
	body = nil
	attackUntil = 0
	aimTurn = nil
	yaw, yawVelocity = nil, 0
	offset, offsetVelocity = Vector3.zero, Vector3.zero
	local humanoid = char:WaitForChild("Humanoid", 10)
	local root = char:WaitForChild("HumanoidRootPart", 10)
	if not (humanoid and humanoid:IsA("Humanoid") and root and root:IsA("BasePart")) then
		return
	end
	if Players.LocalPlayer.Character ~= char then
		return -- already replaced (e.g. swapped for a custom body)
	end

	humanoid.AutoRotate = false -- turned here instead

	local attachment = Instance.new("Attachment")
	attachment.Name = "FacingAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "Facing"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = math.huge
	align.Enabled = false -- updateBody turns it on
	align.Parent = root

	body = {
		humanoid = humanoid,
		root = root,
		align = align,
		baseOffset = humanoid.CameraOffset,
	}
end

local function makeGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CameraLock"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false

	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)

	local look = Config.Crosshair
	crosshair = Instance.new("ImageLabel")
	crosshair.Name = "Crosshair"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(look.Size, look.Size)
	crosshair.BorderSizePixel = 0
	crosshair.Visible = false
	if look.Image ~= "" then
		crosshair.Image = look.Image
		crosshair.ImageColor3 = look.Color
		crosshair.ImageTransparency = look.Transparency
		crosshair.BackgroundTransparency = 1
	else
		crosshair.BackgroundColor3 = look.Color
		crosshair.BackgroundTransparency = look.Transparency
		round:Clone().Parent = crosshair
	end
	crosshair.Parent = gui

	local touch = Config.TouchButton
	button = Instance.new("TextButton")
	button.Name = "LockButton"
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = touch.Position
	button.Size = UDim2.fromOffset(touch.Size, touch.Size)
	button.BackgroundColor3 = touch.Color
	button.BackgroundTransparency = touch.Transparency
	button.BorderSizePixel = 0
	button.TextColor3 = touch.TextColor
	button.TextSize = touch.TextSize
	button.Font = Enum.Font.GothamMedium
	button.Visible = false
	round.Parent = button
	button.Activated:Connect(function()
		wanted = not wanted
	end)
	button.Parent = gui

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function CameraLock.init()
	makeGui()

	-- Keep the cursor hidden if another script turns it back on while locked.
	UserInputService:GetPropertyChangedSignal("MouseIconEnabled"):Connect(function()
		if hidingCursor and UserInputService.MouseIconEnabled then
			UserInputService.MouseIconEnabled = false
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and table.find(Config.Lock.Keys, input.KeyCode) then
			wanted = not wanted
		end
	end)

	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	RunService:BindToRenderStep("CameraLock", Enum.RenderPriority.Camera.Value + 1, update)
end

return CameraLock
