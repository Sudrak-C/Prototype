--!strict
-- The shop's data: entities, prices, starting state and limits.
-- How it looks and sounds is in ShopUiConfig.
--   shared/ShopStats      the stats to show
--   server/ShopService   money, owned entities and roll lists
--   server/ShopModels    copies of the rigs for the preview
--   client/Shop          the window

export type Tab = "Protectors" | "Hunters"

export type Ability = {
	Name: string,
	Description: string, -- one line
	Icon: string, -- "rbxassetid://..." or "" for a blank square
}

export type Stats = { Health: number, WalkSpeed: number, SprintSpeed: number, Stamina: number }

export type Entity = {
	Name: string, -- also its id, so it must be unique
	Tab: Tab,
	Price: number,
	OwnedByDefault: boolean,
	Quote: string,
	Icon: string, -- "rbxassetid://..." or "" for a blank square
	-- Demo values, only for entities without a character in shared/Characters. The
	-- others show that character's real stats (see ShopStats).
	Stats: Stats?,
	Abilities: { Ability },
	RigPath: string, -- the model on the server; missing = "NO MODEL"
	IdleAnimation: string, -- "rbxassetid://..." or "" for a static pose
	Yaw: number, -- degrees, for a rig that doesn't face the camera
	-- x its size in the shop's scene only, once it's fitted to the screen
	-- (ShopUiConfig.Stage), as far as there's room. Default 1.
	DisplayScale: number?,
}

-- What a player has. Sent to their client as it is.
export type State = {
	Money: number,
	Owned: { string },
	RollList: { Protectors: { string }, Hunters: { string } },
}

-- The server's answer to a request. Error is a key of ShopUiConfig.Messages.
export type Reply = { Ok: boolean, Error: string?, State: State }

