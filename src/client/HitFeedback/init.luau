--!strict
-- Shows every hit (server/Combat/HitFeedback says when, over the Effects remote):
-- the target's flash, the hit sound at the target, a camera kick for the attacker
-- and for the target, hit-stop on the victim when a Hunter hits, damage numbers if they're
-- on, and the guns' hit marker. Parried hits get their own: a flash on the parrier and a strong kick for the
-- attacker. Everything here only looks; the numbers are in shared/HitFeedbackConfig.
-- The shake goes through client/CameraShake (on top of CameraLock, never in its
-- way) and is skipped with Roblox's "Reduce Motion" setting on.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HitFeedbackConfig"))
local CameraShake = require(script.Parent.CameraShake)
local DamageNumbers = require(script.DamageNumbers)
local Flash = require(script.Flash)
local HitStop = require(script.HitStop)
local SoundPool = require(script.Parent.SoundPool)

type Shake = { Amount: number, Turn: number, Fov: number }
type Sound = { SoundId: string, Volume: number, PlaybackSpeed: number, PitchVary: number, MaxDistance: number }
type Profile = {
	Flash: Flash.Spec | false,
	AttackerShake: Shake | false,
	TargetShake: Shake | false,
	Sound: Sound | false,
	HitStop: number,
	Number: DamageNumbers.Small?,
	Marker: boolean?,
	HeadSound: Sound?,
	KillSound: Sound?,
	-- Only from the guns:
	Headshot: boolean?,
	At: Vector3?,
}

local HitFeedback = {}

-- Set by client/Gun: draws the hit marker. "Hit", "Head" or "Kill".
HitFeedback.onMarker = nil :: ((kind: string) -> ())?

-- Only these ever cause hit-stop; never Saviors, the Survivor or the Dummy.
local HIT_STOP_ROLE = "Hunter"

local function asModel(value: any): Model?
	return if typeof(value) == "Instance" and value:IsA("Model") then value else nil
end

-- The attack's Feedback field (see HitFeedbackConfig) as one full profile, or
-- nil for none.
function HitFeedback.resolve(choice: any): Profile?
	if choice == false then
		return nil
	end
	local profiles = Config.Profiles :: { [string]: any }
	local name = if type(choice) == "string" then choice elseif type(choice) == "table" then choice.Profile else nil
	local base = profiles[if type(name) == "string" then name else "Default"] or profiles.Default
	if type(choice) ~= "table" then
		return base
	end
	local profile = table.clone(base)
	for key, value in choice do
		if key == "Profile" then
			continue
		elseif type(value) == "table" and type(base[key]) == "table" then
			local merged = table.clone(base[key])
			for field, number in value do
				merged[field] = number
			end
			profile[key] = merged
		else
			profile[key] = value
		end
	end
	return profile
end

local function kick(shake: Shake | false | nil)
	if shake and not GuiService.ReducedMotionEnabled then
		CameraShake.kick(shake.Amount or 0, shake.Turn or 0, shake.Fov or 0)
	end
end

local function playSound(model: Model, sound: Sound | false | nil)
	if not sound or sound.SoundId == "" then
		return
	end
	local part = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	if not (part and part:IsA("BasePart")) then
		return
	end
	local vary = sound.PitchVary or 0
	local instance = Instance.new("Sound")
	instance.Name = "HitSound"
	instance.SoundId = sound.SoundId
	instance.Volume = sound.Volume
	instance.PlaybackSpeed = sound.PlaybackSpeed * (1 + (math.random() * 2 - 1) * vary)
	instance.RollOffMaxDistance = sound.MaxDistance
	instance.Parent = part
	instance.Ended:Once(function()
		instance:Destroy()
	end)
	task.delay(10, function() -- in case it never loads
		instance:Destroy()
	end)
	instance:Play()
end

-- A gun's hit: many a second, so from the pool. The attacker hears it right beside them.
local function playGunSound(target: Model, profile: Profile, killed: boolean, own: boolean)
	local sound = (killed and profile.KillSound) or (profile.Headshot and profile.HeadSound) or nil
	if not sound or sound.SoundId == "" then
		sound = profile.Sound or nil
	end
	if sound then
		SoundPool.play(sound.SoundId, {
			volume = sound.Volume,
			pitch = sound.PlaybackSpeed,
			vary = sound.PitchVary or 0,
			distance = sound.MaxDistance,
			at = if own then nil else target:GetPivot().Position,
		})
	end
end

local function showsNumber(attacker: Model?, target: Model, mine: Model?): boolean
	local viewers = Config.DamageNumberViewers
	if viewers == "Everyone" then
		return true
	end
	local isAttacker = mine ~= nil and attacker == mine
	return isAttacker or (viewers == "Involved" and mine ~= nil and target == mine)
end

local function onHit(rawAttacker: any, rawTarget: any, dealt: any, _source: any, choice: any, killed: any)
	local target = asModel(rawTarget)
	local profile = HitFeedback.resolve(choice)
	if not (target and profile) then
		return -- not streamed in here, or no feedback
	end
	local attacker = asModel(rawAttacker)
	local mine = Players.LocalPlayer.Character

	if profile.Flash then
		Flash.play(target, profile.Flash)
	end
	local isMine = mine ~= nil and attacker == mine
	if profile.Marker then
		playGunSound(target, profile, killed == true, isMine)
	else
		playSound(target, profile.Sound)
	end
	if isMine then
		kick(profile.AttackerShake)
		if profile.Marker and HitFeedback.onMarker then
			HitFeedback.onMarker(if killed then "Kill" elseif profile.Headshot then "Head" else "Hit")
		end
	end
	if mine and target == mine then
		kick(profile.TargetShake)
	end
	local stop = profile.HitStop
	if type(stop) == "number" and stop > 0 and attacker and attacker:GetAttribute("Role") == HIT_STOP_ROLE then
		HitStop.freeze({ target }, stop) -- only the victim: the Hunter's own combo never stalls
	end
	local small = profile.Number
	if
		(Config.DamageNumbers or small)
		and type(dealt) == "number"
		and dealt > 0
		and showsNumber(attacker, target, mine)
	then
		DamageNumbers.show(target, dealt, small, profile.At, profile.Headshot)
	end
end

local function onParried(rawParrier: any, rawAttacker: any, _source: any)
	local parrier = asModel(rawParrier)
	if not parrier then
		return
	end
	local attacker = asModel(rawAttacker)
	local mine = Players.LocalPlayer.Character
	local P = Config.Parried :: any

	if P.ParrierFlash then
		Flash.play(parrier, P.ParrierFlash)
	end
	playSound(parrier, P.Sound)
	if mine and attacker == mine then
		kick(P.AttackerShake)
	end
	if mine and parrier == mine then
		kick(P.ParrierShake)
	end
end

function HitFeedback.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Effects") :: RemoteEvent
	-- The other messages on this remote are client/SoundVfx's.
	remote.OnClientEvent:Connect(function(action: any, ...: any)
		if action == "Hit" then
			onHit(...)
		elseif action == "Parried" then
			onParried(...)
		end
	end)
	Players.LocalPlayer.CharacterRemoving:Connect(function()
		HitStop.releaseAll()
	end)
end

return HitFeedback
