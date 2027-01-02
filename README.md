# Contact

**To play:** download the newest zip from the Releases page of this repository, open it, and open Contact. It offers to move itself to your Applications folder, and from there it updates itself. It needs a Mac, Apple or Intel.

A first-person shooter for the Mac, built with [Godot 4.7.2](https://godotengine.org) and GDScript.
This version has nine levels (Kestrel Yard, a rail freight yard; Talon Down, a desert town with a downed helicopter; Kingpost, a building site with a tower crane to climb; Undertow, a flooded market under a highway; Nightjar Junction, a rail yard at night with a train running through; Deadweight, a cargo ship in a thunderstorm; Highline, a snowy mountain base on three terraces with cable cars to ride; Blackwell, a missile silo with moving blast doors; and Gannet Island, 800 m across, for Closing Ground), thirteen long guns, three pistols and a rocket launcher to buy and upgrade, grenades, smoke, melee, rewards for kills in a row, bots, things to spend money on after that (more saved setups for a gun, finishes, soldier gear), three kinds of round (team deathmatch, capturing three points, and on the island Closing Ground: parachute in with empty hands, the last squad wins), and play together over a network.

## Work on it

Open this folder in Godot 4.7.2 and press Play (F5). Nothing is downloaded when it runs:
`tools/make_textures.py` and `tools/make_audio.py` (Python with numpy and Pillow) generate the textures, apart from the photographed ones in `textures/scanned/` and the paint patterns and patches, which are from `tools/make_finishes.py`, and a few of the sounds; the other sounds are recordings (see Sound).
`tools/make_soldiers.py` (also needs scipy) turns Jon's "82nd Airborne paratrooper" 3D model into the soldier in `models/`.
`tools/make_baked_soldier.py` (also needs Blender's `bpy`) does it from a Blender version, as for the "Spetsnaz soldier": a lighter mesh, with the detail baked into two pictures. His `.glb` is too large to keep here. `SoldierBody` uses the pictures when `models/<name>_color.png` exists.
The Ironridge soldier is that one. `tools/plain_patch.gd` then paints over the flag on his sleeve, and `tools/make_pixel_sleeve.gd` draws the player's own sleeve to match.
The Tidemark soldier now in the game is by SpatialNeglect. `tools/make_operator.py` fits him to the same skeleton: it turns and stretches each limb onto the game's joints, rounds the elbows and knees, and swings the goggles up out of the way of the sights. `tools/make_sleeves.py` cuts the player's own sleeve from the same cloth. The download is too large to keep here. `model` in `scripts/sides.gd` picks the soldier: `paratrooper`, Jon's, still works for Tidemark. Both sides are made up. In the code and in file names they are still `russia` and `us`, as saved files hold those.
The gun models are by other artists (see `CREDITS.md`, which must stay with the game). `tools/make_guns.py` turns their downloads into `models/guns/`, `tools/plain_guns.gd` then paints out the makers' names and logos,
and `PLACES` in `scripts/view/rifle_model.gd` says where hands, sights and attachments go on each.
The guns' names are made up. Each has a `name` and a `class` in `data/weapons.json`, and the armory lists them by class (`KINDS` in `scripts/ui/armory_screen.gd`). The ids, such as `ak47`, still say which gun a model was made after, as saved files hold them.
`scripts/sides.gd` lists the two sides. The player picks one, and the enemy is the other.

| Folder | What is in it |
| --- | --- |
| `scripts/sim` | The rules: movement, health, gun, scoring. No input, cameras or sound. |
| `scripts/input`, `scripts/ai` | A person or a bot. Both only produce a `PlayerCommand` each tick. |
| `scripts/net` | Playing together: finding games, the lobby, and carrying a round between computers. |
| `scripts/level` | The levels, built from code. |
| `scripts/view`, `scripts/ui` | Cameras, models, effects, sound, HUD and menus. These read the rules' state and never change it. |
| `data/weapons.json` | Copy of the project's weapon table: stats, attachments, levels, prices and pay, plus the grenade and melee numbers under `equipment`. |
| `data/supplies.json` | What else money buys, with every price: smoke and flash grenades, finishes, saved setups and soldier gear. |
| `data/ranks.json` | Ranks and badges: names, what gives XP and how much, and what each badge takes. |
| `data/tuning.json` | Every movement number, how aiming, spread and recoil behave for all guns, how loud and strong the feedback is, and how respawns and bots behave (`match`), and the rewards for kills in a row (`streaks`). |
| `data/moves.json` | How recorded people moved. Made by `tools/make_moves.py`; do not edit it. |
| `models/motions.res` | Mixamo's recordings of whole soldiers. Not in this repository, because they may not be passed on; made by `tools/make_motions.tscn`. |
| `data/credits.json` | The artists shown on the Credits screen. |
| `scripts/profile.gd` | The player's money, rifles, levels, fittings, whatever else they bought, and their rank and badges, saved to `user://profile.json`. |

## Controls

`KeyBindings.ACTIONS` lists everything there is to press, with its keys. Something new belongs there and asks `LocalInput._held` or `_press`, never for a key itself; texts on the screen get the key's name from `KeyBindings.key`. The player changes them under "Settings and controls", "Change keys": up to two keys or mouse buttons each, kept in `Settings.keys`. A key does one thing only, so giving it to something takes it from what had it. "Point out to your squad" (H, middle button) does something in Closing Ground only. The one exception is "use" (F), which picks up guns and gets into cars on Gannet Island and throws smoke, like "special", everywhere else.

The keys at first follow the PC defaults of Call of Duty: right click aims, left click fires, C crouches or slides, Ctrl lies down, E throws a grenade, Q smoke or flash, V strikes, R reloads, 3 to 6 call in rewards, Tab held shows the scores. Z, G and F, the keys before 0.26.0, still work for lying down and the two grenades.

- Half of each mouse movement is shown a frame later (`LocalInput._later`, `Settings.smooth_mouse`). Now and then a frame still gets no report from the mouse and the next one two, and this evens that out for about 8 ms of delay. It is always on, as are the limit of 60 frames a second (`Settings.max_fps`) and the drop in sharpness that holds it (`Settings.steady`); none of the three is in the menu or saved, since a wrong value only made the game choppy.
- The mouse is read twice in a frame while playing with vsync: once by the engine as the frame begins, and again 4 ms later (`Game._process`). macOS hands out the mouse's reports just after the screen has shown a picture, so the first reading missed the report in up to half of all frames, and turning stood still and jumped. `MOUSE_LATE=0` before the command turns the second reading off, `LOOK_LOG=1` writes every frame's reports to `user://look_log.csv`, and `tests/mouse.tscn` (with `-- game` in the game) measures how evenly reports arrive while someone moves the mouse.
- "Aim" is set to "Click" at first: one right click aims until the next one, or until Shift. Apple's Magic Mouse cannot hold right while clicking left, so it needs this. "Hold" aims only while right is held, as Call of Duty does at first.
- macOS turns Ctrl and a left click into a right click. `LocalInput._button` turns it back, so firing works while Ctrl is held. Once the player takes Ctrl off everything, it is left as a right click.
- So on a trackpad, Ctrl and a click does not aim. A click with two fingers does, and so does X, for which no button is needed at all.

## Movement, gunplay and tuning

`scripts/sim/mover.gd` holds sprinting, sliding, thrust jumps, wall runs and mantling. What it remembers between ticks is listed in `PlayerState.MOVEMENT`, so that a tick can be played again online.
Everything runs 60 times a second whatever the frame rate.

`Soldier._step_weapon` holds firing and reloading. Time left over from one shot counts towards the next, so guns keep their listed rate. Each gun's recoil follows its `recoil_pattern` in the weapon table, `[up, side]` per shot; the second half repeats. Fully aimed shots go exactly where the sight points, from where the player last saw it. For that, nothing in `FirstPersonView` may turn the camera away from `LocalInput`, and the aimed gun is held with its sight in the middle. A `bolt` gun is worked by hand after every shot, like the pump, within the time its `rpm` leaves. `WeaponStats.LOADED_AT` must match the moment the magazine goes in on screen.

- **F3** shows speed, movement state, frame time, late frames in the last ten seconds, spread, recoil, damage and how long the last kill took.
- **F4** switches thrust jump and wall run on or off, when playing alone. `advanced_movement` in the tuning file is the same switch.
- **F6** pauses, writes a copy of the numbers, each gun's included, to `user://tuning.json` and shows it in Finder. Saving that file changes a game you play alone at once. Delete it to go back; a copy from another version is ignored.
- When playing together, everyone uses the host's numbers, fixed when the round starts. The `feedback` numbers stay each player's own.

## Lying down and the bipod

Z lies down and gets up again; C goes from lying to crouching; Space and Shift get up. `Mover._lie` does the moving and `Soldier` the rest.

- Lying needs room behind for the legs, or else a little to one side (`Soldier.room_to_lie`). `lie_yaw` is the way the body points. The player can look `prone_twist` to either side before the body turns after them, and gets up if it cannot turn that far.
- Bullets and blasts meet a lying body as a ball for the head and a rod along the body. Bots see and aim at that, but never lie down themselves.
- A gun with a bipod mounts it by itself once its owner lies still with ground under its legs (`Soldier._can_mount`). Crawling, reloading or the other gun take it off again. `PlayerState.mount` goes from 0 to 1.
- `prone_recoil` and `mounted_recoil` in the tuning file say how much of the recoil is left, `hip_prone` and `hip_mounted` how much of the spread. They multiply with what crouching and the attachments do.
- `BipodModel` keeps the feet where they were put down and steps them after the gun. All of it but the mounting itself is only for show.

## How soldiers move

`Motions` (`scripts/view/motions.gd`) mixes whole-body recordings of people with a gun, from Mixamo: standing, eight ways of walking, running, sprinting and crouching, turning on the spot, jumping, landing, sliding, lying down, crawling and getting up, reloading, throwing a grenade, being hit and dying. Mixamo allows them in a finished game but not passing them on, so they are **not in this public repository**: `models/motions.res` is ignored by git, and must stay so. A file made before all of these were added is refused with an error, and has to be made again. Without it, or with `recorded_soldiers` set to `false` under `feedback` in the tuning file, soldiers move as described under `Moves` below. `tools/make_motions.gd` says which packs and single recordings to download and makes the file:

    godot --headless --path . res://tools/make_motions.tscn -- <folder with the packs>

- `SoldierView._share_out` says how much of the body follows `Motions`. Climbing and the rocket launcher do not; they stay as they are worked out in `SoldierView`, and one runs into the other. Nor does the gun of someone lying down, which stays on the line of sight or on its bipod unless they reload or throw.
- The legs are set apart from where the soldier looks: they turn after him when he runs, and in quarter turns when he stands. A stride goes as fast as the ground passes, and standing feet stay where they are.
- Nobody recorded held a real gun. It is put in the right hand, turned as that hand has turned since the recording of someone aiming. Aimed or fired it points exactly where the soldier looks. `RELOAD_IN` ties the recorded reload to `WeaponStats.loaded_at`, and `RELOADS` says when the same moments come in the other recordings of one.
- Mixamo has no pistol reload and nobody loading shells. Pistols use a reload recorded with a longer gun. For a shotgun the body and the gun are held as in that one, and `_fetch` moves the hand with the shells.
- Someone lying down is kept with the neck under the eye (`_under_eye`), as the rules have it. The slide shows the recorded legs and half of its lean, since they had no gun to point.
- Bullets meet the head at `Soldier.head()`, on every computer, with the recordings or without. Recorded people lean and bob in ways the rules cannot know of, so the drawing gives way: `SoldierView._hold_head` leans the chest, and moves the hips by what is left, until the head is where it can be hit. So leave `Soldier.head()` alone when a recording changes. `heads` shoots at the head as drawn in every pose, with a rifle, a pistol and a launcher, with and without the recordings. It needs a screen:

      godot --path . res://tests/heads.tscn

- A soldier who is hurt and lives flinches. The host tells everyone (`flinched`). It is only for show: it changes neither aim nor where bullets hit.

`Moves` (`scripts/view/moves.gd`) mixes recordings of real people: walks, runs and sidesteps, someone standing, someone with a long gun at the shoulder, and a hand going to the belt and back. They are in `data/moves.json`, made by `tools/make_moves.py` from a few files of the free Carnegie Mellon motion capture database; the tool says which and where from. It is all for show: the rules never read it.

- `SoldierView` takes hips, chest and feet from there and reaches with legs and arms. The gun still points exactly where the rules say, so how far the chest turns and swings is a share of what was recorded (`_stand_body`).
- A stride goes as fast as the ground passes, so a boot on the ground stays put. Nobody was recorded as fast as the game's sprint; beyond the fastest recording, strides get longer and quicker. Running backwards is the recorded jog played backwards, and running sideways turns the hips towards the way.
- Standing feet stay where they are, and step when the body has turned or gone too far from them.
- No free recording of a rifle reload was found. The way of the left hand to the belt and back is recorded; when it does what follows `RELOAD` and `WeaponStats.LOADED_AT`.
- `strides` measures how much boots slip, whether anything goes into the ground, and whether anything jumps:

      godot --headless --fixed-fps 60 --path . res://tests/strides.tscn

## Throws and deaths

- The three recorded throws (standing, running, lying down) were right-handed. `make_motions` turns them round, since here the left hand throws. `Motions.TOSS` ties the standing one to the times in the rules: the pin, how long the grenade is held, and `release_s`; `TOSSES` says when the same moments come in the others.
- Someone shot or struck on their feet staggers and drops as in one of six recorded deaths (one is also mirrored), or a seventh when lying still, picked by `Motions.death` from where the blow came from, whether it hit the head and whether they crouched. `Ragdoll` follows it, a little faster than life, and goes limp on the way down (`Motions.FALLS`), or sooner when something is in the way or the floor ends. Someone running, sliding, in the air or blown up goes limp at once, as below.
- With a launcher, or without the recordings, a throw is a few poses in time (`DRAW` and `SWING` in `FirstPersonView`, and in `SoldierView` for everyone else), joined by `KeyPoses`. The rules let the grenade go `release_s` into the swing, so if that number changes, the pose at that time must change too.
- `Ragdoll` takes over a body at death. Without a recording the muscles hold for a moment, then the knees give and the body falls the way it was moving and was pushed; `Ragdoll.blow` says how hard each kind of kill pushes. It is only for show: nothing in the rules reads it, and every computer works out its own. After dying, the player's view rides in the head of one that is not drawn.

## Levels

`Levels.ALL` lists them, in the order of the menu. Each extends `Level`, which holds the materials, props, daylight, bounds and ways for bots. To add one:

- Set its numbers in `_init`: `half`, `lid`, `walk_top`, `sky`, `circle`, `haze`, `lane`, and the three `points` to capture. They are explained at the top of `level.gd`. Leave `haze` thin: only High draws it, so thick air hides people there whom everyone else can see. Respawns, bots and rewards read them.
- Fill in `_build` (which also fills `spawns`), `_backdrop`, `_light` and `_patrol`.
- Take its picture for the level screen, 840 x 480, as `pictures/<id>.jpg`: `LEVEL=<id> godot --path . res://tests/look.tscn -- <folder> "card=<eye x,y,z>><target x,y,z>"`, or the menu's view with `res://tests/shots.tscn -- <folder> card`.
- `LEVEL=<id>` before a test runs it there. `flow`, `map`, `bench`, `perf`, `enemies.tscn -- ways high`, `streaks.tscn -- worth 14` and `together.py` suit any level; the others stand soldiers at places in Kestrel Yard. `levels` goes back and forth between all of them.
- To see a place as a player does: `res://tests/shots.tscn -- <folder> at=<name>:<x>,<y>,<z>,<yaw>,<pitch>`, with `--fixed-fps 60`.
- For small round things such as sandbags, turn `casts` off and add a `shade`, a box that only casts the shadow. They cost far less that way.
- A level with a floor below the ground sets `low`. One with many lamps sets `b.region`, or Intel Macs show only eight of them on each material.
- `sight` and `hush` say how far people are made out and how far sounds carry at a tick, and `step_reach` how far bots hear running feet. `begin` is told of each new round. All of them may only depend on the tick and `Match.salt`, which every computer in a round shares, so nothing has to be sent.

### The train

Nightjar Junction has a `Train` (`scripts/level/train.gd`), made in the level's `_ready` as `Level.train`. Others can have one too: give it an x to run along z at, keep 3.4 m on both sides free, and leave a tunnel of 40 m at both ends.

- **Where it is depends only on the match tick and the match's `salt`**, so it needs no messages: `front(tick)`, `due(z, tick)`, `hits(feet, tick)`. One comes in every 60 s or so, never at the same moment of the minute, from either end.
- `Soldier.step` puts its solid part where that player saw it (`sky_tick`), for walking and for shots, and `Match` puts it back to now afterwards. `place` goes straight to the physics server, which takes effect at once.
- Whoever is under it, in front of it or on top dies, by the host's word only. It counts like one's own grenade: a life lost, no point for anyone.
- The bells ring 6 s ahead and the horn sounds a moment before it comes in. Bots stop at the track 3 s ahead (`BotBrain._mind_train`), and nobody is put there when they come back.
- `Wagons` builds its cars, and the parked ones.
- `tests/train.tscn` checks all of this, and lets bots play around it.

### Night

- `Level.dark` shortens how far bots see someone who has not just fired a loud gun. Anyone who has is seen from as far as by day.
- OpenGL draws few lamps at once, so the lamps of a night level are in `Level.baked_lamps`, which only `tools/bake_light.py` reads: both their own light and what bounces is baked. `baked_fill` is the light in the darkest corner. Too little of it makes soldiers in the shade impossible to see.

### The storm on Deadweight

`Storm` (`scripts/level/storm.gd`) is the lightning, thunder, rain and sea of the cargo ship.

- `strike_at` works out every strike of a round from `Match.salt`, 12 to 24 seconds apart, so all computers see and hear each at the same tick. Nearer ones thunder sooner. A strike flickers twice, at most three flashes in any second.
- Between strikes bots make people out up to `dim` metres on deck; in a flash, as far as anywhere. Thunder lets sounds carry only a fifth as far for bots, and quiets the steps of others for the player.
- The global shader value `lightning` lights the shade too (`bounce.gdshaderinc`), but nothing below deck.
- The ship stays level and the sea and sky roll. Rain falls round the camera, only where a map of what is overhead says it is open.
- `godot --headless --fixed-fps 60 --path . res://tests/storm.tscn` checks it. With a folder and places after `--`, it takes pictures between strikes and in one.

### Under a roof, and things that move by the clock

Blackwell (`silo.gd`) is the missile silo: all of it is under ground, and nine blast doors open and shut each time a countdown of 45 seconds reaches zero. A level with either sets these:

- `keep_time(tick)` puts everything that moves by itself where it belongs at a tick. The host calls it with its own tick and a joiner with the tick on their screen, so it may depend on nothing else. No message is sent for a door.
- `doors` lists its blast doors, and `news()` is the line in the top left corner of the screen: here the countdown. `BlastDoor.mind` makes whoever is under a falling door duck, then pushes them out. Doors hurt nobody.
- `Silo.PHASES` says which doors are open in each arrangement. There must always be two separate ways from end to end, and `tests/silo` checks that. Doors open before others shut.
- Bots: a doorway is cut out of the ways and joined again by links that a shut door takes away. When `Level.routes` changes, bots look for their way again. They stop counting on a door 3.5 seconds before it goes.
- `deadly(at)` says where a fall kills. It counts as a death and as nobody's kill.
- `indoors` changes the rewards, which keep their keys, prices and rules. The airstrike is a drone strike: six small drones that fly at people near the target, or along the line, and stay in that room. The helicopter is a gun drone that circles the hall (`circle`), smaller and slower, with the same minigun. The barrage is bunker busters, which come through any ceiling. `Support.INDOOR_NAMES` has their names.
- `lamps` are lights that exist only in the baked light, so that a level can have a hundred of them on an Intel Mac. Bake again after changing one. Real lights in the group `alarm` are left out of the baking.

      godot --headless --fixed-fps 60 --path . res://tests/silo.tscn
      godot --headless --fixed-fps 60 --path . res://tests/silo.tscn -- round 180 1

`TICK=<n>` before `look` shows a level as it is at that tick. `shots` with `silo` and `silo_rewards` takes pictures of doors and rewards.

Three things follow the clock in their own way: `Train.be`, `Level.hold` (cable cars) and `Level.keep_time` (blast doors). The first two are put where each person saw them while that person moves and shoots; doors are not.

Only one level exists at a time. `Game._use_level` swaps it, behind the menu when one is picked. When playing together the host picks, and everyone else's game builds the same one.

## Water

Undertow stands 70 cm deep in water. A level that has any sets `water` (the height of its surface), `low` (the ground below it) and `pools` (where it is, for the plan that `Minimap` makes) in `_init`, and draws the surface itself; its `_surface` does so with `scripts/view/water.gdshader`.

- `Soldier.wading()` says how deep someone stands in it, from 0 to 1 at the thighs. Wading goes at `wade_scale` of the usual speed, jumps reach `wade_jump` as high, and there is no sliding or lying down (`data/tuning.json`).
- `Match._step_water` counts strides. Each one is heard within `wade_heard_m`: bots learn where it was, as after a shot. Crouched or slow (`WADE_QUIET`), it makes no noise that carries. The other computer in a game online works this out for itself from how everyone moves.
- Ways through water are a region of their own, which counts as longer, so bots go round where that is quicker. Nobody comes back to life in it.
- Bullets, grenades, blasts and strides leave rings and spray (`scripts/view/ripples.gd`). Grenades sink and still go off.
- The mirror image comes from a `ReflectionProbe` over each pool, taken from just above the surface with the water left out. The pictures of the waves are made by `tools/make_water.py`.
- `tests/water.tscn` checks all of it but the looks:

      godot --headless --fixed-fps 60 --path . res://tests/water.tscn

## Gannet Island

The large map (800 m across) for Closing Ground, below. It can also be walked round alone: `walk` in `Modes` leaves the bots out, and N goes to the next of its places. Every tower has a ladder to the top, and every window in a wall can be climbed out of.

- `IslandGround` is the shape of the land: the coast, the level places and the roads are lists of points at the top. Heights are kept every 2 m. `height` gives the ground anywhere, exactly as it is drawn and stood on.
- The ground is drawn in pieces of 100 m, the far ones with a twenty-fifth of the triangles. `island_ground.gdshader` picks grass, sand, rock, gravel or asphalt for each spot.
- `gannet_island.gd` gathers buildings, walls and rocks in squares of 50 m, so that what is behind the player is not drawn. Only small things and what is inside a building stop being drawn, at `DETAIL` metres. Nothing solid ever goes away.
- `measured` is off, so nobody works out cover for bots, and it has no baked light. Where bots can walk is worked out beforehand and kept in `models/island_ways.res`. **Make it again after moving anything solid there**, which takes about 40 seconds; `tests/royale` fails if that was forgotten:

      godot --headless --path . res://tools/bake_ways.tscn

- What grows is planted once by a tool and kept in `models/island_plants.res`, as are the ways of bots. After moving anything solid there, in this order (each takes under a minute, the light of the rooms only if a house changed):

      godot --headless --path . res://tools/plant_island.tscn
      godot --headless --path . res://tools/bake_ways.tscn
      python3 tools/bake_light.py island

- `island` runs along every road, up the stairs of every house that has them, up every ladder (`-- climb`), out of the windows, and into the sea, and `bench` knows its places:

      godot --headless --fixed-fps 60 --path . res://tests/island.tscn
      LEVEL=island godot --path . res://tests/bench.tscn -- 1

- `pace` (needs a screen) checks that frames come evenly, as the game is played: full screen, with vsync and the game's own frame limit. The player goes round a fixed route from the Town through the Woods to the Holiday camp, running and then at the speed of a car, while the bots play, and every frame is timed for a minute. More than 3 frames over 20 ms fail. The number after `--` is the graphics level, `LEVEL=crash` tries another level with a bot for the player, and `SECONDS=20` is shorter. Run it three times, and leave the computer alone meanwhile; a run that says NOT MEASURED lost the window or the round and counts for nothing:

      godot --path . res://tests/pace.tscn -- 1

  Drawing is not what drops frames here (about 6 ms each on an M2 Max), spare time on the graphics card is: held to 60 frames a second it slows down to save power. So on a screen more than 2500 pixels high `BigScreen` (`scripts/view/big_screen.gd`), which `boot.tscn` starts the game through, draws the whole game in a picture of half the window's size each way and stretches it over the window; smaller screens, a laptop's among them, are filled pixel for pixel. `Game._scale_view` draws 3D with 800, 1080 or 1440 lines of that. `big_screen` (needs a screen, and the window in front) checks that the layout, the mouse, sound and pausing are the same either way, and saves pictures to compare; `BIG_SCREEN=1` or `0` forces the half-size picture on or off:

      godot --path . res://tests/big_screen.tscn -- <folder>

  `Game._limit_frames` leaves the pace to vsync alone while playing, when the limit is no lower than what the screen shows.

### Plants

`Growth` (`scripts/level/growth.gd`) draws trees, bushes, ferns and grass, `IslandWoods` says where they stand, and `tools/make_plants.py` makes them out of Poly Haven's plants.

- Firs and pines come from grown trees (`grown` in the tool): each bough is a picture of a real bough. Do not enlarge young ones, their needles come out too big.
- Smaller pictures of leaves run together, and a bough turns into a solid mat. So further off `plant.gdshader` draws only a part of the dots (`airy`). Bushes do without, as people hide behind them.
- Leaves are flat cards. Every tree has a kind for near by and one of four pictures for further away, and the one turns into the other bit by bit between `near` and 1.2 times `near` metres. No plant ever goes away. The kind for further away takes shadow and is lit on the side that is seen, like the one for near by. Otherwise it is paler, and as it begins nearest on Low, soldiers in the woods were easier to see there.
- **What can hide someone must hide them from everyone.** It is there with every setting for graphics, and its `crown` in `KINDS` stops the eyes of bots (`Soldier.LAYER_LEAVES`, asked by `Match.sees`), though not bullets. Grass comes and goes with the setting, so it must stay too low to hide in (`tall` in `grass.gdshader`). `island -- plants` checks this.
- Leaves with holes cut out are dear in shadows: they were half of a whole picture's cost. So plants cast none. `Growth._outline` makes a few whole triangles for each that do, and the plants of a square share one mesh of them.
- Grass is the same few squares of tufts laid round the eye again and again. In the vertex shader each tuft reads the height of the ground and what grows there.
- One wind moves everything: the global shader values `gusts` and `eye`, and `Growth.gust` for what is heard. Whatever is in the group `pushes` (soldiers, cars) bends what is near it aside, `washes` (helicopters) does so from above, and `Growth.blow` for a blast.
- The body with all their shapes joins the world last: one that is already there is made anew for every shape it gets, and the island took three times as long to load.
- New scattering has its own random seed, so that nothing else on the island moves.

### The ground of Gannet Island

`IslandCover` paints one picture of what covers the ground: needles, bare earth, and which grass grows. The ground is drawn from it, grass grows by it, and `kind_at` says what a step or a bullet there sounds like, so all three agree. `PATHS` and `TRACK` are lists of points at the top. Cracks, holes and patches in the road are in the ground's shader (`broken`), so they follow the ground. On Low the ground is drawn without bumps, damage and the second reading of each photograph (`PLAIN`, see `GannetIsland.ground_for`).

OpenGL has room for 16 textures in a shader, some of them the engine's own, and one that is declared but never read takes room too. With too many the whole ground turns white, at some settings without any error. So with OpenGL the ground goes without the bumps and the road damage (`FEW`). Before adding a texture there, look at the island with `--rendering-method gl_compatibility` at `QUALITY` 0, 1 and 2.

`island_sea.gdshader` draws waves that run up the beach and foam at the rocks. `clouds.gdshaderinc` moves the shadows of clouds over everything alike. Patches of mist are drawn on High only, and never with OpenGL.

### Houses on Gannet Island

`IslandHouse` dresses the plain houses: rendered walls, slates, window frames with broken glass, shutters, doors, gutters and chimneys, and `use` furnishes each for what it was used for. The solid parts and the openings are the old ones, so every window can still be climbed through. `IslandWalls` fills the boxes of the old field walls with stones, and builds the fences and the gate, which cars can break. `IslandShed` does the same for sheds, hangars and workshops.

`IslandLife` lays out what people left: signs, cars, boats, crab pots, washing, power lines. All names on signs are made up. `IslandMotion` moves what the wind and the sea move (flags, washing, boats, buoys, birds, the lamp of the lighthouse) and knows where each stands, so that it can also be heard.

The rooms have baked light of their own (`RoomLight`). Make it again after changing these houses:

      python3 tools/bake_light.py island

### The sounds of Gannet Island

`IslandAir` plays surf from the side of the sea, wind over open ground and in the trees, and birds, each as loud as the place says (`mix`). Under a roof all of it is muffled, on a bus of its own. Birds fall silent after a blast. The gulls and small birds are stand-ins, named so.

`THINGS` are heard from where they stand and at no fixed time: creaking cranes and boats, buoy bells, flag ropes, signs, shutters. `STEADY` go on all the time at the nearest place: humming transformers and water against boats. They are all quieter than steps and shots. `GannetIsland.echo` says how a shot rings out: short in a room, long in a shed, dull in the woods, sharp in the town and the quarry. Steps on every surface are equally loud, which `sounds` checks.

## Closing Ground

Eight squads of three fly over the island, jump, look for guns, and fight inside an area that shrinks to nothing. Whoever is shot down while someone of their squad is still up lies wounded, and can be helped up; whoever is out can be called back by radio; the last squad with anyone alive wins. People fill the first squads and bots the rest. Nothing bought gives an advantage: everyone lands with empty hands, and only the finishes for a gun come along when that gun is picked up. F picks up a gun, gets in and out of a car and, held, helps someone up, Space jumps and opens the parachute, M shows the whole map. Armor plates go on by themselves, and two more can be carried. H or the middle button points out what one looks at to the squad. M's map is the only one there is: `Minimap` draws nothing on the screen by itself, but makes the plan for it and keeps track of whom a recon sweep has found, whom `Hud` marks.

- `Royale` (`Match.royale`, null in every other mode) has the rules. The flight, the areas, and what lies where at the start follow from the round's `salt`, the tick, and the level's `loot_spots` and `car_spots`, so nothing of that is sent when playing together. What happens to things later is told by its signals. The areas are in `AREAS`, the rest in `royale` in `data/tuning.json`.
- `Drop` moves someone falling or under a parachute, and `Car.drive` a car. Like `Mover`, they keep all they need in `PlayerState`, so a tick can be played again after the host corrects it. A car with a driver is wherever its driver is.
- Walking over a plate puts it on. With two on, up to `plates_most` more are carried, and one goes on by itself when there is room for it and nobody has hit them for `plate_wait_s` (`Royale._fit_spare`). T does nothing here; it fits plates in an operation only. Whoever falls leaves those carried, and one if at least half a plate of what was on is left.
- **Wounded** (`PlayerState.wounded`, with `alive` still true): someone at no health while another of their squad is up. They crawl, cannot use anything, and `health` runs out over `bleed_s`. A squadmate within `help_reach_m` who holds F for `help_s` gets them up with `helped_up_health`; that is `Act.TEND`, during which both the bleeding and the helper stand still, and a hit of `help_stopped_by` ends it. `Royale.downs` keeps who did it, and the kill is counted for them, once, when it ends in death; someone else who finishes them has assisted. When nobody of a squad is up, all of it is out. Falls, trucks (run over or blown up), deep water and being shot in the air kill at once (`may_be_wounded`).
- **Calling someone back.** Whoever is out leaves a tag (`Loot` of kind `tag`, with their id in `ammo`), which only their own squad sees and takes by walking over it. `Royale.tags` says who carries whose. At a `Royale.Radio`, holding F for `radio_s` calls for everyone whose tag the squad has. Everyone hears it, and the radio shows on everyone's map. After `back_after_s` they jump from a helicopter over it with empty hands (`Match.come_back`). `radios` of the six in `GannetIsland.RADIOS` work in a round, each once, and none once the third area begins to close. A squad that is all out stays out. The helicopter is only for show: where it flies follows from the tick of the call (`returner`).
- **What else radios do.** Three more, always in the same places, each work once a round, by the same hold and the same event (`Radio.kind`, `Royale.Call`), and everyone is told who called and where. The radar (`sweep`) marks enemies within `sweep_m` of it for `sweep_s`, for that squad. The airfield (`supply`) has a crate come down 60 to 120 m away in `supply_falls_s`, with a rare gun fully fitted, plates, a frag and ammo; it is never solid, and the host lays out what is in it as loot. The lighthouse (`lamp`) shows the squad the area after the next (`foreseen`), which nobody has to send, and its beams turn for `lamp_s`.
- A `Royale.Mark` is what someone has pointed out (`mark` in `KeyBindings`): an enemy in plain view first, then a thing, then the place behind it. The host works out which, as of the tick the player saw, and tells only the squad. Each has one mark at a time; it stays where it was put for `mark_s`, and a thing's goes when somebody takes the thing. `RoyaleHud` and `BigMap` draw them, each kind with a shape of its own.
- `RoyaleBrain` is a `BotBrain` that agrees with its squad on a landing place, finds a gun, stays near a person in its squad, rides along when they drive, and leaves for the next area in time. Bots do not drive, and do not climb towers. Squads choose places away from each other's (`land_apart_m`), and search round their own until the first area begins to close. Bots go to a place a person in their squad has marked, look for a marked enemy, leave a marked thing to them, and point out enemies themselves. They help up someone wounded unless there is danger near, one at a time, and come close to finish an enemy who lies there (`FINISHES`), which leaves that one's squad some time; one bot in four waits for whoever comes to help instead. They fetch tags and go to a radio with them, and keep going with only a far-off enemy in sight (`_errand`). A call draws one other squad in three within 250 m, and supplies one in two (`_drawn_to`). They use the other radios when one is within 90 m (`_power`), and hunt whoever the radar shows. A bot that has seen more enemies than there are of its squad around it pulls back out of their sight (`_mind_odds`), unless they are within 14 m, so that someone is left to help the wounded or take a tag to a radio.
- Much of what lies about is in houses. `OUTDOORS` in `GannetIsland` adds places in the open round the Woods, the Quarry, the Lighthouse and others with few rooms. Before, whoever landed there had to go to the town for a gun, and ten of the 24 were dead 90 seconds into the round.
- Each player is sent the health of their own squad, and nobody else's (`Wire.mates`).
- `RoyaleView` draws helicopters, parachutes, things on the ground, cars and the edge of the area; `RoyaleHud` and `BigMap` are the screen.
- The armored truck and the transport helicopter are made by `tools/make_vehicles.py` from two downloads, which are too large for this repository: their pages are in `CREDITS.md`. It thins them out, shrinks the truck's pictures, paints its wheels onto simple ones, paints the helicopter, and prints where wheels and rotors are for `FieldModels`. It needs `numpy`, `scipy`, `pillow`, Node and a folder with `meshoptimizer` in `NODE_MODULES`. Run `godot --headless --import` afterwards. People sit where `Car.SEATS` and `Royale.DOOR` say.
- Three fit in a truck, which is a squad. Its driver is behind armor (`Soldier.sheltered`): no bullet, blast or blade gets at them until the truck blows up, but crashes do. The other two stand in the hatch of the roof, shoot all round, and can be hit from the chest up (`Car.SHOWS`). `Car.BOXES` is what is solid and stops bullets, and follows what is drawn; the own roof stops the shots of those in the hatch too. It is .9 of its real size, the most that the parking places have room for. Bots do not see through it (`RoyaleBrain.can_see`).
- Tests: the rules, whole rounds between bots, two computers in one squad, and pictures. `rounds.py` plays many rounds at once and sums up how they went: how long, how soon people fight and die, and of what. Run it before and after changing the balance.

      godot --headless --fixed-fps 60 --path . res://tests/royale.tscn
      SALTS=1,2 godot --headless --fixed-fps 60 --path . res://tests/royale.tscn -- bots
      python3 tests/rounds.py <godot> --salts 1-24 --jobs 8 --save after.json --against before.json
      SCENE=together_royale python3 tests/together.py 40 10 0.01
      SCENE=together_operation python3 tests/together.py 40 10 0.01
      godot --path . --fixed-fps 60 --resolution 960x540 res://tests/royale_shots.tscn -- <folder> [fly fall chute ground loot outdoors marks wounded radio powers car edge watch map end]

### When a truck hits something

Every collision of a truck is one `Impact`: how fast it went into the surface just before (not its whole speed), how fast along it, where, which side of the truck, and what it met. `Match.car_crash` is the only way in; it drops repeats against the same thing within `cooldown`.

- **All numbers are in `data/crash.tres`.** Open it in Godot's inspector: thresholds, damage, pushes, bodies, rebound, spin, stall, shake, loudness and limits, each with a range (`CrashTuning`). When playing together the host's numbers count for everyone. The truck's health, speed and acceleration are still in `royale` in `data/tuning.json`.
- `Car.drive` sweeps a box as large as the truck ahead of it, so that it cannot pass through a thin wall, and `Car._bounce` works out the blow at the point of contact: rebound, spin, and friction along the wall. It is part of the driver's own tick, so whoever drives feels it at once, and it can be played again.
- People are met in `Car._meet_person`, only on the host, by the way the truck went since the last tick. What counts is the speed of the truck, not how fast they back away. Below `person_medium` they are shoved, below `person_heavy` knocked down (`PlayerState.down`), and from there on killed. Whoever lies down, also after a blow, goes under the wheels (`Car._run_over`) and is killed from `run_over` on. One's own squad is only shoved, and passed over when lying down. Off the road a truck does 15.6 m/s at most, so keep `person_heavy` well below that.
- `Car.zones` counts damage for each side, `share` and `power` what is left of the truck and its engine, `pulls` the side it drifts to. Crashes only kill the engine; bullets and blasts can still blow it up. A new round makes every truck whole. `back_after` in `crash.tres` brings a dead one back during a round; it is 0, which is off.
- `CarView` shows one truck: dents (`dented.gdshader`), parts that hang loose and fall off (`PARTS`), cracked glass that never falls out, smoke, engine, and rocking on its springs. It also pushes bodies aside. Bodies and loose pieces are limited by `most_bodies` and `most_debris`.
- Crates and market stalls are `Breakable`: anything built that way gives way from `break_speed` on. Walls, trees and houses do not.

      godot --headless --fixed-fps 60 --path . res://tests/crashes.tscn [-- people solid rest bodies damage handling tune]
      godot --path . --fixed-fps 60 --resolution 960x540 res://tests/crash_shots.tscn -- <folder> [people tree wall damage crate]

## Realistic surfaces

Every level is drawn with photographed surfaces and light that was worked out beforehand. Only the look depends on it, not what is solid.

- `Level.scanned` holds a `ScannedArea`. `LevelBuilder` asks it for the material of all it draws; `LOOKS` gives the scale, tone and hue of each photographed set. Concrete seen from above gets a floor of its own. A level can change it in `_surfaces()`; Talon Down turns the damp patches off there.
- `scripts/view/scanned.gdshader` lays wear over the photographs at a larger scale, so that they do not visibly repeat. For coated things (paint, plaster, cloth) it gives the grey parts the material's colour and leaves the rust or brick. Where the rust is comes from a smaller copy of the photograph with finer wear over it, or its packing shows as blocks close by. There is more of it near the ground.
- `Level.glass` (`glass.gdshader`) is for windows that nobody can see through. It mirrors the sky, or the room where there is a reflection probe. Level with the eye there would only be haze to mirror, so the shader puts a made-up skyline in front of it. Each pane hangs a little askew.
- `Level._grade` gives a level its own colours at the end of `_light`: how much lighter shade and middle tones get, and a hue for the dark and the light parts. It is a table laid over the finished picture, the same at every setting and with OpenGL, and the light need not be worked out again for it. It raises dark and middle tones together, because lifting only the darkest brings a soldier in the shade closer to what is behind them.
- `data/light/<level id>.res` holds the bounced light every half metre for six directions, up to 9 m high. It costs one texture read for most pixels, and works on Intel Macs. `ScannedArea.light` hands it to a material, and `bounce.gdshaderinc` reads it.
- Soldiers, guns and what they carry use it too. They are built with plain materials, and `Materials.light` then swaps those for stand-ins (`lit.gdshaderinc`) that look the same but take the light of the place they are in. Call it on anything new that is held or thrown, once it is built. The armory keeps the plain ones, as it has its own lamps.
- The reflection probes in rooms give no light of their own where the baked light is known, or they would hide it.
- After moving anything in a level, or changing its sun, sky, lamps or a surface, work its light out again, or old shadows stay behind. It takes about a minute a level and needs a screen, `numpy` and `embreex`. A level without the file still works, with plain light from the sky:

      python3 tools/bake_light.py kestrel crash crane market nightjar ship highline silo
      godot --headless --import

- `tools/make_scanned.py` downloads the photographs from Poly Haven (CC0) and makes `textures/scanned/`. New files there need the import settings of the others: VRAM compression, mipmaps, and for normals `normal_map=1`.
- With OpenGL a shader gets colours as sRGB and `ALBEDO` must be sRGB too, hence `to_linear` and `from_linear`.

## Worn walls and streets

`Wear` (`scripts/level/wear.gd`) lays cracks, leaks, stains, potholes, patches and tyre marks on concrete, brick, plaster and asphalt. It is only for show, and works without any marks by hand.

- `LevelBuilder.box` tells it of every box. After `_build`, `spread` picks the places: leaks start at upper edges and sills, stains sit at the foot of walls, and road damage is spread over the ground. `WALLS` and `FLOORS` say how much of each, and a level's `worn` turns all of it up or down (0 for none). The places depend only on the level's id and what is built in it, so they are the same on every computer.
- Each piece is cut to the faces it lies on, so none hangs over a window or an edge. It lies 3 mm off the surface with render priority -2, under bullet marks. The meshes are in the group `overlay`, for code that looks for the wall itself.
- `wear.gdshader` multiplies them over the finished picture instead of lighting them again. It costs 4 to 13% of a frame on the software renderer, so Low graphics go without, and Medium too on Intel Macs. The baked light need not be worked out again. OpenGL cannot do it that way, so there they are blended as partly clear black.
- `tools/make_wear.py` cuts the cracks and growth out of photographs (Poly Haven, CC0) and works out the rest, into one picture, `textures/wear/wear.png`. It needs `numpy`, `scipy` and `pillow`. `CELLS` there and in `Wear` must agree.

## Lettering and the kill feed

- `Lettering` holds the typefaces (Barlow, in `fonts/`, with its license). `Game` gives its theme to every screen it puts up. Words drawn by hand ask `Lettering.face` for the font, both to measure and to draw. From size 24 on, strong words and headings are in the narrow one, whose digits are all equally wide. Signs in the levels keep the engine's font.
- The feed (`Hud._draw_feed`) shows the gun between the names, from `textures/feed/<id>.png`. `tools/make_feed.tscn` draws these from the guns' own models, for every gun in `data/weapons.json`. Run it with a screen after adding or changing a gun, then import. A gun without a picture is named in words.
- `Menu._come_in` fades a screen in only when it is another one than before, as many are rebuilt while they are open.

## Explosions, fire and smoke

Explosions, thrown-up dust, flames and puffs of smoke are pictures of gas simulations, 64 moments each, in `textures/fire/`. `tools/make_fire.py` runs the simulations and draws the pictures (Python with numpy, scipy, numba and Pillow, about six minutes; `--draft` takes one). Nothing in them comes from anywhere else.

- A sheet holds no colours. It says how much sun from above and from the right reaches each spot, how hot it is, and how much it hides. `fire.gdshaderinc` lights that with the level's sun and baked light, so smoke is dark indoors and golden in Talon Down.
- `Effects._burst` stands one picture of an explosion or of dust on the ground. `Effects._puff` throws many small ones, from bullets to the launcher's back blast; the pictures are thicker than plain spots, so it draws fewer of them. `Blaze` is a fire that burns on, with its column of smoke.
- Muzzle flashes are drawn by `tools/make_flash.gd` into `textures/fire/muzzle.png` (Godot only, a few seconds). `Effects.FLASHES` has three kinds, and `FLASH_OF` picks one by the gun's class in `data/weapons.json`. A new class gets a rifle's.
- `Effects.shot` is the flash and a wisp of smoke (`MuzzleSmoke`, one `MultiMesh`). More shots in a row smoke more. Smoke is left out where the flash is, as with a suppressor, or it would give the shooter away. It stays thin and below the crosshair, and is nearly gone while aiming.
- Dust from a bullet stays under half a metre wide and lasts .6 s, so that nobody can hide in it. What a hit on someone looks like (cloth, armor plate or helmet) is worked out by `Game._worn_at` from what is seen here. Nothing about it is sent.
- A blast also throws stones, embers and a ring of dust along the ground that is gone in .3 s and stays below the knee.
- `Fire.use(level)` tells them which level's light to take, and comes after the level has its sun.
- **How much a blast hides matters for fairness**, as bots and the rules see straight through it. It is thick only while it burns (about .4 s) and all but gone after 1.5 s. Check `BLAST_LIFE` and `_burn` in pictures after changing a sheet.
- Smoke grenades are not part of this: `SmokeView` draws the exact shape that `Smoke` hides things by.
- Import the sheets as lossless, with mipmaps and without `fix_alpha_border`. VRAM compression shows squares in the fire. They take about 55 MB of graphics memory.

Pictures of each effect, or what it costs to draw (`cost` in place of the folder), with the names in `CASES`:

    godot --path . --fixed-fps 60 --resolution 960x540 res://tests/blasts.tscn -- <folder> [grenade near barrage hits launch wreck ...]

## Skies

Each level has a photographed sky from Poly Haven (CC0), `textures/skies/<level id>.jpg`: the half above the horizon, with the sun in the middle.

- `tools/make_skies.py` names, downloads and makes them. `scripts/view/sky.gdshader` draws one with a single texture read, and blends the horizon into the haze.
- A level hangs its sky with `_photo_sky`, last in `_light`, once its sun and haze are set. It turns the picture so that its sun stands where the level's sun is, and squeezes or stretches it so that the heights agree roughly.
- The sky also gives the light in the shade. Its brightness is chosen so that shade is about as light as before; keep that, or soldiers get hard to see. Bake the light again after a change.

## Photographed objects

The crates, barrels, barriers, furniture, market goods and clutter in the levels are photographed objects from Poly Haven (CC0).

- `tools/make_props.py` lists them. It downloads each one, thins it out (a concrete barrier goes from 61,000 triangles to 900) and writes `models/props/`. It needs `pillow`, Node, and a folder with `@gltf-transform/core` and `meshoptimizer` in `NODE_MODULES`. Run `godot --headless --import` afterwards.
- A level draws them with `props` (`scripts/level/props.gd`): `put` for one, `fill` for a box full of them. Equal ones that stand near each other are drawn in one go. They take the baked light like everything else. From further off they have fewer triangles (`COARSE`), and wrecks out of reach always the fewest (`COARSEST`).
- `Props` only draws. The level adds what is solid with `b.solid`, and for a `fill` also `b.shade`, a box that casts the shadow. `Level._thing` does both for a single object or a pile, `_place` for one stretched to a size, and `_stack` for a box full.
- What replaces an older object has the same solid parts, so cover is as it was. New things keep to nooks: lanes, windows, doors and walls to run along stay clear, and both halves are the same. Run `map` after moving any.

## Bullet holes and scorches

`HitMarks` (`scripts/view/hit_marks.gd`) draws every bullet hole and scorch, in one go, the same way on all Macs. It is only for show.

- `tools/make_hit_marks.py` draws the pictures from scratch: four holes each for stone, metal, wood, dirt, glass and cloth, and two scorches. `HitMarks.LOOKS` says for each kind of surface which row it uses, how large it is, and the colour of the broken part and the dust.
- A mark lies on what is *drawn*, not on what is solid, as a crate's box or a barrel's cylinder is simpler than its picture. `DrawnSurfaces` finds that triangle by triangle, and what it is made of (`made_of`, which `ScannedArea` puts on its materials). Photographed objects do not say, so there the kind of the solid decides.
- Put anything laid flat on walls or floors, such as wear, in the group `overlay`, so that marks go to the wall under it.
- A hole gets smaller near an edge. A scorch is 8 by 8 pieces, so that it follows the ground and stops at windows and corners. A blast close to a wall burns that too.
- At most 400 holes and 12 scorches; then the oldest go. A hole on top of another takes its place. They fade by how large they are on screen, so a scope shows them from further off.
- `hits` checks that they lie where they should and what one costs. With a folder it takes pictures, of bullets round a place or, with `!`, of a blast:

      LEVEL=crash godot --headless --path . res://tests/hits.tscn
      LEVEL=crash godot --path . --fixed-fps 60 --resolution 960x540 res://tests/hits.tscn -- <folder> "wall=-17,1.6,-6.5>-18.5,1.5,-8" "blast=-12,1.7,3>-13.5,0,4!"

### Burned-out vehicles

`tools/make_wrecks.py` makes a van and a jeep (`wreck_van`, `wreck_jeep`) from two CC0 models on OpenGameArt: glass and tyres off, metal dented, rust and soot from photographs. It needs Blender's `bpy`. `Level._wreck` puts one down, with soot on the ground under it. Out of reach, pass `solid` as false. A solid one can be shot through at its windows.

## Things that carry people

A level adds a `Carrier` to `carriers`: where it stops, how long it travels and rests, its floor (`size`), its solid parts (`body`) and what is drawn (`view`). `Carrier.at(tick)` is the only place that says where it is, so the host, everyone who joined, and a shot judged as of an earlier tick all agree, and nothing about it is sent. Highline's two cable cars are the first.

- Someone on board has `PlayerState.rides` set and is worked out in the car's own terms; `Soldier._change_carrier` takes them on and off. Jumping out keeps the car's speed. Grenades ride along too.
- Riders of one car do not block each other. They are moved with the car, and the physics only knows of that one tick later, which online would make them push each other about.
- `LevelSurvey` makes a ride between the two `decks` of a carrier, so bots find it like any other way. One that sees nobody takes a ride now and then (`bot_ride_chance`).
- `cars` checks riding, shooting, jumping out, grenades and bots. `together.py` with `LEVEL=highline` rides and shoots between two computers:

      LEVEL=highline godot --headless --fixed-fps 60 --path . res://tests/cars.tscn
      LEVEL=highline python3 tests/together.py 40 10 0.01

## Snow and terraces

- `LevelBuilder.snow` is a material laid on the upper faces of what is built while it is set. Snow has its own footsteps, bullet marks and puffs.
- A level whose ground is not flat overrides `floor_at`, which bots, the survey and the plan that `Minimap` makes ask, and sets `light_top` so that the baked light covers its height.
- `tools/make_firs.tscn` draws the firs once into `textures/firs.png`; `Firs` puts them on the mountains as flat pictures. `scripts/view/snowfall.gdshader` moves the falling snow on the graphics card, round whoever looks.

## Ladders

A level adds a `Ladder` (foot, height of the floor above, the way out from the rungs) to `ladders` and draws it itself; Kingpost's `_ladder` does both. The floor needs a gap in its rail there.

- `Mover._ladder` climbs. Moving towards the ladder is up and away from it is down, or the other way round when looking steeply down at it. Jump pushes off, C lets go, and holding sprint slides down. The numbers are `ladder_*` in the tuning file.
- Both hands are busy, so no shooting, reloading or throwing. The gun comes up again as after a sprint.
- `LevelSurvey` turns each ladder into ways for bots. `lookouts` are high places that a bot now and then goes up to and watches from (`bot_lookout_chance`, `bot_lookout_time`).
- When an enemy is high up, one bot at a time may go up after them (`bot_storm_chance`); the others look for a place further off from which to shoot back.
- `climb` checks the climbing, and `perch` how much the high places see, whether bots get up and down, and how long someone lasts there against five bots:

      godot --headless --fixed-fps 60 --path . res://tests/climb.tscn
      LEVEL=crane godot --headless --fixed-fps 60 --path . res://tests/perch.tscn

## Capturing points

`Modes.ALL` lists the kinds of round, and `Match.set_mode` sets one up. In "Capture the points", each point held scores one every `score_every` seconds, and kills score nothing. The numbers are in the `points` section of the tuning file.

- `ControlPoint` holds the rules of one point. Only people within its radius and less than 3 m up count, so the crane's ring and deck do not.
- Each level's `points` are `[middle, radius]` for A, B and C, with A near team 0 and C as near to team 1. They stand on the level as it is.
- `BotBrain._pick_post` shares the points out among a team. On the way, bots only chase enemies who are close, and mostly shoot without stopping (`bot_press_chance`).
- `Match._point_value` moves respawns towards points the team holds, never on to one.
- `PointsHud` draws the badges, markers and progress, and `PointsView` the band of light on the ground.
- `points` checks the rules, and that both teams have the same way to go. With `round <seed> <each side>` bots play a round to its end and it reports how the points changed hands:

      LEVEL=crash godot --headless --fixed-fps 60 --path . res://tests/points.tscn
      LEVEL=crash godot --headless --fixed-fps 60 --path . res://tests/points.tscn -- round 1 5

- `MODE=points` before `shots`, `menus` or `perf` runs those in this mode. `shots` with `points` gives one point to each side.

## Live range

Five minutes against the usual bots with nothing to earn, to judge whether the shooting is fun by itself. It is the mode `range`, on every level but the island. `Match.practice` is true there: no score, no support for kills in a row, no money, XP, rank or badges, and `Match.fair` leaves smoke and flash grenades out of the kit, so nothing paid for is used up. Hits and kills are marked and heard as always.

- `Pace` times one soldier's fights: from a spawn or a kill until they next hit someone or are hit, and from their first hit on someone to killing them. The screen at the end shows the middle value of both.
- `range` checks that nothing is earned or used up. With `pace` a bot takes the player's place, to run after changing levels, respawns or bots:

      godot --headless --fixed-fps 60 --path . res://tests/range.tscn
      LEVEL=silo godot --headless --fixed-fps 60 --path . res://tests/range.tscn -- pace 300 1

## Operations

Three linked rounds, alone or with friends against bots. What is earned in one round buys tools for the next, winning brings commendations, and an enemy who lost does something different. All numbers and lists are in `data/operations.json`.

- `Operation` holds the rules and nothing else: `round_1 → resupply_1 → round_2 → resupply_2 → final → report`, with withdrawing from `resupply_2` straight to the report. Leaving a round, or closing the game during one, loses it and brings no Supply.
- **Supply** lasts one operation and buys tools: a full pouch (smoke on Q and a flash on F as well as both frags), plates (T fits one, and enemies you drop leave more) an airstrike for the next round, trading up (7 swaps two unused rewards of one kind for the next one up) and a second specialty (on Y, if both have something to throw or lay). They are `tools` in the player's kit.
- **Commendations** are held until the operation ends. The hard road and the final can take back held ones, never those from before.
- **Specialties** are what commendations buy, for good: Spotter, Decoy, Sapper, Quiet step, Two rifles and Beacon. Playing one operation to its end makes the first one free. One goes along on an operation, chosen before round 1, and each gives something up. `Devices` holds what they do in a round (marks, decoys, mines, beacons) and `DevicesView` shows it; B throws a decoy, lays a mine or sets up a beacon. Quiet step only means something because bots hear running nearby in every operation (`steps_heard_m`, `Match.steps_heard`); outside of them only the ship carries steps. Two rifles and Beacon both take the pistol's place, so they cannot go together (`Operation.goes_with`). They are `specialties` in the kit.
- **With friends**, the host's operation leads: they choose it and the road, and `Operation.shared` goes to everyone with the lobby. Each of the others has an operation of their own with the same key in `Profile.joined`, which `follow`s it and keeps their Supply, tools, specialty and commendations. What they bring travels as `brought` beside their guns; the host checks it in `Operation.allowed_brought` and `Session._guns_of` adds it to the kit, never `Shop.allowed_kit`. The enemy answers what the whole squad did. If the host goes away, what someone holds is paid at once.
- A place in the top three of **Closing Ground** pays commendations too: 2, 1 and 1 (`places`).
- **What the enemy changes** depends on how you won: mostly from far off brings `rush`, mostly up close `marksmen`, some of both `heavies`, a quarter of the kills by called-in support `air_defense`, and a points round won with twice their score `smoke`, which only comes before another points round. A second change is what that operation's enemy is known for. `Responses` turns it into guns and into `BotBrain.orders`. Aim and damage never change. Heavies are the one exception on health: they wear two plates, and whoever drops one finds a plate and a pack of Supply there. A lost round brings one change fewer.
- **Design your own** (`Operation.OWN`, `Profile.design`) costs one commendation: levels, modes and enemy changes as the player likes, for all three rounds. It pays money and never commendations.
- `Profile` saves the operation under way. Everything it pays goes through `Profile.settle`, which counts each key once. A build with "test" in its version works on `profile-test.json`, a copy, so that it cannot spoil real progress.

`operation` checks the rules, `tools` the tools and the bots, `specialties` the specialties (with `draw`, how far a decoy pulls bots), and `operation_game` plays one through the menus. With `far` and the changes, `tools` plays three minutes between bots; with `income`, `operation` prints what thousands of them bring:

      LEVEL=silo godot --headless --fixed-fps 60 --path . res://tests/tools.tscn -- far marksmen rush
      godot --headless --path . res://tests/operation.tscn -- income

## Respawns and bots

`LevelSurvey` measures the finished level in the first second of a round: cover and the sides it protects, ledges to climb, walls to vault, and places to come back at. It needs no hand-placed marks, so a changed level is measured again by itself.

- `Match._pick_spawn` takes the best place that no living enemy can see. The first spawn of a round is always at the team's own end.
- `BotBrain` uses the same commands as a player. It goes behind cover when hurt or reloading, sometimes goes round the side, and slides, thrusts, climbs and wall runs. The Settings slider moves it between the `easy` and `hard` numbers.

## Rewards for kills in a row

Kills without dying earn support: a recon sweep at 3, an airstrike at 5, an attack helicopter at 7 and an artillery barrage at 10. Kills made by the rewards do not count towards the next one. What has been earned is kept through a death until it is used.

- `Match._count_streak` counts, and `Match.use_reward` calls one in. `Support` is one that is under way. Its place depends only on the tick it began, so `pose()` gives the same answer on every computer and for a shot at an earlier tick.
- Bombs and shells are `Support.Falling`: where and when they land is settled, and sent to everyone, when they are let go. They go off on whatever is on top there, so a roof protects.
- The helicopter can be shot down; `Support.meet` is the shape that bullets hit. One rocket is enough (below). Bots use what they earn, but do not shoot at helicopters.
- When a person calls the helicopter they ride in it (`Support.crewed`), at a minigun in the right-hand door. `Soldier.board`, `_step_aboard` and `alight` are the way in, the ride and the way out; meanwhile `state.move` is `ABOARD`. Use `state.on_foot()` instead of `alive` for anything that needs them on the ground. The numbers are `gunner_*`.
- Where the gunner is and what they hit follow from the tick they saw (`PlayerCommand.seen`), so their own computer shows every shot at once and the host agrees. `LocalInput` keeps the sight on the place it points at while the helicopter flies on, and moves it `gunner_follow` of the way with an enemy in sight within `gunner_follow_m` of it. A round that passes within `gunner_near_m` of an enemy hits. `tests/streaks.tscn -- ride 8` counts the kills of someone who aims about as well as a person.
- Nothing hurts the gunner but losing the helicopter. If it lasts, `Match.put_down` puts them back where they were, or at a safe place if an enemy can see that one. A bot's helicopter, and that of someone who left, fires by itself.
- `AirView` draws all of it from the shapes in `AirModels`. The keys are in `KeyBindings`.

## Ranks and badges

Players climb from Private I to Sergeant Major III, and win badges in bronze, silver and gold. Both are for show only: they unlock nothing and no rule of a round may read them. Every number is in `data/ranks.json`; `Ranks` reads it.

- `Tally` listens to a round and counts what the player does, on their own computer, whether that one hosts, joined or plays alone. `Profile.serve` adds it up and saves it. A new badge needs a row in the table, a drawing in `Insignia.SIGNS`, and a line in `Tally` that counts it under the same id. `best` in a row keeps the highest count instead of the sum.
- What others see is a card, `{"rank", "badges"}`, which travels in the kit (`Profile.kit`). It comes from another computer, so read it through `Ranks.allowed_card` or `Ranks.card_of`. Nothing proves it is true: progress is a file on each player's own computer.
- Bots have no rank.
- `Insignia` draws the pictures as SVG while the game runs. They are the game's own; do not copy those of an army or another game.
- They show in the lobby, in the list of kills, on "Killed by", in `Scoreboard` (Tab, and after the round) and on the "Rank and badges" screen, where players pick the three badges others see.
- `ranks` checks all of it; with a folder and a screen it takes pictures instead:

      godot --headless --fixed-fps 60 --path . res://tests/ranks.tscn
      godot --path . --resolution 1600x900 res://tests/ranks.tscn -- <folder>

## Rocket launcher

The launcher (`rpg7`) is carried in the pistol's place. Its numbers are in `data/weapons.json` like any gun's, with the rocket's own under `rocket`; `damage_steps` is what its blast does close by. A row with a `rocket` is all that makes a gun a launcher.

- `Rocket` flies straight from the eye along the line of the sights, gathering speed, and the Match steps it. Nearer than `arm_m` it does not go off, though it still hurts whoever it hits. The model sets out from the muzzle and closes on that line.
- The host decides what a rocket hits. It tests soldiers and helicopters where the shooter saw them, as it does for bullets. A computer that joined shows its own rocket at once and waits for the host only for the blast.
- How many rockets others have left is not sent; `SoldierView` works out whether the tube is empty.
- All the smoke behind rockets is one `MultiMesh` in `Effects`.
- Bots only have one as air defense in an operation, and only fire it at helicopters. They put it away when they take over from someone who left.

## Things to buy

`Shop` reads `data/supplies.json`. What someone carries besides guns is a kit: `{"throw", "gear"}`. It goes with the two guns wherever they go, and `Shop.allowed_kit` drops whatever does not exist, as it may come from another computer.

- **Setups:** a gun has one set of attachments and upgrades, and up to three. Money opens more ($2,000, then $6,000), and so does each star. `Profile.builds` holds the one in use, `Profile.setups` the rest. Finish and stars belong to the gun and stay. The armory switches them, and so does a button at a resupply stop.
- **Finishes and stars** are part of a gun's build (`finish`, `stars`) and change nothing about how it shoots. `Materials.finished` paints a gun, and leaves sights and attachments as they are. A star costs no money: it takes a gun of the highest level back to level 1 without its fittings, three times at most. Guns that got more stars before 0.31 keep them.
- **Soldier gear** has no models of its own. `GearView` cuts the helmet and the lower face out of the soldier's own mesh, moves the pieces out a little and colours them. A new soldier model needs its heights there, and in `PATCH_AT` the place of a patch on the sleeve. Look at both sides with `lineup`.
- Nothing for sale makes anyone stronger. Round boosts used to; tools bought with Supply took their place, and ones not used yet were paid back (`refunds`).
- **Smoke and flash** (Q) take the place of one frag, and are paid for as they are thrown. Bots do not throw them.
- `Smoke` is a ball cut off by the walls round it. It depends only on where and when it began, so only that is sent. `Smoke.hides` decides for bots and the helicopter, and `SmokeView` draws the same shape. Bots fire into it for a moment, then look elsewhere.
- `PlayerState.blind` is the time left of a flash. The host decides who is blinded. A blinded bot backs off without firing.

`tests/shop.tscn` checks all of it.

## Frame rate

- `Game._rehearse` draws every effect once behind the "Get ready" cover. Add a new effect to `Effects.rehearse`, or its first use will stutter. Let it last until `clear` there: a frame takes about a tenth of a second behind the cover, so what is gone sooner is never drawn. All gear and finishes that can be bought are put on there as well. Keep the materials of what is rehearsed: when the last one of a kind goes, so does all that was prepared for it.
- `SteadyFrames` lowers the drawn resolution in steps, to 60% at the least, when frames take too long, and raises it again later. It undoes a step that gained nothing.
- In `LevelBuilder`, set `casts` to false for flat trim, so that it is left out of the sun's shadow.

## Intel Macs

Godot 4.7.2 draws through MoltenVK 1.4.1 on Intel Macs, which crashes or shows a black screen on some of them (godotengine/godot issues 120897 and 123421).
So `rendering_method.x86_64` in `project.godot` makes them use OpenGL instead. Apple Macs keep Metal and look as before.

- `Materials.simple()` is true with OpenGL. It has no decals, so marks are laid flat on the surface. It also reads vertex and particle colours as sRGB, so pass them through `Materials.vertex`, and models with colours in the file through `Materials.file_colours`. Check any new effect with it.
- The setting also covers Intel and AMD computers running Linux or Windows. Add `--rendering-method forward_plus` to the picture, `bench` and `firsts` commands there to see what an Apple Mac draws.
- On an Apple Mac, `--rendering-method gl_compatibility` shows what an Intel Mac draws.

## Sound

Most sounds are cut out of three CC0 libraries by `tools/make_recordings.py`, which says where to download them and which moment of which recording is behind each sound. `tools/make_audio.py` makes the signals, and the few sounds with no free recording.

- A file with a number at the end is a take: `step_0`, `step_1` and so on. Code asks for `step`, and `Sfx.take` picks one, never the same twice running. More takes only need more files, imported with Compress off: packing dulls and clips the start of a shot.
- `Sfx.VOICES` gives each gun its shot, pitch, and the magazine and bolt it is heard with. A new gun needs a line there.
- Each sound is saved at a set loudness, in the script. Keep steps as loud as each other: hearing an enemy is part of the game.
- `tests/sounds.tscn` checks that every gun and surface has its sounds, and how loud they are.

`Sfx.own_shot` layers the player's own shots: the shot, the action, a thump, and an echo that depends on a roof overhead. Everything else goes through `Sfx.play_at`, which dulls sounds from behind a wall. What a surface is made of comes from the `surface` mark on the level's bodies. Where that says dirt, `Sfx.earth` asks the level what kind.

## Playing together

One player hosts and the others join; there is no server elsewhere. `Session` is the connection and the lobby.

- The host runs `Match` as always, with a `RemoteBrain` for each person who joined. It plays the `PlayerCommand`s they send.
- Someone who joined runs `Replica`, a `Match` that decides nothing. Their own soldier moves at once by the same rules, and starts again from the host's word if the two differ. Everyone else is shown 5 ticks late, so that movement is smooth.
- For a shot from elsewhere, the host puts everyone back where the shooter saw them, up to .4 s ago (`Match.where`).
- `Finder` finds games on the same network (UDP 24660). The game itself uses the first free UDP port from 24650. `Invite` turns the address into a ten-letter code.
- For friends on other networks, `Router` asks the home router by UPnP to forward the port, only after the host presses the button. It fails if UPnP is off or the provider shares one address between homes; that would need a relay server.
- Everyone needs the same version, because the rules run on both sides. A person who leaves is replaced by a bot and can come back.

## Updating itself

`Updates` (`scripts/updates.gd`) does this, only in the Mac app that is downloaded from GitHub. The App Store version (feature `store`) never does: the store updates it. The screens are in `Menu`.

- The first screen and "Play together" show the version. `look` asks GitHub for the latest release, and if that is newer, **Update Now** appears.
- `update` downloads the zip with `curl` into `.contact-update` beside the app, checks with `codesign` that it is this game signed by Jon's team, and that its version is the release's. Then it swaps the two apps by renaming them, and restarts. The old app is removed at the next start. If anything goes wrong before that, the app is as it was.
- A Mac app opened from where it was downloaded runs from a hidden read-only place and cannot replace itself. So `misplaced` makes the game offer to copy itself to Applications first (`~/Applications` if the account may not change the shared one).
- Progress and settings are in `user://`, outside the app, so they stay. Never change `config/name` or the bundle identifier without moving them over and changing `SIGNED`.
- A release must be a normal one (not a draft or pre-release), tagged `v<version>`, with the signed zip named `Contact-<version>.zip` and the same version in `project.godot` and `export_presets.cfg`. Otherwise nobody is offered it.
- `updates` checks all of it with stand-ins for Apple's tools; with a folder it takes pictures of the screens:

      godot --headless --path . res://tests/updates.tscn
      godot --path . --resolution 1600x900 res://tests/updates.tscn -- <folder>

## Check it

    godot --headless --import
    godot --headless --fixed-fps 60 --path . res://tests/rules.tscn
    godot --headless --fixed-fps 60 --path . res://tests/controls.tscn
    godot --headless --fixed-fps 60 --path . res://tests/moves.tscn
    godot --headless --fixed-fps 60 --path . res://tests/guns.tscn
    godot --headless --fixed-fps 60 --path . res://tests/aim.tscn
    godot --headless --fixed-fps 60 --path . res://tests/feedback.tscn
    godot --headless --path . res://tests/sounds.tscn
    godot --headless --fixed-fps 60 --path . res://tests/enemies.tscn
    godot --headless --fixed-fps 60 --path . res://tests/flow.tscn -- 200 1
    godot --headless --path . res://tests/map.tscn
    godot --headless --fixed-fps 60 --path . res://tests/shop.tscn
    godot --headless --fixed-fps 60 --path . res://tests/range.tscn
    godot --headless --fixed-fps 60 --path . res://tests/operation.tscn
    godot --headless --fixed-fps 60 --path . res://tests/tools.tscn
    godot --headless --fixed-fps 60 --path . res://tests/operation_game.tscn
    godot --headless --path . res://tests/hits.tscn
    godot --headless --fixed-fps 60 --path . res://tests/train.tscn

`prone` checks lying down, the room it needs, what bullets hit, the bipod on every gun that takes one, and both online. Name parts to run only those (`down room bullets bipod looks online`):

    godot --headless --fixed-fps 60 --path . res://tests/prone.tscn

`fits` checks that no menu is cut off, on displays from a small laptop to a 5K or very wide monitor. Whatever the display, menus have at least 1600 x 900 units to lay themselves out in, and exactly 900 in height on a 16:9 monitor (a MacBook gives about 1035). A screen that needs more is drawn smaller (`Menu._fit`), but the first, match, settings and pause screens must fit without that. The first screen (`Menu.show_start`) holds only what a player does next, so nothing is added there lightly: what a round is made of goes on `show_match`, which lists every mode a level has, and settings go on `show_settings`. Run it after adding anything to a menu:

    godot --headless --path . res://tests/fits.tscn

`streaks` checks the rewards for kills in a row. With `-- worth 14` it measures how many kills each one gets among ten bots, to run after changing their numbers:

    godot --headless --fixed-fps 60 --path . res://tests/streaks.tscn

`enemies` times duels, tries every climb and vault, and checks the use of cover. `flow` plays a round of bots (seconds, seed) and reports respawns, kills and moves used. `map` measures views, cover and walls.

`rockets` checks the launcher: flight, blast, what it does to a helicopter, and shots from another computer:

    godot --headless --fixed-fps 60 --path . res://tests/rockets.tscn

`aim` follows a click from the mouse to the screen and the bullet; run it at several rates. `feedback` checks that no pose jumps and that each kind of hit is marked; `res://tests/feedback.tscn -- ears`, without `--fixed-fps`, measures what reaches each ear. `moves` and `guns` measure every way of moving and every gun. Run them with `--fixed-fps 30` and `144` too: the fingerprint on the last line must be the same.

Two copies of the game playing each other, here with 40 ms delay each way, 10 ms jitter and 1% of packets lost:

    python3 tests/together.py 40 10 0.01

Pictures of the menus for playing together:

    godot --path . --resolution 1600x900 res://tests/menus.tscn -- <folder>

`perf` with `round` times the game's own work in a whole round, `steady` checks the sharpness control, and `firsts` (needs a screen) counts what the graphics card has to prepare at the first shot, hit, blast and spawn. That must be none:

    godot --headless --fixed-fps 60 --path . res://tests/perf.tscn -- steady round
    godot --path . --resolution 160x90 res://tests/perf.tscn -- firsts

What a frame costs, for each graphics level (run it before and after any visual change):

    godot --path . res://tests/bench.tscn -- 0 1 2

`BENCH_AT=corner,wall` before it tries only those viewpoints. Each is given 40 frames to load, and the middle of the next 121 is printed. It says `PAUSED` if the window was not in front; those lines do not count.

Which kind of thing it goes to: the same view without the props, the wear and so on, drawn small and at full size. What costs as much at both sizes is not paid for each pixel, so it counts for less on a real screen. Places are x, z and the way one looks:

    LEVEL=crash godot --path . --resolution 480x270 res://tests/parts.tscn -- 1 -34,5,-1.57

Many bodies falling at once, checked for how they end up, and strips of pictures of a throw, a death or a way of moving (`go_run`, `go_left`, `reload` and so on, listed in `tests/motion.gd`; `gun=<id>` before them changes the gun):

    godot --headless --fixed-fps 60 --path . res://tests/falls.tscn
    godot --path . --fixed-fps 60 --resolution 480x270 res://tests/motion.tscn -- <folder> [russia] [throw eyes_throw shot blast ...]

Close-ups of a soldier in each pose. With `card` in place of a pose, it draws the picture for the side screen (`models/*_card.png`):

    godot --path . --resolution 1280x720 res://tests/lineup.tscn -- <folder> [us|russia] [stand sprint ...] [mask_skull cover_tiger ...]

Close-ups of guns, with any attachments fitted. `GALLERY_VIEWS=side,sights` picks the views:

    godot --path . --resolution 960x540 res://tests/gallery.tscn -- <folder> [m4:dot,vert ak47:gold ...]

With `GALLERY_HANDS=right,hold` the hands are on the gun. How they hold each one is worked out by `tools/pose_hands.py` into `data/grips.json`; run it again after changing a gun's shape or place. It is told where the elbows are, so that a hold does not leave a wrist bent further than a real one goes.

How far each wrist is bent, for every gun standing, aiming, running, lying down and in the player's own view. It fails if a pistol's looks broken, if the right one does on any gun but the launcher, when a soldier aims or in the player's own view, if the hand with a grenade does, or if an elbow jumps:

    godot --headless --path . res://tests/wrists.tscn -- [glock deagle ...]

The player's own view on a plain background, any gun in any pose (listed in `tests/eyes.gd`):

    godot --path . --resolution 960x540 res://tests/eyes.tscn -- <folder> [russia] [glock/hip m4:vert/aim ak47/r3 ...]

Stills of the running game, named after the shots in `tests/shots.gd`. `SHOT_QUALITY=0` draws them faster:

    SHOT_QUALITY=0 godot --path . --resolution 960x540 res://tests/shots.tscn -- <folder> [tags cook throw butt warn blast glock_hip smoke blinded shop_prestige ...]


## Build the Mac app

Install the 4.7.2 export templates in Godot and put `models/motions.res` in place (see [How soldiers move](#how-soldiers-move); `tools/sign-mac.sh` refuses a build without it), then:

    godot --headless --export-release macOS build/Contact-mac.zip

Then, on a Mac with the Developer ID certificate, sign it and have Apple scan it, so that it opens without a warning:

    tools/sign-mac.sh Contact-mac.zip Contact-0.23.0.zip

The signed zip goes on this repository's Releases page, under a tag such as `v0.23.0`. Everyone's game then offers it, so the names matter (see Updating itself).

### For the App Store

The export preset "App Store" makes a second version from the same files: it does not update itself or offer to move, and takes its version number from `project.godot`. Sign it with Apple's sandbox on and try it on this Mac:

    godot --headless --export-release "App Store" build/Contact-store.zip
    TRY_ID=game.contact.try tools/store-mac.sh build/Contact-store.zip build/store

- Never run both exports at the same time: Godot puts them together in one temporary folder, and they come out mixed.
- What the sandbox lets it do is in `tools/store.entitlements`: use the network, as host and as joiner. It reaches no files but its own.
- It keeps its progress in a folder of its own, `~/Library/Containers/<bundle identifier>`, and cannot read that of the downloaded game. Nothing carries it over yet.
- It cannot be uploaded yet. That takes an App Store certificate, a provisioning profile and an installer package.
- People with the two versions can play together as long as the version number is the same.
