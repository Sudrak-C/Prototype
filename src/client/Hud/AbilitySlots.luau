--!strict
-- Bottom right: ability slots as jagged squares with a rough white outline,
-- icon (UiConfig.Icons.Abilities, blank if empty), key label, name and
-- cooldown. Protectors: Q E F. Hunters: Q E R F. Survivors instead get an
-- ammo placeholder.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local HudRoot = require(script.Parent.HudRoot)
local Rough = require(script.Parent.Rough)

local C = UiConfig.Colors

type Slot = { key: string, cooldown: number, overlay: Frame, timer: TextLabel }

local AbilitySlots = {}

local SLOT = 72
local GAP = 16

local function makeSlot(parent: Instance, order: number, key: string, name: string?, cooldown: number): Slot
	local holder = Rough.holder(parent, UDim2.fromOffset(SLOT, SLOT + 22))
	holder.LayoutOrder = order

	local box = Rough.panel(holder, Vector2.new(SLOT, SLOT), {
		outline = if name then C.Outline else C.TextDim,
		grunge = true,
	})

	local icon = Rough.new("ImageLabel", {
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = if name then 0.3 else 0.7,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.58, 0.58),
		Image = if name then (UiConfig.Icons.Abilities :: any)[name] or "" else "",
		ImageColor3 = C.Text,
		ZIndex = Rough.Z.Content,
	}, box)

	-- Key label in a small tag over the top-left corner.
	local tag = Rough.panel(box, Vector2.new(20, 20), { transparency = 0, outline = C.TextDim })
	tag.Position = UDim2.fromOffset(-7, -7)
	tag.ZIndex = 7
	local keyText = Rough.text(tag, key, 15)
	keyText.ZIndex = 8

	-- Cooldown shade, inside the torn edge, filling up from the bottom.
	local inset = UiConfig.Frame.Inset
	local shadeArea = Rough.holder(box, UDim2.new(1, -inset * 2, 1, -inset * 2), UDim2.fromOffset(inset, inset))
	shadeArea.ZIndex = Rough.Z.Overlay
	local overlay = Rough.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = Rough.Z.Overlay,
	}, shadeArea)

	local timer = Rough.text(box, "", 24)

	local label = Rough.text(holder, name or "-", 15, if name then C.Text else C.TextDim)
	label.Position = UDim2.fromOffset(-8, SLOT + 5)
	label.Size = UDim2.new(1, 16, 0, 16)
	label.TextTruncate = Enum.TextTruncate.AtEnd

	return { key = key, cooldown = cooldown, overlay = overlay, timer = timer }
end

local function makeAmmo(parent: Instance, lift: number): Frame
	local panel = Rough.panel(parent, Vector2.new(150, 52), { outline = C.TextDim, grunge = true })
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.Position = UDim2.new(1, -16, 1, -16 - lift)

	local caption = Rough.text(panel, "ammo", 14, C.TextDim)
	caption.Size = UDim2.new(1, 0, 0, 18)
	caption.Position = UDim2.fromOffset(0, 4)
	local count = Rough.text(panel, "- / -", 24)
	count.Size = UDim2.new(1, 0, 0, 26)
	count.Position = UDim2.fromOffset(0, 20)
	return panel
end

function AbilitySlots.init(canvas: Frame)
	local player = Players.LocalPlayer
	local lift = if HudRoot.isTouchOnly() then UiConfig.TouchLift else 0

	local row = Rough.holder(
		canvas,
		UDim2.fromOffset(4 * (SLOT + GAP), SLOT + 22),
		UDim2.new(1, -20, 1, -14 - lift),
		Vector2.new(1, 1)
	)
	Rough.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, GAP),
	}, row)

	local ammo = makeAmmo(canvas, lift)
	local slots: { Slot } = {}

	local function rebuild()
		for _, child in row:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		table.clear(slots)

		local def = Registry.get(player:GetAttribute("Character"))
		local role = def.Role
		row.Visible = role ~= "Survivor"
		ammo.Visible = role == "Survivor"
		if role == "Survivor" then
			return
		end

		local abilities = def.Abilities :: any
		local keys = if role == "Hunter" then { "Q", "E", "R" } else { "Q", "E" }
		for i, key in keys do
			local ability = abilities[key]
			local usable = ability and ability.Server
			table.insert(slots, makeSlot(row, i, key, usable and ability.Name or nil, usable and ability.Cooldown or 1))
		end
		table.insert(slots, makeSlot(row, 10, "F", "Parry", CombatConfig.Parry.Cooldown))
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

return AbilitySlots
