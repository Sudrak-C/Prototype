--!strict
-- Bottom-right cooldown icons: Q, E, R (Hunters only) and F (parry).
-- Reads the server's CD_<key> attributes on the player. Flat squares.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("CombatConfig"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local LocalState = require(script.Parent.LocalState)

local CooldownIcons = {}

local SIZE = 60
local BACK = Color3.fromRGB(40, 40, 40)
local EMPTY = Color3.fromRGB(25, 25, 25)

type Slot = { key: string, cooldown: number, overlay: Frame, timer: TextLabel }

local function label(parent: Instance, text: string, size: number, pos: UDim2, anchor: Vector2): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = anchor
	l.Position = pos
	l.Size = UDim2.new(1, -6, 0, size + 2)
	l.Font = Enum.Font.GothamBold
	l.TextSize = size
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.ZIndex = 3
	l.Parent = parent
	return l
end

local function makeSlot(parent: Instance, order: number, key: string, name: string?, cooldown: number): Slot
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(SIZE, SIZE)
	frame.BackgroundColor3 = if name then BACK else EMPTY
	frame.BorderSizePixel = 0
	frame.LayoutOrder = order
	frame.ClipsDescendants = true
	frame.Parent = parent

	label(frame, key, 14, UDim2.fromOffset(4, 2), Vector2.zero)
	local nameLabel = label(frame, name or "-", 10, UDim2.new(0, 4, 1, -2), Vector2.new(0, 1))
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	if not name then
		nameLabel.TextColor3 = Color3.fromRGB(120, 120, 120)
	end

	local overlay = Instance.new("Frame")
	overlay.AnchorPoint = Vector2.new(0, 1)
	overlay.Position = UDim2.fromScale(0, 1)
	overlay.Size = UDim2.fromScale(1, 0)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 0.35
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 2
	overlay.Parent = frame

	local timer = label(frame, "", 18, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	timer.TextXAlignment = Enum.TextXAlignment.Center

	return { key = key, cooldown = cooldown, overlay = overlay, timer = timer }
end

function CooldownIcons.init()
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "CooldownIcons"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(1, 1)
	row.Position = UDim2.new(1, -16, 1, -16)
	row.Size = UDim2.fromOffset(4 * (SIZE + 8), SIZE)
	row.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = row

	local slots: { Slot } = {}

	local function rebuild()
		for _, child in row:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		table.clear(slots)

		local def = Registry.get(player:GetAttribute("Character"))
		local abilities = def.Abilities :: any
		local keys = if def.Role == "Hunter" then { "Q", "E", "R" } else { "Q", "E" }
		for i, key in keys do
			local ability = abilities[key]
			local usable = ability and ability.Server
			table.insert(slots, makeSlot(row, i, key, usable and ability.Name or nil, usable and ability.Cooldown or 1))
		end
		table.insert(slots, makeSlot(row, 10, "F", "Parry", Config.Parry.Cooldown))
	end

	rebuild()
	player:GetAttributeChangedSignal("Character"):Connect(rebuild)

	RunService.RenderStepped:Connect(function()
		local now = LocalState.now()
		for _, slot in slots do
			local readyAt = (player:GetAttribute("CD_" .. slot.key) :: number?) or 0
			local left = math.max(0, readyAt - now)
			slot.overlay.Size = UDim2.fromScale(1, math.clamp(left / slot.cooldown, 0, 1))
			slot.timer.Text = if left > 0 then string.format("%.1f", left) else ""
		end
	end)
end

return CooldownIcons
