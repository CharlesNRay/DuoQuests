"""Builds src/shared/Config/TalentTrees.luau from the v2 prototype (branding/mockups/src: tt2_template.html + tt2_classes.js).

Run from the repo root:  py -3 branding/mockups/src/gen_talent_trees.py
Needs node (exports the prototype's TREES as JSON). Every node gets real effects:
  stat nodes -> { Stat, Mode, PerRank } (prototype text -> a stat the combat sim knows; conditional texts become plain stats)
  skill nodes -> { Skill = abilityId, Boost = Power | Duration | Strength | Cooldown | Count, PerRank }
  choice / capstone options -> OPTIONS below (honest stat or skill effects; the prototype's special mechanics are not in combat)
"""
import json, os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))

def load_trees():
    t = open(os.path.join(HERE, 'tt2_template.html'), encoding='utf-8').read()
    a = t.index('const TREES = {'); b = t.index('const CLASSES')
    js = t[a:b].replace('/*CLASSES*/', '')
    js = js[:js.rindex('};') + 2]
    js += '\n' + open(os.path.join(HERE, 'tt2_classes.js'), encoding='utf-8').read()
    out = os.path.join(tempfile.gettempdir(), 'tt2_trees.json')
    js += '\nrequire("fs").writeFileSync(%s, JSON.stringify(TREES));\n' % json.dumps(out)
    f = os.path.join(tempfile.gettempdir(), 'tt2_dump.js')
    open(f, 'w', encoding='utf-8').write(js)
    subprocess.check_call(['node', f])
    return json.load(open(out, encoding='utf-8'))

# ability display name -> id (Config/Abilities "Id = .. DisplayName = .."; PathContent skill(id, name, ...))
def ability_ids():
    ids = {}
    s = open(os.path.join(ROOT, 'src/shared/Config/Abilities.luau'), encoding='utf-8').read()
    for m in re.finditer(r'Id = "(\w+)",\s*(?:--[^\n]*\n\s*)?DisplayName = "([^"]+)"', s):
        ids.setdefault(m.group(2), m.group(1))
    p = open(os.path.join(ROOT, 'src/shared/Config/PathContent.luau'), encoding='utf-8').read()
    for m in re.finditer(r'skill\("(\w+)", "([^"]+)"', p):
        ids[m.group(2)] = m.group(1)
    return ids

