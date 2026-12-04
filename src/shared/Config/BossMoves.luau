--[[
	BossMoves (ModuleScript, config)

	Interruptible boss moves (owner 2026-12-04): stage and dungeon bosses wind up big moves (Config/Abilities
	DarkSurge, Annihilate, DarkMending, Petrify, CallHorde; Interruptible = true). A hero skill that stuns or freezes (bosses
	ignore the stun itself) or has Interrupts = true cancels the move while it winds up, and the boss is Dazed
	(takes more damage) for a few seconds. Heroes hold a ready interrupt skill when a wind-up is near
	(Simulation HOLD), so an idle party plays it well on its own.

	Bands: the stage 20 boss teaches it (weak, slow), from 30 every boss has one move, full strength from 60, two
	moves from 110. Power scales the move's damage, ward size and stun time; Telegraph = wind-up seconds.
]]

return {
	Bands = {
		{ From = 20, To = 20, Power = 0.35, Telegraph = 4, Count = 1 }, -- the lesson boss
		{ From = 30, Power = 0.6, Telegraph = 3.5, Count = 1 },
		{ From = 60, Power = 1, Telegraph = 3, Count = 1 },
		{ From = 110, Power = 0.8, Telegraph = 2.5, Count = 2 }, -- two moves: 0.8 each (at 1 the stage 110 boss walled most paths at L80)
	},
	-- boss number (stage / 10) picks the first move, the next one in the list is the second
	Moves = { "DarkSurge", "Annihilate", "DarkMending", "Petrify", "CallHorde" },
	Lesson = "DarkSurge", -- the stage 20 boss always gets this one (the easiest to read)
	FirstAt = 10, -- seconds into the fight the first move lands (the second one 9 s later)
	SecondOffset = 9,
	Resolute = 20, -- seconds after an interrupt the boss cannot be interrupted again (its next big move goes off)
	Dazed = 4, -- seconds a boss is Dazed after an interrupt (Config/Statuses Dazed)
	Hold = 4, -- a hero keeps a ready interrupt skill if a wind-up starts within this many seconds
}
