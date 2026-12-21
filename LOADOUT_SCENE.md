# Loadout scene

The survivor loadout menu (`/survivor`) can show the player's character in a real
place in the map instead of its black viewport. When the menu opens and Workspace
has a model named `LoadoutScene`, the camera flies into the scene. A copy of the
player's character stands there idling, and the menu's background turns
see-through: only the grime at the sides and the dark screen edges stay. Without the model,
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
7. Light it with lamps (PointLights or SpotLights), fog and Atmosphere as you
   like. Lighting service settings apply as everywhere else in the map, so a
   roof keeps daylight out. See **How bright** below.

## How bright

The menu lays see-through grime over the sides of the screen and darkens the
screen's edges a little, so the room has to be brighter than it looks in
Studio to read well behind the menu. The placeholder from `/scene` is a good
guide:

- **A key light over the character:** a PointLight with Brightness about 4 and
  Range about 34, a little in front of and above the stand, with Shadows on.
- **A soft fill from the camera's side:** a second PointLight with Brightness
  about 1.2 and Range about 30, warm white, Shadows off. Without it, the side of
  the character facing the camera goes black.
- **Surfaces that aren't near-black:** the placeholder's floor is about
  RGB 58, 57, 56 and its walls about 82, 78, 74. Very dark materials swallow
  the light.
- **A quick test:** with the menu open, the character's face and the wall
  right behind it should be clearly visible between the left side and the
  WEAPONS column.

The darkening over the scene can be changed with `WorldVignetteSize`,
`WorldVignetteOpacity` and `WorldVignetteLayers` under `Scene` in
`src/shared/ArmoryUiConfig.luau`. The grime is `Textures.Smear`, with
`GrimeImageTransparency`, `GrimeImageColor` and `FlipGrime` (mirrors it left to
right) under `Scene`.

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
| `Placeholder` | everything `/scene` builds: room and colours, crates, the lamp and the fill light, marker positions |

## The shop uses it too

The Saviors/Hunters shop (B) shows the selected monster in the same scene:

- The camera goes to **`ShopCamera`** if the scene has a part with that name,
  otherwise to `SceneCamera`. It is turned so the stand is in the middle of the
  screen (`Stage.StandScreenX` in `src/shared/ShopUiConfig.luau`; a negative
  value keeps the part's own direction).
- The monster stands on **`ShopStand`** if there is one, otherwise on
  `SceneStand`. Big rigs are shrunk until they fit the view (`Stage.TopMargin`,
  `Stage.WidthShare`).
- Each tab has its own light: a red rim and dark fog for Hunters, a cold blue
  rim and mist for Saviors (`Moods`). If `Lighting` has an `Atmosphere`, its
  values are changed; otherwise Lighting's own fog is. Everything goes back
  when the shop closes.
- Without a scene, the shop uses a viewport over its dark backdrop instead
  (`StageViewport`).
