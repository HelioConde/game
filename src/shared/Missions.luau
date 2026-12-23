--!strict
-- Desafios e recordes da masmorra. Só regras: não usa nada do Roblox.
-- O estado é uma tabela simples, que pode ser guardada no DataStore como está.
--
-- Sempre há até 3 desafios ativos: até 2 normais (valem uma vez) e repetíveis no
-- resto. Prêmio sai só ao confirmar (claim). Nada vence, nada zera por faltar um
-- dia e nada se paga.
--
-- O QUE O SERVIDOR NÃO VÊ: a luta roda no aparelho. Nota, combo, golpes levados,
-- esquivas perfeitas, vidas perdidas e quais monstros morreram são só a palavra
-- do aparelho. Vitória, tempo e total de mortes têm piso ou teto, mas não prova.
-- Por isso o prêmio é pequeno e cada desafio conta no máximo uma vez por partida.
-- Quatro desafios que valem uma vez só dão também uma peça conhecida: nada que o
-- baú não dê. Antes de ter placar, moeda ou troca, a luta precisa rodar no servidor.

local Config = require("./Config")

export type Run = {
	mission: number,
	won: boolean,
	time: number, -- Dungeon.time, em segundos
	letter: string,
	maxCombo: number,
	hurts: number,
	perfects: number,
	livesLost: number,
	killsByKind: { [string]: number },
}
export type Record = { time: number?, letter: string? }
export type State = {
	claimed: { [string]: boolean }, -- normais já pagos
	ready: { [string]: number }, -- cumprido, esperando confirmar -> missão em que foi
	progress: { [string]: number }, -- só dos que somam várias partidas
	tries: { [string]: number }, -- partidas em que um normal ficou na lista sem avançar
	turn: number, -- de qual repetível a fila começa
	records: { [string]: Record }, -- missão em texto: número solto vira buraco no JSON
}
export type Challenge = {
	id: string,
	text: string,
	repeatable: boolean,
	progress: number,
	goal: number,
	ready: boolean, -- pode confirmar
	xp: number,
	item: string?, -- peça garantida (id de Outfits), se houver
	rarity: string?,
}
-- `item` é o id de uma peça de Outfits; `mission`, o nível em que ela sai.
export type Reward = { xp: number, item: string?, rarity: string?, mission: number }
export type NewRecord = { time: boolean, letter: boolean, first: boolean }

type Def = {
	id: string, -- vai para o progresso salvo: nunca mude nem reaproveite
	xp: number, -- na missão 1
	text: (mission: number) -> string,
	goal: number?, -- com meta, `count` soma partida a partida, mesmo perdendo
	count: ((run: Run) -> number)?,
	test: ((run: Run) -> boolean)?,
	item: string?, -- peça garantida; só em desafio que vale uma vez
	rarity: string?,
}

local ACTIVE, NORMALS = 3, 2
local PATIENCE = 3 -- normal que não avança em tantas partidas vai para o fim da fila
local MAX_MISSION = 100 -- igual a Rules.MAX_MISSION
local MAX_TIME = 36000
local MAX_COUNT = 1e6

local ORDER: { [string]: number } = { F = 1, E = 2, D = 3, C = 4, B = 5, A = 6, S = 7, SS = 8 }

local function say(text: string): (number) -> string
	return function()
		return text
	end
end

local function kills(kind: string): (Run) -> number
	return function(run)
		return run.killsByKind[kind] or 0
	end
end

local function allKills(run: Run): number
	local n = 0
	for _, count in run.killsByKind do
		n += count
	end
	return n
end

local function wins(run: Run): number
	return if run.won then 1 else 0
end

local function grade(letter: string): (Run) -> boolean
	return function(run)
		return run.won and (ORDER[run.letter] or 0) >= ORDER[letter]
	end
end

local function combo(least: number): (Run) -> boolean
	return function(run)
		return run.maxCombo >= least
	end
end

-- Cada missão tem mais monstros e mais vida, então o limite cresce junto.
local function timeLimit(mission: number): number
	return 150 + 25 * (mission - 1)
end

