"""Boss abilities and extra units (adds, other bosses of a council) for the open Forever raids.

Asked by the author 2026-12-12: show the models of adds / other bosses, and the boss abilities when the mouse is
over the model. Summaries are our own short English text (the game is in English), written from the sources
below; spell IDs come from the author's combat logs or from the guides' Wowhead links. None means no ID found.

Sources (read 2026-12-12, details in journal/zone-atlas.md):
  WCL   forever.warcraftlogs.com/reports/qckp28KxvbjN3FRr (another guild, Hyjal 2026-12-10; casts per source read
        with Claude in Chrome on 2026-12-12; kill fights 2,17,27,33,41,47,58,66,78,89, Council wipes 93-97)
  WCLB  forever.warcraftlogs.com/reports/YmvAjDJzKgBV7d4x (Barrow, 5 kills; enemies checked in Qpa93Tyh7mR6H4YP and
        BDfPJ8VTKxQLhrMv), read 2026-12-12
  LOG   the author's combat logs (Logs/WoWCombatLog-*.txt, ENCOUNTER_START..END, creature casts / summons)
  TF    talentsforever.com/raids/<raid>/<boss> (spell IDs from Wowhead links; Barrow late bosses = game files)
  MG    method.gg/wow-forever/raids/<raid>/<boss> (spell IDs)
  UM    umbralmarket.com/forever/guides/barrow-deeps/umbrinoth (game files, build 1.60.1.71346)
  CC    conquestcapped.com/guides/wow-forever/<boss>/ (no IDs)
  MOB   mobalytics.gg/wow-forever/raids/time-lost-battalion-boss-guide (commanders)
  WH    nether.wowhead.com/forever/tooltip/npc/<id> (npc name, type)
  TLDR  discord/hyjal/NN-*.md (our own TL;DRs from guides, 2026-12-10)

Fields: ABILITIES[boss] = list of (name, spell id or None, caster or None (= the boss), summary).
UNITS[boss] = list of (name, npc id or None, role[, creature type ids]) with role "boss" (other boss of the
encounter) or "add". Types: WH tooltip of the npc (1 Beast, 2 Dragonkin, 3 Demon, 4 Elemental, 5 Giant, 7 Humanoid),
read 2026-12-12; Astraea (no npc) = Dragonkin from MOB "the Faerie Dragon" (faerie dragons are Dragonkin).
DATAMINED = bosses no guild had killed when the sources were read: abilities from the game files only.
"""

