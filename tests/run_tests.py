"""Offline checks. Needs: pip install lupa. Usage: python tests/run_tests.py [game folder]"""
import contextlib, hashlib, io, pathlib, re, sqlite3, sys
from concurrent.futures import ProcessPoolExecutor
import xml.etree.ElementTree as ET
from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
GAME = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else r"C:\Program Files (x86)\Steam\steamapps\common\Sid Meier's Civilization V")
read = lambda p: p.read_text(encoding="utf-8")
failures = 0

def check(name, ok, detail=""):
    global failures
    failures += not ok
    print(("PASS " if ok else "FAIL ") + name + (f"  {detail}" if detail else ""))

MODES = {"1v1": (2, "nil"), "2v2": (4, "{[0]=0,1,0,1}"), "ffa": (4, "{[0]=0,1,2,3}")}
IDS = set(re.findall(r'ID="(\w+)"', read(SRC / "CivBattle.xml")))

sys.path.insert(0, str(ROOT / "tools"))
import nations as nation_tool
NATIONS = nation_tool.nations()

def nation_units():
    """Lua that gives the fake engine the units of every nation, from our XML."""
    slots, out = {n["Civ"]: n["Slot"] for n in NATIONS}, []
    for i, r in enumerate(ET.parse(SRC / "CivBattleNations.xml").getroot().find("Units")):
        u = {c.tag: c.text for c in r}
        slot = slots[re.fullmatch(r"UNIT_CIVBATTLE_(\w+)_\d", u["Type"])[1]]
        out.append(f'MOCK.DefNationUnit({1000 + i}, "{u["Type"]}", {slot}, {u["Combat"]}, {u.get("RangedCombat", "nil")}, {u["Moves"]})')
    out += [f'GameInfoTypes["CIVILIZATION_{n["Civ"]}"] = {5000 + i}' for i, n in enumerate(NATIONS)]
    return "\n".join(out)
NATION_UNITS = nation_units()

def match(seed, mode="1v1", bots=True, meddle=False, handicap=3, civs=()):
    lua = LuaRuntime()
    lua.execute(read(ROOT / "tests/mock_civ.lua"))
    lua.execute(NATION_UNITS + "; MOCK.civs = {" + ",".join(f'[{i}]="{c}"' for i, c in enumerate(civs)) + "}")
    players, teams = MODES[mode]
    lua.execute("MOCK.ids = {" + ",".join(f"{i}=true" for i in IDS) + "}" + f"; MOCK.teams = {teams}; MOCK.handicap = {handicap}")
    lua.globals().py_source = lambda n: read(SRC / f"{n}.lua")
    lua.execute('function include(n) if n ~= "MapGenerator" and n ~= "IconSupport" then assert(loadstring(py_source(n), n))(); end end')
    lua.execute(f"MOCK.seed = {seed}; MOCK.meddle = {str(meddle).lower()}; MOCK.InitPlayers({players}, {str(bots).lower()})")
    lua.execute('include("CivBattle_Cross"); local d = GetMapInitData(0); MOCK.InitMap(d.Width, d.Height); GeneratePlotTypes(); GenerateTerrain(); AddFeatures(); StartPlotSystem()')
    lua.execute('Players[0]:InitUnit(101, Players[0].start.x, Players[0].start.y)')  # stands in for the settler
    lua.execute('include("CivBattle"); Events.LoadScreenClose.Fire()')
    return lua

def play_skill(seed):
    """Hard (side by seed) against Easy: returns (hard won, turns)."""
    lua = match(seed)
    lua.execute(f"""local real = CivBattleLogic.BotChoice; local D = CivBattleConfig.Difficulties; local hard = {seed % 2};
      table.insert(GameEvents.PlayerDoTurn.list, 1, function(id) local d = id == hard and D[3] or D[1]; D[2].Counter, D[2].Income, D[2].Smart = d.Counter, d.Income, d.Smart end)""")
    t = lua.eval("(function() for t=1,300 do MOCK.Turn(); if MOCK.winner then return t end end return 300 end)()")
    return lua.eval("MOCK.winner") == seed % 2, t

