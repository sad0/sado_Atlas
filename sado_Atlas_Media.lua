-- sado_Atlas_Media.lua -- pictures of the instances and the raids open on WoW Forever now.
-- Pictures: the game's own Encounter Journal buttons (Interface\EncounterJournal\UI-EJ-DUNGEONBUTTON-<name>,
-- 174x96 in a 256x128 texture; Onyxia checked in game by the author 2026-12-11, the others are in the same folder of the
-- wowdev listfile), the LFG background of "Hyjal Past" for Hyjal Summit, and for The Barrow Deeps a screenshot
-- by the author (media\barrow-deeps.tga, 512x256). Instances without a picture get the generic one.
-- WoW Forever's own instances (and Hyjal, Barrow): their loading screen, by FileDataID (2026-12-11). Proof: the
-- client's Map.db2 LoadingScreenID -> LoadingScreens.db2 MainImageFileDataID (690..696, 647, 650, 691, 693), names
-- in the wowdev community listfile; Hyjal 7963778 and Barrow 7963774 by listfile name only (their Map rows are
-- encrypted in the copy). By id because new files may have no name in the client. The generic EJ picture
-- ("Default") is Grim Batol's, so it is no longer used for them (the author saw it on every new card).
local _, NS = ...
local D = NS.Data

local EJ = "Interface\\EncounterJournal\\UI-EJ-DUNGEONBUTTON-"
local EJ_COORD = { 0, 0.68359375, 0, 0.7421875 }
-- Loading screens: the art fills rows 0.108..0.848 of the texture (measured on the author's screenshot of 1.2.1, the rest is
-- transparent); the same share of the width is kept so the picture is not stretched (hypothesis: no stretch in 1.2.1).
local LOAD = { 0.13, 0.87, 0.108, 0.848 }

D.MEDIA = {
    ["onyxias-lair"] = { EJ .. "Onyxia" },
    ["molten-core"] = { EJ .. "MoltenCore" },
    ["blackwing-lair"] = { EJ .. "BlackwingLair" },
    ["naxxramas"] = { EJ .. "Naxxramas" },
    ["ruins-of-ahnqiraj"] = { EJ .. "RuinsofAhnQiraj" },
    ["ahnqiraj-temple"] = { EJ .. "TempleofAhnQiraj" },
    ["zulgurub"] = { EJ .. "ZulGurub" },
    ["hyjal-summit"] = { 7963778, LOAD },
    ["the-barrow-deeps"] = { 7963774, LOAD },
    ["alcaz-prison"] = { 7963734, LOAD },
    ["blackmaw-hold"] = { 7963784, LOAD },
    ["city-of-dalaran"] = { 7963775, LOAD },
    ["excavation-site-wetlands"] = { 7963777, LOAD },
    ["kroldok-stronghold"] = { 7963780, LOAD },
    ["ruins-of-lordaeron"] = { 7963782, LOAD },
    ["the-drowned-city"] = { 7963741, LOAD },
    ["the-hall-of-thanes"] = { 7963781, LOAD },
    ["the-shapers-terrace"] = { 7963783, LOAD },
    ["deadmines"] = { EJ .. "Deadmines" },
    ["shadowfang-keep"] = { EJ .. "ShadowfangKeep" },
    ["blackfathom-deeps"] = { EJ .. "BlackfathomDeeps" },
    ["blackrock-depths"] = { EJ .. "BlackrockDepths" },
    ["blackrock-spire"] = { EJ .. "BlackrockSpire" },
    ["dire-maul"] = { EJ .. "DireMaul" },
    ["gnomeregan"] = { EJ .. "Gnomeregan" },
    ["maraudon"] = { EJ .. "Maraudon" },
    ["ragefire-chasm"] = { EJ .. "RagefireChasm" },
    ["razorfen-downs"] = { EJ .. "RazorfenDowns" },
    ["razorfen-kraul"] = { EJ .. "RazorfenKraul" },
    ["scarlet-monastery"] = { EJ .. "ScarletMonastery" },
    ["scholomance"] = { EJ .. "Scholomance" },
    ["stratholme"] = { EJ .. "Stratholme" },
    ["sunken-temple"] = { EJ .. "SunkenTemple" },
    ["stormwind-stockade"] = { EJ .. "TheStockade" },
    ["uldaman"] = { EJ .. "Uldaman" },
    ["wailing-caverns"] = { EJ .. "WailingCaverns" },
    ["zulfarrak"] = { EJ .. "ZulFarrak" },
}
D.MEDIA_DEFAULT = { EJ .. "Default" }

-- Raids open on WoW Forever (the author, 2026-12-11). Update when Blizzard opens another one.
D.AVAILABLE_RAIDS = { ["the-barrow-deeps"] = true, ["hyjal-summit"] = true, ["onyxias-lair"] = true }

function NS.InstanceImage(key)
    local m = D.MEDIA[key] or D.MEDIA_DEFAULT
    return m[1], m[2] or EJ_COORD
end
