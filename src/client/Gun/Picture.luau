--!strict
-- A small picture of a gun, seen from the side with the muzzle to the right, made from
-- its own model: flat off-white, without its textures. For the hotbar and the loadout
-- menu, so a new gun needs no image.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))
local GunModel = require(Shared:WaitForChild("GunModel"))

local P = Config.Picture

local Picture = {}

local function makePlain(model: Model)
	for _, object in model:GetDescendants() do
		if object:IsA("BasePart") then
			object.Color = Color3.new(1, 1, 1)
			object.Material = Enum.Material.SmoothPlastic
			object.Reflectance = 0
			object.Anchored = true
			if object:IsA("MeshPart") then
				object.TextureID = ""
			elseif object:IsA("PartOperation") then
				object.UsePartColor = true
			end
		elseif object:IsA("FileMesh") then
			object.TextureId = ""
			object.VertexColor = Vector3.one
		elseif object:IsA("SurfaceAppearance") or object:IsA("Decal") then
			object:Destroy()
		end
	end
end

-- The corners of everything visible, from Root.
local function bounds(model: Model, root: BasePart): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local place = root.CFrame:ToObjectSpace(part.CFrame)
			local half = part.Size / 2
			local reach = Vector3.new(
				math.abs(place.XVector.X * half.X) + math.abs(place.YVector.X * half.Y) + math.abs(place.ZVector.X * half.Z),
				math.abs(place.XVector.Y * half.X) + math.abs(place.YVector.Y * half.Y) + math.abs(place.ZVector.Y * half.Z),
				math.abs(place.XVector.Z * half.X) + math.abs(place.YVector.Z * half.Y) + math.abs(place.ZVector.Z * half.Z)
			)
			low = low:Min(place.Position - reach)
			high = high:Max(place.Position + reach)
		end
	end
	return low, high
end

local function draw(view: ViewportFrame, gun: Config.Gun)
	local model = GunModel.make(gun)
	local root = model.PrimaryPart :: BasePart
	makePlain(model)
	model:PivotTo(root.CFrame:ToObjectSpace(model:GetPivot())) -- Root in the middle of its world
	local low, high = bounds(model, root)
	if low.X > high.X then
		model:Destroy()
		return
	end
	local middle, size = (low + high) / 2, high - low
	-- From far away with a narrow view, so it's nearly flat. All of it fits the width or
	-- the height, whichever is tighter.
	local wide = size.Z / math.max(view.AbsoluteSize.X / math.max(view.AbsoluteSize.Y, 1), 0.1)
	local across = math.max(wide, size.Y) * (1 + P.Margin)
	local camera = Instance.new("Camera")
	camera.FieldOfView = P.FieldOfView
	local distance = across / 2 / math.tan(math.rad(P.FieldOfView / 2)) + size.X / 2
	camera.CFrame = CFrame.lookAt(middle + Vector3.new(distance, 0, 0), middle)
	camera.Parent = view
	view.CurrentCamera = camera
	model.Parent = view
end

-- An empty picture; show() puts a gun in it.
function Picture.new(parent: Instance, size: UDim2, zIndex: number): ViewportFrame
	local view = Instance.new("ViewportFrame")
	view.Name = "GunPicture"
	view.AnchorPoint = Vector2.new(0.5, 0.5)
	view.Position = UDim2.fromScale(0.5, 0.5)
	view.Size = size
	view.BackgroundTransparency = 1
	view.Ambient = P.Ambient
	view.LightColor = P.Light
	view.LightDirection = P.LightDirection
	view.Visible = false
	view.ZIndex = zIndex
	view.Parent = parent
	return view
end

-- Shows the gun with this id. Returns whether there is one.
function Picture.show(view: ViewportFrame, id: any): boolean
	local gun = GunMath.get(id)
	view.Visible = gun ~= nil
	local shown = if gun then gun.Id else nil
	if view:GetAttribute("Gun") == shown then
		return gun ~= nil
	end
	view:SetAttribute("Gun", shown)
	view:ClearAllChildren()
	if gun then
		task.spawn(function()
			if not game:IsLoaded() then
				game.Loaded:Wait() -- the pack may not be here yet
			end
			-- Its size isn't known in the frame it was made in.
			for _ = 1, 30 do
				task.wait()
				if view.AbsoluteSize.X >= 1 then
					break
				end
			end
			if view.Parent and view:GetAttribute("Gun") == gun.Id and #view:GetChildren() == 0 then
				draw(view, gun)
			end
		end)
	end
	return gun ~= nil
end

return Picture