# --- bot-vs-bot matches through the real scripts
def play(seed, mode="1v1", turns=300):
    # Every match uses different nations, so together they cover all 43.
    count = MODES[mode][0]
    lua = match(seed, mode, civs=[NATIONS[(seed * count + i) % len(NATIONS)]["Civ"] for i in range(count)])
    turns_run = lua.eval(f"(function() for t=1,{turns} do MOCK.Turn(); if MOCK.winner then return t end end return {turns} end)()")
    logs = list(lua.eval("MOCK.logs").values())
    return turns_run, lua.eval("MOCK.winTeam"), logs

count = lambda lua, p=0: lua.eval(f"(function() local n=0 for _ in Players[{p}]:Units() do n=n+1 end return n end)()")
text_of = lambda lua, c: lua.eval(f"Controls.{c}.text")
state = lambda lua, i: lua.eval("Players[0].script").split(";")[i]

def part_shape():
    # --- syntax and XML
    for f in sorted(SRC.glob("*.lua")):
        ok = LuaRuntime().eval("function(s, n) local f, e = loadstring(s, n); return e end")(read(f), f.name)
        check(f"syntax {f.name}", ok is None, ok or "")
    for f in sorted(SRC.glob("*.xml")):
        ET.parse(f); check(f"well-formed {f.name}", True)

    # --- map shape
    lua = LuaRuntime(); lua.execute(read(SRC / "CivBattleLogic.lua"))
    reach = lua.eval("""(function() local L = CivBattleLogic; local lanes, seen = 0, 0;
      local f = L.DistanceField(L.Bases[1].x, L.Bases[1].y);
      for y=0,L.Height-1 do for x=0,L.Width-1 do if L.IsLane(x,y) then lanes=lanes+1; if f[L.Key(x,y)] then seen=seen+1 end end end end
      local ds = {} for i,b in ipairs(L.Bases) do ds[i] = L.HexDistance(b.x,b.y,L.CenterX,L.CenterY) end
      return {lanes, seen, table.concat(ds, ",")} end)()""")
    check("all lane tiles connected", reach[1] == reach[2], f"{reach[1]} tiles")
    check("bases equally far from center", reach[3] == "10,10,10,10", reach[3])

    islands = lua.eval("""(function() local L = CivBattleLogic; local land, bad = 0, 0;
      for y=0,L.Height-1 do for x=0,L.Width-1 do local s = L.Scenery(x,y); if not L.IsLane(x,y) and s.plot ~= "OCEAN" then land = land + 1;
        for ty=0,L.Height-1 do for tx=0,L.Width-1 do if L.IsLane(tx,ty) and L.HexDistance(x,y,tx,ty) < 2 then bad = bad + 1 end end end end end end
      return {land, bad} end)()""")
    check("islands exist and never touch a lane", islands[1] > 60 and islands[2] == 0, f"{islands[1]} tiles, {islands[2]} touching")

