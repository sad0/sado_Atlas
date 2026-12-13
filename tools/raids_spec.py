"""Hand-written facts for the raids Polestar_Codex does not have yet (Hyjal Summit, The Barrow Deeps).

Every value names its source. Anything not sourced is left None and learned in game by the addon
(ENCOUNTER_START + boss1..boss5 units: npc id, creature type, subzone).

Sources (read 2026-12-11):
  WT_HYJAL  https://www.warcrafttavern.com/forever/guides/hyjal-summit/  (wings, creature types)
  WT_BARROW https://www.warcrafttavern.com/forever/guides/barrow-deeps/  (boss list, Brooch door)
  WT_WOWHEAD Wowhead Forever, read 2026-12-11: achievement=62035 Conqueror of the Deeps (boss npc ids),
            guide/raids/barrow-deeps-overview (open five / Brooch door three), npc tooltips
            nether.wowhead.com/forever/tooltip/npc/<id> (creature type). Umbrinoth 259913: umbralmarket.com
            (a ninth fight the achievement does not count).
  MAP_REDDIT player map of The Barrow Deeps (reddit.com/r/wowforever/comments/1yh6eed/barrow_deeps_map/, stealth
            run, sent by the author 2026-12-11): Khalith + Broodweaver Arrax north (spider lair), Chillhowl centre (snow,
            lake) before the reputation door, Amethrax behind it (purple crystals), Elder Tangleclaw south-east
            (brown caves), the other four down the stairs behind the door (prison). The map names no subzone:
            the wing of each boss is deduced (wing key ending with "?"), and a wing learned in game wins.
  DBM       DBM-Raids-Vanilla/HyjalSummit/*.lua, BarrowDeeps/*.lua (encounter ids, some npc ids)
  LOG       the author's combat logs 2026-12-10 (journal/raid-hyjal.md): Bandalar 249790, Ancient of Decay 250076
  AREA      AreaGroupMember + C_Map.GetAreaInfo (journal/zone-atlas.md)
"""

# Creature type ids (CreatureType.db2): 1 Beast, 2 Dragonkin, 3 Demon, 4 Elemental, 5 Giant, 6 Undead,
# 7 Humanoid, 8 Critter, 9 Mechanical, 10 Not specified, 15 Aberration.
H, EL, UN, BE, DR, DE, GI = 7, 4, 6, 1, 2, 3, 5

