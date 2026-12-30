local m = {
	Consumables = require("./Consumables"),
	Zones = require("./Zones"), ZoneConfig = require("./Config/Zones"), Enemies = require("./Config/Enemies"),
	StageRunner = require("./StageRunner"), Stages = require("./Stages"), Abilities = require("./Config/Abilities"),
	Classes = require("./Config/Classes"), ProfileTemplate = require("./ProfileTemplate"), Skills = require("./Skills"),
	Statuses = require("./Config/Statuses"), Party = require("./Party"),
	Pets = require("./Pets"), PetConfig = require("./Config/Pets"), Progression = require("./Progression"), StatCalc = require("./Combat/StatCalc"),
	Entity = require("./Combat/Entity"), Simulation = require("./Combat/Simulation"), Passives = require("./Passives"), Ultimates = require("./Ultimates"),
	Economy = require("./Economy"), PassiveConfig = require("./Config/Passives"), UltimateConfig = require("./Config/Ultimates"),
	AbilityStats = require("./Combat/AbilityStats"), Rarities = require("./Config/Rarities"), EconomyConfig = require("./Config/Economy"),
}
m.FightStats = require("./FightStats")
m.SkillProgress = require("./SkillProgress") m.SkillConfig = require("./Config/SkillProgress")
m.StageConfig = m.StageConfig or require("./Config/Stages")
require("./PresentationTests")(m)
require("./PetTests")(m)
require("./PassiveUltimateTests")(m)
require("./SkillStatsTests")(m)
m.Leaderboards = require("./Leaderboards") m.SeasonPoints = require("./SeasonPoints") m.Quests = m.Quests or require("./Quests")
require("./LeaderboardTests")(m)
m.World = require("./World") m.Hero = require("./Hero") m.Gear = require("./Gear") m.GearConfig = require("./Config/Gear") m.Daily = require("./Daily")
require("./GearDailyTests")(m)
m.Subclasses = require("./Subclasses") m.SubclassConfig = require("./Config/Subclasses")
require("./SubclassTests")(m)
require("./CompanionTests")(m)
m.Mercenaries = require("./Mercenaries") m.MercConfig = require("./Config/Mercenaries") m.Gear = m.Gear or require("./Gear") m.StatCalc = m.StatCalc or require("./Combat/StatCalc") m.DataSafety = m.DataSafety or require("./Util/DataSafety") m.Bonds = m.Bonds or require("./Bonds") m.Party = m.Party or require("./Party")
require("./MercenaryTests")(m)
m.PetGear = m.PetGear or require("./PetGear") m.Runes = m.Runes or require("./Runes") m.Market = m.Market or require("./Market")
require("./ShopRulesTests")(m)
require("./BossTests")(m)

m.Wishing = require("./Wishing") m.Abilities = require("./Config/Abilities")
require("./WishingTests")(m)

m.Bosses = require("./Bosses") m.BossConfig = require("./Config/Bosses") m.SharedTotal = require("./Util/SharedTotal")
require("./BossEventTests")(m)

m.Quests = require("./Quests") m.QuestConfig = require("./Config/Quests")
require("./QuestTests")(m)

m.SkillUnlocks = require("./SkillUnlocks") m.Subclasses = m.Subclasses or require("./Subclasses") m.Classes = m.Classes or require("./Config/Classes")
require("./SkillProgressTests")(m)

m.Premium = require("./Premium") m.PremiumConfig = require("./Config/Premium") m.Characters = require("./Characters") m.SeasonRollover = require("./SeasonRollover")
require("./PremiumTests")(m)

m.SeasonRewards = require("./SeasonRewards") m.SeasonRewardsConfig = require("./Config/SeasonRewards")
require("./SeasonRewardsTests")(m)
m.SeasonHistogram = require("./SeasonHistogram") m.SeasonClock = require("./SeasonClock") m.SeasonRollover = require("./SeasonRollover") m.Characters = require("./Characters") m.DataSafety = m.DataSafety or require("./Util/DataSafety")
require("./SeasonRolloverTests")(m)

m.Cosmetics = require("./Cosmetics") m.CosmeticsConfig = require("./Config/Cosmetics")
require("./CosmeticsTests")(m)

m.ConsumableConfig = require("./Config/Consumables") m.Codes = require("./Codes")
m.CodeList = require("./CodeList")
require("./CodesTests")(m)

