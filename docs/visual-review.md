# Visual review of Contact

Made on 1 January 2027 at commit `a5b1d3e` (0.33.0 and a tidy-up), following [visual-review-prompt.md](visual-review-prompt.md).
Godot 4.7.2 on an M2 Max. No game code, data or assets were changed.

Each statement is marked **seen** (in a picture), **measured** (timed or read from pixels) or **inferred** (from the code). The
comparison with Warzone is from general knowledge of that game; no pictures of it were set beside these.

**Group A has been built since.** The findings below describe the game before it. What came of them:

- **1, white ground:** mended at all three settings with OpenGL. The cause on Low was the same: textures that are only declared take up room
  too. With OpenGL the ground goes without bumps and road damage. Still not seen on an Intel Mac.
- **2, haze:** .002 in every level but Kingpost (.001) and Blackwell (.006, left as it was). How much soldiers stand out from what is
  beside them on High, as a share of Low: Kestrel Yard 84% before and 93% after, Nightjar Junction 57% and 89%, Talon Down 91% and 99% (one soldier), Highline 83% and 86%,
  Undertow 87% and 91%. Deadweight was compared by eye only. No fog was added in the halls, as it would hide people there.
- **12, trees:** it held. The far kind of tree took no shadow and was lit from above. It now takes shadow and is lit on the side that is
  seen, and the woods look alike at all settings. No cost could be measured.
- **15, tools:** `parts` runs on the island, `bench` and `parts` wait for the round to show and time more frames, and `look` draws a level as the game
  does.

**Group B has been built since, too.** Its cost is below, with that of the other groups.

- **3, muzzle flash:** 16 drawn shapes and three kinds by the gun's class, in `effects.gd` and not in `data/weapons.json`, as it is only for show.
  Smoke has a `MultiMesh` of its own: in the one for rockets, a long burst would have used up the rockets' smoke.
- **5, hits:** sparks are streaks that cool, dust leaves fast and then hangs, and cloth, plate and helmet look different. Sparks do not
  bounce; a few slow ones fall instead.
- **10, blasts:** stones, embers and a low ring of dust.

**Group C has been built since, too.**

- **4, lettering and kill feed:** Barlow and Barlow Condensed everywhere but on signs in the levels. The feed shows the gun's outline, a ring for a
  hit to the head and an edge on what is about the player. Support, cars and the like are still words. Rounds jump on a shot and lost health drains. Hit marks already drew in
  within .09 s, so they stayed as they were.
- **14, menus:** lighter panels, an amber edge under the pointer, .1 s between screens, and a dark stage with one warm and two cold lights in the armory.

**Group D, surfaces and colour, has been built too.**

- **6, rust:** clean edges close by, and more of it near the ground. Placing it by nearness to edges was not done: the shader does not know where edges are.
  Corrugated iron, siding, tiles and shingle had also been imported without mipmaps or compression. That is repaired.
- **8, glass:** one shader for every window that nobody can see through.
- **9, colour:** a grade for each level. A soldier was photographed at 7 to 13 places a level with the grade on and off (Medium; Kingpost on Low and High).
  On every level they came out lighter, and on average stood out as much or more. At some places, most on Talon Down, they stand out a little less.
  Rain and swell on Deadweight move more between two pictures than the grade does, so there it says little.

**Frame time of groups A to D together**, against version 0.33.0, on an M2 Max at 1920 x 1080, one undisturbed run each:

| Level | Medium | High |
| --- | --- | --- |
| Kestrel Yard | 3.2 to 4.4 ms before, 3.2 to 3.9 after | 6.6 to 8.9 before and after |
| Kingpost | 3.2 to 3.7 before, 3.3 to 3.8 after | 6.3 to 7.5 before, 6.3 to 7.6 after |
| Deadweight | 3.2 to 4.2 before and after | 5.7 to 9.0 before, 5.7 to 9.1 after |
| Gannet Island, Town and Woods | 5.5 and 4.4 before, 5.3 and 4.5 after | 7.7 and 8.4 before, 7.7 and 8.7 after |

Much of Medium, and all of Low, sits at about 3.3 ms, as if something else held it there, so small costs do not show. Blasts cost the same as before, and gunfire
.2 ms at most. `perf -- firsts`
failed before (4 or 19 things prepared in the middle of a round, depending on what the bots drew) and now passes with none on three draws: muzzle flashes, tracers,
finishes and gear are prepared behind the cover. No Intel Mac was tried.

