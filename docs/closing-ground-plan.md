# Closing Ground: where it stands, and the plan

The aim: a deeper battle royale on Gannet Island, built on **radio contact**. Anything powerful is called in by radio,
and every call tells the whole island where you are.

Stage 0 measured the game as it is and changed no rules. Each later stage waits for the owner's go-ahead.

## What was measured

48 rounds between bots (salts 1 to 24, twice), bot skill .5; the game's own setting starts at .4. Chance plays a part even
with the same salt, so the two halves show how far numbers move by themselves. The numbers are in
`closing-ground-before.json`, and a later stage is compared with them like this:

    python3 tests/rounds.py <godot> --salts 1-24 --jobs 8 --against docs/closing-ground-before.json

| Middle value of 24 rounds | First half | Second half |
| --- | --- | --- |
| Round ends | 298 s | 335 s |
| First hit, after the first landing | 17 s | 17 s |
| First death, after the first landing | 23 s | 21 s |
| People alive 90 s after the first landing (mean, of 24) | 13.6 | 13.8 |
| People left when area 1 has closed (168 s) | 6 | 7 |
| Squads left when area 2 has closed (263 s) | 2 | 2 |
| Rounds still going when area 3 has closed (343 s) | 7 of 24 | 11 of 24 |
| Rounds still going when area 4 has closed (403 s) | 0 | 0 |
| Longest quiet stretch | 76 s | 74 s |
| Deaths by gun / by the area | 96% / 1% | 96% / 2% |
| Died with a squadmate alive | 68% | 68% |
| and one of them within 30 m | 31% | 28% |
| A squad's first death to its last | 50 s | 46 s |
| Nearest enemy on landing | not measured | 135 m |
| Distance of a kill by gun | not measured | 30 m |

### What that says

1. **Rounds burn out; they do not drag.** Nearly half of everyone is dead 90 s after the first landing, before the first
   area has begun to close. The last two areas are never played. The brief expected the opposite.
2. **The likely cause is where squads land.** 37% land with an enemy within 100 m, and bots see 110 m. This is an inference from
   the numbers; Stage 1 tests it.
3. **The quiet part comes late**, about 165 s after landing, when two or three squads are left on a large island.
4. **Helping each other up would matter.** Two in three die with a squadmate alive, and about three in ten with one close by.
5. **Calling people back has time to work.** Half of all squads last more than 45 s after their first death. But more than a
   quarter are gone within 30 s, so the first chance has to be quick.

These are bots. They show pace and balance, not fun, and people may play quite differently.

## Targets

| | Now | Target |
| --- | --- | --- |
| Round ends | about 5 min 25 s | 6 to 7.5 min |
| First death, after the first landing | 22 s | 40 s or more |
| People left when area 1 has closed | 6 to 7 | 12 or more |
| Squads left when area 3 has closed | 2, in fewer than half the rounds | 3 or more, in most rounds |
| Longest quiet stretch | 75 s | under 60 s |
| Deaths by the area | 1 to 2% | under 5% |

## Where this differs from the brief

- **Spread the landings in Stage 1, not Stage 5.** Nobody can help anyone up or use a radio in a round that is half over in 90 s.
  Stage 5 keeps the fine tuning.
- **No tag for a wounded person's weapons or extra lives.** Someone called back has empty hands, as the brief says, and
  what they carried stays where they fell. That alone makes going back for it a choice.
- **The Lighthouse gets the third special use** (Stage 4). It needs nothing sent but who lit it.

## Stage 1: landings, armor and callouts

**Rules**
- Bot squads weigh other squads' landing places by distance, not only within 60 m. Jumping beside someone stays possible.
- Plates go on by themselves, as the owner wants it; fitting them with T was built first. Two are carried at most as spares, and one goes
  on when there is room and nobody has hit them for 3 s.
  Two fitted and two carried is the most. The fallen leave what they carried.
- A new key, `mark`, marks what is looked at: a place, an enemy or a thing. The squad sees it in the world and on the big map for
  8 s. An enemy's mark stays where they were. One mark each, and 1 s between marks.

