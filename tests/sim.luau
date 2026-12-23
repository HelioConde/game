--!nocheck
-- Joga a campanha sem abrir o Studio e mede a dificuldade.
--   lune run tests/sim [habilidade] [campanhas] [missões] [armadura]
-- Habilidade: -2 = pula sem parar atirando, -1 = torre (parada atirando), 0 = só aperta botão, 0.5 = jogador
-- comum, 0.9 = jogador bom.
-- Armadura: nada (padrão), comum, raro, epico ou lendario = conjunto completo
-- dessa raridade, do nível da missão jogada (o melhor caso possível).
-- "campeao" em qualquer posição: joga a missão normal até vencer e depois mede a
-- mesma missão no modo campeão.
-- Rode uma habilidade por processo, em paralelo.
-- Os jogadores simulados são gente: enxergam a tela com atraso, decidem poucas
-- vezes por segundo, deixam passar avisos e erram o tempo do botão.
local Config = require("../src/shared/Config")
local Dungeon = require("../src/shared/Dungeon")
local Loot = require("../src/shared/Loot")
local Outfits = require("../src/shared/Outfits")
local Progress = require("../src/shared/Progress")
require("./regras")

local STEP = Config.STEP
local random = math.random

local function gauss(): number
	return math.sqrt(-2 * math.log(1 - random())) * math.cos(2 * math.pi * random())
end

local function human(skill: number)
	return {
		skill = skill,
		delay = math.floor((0.33 - 0.12 * math.max(0, skill)) / STEP + 0.5), -- 0.27 s o comum, 0.22 s o bom
		notice = if skill <= 0 then 0 else 0.2 + 0.8 * skill, -- chance de perceber cada aviso
		sloppy = 0.15 - 0.11 * skill, -- erro no tempo do botão, em segundos
		views = {}, -- o que apareceu na tela nos últimos instantes
		plans = {}, -- desvios combinados, por monstro ou projétil
		think = 0,
		press = 0,
		moveX = 0,
		clock = 0,
		target = nil,
	}
end

local function look(d)
	local v = { mobs = {}, shots = {}, potions = {} }
	for _, m in d.mobs do
		if m.state ~= "dead" then
			table.insert(v.mobs, {
				id = m.id,
				kind = m.kind,
				x = m.x,
				y = m.y,
				dir = m.dir,
				state = m.state,
				t = m.t,
				dur = m.dur,
				move = m.move,
				notes = m.notes,
			})
		end
	end
	for _, s in d.shots do
		if not s.friendly then
			table.insert(v.shots, { id = s.id, x = s.x, y = s.y, vx = s.vx, vy = s.vy, g = s.g })
		end
	end
	for _, p in d.potions do
		table.insert(v.potions, { x = p.x })
	end
	return v
end

-- Combina um desvio para daqui a `wait` segundos, com erro humano.
local function plan(p, key, wait: number, act: string, dir: number?)
	p.plans[key] = { at = p.clock + math.max(0, wait + gauss() * p.sloppy), act = act, dir = dir }
end

local function watch(p, v, h)
	local lag = p.delay * STEP
	for _, m in v.mobs do
		if m.state ~= "windup" then
			if p.plans[m.id] == "visto" then
				p.plans[m.id] = nil
			end
			continue
		end
		if p.plans[m.id] then
			continue
		end
		p.plans[m.id] = "visto"
		if random() > p.notice then
			continue
		end
		local dist = math.abs(m.x - h.x)
		local left = m.dur - m.t - lag -- quanto falta, descontando o atraso do olho
		if m.kind == "chefe" then
			if m.move == "roots" then
				plan(p, m.id, left - 0.15, if random() < p.notice then "jump" else "dash")
			elseif m.move == "swipe" and dist < 18 then
				plan(
					p,
					m.id,
					left - 0.12,
					if dist > 7 and random() < p.notice then "dash" else "through"
				)
			elseif m.move == "charge" and dist < 60 then
				local arrive = left + math.max(0, dist - 5) / 46
				plan(p, m.id, arrive - 0.14, if random() < 0.6 then "jump" else "through")
			elseif m.move == "fruit" then
				plan(p, m.id, left + dist / 34 - 0.22, "jump")
			end
		elseif m.kind ~= "guaxinim" and m.move ~= "spores" and dist < 17 then
			plan(p, m.id, left + dist / 90, if random() < 0.55 then "jump" else "through")
		end
	end
	for _, s in v.shots do
		local key = -s.id
		if p.plans[key] then
			continue
		end
		if s.vx == 0 or s.g > 0 then
			-- cai do céu ou em arco: vê onde vai cair e sai de lado
			local fall = if s.g > 0
				then (s.vy + math.sqrt(math.max(0, s.vy * s.vy + 2 * s.g * (s.y - h.y)))) / s.g
				else (s.y - h.y) / math.max(1, -s.vy)
			local land = s.x + s.vx * fall
			if fall - lag < 0.5 and math.abs(land - h.x) < 2.5 then
				p.plans[key] = "visto"
				if random() < p.notice then
					plan(p, key, 0, "step", if land > h.x then -1 else 1)
				end
			end
			continue
		end
		if (h.x - s.x) * s.vx < 0 then
			continue
		end
		local eta = math.abs(h.x - s.x) / math.max(10, math.abs(s.vx)) - lag
		if eta < 0.6 then
			p.plans[key] = "visto"
			if random() < p.notice then
				plan(
					p,
					key,
					eta - 0.18,
					if random() < 0.6 then "jump" else "through",
					-math.sign(s.vx)
				)
			end
		end
	end