**Smoothness** (`pace` on Gannet Island, Medium, one minute a run, old and new in turn, after one run each to warm up). Frames over 20 ms: 5, 37, 18 and 41 before;
7, 3, 43 and 28 after. The worst frame was 22 to 26 ms before, 21 to 25 after, and none reached 30. So these changes made no difference that can be seen, but
both versions mostly fail the limit of 3. In the bad runs the late frames come about every 1.5 s, in both versions.

**That has been found since.** Bots in a person's squad looked for a new place to land every 1.5 s on their way down, both in the same tick, at 2 ms each: they went
through every place on the island, and then asked the whole map for the nearest ground. Both now look only close by (`Royale.low_spots_near`, `Level.walk_near`).
Ten things were also prepared about 3 s into each run, as the first parachute opened; those are now prepared behind the cover. Four runs each, in turn: 45, 1, 1
and 18 frames over 20 ms before, 7, 0, 0 and 2 after. What is left comes late in the run, in ticks of 8 to 10 ms, and was not looked into.

## 1. Verdict

Contact already has the expensive part: believable light, photographed surfaces, good soldiers and guns, and simulated fire.
It also has time to spare. On this Mac, Medium takes 3.3 to 7.2 ms a frame and High 5.5 to 10.5 ms, where 60 frames a
second allows 16.7. What separates it from Warzone is mostly craft in the small things seen every second: the flash, the
hit, the movement of the gun, the lettering. Most of those cost almost nothing to draw.

**Two faults come before any polish:**

1. **With OpenGL, which Intel Macs use, the ground of Gannet Island is white** at every graphics setting. This was seen with
   OpenGL on an Apple Mac. It needs a look on an Intel Mac before anything else.
2. **High graphics makes enemies harder to see than Low.** The lit haze washes out Kestrel Yard and Nightjar. A player who
   turns the graphics up is worse off, which breaks the rule that fairness comes before looks.

**The three changes that matter most after that:** a proper muzzle flash with smoke (finding 3), a typeface and a real kill
feed (4), and bullet hits that can be read at a glance (5).

**Out of reach:** Warzone's scanned worlds, its facial and motion capture, and its number of hand-made objects. Contact can
match its clarity, colour and the feel of its guns. It can beat it on steadiness and on a clean view.

## 2. Scorecard

5 is level with Warzone. The targets are for the groups in section 5.

| Area | Now | Target | Evidence |
| --- | --- | --- | --- |
| Light and colour | 3 | 4 | `haze.jpg`: Talon Down has real mood, while Kestrel turns brown on High |
| Materials | 3 | 4 | `ship.jpg`: good photographs, but the same rust everywhere, with blocky edges up close |
| World | 2 | 3 | `market.jpg`, `highline.jpg`: trucks and machines are plain boxes with flat grey windows |
| Gunfire | 2 | 4 | `fire.jpg`: the flash is a soft round ball, with no smoke |
| Impacts | 2 | 4 | `hits_006.png`: small pale puffs and white dots |
| First-person motion | 3 | 4 | Hands and guns are good in stills. The movement was judged from the code |
| Soldiers | 3 | 4 | `us_go_sprint.jpg` is good; `us_go_stop.jpg` and `us_hit.jpg` are weak |
| HUD and menus | 2 | 4 | `armory.png`: clear and orderly, but it looks like a tool, not a game |
| Steadiness | 4 | 4 | Low and even frame times once loaded. Flicker in motion was not judged |

## 3. Findings

Ranked by what a player gains for the frame time and the work. Size: S is under a day, M a few days, L a week or more.
Cost is for a frame on this M2 Max; a slower Mac pays several times as much.

### 1. The island's ground is white with OpenGL (S to M)

- **What is wrong.** Seen in `glisland.jpg` and `look_opengl_low.jpg`, against the same view with Metal in `look_metal.jpg`.
  Grass, road and forest floor are all white, so soldiers also stand out far more than they should. It shows in the
  project's own `tests/look.tscn` too, so the review tool did not cause it.
- **Cause at Medium and High (measured).** The shader fails to link: "Implementation limit of 16 active fragment shader
  samplers exceeded, fragment shader uses 18", and 20 and 21 in other variants. `scripts/view/island_ground.gdshader:5-25`
  declares 18 textures, and the engine adds its own.
- **Cause at Low: not found.** There the shader reported no error and the ground is still white. The likeliest reason is that all 18
  textures are still declared, which pushes some past the limit (inferred).