**Starting numbers:** `plates_most` 2, `plate_wait_s` 3, `mark_s` 8, `mark_wait_s` 1, `land_apart_m` 180. The reach is a constant, `MARK_REACH` 800 m, since
tuning allows 200 at most and a place has to be markable from the helicopter.

**Files:** `royale.gd` (`wants`, `_collect`, `fell`), `royale_brain.gd`, `royale_hud.gd`, `big_map.gd`, `key_bindings.gd`,
`local_input.gd`, `player_command.gd`, `wire.gd`, `session.gd`.

**Online:** `mark` takes one of the two bits left in `MORE`. The host works out what was looked at and tells only the squad.
`state.plates` is in `Soldier.save` already.

**Bots:** go to a marked place, look towards a marked enemy, and leave a
marked thing to whoever marked it.

**Also fix here:** on a computer that joined, the bars of one's squadmates are always full, because only one's own health is sent
(`Wire.pack_match`, `RoyaleHud._squad`). Two bytes for the two others put that right, and Stage 2 needs them.

**Risk:** low. Spares that go on by themselves make whoever gets away from a fight hard to finish, so `plate_wait_s` must not get short.

**How it went:** spreading the landing places alone changed next to nothing. Squads landed apart and then all walked to the town, where
most things lie: three in four early kills were there. Things to find outdoors, and bots that search round their own landing place first,
made the difference. Middle values of 24 rounds after (`closing-ground-stage-1.json`), against 48 before:

| | Before | After |
| --- | --- | --- |
| Round ends | 325 s | 340 s |
| First death, after the first landing | 22 s | 57 s |
| People left when area 1 has closed | 7 | 13 |
| Squads left when area 1 has closed | 3 | 6 |
| Squads left when area 2 has closed | 2 | 3 |
| Squads left when area 3 has closed | 2 | 2 |
| Longest quiet stretch | 74 s | 60 s |
| Deaths by the area | 1% | 1% |
| Largest message to a player | 1,325 bytes | 1,340 bytes |

Still short of the targets: how long a round lasts, and squads left at area 3. The quiet stretch is right at its limit.

## Stage 2: wounded, not out

**Rules**
- At no health, someone with a squadmate still up is wounded. They crawl, cannot shoot, and lose 100 health over 30 s.
- A squadmate within 2 m holds F for 4 s to help them up, with 30 health and no armor. Letting go or being hit hard stops it.
- Enemies can finish them off, and the area still hurts.
- When the last one up falls, the whole squad is out at once.

**How:** a new `PlayerState.wounded` with `alive` still true. Since the whole squad dies with its last one up, `squads_left`, `fell` and
`_watched_out` can go on counting `alive`. The time left is simply their health, which the host sends, so nothing new has to be
remembered between ticks.

**What has to be looked at:** about 100 lines read `.alive` in 23 files, and 43 use `on_foot()`. Most stay right.
These need care:

| Where | What to decide |
| --- | --- |
| `Match.apply_damage`, `Soldier.take_damage` | Wounded instead of dead; `killed` only on the real death |
| `Soldier.step`, `_step_action`, `_step_weapon`, healing | Crawling only; no gun, grenades or healing |
| `Mover` | Slow, lying, no jumping, climbing or ladders |
| `BotBrain._look_for_enemies` | Those still up come first; the wounded only when nobody else is in sight |
| `RoyaleBrain._person`, `_leader` | Do not follow someone wounded; go and help them |
| `Car` | A wounded rider is put out; the wheels kill, as they do anyone lying |
| `FirstPersonView`, `SoldierView`, `Ragdoll` | Lying without a gun, and no body falling twice |
| `Tally`, `Game._on_killed`, `Pace` | Pay once |

**Decided unless you say otherwise:** hit in the air or in deep water is death at once. On a ladder they let go. The kill goes to
whoever wounded them, and someone else who finishes them gets an assist. Someone who leaves the game becomes a bot, as now.