end

local function decide(p, v, d)
	local h = d.hero
	local left, right = Dungeon.bounds(d)
	local near, far = nil, 1e9
	local crowd = 0
	for _, m in v.mobs do
		local dist = math.abs(m.x - h.x) + math.abs(m.y - h.y) * 0.7
		if dist < far then
			near, far = m, dist
		end
		if dist < 16 then
			crowd += 1
		end
	end
	p.target, p.crowd = near, crowd
	if not near then
		p.moveX = 1
		return
	end
	local dx = near.x - h.x
	local side = if dx >= 0 then 1 else -1
	local gap = math.abs(dx)
	local reach = if near.y > h.y + 5 then 22 else 24
	p.moveX = if gap > reach then side else 0
	p.jump, p.drop, p.escape, p.dash = false, false, false, false
	if p.skill < 0 then
		-- a torre só anda até o alvo entrar no alcance e só pula para acertar no alto
		p.jump = if p.skill == -2
			then h.jumps < 2
			else near.y > h.y + 5 and gap < 26 and random() < 0.4
		return
	elseif p.skill == 0 then
		-- quem só aperta botão anda, pula e corre sem olhar os avisos
		local luck = random()
		p.moveX = if gap > reach or luck < 0.4 then side elseif luck < 0.65 then -side else 0
		p.jump, p.dash = random() < 0.1, random() < 0.05
	end
	if near.y > h.y + 5 and gap < 17 then
		p.jump = random() < 0.4
	elseif near.y < h.y - 5 and not h.air then
		p.drop = random() < 0.5
	end
	if random() < p.skill * 1.1 then -- manter distância é o que separa quem sabe
		local want = if near.kind == "chefe" then 16 else 13
		if gap < want then
			local wall = if side > 0 then h.x - left else right - h.x
			if wall > 5 then
				p.moveX = -side
			else
				p.escape = true -- encurralada: passa por cima
				p.moveX = side
			end
		elseif random() < 0.12 then
			p.jump = true
		end
		if h.hp < h.maxHp * 0.7 and gap > 10 then
			for _, potion in v.potions do
				p.moveX = if potion.x > h.x then 1 else -1
			end
		end
	elseif random() < 0.05 then
		p.jump = true
	end
end

-- Qual especial usar agora. Quem não sabe jogar aperta qualquer um; quem sabe olha as
-- notas: junta várias num bando antes do Coro, cinco num só antes do Refrão, e usa a
-- onda para juntar quem está espalhado.
local function pickSkill(p, v, h, near)
	local bars = math.floor(h.mana / Config.BAR)
	if bars == 0 then
		return 0
	elseif random() > p.skill * 1.05 then
		return if random() < 0.12 then random(1, bars) else 0
	end
	local marked, total, most, foes, low, high = 0, 0, 0, 0, 1e9, -1e9
	for _, m in v.mobs do
		if math.abs(m.x - h.x) < Config.NOTES.SIGHT and m.state ~= "spawn" then
			foes += 1
			low, high = math.min(low, m.x), math.max(high, m.x)
			if m.notes > 0 then
				marked += 1
				total += m.notes
				most = math.max(most, m.notes)
			end
		end
	end
	-- escolhe um plano (juntar barras ou gastar já) e segue até usar
	local many = foes >= 3
	p.goal = p.goal or (if many then random(1, 3) elseif random() < 0.6 then 1 else 3)
	local good = {
		most == 5 or total >= 7,
		many and high - low > 10 and marked < foes,
		marked >= 3 or (foes <= 2 and most == 5),
	}
	for level = bars, 1, -1 do
		if good[level] and (level == p.goal or bars == 3) then
			p.goal = nil
			return level
		end
	end
	if not many and p.goal == 2 then
		p.goal = nil -- o bando acabou: a onda já não compensa
	end
	return 0
end

