--!strict
-- Draws short-lived flat images ("planes") in the world, only on this client. Each one has a pose function that says where it is, how big
-- and how see-through at any moment of its life. Parts are reused while
-- anything is showing, and destroyed once nothing has been for a while.
-- Textures, tint and limits are in shared/VfxConfig.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local VFX = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VfxConfig"))

export type Texture = { Id: string, Fill: number }
-- t goes from 0 to 1. Returns the place (its front is the flat side), the size
-- in studs across and the transparency.
export type Pose = (t: number) -> (CFrame, number, number)

type Item = {
	kind: string, -- what it can be reused as
	part: Part,
	startedAt: number,
	life: number,
	update: (t: number) -> (),
	isOver: boolean, -- has had a frame at the very end of its life
}

local VfxPool = {}

local KEEP_SECONDS = 8 -- unused parts wait this long for the next image

local live: { Item } = {}
local emptySince = 0
-- A tint times VfxConfig.Brightness, as the images are drawn.
local function brighten(tint: Color3): Color3
	return Color3.new(tint.R * VFX.Brightness, tint.G * VFX.Brightness, tint.B * VFX.Brightness)
end
local bright = brighten(VFX.Tint)
local free: { [string]: { Part } } = {}
local folder: Folder? = nil
local connection: RBXScriptConnection? = nil

local failed: { [string]: boolean } = {} -- ids that couldn't be loaded
local warned: { [string]: boolean } = {}

-- Starts and ends gently (Sine InOut). Both 0 to 1.
function VfxPool.smooth(t: number): number
	return (1 - math.cos(math.clamp(t, 0, 1) * math.pi)) / 2
end

-- How visible something is at `t` of its life: 0 at both ends, 1 in between.
-- `fadeIn` and `fadeOut` are the shares of its life that takes.
function VfxPool.visibility(t: number, fadeIn: number, fadeOut: number): number
	return VfxPool.smooth(t / math.max(fadeIn, 0.001)) * VfxPool.smooth((1 - t) / math.max(fadeOut, 0.001))
end

-- One of these textures at random, or nil (and one warning) if none is usable.
function VfxPool.pick(names: { string }): Texture?
	local usable: { Texture } = {}
	for _, name in names do
		local texture = VFX.Textures[name]
		if texture and texture.Id ~= "" and not failed[texture.Id] then
			table.insert(usable, texture)
		elseif not warned[name] then
			warned[name] = true
			warn(`[Vfx] texture "{name}" is missing or didn't load, so it's left out`)
		end
	end
	return if #usable > 0 then usable[math.random(#usable)] else nil
end

-- An invisible part that nothing can touch, already in the world.
function VfxPool.makePart(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	local home = folder
	if not home then
		home = Instance.new("Folder")
		home.Name = "Vfx"
		home.Parent = workspace
		folder = home
	end
	part.Parent = home
	return part
end

local function take(kind: string): (Part, boolean)
	local list = free[kind]
	local part = list and table.remove(list)
	if part then
		part.Parent = folder
		return part, false
	end
	return VfxPool.makePart(), true
end

local function release(item: Item)
	item.part.Parent = nil
	local list = free[item.kind] or {}
	free[item.kind] = list
	table.insert(list, item.part)
end

local function step()
	local now = os.clock()
	for i = #live, 1, -1 do
		local item = live[i]
		if item.isOver then
			live[i] = live[#live]
			live[#live] = nil
			release(item)
		else
			-- Shown at its invisible end for a frame before the part is taken away.
			local t = math.min((now - item.startedAt) / item.life, 1)
			item.isOver = t >= 1
			item.update(t)
		end
	end
	if #live > 0 then
		emptySince = now
	elseif connection and now - emptySince > KEEP_SECONDS then
		connection:Disconnect()
		connection = nil
		for _, list in free do
			for _, part in list do
				part:Destroy()
			end
		end
		table.clear(free)
	end
end

local function add(item: Item)
	item.update(0)
	table.insert(live, item)
	emptySince = os.clock()
	if not connection then
		connection = RunService.RenderStepped:Connect(step)
	end
end

-- Ends the plane that's closest to its end, which is hardly visible any more.
local function makeRoom()
	local now = os.clock()
	local oldest, furthest = 0, -1
	for i, item in live do
		local t = (now - item.startedAt) / item.life
		if t > furthest then
			oldest, furthest = i, t
		end
	end
	local item = live[oldest]
	if item then
		live[oldest] = live[#live]
		live[#live] = nil
		release(item)
	end
end

-- Shows a texture on both sides of a thin, invisible part, in VfxConfig.Tint or
-- the tint given.
function VfxPool.plane(texture: Texture, life: number, pose: Pose, tint: Color3?)
	if #live >= VFX.MaxPlanes then
		makeRoom()
	end
	local part, isNew = take(texture.Id)
	if isNew then
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local decal = Instance.new("Decal")
			decal.Face = face
			decal.Texture = texture.Id
			decal.Parent = part
		end
	end
	local decals = part:GetChildren()
	-- Every time: the part may last have been used by an attack with another tint.
	local color = if tint then brighten(tint) else bright
	for _, decal in decals do
		(decal :: Decal).Color3 = color
	end
	add({
		kind = texture.Id,
		part = part,
		startedAt = os.clock(),
		life = life,
		update = function(t)
			local place, size, transparency = pose(t)
			local width = size / texture.Fill -- the image has an empty margin
			part.Size = Vector3.new(width, width, VFX.PlaneThickness)
			part.CFrame = place
			for _, decal in decals do
				(decal :: Decal).Transparency = transparency
			end
		end,
		isOver = false,
	})
end

-- Loads every texture, so the first attack doesn't pop in.
function VfxPool.init()
	task.spawn(function()
		local decals: { Instance } = {}
		for _, texture in VFX.Textures do
			if texture.Id ~= "" then
				local decal = Instance.new("Decal")
				decal.Texture = texture.Id
				table.insert(decals, decal)
			end
		end
		ContentProvider:PreloadAsync(decals, function(id: string, status: Enum.AssetFetchStatus)
			if status == Enum.AssetFetchStatus.Failure then
				failed[id] = true
			end
		end)
	end)
end

return VfxPool
