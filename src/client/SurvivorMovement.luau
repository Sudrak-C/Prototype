--!strict
-- HOOK: the Survivor's own movement goes here.
--
-- client/Round calls these on the Survivor's own client, and for nobody else:
--   start(char, humanoid, root)   their body for the round is ready
--   step(dt)                      every frame after that, before physics
--   stop()                        the round is over, they died or the body went
-- They do nothing yet, so the Survivor walks, jumps and sprints like everyone.
--
-- Things to know when adding movement:
--   * Walk speed belongs to the server (server/Combat/Movement: base x sprint x
--     buffs x slows). Don't set Humanoid.WalkSpeed here; move with a
--     LinearVelocity or an impulse, or ask the server for a Buffs.add.
--   * Don't move while `char:GetAttribute("MoveLocked")` or "Stunned" is true
--     (pulling a lever, stunned) or while `root.Anchored` (carried).
--   * The body is turned by client/CameraLock.
--   * Space is taken while a lever is pulled (client/Round/LeverInput).

local SurvivorMovement = {}

function SurvivorMovement.start(_char: Model, _humanoid: Humanoid, _root: BasePart) end

function SurvivorMovement.step(_dt: number) end

function SurvivorMovement.stop() end

return SurvivorMovement
