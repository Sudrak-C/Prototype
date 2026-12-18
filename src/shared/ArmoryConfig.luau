--!strict
-- The survivor armory's data: the loadout slots, the items, their prices, their
-- stats and what a new player owns. Only data for now: the items don't do
-- anything in a round yet. How the menu looks is in ArmoryUiConfig; money is
-- the shop's (ShopConfig).
--   shared/ArmoryStats     a loadout's totals (health, speed...)
--   server/ArmoryService   owned items and the equipped loadout, checked there
--   client/Armory          the menu

export type SlotType = "Weapon" | "Armour" | "Perk" | "Consumable"

-- What an item changes while it's equipped. Leave out what it doesn't change.
export type ItemStats = {
	Health: number?, -- added to max health
	DamageReduction: number?, -- 0.1 = 10% less damage taken; adds up
	MoveSpeed: number?, -- added to walk speed (negative slows)
	Stamina: number?, -- added to max stamina
}

export type Item = {
	Id: string, -- unique; what's stored, saved and sent. Never rename one in use.
	Name: string,
	Type: SlotType,
	Description: string, -- one or two short lines, on the note over its tile
	Effect: string, -- a few words on what it does ("levers 20% faster"); not shown yet
	Price: number,
	OwnedByDefault: boolean,
	ComingSoon: boolean, -- listed, but can't be bought or equipped
	-- "rbxassetid://..." for a picture, or "" for a dim box with the item's
	-- first letter until there is one.
	Icon: string,
	Stats: ItemStats?,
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

	-- The menu shows them in this order: Armour and Perk in its top row,
	-- Consumable (ITEMS) along the bottom left, Weapon down the right.
	Slots = {
		{ Id = "Weapon1", Type = "Weapon" },
		{ Id = "Weapon2", Type = "Weapon" },
		{ Id = "Weapon3", Type = "Weapon" },
		{ Id = "Weapon4", Type = "Weapon" },
		{ Id = "Armour", Type = "Armour" },
		{ Id = "Perk1", Type = "Perk" },
		{ Id = "Perk2", Type = "Perk" },
		{ Id = "Perk3", Type = "Perk" },
		{ Id = "Consumable1", Type = "Consumable" },
		{ Id = "Consumable2", Type = "Consumable" },
		{ Id = "Consumable3", Type = "Consumable" },
	} :: { Slot },

	-- A survivor's stats before any item; health, speed and stamina come from the
	-- default character and MatchConfig.Sprint (see ArmoryStats).
	BaseDamageReduction = 0,
	MaxDamageReduction = 0.6, -- however much armour adds up to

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
			Effect = "coming soon",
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
			Effect = "coming soon",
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
			Effect = "coming soon",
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
			Effect = "coming soon",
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
			Effect = "+15 health, 10% less damage",
			Price = 900,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
			Stats = { Health = 15, DamageReduction = 0.1 },
		},
		{
			Id = "HeavyVest",
			Name = "Heavy Vest",
			Type = "Armour",
			Description = "Soaks up far more, but you move a little slower.",
			Effect = "+35 health, 25% less damage, slower",
			Price = 2400,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
			Stats = { Health = 35, DamageReduction = 0.25, MoveSpeed = -1.5 },
		},

		-- Perks
		{
			Id = "GreasedHands",
			Name = "Greased Hands",
			Type = "Perk",
			Description = "Pull levers faster.",
			Effect = "levers 20% faster",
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
			Effect = "+25 stamina",
			Price = 1500,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
			Stats = { Stamina = 25 },
		},
		{
			Id = "SoftStep",
			Name = "Soft Step",
			Type = "Perk",
			Description = "Your footsteps are quieter.",
			Effect = "steps 40% quieter",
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
			Effect = "heals 25% faster",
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
			Effect = "+4 speed for 2 s when hit",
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
			Effect = "see the Hunter after a lever",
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
			Effect = "heals 20 at once",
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
			Effect = "heals 50 over 4 s",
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
			Effect = "+3 speed, +30 stamina for 5 s",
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
			Effect = "fakes a lever ping",
			Price = 500,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
		},
	} :: { Item },
}

return ArmoryConfig
