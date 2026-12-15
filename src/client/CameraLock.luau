--!strict
-- Our own shift lock, and the only thing that turns your character.
--   Free (default): orbit freely; the body faces the way it moves.
--   Locked (Ctrl, or the button on phones): mouse held in the centre; the body
--   faces the camera. Paused while a menu, chat or text box is open.
-- Attacks call faceCamera() so hits go where you look in free mode too.
-- A menu made by this game should call setMenuOpen("Name", true / false).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CameraConfig"))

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
local attackUntil = 0
local openMenus: { [string]: boolean } = {}

local dot: Frame
local button: TextButton

local function cameraLook(): Vector3?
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
	return b.humanoid.Health > 0 and not b.humanoid.Sit and not b.humanoid.PlatformStand
end

-- True while the body is held to the camera, so it can strafe and back up.
function CameraLock.isFacingCamera(): boolean
	return locked or firstPerson
end

-- Call when a menu opens or closes. The lock comes back once all are closed.
function CameraLock.setMenuOpen(name: string, isOpen: boolean)
	openMenus[name] = if isOpen then true else nil
end

-- Turns the body to the camera at once, and keeps it there for `seconds`
-- (at least AttackFaceTime). Call before starting an attack.
function CameraLock.faceCamera(seconds: number?)
	local b = body
	local look = cameraLook()
	if not (b and look) or not canTurn(b) then
		return
	end
	attackUntil = math.max(attackUntil, os.clock() + math.max(Config.AttackFaceTime, seconds or 0))
	b.align.CFrame = CFrame.lookAlong(Vector3.zero, look)
	if not CameraLock.isFacingCamera() then
		b.root.CFrame = CFrame.lookAlong(b.root.Position, look)
	end
end

local function updateBody(b: Body)
	if not canTurn(b) then
		b.align.Enabled = false
		return
	end
	if not b.align.Enabled then
		-- Start again from where it faces now.
		local facing = b.root.CFrame.LookVector * FLAT
		if facing.Magnitude > 0.01 then
			b.align.CFrame = CFrame.lookAlong(Vector3.zero, facing.Unit)
		end
		b.align.Enabled = true
	end

	local toCamera = CameraLock.isFacingCamera() or os.clock() < attackUntil
	local direction: Vector3?
	if toCamera then
		direction = cameraLook()
	else
		local move = b.humanoid.MoveDirection * FLAT
		direction = if move.Magnitude > 0.01 then move.Unit else nil -- idle: stay as it is
	end
	b.align.Responsiveness = if toCamera then Config.Turn.Locked else Config.Turn.Free
	if direction then
		b.align.CFrame = CFrame.lookAlong(Vector3.zero, direction)
	end
end

-- Runs just after Roblox's camera script, so our mouse setting wins.
local function update()
	local b = body
	local alive = b ~= nil and b.humanoid.Health > 0
	locked = wanted and alive and not uiOpen()
	firstPerson = isFirstPerson()

	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if locked and not touch then
		holdingMouse = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	elseif holdingMouse then
		holdingMouse = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end

	dot.Visible = locked
	button.Visible = touch
	button.Text = if wanted then Config.TouchButton.TextOn else Config.TouchButton.TextOff

	if b then
		if Config.Lock.CameraOffset ~= Vector3.zero then
			local extra = if locked then Config.Lock.CameraOffset else Vector3.zero
			b.humanoid.CameraOffset = b.baseOffset + extra
		end
		updateBody(b)
	end
end

local function onCharacter(char: Model)
	body = nil
	attackUntil = 0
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

	dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(Config.Dot.Size, Config.Dot.Size)
	dot.BackgroundColor3 = Config.Dot.Color
	dot.BackgroundTransparency = Config.Dot.Transparency
	dot.BorderSizePixel = 0
	dot.Visible = false
	round:Clone().Parent = dot
	dot.Parent = gui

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
