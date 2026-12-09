-- Prints the growth curves by stage: enemy health/attack (normal + boss), gold per frontier clear, an Epic weapon/armor.
-- usage: cp to .build/hl6 and run there with luau (tools/sim/curve.sh)
local Stages = require("./Stages")
local Gear = require("./Gear")
local Econ = require("./Config/Economy")
local function stat(en, k)
	return (en.Stats and en.Stats[k]) or (en.BaseStats and en.BaseStats[k]) or 0
end
local Progression = require("./Progression")
local function gold(stage)
	return Progression.GoldCurve(stage) * Econ.RewardScale * Econ.FightPay
end
print("stage	enemyHP	enemyAtk	bossHP	bossAtk	gold	epicWeapon	epicArmor")
for _, s in ipairs({ 1, 10, 25, 40, 60, 80, 100, 120, 150, 200, 250, 300, 350, 400, 500 }) do
	local n = Stages.NewEnemies(s)[1]
	local b = Stages.NewEnemies(math.ceil(s / 10) * 10)[1]
	local w = Gear.StatOf({ Slot = "Weapon", Rarity = "Epic", Power = s, Roll = 1 })
	local a = Gear.StatOf({ Slot = "Armor", Rarity = "Epic", Power = s, Roll = 1 })
	print(("%d	%.3g	%.3g	%.3g	%.3g	%.3g	%s	%s"):format(s, stat(n, "MaxHealth"), stat(n, "Attack"), stat(b, "MaxHealth"), stat(b, "Attack"), gold(s), tostring(select(2, Gear.StatOf({ Slot = "Weapon", Rarity = "Epic", Power = s, Roll = 1 }))), tostring(select(2, Gear.StatOf({ Slot = "Armor", Rarity = "Epic", Power = s, Roll = 1 })))))
end
