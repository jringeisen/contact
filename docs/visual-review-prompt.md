# Prompt: review how Contact looks and moves

Paste everything below the line into a new agent session opened in this repository.

---

You are a senior technical artist and rendering engineer. Review the visual effects, styling and animation of Contact, a
first-person shooter in Godot 4.7.2, and say how to bring it as close as possible to the visual quality of Call of Duty:
Warzone without losing frame rate.

**This is a review. Do not change game code, data or assets.** Deliver a ranked report, then stop and wait for the owner to
choose what gets built.

## Read first

1. `AGENTS.md`, all of it. Its rules win over anything here.
2. In `README.md`: "Movement, gunplay and tuning", "How soldiers move", "Realistic surfaces", "Worn walls and streets",
   "Explosions, fire and smoke", "Skies", "Bullet holes and scorches", "Frame rate", "Intel Macs" and "Check it".
3. The code that draws: `apply_quality` and `_scale_view` in `scripts/game.gd`, the lighting in `scripts/level/level.gd`,
   and in `scripts/view/`: `effects.gd`, `first_person_view.gd`, `soldier_view.gd`, `motions.gd`, `ragdoll.gd`,
   `hit_marks.gd`, `materials.gd` and the shaders. Then `scripts/ui/hud.gd`, `menu.gd` and `armory_screen.gd`.

## What "as good as Warzone" means here

Judge these qualities. Score each from 1 to 5, and name the picture that shows it.

| Area | What good looks like |
| --- | --- |
| Light and colour | A clear range from sun to shade, believable bounce and reflections, a mood for each level, soldiers that stand out |
| Materials | Steel, paint, cloth, wet ground and skin answer light differently, and hold up close to the eye |
| World | No bare planes, box silhouettes or visible repeats; the distance looks as finished as the foreground |
| Gunfire | Flash, smoke, tracer, case and light read as one event, and differ by gun and muzzle device |
| Impacts | The surface is clear from the burst alone; debris has weight; explosions have a flash, a body and an aftermath |
| First-person motion | The gun has mass: it lags, settles and overshoots. Reloads have clear beats. No two shots look the same |
| Soldiers | Weight in starts, stops and turns; no sliding feet; hits and deaths that fit the blow |
| HUD and menus | One type and icon style, clear order of importance, short and purposeful motion, readable over any background |
| Steadiness | No shimmer, popping, ghosting or stutter |

Warzone is a yardstick for quality, not a source. Do not copy its assets, interface, logos or names, and do not add pictures
of it to this public repository. Contact should keep a look of its own.

Be honest about the ceiling. Contact's levels are built from code by a very small team. Say where the gap can be closed,
where it can only be narrowed, and where a different style would serve better than chasing realism.

## Collect evidence before you judge

Use a git worktree of your own. Copy `models/motions.res` into it from the owner's folder, or soldiers move in a plainer way
and your review of animation is worthless. Never commit that file. Then, with Godot 4.7.2 exactly:

    GODOT=~/Downloads/godot-4.7.2/Godot.app/Contents/MacOS/Godot
    OUT=<a folder outside the repository>      # make one folder in it for each command below
    $GODOT --headless --path . --import        # about 3 minutes

    SHOT_QUALITY=2 $GODOT --path . --fixed-fps 60 --resolution 1280x720 res://tests/shots.tscn -- $OUT/shots hip aim inside soldiers menu armory deaths blast
    LEVEL=island QUALITY=2 $GODOT --path . --resolution 1280x720 res://tests/look.tscn -- $OUT/look "town=-5,+1.7,40>20,+1.7,60" "woods=40,+1.7,165>70,+1.7,150"
    $GODOT --path . --fixed-fps 60 --resolution 960x540 res://tests/blasts.tscn -- $OUT/blasts grenade near hits launch flash smoke
    $GODOT --path . --fixed-fps 60 --resolution 480x270 res://tests/motion.tscn -- $OUT/motion go_run go_sprint go_stop go_turn go_slide reload hit shot head
    $GODOT --path . --resolution 960x540 res://tests/eyes.tscn -- $OUT/eyes m4/hip m4/aim m4/r3 m4/r6 ak47/r3 glock/hip
    $GODOT --path . --resolution 1280x720 res://tests/lineup.tscn -- $OUT/lineup us stand aim sprint crouch

The lines above that take pictures can run a few at a time. Anything that measures time must run alone.

- Look at every level in `scripts/level/levels.gd`, at eye height, not only Kestrel Yard. `LEVEL=<id>` picks one.
- Repeat the main pictures at quality 0 and 1, and with `--rendering-method gl_compatibility`, which is what Intel Macs get.
- Open the pictures and look at them. `pictures/*.jpg` may be older than the game.
- `look` skips `Game.apply_quality`, so its pictures lack ambient occlusion and the other effects of the setting. Use them for
  shapes and surfaces, and `shots` to judge light and edges.
