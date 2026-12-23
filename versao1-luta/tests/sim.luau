--!nocheck
-- Roda lutas completas sem abrir o Studio: lune run tests/sim
local Fight = require("../src/shared/Fight")
local Bot = require("../src/shared/Bot")
local Config = require("../src/shared/Config")
local Progress = require("../src/shared/Progress")
local Walls = require("../src/shared/Walls")

local function finite(n) return n == n and math.abs(n) < 1e4 end

-- jogador simulado: "perto e aperta"; skill = chance de esquivar golpe anunciado
local function human(state, fight, me, foe, skill, dt)
	local out = Fight.noInput()
	state.cd = (state.cd or 0) - dt
	local dx, dz = foe.x - me.x, foe.z - me.z
	local d = math.max(0.1, math.sqrt(dx * dx + dz * dz))
	-- quem sabe jogar vê o aviso vermelho, para de bater e esquiva na hora
	if foe.state == "attack" and fight.phase == "arena" then
		if foe.t < 0.02 then state.react = math.random() < skill end
		if state.react then
			if foe.t > Fight.windup(foe) - 0.03 then out.dodge = true; state.react = false; state.cd = 0.2 end
			return out
		end
	end
	if d > 5.5 then out.mx, out.mz, out.side = dx / d, dz / d, math.sign(foe.u - me.u) end
	if d < 8 and state.cd <= 0 and foe.state ~= "launched" and foe.state ~= "down" then
		out.attack = true
		state.cd = 0.13 + math.random() * 0.14
	end
	if me.meter >= 100 and math.random() < 0.02 then out.special = true end
	return out
end

local function play(battle, hero, hp, skill, seed)
	math.randomseed(seed)
	local s = battle
	local fight = Fight.new(hp, Progress.maxHp(hero), s.hp)
	local a, b = fight.fighters[1], fight.fighters[2]
	a.power = Progress.power(hero)
	b.power, b.speed, b.telegraph = s.power, s.speed, s.telegraph
	local bot, st = Bot.new(s.skill, seed), {}
	local r = { t = 0, walls = 0, maxCombo = 0, counts = {} }
	local lastHp = { a.hp, b.hp }
	while fight.phase ~= "over" and r.t < 240 do
		local dt = Config.STEP
		Fight.step(fight, { human(st, fight, a, b, skill, dt), Bot.think(bot, fight, b, a, dt) }, dt)
		r.t += dt
		for _, e in fight.events do
			r.counts[e.kind] = (r.counts[e.kind] or 0) + 1
			if e.kind == "splat" then r.walls += 1 end
		end
		table.clear(fight.events)
		for i, f in fight.fighters do
			for _, k in { "x", "y", "z", "u", "v", "vx", "vy", "vz", "vu", "vv", "hp", "meter", "dx", "dz" } do
				assert(finite(f[k]), `{k} inválido: {f[k]}`)
			end
			assert(math.abs(f.x) <= Walls.HALF and math.abs(f.z) <= Walls.HALF, `fora da arena {f.x},{f.z} {fight.phase}`)
			assert(f.y >= 0 and f.y < 30, `altura {f.y} {f.state}`)
			assert(f.hp <= lastHp[i], "vida subiu sozinha")
			assert(f.meter >= 0 and f.meter <= Config.METER_MAX, "barra fora do limite")
			lastHp[i] = f.hp
			r.maxCombo = math.max(r.maxCombo, f.combo)
		end
	end
	assert(fight.phase == "over", `luta travou sala {s.mission}-{s.room} semente {seed}`)
	r.win, r.hp = fight.winner == 1, a.hp
	return r
end

-- Joga a campanha como uma pessoa: repete a missão até passar, guardando o XP.
-- Regra da esquiva perfeita, isolada
do
	local fight = Fight.new(100, 100, 100)
	local a, b = fight.fighters[1], fight.fighters[2]
	a.z, b.z, b.telegraph = 2, -2, 0.3
	local perfect = false
	for i = 1, 60 do
		local h, e = Fight.noInput(), Fight.noInput()
		e.attack = i == 1
		h.dodge = i == 19
		Fight.step(fight, { h, e }, Config.STEP)
		for _, ev in fight.events do perfect = perfect or ev.kind == "perfect" end
		table.clear(fight.events)
	end
	assert(perfect and a.hp == 100 and b.state == "stun", "esquiva perfeita falhou")
end

print("habilidade  missão  passa de 1ª  tentativas  nível ao passar  seg/luta  paredes/luta")
local only = tonumber(require("@lune/process").args[1] or "")
for _, skill in if only then { only } else { 0, 0.5, 0.9 } do
	local N, first, tries, lvl, secs, walls, fights = 24, {}, {}, {}, {}, {}, {}
	for n = 1, N do
		local hero = Progress.newHero()
		for mission = 1, 5 do
			local attempt, passed = 0, false
			while not passed and attempt < 40 do
				attempt += 1
				local hp = Progress.maxHp(hero)
				passed = true
				for room = 1, Progress.ROOMS do
					local battle = Progress.battle(mission, room)
					local r = play(battle, hero, hp, skill, n * 7919 + mission * 101 + room * 13 + attempt * 977)
					secs[mission] = (secs[mission] or 0) + r.t
					walls[mission] = (walls[mission] or 0) + r.walls
					fights[mission] = (fights[mission] or 0) + 1
					if not r.win then passed = false break end
					Progress.gain(hero, battle.xp)
					hp = math.min(Progress.maxHp(hero), r.hp + Config.HEAL_ON_WIN)
				end
			end
			assert(passed, "missão impossível")
			if attempt == 1 then first[mission] = (first[mission] or 0) + 1 end
			tries[mission] = (tries[mission] or 0) + attempt
			lvl[mission] = (lvl[mission] or 0) + hero.level
		end
	end
	for m = 1, 5 do
		print(string.format("%10.1f  %6d  %10d%%  %10.1f  %15.1f  %8.1f  %12.1f", skill, m, (first[m] or 0) / N * 100, tries[m] / N, lvl[m] / N, secs[m] / fights[m], walls[m] / fights[m]))
	end
end
print("OK")