ABILITIES = {
    # ---------------- Hyjal Summit ----------------
    "Bandalar": [  # LOG (IDs) + TF
        ("Wild Slash", 1250494, None, "15 yd frontal cone: face him away from the raid."),
        ("Heaven's Wrath", 1250387, None, "Marks 3 players who explode on everyone within 10 yd after ~5 s."),
        ("Entangling Roots", 1250381, None, "Roots players for 9 s. Magic: dispel."),
        ("Force of Nature", 1250316, None, "Summons 7 Treants (~20 s in, then every minute). Off-tank picks them up."),
        ("Thorns Aura", 1330887, None, "Melee attackers take Nature damage on each swing."),
    ],
    "Ancient of Decay": [  # LOG + MG
        ("Putrid Strike", 1258277, None, "Instant slam on the tank."),
        ("Rotting Breath", 1258572, None, "Frontal cone: -25% healing taken for 30 s, stacks."),
        ("Mycosis", 1258747, None, "Nature damage on 2 players until dispelled, then a mushroom patch."),
        ("Spore-Scarred", 1258753, None, "From mushroom patches: +20% Nature damage taken per stack, can't be removed."),
        ("Putrefaction", 1258974, None, "7 s channel: exploding mushrooms (Fungus) spawn under players."),
        ("Spore Explosion", 1315458, "Fungus", "The mushroom explodes on nearby players: step away."),
    ],
    "Time-Lost Battalion": [  # WCL (casts per source, fight 33) + MG + TF + MOB + TLDR
        ("Chaotic Attack", 1294592, "Vaelorian", "Chaos missiles on random players, 10 yd splash: stay 10 yd apart."),
        ("Chaos Brand", 1290793, "Vaelorian", "Fire on the tank for 8 s, leaves Fel Fire on the ground."),
        ("Fel Fire", 1313148, "Vaelorian", "Burning ground from Chaos Brand: move out."),
        ("Fel Kindling", 1290729, "Vaelorian", "Fire DoT on 4 players that burns those nearby. Magic: dispel."),
        ("Metamorphosis", 1291019, "Vaelorian", "Demon form for 20 s, casting Chaotic Attack: tank cooldown."),
        ("Boulder Toss", 1291084, "Basaltus", "Boulder thrown where he faces, can one-shot: nobody in front."),
        ("Avalanche Wave", 1291107, "Basaltus", "4 s stomp: Physical damage to all and knock-up."),
        ("Curse of the Mountain", 1313152, "Basaltus", "Roots a player with Shadow ticks. Curse: decurse."),
        ("Phasic Rend", 1291146, "Astraea", "Stacking Arcane DoT on the tank; hits the raid when it falls off."),
        ("Prismatic Aegis", 1291148, "Astraea", "Absorb shield; Arcane damage to the raid while it holds: break it fast."),
        ("Arcane Bloom", 1313321, "Astraea", "Heavy Arcane on a player until dispelled; explodes and launches on dispel."),
        ("Arcane Bloom", 1291145, "Arcane Bloom Stalker", "The bloom launched after a dispel: step away from it."),
        ("Glaive", 1289449, "Huntress", "Glaive thrown at a player."),
        ("Time-Lost Arrow", 1294122, "Archer", "Arrow shot at a player."),
        ("Poison Spear", 1294189, "Dryad", "Poison with a slow. Poison: cure."),
        ("Bear Form", 1294092, "Druid of the Claw", "Turns into a bear."),
    ],
    "Sylvestris Dusksong": [  # WCL (fight 66) + TF + TLDR
        ("Shoot", 1272941, None, "Her normal shot on her target."),
        ("Charged Shot", 1272771, None, "4 s cast, big Physical hit on her target: shield or cooldown."),
        ("Ricochet", 1272758, None, "Arrow bouncing between players, up to 20: spread."),
        ("Rain of Arrows", 1272606, None, "Damage every second in an area: walk out."),
        ("Elune's Grace", 1272794, None, "Shields Sylvestris or Stormwraith: hit the other one."),
        ("Elune's Grace", 1272804, "Stormwraith", "Shields Sylvestris or Stormwraith: hit the other one."),
        ("Storm Leap", 1272962, "Stormwraith", "Leaps on a player, Nature damage and slow within 10 yd."),
        ("Lightning Aura", 1307007, "Stormwraith", "Lightning strikes around him: ranged stay away."),
        ("Rupture", 1272982, "Stormwraith", "Bleed on players within 10 yd, mostly tanks and melee."),
        ("Ruination", 1272973, "Stormwraith", "Curse: heavy Shadow damage after 10 s. Decurse."),
    ],
    "Old Gloomlurker": [  # WCL (fight 41) + TF + TLDR
        ("Unnerving Mist", None, None, "Fog: no sight beyond ~30 yd. Leaving the water resets the boss."),
        ("Gruesome Wail", 1271848, None, "Physical damage to everyone within 30 yd: ranged and healers beyond 30 yd."),
        ("Mournful Blow", 1306438, None, "Knocks the tank back and wipes their threat: other tank taunts."),
        ("Beseech the Mists", 1315307, None, "Summons a Mist-Forgotten Horror at a random spot."),
        ("Renewing Fog", 1289927, None, "Heals the boss 10%/s near a Horror: kill Horrors away from him."),
        ("Writhing Agony", 1271868, "Mist-Forgotten Horror", "Raid Nature damage every 2 s while a Horror lives."),
    ],
    "Gharalis the Abyssal": [  # WCL (fight 47) + TF + TLDR
        ("Boiling Scream", 1263086, None, "Hits everyone within 60 yd, then bleeds 30 s: one healing cooldown each."),
        ("Reeking Miasma", 1298627, None, "Slow + Nature on you and nearby, not dispellable: wash it off in the water."),
        ("Boiling Water", 1328846, None, "Boiling water hurts a lot: get out at once."),
        ("Rotting Spit", 1263726, None, "Acid bolt leaving a pool: step out."),
        ("Vicious Bite", 1263129, None, "Heavy hit + bleed on the tank: swap on each bite."),
        ("Unstable Possession", 1287664, None, "Kathris returns to his body: +20% damage taken, +5% dealt."),
        ("Piercing Wail", 1287735, "Kathris", "Stuns the raid for 8 s as she flees near the end."),
    ],
    "Kathris the Haunted": [  # WCL (fight 58) + TF + TLDR
        ("Shriek", 1269546, None, "2 s cast: raid Shadow damage + 6 s silence. Interrupt every time."),
        ("Tortured Mind", 1289435, None, "12 s curse from Shriek. Decurse."),
        ("Shrouding Bolt", 1269404, None, "Shadow on the tank, next bolt +100%: swap on each bolt."),
        ("Fractured Soul", 1269557, None, "Marks players: after 5 s, damage, stun and a Fragmented Soul splits off."),
        ("Soul Tether", 1270498, None, "30 s: the souls walk to her. Kill them before they arrive."),
        ("Soul Vigor", 1270187, None, "+Shadow damage for her per soul that reached her."),
        ("Shadow Vent", 1289433, None, "Her most frequent cast in the log (effect not in our sources)."),
        ("Haunt", 1269872, None, "Raid Shadow damage for 5 s."),
        ("Aura of Fear", 1294620, None, "Fears everyone within 50 yd for 3 s: melee at the edge of her hitbox."),
        ("Malady", 1270427, "Fragmented Soul", "Each soul that reaches her: raid Shadow DoT, stacks."),
    ],
    "Anara Chillwind": [  # WCL (fight 17) + TF + TLDR
        ("Lunar Mark", 1271351, None, "Arcane until dispelled; leaves a slowing Collapsing Star."),
        ("Umbral Mark", 1271352, None, "Shadow until dispelled; leaves a void that kills on contact."),
        ("Lunar Venting", 1271100, None, "Arcane on players within 20 yd of the marked: marked stay apart."),
        ("Umbral Venting", 1271047, None, "Shadow on players within 20 yd of the marked."),
        ("Starfall", 1286114, None, "Stars on players' spots, 3 yd Arcane splash: spread 3 yd."),
        ("Lunar Fire", 1270650, None, "On the tank, explodes within 20 yd at the end: tank steps out."),
        ("Umbral Fire", 1270651, None, "Shadow twin of Lunar Fire, also on the tank."),
        ("Lunar Cascade", 1288388, None, "Raid Arcane damage + knockback, 3 times."),
        ("Astral Bulwark", 1271632, None, "1 min shield absorbing Physical: casters carry the damage."),
        ("Singularity", 1293989, None, "Gravity well pulling players in, death inside: run when the cast starts."),
    ],
    "Elder Minderel": [  # WCL (fight 78, The Restoration of Ala'ro) + TF + TLDR
        ("Thorns Aura", None, None, "-99% damage and reflect until Ala'ro is healed: don't hit him."),
        ("Moonfire", 1331079, None, "Arcane hit + 12 s DoT, about half the raid damage."),
        ("Cyclone", 1289916, None, "Line back and forth: 6 s stun, -75% healing taken. Dodge it."),
        ("Crystallize", 1293889, None, "Stuns Minderel 10 s, +25% Fire taken: burst window."),
        ("Faerie Fire", 1288561, None, "Cast on players (seen in the log; effect not in our sources)."),
        ("Prismatic Affliction", 1286043, None, "Seen once in the log (effect not in our sources)."),
        ("Bloom", 1288559, None, "Nature every second for 30 s. Poison: cure."),
        ("Strength of the Moon", 1307848, "Blackthorne Sentinel", "+15% Physical and Arcane damage for nearby enemies."),
        ("Crystallize", 1315286, "Blackthorne Sentinel", "The Sentinels' own Crystallize (seen in the log)."),
        ("Strength of the Moon", 1307848, "Blackthorne Ranger", "+15% Physical and Arcane damage for nearby enemies."),
        ("Strength of the Moon", 1307848, "Blackthorne Huntress", "+15% Physical and Arcane damage for nearby enemies."),
        ("Glaive", 1288471, "Huntress Aelandra", "Bouncing glaive: spread."),
        ("Lucent Beam", 1300821, "Huntress Aelandra", "Arcane DoT. Magic: dispel."),
        ("Lunar Rage", 1306794, "Huntress Aelandra", "5 s cast, Arcane within 12 yd then ticks: melee leave the circle."),
        ("Glaive", 1288471, "Huntress Sylandris", "Bouncing glaive: spread."),
        ("Lucent Beam", 1300821, "Huntress Sylandris", "Arcane DoT. Magic: dispel."),
        ("Lunar Rage", 1306794, "Huntress Sylandris", "5 s cast, Arcane within 12 yd then ticks: melee leave the circle."),
        ("Berserk", 1331089, "Druid of the Claw", "+200% speed, +500% damage 10 s, kills tanks: chain stuns."),
        ("Strength of the Moon", 1307848, "Druid of the Claw", "+15% Physical and Arcane damage for nearby enemies."),
        ("Debilitate", 1307882, "Druid of the Talon", "Cast on players (seen in the log; effect not in our sources)."),
    ],
    "Tracker Stillwind": [  # WCL (fight 89) + TF + TLDR
        ("Serrated Barb", 1287976, None, "Hit + DoT on a random player, top killer: heal at once."),
        ("Biting Chill", 1289375, None, "Raid Frost every 3 s + 10% slow."),
        ("Multi-Shot", 1288961, None, "4 s cone channel toward a player: step out, stay close to him."),
        ("Freezing Arrow", 1288850, None, "Traps arm after 3 s: 6 s stun, Frost, slowing ice. Traps stay all fight."),
        ("Howling Wind", 1285990, None, "Pushes everyone, light then strong: blown off the plateau = death."),
        ("Pierce Armor", 1288908, None, "-75% armor on the tank for 15 s: swap."),
        ("Fiery Armaments", 1294270, None, "Fire weapons: Burning Blade, a big Fire hit on a player within 20 yd."),
        ("Frosted Armaments", 1294274, None, "Frost weapons: Chilling Blade, a Frost wound ticking 15 s with a slow."),
        ("Enrage", 1288972, None, "Seen once in the log, near the end."),
        ("Freezing Trap", 1294444, "Freezing Trap", "Stepping on a trap: frozen 6 s + Frost damage."),
    ],
    "Council of Thorns": [  # WCL (casts per member, wipes 93-97, no kill in the report) + TF
        ("Hurricane", 1289129, "Elder Sendariel", "30 s ground storm, Nature + 50% slow: walk out."),
        ("Barkskin", 1289128, "Elder Sendariel", "-75% damage taken for 30 s: switch to another druid."),
        ("Force of Nature", 1281765, "Elder Sendariel", "Summons Treants."),
        ("Arcane Wrath", 1280471, "Lady Starsong", "1.5 s Arcane cast on one player."),
        ("Starsurge", 1280472, "Lady Starsong", "3 s Arcane cast on one player."),
        ("Moonfire", 1280468, "Lady Starsong", "Arcane damage on a player."),
        ("Arcane Weakness", 1335345, "Lady Starsong", "Cast on players (seen in the log; effect not in our sources)."),
        ("Mass Insect Swarm", 1289133, "Lady Starsong", "Nature DoT, -25% hit chance. Poison: cure."),
        ("Sunfire", 1280669, "Mave Whisperwind", "1.5 s Fire cast on one player."),
        ("Rejuvenation", 1280564, "Mave Whisperwind", "Heals the council: interrupt or dispel if you can."),
        ("Tranquility", 1280634, "Mave Whisperwind", "Channelled heal on the council: interrupt it."),
        ("Dire Cat Form", 1289136, "Baelin Ashleaf", "Cat form: Rake, Rip, Ferocious Bite, Tiger's Fury."),
        ("Rake", 1289140, "Baelin Ashleaf", "Bleed on his target."),
        ("Rip", 1289141, "Baelin Ashleaf", "Bleed finisher on his target."),
        ("Ferocious Bite", 1289142, "Baelin Ashleaf", "Damage finisher on his target."),
        ("Tiger's Fury", 1289238, "Baelin Ashleaf", "Damage boost for him."),
        ("Dire Bear Form", 1289137, "Baelin Ashleaf", "Bear form: Maul, Empowering Roar, Stun."),
        ("Maul", 1289144, "Baelin Ashleaf", "Bear swing adding big damage to the next hit: tanks take it."),
        ("Empowering Roar", 1289145, "Baelin Ashleaf", "Bear roar (seen in the log; effect not in our sources)."),
        ("Stun", 1289143, "Baelin Ashleaf", "Stuns a player."),
        ("Savage Guidance", 1289139, "Treant", "Council buff, cast mostly by the Treants (also by the members)."),
        ("Lunar Guidance", 1289135, "Treant", "Council buff, cast mostly by the Treants (also by the members)."),
    ],
    "Nythus the Dreambound": [  # TF + TLDR
        ("Rootbound Agony", 1270257, None, "Raid Nature every 2 s all fight, over half the damage."),
        ("Breath of Decay", 1315237, None, "3 s frontal: +60% Nature taken 30 s. Tanks swap every 2 stacks."),
        ("Emerald Lightning", 1270262, None, "Chain up to 20 players, stronger each jump: spread ~15 yd."),
        ("Crushing Embrace", 1331365, "Crushing Brambles", "Brambles trap 5 players: kill them before the cast ends."),
        ("Crushing Brambles", 1271000, "Crushing Brambles", "Nature on the trapped player every 1.5 s."),
        ("Unstable Dream", 1270643, None, "30 s: big mana regen and haste for players, +15% damage taken."),
        ("Dreamless Waking", 1270648, None, "Stunned 10 s, double damage taken: Bloodlust and cooldowns."),
        ("Anguished Outburst", 1271091, None, "Raid Nature hit, worse with Breath of Decay stacks."),
    ],
    "The Wild King": [  # TF + TLDR
        ("Dreamfall", 1269045, None, "Raid Nature every 2 s, permanent, most of the damage."),
        ("Dire Laceration", 1269603, None, "Tank bleed, -50% healing taken: swap each time."),
        ("Malignancy", 1269624, None, "Nature DoT 30 s. Poison: cure."),
        ("Savage Slam", 1269877, None, "Lizard form: damage + 4 s stun within 15 yd. Spread."),
        ("Chain Lightning", 1269904, None, "Jumps up to 15 players; in Wild Form it starts on the main tank."),
        ("Dreadful Screech", 1269585, None, "Raven form: fears nearby players. Magic: dispel."),
        ("Silken Tomb", None, None, "Spider form: 5 players webbed, AoE the webs."),
        ("Convoke the Spirits", 1269047, None, "Wild Spirits fixate players and explode within 20 yd: kill them first."),
        ("Assimilation", 1269532, None, "Pools that drain you and heal him: step out."),
        ("Cosmic Wrath", 1270178, None, "Nature bolt on one player."),
        ("Kingly Conviction", 1294510, None, "He takes no damage while it is up."),
        ("Royal Defiance", 1298874, None, "+20% damage and +10% haste for him."),
    ],
    # ---------------- The Barrow Deeps ----------------
    "Chillhowl": [  # WCL YmvAjDJzKgBV7d4x fight 9 (casts) + MG + CC
        ("Rime Slam", 1302623, None, "Frost hit on the tank, adds a Bitter Cold stack."),
        ("Bitter Cold", 1302609, None, "+2% Rime Slam damage per stack, never falls off."),
        ("Snowlder Toss", 1302770, None, "Snowball on a player, 5 yd splash + knockback: leave its shadow."),
        ("Stalagmite Upheaval", 1302987, None, "Spikes erupt under players, 5 yd splash: ranged 8 yd apart."),
        ("Frigid Squall", 1302882, None, "10 s pull toward him with a Blizzard: keep running away."),
        ("Blizzard", 1311628, None, "Frost pulses around him during the squall."),
        ("Furious Smash", 1304936, None, "Jump after the squall: massive damage within 20 yd, leaves Snowdrift."),
        ("Snowdrift", 1305338, None, "Snow patch dealing Frost damage: tank drags him off it."),
    ],
    "Elder Tangleclaw": [  # WCL YmvAjDJzKgBV7d4x fight 78 (casts + damage) + MG
        ("Chain Lightning", 1302131, None, "Bounces from a random player up to 5 times: spread."),
        ("Summon Totem", 1298801, None, "Summons 2 random totems: kill them."),
        ("Totemic Resurgence", 1302496, None, "At 30%: all 4 totems at once, active ones healed to full."),
        ("Flame Nova", 1298920, "Fire Totem", "Pulses damage, adds Kindling Flame (+20% per stack)."),
        ("Crushing Waters", 1301177, "Water Totem", "Bubble incapacitates a player with a DoT until it is killed."),
        ("Furious Assault", 1298962, "Wind Totem", "Stacking +10% attack speed for the boss."),
        ("Call of the Earth", 1299020, "Earth Totem", "Calls Raging Rumblers, which die with their totem."),
    ],
    "Khalith the Dreadspinner": [  # WCL YmvAjDJzKgBV7d4x fight 29 (casts) + MG
        ("Fixate", 1308207, None, "Chases a random player for 20 s."),
        ("Coiled Gallows", 1308194, None, "Cocoons the fixated player: break the cocoon."),
        ("Enrage", 1311115, None, "When Arrax dies: big attack speed and damage. Kill them together."),
        ("Dreadful Pierce", 1292327, "Broodweaver Arrax", "Heavy hit on the tank."),
        ("Ruinous Blight", 1292328, "Broodweaver Arrax", "Raid damage + poison DoT."),
        ("Berserk", 26662, "Broodweaver Arrax", "When Khalith dies: attack speed and damage."),
    ],
    "Well of Sorrow": [  # WCL YmvAjDJzKgBV7d4x fight 43 (casts) + TF + CC
        ("Power Overwhelming", 1311134, None, "3 players: free spells, stacking haste and Frost on allies within 8 yd."),
        ("Summon Tears", 1293400, None, "Corrupted Tears run at healers and leave a green pool on death."),
        ("Merciless Flood", 1293569, None, "2 s cast, Frost on the whole room."),
        ("Hydraulic Press", 1293599, None, "Frost hit on the tank."),
        ("Violent Swell", 1293604, None, "Raid Frost when nobody is in melee: keep a tank on it."),
        ("Enrage", None, None, "At 4:00 it kills the raid."),
        ("Fel Drenched", 1311670, "Corrupted Tear", "The green pool clears Power Overwhelming, no new stacks for 30 s."),
    ],
    "Amethrax": [  # WCL YmvAjDJzKgBV7d4x fight 23 (casts) + TF + CC; no add in 3 kills (Crystal Revenant = trash)
        ("Crystal Breaker", 1322304, None, "Cone punch + knockback, 3 per loop: tank back to the wall, alone in front."),
        ("Jagged Wounds", None, None, "Next Crystal Breaker +50%: tanks swap after each punch."),
        ("Geode Pulse", 1305867, None, "1.9 s cast, raid Arcane then 5 s DoT. Cast twice."),
        ("Amethyst Attunement", 1304518, None, "3 s cast drawing power from the crystals."),
        ("Amethyst Expulsion", 1305127, None, "Releases it: a giant crystal appears. Move away."),
        ("Unstable Amethyst", 1306262, None, "Arcane each second near the giant crystal, grows over time."),
    ],
    "Del'lynar Songwood": [  # TF (game files)
        ("Arcane Orb", 1295764, None, "Orb chasing a player, 4 charges of Arcane."),
        ("Runic Tempest", 1295651, None, "Rune on a player for 12 s, Arcane within 5 yd."),
        ("Inexorable Advance", 1297898, None, "Blinks across the room, Arcane blast within 10 yd of him and his images."),
        ("Overflowing Mana", 1297904, None, "Arcane pools left by his blasts."),
        ("Astral Presence", 1297871, None, "His Arcane Images can't be hurt."),
        ("Time Stop", 1297966, None, "Stuns the whole raid for 12 s."),
        ("Open Portal", 1297971, None, "5 s cast opening a portal."),
    ],
    "Ravus and Darlissa": [  # TF (game files)
        ("Eternal Bondage", 1292353, None, "Binds the two of them together."),
        ("Primal Attraction", 1292375, None, "Players within 40 yd are drawn to their soulmate."),
        ("Love Crazed", 1292383, None, "Charmed players: +50% attack speed and damage."),
        ("Ravus Reverer / Darlissa Devotee", 1292369, None, "A charmed player serves that boss."),
        ("Subjects", 1293030, None, "Stronger per charmed player, enrage at 7."),
    ],
    "Sonya Darkhallow": [  # TF (game files)
        ("Fan of Knives", 1292396, None, "Knives around her, then a bleed."),
        ("Shadowstep", 1293181, None, "Appears beside a player and fires a shadow wave there."),
        ("Shadow Wave", 1293251, None, "2 s channel, Shadow within 30 yd + knockback."),
        ("Shadow Barrage", 1305053, None, "3 s cast, ring of knives with knockback, leaves a pool."),
        ("Shadow Pool", 1305327, None, "Shadow damage each second in the pool."),
        ("Enveloping Shadows", 1292989, None, "Covers her and the raid, then knives on one player."),
    ],
    "Umbrinoth": [  # UM (game files)
        ("Nether Tear", 1295984, None, "Opens a portal for 15 s that sends Fel Imps."),
        ("Marks of the Legion", 1296016, None, "Marks 2 players for 10 s: one Doom, one Chaos."),
        ("Mark of Doom", 1295704, None, "Undispelled: kills the player and everyone within 3 yd."),
        ("Mark of Chaos", 1295767, None, "Leaves Legion Flames, then an Infernal at the player's spot."),
        ("Infernal Slash", 1295687, None, "Fire split in a 25 yd cone, +50% from the next for 20 s."),
        ("Rain of Chaos", 1295719, None, "Fire area for 6 s."),
        ("Phase Explosion", 1296425, "Fel Imp", "Explodes within 10 yd when the imp blinks."),
        ("Hellfire", 1295874, "Infernal", "Fire every 3 s within 10 yd."),
    ],
    # ---------------- Onyxia's Lair ----------------
    "Onyxia": [  # MG (classic IDs) + LOG (Flame Lash)
        ("Flame Breath", 18435, None, "Phase 1/3: fire cone in front of her."),
        ("Wing Buffet", 18500, None, "Frontal damage + knockback: tank faces a wall."),
        ("Knock Away", 19633, None, "Tank knocked back, -25% threat."),
        ("Tail Sweep", 15847, None, "Damage + knockback behind her: nobody at the tail."),
        ("Cleave", 19983, None, "Hits players next to the tank in front of her."),
        ("Fireball", 18392, None, "Phase 2: highest threat target + splash, threat wiped."),
        ("Deep Breath", 1297517, None, "Phase 2: huge damage along a line: leave the path."),
        ("Bellowing Roar", 18431, None, "Phase 3: raid fear. Fear Ward, Tremor Totem, Berserker Rage."),
        ("Flame Lash", 18958, "Onyxian Warder", "Fire DoT from the Warders."),
    ],
}

