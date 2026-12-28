--!nocheck
-- What the tests know of the models in GunPack, which are in the place and not in the repo:
-- places on them from Root, before Scale.
local v = require("@lune/roblox").Vector3
return {
	Warden = { left = v.new(-0.1, -0.02, -0.26), muzzle = v.new(0, 0.45, -1.03), mag = v.new(0, 0.035, -0.022), magHeight = 0.781, bolt = v.new(0, 0.424, -0.407) },
	Wasp = { left = v.new(0, 0.12, -0.51), muzzle = v.new(0, 0.315, -1.07), mag = v.new(0, -0.049, 0.003), magHeight = 0.666, bolt = v.new(0, 0.453, 0.319) },
	Shrike = { left = v.new(0, 0.02, -0.9), muzzle = v.new(0, 0.145, -1.4), mag = v.new(0, -0.281, -0.551), magHeight = 0.817, bolt = v.new(0, 0.152, -0.642) },
	Kodiak = { left = v.new(0, 0.25, -1.18), muzzle = v.new(0, 0.345, -2.43), mag = v.new(0, -0.058, -0.691), magHeight = 0.782, bolt = v.new(0.061, 0.385, -1.075) },
	Ranger = { left = v.new(0, 0.4, -1.24), muzzle = v.new(0.01, 0.45, -2.44), mag = v.new(0, 0.027, -0.644), magHeight = 0.803, bolt = v.new(0, 0.452, -0.357) },
	Mule = { left = v.new(0, 0.17, -1.8), muzzle = v.new(0, 0.32, -2.8), bolt = v.new(0.013, 0.305, -0.853), pump = true },
	Breaker = { left = v.new(0, 0.14, -1.57), muzzle = v.new(0.01, 0.32, -2.77), bolt = v.new(0.075, 0.32, -0.548), pump = true },
	Hail = { left = v.new(0, 0.05, -1.03), muzzle = v.new(0, 0.485, -2.69), mag = v.new(0, 0.114, -0.583), magHeight = 0.894, bolt = v.new(0.101, 0.502, -0.55) },
}
