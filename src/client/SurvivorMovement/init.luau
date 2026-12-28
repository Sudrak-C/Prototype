--!strict
-- The Survivor's own movement: crouch, crawl, slide, vault, wall run and the jumps out
-- of them. client/Round starts it with every Survivor body (the ones with the attribute
-- MoveState) on that player's own client, in and out of rounds, and for nobody else.
-- A move starts here at once and is reported to the server (Round/SurvivorMoves),
-- which can cancel it. Numbers, keys and clips: shared/SurvivorMovementConfig.
--   Posture      crouch and crawl
--   Probe        finds ledges and walls
--   Moves        the physics of each move
--   Locomotion   the animations in between, played by Anims
-- The lean is client/Lean, because it's for everyone's Survivor.
--
-- For guns: SurvivorMovement.state() (SURVIVOR_MOVEMENT.md).

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SurvivorMovementConfig"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local CameraLock = require(script.Parent.CameraLock)
local LocalState = require(script.Parent.LocalState)
local Anims = require(script.Anims)
local Locomotion = require(script.Locomotion)
local Moves = require(script.Moves)
local Posture = require(script.Posture)
local Probe = require(script.Probe)

local SurvivorMovement = {}

local CROUCH_ACTION, CRAWL_ACTION = "SurvivorCrouch", "SurvivorCrawl"
local TOUCH_JUMP_GAP = 0.2 -- a held touch button keeps asking to jump
local FLAT = Vector3.new(1, 0, 1)

local player = Players.LocalPlayer
local remote: RemoteEvent

-- All for the body it was started with.
local body: Moves.Body? = nil
local locomotion: Locomotion.Locomotion? = nil
local posture: Posture.Posture? = nil
local connections: { RBXScriptConnection } = {}
local move: Moves.Move? = nil
local moveId = 0
local readyAt: { [string]: number } = {}
local jumpLockedUntil = 0
local jumpAllowed = true
local leftGroundAt = 0
local inAir = false
local used: { MoveRules.Wall } = {} -- run along since the last landing
local wallJumps = 0
-- Stamina the server hasn't taken off the bar yet.
local owed, owedUntil = 0, 0
local touchJumpAt = 0
-- In the air after a jump, until they land or another move begins, and whether that was out
-- of a sprint. A slide jump counts as one.
local jumped, leapt = false, false
local JUMPS = { [Enum.HumanoidStateType.Jumping] = true, [Enum.HumanoidStateType.Freefall] = true }

local function isBlocked(b: Moves.Body): boolean
	return LocalState.usingItem or MoveRules.isBlocked(player, b.char)
end

local function postureNow(): MoveRules.Posture
	return if posture then posture:now() else "Stand"
end

local function isSprinting(b: Moves.Body): boolean
	return MoveRules.isSprinting(b.char, b.humanoid) and postureNow() == "Stand"
end

-- What they're doing now, a moment ahead of the attribute MoveState on their
-- character. "Blocked" also without a Survivor body.
function SurvivorMovement.state(): MoveRules.State
	local b = body
	if not b then
		return "Blocked"
	end
	return MoveRules.stateOf(isBlocked(b), if move then move.name else nil, postureNow(), isSprinting(b))
end

-- The same for the lean, which also stops for a slide jump.
function SurvivorMovement.leanState(): string
	return if move and move.name == "SlideJump" then "Leap" else SurvivorMovement.state()
end

-- In the air after a jump out of a sprint, or a slide jump: nothing keeps both hands on a
-- gun. `any`: after any jump.
function SurvivorMovement.isLeaping(any: boolean?): boolean
	return if any then jumped else leapt
end

-- False under something too low to stand up. Using an item stands them up at once.
function SurvivorMovement.hasRoomToStand(): boolean
	return posture == nil or posture:hasRoomToStand()
end

-- In a crawl: lying still, and not on the way down or up. A gun can only be used then.
function SurvivorMovement.isLyingStill(): boolean
	local b, p = body, posture
	return b ~= nil
		and p ~= nil
		and p.going == nil
		and p:now() == "Crawl"
		and b.humanoid.MoveDirection.Magnitude < 0.1
