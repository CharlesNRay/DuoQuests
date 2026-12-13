--[[
	Stages (ModuleScript)
	Location: ReplicatedStorage > Shared > Stages

	Describes what a stage contains. Pure and deterministic: the same stage
	number always gives the same enemies, so the server never stores it and the
	party and ghost partner always agree on it.

	  Stages.IsBoss(stage)        true on every BossEvery-th stage
	  Stages.TimeLimit(stage)     seconds allowed to clear the stage
	  Stages.Scale(stage)         enemy health/attack multiplier
	  Stages.Build(stage)         -> { Stage, IsBoss, Scale, Enemies = { {Id, EnemyId, Scale} } }
	  Stages.NewEnemies(stage)    -> enemy combatants ready for Simulation
]]

local Config = require(script.Parent.Config.Stages)
local ZoneConfig = require(script.Parent.Config.Zones)
local StatCalc = require(script.Parent.Combat.StatCalc)
local BossMovesConfig = require(script.Parent.Config.BossMoves)
local AbilityConfig = require(script.Parent.Config.Abilities)

local Stages = {}

function Stages.IsBoss(stage)
	return stage % Config.BossEvery == 0
end

-- The mechanic behind the timer (not a monster ability): at 0 every monster enrages, see Config/Stages.TimeEnrage.
Stages.TimeEnrage = Config.TimeEnrage

-- Seconds the party has to win. Running out of time is a loss, so a fight can
-- never be stalled out (for example a healer outhealing a weak enemy forever).
function Stages.TimeLimit(stage)
	return if Stages.IsBoss(stage) then Config.BossTimeLimit else Config.TimeLimit
end

-- Config.LateGrowth: the compounding extra difficulty at this stage (health x attack gets it squared; Scale gives attack
-- AttackShare of it, HealthMult the rest). Bands = { { From, Rate } }: each rate holds from its From to the next band's.
local function lateFactor(stage)
	local late = Config.LateGrowth
	if not late then
		return 1
	end
	local bands = late.Bands or { { From = late.From, Rate = late.Rate } }
	local factor = 1
	for i, band in ipairs(bands) do
		local stop = if bands[i + 1] then math.min(stage, bands[i + 1].From) else stage
		if stop > band.From then
			factor *= (1 + band.Rate) ^ (stop - band.From)
		end
	end
	return factor
end
Stages.LateFactor = lateFactor

function Stages.Scale(stage)
	local scale = 1 + Config.ScalePerStage * (stage - 1) ^ Config.ScalePower
	for _, tier in ipairs(Config.Tiers or {}) do
		if stage >= tier.From then
			scale *= tier.Mult
		end
	end
	-- past LateGrowth.From every stage is Rate harder on top (compounding). The power curve alone flattens late (stage 150
	-- is only ~1% harder than 149), so any power spike turned into dozens of free stages (BALANCE.md "Late game runaway").
	local late = Config.LateGrowth
	if late then
		scale *= lateFactor(stage) ^ (late.AttackShare or 1) -- the rest goes to health (Stages.HealthMult)
	end
	local ease = Config.EarlyEase
	if ease and stage >= ease.From and stage < ease.To then
		local t = (stage - ease.From) / (ease.To - ease.From) -- 0 at From, 1 at To
		scale *= ease.Mult + (1 - ease.Mult) * t
	end
	return scale * (Config.PartyScale or 1)
end

-- Enemy HEALTH can grow on a steeper curve than attack (Config.HealthScalePower). Pairs that never die (a tank and a
-- healer) only race the clock, so health is what slows them; squishy pairs are not crushed by harder hits.
-- Returns the extra health factor on top of Stages.Scale (1 when HealthScalePower is not set).
function Stages.HealthExtra(stage)
	local power = Config.HealthScalePower
	if power == nil or power == Config.ScalePower then
		return 1
	end
	local steps = stage - 1
	return (1 + Config.ScalePerStage * steps ^ power) / (1 + Config.ScalePerStage * steps ^ Config.ScalePower)
end

-- Ordinary (non-boss) enemies get extra health only, so fights last long enough to watch (about 10-16 s) without hitting harder.
-- Both kinds also get Stages.HealthExtra.
function Stages.HealthMult(stage)
	local ramp = Config.NormalHealth
	local fight = (Config.FightLength and Config.FightLength.Health) or 1
	local late = Config.LateGrowth
	if late and late.AttackShare then
		-- health gets the part of the late growth that attack does not (see Stages.Scale)
		fight *= lateFactor(stage) ^ (2 * (1 - late.AttackShare))
	end
	if not ramp or Stages.IsBoss(stage) then
		return Stages.HealthExtra(stage) * fight
	end
	return (1 + (ramp.Max - 1) * math.clamp((stage - ramp.From) / ramp.Span, 0, 1)) * Stages.HealthExtra(stage) * fight
end

-- The scale hero Defense is measured against: Stages.Scale with all of the late growth (attack gets only AttackShare of it)
function Stages.DefenseScale(stage)
	local scale = Stages.Scale(stage)
	local late = Config.LateGrowth
	if late and late.AttackShare then
		scale *= lateFactor(stage) ^ (1 - late.AttackShare)
	end
	return scale
