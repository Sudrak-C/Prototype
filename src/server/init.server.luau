--!strict
-- Server entry point: starts each system.

require(script.Commands).init()
require(script.Combat.HitboxDebug).init()
require(script.Combat.Melee).init()
require(script.Combat.Parry).init()
require(script.Attacks.M1).init()
require(script.CharacterService).init()
require(script.AbilityService).init()
require(script.Dummy).init()
require(script.DummyAttack).init()
