# CivBattle

A Civilization V (Complete Edition) mod recreating the StarCraft 2 "BattleCraft" tug-of-war map: buy armies, they march by themselves down a cross-shaped map, destroy the enemy life crystal.

**Keep this file current.** After each piece of work, record what was done, why, what failed, and what was learned. Mark claims as verified (say how) or unverified. The owner is new to Civ 5 modding: explain things plainly. This repo is meant to be public, so no personal details here.

## Status
Step 4 (full game) has been played in Civ 5: a 1v1 and part of a 2v2 (log ends on turn 24). It works. Fixes from that test (texture error windows, frame overlap, fast turn speed) and nations (pick one of 43, each with its own army) were played in a 2v2 on 2026-12-25 with a clean log; the owner said it went well. Next: publish the bots version on GitHub (step 6), then online (step 5).

## Commands
- Build: `python tools/build.py` (writes `dist/` with the .modinfo and file hashes)
- Test: `python tests/run_tests.py` (needs `pip install lupa`; about 15 s, parts run in parallel)
- Balance: `python tests/balance.py 24` (win rates for each matchup). Run it after changing any number or rule.
- Nations: after changing the `Nations` or `Perks` table, or a strength, run `python tools/nations.py` (rewrites `src/CivBattleNations.xml`), then `python tests/balance_nations.py 24` (about 45 s; win rate of each kind of nation).
- After any change in `src/`: build, then commit `dist/` too. A test checks they match.
- Install: double-click `Install.bat` / `Uninstall.bat`, or `powershell -ExecutionPolicy Bypass -File install.ps1` (`-Uninstall` removes it)
- Read a match log: search `CIVBATTLE` in `Documents\My Games\Sid Meier's Civilization 5\Logs\Lua.log`. INTERFERENCE, STUCK, REFUSED, ERROR, UI ERROR or UI MISSING lines mean trouble. The log restarts with the game, so read it before relaunching.

## Files
- `src/CivBattleConfig.lua`: balance numbers.
- `src/CivBattleLogic.lua`: map shape, pathing, bot choice. No Civ calls.
- `src/CivBattle.lua` + `.xml`: turn loop, purchases, marching, setup, buy panel.
- `src/CivBattle_Cross.lua`: map script. `src/CivBattleLoadScreen.*`: one-click match setup. `src/CivBattleData.xml`: database changes.
- `tests/mock_civ.lua`: fake engine with Civ's real unit stats and damage formula. Good for relative balance; it does not prove Civ 5's behavior. Its unit stats must be kept in step with `CivBattleData.xml`.

## Goals
- Bots first, online multiplayer later (owner's decision, 2026-12-25).
- Git-ready repo that others can download, with an automatic installer and uninstaller.

## Git
- Commits and pushes use the **haddad-github** account, set in this repo's own `.git/config` (the PC's global git name is a different account). Check `git config user.name` before committing, and again after a fresh clone.
- `dist/` is committed so that people can install from GitHub's ZIP without Python.
- `.gitattributes` turns off line-ending conversion: it would change the files and break the hashes in the `.modinfo`.
- `main.py` is kept out through `.git/info/exclude`.

## Design
- Cross map 40x36, 4 arms (7 wide), one base per arm, a different ground per arm, decorative islands in the corners that nothing can reach.
- Modes: 1v1, 2v2 (slots 1+3 against 2+4), free for all. Slots: west, east, north, south. An army attacks the base it faces, then the others.
- Life crystal = the player's starting city. Losing it eliminates the player, the human included.
- **Waves:** purchases queue up and everyone's queue marches out every 5 turns. Right-click takes one back.
- **Gold** = minerals: per turn, +1 income per kill, bounty per kill. **Glory** = BattleCraft's gas: only from kills.
- Panel page 1 (keys 1-4): armies. Page 2 (key W, then 1-6): three heroes (one alive at a time), Ballista (max 3), crystal repair (price doubles), next age.
- Heroes: Warlord heals friends, Giant Elephant hurts adjacent enemies, Sharpshooter shoots 3 tiles.
- Ages: Bronze, Iron, Steel. Each is about 1.45 times stronger and swaps the unit models. Units already in the field keep their age; heroes and Ballistas upgrade.
- **Nations:** picked on the setup screen (43, or Random); bots get random ones. A nation's unique land unit replaces one of the four armies in all three ages, plus one perk: strong (+10%), cheap (-20% cost), fast (+1 move, -15% cost) or heal (10 a turn). The Netherlands, Portugal and Venice have no land unit and earn 2 extra gold a turn instead.
- Counter triangle in every age: spears > cavalry > archers > spears. Swords are cheap filler.
- Center control: more units past the center than the enemy costs their crystal 3 a turn. Free for all: the player with the most units in the middle hurts every enemy crystal.
- From turn 100 all crystals crumble, faster over time, so every match ends.
- No settling, tech, policies, diplomacy or normal production.

