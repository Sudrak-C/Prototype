--!strict
-- How low the Survivor is: standing, in a crouch or in a crawl, and the way from one to
-- the other. Their own keys count at once; the server (Round/SurvivorMoves) is told, and
-- leads as soon as it has answered. Also moves the camera down with the body.
-- Numbers: SurvivorMovementConfig's Crouch, Crawl and Posture.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SurvivorMovementConfig"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local CameraLock = require(script.Parent.Parent.CameraLock)
local Moves = require(script.Parent.Moves)

type Kind = MoveRules.Posture

local Posture = {}
Posture.__index = Posture

export type Posture = typeof(setmetatable(
	{} :: {
		body: Moves.Body,
		send: (kind: Kind) -> (),
		cast: MoveRules.Cast, -- for the room above
		guess: Kind, -- our own key, until the server has answered
		guessUntil: number,
		readyAt: number,
		-- On the way down to a crawl, or up from one.
		going: ("Down" | "Up")?,
		clipAt: number?, -- when its clip starts; nil = it has
		doneAt: number,
		fromStanding: boolean, -- where the crawl came from, and goes back to
		standAfter: boolean,
		leftGroundAt: number?,
		shown: Kind, -- what the camera is at
		torso: BasePart?,
		box: BasePart, -- collides instead of the torso while they're lying
		solid: { [BasePart]: boolean }?, -- what did before; nil = not lying
	},
	Posture
))

local CLIPS = { Down = "CrouchToCrawl", Up = "CrawlToCrouch" }
local HEIGHTS: { [Kind]: number } = {
	Stand = 0,
	Crouch = -Config.Crouch.CameraDown,
	Crawl = -Config.Crawl.CameraDown,
}
-- Nobody is low in these.
local UPRIGHT = {
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Seated] = true,
}

-- Only here, on their own client, which is the one that moves the body.
local function makeBox(root: BasePart): BasePart
	local settings = Config.Crawl.Box
	local part = Instance.new("Part")
	part.Name = "CrawlBox"
	part.Size = settings.Size
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0) -- slides along walls
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1 = root, part
	weld.C0 = CFrame.new(0, settings.Up + settings.Size.Y / 2 - MoveRules.STAND_HEIGHT, 0)
	part.CFrame = root.CFrame * weld.C0
	weld.Parent = part
	part.Parent = root
	return part
end

function Posture.new(body: Moves.Body, send: (kind: Kind) -> ()): Posture
	local torso = body.char:FindFirstChild("Torso")
	return setmetatable({
		body = body,
		send = send,
		cast = MoveRules.caster(body.char, Config.Posture.RoomRadius),
		guess = "Stand" :: Kind,
		guessUntil = 0,
		readyAt = 0,
		going = nil,
		clipAt = nil,
		doneAt = 0,
		fromStanding = false,
		standAfter = false,
		leftGroundAt = nil,
		shown = "Stand" :: Kind,
		torso = if torso and torso:IsA("BasePart") then torso else nil,
		box = makeBox(body.root),
		solid = nil,
	}, Posture)
end

-- The clips lay the torso a little into the floor. It would shake there and catch on every
-- kerb, so while they're lying it goes through things and the box stops them instead: as
-- wide and deep as the torso is upright, so they never get up inside a wall. The head
-- still collides. Every frame, because the Humanoid makes the torso solid again.
local function updateSolid(self: Posture, lying: boolean)
	if not lying then
		if self.solid then
			for part, was in self.solid do
				part.CanCollide = was
			end
			self.solid = nil
			self.box.CanCollide = false
		end
		return
	end
	local root, torso = self.body.root, self.torso
	if not self.solid then
		self.solid = { [root] = root.CanCollide }
		if torso then
			(self.solid :: any)[torso] = torso.CanCollide
		end
		self.box.CanCollide = true
	end
	root.CanCollide = false
	if torso then
		torso.CanCollide = false
	end
end

function Posture.now(self: Posture): Kind
	return if os.clock() < self.guessUntil then self.guess else MoveRules.postureOf(self.body.char)
end

-- How much of the walk speed is left, as the server will have it too (Round/SurvivorMoves).
function Posture.slow(self: Posture): number
	local now = self:now()
	local speed = if self.going
		then Config.Crawl.SpeedMeanwhile
		elseif now == "Crawl" then Config.Crawl.Speed
		elseif now == "Crouch" then Config.Crouch.Speed
		else Config.Walk.Speed
	return speed / Config.Walk.Speed
end

-- What the body looks like besides the clip that takes it down or up.
function Posture.pose(self: Posture): Kind
	return if self.going == "Down" and self.clipAt then "Crouch" else self:now()
end

