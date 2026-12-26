-- CivBattle: runs the match. All rules run from GameEvents; the UI only asks
-- for purchases through RequestPurchase (the one place online play must change).
include("IconSupport");
include("CivBattleConfig");
include("CivBattleLogic");
local C, L = CivBattleConfig, CivBattleLogic;

local CRYSTAL = GameInfo.Buildings["BUILDING_CIVBATTLE_CRYSTAL"].ID;
local g_expected = {};    -- [player][unitID] = position when our script finished with it
local g_ready = false;    -- true once the player has closed the loading screen
local g_idle = {};        -- ["player:unit"] = turns in a row the engine refused its move
local g_stats = { moves = 0, attacks = 0, refused = 0, interference = 0, stuck = 0, shots = 0 };
local Announce;           -- shows a line under the top bar; defined with the UI

local function Log(text) print("CIVBATTLE T" .. Game.GetGameTurn() .. " " .. text); end

local function Contenders()
	local list = {};
	for i = 0, GameDefines.MAX_MAJOR_CIVS - 1 do
		if Players[i]:IsEverAlive() then table.insert(list, Players[i]); end
	end
	return list;
end

local function LivingUnits(player)
	local list = {};
	for unit in player:Units() do
		if not unit:IsDelayedDeath() then table.insert(list, unit); end
	end
	return list;
end

local function Difficulty()
	local handicap = Players[0]:GetHandicapType();
	for _, d in ipairs(C.Difficulties) do
		if GameInfoTypes[d.Handicap] == handicap then return d; end
	end
	return C.Difficulties[2];
end

-- Which base a player owns: 1 west, 2 east, 3 north, 4 south.
local function SlotOf(player)
	local start = player:GetStartingPlot();
	for i, b in ipairs(L.Bases) do
		if start:GetX() == b.x and start:GetY() == b.y then return i; end
	end
	return 1;
end

-- The crystal is the city a player started with. A captured city is not a crystal.
local function IsCrystal(city)
	local capital = Players[city:GetOwner()]:GetCapitalCity();
	return capital ~= nil and capital:GetX() == city:GetX() and capital:GetY() == city:GetY();
end

------------------------------------------------------------------ player state
-- Kills, glory, age and the queued wave live in the player's script data, which Civ
-- stores in save games. Format: kills;glory;age;repairs;queue (item codes joined by commas).
-- Item codes: armies are 1-4, crystal items are 11-16.
local function State(player)
	local k, g, a, r, q = string.match(player:GetScriptData() or "", "^(%d+);(%d+);(%d+);(%d+);([%d,]*)$");
	local state = { kills = tonumber(k) or 0, glory = tonumber(g) or 0, age = tonumber(a) or 1, repairs = tonumber(r) or 0, queue = {} };
	for code in string.gmatch(q or "", "%d+") do table.insert(state.queue, tonumber(code)); end
	return state;
end

local function Save(player, s)
	player:SetScriptData(table.concat({ s.kills, s.glory, s.age, s.repairs, table.concat(s.queue, ",") }, ";"));
end

-- The nation's row in the config, or nil.
local function NationOf(player)
	for _, n in ipairs(C.Nations) do
		if GameInfoTypes["CIVILIZATION_" .. n.Civ] == player:GetCivilizationType() then return n; end
	end
	return nil;
end

local function Income(player)
	local nation = NationOf(player);
	local income = C.IncomePerTurn + State(player).kills * C.IncomePerKill + (nation and C.Perks[nation.Perk].Income or 0);
	if not player:IsHuman() then income = math.floor(income * Difficulty().Income / 100); end
	return income;
end

-- The four armies this player can buy. A nation's own unit replaces one of them, in every age.
local g_rosters = {};
local function Roster(player)
	local id = player:GetID();
	if g_rosters[id] == nil then
		local roster, nation = {}, NationOf(player);
		for i, army in ipairs(C.Armies) do roster[i] = army; end
		if nation and nation.Slot then
			local base, perk = C.Armies[nation.Slot], C.Perks[nation.Perk];
			local own = { Signature = true, Units = {}, Names = {}, Cost = math.floor(base.Cost * (perk.Price or 100) / 100),
				Note = perk.Note .. "[NEWLINE]Replaces " .. base.Names[1] .. ". " .. base.Note };
			for age in ipairs(C.Ages) do
				own.Units[age] = "UNIT_CIVBATTLE_" .. nation.Civ .. "_" .. age;
				own.Names[age] = nation.Names;
			end
			if GameInfoTypes[own.Units[1]] then roster[nation.Slot] = setmetatable(own, { __index = base });
			else Log("ERROR: no units for " .. nation.Civ); end
		end
		g_rosters[id] = roster;
	end
	return g_rosters[id];
end

local function Item(player, code) return code > 10 and C.Crystal[code - 10] or Roster(player)[code]; end

-- What an item costs this player right now: gold, glory. nil when it can't be bought at all.
local function Price(state, item)
	local gold, glory = item.Cost, item.Glory or 0;
	if item.Kind == "age" then
		if state.age >= #C.Ages then return nil; end
		if state.age > 1 then gold, glory = math.floor(gold * C.AgeCostFactor), math.floor(glory * C.AgeCostFactor); end
	elseif item.Kind == "repair" then
		gold, glory = gold * 2 ^ state.repairs, glory * 2 ^ state.repairs;
	end
	return gold, glory;
end

-- UNIT_INFO[unit type] = the item it was bought as, its code
local UNIT_INFO = {};
for i, a in ipairs(C.Armies) do
	for _, name in ipairs(a.Units) do UNIT_INFO[GameInfoTypes[name]] = { item = a, code = i }; end