## Decisions and reasoning
- **Fast turns, not real time:** Civ 5 is turn-based. The owner was asked directly and said to go ahead (2026-12-25).
- **Bots first:** no network code needed and testable on one PC. Trade-off: the online risk is found later.
- **Our own bot script:** the stock AI is not built for this mode. Bots use the same money and rules as humans.
- **One purchase function for humans and bots:** online should only change how a click reaches it.
- **Rules run in GameEvents (e.g. `PlayerDoTurn`), never directly in UI code; use `Game.Rand`, not `math.random`:** avoids desyncs later.
- **Develop as a normal mod (Mods menu), repackage for online later.**
- **Avoid a custom DLL unless forced:** more work to build and install.

- **We choose every step ourselves** (distance map to the enemy city) instead of using Civ's pathfinder, so armies queue and sidestep predictably.
- **Moves are set to 0 after our script acts:** neither the stock AI nor the player can then steer armies.
- **Quick combat is forced on:** otherwise a unit being fought is "busy" and later attackers that turn are ignored. Cost: no fight animations.
- **Experience is reset to 0:** a pending promotion would block End Turn.
- **Cities build a dummy "Life Crystal" costing 1,000,000:** otherwise the game asks for production every turn.

- **Auto turn:** a timer in the panel ends turns (2 s, fast, 4 s, 8 s or manual; fast = 1 s without walking animations), using the same call as the Next Turn button. It pauses in the Esc menu and waits, logging BLOCKED, if Civ demands a decision.
- **Cities fire by themselves** (weakest enemy within 2 tiles, both sides): Civ blocks the human's End Turn while their city has a target.
- **Units keep to their own row when marching:** the first version pulled everyone to the middle row, so only the front pair fought.

- **Center control (our addition, not in BattleCraft):** simulation showed even matches never end. Both sides hit the unit cap, gold becomes useless, and the losing side refills faster because its base is closer. Kill income and permanent city damage did not fix it. Buyable upgrades did, but made counter-buying worse than ignoring it. Center control ends matches (median about 120 turns) and rewards countering (21-3 against the default bot).
- **Units next to a city attack it before other units:** otherwise fresh defenders absorb every hit.
- **Extra start gold for player 0** (30 in 1v1, 80 in free for all, 0 in 2v2): their wave always arrives first and takes the first hits. Simulated since: 1v1 72-72, 2v2 27-21, free for all 7/8/12/21.
- **Difficulty** changes how often bots counter-buy and use the crystal page. Easy also earns 75% income; Normal and Hard earn the same as the player. The choice travels into the game as Civ's own handicap setting, because that is saved with the game.
- **Combat experience is zeroed every turn:** it spawned a Great General, who blocked End Turn until moved.
- **"Who's winning" popup disabled** by raising PROGRESS_POPUP_TURN_FREQUENCY.

- **A nation's unit is available from the first wave, in every age,** instead of only in its historical age: a Musketeer nation would otherwise look like everyone else for most of the match. It keeps the army's normal counters.
- **Nation units are our own copies** (`UNIT_CIVBATTLE_ROME_1` to `_3`), with Civ's art and names. Heroes already use the Samurai, Camel Archer and Forest Elephant types, and a kill only reports the unit type.
- **Civ's own nation bonuses are replaced by empty ones** (Japan's or the Zulus' would unbalance matches). They cannot simply be deleted: Civ's loading screen fails on a leader without a trait.
- **Nation balance (simulated against an opponent without a nation):** every kind wins 52-71%. "Fast" alone won only 33-58%, because fast units arrive alone, so it is also cheaper.

- **Free for all has its own rule and crumbling exists** because simulated 4-way matches never ended: equal armies walled each other off.
- **Crumbling runs once per turn for everyone, ties broken at random:** done per player, it always killed player 0 first.
- **Alert text, floating numbers, turn banner, top panel and notifications are hidden** with `LookUpControl(path):SetHide(true)`.
- **Sound effects volume is set to 0 during the match** (button in the panel, music stays). Civ offers no switch for only the turn and "unit killed" sounds. The player's volume returns in the Esc menu and on exit. Risk: a crash mid-match could leave it at 0; fix it in Options.
- **Player state is one string in script data** (`kills;glory;age;repairs;queue`), so it is saved with the game.
- **Every purchase is one number** (1-4 armies, 11-16 crystal, negative = take back), ready to become one network message.
- **Drawing errors are caught and logged as UI ERROR,** so they cannot stop a match.

