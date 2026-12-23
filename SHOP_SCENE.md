# Shop scene

The Saviors/Hunters shop (B) shows the selected monster in a real place in the
map. It uses the first of these that Workspace has:

1. a model named **`ShopScene`**, the shop's own
2. the survivor loadout menu's `LoadoutScene` ([LOADOUT_SCENE.md](LOADOUT_SCENE.md))
3. neither: a viewport on a dark background

## Try it first

Type `/scene shop` in chat (developers only). It builds a placeholder high above
the map: a clearing in a night forest, with thick trees, rocks and two lanterns.
Open the shop to see it. Type `/scene shop` again to remove it. It never touches
a `ShopScene` you built yourself.

It looks like daytime until you open the shop, because the night only exists
while the shop is open.

## Build your own

1. Build the spot anywhere in Workspace, away from where players walk.
2. Group it into a **Model named `ShopScene`** directly in Workspace.
3. Inside it (at any depth), add two parts:
   - **`SceneStand`**: its **bottom face on the ground** where the feet go. The
     monster faces the stand's **front face**. Turn that towards the camera, or
     a little to one side.
   - **`SceneCamera`**: only its **position** matters. The shop turns the camera
     itself, so the monster is in the middle of the gap between its two sides.
     About 19 studs from the stand and 5 studs up works well.
4. Make both **invisible and not solid**: Transparency 1, CanCollide off,
   CanQuery off, CanTouch off, Anchored on.
5. Add a number attribute **`FieldOfView`** to `SceneCamera`. 40 is a good
   start. Without it the player's own field of view is kept.
6. If the place uses **StreamingEnabled**, set the model's **ModelStreamingMode
   to Persistent**.

## What to keep in mind

- **Size:** every monster is scaled to about the same height on screen, so it
  doesn't matter how big the rigs are. At 19 studs with a FieldOfView of 40, it
  ends up about 9 studs tall. Build the trees to match, and leave about 5 studs
  free on every side of the stand.
- **What's visible:** on a 16:9 screen the left panel covers the left 37% and
  the right side the right 32%. Put the best parts just left and right of the
  monster, and overhead. Wider screens show more, so fill in the sides too.
- **Overhead:** at 20 studs behind the stand, the top of the screen is about
  19 studs up. Leaves hanging down to about 14 frame the monster's head. Leave
  gaps between the trees for the stars.
- **Behind it:** keep the 6 studs behind the stand clear, so the rim lights
  reach the monster.
- **Light:** the shop makes the night, the stars, the fog, a soft light on the
  monster's front and the rim lights. You only add small lights of your own,
  like lanterns. To see roughly what you'll get while building, set Lighting's
  ClockTime to 0 and its Ambient to 30, 50, 55, then put them back.

## The light

While the shop is open, and only on that player's screen:

| Tab | Rim light | Fog |
|---|---|---|
| Hunters | red | dark |
| Saviors | cold blue | teal mist |
| Roll List | none | dark teal |

In `ShopScene` it's also night, with a starry sky. The map's own Sky and
Atmosphere are taken out meanwhile. In `LoadoutScene` only the rim and the fog
change. Everything goes back to the map's own values when the shop closes.

## Settings

All in `src/shared/ShopUiConfig.luau`:

| Setting | What it does |
|---|---|
| `Stage.Scenes` | the Workspace models it looks for, best first |
| `Stage.HeightShare` | the monster's height, as a share of the screen's. Wide ones get smaller so they stay in the gap |
| `Stage.FeetScreenY` | where its feet are on screen |
| `Stage.TopMargin` | how close to the screen's top a `DisplayScale` may bring it |
| `Stage.AimCamera` | `false` uses `SceneCamera`'s own direction |
| `Stage.Rim...`, `Stage.Key...` | where the rim lights and the front light are |
| `Moods` | each tab's rim colour and fog |
| `Night` | time of day, ambient light and stars |
| `Scene` | everything `/scene shop` builds |

Per monster, in `src/shared/ShopConfig.luau`:

| Setting | What it does |
|---|---|
| `DisplayScale` | x its size in the shop only, as far as it fits between the panels and under `Stage.TopMargin`. Default 1; the Wendigo has 1.15 |
| `IdleAnimation` | the idle it plays in the shop. The game's own idle is in `AnimationConfig` and isn't used here, so set both. `""` leaves it standing still |