- **The change.** A version for OpenGL with at most 10 or 11 textures *declared*, not just used. Put the ground photographs
  in one `sampler2DArray` and the bumps in another, or leave the bumps out with OpenGL. `ground_for`
  (`gannet_island.gd:171`) already swaps shaders, so there is a place for it.
- **Cost.** None at any setting with Metal. Probably a little cheaper with OpenGL (estimated).
- **Risk.** None to fairness; it removes an unfairness. No new assets.
- **Proof.** `look` with `--rendering-method gl_compatibility` at QUALITY 0, 1 and 2, no "samplers" in the output, and a look
  on a real Intel Mac. `tests/bench` on the island.
- **Not known.** Whether Intel drivers fail in the same way, and which release it began in. The shader in 0.33.0 is the same.

### 2. Haze on High hides people (S)

- **What is wrong.** In `haze.jpg`, top row, the brick wall behind two soldiers is dark red on Low and Medium and pale brown on
  High. Measured in that crop: the darkest 5% rise from 0.17 to 0.32 and the middle from 0.23 to 0.39, while the brightest hardly
  change. Nightjar loses its black the same way. Talon Down hardly changes.
- **Where.** `game.gd:152-155` turns the lit haze on for High alone. Its strength is `haze` in `level.gd:24` (.008, used by
  Kestrel) and .012 in `night_yard.gd:30` and `cargo_ship.gd:38`.
- **The change.** Start at .003 for Kestrel and .005 for Nightjar and Deadweight. Keep the beams where they earn their
  place, with a `FogVolume` in the halls instead of haze over the whole yard.
- **Cost.** High: 0 more; the haze itself is 0.35 ms (measured on Kestrel). Low and Medium: 0.
- **OpenGL.** Not affected; it has no such haze.
- **Proof.** Soldiers at 25 and 45 m on all three settings. The difference between a soldier and the wall behind on High
  should be within 15% of that on Low.

### 3. Muzzle flash without shape or smoke (M)

- **What is wrong.** Seen in `fire.jpg`: a soft orange-pink ball that could be a lamp. `effects.gd:130` draws three quads
  with one 64-pixel round gradient for 0.035 s. Apart from a random size, every gun a soldier carries gets the same one. Only
  launchers make smoke (`effects.gd:launch`).
- **The change.**
  - A sheet of 4 by 2 star and tongue shapes, made by a script in `tools/`, with a white core and orange edges.
  - Three kinds by gun: pistol and submachine gun small, rifle star-shaped, shotgun and .50 wide. Put the kind in `data/weapons.json`.
  - A wisp of smoke after each shot and a thicker one after a burst: at most 6 puffs of 0.5 s in the `MultiMesh` that
    `trail` already uses, and never above 0.25 alpha.
- **Cost.** Low 0, Medium and High below 0.1 ms (estimated). Making a flash now takes 0.02 ms (measured).
- **Risk.** Smoke must not hide a target from the shooter, or the shooter from others. Keep it below the line of sight
  when aiming, and the same at every setting.
- **OpenGL.** The same quads; pass colours through `Materials.vertex`.
- **Proof.** `blasts` with `flash`, `rehearse` extended, `bench` before and after.

### 4. Lettering and kill feed (M)

- **What is wrong.** All text uses the engine's own fallback font (`hud.gd:242`, `big_map.gd:22`). The kill feed says "shot" or "grenade"
  in small words between the names (`hud.gd:846`). Health and ammunition are bare numbers and a white line (seen in every picture).
- **The change.**
  - Two OFL typefaces: a condensed one for numbers and headings, a plain one for text. Barlow and Barlow Condensed would suit;
    check the licence file on download.
  - Gun outlines in the feed instead of words, drawn once from the guns' own models by a tool, and a headshot mark.
  - Short movement on change: ammunition nudges on a shot, health drains behind the bar, hit marks snap in and out in 0.12 s.
- **Cost.** 0 to 0.1 ms at every setting (estimated). Same with OpenGL.
- **Assets.** The fonts go in `CREDITS.md` and `data/credits.json`.
- **Proof.** `fits`, and pictures from `shots` at 1280 by 720 and on a large screen.

### 5. Bullet hits are hard to read (M)

- **What is wrong.** In `hits_006.png` a hit is a small pale puff, and sparks are white dots. Sparks are cubes of 6 mm that
  live 0.28 s and do not stretch (`effects.gd:635`). A hit on a person is five small red puffs, the same for cloth, plate and helmet
  (`effects.gd:168`).