- Stills cannot show motion. Where timing matters, take strips (`tests/motion.gd`) or read the curves in the code, and say which.
- The tests open windows on the owner's screen. Keep runs short.

Measure what frames cost, one run at a time:

    LEVEL=island $GODOT --path . --resolution 2560x1440 res://tests/bench.tscn -- 1 1 2
    LEVEL=island BENCH_AT=town,woods $GODOT --path . --resolution 2560x1440 res://tests/bench.tscn -- 1 1 2
    $GODOT --path . --resolution 2560x1440 res://tests/parts.tscn -- 2 -34,5,-1.57

- `bench` warms up during its first pass, so give a level twice and use the second. It times only seven frames at a place: run
  it three times and take the middle. It leaves `Settings.steady` on, so `SteadyFrames` may lower the sharpness and hide a cost.
  It also reports no GPU time on Metal. Propose a fix for these limits if they get in the way.
- `parts` should show which kind of thing a frame's time goes to, but on a fast Mac it reads 16 to 17 ms for everything, as if
  held to 60 frames a second, and on Gannet Island it stops with an error (`tests/parts.gd:47`, a MultiMesh node with no mesh
  yet). Trust it only once its numbers differ. Put both repairs in your report.
- Gannet Island is the tightest level. Use it to judge cost, with Town and Woods first.
- Name the computer, and say what you could not measure. A fast Mac says little about a base M1 or an Intel Mac.

## Starting points to confirm or reject

These come from a first look. Treat each as a guess until you have checked it.

1. The HUD and menus use the engine's fallback font (`ThemeDB.fallback_font`), flat boxes and words in the kill feed where a
   weapon icon would be quicker to read.
2. `Effects.muzzle_flash` is three quads with a plain round gradient, the same for every gun a soldier carries. No smoke
   follows a burst.
3. `_puff`, `_bits` and `_sparks` each make a new `CPUParticles3D` for every impact, and some make a new mesh. Shared pools
   might allow richer impacts for less time.
4. Sparks are tiny cubes, and do not stretch along their path.
5. The first-person gun moves by springs and key poses worked out in code. Look for missing overshoot, settling and variation.
6. Levels share one tone mapping with small changes to exposure and saturation, and no colour grade of their own.
7. There are no screen-space reflections, and few reflection probes, so wet ground, metal and glass look dull.
8. Edges are smoothed by FXAA and 2x MSAA at most. Foliage and wires may shimmer in motion.
9. Large plain surfaces remain: the quarry hills round Kestrel Yard, and roads and lawns on Gannet Island.

## Limits that no proposal may break

- **Fairness.** Nothing may hide a soldier on one graphics setting and not on another, or from people and not from bots.
  Blast smoke stays thin and short. Shade stays light enough to see people in. Muzzle smoke, haze, bloom and screen dirt
  count as hiding.
- **Aim.** Nothing in `FirstPersonView` may turn the camera away from `LocalInput`, and an aimed sight stays in the middle.
- **Hits.** `Soldier.head()` stays as it is. The drawing follows the rules, never the other way round.
- **Rules and views stay apart.** Views read state and listen to signals. Nothing in `scripts/sim` changes for looks.
- **No stutter.** Every new effect goes into `Effects.rehearse`.
- **Frame rate.** 60 frames a second at Medium is the floor. Name what pays for each cost.
- **OpenGL.** Say what Intel Macs get in place of each effect. "Nothing" is a fine answer if fairness holds.
- **Assets.** Only with a licence that allows a public repository, and with a credit in `CREDITS.md` and `data/credits.json`.
  Files made by a tool are changed through the tool.
- **Settings.** No new option that can only make the game worse. Strong camera motion must respect the `feedback` numbers.

## What to deliver

Write `docs/visual-review.md`:

1. **Verdict**: half a page on where Contact stands, the three changes that would matter most, and what is out of reach.
2. **Scorecard**: the table above, with scores, evidence and a realistic target for each area.
3. **Findings**, ranked by what a player gains for the frame time and work it takes. For each one:
   - what is wrong, with the picture and `file:line`, and whether you saw it, measured it or infer it;
   - the change, precise enough to build: which function, which approach, which numbers;
   - its cost in ms at Low, Medium and High, marked as measured or estimated, and what pays for it;
   - what OpenGL gets, any fairness risk, and any asset needed with its licence;
   - size (S, M or L), and the tests and pictures that will prove it.
4. **Frame budget**: what a frame costs now and after each group of changes, on Gannet Island and Kestrel Yard.
5. **Order of work**: groups that each fit one pull request, cheap and certain ones first.
6. **Rejected**: ideas you considered and dropped, with the reason.
7. **Not checked**: what you did not see or measure.

Keep to at most 20 findings. Leave out anything you would not build yourself. Do not commit the pictures; say where they are.
Commit, push and publish nothing. End by asking which group to build first.
