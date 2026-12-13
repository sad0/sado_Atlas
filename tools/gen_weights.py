"""Generate sado_Atlas_Weights.lua: stat weights per class and talent tree, for the "filter by interest" sort.

Source (the author 2026-12-13: WoWSims Forever only, the highest tier, precision not critical): the EP weight presets
of github.com/wowsims/forever (ui/specs/<class>/<spec>/presets.ts, ui/specs/druid/feral_ep.ts).
Specs WoWSims has no weights for (mage, warlock, holy / protection paladin, restoration shaman / druid) borrow the
nearest preset that exists, marked `borrowed` in the output (an approximation, written in the journal).

Usage: python3 -I tools/gen_weights.py <wowsims-forever checkout> sado_Atlas_Weights.lua
"""
import os
import re
import subprocess
import sys

# WoWSims Stat / PseudoStat names -> keys of the game's GetItemStats (enUS globals, warcraft.wiki.gg API GetItemStats).
STAT_KEYS = {
    "StatStrength": "ITEM_MOD_STRENGTH_SHORT", "StatAgility": "ITEM_MOD_AGILITY_SHORT",
    "StatStamina": "ITEM_MOD_STAMINA_SHORT", "StatIntellect": "ITEM_MOD_INTELLECT_SHORT",
    "StatSpirit": "ITEM_MOD_SPIRIT_SHORT", "StatHealingPower": "ITEM_MOD_SPELL_HEALING_DONE_SHORT",
    "StatSpellDamage": "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", "StatAttackPower": "ITEM_MOD_ATTACK_POWER_SHORT",
    "StatRangedAttackPower": "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", "StatFeralAttackPower": "ITEM_MOD_FERAL_ATTACK_POWER_SHORT",
    "StatHitRating": "ITEM_MOD_HIT_RATING_SHORT", "StatCritRating": "ITEM_MOD_CRIT_RATING_SHORT",
    "StatHasteRating": "ITEM_MOD_HASTE_RATING_SHORT", "StatArmorPenetration": "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT",
    "StatExpertiseRating": "ITEM_MOD_EXPERTISE_RATING_SHORT", "StatDefenseRating": "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
    "StatBlockRating": "ITEM_MOD_BLOCK_RATING_SHORT", "StatBlockValue": "ITEM_MOD_BLOCK_VALUE_SHORT",
    "StatDodgeRating": "ITEM_MOD_DODGE_RATING_SHORT", "StatParryRating": "ITEM_MOD_PARRY_RATING_SHORT",
    "StatArmor": "RESISTANCE0_NAME", "StatHealth": "ITEM_MOD_HEALTH_SHORT", "StatMP5": "ITEM_MOD_POWER_REGEN0_SHORT",
    "StatSpellPiercing": "ITEM_MOD_SPELL_PENETRATION_SHORT",
}
PSEUDO_KEYS = {"PseudoStatMainHandDps": "ITEM_MOD_DAMAGE_PER_SECOND_SHORT", "PseudoStatRangedDps": "ITEM_MOD_DAMAGE_PER_SECOND_SHORT"}

# class (GetClassInfo file name) -> talent tree index (classic order) -> (file, const) or ("borrow", class, tree)
SPECS = {
    "WARRIOR": {1: ("warrior/dps", "PreBiSArmsEpWeights"), 2: ("warrior/dps", "PreBiSFuryEpWeights"),
                3: ("warrior/protection", "PreBiSBalancedEpWeights")},
    "PALADIN": {1: ("borrow", "PRIEST", 2), 2: ("borrow", "WARRIOR", 3), 3: ("paladin/retribution", "UnsealedWrathEpWeights")},
    "HUNTER": {1: ("hunter/dps", "WeaveEpWeights"), 2: ("hunter/dps", "WeaveEpWeights"), 3: ("hunter/dps", "WeaveEpWeights")},
    "ROGUE": {1: ("rogue/dps", "EP_PRESET_ASSASSINATION"), 2: ("rogue/dps", "EP_PRESET_COMBAT_SINISTER"),
              3: ("rogue/dps", "EP_PRESET_SUBTLETY")},
    "PRIEST": {1: ("priest/healer", "DiscRaidHealingEpWeights"), 2: ("priest/healer", "HolyRaidHealingEpWeights"),
               3: ("priest/dps", "ShadowEpWeights")},
    "SHAMAN": {1: ("shaman/elemental", "DefaultEpWeights"), 2: ("shaman/enhancement", "PreBiSEpWeights"),
               3: ("borrow", "PRIEST", 2)},
    "MAGE": {1: ("borrow", "SHAMAN", 1), 2: ("borrow", "SHAMAN", 1), 3: ("borrow", "SHAMAN", 1)},
    "WARLOCK": {1: ("borrow", "PRIEST", 3), 2: ("borrow", "PRIEST", 3), 3: ("borrow", "PRIEST", 3)},
    "DRUID": {1: ("druid/balance", "DefaultEpWeights"), 2: ("druid/feralcat", "DefaultEpWeights"), 3: ("borrow", "PRIEST", 2)},
}