- **The change.**
  - Sparks as thin quads stretched along their path, 12 to 25 cm long at first, fading from white to orange, with one bounce for a few.
  - Dust that leaves the wall fast and then hangs: a first jet of 0.1 s, then a slower puff.
  - Different looks for cloth (dust and a little red), plate (grey chips) and helmet (sparks). The rules already
    tell of a headshot (`hit_landed`, `match.gd:9`). Plates are not in that signal, so that part needs a look first.
- **Cost.** Below 0.2 ms at every setting (estimated). One hit now takes 0.16 ms of the processor at most, over half of it
  finding the place of the hole; 40 alive at once add 0.16 to 0.24 ms (measured).
- **Risk.** Dust from a wall can hide someone. Keep it under 0.5 m wide and gone in 0.6 s.
- **OpenGL.** Stretching is done in the vertex shader, which works there.
- **Proof.** `blasts` with `hits`, `bench`, and a check that what is seen still matches what was hit.

### 6. Rust that repeats and breaks into blocks (M)

- **What is wrong.** In `ship.jpg`, view A, rust at arm's length has stair-stepped edges, and the same blotches cover walls,
  ceilings and machines. It shows on Kingpost too. `scanned.gdshader:61` finds rust by colour in the photograph with a fairly sharp
  threshold, which makes the photograph's own pixels visible (cause inferred).
- **The change.** Blend that edge with a finer noise texture at about 8 times the scale, widen the threshold close to the camera, and
  choose where rust may appear by height and nearness to edges instead of evenly.
- **Cost.** One more texture read, 0.1 to 0.2 ms on High (estimated). On Low leave the noise out.
- **OpenGL.** Count the textures: see finding 1.
- **Risk.** The baked light reads average colours. If those move, run `tools/bake_light.py` again.
- **Proof.** Pictures of Deadweight and Kingpost at 1 m and 10 m, `bench`.

### 7. Gun movement is smooth but without weight (L)

- **What is wrong (inferred from the code).** Raising, sprinting and sway ease towards their target and stop
  (`first_person_view.gd:596`). Guns with a magazine share one reload, stretched to fit (`first_person_view.gd:755`), and it is the same each time.
  Recoil is a proper spring with a small random twist, and is the best part.
- **The change.** Springs with a slight overshoot for sway, sprint and raising. A nudge of the gun when the magazine seats, with two or three
  small variations. Separate timing for pistols, rifles and machine guns, as data. A look-over of the gun on a key later.
- **Cost.** None that could be measured (estimated), on all settings and with OpenGL.
- **Risk.** The sight must stay on the line of fire, so the overshoot goes to zero as the aim closes. Reload times stay with the rules.
- **Proof.** `guns`, `aim`, `wrists`, `eyes`, and a recording, since stills cannot show this.

### 8. Windows and glass reflect nothing (S)

- **What is wrong.** Windows on trucks and buildings are flat grey panels (`market.jpg`, `highline.jpg`). The level's glass is one dark
  smooth material (`level.gd:95`), and some props use plain paint instead.
- **The change.** One glass shader that reads the sky at a low level of detail, with a stronger edge and some dirt, used for every
  window that cannot be seen through.
- **Cost.** Below 0.1 ms (estimated). Works with OpenGL.
- **Risk.** Only for panes nobody can see through now, or bots and people would see differently.
- **Proof.** `look` on Undertow, Highline and Kingpost.

### 9. Each level its own colour (M)

- **What is wrong.** Every level shares one contrast and, unless it sets its own, one exposure and saturation (`level.gd:358`).
  Kestrel, Undertow and Highline are all grey-brown. Shade on Kingpost and inside Highline is nearly black (seen).
- **The change.** A small colour table for each level, made by a script. First lift the shade: a soldier in shade must stay visible.
- **Cost.** 0.0 to 0.05 ms on High (measured on Kestrel). The same expected on Low and Medium.
- **OpenGL.** Not tried. If it does not work there, set exposure, contrast and saturation for each level instead.
- **Risk.** The same table at every setting. Needs finding 2 first, or it is tuned through haze.
- **Proof.** All nine levels at three settings, with soldiers in shade.

### 10. Blasts throw cubes (S)

- **What is wrong.** The fire is very good. The dirt in front of it is plain brown cubes (`near_010.png`; `_clods`, called from
  `effects.gd:447`).
- **The change.** Two or three rough stone shapes instead of a box, glowing embers that fall for a second, and a faint ring of dust
  along the ground in the first 0.15 s.
