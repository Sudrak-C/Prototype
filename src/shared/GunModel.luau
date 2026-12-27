--!strict
-- Finds the guns' models in ReplicatedStorage.GunPack. Without the pack, or with a
-- broken gun in it, there's one clear warning and a plain block takes its place, so
-- everything still works.
-- A gun: a Model with a PrimaryPart "Root" at the right hand's grip, looking along the
-- barrel, with the attachments Muzzle, Eject, RightGrip and LeftGrip. What moves hangs
-- on a Motor6D in Root named Mag, Bolt or Pump. All of these but Root are optional.
-- Our copies are Scale times as big as the model in the pack, which stays as it is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.GunConfig)

local GunModel = {}

local warned: { [string]: boolean } = {}

local function warnOnce(key: string, text: string)
	if not warned[key] then
		warned[key] = true
		warn(`[Guns] {text}`)
	end
end

local function attach(root: BasePart, name: string, position: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = position
	attachment.Parent = root
end

local function block(gun: Config.Gun): Model
	local size = Config.Block.Size
	local model = Instance.new("Model")
	model.Name = gun.Model
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one * 0.2
	root.Transparency = 1
	root.Parent = model
	local body = Instance.new("Part")
	body.Name = "Block"
	body.Size = size
	body.Color = Config.Block.Color
	body.CFrame = root.CFrame * CFrame.new(0, size.Y / 2, 0.4 - size.Z / 2)
	local weld = Instance.new("Weld")
	weld.Part0 = root
	weld.Part1 = body
	weld.C0 = root.CFrame:ToObjectSpace(body.CFrame)
	weld.Parent = body
	body.Parent = model
	attach(root, "RightGrip", Vector3.zero)
	attach(root, "LeftGrip", Vector3.new(0, 0, -0.9))
	attach(root, "Muzzle", Vector3.new(0, size.Y / 2, 0.4 - size.Z))
	attach(root, "Eject", Vector3.new(size.X / 2, size.Y / 2, -0.4))
	model.PrimaryPart = root
	return model
end

-- The gun in the pack, not a copy; nil (and a warning) if it isn't usable.
local function template(gun: Config.Gun): Model?
	local folder = ReplicatedStorage:FindFirstChild(Config.Folder)
	if not folder then
		warnOnce("", `ReplicatedStorage.{Config.Folder} is missing, so every gun is a plain block (see GUNS.md)`)
		return nil
	end
	local model = folder:FindFirstChild(gun.Model)
	if not (model and model:IsA("Model")) then
		warnOnce(gun.Id, `{Config.Folder} has no Model "{gun.Model}", so {gun.Name} is a plain block`)
		return nil
	elseif not model.PrimaryPart then
		warnOnce(gun.Id, `{Config.Folder}.{gun.Model} has no PrimaryPart, so {gun.Name} is a plain block`)
		return nil
	end
	return model
end

local function clean(model: Model): Model
	for _, object in model:GetDescendants() do
		if object:IsA("BasePart") then
			object.Anchored = false
			object.CanCollide = false
			object.CanQuery = false
			object.CanTouch = false
			object.CastShadow = false
			object.Massless = true
		elseif object:IsA("LuaSourceContainer") then
			object:Destroy()
		end
	end
	return model
end

-- One cleaned copy of each gun in the pack, to clone from.
local ready: { [string]: Model } = {}

-- A new copy that nothing can touch and that has no shadow, not in the world yet.
function GunModel.make(gun: Config.Gun): Model
	local known = ready[gun.Id]
	if known then
		return known:Clone()
	end
	local found = template(gun)
	if not found then
		return clean(block(gun))
	end
	local model = clean(found:Clone())
	-- (Its muzzle, its joints and where the left hand goes come along.)
	model:ScaleTo(model:GetScale() * gun.Scale)
	ready[gun.Id] = model
	return model:Clone()
end

-- Where an attachment of the gun is, from Root.
function GunModel.point(model: Model, name: string): Vector3
	local root = model.PrimaryPart
	local found = root and root:FindFirstChild(name)
	return if found and found:IsA("Attachment") then found.Position else Vector3.zero
end

function GunModel.joint(model: Model, name: string): Motor6D?
	local root = model.PrimaryPart
	local found = root and root:FindFirstChild(name)
	return if found and found:IsA("Motor6D") then found else nil
end

return GunModel
