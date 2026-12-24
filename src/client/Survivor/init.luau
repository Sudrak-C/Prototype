--!strict
-- The Survivor's own part of the HUD, instead of Roblox's backpack. Only shown as
-- the Survivor, and hidden with the rest of the HUD while a menu is open. The
-- numbers and keys are in SurvivorUiConfig, the items on the server (Round/Items).
--   Slots       weapon slots left of the health bar, items right of it
--   Perks       the rings bottom left
--   UseBar      over the health bar while an item is being used
--   ItemInput   keys and fingers
--   HoldArm     the arm that holds an item, on every Survivor
--   HealVfx     what everyone sees when a heal is done

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hud = require(script.Parent.Hud)
local LocalState = require(script.Parent.LocalState)
local HealVfx = require(script.HealVfx)
local HoldArm = require(script.HoldArm)
local ItemInput = require(script.ItemInput)
local Perks = require(script.Perks)
local Slots = require(script.Slots)
local UseBar = require(script.UseBar)

local Survivor = {}

function Survivor.init()
	local canvas = Hud.canvas()
	Slots.init(canvas)
	Perks.init(canvas)
	UseBar.init(canvas)
	HealVfx.init()
	HoldArm.init()

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ItemRequest") :: RemoteEvent
	ItemInput.init(remote)
	remote.OnClientEvent:Connect(function(kind: string, what: any)
		if kind == "Refused" then
			ItemInput.refused()
			Slots.refuse(what)
		elseif kind == "Perk" then
			Perks.fire(what)
		end
	end)

	local function onCharacter()
		local mine = LocalState.role() == "Survivor"
		Slots.setVisible(mine)
		Perks.setVisible(mine)
	end
	Players.LocalPlayer:GetAttributeChangedSignal("Character"):Connect(onCharacter)
	onCharacter()

	RunService.RenderStepped:Connect(function()
		ItemInput.update()
		Slots.update()
		UseBar.update()
	end)
end

return Survivor
