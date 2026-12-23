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
--     RoundEndsAt     server time the phase ends, if it has a fixed end (not Match and
--                     Overtime: that's the match timer)
--     RoundWaiting    in the Lobby: "Players", "Map" or "Held" while nothing counts down
--     LeversDone, LeversTotal
--   Player attributes
--     RoundRole       "Survivor" | "Protector" | "Hunter"; nil = not in this round
--     RespawnAt       server time a dead Savior comes back
--     PullingLever    the name of the lever being pulled
--     BoardingHeli    true while the Survivor is getting on the heli
--     InHeli          true once they're in it
-- Which gate is open isn't here: nobody is told (RoundService.revealGateTo).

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

-- One player on the results screen (which shows only some of it).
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
-- Line is one of Text.Results.Lines, Detail what goes into it.
export type ResultsData = { Outcome: Outcome, Line: string, Detail: string?, EndsAt: number, Rows: { ResultRow } }

export type Ping = { Seconds: number, Radius: number, Size: number, Transparency: number }

local RoundConfig = {
	Commands = {
		Round = "/round", -- /round start | /round end
		Role = "/role", -- /role survivor | savior | hunter
		MapTest = "/maptest",
		SkillCheck = "/skillcheck",
		Levers = "/levers",
		Heli = "/heli",
		Items = "/items", -- refills your consumables
		Hurt = "/hurt", -- /hurt <amount>
	},

	-- Players needed to start on its own.
	MinPlayers = 3,
	StudioMinPlayers = 1,

	-- Seconds. The roll takes as long as its screen (RollConfig.Timing).
	LobbySeconds = 30, -- once there are enough players
	PrepSeconds = 20, -- the Hunter is held at its spawn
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
		Extraction = "Extraction", -- where the heli can land
		Lobby = "Lobby",
		LobbySpawn = "LobbySpawn",
		LeverModel = "Lever", -- a Model in ReplicatedStorage; missing = a simple one
		LeverHandle = "Handle", -- optional, in the lever: turns as it's pulled
		HeliModel = "Helicopter", -- a Model in ReplicatedStorage; missing = a simple one
		HeliRotor = "Rotor", -- optional, in the heli: spins around its own pivot
		HeliSeat = "Seat", -- optional, in the heli: a Part where the Survivor's waist goes
		HeliTag = "Heli", -- CollectionService tag the round gives its heli: the Survivor
		-- and the Saviors get a marker that follows it
		ZoneHeight = 10, -- studs above a zone that still count
	},

	Levers = {
		Count = 5, -- of the LeverSpots, at random
		PullSeconds = 12, -- of holding, without any bonus; it also goes on during checks
		Range = 9, -- studs from the lever
		RangeTolerance = 3, -- more, on the server, for lag
		HandleTurn = 110, -- degrees from untouched to done

		-- The timing checks: how many per lever, and where in its progress.
		ChecksMin = 2,
		ChecksMax = 3,
		ChecksFrom = 0.12,
		ChecksTo = 0.8,
		ChecksApart = 0.26, -- at least this much progress between two
		CheckGap = 0.8, -- and at least this many seconds from a result to the next check

		CheckLead = 0.5, -- seconds the bar shows before the needle moves
		NeedleSeconds = 1.5, -- for one pass over the bar
		ZoneSize = 0.15, -- share of the bar
		PerfectSize = 0.045, -- in the middle of the zone
		ZoneCenterMin = 0.48, -- clear of the lever's name on the left...
		ZoneCenterMax = 0.72, -- ...and the % on the right
		ZoneMax = 0.4, -- however much everything below widens it
		SaviorRange = 15, -- a living Savior this close...
		SaviorZone = 1.35, -- ...makes the zone this much wider
		LatencyTolerance = 0.35, -- a press may reach the server this much late
		ZoneGrace = 0.012, -- share of the bar forgiven on both sides

		GoodBonus = 0.06, -- of the whole lever
		PerfectBonus = 0.12,
		MissPenalty = 0.25,
	},

	-- The way out once the time has run out.
	Heli = {
		WaitSeconds = 90, -- from 0:00 until it leaves without the Survivor
		BoardSeconds = 3, -- of holding; letting go or a hit starts over
		Range = 7, -- studs from the side of its PrimaryPart
		RangeTolerance = 3, -- more, on the server, for lag
		LiftOffDelay = 3, -- seconds from boarding to lifting off; at most 5

		-- The flight, in studs, seconds and degrees.
		ClimbSpeed = 17,
		FlySpeed = 48,
		FlyDelay = 1.8, -- straight up until then
		RampSeconds = 1.2, -- how slowly it gets up to speed
		Tilt = 14, -- nose down
		RotorTurn = 1100, -- per second
		FlightSeconds = 6, -- with the Survivor: from lift-off to the results...
		FadeSeconds = 1.6, -- ...the last of them fading to black
		EmptySeconds = 4, -- without: from lift-off to the results

		-- What the Survivor in it sees.
		Camera = {
			Offset = Vector3.new(16, 9, 26), -- from the heli: right, up, behind
			EaseSeconds = 1.2, -- over from their own view
			Follow = 1.6, -- lower = it falls behind more
			WallGap = 1, -- studs it keeps in front of a wall
		},
	},

	-- What the Hunter sees on their screen: red stamped rings of a fixed size.
	--   Radius         studs the ring may be off the real place; 0 = exact, with a dot
	--   Size           pixels across
	--   Transparency   at its clearest; it fades out from there
	Pings = {
		-- A miss, a decoy.
		Loud = { Seconds = 4, Radius = 0, Size = 56, Transparency = 0.25 },
		-- A finished lever.
		Small = { Seconds = 5, Radius = 28, Size = 36, Transparency = 0.6 },
		-- Every gate, once one of them has opened. math.huge = until the round ends.
		Gate = { Seconds = math.huge, Radius = 0, Size = 46, Transparency = 0.25 },
	} :: { [string]: Ping },

	-- The red outline on the Survivor, through walls, after a missed check or a
	-- finished lever: on at once, then fading out after HoldSeconds. Only the Hunter
	-- and the Survivor see it.
	SurvivorOutline = { Seconds = 2.5, HoldSeconds = 0.7 },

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
		ExtractionSize = Vector3.new(18, 0.4, 18),
		Extractions = { Vector3.new(15, 0, -35), Vector3.new(-45, 0, 30) },
	},

	-- How it looks. Pixels are on a screen of UiConfig.Scale.ReferenceSize.
	Ui = {
		-- The borders (panels C and E), the brush stroke and the smoke are the
		-- shop's (ShopUiConfig.Textures and PanelSmoke).
		Textures = {
			Note = "rbxassetid://96951636226233", -- a torn note
			Ring = "rbxassetid://119023801379966", -- the markers
			Heli = "rbxassetid://139087177137321", -- the heli's marker
			Splat = "rbxassetid://71525643917226", -- behind the stamped word
		},

		Colors = {
			Text = Color3.fromRGB(232, 230, 224),
			Dim = Color3.fromRGB(146, 143, 138),
			Ink = Color3.fromRGB(16, 15, 14), -- on the brush and the note
			InkDim = Color3.fromRGB(70, 67, 63),
			Box = Color3.fromRGB(10, 10, 10),
			Border = Color3.fromRGB(226, 222, 212),
			Track = Color3.fromRGB(20, 20, 20),
			Progress = Color3.fromRGB(112, 109, 103),
			ProgressFlash = Color3.fromRGB(255, 255, 255), -- for a moment after a hit
			Zone = Color3.fromRGB(138, 164, 116), -- a flat grey green
			Perfect = Color3.fromRGB(214, 232, 190),
			Needle = Color3.fromRGB(255, 255, 255),
			Ping = Color3.fromRGB(205, 24, 30), -- the Hunter's marks
			Marker = Color3.fromRGB(236, 234, 228), -- the exit
			Outline = Color3.fromRGB(205, 24, 30), -- around the Hunter (Echo Sense) and the Survivor
			-- Only for thin lines.
			Roles = {
				Survivor = Color3.fromRGB(232, 226, 208),
				Protector = Color3.fromRGB(96, 138, 180),
				Hunter = Color3.fromRGB(205, 24, 30),
			},
		},

		-- The lever bar, above the health bar. The timing checks are on it.
		Lever = {
			Width = 460,
			Height = 50,
			Bottom = 84, -- from the bottom of the screen
			Border = 5, -- the bar stays this far inside the frame's outer edge
			TextSize = 31,
			TextInset = 16,
			TextStroke = 2.5, -- the hard outline that keeps it readable on the fill
			SmoothTime = 0.12, -- seconds the fill takes to catch up
			NeedleWidth = 5,
			NeedleOver = 7, -- the needle sticks out this much above and below
			-- The key to press, over the zone; then PERFECT, MISSED...
			TagTextSize = 20,
			TagGap = 8,
			VerdictSeconds = 0.5,
			-- Punches: x its size, then back.
			GoodPunch = 1.06,
			PerfectPunch = 1.14,
			PunchTime = 0.22,
			FlashTime = 0.35,
			MissShake = 1.6, -- degrees
			MissShakeTime = 0.3,
			MissShakeSteps = 5,
			PromptWidth = 190,
			PromptHeight = 40,
			PromptTextSize = 22,
		},

		-- LEVERS x/5, next to the timer.
		Count = { X = 132, Y = 16, TextSize = 24, BoxSize = 13, BoxGap = 5 },

		-- Messages in the upper middle.
		Notice = { Y = 0.19, Width = 434, Height = 45, Padding = 8, TextSize = 21, Seconds = 2.2, FadeTime = 0.25 },
		-- The big countdowns: the held Hunter, a dead Savior.
		Countdown = { Y = 0.36, Width = 420, Height = 150, NumberTextSize = 76, TextSize = 22 },

		-- The marks over places (client/Round/Markers). The Hunter's are in Pings.
		Marker = {
			ExitSize = 46,
			HeliSize = 56,
			Edge = 0.07, -- share of the screen a mark keeps from its edges
			TextSize = 18,
			PointerSize = 10, -- the diamond that points off the screen
			FadeShare = 0.5, -- of a ping's time it spends fading
		},

		-- The results: one word stamped on a torn sheet, a card per player, and what
		-- you earned next to CONTINUE. Positions are from the middle of the screen.
		Results = {
			-- What's behind it, over the game (client/Grit).
			Background = {
				Color = Color3.fromRGB(12, 12, 13),
				Opacity = 0.72,
				SmokeOpacity = 0.3,
				SmokeScale = 1.6,
				GrimeTransparency = 0.05,
				VignetteOpacity = 0.9,
				VignetteSize = 0.34,
			},
			FadeTime = 0.3,

			Sheet = { Y = -158, Width = 700, Height = 290, Rotation = -1.5, Slide = 60, SlideTime = 0.35 },
			Stamp = {
				Y = -22, -- from the middle of the sheet
				TextSize = 96,
				Height = 112,
				SidePadding = 34, -- the stamp's frame, around the word
				Rotation = -4,
				Delay = 0.45, -- after the screen opens
				From = 1.6, -- x its size
				Time = 0.14,
				Wear = 0.45, -- opacity of the worn patches in the ink; 0 = none
				SheetPunch = 1.03,
				Shake = 1.8, -- degrees the sheet rocks when it lands
				ShakeTime = 0.35,
				ShakeSteps = 5,
			},
			Splat = {
				Size = 420,
				From = 0.6, -- x Size, when the stamp lands
				Opacity = 0.75,
				Stain = 0.16, -- what's left of it
				GrowTime = 0.12,
				FadeTime = 0.5,
			},
			Line = { Y = 88, TextSize = 25, Delay = 0.75 }, -- from the middle of the sheet

			Card = {
				Y = 82,
				Width = 150,
				Height = 132,
				Gap = 12,
				OwnScale = 1.16, -- your own is bigger...
				OwnRaise = 12, -- ...and sits higher
				Rotation = 2.5, -- at most, at random
				Padding = 16,
				RoleTextSize = 13,
				NameTextSize = 22,
				EntityTextSize = 16,
				StatTextSize = 28,
				StatLabelTextSize = 12,
				LineHeight = 2, -- in the role's colour
				Drop = 46,
				DropTime = 0.28,
				Delay = 0.95,
				Stagger = 0.08,
			},

			Footer = {
				Y = 232,
				Delay = 1.2,
				MoneyWidth = 190,
				MoneyTextSize = 46,
				CountTime = 0.9, -- counting up from $0
				Gap = 26,
				ButtonWidth = 270,
				ButtonHeight = 60,
				ButtonTextSize = 26,
			},
		},
	},

	Text = {
		Roles = { Survivor = "SURVIVOR", Protector = "SAVIOR", Hunter = "HUNTER" } :: { [string]: string },
		-- Under the timer.
		Captions = {
			Lobby = "next round",
			WaitingPlayers = "waiting for players",
			WaitingHeld = "waiting for the host",
			Roll = "choosing roles",
			Prep = "PREP",
			Match = "time left",
			Overtime = "HELI LEAVES",
			End = "back to the lobby",
		},
		Levers = "LEVERS %d/%d",
		Lever = "LEVER %d/%d",
		TestLever = "TIMING TEST",
		Boarding = "BOARDING",
		Prompt = "HOLD E",
		PressKeys = { Keyboard = "SPACE", Gamepad = "A", Touch = "TAP" },
		Verdicts = { Perfect = "PERFECT", Good = "GOOD", Miss = "MISSED" } :: { [string]: string },
		Held = "THE HUNT STARTS IN",
		Respawn = "YOU COME BACK IN",
		Waiting = "A round is running. You're in the next one.",
		Exit = "EXIT",
		Heli = "HELI",
		Gate = "GATE", -- the Hunter's marks on all gates
		Distance = "%d studs",
		-- Names of the exits, for the results.
		Sides = {
			North = "north gate",
			South = "south gate",
			East = "east gate",
			West = "west gate",
		},
		Results = {
			-- The stamped word.
			Words = {
				Escaped = "ESCAPED",
				SurvivorDied = "TAKEN",
				HunterDied = "BANISHED",
				OutOfTime = "LOST",
				SurvivorLeft = "FLED",
				HunterLeft = "FLED",
				Stopped = "STOPPED",
			} :: { [string]: string },
			-- What happened, under it. %s is the gate, or the time on the clock.
			Lines = {
				Escaped = "The Survivor escaped through the %s.",
				EscapedHeli = "The Survivor got out on the helicopter.",
				SurvivorDied = "The Hunter took the Survivor at %s.",
				SurvivorDiedPrep = "The Survivor died before the hunt began.",
				SurvivorDiedOvertime = "The Hunter took the Survivor before the helicopter left.",
				HunterDied = "The Hunter was banished at %s.",
				HunterDiedPrep = "The Hunter was gone before the hunt began.",
				HunterDiedOvertime = "The Hunter was banished before the helicopter left.",
				OutOfTime = "The helicopter left without the Survivor.",
				SurvivorLeft = "The Survivor left the game.",
				HunterLeft = "The Hunter left the game.",
				Stopped = "The round was stopped.",
			} :: { [string]: string },
			Human = "Human", -- the Survivor, who has no entity
			-- The one stat on each card: a field of ResultRow and its name.
			Stats = {
				Survivor = { Key = "Levers", One = "LEVER PULLED", Many = "LEVERS PULLED" },
				Protector = { Key = "Damage", One = "DAMAGE DEALT", Many = "DAMAGE DEALT" },
				Hunter = { Key = "Damage", One = "DAMAGE DEALT", Many = "DAMAGE DEALT" },
			} :: { [string]: { Key: string, One: string, Many: string } },
			Continue = "CONTINUE (%d)",
		},
		-- Messages the server sends by name.
		Notices = {
			PrepSurvivor = "You are the SURVIVOR. Pull %d levers and get out.",
			PrepProtector = "You are a SAVIOR. Keep the Survivor alive.",
			PrepHunter = "You are the HUNTER. Kill the Survivor.",
			Match = "The Hunter is loose.",
			LeverDone = "Lever %d of %d is done.",
			-- All levers done: a gate opens, and nobody is told which.
			Exit = "An exit has opened somewhere.",
			ExitHunter = "An exit has opened. Guard the gates.",
			-- 0:00, per role; then it has the Survivor, or it left without them.
			HeliSurvivor = "A helicopter is waiting. Get on it.",
			HeliProtector = "A helicopter is waiting for the Survivor.",
			HeliHunter = "A helicopter has come for the Survivor.",
			HeliBoarded = "The Survivor is on board.",
			HeliLeft = "The helicopter is gone.",
		} :: { [string]: string },
	},
}

return RoundConfig
