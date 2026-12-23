--!strict
-- The placeholder ShopScene (/scene shop, see SceneDev): a clearing in a night
-- forest, from a few hundred plain parts. Thick trees with roots and a dark
-- canopy, uneven grass and dirt, some rocks and two small lanterns. The night,
-- the stars and the fog aren't here: the shop makes those on the player's own
-- screen (ShopUiConfig.Night, Moods). Settings in ShopUiConfig.Scene.

local Ui = require(game:GetService("ReplicatedStorage").Shared.ShopUiConfig)
local SceneParts = require(script.Parent.SceneParts)

local F = Ui.Scene
local O = F.Origin

type Look = { Material: Enum.Material, Color: Color3 }

local ForestScene = {}

function ForestScene.build(model: Model)
	local random = Random.new(F.Seed)

	local function between(low: number, high: number): number
		return random:NextNumber(low, high)
	end
	local function turned(x: number, y: number, z: number): CFrame
		return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
	end
	-- `at` is from Origin. No two pieces are quite the same shade.
	local function block(name: string, look: Look, size: Vector3, at: CFrame): Part
		local shade = between(0.85, 1.12)
		local c = look.Color
		local color = Color3.new(math.min(c.R * shade, 1), math.min(c.G * shade, 1), math.min(c.B * shade, 1))
		return SceneParts.part(model, name, size, CFrame.new(O) * at, color, look.Material)
	end

	-- The ground, its top at 0; dirt a little above it; low tilted slabs around.
	local thick = 6
	block("Ground", F.Grass, Vector3.new(F.GroundSize, thick, F.GroundSize), CFrame.new(0, -thick / 2, 0))
	for i, patch in F.DirtPatches do
		-- Each a hair lower than the one before, so overlaps don't flicker.
		local top = F.Stand.Position.Y - (i - 1) * 0.015
		block("Dirt", F.Dirt, Vector3.new(patch.Size.X, 1, patch.Size.Y), CFrame.new(patch.Position + Vector3.new(0, top - 0.5, 0)) * turned(0, patch.Turn, 0))
	end
	for _ = 1, F.Bumps.Count do
		local angle, away = between(0, 2 * math.pi), between(F.Bumps.From, F.Bumps.To)
		local x, z = math.cos(angle) * away, math.sin(angle) * away
		if z > 8 and math.abs(x) < 16 then
			continue -- the camera's there
		end
		local top = between(0.3, 1) * F.Bumps.Height
		local size = Vector3.new(between(8, 20), 3, between(8, 20))
		local tilt = F.Bumps.Tilt
		block("Bump", F.Grass, size, CFrame.new(x, top - 1.5, z) * turned(between(-tilt, tilt), between(0, 360), between(-tilt, tilt)))
	end

	-- A thick trunk of three pieces, thinner and leaning a bit more each time,
	-- roots spreading over the ground, short branches and a canopy of big blocks.
	for _, tree in F.Trees do
		local girth, at = tree.Girth, CFrame.new(tree.Position) * turned(0, between(0, 360), 0)
		local trunk = tree.Height * 0.62
		local joint = at
		for piece = 1, 3 do
			local width, length = girth * (1.1 - piece * 0.18), trunk / 3
			joint *= turned(between(-4, 4), between(-15, 15), between(-4, 4))
			block("Trunk", F.Bark, Vector3.new(width, length + 0.6, width), joint * CFrame.new(0, length / 2, 0))
			joint *= CFrame.new(0, length, 0)
		end
		local roots = 6
		for i = 1, roots do
			local out = at * turned(0, i * 360 / roots + between(-18, 18), 0)
			local length, width = girth * between(1, 1.5), girth * between(0.28, 0.42)
			-- High against the trunk, its far end in the ground.
			block("Root", F.Bark, Vector3.new(width, width, length), out * CFrame.new(0, girth * 0.2, -girth * 0.3 - length / 2) * turned(-24, 0, between(-12, 12)))
		end
		for i = 1, 3 do
			local out = joint * turned(0, i * 120 + between(-25, 25), 0)
			local length = girth * between(1.3, 1.9)
			block("Branch", F.Bark, Vector3.new(girth * 0.3, girth * 0.3, length), out * CFrame.new(0, -girth * 0.2, -length * 0.45) * turned(24, 0, 0))
		end
		local crown = tree.Height - trunk
		block("Leaves", F.Leaves, Vector3.new(girth * 2.6, crown * 0.6, girth * 2.6), joint * CFrame.new(0, crown * 0.55, 0) * turned(0, 20, 0))
		for i = 1, 6 do
			local out = joint * turned(0, i * 60 + between(-20, 20), 0)
			local size = Vector3.new(girth * between(1.5, 2.3), crown * between(0.28, 0.45), girth * between(1.5, 2.3))
			block("Leaves", F.Leaves, size, out * CFrame.new(0, crown * between(0.08, 0.5), -girth * between(1.1, 1.8)) * turned(between(-8, 8), between(0, 90), between(-8, 8)))
		end
	end

	-- Further back: a trunk and three blocks of leaves, on the sides the camera
	-- can see.
	for _ = 1, F.FarTrees.Count do
		local angle, away = between(math.rad(-10), math.rad(190)), between(F.FarTrees.From, F.FarTrees.To)
		local height = between(F.FarTrees.MinHeight, F.FarTrees.MaxHeight)
		local girth = height * between(0.11, 0.16)
		local at = CFrame.new(math.cos(angle) * away, 0, -math.sin(angle) * away) * turned(between(-3, 3), between(0, 360), between(-3, 3))
		block("Trunk", F.Bark, Vector3.new(girth, height * 0.7, girth), at * CFrame.new(0, height * 0.35, 0))
		for i = 1, 3 do
			local width = girth * (4.4 - i * 0.9)
			block("Leaves", F.Leaves, Vector3.new(width, height * 0.2, width), at * CFrame.new(between(-1, 1), height * (0.42 + i * 0.16), between(-1, 1)) * turned(between(-6, 6), between(0, 90), between(-6, 6)))
		end
	end

	for _, rock in F.Rocks do
		block("Rock", F.Rock, rock.Size, CFrame.new(rock.Position + Vector3.new(0, rock.Size.Y * 0.3, 0)) * turned(between(-14, 14), between(0, 360), between(-14, 14)))
	end

	-- A leaning post with a pale pane between two slate slabs, and its light.
	local L = F.Lantern
	for _, place in F.Lanterns do
		local post = CFrame.new(place) * turned(between(-4, 4), between(0, 360), between(-4, 4))
		block("LanternPost", F.Bark, Vector3.new(0.45, L.PostHeight + 0.6, 0.45), post * CFrame.new(0, L.PostHeight / 2 - 0.3, 0))
		local top = post * CFrame.new(0, L.PostHeight, 0)
		block("LanternBase", F.Rock, Vector3.new(1, 0.2, 1), top * CFrame.new(0, 0.1, 0))
		local pane = SceneParts.part(model, "LanternPane", Vector3.new(0.6, 0.75, 0.6), CFrame.new(O) * top * CFrame.new(0, 0.55, 0), L.Pane, L.PaneMaterial)
		pane.CastShadow = false
		block("LanternCap", F.Rock, Vector3.new(1.1, 0.22, 1.1), top * CFrame.new(0, 1.02, 0)).CastShadow = false
		local light = Instance.new("PointLight")
		light.Color = L.LightColor
		light.Brightness = L.Brightness
		light.Range = L.Range
		light.Shadows = false
		light.Parent = pane
	end

	SceneParts.stand(model, O + F.Stand.Position, F.Stand.Facing)
	SceneParts.camera(model, O + F.Camera.Position, O + F.Camera.LookAt, F.CameraFieldOfView)
end

return ForestScene
