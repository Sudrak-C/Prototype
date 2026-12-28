--!nocheck
-- One Survivor in two places, for the sprint test: on their own screen and on the server, with
-- the real code of both (the keys, SurvivorMovement, Gun, items and levers; Sprint, Movement,
-- SurvivorMoves, Guns, Items), each with its own copy of the body. Between the two everything
-- takes half the ping, like Roblox: remotes and MoveDirection there, remotes, attributes and
-- WalkSpeed back. Imitated: the physics (a flat floor, boxes, gravity), clips that only know
-- whether they play, the lever's own code on the server, and what's only seen.

local roblox = require("@lune/roblox")
local Game = require("./game")
local CFrame, Vector3, Vector2 = Game.CFrame, roblox.Vector3, roblox.Vector2

-- Lune makes a new one every time it's asked, which never matches in a table. Always the same
-- here, like Roblox's.
local function remember(from, deeper)
	return setmetatable({}, { __index = function(known, name)
		local value = if deeper then remember(from[name]) else from[name]
		known[name] = value
		return value
	end })
end
local Enum = remember(roblox.Enum, true)

local Sides = { Enum = Enum }

local FLAT = Vector3.new(1, 0, 1)
local GRAVITY = 196.2
local DT = 1 / 60
local ISA = { Part = "BasePart", LinearVelocity = "Constraint" }

local function signal()
	local list = {}
	return {
		Connect = function(_, run)
			table.insert(list, run)
			return { Disconnect = function()
				local at = table.find(list, run)
				if at then
					table.remove(list, at)
				end
			end }
		end,
		fire = function(...)
			for _, run in table.clone(list) do
				run(...)
			end
		end,
	}
end

local nothing = setmetatable({}, { __index = function() return function() end end })

-- `sends(name, value)`: hears of every attribute that's set.
local function make(class, props, sends)
	local values, children, attributes, changed = { ClassName = class, Name = class }, {}, {}, {}
	local methods, object, parent = {}, {}, nil
	function methods:IsA(name)
		return class == name or ISA[class] == name
	end
	function methods:FindFirstChild(name)
		for _, child in children do
			if child.Name == name then
				return child
			end
		end
		return nil
	end
	methods.WaitForChild = methods.FindFirstChild
	function methods:FindFirstChildOfClass(name)
		for _, child in children do
			if child.ClassName == name then
				return child
			end
		end
		return nil
	end
	function methods:FindFirstAncestorOfClass()
		return nil
	end
	function methods:GetChildren()
		return table.clone(children)
	end
	methods.GetDescendants = methods.GetChildren
	function methods:IsDescendantOf()
		return true
	end
	function methods:GetAttribute(name)
		return attributes[name]
	end
	function methods:SetAttribute(name, value)
		if attributes[name] ~= value then
			attributes[name] = value
			if changed[name] then
				changed[name].fire()
			end
			if sends then
				sends(name, value)
			end
		end
	end
	function methods:GetAttributeChangedSignal(name)
		changed[name] = changed[name] or signal()
		return changed[name]
	end
	function methods:GetPivot()
		return object:FindFirstChild("HumanoidRootPart").CFrame
	end
	function methods:Destroy()
		object.Parent = nil
	end
	function methods.adopt(child)
		table.insert(children, child)
	end
	function methods.leave(child)
		local at = table.find(children, child)
		if at then
			table.remove(children, at)
		end
	end
	setmetatable(object, {
		__index = function(_, name)
			if name == "Parent" then
				return parent
			elseif name == "Position" and values.CFrame then
				return values.CFrame.Position
			end
			local value = values[name]
			return if value ~= nil then value else methods[name]
		end,
		__newindex = function(_, name, value)
			if name == "Parent" then
				if parent then
					parent.leave(object)
				end
				parent = value
				if value then
					value.adopt(object)
				end
			else
				values[name] = value
				if name == "WalkSpeed" and sends then
					sends("WalkSpeed", value) -- (Roblox sends a property only when the server sets it)
				end
			end
		end,
	})
	for name, value in props or {} do
		object[name] = value
	end
	return object
end

