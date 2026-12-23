--!strict
-- Regras da masmorra: fase lateral 2D, monstros em bando e chefe no fim.
-- Não usa nada do Roblox: recebe botões e avança o tempo. Dá para testar fora
-- do Studio e, no futuro, rodar igual no servidor para jogar em grupo.

local Config = require("./Config")
local Progress = require("./Progress")
local Stage = require("./Stage")

export type Input = {
	x: number, -- -1 esquerda, 1 direita
	down: boolean,
	attack: boolean, -- apertou agora
	hold: boolean, -- está segurando
	jump: boolean,
	dash: boolean,
	skill: number, -- 0 = nenhum
}

export type Body = {
	x: number,
	y: number,
	vx: number,
	vy: number,
	air: boolean,
	drop: number, -- tempo atravessando plataforma para baixo
}

export type Hero = Body & {
	dir: number,
	hp: number,
	maxHp: number,
	mana: number,
	power: number,
	state: string, -- idle | attack | charge | dash | hurt | dead
	t: number,
	atk: string?,
	swing: number, -- número do golpe, para não acertar o mesmo monstro 2 vezes
	tick: number,
	landed: boolean,
	inv: number,
	dashCd: number,
	moving: boolean,
	bufA: number,
	bufJ: number,
	bufD: number,
	bufS: number,
	skill: number,
	combo: number,
	comboT: number,
	jumps: number,
	holdT: number,
	charge: number, -- barras já carregadas
	rooted: boolean,
	lives: number,
	maxCombo: number,
	hurts: number,
	aim: number, -- ângulo do último tiro, em radianos (+ = para cima)
	airShots: number, -- tiros já dados desde que saiu do chão
	dashX: number, -- para que lado apontava ao apertar a corrida
	boost: boolean, -- correu saindo do combo: o chute deslizante bate mais forte
	tuned: boolean, -- esquiva perfeita: a próxima flecha deixa mais notas
	tapT: number, -- há quanto tempo tocou a direção (vinha solta)
	tapMob: number, -- quem estava ao alcance do agarrão nesse toque
	lastX: number,
	held: number, -- quem ela está segurando
	hover: number, -- quanto tempo anda no ar; alto = os monstros vão buscar
}

export type Mob = Body & {
	id: number,
	kind: string,
	dir: number,
	hp: number,
	maxHp: number,
	damage: number,
	state: string, -- spawn | walk | windup | strike | rest | stun | dead
	t: number,
	dur: number,
	hitBy: number,
	struck: boolean,
	move: string, -- golpe do chefe
	moving: boolean,
	juggle: number, -- golpes seguidos que levou (no chefe: patadas/frutas que já saíram)
	summoned: boolean,
	armor: number, -- tempo sem cambalear: leva dano, mas avança
	calm: number, -- há quanto tempo não apanha
	thrown: number, -- golpe do arremesso enquanto voa (0 = não)
	side: number, -- campeão: de que lado tenta cercar
	notes: number, -- notas do Eco girando nele
	noteT: number, -- quanto falta para elas sumirem
	recent: { number }, -- dano dos últimos golpes, para o Refrão repetir
	noticed: boolean, -- já percebeu a heroína
}

export type Shot = {
	id: number,
	x: number,
	y: number,
	vx: number,
	vy: number,
	kind: string, -- arrow | strong | wave | stone | fruit | spore
	life: number,
	damage: number, -- só dos inimigos; as flechas usam atk
	friendly: boolean,
	swing: number,
	atk: string,
	hits: { [number]: boolean }, -- quem esta flecha já acertou
	boost: boolean,
	notes: number, -- quantas notas deixa ao acertar
	back: boolean, -- onda já voltando
	carry: number, -- notas que a onda está trazendo
	memory: { number }, -- e os golpes que vieram com elas
	g: number, -- gravidade do projétil (0 = voa reto)
}

export type Potion = Body & { id: number, life: number }
export type Echo = { t: number, id: number, damage: number, order: number }
export type Event = { kind: string, id: number, x: number, y: number, amount: number, tag: string }

export type Dungeon = {
	mission: number,
	champion: boolean,
	lastWarn: number, -- campeão: quando e de que lado veio o último ataque
	lastSide: number,
	seed: number,
	hero: Hero,
	mobs: { Mob },
	shots: { Shot },
	potions: { Potion },
	echoes: { Echo }, -- golpes que o Refrão ainda vai repetir
	platforms: { Stage.Platform },
	area: number,
	wave: number,
	started: boolean, -- os monstros deste trecho já apareceram
	open: boolean, -- trecho limpo, pode avançar
	won: boolean,
	lost: boolean,
	time: number,
	freeze: number, -- segundos que faltam com o mundo parado
	freezeDur: number, -- duração total desta parada
	freezeKind: string, -- "skill" (pose do especial) | "hit" (pausa no impacto) | ""
	paused: number, -- último golpe que já deu a sua pausa
	slow: number,
	nextId: number,
	xp: number,
	kills: number,
	events: { Event },
}

local A = Config.ATTACKS
local AREA = Stage.WIDTH
local ROOMS = #Stage.rooms
local CHAMPION = Config.CHAMPION
local NOTES = Config.NOTES
local CHARGE_SPEED = 46 -- investida do chefe no modo campeão
local SHOULDER = 2.6 -- altura de onde sai a flecha
local AIM_REACH = 32

local Dungeon = {
	LENGTH = AREA * ROOMS,
	ROOMS = ROOMS,
}

function Dungeon.noInput(): Input
	return {
		x = 0,
		down = false,
		attack = false,
		hold = false,
		jump = false,
		dash = false,
		skill = 0,
	}
end

local function roll(d: Dungeon): number
	d.seed = (d.seed * 48271) % 2147483647
	return d.seed / 2147483647
end

local function id(d: Dungeon): number
	d.nextId += 1
	return d.nextId
end

local function emit(
	d: Dungeon,
	kind: string,
	who: number,
	x: number,
	y: number,
	amount: number?,
	tag: string?
)
	table.insert(
		d.events,
		{ kind = kind, id = who, x = x, y = y, amount = amount or 0, tag = tag or "" }
	)
end

function Dungeon.new(
	mission: number,
	save: Progress.Save,
	seed: number,
	options: { champion: boolean? }?
): Dungeon
	local maxHp = Progress.maxHp(save)
	local d: Dungeon = {
		mission = mission,
		champion = options ~= nil and options.champion == true,
		lastWarn = -9,
		lastSide = 0,
		seed = seed % 2147483646 + 1,
		hero = {
			x = 8,
			y = 0,
			vx = 0,
			vy = 0,
			air = false,
			drop = 0,
			dir = 1,
			hp = maxHp,
			maxHp = maxHp,
			mana = Config.BAR,
			power = Progress.power(save),
			state = "idle",
			t = 0,
			atk = nil,
			swing = 0,
			tick = 0,
			landed = false,
			inv = 0,
			dashCd = 0,
			moving = false,
			bufA = 0,
			bufJ = 0,
			bufD = 0,
			bufS = 0,
			skill = 0,
			combo = 0,
			comboT = 0,
			jumps = 0,
			holdT = 0,
			charge = 0,
			rooted = false,
			lives = Config.LIVES,
			maxCombo = 0,
			hurts = 0,
			aim = 0,
			airShots = 0,
			dashX = 0,
			boost = false,
			tuned = false,
			hover = 0,
			tapT = 9,
			tapMob = 0,
			lastX = 0,
			held = 0,
		},
		mobs = {},
		shots = {},
		potions = {},
		echoes = {},
		platforms = {},
		area = 1,
		wave = 0,
		started = false,
		open = false,
		won = false,
		lost = false,
		time = 0,
		freeze = 0,
		freezeDur = 0,
		freezeKind = "",
		paused = 0,
		slow = 0,
		nextId = 0,
		xp = 0,
		kills = 0,
		events = {},
	}
	for i, room in Stage.rooms do
		local x0 = (i - 1) * AREA
		for _, p in room.platforms do
			table.insert(d.platforms, { x1 = x0 + p.x1, x2 = x0 + p.x2, y = p.y })
		end
	end
	return d