local ShopConfig = {
	StartMoney = 18000,
	MaxMoney = 999999999,

	-- Most entities a player can have in their roll list.
	RollListLimits = { Protectors = 4, Hunters = 3 },
	-- The entities owned by default start in the roll list.
	DefaultsInRollList = true,

	Commands = {
		Shop = "/shop", -- for everyone
		Money = "/money", -- developers: /money <amount>; negative takes money away
	},

	-- In the order they are listed.
	Entities = {
		-- Protectors
		{
			Name = "Rake",
			Tab = "Protectors",
			Price = 1000,
			OwnedByDefault = true,
			Quote = "It was never the wind.",
			Icon = "",
			Abilities = {
				{ Name = "Pounce", Description = "Leap forward and strike whatever you land on.", Short = "Leap and strike", Icon = "" },
				{ Name = "Frenzy", Description = "Move faster and hit harder for a short time.", Short = "Faster, harder hits", Icon = "" },
			},
			RigPath = "ServerStorage.Rigs.Rake",
			IdleAnimation = "rbxassetid://127503564462333", -- the one he has in the game (AnimationConfig)
			Yaw = 0,
		},
		{
			Name = "El Silbon",
			Tab = "Protectors",
			Price = 2500,
			OwnedByDefault = false,
			Quote = "When the whistle sounds far away, run.",
			Icon = "",
			Stats = { Health = 130, WalkSpeed = 16, SprintSpeed = 24, Stamina = 100 },
			Abilities = {
				{ Name = "Whistle", Description = "Reveals the Hunter for a moment.", Short = "Reveals the Hunter", Icon = "" },
				{ Name = "Bag of Bones", Description = "Swing the sack and knock back whoever it hits.", Short = "Knockback swing", Icon = "" },
			},
			RigPath = "ServerStorage.Rigs.El Silbon",
			IdleAnimation = "",
			Yaw = 0,
		},
		{
			Name = "Mothman",
			Tab = "Protectors",
			Price = 1500,
			OwnedByDefault = true,
			Quote = "The lights went out before the bridge did.",
			Icon = "",
			Stats = { Health = 100, WalkSpeed = 17, SprintSpeed = 26, Stamina = 120 },
			Abilities = {
				{ Name = "Glide", Description = "Take off and glide over short gaps.", Short = "Glide over gaps", Icon = "" },
				{ Name = "Omen", Description = "Warns the team when the Hunter is near.", Short = "Warns of the Hunter", Icon = "" },
			},
			RigPath = "ServerStorage.Rigs.Mothman",
			IdleAnimation = "",
			Yaw = 0,
		},
		{
			Name = "Siren Head",
			Tab = "Protectors",
			Price = 4000,
			OwnedByDefault = false,
			Quote = "This is not a test.",
			Icon = "",
			Stats = { Health = 180, WalkSpeed = 14, SprintSpeed = 21, Stamina = 80 },
			Abilities = {
				{ Name = "Siren", Description = "A blast of noise that stuns everyone in front.", Short = "Stunning blast", Icon = "" },
				{ Name = "Broadcast", Description = "Copies a voice to lure the Hunter away.", Short = "Lures the Hunter", Icon = "" },
			},
			RigPath = "ServerStorage.Rigs.Siren Head",
			IdleAnimation = "",
			Yaw = 0,
		},
		{
			Name = "Placeholder",
			Tab = "Protectors",
			Price = 25000,
			OwnedByDefault = false,
			Quote = "Coming soon.",
			Icon = "",
			Stats = { Health = 100, WalkSpeed = 16, SprintSpeed = 24, Stamina = 100 },
			Abilities = {
				{ Name = "Ability 1", Description = "Not designed yet.", Icon = "" },
				{ Name = "Ability 2", Description = "Not designed yet.", Icon = "" },
			},
			RigPath = "",
			IdleAnimation = "",
			Yaw = 0,
		},
		-- Hunters
		{
			Name = "Wendigo",
			Tab = "Hunters",
			Price = 3000,
			OwnedByDefault = true,
			Quote = "It is always hungry.",
			Icon = "",
			Abilities = {
				{ Name = "Headbutt", Description = "Grab someone, headbutt them and let go.", Short = "Grab and headbutt", Icon = "" },
				{ Name = "Frenzy", Description = "Move and attack faster, and hit harder.", Short = "Faster, harder", Icon = "" },
			},
			RigPath = "ServerStorage.Rigs.Wendigo",
			IdleAnimation = "rbxassetid://127129587981850",
			Yaw = 0,
			DisplayScale = 1.15,
		},
		{
			Name = "Grim Reaper",
			Tab = "Hunters",
			Price = 6000,
			OwnedByDefault = false,
			Quote = "Everyone is on the list.",
			Icon = "",
			Stats = { Health = 350, WalkSpeed = 16, SprintSpeed = 25, Stamina = 110 },
			Abilities = {
				{ Name = "Harvest", Description = "A wide sweep of the scythe.", Short = "Wide scythe sweep", Icon = "" },
				{ Name = "Last Breath", Description = "Marks the weakest Savior.", Short = "Marks the weakest", Icon = "" },
			},
			RigPath = "ServerStorage.Rigs.Grim Reaper",
			IdleAnimation = "",
			Yaw = 0,
		},
		{
			Name = "The Glitch",
			Tab = "Hunters",
			Price = 12500,
			OwnedByDefault = false,
			Quote = "Do not look at the screen.",
			Icon = "",
			Stats = { Health = 300, WalkSpeed = 18, SprintSpeed = 27, Stamina = 90 },
			Abilities = {
				{ Name = "Desync", Description = "Jump a few steps back to where you were.", Short = "Jump back in time", Icon = "" },
				{ Name = "Corrupt", Description = "Scrambles a Savior's screen.", Short = "Scrambles a screen", Icon = "" },
			},
			RigPath = "ServerStorage.Rigs.The Glitch",
			IdleAnimation = "",
			Yaw = 0,
		},
	} :: { Entity },
}

return ShopConfig
