# Loadout scene

The survivor loadout menu (`/survivor`) can show the player's character in a real
place in the map instead of its black viewport. When the menu opens and Workspace
has a model named `LoadoutScene`, the camera flies into the scene. A copy of the
player's character stands there idling, and the menu's background turns
see-through: only the ink smears and the dark screen edges stay. Without the model,
the menu works as before.

## Try it first

Type `/scene` in chat (developers only). It builds a placeholder room high above
the map: a dark floor, walls, a ceiling, a few crates and one lamp with a
PointLight. Open the loadout menu to see it. Type `/scene` again to remove it. It
never touches a `LoadoutScene` you built yourself.

## Build your own

1. Build the spot anywhere in Workspace, away from where players walk. The
   real character stays where it is, so a player standing nearby would show up
   in the shot.
2. Group it into a **Model named `LoadoutScene`** directly in Workspace.
3. Inside it (at any depth), add two parts:
   - **`SceneCamera`**: the camera goes to this part's CFrame and looks out of its
     **front face**. Point the front face at the character. Leave room on the
     left of the shot for the menu's left side (about 46% of the screen) and on
     the right for the weapons (about 17%). The character looks best a little
     right of the screen's middle.
   - **`SceneStand`**: put its **bottom face on the floor** where the feet go.
     The character faces the stand's **front face**. Turn it partly toward the
     camera for a three-quarter view.
4. Make both markers **invisible and not solid**: Transparency 1, CanCollide off,
   CanQuery off, CanTouch off, Anchored on.
5. Optional: add a number attribute **`FieldOfView`** to `SceneCamera` (for
   example 45) for that shot's zoom. Without it the player's own field of view is
   kept, unless `LoadoutSceneConfig.FieldOfView` sets one.
6. If the place uses **StreamingEnabled**, set the model's **ModelStreamingMode
   to Persistent**. Otherwise far-away parts may not be on the player's screen
   yet, and the menu falls back to the viewport.
7. Light it however you like: lamps with PointLights or SpotLights, fog,
   Atmosphere. Lighting service settings apply as everywhere else in the map, so
   a roof keeps daylight out.

## What happens

- **Opening:** the camera switches to Scriptable and flies to `SceneCamera` in
  0.6 s (Sine InOut).
- **The character:**
  - A copy of the player's own character appears on `SceneStand`, playing the
    character's own idle animation.
  - The copy exists only on that player's screen, so players opening the menu
    at the same time never see each other's copies.
  - The real character is never moved.
- **Turning:** dragging across the middle of the screen turns the character.
  Equipping something makes it turn toward the camera and back.
- **Closing:** the camera flies back to where it was, then gets its old camera
  type again (normally Custom). The camera lock carries on as before.

## Settings

Settings are in `src/shared/LoadoutSceneConfig.luau`:

| Setting | What it does |
|---|---|
| `ModelName`, `CameraPart`, `StandPart` | the names the menu looks for |
| `CameraTime`, `CameraStyle`, `CameraDirection` | the camera's flight |
| `FieldOfView` | 0 keeps the player's own |
| `IdleAnimation` | `""` uses the character's own idle |
| `DragSpeed` | degrees per pixel of dragging |
| `Placeholder` | everything `/scene` builds: room, crates, lamp, marker positions |