**Online:** the one `Act` value left (7), shared with radio calls; the last free bit in `MORE`, for holding F; the caps on `action`
and `move` in `unpack_match` go up. Two events: wounded, and helped up.

**Bots:** help when there is no danger near, one at a time. They come close to finish someone. One in
four waits beside a wounded enemy for whoever comes.

**Risk:** the highest of all. It gets its own test with every case above, at 30, 60 and 144 frames, and over a bad connection.

**How it went:** at first only 7 in 100 of the wounded were helped up. Whoever had shot them went on until they were dead, and their
squad had nearly always seen an enemy in the last three seconds, so nobody came. Now a bot has to come within 14 m to finish someone,
and only an enemy who is up and within 45 m keeps it from helping. Middle values of 24 rounds (`closing-ground-stage-2.json`):

| | Before all | Stage 1 | Stage 2 |
| --- | --- | --- | --- |
| Round ends | 325 s | 340 s | 334 s |
| First death, after the first landing | 22 s | 57 s | 55 s |
| People left when area 1 has closed | 7 | 13 | 14 |
| Squads left when area 1 has closed | 3 | 6 | 6 |
| People left when area 3 has closed | 4 | 4 | 6 |
| Longest quiet stretch | 74 s | 60 s | 44 s |
| Wounded in a round, and helped up | - | - | 17, 15% |

## Stage 3: call them back

**Rules**
- Someone who is out leaves a tag only their squad can take. At a radio, holding F for 6 s calls for everyone whose tag is carried.
- At once everyone hears it, and the radio shows on everyone's big map. After 20 s a helicopter flies over and they jump, with empty hands.
- Four radios work in each round, picked by salt, and each works once. Calls end when area 3 begins to close.
- A squad that is all out stays out.

**Places for radios:** Radar hill, Airfield, Harbor, Farm, Lighthouse and Town, each beside a building on the ground. They are not solid,
so nothing has to be planted or baked again. `tests/royale -- nav` is to check that each can be walked to.

**How:** they come back in `Move.FALL` under the helicopter, not riding in it, so the flight itself is only for show and follows from
the tick of the call. `hash([salt, "radios"])` picks the radios. `Replica.spawn_soldier` handles a second `spawn` but always puts people
in the first flight, so it must be told which it is.

**Bots:** they hear nothing beyond 45 m (`RoyaleBrain.hear`), so a call needs a way of its own, as decoys have. Squads with a tag go to
the nearest working radio if the area allows. Of those within 250 m of a call, about one squad in three comes.

**Risk:** middling. Everything that says "one life" has to change: the README, `Modes.goal`, `Royale`, and the comment in
`Session._seat_late`, whose rule stays.

**How it went:** the rules were the small part. Bots called only 0.3 times in a round: they nearly always have some enemy in sight, and
stood still to fight them however far off. Now a bot on its way to someone wounded, a tag or a radio keeps going unless an enemy is
within 45 m, which also raised the share of wounded who are helped up from 15 to 28 in 100. Calls are at 0.6 a round, more often where
people play, one hopes. The plan's numbers after Stage 3 are in Stage 5's table.

## Stage 4: places with a purpose

| Place | What it does | What it costs |
| --- | --- | --- |
| Radar hill | A sweep finds enemies within 150 m for 20 s, as the recon reward does | Everyone sees who ran it, and where |
| Airfield | Calls a supply drop: a rare gun fully fitted, plates, frags | It falls slowly for 30 s, seen and heard by all, 60 to 120 m away |
| Lighthouse | Lights the lamp, and the squad sees the area *after* the next | The lamp turns for all to see while it lasts |

Each works once a round, from the ground beside the building, so that bots can use it. The lamp needs only who lit it and when: each
computer knows the areas already. `Support` has the sweep, and `Royale.put` lays down what falls.

**Risk:** the falling crate is not to be solid. The lamp's beam has to be looked at for frame rate, and with OpenGL.

