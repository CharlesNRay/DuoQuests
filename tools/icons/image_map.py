"""Which game-icons.net icon (https://game-icons.net, CC BY 3.0) each skill uses.

Filled in 2026-11-30 for the class skills and the path skills; passives and statuses still use their emoji glyph
(tools/icons/icons.py). tools/icons/render_images.py renders these to PNG; after uploading them to Roblox, put the
asset ids in tools/icons/image_ids.json and run icons.py again to write them into Config/IconLooks.

value: icon file name without ".svg" (any author folder), or "author/name" when two authors share a name.
"""

SKILL_IMAGES = {
    # Warrior
    "ShieldBash": "shield-bash", "Taunt": "shouting", "IronSkin": "armor-upgrade", "Whirlwind": "whirlwind",
    "ShieldWall": "stone-wall", "CrushingBlow": "hammer-drop", "LastStand": "spiked-armor", "RallyingCry": "rally-the-troops",
    "BloodFrenzy": "enrage", "Cleave": "axe-swing", "ExecutionerStrike": "executioner-hood",
    "Bulwark": "shield-reflect", "Retribution": "shield-bounces", "UnbreakableVow": "broken-shield",
    "WarlordsRoar": "lion", "AegisOfAges": "aura",
    "RagingStrike": "sword-wound", "Bloodthirst": "drop", "Rampage": "bull", "Recklessness": "saber-slash"
    , "BerserkersRage": "screaming", "SkullSplitter": "split-cross",
    "ShieldSlam": "shield-impact", "Intervene": "shield-opposition", "Provoke": "megaphone", "LastBastion": "castle",
    "HoldTheLine": "spartan", "ShieldCharge": "bulldozer",
    # Cleric
    "Smite": "lightning-helix", "Heal": "healing", "Blessing": "holy-hand-grenade", "Purify": "water-splash",
    "RadiantBurst": "sun", "DivineShield": "cross-shield", "GroupHeal": "health-increase", "GuardianAngel": "angel-wings",
    "Judgment": "tarot-20-judgement", "Resurrection": "angel-outfit",
    "Sanctuary": "slumbering-sanctuary", "Renewal": "sprout", "HolyAegis": "templar-shield",
    "HolyWrath": "sunbeams", "Verdict": "scales", "DivineSmite": "sun-radiations",
    "Resurgence": "sunrise", "HolyCrusade": "templar-eye",
    "Mend": "heart-plus", "PrayerOfHealing": "prayer", "HolyWard": "barrier", "CleansingLight": "candle-light", "Rebuke": "silenced",
    "DivineHymn": "music-spell", "Beacon": "lighthouse",
    "CrusaderStrike": "crossed-swords", "Consecration": "holy-symbol", "RighteousFury": "fire-silhouette",
    "HammerOfJustice": "thor-hammer", "SealOfLight": "wax-seal", "DivineStorm": "spinning-sword",
    # Mage
    "Fireball": "fireball", "Blizzard": "snowflake-2", "LightningBolt": "bolt-spell-cast", "ArcaneSurge": "magic-swirl",
    "ArcaneBlast": "explosion-rays", "ChainLightning": "lightning-arc", "ManaShield": "magic-shield", "Meteor": "meteor-impact",
    "Ignite": "flame", "Inferno": "inferno-bomb", "PhoenixFire": "fire-iris",
    "DeepFreeze": "frozen-block", "FrostArmor": "ice-shield", "Glacier": "ice-spear",
    "Cataclysm": "burning-meteor", "AbsoluteZero": "frozen-orb",
    "Scorch": "fire-ray", "FlameWave": "fire-wave", "Combustion": "fire-ring", "Pyroblast": "fire-bomb",
    "LivingBomb": "time-bomb", "Firestorm": "flame-spin",
    "Frostbolt": "ice-bolt", "IceLance": "icicles-aura", "FrostNova": "frozen-arrow", "IceBarrier": "ice-cube",
    "ColdSnap": "snowing", "Shatter": "shatter", "FrozenOrb": "frozen-orb", "Avalanche": "avalanche",
    # Ranger
    "PowerShot": "bow-arrow", "Volley": "arrow-cluster", "PiercingArrow": "barbed-arrow", "Snare": "wolf-trap",
    "Evasion": "evasion", "HuntersMark": "targeted", "RapidFire": "striking-arrows", "ExplosiveArrow": "flaming-arrow",
    "DeadEye": "eye-target", "Headshot": "headshot", "Barrage": "arrow-flights",
    "PackHowl": "wolf-howl", "Stampede": "charging-bull", "NaturesBond": "beech",
    "RainOfArrows": "arrow-dunk", "PrimalSurge": "gorilla",
    "SicEm": "hound", "AlphaCall": "hunting-horn", "FeralBond": "paw-heart", "Rend": "claw-slashes",
    "GuardianBeast": "bear-head", "PackTakedown": "wolf-head", "CallOfTheWild": "direwolf"
    ,
    "AimedShot": "crosshair", "CalledShot": "on-target", "TrickShot": "ricochet", "Kneecap": "leg",
    "SnipersNest": "watchtower", "Quickdraw": "revolver",
    # Rogue
    "Backstab": "backstab", "FanOfKnives": "thrown-daggers", "PoisonBlade": "poison", "Smokescreen": "smoke-bomb",
    "Shadowstep": "shadow-follower", "Eviscerate": "bloody-sword", "Flurry": "sword-spin", "Vanish": "invisible",
    "DeathMark": "death-note", "Execute": "guillotine", "ShadowStrike": "shadow-grasp",
    "Riposte": "riposte", "Parry": "sword-clash", "BladeDance": "spinning-blades",
    "VanishingStrike": "ninja-head", "ThousandCuts": "crossed-slashes",
    "Ambush": "hidden", "Garrote": "rope-dart", "Envenom": "poison-bottle", "ColdBlood": "frozen-body",
    "KidneyShot": "punch", "Assassinate": "hood",
    "Lunge": "thrust", "Feint": "dodge", "EnGarde": "fencer", "Fleche": "running-ninja", "Disarm": "drop-weapon",
    "CoupDeGrace": "pierced-heart",
    # Summoner
    "SummonImp": "imp", "WraithSwarm": "spectre", "SoulLeech": "leeching-worm", "RaiseSkeleton": "raise-skeleton",
    "Haunt": "haunting", "Devour": "jawbone", "BoneArmor": "ribcage", "CallTitan": "giant",
    "RaiseDead": "raise-zombie", "DeathCoil": "spiral-bloom", "Plague": "plague-doctor-profile",
    "GuardianSpirit": "ghost-ally", "AncestralCall": "totem-head", "SpiritStorm": "lightning-storm",
    "SoulHarvest": "scythe", "AncestralWrath": "totem",
    "BoneSpear": "bone-knife", "CorpseExplosion": "explosive-meeting", "BoneWall": "skull-shield", "DeathGrip": "grab",
    "UnholyFrenzy": "evil-hand", "ArmyOfTheDead": "skull-crossed-bones",
    "SpiritBolt": "spark-spirit", "AncestralWard": "feathered-wing", "TotemOfVigor": "totem-mask", "SpiritLink": "linked-rings",
    "Hex": "voodoo-doll", "SpiritWalk": "ghost",
}