- **Cost.** Below 0.1 ms (estimated). Starting a blast takes 0.43 ms now (measured).
- **Risk.** The ring stays below knee height and is gone in 0.3 s. Smoke does not get thicker.
- **Proof.** `blasts` with `near` and `grenade`, `bench`.

### 11. Hits and stops on soldiers (L)

- **What is wrong.** A hit plays one recording whatever was hit (`motions.gd:183`), and in `us_hit.jpg` it can hardly be seen. When a runner
  stops, the legs are drawn together before they settle (`us_go_stop.jpg`, third row).
- **The change.** Turn the chest or head away from the shot by a spring on top of the recording, stronger for a heavy gun. Use a step
  to stop: finish the stride that is under way and plant the foot.
- **Cost.** Below 0.05 ms for 12 soldiers (estimated). All settings, and OpenGL.
- **Risk.** A bullet meets the head where it is drawn. The added turn must not move the head away from `Soldier.head()`, so keep
  it to the chest and arms unless `heads` proves otherwise.
- **Assets.** New Mixamo recordings would go in `motions.res`, which is never committed.
- **Proof.** `heads`, `strides`, `falls`.

### 12. Trees look different on Low (S to M)

- **What is wrong.** In `haze.jpg`, bottom row, the woods are paler and flatter on Low and dark under the crowns on High. A
  soldier against the trees looks easier to pick out on Low. Seen in one place, not measured.
- **The change.** Measure first, as in finding 2. If it holds, darken the far kind of tree that Low shows from nearer on
  (`growth.gd:59`), so that it matches.
- **Cost.** None. Works with OpenGL.
- **Proof.** `look` with `PEOPLE` in the woods at QUALITY 0, 1 and 2.

### 13. Trucks and machines are boxes (M for each level)

- **What is wrong.** Trucks in Undertow and Highline and the engines in Deadweight are boxes with cylinders
  (`market.gd:576`, `highline.gd:778`).
- **The change.** Cut corners, wheel arches, lamps, steps and mirrors in code, or one CC0 truck used in both levels. What stops bullets
  stays as it is, and the new shape must fill it.
- **Cost.** 0.05 to 0.1 ms (estimated), if merged into the level's meshes.
- **Risk.** What is seen must be what is hit. Bake the light again.
- **Proof.** `levels`, `map`, `bench`.

### 14. Menus without life (M)

- **What is wrong.** Flat grey rectangles, and a gun lit evenly on a plain background (`armory.png`). Apart from one
  bar, no movement was found in the menus.
- **The change.** After finding 4: one accent colour, lighter panels, changes of 0.1 s between screens, and the gun on a dark
  stage with a key light and a rim light.
- **Cost.** None during play.
- **Proof.** `fits`.

### 15. The measuring tools need repair (S)

Without this the later groups cannot be proved.

- `tests/parts.gd:47` stops on the island with "Invalid access to property or key 'mesh' on a base object of type 'null
  instance'". It must skip a `MultiMeshInstance3D` without a multimesh. On Kestrel it reads 16 to 17 ms for nearly everything,
  as if held at 60 frames a second, so its numbers cannot be used.
- `tests/bench.gd` leaves `Settings.steady` on, so sharpness can drop while it measures. It times 7 frames, and its first pass includes
  loading. It should turn that off, wait, and take the middle of about 120 frames.
- `tests/look.gd` does not call `Game.apply_quality`, so its pictures lack contact shading and haze.

## 4. Frame budget

Drawn at 2560 by 1440 with no frame limit and dynamic sharpness off. Each number is the middle of 120 frames; ranges cover the places in the level,
and repeats where there were any.

| ms | Low | Medium | High |
| --- | --- | --- | --- |
| Gannet Island now | 3.6 to 5.6 | 3.5 to 7.2 | 6.3 to 10.5 |
| Kestrel Yard now | 3.2 to 3.5 | 3.4 to 4.1 | 6.6 to 8.6 |
| After group A (faults) | same | same | same |
| After group B (gunfire) | +0.2 | +0.3 | +0.4 |
| After group C (HUD and menus) | +0.3 | +0.4 | +0.5 |
| After group D (surfaces and colour) | +0.3 | +0.6 | +0.8 |
| After group E (movement) | +0.4 | +0.7 | +0.9 |

The additions are estimates and run on from one group to the next. They fit at 60 frames a second on this Mac. At 120 (8.3 ms) High is
already over in some places.

What single effects cost on High (measured on Kestrel, two places, steady to about 0.05 ms):

