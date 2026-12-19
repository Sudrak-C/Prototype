--!strict
-- Loads the lobby's avatar headshots before the reels need them.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RollConfig"))

export type Face = { image: string, color: Color3 } -- image "" = blank

local Faces = {}

local function find(member: Config.Member): string
	if member.Image ~= "" then
		return member.Image
	end
	if member.UserId <= 0 then
		return "" -- Studio's test players have no avatar picture
	end
	local ok, image = pcall(
		Players.GetUserThumbnailAsync,
		Players,
		member.UserId,
		Enum.ThumbnailType.HeadShot,
		Enum.ThumbnailSize.Size420x420
	)
	return if ok then image else ""
end

local function preload(image: string)
	if image ~= "" then
		local label = Instance.new("ImageLabel")
		label.Image = image
		ContentProvider:PreloadAsync({ label })
		label:Destroy()
	end
end

-- Returns one face per lobby member, filled in as they load, and a function
-- that tells whether everything has.
function Faces.load(lobby: { Config.Member }): ({ Face }, () -> boolean)
	local faces: { Face } = {}
	local left = #lobby
	local fakes = 0
	for i, member in lobby do
		local color = Color3.new(1, 1, 1)
		if member.Fake then
			color = Config.FakeFace.Colors[fakes % #Config.FakeFace.Colors + 1]
			fakes += 1
		end
		local face = { image = "", color = color }
		faces[i] = face
		task.spawn(function()
			face.image = find(member)
			preload(face.image)
			left -= 1
		end)
	end
	for _, entity in Config.Entities do
		left += 1
		task.spawn(function()
			preload(entity.Icon)
			left -= 1
		end)
	end
	return faces, function()
		return left <= 0
	end
end

return Faces
