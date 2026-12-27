--!strict
-- Changes numbers of a config while the game runs, for the test panel (client/GunLab).
-- Only the tables in memory change, never the files. Nothing here runs without the panel.
-- A number is named by the way to it: "Camera.Hold.Back", or "At.X" inside a Vector3.

export type Field = {
	Key: string,
	Label: string,
	Min: number,
	Max: number,
	Step: number,
}
export type Set = {
	Fields: { Field },
	get: (key: string) -> number,
	set: (key: any, value: any) -> boolean,
	reset: () -> (),
	-- What was changed, one line each, as text to paste.
	text: () -> { string },
}

local LiveNumbers = {}

local AXES = { X = true, Y = true, Z = true }

function LiveNumbers.field(key: string, label: string, min: number, max: number, step: number): Field
	return { Key = key, Label = label, Min = min, Max = max, Step = step }
end

function LiveNumbers.read(root: any, key: string): any
	local value = root
	for _, name in string.split(key, ".") do
		if value == nil then
			return nil
		end
		value = (value :: any)[name]
	end
	return value
end

function LiveNumbers.write(root: any, key: string, value: number)
	local names = string.split(key, ".")
	local last = table.remove(names) :: string
	local axis = if AXES[last] then last else nil
	local name = if axis then table.remove(names) :: string else last
	local holder = root
	for _, way in names do
		holder = holder[way]
	end
	if axis then
		local old: Vector3 = holder[name]
		holder[name] = Vector3.new(
			if axis == "X" then value else old.X,
			if axis == "Y" then value else old.Y,
			if axis == "Z" then value else old.Z
		)
	else
		holder[name] = value
	end
end

function LiveNumbers.isNumber(value: any): boolean
	return type(value) == "number" and value == value
end

-- 0.5 instead of 0.500.
function LiveNumbers.short(value: number): string
	return (string.gsub(string.gsub(string.format("%.3f", value), "0+$", ""), "%.$", ""))
end

-- By more than what's lost in counting.
function LiveNumbers.differs(new: number, old: number): boolean
	return math.abs(new - old) > 1e-6
end

function LiveNumbers.change(key: string, new: number, old: number): string
	return `  {key} = {LiveNumbers.short(new)}  (was {LiveNumbers.short(old)})`
end

-- These numbers of one config, which keeps being the same table.
function LiveNumbers.of(root: any, fields: { Field }): Set
	local originals: { [string]: number } = {}
	local byKey: { [string]: Field } = {}
	for _, field in fields do
		byKey[field.Key] = field
	end
	return {
		Fields = fields,
		get = function(key)
			return LiveNumbers.read(root, key) or 0
		end,
		set = function(key, value)
			local field = if type(key) == "string" then byKey[key] else nil
			if not field or not LiveNumbers.isNumber(value) then
				return false
			end
			originals[field.Key] = originals[field.Key] or LiveNumbers.read(root, field.Key)
			LiveNumbers.write(root, field.Key, math.clamp(value, field.Min, field.Max))
			return true
		end,
		reset = function()
			for key, value in originals do
				LiveNumbers.write(root, key, value)
			end
			table.clear(originals)
		end,
		text = function()
			local lines = {}
			for key, old in originals do
				local new = LiveNumbers.read(root, key)
				if LiveNumbers.differs(new, old) then
					table.insert(lines, LiveNumbers.change(key, new, old))
				end
			end
			table.sort(lines)
			return lines
		end,
	}
end

return LiveNumbers