**How it went:** all three are more kinds of the radio from Stage 3, with the same event, so joiners needed nothing new. In daylight the
beam had to be much brighter than planned before anyone would notice it. Looked at with OpenGL too.

## Stage 5: pace and ending

Tune `AREAS`, `loot_share` and the landings against the targets above. Expect Stages 2 and 3 to lengthen rounds by themselves, so this
comes last. If the end is still quiet, close areas 2 and 3 sooner before anything else.

**How it went:** middle values of 24 rounds of bots (48 before all), as `tests/rounds.py` gives them:

| | Before all | Stage 1 | Stage 2 | Stage 4 | Stage 5 | Target |
| --- | --- | --- | --- | --- | --- | --- |
| Round ends | 325 s | 340 s | 334 s | 343 s | 385 s | 360 to 450 s |
| First death, after the first landing | 22 s | 57 s | 55 s | 55 s | 66 s | 40 s or more |
| People left when area 1 has closed | 7 | 13 | 14 | 12 | 12 | 12 or more |
| Squads left when area 3 has closed | 2 | 2 | 2 | 2 | 2 | 3 or more |
| Longest quiet stretch | 74 s | 60 s | 44 s | 47 s | 50 s | under 60 s |

Only `area_pace` changed, from 1 to 1.2. It makes rounds longer and nothing else better: 6 of 24 were still going when area 3 had closed,
where it was 12 of 24 at Stage 4, and in 8 of 24 the longest quiet stretch was over a minute (113 s at worst). Closing areas 2 and 3
sooner was tried and taken back: 17 of 24 then saw area 3 close, but only because it closed 35 s earlier, and rounds ended at 318 s. Both
together gave 351 s and 8 of 24, with a quiet stretch over a minute in 2. Quicker radios, a third plate and more health for
whoever is helped up made no clear difference in 12 to 24 rounds each, so they stayed as they were.

**Not reached:** three squads at area 3. Squads of bots stay close together and fall together. Stage 3 by itself was only measured over
10 rounds at a time.

## After Stage 5: a fuller ending

Bots never broke off a fight. Outnumbered, they shot on and then went after whoever they had lost sight of, so a squad was gone within
seconds of its first loss. Now they pull back from more enemies than they are themselves, counting only those they have seen. Aim and
damage are as they were. With that the second and third areas could start closing sooner, and they leave more room: 170 and 100 m, where
it was 140 and 70. Middle values of 24 rounds (`closing-ground-ending.json`):

| | Stage 5 | Now | Target |
| --- | --- | --- | --- |
| Round ends | 385 s | 410 s | 360 to 450 s |
| First death, after the first landing | 66 s | 71 s | 40 s or more |
| People left when area 1 has closed | 12 | 14 | 12 or more |
| Squads left when area 3 has closed | 2 | 3 | 3 or more |
| Rounds still going when area 3 has closed | 6 of 24 | 21 of 24 | most |
| Rounds with three squads or more then | 0 of 24 | 12 of 24 | most |
| Rounds still going after 407 s | 6 of 24 | 14 of 24 | |
| Longest quiet stretch | 50 s | 47 s | under 60 s |
| People called back in a round | 0.5 | 0.3 | |

Area 3 closes 42 s earlier than in Stage 5, which is part of why more rounds see it; the row for 407 s compares the same moment. In 5 of 24
rounds the quiet stretch was still over a minute, 120 s at worst. Calls end sooner too, as they stop when area 3 begins to close.

Tried and left out, in 12 rounds each: calls until area 3 has closed, a last survivor who avoids even fights, and weakened squads that
are not drawn to calls.

## Room left in messages

The largest state message was 1,325 bytes before all this, and 1,351 after Stage 5. ENet splits at roughly 1,360 (worked out from its default of 1,392 less headers, not
tested), which leaves about 10. One more byte for each soldier (24) would no longer fit.

## Not known yet

- Whether any of it is fun. Only people can say.
- How people change the pace: everything here is bots against bots.
- The frame rate and looks, which Stage 0 did not touch or test.