def part_matches():
    ALARMS = "ERROR|REFUSED|INTERFERENCE|STUCK|MISSING"
    jobs = [(i, "1v1") for i in range(1, 41)] + [(i, m) for m in ("2v2", "ffa") for i in range(1, 13)] + [(7, "1v1")]
    with ProcessPoolExecutor(max_workers=6) as pool:
        results = list(pool.map(play, *zip(*jobs)))
    for mode in MODES:
        mine = [r for r, job in zip(results[:-1], jobs) if job[1] == mode]
        wins, lengths = {}, sorted(t for t, _, _ in mine)
        for _, w, _ in mine:
            wins[w] = wins.get(w, 0) + 1
        bad = [l for _, _, logs in mine for l in logs if re.search(ALARMS, l)]
        check(f"{len(mine)} {mode} bot matches: no errors, stuck or refused units", not bad, "; ".join(bad[:3]))
        check(f"nearly every {mode} match gets a winner", wins.get(None, 0) <= len(mine) // 12,
              f"wins by team {wins}, median turns {lengths[len(lengths) // 2]}, longest {lengths[-1]}")
        if mode == "1v1":
            check("neither side is favored", min(wins.get(0, 0), wins.get(1, 0)) >= 10)
    check("same seed gives identical match", results[6] == results[-1])
    text = "\n".join(l for _, _, logs in results for l in logs)
    for what in ("Warlord", "Giant Elephant", "Sharpshooter", "Ballista", "Repair crystal", "Next age", "reached the Steel Age"):
        check(f"bots use: {what}", what in text, f"{text.count(what)} times")

