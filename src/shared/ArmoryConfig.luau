--!strict
-- The survivor armory's data: the loadout slots, the items, their prices, their
-- stats, what they do in a round and what a new player owns. How the menu looks
-- is in ArmoryUiConfig; money is the shop's (ShopConfig).
--   shared/ArmoryStats     a loadout's totals (health, speed...)
--   server/Round/SurvivorKit, Items   what armour, perks and consumables do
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

-- What a perk does (server/Round/SurvivorKit).
export type PerkDef = {
	ZoneSize: number?, -- x the green zone of the timing checks
	Footsteps: number?, -- x how loud footsteps are (no footstep sounds yet)
	HealAmount: number?, -- x what heals give (a Medkit already heals to full)...
	HealSpeed: number?, -- ...and x how fast they're used
	HitSpeed: { Multiplier: number, Seconds: number, Cooldown: number }?, -- x speed after a hit
	EchoSeconds: number?, -- how long the Hunter is outlined after a lever
}

-- What a consumable does (server/Round/Items). It happens, and the item is used
-- up, once its key has been held for UseSeconds.
export type UseDef = {
	Kind: "Heal" | "Boost" | "Decoy",
	UseSeconds: number,
	HealShare: number?, -- Heal: share of the maximum health; 1 = to full
	-- Boost:
	Seconds: number?, -- how long it lasts
	Speed: number?, -- x speed during that
	Stamina: number?, -- given at once
	FireRateMultiplier: number?, -- x fire rate during that. For the guns later: nothing reads it yet
	-- Decoy: how it's thrown, studs/second, and the longest it may fly.
	ThrowSpeed: number?,
	ThrowUp: number?,
	MaxFlight: number?, -- seconds
	LieSeconds: number?, -- it stays on the ground this long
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
	Perk: PerkDef?,
	Use: UseDef?,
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

	-- While an item is being used. Sprinting is off as well.
	UsingWalkMultiplier = 0.6, -- x walk speed

	-- The avatar in the middle of the menu, built on the server. R6 like the
	-- Survivor's body in a round (server/Round/SurvivorBody).
	Avatar = {
		RigType = Enum.HumanoidRigType.R6,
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
			Description = "The green zone on lever checks is wider.",
			Effect = "green zone 30% wider",
			Price = 1200,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
			Perk = { ZoneSize = 1.3 },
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
			Perk = { Footsteps = 0.6 },
		},
		{
			Id = "FieldMedic",
			Name = "Field Medic",
			Type = "Perk",
			Description = "Bandages and medkits are quicker to use. Bandages also heal more.",
			Effect = "heals used 25% faster, bandages heal 25% more",
			Price = 1600,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
			Perk = { HealAmount = 1.25, HealSpeed = 1.25 },
		},
		{
			Id = "SecondWind",
			Name = "Second Wind",
			Type = "Perk",
			Description = "A short burst of speed when you're hit.",
			Effect = "25% faster for 2 s when hit, every 15 s",
			Price = 1800,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
			Perk = { HitSpeed = { Multiplier = 1.25, Seconds = 2, Cooldown = 15 } },
		},
		{
			Id = "EchoSense",
			Name = "Echo Sense",
			Type = "Perk",
			Description = "See the Hunter's outline briefly when a lever finishes.",
			Effect = "see the Hunter for 4 s after a lever",
			Price = 2200,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
			Perk = { EchoSeconds = 4 },
		},

		-- Consumables
		{
			Id = "Bandage",
			Name = "Bandage",
			Type = "Consumable",
			Description = "Hold for 3 seconds to heal a quarter of your health.",
			Effect = "3 s, heals 25%",
			Price = 150,
			OwnedByDefault = true,
			ComingSoon = false,
			Icon = "",
			Use = { Kind = "Heal", UseSeconds = 3, HealShare = 0.25 },
		},
		{
			Id = "Medkit",
			Name = "Medkit",
			Type = "Consumable",
			Description = "Hold for 10 seconds to heal to full. Getting hit stops it.",
			Effect = "10 s, heals to full",
			Price = 450,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
			Use = { Kind = "Heal", UseSeconds = 10, HealShare = 1 },
		},
		{
			Id = "AdrenalineShot",
			Name = "Adrenaline Shot",
			Type = "Consumable",
			Description = "Hold for 1.5 seconds. A short boost to speed and stamina.",
			Effect = "1.5 s, 20% faster for 5 s, +30 stamina",
			Price = 600,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
			Use = { Kind = "Boost", UseSeconds = 1.5, Seconds = 5, Speed = 1.2, Stamina = 30, FireRateMultiplier = 1.25 },
		},
		{
			Id = "Decoy",
			Name = "Decoy",
			Type = "Consumable",
			Description = "Throw it to fake a lever ping and pull the Hunter away.",
			Effect = "0.5 s, fakes a lever ping",
			Price = 500,
			OwnedByDefault = false,
			ComingSoon = false,
			Icon = "",
			Use = { Kind = "Decoy", UseSeconds = 0.5, ThrowSpeed = 60, ThrowUp = 30, MaxFlight = 5, LieSeconds = 4 },
		},
	} :: { Item },
}

return ArmoryConfig
