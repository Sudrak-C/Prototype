--!strict
-- The loadout menu in a real place, when Workspace has a LoadoutScene
-- (LoadoutSceneConfig, LOADOUT_SCENE.md): the camera flies to the scene's
-- SceneCamera part and back, and a copy of the player as the Survivor (R6) stands on
-- its SceneStand, idling. Drag across the middle to turn it.
-- The copy is made on this client only, so nobody else sees it and players
-- opening the menu at once don't stand on each other; the real character
-- stays where it is and is never moved. Unless they are the Survivor now, it's
-- the server's copy of the avatar (Store.avatar).
-- The camera goes back to where it was, then to Roblox's own type (Custom), so
-- the camera lock carries on as before.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("LoadoutSceneConfig"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Store = require(script.Parent.Store)

export type Parts = { camera: BasePart, stand: BasePart }

export type WorldStage = {
	-- Turns the character up to `degrees` towards the camera and back.
	turn: (degrees: number, seconds: number) -> (),
	destroy: () -> (), -- removes the copy and flies the camera back
}

local WorldStage = {}

-- The game's own field of view (PlayerCamera sets it): the camera's may have a gun's or a
-- shake's part in it.
WorldStage.gameFieldOfView = nil :: number?

-- What a copy of a character mustn't keep: scripts, anything that pushes or
-- turns it, name tags and sounds.
local REMOVED = {
	"LuaSourceContainer",
	"BodyMover",
	"AlignOrientation",
	"AlignPosition",
	"LinearVelocity",
	"AngularVelocity",
	"VectorForce",
	"Torque",
	"BillboardGui",
	"ForceField",
	"Sound",
}

-- Where the camera was before the menu took it. Kept until it's back there,
-- so opening the menu again during the flight back doesn't lose it.
type Saved = { cframe: CFrame, fieldOfView: number }
local saved: Saved? = nil
local flight: Tween? = nil

local function fly(camera: Camera, goal: { [string]: any }, done: (() -> ())?)
	if flight then
		flight:Cancel()
	end
	local tween = TweenService:Create(camera, TweenInfo.new(Config.CameraTime, Config.CameraStyle, Config.CameraDirection), goal)
	flight = tween
	tween.Completed:Connect(function(state)
		if flight == tween then
			flight = nil
			if state == Enum.PlaybackState.Completed and done then
				done()
			end
		end
	end)
	tween:Play()
end

local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function yawOf(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

-- The two parts of the scene in the Workspace model `name` (the loadout
-- menu's if not given), or nil when there's no usable one.
function WorldStage.find(name: string?): Parts?
	local model = Workspace:FindFirstChild(name or Config.ModelName)
	if not model then
		return nil
	end
	local camera = model:FindFirstChild(Config.CameraPart, true)
	local stand = model:FindFirstChild(Config.StandPart, true)
	if camera and camera:IsA("BasePart") and stand and stand:IsA("BasePart") then
		return { camera = camera, stand = stand }
	end
	return nil
end

-- The idle in a character's Animate script, or "".
local function ownIdle(model: Model): string
	local animate = model:FindFirstChild("Animate")
	local idle = animate and animate:FindFirstChild("idle")
	if not idle then
		return ""
	end
	local first = idle:FindFirstChild("Animation1")
	if first and first:IsA("Animation") and first.AnimationId ~= "" then
		return first.AnimationId
	end
	for _, child in idle:GetChildren() do
		if child:IsA("Animation") and child.AnimationId ~= "" then
			return child.AnimationId
		end
	end
	return ""
end

-- A still, harmless copy: nothing in it runs, collides, gets hit or shows a name,
-- and it has no tags, so nothing takes it for a player or a target.
local function tidy(copy: Model)
	for _, tag in copy:GetTags() do
		copy:RemoveTag(tag)
	end
	for _, object in copy:GetDescendants() do
		local removed = false
		for _, class in REMOVED do
			if object:IsA(class) then
				removed = true
				break
			end
		end
		if not removed then
			for _, tag in object:GetTags() do
				object:RemoveTag(tag)
			end
		end
		if removed then
			object:Destroy()
		elseif object:IsA("BasePart") then
			object.Anchored = object.Name == "HumanoidRootPart"
			object.CanCollide = false
			object.CanQuery = false
			object.CanTouch = false
			object.LocalTransparencyModifier = 0
		elseif object:IsA("Humanoid") then
			object.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			object.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			object.EvaluateStateMachine = false
		end
	end
	copy.Name = "LoadoutCharacter"
end

local function copyOf(template: Model): Model?
	local was = template.Archivable
	template.Archivable = true -- characters can't be copied otherwise
	local ok, copy = pcall(template.Clone, template)
	template.Archivable = was
	return if ok and copy then copy else nil
end

WorldStage.tidy = tidy
WorldStage.copyOf = copyOf

-- Whether the camera is in the scene, or on its way there or back.
function WorldStage.isOpen(): boolean
	return saved ~= nil
end

-- The field of view the scene's camera part asks for.
function WorldStage.fieldOfView(parts: Parts): number
	local fieldOfView = parts.camera:GetAttribute("FieldOfView")
	if typeof(fieldOfView) == "number" and fieldOfView > 0 then
		return fieldOfView
	end
	local from = saved
	return if Config.FieldOfView > 0
		then Config.FieldOfView
		elseif from then from.fieldOfView
		else Workspace.CurrentCamera.FieldOfView
end

-- Flies the camera from wherever it is to `goal` (the scene's camera part if
-- not given). Returns the function that flies it back and gives it back to
-- Roblox.
function WorldStage.takeCamera(parts: Parts, goal: CFrame?): () -> ()
	local camera = Workspace.CurrentCamera
	if not saved then
		saved = { cframe = camera.CFrame, fieldOfView = WorldStage.gameFieldOfView or camera.FieldOfView }
	end
	local from = saved :: Saved
	local fieldOfView = WorldStage.fieldOfView(parts)
	camera.CameraType = Enum.CameraType.Scriptable
	fly(camera, { CFrame = goal or parts.camera.CFrame, FieldOfView = fieldOfView })
	local given = false
	return function()
		if given then
			return
		end
		given = true
		-- Back to where it was, then Roblox's again.
		fly(camera, { CFrame = from.cframe, FieldOfView = from.fieldOfView }, function()
			camera.CameraType = Enum.CameraType.Custom
			saved = nil
		end)
	end
end

-- `area` is where dragging turns the character (the middle of the menu).
function WorldStage.new(area: GuiObject, parts: Parts): WorldStage
	local alive = true

	-- The camera: from wherever it is to the scene's camera part.
	local giveBack = WorldStage.takeCamera(parts)
	local cameraAt = parts.camera.Position

	-- Where the feet go and which way it faces: the stand's bottom and front.
	local stand = parts.stand.CFrame
	local feet = (stand * CFrame.new(0, -parts.stand.Size.Y / 2, 0)).Position
	local standYaw = yawOf(stand.LookVector)

	local copy: Model? = nil
	local track: AnimationTrack? = nil
	local base = CFrame.identity -- the copy's pivot facing the stand's front
	local dragYaw = 0
	local turning: { from: number, seconds: number, angle: number }? = nil

	local function pose(extra: number)
		local current = copy
		if current then
			current:PivotTo(base * CFrame.Angles(0, dragYaw + extra, 0))
		end
	end

	local function place(template: Model)
		local idle = if Config.IdleAnimation ~= "" then Config.IdleAnimation else ownIdle(template)
		if idle == "" then
			idle = Ui.AvatarIdle
		end
		local new = copyOf(template)
		if not new then
			warn("[Loadout] couldn't copy the character for the scene")
			return
		end
		tidy(new)
		-- Feet on the stand: how far the pivot is above the lowest point.
		local box, size = new:GetBoundingBox()
		local above = new:GetPivot().Position.Y - (box.Position.Y - size.Y / 2)
		base = CFrame.new(feet + Vector3.new(0, above, 0)) * CFrame.Angles(0, standYaw, 0)
		copy = new
		pose(0)
		new.Parent = Workspace
		if idle ~= "" then
			local humanoid = new:FindFirstChildOfClass("Humanoid")
			local animator: Animator? = new:FindFirstChildWhichIsA("Animator", true)
			if not animator and humanoid then
				animator = Rough.new("Animator", {}, humanoid)
			end
			if animator then
				local animation = Instance.new("Animation")
				animation.AnimationId = idle
				local ok, loaded = pcall(animator.LoadAnimation, animator, animation)
				if ok then
					loaded.Looped = true
					loaded.Priority = Enum.AnimationPriority.Idle
					loaded:Play(0)
					track = loaded
				end
			end
		end
	end

	-- As the Survivor: in the lobby their body is still the normal avatar.
	local character = Players.LocalPlayer.Character
	if character and MoveRules.isSurvivorBody(character) then
		place(character)
	else
		task.spawn(function()
			local avatar = Store.avatar() or Players.LocalPlayer.Character
			if alive and avatar then
				place(avatar)
			end
		end)
	end

	-- Dragging across the middle turns it.
	local handle = Rough.new("TextButton", {
		Name = "Turn",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		ZIndex = 10,
	}, area)
	local drag: InputObject? = nil
	local dragX = 0
	handle.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if not drag and (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch) then
			drag = input
			dragX = input.Position.X
		end
	end)
	local connections = {
		UserInputService.InputChanged:Connect(function(input)
			local current = drag
			if not current then
				return
			end
			local mouse = current.UserInputType == Enum.UserInputType.MouseButton1
				and input.UserInputType == Enum.UserInputType.MouseMovement
			if mouse or input == current then
				dragYaw += math.rad((input.Position.X - dragX) * Config.DragSpeed)
				dragX = input.Position.X
				if not turning then
					pose(0)
				end
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			local current = drag
			if current and (input == current or input.UserInputType == Enum.UserInputType.MouseButton1) then
				drag = nil
			end
		end),
		-- A turn: out to its angle and back, on a sine.
		RunService.RenderStepped:Connect(function()
			local turn = turning
			if not turn then
				return
			end
			local progress = (os.clock() - turn.from) / turn.seconds
			if progress >= 1 then
				turning = nil
				pose(0)
			else
				pose(turn.angle * math.sin(math.pi * progress))
			end
		end),
	}

	return {
		turn = function(degrees, seconds)
			local current = copy
			if not current or seconds <= 0 then
				return
			end
			local towards = cameraAt - base.Position
			local facing = yawOf(Vector3.new(towards.X, 0, towards.Z))
			local off = wrap(facing - standYaw - dragYaw)
			local most = math.rad(degrees)
			local angle = if math.abs(off) > math.rad(5) then math.sign(off) * math.min(math.abs(off), most) else most
			turning = { from = os.clock(), seconds = seconds, angle = angle }
		end,
		destroy = function()
			alive = false
			for _, connection in connections do
				connection:Disconnect()
			end
			handle:Destroy()
			if track then
				track:Stop(0)
				track:Destroy()
			end
			if copy then
				copy:Destroy()
				copy = nil
			end
			giveBack()
		end,
	}
end

return WorldStage
