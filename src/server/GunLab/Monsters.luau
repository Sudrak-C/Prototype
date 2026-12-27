--!strict
-- The test panel's line-up: one copy of every character that has a rig, found through
-- CharacterRegistry, in a row in front of the tester. They aren't Fighters, so no attack,
-- ability or round knows about them; only their owner's guns do (GunRay.LAB_TAG), and
-- that goes for the Saviors among them too. Everything about hitting them is the guns' real
-- code: what SHOW HITBOXES sends is what the server checks a shot against.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local AnimationConfig = require(Shared.AnimationConfig)
local GunConfig = require(Shared.GunConfig)
local GunMath = require(Shared.GunMath)
local GunPacket = require(Shared.GunPacket)
local GunRay = require(Shared.GunRay)
local LabConfig = require(Shared.GunLabConfig)
local Registry = require(Shared.CharacterRegistry)
local Types = require(Shared.CombatTypes)
local UiConfig = require(Shared.UiConfig)
local CharacterRig = require(script.Parent.Parent.CharacterRig)
local PositionHistory = require(script.Parent.Parent.Combat.PositionHistory)
local Guns = require(script.Parent.Parent.Round.Guns)

local M = LabConfig.Monsters

type Entry = {
	number: number,
	def: Types.CharacterDef,
	spot: CFrame, -- on the floor
	model: Model?, -- nil: its rig is missing
	humanoid: Humanoid?,
	root: BasePart?,
	track: AnimationTrack?,
	label: TextLabel?,
	run: number, -- goes up when it has to do something else
}
type Options = {
	move: string, -- "Still", "Walk", "Run" or "Side"
	distance: string,
	immortal: boolean,
	only: number?, -- just this one; nil = all
	hitboxes: boolean,
}
type Stats = {
	name: string,
	shots: number,
	hits: number,
	heads: number,
	damage: number,
	startedAt: number,
	killedIn: number?, -- seconds, once it's dead
	need: number, -- seconds this gun takes at best, body only
}
type Mark = { at: Vector3, ok: boolean, text: string }
type Lab = {
	player: Player,
	folder: Folder,
	entries: { Entry },
	options: Options,
	floor: CFrame, -- where the tester stood
	target: Model?, -- the last one hit
	stats: Stats?,
	marks: { Mark },
	dirty: boolean,
	sentAt: number,
	shapesAt: number,
}

local Monsters = {}

local labs: { [Player]: Lab } = {}
local stepping: RBXScriptConnection? = nil
local event: RemoteEvent
local shapes: UnreliableRemoteEvent

local IMMORTAL = 1e6

-- Every character with a body of its own, Hunters first.
local function defs(): { Types.CharacterDef }
	local list = {}
	for _, role in { "Hunter", "Protector" } do
		for _, id in Registry.ids() do
			local def = Registry.get(id)
			if def.Rig and def.Role == role then
				table.insert(list, def)
			end
		end
	end
	return list
end

local function clipsOf(def: Types.CharacterDef): any
	local set = if def.Rig then (AnimationConfig :: any)[def.Rig.Animations] else nil
	return if set then set.Clips else {}
end

local function play(entry: Entry, clip: any)
	if entry.track then
		entry.track:Stop(0.15)
		entry.track = nil
	end
	local humanoid = entry.humanoid
	if not (humanoid and clip) or clip.Id == "" then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local animation = Instance.new("Animation")
	animation.AnimationId = clip.Id
	local track = (animator :: Animator):LoadAnimation(animation)
	track.Looped = true
	track.Priority = clip.Priority
	track:Play(0.15, 1, clip.Speed)
	entry.track = track
end

local function showHealth(entry: Entry, options: Options)
	local label, humanoid = entry.label, entry.humanoid
	if label and humanoid then
		local health = if options.immortal
			then "can't die"
			else `{math.ceil(humanoid.Health)} / {math.round(humanoid.MaxHealth)}`
		label.Text = `{entry.def.DisplayName}\n{health}`
	end
end