local function play(p, d)
	local out, h = Dungeon.noInput(), d.hero
	p.clock += STEP
	table.insert(p.views, look(d))
	local v = if #p.views > p.delay then table.remove(p.views, 1) else p.views[1]
	watch(p, v, h)
	p.think -= STEP
	if p.think <= 0 then
		p.think = 0.16 + random() * 0.14
		decide(p, v, d)
		if p.jump then
			out.jump = true
		elseif p.drop then
			out.jump, out.down = true, true
		elseif p.escape then
			out.jump = not h.air
			out.dash = h.air
		end
		out.dash = out.dash or p.dash
	end
	out.x = p.moveX
	p.press -= STEP
	local near = p.target
	if near and p.press <= 0 then
		p.press = 0.13 + random() * 0.12
		local dx = near.x - h.x
		if math.abs(dx) < 31 then
			out.attack = true
			if out.x == 0 and dx ~= 0 then
				out.x = math.sign(dx)
			end
			out.skill = pickSkill(p, v, h, near)
		end
	end
	-- quem sabe emenda corrida + ataque no meio do combo (chute com embalo) às vezes
	if p.slide and p.clock >= p.slide then
		p.slide = nil
		out.attack = true
	elseif
		near
		and out.attack
		and out.skill == 0
		and p.skill > 0
		and near.kind ~= "chefe"
		and h.dashCd <= 0
		and h.atk
		and string.sub(h.atk, 1, 1) == "g"
		and math.abs(near.x - h.x) < 15
		and random() < 0.12 * p.skill
	then
		out.attack, out.dash = false, true
		out.x = if near.x > h.x then 1 else -1
		p.slide = p.clock + math.max(0.05, 0.13 + gauss() * p.sloppy * 0.5)
	end
	for key, todo in p.plans do
		if type(todo) == "table" and p.clock >= todo.at then
			p.plans[key] = "visto"
			out.attack = false
			if todo.act == "jump" then
				out.jump = true
			elseif todo.act == "step" then
				p.moveX, p.think = todo.dir, 0.18 -- um passo para o lado basta
				out.x = todo.dir
			else
				out.dash = true
				local dir = todo.dir or (if near and near.x < h.x then -1 else 1)
				local left, right = Dungeon.bounds(d)
				if todo.act == "dash" and (if dir > 0 then h.x - left else right - h.x) > 14 then
					dir = -dir
				end
				out.x = dir
			end
		end
	end
	return out
end

local function ok(n)
	return n == n and math.abs(n) < 1e4
end