def part_shop():
    # --- waves, queue, cancel
    lua = match(1, bots=False)
    lua.execute("for i=1,5 do ContextPtr.input(256, 49) end")
    check("key 1 queues, stops when out of gold", lua.eval("Players[0].gold") == 30 and count(lua) == 0 and "x4" in text_of(lua, "RowQueue1"), text_of(lua, "RowQueue1"))
    lua.execute("Controls.Row1.rclick()")
    check("right-click takes one back with a refund", lua.eval("Players[0].gold") == 70 and "x3" in text_of(lua, "RowQueue1"))
    lua.execute("for t=1,3 do MOCK.Turn() end")
    before = count(lua)
    lua.execute("MOCK.Turn()")
    check("the wave leaves on schedule, all together", (before, count(lua)) == (0, 6), f"{before} then {count(lua)}")
    lua.execute("for t=1,4 do MOCK.Turn() end")
    rows = lua.eval("(function() local s,n={},0 for u in Players[0]:Units() do if not s[u:GetY()] then s[u:GetY()]=true n=n+1 end end return n end)()")
    check("a marching wave uses at least 3 rows", rows >= 3, f"rows={rows}")
    check("human city busy, war declared", lua.eval("Players[0].city.production == 200 and Teams[0].war[1] == true"))
    for mode in ("1v1", "2v2"):
        lua = match(1, mode, bots=False)
        lua.execute("Players[0].gold = 9999; for i=1,20 do Controls.Row1.click() end; for t=1,4 do MOCK.Turn() end")
        cap = lua.eval(f"CivBattleConfig.UnitCap[{MODES[mode][0]}]")
        check(f"unit cap holds and a full wave fits ({mode})", count(lua) == cap, f"units={count(lua)}")

    # --- nations
    lua = match(1, bots=False, civs=["ROME", "NETHERLANDS"])
    check("Rome's shop sells Legions instead of Warriors", "2 Legions" in text_of(lua, "RowName1") and "Spearmen" in text_of(lua, "RowName2"), text_of(lua, "RowName1"))
    check("the match opens by naming the enemy nation", "Traders" in text_of(lua, "NewsLabel"), text_of(lua, "NewsLabel"))
    lua.execute('Players[0].gold = 900; Players[0].script = "0;500;1;0;"; Buy(0, 1); for t=1,4 do MOCK.Turn() end')
    own = lambda n: lua.eval(f"(function() local n=0 for u in Players[0]:Units() do if u.t == GameInfoTypes.{n} then n=n+1 end end return n end)()")
    first = own("UNIT_CIVBATTLE_ROME_1")
    lua.execute("Buy(0, 16); Buy(0, 1); for t=1,5 do MOCK.Turn() end")
    check("Legions march, and grow with the age", first == 2 and own("UNIT_CIVBATTLE_ROME_2") == 2)
    lua = match(1, bots=False, civs=["FRANCE", "PERSIA"])
    lua.execute("G = Players[0].gold; Controls.Row1.click(); P = G - Players[0].gold; Controls.Row1.rclick()")
    check("cheap armies cost less and refund the same", lua.eval("P") == 32 and lua.eval("Players[0].gold == G"))
    lua.execute("U = Players[1]:InitUnit(GameInfoTypes.UNIT_CIVBATTLE_PERSIA_1, 27, 17); U.hp = 50; MOCK.turn = 1; GameEvents.PlayerDoTurn.Fire(1)")
    check("Immortals heal themselves", lua.eval("U.hp") == 60, str(lua.eval("U.hp")))

    # --- glory, ages, heroes, towers, repair
    lua = match(1, bots=False)
    lua.execute('Players[0].gold = 5000; ContextPtr.input(256, 87); ContextPtr.input(256, 54)')
    check("W opens the crystal page; no glory, no purchase", state(lua, 2) == "1" and "glory" in lua.eval("Controls.Row6.tip"), lua.eval("Controls.Row6.tip"))
    lua.execute('Players[0].script = "0;500;1;0;"; ContextPtr.input(256, 54); ContextPtr.input(256, 49); ContextPtr.input(256, 50); for i=1,5 do ContextPtr.input(256, 52) end')
    check("next age works at once", state(lua, 2) == "2")
    check("only one hero at a time", state(lua, 4) == "11", state(lua, 4))
    check("Ballista limit holds", count(lua) == 3, f"{count(lua)}")
    lua.execute("Players[0].city.damage = 50; ContextPtr.input(256, 53); ContextPtr.input(256, 53)")
    check("repair heals and doubles in price", lua.eval("Players[0].city.damage") == 0 and state(lua, 3) == "2" and "400" in text_of(lua, "RowCost5"), text_of(lua, "RowCost5"))
    where = "(function() local t={} for u in Players[0]:Units() do if u.t == 504 then t[#t+1]=u:GetX()..':'..u:GetY() end end table.sort(t) return table.concat(t,' ') end)()"
    home = lua.eval(where)
    lua.execute("ContextPtr.input(256, 87); for i=1,2 do ContextPtr.input(256, 49) end; for t=1,8 do MOCK.Turn() end")
    check("Ballistas never leave their post", lua.eval(where) == home, home)
    kinds = lua.eval("(function() local s={} for u in Players[0]:Units() do s[u.t]=true end return s[201] and s[501] and not s[101] end)()")
    check("an Iron Age wave sends Swordsmen and the hero", kinds)
    lua = match(1, bots=False)
    lua.execute("Players[1].gold = 0; CivBattleConfig.IncomePerTurn = 0; A = Players[0]:InitUnit(501, 19, 17); B = Players[0]:InitUnit(101, 20, 17); B.hp = 50; E = Players[0]:InitUnit(502, 19, 19); F = Players[1]:InitUnit(102, 23, 19); F.moves = 0; HP = B.hp; MOCK.turn = 1; GameEvents.PlayerDoTurn.Fire(0)")
    check("Warlord heals friends", lua.eval("B.hp") == 58, f"{lua.eval('B.hp')}")
    lua.execute("Players[0]:InitUnit(9, 16, 17); GameEvents.PlayerDoTurn.Fire(0)")
    check("a Great General would be removed", lua.eval("(function() for u in Players[0]:Units() do if u.t == 9 then return false end end return true end)()"))

