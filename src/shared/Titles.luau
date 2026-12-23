--!strict
-- Títulos: um nome que aparece com o herói. SÓ ENFEITE: não dão vida, força nem
-- XP. Só regras: não usa nada do Roblox. O estado pode ser guardado como está.
--
-- Ganhou, é para sempre, mesmo que a regra do título mude depois.

local Missions = require("./Missions")

export type State = {
	owned: { [string]: boolean },
	shown: string?, -- o que aparece; um de cada vez
	wins: number, -- vitórias somadas, em qualquer dificuldade
	broken: number, -- vezes em que bateu o próprio tempo
}
-- O que a pessoa já fez, tirado do resto da ficha.
export type Facts = {
	records: { [string]: Missions.Record },
	sets: number, -- conjuntos completos na coleção
	legends: number, -- peças já achadas na raridade lendária
}
export type Row = {
	id: string,
	name: string,
	hint: string, -- como ganhar
	progress: number,
	goal: number,
	owned: boolean,
	shown: boolean,
}

type Def = {
	id: string, -- vai para o progresso salvo: nunca mude nem reaproveite
	name: string,
	hint: string,
	goal: number,
	count: (state: State, facts: Facts) -> number,
}

local MAX_COUNT = 1e6
local ORDER: { [string]: number } = { F = 1, E = 2, D = 3, C = 4, B = 5, A = 6, S = 7, SS = 8 }

local function wins(state: State): number
	return state.wins
end

-- Em quantas dificuldades já tirou esta nota ou melhor.
local function graded(letter: string): (State, Facts) -> number
	return function(_, facts)
		local n = 0
		for _, record in facts.records do
			if (ORDER[record.letter or ""] or 0) >= ORDER[letter] then
				n += 1
			end
		end
		return n
	end
end

local function hardest(_: State, facts: Facts): number
	local most = 0
	for mission in facts.records do
		most = math.max(most, tonumber(mission) or 0)
	end
	return most
end

local function broken(state: State): number
	return state.broken
end

local function sets(_: State, facts: Facts): number
	return facts.sets
end

local function legends(_: State, facts: Facts): number
	return facts.legends
end

-- Sem masculino ou feminino: o título serve para qualquer pessoa e herói.
local function def(
	id: string,
	name: string,
	hint: string,
	goal: number,
	count: (State, Facts) -> number
): Def
	return { id = id, name = name, hint = hint, goal = goal, count = count }
end
local LIST: { Def } = {
	def("v1", "Pé na Mata", "Vença a masmorra", 1, wins),
	def("v5", "Trilha Conhecida", "Vença 5 vezes", 5, wins),
	def("v15", "Casa na Floresta", "Vença 15 vezes", 15, wins),
	def("v30", "Raiz da Floresta", "Vença 30 vezes", 30, wins),
	def("v60", "Lenda da Mata", "Vença 60 vezes", 60, wins),
	def("d3", "Sem Medo", "Vença a dificuldade 3", 3, hardest),
	def("d6", "Casca Grossa", "Vença a dificuldade 6", 6, hardest),
	def("d10", "Coração de Carvalho", "Vença a dificuldade 10", 10, hardest),
	def("a1", "Som Limpo", "Vença com nota A", 1, graded("A")),
	def("s1", "Acorde Perfeito", "Vença com nota S", 1, graded("S")),
	def("s3", "Sinfonia", "Nota S em 3 dificuldades", 3, graded("S")),
	def("ss1", "Voz da Floresta", "Vença com nota SS", 1, graded("SS")),
	def("t3", "Vento nos Pés", "Bata seu tempo 3 vezes", 3, broken),
	def("c1", "Guarda-roupa Cheio", "Complete um conjunto", 1, sets),
	def("l1", "Brilho Raro", "Ache uma peça lendária", 1, legends),
}

local BY_ID: { [string]: Def } = {}
for _, one in LIST do
	BY_ID[one.id] = one
end

local Titles = { LIST = LIST }

function Titles.new(): State
	return { owned = {}, shown = nil, wins = 0, broken = 0 }
end

-- Uma vitória aceita.
function Titles.win(state: State)
	state.wins = math.min(MAX_COUNT, state.wins + 1)
end

-- Bateu o próprio tempo; a primeira vitória numa dificuldade não conta.
function Titles.faster(state: State)
	state.broken = math.min(MAX_COUNT, state.broken + 1)
end

-- Entrega os títulos merecidos e devolve só os novos. O primeiro da vida já
-- aparece; depois disso, quem escolhe é a pessoa.
function Titles.award(state: State, facts: Facts): { string }
	local new: { string } = {}
	local first = next(state.owned) == nil
	for _, one in LIST do
		if not state.owned[one.id] and one.count(state, facts) >= one.goal then
			state.owned[one.id] = true
			table.insert(new, one.id)
		end
	end
	if first and #new > 0 then
		state.shown = new[1]
	end
	return new
end

-- nil esconde. false: título que a pessoa não tem.
function Titles.show(state: State, id: unknown): boolean
	if id == nil then
		state.shown = nil
		return true
	end
	if type(id) ~= "string" or not BY_ID[id] or not state.owned[id] then
		return false
	end
	state.shown = id
	return true
end

-- O texto do título; nil quando não há nenhum à mostra.
function Titles.name(id: string?): string?
	local one = if id then BY_ID[id] else nil
	return if one then one.name else nil
end

-- Todos, na ordem da lista, para a tela de títulos.
function Titles.rows(state: State, facts: Facts): { Row }
	local out: { Row } = {}
	for _, one in LIST do
		local owned = state.owned[one.id] == true
		table.insert(out, {
			id = one.id,
			name = one.name,
			hint = one.hint,
			progress = if owned then one.goal else math.min(one.goal, one.count(state, facts)),
			goal = one.goal,
			owned = owned,
			shown = state.shown == one.id,
		})
	end
	return out
end

-- Aceita qualquer coisa e devolve um estado válido e novo. `records` serve para
-- fichas de antes dos títulos: cada dificuldade com recorde foi vencida ao menos
-- uma vez.
function Titles.clean(raw: any, records: { [string]: Missions.Record }): State
	local state = Titles.new()
	local from: any = if type(raw) == "table" then raw else {}
	if type(from.owned) == "table" then
		for id in BY_ID do
			if from.owned[id] == true then
				state.owned[id] = true
			end
		end
	end
	local function count(value: any): number
		return if type(value) == "number"
				and value >= 0
				and value <= MAX_COUNT
				and value % 1 == 0
			then value
			else 0
	end
	local least = 0
	for _ in records do
		least += 1
	end
	state.wins = math.max(count(from.wins), least)
	state.broken = count(from.broken)
	Titles.show(state, from.shown)
	return state
end

return Titles