def block(text, start):
    """the text between the parenthesis at text[start] and its match"""
    depth = 0
    for i in range(start, len(text)):
        if text[i] == "(":
            depth += 1
        elif text[i] == ")":
            depth -= 1
            if depth == 0:
                return text[start + 1:i]
    raise ValueError("unbalanced")


def find_stats(root, rel, name, seen=None):
    """Stats.fromMap(...) body behind `export const <name>` in ui/specs/<rel>/presets.ts (follows plain aliases)."""
    seen = seen or set()
    if (rel, name) in seen:
        raise ValueError("alias loop " + name)
    seen.add((rel, name))
    for path in (os.path.join(root, "ui/specs", rel, "presets.ts"), os.path.join(root, "ui/specs", rel.split("/")[0], "feral_ep.ts")):
        if not os.path.exists(path):
            continue
        text = open(path, encoding="utf-8").read()
        m = re.search(r"(?:export\s+)?const\s+%s\s*=\s*" % re.escape(name), text)
        if not m:
            continue
        rest = text[m.end():]
        alias = re.match(r"([A-Za-z_]\w*)\s*;", rest)
        if alias:
            return find_stats(root, rel, alias.group(1), seen)
        inner = re.match(r"PresetUtils\.makePresetEpWeights\(\s*'([^']*)'\s*,\s*([A-Za-z_]\w*)\s*\)", rest)
        if inner:
            return find_stats(root, rel, inner.group(2), seen)
        i = rest.find("Stats.fromMap(")
        if i < 0:
            continue
        label = re.match(r"PresetUtils\.makePresetEpWeights\(\s*'([^']*)'", rest)
        return block(rest, i + len("Stats.fromMap")), (label.group(1) if label else name), os.path.relpath(path, root)
    raise ValueError("no weights %s in %s" % (name, rel))


def parse(body):
    w = {}
    for stat, val in re.findall(r"\[Stat\.(\w+)\]\s*:\s*([-\d.e]+)", body):
        k = STAT_KEYS.get(stat)
        if k:
            w[k] = w.get(k, 0) + float(val)
    for stat, val in re.findall(r"\[PseudoStat\.(\w+)\]\s*:\s*([-\d.e]+)", body):
        k = PSEUDO_KEYS.get(stat)
        if k and k not in w:
            w[k] = float(val)
    return w


def main(root, out):
    head = subprocess.run(["git", "-C", root, "log", "-1", "--format=%h %cs"], capture_output=True, text=True).stdout.strip()
    got = {}
    for cls, trees in SPECS.items():
        for tree, spec in trees.items():
            if spec[0] != "borrow":
                body, label, path = find_stats(root, spec[0], spec[1])
                got[(cls, tree)] = (parse(body), "%s %s (%s)" % (spec[0], label, path), None)
    for cls, trees in SPECS.items():
        for tree, spec in trees.items():
            if spec[0] == "borrow":
                w, src, _ = got[(spec[1], spec[2])]
                got[(cls, tree)] = (w, src, "%s %d" % (spec[1], spec[2]))
    L = ["-- sado_Atlas_Weights.lua -- GENERATED by tools/gen_weights.py, do not edit.",
         "-- Stat weights (EP) per class and talent tree, from WoWSims Forever %s (github.com/wowsims/forever)." % head,
         "-- borrowed = WoWSims has no weights for that spec: the nearest one is used (approximation).",
         "local _, NS = ...", "local D = NS.Data", "D.WEIGHTS = {"]
    for cls in sorted(SPECS):
        L.append("    %s = {" % cls)
        for tree in sorted(SPECS[cls]):
            w, src, borrowed = got[(cls, tree)]
            if not w:
                sys.exit("empty weights for %s %d" % (cls, tree))
            stats = ", ".join("%s = %s" % (k, ("%.4f" % v).rstrip("0").rstrip(".")) for k, v in sorted(w.items()) if v)
            L.append("        [%d] = { src = %s,%s w = { %s } }," % (tree, '"' + src + '"',
                     (' borrowed = "%s",' % borrowed) if borrowed else "", stats))
        L.append("    },")
    L.append("}")
    open(out, "w", encoding="utf-8").write("\n".join(L) + "\n")
    print("weights:", len(got), "specs from", head)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
