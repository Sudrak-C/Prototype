--!strict
-- Leans every Survivor nearby into the way they move, on every screen: the tilt, the legs
-- and the torso turned that way, and the lunge at the start of a sprint. Works for our own
-- and the others' alike, and for the test panel's dummies. The sums are shared/LeanMath's,
-- the numbers SurvivorMovementConfig.Lean.
-- It turns the joints after the movement clips and before the guns (Gun/Loop, Gun/View), so
-- the two never fight over one. Runs only while there's a Survivor.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SurvivorMovementConfig")).Lean
local LeanMath = require(Shared:WaitForChild("LeanMath"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local BodyJoints = require(script.Parent.BodyJoints)
local Loop = require(script.Parent.Gun.Loop)

-- Fills in what this body does right now.
export type Read = (input: LeanMath.Input) -> ()

type Entry = {
	char: Model,
	read: Read,
	input: LeanMath.Input,
	body: BodyJoints.Body?, -- nil while it's still arriving
	triedAt: number,
	state: LeanMath.State?, -- nil while it isn't leaning at all
}

local Lean = {}

local NAMES: { BodyJoints.Name } = { "root", "neck", "rightLeg", "leftLeg" }
local KINDS: { [string]: LeanMath.Kind } = { Walk = "Walk", Sprint = "Sprint", Crouch = "Crouch" }
local FLAT = Vector3.new(1, 0, 1)
local RETRY_SECONDS = 0.5

local entries: { [Model]: Entry } = {}

local function restOf(body: BodyJoints.Body): LeanMath.Rest
	local now = body.now
	return { root = now.root.C0, neck = now.neck.C0, rightLeg = now.rightLeg.C0, leftLeg = now.leftLeg.C0 }
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local from = if camera then camera.CFrame.Position else Vector3.zero
	for char, entry in entries do
		if not entry.body and os.clock() - entry.triedAt > RETRY_SECONDS then
			entry.triedAt = os.clock()
			entry.body = BodyJoints.of(char)
		end
		local body = entry.body
		if not body then
			continue
		end
		local root = body.joints.root.Parent
		if not root or not body.joints.neck.Parent or not root:IsA("BasePart") then
			continue
		elseif not Config.Enabled or (root.Position - from).Magnitude > Config.Distance then
			entry.state = nil
			continue
		end
		local rest = restOf(body)
		local state = entry.state or LeanMath.new(rest)
		entry.state = state
		entry.read(entry.input)
		LeanMath.step(state, rest, entry.input, dt)
		local now = BodyJoints.read(body)
		for _, name in NAMES do
			local leaned: CFrame = (state.joints :: any)[name]
			BodyJoints.write(body, name, now[name].C0:Inverse() * leaned * now[name].Transform)
		end
	end
end

-- Leans this body from now on.
function Lean.add(char: Model, read: Read)
	entries[char] = {
		char = char,
		read = read,
		input = { kind = nil, velocity = Vector3.zero, move = Vector3.zero, walkSpeed = 0 },
		body = nil,
		triedAt = -math.huge,
		state = nil,
	}
	Loop.add("Pose", "Lean", step, true)
end

function Lean.remove(char: Model)
	entries[char] = nil
	if next(entries) == nil then
		Loop.remove("Pose", "Lean")
	end
end

-- How this body is tilted now, in its own space: for a gun, which turns the torso itself
-- but keeps the tilt.
function Lean.tiltOf(char: Model): CFrame
	local entry = entries[char]
	return if entry and entry.state then entry.state.tilt else CFrame.identity
end

-- What a player's body does. Which state they're in comes from the server, for our own
-- from `own`, a moment sooner.
local function reader(char: Model, own: (() -> string)?): Read
	local humanoid: Humanoid? = nil
	local root: BasePart? = nil
	return function(input)
		humanoid = humanoid or char:FindFirstChildOfClass("Humanoid")
		root = root or char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (humanoid and root) then
			input.kind = nil
			return
		end
		local state = if own
			then own()
			elseif char:GetAttribute(MoveRules.LEAPING) == true then "Leap"
			else (char:GetAttribute(MoveRules.ATTRIBUTE) :: string?) or "Blocked"
		if state == "Blocked" and char:GetAttribute("UsingItem") == true then
			state = "Walk" -- the hands are busy, the legs aren't
		end
		input.kind = if root.Anchored then nil else KINDS[state]
		input.walkSpeed = humanoid.WalkSpeed
		input.velocity = root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
		local move = humanoid.MoveDirection
		if move.Magnitude < 0.1 and not own then
			-- In case it didn't get here: nearly the same.
			local flat = root.AssemblyLinearVelocity * FLAT / math.max(humanoid.WalkSpeed, 1)
			move = if flat.Magnitude > 1 then flat.Unit elseif flat.Magnitude > 0.1 then flat else Vector3.zero
		end
		input.move = root.CFrame:VectorToObjectSpace(move)
	end
end

local function follow(player: Player, ownState: () -> string)
	local own = if player == Players.LocalPlayer then ownState else nil
	local shown: Model? = nil
	local watching: RBXScriptConnection? = nil
	local function drop()
		if watching then
			watching:Disconnect()
			watching = nil
		end
		if shown then
			Lean.remove(shown)
			shown = nil
		end
	end
	local function onCharacter(char: Model)
		drop()
		local function check()
			if not shown and MoveRules.isSurvivorBody(char) then
				shown = char
				Lean.add(char, reader(char, own))
			end
		end
		watching = char:GetAttributeChangedSignal(MoveRules.ATTRIBUTE):Connect(check)
		check()
	end
	player.CharacterAdded:Connect(onCharacter)
	player.CharacterRemoving:Connect(function(old)
		if old == shown then
			drop()
		end
	end)
	if player.Character then
		onCharacter(player.Character)
	end
	return drop
end

-- `ownState`: SurvivorMovement.leanState.
function Lean.init(ownState: () -> string)
	local drops: { [Player]: () -> () } = {}
	local function onPlayer(player: Player)
		drops[player] = follow(player, ownState)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if drops[player] then
			drops[player]()
			drops[player] = nil
		end
	end)
end

return Lean
