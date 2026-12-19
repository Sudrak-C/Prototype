--!strict
-- Every number, text and colour of the round. What the items and perks do is in
-- ArmoryConfig; the match timer's length is MatchConfig.Timer.StartSeconds.
-- Setting up the map, and testing alone: ROUND_SETUP.md.
--   server/Round    runs it
--   client/Round    shows it
--
-- Replicated state, for anything that wants to follow the round:
--   ReplicatedStorage attributes
--     RoundPhase      "Lobby" | "Roll" | "Prep" | "Match" | "Overtime" | "End"
--     RoundEndsAt     server time the phase ends, if it has a fixed end (not Match:
--                     that's the match timer)
--     RoundWaiting    in the Lobby: "Players", "Map" or "Held" while nothing counts down
--     LeversDone, LeversTotal
--     ExitPosition, ExtractionPosition   once they're open
--   Player attributes
--     RoundRole       "Survivor" | "Protector" | "Hunter"; nil = not in this round
--     RespawnAt       server time a dead Savior comes back
--     PullingLever    the name of the lever being pulled

export type Phase = "Lobby" | "Roll" | "Prep" | "Match" | "Overtime" | "End"
export type Role = "Survivor" | "Protector" | "Hunter" -- "Protector" is a Savior
export type Outcome = "Escaped" | "SurvivorDied" | "HunterDied" | "OutOfTime" | "SurvivorLeft" | "HunterLeft" | "Stopped"

-- One timing check, as sent to the client. Times are server time, the rest are
-- shares of the bar (0 = left, 1 = right).
export type Check = {
	Id: number,
	StartsAt: number, -- when the needle leaves the left end
	Seconds: number, -- for one pass
	ZoneFrom: number,
	ZoneTo: number,
	PerfectFrom: number,
	PerfectTo: number,
}
export type Verdict = "Perfect" | "Good" | "Miss"

-- One line of the results screen.
export type ResultRow = {
	UserId: number,
	Name: string,
	Role: Role,
	Entity: string, -- "" = their own avatar
	Levers: number,
	Damage: number,
	Deaths: number,
	Alive: number, -- seconds
	Earned: number,
	Won: boolean,
}
export type ResultsData = { Outcome: Outcome, EndsAt: number, Rows: { ResultRow } }

local RoundConfig = {
	Commands = {
		Round = "/round", -- /round start | /round end
		Role = "/role", -- /role survivor | savior | hunter
		MapTest = "/maptest",
		SkillCheck = "/skillcheck",
		Levers = "/levers",
	},

	-- Players needed to start on its own.
	MinPlayers = 3,
	StudioMinPlayers = 1,

	-- Seconds. The roll takes as long as its screen (RollConfig.Timing).
	LobbySeconds = 30, -- once there are enough players
	PrepSeconds = 20, -- the Hunter is held at its spawn
	OvertimeSeconds = 90, -- to reach the extraction point after 0:00
	EndSeconds = 10, -- the results screen
	RoundTick = 0.1, -- how often the round checks its win conditions

	-- The entity someone plays if none of the ones in their roll list has a
	-- character yet (shared/Characters).
	FallbackEntities = { Protectors = "Rake", Hunters = "Wendigo" },

	-- Off: Saviors and the Survivor can't hurt each other during a round.
	FriendlyFire = false,

	-- A dead Savior's wait: the first death, the second...; the last one repeats.
	RespawnSeconds = { 20, 30, 40, 50, 60 },

	Rewards = {
		PerRound = 150, -- for everyone who played
		WinBonus = 250,
	},

	-- Which side each way to end a round is a win for; none = nobody's.
	Winners = {
		Escaped = "Saviors",
		HunterDied = "Saviors",
		HunterLeft = "Saviors",
		SurvivorDied = "Hunter",
		SurvivorLeft = "Hunter",
		OutOfTime = "Hunter",
	} :: { [string]: "Saviors" | "Hunter" },

	-- What the round looks for in Workspace.
	Map = {
		Name = "Map",
		SurvivorSpawn = "SurvivorSpawn",
		SaviorSpawns = "SaviorSpawns",
		HunterSpawn = "HunterSpawn",
		LeverSpots = "LeverSpots",
		ExitGates = "ExitGates",
		Zone = "Zone", -- the Part in each gate that counts as escaping
		Door = "Door", -- optional, in a gate: gone while it's open
		Extraction = "Extraction",
		Lobby = "Lobby",
		LobbySpawn = "LobbySpawn",
		LeverModel = "Lever", -- a Model in ReplicatedStorage; missing = a simple one
		LeverHandle = "Handle", -- optional, in the lever: turns as it's pulled
		ZoneHeight = 10, -- studs above a zone or the extraction point that still count
	},

	Levers = {
		Count = 5, -- of the LeverSpots, at random
		PullSeconds = 6, -- of holding, without checks
		Range = 9, -- studs from the lever
		RangeTolerance = 3, -- more, on the server, for lag
		HandleTurn = 110, -- degrees from untouched to done

		-- The timing checks: how many per lever, and where in its progress.
		ChecksMin = 2,
		ChecksMax = 3,
		ChecksFrom = 0.12,
		ChecksTo = 0.9,
		ChecksApart = 0.18, -- at least this much progress between two

		CheckLead = 0.5, -- seconds the bar shows before the needle moves
		NeedleSeconds = 1.5, -- for one pass over the bar
		ZoneSize = 0.15, -- share of the bar
		PerfectSize = 0.045, -- in the middle of the zone
		ZoneCenterMin = 0.4,
		ZoneCenterMax = 0.85,
		ZoneMax = 0.4, -- however much everything below widens it
		SaviorRange = 15, -- a living Savior this close...
		SaviorZone = 1.35, -- ...makes the zone this much wider
		LatencyTolerance = 0.35, -- a press may reach the server this much late
		ZoneGrace = 0.012, -- share of the bar forgiven on both sides

		PerfectBonus = 0.08, -- of the whole lever
		MissPenalty = 0.25,
	},

	-- What the Hunter sees on their screen.
	Pings = {
		Loud = { Seconds = 4, Radius = 0 }, -- a miss, a decoy: the exact place
		Small = { Seconds = 5, Radius = 28 }, -- a finished lever: somewhere in this circle
	} :: { [string]: { Seconds: number, Radius: number } },

	-- /maptest. Studs; positions are from the middle of the arena's floor.
	MapTest = {
		Origin = Vector3.new(0, 300, 0), -- the top of the floor
		ArenaSize = Vector3.new(200, 24, 150), -- inside the walls
		LobbyOffset = Vector3.new(170, 0, 0), -- the lobby's middle
		LobbySize = Vector3.new(50, 16, 50),
		WallThickness = 4,
		FloorColor = Color3.fromRGB(116, 116, 116),
		WallColor = Color3.fromRGB(88, 88, 88),
		DetailColor = Color3.fromRGB(62, 62, 62),
		BlackColor = Color3.fromRGB(8, 8, 8),
		Material = Enum.Material.Concrete,
		SpawnSize = Vector3.new(6, 0.4, 6),
		HunterSpawn = Vector3.new(-88, 0, 0),
		SurvivorSpawn = Vector3.new(85, 0, 0),
		SaviorSpawns = {
			Vector3.new(70, 0, -18),
			Vector3.new(70, 0, 18),
			Vector3.new(55, 0, -9),
			Vector3.new(55, 0, 9),
			Vector3.new(40, 0, 0),
		},
		LeverSpots = 8, -- side by side along the north wall
		LeverSpacing = 22,
		LeverFromWall = 3,
		GateSize = Vector3.new(14, 14, 3),
		ZoneDepth = 8, -- how far the Zone reaches out of the doorway
		Gates = { -- Turn: 0 faces north (-Z), 90 west, 180 south
			{ Position = Vector3.new(98, 0, 45), Turn = 90 },
			{ Position = Vector3.new(0, 0, 73), Turn = 0 },
			{ Position = Vector3.new(-98, 0, 35), Turn = -90 },
		},
		ExtractionSize = Vector3.new(14, 0.4, 14),
		Extraction = Vector3.new(-86, 0, 62),
	},

	-- How it looks. Pixels are on a screen of UiConfig.Scale.ReferenceSize.
	Ui = {
		-- The borders (panels C and E), the brush stroke and the smoke are the
		-- shop's (ShopUiConfig.Textures and PanelSmoke).
		Textures = {
			Note = "rbxassetid://96951636226233", -- a torn note
			Ring = "rbxassetid://119023801379966", -- the markers
		},

		Colors = {
			Text = Color3.fromRGB(232, 230, 224),
			Dim = Color3.fromRGB(146, 143, 138),
			Ink = Color3.fromRGB(16, 15, 14), -- on the brush and the note
			InkDim = Color3.fromRGB(70, 67, 63),
			Box = Color3.fromRGB(10, 10, 10),
			Border = Color3.fromRGB(226, 222, 212),
			Track = Color3.fromRGB(34, 34, 34),
			Progress = Color3.fromRGB(196, 192, 184),
			Zone = Color3.fromRGB(104, 122, 92), -- a flat grey green
			Perfect = Color3.fromRGB(168, 190, 148),
			Needle = Color3.fromRGB(255, 255, 255),
			Ping = Color3.fromRGB(205, 24, 30), -- the Hunter's marks
			Marker = Color3.fromRGB(236, 234, 228), -- the exit
			Echo = Color3.fromRGB(205, 24, 30), -- the Hunter's outline (Echo Sense)
			Row = Color3.fromRGB(20, 20, 20), -- results: every other line...
			OwnRow = Color3.fromRGB(52, 51, 49), -- ...and your own
			-- Only for the small role words.
			Roles = {
				Survivor = Color3.fromRGB(232, 226, 208),
				Protector = Color3.fromRGB(96, 138, 180),
				Hunter = Color3.fromRGB(205, 24, 30),
			},
		},

		-- The lever box, above the health bar.
		Lever = {
			Width = 400,
			Height = 64,
			Bottom = 104, -- from the bottom of the screen
			TitleTextSize = 22,
			BarHeight = 12,
			Padding = 16,
			-- The torn note with the timing check, above that box.
			NoteWidth = 460,
			NoteHeight = 124,
			NoteGap = 10,
			CheckHeight = 26,
			NeedleWidth = 4,
			NeedleOver = 8, -- the needle sticks out this much above and below
			HintTextSize = 19,
			VerdictSeconds = 0.7,
			PromptWidth = 190,
			PromptHeight = 40,
		},

		-- LEVERS x/5, next to the timer.
		Count = { X = 132, Y = 16, TextSize = 24, BoxSize = 13, BoxGap = 5 },

		-- Messages in the upper middle.
		Notice = { Y = 0.2, Width = 620, Height = 64, TextSize = 30, Seconds = 3.5, FadeTime = 0.25 },
		-- The big countdowns: the held Hunter, a dead Savior.
		Countdown = { Y = 0.36, Width = 420, Height = 150, NumberTextSize = 76, TextSize = 22 },

		Marker = {
			Size = 46,
			PingSize = 58,
			Edge = 0.07, -- share of the screen a mark keeps from its edges
			TextSize = 18,
			PointerSize = 10, -- the diamond that points off the screen
			FadeShare = 0.5, -- of a ping's time it spends fading
		},

		Results = {
			Width = 1060,
			HeadingWidth = 760,
			HeadingHeight = 96,
			HeadingTextSize = 56,
			SubTextSize = 24,
			RowHeight = 38,
			RowTextSize = 21,
			HeaderTextSize = 16,
			Dim = 0.2, -- transparency of the black behind it
			-- Name, share of the width, alignment. In this order.
			Columns = {
				{ Key = "Name", Title = "PLAYER", Width = 0.24, Left = true },
				{ Key = "Role", Title = "ROLE", Width = 0.13, Left = true },
				{ Key = "Entity", Title = "ENTITY", Width = 0.15, Left = true },
				{ Key = "Levers", Title = "LEVERS", Width = 0.09, Left = false },
				{ Key = "Damage", Title = "DAMAGE", Width = 0.1, Left = false },
				{ Key = "Deaths", Title = "DEATHS", Width = 0.09, Left = false },
				{ Key = "Alive", Title = "ALIVE", Width = 0.09, Left = false },
				{ Key = "Earned", Title = "EARNED", Width = 0.11, Left = false },
			},
		},
	},

	Text = {
		Roles = { Survivor = "SURVIVOR", Protector = "SAVIOR", Hunter = "HUNTER" } :: { [string]: string },
		OwnAvatar = "-",
		-- Under the timer.
		Captions = {
			Lobby = "next round",
			WaitingPlayers = "waiting for players",
			WaitingHeld = "waiting for the host",
			Roll = "choosing roles",
			Prep = "PREP",
			Match = "until extraction",
			Overtime = "OVERTIME",
			End = "back to the lobby",
		},
		Levers = "LEVERS %d/%d",
		Lever = "LEVER %d/%d",
		TestLever = "TIMING TEST",
		Prompt = "HOLD E",
		CheckHint = "PRESS SPACE IN THE GREEN",
		Verdicts = { Perfect = "PERFECT", Good = "GOOD", Miss = "MISSED" } :: { [string]: string },
		Held = "THE HUNT STARTS IN",
		Respawn = "YOU COME BACK IN",
		Waiting = "A round is running. You're in the next one.",
		Exit = "EXIT",
		Extraction = "EXTRACTION",
		Distance = "%d studs",
		Outcomes = {
			Escaped = "SURVIVOR ESCAPED",
			SurvivorDied = "SURVIVOR DIED",
			HunterDied = "HUNTER BANISHED",
			OutOfTime = "OUT OF TIME",
			SurvivorLeft = "SURVIVOR LEFT",
			HunterLeft = "HUNTER LEFT",
			Stopped = "ROUND STOPPED",
		} :: { [string]: string },
		SaviorsWin = "THE SURVIVOR AND THE SAVIORS WIN",
		HunterWins = "THE HUNTER WINS",
		NobodyWins = "NOBODY WINS",
		-- Messages the server sends by name.
		Notices = {
			PrepSurvivor = "You are the SURVIVOR. Pull %d levers and get out.",
			PrepProtector = "You are a SAVIOR. Keep the Survivor alive.",
			PrepHunter = "You are the HUNTER. Kill the Survivor.",
			Match = "The Hunter is loose.",
			LeverDone = "Lever %d of %d is done.",
			ExitOpen = "All levers are done. An exit is open.",
			Overtime = "Time is up. The extraction point is open.",
			NotHurt = "You aren't hurt.",
			AlreadyHealing = "You're already healing.",
		} :: { [string]: string },
	},
}

return RoundConfig