## Challenges and open questions
- [ ] Nations: the log confirms the picked nation, the bots' random nations, unit names and purchases. Still unconfirmed: how the picker and unit models look, and Random for the player.
- [ ] No match log since nations contains a finished match: the 2v2 log stops around turn 37 without a destroyed crystal. Ask the owner how it ended.
- [x] Step 4 screens: screenshots show the hidden panels staying hidden, and bars, icons, islands and wave queue drawing.
- [ ] Not confirmed yet: does the sound volume come back after a match, do W and 1-6 work as keys?
- [ ] 2v2: when the human's crystal dies, Civ ends the game for them even if the ally lives.
- [ ] Four players: turns took about 12 s (1v1: 6 s) at the 2 s setting. Each bot waited about 2.6 s for walking animations. The "fast" speed turns on Civ's quick movement to skip them; confirm the gain in game.
- [x] Do real matches end? Yes: turn 74, by center control.
- [x] REFUSED moves: Civ's zone of control. Stepping next to an enemy uses up all moves, so the second step failed. We now stop there.
- [ ] Does the `1` hotkey reach our panel, or does the main view take it first?
- [x] City capture popup: the engine skips it when happiness is off, and it did not appear.
- [x] Stock AI interference: none in 60+ turns. The single INTERFERENCE line was the owner moving the Great General by hand.
- [ ] `PushMission`: the source says several steps plus an attack in one call should work, because a new order clears the busy timer. Confirm in game (log prints REFUSED).
- [ ] One military unit per tile (`PLOT_UNIT_LIMIT` in GlobalDefines.xml): expect traffic jams. Plan: lanes 5-7 tiles wide, groups of 2-3, army cap.
- [ ] Online: will the game accept our own DLC-style package? The `<Key>` in `.Civ5Pkg` files may matter.
- [ ] Online: does purchase syncing hold up between two PCs?

## Findings
Verified by reading the local install:
- Game path: `C:\Program Files (x86)\Steam\steamapps\common\Sid Meier's Civilization V`. Both expansions present.
- User folder: `Documents\My Games\Sid Meier's Civilization 5`. We set `LoggingEnabled = 1` in its `config.ini`; the original is saved beside it as `config.ini.before-civbattle`.
- SDK: `C:\Program Files (x86)\Steam\steamapps\common\Sid Meier's Civilization V SDK`. It includes the engine's C++ source in `CvGameCoreSource\CvGameCoreDLL_Expansion2`: check it before trusting forum posts.
- Good example code: `Assets\DLC\Expansion2\Scenarios` (scenario mods with `.modinfo`) and `Assets\DLC\DLC_02\Scenarios\NewWorldScenario` (`InitUnit` spawning).
- `Assets\DLC\DLC_SP_Maps` is a small example of DLC packaging.

Verified in game (2026-12-25):
- Mod loads from the Mods menu, one-click setup, cross map, bot purchases, marching and combat all work.
- Square brackets in UI text are icon markup: a label "[1]" shows nothing.
- The capital earns about 3 gold a turn on top of our income, so the panel adds `CalculateGoldRate()`.

- `LookUpControl` finds nothing while our script is still loading; the same paths work once the loading screen has closed.
- A `Texture` name that does not exist opens one "Texture Load Error" window per use. Real names are in the `IconTextureAtlases` table; a test checks ours.
- Style `Grid9DetailFive140` draws its header line about 40 px from the top and its bottom line about 40 px from the bottom: keep content between them.

Verified by reading the SDK source (not yet seen in game):
- Turn order: `doTurn` fires `PlayerDoTurn`, then units update; `DoUnitReset` refills moves at the end of a player's turn.
- `PushMission` on a human's unit outside a network message logs a "PROTOCOL ERROR". Harmless offline, but **must be solved for online**.

From forum threads, not tested by us:
- Lua called from a UI click runs only on that PC, so spawning units there desyncs online. The same call from `PlayerDoTurn` runs on every PC.
  https://forums.civfanatics.com/threads/unit-pushmission-not-working-for-ai.521509
  https://forums.civfanatics.com/threads/non-host-player-calling-initunit-and-kill-lua-functions-causing-re-sync-in-multiplayer-game.678526/
- NetSyncTools syncs custom UI by sending one integer through `Network.SendSellBuilding` / `GameEvents.CitySoldBuilding`. No DLL; the sender needs a city; its author had not tested it online.
  https://forums.civfanatics.com/threads/netsynctools-mp-compatible-custom-uis.561997