end

local function canStart(name: string): boolean
	local settings = (Config :: any)[name]
	if not settings.Enabled or os.clock() < (readyAt[name] or 0) then
		return false
	end
	local left = ((player:GetAttribute("Stamina") :: number?) or 0) - (if os.clock() < owedUntil then owed else 0)
	return settings.Cost == 0 or (left >= settings.Cost and player:GetAttribute("Exhausted") ~= true)
end

-- `cut`: something stopped it halfway.
local function endMove(b: Moves.Body, cut: boolean)
	local current = move
	if not current then
		return
	end
	move = nil
	current.stop()
	b.align.Enabled = false
	CameraLock.setBodyFree(false)
	remote:FireServer("End", moveId)
	-- What's left of the speed, unless something else is pushing now.
	if cut and not b.root.Anchored and not b.root:FindFirstChild("Knockback") then
		local velocity = b.root.AssemblyLinearVelocity
		local flat = velocity * FLAT
		if flat.Magnitude > b.humanoid.WalkSpeed then
			flat = flat.Unit * b.humanoid.WalkSpeed
		end
		b.root.AssemblyLinearVelocity = flat + Vector3.new(0, math.min(velocity.Y, 0), 0)
	end
end

local function lockJump(seconds: number)
	jumpLockedUntil = math.max(jumpLockedUntil, os.clock() + seconds)
end

-- Nothing going on that keeps another move from starting.
local function isFree(): boolean
	return move == nil or move.open == true
end

-- After canStart(). `wall` is the proof the server wants for moves on a wall.
local function run(name: string, start: () -> Moves.Move, wall: RaycastResult?)
	local b, l = body, locomotion
	if not (b and l) then
		return
	end
	endMove(b, false)
	local settings = (Config :: any)[name]
	moveId += 1
	if wall then
		remote:FireServer("Start", moveId, name, wall.Position, wall.Normal)
	else
		remote:FireServer("Start", moveId, name)
	end
	if settings.Cost > 0 then
		owed = (if os.clock() < owedUntil then owed else 0) + settings.Cost
		owedUntil = os.clock() + Config.AnswerTime
	end
	readyAt[name] = os.clock() + (settings.Cooldown or 0)
	lockJump(settings.JumpLock or 0)
	if posture then
		posture:drop(true) -- the server stands them up with it
	end

	jumped = name == "SlideJump"
	leapt = jumped
	l:onMove()
	local new = start()
	move = new
	if new.free then
		CameraLock.setBodyFree(true)
	end
	b.align.Enabled = new.free
end

local function trySlide(b: Moves.Body)
	local direction = b.humanoid.MoveDirection * FLAT
	if isFree() and Probe.isGrounded(b) and direction.Magnitude > 0.1 and canStart("Slide") then
		run("Slide", function()
			return Moves.slide(b, direction.Unit)
		end)
	end
end

local function tryVault(b: Moves.Body)
	if canStart("Vault") then
		local kind, top = Probe.vault(b)
		if kind then
			run("Vault", function()
				return Moves.vault(b, kind, top)
			end)
		end
	end
end

local function tryWallRun(b: Moves.Body)
	if not inAir or not canStart("WallRun") then
		return
	end
	local side, hit, along = Probe.wallRun(b)
	local wall = if hit then Probe.asWall(hit) else nil
	if not (side and hit and along and wall) or MoveRules.isUsed(wall, used) then
		return
	end
	run("WallRun", function()
		return Moves.wallRun(b, side, hit, along, function()
			return Probe.wall(b, side)
		end, function()
			return isSprinting(b)
		end, function(passed)
			local more = Probe.asWall(passed)
			if more and not MoveRules.isUsed(more, used) then
				table.insert(used, more)
			end
		end)
	end, hit)
	table.insert(used, wall)
end