UNITS = {  # npc ids: WCL report enemies (fights-and-participants); types: WH tooltips (6 Undead), read 2026-12-12
    "Bandalar": [("Treant", 249823, "add", [4])],  # LOG: Force of Nature summons
    "Ancient of Decay": [("Fungus", 274411, "add")],  # LOG: during the encounter, Spore Explosion
    "Time-Lost Battalion": [  # WCL fight 33 + WH
        ("Vaelorian", 250081, "boss", [7]), ("Basaltus", 250080, "boss", [5]), ("Astraea", 261790, "boss", [2]),
        ("Huntress", 264133, "add", [7]), ("Archer", 264137, "add", [7]), ("Dryad", 264134, "add", [7]),
        ("Druid of the Claw", 264135, "add", [7]), ("Treant Sapling", 264138, "add", [4]),
        ("Arcane Bloom Stalker", 264006, "add", [4]), ("Boulder", 263934, "add", [4]),
    ],
    "Sylvestris Dusksong": [("Stormwraith", 250071, "boss", [1])],  # WCL fight 66 + WH
    "Gharalis the Abyssal": [("Kathris", 254472, "add", [6])],  # WCL fight 47: her ghost
    "Kathris the Haunted": [("Fragmented Soul", 256819, "add", [6])],  # WCL fight 58
    "Old Gloomlurker": [("Mist-Forgotten Horror", 257495, "add", [4]), ("Foglurker", 265113, "add", [7])],  # WCL fight 41
    "Elder Minderel": [  # WCL fight 78 + WH
        ("Ala'ro", 250073, "add", [7]),
        ("Huntress Aelandra", 254160, "add", [7]), ("Huntress Sylandris", 254161, "add", [7]),
        ("Druid of the Claw", 270765, "add", [1]), ("Druid of the Talon", 270764, "add", [1]),
        ("Blackthorne Sentinel", 270731, "add", [7]), ("Blackthorne Ranger", 256506, "add", [7]),
        ("Blackthorne Huntress", 256490, "add", [7]),
    ],
    "Tracker Stillwind": [("Freezing Trap", 265236, "add")],  # WCL fight 89 (no creature type)
    "Council of Thorns": [  # WCL fights 93-97 + WH
        ("Elder Sendariel", 250082, "boss", [7]), ("Lady Starsong", 250083, "boss", [7]),
        ("Baelin Ashleaf", 250084, "boss", [7]), ("Mave Whisperwind", 250085, "boss", [7]),
        ("Treant", 275929, "add", [4]),
    ],
    "Nythus the Dreambound": [("Crushing Brambles", None, "add")],
    "The Wild King": [("Wild Spirit", None, "add")],
    "Elder Tangleclaw": [  # WCL (3 kills)
        ("Fire Totem", 267487, "add"), ("Water Totem", 267488, "add"), ("Wind Totem", 267489, "add"),
        ("Earth Totem", 267484, "add"), ("Raging Rumbler", 267629, "add", [4]), ("Crushing Waters", 268428, "add"),
    ],
    "Khalith the Dreadspinner": [  # WCL (3 kills)
        ("Broodweaver Arrax", 271308, "boss", [1]), ("Coiled Gallows", 264341, "add"),
    ],
    "Well of Sorrow": [("Corrupted Tear", 264891, "add", [4])],  # WCL
    "Ravus and Darlissa": [("Ravus", 259905, "boss", [3]), ("Darlissa", 259906, "boss", [3])],  # WH
    "Umbrinoth": [("Fel Imp", None, "add"), ("Infernal", None, "add")],
    "Onyxia": [("Onyxian Warder", 12129, "add", [2]), ("Onyxian Whelp", 11262, "add", [2])],
}

DATAMINED = {"Del'lynar Songwood", "Ravus and Darlissa", "Sonya Darkhallow", "Umbrinoth"}
