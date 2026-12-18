--!strict
-- The survivor armory's data: the loadout slots, the items, their prices and
-- what a new player owns. Only data for now: the items don't do anything in a
-- round yet. How the menu looks is in ArmoryUiConfig; money is the shop's
-- (ShopConfig).
--   server/ArmoryService   owned items and the equipped loadout, checked there
--   client/Armory          the menu

export type SlotType = "Weapon" | "Armour" | "Perk" | "Consumable"

export type Item = {
	Id: string, -- unique; what's stored, saved and sent. Never rename one in use.
	Name: string,
	Type: SlotType,
	Description: string, -- one short line
	Price: number,
	OwnedByDefault: boolean,
	ComingSoon: boolean, -- listed, but can't be bought or equipped
	Icon: string, -- "rbxassetid://..." or "" for none
}

export type Slot = {
	Id: string, -- unique; the key in State.Loadout
	Type: SlotType, -- only items of this type go in it
}

-- What a player has. Sent to their client as it is.
export type State = {
	Owned: { string }, -- item ids
	Loadout: { [string]: string }, -- slot id -> item id; empty slots are left out
}

-- The server's answer to a request. Error is a key of ArmoryUiConfig.Messages.
export type Reply = { Ok: boolean, Error: string?, State: State }

local ArmoryConfig = {
	Commands = {
		Open = "/survivor", -- developers only, until there's an NPC or workbench
	},

	-- Unique: the same item can't be in two slots of this type at once.
	Types = {
		Weapon = { Unique = true },
		Armour = { Unique = true },
		Perk = { Unique = true },
		Consumable = { Unique = false }, -- three Bandages is fine
	} :: { [string]: { Unique: boolean } },

	-- The menu puts Weapon slots on the left, Armour and Perk on the right and
	-- Consumable along the bottom, in this order.
	Slots = {
		{ Id = "Weapon1", Type = "Weapon" },
		{ Id = "Weapon2", Type = "Weapon" },
		{ Id = "Weapon3", Type = "Weapon" },
		{ Id = "Weapon4", Type = "Weapon" },
		{ Id = "Armour", Type = "Armour" },
		{ Id = "Perk1", Type = "Perk" },
		{ Id = "Perk2", Type = "Perk" },
		{ Id = "Consumable1", Type = "Consumable" },
		{ Id = "Consumable2", Type = "Consumable" },
		{ Id = "Consumable3", Type = "Consumable" },
	} :: { Slot },

	-- The avatar in the middle of the menu, built on the server.
	Avatar = {
		RigType = Enum.HumanoidRigType.R15,
	},

	-- In the order they are listed.
	Items = {
		-- Weapons: not designed yet.
		{
			Id = "PlaceholderWeapon1",
			Name = "Weapon 1",
			Type = "Weapon",
			Description = "Coming soon.",
			Price = 0,
			OwnedByDefault = false,
			ComingSoon = true,
			Icon = "",
		},
		{
			Id = "PlaceholderWeapon2",
			Name = "Weapon 2",
			Type = "Weapon",
			Description = "Coming soon.",
			Price = 0,
			OwnedByDefault = false,
			ComingSoon = true,
			Icon = "",
		},
		{
			Id = "PlaceholderWeapon3",
			Name = "Weapon 3",
			Type = "Weapon",
			Description = "Coming soon.",
			Price = 0,
			OwnedByDefault = false,
			ComingSoon = true,
			Icon = "",
		},
		{
			Id = "PlaceholderWeapon4",
			Name = "Weapon 4",
			Type = "Weapon",
			Description = "Coming soon.",
			Price = 0,
			OwnedByDefault = false,
			ComingSoon = true,
			Icon = "",
		},

		-- Armour
		{
			Id = "LightVest",
			Name = "Light Vest",
			Type = "Armour",
			Description = "Takes the edge off a hit. You won't feel it on you.",
			Price = 900,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},
		{
			Id = "HeavyVest",
			Name = "Heavy Vest",
			Type = "Armour",
			Description = "Soaks up far more, but you move a little slower.",
			Price = 2400,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},

		-- Perks
		{
			Id = "GreasedHands",
			Name = "Greased Hands",
			Type = "Perk",
			Description = "Pull levers faster.",
			Price = 1200,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},
		{
			Id = "DeepLungs",
			Name = "Deep Lungs",
			Type = "Perk",
			Description = "More stamina before you run out.",
			Price = 1500,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},
		{
			Id = "SoftStep",
			Name = "Soft Step",
			Type = "Perk",
			Description = "Your footsteps are quieter.",
			Price = 1400,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},
		{
			Id = "FieldMedic",
			Name = "Field Medic",
			Type = "Perk",
			Description = "Healing works faster on you.",
			Price = 1600,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},
		{
			Id = "SecondWind",
			Name = "Second Wind",
			Type = "Perk",
			Description = "A short burst of speed when you're hit.",
			Price = 1800,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},
		{
			Id = "EchoSense",
			Name = "Echo Sense",
			Type = "Perk",
			Description = "See the Hunter's outline briefly when a lever finishes.",
			Price = 2200,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},

		-- Consumables
		{
			Id = "Bandage",
			Name = "Bandage",
			Type = "Consumable",
			Description = "A small heal, straight away.",
			Price = 150,
			OwnedByDefault = true,
			ComingSoon = false,
			Icon = "",
		},
		{
			Id = "Medkit",
			Name = "Medkit",
			Type = "Consumable",
			Description = "A bigger heal over a few seconds. You're slowed while using it.",
			Price = 450,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},
		{
			Id = "AdrenalineShot",
			Name = "Adrenaline Shot",
			Type = "Consumable",
			Description = "A short boost to speed and stamina.",
			Price = 600,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},
		{
			Id = "Decoy",
			Name = "Decoy",
			Type = "Consumable",
			Description = "Throw it to fake a lever ping and pull the Hunter away.",
			Price = 500,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},
	} :: { Item },
}

return ArmoryConfig