# prototype stat text -> (Stat, Mode, factor on the per-rank number); negative factor = a reduction
STATS = [
    ('+{v}% attack for the whole party', 'Attack', 'Mul', 0.01),
    ('+{v}% attack while under half health', 'WoundedAttack', 'Add', 0.01),
    ('+{v}% attack speed', 'AttackSpeed', 'Mul', 0.01),
    ('+{v}% attack', 'Attack', 'Mul', 0.01),
    ('+{v}% crit chance', 'CritChance', 'Add', 0.01),
    ('+{v}% crit damage', 'CritMultiplier', 'Add', 0.01),
    ('+{v}% damage on your first hit on each enemy', 'OpeningStrike', 'Add', 0.01),
    ('+{v}% damage to the back row', 'BackRowDamage', 'Add', 0.01),
    # build talents (owner 2026-12-13): conditional damage the combat sim really applies (Simulation.DealDamage)
    ('+{v}% damage to foes under 35% health', 'ExecuteDamage', 'Add', 0.01),
    ('+{v}% damage to stunned enemies', 'ControlDamage', 'Add', 0.01),
    ('+{v}% damage to frozen enemies', 'ControlDamage', 'Add', 0.01),
    ('+{v}% damage to burning enemies', 'DebuffedDamage', 'Add', 0.01),
    ('+{v}% damage to cursed and hexed enemies', 'DebuffedDamage', 'Add', 0.01),
    ('Chilled enemies take', 'ControlDamage', 'Add', 0.01),
    ('{v}% of the damage you take is reflected', 'Reflect', 'Add', 0.01),
    ('+{v}% damage to', 'DamageDealt', 'Mul', 0.005),
    ('+{v}% damage', 'DamageDealt', 'Mul', 0.01),
    ('+{v}% defense', 'Defense', 'Mul', 0.01),
    ('+{v}% healing done', 'HealingDealt', 'Mul', 0.01),
    ('+{v}% healing on the most wounded ally', 'HealingDealt', 'Mul', 0.005),
    ('+{v}% healing received by the party', 'HealingDealt', 'Mul', 0.005),
    ('+{v}% healing received', 'HealingTaken', 'Mul', 0.01),
    ('+{v}% health', 'MaxHealth', 'Mul', 0.01),
    ('+{v}% lifesteal', 'Lifesteal', 'Add', 0.01),
    ('+{v}% magic damage', 'MagicalDamageDealt', 'Mul', 0.01),
    ('+{v}% minion crit chance', 'MinionPower', 'Add', 0.01),
    ('+{v}% minion damage', 'MinionPower', 'Add', 0.01),
    ('+{v}% pet crit chance', 'PetDamage', 'Mul', 0.01),
    ('+{v}% pet damage', 'PetDamage', 'Mul', 0.01),
    ('-{v}% damage taken', 'DamageTaken', 'Mul', -0.01),
    ('Allies take {v}% less damage', 'DamageTaken', 'Mul', -0.01),
    ('Arcane Charge layers deal', 'MagicalDamageDealt', 'Mul', 0.005),
    ('Basic attacks deal', 'PhysicalDamageDealt', 'Mul', 0.005),
    ('Bleeds deal', 'DotDamage', 'Mul', 0.01),
    ('Burns deal', 'DotDamage', 'Mul', 0.01),
    ('Minions last', 'MinionPower', 'Add', 0.015),
    ('Pet hits have a', 'PetBleed', 'Add', 0.01),
    ('Pets strike', 'PetHaste', 'Add', 0.01),
    ('Pets take', 'DamageTaken', 'Mul', -0.005),
    ('Poisons and bleeds deal', 'DotDamage', 'Mul', 0.01),
    ('Poisons deal', 'DotDamage', 'Mul', 0.01),
    ('Shields you cast', 'HealingDealt', 'Mul', 0.006),
    ('Skills recharge', 'Haste', 'Add', 0.01),
    ('Soul Rot deals', 'DotDamage', 'Mul', 0.01),
    ('Sundered layers deal', 'DamageDealt', 'Mul', 0.004),
    ('{v}% of overhealing', 'HealingDealt', 'Mul', 0.005),
    ('{v}% of the damage you take', 'DamageTaken', 'Mul', -0.005),
    ("{v}% of your pets' damage heals you", 'PetLifesteal', 'Add', 0.01),
]
WARRIOR_SHIELDS = ('Defense', 'Mul', 0.01)  # Guardian's Shieldwall: a tank's "shields" talent is defense

def stat_of(text, cls):
    if text.startswith('Shields you cast') and cls == 'Warrior':
        return WARRIOR_SHIELDS
    for prefix, stat, mode, factor in STATS:
        if text.startswith(prefix) or text == prefix:
            return stat, mode, factor
    raise SystemExit('no stat for: ' + text)

def skill_boost(text, per):
    t = text
    if 'second imp' in t:
        return 'Count', 1
    if 'jumps' in t:
        return 'Power', 0.15
    if "can't be stunned" in t or 'less of' in t or 'saves is healed' in t:
        return 'Duration', 1
    if 'Ghouls last' in t:
        return 'Power', 0.1
    if 'burns stack' in t:
        return 'Strength', 0.15
    if 'lasts' in t or ' s longer' in t:
        return 'Duration', per
    if any(k in t for k in ('slows', 'bleed deals', 'burn deals', 'poison deals', 'blessing is', 'more attack', 'more damage', 'damage from the party')):
        return 'Strength', per / 100
    if 'per Frost Charge' in t:
        return 'Power', per * 3 / 100
    if 'per layer' in t:
        return 'Power', per * 2 / 100
    return 'Power', per / 100

def S(stat, mode, value):
    return {'Stat': stat, 'Mode': mode, 'PerRank': value}

def K(skill, boost, value):
    return {'Skill': skill, 'Boost': boost, 'PerRank': value}

