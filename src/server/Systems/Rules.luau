--!strict
-- Regras do progresso salvo: ficha nova, versões antigas, conferência do que o
-- aparelho conta e cálculo do prêmio. Só faz conta: não usa DataStore, tempo nem
-- RemoteEvent, então dá para testar fora do Studio (tests/save.luau).
--
-- O QUE NÃO É CONFERIDO: a luta roda no aparelho, então o servidor não vê as
-- mortes nem o rank. Quem alterar o próprio jogo consegue mentir que venceu com
-- SS, respeitando o tempo mínimo e o número de monstros da fase. Isso é aceitável
-- SÓ enquanto não houver troca de itens, luta entre jogadores nem placar: a
-- trapaça não atinge mais ninguém. Antes de criar qualquer um dos três,
-- Shared/Dungeon precisa rodar no servidor.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Loot = require(ReplicatedStorage.Shared.Loot)
local Missions = require(ReplicatedStorage.Shared.Missions)
local Outfits = require(ReplicatedStorage.Shared.Outfits)
local Progress = require(ReplicatedStorage.Shared.Progress)
local Rank = require(ReplicatedStorage.Shared.Rank)
local Stage = require(ReplicatedStorage.Shared.Stage)

export type Profile = {
	version: number,
	level: number,
	xp: number,
	mission: number,
	ranks: { [string]: string }, -- chave em texto: número solto vira buraco no JSON
	bag: Loot.Bag,
	missions: Missions.State, -- desafios e recordes (melhor tempo e nota)
}
export type Summary = { won: boolean, area: number, kills: number, letter: string }
export type Reward = { xp: number, drops: { Loot.Item } }

local VERSION = 2
local MAX_MISSION = 100
local FIRST_SET = "guardia" -- a heroína já começa vestida de "aprendiz"

-- Piso do tempo de partida. De propósito abaixo do possível (um robô invencível
-- leva uns 40 s; o piso dá uns 23): pegar trapaça não vale punir quem joga bem.
local WAVE_SECONDS = 1.6
local LOSS_SECONDS = 8 -- perder as 3 vidas de propósito leva mais de 11 s
local CLOCK_SLACK = 2 -- o tempo contado pode passar do relógio do servidor em 2 s
local LAG = 0.9 -- o aviso de começo pode chegar mais atrasado que o de fim

local ORDER: { [string]: number } = { F = 1, E = 2, D = 3, C = 4, B = 5, A = 6, S = 7, SS = 8 }
local ROOMS = #Stage.rooms
local SLOTS: { [string]: boolean } = {}
for _, list in { Outfits.SLOTS, Outfits.ACCESSORIES } do
	for _, slot in list do
		SLOTS[slot] = true
	end
end

local CATALOG = Loot.catalog(Outfits.PIECES, Outfits.SETS, FIRST_SET)

local Rules = {
	VERSION = VERSION,
	MAX_MISSION = MAX_MISSION,
	-- MIGRATIONS[n] recebe a ficha da versão n e devolve a da versão n + 1.
	-- Mudou o formato? Suba VERSION e escreva o passo; nunca apague os antigos.
	MIGRATIONS = {
		-- 2: desafios e recordes. As notas que a pessoa já tinha viram recorde.
		[1] = function(data: any): any
			data.missions = Missions.clean(nil, data.ranks)
			return data
		end,
	} :: { [number]: (any) -> any },
}

function Rules.newProfile(): Profile
	local start = Progress.new()
	return {
		version = Rules.VERSION,
		level = start.level,
		xp = start.xp,
		mission = 1,
		ranks = {},
		bag = Loot.newBag(),
		missions = Missions.new(),
	}
end

-- Inteiro de verdade, dentro da faixa. NaN e infinito não passam.
local function isInt(value: unknown, low: number, high: number): boolean
	return type(value) == "number"
		and value == value
		and value >= low
		and value <= high
		and value % 1 == 0
end

local function isBag(bag: any): boolean
	if
		type(bag) ~= "table"
		or type(bag.items) ~= "table"
		or type(bag.equipped) ~= "table"
		or type(bag.look) ~= "table"
		or not isInt(bag.nextUid, 1, 2 ^ 50)
		or not isInt(bag.pity, 0, 2 ^ 50)
	then
		return false
	end
	for _, item in bag.items do
		if
			type(item) ~= "table"
			or not isInt(item.uid, 1, bag.nextUid - 1)
			or type(item.piece) ~= "string"
			or type(item.slot) ~= "string"
			or type(item.rarity) ~= "string"
			or type(item.level) ~= "number"
			or type(item.stats) ~= "table"
			or type(item.stats.hp) ~= "number"
			or type(item.stats.power) ~= "number"
			or type(item.stats.mana) ~= "number"
		then
			return false
		end
	end
	return true