def part_rules():
    # --- setup screen: click 2 vs 2, Hard, Start
    lua = LuaRuntime()
    lua.globals().py_source = lambda n: read(SRC / f"{n}.lua")
    ids = set(re.findall(r'ID="(\w+)"', read(SRC / "CivBattleLoadScreen.xml")))
    lua.execute("IDS = {" + ",".join(f"{i}=true" for i in ids) + "}")
    lua.execute("""function include(n) if n ~= "IconSupport" then assert(loadstring(py_source(n), n))() end end
      local function rows() return setmetatable({}, { __index = function(_, k) return { ID = k, ShortDescription = k } end, __call = function() return function() end end }) end
      GameInfo = { Worlds = rows(), Civilizations = rows(), HandicapInfos = rows(), Victories = rows(), Units = rows() }; Locale = { ConvertTextKey = function(t) return t end }; function IconHookup(p, size, atlas, c) assert(c) end
      GameDefines, Mouse, KeyEvents, Keys = { MAX_MAJOR_CIVS = 22 }, { eLClick = 1 }, { KeyDown = 256 }, { VK_ESCAPE = 27 }
      SlotStatus, SlotClaim = { SS_COMPUTER = "bot", SS_CLOSED = "closed" }, { SLOTCLAIM_ASSIGNED = 1 }
      Controls = setmetatable({}, { __index = function(t, k) assert(IDS[k], k); local c = { SetText = function(s, x) s.text = x end, RegisterCallback = function(s, _, f) s.click = f end, SetHide = function(s, h) s.hide = h end, SetToolTipString = function(s, x) s.tip = x end, CalculateSize = function() end, ReprocessAnchoring = function() end }; rawset(t, k, c); return c end })
      CELLS = {}; ContextPtr = { SetInputHandler = function() end, BuildInstanceForControl = function(_, name, t, parent) assert(name == "NationInstance" and parent);
        for _, k in ipairs({ "Button", "Mark", "Icon", "Question" }) do assert(IDS[k]); t[k] = { SetHide = function(s, h) s.hide = h end, SetToolTipString = function(s, x) s.tip = x end, RegisterCallback = function(s, _, f) s.click = f end } end
        table.insert(CELLS, t) end }; UIManager = { SetUICursor = function() end }
      team, slot, civ = {}, {}, {}
      PreGame = setmetatable({ SetTeam = function(i, t) team[i] = t end, SetSlotStatus = function(i, v) slot[i] = v end, SetCivilization = function(i, v) civ[i] = v end, SetHandicap = function(_, h) handicap = h end }, { __index = function() return function() end end })
      Modding = { GetActivatedModVersion = function() return 1 end, GetEvaluatedFilePath = function() return { EvaluatedPath = "x" } end }
      Events = { SerialEventStartGame = function() started = true end }""")
    lua.execute(read(SRC / "CivBattleLoadScreen.lua"))
    lua.execute("Controls.Mode2.click(); Controls.Difficulty3.click(); Controls.StartButton.click()")
    check("setup screen starts a Hard 2v2", lua.eval("started and handicap == 'HANDICAP_IMMORTAL' and team[0] == 0 and team[1] == 1 and team[2] == 0 and team[3] == 1 and slot[3] == 'bot' and slot[4] == 'closed' and civ[3] ~= nil"))

    check("the picker shows all nations plus Random; Rome is the default", lua.eval("#CELLS") == len(NATIONS) + 1 and lua.eval("civ[0]") == "CIVILIZATION_ROME" and lua.eval("civ[1]") == -1)
    for i, n in enumerate(NATIONS):
        lua.execute(f"CELLS[{i + 1}].Button.click(); Controls.StartButton.click()")
        if lua.eval("civ[0]") != "CIVILIZATION_" + n["Civ"] or lua.eval(f"CELLS[{i + 1}].Mark.hide"):
            check(f"picking {n['Civ']}", False)
    check("a picked nation is the one you play", lua.eval("civ[0]") == "CIVILIZATION_ZULU", lua.eval("Controls.NationNote.text"))
    lua.execute("CELLS[#CELLS].Button.click(); Controls.StartButton.click()")
    check("Random leaves the choice to Civ", lua.eval("civ[0]") == -1)

    # --- drawing problems are logged, and the match goes on
    lua = match(1, bots=False)
    lua.execute("Controls.CellFill2.SetColor = nil; MOCK.ids.PushLabel = nil; Controls.PushLabel = nil; for t=1,6 do MOCK.Turn() end")
    noted = [l for l in lua.eval("MOCK.logs").values() if "UI ERROR" in l]
    check("a broken control is logged but does not stop the match", lua.eval("MOCK.turn") == 6 and len(noted) == 2, f"{len(noted)} lines")

    # --- teams
    lua = match(2, "2v2")
    check("allies are not at war, enemies are", lua.eval("Teams[0].war[1] == true and Teams[0].war[2] == nil"))
    hard = sum(play_skill(s)[0] for s in range(1, 9))
    check("a Hard bot beats an Easy one", hard >= 6, f"{hard} of 8")

    # --- auto turn, sound, clean screen
    lua = match(1, bots=False)
    tick = lambda n: lua.execute(f"for i=1,{n} do ContextPtr.update(0.5) end")
    ended = lambda: lua.eval("MOCK.ended")
    tick(3); early = ended(); tick(1)
    check("auto turn ends the turn after 2s, not before", (early, ended()) == (0, 1))
    check("sound effects are off during the match", lua.eval("MOCK.volume") == 0)
    lua.execute('MOCK.open = "/InGame/GameMenu"'); tick(20)
    check("menu pauses auto turn and restores the volume", ended() == 1 and lua.eval("MOCK.volume") == 0.8)
    lua.execute("MOCK.open = nil; MOCK.block = 5"); tick(20)
    blocked = [l for l in lua.eval("MOCK.logs").values() if "BLOCKED" in l]
    check("auto turn waits and logs once when blocked", ended() == 1 and len(blocked) == 1)
    quick = lambda: lua.eval('Game.options["GAMEOPTION_QUICK_MOVEMENT"]')
    before = quick(); lua.execute("Controls.AutoButton.click()"); fast = quick(); lua.execute("Controls.AutoButton.click()")
    check("only the fast speed skips walking animations", (before, fast, quick()) == (False, True, False))
    lua.execute("MOCK.block = -1; for i=1,2 do Controls.AutoButton.click() end"); tick(40)
    check("auto turn can be switched off", ended() == 1 and text_of(lua, "AutoButton") == "Turn: manual")
    lua.execute("ContextPtr.shutdown()")
    check("volume is restored on exit", lua.eval("MOCK.volume") == 0.8)
    check("message spam and turn banner are hidden", lua.eval('MOCK.hidden["/InGame/AlertStack"] and MOCK.hidden["/InGame/WorldView/NewTurn"]'))

    # --- center control
    lua = match(1, bots=False)
    lua.execute("Players[1].gold = 0; CivBattleConfig.IncomePerTurn = 0; Players[0]:InitUnit(101, 22, 17); MOCK.Turn()")
    check("pushing past the center hurts the crystal", lua.eval("Players[1].city.damage") == 3, text_of(lua, "PushLabel"))
    lua.execute("Players[1].city.damage = 198; MOCK.Turn()")
    check("a worn-down crystal ends the match", lua.eval("MOCK.winner") == 0)

    # --- the interference alarm must actually ring
    lua = match(1, meddle=True); lua.execute("for t=1,10 do MOCK.Turn() end")
    check("interference detector works", any("INTERFERENCE" in l for l in lua.eval("MOCK.logs").values()))

