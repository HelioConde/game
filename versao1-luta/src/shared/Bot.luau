--!strict
-- Cérebro do inimigo. Ele só "aperta botões", como um jogador: não trapaceia.

local Config = require("./Config")
local Fight = require("./Fight")

export type Bot = {
	level: number,
	seed: number,
	wait: number, -- pausa até a próxima investida
	chain: number, -- quantos golpes pretende dar
	press: number,
	strafe: number,
	strafeT: number,
	seenT: number, -- evita rolar o dado da esquiva várias vezes no mesmo golpe
	burstRolled: boolean,
}

local Bot = {}

function Bot.new(level: number, seed: number): Bot
	return {
		level = level,
		seed = seed % 2147483647 + 1,
		wait = 1.2,
		chain = 0,
		press = 0,
		strafe = 1,
		strafeT = 0,
		seenT = 0,
		burstRolled = false,
	}
end

local function roll(bot: Bot): number
	bot.seed = (bot.seed * 48271) % 2147483647
	return bot.seed / 2147483647
end

local function rest(bot: Bot): number
	local base = math.max(0.3, 1.2 - 0.14 * (bot.level - 1))
	return base * (0.6 + roll(bot) * 0.8)
end

function Bot.think(
	bot: Bot,
	fight: Fight.Fight,
	me: Fight.Fighter,
	foe: Fight.Fighter,
	dt: number
): Fight.Input
	local out = Fight.noInput()
	local level = bot.level
	bot.wait -= dt
	bot.press -= dt
	bot.seenT -= dt
	bot.strafeT -= dt

	if me.state == "stun" then
		if not bot.burstRolled and me.combo >= 4 then
			bot.burstRolled = true
			if level >= 2 and roll(bot) < math.min(0.6, 0.1 * level) then
				out.special = true
			end
		end
		bot.chain = 0
		return out
	end
	bot.burstRolled = false

	-- continua o combo que começou
	if me.state == "attack" then
		if bot.chain > 0 and bot.press <= 0 and (me.hitDone or me.t > 0.3) then
			out.attack = true
			bot.chain -= 1
			bot.press = 0.16
		end
		return out
	end
	if me.state ~= "idle" then
		return out
	end

	if fight.phase == "arena" then
		local dx, dz = foe.x - me.x, foe.z - me.z
		local dist = math.max(0.1, math.sqrt(dx * dx + dz * dz))
		local fx, fz = dx / dist, dz / dist

		if foe.state == "attack" and dist < 9 and bot.seenT <= 0 then
			bot.seenT = 0.5
			if roll(bot) < math.min(0.6, 0.05 + 0.09 * level) then
				local s = if roll(bot) < 0.5 then 1 else -1
				out.mx, out.mz = -fz * s, fx * s
				out.dodge = true
				bot.wait = math.min(bot.wait, 0.15)
				return out
			end
		end

		if bot.wait <= 0 and foe.state ~= "down" and foe.state ~= "launched" then
			if dist < 6 then
				if me.meter >= Config.METER_COST and roll(bot) < 0.15 + 0.05 * level then
					out.special = true
				else
					out.attack = true
				end
				bot.chain = 1 + math.floor(roll(bot) * (1.6 + math.min(level, 6) * 0.45))
				bot.press = 0.1
				bot.wait = rest(bot) + 0.5
			else
				out.mx, out.mz = fx, fz
			end
		else
			-- rodeia mantendo distância
			if bot.strafeT <= 0 then
				bot.strafeT = 0.6 + roll(bot)
				bot.strafe = if roll(bot) < 0.5 then 1 else -1
			end
			local pull = math.clamp((dist - 11) / 4, -1, 1)
			out.mx = (-fz * bot.strafe) * 0.6 + fx * pull * 0.8
			out.mz = (fx * bot.strafe) * 0.6 + fz * pull * 0.8
		end
	elseif fight.phase == "wall" then
		local du = foe.u - me.u
		local s = if du >= 0 then 1 else -1
		if bot.wait <= 0 or foe.state == "stun" then
			if math.abs(du) < 6 and math.abs(foe.v - me.v) < 7 then
				if me.meter >= Config.METER_COST and roll(bot) < 0.25 then
					out.special = true
				else
					out.attack = true
				end
				bot.chain = math.floor(roll(bot) * (2 + math.min(level, 7) * 0.6))
				bot.press = 0.1
				bot.wait = rest(bot) * 0.7
			else
				out.side = s
			end
		elseif math.abs(du) < 8 then
			out.side = -s * 0.7
		end
	end
	return out
end

return Bot
