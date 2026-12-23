--!nocheck
-- Confere Rank.luau e mostra em que letra cada tipo de jogador termina:
-- lune run tests/rank [partidas por perfil]
local Dungeon = require("../src/shared/Dungeon")
local Config = require("../src/shared/Config")
local Progress = require("../src/shared/Progress")
local Rank = require("../src/shared/Rank")

local STEP = Config.STEP
local random = math.random
local LETTERS = { "F", "E", "D", "C", "B", "A", "S", "SS" }
local ORDER = {}
for i, l in LETTERS do
	ORDER[l] = i
end

-- Contas ---------------------------------------------------------------------

do
	local r = Rank.new()
	assert(Rank.letter(r) == "C", "tem que começar em C")
	local before = r.score
	for _, kind in { "swing", "spawn", "warn", "heal", "area", "open", "nada" } do
		Rank.event(r, kind, "", 50)
	end
	assert(r.score == before, "evento desconhecido mexeu no rank")

	-- andando entre salas não perde; parada na luta perde, mas só depois de um tempo
	for _ = 1, 60 * 30 do
		Rank.update(r, 1 / 60, false)
	end
	assert(r.score == before, "andar entre salas tirou ponto")
	for _ = 1, 60 * 2 do
		Rank.update(r, 1 / 60, true)
	end
	assert(r.score == before, "tirou ponto cedo demais")
	for _ = 1, 60 * 5 do
		Rank.update(r, 1 / 60, true)
	end
	assert(r.score < before, "ficar parada na luta não tirou ponto")

	-- limites, nos dois sentidos
	for _ = 1, 100 do
		Rank.event(r, "hurt", "", 0)
		Rank.event(r, "dead", "", 0)
	end
	assert(r.score == 0 and Rank.letter(r) == "F" and Rank.progress(r) == 0, "piso errado")
	for _ = 1, 20000 do
		Rank.update(r, 0.2, true)
		Rank.event(r, "hit", "", 200)
		local p = Rank.progress(r)
		assert(p >= 0 and p <= 1, "progresso fora de 0..1")
	end
	assert(Rank.letter(r) == "SS" and Rank.progress(r) == 1, "teto errado")
	assert(r.best == r.score, "best não acompanhou")
	Rank.event(r, "hurt", "", 0)
	assert(r.best > r.score, "best não pode cair")
	for i, l in LETTERS do
		r.score = (i - 1) * 100
		assert(Rank.letter(r) == l and Rank.progress(r) == 0, `limite da letra {l}`)
	end

	-- a mesma luta com flechas que acertam 4x mais não pode render 4x mais
	local function gain(perSecond)
		local a = Rank.new()
		for _ = 1, 10 * perSecond do
			Rank.update(a, 1 / perSecond, true)
			Rank.event(a, "hit", "", 20)
		end
		return a.score - Rank.new().score
	end
	assert(gain(12) < gain(3) * 1.4, "rajada rende demais")

	local want = { B = 0.03, A = 0.06, S = 0.1, SS = 0.15 }
	for _, l in LETTERS do
		assert(Rank.bonus(l) == (want[l] or 0), `bônus de {l}`)
	end
end

-- Jogador simulado: cópia do de tests/sim.luau ---------------------------------
-- (se ele mudar lá, vale copiar de novo: os números de Rank dependem disso)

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
			})
		end
	end
	for _, s in d.shots do
		if not s.friendly then
			table.insert(v.shots, { id = s.id, x = s.x, y = s.y, vx = s.vx, vy = s.vy })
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
			elseif m.move == "fruit" then
				plan(p, m.id, left + dist / 34 - 0.22, "jump")
			end
		elseif m.kind ~= "guaxinim" and dist < 17 then
			plan(p, m.id, left + dist / 90, if random() < 0.55 then "jump" else "through")
		end
	end
	for _, s in v.shots do
		local key = -s.id
		if p.plans[key] or (h.x - s.x) * s.vx < 0 then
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
			local bars = math.floor(h.mana / Config.BAR)
			local worth = near.kind == "chefe" or p.crowd >= 2 or bars == 3
			if bars > 0 and random() < (if p.skill > 0 and worth then 0.35 else 0.12) then
				out.skill = random(1, bars)
			end
		end
	end
	-- quem sabe emenda corrida + ataque no meio do combo (crítico) de vez em quando
	if p.crit and p.clock >= p.crit then
		p.crit = nil
		out.attack = true
	elseif
		near
		and out.attack
		and p.skill > 0
		and h.dashCd <= 0
		and h.atk
		and string.sub(h.atk, 1, 1) == "g"
		and random() < 0.15 * p.skill
	then
		out.attack, out.dash = false, true
		out.x = if near.x > h.x then -1 else 1
		p.crit = p.clock + math.max(0.05, 0.13 + gauss() * p.sloppy * 0.5)
	end
	for key, todo in p.plans do
		if type(todo) == "table" and p.clock >= todo.at then
			p.plans[key] = "visto"
			out.attack = false
			if todo.act == "jump" then
				out.jump = true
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