# choice / capstone options: name -> effects (rank 1)
OPTIONS = {
    'Called Shots': [S('CritChance', 'Add', 0.06)], 'Deadly Aim': [S('CritMultiplier', 'Add', 0.25)],
    'Thick Hide': [S('MaxHealth', 'Mul', 0.10)], 'Second Wind': [S('HealingTaken', 'Mul', 0.15)],
    'Steady Breathing': [S('DamageDealt', 'Mul', 0.08)], 'Rapid Reload': [S('Haste', 'Add', 0.08)],
    'One Shot': [S('OpeningStrike', 'Add', 0.25)], 'Volley Master': [K('Barrage', 'Power', 0.25)],
    'Patience': [S('DamageDealt', 'Mul', 0.06)], 'Kite': [S('DamageTaken', 'Mul', -0.08)],
    'Deadeye': [S('CritChance', 'Add', 0.05), S('CritMultiplier', 'Add', 0.2)], 'Hail of Arrows': [S('PhysicalDamageDealt', 'Mul', 0.1)],
    'Twin Fangs': [S('PetDamage', 'Mul', 0.12)], 'Lone Wolf': [S('PetDamage', 'Mul', 0.06), S('PetHaste', 'Add', 0.08)],
    'Guardian Bond': [S('MaxHealth', 'Mul', 0.08), S('DamageTaken', 'Mul', -0.04)], 'Blood Frenzy': [S('PetHaste', 'Add', 0.2)],
    'Apex Predator': [S('PetDamage', 'Mul', 0.2)], 'Spirit of the Wild': [S('PetLifesteal', 'Add', 0.05), S('HealingDealt', 'Mul', 0.1)],
    'Iron Will': [S('MaxHealth', 'Mul', 0.10)],
    'Warcry': [K('RallyingCry', 'Strength', 0.25)], 'Bloodied': [S('Attack', 'Mul', 0.05)],
    'Juggernaut': [S('MaxHealth', 'Mul', 0.10), S('DamageTaken', 'Mul', -0.05)], 'Battle Master': [S('DamageDealt', 'Mul', 0.10), S('AttackSpeed', 'Mul', 0.05)],
    'Unstoppable': [K('BloodFrenzy', 'Duration', 2)], 'Bloodbath': [K('Rampage', 'Strength', 0.5)],
    'Undying': [S('Lifesteal', 'Add', 0.04)], 'Thirst': [S('Lifesteal', 'Add', 0.03), S('HealingTaken', 'Mul', 0.1)],
    'Avatar of Rage': [S('Attack', 'Mul', 0.10), S('AttackSpeed', 'Mul', 0.05)], 'Warlord': [K('ExecutionerStrike', 'Power', 0.3)],
    'Provoker': [K('Provoke', 'Strength', 0.25), K('Bulwark', 'Strength', 0.25)], 'Lightning Rod': [S('Defense', 'Mul', 0.10)],
    'Immovable': [S('DamageTaken', 'Mul', -0.06)], 'Last Rites': [K('Intervene', 'Power', 0.3)],
    'Unbreakable': [K('UnbreakableVow', 'Duration', 2), K('LastBastion', 'Duration', 2)], 'Aegis': [S('MaxHealth', 'Mul', 0.12), S('Defense', 'Mul', 0.08)],
    'Bright Light': [S('HealingDealt', 'Mul', 0.10)], 'Gentle Touch': [K('Heal', 'Power', 0.15)],
    'Blessed Hide': [S('MaxHealth', 'Mul', 0.12)], 'Sanctified': [S('DamageTaken', 'Mul', -0.08)],
    'Saint': [K('GuardianAngel', 'Duration', 2), S('HealingDealt', 'Mul', 0.1)], 'Zealot': [S('DamageDealt', 'Mul', 0.10), S('Lifesteal', 'Add', 0.03)],
    'Swift Prayers': [K('PrayerOfHealing', 'Cooldown', 0.2)], 'Deep Prayers': [K('PrayerOfHealing', 'Power', 0.25)],
    'Aegis of Light': [K('HolyAegis', 'Power', 0.3)], 'Last Breath': [S('DamageTaken', 'Mul', -0.06)],
    'Archangel': [S('HealingDealt', 'Mul', 0.15)], 'Halo': [K('PrayerOfHealing', 'Power', 0.3), S('HealingDealt', 'Mul', 0.05)],
    'Oath of Light': [S('Lifesteal', 'Add', 0.03)], 'Oath of Wrath': [S('DamageDealt', 'Mul', 0.08)],
    'Seal of Light': [K('SealOfLight', 'Power', 0.4)], 'Holy Shield': [K('RighteousFury', 'Duration', 2), S('DamageTaken', 'Mul', -0.04)],
    'Divine Storm': [K('DivineStorm', 'Power', 0.3)], 'Avenger': [K('DivineSmite', 'Cooldown', 0.3)],
    'Overload': [S('CritMultiplier', 'Add', 0.25)], 'Precision': [S('CritChance', 'Add', 0.06)],
    'Blink': [S('DamageTaken', 'Mul', -0.06)], 'Arcane Ward': [S('MaxHealth', 'Mul', 0.10)],
    'Arcane Mastery': [S('MagicalDamageDealt', 'Mul', 0.10), S('Haste', 'Add', 0.05)], 'Storm Caller': [K('LightningBolt', 'Power', 0.3), K('ChainLightning', 'Power', 0.3)],
    'Deep Charges': [K('Shatter', 'Power', 0.25)], 'Quick Charges': [S('Haste', 'Add', 0.06)],
    'Ice Skin': [S('Defense', 'Mul', 0.12)], 'Cold Blood': [S('DamageTaken', 'Mul', -0.08)],
    'Absolute Zero': [K('Shatter', 'Power', 0.4), K('DeepFreeze', 'Duration', 1)], 'Endless Winter': [S('AttackSpeed', 'Mul', 0.10)],
    'Living Fuel': [K('Ignite', 'Strength', 0.3), K('Scorch', 'Strength', 0.3)], 'Flashpoint': [S('MagicalDamageDealt', 'Mul', 0.06)],
    'Inferno': [K('Inferno', 'Power', 0.3)], 'Firewalker': [S('DamageTaken', 'Mul', -0.08)],
    'Firestorm': [K('Firestorm', 'Power', 0.3)], 'Rebirth': [S('MaxHealth', 'Mul', 0.12), S('HealingTaken', 'Mul', 0.1)],
    'Opportunist': [S('DamageDealt', 'Mul', 0.08)], 'Ambusher': [S('OpeningStrike', 'Add', 0.3)],
    'Evasion': [S('DamageTaken', 'Mul', -0.07)], 'Cheat Death': [S('MaxHealth', 'Mul', 0.10)],
    'Deadly Brew': [K('PoisonBlade', 'Strength', 0.5)], 'Blade Master': [K('Eviscerate', 'Power', 0.3)],
    'Counterflow': [K('Riposte', 'Power', 0.25), S('Attack', 'Mul', 0.04)], 'Opened Up': [S('DamageDealt', 'Mul', 0.08)],
    'Bladeguard': [S('DamageTaken', 'Mul', -0.08)], 'Sidestep': [K('Parry', 'Duration', 1), S('DamageTaken', 'Mul', -0.04)],
    'Coup de Grace': [K('CoupDeGrace', 'Power', 0.3)], 'Untouchable': [S('AttackSpeed', 'Mul', 0.10)],
    'Death Mark': [K('DeathMark', 'Strength', 0.3)], 'Hunter': [S('DamageDealt', 'Mul', 0.08)],
    'Vanishing Act': [S('CritChance', 'Add', 0.05)], 'Venom Veins': [S('DamageTaken', 'Mul', -0.06), K('Envenom', 'Power', 0.1)],
    'Assassinate': [K('Assassinate', 'Power', 0.3)], "Death's Door": [K('Execute', 'Power', 0.3)],
    'Strong Bonds': [S('MinionPower', 'Add', 0.15)], 'Swift Bonds': [S('MinionPower', 'Add', 0.10), S('Haste', 'Add', 0.03)],
    'Soul Harvest': [S('Lifesteal', 'Add', 0.03)], 'Soul Shield': [S('DamageTaken', 'Mul', -0.08)],
    'Master Summoner': [S('MinionPower', 'Add', 0.20)], 'Soulbinder': [S('Attack', 'Mul', 0.08), S('MinionPower', 'Add', 0.08)],
    'Dark Ritual': [S('MaxHealth', 'Mul', 0.10)], 'Blood Magic': [K('DeathCoil', 'Power', 0.2), K('RaiseDead', 'Power', 0.2)],
    'Endless Horde': [K('ArmyOfTheDead', 'Count', 1)], 'Bone Lord': [K('ArmyOfTheDead', 'Power', 0.3)],
    'Lich': [K('UnholyFrenzy', 'Duration', 4)], 'Plaguebringer': [K('Plague', 'Power', 0.4)],
    'Totem of Fury': [K('TotemOfVigor', 'Strength', 0.25)], 'Totem of Life': [K('TotemOfVigor', 'Duration', 3)],
    'Spirit Walk': [K('SpiritWalk', 'Duration', 2), S('DamageTaken', 'Mul', -0.04)], 'Spirit Shell': [K('AncestralWard', 'Power', 0.3)],
    'Spirit Link': [K('SpiritLink', 'Power', 0.3)], 'Elder': [S('HealingDealt', 'Mul', 0.12)],
}