| Effect | ms |
| --- | --- |
| Sun shadows | 1.0 to 1.2 |
| Bounced light on screen (SSIL) | 0.8 to 0.9 |
| MSAA 2x | 0.6 to 0.7 |
| Glow | 0.45 to 0.55 |
| Lit haze | 0.35 |
| Contact shading (SSAO) | 0.3 |
| *Added:* SMAA | +0.2 to 0.3 |
| *Added:* screen reflections, also at half size | +0.8 to 1.0 |
| *Added:* colour table | +0.0 to 0.05 |

If a group runs over, SSIL pays first: the levels already have baked light. The same tests on the island drifted by 0.5 ms, so they are
not listed. With moving bots, island and Kestrel at Medium stayed in the ranges above. An earlier reading of 12 to 14 ms on the island
was most likely taken while things were still loading.

The other levels, Medium and High: Talon Down 3.3 to 3.6 and 6.5 to 7.4, Kingpost 3.6 to 3.8 and 6.9 to 7.2, Undertow 3.7 to 4.2 and 7.2 to 8.7,
Deadweight 3.8 to 4.1 and 7.2 to 8.8, Highline 3.6 to 3.8 and 7.2 to 8.1, Blackwell 3.4 to 3.6 and 5.5 to 6.1, Nightjar 3.4 to 3.6 and 6.7 to 7.0.

## 5. Order of work

Each group is one pull request.

| Group | Findings | Size | Why here |
| --- | --- | --- | --- |
| **A. Faults and tools** | 1, 2, 12, 15 | M | Broken or unfair now, and the tools prove the rest |
| **B. Gunfire** | 3, 5, 10 | M | Seen every second, costs almost nothing |
| **C. HUD and menus** | 4, 14 | M | The quickest way to look like a finished game |
| **D. Surfaces and colour** | 6, 8, 9 | M to L | Needs the haze settled first |
| **E. Movement** | 7, 11 | L | Much gain, but hard to judge without playing |
| **F. Props** | 13 | M each | One level at a time, whenever there is room |

## 6. Rejected

- **Screen reflections (SSR).** 0.8 to 1.0 ms, and no difference worth it in the two Undertow views and one on Deadweight (`try.jpg`). OpenGL
  lacks them.
- **Pooling particles for speed.** One of the starting points. Each maker takes 0.02 to 0.04 ms, so there is little to win.
  Redraw them for looks (finding 5). First-use stutters are a separate question, below.
- **A new fire for blasts.** It is already the best effect in the game.
- **More blast smoke.** Bots see through it, so it would be unfair.
- **Changing the pink band on the island's horizon.** It is the edge of the area in Closing Ground (`edge.gdshader`) seen from inside, and
  players need to see it.
- **Blur in motion, film grain, lens dirt.** They hide people and blur the view.
- **Real-time global light (SDFGI).** The levels have baked light, and OpenGL lacks it.
- **Higher graphics settings than High.** The faults above are of craft, not of sharpness.

## 7. Not checked

- **An Intel Mac.** All OpenGL pictures come from an Apple Mac. OpenGL frame times were not taken. Kestrel's ground is paler with OpenGL as well;
  part of that is the missing road wear, and the rest was not explained. Of Nightjar
  Junction one view was compared and looked close. Pictures of Talon Down and Undertow were taken but not studied. Kingpost, Deadweight, Highline and Blackwell were not seen with it.
- **A slower Mac.** Everything ran on an M2 Max.
- **Flicker in motion.** Stills cannot show it. Temporal smoothing (TAA) costs about 0.5 to 0.95 ms more in place of MSAA. Apple's temporal
  upscaler cost about 4 ms more, but at full size, its worst case. Neither is rejected.
- **The feel of movement.** Recoil, sway and reloads were read in code and seen in stills, not played.
- **First-use stutters** from shots and blasts. The timings above are middles, which hide them.
- **A pale plane filling the view at B in Blackwell.** It may be the missile or a door very near the viewpoint.
- **Odd sleeve-like shapes in front of the camera** in one OpenGL picture of Kestrel's start. Not seen again, not explained.
- **Online play, the operation, jeeps and aircraft.** Not looked at.
- **The regression tests.** None were run, as no game code changed.

## Pictures

None are kept in the repository. To see finding 1 again:

```bash
LEVEL=island QUALITY=1 godot --rendering-method gl_compatibility --path . --resolution 960x540 res://tests/look.tscn -- <folder> "town=-20,+1.7,0>60,+1.7,0"
```

Leave out `--rendering-method gl_compatibility` for the same view with Metal.

**Which group should be built first?** The recommendation is A.
