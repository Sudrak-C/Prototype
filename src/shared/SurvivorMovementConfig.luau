--!strict
-- The Survivor's own movement: every number, key and animation. Only the Survivor's
-- body uses it (the one with the attribute MoveState); Hunters and Saviors never do.
-- How it works, and how a gun reads it: SURVIVOR_MOVEMENT.md.
--   client/SurvivorMovement         the moves themselves
--   client/Lean                     the lean of every Survivor nearby
--   server/Round/SurvivorMoves      checks them, takes the stamina, sets MoveState
--   server/Round/SurvivorBody       the R6 body
--
-- Speeds are studs per second, lengths studs, times seconds. Costs are taken from the
-- stamina bar (100, or more with a perk); without enough of it there's no move.
-- `Enabled = false` turns one move off.

export type Phase = { Forward: number, Rise: number, Seconds: number }
export type Vault = {
	Enabled: boolean,
	Clips: { string },
	ClipSeconds: number,
	Phases: { Phase },
	BusySeconds: number,
	Clear: { Height: number, Length: number },
}

local SurvivorMovementConfig = {
	Keys = {
		Crouch = { Enum.KeyCode.C }, -- crouch on/off, or slide while sprinting
		Crawl = { Enum.KeyCode.Z }, -- crawl on/off; Crouch while crawling = back to a crouch
		-- Slide jump, wall jump, off a wall run. Jumping itself is Roblox's own.
		Jump = { Enum.KeyCode.Space, Enum.KeyCode.ButtonA },
	},

	-- Set by the server, before armour, items and slows.
	Walk = { Speed = 16 },
	Sprint = { Speed = 24 }, -- drain and regeneration: MatchConfig.Sprint

	-- CameraDown: how far the camera goes down with the body, in CameraSeconds.
	Crouch = {
		Enabled = true,
		Speed = 8,
		CameraDown = 1.5,
		CameraSeconds = 0.25, -- also when standing up again
	},
	Crawl = {
		Enabled = true,
		Speed = 4,
		SpeedMeanwhile = 0, -- while going down or up
		-- Going down or up. The clip is fitted in. Straight from standing they first go
		-- into the crouch, FromStanding seconds of the DownSeconds.
		DownSeconds = 0.45,
		FromStanding = 0.12,
		UpSeconds = 0.45,
		CameraDown = 2.8,
		CameraSeconds = 0.35, -- also from the crawl back to the crouch
		-- What stops them at walls instead of the torso, which lies in the floor a little.
		-- `Up`: from the floor to its bottom, so kerbs and steps don't hold them up.
		Box = { Size = Vector3.new(2, 1.1, 1), Up = 0.8 },
	},
	-- For both.
	Posture = {
		Cooldown = 0.2, -- between two of these keys
		MaxAirTime = 0.5, -- off the ground this long: up again...
		AirCameraSeconds = 0.2, -- ...and the camera with it
		-- Room they need above the floor to get up into this. A crawl is up to 2.5 high
		-- (2.4, and a bit more with a gun aimed up).
		StandRoom = 5.05,
		CrouchRoom = 4.4,
		RoomRadius = 0.4, -- how thick the look for that is
	},

	Slide = {
		Enabled = true,
		Cost = 15,
		StartSpeed = 32,
		EndSpeed = 18,
		Seconds = 0.8,
		Cooldown = 1.5, -- from the start of the slide
		Curve = 1.15, -- how it slows down: 1 = evenly, more = sooner
		TurnRate = 3.2, -- how fast you can steer it
		MaxAirTime = 0.15, -- ends after this long off the ground
		-- Faster downhill, slower uphill: 1 - slope x SlopeEffect, between these.
		SlopeEffect = 0.6,
		SlopeMin = 0.7,
		SlopeMax = 1.4,
		Force = 45000,
		LoopAfter = 0.32, -- the looping clip starts this far in
	},

	SlideJump = {
		Enabled = true,
		Cost = 0, -- the slide was already paid
		Speed = 36, -- forward
		-- On flat ground. The height follows from it with normal gravity (0.7 = about 12
		-- studs), and the clip is played at the speed that makes it last as long.
		AirTime = 0.7,
		Steer = 0.4, -- 0 = straight on, 1 = wherever you're holding
		LaunchSeconds = 0.1, -- held at that speed
		Lift = 0.35, -- off the floor at once, so it doesn't catch
		SlideCooldown = 1.5, -- before the next slide, from the jump
		JumpLock = 0.25, -- no normal jump for this long
		Force = Vector3.new(85000, 110000, 85000), -- also off a wall run
	},

	-- On its own when sprinting into a ledge.
	Vault = {
		Enabled = true,
		Cost = 8,
		Cooldown = 0.45,
		JumpLock = 0.55,
		Reach = 4, -- how far ahead it looks
		Radius = 0.45, -- how thick that look is
		MinForward = 0.15, -- how much you have to be moving the way you face (1 = exactly)
		WallCheckHeight = 0.5, -- the wall has to be there this far above your middle...
		WallCheckLength = 4.5,
		MaxHeight = 4, -- ...and its top at most this far above it (your middle is 3 up)
		MaxNormalY = 0.2, -- how far a wall may lean
		Force = 75000,
		-- Which one: by how far the top is below MaxHeight. High first, then Medium.
		HighBelow = 1, -- ledges from about 6 to 7 studs
		MediumBelow = 2.5, -- from about 4.5; anything lower is Low
		-- Phases: Forward is a speed; Rise the share of the way up, which always ends with
		-- the feet on the ledge. The clip (one of Clips) is fitted into ClipSeconds and then
		-- blends out. BusySeconds: when the vault is over.
		-- Clear: nothing solid this high above your middle, this far ahead.
		Low = {
			Enabled = true,
			Clips = { "VaultLow1", "VaultLow2" },
			ClipSeconds = 0.3,
			Phases = {
				{ Forward = 17, Rise = 0.75, Seconds = 0.155 },
				{ Forward = 25, Rise = 0.25, Seconds = 0.155 },
			},
			BusySeconds = 0.4,
			Clear = { Height = 4, Length = 6 },
		} :: Vault,
		Medium = {
			Enabled = true,
			Clips = { "VaultMedium" },
			ClipSeconds = 0.34,
			Phases = { { Forward = 16, Rise = 1, Seconds = 0.32 } },
			BusySeconds = 0.4,
			Clear = { Height = 6.5, Length = 4.25 },
		} :: Vault,
		-- Off = the tallest ledges use Medium. The kit's own VaultHigh clip
		-- (rbxassetid://136170312261770) isn't used: it's unfinished and stops lying on its
		-- back with the feet in the air.
		High = {
			Enabled = true,
			Clips = { "VaultMedium" },
			ClipSeconds = 0.37,
			Phases = { { Forward = 14, Rise = 1, Seconds = 0.34 } },
			BusySeconds = 0.45,
			Clear = { Height = 6.5, Length = 4.25 },
		} :: Vault,
	},

	-- On its own when sprinting along a wall in the air.
	WallRun = {
		Enabled = true,
		Cost = 20,
		Speed = 26,
		Seconds = 1.2, -- at most
		-- The same wall can't be run twice before landing. Two walls are the same if they
		-- face the same way and are in one line, give or take this much.
		SameWallAngle = 15, -- degrees
		SameWallGap = 1.5,
		Reach = 4.5,
		RaySpread = 1.25, -- it looks ahead of and behind your middle too
		MaxNormalY = 0.35,
		MinAlong = 0.3, -- how much you have to be moving along it
		MinHeight = 3.5, -- from your middle to the floor, to start (standing is 3)
		GroundCheck = 3.2, -- ends when the floor is this close...
		GroundGrace = 0.2, -- ...after this long
		Cooldown = 0.22, -- between two wall runs
		Distance = 2, -- from your middle to the wall
		PullStrength = 14, -- towards that distance
		MaxPull = 40,
		LiftStrength = 35, -- keeps the height it started at
		MaxLift = 20,
		Tilt = 14, -- degrees
	},

	-- Space during a wall run. MoveState is WallJump. Doesn't count as the wall jump below.
	WallRunJump = {
		Enabled = true,
		Cost = 0, -- the wall run was already paid
		Away = 50, -- off the wall
		Height = 8,
		Forward = 31, -- along it
		LaunchSeconds = 0.15, -- held at that speed; the force is SlideJump.Force
		BusySeconds = 0.25,
	},

	-- Space next to a wall, in the air.
	WallJump = {
		Enabled = true,
		Cost = 15,
		Max = 1, -- before landing
		Reach = 5.25,
		RayHeight = 1.5, -- above your middle
		MaxNormalY = 0.3,
		MinAirTime = 0.1,
		BusySeconds = 0.5,
		JumpLock = 0.65,
		VaultLock = 1.475, -- no vault for this long
		-- First onto the wall, then off it.
		Press = { Side = 30, Up = 10, Seconds = 0.175, Force = 3500 },
		Push = {
			Side = 40,
			Forward = 35,
			Up = 25,
			FacingWallUp = 39, -- instead of Up when you look at a wall...
			FacingWallReach = 3.5, -- ...this close
			Seconds = 0.3,
			EndShare = 0.825, -- of that speed left at the end
			Force = 90000,
		},
	},

	-- How fast the body turns to where a move goes (AlignOrientation Responsiveness).
	TurnResponsiveness = 35,

	-- What the server allows for the network.
	Server = {
		Tolerance = 0.25, -- seconds: a cooldown that's nearly over, a sprint that just ended
		WallReach = 16, -- how far from the server's copy of the body a wall may be
		GroundSlack = 1.2, -- counts as landed this far above the floor
	},
	AnswerTime = 0.5, -- how long the client believes its own crouch key
	-- They sprint on their own screen at once. If the server still hasn't agreed after this
	-- long, they walk until it does.
	SprintAnswer = 1,

	-- "" = none. Looping and priority: LOOPED and PRIORITY in client/SurvivorMovement/Anims.
	Animations = {
		-- From "Ultimate R6 Movement System" (named SurvivorR6_... in the group).
		Idle = "rbxassetid://76020145357824",
		Walk = "rbxassetid://100161641829880",
		Sprint = "rbxassetid://75047855584504",
		Jump = "rbxassetid://103015936959393",
		Fall = "rbxassetid://139251570009539",
		Climb = "rbxassetid://102313163799291",
		CrouchIdle = "rbxassetid://116586046531053",
		CrouchWalk = "rbxassetid://119349447361857",
		CrouchToCrawl = "rbxassetid://120238940434441",
		CrawlIdle = "rbxassetid://97081763523226",
		Crawl = "rbxassetid://95082472104737",
		CrawlToCrouch = "rbxassetid://119886584425827",
		LandSoft = "rbxassetid://80867835713514",
		LandShort = "rbxassetid://96263529917270",
		LandLong = "rbxassetid://121520846549979",
		-- From the parkour kit (Survivor_... in the group).
		SlideStart = "rbxassetid://78784570240485",
		SlideLoop = "rbxassetid://96296600139087",
		SlideJump = "rbxassetid://86192480430992",
		VaultLow1 = "rbxassetid://74399212383285",
		VaultLow2 = "rbxassetid://93620072973190",
		VaultMedium = "rbxassetid://116567597694710",
		WallRunLeft = "rbxassetid://132955421279476",
		WallRunRight = "rbxassetid://100237009451304",
		WallJumpLeft = "rbxassetid://104116997741217",
		WallJumpRight = "rbxassetid://122947192290622",
	} :: { [string]: string },

	-- How the clips are played.
	Playback = {
		-- The speed at which a clip played at 1 fits the feet, as in the file they're from.
		-- Walking backwards plays the walk in reverse.
		WalkAt = 14.5,
		SprintAt = 27 / 1.3,
		CrouchWalkAt = 6,
		CrawlAt = 3,
		ClimbAt = 12,
		-- Seconds from one clip into the next, also from that file.
		Fades = {
			["Idle>Walk"] = 0.25,
			["Walk>Idle"] = 0.3,
			["Walk>Sprint"] = 0.18,
			["Sprint>Walk"] = 0.22,
			["Sprint>Idle"] = 0.3,
		} :: { [string]: number },
		FadeTo = { Jump = 0.1, Fall = 0.3, Climb = 0.1 } :: { [string]: number },
		FadeLow = 0.2, -- into, out of and within the crouch and the crawl
		FadeElse = 0.28,
		CrawlClipFade = 0.1, -- into the clips that go down and up
		MoveBlend = 0.15, -- from a parkour move's clip into what comes after
		-- Landings: which clip, by how far below the start of the fall. They only play:
		-- no damage and no slower walking.
		Land = {
			ShortFrom = 4,
			LongFrom = 15,
			MinAirTime = 0.15, -- a step down isn't a landing
			Cancel = 0.1, -- moving stops the clip, but it's seen this long
		},
	},

	-- The Survivor leans into the way they move, turns the legs and the torso that way,
	-- and throws themselves forward when a sprint starts. Every number is the one of the
	-- "Turning" script of the same file, and shared/LeanMath does the same sums.
	-- With a gun out the legs and hips keep it; the arms, head and gun stay on the aim.
	Lean = {
		Enabled = true,
		Distance = 150, -- studs from the camera; further away nobody leans
		-- How far they tilt: radians for every stud per second.
		Tilt = { Walk = 0.020, Sprint = 0.007, Crouch = 0.025 },
		TiltSpeed = 5, -- how fast the tilt follows
		StateSpeed = 4, -- how fast it goes from one of the three to another
		LegTurn = 40, -- degrees the legs turn towards the way they go...
		TorsoTurn = 40, -- ...and the torso
		LegShift = 40 / 140, -- studs the legs move to the side with it
		Smoothing = 0.005, -- of the joints: the share that's left after a second
		Lunge = 0.6, -- radians, at the start of a sprint
		LungeFade = 4.0, -- how fast that's gone
		HeadShare = 0.35, -- how much of the lunge the head goes along with
	},

	-- The arm with an item in it stays out in front, whatever the body does.
	HoldArm = {
		Angle = 90, -- degrees from hanging down
		BlendSeconds = 0.12,
	},

	-- /parkour (developers): a grey course in front of you; again removes it. Positions
	-- are from where you stand: right, up, forward. The bottom of a part is at `Up`.
	Course = {
		Command = "/parkour",
		Color = Color3.fromRGB(120, 120, 120),
		Material = Enum.Material.Concrete,
		-- Size is width, height, length.
		Blocks = {
			{ Name = "LowLedge", Size = Vector3.new(12, 4, 6), Right = 0, Up = 0, Forward = 30 },
			{ Name = "MediumLedge", Size = Vector3.new(12, 5.25, 6), Right = 0, Up = 0, Forward = 55 },
			{ Name = "HighLedge", Size = Vector3.new(12, 6.5, 6), Right = 0, Up = 0, Forward = 80 },
			-- Two long walls to run along and jump between.
			{ Name = "WallLeft", Size = Vector3.new(2, 18, 64), Right = 14, Up = 0, Forward = 50 },
			{ Name = "WallRight", Size = Vector3.new(2, 18, 64), Right = 29, Up = 0, Forward = 50 },
			-- Up the ramp, slide, and jump the gap.
			{ Name = "RunUp", Size = Vector3.new(12, 6, 34), Right = -22, Up = 0, Forward = 39 },
			{ Name = "FarSide", Size = Vector3.new(12, 6, 14), Right = -22, Up = 0, Forward = 79 },
			-- To crawl under: a thick one, and one as thin as a bench.
			{ Name = "CrawlThick", Size = Vector3.new(10, 3, 10), Right = -36, Up = 2.6, Forward = 20 },
			{ Name = "CrawlThin", Size = Vector3.new(10, 0.4, 6), Right = -36, Up = 2.5, Forward = 38 },
			-- Room for a crouch, but not to stand.
			{ Name = "CrouchGap", Size = Vector3.new(10, 3, 8), Right = -36, Up = 4.6, Forward = 54 },
		},
		Ramp = { Size = Vector3.new(12, 6, 14), Right = -22, Up = 0, Forward = 15 },
	},
}

return SurvivorMovementConfig