end
for _, n in ipairs(C.Nations) do
	for age in ipairs(C.Ages) do
		local id = n.Slot and GameInfoTypes["UNIT_CIVBATTLE_" .. n.Civ .. "_" .. age];
		if id then UNIT_INFO[id] = { item = C.Armies[n.Slot], code = n.Slot, heal = C.Perks[n.Perk].Heal }; end
	end
end
for i, c in ipairs(C.Crystal) do
	if c.Unit then UNIT_INFO[GameInfoTypes[c.Unit]] = { item = c, code = 10 + i }; end
end
local function KindOf(unit)
	local info = UNIT_INFO[unit:GetUnitType()];
	return info and (info.item.Kind or "army") or nil;
end

local function CountKind(player, kind)
	local n = 0;
	for _, unit in ipairs(LivingUnits(player)) do if KindOf(unit) == kind then n = n + 1; end end
	return n;
end

local function UnitCap() return #Contenders() > 2 and C.UnitCap[4] or C.UnitCap[2]; end

-- Marching units alive plus everything waiting in the queue.
local function ArmySize(player, state)
	local n = CountKind(player, "army") + CountKind(player, "hero");
	for _, code in ipairs(state.queue) do n = n + (Item(player, code).Count or 1); end
	return n;
end

GameEvents.UnitKilledInCombat.Add(function(killerID, killedID, unitType)
	local killer, info = Players[killerID], UNIT_INFO[unitType];
	if info == nil or killerID == killedID or killerID >= GameDefines.MAX_MAJOR_CIVS then return; end
	local state = State(killer);
	state.kills = state.kills + 1;
	state.glory = state.glory + (info.item.GloryBounty or C.GloryPerKill);
	Save(killer, state);
	killer:ChangeGold(info.item.Bounty);
	if info.item.Kind == "hero" then
		Announce(killer:GetCivilizationShortDescription() .. " killed the " .. info.item.Name .. " of " .. Players[killedID]:GetCivilizationShortDescription());
	end
end);

local function EnemyCounts(player)
	local counts = {};
	for _, other in ipairs(Contenders()) do
		if other:GetTeam() ~= player:GetTeam() then
			for _, unit in ipairs(LivingUnits(other)) do
				local info = UNIT_INFO[unit:GetUnitType()];
				if info then counts[info.code] = (counts[info.code] or 0) + 1; end
			end
		end
	end
	return counts;
end

local function IsFree(x, y)
	local plot = Map.GetPlot(x, y);
	return plot ~= nil and plot:GetNumUnits() == 0 and not plot:IsCity();
end

------------------------------------------------------------------ purchases
-- Heroes and Ballistas grow with their owner's age through a promotion.
local function ApplyAge(unit, age)
	unit:SetHasPromotion(GameInfoTypes.PROMOTION_CIVBATTLE_AGE2, age == 2);
	unit:SetHasPromotion(GameInfoTypes.PROMOTION_CIVBATTLE_AGE3, age == 3);
end

local function Spawn(player, unitName, x, y)
	local unit = player:InitUnit(GameInfoTypes[unitName], x, y);
	unit:SetMoves(0);   -- armies are never steered by hand; they march next turn
	local playerID = player:GetID();
	g_expected[playerID] = g_expected[playerID] or {};
	g_expected[playerID][unit:GetID()] = L.Key(x, y);
	return unit;
end

-- Why can't this player buy this now? nil = they can.
local function Refusal(player, code)
	local item, state, city = Item(player, code), State(player), player:GetCapitalCity();
	if item == nil or city == nil then return "Not available"; end
	local gold, glory = Price(state, item);
	if gold == nil then return "You are in the last age"; end
	if item.Kind == nil or item.Kind == "hero" then
		if ArmySize(player, state) + (item.Count or 1) > UnitCap() then return "Your army is full"; end
	end
	if item.Kind == "hero" then
		if CountKind(player, "hero") > 0 then return "You already have a hero"; end
		for _, queued in ipairs(state.queue) do
			if queued > 10 then return "A hero is already in your next wave"; end
		end
	elseif item.Kind == "tower" then
		if CountKind(player, "tower") >= C.TowerLimit then return "You have " .. C.TowerLimit .. " already"; end
		if #L.TowerTiles(SlotOf(player), IsFree) == 0 then return "No room right now"; end
	elseif item.Kind == "repair" and city:GetDamage() == 0 then
		return "Your crystal is not damaged";
	end
	if player:GetGold() < gold then return "Not enough gold"; end
	if state.glory < glory then return "Not enough glory"; end
	return nil;
end

-- Buys item `code` for a player. Armies and heroes join the next wave; the rest works at once.
function Buy(playerID, code)
	local player = Players[playerID];
	if Refusal(player, code) then return false; end
	local item, state = Item(player, code), State(player);
	local gold, glory = Price(state, item);
	player:ChangeGold(-gold);
	state.glory = state.glory - glory;
	if item.Kind == nil or item.Kind == "hero" then
		table.insert(state.queue, code);
	elseif item.Kind == "tower" then
		local t = L.TowerTiles(SlotOf(player), IsFree)[1];
		ApplyAge(Spawn(player, item.Unit, t.x, t.y), state.age);
	elseif item.Kind == "repair" then
		state.repairs = state.repairs + 1;
		local city = player:GetCapitalCity();
		city:SetDamage(math.max(0, city:GetDamage() - item.Heal));
	elseif item.Kind == "age" then
		state.age = state.age + 1;
		for _, unit in ipairs(LivingUnits(player)) do
			if KindOf(unit) == "hero" or KindOf(unit) == "tower" then ApplyAge(unit, state.age); end
		end
		Announce(player:GetCivilizationShortDescription() .. " reached the " .. C.Ages[state.age]);
	end
	Save(player, state);
	Log("player " .. playerID .. " bought " .. (item.Name or item.Names[state.age]));
	return true;
end