end

local function mobPower(d: Dungeon): number
	if d.champion then
		return CHAMPION.POWER + CHAMPION.POWER_STEP * (d.mission - 1)
	end
	return if d.mission == 2 then Config.SECOND_POWER else Progress.mobPower(d.mission)
end

local function spawn(d: Dungeon, kind: string, x: number, y: number)
	local def = Config.MOBS[kind]
	local hp =
		math.floor(def.hp * Progress.mobHp(d.mission) * (if d.champion then CHAMPION.HP else 1))
	local mob: Mob = {
		x = x,
		y = y,
		vx = 0,
		vy = 0,
		air = y > 0,
		drop = 0,
		id = id(d),
		kind = kind,
		dir = -1,
		hp = hp,
		maxHp = hp,
		damage = math.floor(def.damage * mobPower(d)),
		state = "spawn",
		t = 0,
		dur = 0.5 + roll(d) * 0.5,
		hitBy = 0,
		struck = false,
		move = "smash",
		moving = false,
		juggle = 0,
		summoned = false,
		armor = 0,
		calm = 0,
		noticed = false,
		notes = 0,
		noteT = 0,
		recent = {},
		thrown = 0,
		side = if d.nextId % 2 == 0 then 1 else -1,
	}
	table.insert(d.mobs, mob)
	emit(d, "spawn", mob.id, x, y + 2, 0, kind)
end

local function spawnWave(d: Dungeon)
	local x0 = (d.area - 1) * AREA
	d.wave += 1
	for _, one in Stage.rooms[d.area].waves[d.wave] do
		spawn(d, one.kind, x0 + one.x, one.y)
		if one.kind == "chefe" then
			emit(d, "boss", 0, x0 + one.x, 0)
		end
	end
	-- em dificuldades maiores entra reforço; na 2ª é sempre o mais fraco, para a
	-- subida não ser um paredão para quem está começando
	if d.area < ROOMS then
		for i = 1, math.min(4, d.mission - 1) do
			spawn(
				d,
				if d.mission == 2 or roll(d) < 0.5 then "geleca" else "cogumelo",
				x0 + 24 + i * 9,
				0
			)
		end
	end
end

-- Limites por onde o herói pode andar agora.
function Dungeon.bounds(d: Dungeon): (number, number)
	local left = (d.area - 1) * AREA
	local right = if d.open and d.area < ROOMS then Dungeon.LENGTH else d.area * AREA
	return left + 1.5, right - 1.5
end

local function fall(d: Dungeon, b: Body, gravity: number, dt: number): boolean
	b.drop = math.max(0, b.drop - dt)
	if not b.air then
		-- saiu da beirada?
		if b.y > 0 then
			local on = false
			for _, p in d.platforms do
				if math.abs(p.y - b.y) < 0.01 and b.x >= p.x1 - 0.8 and b.x <= p.x2 + 0.8 then
					on = true
				end
			end
			if not on or b.drop > 0 then
				b.air = true
			end
		end
		if not b.air then
			return false
		end
	end
	local before = b.y
	b.vy -= gravity * dt
	b.y += b.vy * dt
	if b.y > Config.CEILING then
		b.y, b.vy = Config.CEILING, math.min(b.vy, 0)
	end
	if b.vy <= 0 then
		if b.drop <= 0 then
			for _, p in d.platforms do
				if before >= p.y and b.y <= p.y and b.x >= p.x1 - 0.8 and b.x <= p.x2 + 0.8 then
					b.y, b.vy, b.air = p.y, 0, false
					return true
				end
			end
		end
		if b.y <= 0 then
			b.y, b.vy, b.air = 0, 0, false
			return true
		end
	end
	return false
end

local function setHero(h: Hero, state: string)
	h.state = state
	h.t = 0
	h.charge = 0
	if state ~= "attack" then
		h.atk = nil
	end
end

local function setMob(m: Mob, state: string, dur: number)
	m.state = state
	m.t = 0
	m.dur = dur
	m.struck = false
end

local function alive(m: Mob): boolean
	return m.state ~= "dead" and m.state ~= "spawn"
end

-- Monstro mais perto; `dir` limita a um lado (0 = os dois).
local function nearest(d: Dungeon, dir: number, reach: number): Mob?
	local h = d.hero
	local best: Mob? = nil
	local far = reach
	for _, m in d.mobs do
		local dx = m.x - h.x
		if alive(m) and dx * dir >= 0 and math.abs(dx) < far then
			best, far = m, math.abs(dx)
		end
	end
	return best
end

-- Vira para onde o jogador aponta. Se ali não há ninguém e o perigo está nas
-- costas, atira no perigo e continua andando: é o "recuar atirando".
local function face(d: Dungeon, inp: Input)
	local h = d.hero
	if inp.x == 0 then
		return
	end
	local want = if inp.x > 0 then 1 else -1
	local back = nearest(d, want, AIM_REACH) == nil and nearest(d, -want, AIM_REACH) ~= nil
	h.dir = if back then -want else want
end

local function colado(d: Dungeon): boolean
	local h = d.hero
	for _, m in d.mobs do
		local dx = (m.x - h.x) * h.dir
		local near = Config.MOBS[m.kind].width / 2 + Config.KICK_NEAR
		if alive(m) and dx > -1 and dx < near and math.abs(m.y - h.y) < 4 then
			return true
		end
	end
	return false
end

local function gainMana(h: Hero, amount: number)
	h.mana = math.min(Config.BAR * Config.BARS, h.mana + amount)
end

local function startAttack(d: Dungeon, h: Hero, name: string)
	if string.sub(name, 1, 1) == "g" and colado(d) then
		name = "kick"
	end
	setHero(h, "attack")
	h.atk = name
	h.swing += 1
	h.tick = 0
	h.landed = false
	h.bufA = 0
	emit(d, "swing", 0, h.x, h.y + 3, h.dir, name)
end

-- Para o mundo inteiro. O relógio da partida (d.time) também para.
local function pause(d: Dungeon, seconds: number, kind: string)
	if seconds > d.freeze then
		d.freeze, d.freezeDur, d.freezeKind = seconds, seconds, kind
		emit(d, "freeze", 0, d.hero.x, d.hero.y + 3, seconds, kind)
	end
end

-- Tira vida, conta o combo e trata a morte. Devolve true se o monstro continua vivo.
local function hurtMob(
	d: Dungeon,
	m: Mob,
	damage: number,
	dir: number,
	tag: string,
	pose: string
): boolean
	local h = d.hero
	m.hp -= damage
	h.combo += 1
	h.maxCombo = math.max(h.maxCombo, h.combo)
	h.comboT = Config.COMBO_TIME
	emit(d, "hit", m.id, m.x, m.y + 2.5, damage, tag)
	emit(d, "impact", m.id, m.x, m.y + 2.5, dir, pose)
	if m.hp > 0 then
		return true
	end

	local boss = m.kind == "chefe"
	m.hp, m.notes = 0, 0
	m.vx, m.vy, m.air = dir * 20, 30, true
	setMob(m, "dead", if boss then 1.2 else 0.4)
	d.xp += math.floor(
		Config.MOBS[m.kind].xp
			* (1 + 0.3 * (d.mission - 1))
			* (if d.champion then CHAMPION.XP else 1)
	)
	d.kills += 1
	emit(d, "kill", m.id, m.x, m.y + 2.5, 0, m.kind)
	if boss then
		d.slow = 1.2
		for _, other in d.mobs do
			if other ~= m and other.state ~= "dead" then
				other.hp = 0
				setMob(other, "dead", 0.4)
			end
		end
		for _, s in d.shots do
			s.life = 0 -- somem no próximo passo; a lista pode estar sendo percorrida
		end
	elseif roll(d) < (if d.champion then CHAMPION.POTION else Config.POTION_CHANCE) then
		table.insert(d.potions, {
			x = m.x,
			y = m.y + 2,
			vx = 0,
			vy = 22,
			air = true,
			drop = 0,
			id = id(d),
			life = 12,
		})
	end
	return false