# build-defining choices (owner 2026-12-13): conditional damage, kill heals and damage over time instead of plain +damage
OPTIONS.update({
    'Opportunist': [S('ControlDamage', 'Add', 0.15)],
    'Hunter': [S('ExecuteDamage', 'Add', 0.12)],
    'Bloodied': [S('WoundedAttack', 'Add', 0.12)],
    'Soul Harvest': [S('KillHeal', 'Add', 0.03)],
    'Venom Veins': [S('DebuffedDamage', 'Add', 0.10), S('DamageTaken', 'Mul', -0.05)],
    'Deadly Brew': [K('PoisonBlade', 'Strength', 0.5), S('DotDamage', 'Mul', 0.2)],
})

def lua(v, ind=''):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        r = round(v, 4)
        return str(int(r)) if r == int(r) else repr(r)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list):
        return '{ ' + ', '.join(lua(x, ind) for x in v) + ' }'
    if isinstance(v, dict):
        return '{ ' + ', '.join('%s = %s' % (k, lua(x, ind)) for k, x in v.items()) + ' }'
    raise TypeError(v)

def hexrgb(h):
    h = h.lstrip('#')
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)]

LASTING = 'Your debuffs and damage over time last'
# (class, path or None, node name, icon, parent id in row 4) -> a "lasting debuffs" stat node in the free row 5 / column 1 cell
LASTING_NODES = [
    ('Rogue', None, 'Lingering Venom', 'Poisoned', 'evis'),
    ('Rogue', 'Assassin', 'Slow Death', 'Bleeding', 'execute'),
    ('Rogue', 'Duelist', 'Lasting Opening', 'Opened', 'disarm'),
    ('Warrior', 'Berserker', 'Bleed Out', 'Bleeding', 'estrike'),
    ('Warrior', 'Guardian', 'Lasting Taunt', 'Exposed', 'bulw'),
    ('Mage', 'Pyromancer', 'Smoldering', 'Burning', 'pyro'),
    ('Mage', 'FrostWeaver', 'Deep Chill', 'Chilled', 'shatter'),
    ('Summoner', None, 'Withering Curse', 'Cursed', 'soul'),
    ('Summoner', 'Necromancer', 'Lingering Rot', 'SoulRot', 'coil'),
    ('Cleric', 'Templar', 'Lasting Judgment', 'Consecrated', 'hwrath'),
    ('Ranger', 'Sharpshooter', 'Patient Hunter', 'Marked', 'head'),
    ('Ranger', 'Beastmaster', 'Relentless Hunt', 'Hunted', 'guard'),
]

