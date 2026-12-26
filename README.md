# CivBattle

A Civilization V mod inspired by StarCraft 2's BattleCraft. Pick one of 43 nations, buy armies and watch them march down a cross-shaped map and fight by themselves. Destroy the enemy's life crystal to win.

- 1v1, 2v2 or free for all against bots, with three difficulty levels
- Each nation has its own unit (Rome's Legions, Mongolia's Keshiks...) or extra gold
- Three heroes, Ballistas, crystal repairs and three ages

**Status:** playable against bots. Online play is not supported yet.

## Install (Windows)
You need Civilization V with **Gods & Kings** and **Brave New World**.

1. Start Civ 5 once, reach the main menu, then quit.
2. On this page: **Code > Download ZIP**. Extract the ZIP (right-click > Extract All).
3. Double-click **Install.bat**. Windows may warn you because the file was downloaded.
4. In Civ 5: **Mods**, tick **CivBattle**, **Next**, **Single Player**, **Custom Game**, **CivBattle**.

To update, download again and run Install.bat again. To remove the mod, double-click **Uninstall.bat**.

The installer only touches the `CivBattle (v 1)` folder in `Documents\My Games\Sid Meier's Civilization 5\MODS`.

## How to play
- Keys **1-4** or a click queue armies; right-click takes one back. Queued armies march out every 5 turns.
- **Spears beat cavalry, cavalry beats archers, archers beat spears.** Look at what the enemy sends.
- Key **W** opens the second page: heroes, Ballistas, repairs and the next age. These cost glory, which you only get from kills.
- Having more units past the center than the enemy wears down their crystal.
- Turns end by themselves. The **Turn** button changes the speed.
- Sound effects are off during a match (there is a button for it). If the game crashes and effects stay silent, turn them back up in Civ 5's audio options.

## For developers
Source is in `src/`; `dist/` holds the built mod that Install.bat copies. After changing `src/`, run `python tools/build.py`.
Tests: `pip install lupa`, then `python tests/run_tests.py ["<Civ 5 folder>"]`. Design notes are in `CLAUDE.md`.

Fan project, not affiliated with Firaxis, 2K or Blizzard. It contains no game files.
