--!strict
-- Parte RPG: missões, chefes, XP e nível. Também não depende do Roblox.

local Config = require("./Config")

export type Hero = { level: number, xp: number }

export type Battle = {
	mission: number,
	room: number, -- 1 a ROOMS; o último é o chefe
	boss: boolean,
	hp: number,
	power: number,
	speed: number,
	telegraph: number,
	skill: number, -- nível da inteligência do bot
	xp: number,
}

local Progress = { ROOMS = 4 }

function Progress.newHero(): Hero
	return { level = 1, xp = 0 }
end

function Progress.maxHp(hero: Hero): number
	return Config.PLAYER_HP + 10 * (hero.level - 1)
end

function Progress.power(hero: Hero): number
	return 1 + 0.1 * (hero.level - 1)
end

function Progress.need(hero: Hero): number
	return 60 + 40 * (hero.level - 1)
end

-- Devolve quantos níveis subiu.
function Progress.gain(hero: Hero, xp: number): number
	local ups = 0
	hero.xp += xp
	while hero.xp >= Progress.need(hero) do
		hero.xp -= Progress.need(hero)
		hero.level += 1
		ups += 1
	end
	return ups
end

function Progress.battle(mission: number, room: number): Battle
	local boss = room == Progress.ROOMS
	local skill = (mission - 1) * 2 + room
	local n = skill - 1
	return {
		mission = mission,
		room = room,
		boss = boss,
		hp = math.floor((70 + 15 * n) * (if boss then 1.5 else 1)),
		power = 0.9 + 0.09 * n,
		speed = math.min(1, 0.68 + 0.05 * n),
		telegraph = math.max(0.12, 0.34 - 0.03 * n) + (if boss then 0.06 else 0),
		skill = skill,
		xp = (20 + 6 * n) * (if boss then 2 else 1),
	}
end

return Progress