- Mods can be played online as a fake DLC in `Assets\DLC`; all players need identical copies.
  https://forums.civfanatics.com/threads/mpmpm-multiplayer-mod-dlc-hack-updated.533238
- MPPatch lets normal mods run in multiplayer; its recent version is an alpha. https://github.com/Lymia/MPPatch
- Two game copies on one PC reportedly does not work; online tests need a second PC or a friend.
  https://steamcommunity.com/app/8930/discussions/0/620703493330061452/

## Roadmap
1. Setup: launch the game once, install the SDK, enable logging.
2. Prototype: cross map, 1 bot, one buy button, one self-marching unit. Go/no-go: 50 turns, no stuck armies, no AI interference.
3. Playable 1v1 vs bot.
4. Full game: 3 bots, 2v2, gas, heroes, defenses, difficulty, balance.
5. Online.
6. Release: README, installer, uninstaller. A bots-only release may come before step 5. Never include Firaxis files.

## Work log
- **2026-12-25:** Inspected the install, researched multiplayer modding, wrote the plan, then switched it to bots first at the owner's request. Created this file. `main.py` and `.venv` are leftover PyCharm defaults, not part of the mod.
- **2026-12-25 (prototype):** Owner launched the game, installed the SDK and approved starting. Wrote the prototype, build tool, installer and offline tests. Checked every engine function name against the game DLL and our XML columns against the game's database. Reading the engine source exposed the promotion block on End Turn, now fixed. Mistake to avoid: `sed -i` in Git Bash strips Windows line endings from `config.ini`; edit it as bytes.
- **2026-12-25 (first play test):** Owner's screenshot and a clean log confirmed the core loop. Owner noted having to click Next Turn every time. Added auto turn, city auto-fire and wide marching; fixed the hotkey label and income display.
- **2026-12-25 (second play test):** 60+ turns with auto turn. Owner reported a Great General blocking the turn, a leaderboard popup, and that matches are too even to win. Log: 317 attacks, no crystal damage. Fixed all three, added four units, kill rewards, center control and crystal health in the panel. Balance was tuned in simulation.
- **2026-12-25 (third play test and step 4):** Owner won a 1v1 on turn 74 (refused 3, interference 0, stuck 0) with 2,877 unused gold, and asked for the full game: nicer map and UI, BattleCraft-style currency, waves, 2v2, heroes, defenses, no message or sound spam. Built all of it. Simulation caught that free for all never ended and that player order was unfair; both fixed. Checked our XML and unit stats against the game database, and UI tags, styles and most calls against Firaxis' files. Mistake to avoid: `Civ5DebugDatabase.db` reflects the last session, so it still contains the mod's previous version; the test cleans that out first.
- **2026-12-25 (fourth play test):** Owner played step 4: lost a 1v1 on Normal on turn 29, then a 2v2 whose log ends on turn 24. Log: no refused, stuck or interference. Owner reported 5-6 "Unable to load texture UnitPortraits45.dds" windows: our six shop icons named a file that does not exist. Fixed, with a new test. Also moved text and buttons off the frame lines, stopped the early panel lookup, and added the fast speed. Mistake to avoid: file names in XML were never checked against the game.
- **2026-12-25 (nations):** Owner asked to pick a nation and build its unique units, like BattleCraft's races. Added the picker, 120 generated nation units, perks, empty traits, bar colors from the nation, and a line naming each opponent's army at the start. Renamed the War Elephant hero to Giant Elephant, because India's own unit has that name.
- **2026-12-25 (fifth play test):** Owner played Mongolia in a 2v2 on Normal (Polynesia, Songhai, India as bots) and said it went well. Log: no errors, refused, stuck or interference. It stops around turn 37 with no crystal destroyed. Turns took about 11 s: the player's part ended after 2.1 s, which matches the default 2 s setting, and each bot took about 3 s. So "fast" is still unmeasured. The owner had 488 unspent gold on turn 30, while each bot had at most 33.
- **2026-12-25 (git):** Set up the repo under haddad-github, added double-click installers, committed the built mod, rewrote the README for players. The installer has a `-UserDir` option so it can be tested without touching the real mods folder.
- **2026-12-25 (published):** Pushed to https://github.com/haddad-github/CivBattle. Running Install.bat from inside the unextracted ZIP gives it no neighbouring files (Windows unpacks only the clicked file), so it then downloads the repo's `main` ZIP itself. Consequence: whatever is on `main` is what people install, so push only tested builds, and update the address if the repo or branch is renamed.
