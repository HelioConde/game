--!strict
-- Rank ao vivo da masmorra (F até SS). Só faz conta: recebe os eventos de Dungeon
-- e o tempo que passou, e não usa nada do Roblox.
-- Cada letra vale STEP pontos; os números que mudam a dificuldade estão aqui em cima.

export type Rank = {
	score: number,
	best: number, -- maior pontuação da partida
	idle: number, -- segundos de luta desde o último acerto
}

local LETTERS = { "F", "E", "D", "C", "B", "A", "S", "SS" }
local STEP = 100
local MAX = STEP * #LETTERS
local START = 330 -- perto do começo do C

-- Quanto do ganho vale em cada letra: quanto mais alto, mais difícil subir
local GAIN = { 2.4, 2.1, 1.7, 1, 0.56, 0.32, 0.16, 0.07 }
-- Quanto custa apanhar em cada letra
local HURT = { 10, 14, 18, 24, 32, 42, 56, 74 }

-- O acerto paga pelo tempo desde o anterior, até HIT_WINDOW. Assim uma rajada
-- que acerta 10 vezes num instante não vale 10 vezes mais que um golpe só.
local HIT_RATE = 8 -- pontos por segundo acertando sem parar
local HIT_WINDOW = 0.6
local HIT_BASE = 0.12
local KILL = 13
local PERFECT = 30
local SKILL = 5
local DEAD = 115 -- soma com o "hurt" que vem junto

local COMBO_FULL = 35 -- combo em que o ganho chega ao máximo
local COMBO_MIN = 0.25
local COMBO_MAX = 1.9

local IDLE_AFTER = 3
local IDLE_RATE = 14 -- pontos por segundo parada no meio da luta

local Rank = {}

local function index(score: number): number
	return math.clamp(math.floor(score / STEP) + 1, 1, #LETTERS)
end

local function add(r: Rank, amount: number)
	r.score = math.clamp(r.score + amount, 0, MAX)
	r.best = math.max(r.best, r.score)
end

function Rank.new(): Rank
	return { score = START, best = START, idle = 0 }
end

function Rank.event(r: Rank, kind: string, _tag: string, combo: number)
	local i = index(r.score)
	local chain = COMBO_MIN + (COMBO_MAX - COMBO_MIN) * math.clamp(combo / COMBO_FULL, 0, 1)
	if kind == "hit" then
		add(r, (HIT_BASE + HIT_RATE * math.min(r.idle, HIT_WINDOW)) * chain * GAIN[i])
		r.idle = 0
	elseif kind == "kill" then
		add(r, KILL * chain * GAIN[i])
	elseif kind == "perfect" then
		add(r, PERFECT * GAIN[i])
	elseif kind == "skill" then
		add(r, SKILL * GAIN[i])
	elseif kind == "hurt" then
		add(r, -HURT[i])
	elseif kind == "dead" then
		add(r, -DEAD)
		r.idle = 0
	end
end

-- fighting: há monstro vivo na sala. Andar entre as salas não tira ponto.
function Rank.update(r: Rank, dt: number, fighting: boolean)
	if not fighting then
		r.idle = 0
		return
	end
	r.idle += dt
	if r.idle > IDLE_AFTER then
		add(r, -IDLE_RATE * math.min(dt, r.idle - IDLE_AFTER))
	end
end

function Rank.letter(r: Rank): string
	return LETTERS[index(r.score)]
end

-- 0 a 1 dentro da letra atual, para a barra do HUD
function Rank.progress(r: Rank): number
	return math.clamp((r.score - (index(r.score) - 1) * STEP) / STEP, 0, 1)
end

-- Parte extra de XP no fim da fase
function Rank.bonus(letter: string): number
	return if letter == "SS"
		then 0.15
		elseif letter == "S" then 0.1
		elseif letter == "A" then 0.06
		elseif letter == "B" then 0.03
		else 0
end

return Rank