local function check(d)
	local h, l, r = d.hero, Dungeon.bounds(d)
	assert(ok(h.x) and ok(h.y) and h.x >= l - 1e-6 and h.x <= r + 1e-6, "heroína fora da fase")
	assert(h.y >= 0 and h.y <= Config.CEILING, "heroína fora da altura")
	assert(
		h.hp >= 0 and h.hp <= h.maxHp and h.mana >= 0 and h.mana <= 300,
		"vida ou mana inválida"
	)
	for _, m in d.mobs do
		assert(ok(m.x) and ok(m.y) and m.x >= 0 and m.x <= Dungeon.LENGTH, `{m.kind} fora da fase`)
		assert(m.y >= 0 and m.y <= Config.CEILING, `{m.kind} fora da altura`)
	end
	assert(#d.mobs < 30 and #d.shots < 80, "acumulou coisa demais")
end

-- Conjunto completo de uma raridade, com peças saídas do baú de verdade.
local sets = {}
local function gear(rarity: string, level: number)
	local key = rarity .. level
	if rarity == "nada" then
		return { hp = 0, power = 0, mana = 0 }
	elseif not sets[key] then
		local catalog, bag, need = {}, Loot.newBag(), 0
		for slot, piece in Outfits.SETS.guardia do
			table.insert(catalog, { id = piece, slot = slot, set = "guardia" })
			need += 1
		end
		table.sort(catalog, function(a, b)
			return a.id < b.id
		end)
		local seed = 0
		while need > 0 do
			seed += 1
			assert(seed < 20000, `não existe armadura "{rarity}"`)
			for _, item in Loot.chest(Loot.newBag(), catalog, level, "SS", seed) do
				if item.rarity == rarity and not bag.equipped[item.slot] then
					item.uid = need
					table.insert(bag.items, item)
					Loot.equip(bag, need)
					need -= 1
				end
			end
		end
		sets[key] = Loot.stats(bag)
	end
	return sets[key]
end

local function run(mission, save, skill, seed, plus, champion)
	math.randomseed(seed)
	local d, p = Dungeon.new(mission, save, seed, { champion = champion }), human(skill)
	local t, banked, deaths = 0, 0, {}
	local hero = d.hero
	hero.maxHp += plus.hp
	hero.hp = hero.maxHp
	hero.power += plus.power
	hero.mana = math.min(Config.BAR * Config.BARS, hero.mana + plus.mana)
	while not d.won and not d.lost do
		Dungeon.step(d, play(p, d), STEP)
		t += STEP
		for _, e in d.events do
			if e.kind == "dead" then
				table.insert(deaths, d.area)
			end
		end
		table.clear(d.events)
		check(d)
		assert(t < 900, `fase travou: missão {mission} trecho {d.area} semente {seed}`)
		-- igual ao Game.luau: o XP entra na hora e subir de nível cura um pouco
		if d.xp > banked then
			local h, before = d.hero, d.hero.maxHp
			if Progress.gain(save, d.xp - banked) > 0 then
				h.maxHp, h.power = Progress.maxHp(save) + plus.hp, Progress.power(save) + plus.power
				if h.state ~= "dead" then
					h.hp = math.min(h.maxHp, h.hp + (h.maxHp - before) + math.floor(h.maxHp * 0.3))
				end
			end
			banked = d.xp
		end
	end
	return d, t, deaths
end

local args = table.clone(require("@lune/process").args)
local at = table.find(args, "campeao")
local champion = at ~= nil
if at then
	table.remove(args, at)
end
local only, N, missions, rarity =
	tonumber(args[1] or ""),
	tonumber(args[2] or "") or 24,
	tonumber(args[3] or "") or 4,
	args[4] or "nada"
if rarity ~= "nada" then
	local a, b = gear(rarity, 1), gear(rarity, missions)
	print(
		`armadura {rarity}: missão 1 +{a.hp} vida +{a.power} força +{a.mana} mana; missão {missions} +{b.hp} +{b.power} +{b.mana}`
	)
end
print(
	"habil. missão | 1ª vez: passa  vidas perdidas  minutos | todas: tentativas  vidas/partida  apanha/min  vence o chefe | nível  combo"
)
for _, skill in if only then { only } else { 0, 0.5, 0.9 } do
	local stats = {}
	for n = 1, N do
		local save = Progress.new()
		for mission = 1, missions do
			local r = stats[mission]
				or {
					first = 0,
					firstLost = 0,
					firstT = 0,
					tries = 0,
					lost = 0,
					hurts = 0,
					t = 0,
					boss = 0,
					level = 0,
					combo = 0,
					bossDeaths = 0,
				}
			stats[mission] = r
			local tries, won = 0, false
			while
				champion
				and not run(mission, save, skill, random(1, 1e6), gear(rarity, mission)).won
			do
			end
			while not won do
				tries += 1
				assert(tries < 60, `missão {mission} impossível para habilidade {skill}`)
				local d, t, deaths = run(
					mission,
					save,
					skill,
					n * 7919 + mission * 101 + tries * 977,
					gear(rarity, mission),
					champion
				)
				won = d.won
				if tries == 1 then
					r.first += if won then 1 else 0
					r.firstLost += #deaths
					r.firstT += t
				end
				r.lost += #deaths
				r.hurts += d.hero.hurts
				r.t += t
				r.boss += if d.area == Dungeon.ROOMS then 1 else 0
				for _, area in deaths do
					r.bossDeaths += if area == Dungeon.ROOMS then 1 else 0
				end
				r.combo = math.max(r.combo, d.hero.maxCombo)
			end
			r.tries += tries
			r.level += save.level
		end
	end
	for m, r in stats do
		-- faixas largas: avisam quando uma mudança estraga a dificuldade da 1ª missão
		if m == 1 and N >= 24 and rarity == "nada" and not champion then
			local pass, lost = r.first / N, r.firstLost / N
			if skill < 0 then
				assert(pass < 0.3, "ficar parada atirando está vencendo")
			elseif skill == 0 then
				assert(
					pass > 0.35 and pass < 0.9 and lost > 1.2,
					`missão 1 fora da faixa: {pass} {lost}`
				)
			elseif skill <= 0.5 then
				assert(
					r.tries / N < 3 and lost > 0.4 and lost < 2,
					`missão 1 fora da faixa: {lost}`
				)
			else
				assert(pass > 0.9 and lost < 1, `missão 1 fora da faixa: {pass} {lost}`)
			end
		end
		print(
			string.format(
				"%6.1f %6d | %13d%% %15.1f %8.1f | %17.1f %14.1f %11.1f %8d%% (%d%% das mortes) | %5.1f %6d",
				skill,
				m,
				r.first / N * 100,
				r.firstLost / N,
				r.firstT / N / 60,
				r.tries / N,
				r.lost / r.tries,
				r.hurts / r.t * 60,
				N / r.boss * 100,
				r.bossDeaths / math.max(1, r.lost) * 100,
				r.level / N,
				r.combo
			)
		)
	end
end
print("OK")