def part_game():
    # --- our XML, applied to a copy of the real game database
    db = pathlib.Path.home() / "Documents/My Games/Sid Meier's Civilization 5/cache/Civ5DebugDatabase.db"
    db_textures = set()
    if db.exists():
        con = sqlite3.connect(":memory:")
        sqlite3.connect(db.as_uri() + "?mode=ro", uri=True).backup(con)
        db_textures = {r[0] for r in con.execute("select Filename from IconTextureAtlases")}
        # The file reflects Civ's last session, so clear out what an earlier version of this mod left there.
        for (table,) in con.execute("select name from sqlite_master where type='table'").fetchall():
            for column in con.execute(f"pragma table_info({table})").fetchall():
                if column[1] in ("Type", "PromotionType", "UnitType"):
                    con.execute(f"delete from {table} where {column[1]} like '%CIVBATTLE%'")
        problems = []
        for table in [t for f in ("CivBattleData.xml", "CivBattleNations.xml") for t in ET.parse(SRC / f).getroot()]:
            if table.tag.startswith("Language"):
                continue
            for op in table:
                try:
                    if op.tag == "Row":
                        v = {c.tag: c.text for c in op}
                        con.execute(f"insert into {table.tag} ({','.join(v)}) values ({','.join('?' * len(v))})", list(v.values()))
                        continue
                    where = op.attrib if op.tag == "Delete" else op.find("Where").attrib
                    cond = " and ".join(f"{k}=?" for k in where)
                    if op.tag == "Delete":
                        n = con.execute(f"delete from {table.tag} where {cond}", list(where.values())).rowcount
                    else:
                        sets = op.find("Set").attrib
                        n = con.execute(f"update {table.tag} set {','.join(k + '=?' for k in sets)} where {cond}", [*sets.values(), *where.values()]).rowcount
                    if op.tag == "Delete":   # may already be gone for the same reason; the names must still be real
                        real = con.execute("select count(*) from Units where Type=?", (where["UnitType"],)).fetchone()[0]
                        if "PromotionType" in where:
                            real = real and con.execute("select count(*) from UnitPromotions where Type=?", (where["PromotionType"],)).fetchone()[0]
                        if not real or n > 1:
                            problems.append(f"{table.tag} Delete {where}")
                    elif n != 1:
                        problems.append(f"{table.tag} {op.tag} touched {n} rows")
                except sqlite3.Error as e:
                    problems.append(f"{table.tag}: {e}")
        classes = con.execute("select count(*) from UnitClasses where Type in ('UNITCLASS_SPEARMAN','UNITCLASS_PIKEMAN','UNITCLASS_LANDSKNECHT')").fetchone()[0]
        check("database changes apply to the real game database", not problems and classes == 3, "; ".join(problems))
        civs = {r[0][13:] for r in con.execute("select Type from Civilizations where Playable=1")}
        check("every playable nation is in the picker once", sorted(civs) == sorted(n["Civ"] for n in NATIONS), f"{len(civs)} nations")
        bad = [r[0] for r in con.execute("""select u.Type from Units u where u.Type like 'UNIT_CIVBATTLE%' and (
            not exists (select 1 from ArtDefine_UnitInfos a where a.Type = u.UnitArtInfo) or not exists (select 1 from UnitClasses c where c.Type = u.Class)
            or not exists (select 1 from UnitCombatInfos c where c.Type = u.CombatClass) or not exists (select 1 from IconTextureAtlases i where i.Atlas = u.IconAtlas and i.IconSize = 45))""")]
        bad += [r[0] for r in con.execute("select f.PromotionType from Unit_FreePromotions f where f.UnitType like 'UNIT_CIVBATTLE%' and not exists (select 1 from UnitPromotions p where p.Type = f.PromotionType)")]
        check("nation units have real art, icons, classes and promotions", not bad, str(bad[:3]))
        # The loading screen crashes on a leader without a trait; Civ's own traits would unbalance matches.
        left = con.execute("""select count(*) from Civilizations c join Civilization_Leaders l on l.CivilizationType = c.Type
            left join Leader_Traits t on t.LeaderType = l.LeaderheadType left join Traits x on x.Type = t.TraitType
            where c.Playable=1 and (x.Type is null or x.Type not like 'TRAIT_CIVBATTLE%')""").fetchone()[0]
        check("every nation's stock bonus is replaced by an empty one", left == 0, f"{left} left")
        check("CivBattleNations.xml is up to date with the config", nation_tool.generate() == read(SRC / "CivBattleNations.xml"))
        # The fake engine must fight with the same numbers as the mod.
        lua = match(1)
        differ = []
        for name, i in lua.eval("UNIT_NAMES").items():
            row = con.execute("select Combat, RangedCombat, Moves, NoMaintenance from Units where Type=?", (name,)).fetchone()
            st = lua.eval(f"STATS[{i}]")
            needs = con.execute("select count(*) from Unit_ResourceQuantityRequirements where UnitType=?", (name,)).fetchone()[0]
            if (int(row[0]), int(row[1]), int(row[2]), int(row[3]), needs) != (st["s"], st["rs"] or 0, st["mv"], 1, 0):
                differ.append(f"{name} {row} needs={needs}")
        check("unit stats match the fake engine", not differ, "; ".join(differ))
    else:
        print("SKIP database check: run Civ 5 once first")

    # --- people install dist/ straight from the download, so it must match src/
    dist = next((ROOT / "dist").glob("CivBattle (v *)"))
    built = {f.name: f.read_bytes() for f in dist.iterdir() if f.suffix != ".modinfo"}
    listed = dict(re.findall(r'<File md5="(\w+)"[^>]*>([^<]+)<', read(next(dist.glob("*.modinfo")))))
    check("dist is up to date (else run tools/build.py)", built == {f.name: f.read_bytes() for f in SRC.iterdir()}
        and {h: n for h, n in listed.items()} == {hashlib.md5(b).hexdigest().upper(): n for n, b in built.items()})

    # --- a texture name that does not exist opens a "Texture Load Error" window for each use
    if db_textures:
        used = set(re.findall(r'Texture="([^"]+)"', "".join(read(f) for f in SRC.glob("*.xml"))))
        check("every texture named in our XML exists", used <= db_textures, str(sorted(used - db_textures)))

    # --- every engine name we use exists in the installed game
    dll = GAME / "Assets/DLC/Expansion2/CvGameCore_Expansion2.dll"
    if dll.exists():
        known = set(re.findall(rb"[A-Za-z_][A-Za-z0-9_]{2,}", dll.read_bytes()))
        code = re.sub(r"--[^\n]*", "", "\n".join(read(SRC / f) for f in ("CivBattle.lua", "CivBattle_Cross.lua")))
        used = set(re.findall(r":([A-Z]\w+)\(", code)) | set(re.findall(r"\b(?:Game|Map|GameEvents)\.(\w+)", code))
        ui = {"SetToolTipString", "IsHidden", "LookUpControl", "SetUpdate", "SetText", "SetAlpha", "SetSizeX", "SetColor", "SetShutdown", "QueuePopup", "SetHide", "SetInputHandler", "RegisterCallback"}
        missing = sorted(u for u in used - ui if u.encode() not in known)
        check("engine function names found in game DLL", not missing, f"{len(used - ui)} checked; missing: {missing}")
        defs = read(GAME / "Assets/DLC/Expansion2/Gameplay/XML/GlobalDefines.xml")
        check("quick movement option known to the engine", b"GAMEOPTION_QUICK_MOVEMENT" in dll.read_bytes())
        check("MOVE_DENOMINATOR defined", 'Name="MOVE_DENOMINATOR"' in defs)
    else:
        print("SKIP game checks: Civ 5 not found at", GAME)

def run_part(name):
    """Runs one part in its own process; returns its output and number of failures."""
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        globals()["part_" + name]()
    return out.getvalue(), failures

def main():
    quick = ["shape", "shop", "rules", "game"]   # independent of each other
    with ProcessPoolExecutor(max_workers=len(quick)) as pool:
        waiting = [pool.submit(run_part, n) for n in quick]
        part_matches()
        total = failures
        for w in waiting:
            out, failed = w.result()
            print(out, end=""); total += failed
    print("ALL PASSED" if total == 0 else f"{total} FAILED")
    sys.exit(1 if total else 0)

if __name__ == "__main__":
    main()
