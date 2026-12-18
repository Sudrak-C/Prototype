--!strict
-- One colour shared by many layers: the role tint of the open tab (or the
-- armory's neutral one). Each layer is bound once; set() moves all of them to
-- a new colour together.

local TweenService = game:GetService("TweenService")

export type Tint = {
	get: () -> Color3,
	-- `map` turns the tint into this layer's colour; none = the tint itself.
	bind: (object: Instance, property: string, map: ((Color3) -> Color3)?) -> (),
	set: (color: Color3, seconds: number) -> (),
}

type Binding = { property: string, map: ((Color3) -> Color3)? }

local Tint = {}

function Tint.new(color: Color3): Tint
	local current = color
	local bound: { [Instance]: Binding } = {}

	local function valueFor(binding: Binding): Color3
		return if binding.map then binding.map(current) else current
	end

	return {
		get = function()
			return current
		end,
		bind = function(object, property, map)
			local binding = { property = property, map = map }
			bound[object] = binding;
			(object :: any)[property] = valueFor(binding)
			object.Destroying:Connect(function()
				bound[object] = nil
			end)
		end,
		set = function(new, seconds)
			current = new
			local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			for object, binding in bound do
				if seconds > 0 then
					TweenService:Create(object, info, { [binding.property] = valueFor(binding) }):Play()
				else
					(object :: any)[binding.property] = valueFor(binding)
				end
			end
		end,
	}
end

return Tint
