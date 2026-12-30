--[[
	WeaponTests (ModuleScript): the account weapon (Shared/Weapon, Config/Weapon, docs/ACCOUNT_WEAPON.md).
	  require(game.ServerScriptService.Server.Tests.WeaponTests)()
]]

return function(modulesOverride)
	local m = modulesOverride
	if m == nil then
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		m = {
			Weapon = require(Shared.Weapon), Gear = require(Shared.Gear), GearConfig = require(Shared.Config.Gear),
			ProfileTemplate = require(Shared.ProfileTemplate), Progression = require(Shared.Progression), Activities = require(Shared.Activities),
			Consumables = require(Shared.Consumables), Characters = require(Shared.Characters),
		}
	end
	local Weapon, Gear, GearConfig, ProfileTemplate, Progression, Activities, Consumables = m.Weapon, m.Gear, m.GearConfig, m.ProfileTemplate, m.Progression, m.Activities, m.Consumables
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
	print("Running WeaponTests...")

	local function hero(level, classId)
		local p = ProfileTemplate.New()
		p.Season.ClassId = classId or "Warrior"
		p.Season.Level = level or 1
		return p
	end

	-- a fresh hero
	local p = hero(1)
	Gear.EnsureStarter(p)
	local w = p.Season.Equipment.Equipped.Weapon
	check("A new hero wears the account weapon", w ~= nil and w.Account == true and w.Slot == "Weapon")
	check("It is named after the class form", Gear.Name(w, "Warrior") == "Heirloom Blade" and Gear.Name(w, "Summoner") == "Heirloom Grimoire")
	local common1 = select(2, Gear.StatOf({ Slot = "Weapon", Rarity = "Common", Power = 1, Roll = 1 }))
	check("At level 1 it equals a Common stage 1 weapon", math.abs(select(2, Gear.StatOf(w)) - common1) < 1e-6)
	check("Weapon.Sync is safe to run again", Gear.EnsureStarter(p) == false and p.Season.Equipment.Equipped.Weapon == w)
	check("It cannot be taken off", select(2, Gear.Unequip(p, "Weapon")) == "AccountWeapon" and p.Season.Equipment.Equipped.Weapon == w)
	Gear.EquipBest(p)
	check("Equip best keeps it", p.Season.Equipment.Equipped.Weapon == w)

	-- strength along the levels: about the most common weapon at the frontier, never falling as it levels
	local last, rising = 0, true
	for level = 1, 250 do
		local a = Weapon.AttackAt(level)
		if a <= last then
			rising = false
		end
		last = a
	end
	check("Attack grows every level", rising)
	local epic60 = select(2, Gear.StatOf({ Slot = "Weapon", Rarity = "Epic", Power = 90, Roll = 1 }))
	check("Level 60 is about an Epic weapon of stage 90 (within 15%)", math.abs(Weapon.AttackAt(60) / epic60 - 1) < 0.15)

	-- levelling with ore, capped by the hero's level
	local q = hero(10)
	Gear.EnsureStarter(q)
	check("No ore: refused", select(2, Weapon.LevelUp(q, 1)) == "NoOre")
	check("Bad args: refused", select(2, Weapon.LevelUp(q, "lots")) == "BadArgs" and select(2, Weapon.LevelUp(q, 0 / 0)) == "BadArgs")
	Weapon.GrantOre(q.Season, 1000)
	local ok, levels = Weapon.LevelUp(q, "Max")
	check("Max levels up to the hero's level", ok and levels == 9 and Weapon.Level(q) == 10)
	check("Ore is spent", Weapon.Ore(q.Season) < 1000)
	check("At the hero's level: refused", select(2, Weapon.LevelUp(q, 1)) == "AtCap")
	local before = select(2, Gear.StatOf(q.Season.Equipment.Equipped.Weapon))
	check("Levelling makes the hero's weapon stronger", before > common1)

	-- account-wide: an alt uses min(weapon level, its own level)
	q.Season.Level = 5
	Weapon.Sync(q)
	check("A lower hero uses its own level", Weapon.Effective(q) == 5 and q.Season.Equipment.Equipped.Weapon.Level == 5)
	q.Season.Level = 30
	Weapon.Sync(q)
	check("A higher hero uses the weapon level", Weapon.Effective(q) == 10)

	-- imprints
	local r = hero(80, "Ranger")
	r.Permanent.Weapon = { Level = 45 }
	Gear.EnsureStarter(r)
	local mods = Weapon.Mods(r, "Ranger")
	check("Two imprints open at weapon level 45", #mods == 2)
	check("Imprints follow the class form", Weapon.Mods(r, "Mage")[1].Stat == "MagicalDamageDealt")
	r.Season.Level = 15
	check("A hero under level 20 has no imprint", #Weapon.Mods(r, "Ranger") == 0)
	local info = Weapon.Info(r)
	check("Info lists 4 imprints and the name", #info.Imprints == 4 and info.Name == "Heirloom Longbow")

	-- old saves: the worn weapon becomes the account weapon, nobody gets weaker, bag weapons are sold
	local old = hero(40, "Mage")
	local eq = old.Season.Equipment
	eq.Equipped = eq.Equipped or {}
	eq.Inventory = eq.Inventory or {}
	eq.Equipped.Weapon = { Id = "g1", Slot = "Weapon", Rarity = "Legendary", Power = 80, Roll = 1.1, Upgrade = 7, Rune = { Stat = "Attack", Tier = "Epic", Value = 0.05 } }
	local oldStat = select(2, Gear.StatOf(eq.Equipped.Weapon))
	table.insert(eq.Inventory, { Id = "g2", Slot = "Weapon", Rarity = "Rare", Power = 20 })
	table.insert(eq.Inventory, { Id = "g3", Slot = "Helmet", Rarity = "Rare", Power = 20 })
	local gold = old.Season.Currencies.Gold
	Gear.EnsureStarter(old)
	local nw = eq.Equipped.Weapon
	check("The old weapon became the account weapon", nw.Account == true and nw.Id == "g1")
	check("It kept the slot's rune and upgrades", nw.Rune ~= nil and nw.Upgrade == 7)
	check("Nobody gets weaker", select(2, Gear.StatOf(nw)) >= oldStat - 1e-6)
	check("The account level rose (capped by the hero)", Weapon.Level(old) > 1 and Weapon.Level(old) <= 40)
	check("Bag weapons are sold, other gear stays", #eq.Inventory == 1 and eq.Inventory[1].Id == "g3" and old.Season.Currencies.Gold > gold)

	-- drops: no weapons, sets of 4
	local slots = {}
	for i = 1, 400 do
		local seed = i
		local drop = Gear.RollDrop(10, true, 0, function()
			seed = (seed * 1103515245 + 12345) % 2147483648
			return seed / 2147483648
		end)
		if drop then
			slots[drop.Slot] = true
		end
	end
	check("Stage drops never roll a weapon", slots.Weapon == nil and slots.Helmet == true)
	check("Pity never drops a weapon", (Gear.PityDrop({}, 50) or {}).Slot ~= "Weapon")
	local granted, soldFor = Gear.Grant(old, 50, { Slot = "Weapon", Rarity = "Epic" })
	check("A weapon reward is sold at once", soldFor ~= nil and soldFor > 0 and granted.AutoSold)
	check("Sets fit 4 slots", #GearConfig.SetSlots == 4 and table.find(GearConfig.SetSlots, "Weapon") == nil)
	local set = { Equipped = {} }
	for _, slotName in ipairs(GearConfig.SetSlots) do
		set.Equipped[slotName] = { Id = slotName, Slot = slotName, Rarity = "Set", SetId = 1, Power = 40, Roll = 1 }
	end
	local def = Gear.SetFor(1)
	local setMods = 0
	for _, mod in ipairs(Gear.Mods(set.Equipped)) do
		if mod.Mode == "Mul" or mod.Stat == "CritMultiplier" then
			setMods += 1
		end
	end
	check("A full 4-piece set gives every bonus (2 + old 4 + old 5)", setMods == #def.Bonus2 + #def.Bonus4 and #def.Bonus4 >= 4)

	-- ore income
	local s = hero(1)
	Gear.EnsureStarter(s)
	s.Season.HighestStage = 1
	local res = Progression.ApplyClear(s, 1, function() return 0.99 end)
	check("A new stage gives ore", (res.WeaponOre or 0) >= 1 and Weapon.Ore(s.Season) >= res.WeaponOre)
	local oreBefore = Weapon.Ore(s.Season)
	Progression.AddXP(s.Season, Progression.XPToNext(s.Season.Level))
	check("A level up gives ore", Weapon.Ore(s.Season) == oreBefore + Weapon.OreForLevel(s.Season.Level))
	local res2 = Progression.ApplyClear(s, 1, function() return 0.99 end)
	check("A replay gives none", res2.WeaponOre == nil)
	check("A boss stage gives more", Weapon.OreForStage(10, true) > Weapon.OreForStage(11, false))
	local dungeon = Activities.Dungeon("Crypt")
	check("Dungeon chests carry ore", (Activities.DungeonRewards(dungeon).Items.WeaponOre or 0) > 0)
	check("The daily bonus carries ore", (Activities.DailyBonusRewards(dungeon).Items.WeaponOre or 0) > 0)
	check("Ore is not used from the stash", select(2, Consumables.Use(s, "WeaponOre", 0)) == "UseOnWeapon" or Weapon.Ore(s.Season) == 0)

	print(("WeaponTests done: %d passed, %d failed"):format(passed, failed))
	return passed, failed
end
