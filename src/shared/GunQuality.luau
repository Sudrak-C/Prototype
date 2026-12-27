--!strict
-- What the guns may cost: how much of everything there can be at once, how far away it's
-- still shown, and how often the network is told. Only looks and traffic; nothing here
-- changes what a shot does.
-- `On` is only ever changed by the test panel (client/GunLab), on that one screen.

local GunQuality = {
	-- Studs. Up to Near everything is shown; up to Far only the tracer, the flash and the
	-- sound; beyond that nothing, and the server doesn't even send it.
	Near = 80,
	Far = 260,

	-- At once, on one screen, for all guns together. The oldest makes room.
	Max = {
		Tracers = 24,
		Casings = 16,
		Impacts = 12, -- puffs on walls and bodies
		Lights = 2, -- lit by a muzzle flash
		Sounds = 32,
		VoicesPerSound = 12, -- copies of one sound that can overlap
		DamageNumbers = 14,
	},
	-- Of one shot (a shotgun has 9 pellets).
	PerShot = { Tracers = 6, Impacts = 3 },

	Network = {
		ShotSeconds = 0.1, -- the shots of fast guns are told to the others this often...
		GroupFrom = 6, -- ...when they fire at least this many a second; others at once
		AmmoSeconds = 0.1, -- the shooter's ammo while firing; reloads and swaps at once
		AimSeconds = 0.1, -- where someone aims, at most this often...
		AimChange = 3, -- ...and only after turning this many degrees
	},

	HudSeconds = 0.1, -- the hotbar looks for changes of its layout this often

	On = {
		Tracers = true,
		Flash = true,
		Light = true,
		Casings = true,
		Smoke = true,
		Impacts = true,
		Sounds = true,
		DamageNumbers = true,
		Poses = true,
		Camera = true,
		Hud = true,
		Others = true,
	} :: { [string]: boolean },
}

return GunQuality
