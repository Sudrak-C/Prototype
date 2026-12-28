--!nocheck
-- A small Roblox for the shots test: one Survivor with a gun, walls and a Hunter, and all
-- of the real code between the mouse and the damage: CameraLock, PlayerCamera, CameraShake,
-- Gun, View, Pose, Crosshair, GunRay on the client, Round/Guns on the server. Only Roblox's
-- own parts are imitated: its camera script, the joints, ray casts and the remotes (which
-- arrive at once).

local roblox = require("@lune/roblox")
local Game = require("./game")
local Body = require("./body")
local GUNS = require("./guns")
local CFrame, Vector3, Vector2, Enum = Game.CFrame, roblox.Vector3, roblox.Vector2, roblox.Enum

local World = {}

local KINDS = { Part = "BasePart", Motor6D = "Motor6D" }

local function signal()
	local list = {}
	return {
		Connect = function(_, run)
			table.insert(list, run)
			return {
				Disconnect = function()
					local at = table.find(list, run)
					if at then
						table.remove(list, at)
					end
				end,
			}
		end,
		fire = function(...)
			for _, run in table.clone(list) do
				run(...)
			end
		end,
	}
end

-- A plain table that behaves like an instance, as far as the code asks.
local function make(class, props)
	local self = { ClassName = class, Name = class, children = {}, attributes = {}, changed = {} }
	local methods = {}
	function methods:IsA(name)
		return class == name or KINDS[class] == name
	end
	function methods:FindFirstChild(name)
		for _, child in self.children do
			if child.Name == name then
				return child
			end
		end
		return nil
	end
	function methods:WaitForChild(name)
		return self:FindFirstChild(name)
	end
	function methods:FindFirstChildOfClass(name)
		for _, child in self.children do
			if child.ClassName == name then
				return child
			end
		end
		return nil
	end
	function methods:GetChildren()
		return self.children
	end
	function methods:GetDescendants()
		return self.children
	end
	function methods:IsDescendantOf()
		return true
	end
	function methods:GetAttribute(name)
		return self.attributes[name]
	end
	function methods:SetAttribute(name, value)
		self.attributes[name] = value
	end
	function methods:GetAttributeChangedSignal()
		return signal()
	end
	function methods:GetPropertyChangedSignal()
		return signal()
	end
	function methods:PivotTo(place)
		if self.PrimaryPart then
			self.PrimaryPart.CFrame = place
		end
	end
	function methods:GetPivot()
		return self.PrimaryPart.CFrame
	end
	function methods:Clone()
		return make(class)
	end
	function methods:Destroy() end
	function methods:Emit(count) -- (kept, so that a test can count them)
		self.emitted = (self.emitted or 0) + count
	end
	methods.Activated = signal()
	local parent = nil
	local object = setmetatable({}, {
		__index = function(_, name)
			if name == "Parent" then
				return parent
			elseif name == "Position" and self.CFrame then
				return self.CFrame.Position
			end
			local value = self[name]
			return if value ~= nil then value else methods[name]
		end,
		__newindex = function(of, name, value)
			if name == "Parent" then
				parent = value
				if value then
					table.insert(value.children, of)
				end
			else
				self[name] = value
			end
		end,
	})
	for name, value in props or {} do
		object[name] = value
	end
	return object
end
World.make = make

local function slab(p, d, half, near, far)
	if math.abs(d) < 1e-9 then
		return if math.abs(p) > half then math.huge else near, far
	end
	local one, two = (-half - p) / d, (half - p) / d
	return math.max(near, math.min(one, two)), math.min(far, math.max(one, two))
end

-- How far along `offset` (0 to 1) a box is entered; from inside it isn't, like Roblox's.
local function enter(box, origin, offset, grow)
	local from, way = box.frame:PointToObjectSpace(origin), box.frame:VectorToObjectSpace(offset)
	local half = box.size / 2 + Vector3.one * (grow or 0)
	local near, far = slab(from.X, way.X, half.X, -math.huge, math.huge)
	near, far = slab(from.Y, way.Y, half.Y, near, far)
	near, far = slab(from.Z, way.Z, half.Z, near, far)
	return if near <= far and near >= 0 and near <= 1 then near else nil
