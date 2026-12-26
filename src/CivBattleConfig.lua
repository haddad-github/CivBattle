-- CivBattleConfig: every balance number lives here.
CivBattleConfig = {
	StartGold      = 160,
	-- Extra start gold for player 0, whose wave always arrives first and takes the first hits. Measured with tests/balance.py.
	FirstMoverGold = { Duel = 30, Teams = 0, FreeForAll = 80 },
	IncomePerTurn  = 20,
	IncomePerKill  = 1,    -- each kill raises your income for the rest of the match
	GloryPerKill   = 1,    -- glory is BattleCraft's gas: it only comes from kills
	WaveEvery      = 5,    -- turns between waves; everything you queued marches out together
	UnitCap        = { [2] = 20, [4] = 14 },  -- max army per player (alive + queued), by number of players
	PushDamage     = 3,    -- crystal damage per turn while you have more units past the center than they do
	HoldDamage     = 3,    -- free for all: damage per turn to every enemy crystal while you have the most units in the middle
	HoldRadius     = 4,    -- how far from the center counts as the middle
	CrumbleTurn    = 100,  -- from this turn all crystals lose health every turn, so no match lasts forever
	CrumbleGrowth  = 20,   -- 1 a turn at first, 1 more after each this many turns
	TowerLimit     = 3,
	StuckTurns     = 4,    -- log a unit as stuck after this many refused moves in a row
	SummaryEvery   = 10,   -- turns between summary lines in Lua.log
	-- Speeds the Turn button cycles through; first = default, 0 seconds = off, Instant = no walking animations.
	AutoTurn = {
		{ Name = "2s", Seconds = 2 }, { Name = "fast", Seconds = 1, Instant = true },
		{ Name = "4s", Seconds = 4 }, { Name = "8s", Seconds = 8 }, { Name = "manual", Seconds = 0 },
	},
	MuteEffects    = true, -- start with sound effects off (music stays); the panel has a button
	-- Bot difficulty, chosen on the setup screen. Handicap is only how the choice is carried into the game.
	-- Counter = % of purchases that answer the enemy army. Income = % of normal income. Smart = % chance to use crystal items.
	Difficulties = {
		{ Name = "Easy",   Handicap = "HANDICAP_CHIEFTAIN", Counter = 0,   Income = 75,  Smart = 25 },
		{ Name = "Normal", Handicap = "HANDICAP_PRINCE",    Counter = 30,  Income = 100, Smart = 60 },
		{ Name = "Hard",   Handicap = "HANDICAP_IMMORTAL",  Counter = 90,  Income = 100, Smart = 100 },
	},
	Ages = { "Bronze Age", "Iron Age", "Steel Age" },
	-- Order = hotkey. Units = one per age. Beats = which armies (by number) the bot buys it against.
	Armies = {
		{ Units = { "UNIT_WARRIOR", "UNIT_SWORDSMAN", "UNIT_LONGSWORDSMAN" }, Names = { "Warriors", "Swordsmen", "Longswordsmen" },
			Cost = 40, Count = 2, Bounty = 5, Note = "Cheap. Good for filling out a wave." },
		{ Units = { "UNIT_SPEARMAN", "UNIT_PIKEMAN", "UNIT_GERMAN_LANDSKNECHT" }, Names = { "Spearmen", "Pikemen", "Landsknechts" },
			Cost = 60, Count = 2, Bounty = 8, Note = "Strong against cavalry. Weak against archers.", Beats = { 4, 1 } },
		{ Units = { "UNIT_ARCHER", "UNIT_COMPOSITE_BOWMAN", "UNIT_CROSSBOWMAN" }, Names = { "Archers", "Composite Bowmen", "Crossbowmen" },
			Cost = 60, Count = 2, Bounty = 8, Note = "Shoot 2 tiles. Strong against spears. Weak against cavalry.", Beats = { 2 } },
		{ Units = { "UNIT_HORSEMAN", "UNIT_KNIGHT", "UNIT_LANCER" }, Names = { "Horsemen", "Knights", "Lancers" },
			Cost = 80, Count = 2, Bounty = 11, Note = "Fast. Strong against archers. Weak against spears.", Beats = { 3 } },
	},
	-- The Crystal page. Kind decides what CivBattle.lua does with it.
	Crystal = {
		{ Kind = "hero", Name = "Warlord", Unit = "UNIT_JAPANESE_SAMURAI", Cost = 150, Glory = 15, Bounty = 40, GloryBounty = 5, Heal = 8,
			Note = "Hero. Heals friends within 2 tiles by 8 every turn." },
		{ Kind = "hero", Name = "Giant Elephant", Unit = "UNIT_CARTHAGINIAN_FOREST_ELEPHANT", Cost = 170, Glory = 20, Bounty = 40, GloryBounty = 5, Trample = 8,
			Note = "Hero. Every enemy next to it loses 8 health every turn." },
		{ Kind = "hero", Name = "Sharpshooter", Unit = "UNIT_ARABIAN_CAMELARCHER", Cost = 160, Glory = 18, Bounty = 40, GloryBounty = 5, Range = 3,
			Note = "Hero. Shoots 3 tiles, over your front line." },
		{ Kind = "tower", Name = "Ballista", Unit = "UNIT_ROMAN_BALLISTA", Cost = 120, Glory = 8, Bounty = 20, GloryBounty = 0,
			Note = "Stands guard by your crystal and shoots 2 tiles. Never marches. Up to 3." },
		{ Kind = "repair", Name = "Repair crystal", Cost = 100, Glory = 12, Heal = 30, Icon = 33,
			Note = "Restores 30 crystal health. Costs twice as much each time." },
		{ Kind = "age", Name = "Next age", Cost = 300, Glory = 15, Icon = 19,
			Note = "Upgrades every unit you send from now on, plus your heroes and Ballistas. Costs more the second time." },
	},
	-- What makes a nation's own army special. All are meant to be worth about the same; check with tests/balance_nations.py.
	Perks = {
		strong = { Note = "10% stronger." },
		cheap  = { Price = 80, Note = "Costs 20% less." },       -- % of the normal price
		fast   = { Price = 85, Note = "Moves 1 tile further each turn and costs 15% less." },
		heal   = { Heal = 10, Note = "Heals 10 health every turn." },
		gold   = { Income = 2, Note = "No army of its own, but 2 extra gold every turn." },
	},
	-- Slot = the army that the nation's own unit replaces, in every age. After changing this table run tools/nations.py.
	Nations = {
		{ Civ = "AMERICA", Unit = "UNIT_AMERICAN_MINUTEMAN", Slot = 1, Perk = "fast", Names = "Minutemen" },
		{ Civ = "ARABIA", Unit = "UNIT_ARABIAN_CAMELARCHER", Slot = 3, Perk = "fast", Names = "Camel Archers" },
		{ Civ = "ASSYRIA", Unit = "UNIT_ASSYRIAN_SIEGE_TOWER", Slot = 1, Perk = "strong", Names = "Siege Towers" },
		{ Civ = "AUSTRIA", Unit = "UNIT_AUSTRIAN_HUSSAR", Slot = 4, Perk = "fast", Names = "Hussars" },
		{ Civ = "AZTEC", Unit = "UNIT_AZTEC_JAGUAR", Slot = 1, Perk = "heal", Names = "Jaguars" },
		{ Civ = "BABYLON", Unit = "UNIT_BABYLONIAN_BOWMAN", Slot = 3, Perk = "heal", Names = "Bowmen" },
		{ Civ = "BRAZIL", Unit = "UNIT_BRAZILIAN_PRACINHA", Slot = 1, Perk = "strong", Names = "Pracinhas" },
		{ Civ = "BYZANTIUM", Unit = "UNIT_BYZANTINE_CATAPHRACT", Slot = 4, Perk = "heal", Names = "Cataphracts" },
		{ Civ = "CARTHAGE", Unit = "UNIT_CARTHAGINIAN_FOREST_ELEPHANT", Slot = 4, Perk = "strong", Names = "Forest Elephants" },
		{ Civ = "CELTS", Unit = "UNIT_CELT_PICTISH_WARRIOR", Slot = 2, Perk = "cheap", Names = "Pictish Warriors" },
		{ Civ = "CHINA", Unit = "UNIT_CHINESE_CHUKONU", Slot = 3, Perk = "strong", Names = "Chu-Ko-Nus" },
		{ Civ = "DENMARK", Unit = "UNIT_DANISH_BERSERKER", Slot = 1, Perk = "fast", Names = "Berserkers" },
		{ Civ = "EGYPT", Unit = "UNIT_EGYPTIAN_WARCHARIOT", Slot = 3, Perk = "fast", Names = "War Chariots" },
		{ Civ = "ENGLAND", Unit = "UNIT_ENGLISH_LONGBOWMAN", Slot = 3, Perk = "strong", Names = "Longbowmen" },
		{ Civ = "ETHIOPIA", Unit = "UNIT_ETHIOPIAN_MEHAL_SEFARI", Slot = 1, Perk = "heal", Names = "Mehal Sefari" },
		{ Civ = "FRANCE", Unit = "UNIT_FRENCH_MUSKETEER", Slot = 1, Perk = "cheap", Names = "Musketeers" },
		{ Civ = "GERMANY", Unit = "UNIT_GERMAN_LANDSKNECHT", Slot = 2, Perk = "cheap", Names = "Landsknechts" },
		{ Civ = "GREECE", Unit = "UNIT_GREEK_HOPLITE", Slot = 2, Perk = "strong", Names = "Hoplites" },
		{ Civ = "HUNS", Unit = "UNIT_HUN_HORSE_ARCHER", Slot = 3, Perk = "fast", Names = "Horse Archers" },
		{ Civ = "INCA", Unit = "UNIT_INCAN_SLINGER", Slot = 3, Perk = "cheap", Names = "Slingers" },
		{ Civ = "INDIA", Unit = "UNIT_INDIAN_WARELEPHANT", Slot = 3, Perk = "heal", Names = "War Elephants" },
		{ Civ = "INDONESIA", Unit = "UNIT_KRIS_SWORDSMAN", Slot = 1, Perk = "heal", Names = "Kris Swordsmen" },
		{ Civ = "IROQUOIS", Unit = "UNIT_IROQUOIAN_MOHAWKWARRIOR", Slot = 1, Perk = "fast", Names = "Mohawk Warriors" },
		{ Civ = "JAPAN", Unit = "UNIT_JAPANESE_SAMURAI", Slot = 1, Perk = "strong", Names = "Samurai" },
		{ Civ = "KOREA", Unit = "UNIT_KOREAN_HWACHA", Slot = 3, Perk = "strong", Names = "Hwachas" },
		{ Civ = "MAYA", Unit = "UNIT_MAYAN_ATLATLIST", Slot = 3, Perk = "cheap", Names = "Atlatlists" },
		{ Civ = "MONGOL", Unit = "UNIT_MONGOLIAN_KESHIK", Slot = 3, Perk = "fast", Names = "Keshiks" },
		{ Civ = "MOROCCO", Unit = "UNIT_BERBER_CAVALRY", Slot = 4, Perk = "fast", Names = "Berber Cavalry" },
		{ Civ = "NETHERLANDS", Perk = "gold", Names = "Traders" },
		{ Civ = "OTTOMAN", Unit = "UNIT_OTTOMAN_JANISSARY", Slot = 1, Perk = "heal", Names = "Janissaries" },
		{ Civ = "PERSIA", Unit = "UNIT_PERSIAN_IMMORTAL", Slot = 2, Perk = "heal", Names = "Immortals" },
		{ Civ = "POLAND", Unit = "UNIT_POLISH_WINGED_HUSSAR", Slot = 4, Perk = "strong", Names = "Winged Hussars" },
		{ Civ = "POLYNESIA", Unit = "UNIT_POLYNESIAN_MAORI_WARRIOR", Slot = 1, Perk = "cheap", Names = "Maori Warriors" },
		{ Civ = "PORTUGAL", Perk = "gold", Names = "Traders" },
		{ Civ = "ROME", Unit = "UNIT_ROMAN_LEGION", Slot = 1, Perk = "strong", Names = "Legions" },
		{ Civ = "RUSSIA", Unit = "UNIT_RUSSIAN_COSSACK", Slot = 4, Perk = "cheap", Names = "Cossacks" },
		{ Civ = "SHOSHONE", Unit = "UNIT_SHOSHONE_COMANCHE_RIDERS", Slot = 4, Perk = "cheap", Names = "Comanche Riders" },
		{ Civ = "SIAM", Unit = "UNIT_SIAMESE_WARELEPHANT", Slot = 4, Perk = "strong", Names = "Royal Elephants" },
		{ Civ = "SONGHAI", Unit = "UNIT_SONGHAI_MUSLIMCAVALRY", Slot = 4, Perk = "cheap", Names = "Mandekalu Cavalry" },
		{ Civ = "SPAIN", Unit = "UNIT_SPANISH_TERCIO", Slot = 2, Perk = "strong", Names = "Tercios" },
		{ Civ = "SWEDEN", Unit = "UNIT_SWEDISH_HAKKAPELIITTA", Slot = 4, Perk = "heal", Names = "Hakkapeliitta" },
		{ Civ = "VENICE", Perk = "gold", Names = "Traders" },
		{ Civ = "ZULU", Unit = "UNIT_ZULU_IMPI", Slot = 2, Perk = "fast", Names = "Impi" },
	},
	AgeCostFactor = 2.5,   -- third age costs this many times the second
};
