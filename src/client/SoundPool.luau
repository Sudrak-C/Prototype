--!strict
-- Plays short sounds without making a new one each time: copies of a sound are used again
-- once they're done, and there's a limit to how many there are. A sound that's still
-- going is only cut when all its copies are busy, and then it's the one that's furthest,
-- so the tail nobody hears. Used by the guns and the hit feedback.
-- Limits: shared/GunQuality.Max.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Quality = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GunQuality"))

export type Options = {
	volume: number,
	pitch: number, -- playback speed
	vary: number, -- 0 to 1: random difference of the pitch
	distance: number?, -- studs it can be heard from
	at: Vector3?, -- nil = not in the world, the same everywhere: the player's own
}
type Voice = { sound: Sound, place: Attachment?, usedAt: number }

local SoundPool = {}

-- "LOADED" or "FAILED" by id, once it's known.
SoundPool.status = {} :: { [string]: string }

local pools: { [string]: { Voice } } = {} -- by id, own and in the world apart
local total = 0
local home: Folder? = nil -- for the player's own
local anchor: Part? = nil -- what the places in the world hang on

local function getHome(): Folder
	if not home then
		local folder = Instance.new("Folder")
		folder.Name = "SoundPool"
		folder.Parent = SoundService
		home = folder
	end
	return home :: Folder
end

local function getAnchor(): Part
	if not anchor or not (anchor :: Part).Parent then
		local part = Instance.new("Part")
		part.Name = "SoundPool"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.one * 0.1
		part.CFrame = CFrame.identity
		part.Parent = workspace
		anchor = part
	end
	return anchor :: Part
end

local function drop(voice: Voice)
	total -= 1
	voice.sound:Destroy()
	if voice.place then
		voice.place:Destroy()
	end
end

-- Takes away the copy of any sound that has been silent the longest.
local function makeRoom(): boolean
	local best: { Voice }? = nil
	local index, oldest = 0, math.huge
	for _, pool in pools do
		for i, voice in pool do
			if not voice.sound.IsPlaying and voice.usedAt < oldest then
				best, index, oldest = pool, i, voice.usedAt
			end
		end
	end
	if best then
		drop(table.remove(best, index) :: Voice)
		return true
	end
	return false
end

local function voiceOf(id: string, inWorld: boolean): Voice?
	local key = if inWorld then id else "own " .. id
	local pool = pools[key]
	if not pool then
		pool = {}
		pools[key] = pool
	end
	local furthest: Voice? = nil
	for _, voice in pool do
		if not voice.sound.IsPlaying then
			return voice
		elseif not furthest or voice.usedAt < furthest.usedAt then
			furthest = voice
		end
	end
	if #pool >= Quality.Max.VoicesPerSound or (total >= Quality.Max.Sounds and not makeRoom()) then
		return furthest
	end
	local place: Attachment? = nil
	if inWorld then
		local new = Instance.new("Attachment")
		new.Parent = getAnchor()
		place = new
	end
	local sound = Instance.new("Sound")
	sound.Name = "PooledSound"
	sound.SoundId = id
	sound.Parent = if place then place else getHome()
	local voice = { sound = sound, place = place, usedAt = 0 }
	table.insert(pool, voice)
	total += 1
	return voice
end

function SoundPool.play(id: string?, options: Options)
	if not id or id == "" or not Quality.On.Sounds then
		return
	end
	local at = options.at
	local voice = voiceOf(id, at ~= nil)
	if not voice then
		return
	end
	if at and voice.place then
		voice.place.CFrame = CFrame.new(at)
	end
	local sound = voice.sound
	voice.usedAt = os.clock()
	sound.Volume = options.volume
	sound.PlaybackSpeed = options.pitch * (1 + (math.random() * 2 - 1) * options.vary)
	sound.RollOffMaxDistance = options.distance or 10000
	sound.TimePosition = 0
	sound:Play()
end

-- Loads these ahead, so the first one is on time too. Doesn't wait.
function SoundPool.load(ids: { string })
	local list: { Instance } = {}
	for _, id in ids do
		if id ~= "" and not SoundPool.status[id] then
			SoundPool.status[id] = "..."
			local sound = Instance.new("Sound")
			sound.SoundId = id
			table.insert(list, sound)
		end
	end
	if #list == 0 then
		return
	end
	task.spawn(function()
		ContentProvider:PreloadAsync(list, function(id: string, status: Enum.AssetFetchStatus)
			SoundPool.status[id] = if status == Enum.AssetFetchStatus.Success then "LOADED" else "FAILED"
		end)
		for _, sound in list do
			sound:Destroy()
		end
	end)
end

function SoundPool.count(): number
	local count = 0
	for _, pool in pools do
		for _, voice in pool do
			if voice.sound.IsPlaying then
				count += 1
			end
		end
	end
	return count
end

-- Lets go of every copy that isn't playing.
function SoundPool.trim()
	for _, pool in pools do
		for i = #pool, 1, -1 do
			if not pool[i].sound.IsPlaying then
				drop(table.remove(pool, i) :: Voice)
			end
		end
	end
end

return SoundPool
