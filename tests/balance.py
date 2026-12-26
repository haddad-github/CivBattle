"""Balance experiments on the fake engine (real unit stats and damage formula).
Usage: python tests/balance.py [matches per row]"""
import sys
from concurrent.futures import ProcessPoolExecutor
from run_tests import match

TURNS = 250

def play(job):
    seed, config, skills = job
    lua = match(seed)
    for k, v in config.items():
        lua.execute(f"CivBattleConfig.{k} = {v}")
    # skills: % counter-buying per side, or minus the number of the only army that side buys
    lua.execute("""SKILL = {}; local real = CivBattleLogic.BotChoice;
      CivBattleLogic.BotChoice = function(armies, gold, room, rand, counter, enemy)
        local s = SKILL[CURRENT];
        if s < 0 then local a = armies[-s]; if a.Cost <= gold and a.Count <= room then return -s end return nil end
        return real(armies, gold, room, rand, s, enemy) end;
      table.insert(GameEvents.PlayerDoTurn.list, 1, function(id) CURRENT = id end)""")
    for i, s in enumerate(skills):
        lua.execute(f"SKILL[{i}] = {s}")
    t = lua.eval(f"(function() for t=1,{TURNS} do MOCK.Turn(); if MOCK.winner then return t end end return {TURNS} end)()")
    return lua.eval("MOCK.winner"), t

def row(pool, label, config, skills, n):
    # Swap sides every other match so the result is not about who moves first.
    jobs = [(s, config, skills if s % 2 else skills[::-1]) for s in range(1, n + 1)]
    results = list(pool.map(play, jobs))
    a = sum(w is not None and (w == 0) == bool(j[0] % 2) for j, (w, _) in zip(jobs, results))
    done = [t for w, t in results if w is not None]
    first = sum(w == 0 for w, _ in results)
    med = sorted(done)[len(done) // 2] if done else "-"
    print(f"{label:34} A wins {a:3} B wins {len(done)-a:3} unfinished {n-len(done):3}  median turns {med}  (west won {first})", flush=True)

if __name__ == "__main__":
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 20
    with ProcessPoolExecutor(max_workers=6) as pool:
        row(pool, "random vs random", {}, (0, 0), n)
        row(pool, "default bot vs default bot", {}, (30, 30), n)
        row(pool, "always counters vs default bot", {}, (100, 30), n)
        for a in range(1, 5):
            for b in range(a + 1, 5):
                names = ["Warriors", "Spearmen", "Archers", "Horsemen"]
                row(pool, f"only {names[a-1]} vs only {names[b-1]}", {"Difficulties[2].Smart": 0}, (-a, -b), n)
