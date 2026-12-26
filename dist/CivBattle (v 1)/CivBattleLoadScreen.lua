-- Match setup, following Firaxis' "Wonders of the Ancient World" scenario.
include("IconSupport");
include("CivBattleConfig");
local C = CivBattleConfig;
local MOD_ID = "c1b4771e-5c2d-4e0a-9f63-7a1d0be5c001";
-- Slots: 0 west (you), 1 east, 2 north, 3 south. 0-1 and 2-3 face each other.
local MODES = {
	{ Name = "1 vs 1",       Teams = { [0] = 0, 1 },       Note = "You against one bot." },
	{ Name = "2 vs 2",       Teams = { [0] = 0, 1, 0, 1 }, Note = "You and a bot against two bots. All four lanes meet in the middle." },
	{ Name = "Free for all", Teams = { [0] = 0, 1, 2, 3 }, Note = "You against three bots, who also fight each other." },
};
local g_mode, g_difficulty = 1, 2;
local g_nation = 0;            -- index in C.Nations; 0 = random
local NATIONS_PER_ROW = 11;
local g_nationButtons = {};    -- [index in C.Nations] = its controls

local function CivOf(n) return GameInfo.Civilizations["CIVILIZATION_" .. n.Civ]; end
local function CivName(n) return Locale.ConvertTextKey(CivOf(n).ShortDescription); end
local function Describe(n)
	local perk = C.Perks[n.Perk].Note;
	if n.Slot == nil then return "The four standard armies. " .. perk; end
	return n.Names .. " replace " .. C.Armies[n.Slot].Names[1] .. ". " .. perk;
end

local function Refresh()
	for i, m in ipairs(MODES) do
		Controls["Mode" .. i]:SetText(i == g_mode and "[COLOR_POSITIVE_TEXT]" .. m.Name .. "[ENDCOLOR]" or m.Name);
	end
	for i, d in ipairs(C.Difficulties) do
		Controls["Difficulty" .. i]:SetText(i == g_difficulty and "[COLOR_POSITIVE_TEXT]" .. d.Name .. "[ENDCOLOR]" or d.Name);
	end
	Controls.ModeNote:SetText(MODES[g_mode].Note);
	for i, button in pairs(g_nationButtons) do button.Mark:SetHide(i ~= g_nation); end
	local n = C.Nations[g_nation];
	Controls.NationName:SetText(n and CivName(n) or "Random nation");
	Controls.NationNote:SetText(n and Describe(n) or "You find out when the match starts.");
	Controls.NationUnit:SetHide(n == nil or n.Slot == nil);
	if n and n.Slot then
		local unit = GameInfo.Units["UNIT_CIVBATTLE_" .. n.Civ .. "_1"];
		IconHookup(unit.PortraitIndex, 64, unit.IconAtlas, Controls.NationUnit);
	end
end
for i in ipairs(MODES) do
	Controls["Mode" .. i]:RegisterCallback(Mouse.eLClick, function() g_mode = i; Refresh(); end);
end
for i in ipairs(C.Difficulties) do
	Controls["Difficulty" .. i]:RegisterCallback(Mouse.eLClick, function() g_difficulty = i; Refresh(); end);
end

-- One icon per nation, in rows; the last cell is Random.
for i = 1, #C.Nations + 1 do
	local n, index, button = C.Nations[i], C.Nations[i] and i or 0, {};
	ContextPtr:BuildInstanceForControl("NationInstance", button, Controls["NationRow" .. math.ceil(i / NATIONS_PER_ROW)]);
	button.Icon:SetHide(n == nil);
	button.Question:SetHide(n ~= nil);
	if n then
		IconHookup(CivOf(n).PortraitIndex, 45, CivOf(n).IconAtlas, button.Icon);
		if n.Civ == "ROME" then g_nation = i; end
	end
	button.Button:SetToolTipString(n and CivName(n) .. "[NEWLINE]" .. Describe(n) or "Random nation");
	button.Button:RegisterCallback(Mouse.eLClick, function() g_nation = index; Refresh(); end);
	g_nationButtons[index] = button;
end
for row = 1, math.ceil((#C.Nations + 1) / NATIONS_PER_ROW) do
	Controls["NationRow" .. row]:CalculateSize();
	Controls["NationRow" .. row]:ReprocessAnchoring();
end

local function OnBack() UIManager:DequeuePopup(ContextPtr); end
Controls.BackButton:RegisterCallback(Mouse.eLClick, OnBack);
ContextPtr:SetInputHandler(function(uiMsg, wParam)
	if uiMsg == KeyEvents.KeyDown and wParam == Keys.VK_ESCAPE then OnBack(); end
	return true;
end);

Controls.StartButton:RegisterCallback(Mouse.eLClick, function()
	local teams = MODES[g_mode].Teams;
	PreGame.Reset();
	PreGame.SetLoadWBScenario(false);
	PreGame.SetNumMinorCivs(0);
	PreGame.SetWorldSize(GameInfo.Worlds[teams[2] and "WORLDSIZE_TINY" or "WORLDSIZE_DUEL"].ID);
	PreGame.ResetSlots();
	for i = 0, GameDefines.MAX_MAJOR_CIVS - 1 do
		if teams[i] then
			-- -1 = Civ picks at random. Bots always get a random nation.
			local n = i == 0 and C.Nations[g_nation];
			PreGame.SetCivilization(i, n and CivOf(n).ID or -1);
			PreGame.SetTeam(i, teams[i]);
			if i > 0 then
				PreGame.SetSlotStatus(i, SlotStatus.SS_COMPUTER);
				PreGame.SetSlotClaim(i, SlotClaim.SLOTCLAIM_ASSIGNED);
			end
		else
			PreGame.SetSlotStatus(i, SlotStatus.SS_CLOSED);
		end
	end
	PreGame.SetHandicap(0, GameInfo.HandicapInfos[C.Difficulties[g_difficulty].Handicap].ID);
	for row in GameInfo.Victories() do PreGame.SetVictory(row.ID, row.Type == "VICTORY_DOMINATION"); end
	for _, name in ipairs({ "NO_TUTORIAL", "NO_BARBARIANS", "NO_GOODY_HUTS", "NO_CITY_RAZING", "QUICK_COMBAT" }) do
		PreGame.SetGameOption("GAMEOPTION_" .. name, true);
	end
	PreGame.RandomizeMapSeed();
	local version = Modding.GetActivatedModVersion(MOD_ID);
	PreGame.SetMapScript(Modding.GetEvaluatedFilePath(MOD_ID, version, "CivBattle_Cross.lua").EvaluatedPath);
	Events.SerialEventStartGame();
	UIManager:SetUICursor(1);
end);
Refresh();