def add_lasting_nodes(trees):
    for cls, path, name, icon, parent in LASTING_NODES:
        nodes = trees[cls]['cls'] if path is None else trees[cls]['paths'][path]['nodes']
        assert not any(n['r'] == 5 and n['c'] == 1 for n in nodes), (cls, path)
        assert any(n['id'] == parent and n['r'] == 4 for n in nodes), (cls, path, parent)
        nodes.append({'id': 'lasting', 'r': 5, 'c': 1, 'k': 'stat', 'n': name, 'ic': icon, 'max': 5, 'per': 3, 'd': LASTING + ' +{v}% longer and hit harder', 'p': parent})

def convert(cls, prefix, nodes, ids, problems):
    out = []
    for n in nodes:
        node = {'Id': prefix + '.' + n['id'], 'Row': n['r'], 'Col': n['c']}
        if n.get('p'):
            node['Parent'] = prefix + '.' + n['p']
        node['Name'] = n['n']
        if n['k'] == 'stat' and n['d'].startswith(LASTING):
            # owner 2026-12-13: debuffs and damage over time you cast last longer and hit harder (real sim stats)
            node.update({'Kind': 'Stat', 'Icon': n['ic'], 'Max': n['max'], 'Effects': [S('DebuffDuration', 'Add', n['per'] * 0.01), S('DebuffPower', 'Mul', n['per'] * 0.005)]})
        elif n['k'] == 'stat':
            stat, mode, factor = stat_of(n['d'], cls)
            node.update({'Kind': 'Stat', 'Icon': n['ic'], 'Max': n['max'], 'Effects': [S(stat, mode, n['per'] * factor)]})
        elif n['k'] == 'skill':
            sid = ids.get(n['sk']) or n['ic']
            boost, per = skill_boost(n['d'].replace(n['sk'], '<SK>'), n['per'])
            node.update({'Kind': 'Skill', 'Icon': n['ic'], 'Max': n['max'], 'Effects': [K(sid, boost, per)]})
        else:
            opts = []
            for o in n['o']:
                if o['n'] not in OPTIONS:
                    problems.append('no option effects: ' + o['n'])
                    continue
                opts.append({'Name': o['n'], 'Icon': o['ic'], 'Effects': OPTIONS[o['n']]})
            node.update({'Kind': 'Capstone' if n['k'] == 'cap' else 'Choice', 'Max': 1, 'Options': opts})
        out.append(node)
    return out