end

-- A Random like Roblox's: the same seed, the same numbers.
local function seeded(seed)
	local state = (seed * 2654435761 + 1013904223) % 2 ^ 32
	return {
		NextNumber = function()
			state = bit32.bxor(state, bit32.lshift(state, 13))
			state = bit32.bxor(state, bit32.rshift(state, 17))
			state = bit32.bxor(state, bit32.lshift(state, 5))
			return state / 2 ^ 32
		end,
	}
end

-- `options`: spread = the pellets really spread (else all go through the middle);
-- effects = the real client/Gun/Effects; others = how far away other players stand.
function World.new(gunId, options)
	options = options or {}
	local game = Game.new()
	local world = { walls = {}, clock = 100, game = game, sent = {}, landed = {}, told = {}, hits = {}, sounds = {}, paused = 0, damage = 0, headshots = 0, ends = nil }

	-- The place.
	local workspace = { children = {} }
	function workspace:GetServerTimeNow()
		return world.clock
	end
	local function first(origin, offset, grow)
		local best, wall = nil, nil
		for _, box in world.walls do
			local t = enter(box, origin, offset, grow)
			if t and (not best or t < best) then
				best, wall = t, box
			end
		end
		return if wall
			then { Position = origin + offset * best, Distance = offset.Magnitude * best, Instance = wall }
			else nil
	end
	world.cast = first
	function workspace:Raycast(origin, offset)
		return first(origin, offset)
	end
	function workspace:Spherecast(origin, radius, offset)
		return first(origin, offset, radius)
	end
	local camera = { CameraType = Enum.CameraType.Custom, CFrame = CFrame.identity, Focus = CFrame.identity, FieldOfView = 70 }
	camera.ViewportSize = Vector2.new(1920, 1080)
	workspace.CurrentCamera = camera
	world.camera = camera

	-- The Survivor: joints as a clip has them.
	local function rig(place)
		local char = make("Model")
		local root = make("Part", { Name = "HumanoidRootPart", CFrame = place, Size = Vector3.new(2, 2, 1), Transparency = 1, AssemblyLinearVelocity = Vector3.zero, Parent = char })
		local torso = make("Part", { Name = "Torso", CFrame = place, Size = Vector3.new(2, 2, 1), Transparency = 0, Parent = char })
		char.PrimaryPart = root
		local humanoid = make("Humanoid", { Health = 100, Sit = false, PlatformStand = false, CameraOffset = Vector3.zero, MoveDirection = Vector3.zero, FloorMaterial = Enum.Material.Concrete, Parent = char })
		return char, root, torso, humanoid
	end
	local char, root, torso, humanoid = rig(CFrame.new(0, 3, 0))
	char:SetAttribute("MoveState", "Walk")
	world.char, world.root, world.torso, world.humanoid = char, root, torso, humanoid
	local names = { root = "RootJoint", neck = "Neck", rightArm = "Right Shoulder", leftArm = "Left Shoulder", rightLeg = "Right Hip", leftLeg = "Left Hip" }
	local joints = {}
	for name, title in names do
		local parent = if name == "root" then root else torso
		joints[name] = make("Motor6D", { Name = title, C0 = Body.REST[name][1], C1 = Body.REST[name][2], Transform = CFrame.identity, Parent = parent })
	end
	world.joints = joints

	-- A Hunter-sized body to hit.
	local hunter, hunterRoot, hunterTorso = rig(CFrame.new(0, 3, -500))
	hunter:SetAttribute("Role", "Hunter")
	local head = make("Part", { Name = "Head", CFrame = CFrame.new(0, 4.5, -500), Size = Vector3.new(1.2, 1.2, 1.2), Transparency = 0, Parent = hunter })
	function world.placeHunter(at)
		hunterRoot.CFrame, hunterTorso.CFrame, head.CFrame = at, at, at * CFrame.new(0, 1.5, 0)
	end
	local everyone = { { model = hunter, humanoid = hunter:FindFirstChildOfClass("Humanoid"), root = hunterRoot } }
	world.hunter = hunterRoot

	local player = make("Player", { Character = char, CharacterAdded = signal(), CharacterRemoving = signal(), CameraMinZoomDistance = 0.5, CameraMaxZoomDistance = 128, UserId = 1 })
	make("PlayerGui", { Name = "PlayerGui", Parent = player })
	player:SetAttribute("Gun1", gunId)

	world.players = { player }
	for _, distance in options.others or {} do
		local body = rig(CFrame.new(distance, 3, 0))
		table.insert(world.players, make("Player", { Character = body, CharacterAdded = signal(), CharacterRemoving = signal() }))
	end

	-- Services.
	local steps, pre, heartbeat = {}, signal(), signal()
	local input = { InputBegan = signal(), InputEnded = signal(), InputChanged = signal(), TouchPinch = signal(), WindowFocusReleased = signal(), PreferredInput = Enum.PreferredInput.KeyboardAndMouse }
	function input:GetPropertyChangedSignal()
		return signal()
	end
	local services = game.services
	services.Players = { LocalPlayer = player, PlayerAdded = signal(), PlayerRemoving = signal(), GetPlayers = function() return world.players end, GetPlayerFromCharacter = function() return player end }
	services.UserInputService = input
	services.GuiService = { MenuIsOpen = false, SelectedObject = nil, ReducedMotionEnabled = false }
	services.TextChatService = {}
	services.CollectionService = { GetTagged = function() return {} end, GetInstanceAddedSignal = signal, GetInstanceRemovedSignal = signal }
	services.ContextActionService = { UnbindAction = function() end, BindAction = function() end }
	services.TweenService = {
		-- Unity's, like Roblox's.
		SmoothDamp = function(_, from, to, velocity, time, most, dt)
			local omega = 2 / math.max(time, 0.0001)
			local x = omega * dt
			local e = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
			local change = math.clamp(from - to, -most * time, most * time)
			local temp = (velocity + omega * change) * dt
			return from - change + (change + temp) * e, (velocity - omega * temp) * e
		end,
	}
	services.RunService = {
		PreSimulation = pre,
		Heartbeat = { Connect = heartbeat.Connect, Wait = function() end, fire = heartbeat.fire },
		BindToRenderStep = function(_, name, at, run)
			table.insert(steps, { name = name, at = at, run = run, order = #steps })
			table.sort(steps, function(a, b)
				return if a.at == b.at then a.order < b.order else a.at < b.at
			end)
		end,
		UnbindFromRenderStep = function(_, name)
			for i, step in steps do
				if step.name == name then
					table.remove(steps, i)
					return
				end
			end
		end,
	}
	local remotes = {}
	local request = { OnClientEvent = signal(), OnServerEvent = signal() }
	function request:FireServer(kind, ...)
		if kind == "Fire" then
			world.last = { ... }
		end
		request.OnServerEvent.fire(player, kind, ...)
	end
	function request:FireClient(_, ...)
		request.OnClientEvent.fire(...)
	end
	local aimRemote = { OnServerEvent = signal() }
	function aimRemote:FireServer(...)
		aimRemote.OnServerEvent.fire(player, ...)
	end
	remotes.GunRequest, remotes.GunAim, remotes.GunShot = request, aimRemote, {
		OnClientEvent = signal(),
		FireClient = function(_, to, _, data)
			table.insert(world.told, { to = to, data = data })
		end,
	}
	services.ReplicatedStorage.Remotes = { WaitForChild = function(_, name) return remotes[name] end }
	services.ReplicatedStorage.Shared = nil
	services.ReplicatedStorage.GetAttribute = function() return nil end
	setmetatable(services.ReplicatedStorage, { __index = function(of, name)
		return if name == "Shared" then of:WaitForChild("Shared") else nil
	end })

	-- Globals.
	local G = game.globals
	G.workspace = workspace
	G.Instance = { new = function(class) return make(class, { AbsoluteSize = Vector2.new(1920, 1080), Enabled = false }) end }
	G.RaycastParams = { new = function() return {} end }
	G.os = { clock = function() return world.clock end }
	G.task = { spawn = function(run, ...) if type(run) == "function" then coroutine.wrap(run)(...) end end, delay = function() end, wait = function() end, defer = function() end }
	G.Random = { new = function() return { NextNumber = function() return 0 end } end } -- the middle of the spread
	if options.spread then
		G.Random = { new = seeded }
	end
	G.typeof = typeof

	-- What isn't part of a shot.
	local nothing = setmetatable({}, { __index = function() return function() end end })
	local R = game.replaced
	R["shared/CharacterRegistry"] = { get = function() return { Role = "Survivor" } end, find = function() return nil end }
	R["shared/Targets"] = {
		hittable = function() return everyone end,
		list = function() return everyone end,
	}
	R["shared/MoveRules"] = { ATTRIBUTE = "MoveState", isSurvivorBody = function() return true end, isBlocked = function() return false end }
	R["shared/GunModel"] = {
		make = function(gun)
			local model = make("Model")
			local part = make("Part", { Name = "Root", CFrame = CFrame.identity, Parent = model })
			model.PrimaryPart = part
			world.gunRoot = part
			return model
		end,
		joint = function(model, name)
			local gun = world.gun
			local known, scale = GUNS[gun.Id], gun.Scale
			local at = if name == "Mag" then known.mag elseif name == "Bolt" then known.bolt elseif known.pump then known.left else nil
			if not at then
				return nil
			end
			local frame = CFrame.new(at * scale)
			local part = make("Part", { Name = name, CFrame = frame, Size = Vector3.new(0.2, (known.magHeight or 0.2) * scale, 0.2), Parent = model })
			world[name] = make("Motor6D", { Name = name, C0 = frame, Part1 = part, Transform = CFrame.identity, Parent = model.PrimaryPart })
			return world[name]
		end,
		point = function(_, name)
			local gun = world.gun
			local known = GUNS[gun.Id]
			return (if name == "Muzzle" then known.muzzle elseif name == "LeftGrip" then known.left else Vector3.zero) * gun.Scale
		end,
	}
	world.state = "Walk"
	R["client/Armory/WorldStage"] = { isOpen = function() return false end }
	R["client/Gun/AimScreen"] = { set = function() end }
	R["client/Lean"] = { tiltOf = function() return world.lean or CFrame.identity end }
	R["client/HitFeedback"] = {}
	R["client/SoundPool"] = nothing
	-- (With world.state = "Sprint" the key is held: aiming and firing stop it meanwhile.)
	local kept = false
	R["client/SprintInput"] = {
		hold = function(on)
			world.paused += if on and not kept then 1 else 0
			kept = on
			char:SetAttribute("SprintMultiplier", if world.state == "Sprint" and not on then 1.5 else nil)
		end,
		presses = function() return 0 end,
	}
	R["client/SurvivorMovement"] = { canSprint = function() return false end, state = function() return if world.state == "Sprint" and kept then "Walk" else world.state end, isLyingStill = function() return world.state == "Crawl" end }
	R["client/Gun/Effects"] = {
		detail = function() return 2 end,
		ends = function(from, ends, onBody)
			world.ends, world.onBody, world.shownFrom = ends, onBody, from
		end,
		barrel = function() return nil end,
		sound = function(id)
			table.insert(world.sounds, { id = id, at = world.clock })
		end,
		shotSound = function() end, casing = function() end, flinch = function() end, clear = function() end, smoke = function() end, flash = function() end,
	}
	if options.effects then
		R["client/Gun/Effects"] = nil
		R["client/VfxPool"] = { pick = function(names) return { Id = names[1], Fill = 1 } end }
		workspace.BulkMoveTo = function() end
		workspace.Gravity = 196
	end
	local LocalState = { heldWeapon = nil, menuOpen = false, shotsWaiting = 0 }
	LocalState.character = function() return char, humanoid, root end
	LocalState.isTyping = function() return false end
	R["client/LocalState"] = LocalState
	R["server/Combat/Movement"] = nothing
	R["server/Combat/PositionHistory"] = { of = function(_, part) return { part.Position } end }
	R["server/Combat/Damage"] = {
		apply = function(hit)
			world.damage += hit.amount
			table.insert(world.hits, hit)
			world.headshots += if hit.feedback.Headshot then 1 else 0
			return hit.amount
		end,
	}

	local Config = game.load("shared/GunConfig")
	world.Config = Config
	for _, gun in Config.Guns do
		if gun.Id == gunId then
			world.gun = gun
		end
	end

	-- Roblox's camera script: orbits the head, comes closer before a wall, and turns with
	-- the mouse (world.look, once).
	table.insert(steps, { name = "roblox", at = Enum.RenderPriority.Camera.Value, order = -1, run = function()
		local look = world.look or camera.CFrame.LookVector
		world.look = nil
		local focus = root.CFrame * (Vector3.new(0, 1.5, 0) + humanoid.CameraOffset)
		local distance = math.clamp(world.zoom or 12.5, player.CameraMinZoomDistance, player.CameraMaxZoomDistance)
		local wall = first(focus, look * -distance)
		if wall then
			distance = math.max(wall.Distance - 0.2, 0.3)
		end
		camera.Focus = CFrame.new(focus)
		camera.CFrame = CFrame.lookAlong(focus - look * distance, look)
	end })

	local Server = game.load("server/Round/Guns")
	Server.onShot = function(_, _, landed)
		world.landed = landed
	end
	Server.init()
	local CameraLock = game.load("client/CameraLock")
	local PlayerCamera = game.load("client/PlayerCamera")
	local Gun = game.load("client/Gun")
	world.Gun, world.CameraLock, world.Crosshair = Gun, CameraLock, game.load("client/Gun/Crosshair")
	world.CameraShake = game.load("client/CameraShake")
	PlayerCamera.init()
	CameraLock.init()
	Gun.init()
	Server.give(player, char, { gunId })
	LocalState.heldWeapon = 1
	LocalState.onWeapon()
	request:FireServer("Equip", 1)

	-- One frame, in Roblox's order.
	function world.frame(dt)
		dt = dt or 1 / 60
		world.clock += dt
		for _, step in table.clone(steps) do
			step.run(dt)
		end
		world.seen = { camera = camera.CFrame, fov = camera.FieldOfView } -- what's on the screen
		pre.fire(dt)
		local align = root:FindFirstChild("Facing")
		if align and align.Enabled then
			root.CFrame = align.CFrame.Rotation + root.CFrame.Position
		end
		torso.CFrame = root.CFrame * joints.root.C0 * joints.root.Transform * joints.root.C1:Inverse()
		local holder = world.gunRoot and world.gunRoot:FindFirstChild("GunJoint")
		if holder then
			world.gunRoot.CFrame = torso.CFrame * holder.Transform
		end
		heartbeat.fire(dt)
	end
	function world.frames(count)
		for _ = 1, count do
			world.frame()
		end
	end
	-- Until everything that eases has arrived, in longer frames.
	function world.settle()
		for _ = 1, 20 do
			world.frame(1 / 30)
		end
	end
	-- Buttons and the wheel.
	function world.press(button, down)
		local event = if down then input.InputBegan else input.InputEnded
		event.fire({ UserInputType = button, KeyCode = Enum.KeyCode.Unknown }, false)
	end
	function world.key(code)
		for _, event in { input.InputBegan, input.InputEnded } do
			event.fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = code }, false)
		end
	end
	function world.aim(on)
		world.press(Enum.UserInputType.MouseButton2, on)
	end
	function world.click()
		world.press(Enum.UserInputType.MouseButton1, true)
		world.frame()
		world.press(Enum.UserInputType.MouseButton1, false)
	end
	function world.wheel(notches)
		for _ = 1, math.abs(notches) do
			input.InputChanged.fire({ UserInputType = Enum.UserInputType.MouseWheel, Position = Vector3.new(0, 0, math.sign(notches)) }, false)
		end
	end
	function world.refill()
		Server.refill(player)
	end
	function world.wall(place, size)
		local box = { frame = place, size = size }
		table.insert(world.walls, box)
		return box
	end
	-- Where the parts of our own body are.
	function world.parts()
		local function place(name)
			return torso.CFrame * joints[name].C0 * joints[name].Transform * joints[name].C1:Inverse()
		end
		return { torso = torso.CFrame, head = place("neck"), rightArm = place("rightArm"), leftArm = place("leftArm"), gun = world.gunRoot.CFrame }
	end
	return world
end

return World