end

local function addNotes(d: Dungeon, m: Mob, count: number)
	m.notes = math.min(NOTES.MAX, m.notes + count)
	m.noteT = NOTES.TIME
	emit(d, "note", m.id, m.x, m.y + Config.MOBS[m.kind].height, m.notes)
end

local function vary(d: Dungeon, damage: number): number
	return math.max(1, math.floor(damage * (0.9 + roll(d) * 0.2) + 0.5))
end

-- Flecha ou chute da Lia: dano, nota, pausa no impacto e cambaleio.
local function damageMob(
	d: Dungeon,
	m: Mob,
	def: Config.Attack,
	dir: number,
	swing: number,
	boost: boolean,
	notes: number
)
	local damage = vary(d, def.damage * d.hero.power * (if boost then Config.SLIDE_BONUS else 1))
	local heavy = boost or def.heavy == true
	local lives = hurtMob(d, m, damage, dir, if heavy then "big" else "", def.pose)
	local boss = m.kind == "chefe"
	local stop = if boost then Config.SLIDE_PAUSE else def.freeze
	if stop > 0 and not boss and d.paused ~= swing then
		d.paused = swing
		pause(d, stop, "hit")
	end
	if not lives then
		return
	end
	table.insert(m.recent, damage)
	if #m.recent > NOTES.MAX then
		table.remove(m.recent, 1)
	end
	addNotes(d, m, notes)
	if boss then
		return -- o chefe não cambaleia: tem que desviar dele
	end

	local mob = Config.MOBS[m.kind]
	m.calm = 0
	m.juggle += 1
	if m.armor > 0 then
		return
	elseif m.juggle >= mob.poise then
		-- apanhou demais: para de cambalear e parte para cima
		m.juggle, m.armor = 0, Config.ARMOR_TIME
		emit(d, "armor", m.id, m.x, m.y + mob.height)
		if m.state == "stun" and not m.air then
			setMob(m, "walk", 0)
		end
		return
	elseif mob.tough and not heavy and (m.state == "windup" or m.state == "strike") then
		return
	end
	local hold = math.max(0.35, 1 - 0.06 * m.juggle)
	m.dir = -dir
	m.vx = dir * def.kx
	if def.ky ~= 0 or m.air then
		m.vy = if def.ky > 0 then def.ky * hold else 8
		m.air = true
	end
	setMob(m, "stun", def.stun * hold)
end

-- Cambaleio dos golpes de som. Não conta para a armadura nem passa por ela.
local function shake(m: Mob, stun: number, lift: number, heavy: boolean)
	local busy = m.state == "windup" or m.state == "strike"
	if m.kind == "chefe" or m.armor > 0 or (Config.MOBS[m.kind].tough and busy and not heavy) then
		return
	end
	m.vx = 0
	if lift > 0 or m.air then
		m.vy, m.air = math.max(lift, 8), true
	end
	setMob(m, "stun", stun)
end

local function inSight(d: Dungeon, m: Mob): boolean
	return alive(m) and m.notes > 0 and math.abs(m.x - d.hero.x) <= NOTES.SIGHT
end

local function hasNotes(d: Dungeon): boolean
	for _, m in d.mobs do
		if inSight(d, m) then
			return true
		end
	end
	return false
end