local function set(self: Posture, kind: Kind)
	if self:now() ~= kind then
		self.guess, self.guessUntil = kind, os.clock() + Config.AnswerTime
		self.send(kind)
	end
end

-- The server's answer came in.
function Posture.onAnswer(self: Posture)
	if MoveRules.postureOf(self.body.char) == self.guess then
		self.guessUntil = 0
	end
end

local function hasRoom(self: Posture, height: number): boolean
	return MoveRules.hasRoom(self.cast, self.body.root.Position, height)
end

-- Whether nothing is in the way of standing upright here.
function Posture.hasRoomToStand(self: Posture): boolean
	return self:now() == "Stand" or hasRoom(self, Config.Posture.StandRoom)
end

-- ...and they could do it right now, in one go.
function Posture.canStand(self: Posture): boolean
	return self:now() ~= "Crawl" and not self.going and self:hasRoomToStand()
end

local function stopGoing(self: Posture)
	if self.going then
		self.body.anims:release(CLIPS[self.going], Config.Playback.FadeLow)
		self.going, self.clipAt, self.standAfter = nil, nil, false
	end
end

-- Upright at once: something else needs the body. `told`: the server knows already.
function Posture.drop(self: Posture, told: boolean?)
	stopGoing(self)
	if told then
		self.guess, self.guessUntil = "Stand", os.clock() + Config.AnswerTime
	else
		set(self, "Stand")
	end
end

local function isReady(self: Posture): boolean
	local now = os.clock()
	if self.going or now < self.readyAt then
		return false
	end
	self.readyAt = now + Config.Posture.Cooldown
	return true
end

local function goUp(self: Posture, standAfter: boolean)
	if hasRoom(self, Config.Posture.CrouchRoom) then
		set(self, "Crouch")
		self.going, self.clipAt = "Up", os.clock()
		self.doneAt = os.clock() + Config.Crawl.UpSeconds
		self.standAfter = standAfter
	end
end

-- The crouch key. They're on the ground and in no move.
function Posture.pressCrouch(self: Posture)
	local now = self:now()
	if not isReady(self) then
		return
	elseif now == "Crawl" then
		goUp(self, false)
	elseif now == "Stand" then
		if Config.Crouch.Enabled then
			set(self, "Crouch")
		end
	elseif self:canStand() then
		set(self, "Stand")
	end
end

-- The crawl key, the same. Up again it goes back to where they came from, as far as
-- there's room.
function Posture.pressCrawl(self: Posture)
	local now = self:now()
	if not Config.Crawl.Enabled or not isReady(self) then
		return
	elseif now == "Crawl" then
		goUp(self, self.fromStanding)
	else
		self.fromStanding = now == "Stand"
		set(self, "Crawl")
		self.going = "Down"
		self.clipAt = os.clock() + (if self.fromStanding then Config.Crawl.FromStanding else 0)
		self.doneAt = os.clock() + Config.Crawl.DownSeconds
	end
end

local function cameraSeconds(from: Kind, to: Kind, falling: boolean): number
	if falling then
		return Config.Posture.AirCameraSeconds
	end
	return if from == "Crawl" and to == "Crouch" or to == "Crawl" then Config.Crawl.CameraSeconds else Config.Crouch.CameraSeconds
end

-- Every frame.
function Posture.update(self: Posture, grounded: boolean)
	local time = os.clock()
	local now = self:now()
	local anims = self.body.anims

	local going = self.going
	if going and now ~= (if going == "Down" then "Crawl" else "Crouch") then
		stopGoing(self) -- the server wouldn't
	elseif going then
		if self.clipAt and time >= self.clipAt then
			self.clipAt = nil
			anims:playFor(CLIPS[going], Config.Playback.CrawlClipFade, math.max(self.doneAt - time, 0.05))
		end
		if time >= self.doneAt then
			local stand = self.standAfter
			stopGoing(self)
			if stand and self:canStand() then
				set(self, "Stand")
			end
		end
	end

	-- Off a ledge, or onto a ladder.
	local falling = false
	if grounded or now == "Stand" then
		self.leftGroundAt = nil
	else
		self.leftGroundAt = self.leftGroundAt or time
		falling = time - self.leftGroundAt >= Config.Posture.MaxAirTime
	end
	if now ~= "Stand" and (falling or UPRIGHT[self.body.humanoid:GetState()]) then
		self:drop()
	end

	updateSolid(self, self.going ~= nil or self:now() == "Crawl")

	now = self:pose()
	if now ~= self.shown then
		CameraLock.setHeight(HEIGHTS[now], cameraSeconds(self.shown, now, falling))
		self.shown = now
	end
end

-- The body is gone.
function Posture.stop(self: Posture)
	stopGoing(self)
	updateSolid(self, false)
	self.box:Destroy()
	CameraLock.setHeight(0, 0)
end

return Posture