end

-- Atualiza uma ficha guardada. Devolve nil e o motivo quando não dá para confiar
-- nela: nesse caso NINGUÉM pode gravar por cima.
function Rules.migrate(raw: any): (Profile?, string?)
	if type(raw) ~= "table" or not isInt(raw.version, 1, 1e6) then
		return nil, "ficha sem versão"
	end
	if raw.version > Rules.VERSION then
		return nil, "ficha de uma versão mais nova do jogo"
	end
	local data = raw
	while data.version < Rules.VERSION do
		local from = data.version
		local step = Rules.MIGRATIONS[from]
		if not step then
			return nil, `falta a migração da versão {from}`
		end
		local ok, result = pcall(step, data)
		if not ok or type(result) ~= "table" then
			return nil, `migração da versão {from} falhou: {result}`
		end
		data = result
		data.version = from + 1
	end
	if
		not isInt(data.level, 1, 1e6)
		or type(data.xp) ~= "number"
		or not (data.xp >= 0 and data.xp < math.huge)
		or not isInt(data.mission, 1, MAX_MISSION)
		or type(data.ranks) ~= "table"
		or not isBag(data.bag)
	then
		return nil, "ficha estragada"
	end
	-- desafio estragado não tranca a ficha: o que não presta sai, o resto fica
	data.missions = Missions.clean(data.missions, data.ranks)
	return data, nil
end

------------------------------------------------------- o que o aparelho conta

-- A missão pedida está liberada?
function Rules.canStart(mission: unknown, unlocked: number): boolean
	return isInt(mission, 1, math.min(unlocked, MAX_MISSION))
end

-- Confere tipos e faixas. Qualquer coisa estranha: nil.
function Rules.readSummary(won: unknown, area: unknown, kills: unknown, letter: unknown): Summary?
	if
		type(won) ~= "boolean"
		or not isInt(area, 1, ROOMS)
		or not isInt(kills, 0, 1e6)
		or type(letter) ~= "string"
		or not ORDER[letter]
		or won and area ~= ROOMS
	then
		return nil
	end
	return { won = won == true, area = area :: number, kills = kills :: number, letter = letter }
end

-- Estes dois espelham spawnWave e stepBoss em Dungeon.luau (o teste compara com
-- partidas de verdade e avisa se um lado mudar).
local function reinforcements(mission: number): number
	return math.min(4, mission - 1)
end
local function summons(mission: number): number
	return 3 + math.min(2, mission - 1)
end

local function mobXp(kind: string, mission: number): number
	return math.floor(Config.MOBS[kind].xp * (1 + 0.3 * (mission - 1)))
end

-- XP de cada monstro das salas antes do chefe, na ordem em que aparecem, e quantos
-- já tinham morrido quando cada sala abriu.
local function mobList(mission: number, lastRoom: number): ({ number }, { number })
	local list: { number }, cleared: { number } = {}, {}
	-- o reforço é sorteado entre dois tipos; o servidor não sabe qual veio
	local extra = (mobXp("geleca", mission) + mobXp("cogumelo", mission)) / 2
	for room = 1, math.min(lastRoom, ROOMS - 1) do
		for _, wave in Stage.rooms[room].waves do
			for _, one in wave do
				table.insert(list, mobXp(one.kind, mission))
			end
			for _ = 1, reinforcements(mission) do
				table.insert(list, extra)
			end
		end
		cleared[room] = #list
	end
	return list, cleared
end

-- Menor tempo possível para chegar aonde a pessoa diz que chegou.
function Rules.minSeconds(summary: Summary): number
	local done = if summary.won then ROOMS else summary.area - 1
	local seconds = 0
	for room = 1, done do
		seconds += #Stage.rooms[room].waves * WAVE_SECONDS
		if room < ROOMS then
			seconds += Stage.WIDTH / Config.DASH_SPEED -- atravessar a sala
		end
	end
	-- sem este piso, "perdi na primeira sala" daria XP a cada 2 segundos
	return math.max(seconds, if summary.won then 0 else LOSS_SECONDS) * LAG
end

