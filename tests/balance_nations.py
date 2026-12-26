"""Is every nation worth about the same? Plays each kind of nation (army x perk) against one without any edge.
Usage: python tests/balance_nations.py [matches per kind] [first seed] [perk,perk...]"""
import sys
from concurrent.futures import ProcessPoolExecutor
from run_tests import NATIONS, match

def play(job):
    civ, seed = job
    side = seed % 2   # swap sides, so turn order cancels out
    lua = match(seed, civs=[civ, "NONE"] if side == 0 else ["NONE", civ])
    lua.execute("for t=1,200 do MOCK.Turn(); if MOCK.winner then break end end")
    w = lua.eval("MOCK.winner")
    return None if w is None else w == side

if __name__ == "__main__":
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 24
    first = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    only = sys.argv[3].split(",") if len(sys.argv) > 3 else None
    kinds = {}
    for nation in NATIONS:
        if only and nation["Perk"] not in only:
            continue
        kinds.setdefault((nation["Slot"] or 0, nation["Perk"]), nation["Civ"])
    names = ["none", "Warriors", "Spearmen", "Archers", "Horsemen"]
    with ProcessPoolExecutor(max_workers=10) as pool:
        jobs = [(c, s) for c in kinds.values() for s in range(first, first + n)]
        results = list(pool.map(play, jobs, chunksize=4))
    for i, ((slot, perk), civ) in enumerate(sorted(kinds.items())):
        i = list(kinds).index((slot, perk))
        r = results[i * n:(i + 1) * n]
        print(f"{names[slot]:9} {perk:7} {100 * sum(x is True for x in r) / n:4.0f}% wins  ({civ}, {n} matches, {r.count(None)} unfinished)")