RAIDS = [
    {
        "key": "hyjal-summit", "name": "Hyjal Summit", "kind": "raid", "forever": True, "size": 20,
        "map": 2981, "area": 16597,
        "wings": [
            {"key": "rootspire", "name": "The Rootspire", "area": None,
             "note": "entrance hub and final wing; no area id of its own known (zone biomes apply)"},
            {"key": "undergrove", "name": "The Undergrove", "area": 16805},
            {"key": "verdant", "name": "Verdant Labyrinth", "area": 16590},
            {"key": "peaks", "name": "Southern Peaks", "area": 16587},
        ],
        # npc ids: Wowhead tooltips nether.wowhead.com/forever/tooltip/npc/<id> (probed 2026-12-11; Sylvestris 257638 and
        # Minderel 253861 from the WCL report qckp28KxvbjN3FRr, 2026-12-12); Battalion = Vaelorian
        # (Basaltus 250080 is a Giant), Council = Elder Sendariel, Wild King = Valdrus Blackthorne.
        # (name, npc, encounter, wing, creature types, type source)
        "bosses": [
            ("Bandalar", 249790, 3337, "rootspire", [H], "WT_HYJAL"),
            ("Ancient of Decay", 250076, 3344, "verdant", [EL], "WT_HYJAL"),
            ("Time-Lost Battalion", 250081, 3339, "verdant", [H, GI], "WT_WOWHEAD"),
            ("Sylvestris Dusksong", 257638, 3340, "verdant", [H, BE], "WT_HYJAL"),
            ("Old Gloomlurker", 250070, 3338, "undergrove", [EL], "WT_HYJAL"),
            ("Gharalis the Abyssal", 250075, 3345, "undergrove", [UN], "WT_HYJAL"),
            ("Kathris the Haunted", 250077, 3346, "undergrove", [UN], "WT_HYJAL"),
            ("Anara Chillwind", 249787, None, "peaks", [H], "WT_HYJAL"),
            ("Elder Minderel", 253861, None, "peaks", [H], "WT_HYJAL"),
            ("Tracker Stillwind", 250074, 3343, "peaks", [H], "WT_HYJAL"),
            ("Council of Thorns", 250082, 3347, "rootspire", [H], "WT_HYJAL"),
            ("Nythus the Dreambound", 250078, 3348, "rootspire", [DR], "WT_HYJAL"),
            ("The Wild King", 250079, 3349, "rootspire", [H], "WT_HYJAL"),
        ],
    },
    {
        "key": "the-barrow-deeps", "name": "The Barrow Deeps", "kind": "raid", "forever": True, "size": 10,
        "map": 3052, "area": 16871,
        "wings": [
            {"key": "barrow", "name": "The Barrow Deeps", "area": 17180},
            {"key": "shimmering", "name": "Shimmering Cavern", "area": 17179},
            {"key": "prison", "name": "Vor'danar Prison", "area": 17181,
             "note": "sealed until the Brooch of the Wardens (WT_BARROW); the last bosses are inside"},
            {"key": "vault", "name": "Vault of Chains", "area": 17182},
            {"key": "blackmaw", "name": "Blackmaw Den", "area": 17183},
            {"key": "raven", "name": "Seat of the Raven", "area": 17184},
            {"key": "fungi", "name": "Fungi Forest", "area": 17185},
            {"key": "lucent", "name": "Lucent Grotto", "area": 17186},
            {"key": "silken", "name": "Silken Hollow", "area": 17187},
            {"key": "seer", "name": "Lair of the Seer", "area": 17188},
        ],
        # Types: Wowhead tooltips (WT_WOWHEAD). Wings: deduced from MAP_REDDIT ("?"); "??" = hypothesis from the boss's
        # theme, asked by the author 2026-12-12 ("en précisant qu'on n'est pas sûr") : Ravus and Darlissa -> the prison (room
        # "Prison of Desire" inside it, charm fight), Del'lynar -> the prison ("his prison", umbralmarket), Sonya "the Iron
        # Raven" -> Seat of the Raven. Umbrinoth: no clue.
        # Encounter ids 3484 Amethrax, 3486 Tangleclaw, 3489 Khalith: WCL fights (2026-12-12).
        # POSITIONS (2026-12-12): boss spots from the Warcraft Logs replay of YmvAjDJzKgBV7d4x (x,y/100 -> log posY=-x,
        # posX=y) compared with the trash of the author's Barrow logs (journal/zone-atlas.md): Tangleclaw (410,-30) by the
        # Blackmaw furbolgs, Amethrax (735,40) by the Crystal Revenants, Chillhowl (810,245) among the frost elementals,
        # Khalith (1210,295) by the Deathvenom spiders: the four "?" wings above agree. Well of Sorrow (1005,580): Fel
        # Pollutant on the spot, ghost elves (Forlorn Sentinel, Doomed Naturalist, Phantom Druid) ~100 yd, fungi ~170 yd
        # -> "barrow??" (The Barrow Deeps subzone, Haunted) is a hypothesis; Fungi Forest is the other candidate. The rest learned in game. Order: Wowhead overview, open section first, then behind the Brooch door.
        # (name, npc, encounter, wing, creature types, type source[, role])
        "bosses": [
            ("Chillhowl", 259867, 3491, "shimmering?", [BE], "WT_WOWHEAD"),
            ("Khalith the Dreadspinner", 259902, 3489, "silken?", [BE], "WT_WOWHEAD"),
            ("Amethrax", 259907, 3484, "lucent?", [GI], "WT_WOWHEAD"),
            ("Ravus and Darlissa", 259905, None, "prison??", [DE], "WT_WOWHEAD"),
            ("Elder Tangleclaw", 259904, 3486, "blackmaw?", [H], "WT_WOWHEAD"),
            ("Well of Sorrow", 259866, 3483, "barrow??", [EL], "WT_WOWHEAD"),
            ("Del'lynar Songwood", 259911, None, "prison??", [H], "WT_WOWHEAD"),
            ("Sonya Darkhallow", 259912, None, "raven??", [H], "WT_WOWHEAD"),
            ("Umbrinoth", 259913, None, None, [DE], "WT_WOWHEAD", "optional"),
        ],
    },
]

# Boss families / races, confirmed by the author 2026-12-11 22:10 (export of the boss-families page,
# https://claude.ai/artifact/JDbFGUVWxxUmj6afnmEPzz). Names that match D.FAMILY_PARENT keys are the families
# items target; the others are races with no item yet (shown on the boss sheet only). Key: boss name.
FAMILIES = {
    "Bandalar": ["Elves"],  # the author 2026-12-12: "probablement un Elfe" (humanoid druid; treants are his adds)
    "Ancient of Decay": ["Ancient (treant)", "Plants"],
    "Time-Lost Battalion": ["Elves", "Mountain Giants"],
    "Sylvestris Dusksong": ["Elves", "Winged", "Hippogryph"],
    "Old Gloomlurker": ["Aquatic"],
    "Gharalis the Abyssal": ["Aquatic"],
    "Kathris the Haunted": ["Ghost / banshee"],
    "Anara Chillwind": ["Elves"],
    "Elder Minderel": ["Elves"],
    "Tracker Stillwind": ["Elves"],
    "Council of Thorns": ["Elves"],
    "Nythus the Dreambound": ["Dragon", "Winged"],
    "The Wild King": ["Elves"],
    "Chillhowl": ["Yeti"],
    "Elder Tangleclaw": ["Furbolg"],
    "Amethrax": ["Stone giant", "Mountain Giants"],
    "Khalith the Dreadspinner": ["Spider"],
    "Ravus and Darlissa": ["Satyrs"],
    "Well of Sorrow": ["Water elemental", "Aquatic"],
    "Del'lynar Songwood": ["Elves"],
    "Sonya Darkhallow": ["Elves"],
    "Umbrinoth": ["Pit lord"],
    "Onyxia": ["Dragon", "Winged"],
}
