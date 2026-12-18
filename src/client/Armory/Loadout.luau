--!strict
-- The LOADOUT panel under GEAR: what the equipped items add up to (health,
-- damage reduction, move speed, stamina; ArmoryStats), with what each changed
-- from a bare survivor, then a short line per equipped perk and consumable.
-- The numbers count up or down to their new values when the loadout changes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArmoryStats = require(Shared:WaitForChild("ArmoryStats"))
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local ShopUi = require(Shared:WaitForChild("ShopUiConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Tint = require(script.Parent.Parent.Shop.Tint)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local Layout = require(script.Parent.Layout)

local C = Ui.Colors
local L = Ui.Layout
local M = Ui.Motion

export type Loadout = {
	frame: Frame,
	place: (rect: Layout.Rect) -> (),
	-- slot id -> item, as equipped; `animate` false sets the numbers at once.
	show: (equipped: { [string]: Config.Item }, animate: boolean) -> (),
}

type Stat = {
	key: string,
	value: TextLabel,
	change: TextLabel,
	count: NumberValue,
	tween: Tween?,
}

local Loadout = {}

local STATS = { "Health", "DamageReduction", "MoveSpeed", "Stamina" }
local EDGE = Widgets.EDGE

local function format(key: string, value: number): string
	if key == "DamageReduction" then
		return string.format("%d%%", math.round(value * 100))
	elseif key == "MoveSpeed" then
		return string.format("%g", math.round(value * 10) / 10)
	end
	return string.format("%d", math.round(value))
end

local function hex(color: Color3): string
	return string.format("#%02X%02X%02X", math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255))
end

local function escape(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

function Loadout.new(parent: Instance, tint: Tint.Tint): Loadout
	local pad = L.LoadoutPadding
	local panel = Widgets.panel(parent, UDim2.new(), UDim2.new(), ShopUi.Colors.PanelFill, ShopUi.PanelTransparency, tint)
	panel.Name = "Loadout"

	local title = Widgets.text(panel, Ui.Text.Loadout, L.LoadoutTitleTextSize, Ui.Accent)
	title.Position = UDim2.fromOffset(pad, pad - 4)
	title.Size = UDim2.new(1, -pad * 2, 0, L.LoadoutTitleTextSize + 6)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local y = pad - 4 + L.LoadoutTitleTextSize + 6

	local stats: { Stat } = {}
	local rowH = L.LoadoutStatHeight
	for i, key in STATS do
		local label = Widgets.text(panel, (Ui.Text.Stats :: any)[key], L.LoadoutStatTextSize, UiConfig.Colors.TextDim)
		label.Position = UDim2.fromOffset(pad, y)
		label.Size = UDim2.new(1, -pad * 2, 0, rowH)
		label.TextXAlignment = Enum.TextXAlignment.Left
		local value = Widgets.text(panel, "", L.LoadoutStatTextSize + 2, UiConfig.Colors.Text)
		value.Position = UDim2.fromOffset(pad, y)
		value.Size = UDim2.new(1, -pad * 2, 0, rowH)
		value.TextXAlignment = Enum.TextXAlignment.Right
		-- What the items changed, left of the value.
		local change = Widgets.text(panel, "", L.LoadoutLineTextSize, C.StatUp)
		change.Position = UDim2.fromOffset(pad, y)
		change.Size = UDim2.new(1, -pad * 2 - 52, 0, rowH)
		change.TextXAlignment = Enum.TextXAlignment.Right
		local stat: Stat = { key = key, value = value, change = change, count = Instance.new("NumberValue") }
		stat.count.Changed:Connect(function(number)
			value.Text = format(key, number)
		end)
		stats[i] = stat
		y += rowH
	end

	y += 6
	local divider = Rough.line(panel, 0, 3, ShopUi.Colors.BorderDim)
	divider.Position = UDim2.fromOffset(pad, y)
	divider.Size = UDim2.new(1, -pad * 2, 0, 4)
	divider.ZIndex = Widgets.Z.Content
	y += 8

	-- One entry per perk and consumable: its name, then its effect, dim.
	local scroller, setHeight = Widgets.scroller(panel, pad, y, pad - EDGE)
	local lineH = L.LoadoutLineTextSize + 4
	local entries: { Instance } = {}
	local base = ArmoryStats.base()
	local first = true

	local function show(equipped: { [string]: Config.Item }, animate: boolean)
		-- In slot order, so the lines don't jump around.
		local items: { Config.Item } = {}
		local lines: { { item: Config.Item, count: number } } = {}
		local byId: { [string]: { item: Config.Item, count: number } } = {}
		for _, slot in Config.Slots do
			local item = equipped[slot.Id]
			if not item then
				continue
			end
			table.insert(items, item)
			if item.Type == "Perk" or item.Type == "Consumable" then
				local line = byId[item.Id]
				if line then
					line.count += 1
				else
					line = { item = item, count = 1 }
					byId[item.Id] = line
					table.insert(lines, line)
				end
			end
		end

		local totals = ArmoryStats.totals(items) :: any
		for _, stat in stats do
			local target = totals[stat.key]
			local difference = target - (base :: any)[stat.key]
			if math.abs(difference) < 1e-6 then
				stat.change.Text = ""
			else
				local text = format(stat.key, math.abs(difference))
				stat.change.Text = (if difference > 0 then "+" else "-") .. text
				stat.change.TextColor3 = if difference > 0 then C.StatUp else C.StatDown
			end
			if stat.tween then
				stat.tween:Cancel()
				stat.tween = nil
			end
			if animate and not first then
				local info = TweenInfo.new(M.StatTime, M.StatStyle, Enum.EasingDirection.Out)
				local tween = TweenService:Create(stat.count, info, { Value = target })
				stat.tween = tween
				tween:Play()
			else
				stat.count.Value = target
				stat.value.Text = format(stat.key, target)
			end
		end
		first = false

		for _, entry in entries do
			entry:Destroy()
		end
		table.clear(entries)
		local dim = hex(UiConfig.Colors.TextDim)
		local width = UDim2.new(1, -EDGE - Widgets.SCROLLBAR, 0, lineH)
		local function addLine(text: string, index: number)
			local label = Widgets.text(scroller, text, L.LoadoutLineTextSize, UiConfig.Colors.Text)
			label.RichText = true
			label.Position = UDim2.fromOffset(EDGE, EDGE + (index - 1) * lineH)
			label.Size = width
			label.TextXAlignment = Enum.TextXAlignment.Left
			table.insert(entries, label)
		end
		local index = 0
		for _, line in lines do
			local name = escape(line.item.Name)
				.. (if line.count > 1 then string.format(Ui.Text.Count, line.count) else "")
			index += 1
			addLine(name, index)
			index += 1
			addLine(`<font color="{dim}">  {escape(line.item.Effect)}</font>`, index)
		end
		if #lines == 0 then
			index += 1
			addLine(`<font color="{dim}">{escape(Ui.Text.NothingEquipped)}</font>`, index)
		end
		scroller.CanvasPosition = Vector2.zero
		setHeight(EDGE * 2 + index * lineH)
	end

	return {
		frame = panel,
		place = function(r)
			panel.Position, panel.Size = Layout.udim(r)
		end,
		show = show,
	}
end

return Loadout