-- Takes the last queued item of this kind back out, at full refund.
function Cancel(playerID, code)
	local player = Players[playerID];
	local state = State(player);
	for i = #state.queue, 1, -1 do
		if state.queue[i] == code then
			table.remove(state.queue, i);
			player:ChangeGold(Item(player, code).Cost);
			state.glory = state.glory + (Item(player, code).Glory or 0);
			Save(player, state);
			return true;
		end
	end
	return false;
end

-- code > 0 buys, code < 0 cancels one.
function RequestPurchase(code)
	-- Offline: act at once. Online this one number must become a network message.
	if code > 0 then Buy(Game.GetActivePlayer(), code); else Cancel(Game.GetActivePlayer(), -code); end
	RefreshPanel();
end

------------------------------------------------------------------ waves
local function TurnsToWave() return C.WaveEvery - Game.GetGameTurn() % C.WaveEvery; end   -- 1..WaveEvery
local function WaveNumber() return math.floor(Game.GetGameTurn() / C.WaveEvery) + 1; end  -- the one being prepared

local function LaunchWave(player)
	local state, city = State(player), player:GetCapitalCity();
	if city == nil or #state.queue == 0 then return; end
	-- Melee first, so they get the tiles nearest the front and shooters walk behind them.
	local units, leftover = {}, {};
	table.sort(state.queue, function(a, b)
		local order = { [4] = 1, [2] = 2, [1] = 3, [11] = 4, [12] = 4, [3] = 5, [13] = 6 };
		if order[a] ~= order[b] then return order[a] < order[b]; end
		return a < b;
	end);
	local tiles = L.SpawnTiles(city:GetX(), city:GetY(), 99, IsFree);
	table.sort(tiles, function(a, b)
		local da, db = L.HexDistance(a.x, a.y, L.CenterX, L.CenterY), L.HexDistance(b.x, b.y, L.CenterX, L.CenterY);
		if da ~= db then return da < db; end
		return L.Key(a.x, a.y) < L.Key(b.x, b.y);
	end);
	local used = 0;
	for _, code in ipairs(state.queue) do
		local item = Item(player, code);
		local count = item.Count or 1;
		if used + count <= #tiles then
			for _ = 1, count do
				used = used + 1;
				local unit = Spawn(player, item.Unit or item.Units[state.age], tiles[used].x, tiles[used].y);
				if item.Kind == "hero" then ApplyAge(unit, state.age); end
			end
			if item.Kind == "hero" then Announce(player:GetCivilizationShortDescription() .. " sends a " .. item.Name); end
		else
			table.insert(leftover, code);   -- no room: it goes with the next wave
		end
	end
	state.queue = leftover;
	Save(player, state);
	Log("player " .. player:GetID() .. " launched " .. used .. " units" .. (#leftover > 0 and (", " .. #leftover .. " groups had no room") or ""));
end

------------------------------------------------------------------ marching
-- The crystal this player's army is after: the facing base first, then the others.
local function TargetCity(player)
	for _, slot in ipairs(L.TargetOrder(SlotOf(player))) do
		for _, other in ipairs(Contenders()) do
			if other:GetTeam() ~= player:GetTeam() and other:IsAlive() and SlotOf(other) == slot and other:GetCapitalCity() then
				return other:GetCapitalCity();
			end
		end
	end
	return nil;
end

local function MakeEnemyAt(teamID)
	return function(x, y)
		local plot = Map.GetPlot(x, y);
		if plot:IsCity() then
			local city = plot:GetPlotCity();
			if city:GetTeam() ~= teamID and IsCrystal(city) then return -1; end   -- the crystal comes first
			return nil;
		end
		for i = 0, plot:GetNumUnits() - 1 do
			local unit = plot:GetUnit(i);
			if unit:GetTeam() ~= teamID and not unit:IsDelayedDeath() then
				return unit:GetCurrHitPoints();   -- finish off the weakest first
			end
		end
		return nil;
	end;
end

local function CheckInterference(playerID, units)
	local expected = g_expected[playerID];
	if expected == nil then return; end
	for _, unit in ipairs(units) do
		local was = expected[unit:GetID()];
		if was and was ~= L.Key(unit:GetX(), unit:GetY()) then
			g_stats.interference = g_stats.interference + 1;
			Log("INTERFERENCE: player " .. playerID .. " unit " .. unit:GetID() .. " was moved by something else");
		end
	end
end

local function March(player)
	local playerID = player:GetID();
	local units = LivingUnits(player);
	CheckInterference(playerID, units);
	local target = TargetCity(player);
	if target == nil then return; end

	local field = L.DistanceField(target:GetX(), target:GetY());
	local enemyAt = MakeEnemyAt(player:GetTeam());
	-- Front units first, so the ones behind have room to follow. IDs break ties
	-- so the order is the same on every machine.
	local order = {};
	for _, u in ipairs(units) do
		table.insert(order, { unit = u, id = u:GetID(), d = field[L.Key(u:GetX(), u:GetY())] or 9999 });
	end
	table.sort(order, function(a, b) if a.d ~= b.d then return a.d < b.d; end return a.id < b.id; end);

	for _, entry in ipairs(order) do
		local unit, refused = entry.unit, false;
		if not unit:IsDelayedDeath() then
			unit:SetMoves(unit:MaxMoves());
			local info = UNIT_INFO[unit:GetUnitType()];
			local range, canShoot = info and info.item.Range or 2, nil;
			if unit:IsRanged() then canShoot = function(tx, ty) return unit:CanRangeStrikeAt(tx, ty); end; end
			local steps = math.floor(unit:MaxMoves() / GameDefines.MOVE_DENOMINATOR);
			for step = 1, steps do
				-- Stepping next to an enemy uses up all moves (zone of control).
				if unit:MovesLeft() <= 0 then break; end
				local x, y = unit:GetX(), unit:GetY();
				local action, tx, ty = L.ChooseAction(x, y, field, enemyAt, IsFree, step == 1, canShoot, range);
				if action == "wait" or (action == "move" and KindOf(unit) == "tower") then break; end
				unit:PushMission(action == "shoot" and MissionTypes.MISSION_RANGE_ATTACK or MissionTypes.MISSION_MOVE_TO, tx, ty, 0, 0, 1);
				if action ~= "move" then
					g_stats.attacks = g_stats.attacks + 1;
					break;
				elseif unit:GetX() == x and unit:GetY() == y then
					g_stats.refused = g_stats.refused + 1;
					refused = true;
					Log("REFUSED: unit " .. entry.id .. " would not move " .. x .. "," .. y .. " to " .. tx .. "," .. ty .. " step=" .. step .. " moves=" .. unit:MovesLeft());
					break;
				end
				g_stats.moves = g_stats.moves + 1;
			end
			if not unit:IsDelayedDeath() then unit:SetMoves(0); end
		end
		local key = playerID .. ":" .. entry.id;
		-- Waiting behind friends is normal; being refused turn after turn is a bug.
		g_idle[key] = refused and (g_idle[key] or 0) + 1 or 0;
		if g_idle[key] == C.StuckTurns then
			g_stats.stuck = g_stats.stuck + 1;
			Log("STUCK: player " .. playerID .. " unit " .. entry.id);
		end
	end
end

-- Warlords heal friends nearby; Giant Elephants hurt every enemy they touch.
-- Some nations' own units heal themselves.
local function HeroPowers(player)
	for _, unit in ipairs(LivingUnits(player)) do
		local info = UNIT_INFO[unit:GetUnitType()];
		if info and info.heal and unit:GetDamage() > 0 then unit:SetDamage(math.max(0, unit:GetDamage() - info.heal)); end
	end
	for _, hero in ipairs(LivingUnits(player)) do
		local info = UNIT_INFO[hero:GetUnitType()];
		local heal, trample = info and info.item.Heal, info and info.item.Trample;
		if heal or trample then
			local radius = heal and 2 or 1;
			for y = hero:GetY() - radius, hero:GetY() + radius do
				for x = hero:GetX() - radius, hero:GetX() + radius do
					local d = L.HexDistance(hero:GetX(), hero:GetY(), x, y);
					local plot = d >= 1 and d <= radius and L.IsLane(x, y) and Map.GetPlot(x, y) or nil;
					for i = 0, (plot and plot:GetNumUnits() or 0) - 1 do
						local unit = plot:GetUnit(i);
						local friend = unit:GetTeam() == player:GetTeam();
						if heal and friend and unit:GetDamage() > 0 then
							unit:SetDamage(math.max(0, unit:GetDamage() - heal));
						elseif trample and not friend then
							-- Never the killing blow: a scripted death would pay no bounty.
							unit:SetDamage(math.max(unit:GetDamage(), math.min(99, unit:GetDamage() + trample)));
						end
					end
				end
			end
		end
	end
end

local function RememberPositions(player)
	local expected = {};
	for _, unit in ipairs(LivingUnits(player)) do
		unit:SetExperience(0);   -- a pending promotion would block the human's End Turn button
		expected[unit:GetID()] = L.Key(unit:GetX(), unit:GetY());
	end
	g_expected[player:GetID()] = expected;
end

-- Every city shoots the weakest enemy in range by itself. Without this, Civ blocks
-- the human's End Turn whenever their city has a target.
local function CityFire(player)
	local enemyAt = MakeEnemyAt(player:GetTeam());
	for city in player:Cities() do
		local cx, cy, best, bx, by = city:GetX(), city:GetY(), nil, nil, nil;
		for y = cy - 2, cy + 2 do
			for x = cx - 2, cx + 2 do
				if L.IsLane(x, y) and not Map.GetPlot(x, y):IsCity() then
					local score = enemyAt(x, y);
					if score and (best == nil or score < best) and city:CanRangeStrikeAt(x, y) then
						best, bx, by = score, x, y;
					end
				end
			end
		end
		if best then
			city:DoTask(TaskTypes.TASK_RANGED_ATTACK, bx, by);
			g_stats.shots = g_stats.shots + 1;
		end
	end
end

-- Units of `player` that are past the center on the way to `city`.
local function UnitsPast(player, city)
	local n = 0;
	for _, unit in ipairs(LivingUnits(player)) do
		if L.HexDistance(unit:GetX(), unit:GetY(), city:GetX(), city:GetY()) < L.ArmLength then n = n + 1; end
	end
	return n;
end

local function IsFreeForAll()
	local teams, n = {}, 0;
	for _, p in ipairs(Contenders()) do
		if p:IsAlive() and not teams[p:GetTeam()] then teams[p:GetTeam()] = true; n = n + 1; end
	end
	return n > 2;
end

-- Free for all: the player with strictly the most units around the center holds the middle.
local function HoldsMiddle(player)
	local mine, best = 0, 0;
	for _, p in ipairs(Contenders()) do
		local n = 0;
		for _, unit in ipairs(LivingUnits(p)) do
			if L.HexDistance(unit:GetX(), unit:GetY(), L.CenterX, L.CenterY) <= C.HoldRadius then n = n + 1; end
		end
		if p:GetID() == player:GetID() then mine = n; elseif n > best then best = n; end
	end
	return mine > best;
end

local function IsPushing(player, city)
	if IsFreeForAll() then return HoldsMiddle(player); end
	local home, owner = player:GetCapitalCity(), Players[city:GetOwner()];
	return home ~= nil and UnitsPast(player, city) > UnitsPast(owner, home);
end

-- Winning the middle wears the enemy crystal down. Without this, even matches never end.
local function HurtCrystal(player, city, amount)
	local damage = city:GetDamage() + amount;
	if damage < city:GetMaxHitPoints() then
		city:SetDamage(damage);
	else
		Log("player " .. player:GetID() .. " destroyed the crystal of player " .. city:GetOwner());
		Announce("The crystal of " .. Players[city:GetOwner()]:GetCivilizationShortDescription() .. " is destroyed");
		player:AcquireCity(city, true, false);
	end
end

local function PushDamage(player)
	local target = TargetCity(player);
	if target == nil or not IsPushing(player, target) then return; end
	if not IsFreeForAll() then HurtCrystal(player, target, C.PushDamage); return; end
	for _, other in ipairs(Contenders()) do
		if other:GetTeam() ~= player:GetTeam() and other:IsAlive() and other:GetCapitalCity() then
			HurtCrystal(player, other:GetCapitalCity(), C.HoldDamage);
		end
	end
end

-- Health every crystal loses per turn at this point of the match.
local function CrumbleDamage()
	local late = Game.GetGameTurn() - C.CrumbleTurn;
	return late < 0 and 0 or 1 + math.floor(late / C.CrumbleGrowth);
end

-- Runs once per turn, for all crystals together, so nobody loses for being first in turn order.
-- The weakest go first; a crystal that crumbles away goes to the healthiest enemy.
local function Crumble()
	local amount = CrumbleDamage();
	if amount == 0 then return; end
	if Game.GetGameTurn() == C.CrumbleTurn then Announce("All crystals have started to crumble"); end
	local order = {};
	for _, p in ipairs(Contenders()) do
		if p:IsAlive() and p:GetCapitalCity() then
			table.insert(order, { player = p, id = p:GetID(), damage = p:GetCapitalCity():GetDamage(), tie = Game.Rand(1000, "CivBattle crumble") });
		end
	end
	table.sort(order, function(a, b)
		if a.damage ~= b.damage then return a.damage > b.damage; end
		if a.tie ~= b.tie then return a.tie < b.tie; end
		return a.id < b.id;
	end);
	for i, entry in ipairs(order) do
		for j = #order, i + 1, -1 do   -- healthiest enemy still standing
			local heir = order[j].player;
			if heir:GetTeam() ~= entry.player:GetTeam() then
				HurtCrystal(heir, entry.player:GetCapitalCity(), amount);
				entry.hurt = true;
				break;
			end
		end
		-- Nobody healthier to give it to: it still loses health, but the last crystal never dies.
		local city = entry.player:GetCapitalCity();
		if not entry.hurt and city then city:SetDamage(math.min(city:GetMaxHitPoints() - 1, city:GetDamage() + amount)); end
	end
end

local function IsLastInTurn(player)
	local last = nil;
	for _, p in ipairs(Contenders()) do if p:IsAlive() then last = p; end end
	return last ~= nil and last:GetID() == player:GetID();
end

------------------------------------------------------------------ bots
local function Rand(n) return Game.Rand(n, "CivBattle bot"); end

local function RunBot(player)
	if TurnsToWave() ~= 1 then return; end   -- shop once per wave, just before it leaves
	local id, d, city = player:GetID(), Difficulty(), player:GetCapitalCity();
	if city == nil then return; end
	if Rand(100) < d.Smart then
		local target = TargetCity(player);
		local pressed = target ~= nil and IsPushing(Players[target:GetOwner()], city);
		if city:GetDamage() >= 100 then Buy(id, 15); end
		Buy(id, 16);
		if pressed then Buy(id, 14); end
		Buy(id, 11 + Rand(3));
		-- With a decent army out, save for the next age instead of overbuying.
		local state = State(player);
		local gold, glory = Price(state, Item(player, 16));
		if gold and not pressed and state.glory >= glory and ArmySize(player, state) >= UnitCap() * 0.6 then return; end
	end
	local enemy = EnemyCounts(player);
	while true do
		local choice = L.BotChoice(Roster(player), player:GetGold(), UnitCap() - ArmySize(player, State(player)), Rand, d.Counter, enemy);
		if choice == nil or not Buy(id, choice) then return; end
	end
end

------------------------------------------------------------------ turn loop
local function Summary()
	local parts = {};
	for _, p in ipairs(Contenders()) do
		local city, s = p:GetCapitalCity(), State(p);
		table.insert(parts, "P" .. p:GetID() .. " gold=" .. p:GetGold() .. " income=" .. Income(p) .. " glory=" .. s.glory .. " age=" .. s.age .. " kills=" .. s.kills
			.. " units=" .. #LivingUnits(p) .. " cityDamage=" .. (city and city:GetDamage() or "LOST"));
	end
	Log("SUMMARY " .. table.concat(parts, " | ") .. " | moves=" .. g_stats.moves .. " attacks=" .. g_stats.attacks
		.. " shots=" .. g_stats.shots .. " refused=" .. g_stats.refused .. " interference=" .. g_stats.interference .. " stuck=" .. g_stats.stuck);
end

local function OnPlayerDoTurn(playerID)
	local player = Players[playerID];
	if playerID >= GameDefines.MAX_MAJOR_CIVS or not player:IsAlive() then return; end
	-- Combat experience would spawn Great Generals, who block End Turn until given orders.
	for _, p in ipairs(Contenders()) do p:SetCombatExperience(0); end
	for _, unit in ipairs(LivingUnits(player)) do
		if not unit:IsCombatUnit() then unit:Kill(true, -1); end
	end
	player:ChangeGold(Income(player));
	March(player);
	HeroPowers(player);
	CityFire(player);
	PushDamage(player);
	if not player:IsHuman() then RunBot(player); end
	if TurnsToWave() == 1 then LaunchWave(player); end
	RememberPositions(player);
	if IsLastInTurn(player) then Crumble(); end
	if playerID == 0 and Game.GetGameTurn() % C.SummaryEvery == 0 then Summary(); end
	if playerID == Game.GetActivePlayer() then RefreshPanel(); end
end
GameEvents.PlayerDoTurn.Add(OnPlayerDoTurn);

-- Cities only ever tend the crystal: no normal production, and no tile buying.
GameEvents.CityCanTrain.Add(function() return false; end);
GameEvents.CityCanConstruct.Add(function(playerID, cityID, buildingID) return buildingID == CRYSTAL; end);
GameEvents.CityCanCreate.Add(function() return false; end);
GameEvents.CityCanBuyAnyPlot.Add(function() return false; end);

------------------------------------------------------------------ setup
local function SetupMatch()
	for _, name in ipairs({ "NO_SCIENCE", "NO_POLICIES", "NO_RELIGION", "NO_ESPIONAGE", "NO_LEAGUES", "NO_HAPPINESS",
		"NO_BARBARIANS", "NO_GOODY_HUTS", "NO_CITY_RAZING", "NO_TUTORIAL" }) do
		Game.SetOption(GameOptionTypes["GAMEOPTION_" .. name], true);
	end
	-- Quick combat settles each fight at once, so several units can hit one target in a turn.
	Game.SetOption(GameOptionTypes.GAMEOPTION_QUICK_COMBAT, true);

	local players = Contenders();
	local bonus = C.FirstMoverGold[IsFreeForAll() and "FreeForAll" or #players > 2 and "Teams" or "Duel"];
	for _, player in ipairs(players) do
		local start = player:GetStartingPlot();
		player:Found(start:GetX(), start:GetY());
		if player:GetNumCities() == 0 then player:InitCity(start:GetX(), start:GetY()); end
		for _, unit in ipairs(LivingUnits(player)) do unit:Kill(true, -1); end
		player:SetGold(C.StartGold + (player:GetID() == 0 and bonus or 0));
		Save(player, { kills = 0, glory = 0, age = 1, repairs = 0, queue = {} });
		local p_nation = NationOf(player) and NationOf(player).Civ or "none";
		Log("player " .. player:GetID() .. " ready, team=" .. player:GetTeam() .. " nation=" .. p_nation .. " human=" .. tostring(player:IsHuman()) .. " cities=" .. player:GetNumCities());
	end
	local teams, seen = {}, {};
	for _, p in ipairs(players) do
		if not seen[p:GetTeam()] then seen[p:GetTeam()] = true; table.insert(teams, p:GetTeam()); end
	end
	for _, ta in ipairs(teams) do
		for _, tb in ipairs(teams) do
			if ta < tb then
				if not Teams[ta]:IsHasMet(tb) then Teams[ta]:Meet(tb); end
				if not Teams[ta]:IsAtWar(tb) then Teams[ta]:DeclareWar(tb); end
				Teams[ta]:SetPermanentWarPeace(tb, true);
				Teams[tb]:SetPermanentWarPeace(ta, true);
			end
		end
	end
	-- Everyone sees the whole map, without fog.
	for y = 0, L.Height - 1 do
		for x = 0, L.Width - 1 do
			local plot = Map.GetPlot(x, y);
			for _, team in ipairs(teams) do
				plot:SetRevealed(team, true);
				plot:ChangeVisibilityCount(team, 1, -1, true, true);
			end
		end
	end
	-- Our neighbor table must agree with the engine's, or pathing is nonsense.
	for _, y in ipairs({ 14, 15 }) do
		for _, n in ipairs(L.Neighbors(15, y)) do
			if Map.PlotDistance(15, y, n.x, n.y) ~= 1 then Log("ERROR: hex neighbor mismatch at row " .. y); end
		end
	end
	Log("match ready, difficulty " .. Difficulty().Name);
end

------------------------------------------------------------------ stock interface
-- Civ's own panels that make no sense here. The alert stack is the "Your Archer (30 damage)..." spam.
local HIDE = { "/InGame/AlertStack", "/InGame/PopupTextContainer", "/InGame/TopPanel", "/InGame/WorldView/NewTurn",
	"/InGame/WorldView/InfoCorner", "/InGame/WorldView/DiploCorner", "/InGame/WorldView/ActionInfoPanel/NotificationPanel" };
local g_missing = {};

local function HideStockUI()
	if not g_ready then return; end   -- while loading, these panels are not attached yet and cannot be found
	for _, path in ipairs(HIDE) do
		local control = ContextPtr:LookUpControl(path);
		if control then control:SetHide(true);
		elseif not g_missing[path] then
			g_missing[path] = true;
			Log("UI MISSING: " .. path);
		end
	end
end

local function IsOpen(path)
	local control = ContextPtr:LookUpControl(path);
	return control ~= nil and not control:IsHidden();
end

-- Sound effects: Civ has no switch for just the turn and "unit killed" sounds, so we turn the
-- effects volume down for the match. The player's own setting is put back in the Esc menu and on exit.
local g_mute, g_savedVolume = C.MuteEffects, nil;
local function SetMuted(muted)
	if GetVolumeKnobIDFromName == nil then return; end
	local knob = GetVolumeKnobIDFromName("USER_VOLUME_SFX");
	if muted and g_savedVolume == nil then
		g_savedVolume = GetVolumeKnobValue(knob);
		SetVolumeKnobValue(knob, 0);
	elseif not muted and g_savedVolume ~= nil then
		SetVolumeKnobValue(knob, g_savedVolume);
		g_savedVolume = nil;
	end
end
ContextPtr:SetShutdown(function() SetMuted(false); end);

------------------------------------------------------------------ panel
local ROWS = 6;
-- Crystal bars use the color of the nation's unit flags, or its icon color when that is too dark to see.
local function BarColor(player)
	local icon, flag = player:GetPlayerColors();
	local c = flag.x + flag.y + flag.z > 0.9 and flag or icon;
	return { x = c.x, y = c.y, z = c.z, w = 1 };
end
local BAR_WIDTH = 150;
local g_page = "armies";
local g_messages, g_messageTime = {}, 0;

Announce = function(text)
	Log("NEWS: " .. text);
	table.insert(g_messages, text);
	if #g_messages > 3 then table.remove(g_messages, 1); end
	g_messageTime = 6;
	Controls.NewsLabel:SetText(table.concat(g_messages, "[NEWLINE]"));
end

-- For looks only: if a control does not support this, log it once and carry on.
local g_unsupported = {};
local function Decorate(id, method, value)
	local ok, problem = pcall(function() Controls[id][method](Controls[id], value); end);
	if not ok and not g_unsupported[id .. method] then
		g_unsupported[id .. method] = true;
		Log("UI ERROR: " .. id .. " " .. method .. ": " .. tostring(problem));
	end
end

local function CodeOfRow(row) return g_page == "armies" and row or 10 + row; end

local function RefreshRow(player, state, row)
	local code = CodeOfRow(row);
	local item, button = Item(player, code), Controls["Row" .. row];
	button:SetHide(item == nil);
	if item == nil then return; end

	local name, icon, atlas = item.Name, item.Icon, "BW_ATLAS_1";
	local unitName = item.Unit or (item.Units and item.Units[state.age]);
	if item.Names then name = item.Count .. " " .. item.Names[state.age]; end
	if item.Signature then name = "[COLOR_YELLOW]" .. name .. "[ENDCOLOR]"; end
	if item.Kind == "age" then name = state.age < #C.Ages and C.Ages[state.age + 1] or C.Ages[state.age]; end
	if unitName then icon, atlas = GameInfo.Units[unitName].PortraitIndex, GameInfo.Units[unitName].IconAtlas; end
	IconHookup(icon, 45, atlas, Controls["RowIcon" .. row]);

	local queued = 0;
	for _, c in ipairs(state.queue) do if c == code then queued = queued + 1; end end
	local gold, glory = Price(state, item);
	local cost = "MAX";
	if gold then
		cost = (player:GetGold() < gold and "[COLOR_NEGATIVE_TEXT]" .. gold .. "[ENDCOLOR]" or gold) .. " [ICON_GOLD]";
		if glory > 0 then
			cost = cost .. " " .. (state.glory < glory and "[COLOR_NEGATIVE_TEXT]" .. glory .. "[ENDCOLOR]" or glory) .. " [ICON_GOLDEN_AGE]";
		end
	end
	local refusal = Refusal(player, code);
	Controls["RowName" .. row]:SetText(row .. ".  " .. name);
	Controls["RowCost" .. row]:SetText(cost);
	Controls["RowQueue" .. row]:SetText(queued > 0 and "[COLOR_POSITIVE_TEXT]x" .. queued .. "[ENDCOLOR]" or "");
	button:SetToolTipString(item.Note .. (queued > 0 and "[NEWLINE]Right-click to take one back." or "")
		.. (refusal and "[NEWLINE][COLOR_NEGATIVE_TEXT]" .. refusal .. "[ENDCOLOR]" or ""));
	Decorate("RowIcon" .. row, "SetAlpha", refusal and 0.4 or 1);
end

-- Top bar: my team on the left, enemies on the right.
local function RefreshBars(me)
	local left, right = { me }, {};
	for _, p in ipairs(Contenders()) do
		if p:GetID() ~= me:GetID() then table.insert(p:GetTeam() == me:GetTeam() and left or right, p); end
	end
	local cells = { left[2], left[1], right[1], right[2] };
	if #right == 3 then cells = { right[3], left[1], right[1], right[2] }; end   -- free for all
	for i = 1, 4 do
		local p = cells[i];
		Controls["Cell" .. i]:SetHide(p == nil);
		if p then
			local city, max = p:GetCapitalCity(), 200;
			if city then max = city:GetMaxHitPoints(); end
			local health = city and p:IsAlive() and max - city:GetDamage() or 0;
			local name = p:GetCivilizationShortDescription();
			if p:GetID() == me:GetID() then name = "You (" .. name .. ")"; end
			Controls["CellName" .. i]:SetText(name);
			Controls["CellHealth" .. i]:SetText(health > 0 and (health .. " / " .. max .. "   " .. C.Ages[State(p).age]) or "Destroyed");
			Decorate("CellFill" .. i, "SetSizeX", math.max(1, math.floor(BAR_WIDTH * health / max)));
			Decorate("CellFill" .. i, "SetColor", BarColor(p));
		end
	end
	Controls.WaveLabel:SetText("Wave " .. WaveNumber() .. " in " .. TurnsToWave());
	local free = IsFreeForAll();
	local state, target, home = "The center is contested", TargetCity(me), me:GetCapitalCity();
	if target and IsPushing(me, target) then state = "[COLOR_POSITIVE_TEXT]" .. (free and "You hold the middle" or "You are pushing") .. "[ENDCOLOR]"; end
	if home then
		for _, p in ipairs(Contenders()) do
			local theirs = p:GetTeam() ~= me:GetTeam() and p:IsAlive() and TargetCity(p) or nil;
			if theirs and (free or theirs:GetOwner() == me:GetID()) and IsPushing(p, home) then state = "[COLOR_NEGATIVE_TEXT]" .. (free and p:GetCivilizationShortDescription() .. " holds the middle" or "You are being pushed") .. "[ENDCOLOR]"; end
		end
	end
	if CrumbleDamage() > 0 then state = state .. "[NEWLINE]Crystals crumble: -" .. CrumbleDamage(); end
	Controls.PushLabel:SetText(state);
end

local function DrawPanel()
	local player = Players[Game.GetActivePlayer()];
	local state = State(player);
	Controls.GoldLabel:SetText("[ICON_GOLD] " .. player:GetGold() .. "  (+" .. (Income(player) + player:CalculateGoldRate()) .. ")");
	Controls.GloryLabel:SetText("[ICON_GOLDEN_AGE] " .. state.glory);
	Controls.ArmyLabel:SetText("[ICON_STRENGTH] " .. ArmySize(player, state) .. "/" .. UnitCap());
	Controls.ArmiesTab:SetText(g_page == "armies" and "[COLOR_POSITIVE_TEXT]Armies[ENDCOLOR]" or "Armies");
	Controls.CrystalTab:SetText(g_page == "crystal" and "[COLOR_POSITIVE_TEXT]Crystal (W)[ENDCOLOR]" or "Crystal (W)");
	for row = 1, ROWS do RefreshRow(player, state, row); end
	RefreshBars(player);
	HideStockUI();
end

-- A drawing problem must never stop the match itself.
local g_drawProblem = nil;
function RefreshPanel()
	local ok, problem = pcall(DrawPanel);
	if not ok and problem ~= g_drawProblem then
		g_drawProblem = problem;
		Log("UI ERROR: " .. tostring(problem));
	end
end

local function ShowPage(page) g_page = page; RefreshPanel(); end

for row = 1, ROWS do
	Controls["Row" .. row]:RegisterCallback(Mouse.eLClick, function() RequestPurchase(CodeOfRow(row)); end);
	Controls["Row" .. row]:RegisterCallback(Mouse.eRClick, function() RequestPurchase(-CodeOfRow(row)); end);
end
Controls.ArmiesTab:RegisterCallback(Mouse.eLClick, function() ShowPage("armies"); end);
Controls.CrystalTab:RegisterCallback(Mouse.eLClick, function() ShowPage("crystal"); end);
Controls.MenuButton:RegisterCallback(Mouse.eLClick, function()
	UIManager:QueuePopup(ContextPtr:LookUpControl("/InGame/GameMenu"), PopupPriority.InGameMenu);
end);

ContextPtr:SetInputHandler(function(uiMsg, wParam)
	if uiMsg == KeyEvents.KeyDown then
		if wParam == Keys.W then ShowPage(g_page == "armies" and "crystal" or "armies"); return true; end
		local row = wParam - 48;   -- key codes 49.. are the digits 1..
		if row >= 1 and row <= ROWS and Item(Players[Game.GetActivePlayer()], CodeOfRow(row)) then RequestPurchase(CodeOfRow(row)); return true; end
	end
	return false;
end);
Events.SerialEventEnterCityScreen.Add(function() ContextPtr:SetHide(true); end);
Events.SerialEventExitCityScreen.Add(function() ContextPtr:SetHide(false); HideStockUI(); end);

------------------------------------------------------------------ auto turn
local g_speed, g_waited, g_lastBlock = 1, 0, nil;

-- Civ waits for every walking animation before the next player may act. Quick movement skips them.
local function ApplySpeed()
	Game.SetOption("GAMEOPTION_QUICK_MOVEMENT", C.AutoTurn[g_speed].Instant == true);
end

local function RefreshButtons()
	Controls.AutoButton:SetText("Turn: " .. C.AutoTurn[g_speed].Name);
	Controls.SoundButton:SetText(g_mute and "Effects: off" or "Effects: on");
end

Controls.AutoButton:RegisterCallback(Mouse.eLClick, function()
	g_speed = g_speed % #C.AutoTurn + 1;
	g_waited = 0;
	ApplySpeed();
	RefreshButtons();
end);
Controls.SoundButton:RegisterCallback(Mouse.eLClick, function()
	g_mute = not g_mute;
	SetMuted(g_mute);
	RefreshButtons();
end);

ContextPtr:SetUpdate(function(dTime)
	if not g_ready then return; end
	local menu = IsOpen("/InGame/GameMenu") or IsOpen("/InGame/EndGameMenu");
	SetMuted(g_mute and not menu);
	if menu then return; end
	if g_messageTime > 0 then
		g_messageTime = g_messageTime - dTime;
		if g_messageTime <= 0 then g_messages = {}; Controls.NewsLabel:SetText(""); end
	end
	local seconds = C.AutoTurn[g_speed].Seconds;
	if seconds == 0 then return; end
	local player = Players[Game.GetActivePlayer()];
	if not player:IsAlive() or not player:IsTurnActive() or Game.IsProcessingMessages() then return; end
	g_waited = g_waited + dTime;
	if g_waited < seconds then return; end
	g_waited = 0;   -- also spaces out retries if something blocks us
	local block = player:GetEndTurnBlockingType();
	if block == EndTurnBlockingTypes.NO_ENDTURN_BLOCKING_TYPE then
		Game.DoControl(GameInfoTypes.CONTROL_ENDTURN);
	elseif block ~= g_lastBlock then
		Log("BLOCKED: auto turn is waiting, blocking type " .. tostring(block));
	end
	g_lastBlock = block;
end);

Events.ActivePlayerTurnStart.Add(function() g_waited = 0; RefreshPanel(); end);

Events.LoadScreenClose.Add(function()
	-- Give the human's city its only job, or the game nags for production every turn.
	local city = Players[Game.GetActivePlayer()]:GetCapitalCity();
	if city and not city:IsProduction() then
		Game.CityPushOrder(city, OrderTypes.ORDER_CONSTRUCT, CRYSTAL, false, true, true);
	end
	g_ready = true;
	ApplySpeed();
	if Game.GetGameTurn() == Game.GetStartTurn() then
		for _, p in ipairs(Contenders()) do
			local nation = NationOf(p);
			if nation and p:GetID() ~= Game.GetActivePlayer() then
				Announce(p:GetCivilizationShortDescription() .. ": " .. nation.Names .. ". " .. C.Perks[nation.Perk].Note);
			end
		end
		g_messageTime = 12;
	end
	RefreshPanel();
end);

if Game.GetGameTurn() == Game.GetStartTurn() and Players[Game.GetActivePlayer()]:GetNumCities() == 0 then
	SetupMatch();
end
RefreshPanel();
RefreshButtons();
Log("loaded");