def main():
    trees = load_trees()
    add_lasting_nodes(trees)
    ids = ability_ids()
    ids.setdefault('Snare', 'Snare') # (the Ranger's Barbed Net upgrades the Snare skill, not the Snared status icon)
    problems = []
    lines = ['--[[',
             '\tConfig/TalentTrees (GENERATED by branding/mockups/src/gen_talent_trees.py from the v2 prototype; edit the',
             '\tprototype or the script, then run: py -3 branding/mockups/src/gen_talent_trees.py)',
             '',
             '\tClass talent trees (owner 2026-11-29, built 2026-12-03): they replace the old shared talents. They open at level',
             '\tOpenLevel (30, with the path), 1 point per level from there (91 at 120). Each class has a class tree; each path',
             '\thas its own tree that opens after PathAt points in the class tree. Rows open at GateEvery points spent in the',
             '\trows above (same tree). Node kinds:',
             '\t  Stat      Effects = { { Stat, Mode, PerRank } }            (StatCalc mods, x Scale)',
             '\t  Skill     Effects = { { Skill, Boost, PerRank } }          (Talents.BoostAbility: Power | Duration | Strength | Cooldown | Count)',
             '\t  Choice / Capstone   Max 1, Options = { { Name, Icon, Effects } x 2 }: pick one, swap free',
             ']]',
             'return {',
             '\tOpenLevel = 30,',
             '\tGateEvery = 5,',
             '\tPathAt = 20,',
             '\tScale = 1.6, -- every Stat effect (balance knob; skill boosts are not scaled). 2026-12-03: 1.6 -> L80 median ~133 like the old shared talents (~130); 1 gave ~108',
             '\tSkillPowerScale = 2.0, -- skill upgrade Power boosts (2026-12-03: skill-heavy path trees sat ~25 stages under the rest at L80)',
             '\tPowerPerPoint = 4, -- item power (IP) per point spent',
             '\tClasses = {']
    for cls, t in trees.items():
        lines.append('\t\t%s = {' % cls)
        lines.append('\t\t\tColor = %s,' % lua(hexrgb(t['color'])))
        lines.append('\t\t\tNodes = {')
        for node in convert(cls, cls, t['cls'], ids, problems):
            lines.append('\t\t\t\t%s,' % lua(node))
        lines.append('\t\t\t},')
        lines.append('\t\t},')
    lines.append('\t},')
    lines.append('\tPaths = {')
    for cls, t in trees.items():
        for path, p in t['paths'].items():
            lines.append('\t\t%s = {' % path)
            lines.append('\t\t\tClass = "%s",' % cls)
            lines.append('\t\t\tColor = %s,' % lua(hexrgb(p['color'])))
            lines.append('\t\t\tNodes = {')
            for node in convert(cls, path, p['nodes'], ids, problems):
                lines.append('\t\t\t\t%s,' % lua(node))
            lines.append('\t\t\t},')
            lines.append('\t\t},')
    lines.append('\t},')
    lines.append('}')
    if problems:
        raise SystemExit('\n'.join(problems))
    path = os.path.join(ROOT, 'src/shared/Config/TalentTrees.luau')
    open(path, 'w', encoding='utf-8', newline='\n').write('\n'.join(lines) + '\n')
    print('wrote', path)

if __name__ == '__main__':
    main()
