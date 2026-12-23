--!strict
-- Bottom left: one column of teammate cards (blank portrait, name, character
-- name in role colour, health bar). Dead teammates are greyed with DECEASED.
-- Teammates = other non-Hunter players; during a round only those in it. Shown to
-- Protectors only.
-- /fakecards adds UiConfig.TeamCards.Fake for testing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local HudRoot = require(script.Parent.HudRoot)
local Rough = require(script.Parent.Rough)

local C = UiConfig.Colors

type Entry = { name: string, character: string, role: string, health: number } -- health 0..1, 0 = dead
type Card = {
	panel: Frame,
	portraitPanel: Rough.Panel,
	name: TextLabel,
	character: TextLabel,
	healthBack: Frame,
	healthFill: Frame,
}

local TeamCards = {}

local CARD = Vector2.new(260, 66)
local PORTRAIT = 50

local column: Frame
local cards: { Card } = {}

local function gather(): { Entry }
	local entries: { Entry } = {}
	local inRound = Players.LocalPlayer:GetAttribute("RoundRole") ~= nil
	for _, player in Players:GetPlayers() do
		if player ~= Players.LocalPlayer and (not inRound or player:GetAttribute("RoundRole") ~= nil) then
			local def = Registry.get(player:GetAttribute("Character"))
			if def.Role ~= "Hunter" then
				local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				local health = if humanoid and humanoid.MaxHealth > 0
					then math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
					else 0
				table.insert(entries, {
					name = player.DisplayName,
					character = def.DisplayName,
					role = def.Role,
					health = health,
				})
			end
		end
	end
	if ReplicatedStorage:GetAttribute("FakeCards") == true then
		for _, fake in UiConfig.TeamCards.Fake do
			table.insert(entries, {
				name = fake.Name,
				character = fake.Character,
				role = fake.Role,
				health = fake.Health,
			})
		end
	end
	return entries
end

local function makeCard(parent: Instance, index: number): Card
	local panel = Rough.panel(parent, CARD, { grunge = true })
	panel.LayoutOrder = index

	local portrait, portraitPanel = Rough.panel(panel, Vector2.new(PORTRAIT, PORTRAIT), {
		color = C.PanelLight,
		transparency = 0,
		outline = C.TextDim,
		grunge = true,
	})
	portrait.AnchorPoint = Vector2.new(0, 0.5)
	portrait.Position = UDim2.new(0, 8, 0.5, 0)
	portrait.ZIndex = Rough.Z.Content
	Rough.new("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Image = UiConfig.Icons.Portrait,
		ZIndex = Rough.Z.Content,
	}, portrait)

	local left = PORTRAIT + 18
	local name = Rough.text(panel, "", 19)
	name.Position = UDim2.fromOffset(left, 6)
	name.Size = UDim2.new(1, -left - 8, 0, 20)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd

	local character = Rough.text(panel, "", 14)
	character.Position = UDim2.fromOffset(left, 27)
	character.Size = UDim2.new(1, -left - 8, 0, 16)
	character.TextXAlignment = Enum.TextXAlignment.Left

	local healthBack = Rough.new("Frame", {
		Position = UDim2.fromOffset(left, 48),
		Size = UDim2.new(1, -left - 12, 0, 6),
		BackgroundColor3 = C.HealthBack,
		BorderSizePixel = 0,
		ZIndex = Rough.Z.Content,
	}, panel)
	local healthFill = Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Health,
		BorderSizePixel = 0,
	}, healthBack)

	return {
		panel = panel,
		portraitPanel = portraitPanel,
		name = name,
		character = character,
		healthBack = healthBack,
		healthFill = healthFill,
	}
end

local function show(card: Card, entry: Entry)
	local dead = entry.health <= 0
	card.panel.Visible = true
	card.name.Text = entry.name
	card.name.TextColor3 = if dead then C.TextDim else C.Text
	Rough.setPanelAlpha(card.portraitPanel, if dead then 0.6 else 0)
	if dead then
		card.character.Text = "DECEASED"
		card.character.TextColor3 = C.Deceased
	else
		card.character.Text = entry.character
		card.character.TextColor3 = (C.Roles :: any)[entry.role] or C.TextDim
	end
	card.healthBack.Visible = not dead
	card.healthFill.Size = UDim2.fromScale(entry.health, 1)
end

-- The cards on screen now, for whatever has to stay clear of them.
function TeamCards.visibleCards(): { GuiObject }
	local visible: { GuiObject } = {}
	if column.Visible then
		for _, card in cards do
			if card.panel.Visible then
				table.insert(visible, card.panel)
			end
		end
	end
	return visible
end

function TeamCards.init(canvas: Frame)
	local lift = if HudRoot.isTouchOnly() then UiConfig.TouchLift else 0
	column = Rough.holder(canvas, UDim2.fromOffset(CARD.X, 520), UDim2.new(0, 16, 1, -16 - lift), Vector2.new(0, 1))
	Rough.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 10),
	}, column)

	task.spawn(function()
		while true do
			local visible = LocalState.role() == "Protector"
			column.Visible = visible
			local entries = if visible then gather() else {}
			for i, entry in entries do
				local card = cards[i]
				if not card then
					card = makeCard(column, i)
					cards[i] = card
				end
				show(card, entry)
			end
			for i = #entries + 1, #cards do
				cards[i].panel.Visible = false
			end
			task.wait(UiConfig.TeamCards.RefreshInterval)
		end
	end)
end

return TeamCards