-- Partidas de verdade --------------------------------------------------------

local PROFILES = {
	{ name = "só aperta botão", skill = 0 },
	{ name = "iniciante", skill = 0.25 },
	{ name = "comum", skill = 0.5 },
	{ name = "bom", skill = 0.9 },
	{ name = "excelente", skill = 1, sloppy = 0.01 },
}

local function run(mission, who, seed)
	math.randomseed(seed)
	-- nível típico da campanha em cada missão
	local save = Progress.new()
	save.level = 1 + (mission - 1) * 3
	local d, r, p = Dungeon.new(mission, save, seed), Rank.new(), human(who.skill)
	p.sloppy = who.sloppy or p.sloppy
	local n = { t = 0, hit = 0, hurt = 0, dead = 0, perfect = 0, banked = 0 }
	while not d.won and not d.lost do
		Dungeon.step(d, play(p, d), STEP)
		n.t += STEP
		assert(n.t < 900, "fase travou")
		for _, e in d.events do
			Rank.event(r, e.kind, e.tag, d.hero.combo)
			if n[e.kind] then
				n[e.kind] += 1
			end
		end
		table.clear(d.events)
		Rank.update(r, STEP, not d.open and Dungeon.living(d) > 0)
		-- igual ao Game.luau: o XP entra na hora e subir de nível cura um pouco
		if d.xp > n.banked then
			local h, before = d.hero, d.hero.maxHp
			if Progress.gain(save, d.xp - n.banked) > 0 then
				h.maxHp, h.power = Progress.maxHp(save), Progress.power(save)
				if h.state ~= "dead" then
					h.hp = math.min(h.maxHp, h.hp + (h.maxHp - before) + math.floor(h.maxHp * 0.3))
				end
			end
			n.banked = d.xp
		end
	end
	return d, r, n
end

local N = tonumber(require("@lune/process").args[1] or "") or 40
print(
	"perfil            F   E   D   C   B   A   S  SS | pontos  melhor | acerta/s  apanha/min  quedas  perfeitas  vence"
)
local counts = {}
for p, who in PROFILES do
	local count, s =
		{}, { score = 0, best = 0, t = 0, hit = 0, hurt = 0, dead = 0, perfect = 0, won = 0 }
	for i = 1, N do
		local d, r, n = run((i - 1) % 4 + 1, who, i * 7919 + p * 101)
		s.won += if d.won then 1 else 0
		s.score += r.score
		s.best += r.best
		for _, key in { "t", "hit", "hurt", "dead", "perfect" } do
			s[key] += n[key]
		end
		local l = Rank.letter(r)
		count[l] = (count[l] or 0) + 1
	end
	counts[p] = count
	local line = who.name .. string.rep(" ", 16 - utf8.len(who.name))
	for _, l in LETTERS do
		line ..= string.format("%4d", count[l] or 0)
	end
	print(
		line
			.. string.format(
				" | %6.0f %7.0f | %8.1f %11.1f %7.1f %10.1f %5.0f%%",
				s.score / N,
				s.best / N,
				s.hit / s.t,
				s.hurt / s.t * 60,
				s.dead / N,
				s.perfect / N,
				s.won / N * 100
			)
	)
end
-- Metas do Rank, com folga para a sorte. Se quebrar depois de mexer na luta,
-- ajuste os números do começo de Rank.luau.
local function share(p, from, to)
	local sum = 0
	for i = ORDER[from], ORDER[to] do
		sum += counts[p][LETTERS[i]] or 0
	end
	return sum / N
end
if N >= 40 then
	assert(share(1, "F", "C") >= 0.8, "só apertar botão está rendendo rank alto")
	assert(share(3, "B", "A") >= 0.4, "o jogador comum não termina em B ou A")
	assert(share(3, "S", "SS") <= 0.12, "S está fácil para o jogador comum")
	assert(share(4, "S", "SS") >= 0.1, "S está impossível para quem joga bem")
	assert(share(5, "SS", "SS") <= 0.15, "SS deixou de ser raro")
end
print("OK")
