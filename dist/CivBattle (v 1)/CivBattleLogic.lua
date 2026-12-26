-- CivBattleLogic: map shape, pathing and decisions. No Civ 5 API calls in this
-- file, so tests/run_tests.py can run it outside the game.
-- Hex grid is Civ 5's: odd rows are shifted half a tile to the right.
CivBattleLogic = {};
local L = CivBattleLogic;

L.Width, L.Height = 40, 36;
L.CenterX, L.CenterY = 19, 17;
L.ArmLength = 10;      -- center to base
L.ArmHalfWidth = 3;    -- lanes are 7 tiles wide
L.PadRadius = 3;       -- open ground around each base

-- Player slot order. Slots 1-2 and 3-4 face each other; in 2v2 the teams are 1+3 against 2+4.
L.Bases = {
	{ x = L.CenterX - L.ArmLength, y = L.CenterY },  -- west
	{ x = L.CenterX + L.ArmLength, y = L.CenterY },  -- east
	{ x = L.CenterX, y = L.CenterY + L.ArmLength },  -- north
	{ x = L.CenterX, y = L.CenterY - L.ArmLength },  -- south
};

function L.Key(x, y) return y * L.Width + x; end

local EVEN = { {1,0}, {-1,0}, {0,1}, {-1,1}, {0,-1}, {-1,-1} };
local ODD  = { {1,0}, {-1,0}, {1,1}, {0,1}, {1,-1}, {0,-1} };

function L.Neighbors(x, y)
	local result = {};
	for _, d in ipairs((y % 2 == 0) and EVEN or ODD) do
		local nx, ny = x + d[1], y + d[2];
		if nx >= 0 and nx < L.Width and ny >= 0 and ny < L.Height then
			table.insert(result, { x = nx, y = ny });
		end
	end
	return result;
end

function L.HexDistance(x1, y1, x2, y2)
	local q1, q2 = x1 - math.floor(y1 / 2), x2 - math.floor(y2 / 2);
	local dq, dr = q1 - q2, y1 - y2;
	return math.max(math.abs(dq), math.abs(dr), math.abs(dq + dr));
end

function L.IsLane(x, y)
	if x < 0 or y < 0 or x >= L.Width or y >= L.Height then return false; end
	local dx, dy = math.abs(x - L.CenterX), math.abs(y - L.CenterY);
	if dy <= L.ArmHalfWidth and dx <= L.ArmLength then return true; end
	if dx <= L.ArmHalfWidth and dy <= L.ArmLength then return true; end
	for _, b in ipairs(L.Bases) do
		if L.HexDistance(x, y, b.x, b.y) <= L.PadRadius then return true; end
	end
	return false;
end

-- Which base should the army from base `slot` attack? The one it faces, then the others.
function L.TargetOrder(slot)
	local facing = ({ 2, 1, 4, 3 })[slot];
	local order = { facing };
	for i = 1, #L.Bases do
		if i ~= slot and i ~= facing then table.insert(order, i); end
	end
	return order;
end

------------------------------------------------------------------ scenery
-- Each arm has its own ground; the middle is plains. All flat, so it is only looks.
function L.LaneTerrain(x, y)
	local dx, dy = x - L.CenterX, y - L.CenterY;
	if math.abs(dx) <= L.ArmHalfWidth and math.abs(dy) <= L.ArmHalfWidth then return "PLAINS"; end
	if math.abs(dx) > math.abs(dy) then return dx < 0 and "GRASS" or "DESERT"; end
	if dy < 0 then return "PLAINS"; end
	return dy > 7 and "SNOW" or "TUNDRA";
end

