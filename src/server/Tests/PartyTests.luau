--[[
	PartyTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > PartyTests

	Not run automatically. In Studio's Command Bar (View > Command Bar), run:

	  require(game.ServerScriptService.Server.Tests.PartyTests)()
]]

local function loadModules(override)
	if override then
		return override
	end
	local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	return {
		ProfileTemplate = require(Shared.ProfileTemplate),
		Party = require(Shared.Party),
		Offline = require(Shared.Offline),
		Progression = require(Shared.Progression),
		OfflineConfig = require(Shared.Config.Offline),
		Gear = require(Shared.Gear),
		StageRewards = require(Shared.StageRewards),
	}
end

return function(modulesOverride)
	local m = loadModules(modulesOverride)
	local ProfileTemplate, Party, Offline, Progression = m.ProfileTemplate, m.Party, m.Offline, m.Progression
	local OfflineConfig = m.OfflineConfig
	local warnFn = warn or print

	local passed, failed = 0, 0
	local function check(name, condition)
		if condition then
			passed += 1
			print("  PASS  " .. name)
		else
			failed += 1
			warnFn("  FAIL  " .. name)
		end
	end

	print("Running PartyTests...")

	local H = 3600
	local WARRIOR_ID, CLERIC_ID = 1001, 1002

	local function newPlayers()
		local warrior, cleric = ProfileTemplate.New(), ProfileTemplate.New()
		cleric.Season.ClassId = "Cleric"
		return warrior, cleric
	end

	-- A party with both snapshots saved, as after both have logged out once.
	local function newParty(warrior, cleric, now)
		local party = Party.New("party1", 1, WARRIOR_ID, CLERIC_ID, now or 1000)
		Party.RefreshSnapshot(party, WARRIOR_ID, "Warrior", warrior, now or 1000)
		Party.RefreshSnapshot(party, CLERIC_ID, "Cleric", cleric, now or 1000)
		return party
	end

	-- Offline tiers -----------------------------------------------------------
	local function near(a, b)
		return math.abs(a - b) < 0.01
	end
	check("Under the minimum there is nothing to estimate", Offline.EffectiveSeconds(0) == 0)
	check("First 12 hours pay 25%", near(Offline.EffectiveSeconds(6 * H), 1.5 * H) and near(Offline.EffectiveSeconds(12 * H), 3 * H))
	check("12-24 hours pay 12%", near(Offline.EffectiveSeconds(24 * H), 3 * H + 0.12 * 12 * H))
	check("24-72 hours pay 6%", near(Offline.EffectiveSeconds(72 * H), 3 * H + 0.12 * 12 * H + 0.06 * 48 * H))
	check("After 72 hours it still earns", Offline.EffectiveSeconds(150 * H) > Offline.EffectiveSeconds(72 * H))
	check("Nothing more after 7 days", near(Offline.EffectiveSeconds(30 * 24 * H), Offline.EffectiveSeconds(7 * 24 * H)) and Offline.EffectiveSeconds(7 * 24 * H) > Offline.EffectiveSeconds(6 * 24 * H))
	check("Every extra hour earns less than the one before", (Offline.EffectiveSeconds(13 * H) - Offline.EffectiveSeconds(12 * H)) < (Offline.EffectiveSeconds(12 * H) - Offline.EffectiveSeconds(11 * H)) and (Offline.EffectiveSeconds(100 * H) - Offline.EffectiveSeconds(99 * H)) < (Offline.EffectiveSeconds(30 * H) - Offline.EffectiveSeconds(29 * H)))

	-- Snapshots and the ghost loadout ----------------------------------------
	local warrior, cleric = newPlayers()
	warrior.Season.OwnedAbilities.ShieldWall = true
	local party = newParty(warrior, cleric)
	local snap = party.Snapshots[tostring(WARRIOR_ID)]
	check("A snapshot copies class, level, slots and starts with the player's loadout", snap.ClassId == "Warrior" and snap.Level == 1 and #snap.SlotLevels == 4 and snap.GhostLoadout[1] == warrior.Season.Loadouts.Warrior[1] and snap.Owned.ShieldWall == true)
	check("The snapshot is independent of the profile", (function()
		warrior.Season.SlotLevels.Warrior[1] = 9
		return snap.SlotLevels[1] == 1
	end)())
	warrior.Season.SlotLevels.Warrior[1] = 1

	local newLoadout = { "ShieldWall", "Taunt", "IronSkin", "ShieldBash" }
	check("The partner can set the owner's ghost loadout", Party.SetGhostLoadout(party, CLERIC_ID, WARRIOR_ID, newLoadout, 2000) and snap.GhostLoadout[1] == "ShieldWall")
	check("The owner's own live loadout is untouched", warrior.Season.Loadouts.Warrior[1] ~= "ShieldWall")
	check("The owner can set it too", Party.SetGhostLoadout(party, WARRIOR_ID, WARRIOR_ID, { "Taunt", "IronSkin", "ShieldBash", "Whirlwind" }, 2001))
	Party.SetGhostLoadout(party, CLERIC_ID, WARRIOR_ID, newLoadout, 2002)
	check("A stranger cannot edit", select(2, Party.SetGhostLoadout(party, 555, WARRIOR_ID, newLoadout, 2003)) == "NotMember")
	check("Unowned skills are rejected", select(2, Party.SetGhostLoadout(party, CLERIC_ID, WARRIOR_ID, { "LastStand", "Taunt", "IronSkin", "ShieldBash" }, 2004)) == "NotOwned")
	check("Duplicates and other classes' skills are rejected", select(2, Party.SetGhostLoadout(party, CLERIC_ID, WARRIOR_ID, { "Taunt", "Taunt", "IronSkin", "ShieldBash" }, 2005)) == "Duplicate" and select(2, Party.SetGhostLoadout(party, CLERIC_ID, WARRIOR_ID, { "Heal", "Taunt", "IronSkin", "ShieldBash" }, 2006)) == "WrongClass")
	check("A partial loadout is rejected", select(2, Party.SetGhostLoadout(party, CLERIC_ID, WARRIOR_ID, { "Taunt", "IronSkin" }, 2007)) == "NeedFullLoadout")
	check("Edits are logged with who made them", #snap.History == 3 and snap.History[#snap.History].By == CLERIC_ID)
	check("The owner can revert the last change in one step", Party.RevertGhostLoadout(party, WARRIOR_ID) and snap.GhostLoadout[1] == "Taunt" and #snap.History == 2)
	check("Nothing to revert once the history is empty", (function()
		Party.RevertGhostLoadout(party, WARRIOR_ID)
		Party.RevertGhostLoadout(party, WARRIOR_ID)
		return select(2, Party.RevertGhostLoadout(party, WARRIOR_ID)) == "NothingToRevert"
	end)())
	Party.SetGhostLoadout(party, CLERIC_ID, WARRIOR_ID, newLoadout, 2100)
	Party.RefreshSnapshot(party, WARRIOR_ID, "Warrior", warrior, 2200)
	check("Refreshing the snapshot keeps the partner-edited ghost loadout", party.Snapshots[tostring(WARRIOR_ID)].GhostLoadout[1] == "ShieldWall")
	warrior.Season.OwnedAbilities.ShieldWall = nil
	Party.RefreshSnapshot(party, WARRIOR_ID, "Warrior", warrior, 2300)
	check("A ghost loadout that is no longer valid falls back to the live loadout", party.Snapshots[tostring(WARRIOR_ID)].GhostLoadout[1] == warrior.Season.Loadouts.Warrior[1])
	for i = 1, 8 do
		Party.SetGhostLoadout(party, CLERIC_ID, WARRIOR_ID, if i % 2 == 0 then { "Taunt", "IronSkin", "ShieldBash", "Whirlwind" } else { "IronSkin", "Taunt", "ShieldBash", "Whirlwind" }, 2400 + i)
	end
	check("History keeps only the latest few changes", #party.Snapshots[tostring(WARRIOR_ID)].History == Party.HISTORY_LIMIT)

	-- Shared stage: partner progress ----------------------------------------------
	warrior, cleric = newPlayers()
	-- level 4: since 2026-12-15 (harder early stages) a level-1 pair can lose one of stages 1-6, and a loss pays the online
	-- player alone; this test is about sharing the frontier rewards, not about balance
	warrior.Season.Level, cleric.Season.Level = 4, 4
	party = newParty(warrior, cleric)
	local gold0 = cleric.Season.Currencies.Gold
	local won = 0
	for seed = 1, 6 do
		local outcome = Party.OnlineTick(party, { { UserId = WARRIOR_ID, Name = "Warrior", Profile = warrior } }, seed, 1100 + seed)
		if outcome.Won then
			won += 1
		end
	end
	check("An online player with the partner's ghost clears stages", won >= 3 and party.Frontier > 3)
	check("The online player is paid for each clear", warrior.Season.HighestStage == party.Frontier and warrior.Season.Currencies.Gold > 0)
	check("The offline partner's profile does not change by itself", cleric.Season.HighestStage == 1 and cleric.Season.Currencies.Gold == gold0)
	local frontierBefore = party.Frontier
	local result = Party.Claim(party, CLERIC_ID, cleric)
	check("On login the partner is credited for every stage cleared", result.CatchUp.Stages == frontierBefore - 1 and cleric.Season.HighestStage == frontierBefore)
	check("The partner earned gold, XP and shards for those stages", result.CatchUp.Gold > 0 and result.CatchUp.XP > 0 and result.CatchUp.Shards > 0 and cleric.Season.Currencies.Gold == result.CatchUp.Gold)
	check("The partner got the same frontier rewards the player did", cleric.Season.Currencies.Shards == warrior.Season.Currencies.Shards)
	local again = Party.Claim(party, CLERIC_ID, cleric)
	check("Claiming twice pays nothing more", again.CatchUp.Stages == 0 and again.Afk == nil)

	-- Both online
	local weakW, weakC = newPlayers()
	local pair = newParty(weakW, weakC)
	local out2 = Party.OnlineTick(pair, { { UserId = WARRIOR_ID, Name = "Warrior", Profile = weakW }, { UserId = CLERIC_ID, Name = "Cleric", Profile = weakC } }, 4, 1500)
	check("Both online: both are paid", out2.Won and weakW.Season.Currencies.Gold > 0 and weakC.Season.Currencies.Gold == weakW.Season.Currencies.Gold)

	-- Losing and nobody online
	local strongParty = newParty(newPlayers())
	strongParty.Stage, strongParty.Frontier = 90, 90
	local frail = ProfileTemplate.New()
	local lossOutcome = Party.OnlineTick(strongParty, { { UserId = WARRIOR_ID, Name = "Warrior", Profile = frail } }, 3, 1200)
	check("A loss steps the party back and keeps the frontier", not lossOutcome.Won and strongParty.Stage == 89 and strongParty.Frontier == 90)
	local before = strongParty.Stage
	local none, reason = Party.OnlineTick(strongParty, {}, 3, 1300)
	check("Both offline: the party never advances", none == nil and reason == "NoneOnline" and strongParty.Stage == before and strongParty.Frontier == 90)

	-- AFK ---------------------------------------------------------------------------
	warrior, cleric = newPlayers()
	party = newParty(warrior, cleric, 10000)
	party.Stage, party.Frontier = 20, 20
	warrior.Season.HighestStage, cleric.Season.HighestStage = 20, 20
	Party.RefreshSnapshot(party, WARRIOR_ID, "Warrior", warrior, 10000)
	Party.RefreshSnapshot(party, CLERIC_ID, "Cleric", cleric, 10000)
	local estimate = Party.OpenSession(party, 1, WARRIOR_ID, "Warrior", warrior, false, 10000 + 10 * H)
	check("Logging in after a both-offline gap queues AFK gains for BOTH members", estimate ~= nil and party.Pending[tostring(WARRIOR_ID)] ~= nil and party.Pending[tostring(CLERIC_ID)] ~= nil)
	check("AFK never moves the frontier", party.Frontier == 20 and warrior.Season.HighestStage == 20)
	check("The party farms a stage it can actually clear", estimate.Stage <= 20 and estimate.Stage >= 1 and party.Stage == estimate.Stage)

	local afkClaim = Party.Claim(party, WARRIOR_ID, warrior)
	check("The member claims their AFK gains at login", afkClaim.Afk ~= nil and afkClaim.Afk.Gold > 0 and afkClaim.Afk.XP > 0 and warrior.Season.Currencies.Gold >= afkClaim.Afk.Gold)
	check("A second claim pays no AFK", Party.Claim(party, WARRIOR_ID, warrior).Afk == nil)
	local partnerClaim = Party.Claim(party, CLERIC_ID, cleric)
	check("The partner can still claim the same gap's gains later", partnerClaim.Afk ~= nil and partnerClaim.Afk.Gold > 0)

	-- AFK is a reduced rate compared with playing live at the same stage.
	local liveW, liveC = newPlayers()
	local snapW = Party.MakeSnapshot(liveW, WARRIOR_ID, "Warrior", nil, 0)
	snapW.Frontier = 1
	local members = {
		{ Id = "1001", Name = "Warrior", Snapshot = snapW },
		{ Id = "1002", Name = "Cleric", Snapshot = Party.MakeSnapshot(liveC, CLERIC_ID, "Cleric", nil, 0) },
	}
	local est12 = Offline.Estimate(members, 5, 12 * H)
	local liveFights = (12 * H) / (est12.FightSeconds + OfflineConfig.Intermission)
	local livePerClear = Progression.ClearRewards(est12.Stage, true).Gold
	local ratio = est12.Rewards["1001"].Gold / (liveFights * livePerClear)
	check("12 hours offline pays about 25% of playing live", ratio > 0.23 and ratio < 0.27)
	local est200 = Offline.Estimate(members, 5, 200 * H)
	check("Longer gaps pay more (up to the 7 day cap)", est200.Rewards["1001"].XP > est12.Rewards["1001"].XP)
	check("But much less than live play would", est200.Rewards["1001"].Gold < 200 * H / (est12.FightSeconds + OfflineConfig.Intermission) * livePerClear * 0.2)
	check("Gaps under the minimum are ignored", Offline.Estimate(members, 5, 30) == nil)

	-- The farm stage steps down to what the party can clear.
	local farmStage = Offline.FindFarmStage(members, 90)
	check("A weak party's AFK stage is below the stage it was on", farmStage < 90 and farmStage >= 1)

	-- Partner online: no AFK gap is counted.
	local p3w, p3c = newPlayers()
	local p3 = newParty(p3w, p3c, 50000)
	local none3 = Party.OpenSession(p3, 1, WARRIOR_ID, "Warrior", p3w, true, 50000 + 10 * H)
	check("No AFK gap when the partner is online", none3 == nil and next(p3.Pending) == nil)
	check("Opening a session restarts the inactivity clock", p3.LastActiveAt == 50000 + 10 * H)
	Party.CloseSession(p3, WARRIOR_ID, "Warrior", p3w, 60000)
	check("Closing a session saves the snapshot and marks the time", p3.LastActiveAt == 60000 and p3.Snapshots[tostring(WARRIOR_ID)].SavedAt == 60000)

	-- A partner who has never logged in cannot farm AFK yet.
	local solo = Party.New("solo", 1, WARRIOR_ID, CLERIC_ID, 100)
	local soloW = ProfileTemplate.New()
	check("Without a partner snapshot there is no AFK", Party.OpenSession(solo, 1, WARRIOR_ID, "Warrior", soloW, false, 100 + 5 * H) == nil)

	-- A solo player (a party of one, companions in the other seats) earns while away too.
	local alone = Party.NewOpen("alone", 1, WARRIOR_ID, 100, 1)
	local aloneP = ProfileTemplate.New()
	aloneP.Season.ClassId = "Warrior"
	Party.SyncCompanions(alone, aloneP, 100)
	check("A solo player's first login has no AFK (no snapshot yet)", Party.OpenSession(alone, 1, WARRIOR_ID, "Solo", aloneP, false, 100) == nil)
	Party.CloseSession(alone, WARRIOR_ID, "Solo", aloneP, 200)
	local soloEst = Party.OpenSession(alone, 1, WARRIOR_ID, "Solo", aloneP, false, 200 + 5 * H)
	local soloPending = alone.Pending[tostring(WARRIOR_ID)]
	check("A solo player earns AFK gold and XP while away", soloEst ~= nil and soloPending ~= nil and soloPending.Gold > 0 and soloPending.XP > 0 and soloPending.Fights > 0)
	local soloClaim = Party.Claim(alone, WARRIOR_ID, aloneP)
	check("The solo AFK gains are paid at login", soloClaim.Afk ~= nil and soloClaim.Afk.Gold == soloPending.Gold and alone.Pending[tostring(WARRIOR_ID)] == nil)

	-- companions spend their owner's talent points by their own role (a talented player tank outlasted them before)
	aloneP.Season.Level = 41
	local comps = Party.SyncCompanions(alone, aloneP, 300)
	local function modOf(companion, stat)
		local total = 0
		for _, mod in ipairs(companion.CollectionMods or {}) do
			if mod.Stat == stat then
				total += mod.Value
			end
		end
		return total
	end
	local mage, healer = nil, nil
	for _, c in ipairs(comps) do
		if c.ClassId == "Cleric" then healer = c end
		if c.ClassId == "Mage" then mage = c end
	end
	-- (2026-12-03 class talent trees: 12 points at level 41, spent in each companion's own class tree)
	check("Companions get their owner's talent points", healer ~= nil and modOf(healer, "HealingDealt") > 0 and mage ~= nil and modOf(mage, "MagicalDamageDealt") > 0)

	-- Season reset
	local sp = newParty(newPlayers())
	sp.Stage, sp.Frontier = 40, 40
	sp.Pending[tostring(WARRIOR_ID)] = { Gold = 5, Bonds = { ["c:Mira"] = 3 } }
	sp.Farm = true -- replaying an old stage when the season ends
	check("A new season keeps the party's stage and pending rewards (heroes stay forever)", Party.EnsureSeason(sp, 2) and sp.Stage == 40 and sp.Frontier == 40 and sp.Pending[tostring(WARRIOR_ID)].Gold == 5 and sp.PartyId == "party1" and #sp.Members == 2)
	check("...only last season's bond XP waiting to be paid goes", sp.Pending[tostring(WARRIOR_ID)].Bonds == nil and sp.Farm == true)
	check("The same season is left alone", not Party.EnsureSeason(sp, 2))
	sp.Stage, sp.Frontier = 9, 9
	check("An older season never wipes a newer record", not Party.EnsureSeason(sp, 1) and sp.SeasonId == 2 and sp.Frontier == 9)

	-- a season switch: the heroes and the party carry on (heroes stay forever since 2026-12-09)
	do
		local oldW, oldC = newPlayers()
		oldW.Season.Level, oldC.Season.Level = 60, 60
		local switched = newParty(oldW, oldC, 1000)
		switched.Stage, switched.Frontier = 40, 40
		switched.BossWear = { Stage = 40, Losses = 50, Since = 1000 }
		local later = 1000 + 12 * H
		local newW = oldW
		newW.Season.SeasonId = 2 -- SeasonRollover moved the hero into season 2 on load
		switched.Snapshots[tostring(CLERIC_ID)].Bonds = { ["c:Mira"] = 50 }
		local estimate = Party.OpenSession(switched, 2, WARRIOR_ID, "Warrior", newW, false, later)
		Party.Claim(switched, WARRIOR_ID, newW)
		check("The first login of a season is paid for the time away as usual", estimate ~= nil and newW.Season.Level >= 60)
		local ghost = switched.Snapshots[tostring(CLERIC_ID)]
		check("A teammate who has not logged in yet keeps their hero, without last season's bonds", ghost.Level == 60 and ghost.ClassId == "Cleric" and ghost.SeasonId == 2 and ghost.Bonds == nil)
		check("A new season keeps the worn-down stage", switched.BossWear ~= nil)
		local fight = Party.OnlineTick(switched, { { UserId = WARRIOR_ID, Name = "Warrior", Profile = newW } }, 5, later)
		check("The party fights on with the restarted ghost", fight ~= nil)
		Party.CloseSession(switched, WARRIOR_ID, "Warrior", newW, later + 100)
		check("Away fights pay again once the season is being played", Party.OpenSession(switched, 2, WARRIOR_ID, "Warrior", newW, false, later + 100 + 6 * H) ~= nil)
		check("A ghost of the running season keeps its level", (function()
			newW.Season.Level = 12
			Party.RefreshSnapshot(switched, WARRIOR_ID, "Warrior", newW, later)
			Party.OpenSession(switched, 2, CLERIC_ID, "Cleric", oldC, true, later + 7 * H)
			return switched.Snapshots[tostring(WARRIOR_ID)].Level == 12
		end)())
	end

	-- A stronger player joining a weaker one carries them up.
	local strong, weak = ProfileTemplate.New(), ProfileTemplate.New()
	weak.Season.ClassId = "Cleric"
	strong.Season.HighestStage = 25
	local carry = Party.New("c", 1, WARRIOR_ID, CLERIC_ID, 0, 25, 3)
	check("A party starts at the weaker member's frontier", carry.Stage == 3 and carry.Frontier == 3)
	Party.RefreshSnapshot(carry, WARRIOR_ID, "Strong", strong, 0)
	Party.RefreshSnapshot(carry, CLERIC_ID, "Weak", weak, 0)
	Party.OpenSession(carry, 1, WARRIOR_ID, "Strong", strong, true, 10)
	check("The stronger player does not lift the party's stage", carry.Frontier == 3 and carry.Stage == 3)
	local strongGold = strong.Season.Currencies.Gold
	local carried = Party.OnlineTick(carry, { { UserId = WARRIOR_ID, Name = "Strong", Profile = strong } }, 9, 20)
	check("The pair clears the weaker member's stage and moves up", carried.Won and carry.Frontier == 4 and strong.Season.HighestStage == 25)
	check("The stronger player is paid the reduced replay rate for old stages", carried.Rewards["1001"].FrontierClear == false and strong.Season.Currencies.Gold > strongGold)
	local weakClaim = Party.Claim(carry, CLERIC_ID, weak)
	check("The weaker player is paid full frontier rewards for the carried stage", weakClaim.CatchUp.Stages == 3 and weak.Season.HighestStage == 4 and weakClaim.CatchUp.Gold > 0)

	-- stage selection from the map (farming)
	local fp = newParty(strong, weak, 1000)
	fp.Frontier = 5
	fp.Stage = 5
	check("A member can pick an unlocked earlier stage", Party.SetStage(fp, WARRIOR_ID, 2) and fp.Stage == 2 and fp.Farm == true)
	check("Locked stages are refused", select(2, Party.SetStage(fp, WARRIOR_ID, 6)) == "Locked")
	check("Bad stages are refused", select(2, Party.SetStage(fp, WARRIOR_ID, 0)) == "BadStage" and select(2, Party.SetStage(fp, WARRIOR_ID, 1.5)) == "BadStage")
	check("Strangers cannot pick a stage", select(2, Party.SetStage(fp, 99999, 1)) == "NotMember")
	local farmed = Party.OnlineTick(fp, { { UserId = WARRIOR_ID, Name = "Strong", Profile = strong } }, 5, 2000)
	check("A won farm fight stays on the same stage", farmed.Won and fp.Stage == 2 and fp.Frontier == 5)
	Party.SetStage(fp, WARRIOR_ID, 5)
	check("Picking the frontier ends farming", fp.Farm == nil and fp.Stage == 5)

	-- a loss holds on the prior stage until the players advance
	local hold = newParty(strong, weak, 1000)
	hold.Frontier = 60
	hold.Stage = 60
	local lost = Party.OnlineTick(hold, { { UserId = WARRIOR_ID, Name = "Strong", Profile = strong } }, 3, 3000)
	check("A loss steps back one stage and holds", not lost.Won and hold.Stage == 59 and hold.Farm == true)
	local still = Party.OnlineTick(hold, { { UserId = WARRIOR_ID, Name = "Strong", Profile = strong } }, 3, 4000)
	check("A held party does not climb back on its own", hold.Stage <= 59)
	hold.Stage = 59
	check("Advance moves one stage up", Party.Advance(hold, WARRIOR_ID) and hold.Stage == 60)
	check("Advance stops at the frontier", select(2, Party.Advance(hold, WARRIOR_ID)) == "Locked")

	-- characters: a new character does not inherit the other one's party progress (seen 2026-11-28: level 1 -> ~40)
	do
		local uid = 555
		local hero = ProfileTemplate.New()
		hero.Season.ClassId = "Warrior"
		hero.Permanent.UnlockedClasses.Warrior = true
		ProfileTemplate.GrantClassStarters(hero.Season, "Warrior")
		hero.Season.HighestStage = 60
		hero.Permanent.Slots = { { ClassId = "Warrior" }, { ClassId = "Mage" } }
		hero.Permanent.ActiveSlot = 1
		local solo = Party.NewOpen("chars", 2, uid, 1000, 1)
		Party.RefreshSnapshot(solo, uid, "Ann", hero, 1000)
		solo.Stage, solo.Frontier = 58, 60
		solo.Pending[tostring(uid)] = { Gold = 5000, XP = 9000, Shards = 3, Fights = 40, Seconds = 3600, Stage = 58 }
		check("Held slot comes from the saved snapshot's class", Party.HeldSlot(solo, uid, hero) == 1)
		-- switch to a brand-new Mage in slot 2
		local warriorSeason = hero.Season
		local mage = ProfileTemplate.New()
		mage.Permanent = hero.Permanent
		mage.Season.ClassId = "Mage"
		hero.Permanent.UnlockedClasses.Mage = true
		ProfileTemplate.GrantClassStarters(mage.Season, "Mage")
		mage.Permanent.ActiveSlot = 2
		check("Switching characters is noticed", Party.SwitchCharacter(solo, uid, 1, 2, mage))
		check("The new character starts the party at its own frontier", solo.Frontier == 1 and solo.Stage == 1)
		local claim = Party.Claim(solo, uid, mage)
		check("The new character is not paid the old one's stages", claim.CatchUp.Stages == 0 and mage.Season.Level == 1)
		check("... nor its away fights", claim.Afk == nil and mage.Season.Currencies.Gold < 5000)
		-- back to the Warrior: its away pay and its stage come back
		check("Switching back is noticed", Party.SwitchCharacter(solo, uid, 2, 1, { Season = warriorSeason, Permanent = hero.Permanent }))
		check("The old character's party stage comes back", solo.Frontier == 60 and solo.Stage == 58)
		check("... and its away pay waits for it", solo.Pending[tostring(uid)] ~= nil and solo.Pending[tostring(uid)].Gold == 5000)
		check("Same character again: nothing changes", not Party.SwitchCharacter(solo, uid, 1, 1, hero))
		-- every old character deleted, a new one made: the party (saved before Chars existed) still holds the old ghost
		local fresh = Party.NewOpen("chars2", 2, uid, 1000, 1)
		Party.RefreshSnapshot(fresh, uid, "Ann", { Season = warriorSeason, Permanent = hero.Permanent }, 1000)
		fresh.Stage, fresh.Frontier = 88, 90
		local newbie = ProfileTemplate.New()
		newbie.Season.ClassId = "Mage"
		ProfileTemplate.GrantClassStarters(newbie.Season, "Mage")
		newbie.Permanent.UnlockedClasses.Mage = true
		newbie.Permanent.Slots = { { ClassId = "Mage", Key = 7 } }
		newbie.Permanent.ActiveSlot = 1
		local was = Party.HeldSlot(fresh, uid, newbie)
		check("A ghost of a deleted character is not the new one's", was == "gone" and Party.SwitchCharacter(fresh, uid, was, 7, newbie))
		check("... so the new character is not caught up", Party.Claim(fresh, uid, newbie).CatchUp.Stages == 0 and newbie.Season.Level == 1)

		-- a new character switched into a party far ahead: one win there must not open the map rewards of every stage before
		local StageRewards = m.StageRewards
		local alt = ProfileTemplate.New()
		alt.Season.ClassId = "Mage"
		ProfileTemplate.GrantClassStarters(alt.Season, "Mage")
		Progression.ApplyClear(alt, 1)
		Progression.ApplyClear(alt, 50)
		check("A jump ahead leaves only the won stages' map rewards", alt.Season.HighestStage == 51 and StageRewards.ReadyCount(alt) == 2
			and StageRewards.Status(alt, 1) == "Ready" and StageRewards.Status(alt, 50) == "Ready" and StageRewards.Status(alt, 10) == "Claimed")

		-- leaving takes everything the party kept for that member, and nothing of the others'
		local pair = Party.NewOpen("leave", 2, 555, 1000, 1)
		pair.Members = { 555, 5551 }
		pair.Chars = { ["555"] = 1, ["5551"] = 2 }
		pair.CatchFloor = { ["555"] = 40 }
		pair.CharStash = { ["555:1"] = {}, ["5551:1"] = {} }
		Party.RemoveMember(pair, 555)
		check("Leaving clears the member's character records only", pair.Chars["555"] == nil and pair.Chars["5551"] == 2 and pair.CatchFloor == nil
			and pair.CharStash["555:1"] == nil and pair.CharStash["5551:1"] ~= nil)
	end

	-- a hold after a loss retries the frontier on its own after AUTO_RETRY_WINS wins (owner 2026-11-28 playtest)
	do
		local uid = 777
		local strong = ProfileTemplate.New()
		strong.Season.ClassId = "Warrior"
		strong.Permanent.UnlockedClasses.Warrior = true
		ProfileTemplate.GrantClassStarters(strong.Season, "Warrior")
		strong.Season.Level = 40
		strong.Season.HighestStage = 16
		local held = Party.NewOpen("hold", 2, uid, 1000, 1)
		Party.RefreshSnapshot(held, uid, "Ann", strong, 1000)
		held.Stage, held.Frontier, held.Farm, held.HoldWins = 15, 16, true, Party.AUTO_RETRY_WINS - 2
		local on = { { UserId = uid, Name = "Ann", Profile = strong } }
		local o1 = Party.OnlineTick(held, on, 3, 1000)
		check("A held party keeps farming before the retry count", o1.Won and held.Stage == 15 and held.Farm == true)
		local o2 = Party.OnlineTick(held, on, 4, 1001)
		check("... and tries the frontier again after enough wins", o2.Won and held.Stage == 16 and held.Farm == nil)
		held.Stage, held.Frontier, held.Farm, held.HoldWins = 12, 16, true, Party.AUTO_RETRY_WINS - 1 -- drifted 4 stages down
		local o3 = Party.OnlineTick(held, on, 5, 1001)
		check("A party that drifted down goes straight back to the frontier", o3.Won and held.Stage == 16 and held.Farm == nil)
		held.Stage, held.Farm, held.HoldWins = 15, true, nil -- a stage picked on the map: no retry count
		for i = 1, Party.AUTO_RETRY_WINS + 1 do
			Party.OnlineTick(held, on, 10 + i, 1002 + i)
		end
		check("A stage picked on the map is farmed until the player moves on", held.Stage == 15 and held.Farm == true)
	end

	-- away loot (Config/Offline Loot, owner 2026-12-03)
	do
		local OfflineConfig, Gear = m.OfflineConfig, m.Gear
		local GearConfigTypes = m.GearConfig and m.GearConfig.DropTypes or { "Helmet", "Armor", "Pants", "Boots", "Ring", "Amulet" } -- no weapons since 2026-12-30
		local p = ProfileTemplate.New()
		p.Season.HighestStage = 60
		local bagBefore = #p.Season.Equipment.Inventory
		local goldBefore = p.Season.Currencies.Gold
		local loot = Party.AwayLoot(p, 55, 400, function() return 0.5 end)
		check("Away fights bring gear back", loot ~= nil and #loot.Gear > 0)
		check("At most KeepGear pieces plus the best upgrade of each type are kept, the rest is sold", loot and #loot.Gear <= OfflineConfig.Loot.KeepGear + #GearConfigTypes and #p.Season.Equipment.Inventory - bagBefore <= OfflineConfig.Loot.KeepGear + #GearConfigTypes and loot.Sold > 0 and p.Season.Currencies.Gold > goldBefore)
		local items = 0
		for _, n in pairs(loot and loot.Items or {}) do items += n end
		check("Consumables come back too, capped", items > 0 and items <= OfflineConfig.Loot.MaxConsumables)
		check("Away gear rolls count toward the slot leaning", p.Season.SlotDry ~= nil)
		check("No away fights, no loot", Party.AwayLoot(ProfileTemplate.New(), 10, 0) == nil)
		local full = ProfileTemplate.New()
		for i = 1, Gear.Cap(full) do
			Gear.Grant(full, 1, { Slot = "Ring", Rarity = "Common" })
		end
		local fullLoot = Party.AwayLoot(full, 30, 300, function() return 0.5 end)
		-- (a new hero wears nothing, so each kept upgrade goes straight onto the hero: the bag stays at its size)
		check("A full bag still takes one upgrade per item type, the rest is sold", fullLoot ~= nil and #fullLoot.Gear >= 1 and #fullLoot.Gear <= #GearConfigTypes and #full.Season.Equipment.Inventory <= Gear.Cap(full) and #full.Season.Equipment.Inventory >= Gear.Cap(full) - #GearConfigTypes and fullLoot.Sold > 0)
	end

	-- worn-down frontier (Config/Stages BossWear, owner 2026-12-02; every stage + real time since 2026-12-05)
	do
		local cfg = { PerLoss = 0.01, Max = 0.15, Time = { AfterHours = 2, PerHour = 0.035, Max = 0.85, TailPerHour = 0.02, TailMax = 0.97 } } -- Config/Stages BossWear
		local rec = { Frontier = 20 }
		local t0 = 1000000
		check("A fresh boss is not worn", Party.BossWearMult(rec, 20, t0) == 1)
		Party.NoteBossResult(rec, 20, false, t0)
		Party.NoteBossResult(rec, 20, false, t0)
		check("Each loss on the frontier wears it down", math.abs(Party.BossWearMult(rec, 20, t0) - (1 - 2 * cfg.PerLoss)) < 1e-9)
		check("Only that stage is worn", Party.BossWearMult(rec, 19, t0) == 1 and Party.BossWearMult(rec, 30, t0) == 1)
		for _ = 1, 100 do
			Party.NoteBossResult(rec, 20, false, t0)
		end
		check("The loss wear stops at its cap", math.abs(Party.BossWearMult(rec, 20, t0) - (1 - cfg.Max)) < 1e-9)
		check("Without a clock only losses count", math.abs(Party.BossWearMult(rec, 20) - (1 - cfg.Max)) < 1e-9)
		local day = t0 + 24 * 3600
		local want = math.min(cfg.Time.Max, cfg.Time.PerHour * (24 - cfg.Time.AfterHours))
		check("A day stuck wears it much more", math.abs(Party.BossWearMult(rec, 20, day) - (1 - want)) < 1e-9 and want > 0.4)
		local capAt = t0 + (cfg.Time.AfterHours + cfg.Time.Max / cfg.Time.PerHour) * 3600
		check("At the time cap the wear is Max", math.abs(Party.BossWearMult(rec, 20, capAt) - (1 - cfg.Time.Max)) < 1e-6)
		check("Past the cap it keeps wearing, slower", math.abs(Party.BossWearMult(rec, 20, capAt + 3 * 3600) - (1 - cfg.Time.Max - 3 * cfg.Time.TailPerHour)) < 1e-6)
		check("The tail stops at TailMax", math.abs(Party.BossWearMult(rec, 20, t0 + 30 * 86400) - (1 - cfg.Time.TailMax)) < 1e-9)
		Party.NoteBossResult(rec, 10, false, day)
		check("A replayed stage below the frontier does not count", rec.BossWear.Stage == 20 and rec.BossWear.Since == t0)
		Party.NoteBossResult(rec, 20, true, day)
		check("Clearing it clears the wear", rec.BossWear == nil and Party.BossWearMult(rec, 20, day) == 1)
		rec.Frontier = 21
		Party.NoteBossResult(rec, 21, false, day)
		check("A normal frontier stage wears too, with its own clock", rec.BossWear.Stage == 21 and rec.BossWear.Losses == 1 and rec.BossWear.Since == day)
		rec.BossWear = { Stage = 21, Losses = 5 } -- a record saved before the clock
		Party.NoteBossResult(rec, 21, false, day)
		check("An old record starts its clock at the next loss", rec.BossWear.Since == day and rec.BossWear.Losses == 6)
	end

	print(("PartyTests done: %d passed, %d failed"):format(passed, failed))
end
