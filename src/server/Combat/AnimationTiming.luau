--!strict
-- Lengths and event markers of animation clips, the one source for all attack
-- timing (clients are told the result). Animations.prepare loads them before a
-- character can attack; the config's FallbackLength is only a last resort.

local AnimationClipProvider = game:GetService("AnimationClipProvider")
local RunService = game:GetService("RunService")

type Info = { length: number, markers: { [string]: number } }

-- The parts of an attack's config that describe its clip.
export type ClipDef = { Animation: string, PlaybackSpeed: number, FallbackLength: number }

local AnimationTiming = {}

local infos: { [string]: Info } = {}
local attempts: { [string]: "loading" | "done" } = {}

local function read(clip: Instance): Info
	local info: Info = { length = 0, markers = {} }
	if clip:IsA("KeyframeSequence") then
		for _, keyframe in clip:GetKeyframes() do
			local frame = keyframe :: Keyframe
			info.length = math.max(info.length, frame.Time)
			for _, marker in frame:GetMarkers() do
				info.markers[marker.Name] = frame.Time
			end
		end
	else
		for _, curve in clip:GetDescendants() do
			if curve:IsA("MarkerCurve") then
				local first = curve:GetMarkers()[1] :: any
				if first then
					info.markers[curve.Name] = first.Time or first.time
				end
			elseif (curve:IsA("FloatCurve") or curve:IsA("RotationCurve")) and curve.Length > 0 then
				info.length = math.max(info.length, (curve :: any):GetKeyAtIndex(curve.Length).Time)
			end
		end
	end
	return info
end

-- True once preload has finished with this clip, even if it failed.
function AnimationTiming.isSettled(id: string): boolean
	return attempts[id] == "done"
end

-- The length of the loaded track, which wins over the one read from the asset.
function AnimationTiming.setLength(id: string, length: number)
	local info = infos[id]
	if info then
		info.length = length
	else
		infos[id] = { length = length, markers = {} }
	end
end

-- Yields.
function AnimationTiming.preload(id: string)
	if id == "" or attempts[id] then
		return
	end
	attempts[id] = "loading"
	local ok, result = pcall(function()
		return read(AnimationClipProvider:GetAnimationClipAsync(id))
	end)
	attempts[id] = "done"
	if not ok or result.length <= 0 then
		warn(`[AnimationTiming] couldn't read the markers of {id}: {if ok then "no keyframes" else result}`)
		return
	end
	infos[id] = result

	if RunService:IsStudio() then
		local markers = {}
		for name, time in result.markers do
			table.insert(markers, `{name} {string.format("%.2f", time / result.length)}`)
		end
		local list = if #markers > 0 then table.concat(markers, ", ") else "none"
		print(string.format("[AnimationTiming] %s: %.2fs, markers: %s", id, result.length, list))
	end
end

-- Seconds the clip takes at its PlaybackSpeed.
function AnimationTiming.length(clip: ClipDef): number
	local info = infos[clip.Animation]
	return (if info then info.length else clip.FallbackLength) / clip.PlaybackSpeed
end

-- Seconds from the start until `marker`, or until `fraction` of the clip if
-- it has no such marker.
function AnimationTiming.at(clip: ClipDef, marker: string?, fraction: number): number
	local info = infos[clip.Animation]
	local time = info and marker and info.markers[marker]
	if time then
		return time / clip.PlaybackSpeed
	end
	return AnimationTiming.length(clip) * fraction
end

return AnimationTiming