local function addLabel(adornee: BasePart, height: number, text: string): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Name = "LabLabel"
	gui.Size = UDim2.fromOffset(170, 44)
	gui.StudsOffset = Vector3.new(0, height, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Adornee = adornee
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = UiConfig.Fonts.Body
	label.TextSize = 19
	label.TextColor3 = UiConfig.Colors.Text
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0
	label.Text = text
	label.Parent = gui
	gui.Parent = adornee
	return label
end

-- Health as it has to be now.
local function heal(entry: Entry, options: Options)
	local humanoid = entry.humanoid
	if humanoid and humanoid.Health > 0 then
		humanoid.MaxHealth = if options.immortal then IMMORTAL else entry.def.Stats.MaxHealth
		humanoid.Health = humanoid.MaxHealth
		showHealth(entry, options)
	end
end

-- Stands still, moves on the spot, or goes from side to side.
local function move(entry: Entry, options: Options)
	entry.run += 1
	local run = entry.run
	local humanoid, root = entry.humanoid, entry.root
	if not (humanoid and root) or humanoid.Health <= 0 then
		return
	end
	local clips = clipsOf(entry.def)
	local model = entry.model :: Model
	root.Anchored = true
	CharacterRig.standOn(model, entry.spot)
	if options.move ~= "Side" then
		play(entry, if options.move == "Walk" then clips.Walk elseif options.move == "Run" then clips.Run else clips.Idle)
		return
	end
	play(entry, clips.Walk)
	root.Anchored = false
	root:SetNetworkOwner(nil)
	humanoid.WalkSpeed = entry.def.Stats.WalkSpeed
	humanoid.AutoRotate = false -- they keep facing you
	task.spawn(function()
		local side = 1
		while entry.run == run and humanoid.Parent and humanoid.Health > 0 and humanoid:IsDescendantOf(workspace) do
			humanoid:MoveTo((entry.spot * CFrame.new(M.SideStep * side, 0, 0)).Position)
			humanoid.MoveToFinished:Wait()
			side = -side
			task.wait()
		end
	end)
end

local function forget(entry: Entry)
	entry.run += 1
	if entry.model then
		PositionHistory.watch(entry.model, nil)
		entry.model:Destroy()
		entry.model, entry.humanoid, entry.root, entry.track, entry.label = nil, nil, nil, nil, nil
	end
end

local function spawnOne(lab: Lab, entry: Entry): boolean
	forget(entry)
	local model = CharacterRig.makeDummy(entry.def)
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	local root = model and model:FindFirstChild("HumanoidRootPart")
	local head = model and model:FindFirstChild("Head")
	if not (model and humanoid and root and root:IsA("BasePart") and head and head:IsA("BasePart")) then
		return false
	end
	model.Name = "Lab" .. entry.def.Id
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	entry.model, entry.humanoid, entry.root = model, humanoid, root
	entry.label = addLabel(head, (model:GetAttribute("OverheadHeight") :: number?) or 3, "")
	CharacterRig.standOn(model, entry.spot)
	model:SetAttribute("LabOwner", lab.player.UserId)
	model.Parent = lab.folder
	CollectionService:AddTag(model, GunRay.LAB_TAG)
	PositionHistory.watch(model, root)
	heal(entry, lab.options)
	humanoid.HealthChanged:Connect(function()
		showHealth(entry, lab.options)
	end)
	humanoid.Died:Once(function()
		if entry.track then
			entry.track:Stop()
		end
		task.wait(M.ReviveSeconds)
		if labs[lab.player] == lab and entry.model == model then
			spawnOne(lab, entry)
		end
	end)
	move(entry, lab.options)
	return true
end

local function widthOf(def: Types.CharacterDef): number
	local statue = CharacterRig.makeStatue(def)
	if not statue then
		return 8
	end
	local size = statue:GetExtentsSize()
	statue:Destroy()
	return math.max(math.min(size.X, 26), 6)
end

-- The ground at this place, or the tester's own height if there's none.
local function groundAt(lab: Lab, spot: CFrame): CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { lab.folder, lab.player.Character :: Instance }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(spot.Position + Vector3.new(0, 14, 0), Vector3.new(0, -60, 0), params)
	return if hit then spot.Rotation + hit.Position else spot
end

-- A plate with a name where a monster would stand.
local function addGap(lab: Lab, entry: Entry)
	local plate = Instance.new("Part")
	plate.Name = "Missing"
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.Size = Vector3.new(6, 0.2, 6)
	plate.Color = Color3.fromRGB(40, 38, 36)
	plate.CFrame = entry.spot * CFrame.new(0, 0.1, 0)
	plate.Parent = lab.folder
	addLabel(plate, 3, `{entry.def.DisplayName}\nrig missing`)
end

-- What looks wrong between the body that's seen and the one that's checked.
local function compare(entry: Entry): { string }
	local model, root = entry.model, entry.root
	local problems = {}
	if not (model and root) then
		return problems
	end
	local shape = GunRay.read(model, root)
	local mesh: BasePart? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part ~= root and part.Transparency < 1 then
			if not mesh or part.Size.Magnitude > mesh.Size.Magnitude then
				mesh = part
			end
		end
	end
	if #shape.solids == 0 then
		return { "nothing on it can be hit" }
	elseif not mesh then
		return problems
	end
	local head: GunPacket.Solid? = nil
	for _, solid in shape.solids do
		if solid.kind == "Head" then
			head = solid
		end
	end
	local frame, size = mesh.CFrame, mesh.Size
	local tall = math.abs(frame.XVector.Y * size.X) + math.abs(frame.YVector.Y * size.Y) + math.abs(frame.ZVector.Y * size.Z)
	local top = frame.Position.Y + tall / 2
	local reaches = shape.center.Y + shape.size.Y / 2
	if not head then
		table.insert(problems, "no headshot zone")
	else
		local below = top - math.max(head.a.Y, head.b.Y) - head.radius
		if below > tall * 0.2 then
			table.insert(problems, string.format("the headshot zone ends %.1f studs below the top of the model", below))
		end
	end
	if top - reaches > tall * 0.2 then
		table.insert(problems, string.format("the top %.1f studs of the model can't be hit", top - reaches))
	end
	if shape.size.Y < tall * 0.7 then
		table.insert(problems, string.format("only %d%% of its height can be hit", shape.size.Y / tall * 100))
	end
	local away = (shape.center - frame.Position) * Vector3.new(1, 0, 1)
	if away.Magnitude > math.max(size.X, size.Z) * 0.35 then
		table.insert(problems, string.format("the zones are %.1f studs beside the model", away.Magnitude))
	end
	return problems
end

local function report(lab: Lab)
	local list = {}
	for _, entry in lab.entries do
		table.insert(list, {
			number = entry.number,
			name = entry.def.DisplayName,
			role = if entry.def.Role == "Hunter" then "Hunter" else "Savior",
			health = entry.def.Stats.MaxHealth,
			missing = entry.model == nil and (lab.options.only == nil or lab.options.only == entry.number),
			problems = compare(entry),
		})
	end
	event:FireClient(lab.player, "Monsters", list)
end

-- Everything new, for these options.
local function build(lab: Lab)
	for _, entry in lab.entries do
		forget(entry)
	end
	lab.folder:ClearAllChildren()
	lab.entries = {}
	lab.target, lab.stats = nil, nil
	lab.dirty = true

	local all = defs()
	local widths, total = {}, -M.Gap
	for i, def in all do
		widths[i] = if lab.options.only and lab.options.only ~= i then 0 else widthOf(def)
		if widths[i] > 0 then
			total += widths[i] + M.Gap
		end
	end
	local forward = (M.Distances :: any)[lab.options.distance] or M.Distances.Near
	local across = -total / 2
	for i, def in all do
		local entry: Entry = {
			number = i,
			def = def,
			spot = lab.floor,
			model = nil,
			humanoid = nil,
			root = nil,
			track = nil,
			label = nil,
			run = 0,
		}
		table.insert(lab.entries, entry)
		if widths[i] == 0 then
			continue
		end
		local spot = lab.floor * CFrame.new(across + widths[i] / 2, 0, -forward) * CFrame.Angles(0, math.pi, 0)
		entry.spot = groundAt(lab, spot)
		across += widths[i] + M.Gap
		if not spawnOne(lab, entry) then
			warn(`[GunLab] ServerStorage.Rigs has no usable "{(def.Rig :: any).Model}" for {def.DisplayName}`)
			addGap(lab, entry)
		end
	end
	-- Once they stand in their idle.
	task.delay(1.5, function()
		if labs[lab.player] == lab then
			report(lab)
		end
	end)
end

local function send(lab: Lab, now: number)
	lab.dirty = false
	lab.sentAt = now
	event:FireClient(lab.player, "Hits", lab.marks, lab.stats)
	lab.marks = {}
end

-- Only runs while a line-up is shown.
local function step()
	local now = os.clock()
	for player, lab in labs do
		if lab.dirty and now - lab.sentAt >= M.SendSeconds then
			send(lab, now)
		end
		if lab.options.hitboxes and now - lab.shapesAt >= 1 / M.HitboxRate then
			lab.shapesAt = now
			for _, entry in lab.entries do
				if entry.model and entry.root and entry.humanoid and entry.humanoid.Health > 0 then
					local shape = GunRay.read(entry.model, entry.root)
					for _, data in GunPacket.shape(entry.number, shape.center, shape.solids) do
						shapes:FireClient(player, data)
					end
				end
			end
		end
	end
	if next(labs) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

-- Seconds this gun needs for that much health if everything hits the body.
local function bestTime(gun: GunConfig.Gun, health: number, distance: number): number
	local shot = GunMath.damageAt(gun, distance) * gun.Pellets
	if shot <= 0 then
		return math.huge
	end
	local shots = math.ceil(health / shot - 1e-6)
	local reloads = (shots - 1) // gun.Mag
	local reload = if gun.Reload == "Shell"
		then GunConfig.ShellStart + (gun.ShellSeconds or 1) * gun.Mag
		else gun.ReloadSeconds
	return (shots - 1) * GunMath.interval(gun) + reloads * reload
end

-- One shot of the tester, after its damage (Guns.onShot).
function Monsters.onShot(player: Player, gun: GunConfig.Gun, pellets: { Guns.Landed }, dealt: { [Model]: number })
	local lab = labs[player]
	if not lab then
		return
	end
	local char = player.Character
	local from = if char then char:GetPivot().Position else Vector3.zero
	local target: Entry? = nil
	for _, entry in lab.entries do
		if entry.model and dealt[entry.model] then
			target = entry
		end
	end
	if target and target.model ~= lab.target then
		lab.target = target.model
		lab.stats = {
			name = target.def.DisplayName,
			shots = 0,
			hits = 0,
			heads = 0,
			damage = 0,
			startedAt = os.clock(),
			killedIn = nil,
			need = 0,
		}
	end
	local stats = lab.stats
	if stats and not stats.killedIn then
		stats.shots += 1
		if target and target.model and target.humanoid and target.root then
			stats.hits += 1
			stats.damage += dealt[target.model]
			stats.need = bestTime(gun, target.def.Stats.MaxHealth, (target.root.Position - from).Magnitude)
			if target.humanoid.Health <= 0 then
				stats.killedIn = os.clock() - stats.startedAt
			end
		end
	end
	local head = false
	for _, pellet in pellets do
		head = head or pellet.area == "Head"
		if #lab.marks < M.Marks and (pellet.at - from).Magnitude < gun.Range - 2 then
			table.insert(lab.marks, {
				at = pellet.at,
				ok = pellet.model ~= nil,
				text = if pellet.model
					then string.format("%.1f %s", pellet.damage, string.lower(pellet.area or ""))
					elseif pellet.claimed then "refused"
					else "",
			})
		end
	end
	if stats and head and target then
		stats.heads += 1
	end
	if target and target.humanoid and lab.options.immortal then
		target.humanoid.Health = target.humanoid.MaxHealth
	end
	lab.dirty = true
end

function Monsters.isShown(player: Player): boolean
	return labs[player] ~= nil
end

function Monsters.remove(player: Player)
	local lab = labs[player]
	if lab then
		labs[player] = nil
		for _, entry in lab.entries do
			forget(entry)
		end
		lab.folder:Destroy()
		if player.Parent then
			event:FireClient(player, "Monsters", nil)
		end
	end
end

-- Builds the line-up in front of the tester. Returns what's wrong, if anything.
function Monsters.show(player: Player): string?
	Monsters.remove(player)
	local char = player.Character
	if not (char and char:FindFirstChild("HumanoidRootPart")) then
		return "you have no body to put them in front of"
	end
	local folder = Instance.new("Folder")
	folder.Name = "GunLab"
	folder.Parent = workspace
	local lab: Lab = {
		player = player,
		folder = folder,
		entries = {},
		options = { move = "Still", distance = "Near", immortal = false, only = nil, hitboxes = false },
		floor = CharacterRig.floorUnder(char),
		target = nil,
		stats = nil,
		marks = {},
		dirty = false,
		sentAt = 0,
		shapesAt = 0,
	}
	labs[player] = lab
	build(lab)
	if not stepping then
		stepping = RunService.Heartbeat:Connect(step)
	end
	return nil
end

-- One of the panel's buttons.
function Monsters.set(player: Player, what: any, value: any)
	local lab = labs[player]
	if not lab then
		return
	end
	local options = lab.options
	if what == "Move" and (value == "Still" or value == "Walk" or value == "Run" or value == "Side") then
		options.move = value
		for _, entry in lab.entries do
			move(entry, options)
		end
	elseif what == "Distance" and (M.Distances :: any)[value] then
		options.distance = value
		build(lab)
	elseif what == "Only" and (value == nil or (type(value) == "number" and lab.entries[value])) then
		options.only = value
		build(lab)
	elseif what == "Immortal" then
		options.immortal = value == true
		for _, entry in lab.entries do
			heal(entry, options)
		end
	elseif what == "Heal" then
		for _, entry in lab.entries do
			if entry.humanoid and entry.humanoid.Health <= 0 then
				spawnOne(lab, entry)
			end
			heal(entry, options)
		end
	elseif what == "Hitboxes" then
		options.hitboxes = value == true
	elseif what == "Clear" then
		lab.target, lab.stats, lab.marks = nil, nil, {}
		lab.dirty = true
	end
end

function Monsters.init(labEvent: RemoteEvent, shapeEvent: UnreliableRemoteEvent)
	event, shapes = labEvent, shapeEvent
	-- A round never has them around.
	ReplicatedStorage:GetAttributeChangedSignal("RoundPhase"):Connect(function()
		if ReplicatedStorage:GetAttribute("RoundPhase") ~= "Lobby" then
			for player in labs do
				Monsters.remove(player)
			end
		end
	end)
	Players.PlayerRemoving:Connect(Monsters.remove)
end

return Monsters
