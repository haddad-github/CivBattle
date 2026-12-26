-- A tiny stand-in for the Civ 5 engine: enough to run the real mod scripts.
-- It proves our logic, NOT that Civ 5 behaves this way.
MOCK = { turn = 0, active = 0, logs = {}, nextUnit = 1, seed = 1, meddle = false };
function print(...) local t = {}; for _, v in ipairs({...}) do t[#t+1] = tostring(v); end table.insert(MOCK.logs, table.concat(t, " ")); end
local rnd;
function rnd_(n) return rnd(n); end
function rnd(n) MOCK.seed = (MOCK.seed * 16807) % 2147483647; return MOCK.seed % n; end

local function Event() local e = { list = {} }; e.Add = function(f) table.insert(e.list, f); end; e.Fire = function(...) for _, f in ipairs(e.list) do f(...); end end; return e; end
local function Events_() return setmetatable({}, { __index = function(t, k) local e = Event(); rawset(t, k, e); return e; end }); end
GameEvents, Events = Events_(), Events_();
GameDefines = { MAX_MAJOR_CIVS = 22, MOVE_DENOMINATOR = 60 };
MissionTypes = { MISSION_MOVE_TO = 0, MISSION_RANGE_ATTACK = 5 };
-- Real Civ 5 stats and (below) the real damage formula from CvUnit::getCombatDamage.
-- s = strength, rs = ranged strength, mv = moves, k = kind (what counters it), vs = its bonus. Same numbers as CivBattleData.xml.
STATS = { [9] = { s=0, mv=2 } };
UNIT_NAMES = {};
local function def(id, name, st) STATS[id] = st; UNIT_NAMES[name] = id; end
local ages = { { 8, 11, 5, 7, 12 }, { 12, 16, 7, 10, 17 }, { 17, 23, 10, 15, 25 } };
local names = { { "WARRIOR", "SWORDSMAN", "LONGSWORDSMAN" }, { "SPEARMAN", "PIKEMAN", "GERMAN_LANDSKNECHT" }, { "ARCHER", "COMPOSITE_BOWMAN", "CROSSBOWMAN" }, { "HORSEMAN", "KNIGHT", "LANCER" } };
for a, v in ipairs(ages) do
	def(a*100+1, "UNIT_" .. names[1][a], { s=v[1], mv=2, k="sword" });
	def(a*100+2, "UNIT_" .. names[2][a], { s=v[2], mv=2, k="spear", vs={ horse=1.5 } });
	def(a*100+3, "UNIT_" .. names[3][a], { s=v[3], rs=v[4], mv=2, k="archer", vs={ spear=1.5 } });
	def(a*100+4, "UNIT_" .. names[4][a], { s=v[5], mv=4, k="horse", city=0.67, vs={ archer=1.5 } });
end
def(501, "UNIT_JAPANESE_SAMURAI", { s=18, mv=2, k="sword" });
def(502, "UNIT_CARTHAGINIAN_FOREST_ELEPHANT", { s=20, mv=2, k="horse", city=0.67 });
def(503, "UNIT_ARABIAN_CAMELARCHER", { s=10, rs=13, mv=2, range=3, k="archer" });
def(504, "UNIT_ROMAN_BALLISTA", { s=11, rs=12, mv=2, k="siege" });
-- A nation's own unit: fights like army number `slot`, with the numbers from CivBattleNations.xml.
function MOCK.DefNationUnit(id, name, slot, s, rs, mv)
	local like = STATS[100 + slot];
	def(id, name, { s=s, rs=rs, mv=mv, k=like.k, vs=like.vs, city=like.city }); GameInfoTypes[name] = id;
end
MOCK.killsBy, MOCK.bought = {}, {};
local function hit(me, them, wounds) local r = math.max(me, them) / math.min(me, them); r = (((r + 3) / 4) ^ 4 + 1) / 2; if them > me then r = 1 / r; end
	return math.max(1, math.floor((24 + rnd_(1200) / 100) * (1 - wounds * 0.33 / 100) * r)); end
OrderTypes = { ORDER_CONSTRUCT = 1 };
PlotTypes = { PLOT_MOUNTAIN = 0, PLOT_HILLS = 1, PLOT_LAND = 2, PLOT_OCEAN = 3 };
TerrainTypes = { TERRAIN_GRASS = 0, TERRAIN_PLAINS = 1, TERRAIN_DESERT = 2, TERRAIN_TUNDRA = 3, TERRAIN_SNOW = 4, TERRAIN_COAST = 5, TERRAIN_OCEAN = 6 };
GameOptionTypes = setmetatable({}, { __index = function(_, k) return k; end });
GameInfoTypes = { CONTROL_ENDTURN = 77, HANDICAP_CHIEFTAIN = 1, HANDICAP_PRINCE = 3, HANDICAP_IMMORTAL = 6, PROMOTION_CIVBATTLE_AGE2 = 902, PROMOTION_CIVBATTLE_AGE3 = 903 };
for name, id in pairs(UNIT_NAMES) do GameInfoTypes[name] = id; end
local function icons(_, k) assert(UNIT_NAMES[k], k); return { PortraitIndex = 1, IconAtlas = "UNIT_ATLAS_1" }; end
GameInfo = { Units = setmetatable({}, { __index = icons }), Features = { FEATURE_ICE = { ID = 1 }, FEATURE_JUNGLE = { ID = 2 }, FEATURE_OASIS = { ID = 4 }, FEATURE_FOREST = { ID = 5 }, FEATURE_ATOLL = { ID = 6 } }, Buildings = { BUILDING_CIVBATTLE_CRYSTAL = { ID = 200 } } };
Mouse, KeyEvents, Keys = { eLClick = 1, eRClick = 2 }, { KeyDown = 256 }, { W = 87 };
function IconHookup(i, size, atlas, control) assert(i and size == 45 and atlas and control); end
MOCK.volume, MOCK.hidden = 0.8, {};
function GetVolumeKnobIDFromName(n) assert(n == "USER_VOLUME_SFX"); return 3; end
function GetVolumeKnobValue(id) assert(id == 3); return MOCK.volume; end
function SetVolumeKnobValue(id, v) assert(id == 3); MOCK.volume = v; end
UIManager, PopupPriority = { QueuePopup = function() end }, { InGameMenu = 1 };
local function Control() return { SetText = function(s, t) assert(t ~= nil); s.text = tostring(t); end, SetToolTipString = function(s, t) s.tip = t; end, SetAlpha = function(s, a) s.alpha = a; end,
	SetHide = function(s, h) assert(type(h) == "boolean"); s.hide = h; end, SetSizeX = function(s, x) assert(x >= 1 and x <= 150); s.size = x; end, SetColor = function(s, c) assert(c.x and c.w); end,
	RegisterCallback = function(s, e, f) if e == 2 then s.rclick = f; else s.click = f; end end }; end
-- Only controls that exist in CivBattle.xml: the test fills MOCK.ids from the file.
Controls = setmetatable({}, { __index = function(t, k) assert(MOCK.ids[k], "no such control: " .. tostring(k)); local c = Control(); rawset(t, k, c); return c; end });
ContextPtr = { SetInputHandler = function(s, f) s.input = f; end, SetHide = function() end, SetUpdate = function(s, f) s.update = f; end, SetShutdown = function(s, f) s.shutdown = f; end,
	LookUpControl = function(s, p) return { IsHidden = function() return MOCK.open ~= p; end, SetHide = function(_, h) MOCK.hidden[p] = h; end }; end };
TaskTypes, EndTurnBlockingTypes = { TASK_RANGED_ATTACK = 9 }, { NO_ENDTURN_BLOCKING_TYPE = -1 };
MOCK.block, MOCK.ended = -1, 0;
Game = { options = {}, IsProcessingMessages = function() return false; end, DoControl = function(c) assert(c == 77); MOCK.ended = MOCK.ended + 1; end, GetGameTurn = function() return MOCK.turn; end, GetStartTurn = function() return 0; end,
	GetActivePlayer = function() return MOCK.active; end, SetOption = function(o, v) Game.options[o] = v; end,
	Rand = function(n, why) assert(type(why) == "string"); return rnd(n); end,
	CityPushOrder = function(city, _, id) city.production = id; end };

-- map
local plots, W, H = {}, 0, 0;
function MOCK.InitMap(w, h) W, H = w, h; plots = {}; for y = 0, h-1 do for x = 0, w-1 do
	plots[y*w+x] = { x=x, y=y, units={}, revealed={},
		GetX=function(s) return s.x; end, GetY=function(s) return s.y; end,
		SetPlotType=function(s,t) assert(t); s.plotType=t; end, SetTerrainType=function(s,t) assert(t); s.terrain=t; end, SetFeatureType=function(s,f,v) assert(f and v == -1); s.feature=f; end, ChangeVisibilityCount=function(s,t) s.visible = true; end,
		GetNumUnits=function(s) return #s.units; end, GetUnit=function(s,i) return s.units[i+1]; end,
		IsCity=function(s) return s.city ~= nil; end, GetPlotCity=function(s) return s.city; end,
		SetRevealed=function(s,t,v) s.revealed[t]=v; end };
end end end
function Plots() local i = -1; return function() i = i + 1; if plots[i] then return i, plots[i]; end end; end
local function dist(x1,y1,x2,y2) local q1,q2=x1-(y1-y1%2)/2,x2-(y2-y2%2)/2; local dq,dr=q1-q2,y1-y2; return (math.abs(dq)+math.abs(dr)+math.abs(dq+dr))/2; end
Map = { GetPlot = function(x, y) if x<0 or y<0 or x>=W or y>=H then return nil; end return plots[y*W+x]; end, PlotDistance = dist };

-- units
local function removeUnit(u) for i, v in ipairs(u.plot.units) do if v == u then table.remove(u.plot.units, i); break; end end; Players[u.owner].units[u.id] = nil; u.dead = true; end
local function place(u, plot) if u.plot then for i, v in ipairs(u.plot.units) do if v == u then table.remove(u.plot.units, i); break; end end end; u.plot = plot; table.insert(plot.units, u); assert(#plot.units == 1 or MOCK.turn == 0, "two units on one tile"); assert(plot.plotType == PlotTypes.PLOT_LAND, "unit off the lanes"); end
local Unit = {}; Unit.__index = Unit;
function Unit:GetID() return self.id; end
function Unit:GetX() return self.plot.x; end
function Unit:GetY() return self.plot.y; end
function Unit:GetTeam() return Players[self.owner]:GetTeam(); end
function Unit:GetDamage() return 100 - self.hp; end
function Unit:SetDamage(d) assert(d >= 0 and d < 100, "scripted death"); self.hp = 100 - d; end
function Unit:SetHasPromotion(p, on) assert(type(on) == "boolean"); self.boost = self.boost or {}; self.boost[p] = on or nil; end
function Unit:GetCurrHitPoints() return self.hp; end
function Unit:IsDelayedDeath() return self.dead or false; end
function Unit:MaxMoves() return STATS[self.t].mv * 60; end
function Unit:MovesLeft() return self.moves; end
function Unit:GetUnitType() return self.t; end
function Unit:IsCombatUnit() return self.t ~= 9; end
function Unit:IsRanged() return STATS[self.t].rs ~= nil; end
function Unit:CanRangeStrikeAt(x, y) local d = dist(self.plot.x, self.plot.y, x, y); return self.moves > 0 and d >= 1 and d <= (STATS[self.t].range or 2); end
function Unit:SetMoves(m) self.moves = m; end
function Unit:SetExperience(x) self.xp = x; end
function Unit:Kill() removeUnit(self); end
local CITY = 11;
local function killed(victim, by) removeUnit(victim); GameEvents.UnitKilledInCombat.Fire(by, victim.owner, victim.t); end
local function boost(u) local b = u.boost or {}; return b[903] and 2.1 or b[902] and 1.45 or 1; end
local function bonus(u, foe) return ((STATS[u.t].vs or {})[STATS[foe.t].k] or 1) * boost(u); end
local function strength(u, foe) return STATS[u.t].s * bonus(u, foe); end
-- Zone of control: stepping next to an enemy ends the move.
local function zoc(u) for _, n in ipairs(CivBattleLogic.Neighbors(u.plot.x, u.plot.y)) do local f = Map.GetPlot(n.x, n.y).units[1]; if f and f:GetTeam() ~= u:GetTeam() then return true; end end end
function Unit:PushMission(m, x, y)
	assert(not self.dead);
	local to = Map.GetPlot(x, y);
	if self.moves <= 0 then return; end
	local foe, city = to.units[1], to.city;
	if m == MissionTypes.MISSION_RANGE_ATTACK then
		assert(self:CanRangeStrikeAt(x, y)); self.moves = 0; self.xp = 2;
		if city then assert(city:GetTeam() ~= self:GetTeam()); city.damage = math.min(199, city.damage + hit(STATS[self.t].rs * boost(self), CITY, 100 - self.hp));
		else assert(foe:GetTeam() ~= self:GetTeam()); foe.xp = 2; foe.hp = foe.hp - hit(STATS[self.t].rs * bonus(self, foe), strength(foe, self), 100 - self.hp); if foe.hp <= 0 then killed(foe, self.owner); end end
		return;
	end
	assert(m == MissionTypes.MISSION_MOVE_TO);
	assert(dist(self.plot.x, self.plot.y, x, y) == 1, "step longer than one tile");
	if city and city:GetTeam() ~= self:GetTeam() then
		assert(not self:IsRanged(), "ranged unit charged a city");
		self.moves = 0; self.xp = 5;
		local mine = STATS[self.t].s * (STATS[self.t].city or 1) * boost(self);
		city.damage = city.damage + hit(mine, CITY, 100 - self.hp); self.hp = self.hp - hit(CITY, mine, 0);
		if city.damage >= 200 then self.hp = math.max(1, self.hp); MOCK.Capture(city, self.owner);
		elseif self.hp <= 0 then removeUnit(self); end
	elseif foe and foe:GetTeam() ~= self:GetTeam() then
		assert(not self:IsRanged(), "ranged unit charged");
		foe.xp = 5; self.xp = 5; self.moves = 0;
		local a, d = strength(self, foe), strength(foe, self);
		local toFoe, toMe = hit(a, d, 100 - self.hp), hit(d, a, 100 - foe.hp);
		foe.hp = foe.hp - toFoe; self.hp = self.hp - toMe;
		if foe.hp <= 0 then self.hp = math.max(1, self.hp); killed(foe, self.owner); place(self, to);
		elseif self.hp <= 0 then killed(self, foe.owner); end
	elseif not foe and not city then place(self, to); self.moves = zoc(self) and 0 or self.moves - 60; end
end

-- players
local function Player(id, exists, human)
	local p = { id=id, units={}, cities={}, gold=0, alive=exists };
	function p:GetID() return id; end function p:GetTeam() return MOCK.teams and MOCK.teams[id] or id; end function p:GetCivilizationType() return GameInfoTypes["CIVILIZATION_" .. ((MOCK.civs or {})[id] or "NONE")] or -1; end function p:GetPlayerColors() return { x=1, y=1, z=0, w=1 }, { x=0.1, y=0, z=0.3, w=1 }; end function p:GetHandicapType() return MOCK.handicap or 3; end function p:GetCivilizationShortDescription() return "Civ" .. id; end
	function p:IsEverAlive() return exists; end function p:IsAlive() return self.alive; end
	function p:CalculateGoldRate() return 3; end function p:IsTurnActive() return true; end function p:GetEndTurnBlockingType() return MOCK.block; end
	function p:GetScriptData() return self.script or ""; end function p:SetScriptData(s) assert(type(s) == "string"); self.script = s; end
	function p:SetCombatExperience(x) self.cxp = x; end
	function p:IsHuman() return human; end
	function p:GetGold() return self.gold; end function p:SetGold(g) self.gold = g; end
	function p:ChangeGold(g) self.gold = self.gold + g; assert(self.gold >= 0, "negative gold"); end
	function p:SetStartingPlot(s) self.start = s; end function p:GetStartingPlot() return self.start; end
	function p:Units() local l = {}; for _, u in pairs(self.units) do l[#l+1] = u; end local i = 0; return function() i = i + 1; return l[i]; end; end
	function p:InitUnit(t, x, y) assert(t); local u = setmetatable({ id=MOCK.nextUnit, owner=id, hp=100, moves=STATS[t].mv * 60, t=t }, Unit); MOCK.nextUnit = MOCK.nextUnit + 1; self.units[u.id] = u; place(u, Map.GetPlot(x, y)); return u; end
	function p:Found(x, y) local c = { owner=id, damage=0, plot=Map.GetPlot(x, y) };
		function c:GetX() return self.plot.x; end function c:GetY() return self.plot.y; end function c:GetTeam() return Players[self.owner]:GetTeam(); end
		function c:GetDamage() return self.damage; end function c:IsProduction() return self.production ~= nil; end
		function c:GetOwner() return self.owner; end function c:GetMaxHitPoints() return 200; end function c:SetDamage(d) assert(d >= 0 and d < 200); self.damage = d; end
		function c:CanRangeStrikeAt(x, y) return not self.fired and dist(self.plot.x, self.plot.y, x, y) <= 2; end
		function c:DoTask(t, x, y) assert(t == 9 and not self.fired); self.fired = true; local u = Map.GetPlot(x, y).units[1]; assert(u:GetTeam() ~= self:GetTeam(), "city shot a friend"); u.hp = u.hp - hit(7, STATS[u.t].s, 0); if u.hp <= 0 then removeUnit(u); GameEvents.UnitKilledInCombat.Fire(self.owner, u.owner, u.t); end end
		self.city = c; self.cities = { c }; c.plot.city = c; end
	function p:AcquireCity(c, conquest) assert(conquest and c:GetTeam() ~= self:GetTeam()); MOCK.Capture(c, id); end
	function p:InitCity(x, y) self:Found(x, y); end
	function p:GetNumCities() return self.city and 1 or 0; end function p:GetCapitalCity() return self.city; end
	function p:Cities() local i = 0; return function() i = i + 1; return self.cities[i]; end; end
	return p;
end
Players, Teams = {}, {};
-- Losing your city kills all your units. Last team with cities wins.
function MOCK.Capture(c, by)
	local old = Players[c.owner]; old.city = nil; old.cities = {}; old.alive = false;
	for _, u in pairs(old.units) do for i, v in ipairs(u.plot.units) do if v == u then table.remove(u.plot.units, i); break; end end u.dead = true; end
	old.units = {}; c.owner = by; c.damage = 100; table.insert(Players[by].cities, c);
	table.insert(MOCK.logs, "MOCK: P" .. by .. " took P" .. old.id .. " on turn " .. MOCK.turn);
	local left = {}; local n = 0; for i = 0, 21 do local p = Players[i]; if p.alive and not left[p:GetTeam()] then left[p:GetTeam()] = true; n = n + 1; end end
	if n == 1 then MOCK.winner = by; MOCK.winTeam = Players[by]:GetTeam(); end
end
function MOCK.InitPlayers(count, bots) for i = 0, 21 do Players[i] = Player(i, i < count, i == 0 and not bots);
	Teams[i] = { met={}, war={}, IsHasMet=function(s,t) return s.met[t] or false; end, Meet=function(s,t) s.met[t]=true; end,
		IsAtWar=function(s,t) return s.war[t] or false; end, DeclareWar=function(s,t) s.war[t]=true; Teams[t].war[i]=true; end, SetPermanentWarPeace=function(s,t) s.locked=true; end }; end end

function MOCK.Turn()
	MOCK.turn = MOCK.turn + 1;
	for i = 0, 21 do local p = Players[i]; if p.alive then
		for _, c in ipairs(p.cities) do c.fired = false; end
		for _, u in pairs(p.units) do u.moves = u:MaxMoves(); end
		GameEvents.PlayerDoTurn.Fire(i);
		for _, u in pairs(p.units) do assert(u.moves == 0, "unit left with moves"); assert((u.xp or 0) == 0, "experience would trigger a promotion"); end
		if MOCK.meddle and MOCK.turn == 8 then for _, u in pairs(p.units) do for _, n in ipairs(CivBattleLogic.Neighbors(u.plot.x, u.plot.y)) do local t = Map.GetPlot(n.x, n.y); if t.plotType == 2 and #t.units == 0 and not t.city then place(u, t); break; end end end end
	end if MOCK.winner then return; end end
end