m.ClassWeapons = require("./ClassWeapons") m.Character = require("./Character") m.CharacterConfig = require("./Config/Character")
require("./CharacterTests")(m)
m.Characters = require("./Characters")
require("./CharactersTests")(m)

require("./EquipBestTests")(m)

m.SkillEffects = require("./Config/SkillEffects") m.UltimateConfig2 = nil
m.UltimateConfig = require("./Config/Ultimates") m.Statuses = require("./Config/Statuses") m.Classes = require("./Config/Classes") m.Abilities = require("./Config/Abilities")
m.Effects = m.SkillEffects
require("./SkillEffectsTests")(m)

m.Simulation = require("./Combat/Simulation") m.StatCalc = require("./Combat/StatCalc") m.StageRunner = require("./StageRunner")
m.PassiveConfig = require("./Config/Passives") m.SubclassConfig = require("./Config/Subclasses") m.Subclasses = require("./Subclasses") m.Ultimates = require("./Ultimates")
m.PetConfig = require("./Config/Pets") m.SeasonRewardsConfig = require("./Config/SeasonRewards")
require("./NewClassTests")(m)

m.Minions = require("./Config/Minions")
require("./SummonerTests")(m)
require("./FightStatsTests")(m)
m.StageConfig = require("./Config/Stages")
require("./MonsterTests")(m)
m.GuildWish = require("./GuildWish") m.ProfileTemplate = m.ProfileTemplate m.Guilds = require("./Guilds") m.Bosses = require("./Bosses") m.Quests = require("./Quests")
require("./GuildTests")(m)
m.Statuses = m.Statuses or require("./Config/Statuses")
require("./DotTests")(m)
m.Power = require("./Power")
require("./PowerTests")(m)
m.Abilities = require("./Config/Abilities") m.Enemies = require("./Config/Enemies") m.GearConfig = require("./Config/Gear") m.Gear = require("./Gear") m.Entity = m.Entity or require("./Combat/Entity")
require("./RowTests")(m)

m.Tutorial = require("./Tutorial")
require("./TutorialTests")(m)