# Passives (2026-11-30): class passives (combat + gold / XP / drop luck) and the path passives
PASSIVE_IMAGES = {
    # Warrior
    "IronHide": "breastplate", "TreasureSense": "open-treasure-chest", "BruteForce": "muscle-up", "Vitality": "heart-bottle",
    "QuickStudy": "book-cover", "FortuneSeeker": "clover",
    "Bloodlust": "bleeding-heart", "Fury": "angry-eyes", "Savagery": "saber-tooth", "Wrath": "fire-axe",
    "Stalwart": "metal-plate", "ThickPlate": "chest-armor", "GuardiansOath": "hand-of-god", "Unshakable": "anvil",
    # Cleric
    "HolyLight": "candlebright", "Tithe": "two-coins", "Devotion": "sun-priest", "Warding": "bell-shield",
    "Scholar": "open-book", "Providence": "all-seeing-eye",
    "Benediction": "glowing-hands", "Serenity": "lotus", "Grace": "fairy-wings", "Faith": "candle-holder",
    "Zeal": "heraldic-sun", "Conviction": "law-star", "Sanctity": "cross-flare", "Purity": "water-drop",
    # Mage
    "ArcanePower": "crystal-wand", "Alchemy": "erlenmeyer", "Focus": "crystal-ball", "WardedRobes": "robe",
    "Wisdom": "book-aura", "Gemcutter": "cut-diamond",
    "Kindling": "campfire", "Ignition": "fire-bowl", "Wildfire": "flamed-leaf", "Heatwave": "heat-haze",
    "Permafrost": "snowflake-1", "Frostbite": "frozen-ring", "GlacialFocus": "crystal-growth", "WintersGrasp": "snowman",
    # Ranger
    "SteadyAim": "archery-target", "Scavenger": "swap-bag", "Fletching": "arrowhead", "Camouflage": "oak-leaf",
    "Tracker": "footprint", "KeenEye": "magnifying-glass",
    "BeastLore": "secret-book", "PackLeader": "flat-paw-print", "Bloodhound": "basset-hound-head", "SharedSpirit": "paw-front",
    "WildInstinct": "beast-eye", "EagleEye": "hawk-emblem", "OpeningShot": "target-arrows", "LongRange": "arrow-scope",
    "QuickHands": "hand",
    # Rogue
    "Nimble": "running-shoe", "Pickpocket": "hand-bag", "Lethality": "cloak-dagger", "Fleetfoot": "wingfoot",
    "Streetwise": "domino-mask", "Fence": "gems",
    "Ruthless": "dripping-sword", "FirstBlood": "dagger-rose", "Toxicology": "poison-gas", "ShadowArts": "cowled",
    "Footwork": "footsteps", "Finesse": "piercing-sword", "Tempo": "hourglass", "Poise": "feather",
    # Summoner
    "SpiritBond": "chained-heart", "Tribute": "coins-pile", "Dominion": "crowned-skull", "Vampirism": "vampire-dracula",
    "Occultist": "pentacle", "Medium": "crystal-eye",
    "GravePact": "tombstone", "DarkRitual": "candle-skull", "Ossify": "crossed-bones", "NecroticTouch": "black-hand-shield",
    "AncestralWisdom": "feather-necklace", "SpiritHaste": "wind-slap", "Ethereal": "floating-ghost", "GuidingSpirits": "lantern-flame",
}

