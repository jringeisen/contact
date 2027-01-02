# Contact: guide for AI agents

Contact is a first-person shooter for the Mac, in Godot 4.7.2 and typed GDScript. Levels are built from code, people play
together with one of them as host, and there is no server.

This file is the map and the rules, with the reasons. **`README.md` has the detail of every feature**, by heading: read the
section for what you are changing first. Where the two or the README and the code disagree, the code is right; fix the text.

## Never

- **Never publish, push or merge without the owner's go-ahead in the conversation.** Every installed game looks at the Releases
  page and offers the newest one, so a release reaches all players at once. To make one, follow `.claude/skills/release/SKILL.md`.
- **Never commit or pass on `models/motions.res`.** Mixamo allows its recordings in a finished game, not on their own, and this
  repository is public. Git ignores the file. Without it the game still runs, with plainer movement.
- **Never drop a credit.** `CREDITS.md` and `data/credits.json` (the Credits screen) are what the CC BY licenses ask for. Add to
  both when you add someone's work.
- **Never change `config/name` or the bundle identifier** on their own. Progress is saved under the one, and the updater
  checks the other (`SIGNED` in `scripts/updates.gd`).
- **Do not edit what a tool makes**: `data/moves.json`, `data/grips.json`, `data/light/`, `models/island_*.res`, and most of
  `textures/`, `models/` and `audio/`. Change the tool in `tools/` and run it. Each says at its top what it needs.
- **Leave `*.import` files you did not mean to change out of commits.** Another Godot version rewrites them just by opening the folder.

## Running it

Use **Godot 4.7.2 exactly**: it is what releases are built with. `godot` below and in the README stands for that
version's binary, which may not be on the PATH; the release skill says where it is kept. The editor used day to day may be newer,
and each version re-imports the other's folder, so run tests in a separate git worktree: copy `models/motions.res` into it, then import.

    godot --headless --path . --import                                       # after a fresh checkout or new assets
    godot --path .                                                           # play
    godot --headless --fixed-fps 60 --path . res://tests/rules.tscn          # one test
    LEVEL=crash godot --headless --fixed-fps 60 --path . res://tests/map.tscn  # on another level
    python3 tests/together.py 40 10 0.01 <godot>                             # two copies, with delay, jitter and loss

`boot.tscn` is the main scene. It starts `main.tscn` (`scripts/game.gd`) through `BigScreen`.

## How the code is laid out