end

-- Stage monsters hit this much (Config.FightLength.Attack; 1 when not set)
function Stages.AttackMult()
	return (Config.FightLength and Config.FightLength.Attack) or 1
end

-- Interruptible boss moves for a boss stage (Config/BossMoves): ability slots with a Def copy scaled to the stage band
-- (Power on damage, ward size and stun time; Telegraph = wind-up). Empty before the first band.
local function scaledMove(id, band, stage)
	local def = table.clone(AbilityConfig[id])
	def.Telegraph = band.Telegraph
	def.Effects = {}
	for _, effect in ipairs(AbilityConfig[id].Effects) do
		local copy = table.clone(effect)
		if copy.Multiplier then
			copy.Multiplier *= band.Power
		end
		if copy.PercentMaxHealth then
			copy.PercentMaxHealth *= band.Power
		end
		if copy.Status == "Stunned" and copy.Duration then
			copy.Duration *= band.Power
		end
		if copy.Type == "Summon" then
			-- the zone's own monsters; fewer of them while the band is weak
			local pool = Config.ZonePools[((stage - 1) // Config.BossEvery) % #Config.ZonePools + 1] or Config.EnemyPool
			copy.EnemyId = pool[1]
			copy.Count = math.max(1, math.floor((copy.Count or 1) * band.Power + 0.5))
		end
		table.insert(def.Effects, copy)
	end
	return def
end
function Stages.BossMoves(stage)
	local band = nil
	for _, b in ipairs(BossMovesConfig.Bands) do
		if stage >= b.From and (b.To == nil or stage <= b.To) then
			band = b
		end
	end
	if band == nil then
		return {}
	end
	local moves = BossMovesConfig.Moves
	local first = (stage // Config.BossEvery) % #moves + 1
	local slots = {}
	for i = 1, band.Count do
		local id = if band.To ~= nil and BossMovesConfig.Lesson then BossMovesConfig.Lesson else moves[(first + i - 2) % #moves + 1]
		local timer = BossMovesConfig.FirstAt + (i - 1) * BossMovesConfig.SecondOffset
		table.insert(slots, { Id = id, Level = 1, Timer = math.max(timer, band.Telegraph + 1), Def = scaledMove(id, band, stage) })
	end
	return slots
end

function Stages.Build(stage)
	assert(type(stage) == "number" and stage >= 1 and stage == math.floor(stage), "Stage must be a whole number >= 1")
	local scale = Stages.Scale(stage)
	local enemies = {}

	if Stages.IsBoss(stage) then
		local bossNumber = stage // Config.BossEvery
		local bossFight = Config.BossFightLength or { Health = 1, Attack = 1 }
		local enemyId = Config.BossPool[(bossNumber - 1) % #Config.BossPool + 1]
		-- a zone can name its own boss (Config/Zones Boss: Slime Meadows has the Rainbow Slime)
		local zone = ZoneConfig[(bossNumber - 1) % #ZoneConfig + 1]
		if zone and zone.Boss then
			enemyId = zone.Boss
		end
		table.insert(enemies, { Id = "e1", EnemyId = enemyId, Scale = scale * (Config.BossScaleMult or 1) * (if bossNumber == 1 then Config.FirstBossMult or 1 else 1), HealthMult = Stages.HealthMult(stage) * bossFight.Health, AttackMult = Stages.AttackMult() * bossFight.Attack, Moves = Stages.BossMoves(stage) })
	else
		local count = math.min(Config.MaxEnemies, 1 + (stage - 1) // 2)
		for index = 1, count do
			local pool = Config.ZonePools[((stage - 1) // Config.BossEvery) % #Config.ZonePools + 1] or Config.EnemyPool
			local enemyId = pool[(stage + index) % #pool + 1]
			table.insert(enemies, { Id = "e" .. index, EnemyId = enemyId, Scale = scale, HealthMult = Stages.HealthMult(stage) })
		end
	end

	return { Stage = stage, IsBoss = Stages.IsBoss(stage), Scale = scale, Enemies = enemies }
end

-- mult (optional): extra health and attack factor for this fight (season mechanic Tides: a rising zone)
function Stages.NewEnemies(stage, mult)
	mult = mult or 1
	local built = Stages.Build(stage)
	local enemies = {}
	local loop = (math.max(1, stage) - 1) // (Config.BossEvery * #ZoneConfig) + 1
	local corrupt = if loop > 1 then loop else nil
	for _, entry in ipairs(built.Enemies) do
		local enemy = StatCalc.NewEnemy(entry.Id, entry.EnemyId, entry.Scale, (entry.HealthMult or 1) * mult, (entry.AttackMult or Stages.AttackMult()) * mult, entry.Moves)
		enemy.DefenseScale = entry.Scale * Stages.DefenseScale(stage) / Stages.Scale(stage)
		enemy.HealthWear = if mult ~= 1 then mult else nil -- its adds share the health factor (Simulation Summon)
		enemy.Corrupt = corrupt -- past the authored zones: the loop number (the client tints the monster, Zones.Corruption)
		table.insert(enemies, enemy)
	end
	return enemies
end

return Stages
