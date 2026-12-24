--!strict
-- How the survivor armory looks and moves. Items, prices and stats are in
-- ArmoryConfig. Black, white and grey only: no accent colour, no glow, flat
-- colours and hard outlines. The UI sits straight on grimy smears over a foggy
-- scene, with no boxed panels. It shares the shop's button motion and sounds
-- (ShopUiConfig).

local SurvivorMovementConfig = require(script.Parent.SurvivorMovementConfig)

local ArmoryUiConfig = {
	-- Every texture it uses.
	Textures = {
		Smear = "rbxassetid://94217717718082", -- the grime behind the left UI and the weapons: the whole of it on each side, mirrored on the right (see Scene.FlipGrime)
		Ring = "rbxassetid://119023801379966", -- white worn ink ring: perk slots and tiles
		Note = "rbxassetid://96951636226233", -- off-white torn paper: the tooltip
		Splat = "rbxassetid://71525643917226", -- flashes behind a slot when an item goes in
		Smoke = "rbxassetid://79267713786011", -- the fog
		-- Box borders (panel C), 9-sliced like the shop's.
		Box = {
			Image = "rbxassetid://129615977304965",
			SliceCenter = Rect.new(48, 48, 464, 464),
			SliceScale = 0.2,
			Bleed = 3,
		},
	},

	Colors = {
		Title = Color3.fromRGB(236, 236, 236), -- ARMORY, the money
		Heading = Color3.fromRGB(150, 150, 150), -- ARMOUR, PERKS, ITEMS, WEAPONS
		GridHeading = Color3.fromRGB(226, 226, 226), -- the category over the grid...
		GridHint = Color3.fromRGB(120, 120, 120), -- ...and "pick one" after it
		Divider = Color3.fromRGB(92, 92, 92),
		Return = Color3.fromRGB(210, 210, 210),
		ReturnHover = Color3.fromRGB(255, 255, 255),
		Message = Color3.fromRGB(230, 230, 230), -- why something didn't work

		-- Inside boxes and rings: a flat near-black, a little see-through.
		BoxFill = Color3.fromRGB(8, 8, 8),
		BoxFillTransparency = 0.3,
		SelectedFill = Color3.fromRGB(30, 30, 30), -- the slot being filled
		RingFill = Color3.fromRGB(6, 6, 6),
		RingFillTransparency = 0.15,
		RingFillInset = 0.13, -- share of the ring's size left around the fill

		-- How a slot or tile is drawn in each state: its border or ring, its letter
		-- (or the "+") and a tile's name; Opacity is of all three.
		Looks = {
			Empty = { Border = Color3.fromRGB(96, 96, 96), Text = Color3.fromRGB(118, 118, 118), Opacity = 1 }, -- an empty slot, with "+"
			Dim = { Border = Color3.fromRGB(210, 210, 210), Text = Color3.fromRGB(200, 200, 200), Opacity = 0.5 }, -- a tile not owned
			Owned = { Border = Color3.fromRGB(236, 236, 236), Text = Color3.fromRGB(230, 230, 230), Opacity = 1 }, -- a tile owned
			Filled = { Border = Color3.fromRGB(210, 210, 210), Text = Color3.fromRGB(240, 240, 240), Opacity = 1 }, -- a slot with an item
			Equipped = { Border = Color3.fromRGB(255, 255, 255), Text = Color3.fromRGB(255, 255, 255), Opacity = 1 }, -- a tile in a slot
			Selected = { Border = Color3.fromRGB(255, 255, 255), Text = Color3.fromRGB(255, 255, 255), Opacity = 1 }, -- the slot being filled
		} :: { [string]: { Border: Color3, Text: Color3, Opacity: number } },
		HoverBrighten = 0.35, -- under the mouse the border goes this far to white
		ItemName = Color3.fromRGB(170, 170, 170), -- under an item in an ITEMS slot

		-- The thin scroll bar at the grid's right edge (only while the mouse is over
		-- a grid with more rows than show).
		ScrollThumb = Color3.fromRGB(176, 176, 176),

		-- The torn note: dark text on it.
		NoteText = Color3.fromRGB(22, 21, 20),
		NoteBody = Color3.fromRGB(58, 56, 54),
		NoteStatus = Color3.fromRGB(22, 21, 20),
		NoteTagDim = Color3.fromRGB(125, 121, 116), -- OWNED / EQUIPPED in the price's spot
		-- The buttons of the buy confirmation (YES, and YES while it's busy).
		NoteButton = Color3.fromRGB(20, 19, 18),
		NoteButtonText = Color3.fromRGB(240, 240, 240),
		NoteButtonBorder = Color3.fromRGB(20, 19, 18),
		NoteButtonOff = Color3.fromRGB(150, 147, 143),
		NoteButtonOffText = Color3.fromRGB(222, 219, 214),
		-- The buy confirmation: YES like the note's button, NO the other way round;
		-- the screen behind it darkened.
		ConfirmNo = Color3.fromRGB(226, 223, 218),
		ConfirmNoText = Color3.fromRGB(20, 19, 18),
		ConfirmDim = Color3.fromRGB(0, 0, 0),

		Splat = Color3.fromRGB(226, 226, 226), -- tints the splat texture
	},

	-- The scene behind everything (Scene.luau), on the whole screen.
	Scene = {
		TopColor = Color3.fromRGB(16, 16, 17), -- the base, top to bottom
		BottomColor = Color3.fromRGB(4, 4, 4),

		-- Smoke layers drifting slowly in the dark, each tweened back and forth.
		FogLayers = 3,
		FogColor = Color3.fromRGB(150, 150, 154),
		FogOpacityMin = 0.06,
		FogOpacityMax = 0.12,
		FogSize = 1.3, -- x the screen's width
		FogDrift = 0.08, -- share of the screen a layer wanders
		FogTurn = 14, -- degrees a layer turns while it wanders
		FogDriftTime = 26, -- seconds one way; each layer a little different

		VignetteSize = 0.32, -- share of the screen the dark edges reach in
		VignetteOpacity = 0.75,
		VignetteLayers = 2,
		-- In front of a real scene (LoadoutScene) the room should show: a lighter
		-- vignette, reaching less far in. The smears stay as they are.
		WorldVignetteSize = 0.22,
		WorldVignetteOpacity = 0.4,
		WorldVignetteLayers = 1,

		-- The smears (Textures.Smear): behind the left UI from the left edge, and mirrored
		-- behind the weapons from the right edge.
		-- Each side shows the whole texture, stretched over its width. The right one
		-- is mirrored, so the two match.
		GrimeImageColor = Color3.fromRGB(255, 255, 255), -- ImageColor3; white = the texture as it is, not tinted
		GrimeImageTransparency = 0.05, -- ImageTransparency, both sides; lower = darker, easier to read on
		FlipGrime = false, -- true = mirror the texture left to right, on both sides
		-- The texture's size in pixels, which mirroring needs. Vector2.zero = read
		-- it from the texture when the menu opens (works for your own uploads);
		-- if that fails it's turned upside down instead. Set it if the mirrored
		-- grime looks cut off or stretched.
		GrimeTextureSize = Vector2.zero,
		-- Widths are shares of the screen's, fades shares of each one's width on
		-- its inner side. Solid behind the whole left column (its slots and names
		-- end by 0.3), fading out by the end of its divider lines (0.43 to 0.45);
		-- solid behind the weapons (from 0.82), fading out towards the avatar. The
		-- avatar, at about 0.51 to 0.68, stays clear.
		LeftSmearWidth = 0.45,
		LeftSmearFade = 0.25, -- solid until 0.34
		RightSmearWidth = 0.27,
		RightSmearFade = 0.3, -- solid from 0.81

		-- Black under each smear, as wide as it, so the text reads in front of any
		-- scene: ShadeTransparency from the screen's edge, then fading out.
		ShadeColor = Color3.fromRGB(0, 0, 0),
		ShadeTransparency = 0.35, -- 1 = none
		ShadeHold = 0.6, -- share of its width before it starts to fade
		SmearHeight = 1.12, -- share of the screen's height, past the edges

		-- The cold light from above onto the avatar, as shares of its area. Thin
		-- bands, each wider than the last and starting lower, overlap into a
		-- cone; it fades out at the top and at the floor.
		ConeColor = Color3.fromRGB(200, 204, 212),
		ConeOpacity = 0.16, -- where all bands overlap
		ConeBands = 5,
		ConeTopWidth = 0.16,
		ConeBottomWidth = 0.75,
		ConeTop = -0.2, -- starts above the area, near the top of the screen
		ConeBottom = 1.02,
		ConeSideSoftness = 0.42, -- of each band's width, fading out at its sides
		ConeEndFade = 0.22, -- of its height, fading at the top and the bottom
		-- A dark patch under the feet, and low fog in front of them.
		ShadowY = 0.93,
		ShadowWidth = 0.5,
		ShadowHeight = 0.07,
		ShadowOpacity = 0.7,
		ShadowSoftness = 0.45, -- of its width, fading out at its ends
		GroundFogOpacity = 0.16, -- 0 = none
		GroundFogTop = 0.78,
		GroundFogColor = Color3.fromRGB(170, 170, 174),
		GroundFogSideFade = 0.3, -- of its width
		GroundFogEdgeFade = 0.4, -- of its height, top and bottom
	},

	-- The torn note next to a hovered tile.
	Note = {
		ScaleType = Enum.ScaleType.Stretch,
		Width = 330,
		Padding = 22, -- around its text, inside the torn edges
		Gap = 12, -- between it and the tile
		Rotation = 1.5, -- at most this many degrees off straight, either way
		TitleTextSize = 29,
		BodyTextSize = 21,
		HintTextSize = 17, -- the small hint line at the bottom
		TagTextSize = 27, -- the price (or OWNED / EQUIPPED) right of the name, bold
		TagGap = 12, -- at least this between the name and it
		LineGap = 6,
		ComingSoonTime = 2, -- seconds a weapon slot's "Coming soon" stays after a click
	},

	-- "Buy <name> for $X?" with YES and NO, on the same torn paper, in the
	-- middle of the screen. NO, a click outside it or Escape closes it.
	Confirm = {
		Width = 380,
		Padding = 26,
		Rotation = 1, -- degrees off straight, either way
		TextSize = 28,
		LineGap = 14, -- between the question and the buttons
		ButtonHeight = 46,
		ButtonTextSize = 23,
		ButtonGap = 14, -- between YES and NO
		DimTransparency = 0.45, -- of the darkening over everything else; 1 = none
		EscapeGrace = 0.4, -- seconds after Escape closed it in which the menu ignores Escape (Roblox's menu opening)
	},

	-- Pixels are on a screen of ReferenceSize and scale with it, like the shop.
	-- Shares are of the area under the top bar.
	Layout = {
		ReferenceSize = Vector2.new(1280, 720),
		MaxScale = 2,
		MarginX = 0.03, -- share of the screen between everything and its sides...
		MarginY = 0.028, -- ...and its bottom
		TopBarMargin = 0.022,
		TopBarHeight = 44,
		TopBarGap = 8,
		TopBarClearance = 10, -- between Roblox's own buttons and the title
		TitleTextSize = 44,
		MoneyTextSize = 30,
		MoneyWidth = 240,

		-- The left side: the loadout's top row, the grid and ITEMS.
		LeftShare = 0.49, -- of the width...
		LeftMin = 440, -- ...but at least...
		LeftMax = 660, -- ...and at most this
		HeadingHeight = 18,
		HeadingTextSize = 16,
		HeadingGap = 6, -- between a heading and what's under it
		ArmourHeight = 114, -- the ARMOUR box
		ArmourAspect = 0.72, -- width / height
		TopRowGap = 40, -- between the armour box and the perks
		RingSize = 101, -- a perk slot
		RingGap = 16,
		SlotPlusTextSize = 40,
		LetterShare = 0.56, -- the placeholder letter, of a box's size...
		RingLetterShare = 0.56, -- ...and of a ring's
		PictureShare = 0.8, -- an item's icon, of its slot or tile
		SectionGap = 8, -- above and below each divider
		GridTitleHeight = 24,
		GridTitleGap = 2, -- between the grid's title (PERKS) and its first row
		GridTitleTextSize = 23,
		GridHintTextSize = 15,
		-- The grid: GridColumns tiles across, packed from the left GridGap apart, each
		-- with its name under it; two rows show. Tiles are GridTileSize (smaller only
		-- if GridMaxColumns or GridRows don't fit), the same for 4 or 5 across.
		-- Armour tiles are TallAspect times as tall as wide. /gridcols switches
		-- GridColumns while testing.
		GridColumns = 4,
		GridMaxColumns = 5, -- the most /gridcols allows; tiles are sized so this many fit
		GridRows = 2, -- rows that always show
		GridTileSize = 101, -- perk rings and item squares alike
		GridGap = 7, -- between tiles across (about 10 px at 1080p)
		GridRowGap = 7, -- between a tile's name and the next row
		GridBottomGap = 8, -- between the last row and the line above ITEMS
		GridRingScale = 1, -- perk rings in the grid, of a tile (letters too)
		GridPadding = 8, -- the grid reaches this far past the tiles all round, so nothing is cut off
		GridNameHeight = 20, -- the name under a tile
		GridNameTextSize = 17,
		TallAspect = 1.35,
		GridFade = 0.3, -- share of the grid's height fading out at the bottom while there's more below
		ScrollbarWidth = 3, -- in the grid's right padding
		ScrollbarFadeTime = 0.2, -- in and out as the mouse comes and goes
		ItemGap = 14,
		ItemMax = 120, -- an ITEMS slot is at most this wide...
		ItemAspect = 0.72, -- ...and this x as tall
		ItemNameTextSize = 15,
		ItemNameHeight = 0.2, -- share of the slot at its bottom for the name
		ItemNamePadding = 6,
		KeyTagSize = 21, -- its key in a round (SurvivorUiConfig.Keys), over the corner
		KeyTagTextSize = 15,
		KeyTagOffset = 7, -- it sticks out this far
		ItemsSectionGap = 12, -- under the line above ITEMS
		ItemsHeadingGap = 6, -- between the ITEMS heading and its slots
		-- < RETURN: on its own line under ITEMS, at the left column's left edge.
		ReturnHeight = 28,
		ReturnWidth = 130,
		ReturnTextSize = 22,
		ReturnGap = 14, -- between the ITEMS slots and RETURN
		ReturnBottom = 8, -- above the body's bottom (which already has MarginY under it)

		-- The right side: WEAPONS.
		WeaponShare = 0.16,
		WeaponMin = 180,
		WeaponMax = 300,
		WeaponAspect = 0.5, -- height / width
		WeaponGap = 18,
		WeaponPlusTextSize = 30,

		StageGap = 24, -- between the sides and the avatar's area
		AvatarWidthShare = 0.9, -- most of its area's width the avatar may use
		MessageHeight = 26,
		MessageTextSize = 20,
		RemoveSize = Vector2.new(96, 30), -- REMOVE under a filled slot clicked twice
		RemoveTextSize = 16,
		RemoveGap = 8, -- between the slot and REMOVE
	},

	-- Replaces some of ShopUiConfig.Preview (and its Motion.ModelFadeTime /
	-- ModelRise) for the avatar.
	Preview = {
		ShowPlatform = false,
		SpinSpeed = 0, -- stays put unless dragged
		FieldOfView = 18,
		CameraHeight = 0.66, -- x the avatar's height above its feet
		CameraMargin = 0.05,
		ModelHeightFraction = 0.84,
		-- A cold light from above; a dark fill.
		LightColor = Color3.fromRGB(206, 210, 218),
		LightDirection = Vector3.new(0.3, -1, -0.3), -- seen from the camera: from above, a little from the front
		Ambient = Color3.fromRGB(50, 51, 55),
		ModelFadeTime = 0.8,
		ModelRise = 16,
	},
	AvatarIdle = SurvivorMovementConfig.Animations.Idle, -- for R6; "" = stands still
	AvatarYaw = 145, -- degrees; 0 faces the camera, 180 shows its back

	-- Times in seconds, distances in pixels on a screen of Layout.ReferenceSize.
	Motion = {
		-- Opening.
		SceneFadeTime = 0.35,
		SmearWipeTime = 0.55,
		SmearWipeStyle = Enum.EasingStyle.Quart,
		RightSmearDelay = 0.08,
		UiDelay = 0.15, -- titles, headings and lines fade in
		UiFadeTime = 0.35,
		SlotsDelay = 0.25,
		SlotDrop = 26,
		SlotDropTime = 0.38,
		SlotDropStyle = Enum.EasingStyle.Back,
		SlotStagger = 0.045,
		GridDelay = 0.45,

		-- Grid tiles popping in when the category changes.
		TilePopFrom = 0.4, -- scale
		TilePopTime = 0.28,
		TilePopStyle = Enum.EasingStyle.Back,
		TileStagger = 0.025,
		TileFadeTime = 0.2,

		-- An item going in: the splat behind the slot, the stamp, the avatar's turn.
		SplatSize = 1.7, -- x the slot
		SplatFrom = 0.55, -- scale it grows from
		SplatGrowTime = 0.12,
		SplatOpacity = 0.85,
		SplatHold = 0.06,
		SplatFadeTime = 0.45,
		StampScale = 1.15,
		StampTime = 0.25,
		StampShake = 3, -- degrees
		StampShakeTime = 0.18,
		StampShakeSteps = 4,
		TurnDegrees = 35, -- towards the camera and back
		TurnTime = 0.9,
	},

	Text = {
		Title = "ARMORY",
		Headings = { Armour = "ARMOUR", Perk = "PERKS", Consumable = "ITEMS", Weapon = "WEAPONS" },
		-- Over the grid: the category, then the hint in grey.
		GridTitles = { Armour = "ARMOUR", Perk = "PERKS", Consumable = "ITEMS" },
		GridHint = "— pick one",
		Plus = "+",
		Return = "< RETURN",
		Remove = "REMOVE",
		-- The hint at the bottom of a tile's note: what clicking the tile does.
		HintBuy = "click to buy",
		HintCantAfford = "not enough money",
		HintEquip = "Owned, click to equip",
		HintRemove = "Equipped, click to remove",
		-- Right of the name in a tile's note, instead of the price, once it's owned.
		TagOwned = "OWNED",
		TagEquipped = "EQUIPPED",
		Equipped = "EQUIPPED", -- on the note of a filled loadout slot
		ConfirmBuy = "Buy %s for %s?", -- the name, the price
		Yes = "YES",
		No = "NO",
		Buying = "...", -- on YES while the purchase is on its way
		ComingSoonTitle = "Coming soon",
		ComingSoonBody = "Weapons aren't ready yet.",
	},

	-- Dev command: /gridcols 4 or /gridcols 5 sets Layout.GridColumns on that
	-- player's screen until they leave, the open menu included.
	GridColumnsCommand = "/gridcols",

	-- Why something didn't work: from the server (ArmoryConfig.Reply.Error), or
	-- the menu's own.
	Messages = {
		UnknownItem = "That item doesn't exist.",
		UnknownSlot = "That slot doesn't exist.",
		WrongSlot = "That doesn't go in this slot.",
		ComingSoon = "That isn't ready yet.",
		AlreadyOwned = "You already own that.",
		NotEnoughMoney = "You can't afford that.",
		NotOwned = "Buy it first.",
		AlreadyEquipped = "That's already in another slot.",
		PickSlot = "Every slot is full. Click one to replace it.",
		Failed = "The server didn't answer. Try again.",
	} :: { [string]: string },
}

return ArmoryUiConfig