-- 1 barra: a floresta repete os últimos golpes em quem tem notas.
local function refrain(d: Dungeon)
	local R = Config.REFRAIN
	for _, m in d.mobs do
		if inSight(d, m) and #m.recent > 0 then
			for i = 1, m.notes do
				-- do mais antigo para o mais novo; com mais notas que golpes, repete o último
				local at = math.clamp(#m.recent - m.notes + i, 1, #m.recent)
				table.insert(d.echoes, {
					t = R.DELAY + (i - 1) * R.GAP,
					id = m.id,
					damage = m.recent[at] * R.POWER,
					order = i,
				})
			end
			m.notes = 0
		end
	end
end

-- 2 barras: a onda sai daqui; o resto é em stepWave.
local function sendWave(d: Dungeon)
	local h = d.hero
	local x = h.x + h.dir * 2
	table.insert(d.shots, {
		id = id(d),
		x = x,
		y = h.y + SHOULDER,
		vx = h.dir * Config.WAVE.SPEED,
		vy = 0,
		kind = "wave",
		life = 4,
		damage = 0,
		friendly = true,
		swing = h.swing,
		atk = "s2",
		hits = {},
		boost = false,
		notes = Config.WAVE.NOTES,
		back = false,
		carry = 0,
		memory = {},
		g = 0,
	})
end

-- 3 barras: todo marcado solta uma onda ao mesmo tempo.
local function chorus(d: Dungeon)
	local C = Config.CHORUS
	local voices: { Mob }, plan: { { m: Mob, damage: number } } = {}, {}
	for _, m in d.mobs do
		if inSight(d, m) then
			table.insert(voices, m)
		end
	end
	for _, m in d.mobs do
		if alive(m) then
			local waves = 0
			for _, v in voices do
				local reach = C.RADIUS + Config.MOBS[m.kind].width / 2
				if v == m or (math.abs(v.x - m.x) <= reach and math.abs(v.y - m.y) <= C.RADIUS) then
					waves += 1
				end
			end
			if waves > 0 then
				local damage = C.DAMAGE
				if #voices == 1 and m.notes > 0 then
					damage = C.SOLO * m.notes
				elseif m.notes > 0 then
					damage *= 1 + C.EXTRA * math.min(waves - 1, C.MAX_EXTRA)
				end
				table.insert(plan, { m = m, damage = damage })
			end
		end
	end
	for _, v in voices do
		emit(d, "chorus", v.id, v.x, v.y + 2.5, C.RADIUS)
		v.notes = 0
	end
	if #voices > 0 then
		pause(d, C.PAUSE, "hit")
	end
	for _, one in plan do
		local m = one.m
		if alive(m) and hurtMob(d, m, vary(d, one.damage * d.hero.power), 1, "big", "chorus") then
			m.armor = 0
			shake(m, C.STUN, C.LIFT, true)
		end
	end
end

-- Chutes: acertam todos os que estão logo à frente, uma vez cada.
local function kickHits(d: Dungeon, def: Config.Attack)
	local h = d.hero
	for _, m in d.mobs do
		if alive(m) and m.hitBy ~= h.swing then
			local half = Config.MOBS[m.kind].width / 2
			local dx = (m.x - h.x) * h.dir
			if dx <= def.range + half and dx >= -1.5 - half and math.abs(m.y - h.y) <= 5 then
				m.hitBy = h.swing
				if not h.landed then
					h.landed = true
					gainMana(h, Config.MANA_HIT)
				end
				damageMob(d, m, def, h.dir, h.swing, h.boost, 1)
			end
		end
	end
end

-- Quem dá para agarrar: leve, no chão, na frente e sem armadura (nem prestes a ganhar).
local function grabbable(h: Hero, m: Mob, dir: number): boolean
	local mob = Config.MOBS[m.kind]
	local dx = (m.x - h.x) * dir
	return mob.light
		and alive(m)
		and m.armor <= 0
		and m.juggle + 1 < mob.poise
		and dx > -0.5
		and dx < mob.width / 2 + Config.GRAB_NEAR
		and math.abs(m.y - h.y) < 2
end

local function findMob(d: Dungeon, who: number): Mob?
	for _, m in d.mobs do
		if m.id == who then
			return m
		end
	end
	return nil
end

-- O agarrão pede um TOQUE para a frente já colada no monstro, vindo da direção
-- solta, e o ataque logo depois. Quem chega andando e segura a direção apertando
-- ataque continua dando o chute normal.
local function watchTap(d: Dungeon, x: number, dt: number)
	local h = d.hero
	h.tapT += dt
	if math.abs(x) > 0.5 and math.abs(h.lastX) < 0.3 then
		local dir = if x > 0 then 1 else -1
		h.tapT, h.tapMob = 0, 0
		local near = math.huge
		for _, m in d.mobs do
			local dist = math.abs(m.x - h.x)
			if grabbable(h, m, dir) and dist < near then
				h.tapMob, near = m.id, dist
			end
		end
	elseif math.abs(x) < 0.3 then
		h.tapT = 9
	end
	h.lastX = x
end

local function tryGrab(d: Dungeon): boolean
	local h = d.hero
	if not Config.GRAB or h.air or h.tapMob == 0 or h.tapT > Config.GRAB_TAP then
		return false
	end
	local m = findMob(d, h.tapMob)
	h.tapMob = 0
	if not m or not grabbable(h, m, if h.lastX > 0 then 1 else -1) then
		return false
	end
	h.dir = if h.lastX > 0 then 1 else -1
	h.boost = false
	startAttack(d, h, "grab")
	h.held = m.id
	setMob(m, "stun", 0.5)
	emit(d, "grab", m.id, m.x, m.y + 2.5)
	return true
end

local function holdMob(d: Dungeon, def: Config.Attack)
	local h = d.hero
	local m = findMob(d, h.held)
	if not m or not alive(m) then
		h.held = 0
		return
	end
	if h.t < def.startup then
		m.x, m.y, m.vx, m.vy, m.air = h.x + h.dir * 2.2, h.y + 1, 0, 0, true
		setMob(m, "stun", 0.5)
		return
	end
	h.held = 0
	h.landed = true
	gainMana(h, Config.MANA_HIT)
	damageMob(d, m, def, -h.dir, h.swing, false, 1)
	m.thrown, m.hitBy = h.swing, h.swing
end

-- Monstro arremessado derruba os que estão no caminho.
local function flyThrown(d: Dungeon, m: Mob)
	if not m.air or (m.state ~= "stun" and m.state ~= "dead") then
		m.thrown = 0
		return
	end
	for _, other in d.mobs do
		if
			alive(other)
			and other.hitBy ~= m.thrown
			and math.abs(other.x - m.x) < Config.MOBS[other.kind].width / 2 + 1.5
			and m.y < other.y + Config.MOBS[other.kind].height
			and m.y + 3 > other.y
		then
			other.hitBy = m.thrown
			damageMob(d, other, A.thrown, if m.vx >= 0 then 1 else -1, m.thrown, false, 1)
		end
	end
end

local function loose(
	d: Dungeon,
	atk: string,
	arrow: Config.Arrow,
	x: number,
	y: number,
	angle: number
)
	local h = d.hero
	local notes = if h.tuned then NOTES.TUNED else 1
	h.tuned = false
	table.insert(d.shots, {
		id = id(d),
		x = x,
		y = y,
		vx = h.dir * math.cos(angle) * arrow.speed,
		vy = math.sin(angle) * arrow.speed,
		kind = arrow.kind,
		life = arrow.reach / arrow.speed,
		damage = 0,
		friendly = true,
		swing = h.swing,
		atk = atk,
		hits = {},
		boost = h.boost,
		notes = notes,
		back = false,
		carry = 0,
		memory = {},
		g = 0,
	})
end

-- Mira automática leve: inclina para o monstro mais perto, dentro do limite.
local function aimAt(d: Dungeon, low: number, high: number, default: number): number
	local h = d.hero
	local slope, far = default, AIM_REACH
	for _, m in d.mobs do
		local dx = (m.x - h.x) * h.dir
		local closest = if h.air then -1.5 else 1 -- no ar dá para atirar em quem está embaixo
		if alive(m) and dx > closest and dx < far then
			local want = (m.y + Config.MOBS[m.kind].height / 2 - h.y - SHOULDER) / math.max(1, dx)
			if want >= low and want <= high then
				slope, far = want, math.max(1, dx)
			end
		end
	end
	return math.atan(slope)
end

local function shootArrows(d: Dungeon, atk: string, def: Config.Attack, arrows: { Config.Arrow })
	local h = d.hero
	if h.air then
		h.aim = aimAt(d, -9, 0.2, Config.AIR_AIM)
	else
		h.aim = aimAt(d, -Config.AIM, Config.AIM, 0)
	end
	for _, arrow in arrows do
		loose(
			d,
			atk,
			arrow,
			h.x + h.dir * 1.5,
			h.y + SHOULDER + arrow.high,
			h.aim + math.rad(arrow.angle)
		)
	end
end

local function hurtHero(d: Dungeon, damage: number, from: number): boolean
	local h = d.hero
	if h.state == "dead" then
		return false
	end
	if h.state == "dash" and h.inv > 0 then
		if d.slow <= 0 then
			d.slow = Config.PERFECT_SLOW
			gainMana(h, Config.MANA_PERFECT)
			h.tuned = true
			emit(d, "perfect", 0, h.x, h.y + 3)
		end
		return false
	end
	if h.inv > 0 then
		return false
	end
	h.hp = math.max(0, h.hp - damage)
	h.combo = 0
	h.hurts += 1
	h.rooted = false
	h.boost = false
	h.inv = Config.HURT_INV
	h.dir = if from >= h.x then 1 else -1
	h.vx, h.vy, h.air = -h.dir * 16, 16, true
	setHero(h, "hurt")
	emit(d, "hurt", 0, h.x, h.y + 3, damage)
	if h.hp <= 0 then
		setHero(h, "dead")
		h.lives -= 1
		d.slow = 0.8
		emit(d, "dead", 0, h.x, h.y + 3)
	end
	return true
end

local function stepHero(d: Dungeon, inp: Input, dt: number)
	local h = d.hero
	h.t += dt
	h.inv = math.max(0, h.inv - dt)
	h.dashCd = math.max(0, h.dashCd - dt)
	gainMana(h, Config.MANA_REGEN * dt)
	h.comboT -= dt
	if h.comboT <= 0 then
		h.combo = 0
	end
	h.moving = false

	local free = h.state == "idle"
	if h.state == "attack" then
		local name = h.atk :: string
		local def = A[name]
		local finish = def.startup + def.active
		if def.inv then
			h.inv = math.max(h.inv, 0.1)
		end
		h.vx = if h.t <= finish then h.dir * def.lunge else 0
		if def.lunge == 0 and not def.inv then
			h.vx = inp.x * (if h.air then Config.RUN * 0.7 else Config.SHOOT_WALK)
		end
		if h.air and h.t <= finish then
			h.vy = math.max(h.vy, -4) -- atirar segura um pouco no ar
		end
		if h.t < def.startup then
			h.bufA = 0 -- o próximo toque só vale depois que este golpe sai
		end
		if h.t >= def.startup and h.t <= finish then
			if def.inv then
				if h.tick == 0 then
					h.tick = 1
					if name == "s1" then
						refrain(d)
					elseif name == "s2" then
						sendWave(d)
					else
						chorus(d)
					end
				end
			elseif not def.arrows then
				if name ~= "grab" then
					kickHits(d, def)
				end
			elseif h.tick == 0 then
				h.tick = 1
				shootArrows(d, name, def, def.arrows)
			end
		end
		if name == "grab" and h.held > 0 then
			holdMob(d, def)
		end
		-- desviar manda mais que continuar o combo, e corta até a puxada do arco
		local escape = not def.inv
			and ((h.bufJ > 0 and h.jumps < 2) or (h.bufD > 0 and h.dashCd <= 0))
		if escape and h.t < def.startup then
			free = true
		elseif h.t > finish or (h.landed and not def.arrows) then
			local nextName = def.next
			if h.air and nextName and string.sub(nextName, 1, 1) == "g" then
				nextName = "a1"
			end
			if h.bufA > 0 and nextName and not escape and h.t > def.startup + 0.05 then
				if not h.air or h.airShots < Config.AIR_SHOTS then
					face(d, inp)
					if h.air then
						h.airShots += 1
					end
					h.boost = false
					startAttack(d, h, nextName)
					return
				end
			end
			-- pulo, esquiva e especial cortam a recuperação
			free = escape or (not def.inv and h.bufS > 0)
		end
		if h.t >= finish + def.recover then
			setHero(h, "idle")
			free = true
		end
	elseif h.state == "dash" then
		h.vx = h.dir * Config.DASH_SPEED
		h.vy = 0
		if h.bufA > 0 and h.t > 0.08 then
			if not h.air then
				-- indo para cima de alguém, chute; fugindo, vira e atira
				local foe = nearest(d, 0, AIM_REACH)
				local flee = foe ~= nil and (foe.x - h.x) * h.dir < 0
				if flee then
					h.dir, h.boost = -h.dir, false
				elseif h.boost then
					emit(d, "slide", 0, h.x, h.y + 3)
				end
				startAttack(d, h, if flee then "g1" else "d1")
				return
			elseif h.airShots < Config.AIR_SHOTS then
				h.airShots += 1
				h.boost = false
				startAttack(d, h, "a1")
				return
			end
		end
		if h.t >= Config.DASH_TIME then
			h.boost = false
			setHero(h, "idle")
			free = true
		end
	elseif h.state == "hurt" then
		h.vx *= math.exp(-4 * dt)
		if h.t >= (if h.rooted then Config.ROOT_TIME else Config.HURT_STUN) then
			h.rooted = false
			setHero(h, "idle")
			free = true
		end
	elseif h.state == "charge" then
		-- carrega até onde a mana alcança; soltar dispara
		h.vx = 0
		local most = math.floor(h.mana / Config.BAR)
		local before = math.floor(h.charge)
		h.charge = math.min(most, h.charge + dt / Config.CHARGE_BAR)
		if math.floor(h.charge) > before then
			emit(d, "charged", 0, h.x, h.y + 3, math.floor(h.charge))
		end
		if (h.bufD > 0 and h.dashCd <= 0) or h.bufJ > 0 then
			setHero(h, "idle")
			free = true
		elseif not inp.hold then
			local level = math.floor(h.charge)
			setHero(h, "idle")
			free = true
			if level > 0 then
				h.skill, h.bufS = level, Config.BUFFER
			end
		end
	elseif h.state == "dead" then
		h.vx *= math.exp(-4 * dt)
		if h.t >= Config.REVIVE_TIME and not d.lost then
			if h.lives > 0 then
				h.hp, h.inv = h.maxHp, 2
				h.mana = math.max(h.mana, Config.BAR)
				setHero(h, "idle")
				emit(d, "revive", 0, h.x, h.y + 3)
			else
				d.lost = true
				emit(d, "lost", 0, h.x, h.y + 3)
			end
		end
		return
	end

	h.holdT = if inp.hold then h.holdT + dt else 0
	if free then
		if h.bufS > 0 and h.mana >= h.skill * Config.BAR and h.skill ~= 2 and not hasNotes(d) then
			h.bufS = 0 -- sem nenhuma nota não há o que tocar: não gasta a mana
			emit(d, "silent", 0, h.x, h.y + 3, h.skill)
		end
		if h.bufS > 0 and h.mana >= h.skill * Config.BAR then
			h.bufS = 0
			h.mana -= h.skill * Config.BAR
			emit(d, "skill", 0, h.x, h.y + 3, h.skill)
			h.boost = false
			startAttack(d, h, `s{h.skill}`)
			h.inv = math.max(h.inv, 0.1) -- protegida já no passo em que solta
			pause(d, A[`s{h.skill}`].cast or 0, "skill")
			return
		end
		if h.bufD > 0 and h.dashCd <= 0 then
			h.bufD = 0
			if not inp.attack then
				h.bufA = 0 -- só conta o ataque apertado já correndo
			end
			-- embalo: vale se algum tiro do combo já saiu
			local from = if h.tick > 0 or h.landed then h.atk or "" else ""
			h.boost = not h.air
				and (from == "kick" or string.sub(from, 1, 1) == "g")
				and from ~= "grab"
			local want = if inp.x ~= 0 then inp.x else h.dashX
			if want ~= 0 then
				h.dir = if want > 0 then 1 else -1
			end
			setHero(h, "dash")
			h.inv = math.max(h.inv, Config.DASH_TIME - 0.04)
			h.dashCd = Config.DASH_TIME + Config.DASH_CD
			emit(d, "dash", 0, h.x, h.y + 2)
			return
		end
		if h.bufJ > 0 then
			if inp.down and not h.air and h.y > 0 then
				h.bufJ, h.drop = 0, 0.25
				setHero(h, "idle")
			elseif h.jumps < 2 then
				h.bufJ = 0
				h.jumps += 1
				local double = h.jumps == 2
				h.vy, h.air = if double then Config.JUMP_2 else Config.JUMP, true
				setHero(h, "idle")
				emit(d, "jump", 0, h.x, h.y, h.jumps, if double then "double" else "")
			end
		end
		if h.state == "idle" then
			if h.bufA > 0 and tryGrab(d) then
				return
			end
			if h.bufA > 0 and (not h.air or h.airShots < Config.AIR_SHOTS) then
				face(d, inp)
				if h.air then
					h.airShots += 1
				end
				h.boost = false
				startAttack(d, h, if h.air then "a1" else "g1")
				return
			end
			if h.holdT > Config.CHARGE_AFTER and h.mana >= Config.BAR and not h.air then
				setHero(h, "charge")
				h.vx = 0
				return
			end
			h.vx = inp.x * Config.RUN
			h.moving = math.abs(inp.x) > 0.15
			if h.moving then
				h.dir = if inp.x > 0 then 1 else -1
			end
		end
	end
end

-- Quantos estão atacando agora. Quem atira tem vaga própria: assim um arqueiro
-- longe não impede os outros de chegar perto.
local function attackers(d: Dungeon, shoots: boolean): number
	local n = 0
	for _, m in d.mobs do
		if
			(m.state == "windup" or m.state == "strike")
			and m.kind ~= "chefe"
			and Config.MOBS[m.kind].shoots == shoots
		then
			n += 1
		end
	end
	return n
end

-- Tiro inimigo mirado em onde a heroína está agora: quem se mexe não leva.
local function throw(d: Dungeon, m: Mob, kind: string, high: number, speed: number, damage: number)
	local h = d.hero
	local x, y = m.x + m.dir * 2, m.y + high
	local dx, dy = h.x - x, h.y + 2.5 - y
	if dx * m.dir < 4 and dy < 5 then -- quem está logo acima leva de baixo para cima
		dx = 4 * m.dir
	end
	local len = math.sqrt(dx * dx + dy * dy)
	table.insert(d.shots, {
		id = id(d),
		x = x,
		y = y,
		vx = dx / len * speed,
		vy = dy / len * speed,
		kind = kind,
		life = 1.6,
		damage = damage,
		friendly = false,
		swing = 0,
		atk = "",
		hits = {},
		boost = false,
		notes = 0,
		back = false,
		carry = 0,
		memory = {},
		g = 0,
	})
	emit(d, "shoot", m.id, x, y)
end

-- Projétil inimigo simples, para os golpes do modo campeão.
local function lob(
	d: Dungeon,
	kind: string,
	x: number,
	y: number,
	vx: number,
	vy: number,
	g: number,
	life: number,
	damage: number
)
	table.insert(d.shots, {
		id = id(d),
		x = x,
		y = y,
		vx = vx,
		vy = vy,
		kind = kind,
		life = life,
		damage = damage,
		friendly = false,
		swing = 0,
		atk = "",
		hits = {},
		boost = false,
		notes = 0,
		back = false,
		carry = 0,
		memory = {},
		g = g,
	})
end

-- Esporos: três bolas em arco, em cima dela e dos dois lados; os vãos são seguros.
local function spores(d: Dungeon, m: Mob)
	local time, g = 1, 60
	local y = m.y + 4
	for i = -1, 1 do
		local vx = (d.hero.x + i * 7 - m.x) / time
		lob(
			d,
			"spore",
			m.x,
			y,
			vx,
			(g * time * time / 2 - y) / time,
			g,
			1.3,
			math.floor(m.damage * 0.7)
		)
	end
	emit(d, "shoot", m.id, m.x, y)
end

-- Rajada: três pedras em leque, a de baixo mirada. Pular longe leva as de cima;
-- a saída é a esquiva por dentro, ou estar perto.
local function burst(d: Dungeon, m: Mob)
	throw(d, m, "stone", SHOULDER, 30, m.damage)
	local aimed = d.shots[#d.shots]
	local angle = math.atan2(aimed.vy, math.abs(aimed.vx))
	for i = 1, 2 do
		local a = angle + math.rad(14 * i)
		lob(
			d,
			"stone",
			aimed.x,
			aimed.y,
			m.dir * math.cos(a) * 30,
			math.sin(a) * 30,
			0,
			1.6,
			m.damage
		)
	end
end

-- O bando do campeão ataca de um lado e logo do outro, nunca os dois juntos.
local function turnOf(d: Dungeon, side: number): boolean
	if not d.champion then
		return true
	end
	local since = d.time - d.lastWarn
	return since >= CHAMPION.GAP and (side ~= d.lastSide or since > 0.9)
end

local function chosenMove(d: Dungeon, m: Mob, dist: number): string
	if not d.champion then
		return m.move
	elseif m.kind == "geleca" then
		return if roll(d) < CHAMPION.TRICK then "bounce" else "smash"
	elseif m.kind == "cogumelo" then
		return if dist > 12 or roll(d) < CHAMPION.TRICK * 0.6 then "spores" else "smash"
	end
	return if roll(d) < CHAMPION.TRICK then "burst" else "smash"
end

-- Chefe-árvore: patada dupla de perto, frutas miradas de longe e raízes que
-- prendem (o aviso aparece no chão; a saída é pular). Longe dele, ele avança.
local function stepBoss(d: Dungeon, m: Mob, def: Config.MobDef)
	local h = d.hero
	local dx = h.x - m.x
	local dist = math.abs(dx)
	local angry = m.hp < m.maxHp * 0.5
	m.vx = 0
	if m.state == "walk" then
		m.dir = if dx >= 0 then 1 else -1
		if not m.summoned and angry then
			m.summoned = true
			local x0 = (d.area - 1) * AREA
			for i = 1, 3 + math.min(2, d.mission - 1) do
				spawn(d, "geleca", x0 + 12 * i, 14)
			end
			emit(d, "roar", m.id, m.x, m.y + 8)
		end
		local pick = ""
		if m.t > 0.3 and dist < def.range and h.y < 8 then
			pick = if roll(d) < 0.72 then "swipe" else "roots"
		elseif m.t > (if d.champion then CHAMPION.BOSS_THINK else 1.1) then
			-- raiz não alcança plataforma: contra quem mora lá em cima, só fruta
			pick = if roll(d) < 0.6
					or (h.y > 1.5 and not h.air)
					or h.hover > Config.HOVER
				then "fruit"
				else "roots"
		end
		if pick ~= "" and d.champion then
			local luck = roll(d)
			if luck < 0.25 then
				pick = "charge"
			elseif luck < 0.5 and dist > 8 then
				pick = "rain"
			end
		end
		if pick ~= "" then
			m.move = pick
			setMob(m, "windup", if pick == "swipe" or pick == "fruit" then def.windup else 1)
			emit(d, "warn", m.id, m.x, m.y + 9, 0, pick)
		elseif dist > def.keep then
			m.vx, m.moving = m.dir * def.speed * (if dist > 18 then 2 else 1), true
		end
	elseif m.state == "windup" then
		if m.t >= m.dur then
			m.juggle = 0
			setMob(m, "strike", if m.move == "roots" then 0.3 else def.strike)
			if m.move == "charge" then
				-- corre até a parede, no máximo
				local room = (d.area - 1) * AREA
				local free = if m.dir > 0 then room + AREA - 2 - m.x else m.x - room - 2
				m.dur = math.clamp(free / CHARGE_SPEED, 0.2, 1.3)
			elseif m.move == "rain" then
				m.dur = 1.2
			end
		end
	elseif m.state == "strike" then
		if m.move == "roots" then
			if not m.struck then
				m.struck = true
				emit(d, "roots", m.id, h.x, 0)
				if
					h.y < 1.5
					and hurtHero(d, math.floor(m.damage * 0.6), m.x)
					and h.state == "hurt"
				then
					h.vx, h.vy, h.y, h.air, h.rooted = 0, 0, 0, false, true
					-- presa não tem como desviar: a proteção dura mais que as raízes
					h.inv = Config.ROOT_TIME + 0.4
				end
			end
		elseif m.move == "charge" then
			m.vx, m.moving = m.dir * CHARGE_SPEED, true
			if not m.struck and dist < 4.5 and h.y < 6 then
				m.struck = true
				hurtHero(d, m.damage, m.x)
			end
		elseif m.move == "rain" then
			-- três ondas de frutas caindo; entre uma coluna e outra não cai nada
			if m.juggle < math.min(3, math.floor(m.t / 0.45) + 1) then
				m.juggle += 1
				local room = (d.area - 1) * AREA
				for i = -2, 2 do
					local x = h.x + i * 10
					if x > room and x < room + AREA then
						lob(d, "fruit", x, 22, 0, -26, 0, 1, math.floor(m.damage * 0.6))
					end
				end
				emit(d, "shoot", m.id, m.x, m.y + 9)
			end
		else
			-- dois golpes por ataque; juggle conta quantos já saíram
			local due = if m.t < 0.45 then 1 else 2
			if m.juggle < due then
				m.juggle = due
				if m.move == "fruit" then
					throw(d, m, "fruit", 5, 34, math.floor(m.damage * 0.6))
				else
					emit(d, "slam", m.id, m.x + m.dir * 7, m.y)
					if dx * m.dir > -4 and dx * m.dir < def.reach and h.y < 7 then
						hurtHero(d, m.damage, m.x)
					end
				end
			end
		end
		if m.t >= m.dur then
			m.vx = 0
			-- depois da investida ele fica aberto por mais tempo
			local rest = def.rest * (if angry then 0.7 else 1)
			if m.move == "charge" then
				rest = 1.3
			elseif d.champion then
				rest *= CHAMPION.BOSS_REST
			end
			-- campeão: às vezes emenda outro golpe (com o aviso inteiro) sem descansar
			if d.champion and m.move ~= "charge" and roll(d) < CHAMPION.BOSS_CHAIN then
				rest = 0
			end
			setMob(m, "rest", rest)
		end
	elseif m.t >= m.dur then
		setMob(m, "walk", 0)
	end
end

-- Percebe a heroína de perto ou quando apanha; antes disso vem devagar.
local function watch(d: Dungeon, m: Mob)
	if m.noticed or not alive(m) then
		return
	end
	if math.abs(d.hero.x - m.x) < Config.NOTICE or m.hp < m.maxHp then
		m.noticed = true
		emit(d, "notice", m.id, m.x, m.y + Config.MOBS[m.kind].height, 0, m.kind)
	end
end

local function stepMob(d: Dungeon, m: Mob, dt: number)
	local def = Config.MOBS[m.kind]
	local h = d.hero
	m.t += dt
	m.moving = false
	if m.notes > 0 then
		m.noteT -= dt
		if m.noteT <= 0 then
			m.notes = 0
		end
	end
	watch(d, m)
	if m.state == "dead" then
		return
	elseif m.kind == "chefe" then
		stepBoss(d, m, def)
		return
	end
	local dx = h.x - m.x
	local dist = math.abs(dx)
	local up = h.y - m.y

	m.calm += dt
	if m.calm > Config.CALM_TIME then
		m.juggle = 0
	end
	if m.state ~= "stun" then
		m.armor = math.max(0, m.armor - dt)
	end

	if m.state == "stun" then
		if not m.air then
			m.vx *= math.exp(-6 * dt)
			if m.t >= m.dur then
				setMob(m, "rest", 0.15)
			end
		end
	elseif m.state == "spawn" then
		if m.t >= m.dur then
			setMob(m, "walk", 0)
		end
	elseif m.state == "walk" then
		m.dir = if dx >= 0 then 1 else -1
		local level = if def.shoots
			then math.abs(up) < 16
			else up > -4 and (up < def.leap + 3 or h.hover > Config.HOVER)
		local slots = if def.shoots then Config.MAX_SHOOTERS else Config.MAX_ATTACKERS
		local range = def.range
		local speed = def.speed * (if m.noticed then 1 else 0.6)
		if d.champion then
			slots = if def.shoots then CHAMPION.SHOOTERS else CHAMPION.ATTACKERS
			speed *= CHAMPION.SPEED
			if m.kind == "cogumelo" then
				range = 22 -- de longe, cospe esporos
			end
		end
		if def.shoots and not m.air and up < -4 and dist < 6 and m.calm > Config.CLIMB_DOWN then
			-- ela está embaixo sem conseguir acertar: desce, para a sala não travar
			m.vx, m.drop, m.calm = 0, 0.25, 0
		elseif
			dist <= range
			and level
			and not m.air
			and attackers(d, def.shoots) < slots
			and h.state ~= "dead"
			and turnOf(d, m.dir)
		then
			m.vx = 0
			m.move = chosenMove(d, m, dist)
			d.lastWarn, d.lastSide = d.time, m.dir
			setMob(
				m,
				"windup",
				def.windup + (if m.move == "spores" or m.move == "burst" then 0.2 else 0)
			)
			emit(d, "warn", m.id, m.x, m.y + 5, 0, if d.champion then m.move else "")
		elseif m.y > 0 and def.shoots then
			m.vx = 0 -- arqueiro de plataforma fica no posto
		elseif d.champion and not def.shoots then
			-- cerco: metade vai para cada lado dela, passando por trás se precisar
			local room = (d.area - 1) * AREA
			local spot = h.x + m.side * def.keep
			if spot < room + 3 or spot > room + AREA - 3 then
				m.side = -m.side
				spot = h.x + m.side * def.keep
			end
			m.vx = if math.abs(spot - m.x) > 1.5 then (if spot > m.x then speed else -speed) else 0
			m.moving = m.vx ~= 0
			if m.moving then
				m.dir = if m.vx > 0 then 1 else -1
			end
		elseif dist > def.keep + 1 then
			m.vx, m.moving = m.dir * speed, true
		elseif def.shoots and dist < def.keep - 6 then
			m.vx, m.moving = -m.dir * def.speed, true
		else
			m.vx = 0
		end
		-- plataforma não é esconderijo: eles sobem e descem atrás da heroína
		if not def.shoots and not m.air and m.t > 0.4 and dist < 12 and m.state == "walk" then
			if up > 4 and not h.air then
				m.vy, m.air = math.sqrt(2 * Config.GRAVITY * (up + 2)), true
			elseif up < -4 and m.y > 0 then
				m.drop = 0.25
			end
		end
	elseif m.state == "windup" then
		m.vx = 0
		if m.t >= m.dur then
			setMob(m, "strike", def.strike)
			m.vx = if m.move == "spores" then 0 else m.dir * def.lunge
			-- quem não sai do ar leva investida de todos, e mais alta
			local leap = if h.hover > Config.HOVER then 13 else def.leap
			if leap > 0 and up > 2 and m.move ~= "spores" then
				local high = math.min(up, leap)
				m.vy, m.air = math.sqrt(2 * Config.GRAVITY * high), true
			end
		end
	elseif m.state == "strike" then
		if not m.struck then
			if def.shoots then
				m.struck = true
				if m.move == "burst" then
					burst(d, m)
				else
					throw(d, m, "stone", SHOULDER, 30, m.damage)
				end
			elseif m.move == "spores" then
				m.struck = true
				spores(d, m)
			elseif dist < def.reach and math.abs(up) < 3.5 then
				m.struck = true
				m.vx = 0
				hurtHero(d, m.damage, m.x)
			end
		end
		if m.t >= m.dur then
			m.vx = 0
			if m.move == "bounce" and not m.air then
				-- a geleca quica: vira para ela e pula de novo, com outro aviso
				m.move = "smash"
				m.dir = if dx >= 0 then 1 else -1
				setMob(m, "windup", 0.45)
				d.lastWarn, d.lastSide = d.time, m.dir
				emit(d, "warn", m.id, m.x, m.y + 5, 0, "bounce")
				return
			end
			local rest = def.rest * (if d.champion then CHAMPION.REST else 1)
			setMob(m, "rest", rest * (0.7 + roll(d) * 0.6))
		end
	elseif m.state == "rest" then
		-- recua um pouco: abre espaço e deixa a tela respirar
		m.dir = if dx >= 0 then 1 else -1
		m.vx = if dist < 9 and not m.air and m.y == 0 then -m.dir * def.speed * 0.5 else 0
		m.moving = m.vx ~= 0
		if m.t >= m.dur then
			setMob(m, "walk", 0)
		end
	end
end

-- Quem a onda procura: o vivo mais perto da Lia do lado de onde a onda vem.
local function receiver(d: Dungeon, side: number): Mob?
	return nearest(d, side, AREA)
end

-- As notas chegam em `m`, com a memória dos golpes mais fortes. O que passa do
-- limite não se perde: cada nota a mais vira dano na hora.
local function deliver(d: Dungeon, s: Shot, m: Mob)
	local spare = math.max(0, m.notes + s.carry - NOTES.MAX)
	emit(d, "noteIn", m.id, m.x, m.y + Config.MOBS[m.kind].height, s.carry, tostring(spare))
	addNotes(d, m, s.carry)
	for _, damage in s.memory do
		table.insert(m.recent, damage)
	end
	table.sort(m.recent) -- o Refrão usa os últimos: ficam os mais fortes
	while #m.recent > NOTES.MAX do
		table.remove(m.recent, 1)
	end
	s.carry, s.memory = 0, {}
	if spare > 0 then
		local damage = vary(d, spare * Config.WAVE.SPARE * d.hero.power)
		if hurtMob(d, m, damage, math.sign(s.vx), "big", "wave") then
			shake(m, Config.WAVE.STUN, 0, true)
		end
	end
end

-- A onda do Vai e Volta: vai até a parede e volta para onde a Lia está agora.
-- Machuca uma vez em cada sentido. Devolve true quando termina.
local function stepWave(d: Dungeon, s: Shot, dt: number): boolean
	local W, h = Config.WAVE, d.hero
	local room = (d.area - 1) * AREA
	if not s.back and (s.x <= room + 1 or s.x >= room + AREA - 1) then
		s.back, s.vx = true, -s.vx
		table.clear(s.hits)
	end
	local side = if s.back then -math.sign(s.vx) else math.sign(s.vx)
	local target: Mob? = nil
	if s.back then
		s.y += (h.y + SHOULDER - s.y) * math.min(1, 8 * dt)
		target = receiver(d, side)
	end
	for _, m in d.mobs do
		local mob = Config.MOBS[m.kind]
		local reach = mob.width / 2 + 1.5
		-- na volta, conta também quem ela já passou neste passo
		if not alive(m) or s.hits[m.id] or math.abs(m.x - s.x) >= reach then
			continue
		end
		s.hits[m.id] = true
		if s.back and m ~= target and m.notes > 0 then
			emit(d, "noteOut", m.id, m.x, m.y + mob.height, m.notes, tostring(s.id))
			s.carry += m.notes
			for i = math.max(1, #m.recent - m.notes + 1), #m.recent do
				table.insert(s.memory, m.recent[i])
			end
			m.notes = 0
		end
		if m.y < s.y + W.TALL and m.y + mob.height > s.y - W.TALL then
			local damage = vary(d, (if s.back then W.BACK else W.OUT) * h.power)
			if hurtMob(d, m, damage, math.sign(s.vx), "", "wave") then
				shake(m, W.STUN, 0, true)
				if not s.back then
					addNotes(d, m, s.notes)
				end
			end
		end
		if m == target and alive(m) and s.carry > 0 then
			deliver(d, s, m)
		end
	end
	if not s.back or (s.x - h.x) * side > 1.5 then
		return false
	end
	-- chegou na Lia ainda com notas (o alvo morreu ou trocou de lado): vai para o mais perto
	local last = if s.carry > 0 then nearest(d, 0, AREA) else nil
	if last then
		deliver(d, s, last)
	end
	return true
end

local function stepEchoes(d: Dungeon, dt: number)
	for i = #d.echoes, 1, -1 do
		local e = d.echoes[i]
		e.t -= dt
		if e.t <= 0 then
			table.remove(d.echoes, i)
			local m = findMob(d, e.id)
			if m and alive(m) then
				local damage = vary(d, e.damage)
				emit(d, "echo", m.id, m.x, m.y + 2.5, damage, tostring(e.order))
				if hurtMob(d, m, damage, 1, "", "echo") then
					shake(m, Config.REFRAIN.STUN, 0, false)
				end
			end
		end
	end
end

local function stepShots(d: Dungeon, dt: number)
	local h = d.hero
	for i = #d.shots, 1, -1 do
		local s = d.shots[i]
		s.vy -= s.g * dt
		s.x += s.vx * dt
		s.y += s.vy * dt
		s.life -= dt
		local gone = s.life <= 0 or s.y < 0
		if s.kind == "wave" then
			gone = gone or stepWave(d, s, dt)
		elseif s.friendly and not gone then
			local def = A[s.atk]
			for _, m in d.mobs do
				local mob = Config.MOBS[m.kind]
				if
					alive(m)
					and not s.hits[m.id]
					and math.abs(m.x - s.x) < mob.width / 2 + 1
					and s.y > m.y - 1
					and s.y < m.y + mob.height + 1
				then
					s.hits[m.id] = true
					gainMana(h, Config.MANA_HIT)
					damageMob(d, m, def, if s.vx >= 0 then 1 else -1, s.swing, s.boost, s.notes)
					gone = true
					break
				end
			end
		elseif not gone and math.abs(h.x - s.x) < 1.6 and math.abs(h.y + 2.5 - s.y) < 2.8 then
			gone = hurtHero(d, s.damage, s.x)
		end
		if gone then
			table.remove(d.shots, i)
		end
	end
end

local function living(d: Dungeon): number
	local n = 0
	for _, m in d.mobs do
		if m.state ~= "dead" then
			n += 1
		end
	end
	return n
end
Dungeon.living = living

local function flow(d: Dungeon)
	local x0 = (d.area - 1) * AREA
	if d.won or d.hero.state == "dead" then
		return
	end
	if d.open then
		if d.hero.x > x0 + AREA + 4 then
			d.area += 1
			d.open, d.started, d.wave = false, false, 0
			-- o que ficou para trás não atravessa junto
			table.clear(d.mobs)
			table.clear(d.shots)
			table.clear(d.potions)
			table.clear(d.echoes)
			emit(d, "area", 0, d.hero.x, 0, d.area)
		end
		return
	end
	if not d.started then
		d.started = true
		spawnWave(d)
		return
	end
	if living(d) == 0 then
		if d.area == ROOMS then
			d.won = true
			emit(d, "won", 0, d.hero.x, d.hero.y)
		elseif d.wave < #Stage.rooms[d.area].waves then
			spawnWave(d)
		else
			d.open = true
			emit(d, "open", 0, d.hero.x, d.hero.y)
		end
	end
end

function Dungeon.step(d: Dungeon, inp: Input, realDt: number)
	local h = d.hero
	local dt = realDt
	if d.freeze > 0 then
		dt = 0
	elseif d.slow > 0 then
		dt *= Config.SLOW_SCALE
	end
	-- os apertos envelhecem no tempo do jogo: congelar no impacto não os perde
	h.bufA = if inp.attack then Config.BUFFER else h.bufA - dt
	h.bufJ = if inp.jump then Config.BUFFER else h.bufJ - dt
	h.bufD = if inp.dash then Config.BUFFER else h.bufD - dt
	h.bufS = if inp.skill > 0 then Config.BUFFER else h.bufS - dt
	if inp.dash then
		h.dashX = inp.x
	end
	if inp.skill > 0 then
		h.skill = inp.skill
	end

	if d.freeze > 0 then
		d.freeze = math.max(0, d.freeze - realDt)
		if d.freeze == 0 then
			d.freezeKind = ""
		end
		return
	end
	d.slow = math.max(0, d.slow - realDt)
	d.time += dt

	watchTap(d, inp.x, dt)
	stepHero(d, inp, dt)
	local left, right = Dungeon.bounds(d)
	h.x = math.clamp(h.x + h.vx * dt, left, right)
	if h.state ~= "dash" then
		fall(d, h, Config.GRAVITY, dt)
	end
	h.hover = if h.air then h.hover + dt else math.max(0, h.hover - 2 * dt)
	if not h.air then
		h.jumps, h.airShots = 0, 0
	elseif h.jumps == 0 then
		h.jumps = 1
	end

	local x0 = (d.area - 1) * AREA
	for i = #d.mobs, 1, -1 do
		local m = d.mobs[i]
		stepMob(d, m, dt)
		m.x = math.clamp(m.x + m.vx * dt, x0 + 2, x0 + AREA - 2)
		local landed =
			fall(d, m, if m.state == "stun" then Config.GRAVITY_STUN else Config.GRAVITY, dt)
		if landed and m.state == "stun" then
			m.vx = 0
			emit(d, "land", m.id, m.x, m.y)
		end
		if m.thrown > 0 then
			flyThrown(d, m)
		end
		if m.state == "dead" and m.t >= m.dur then
			table.remove(d.mobs, i)
		end
	end
	-- monstros não ficam empilhados no mesmo lugar
	for i, a in d.mobs do
		for j = i + 1, #d.mobs do
			local b = d.mobs[j]
			if
				not a.air
				and not b.air
				and a.state ~= "dead"
				and b.state ~= "dead"
				and a.y == b.y
				and math.abs(a.x - b.x) < 2.6
			then
				local s = if a.x <= b.x then 1 else -1
				a.x = math.clamp(a.x - s * 4 * dt, x0 + 2, x0 + AREA - 2)
				b.x = math.clamp(b.x + s * 4 * dt, x0 + 2, x0 + AREA - 2)
			end
		end
	end

	stepShots(d, dt)
	stepEchoes(d, dt)
	for i = #d.potions, 1, -1 do
		local p = d.potions[i]
		p.life -= dt
		fall(d, p, Config.GRAVITY, dt)
		-- com a vida cheia a poção fica no chão, para não ser desperdiçada
		if
			h.state ~= "dead"
			and h.hp < h.maxHp
			and math.abs(p.x - h.x) < 2.6
			and math.abs(p.y - h.y) < 4
		then
			local heal = math.min(h.maxHp - h.hp, Config.POTION_HEAL)
			h.hp += heal
			emit(d, "heal", 0, h.x, h.y + 4, heal)
			table.remove(d.potions, i)
		elseif p.life <= 0 then
			table.remove(d.potions, i)
		end
	end
	flow(d)
end

return Dungeon