-- Do mais fácil para o mais difícil.
local NORMAL: { Def } = {
	{
		id = "vencer",
		xp = 40,
		text = say("Derrote o chefe"),
		test = function(run)
			return run.won
		end,
	},
	{ id = "combo40", xp = 30, text = say("Faça um combo de 40"), test = combo(40) },
	{
		id = "cogumelos40",
		xp = 50,
		text = say("Derrote 40 cogumelos"),
		item = "guardia_luvas",
		rarity = "raro",
		goal = 40,
		count = kills("cogumelo"),
	},
	{
		id = "esquivas5",
		xp = 40,
		text = say("5 esquivas perfeitas numa partida"),
		test = function(run)
			return run.perfects >= 5
		end,
	},
	{ id = "notaB", xp = 40, text = say("Vença com nota B ou melhor"), test = grade("B") },
	{
		id = "tempo",
		xp = 40,
		text = function(mission)
			local limit = timeLimit(mission)
			return string.format("Vença em até %d:%02d", limit // 60, limit % 60)
		end,
		test = function(run)
			return run.won and run.time <= timeLimit(run.mission)
		end,
	},
	{
		id = "vida1",
		xp = 40,
		text = say("Vença perdendo até 1 vida"),
		test = function(run)
			return run.won and run.livesLost <= 1
		end,
	},
	{
		id = "guaxinins25",
		xp = 50,
		text = say("Derrote 25 guaxinins"),
		goal = 25,
		count = kills("guaxinim"),
	},
	{
		id = "notaA",
		xp = 50,
		text = say("Vença com nota A ou melhor"),
		test = grade("A"),
		item = "guardia_arma",
		rarity = "epico",
	},
	{ id = "combo80", xp = 50, text = say("Faça um combo de 80"), test = combo(80) },
	{
		id = "chefe5",
		xp = 60,
		text = say("Derrote o chefe 5 vezes"),
		item = "asas_folha",
		rarity = "epico",
		goal = 5,
		count = wins,
	},
	{
		id = "golpes12",
		xp = 50,
		text = say("Vença levando até 12 golpes"),
		test = function(run)
			return run.won and run.hurts <= 12
		end,
	},
	{
		id = "vida0",
		xp = 60,
		text = say("Vença sem perder vida"),
		item = "guardia_capa",
		rarity = "epico",
		test = function(run)
			return run.won and run.livesLost == 0
		end,
	},
	{ id = "notaS", xp = 60, text = say("Vença com nota S ou melhor"), test = grade("S") },
}

local REPEAT: { Def } = {
	{
		id = "r_monstros60",
		xp = 25,
		text = say("Derrote 60 monstros"),
		goal = 60,
		count = allKills,
	},
	{
		id = "r_esquivas10",
		xp = 20,
		text = say("Faça 10 esquivas perfeitas"),
		goal = 10,
		count = function(run)
			return run.perfects
		end,
	},
	{ id = "r_chefe2", xp = 25, text = say("Derrote o chefe 2 vezes"), goal = 2, count = wins },
	{ id = "r_combo60", xp = 20, text = say("Faça um combo de 60"), test = combo(60) },
	{
		id = "r_cogumelos30",
		xp = 25,
		text = say("Derrote 30 cogumelos"),
		goal = 30,
		count = kills("cogumelo"),
	},
	{ id = "r_notaB", xp = 20, text = say("Vença com nota B ou melhor"), test = grade("B") },
	{
		id = "r_guaxinins15",
		xp = 20,
		text = say("Derrote 15 guaxinins"),
		goal = 15,
		count = kills("guaxinim"),
	},
}

local BY_ID: { [string]: Def } = {}
local REPEATS: { [string]: number } = {} -- id -> lugar na fila
for _, def in NORMAL do
	BY_ID[def.id] = def
end
for i, def in REPEAT do
	BY_ID[def.id] = def
	REPEATS[def.id] = i
end

local Missions = {
	ACTIVE = ACTIVE,
	MAX_MISSION = MAX_MISSION,
	NORMAL = NORMAL,
	REPEAT = REPEAT,
}

-- Número de verdade dentro da faixa; NaN, infinito e outros tipos não passam.
local function within(value: any, low: number, high: number): boolean
	return type(value) == "number" and value >= low and value <= high
end

local function isInt(value: any, low: number, high: number): boolean
	return within(value, low, high) and value % 1 == 0
end

-- Cresce com a missão no mesmo passo do XP dos monstros.
local function xpFor(def: Def, mission: number): number
	return math.floor(def.xp * (1 + 0.3 * (mission - 1)))
end

-- Os da vez, normais primeiro. Prêmio esperando confirmar nunca sai da lista,
-- mesmo que uma atualização traga desafios novos.
local function pick(state: State): { Def }
	local out: { Def }, repeats: { Def } = {}, {}
	for _, wantReady in { true, false } do
		for i = 0, #REPEAT - 1 do
			local def = REPEAT[(state.turn - 1 + i) % #REPEAT + 1]
			if (state.ready[def.id] ~= nil) == wantReady then
				table.insert(repeats, def)
			end
		end
	end
	local held = 0
	for _, def in REPEAT do
		held += if state.ready[def.id] then 1 else 0
	end

	local waiting: { { def: Def, rank: number } } = {}
	for i, def in NORMAL do
		if not state.claimed[def.id] then
			-- cumprido fica na frente até confirmar; empacado cede a vez
			local late = (state.tries[def.id] or 0) // PATIENCE
			local rank = if state.ready[def.id] then i - 1000 else late * 1000 + i
			table.insert(waiting, { def = def, rank = rank })
		end
	end
	table.sort(waiting, function(a, b)
		return a.rank < b.rank
	end)
	for i = 1, math.min(NORMALS, ACTIVE - held, #waiting) do
		table.insert(out, waiting[i].def)
	end
	for i = 1, ACTIVE - #out do
		table.insert(out, repeats[i])
	end
	return out
end

local function show(state: State, def: Def, mission: number): Challenge
	local at = state.ready[def.id]
	local goal = def.goal or 1
	return {
		id = def.id,
		text = def.text(at or mission),
		repeatable = REPEATS[def.id] ~= nil,
		progress = if at then goal else math.min(state.progress[def.id] or 0, goal),
		goal = goal,
		ready = at ~= nil,
		xp = xpFor(def, at or mission),
		item = def.item,
		rarity = def.rarity,
	}
end

function Missions.new(): State
	return { claimed = {}, ready = {}, progress = {}, tries = {}, turn = 1, records = {} }
end

-- Os desafios da vez, para a tela. `mission` é a que vai ser jogada: muda o prêmio
-- e o limite de tempo.
function Missions.active(state: State, mission: number): { Challenge }
	local out = {}
	for _, def in pick(state) do
		table.insert(out, show(state, def, mission))
	end
	return out
end

-- Conta uma partida terminada, ganha ou perdida. Devolve o que ficou pronto AGORA.
-- Chame uma vez por partida.
function Missions.report(state: State, run: Run): { Challenge }
	local done: { Challenge } = {}
	for _, def in pick(state) do
		if state.ready[def.id] then
			continue
		end
		local complete, moved = false, false
		if def.count and def.goal then
			local gain = def.count(run)
			if gain > 0 then
				moved = true
				local total = math.min(def.goal, (state.progress[def.id] or 0) + gain)
				state.progress[def.id] = total
				complete = total >= def.goal
			end
		elseif def.test then
			complete = def.test(run)
		end
		if not complete and not moved and not REPEATS[def.id] then
			state.tries[def.id] = math.min(MAX_COUNT, (state.tries[def.id] or 0) + 1)
		end
		if complete then
			state.ready[def.id] = run.mission
			state.progress[def.id] = nil
			state.tries[def.id] = nil
			table.insert(done, show(state, def, run.mission))
		end
	end
	return done
end

-- Confirma e devolve o prêmio; nil se não está pronto. Confirmar 2 vezes não paga 2.
function Missions.claim(state: State, id: unknown): Reward?
	local def = if type(id) == "string" then BY_ID[id] else nil
	local at = if def then state.ready[def.id] else nil
	if not def or not at then
		return nil
	end
	state.ready[def.id] = nil
	local place = REPEATS[def.id]
	if place then
		state.turn = place % #REPEAT + 1
	else
		state.claimed[def.id] = true
	end
	return { xp = xpFor(def, at), item = def.item, rarity = def.rarity, mission = at }
end

-- Guarda melhor tempo e melhor nota da missão. Só vitória conta.
-- `first`: primeira vitória nela; a tela pode preferir não gritar "novo recorde".
function Missions.record(state: State, run: Run): NewRecord
	local new: NewRecord = { time = false, letter = false, first = false }
	if not run.won then
		return new
	end
	local key = tostring(run.mission)
	local best = state.records[key]
	new.first = best == nil
	local r: Record = best or {}
	local time = math.floor(run.time * 100 + 0.5) / 100
	if not r.time or time < r.time then
		r.time, new.time = time, true
	end
	if (ORDER[run.letter] or 0) > (ORDER[r.letter or ""] or 0) then
		r.letter, new.letter = run.letter, true
	end
	state.records[key] = r
	return new
end

function Missions.best(state: State, mission: number): Record?
	return state.records[tostring(mission)]
end

------------------------------------------------------- resumo da partida

-- Começa a contagem; `event` recebe os eventos de Dungeon. No fim, preencha won,
-- time, letter e maxCombo.
function Missions.newRun(mission: number): Run
	return {
		mission = mission,
		won = false,
		time = 0,
		letter = "F",
		maxCombo = 0,
		hurts = 0,
		perfects = 0,
		livesLost = 0,
		killsByKind = {},
	}
end

function Missions.event(run: Run, kind: string, tag: string)
	if kind == "kill" then
		run.killsByKind[tag] = (run.killsByKind[tag] or 0) + 1
	elseif kind == "perfect" then
		run.perfects += 1
	elseif kind == "hurt" then
		run.hurts += 1
	elseif kind == "dead" then
		run.livesLost += 1
	end
end

-- Resumo vindo do aparelho: tipos, faixas e contas que não fecham. nil = recuse.
-- A missão é a que o SERVIDOR anotou no começo, nunca a que o aparelho disser.
function Missions.cleanRun(raw: any, mission: number): Run?
	if
		type(raw) ~= "table"
		or type(raw.won) ~= "boolean"
		or not within(raw.time, 0, MAX_TIME)
		or type(raw.letter) ~= "string"
		or not ORDER[raw.letter]
		or not isInt(raw.maxCombo, 0, 1e5)
		or not isInt(raw.hurts, 0, 1e5)
		or not isInt(raw.perfects, 0, 1e5)
		or not isInt(raw.livesLost, 0, Config.LIVES)
		or type(raw.killsByKind) ~= "table"
		or raw.livesLost > raw.hurts
		or raw.won and (raw.time <= 0 or raw.livesLost >= Config.LIVES)
	then
		return nil
	end
	local killed: { [string]: number } = {}
	for kind in Config.MOBS do
		local n = raw.killsByKind[kind]
		if n ~= nil then
			if not isInt(n, 0, 1e5) then
				return nil
			end
			killed[kind] = n
		end
	end
	for kind in raw.killsByKind do
		if killed[kind] == nil then
			return nil -- monstro que não existe
		end
	end
	-- dá para derrubar o chefe e perder: a última flecha acerta depois da queda
	local bosses = killed.chefe or 0
	if bosses > 1 or raw.won and bosses == 0 then
		return nil
	end
	return {
		mission = mission,
		won = raw.won == true,
		time = raw.time,
		letter = raw.letter,
		maxCombo = raw.maxCombo,
		hurts = raw.hurts,
		perfects = raw.perfects,
		livesLost = raw.livesLost,
		killsByKind = killed,
	}
end

------------------------------------------------------- progresso salvo

-- Aceita qualquer coisa e devolve sempre um estado válido e novo: o que não
-- presta sai, o resto fica. `ranks` é a tabela antiga de notas da ficha
-- (missão -> letra), para ninguém perder o que já tinha.
function Missions.clean(raw: any, ranks: any?): State
	local state = Missions.new()
	local from: any = if type(raw) == "table" then raw else {}
	local function part(name: string): any
		return if type(from[name]) == "table" then from[name] else {}
	end
	local claimed, ready, progress, tries =
		part("claimed"), part("ready"), part("progress"), part("tries")

	local normals, repeats = 0, 0
	for id in BY_ID do
		if REPEATS[id] == nil and claimed[id] == true then
			state.claimed[id] = true
		end
	end
	-- na ordem das listas, para o resultado ser sempre o mesmo
	for _, list in { NORMAL, REPEAT } do
		for _, def in list do
			local id = def.id
			local isRepeat = REPEATS[id] ~= nil
			if state.claimed[id] then
				continue
			end
			local room = if isRepeat then normals + repeats < ACTIVE else normals < NORMALS
			if isInt(ready[id], 1, MAX_MISSION) and room then
				state.ready[id] = ready[id]
				if isRepeat then
					repeats += 1
				else
					normals += 1
				end
			else
				if def.goal and isInt(progress[id], 1, MAX_COUNT) then
					-- se a meta diminuiu numa atualização, completa na próxima partida
					state.progress[id] = math.min(progress[id], def.goal - 1)
				end
				if not isRepeat and isInt(tries[id], 1, MAX_COUNT) then
					state.tries[id] = tries[id]
				end
			end
		end
	end
	if isInt(from.turn, 1, #REPEAT) then
		state.turn = from.turn
	end

	local records = part("records")
	local old: any = if type(ranks) == "table" then ranks else {}
	for mission = 1, MAX_MISSION do
		local key = tostring(mission)
		local r = if type(records[key]) == "table" then records[key] else {}
		local new: Record = {}
		if within(r.time, 0.01, MAX_TIME) then
			new.time = r.time
		end
		for _, letter in { r.letter, old[key] } :: { any } do
			if
				type(letter) == "string"
				and (ORDER[letter] or 0) > (ORDER[new.letter or ""] or 0)
			then
				new.letter = letter
			end
		end
		if new.time or new.letter then
			state.records[key] = new
		end
	end
	return state
end

return Missions