-- Where a ray enters a box, and the side it comes in at.
local function enter(box, origin, offset, grow)
	local near, far, normal = -math.huge, math.huge, nil
	for _, axis in { "X", "Y", "Z" } do
		local half = box.size[axis] / 2 + (grow or 0)
		local p, d = origin[axis] - box.at[axis], offset[axis]
		if math.abs(d) < 1e-9 then
			if math.abs(p) > half then
				return nil
			end
		else
			local one, two = (-half - p) / d, (half - p) / d
			if math.min(one, two) > near then
				near = math.min(one, two)
				normal = Vector3.new(if axis == "X" then -math.sign(d) else 0, if axis == "Y" then -math.sign(d) else 0, if axis == "Z" then -math.sign(d) else 0)
			end
			far = math.min(far, math.max(one, two))
		end
	end
	return if near <= far and near >= 0 and near <= 1 then near else nil, normal
end

-- `options`: ping (seconds, there and back), gun, item.
function Sides.new(options)
	local world = { clock = 100, boxes = { { at = Vector3.new(0, -5, 0), size = Vector3.new(1e5, 10, 1e5) } }, log = {}, cancels = 0 }
	local half = (options.ping or 0) / 2
	local later, mail = {}, {}
	-- In order, and never in the same moment as it was sent.
	local function send(run)
		table.insert(mail, { at = world.clock + half, run = run })
	end

	local function newSide(isClient)
		local side = { steps = {}, pre = signal(), heartbeat = signal(), render = signal() }
		local function reaches(name)
			return if isClient then nil else function(what, value)
				send(function()
					local other = world.client[name]
					if what == "WalkSpeed" then
						other.WalkSpeed = value
					else
						other:SetAttribute(what, value)
					end
				end)
			end
		end
		local game = Game.new()
		side.game = game
		side.char = make("Model", nil, reaches("char"))
		side.root = make("Part", { Name = "HumanoidRootPart", CFrame = CFrame.new(0, 3, 0), Size = Vector3.new(2, 2, 1), Anchored = false, CanCollide = true, AssemblyLinearVelocity = Vector3.zero, Parent = side.char })
		side.humanoid = make("Humanoid", {
			Health = 60, MaxHealth = 100, WalkSpeed = 16, JumpPower = 50, JumpHeight = 7.2,
			MoveDirection = Vector3.zero, FloorMaterial = Enum.Material.Concrete, StateChanged = signal(), Parent = side.char,
		}, reaches("humanoid"))
		side.humanoid.state = Enum.HumanoidStateType.Running
		side.humanoid.GetState = function(self) return self.state end
		side.humanoid.ChangeState = function(self, state) self.state = state end
		side.humanoid.SetStateEnabled = function() end
		local animator = make("Animator", { Parent = side.humanoid })
		side.tracks = {}
		animator.LoadAnimation = function(_, animation)
			local track = { Length = 1, IsPlaying = false, Speed = 1, TimePosition = 0, WeightTarget = 0 }
			function track:Play(_, _, speed)
				self.IsPlaying, self.Speed, self.TimePosition, self.WeightTarget = true, speed or 1, 0, 1
			end
			function track:Stop()
				self.IsPlaying, self.WeightTarget = false, 0
			end
			function track:AdjustSpeed(speed)
				self.Speed = speed
			end
			side.tracks[animation.Name] = track
			return track
		end
		side.player = make("Player", { Character = side.char, CharacterAdded = signal(), CharacterRemoving = signal(), Name = "Survivor" }, reaches("player"))

		local services = game.services
		services.Players = {
			LocalPlayer = if isClient then side.player else nil, PlayerAdded = signal(), PlayerRemoving = signal(),
			GetPlayers = function() return { side.player } end, GetPlayerFromCharacter = function() return side.player end,
		}
		services.RunService = {
			PreSimulation = side.pre, Heartbeat = side.heartbeat, RenderStepped = side.render,
			BindToRenderStep = function(_, name, _, run) table.insert(side.steps, { name = name, run = run }) end,
			UnbindFromRenderStep = function(_, name)
				for i, step in side.steps do
					if step.name == name then
						table.remove(side.steps, i)
						return
					end
				end
			end,
		}
		side.keys, side.actions = {}, {}
		side.input = {
			InputBegan = signal(), InputEnded = signal(), InputChanged = signal(), WindowFocusReleased = signal(), JumpRequest = signal(),
			PreferredInput = Enum.PreferredInput.KeyboardAndMouse,
			IsKeyDown = function(_, key) return side.keys[key] == true end,
			IsGamepadButtonDown = function() return false end,
			GetFocusedTextBox = function() return nil end,
		}
		services.UserInputService = side.input
		services.ContextActionService = {
			BindAction = function(_, name, run, _, ...) side.actions[name] = { run = run, keys = { ... } } end,
			BindActionAtPriority = function() end,
			UnbindAction = function(_, name) side.actions[name] = nil end,
			SetTitle = function() end,
		}
		services.TextChatService = { FindFirstChildOfClass = function() return nil end }
		services.ContentProvider = { PreloadAsync = function() end }
		services.CollectionService = { GetTagged = function() return if world.lever then { world.lever } else {} end, GetInstanceAddedSignal = signal, GetInstanceRemovedSignal = signal }
		side.remotes = {}
		for _, name in { "SprintRequest", "MoveRequest", "GunRequest", "GunAim", "GunShot", "ItemRequest", "LeverRequest", "Effects" } do
			local remote = { OnServerEvent = signal(), OnClientEvent = signal() }
			function remote:FireServer(...)
				local sent = table.pack(...)
				send(function()
					world.server.remotes[name].OnServerEvent.fire(world.server.player, table.unpack(sent, 1, sent.n))
				end)
			end
			function remote:FireClient(_, ...)
				local sent = table.pack(...)
				send(function()
					world.cancels += if sent[1] == "Cancel" then 1 else 0
					world.client.remotes[name].OnClientEvent.fire(table.unpack(sent, 1, sent.n))
				end)
			end
			remote.FireAllClients = function() end
			side.remotes[name] = remote
		end
		services.ReplicatedStorage.Remotes = { WaitForChild = function(_, name) return side.remotes[name] end }
		setmetatable(services.ReplicatedStorage.Remotes, { __index = side.remotes })
		services.ReplicatedStorage.GetAttribute = function() return nil end
		setmetatable(services.ReplicatedStorage, { __index = function(of, name)
			return if name == "Shared" then of:WaitForChild("Shared") else nil
		end })

		local function cast(origin, offset, grow)
			local best, normal, box = nil, nil, nil
			for _, other in world.boxes do
				local t, side_ = enter(other, origin, offset, grow)
				if t and (not best or t < best) then
					best, normal, box = t, side_, other
				end
			end
			return if best
				then { Position = origin + offset * best, Distance = offset.Magnitude * best, Normal = normal, Instance = { FindFirstAncestorOfClass = function() return nil end, box = box } }
				else nil
		end
		local G = game.globals
		G.Enum = Enum
		G.workspace = {
			Gravity = GRAVITY,
			CurrentCamera = { CameraType = Enum.CameraType.Custom, CFrame = CFrame.new(0, 6, 8), ViewportSize = Vector2.new(1920, 1080), FieldOfView = 70 },
			GetServerTimeNow = function() return world.clock end,
			Raycast = function(_, origin, offset) return cast(origin, offset) end,
			Spherecast = function(_, origin, radius, offset) return cast(origin, offset, radius) end,
		}
		G.Instance = { new = function(class) return make(class, { Size = Vector3.one, CFrame = CFrame.identity }) end }
		G.RaycastParams = { new = function() return {} end }
		G.PhysicalProperties = { new = function() return {} end }
		G.os = { clock = function() return world.clock end }
		G.task = {
			delay = function(seconds, run, ...) table.insert(later, { at = world.clock + seconds, run = run, with = { ... } }) end,
			spawn = function() end, defer = function() end, wait = function() end,
		}
		G.Random = { new = function() return { NextNumber = function() return 0.5 end } end }
		G.typeof = typeof
		G.print = function() end
		return side
	end
	world.server = newSide(false)
	world.client = newSide(true)
	local server, client = world.server, world.client

	-- The server.
	local R = server.game.replaced
	local isStunned = function(char) return char:GetAttribute("Stunned") == true end
	R["server/Combat/Status"] = { isStunned = isStunned, isBusy = function(char) return char:GetAttribute("Busy") == true end }
	R["server/CharacterService"] = { getDef = function() return { Role = "Survivor" } end }
	R["server/Commands"] = { register = function() end }
	R["server/Combat/PositionHistory"] = { of = function(_, part) return { part.Position } end }
	R["server/Combat/Damage"] = { apply = function(hit) return hit.amount end, onHit = function() end }
	R["server/Combat/Buffs"] = nothing
	R["server/Round/Pings"] = nothing
	R["shared/Targets"] = { list = function() return {} end, hittable = function() return {} end }
	R["shared/GunRay"] = { caster = function() return function() return nil end end, targets = function() return {} end }
	server.char:SetAttribute("BaseWalkSpeed", 16)
	server.char:SetAttribute("Role", "Survivor")
	server.char:SetAttribute("MoveState", "Walk")
	local Movement = server.game.load("server/Combat/Movement")
	world.Movement = Movement
	world.Sprint = server.game.load("server/Sprint")
	local ServerMoves, ServerGuns, ServerItems = server.game.load("server/Round/SurvivorMoves"), server.game.load("server/Round/Guns"), server.game.load("server/Round/Items")
	world.Sprint.init()
	ServerMoves.init()
	ServerGuns.init()
	ServerGuns.onShot = function() world.shotsTaken = (world.shotsTaken or 0) + 1 end
	ServerItems.init()
	ServerMoves.attach(server.player, server.char)
	ServerGuns.give(server.player, server.char, { options.gun or "Warden", "Mule" })
	for _, item in server.game.load("shared/ArmoryConfig").Items do
		if item.Id == (options.item or "Bandage") then
			world.item = item
			ServerItems.give(server.player, server.char, { item }, {})
		end
	end
	-- Round/Levers holds them the same way.
	local unlock = nil
	server.remotes.LeverRequest.OnServerEvent:Connect(function(player, kind)
		if kind == "Pull" and not unlock then
			unlock = Movement.lock(server.char, 1e6)
			player:SetAttribute("PullingLever", "Lever1")
		elseif kind == "Release" and unlock then
			unlock()
			unlock = nil
			player:SetAttribute("PullingLever", nil)
		end
	end)

	-- The client.
	R = client.game.replaced
	R["shared/CharacterRegistry"] = { get = function() return { Role = "Survivor" } end }
	R["shared/Targets"] = { list = function() return {} end, hittable = function() return {} end }
	R["shared/GunRay"] = { caster = function() return function() return nil end end, targets = function() return {} end, passes = function() return false end }
	R["client/AnimationPreload"] = { isReady = function() return true end }
	R["client/CameraLock"] = setmetatable({
		isLocked = function() return true end, isFacingCamera = function() return true end, cameraLook = function() return Vector3.new(0, 0, -1) end,
	}, { __index = nothing })
	R["client/CameraShake"] = { steady = function(camera) return camera.CFrame end, punch = function() end }
	for _, name in { "HitFeedback", "PlayerCamera", "SoundPool", "Gun/Effects", "Gun/Crosshair", "Round/LeverView", "Survivor/Slots" } do
		R["client/" .. name] = setmetatable({}, { __index = nothing })
	end
	local held = nil
	R["client/Gun/View"] = {
		init = function() end, shot = function() end, click = function() end, muzzle = function() return nil end, aimOf = function() return 0, 0 end,
		gunOf = function() return held end,
		hold = function(_, gun) held = gun return true end,
	}
	R["client/Round/HeliView"] = { near = function() return nil end }
	R["client/Round/State"] = { phase = function() return "Match" end, role = function() return "Survivor" end }
	R["client/Survivor/ItemInfo"] = { get = function(id) return if id then world.item else nil end }

	local SprintInput, Moves = client.game.load("client/SprintInput"), client.game.load("client/SurvivorMovement")
	local Gun, ItemInput, LeverInput = client.game.load("client/Gun"), client.game.load("client/Survivor/ItemInput"), client.game.load("client/Round/LeverInput")
	world.Moves, world.LocalState, world.Gun = Moves, client.game.load("client/LocalState"), Gun
	world.Config, world.GunConfig = client.game.load("shared/SurvivorMovementConfig"), client.game.load("shared/GunConfig")
	SprintInput.init()
	Moves.init()
	Gun.init()
	ItemInput.init(client.remotes.ItemRequest)
	LeverInput.init()
	client.render:Connect(LeverInput.update)
	client.render:Connect(ItemInput.update)
	client.pre:Connect(Moves.step)
	while mail[1] do -- what's there already when the body arrives
		table.remove(mail, 1).run()
	end
	Moves.start(client.char, client.humanoid, client.root)

	-- Roblox's Humanoid, roughly: walks at WalkSpeed on the floor, falls off it.
	local wish = Vector3.zero
	local function physics()
		local root, humanoid = client.root, client.humanoid
		local velocity, mover = root.AssemblyLinearVelocity, nil
		for _, child in root:GetChildren() do
			mover = if child.ClassName == "LinearVelocity" then child else mover
		end
		local onFloor = humanoid.FloorMaterial ~= Enum.Material.Air
		if mover then
			local lifts = mover.MaxAxesForce == nil or mover.MaxAxesForce.Y > 0
			velocity = if lifts then mover.VectorVelocity else mover.VectorVelocity * FLAT + Vector3.new(0, velocity.Y, 0)
		else
			velocity = humanoid.MoveDirection * humanoid.WalkSpeed + Vector3.new(0, velocity.Y, 0)
		end
		if not onFloor and not mover then
			velocity -= Vector3.new(0, GRAVITY * DT, 0)
		end
		local at = root.Position + velocity * DT
		local floor = -math.huge
		for _, box in world.boxes do
			local top = box.at + box.size / 2
			if math.abs(at.X - box.at.X) < box.size.X / 2 + 0.5 and math.abs(at.Z - box.at.Z) < box.size.Z / 2 + 0.5 and top.Y <= at.Y - 1.5 then
				floor = math.max(floor, top.Y)
			end
		end
		local lands = at.Y - 3 <= floor + 0.06 and velocity.Y <= 0.01
		if lands then
			at = Vector3.new(at.X, floor + 3, at.Z)
			velocity *= FLAT
		end
		root.CFrame, root.AssemblyLinearVelocity = CFrame.new(at), velocity
		humanoid.FloorMaterial = if lands then Enum.Material.Concrete else Enum.Material.Air
		local was = humanoid.state
		if lands and not onFloor then
			humanoid.StateChanged.fire(was, Enum.HumanoidStateType.Landed)
			humanoid.state = Enum.HumanoidStateType.Running
		elseif not lands and was == Enum.HumanoidStateType.Running then
			humanoid.state = Enum.HumanoidStateType.Freefall
			humanoid.StateChanged.fire(was, humanoid.state)
		end
	end
	function world.jump()
		client.humanoid.state = Enum.HumanoidStateType.Jumping
		client.humanoid.StateChanged.fire(Enum.HumanoidStateType.Running, client.humanoid.state)
		client.root.AssemblyLinearVelocity += Vector3.new(0, 50, 0)
		client.humanoid.FloorMaterial = Enum.Material.Air
	end

	function world.key(code, down)
		client.keys[code] = down
		local input = { UserInputType = Enum.UserInputType.Keyboard, KeyCode = code }
		local state = if down then Enum.UserInputState.Begin else Enum.UserInputState.End
		for _, action in table.clone(client.actions) do
			if table.find(action.keys, code) then
				action.run("", state, input)
			end
		end
		client.input[if down then "InputBegan" else "InputEnded"].fire(input, false)
	end
	function world.tap(code)
		world.key(code, true)
		world.key(code, false)
	end
	function world.mouse(button, down)
		client.input[if down then "InputBegan" else "InputEnded"].fire({ UserInputType = button, KeyCode = Enum.KeyCode.Unknown }, false)
	end
	function world.shift(down)
		world.key(Enum.KeyCode.LeftShift, down)
	end
	function world.walk(way)
		wish = way or Vector3.zero
	end
	function world.box(at, size)
		local box = { at = at, size = size }
		table.insert(world.boxes, box)
		return box
	end

	-- One frame of both, in Roblox's order. The keys were pressed before it.
	function world.frame()
		world.clock += DT
		while mail[1] and mail[1].at < world.clock - 1e-6 do
			table.remove(mail, 1).run()
		end
		for i = #later, 1, -1 do
			if later[i].at <= world.clock then
				local job = table.remove(later, i)
				job.run(table.unpack(job.with))
			end
		end
		client.humanoid.MoveDirection = wish
		client.render.fire(DT)
		for _, step in table.clone(client.steps) do
			step.run(DT)
		end
		client.pre.fire(DT)
		-- What's on the screen in this frame.
		local loop = nil
		for _, name in { "Sprint", "Walk", "Idle", "Fall", "CrouchWalk", "CrouchIdle", "Crawl", "CrawlIdle" } do
			loop = loop or (if client.tracks[name].IsPlaying then name else nil)
		end
		world.now = { speed = client.humanoid.WalkSpeed, state = Moves.state(), lean = Moves.leanState(), clip = loop }
		physics()
		client.heartbeat.fire(DT)
		local place, moves, floor = client.root.CFrame, client.humanoid.MoveDirection, client.humanoid.FloorMaterial
		local velocity = client.root.AssemblyLinearVelocity
		send(function()
			server.root.CFrame, server.root.AssemblyLinearVelocity = place, velocity
			server.humanoid.MoveDirection, server.humanoid.FloorMaterial = moves, floor
		end)
		server.heartbeat.fire(DT)
	end
	function world.frames(count)
		for _ = 1, count do
			world.frame()
		end
	end
	return world
end

return Sides