local function tryWallJump(b: Moves.Body)
	local settings = Config.WallJump
	local look = CameraLock.cameraLook()
	if
		not isFree()
		or not look
		or not inAir
		or os.clock() - leftGroundAt < settings.MinAirTime
		or wallJumps >= settings.Max
		or not canStart("WallJump")
	then
		return
	end
	local side, hit = Probe.wallJump(b, look)
	if side and hit then
		wallJumps += 1
		readyAt.Vault = math.max(readyAt.Vault or 0, os.clock() + settings.VaultLock)
		readyAt.WallJump = os.clock() + settings.BusySeconds
		CameraLock.faceCamera(settings.BusySeconds)
		run("WallJump", function()
			return Moves.wallJump(b, side, look)
		end, hit)
	end
end

-- Out of a slide or a wall run. Returns false if there's nothing to jump out of.
local function jumpOut(b: Moves.Body): boolean
	local jump = move and move.jump
	if not jump then
		return false
	end
	if canStart(jump.name) then
		run(jump.name, jump.start)
		if jump.name == "SlideJump" then
			readyAt.Slide = math.max(readyAt.Slide or 0, os.clock() + Config.SlideJump.SlideCooldown)
		end
	end
	return true
end

-- Keys do nothing here while typing, in a menu, or while something else has them.
local function listening(b: Moves.Body): boolean
	return not LocalState.menuOpen and not LocalState.isTyping() and not isBlocked(b)
end

local function pressJump()
	local b = body
	if b and not LocalState.jumpTaken and listening(b) and not jumpOut(b) then
		tryWallJump(b)
	end
end

local function pressCrouch()
	local b, p = body, posture
	if not (b and p) or not listening(b) then
		return
	elseif isSprinting(b) and Config.Slide.Enabled then
		trySlide(b)
	elseif isFree() and Probe.isGrounded(b) then
		p:pressCrouch()
	end
end

local function pressCrawl()
	local b, p = body, posture
	if b and p and listening(b) and isFree() and Probe.isGrounded(b) then
		p:pressCrawl()
	end
end

local function isJumpHeld(): boolean
	if LocalState.jumpTaken or LocalState.isTyping() then
		return false
	end
	for _, key in Config.Keys.Jump do
		if UserInputService:IsKeyDown(key) then
			return true
		end
	end
	return false
end

local function updateGround(b: Moves.Body)
	local grounded = Probe.isGrounded(b)
	if not grounded and not inAir then
		leftGroundAt = os.clock()
	end
	inAir = not grounded
	if grounded and not (move and (move.name == "WallRun" or move.name == "WallJump")) then
		wallJumps = 0
		table.clear(used)
	end
end

local function updateJump(b: Moves.Body, p: Posture.Posture)
	local allowed = isFree() and os.clock() >= jumpLockedUntil and p:canStand()
	if allowed ~= jumpAllowed then
		jumpAllowed = allowed
		b.humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, allowed)
	end
end

local function updateLeap(b: Moves.Body)
	if isBlocked(b) or (not move and not inAir and not JUMPS[b.humanoid:GetState()]) then
		jumped, leapt = false, false
	elseif jumped and isSprinting(b) then
		leapt = true
	end
end

-- Every frame, before physics.
function SurvivorMovement.step(dt: number)
	local b, l, p = body, locomotion, posture
	if not (b and l and p) then
		return
	end
	b.anims:update()
	updateGround(b)

	if isBlocked(b) then
		endMove(b, true)
		b.anims:releaseAir()
		p:drop()
	elseif move then
		local current = move
		if not current.step(dt) then
			-- Past the end of the wall with Space held: off it.
			local jumps = current.name == "WallRun" and isJumpHeld() and Probe.wall(b, "Left") == nil
				and Probe.wall(b, "Right") == nil
			if not (jumps and jumpOut(b)) then
				endMove(b, false)
			end
		end
	end
	if isFree() and isSprinting(b) and not isBlocked(b) then
		tryVault(b)
		if isFree() then
			tryWallRun(b)
		end
	end

	updateLeap(b)
	p:update(not inAir)
	updateJump(b, p)
	l:update(dt, if move then move.name else nil, isSprinting(b), p:pose(), p.going ~= nil)