-- Islands in the four corners of the sea. Decoration only: nothing can reach them.
-- Listed as x, y, radius, style.
local ISLANDS = {
	{ 5, 29, 2, "north" }, { 11, 26, 1, "north" }, { 9, 32, 1, "north" }, { 2, 24, 0, "north" },
	{ 34, 29, 2, "desert" }, { 28, 26, 1, "north" }, { 29, 32, 1, "desert" }, { 37, 24, 0, "desert" },
	{ 5, 6, 2, "jungle" }, { 11, 9, 1, "forest" }, { 9, 2, 1, "jungle" }, { 2, 11, 0, "jungle" },
	{ 34, 6, 2, "forest" }, { 28, 9, 1, "desert" }, { 30, 2, 1, "forest" }, { 37, 11, 0, "forest" },
};
local STYLES = {
	north  = { terrain = "TUNDRA", feature = "FOREST" },
	desert = { terrain = "DESERT", feature = "OASIS" },
	jungle = { terrain = "GRASS",  feature = "JUNGLE" },
	forest = { terrain = "GRASS",  feature = "FOREST" },
};
local function Scatter(x, y) return (x * 7919 + y * 104729 + x * y * 31) % 100; end   -- fixed "random" number per tile

local function IslandAt(x, y)
	for _, i in ipairs(ISLANDS) do
		local d = L.HexDistance(x, y, i[1], i[2]);
		-- The outer ring is patchy, so islands are not perfect hexagons.
		if d < i[3] or d == 0 or (d == i[3] and Scatter(x, y) < 65) then return i, d; end
	end
	return nil;
end

-- What is on this tile? plot = LAND, HILLS, MOUNTAIN or OCEAN.
function L.Scenery(x, y)
	if L.IsLane(x, y) then return { plot = "LAND", terrain = L.LaneTerrain(x, y) }; end
	local island, d = IslandAt(x, y);
	if island then
		local style, roll = STYLES[island[4]], Scatter(y, x);
		if d == 0 and island[3] == 2 then return { plot = "MOUNTAIN", terrain = style.terrain }; end
		local feature = style.feature;
		if feature == "OASIS" and roll >= 20 then feature = nil; end
		if roll >= 75 then feature = nil; end
		local hills = roll >= 60 and feature ~= "OASIS";
		return { plot = hills and "HILLS" or "LAND", terrain = style.terrain, feature = feature };
	end
	local nearLand = false;
	for _, n in ipairs(L.Neighbors(x, y)) do
		if L.IsLane(n.x, n.y) or IslandAt(n.x, n.y) then nearLand = true; end
	end
	local feature = nil;
	if y >= L.Height - 2 and Scatter(x, y) < 70 then feature = "ICE";
	elseif not nearLand and y > 2 and Scatter(x, y) < 3 then return { plot = "OCEAN", terrain = "COAST", feature = "ATOLL" }; end
	return { plot = "OCEAN", terrain = nearLand and "COAST" or "OCEAN", feature = feature };
end

------------------------------------------------------------------ marching
-- Walking distance from every lane tile to (tx, ty). The map never changes, so cache it.
local g_fields = {};
function L.DistanceField(tx, ty)
	if g_fields[L.Key(tx, ty)] then return g_fields[L.Key(tx, ty)]; end
	local field = { [L.Key(tx, ty)] = 0 };
	local queue, head = { { x = tx, y = ty } }, 1;
	while queue[head] do
		local c = queue[head]; head = head + 1;
		local d = field[L.Key(c.x, c.y)];
		for _, n in ipairs(L.Neighbors(c.x, c.y)) do
			local k = L.Key(n.x, n.y);
			if field[k] == nil and L.IsLane(n.x, n.y) then
				field[k] = d + 1;
				table.insert(queue, n);
			end
		end
	end
	g_fields[L.Key(tx, ty)] = field;
	return field;
end

