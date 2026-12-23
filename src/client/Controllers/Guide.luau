--!strict
-- O primeiro minuto: ensina uma ação de cada vez, na hora em que ela serve, e só
-- até a pessoa fazer. Nunca para o jogo. Quem já sabe aprende em silêncio.
-- O que foi aprendido é uma tabela simples (id -> true); quem chama guarda.

local Controls = require("./Controls")
local Hud = require("./Hud")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Dungeon = require(ReplicatedStorage.Shared.Dungeon)

local Guide = {}

type Words = { caps: { string }, text: string }
type Lesson = {
	id: string,
	urgent: boolean?, -- passa na frente das outras
	button: string, -- botão de toque que pisca
	words: { [string]: Words }, -- por aparelho: teclado, controle, toque
	when: (d: Dungeon.Dungeon) -> boolean,
	did: (d: Dungeon.Dungeon, input: Dungeon.Input, dt: number) -> boolean,
}

local PRAISE, GAP = 0.9, 1.2 -- "Isso!" e folga até a próxima dica
local LONG, PAUSE = 9, 8 -- dica ignorada descansa e volta
local STICK = 4 -- o aviso de perigo dura mais que o golpe, para dar tempo de ler
local DANGER_MEMORY = 0.8
local NEAR = 5 -- folga além do alcance do golpe avisado

local learned: { [string]: boolean } = {}
local notify: (id: string) -> () = function() end
local current: string? = nil
local shown = 0 -- há quanto tempo a dica está na tela
local rest = 0
local praise = 0
local walked = 0
local sinceDanger = math.huge

local function fighting(d: Dungeon.Dungeon): boolean
	for _, m in d.mobs do
		if
			m.state ~= "dead"
			and m.state ~= "spawn"
			and math.abs(m.x - d.hero.x) < Config.NOTICE
		then
			return true
		end
	end
	return false
end

local function danger(d: Dungeon.Dungeon): boolean
	for _, m in d.mobs do
		local reach = Config.MOBS[m.kind].range + NEAR
		if m.state == "windup" and (m.kind == "chefe" or math.abs(m.x - d.hero.x) < reach) then
			return true
		end
	end
	return false
end

-- Em ordem de importância.
local LESSONS: { Lesson } = {
	{
		id = "esquivar",
		urgent = true,
		button = "dash",
		words = {
			teclado = { caps = { "SHIFT" }, text = "Vermelho é perigo: atravesse!" },
			controle = { caps = { "B" }, text = "Vermelho é perigo: atravesse!" },
			toque = { caps = {}, text = "Vermelho é perigo!\nCORRE atravessa o golpe" },
		},
		when = function()
			return sinceDanger < STICK
		end,
		did = function(d)
			return d.hero.state == "dash" and sinceDanger < DANGER_MEMORY
		end,
	},
	{
		id = "andar",
		button = "stick",
		words = {
			teclado = { caps = { "A", "D" }, text = "Andar (ou setas)" },
			controle = { caps = { "ALAVANCA" }, text = "Andar" },
			toque = { caps = {}, text = "Arraste o polegar\naqui do lado: andar" },
		},
		when = function()
			return true
		end,
		did = function(d, input, dt)
			if input.x ~= 0 and d.hero.moving then
				walked += dt
			end
			return walked > 0.4
		end,
	},
	{
		id = "atirar",
		button = "attack",
		words = {
			teclado = { caps = { "Z" }, text = "Atirar (ou clique)" },
			controle = { caps = { "X" }, text = "Atirar" },
			toque = { caps = {}, text = "ATIRAR: acerte de longe,\nantes que cheguem" },
		},
		when = fighting,
		did = function(d)
			local atk = d.hero.atk
			return d.hero.state == "attack" and atk ~= nil and string.sub(atk, 1, 1) ~= "s"
		end,
	},
	{
		id = "pular",
		button = "jump",
		words = {
			teclado = { caps = { "ESPAÇO" }, text = "Pular. De novo no ar: mais alto" },
			controle = { caps = { "A" }, text = "Pular. De novo no ar: mais alto" },
			toque = { caps = {}, text = "PULO: saltar\nDe novo no ar: mais alto" },
		},
		when = function(d)
			return learned.atirar and fighting(d)
		end,
		did = function(d)
			local h = d.hero
			return h.air and h.vy > 0 and h.state ~= "hurt" and h.state ~= "dead"
		end,
	},
	{
		id = "carregar",
		button = "attack",
		words = {
			teclado = { caps = { "Z" }, text = "Segure e depois solte: especial" },
			controle = { caps = { "X" }, text = "Segure e depois solte: especial" },
			toque = { caps = {}, text = "Segure ATIRAR,\ndepois solte: especial" },
		},
		when = function(d)
			local h = d.hero
			return learned.atirar and (h.state == "charge" or h.mana >= Config.BAR and fighting(d))
		end,
		did = function(d)
			local atk = d.hero.atk
			return d.hero.state == "attack" and atk ~= nil and string.sub(atk, 1, 1) == "s"
		end,
	},
}

local function show(lesson: Lesson, d: Dungeon.Dungeon)
	local device = Controls.device()
	local words = lesson.words[device]
	if lesson.id == "carregar" and d.hero.state == "charge" and d.hero.charge >= 1 then
		Hud.hint({ id = "solte", caps = {}, text = "Agora solte!", button = lesson.button })
		return
	end
	Hud.hint({
		id = `{lesson.id}/{device}`,
		caps = words.caps,
		text = words.text,
		button = lesson.button,
	})
end

local function learn(id: string)
	learned[id] = true
	if current == id then
		current = nil
		praise, rest = PRAISE, PRAISE + GAP
		Hud.hint({ id = "isso", caps = {}, text = "Isso!", good = true })
	end
	notify(id)
end

-- done: o que esta pessoa já aprendeu. A tabela recebida não é alterada.
function Guide.start(done: { [string]: boolean })
	learned = table.clone(done)
	current = nil
	shown, praise, walked = 0, 0, 0
	rest = 0.6
	sinceDanger = math.huge
	Hud.hint(nil)
end

-- Avisa cada ação aprendida, uma vez.
function Guide.onLearned(fn: (id: string) -> ())
	notify = fn
end

-- Todo quadro de jogo; input é o último Controls.read().
function Guide.update(d: Dungeon.Dungeon, input: Dungeon.Input, dt: number)
	sinceDanger = if danger(d) then 0 else sinceDanger + dt
	rest -= dt
	praise -= dt

	local left = false
	for _, lesson in LESSONS do
		if not learned[lesson.id] then
			if lesson.did(d, input, dt) then
				learn(lesson.id)
			else
				left = true
			end
		end
	end
	if d.won or d.lost or d.hero.state == "dead" or (not left and praise <= 0) then
		current = nil
		Hud.hint(nil)
		return
	end

	local pick: Lesson? = nil
	for _, lesson in LESSONS do
		if not learned[lesson.id] and (lesson.urgent or rest <= 0) and lesson.when(d) then
			pick = lesson
			break
		end
	end
	if not pick then
		current = nil
		if praise <= 0 then
			Hud.hint(nil)
		end
		return
	end
	if pick.id ~= current then
		current, shown = pick.id, 0
	end
	shown += dt
	if shown > LONG and not pick.urgent then
		current = nil
		rest = PAUSE
		Hud.hint(nil)
		return
	end
	show(pick, d)
end

return Guide
