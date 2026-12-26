# CivBattle

A Civilization V mod inspired by StarCraft 2's BattleCraft. Pick one of 43 nations, buy armies and watch them march down a cross-shaped map and fight by themselves. Destroy the enemy's life crystal to win.

- 1v1, 2v2 or free for all against bots, with three difficulty levels
- Each nation has its own unit (Rome's Legions, Mongolia's Keshiks...) or extra gold
- Three heroes, Ballistas, crystal repairs and three ages

**Status:** playable against bots. Online play is not supported yet.

## Install (Windows)

### [⬇ Download CivBattle](https://github.com/haddad-github/CivBattle/archive/refs/heads/main.zip)

1. Click the link above and open the downloaded ZIP.
2. Open the **CivBattle-main** folder and double-click **Install.bat**.

That's it. No need to extract anything or install other programs. If Windows shows a blue "Windows protected your PC" box, click **More info**, then **Run anyway**: it appears for small downloads that Windows doesn't know.

**You need** Civilization V with **Gods & Kings** and **Brave New World**, started at least once on this PC.

## Start a match
1. Start Civ 5 and click **Mods**.
2. Tick **CivBattle**, then click **Next**.
3. Click **Single Player**, **Custom Game**, **CivBattle**.
4. Pick your nation and start.

**Update:** download and run Install.bat again. **Remove:** double-click **Uninstall.bat** in the same folder.

<details><summary>Something went wrong?</summary>

- **CivBattle isn't in the Mods list:** restart Civ 5. If it's still missing, run Install.bat again and read its message.
- **"Civ 5 has not been started on this PC yet":** start the game once, wait for the main menu, quit, and run Install.bat again.
- **Installing by hand:** extract the ZIP and copy the folder `dist\CivBattle (v 1)` into `Documents\My Games\Sid Meier's Civilization 5\MODS`.

The installer only touches that one `CivBattle (v 1)` folder.
</details>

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
