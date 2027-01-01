# Plan: a better-looking Contact at the same frame rate

A first look at version 0.33.0, from running the game, its pictures and its code. `visual-review-prompt.md` asks an agent to
check and deepen it. Nothing here is built yet.

## A realistic target

Warzone has scanned worlds and motion-captured animation made by very large teams. Contact cannot match that amount of detail.
It can come close in what a player notices most in a fight: light and colour, gunfire, impacts, how the gun moves, and how
clean the screen is. It can do better at clarity: thin smoke, readable shade and steady frames are already rules here.

The base is stronger than "needs a new look" suggests. Photographed surfaces, baked bounce light, simulated explosions,
recorded soldier movement and ragdolls are in place. Most of the gap is in the layer on top.

## Frame time today

`bench` at 2560x1440 on an M2 Max, in ms for each frame. A frame has 16.7 ms at 60 frames a second.

| Place | Medium | High |
| --- | --- | --- |
| Kestrel Yard, six places | 3.2 to 5.9 | 6.5 to 8.9 |
| Gannet Island, Town | 12.1 to 13.3 | 12.1 to 14.1 |
| Gannet Island, Woods | 8.3 to 9.1 | 12.6 to 13.0 |
| Gannet Island, other places | 3.9 to 6.2 | 5.7 to 8.8 |

- Island numbers are from after a first pass, which is slowed by warming up (Town took up to 31.6 ms). They are rough: seven
  frames a place, one or two runs. Town costs about the same at both settings, so something other than pixels may set its pace.
- **Town and Woods set the budget.** Kestrel Yard has room to spare.
- Slower Apple Macs and Intel Macs were not measured. They are the real limit, so measure on one before phase 3.

## Phase 0: measure properly

- Let `bench` turn `Settings.steady` off, warm up first and time more frames. Otherwise it can hide what a change costs.
- Repair `parts`, then use it to find what holds Town back. It now stops with an error on Gannet Island
  (`tests/parts.gd:47`), and elsewhere reads 16 to 17 ms for everything, as if held to 60 frames a second. Time won in Town
  pays for the rest.
- Fix a set of pictures for each level, to compare before and after.

## Phase 1: the most gain for almost no frame time

| Work | Now | Change |
| --- | --- | --- |
| HUD and menu style | The engine's fallback font, flat boxes, words in the kill feed | One licensed typeface, weapon icons in the feed, one spacing and colour system, short easing on hits, awards and panels |
| Colour | One tone mapping for all, small changes of exposure and saturation | A grade for each level through the environment's colour correction, checked for how well soldiers stand out |
| Gun motion | Springs and key poses | Overshoot and settling after recoil, stops and turns; small differences between shots; clearer beats in reloads. At the hip only, so that aim stays exact |

## Phase 2: gunfire and impacts

| Work | Now | Change |
| --- | --- | --- |
| Muzzle flash | Three quads with a round gradient, the same for every gun a soldier carries | Flash pictures by type of gun and muzzle device, a wisp of smoke after a burst that never covers the sight |
| Impacts | New particle nodes for every hit; sparks are cubes | Shared pools first, then sparks that stretch and bounce, heavier chips, dust that differs by surface |
| Explosions | Simulated fire and dust, one light, clods | A short shock ring on the ground, embers, debris that stays a while. Smoke no thicker and no longer than now |
| Hits on soldiers | One small puff and a flinch | A burst that differs for cloth, plate and helmet |

Pools come first because they should cut the time each hit costs, which pays for the richer look. That is a guess to test
with `perf` and `blasts -- cost`.

## Phase 3: light and picture

These cost time for every pixel. Try each alone, keep it only if it earns its cost, and put most of them on High only.

- **Reflections:** more probes where there is metal, glass or wet ground; then screen-space reflections at half size on High.
- **Smoother edges:** try temporal smoothing or MetalFX temporal upscaling against today's FXAA and 2x MSAA. It may leave
  ghosts behind soldiers and swaying plants, which would rule it out.
- **Contact with the ground:** compare the shading under props and boots with what ambient occlusion gives now.
- **Haze:** stays as thin as it is, since it hides people at a distance.

## Phase 4: the world and the soldiers

The most work, and where the gap to Warzone will stay widest. Take one level at a time.

- Kestrel Yard: a finer shape and surface for the quarry hills, and trim on bare walls and roofs.
- Gannet Island: break up wide roads and lawns, with Town's frame time paid back first.
- Soldiers: starts, stops and sharp turns, and a wider range of hit reactions. This may need more Mixamo recordings, which
  stay out of the repository.
- Baked light is worked out again for every level that changes.

## Rules for every change

- Pictures before and after, at all three settings and with OpenGL.
- `bench` before and after, `perf -- firsts` still at none, and `pace` on the island.
- New effects go into `Effects.rehearse`, new assets into both credits files, and the README section is updated.
- Nothing hides a soldier on one setting only. Nothing moves the aimed sight or the camera off the line of fire.
- Each phase is one or more pull requests of its own, and the owner decides after each.

## Where to start

Phase 0, then the HUD and the gun's motion from phase 1, then the pools and the muzzle flash from phase 2. That covers what
is on screen every second of play, and should cost little or no frame time.
