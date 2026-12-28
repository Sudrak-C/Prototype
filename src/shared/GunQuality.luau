--!strict
-- What the guns may cost: how much of everything there can be at once, how far away it's
-- still shown, and how often the network is told. Only looks and traffic; nothing here
-- changes what a shot does.
-- `On` is only ever changed by the test panel (client/GunLab), on that one screen.

local GunQuality = {
	-- Studs. Up to Near everything is shown; up to Far only the tracers, the flash and the
	-- sound; beyond that nothing, and the server doesn't even send it.
	Near = 80,
	Far = 260,

	-- At once, on one screen, for all guns together. The oldest makes room.
	Max = {
		Tracers = 24,
		Casings = 16,
		Impacts = 18, -- puffs on walls and bodies: two shotguns at once
		Lights = 2, -- lit by a muzzle flash
		Sounds = 32,
		VoicesPerSound = 12, -- copies of one sound that can overlap
		DamageNumbers = 14,
	},
	-- Of one shot. A shotgun has 9 pellets, and each has its own tracer and its own puff on a
	-- wall; on bodies a few are enough.
	PerShot = { Tracers = 9, Walls = 9, Bodies = 3 },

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
