--!strict
-- Parte RPG: nível e XP do herói, e o quanto cada missão fica mais forte.

local Config = require("./Config")

export type Save = { level: number, xp: number }

local Progress = {}

function Progress.new(): Save
	return { level = 1, xp = 0 }
end

function Progress.maxHp(save: Save): number
	return Config.HERO_HP + 12 * (save.level - 1)
end

function Progress.power(save: Save): number
	return 1 + 0.1 * (save.level - 1)
end

function Progress.need(save: Save): number
	return 50 + 35 * (save.level - 1)
end

-- Devolve quantos níveis subiu.
function Progress.gain(save: Save, xp: number): number
	local ups = 0
	save.xp += xp
	while save.xp >= Progress.need(save) do
		save.xp -= Progress.need(save)
		save.level += 1
		ups += 1
	end
	return ups
end

function Progress.mobHp(mission: number): number
	return 1 + 0.28 * (mission - 1)
end

function Progress.mobPower(mission: number): number
	return 1 + 0.2 * (mission - 1)
end

return Progress
