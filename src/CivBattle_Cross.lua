-- CivBattle_Cross: the cross-shaped map. What goes where is decided in CivBattleLogic.
include("MapGenerator");
include("CivBattleLogic");
local L = CivBattleLogic;

function GetMapScriptInfo()
	return {
		Name = "CivBattle Cross",
		Description = "Four lanes meeting in the middle. Made for the CivBattle mod.",
		IconIndex = 0,
		IconAtlas = "WORLDTYPE_ATLAS",
		SupportsSinglePlayer = true,
		SupportsMultiplayer = true,
		DefaultCityStates = 0,
	};
end

function GetMapInitData(worldSize)
	return { Width = L.Width, Height = L.Height, WrapX = false };
end

local function EachPlot(apply)
	for _, plot in Plots() do apply(plot, L.Scenery(plot:GetX(), plot:GetY())); end
end

function GeneratePlotTypes()
	EachPlot(function(plot, s) plot:SetPlotType(PlotTypes["PLOT_" .. s.plot], false, false); end);
end

function GenerateTerrain()
	EachPlot(function(plot, s) plot:SetTerrainType(TerrainTypes["TERRAIN_" .. s.terrain], false, false); end);
end

function AddRivers() end
function AddLakes() end
function AddFeatures()
	EachPlot(function(plot, s)
		if s.feature then plot:SetFeatureType(GameInfo.Features["FEATURE_" .. s.feature].ID, -1); end
	end);
end
function AddGoodies() end

function StartPlotSystem()
	local slot = 0;
	for i = 0, GameDefines.MAX_MAJOR_CIVS - 1 do
		local player = Players[i];
		if player:IsEverAlive() then
			slot = slot + 1;
			local base = L.Bases[slot];
			if base then
				player:SetStartingPlot(Map.GetPlot(base.x, base.y));
				print("CIVBATTLE map: player " .. i .. " starts at " .. base.x .. "," .. base.y);
			else
				print("CIVBATTLE ERROR: no base for player " .. i);
			end
		end
	end
end