-- What should a unit at (x, y) do next?
--   enemyAt(x, y) -> nil, or a number where lower = better target
--   isFree(x, y)  -> true if a unit may stop there
--   canShoot(x, y) -> only for ranged units: true if it can hit that tile, up to `range` tiles away
-- Returns "attack", x, y  /  "shoot", x, y  /  "move", x, y  /  "wait".
function L.ChooseAction(x, y, field, enemyAt, isFree, maySidestep, canShoot, range)
	local neighbors = L.Neighbors(x, y);
	local best, bestScore;
	if canShoot then   -- ranged units shoot anything in reach and never charge
		for ty = y - range, y + range do
			for tx = x - range, x + range do
				local score = L.IsLane(tx, ty) and L.HexDistance(x, y, tx, ty) <= range and enemyAt(tx, ty) or nil;
				if score and (bestScore == nil or score < bestScore) and canShoot(tx, ty) then
					best, bestScore = { x = tx, y = ty }, score;
				end
			end
		end
		if best then return "shoot", best.x, best.y; end
	end
	for _, n in ipairs(neighbors) do
		local score = not canShoot and L.IsLane(n.x, n.y) and enemyAt(n.x, n.y) or nil;
		if score and (bestScore == nil or score < bestScore) then best, bestScore = n, score; end
	end
	if best then return "attack", best.x, best.y; end

	local here = field[L.Key(x, y)];
	if here == nil then return "wait"; end
	local mine = L.CenterOffset({ x = x, y = y });
	local forward, forwardDrift, side;
	for _, n in ipairs(neighbors) do
		local d = field[L.Key(n.x, n.y)];
		if d and isFree(n.x, n.y) then
			if d < here then
				-- Keep to our own file, so armies advance as a wide front, not a queue.
				local drift = math.abs(L.CenterOffset(n) - mine);
				if forward == nil or drift < forwardDrift then forward, forwardDrift = n, drift; end
			elseif d == here and side == nil then
				side = n;
			end
		end
	end
	if forward then return "move", forward.x, forward.y; end
	if side and maySidestep then return "move", side.x, side.y; end
	return "wait";
end

function L.CenterOffset(p)
	return math.min(math.abs(p.x - L.CenterX), math.abs(p.y - L.CenterY));
end

-- Free tiles near a base, nearest first, skipping the city tile itself.
function L.SpawnTiles(bx, by, count, isFree)
	local tiles = {};
	for r = 1, L.PadRadius do
		-- Column by column, so units in one purchase start on different rows.
		for x = bx - r, bx + r do
			for y = by - r, by + r do
				if #tiles < count and L.HexDistance(x, y, bx, by) == r and L.IsLane(x, y) and isFree(x, y) then
					table.insert(tiles, { x = x, y = y });
				end
			end
		end
	end
	return tiles;
end

-- Ballistas stand beside the road, on the center side of the base, so they do not block their own army.
function L.TowerTiles(slot, isFree)
	local b, best = L.Bases[slot], {};
	for y = b.y - L.PadRadius, b.y + L.PadRadius do
		for x = b.x - L.PadRadius, b.x + L.PadRadius do
			if L.HexDistance(x, y, b.x, b.y) == 2 and L.IsLane(x, y) and isFree(x, y) then
				table.insert(best, { x = x, y = y, d = L.HexDistance(x, y, L.CenterX, L.CenterY), off = L.CenterOffset({ x = x, y = y }) });
			end
		end
	end
	table.sort(best, function(p, q)
		if p.off ~= q.off then return p.off > q.off; end
		if p.d ~= q.d then return p.d < q.d; end
		return L.Key(p.x, p.y) < L.Key(q.x, q.y);
	end);
	return best;
end

------------------------------------------------------------------ bots
-- The army that best counters what the enemy has. enemyCounts[army number] = units alive.
function L.CounterChoice(armies, enemyCounts)
	local best, bestScore = nil, 0;
	for i, a in ipairs(armies) do
		local score = 0;
		for _, other in ipairs(a.Beats or {}) do score = score + (enemyCounts[other] or 0); end
		if score > bestScore then best, bestScore = i, score; end
	end
	return best;
end

-- counter% of the time answer the enemy army, otherwise pick a random affordable one.
-- rand(n) returns 0..n-1.
function L.BotChoice(armies, gold, room, rand, counter, enemyCounts)
	if rand(100) < counter then
		local i = L.CounterChoice(armies, enemyCounts);
		if i then
			if armies[i].Cost <= gold and armies[i].Count <= room then return i; end
			return nil;   -- save up for it
		end
	end
	local options = {};
	for i, a in ipairs(armies) do
		if a.Cost <= gold and a.Count <= room then table.insert(options, i); end
	end
	if #options == 0 then return nil; end
	return options[rand(#options) + 1];
end
