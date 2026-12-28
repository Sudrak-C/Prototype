--!strict
-- The test panel's camera. Flying: W A S D, E and Q up and down, Shift = faster, right
-- mouse button = look around. Around something: right mouse button = turn, wheel = zoom.
-- The player's body stands still meanwhile, and gets the camera back afterwards.

local ContextActionService = game:GetService("ContextActionService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CameraLock = require(script.Parent.Parent.CameraLock)
local PlayerCamera = require(script.Parent.Parent.PlayerCamera)

export type Focus = {
	at: () -> CFrame?, -- what to look at, and its front; nil = it's gone
	distance: number,
}

local FreeCamera = {}

-- Set by the panel: it ended, whoever ended it.
FreeCamera.onEnd = nil :: (() -> ())?

local STEP, SINK = "GunLabCamera", "GunLabKeys"
local SPEED, FAST = 22, 70 -- studs per second
local TURN = 0.0045 -- radians per pixel
local KEYS = {
	Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Q, Enum.KeyCode.E,
	Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
	Enum.KeyCode.Space, Enum.KeyCode.LeftShift,
}

local on = false
local focus: Focus? = nil
local position = Vector3.zero
local yaw, pitch = 0, 0
local distance = 10
local shown: CFrame? = nil
local connections: { RBXScriptConnection } = {}

local function isDown(key: Enum.KeyCode): number
	return if UserInputService:IsKeyDown(key) then 1 else 0
end

local function update(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	local turning = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	UserInputService.MouseBehavior = if turning
		then Enum.MouseBehavior.LockCurrentPosition
		else Enum.MouseBehavior.Default
	if turning then
		local moved = UserInputService:GetMouseDelta()
		yaw -= moved.X * TURN
		pitch = math.clamp(pitch - moved.Y * TURN, -1.45, 1.45)
	end
	local turn = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	local goal: CFrame
	local around = focus
	if around then
		local at = around.at()
		if not at then
			FreeCamera.stop()
			return
		end
		position = at.Position - turn.LookVector * distance
		goal = turn.Rotation + position
	else
		local move = Vector3.new(
			isDown(Enum.KeyCode.D) - isDown(Enum.KeyCode.A),
			isDown(Enum.KeyCode.E) - isDown(Enum.KeyCode.Q),
			isDown(Enum.KeyCode.S) - isDown(Enum.KeyCode.W)
		)
		if move.Magnitude > 0 and not UserInputService:GetFocusedTextBox() then
			local speed = if isDown(Enum.KeyCode.LeftShift) == 1 then FAST else SPEED
			position += turn:VectorToWorldSpace(move.Unit) * speed * dt
		end
		goal = turn.Rotation + position
	end
	local last = shown or goal
	local now = last:Lerp(goal, 1 - math.exp(-14 * dt))
	shown = now
	camera.CFrame = now
	camera.Focus = now * CFrame.new(0, 0, -10)
end

local function start()
	if on then
		return
	end
	on = true
	local camera = workspace.CurrentCamera
	if camera then
		shown = camera.CFrame
		position = camera.CFrame.Position
		local look = camera.CFrame.LookVector
		yaw, pitch = math.atan2(-look.X, -look.Z), math.asin(math.clamp(look.Y, -1, 1))
	end
	CameraLock.setAway(true)
	PlayerCamera.take()
	ContextActionService:BindActionAtPriority(SINK, function()
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 50, table.unpack(KEYS))
	table.insert(connections, UserInputService.InputChanged:Connect(function(input, processed)
		if focus and not processed and input.UserInputType == Enum.UserInputType.MouseWheel then
			distance = math.clamp(distance * (1 - input.Position.Z * 0.12), 1.2, 60)
		end
	end))
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 6, update)
end

function FreeCamera.isOn(): boolean
	return on
end

function FreeCamera.isFocused(): boolean
	return on and focus ~= nil
end

-- Whether it's this that it turns around.
function FreeCamera.isAt(at: () -> CFrame?): boolean
	return on and focus ~= nil and focus.at == at
end

function FreeCamera.fly()
	focus = nil
	start()
end

-- Goes to something and turns around it.
function FreeCamera.look(at: Focus)
	start()
	focus = at
	distance = at.distance
	FreeCamera.from(150)
end

-- Looks at it from this side: 0 = its back, 90 = its right, 180 = its front. `closer` =
-- another distance.
function FreeCamera.from(degrees: number, closer: number?, down: number?)
	local around = focus
	local at = around and around.at()
	if at then
		local look = at.LookVector
		yaw = math.atan2(-look.X, -look.Z) + math.rad(degrees)
		pitch = math.rad(-(down or 8))
		distance = closer or (around :: Focus).distance
	end
end

function FreeCamera.stop()
	if not on then
		return
	end
	on, focus, shown = false, nil, nil
	RunService:UnbindFromRenderStep(STEP)
	ContextActionService:UnbindAction(SINK)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	CameraLock.setAway(false)
	PlayerCamera.restore()
	if FreeCamera.onEnd then
		FreeCamera.onEnd()
	end
end

return FreeCamera
