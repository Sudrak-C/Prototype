--!strict
-- Looks up items by id, and shows one: its picture, or the first letter of its
-- name while it has none.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmoryConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmoryConfig"))

local ItemInfo = {}

local byId: { [string]: ArmoryConfig.Item } = {}
for _, item in ArmoryConfig.Items do
	byId[item.Id] = item
end

function ItemInfo.get(id: any): ArmoryConfig.Item?
	return if typeof(id) == "string" then byId[id] else nil
end

function ItemInfo.show(item: ArmoryConfig.Item?, icon: ImageLabel, letter: TextLabel)
	local hasIcon = item ~= nil and item.Icon ~= ""
	icon.Visible = hasIcon
	icon.Image = if item then item.Icon else ""
	letter.Visible = not hasIcon
	letter.Text = if item then string.upper(string.sub(item.Name, 1, 1)) else ""
end

return ItemInfo