end

local function connect(signal: RBXScriptSignal, handler: (...any) -> ())
	table.insert(connections, signal:Connect(handler))
end

-- Their body is there.
function SurvivorMovement.start(char: Model, humanoid: Humanoid, root: BasePart)
	SurvivorMovement.stop()
	local animator = humanoid:WaitForChild("Animator", 10)
	if not (animator and animator:IsA("Animator")) or player.Character ~= char then
		return
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "ParkourAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "ParkourFacing"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = math.huge
	align.MaxAngularVelocity = math.huge
	align.Responsiveness = Config.TurnResponsiveness
	align.Enabled = false
	align.Parent = root

	local new: Moves.Body = {
		char = char,
		humanoid = humanoid,
		root = root,
		attachment = attachment,
		align = align,
		cast = MoveRules.caster(char),
		castBall = MoveRules.caster(char, Config.Vault.Radius),
		anims = Anims.new(animator),
	}
	body = new
	local newLocomotion = Locomotion.new(new)
	locomotion = newLocomotion
	local newPosture = Posture.new(new, function(kind)
		remote:FireServer("Posture", kind)
	end)
	posture = newPosture
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)

	connect(humanoid.StateChanged, function(_, state)
		if state == Enum.HumanoidStateType.Jumping then
			newPosture:drop()
			jumped = true
			leapt = leapt or isSprinting(new)
		end
		newLocomotion:onState(state)
	end)
	for _, name in { "Crouching", "Crawling" } do
		connect(char:GetAttributeChangedSignal(name), function()
			newPosture:onAnswer()
		end)
	end
	connect(player:GetAttributeChangedSignal("Stamina"), function()
		owed = 0
	end)
	-- Space is Roblox's own jump as well, so it always counts as "processed".
	connect(UserInputService.InputBegan, function(input)
		if table.find(Config.Keys.Jump, input.KeyCode) then
			pressJump()
		end
	end)
	connect(UserInputService.JumpRequest, function()
		if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			local since = os.clock() - touchJumpAt
			touchJumpAt = os.clock()
			if since > TOUCH_JUMP_GAP then
				pressJump()
			end
		end
	end)
	-- With a button for phones, like Sprint.
	ContextActionService:BindAction(CROUCH_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			pressCrouch()
		end
		return Enum.ContextActionResult.Sink
	end, true, table.unpack(Config.Keys.Crouch))
	ContextActionService:SetTitle(CROUCH_ACTION, "Crouch")
	ContextActionService:BindAction(CRAWL_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			pressCrawl()
		end
		return Enum.ContextActionResult.Sink
	end, true, table.unpack(Config.Keys.Crawl))
	ContextActionService:SetTitle(CRAWL_ACTION, "Crawl")
end

-- The body is gone, or it's nobody's Survivor any more.
function SurvivorMovement.stop()
	local b = body
	if not b then
		return
	end
	endMove(b, true)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	ContextActionService:UnbindAction(CROUCH_ACTION)
	ContextActionService:UnbindAction(CRAWL_ACTION)
	if posture then
		posture:stop()
	end
	b.anims:destroy()
	b.align:Destroy()
	b.attachment:Destroy()
	b.humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	b.humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
	body, locomotion, posture = nil, nil, nil
	table.clear(readyAt)
	table.clear(used)
	wallJumps, jumpLockedUntil, jumpAllowed = 0, 0, true
	inAir, owed = false, 0
	jumped, leapt = false, false
end

function SurvivorMovement.init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MoveRequest") :: RemoteEvent
	remote.OnClientEvent:Connect(function(kind, id)
		if kind == "Cancel" and body and id == moveId then
			endMove(body, true)
		end
	end)
	Anims.preload()
end

return SurvivorMovement
