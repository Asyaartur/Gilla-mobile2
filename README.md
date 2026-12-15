# Gilla Mobile

Mobile take on a Gorilla Tag-style game. Godot 4.3, all placeholder models (primitive shapes).

## Controls
Normal mode
- Left joystick (bottom-left) = left hand, right joystick (bottom-right) = right hand
- Stick up/down swings the arm up/down (slam down to push off the ground), left/right swings sideways
- Push off ground, walls and pillars to move; release mid-swing to keep your momentum

Easy run (menu button, top-right -> Settings -> Easy run)
- Left joystick = run, JUMP button on the right

Drag anywhere else on the screen to look around.

## Build the APK on GitHub
1. Push this folder to a GitHub repo (branch `main`)
2. Open the **Actions** tab -> "Build Android APK" (runs on push, or press "Run workflow")
3. Download the `Gilla-mobile-1` artifact, unzip, and install `Gilla-mobile-1.apk`

## Monkeys and the Grinner
- Everyone is a legless monkey. 12 monkeys wander around the map (they respawn 10s after losing their head; lost arms grow back after 20s).
- **AI Grinner**: a big dark monkey with red eyes who hunts you while you play as a normal monkey. Each grab rips an arm (left, right), the third rips your head and you respawn.
- **Be The Monster** (top right, next to settings) -> pick **Grinner** to play as him (pick Monkey to go back). The AI Grinner goes away and the monkeys run from you.
- As Grinner a **GRAB** toggle button appears at the bottom middle.
  - Normal controls: with GRAB on, your hands latch onto a monkey when they touch it (body, head or an arm). Hold the body with one hand, grab an arm with the other, then spread your hands apart to rip the arm off. Body + head ripped the same way kills it. Grabbing both its arms and pulling apart rips both.
  - Easy run: with GRAB on you grab the nearest monkey automatically and rip it apart piece by piece (arm, arm, head). Toggle GRAB off to let go.

## Using your own rigged model
Copy your model to `models/monkey.glb` (optional: `models/grinner.glb` for the AI Grinner). Arms and head do not need to be separate meshes: ripping shrinks the head / arm bones to nothing. See `models/README.txt`. Settings (facing, size, bone names) are at the top of `monkey_model.gd`.

## Animation
Rigged monkeys are animated in code: arms swing while they walk or flee, the Grinner raises his arms when chasing. If your model has its own animations named like `walk` / `idle`, those are used instead. Monkeys are size K at the top of `monkey.gd` (0.65).

## You are a monkey
Your own body uses `models/monkey.glb`; pressing **Be The Monster -> Grinner** swaps it to `models/grinner.glb` (or a dark, bigger monkey.glb). The camera is third-person by default (Settings -> Third person to switch to first person). In normal mode your model's arms follow your joystick hands; in Easy run they swing as you run.

## Spawn platform
You spawn (and respawn) on the platform with the SPAWN sign, on the green pad. Monkey NPCs stand still; set `STAND_STILL := false` in `monkey.gd` to make them wander and flee again.

## First person
With a rigged model you see your own model's arms (and a bit of chest) in first person; the head is hidden so it doesn't block the view. The arms stretch up to ~2x so the hands reach where your joystick hands are (limits: MIN_REACH / MAX_REACH in `rig_modifier.gd`).

## Tuning
- `GRINNER_YAW_DEG` (monkey_model.gd): turns grinner.glb to face forward; `MODEL_YAW_DEG` is the same for monkey.glb. Try 0 / 90 / 180 / -90 if a model faces the wrong way.
- `CAM_PIVOT_Y`, `CAM_TP`, `CAM_FP` (player.gd): camera height / distance for the monkey and the Grinner.
- `MIN_REACH` / `MAX_REACH` (rig_modifier.gd): how much the arms may stretch (length only).

## Better grabbing / camera settings
- Bigger grab areas, hands are gently pulled toward nearby monkey parts (aim assist), the hand that is free has an even bigger reach for the monkey you already hold, and ripping needs less spreading (`RIP_STRETCH` in player.gd). Messages tell you what you grabbed and when to pull your hands apart.
- Settings now has **Camera height** and **Camera distance** (- / +) so you can set the camera the way you like; they apply to the monkey and the Grinner.

## First person only
Third person was removed. The head is always hidden (all head / neck / face bones). Settings has **Camera height** and **Camera forward** (- / +). The monkey camera now starts at the height of "2.00"; the Grinner camera sits further forward.

## Sizes and joysticks
- NPC monkeys: `K` in monkey.gd (0.5). Player monkey: `MONKEY_SCALE` / `MONKEY_K` in player.gd (0.7 / 0.63); the Grinner keeps full size.
- Joystick range: `RADIUS` in touch_controls.gd (100).

## Controls and grabbing
- Settings -> **Controller sensitivity** (x0.5 - x3.0): higher = less finger travel for a fully pushed stick (the ring shows the range). Stick start zones are also bigger now (outer 38% of each side).
- Grab hit areas are capsules: the whole torso, the head, and each arm from shoulder to hand. Arms and head are preferred over the body, so they are easier to hit.
- The Grinner is a bit smaller: `GRINNER_SCALE` / `GRINNER_K` (player.gd), `0.9` in grinner.gd.