-- Fecha uma partida: confere, calcula o XP, sorteia o baú e muda a ficha.
-- Recusado devolve nil e o motivo, sem mexer em nada.
function Rules.finish(
	profile: Profile,
	mission: number,
	summary: Summary,
	elapsed: number,
	seed: number
): (Reward?, string?)
	if elapsed < Rules.minSeconds(summary) then
		return nil, "rápido demais"
	end
	local list, cleared = mobList(mission, summary.area)
	-- só se passa de sala matando todos os de antes
	local needed = if summary.area > 1 then cleared[summary.area - 1] else 0
	if summary.won then
		needed += 1
	end
	if summary.kills < needed then
		return nil, "mortes de menos para essa sala"
	end

	local left = summary.kills - (if summary.won then 1 else 0)
	local xp = if summary.won then mobXp("chefe", mission) else 0
	for i = 1, math.min(left, #list) do
		xp += list[i]
	end
	if summary.area == ROOMS then
		-- além das salas, só os que o chefe chamou; o resto é ignorado
		xp += math.clamp(left - #list, 0, summons(mission)) * mobXp("geleca", mission)
	end
	if summary.won then
		xp *= 1 + Rank.bonus(summary.letter)
	end
	xp = math.floor(xp)

	local save: Progress.Save = { level = profile.level, xp = profile.xp }
	Progress.gain(save, xp)
	profile.level, profile.xp = save.level, save.xp

	local drops: { Loot.Item } = {}
	if summary.won then
		profile.mission = math.clamp(mission + 1, profile.mission, MAX_MISSION)
		local key = tostring(mission)
		if ORDER[summary.letter] > (ORDER[profile.ranks[key]] or 0) then
			profile.ranks[key] = summary.letter
		end
		drops = Loot.chest(profile.bag, CATALOG, mission, summary.letter, seed)
	end
	return { xp = xp, drops = drops }, nil
end

-- Conta a partida nos desafios e recordes. Chame uma vez, só depois de
-- Rules.finish aceitar. O resumo que não bate com o que já foi aceito não conta
-- aqui, mas também não tira o XP e o baú de ninguém.
function Rules.track(
	profile: Profile,
	mission: number,
	summary: Summary,
	raw: unknown,
	elapsed: number
): ({ string }, Missions.NewRecord, string?)
	local none: Missions.NewRecord = { time = false, letter = false, first = false }
	local run = Missions.cleanRun(raw, mission)
	if not run then
		return {}, none, "resumo inválido"
	end
	if run.won ~= summary.won or run.letter ~= summary.letter then
		return {}, none, "resumo diferente do fim da partida"
	end
	local total = 0
	for _, n in run.killsByKind do
		total += n
	end
	if total ~= summary.kills then
		return {}, none, "mortes por tipo não somam o total"
	end
	-- Com folga de sobra: serve só para ninguém cumprir tudo com um número absurdo.
	-- mobList já traz a sala inteira, mais os ajudantes do chefe e ele mesmo.
	if total > 2 * (#mobList(mission, summary.area) + summons(mission) + 1) then
		return {}, none, "mortes demais"
	end
	local floor = if summary.won then Rules.minSeconds(summary) else 0
	run.time = math.clamp(run.time, floor, math.max(floor, elapsed + CLOCK_SLACK))

	local ids: { string } = {}
	for _, challenge in Missions.report(profile.missions, run) do
		table.insert(ids, challenge.id)
	end
	return ids, Missions.record(profile.missions, run), nil
end

-- Entrega o prêmio de um desafio cumprido. false: não estava pronto.
function Rules.claim(profile: Profile, id: unknown): boolean
	local reward = Missions.claim(profile.missions, id)
	if not reward then
		return false
	end
	local save: Progress.Save = { level = profile.level, xp = profile.xp }
	Progress.gain(save, reward.xp)
	profile.level, profile.xp = save.level, save.xp
	return true
end

function Rules.equip(profile: Profile, uid: unknown): boolean
	return isInt(uid, 1, 2 ^ 50) and Loot.equip(profile.bag, uid :: number)
end

function Rules.setLook(profile: Profile, slot: unknown, uid: unknown): boolean
	if type(slot) ~= "string" or not SLOTS[slot] then
		return false
	end
	if uid == nil then
		return Loot.setLook(profile.bag, slot, nil)
	end
	return isInt(uid, 1, 2 ^ 50) and Loot.setLook(profile.bag, slot, uid :: number)
end

return Rules
