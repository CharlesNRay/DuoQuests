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
    "Mend": "heart-plus", "PrayerOfHealing": "prayer", "HolyWard": "barrier", "CleansingLight": "candle-light",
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
    "ColdSnap": "snowing", "Shatter": "shatter",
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