# Statuses (2026-11-30): buffs, debuffs, damage over time, crowd control and combo layers
STATUS_IMAGES = {
    "Aegis": "layered-armor", "ArcaneCharge": "magic-palm", "FrostCharge": "snowflake-2", "ArcaneSurge": "crystal-shine", "Bleeding": "droplets",
    "Blessed": "chalice-drops", "Burning": "flamer", "Chilled": "snow-bottle", "Consecrated": "sun-spear",
    "Condemned": "despair", "Cursed": "cursed-star", "DeadEye": "dead-eye", "Emboldened": "biceps",
    "Enraged": "evil-moon", "Evasive": "dodging", "Exposed": "cracked-shield", "Dazed": "knockout", "Fortified": "checked-shield",
    "Frenzied": "lightning-shout", "Frozen": "crystalize", "GuardianAngel": "heart-wings", "Hasted": "run",
    "IronSkin": "armor-vest", "Judged": "justice-star", "LastStand": "rear-aura", "Marked": "human-target",
    "Hunted": "flying-target", "Opened": "broken-heart", "Poisoned": "poison-cloud", "Rallied": "flying-flag",
    "Shadowed": "bottled-shadow", "Shield": "attached-shield", "Snared": "spider-web", "SoulRot": "death-juice",
    "Stunned": "knocked-out-stars", "Sundered": "armor-downgrade", "Taunting": "acoustic-megaphone", "TeamAura": "allied-star",
    "Tracked": "convergence-target", "Unbreakable": "diamond-hard",
    "Reckless": "dice-fire", "Raging": "burning-eye", "Bastioned": "crenulated-shield", "Beacon": "lantern",
    "RighteousFury": "barbed-sun", "Combusting": "fire-dash", "ColdBlood": "brain-freeze", "EnGarde": "dervish-swords",
    "Unholy": "moon-claws", "Savaged": "claws", "AlphaCalled": "top-paw", "FeralBonded": "paw-print",
    "WildCall": "werewolf", "CalledShot": "bullseye", "Nested": "bird-house",
}