| Folder | Holds | Rule |
| --- | --- | --- |
| `scripts/sim` | The rules: `Match`, `Soldier`, `Mover`, `PlayerState`, `Royale`, `Operation` | No input, cameras, menus or sound |
| `scripts/input`, `scripts/ai` | A person (`LocalInput`) or a bot (`BotBrain`) | Each only makes a `PlayerCommand` every tick |
| `scripts/net` | `Session` (connection, lobby), `Wire` (packing), `Replica` (a joiner's `Match`) | Checks everything received |
| `scripts/level` | One script for each level, on top of `Level` and `LevelBuilder` | The same on every computer |
| `scripts/view`, `scripts/ui` | Cameras, models, effects, sound, HUD, menus | Read the rules' state, never change it |
| `data/` | The numbers, as JSON, and `crash.tres` | Numbers to balance with go here; fixed ones are constants in `sim` |
| `tests/`, `tools/` | Test scenes; makers of assets | Left out of the exported game |

`Game` wires a round together: it makes the `Match` (or `Replica`), gives each soldier a brain, and connects the views to the
match's signals. `Settings`, `Profile`, `Sfx` and `Updates` are autoloads.

There are two exports of the same files: "macOS", which players download, and "App Store", which has the feature `store` and runs in
Apple's sandbox. There the game may not touch files outside `user://`, and nothing may send a player to GitHub for an update.

**Why so strictly apart:** the same rules run on the host and on each joiner, for people and for bots, and in tests without a
screen. A rule that reads the keyboard or a camera would work in none of these. So the rules tell of things by signals, and
views listen.

## The rules that online play rests on

The rules run at 60 ticks a second whatever the frame rate. The host decides. A joiner's own soldier moves at once by the
same rules, and if the host's word differs it goes back to that and plays its commands again. From this follows:

- **A tick must be playable again.** All that movement or the gun remembers between ticks must be in what
  `Soldier.save` gives: movement's through `PlayerState.MOVEMENT`, the rest by name, private fields of `Soldier` included. `tests/moves`, `tests/guns` and `tests/climb` must print the same fingerprint with
  `--fixed-fps` 30, 60 and 144.
- **What each computer works out for itself may depend only on the tick and `Match.salt`**: trains, lightning, blast
  doors, cable cars, the areas of Closing Ground, the scatter of shots. Then nothing has to be sent, and a shot can be judged as
  of an earlier tick. Plain `randf()` is only for what the host alone decides and then sends (such as where someone comes back) and for show.
- **Levels must come out the same everywhere.** Each level gives its `_rng` a fixed seed before it builds; never leave one
  unseeded where anything solid depends on it. Give new scattering a seed of its own, or
  everything placed after it moves.
- **Only the host hurts, scores and spawns.** `Replica` overrides those methods to do nothing. Override any new one there too.
- **Trust nothing from another computer**, host or joiner. Gear and builds go through the `allowed…` functions (`Armory`, `Shop`,
  `Ranks`, `Operation`), events through `Session._valid_event`, numbers through `Tuning.adopt`. Unknown or damaged means dropped, not an error.
- **The host's tuning counts for everyone**, apart from `feedback`, which is each player's own.
- Everyone needs the same version, so packets need no old formats. The saved profile does: raise `Profile.FORMAT` and keep reading older files.

## When you add something

| You add or change | Also |
| --- | --- |
| Something movement remembers | `PlayerState`: the field, `MOVEMENT` **and** the list in `reset_movement`, in the same order |
| Something the gun or hands remember | `Soldier.save`, `load_save` and `MOVES_AT`, which counts what comes before the movement |
| A button in `PlayerCommand` | `Wire`: `FLAGS` is full at 16 bits, so it goes in `MORE`. Keep the size checked in `unpack_commands` right |
| Something to press | `KeyBindings.ACTIONS`. Ask `LocalInput._held` or `_press`, never for a key; get its name on screen from `KeyBindings.key` |
| An event the host tells others | `Session._valid_event` and `_happened`. Use `Replica.at_tick` if it should show when it is seen to happen |
| A number for balance or feel | `data/tuning.json`, read through `Tuning`; a gun's in `data/weapons.json` |
| A gun | `Sfx.VOICES`, `PLACES` in `rifle_model.gd`, then `tools/pose_hands.py` for the hands and `tools/make_feed.tscn` for the kill feed |
| An effect | `Effects.rehearse`, or its first use stutters |
| Something held or thrown | `Materials.light`, once it is built, so that it takes the light of the place |
| Anything drawn | Look at it with `--rendering-method gl_compatibility` too: Intel Macs use OpenGL, as Godot's Vulkan crashes on some of them |
| Something laid flat on walls or floors | The group `overlay`, so that bullet marks find the wall under it |
| Something moved in a level, or its sun, lamps or surfaces | Work its light out again: `python3 tools/bake_light.py <level>` |
| Something solid moved on the island | `tools/plant_island.tscn`, then `tools/bake_ways.tscn`, then the light if a house changed |
| A level | `Levels.ALL`, and the list under "Levels" in the README |
| Anything in a menu | `tests/fits`. The first screen holds only what a player does next; the rest has screens of its own |
| A data file | Keep it as `data/*.json`, the only loose files the export takes along |
| A script | Commit the `.uid` file Godot makes beside it, as most have |

## What we hold to in the game itself

- **Fairness comes before looks.** What can hide someone must do so at every graphics setting and from bots too (grass comes and
  goes with the setting, so it stays too low to hide in). Blast smoke thins fast because bots see through it. Shade must stay
  light enough to see soldiers in. Steps are equally loud on every surface.
- **What is seen is what is hit.** A bullet meets the head where it is drawn, and hills are drawn exactly as they stop bullets.
- **Bots play by a person's rules.** They use the same commands. In an operation, an enemy who
  answers how you won does something different; aim and damage stay the same, and only heavies take more, with two plates. How well bots
  aim is the Settings slider's alone.
- **Nothing bought helps in Closing Ground**, where everyone lands with empty hands. The live range earns and uses up nothing.
- **Steady frames matter more than sharpness.** Prepare things behind the cover at the start of a round, spread long work over frames
  or threads, and merge meshes. Run `tests/bench` before and after any visual change.
- **A setting that can only make the game worse is not offered.** The frame limit, steady sharpness and mouse smoothing left the menu for that.

## How the code is written

- Tabs, static types on variables, arguments and results (`:=` where the type is plain), `_private` names with an underscore.
- `##` comments in whole, plain sentences: what a class is for at its top, what a field means (with its unit) beside it, and **why**
  where the code would surprise someone. No comment repeats the code.
- Names are everyday words: `due`, `take_along`, `BigScreen`, `went`. Follow those around you.
- Nodes, meshes and menus are made in code. Scene files are only a root with a script.
- `Tuning._apply` caps numbers from elsewhere by how their key ends: 200 at most, unless it ends in `_height_m` or `_health`, and
  none below 0 but `_db`. Name a new key with that in mind. Older keys often leave out the unit.
- At `yaw` 0 one looks along -z. Levels are longer along x, with team 0 at -x and the ground at y 0.
- Texts for players are short and plain. Names on signs are made up.

## Testing

There is no CI and no test framework. Each test is a scene in `tests/`. It prints `ok` or `FAIL` lines and exits with something other
than 0 if any failed. Its first lines say how to run it, and many take names of parts after `--`. Also look for `SCRIPT ERROR` in
the output. For a new test, copy the form of `tests/rules.gd`, and point `Profile.path` at a file of its own so that it cannot touch real progress.

| Changed | Run |
| --- | --- |
| Rules in general | `rules` |
| Movement, guns, lying down | `moves`, `guns`, `aim`, `prone`, `heads` (screen) |
| Anything online | `together.py`, also with `SCENE=together_royale` or `together_operation` |
| Bots, respawns, cover | `enemies`, `flow`, `map` |
| Keys, menus | `controls`, `fits` |
| Shop, ranks, operations | `shop`, `ranks`, `operation`, `tools`, `specialties`, `operation_game` |
| Rewards, launcher, points, live range | `streaks`, `rockets`, `points`, `range` |
| Closing Ground, the island, trucks | `royale`, `royale_game`, `island`, `crashes` |
| One level's own workings | `train`, `storm`, `water`, `cars`, `silo`, `climb`, `levels` |
| Looks and frame rate | `bench`, `pace`, `big_screen` (screen), and pictures from `shots` or `look` |
| Sound, soldiers' movement | `sounds`, `feedback`, `strides`, `falls` |
| How guns are held, where elbows go | `wrists`, and pictures from `lineup` and `eyes` |

- **`controls` writes the real `user://settings.cfg`.** Copy that file away first and put it back.
- Tests with a screen need the window in front and the computer left alone. `pace` fails the first time after an import, while shaders compile.
- Looks cannot be checked without a screen. Take pictures and look at them, or say that you did not.

## Commits and pull requests

- The subject says what is different for a player or a reader, as a sentence without a full stop: "Hit heads where they are seen, and
  stop the stutters on the island". No `feat:` prefixes. The body gives the cause and the reason.
- Work on a branch and bring it to `main` by pull request, saying what was tested **and what was not**.
- A version is a commit of its own, `Version 0.32.0`, with the same number in three places (see the release skill). It must go up when
  messages between computers or the saved profile change.
- Update the README section, and the credits, in the same change.