m.Activities = require("./Activities")
require("./ActivitiesTests")(m)
m.DungeonRun = require("./DungeonRun")
require("./DungeonRunTests")(m)
m.Weapon = require("./Weapon") m.Progression = m.Progression or require("./Progression") m.Consumables = m.Consumables or require("./Consumables") m.GearConfig = m.GearConfig or require("./Config/Gear") m.Gear = m.Gear or require("./Gear") m.ProfileTemplate = m.ProfileTemplate or require("./ProfileTemplate")
require("./WeaponTests")(m)
m.Market = require("./Market")
require("./MarketTests")(m)
m.Passes = require("./Passes") m.TableUtil = require("./Util/TableUtil")
require("./PassTests")(m)
m.StageRewards = require("./StageRewards")
require("./StageRewardsTests")(m)
m.PetGear = require("./PetGear")
require("./PetGearTests")(m)
m.Gifts = require("./Gifts")
require("./GiftTests")(m)
m.Runes = require("./Runes") m.RunesConfig = require("./Config/Runes")
require("./RuneTests")(m)
m.Progression = m.Progression or require("./Progression")
require("./GearPityTests")(m)
require("./SkillIdTests")(m)
m.BossMovesConfig = require("./Config/BossMoves")
require("./InterruptTests")(m)
m.RemoteArgs = require("./Util/RemoteArgs") m.Consumables = m.Consumables or require("./Consumables") m.ProfileTemplate = m.ProfileTemplate or require("./ProfileTemplate")
require("./RemoteArgsTests")(m)
m.Errands = require("./Errands") m.ErrandConfig = require("./Config/Errands") m.World = m.World or require("./World")
require("./ErrandTests")(m)
m.Talents = require("./Talents") m.TalentConfig = require("./Config/Talents") m.TalentTrees = require("./Config/TalentTrees") m.SkillBoost = require("./Combat/SkillBoost") m.IconLooks = require("./Config/IconLooks") m.Subclasses = m.Subclasses or require("./Subclasses") m.Skills = m.Skills or require("./Skills") m.Abilities = m.Abilities or require("./Config/Abilities") m.Power = m.Power or require("./Power") m.Party = m.Party or require("./Party")
m.StageRunner = m.StageRunner or require("./StageRunner")
require("./TalentTests")(m)
m.Paragon = require("./Paragon")
require("./ParagonTests")(m)
m.Fishing = require("./Fishing") m.FishingConfig = require("./Config/Fishing") m.TrainingDummy = require("./TrainingDummy") m.TownLeisure = require("./TownLeisure") m.World = m.World or require("./World") m.Pets = m.Pets or require("./Pets") m.PetConfig = m.PetConfig or require("./Config/Pets")
m.Sparring = require("./Sparring")
require("./TownActivityTests")(m)
m.DataSafety = require("./Util/DataSafety") m.Progression = m.Progression or require("./Progression") m.StageRewards = m.StageRewards or require("./StageRewards") m.Runes = m.Runes or require("./Runes") m.Daily = m.Daily or require("./Daily")
m.Guilds = m.Guilds or require("./Guilds") m.Party = m.Party or require("./Party")
require("./SaveSafetyTests")(m)
m.PlaytestLog = require("./PlaytestLog")
require("./PlaytestLogTests")(m)
m.DataServiceSim = require("./DataServiceSim") m.ProfileTemplate = m.ProfileTemplate or require("./ProfileTemplate") m.Gear = m.Gear or require("./Gear") m.Talents = m.Talents or require("./Talents")
require("./DataServiceTests")(m)
m.IconLooks = require("./Config/IconLooks") m.StatusText = require("./StatusText") m.ConsumableConfig = require("./Config/Consumables") m.Statuses = m.Statuses or require("./Config/Statuses") m.TalentConfig = m.TalentConfig or require("./Config/Talents") m.RunesConfig = m.RunesConfig or require("./Config/Runes")
require("./IconStatusTests")(m)
m.Bestiary = require("./Bestiary") m.BestiaryConfig = require("./Config/Bestiary") m.ClassMastery = require("./ClassMastery") m.MasteryConfig = require("./Config/ClassMastery") m.ProfileTemplate = m.ProfileTemplate or require("./ProfileTemplate") m.Progression = m.Progression or require("./Progression") m.StageRunner = m.StageRunner or require("./StageRunner") m.DataSafety = m.DataSafety or require("./Util/DataSafety")
require("./BestiaryMasteryTests")(m)

m.Bonds = require("./Bonds") m.BondsConfig = require("./Config/Bonds") m.Party = m.Party or require("./Party") m.SeasonClock = m.SeasonClock or require("./SeasonClock") m.Bosses = m.Bosses or require("./Bosses") m.SeasonRewards = m.SeasonRewards or require("./SeasonRewards") m.Cosmetics = m.Cosmetics or require("./Cosmetics")
require("./BondsTests")(m)

m.Tides = require("./Tides") m.TidesConfig = require("./Config/Tides") m.Seasons = require("./Config/Seasons") m.Zones = m.Zones or require("./Zones") m.ZoneConfig = require("./Config/Zones") m.Stages = m.Stages or require("./Stages") m.Progression = m.Progression or require("./Progression") m.ProfileTemplate = m.ProfileTemplate or require("./ProfileTemplate")
m.TideMatch = require("./Combat/TideMatch")
require("./TidesTests")(m)

m.Skills = m.Skills or require("./Skills") m.Passives = m.Passives or require("./Passives") m.Economy = m.Economy or require("./Economy") m.Abilities = m.Abilities or require("./Config/Abilities") m.PassiveConfig = m.PassiveConfig or require("./Config/Passives") m.PathContent = require("./Config/PathContent") m.Statuses = m.Statuses or require("./Config/Statuses")
require("./PathSplitTests")(m)

m.PartyServiceSim = require("./PartyServiceSim") m.Characters = m.Characters or require("./Characters")
require("./PartyServiceTests")(m)

m.GuildServiceSim = require("./GuildServiceSim") m.SeasonResultsServiceSim = require("./SeasonResultsServiceSim") m.DataStoresConfig = require("./Config/DataStores") m.SeasonClock = m.SeasonClock or require("./SeasonClock")
require("./GuildServiceTests")(m)

m.EarlyAccess = require("./EarlyAccess") m.Quests = m.Quests or require("./Quests")
require("./EarlyAccessTests")(m)
