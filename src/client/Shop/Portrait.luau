--!strict
-- A round portrait of an entity, for the shop's rows and roll list: a small 3D
-- view of its rig's head and shoulders (ReplicatedStorage.ShopModels, copied
-- there from ServerStorage by server/ShopModels), held in the first pose of
-- its idle and lit from the side, inside a stamp ring. Without a rig, the
-- first letter of its name. Settings in ShopUiConfig.Portrait.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Preview = require(script.Parent.Preview)
local Widgets = require(script.Parent.Widgets)

local P = Ui.Portrait

export type Portrait = {
	frame: Frame,
	setDim: (dim: boolean) -> (), -- darker, for entities the player doesn't own
	setRingColor: (color: Color3) -> (),
}

local Portrait = {}

local WHITE = Color3.new(1, 1, 1)

local function template(entity: Config.Entity): Model?
	local folder = ReplicatedStorage:FindFirstChild("ShopModels")
	local found = folder and folder:FindFirstChild(entity.Name)
	return if found and found:IsA("Model") then found else nil
end

-- The copy in its idle's first pose, and the camera on its head and shoulders.
local function fill(view: ViewportFrame, entity: Config.Entity, source: Model)
	local world = Rough.new("WorldModel", {}, view)
	local model = source:Clone()
	model:PivotTo(CFrame.Angles(0, math.rad(entity.Yaw), 0))
	if entity.IdleAnimation ~= "" then
		Preview.alignToMixamo(model)
	end
	for _, object in model:GetDescendants() do
		if object:IsA("LuaSourceContainer") then
			object:Destroy()
		elseif object:IsA("BasePart") then
			object.Anchored = object.Name == "HumanoidRootPart" or object == model.PrimaryPart
		end
	end
	model.Parent = world

	-- The top of the model, down by Show of its height; the camera in front
	-- (rigs face -Z), far enough back for that band to fit.
	local box, size = model:GetBoundingBox()
	local top = box.Position.Y + size.Y / 2
	local band = math.max(size.Y * P.Show, 0.5)
	local look = Vector3.new(box.Position.X, top - band / 2, box.Position.Z)
	local distance = band * P.Margin / 2 / math.tan(math.rad(P.FieldOfView) / 2)
	local camera = Rough.new("Camera", { FieldOfView = P.FieldOfView }, view)
	camera.CFrame = CFrame.lookAt(look - Vector3.new(0, 0, distance), look)
	view.CurrentCamera = camera

	if entity.IdleAnimation ~= "" then
		local animation = Instance.new("Animation")
		animation.AnimationId = entity.IdleAnimation
		local animator = Preview.findAnimator(model)
		local ok, track = pcall(animator.LoadAnimation, animator, animation)
		if ok then
			track.Priority = Enum.AnimationPriority.Idle
			track:Play(0, 1, 0) -- speed 0: held in its first pose
		end
	end
end

-- A square of `size` pixels in `parent`, centred on its own middle.
function Portrait.new(parent: Instance, entity: Config.Entity, size: number): Portrait
	local frame = Rough.new("Frame", {
		Name = "Portrait",
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		ZIndex = Widgets.Z.Content,
	}, parent)
	-- A frame of its own, so it fades with the row (viewports don't fade).
	local back = Rough.new("Frame", {
		Name = "Back",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = P.Back,
		BorderSizePixel = 0,
		ZIndex = Widgets.Z.Content,
	}, frame)
	Rough.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, back)

	local source = template(entity)
	local view: ViewportFrame? = nil
	local letter: TextLabel? = nil
	if source then
		local new = Rough.new("ViewportFrame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Ambient = P.Ambient,
			LightColor = P.LightColor,
			LightDirection = P.LightDirection,
			ZIndex = Widgets.Z.Content,
		}, frame)
		Rough.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, new)
		local ok, problem = pcall(fill, new, entity, source)
		if not ok then
			warn(`[Shop] couldn't make the portrait of {entity.Name}: {problem}`)
		end
		view = new
	else
		local label = Widgets.text(frame, string.upper(string.sub(entity.Name, 1, 1)), math.round(size * P.LetterTextSize), P.LetterColor)
		label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Bold)
		label.TextTruncate = Enum.TextTruncate.None
		letter = label
	end

	local ring = Rough.new("ImageLabel", {
		Name = "Ring",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(P.RingSize, P.RingSize),
		BackgroundTransparency = 1,
		Image = Ui.Images.Ring,
		ImageColor3 = P.RingColor,
		ZIndex = Widgets.Z.Content + 1,
	}, frame)

	return {
		frame = frame,
		setDim = function(dim)
			local shade = if dim then Ui.Rows.LockedPortrait else WHITE
			if view then
				view.ImageColor3 = shade
			end
			if letter then
				letter.TextColor3 = if dim then Ui.Rows.LockedQuote else P.LetterColor
			end
		end,
		setRingColor = function(color)
			ring.ImageColor3 = color
		end,
	}
end

return Portrait
