--!strict
-- Árvore de habilidades da Lia (docs/ARVORE-V6.md, aprovada). Só regras e textos:
-- não usa nada do Roblox e não mexe na luta.
--
-- Três tabelas simples:
--   State  o que se salva: 3 composições e qual está em uso
--   Sheet  uma composição: caminho, ups de cada item e a forma escolhida
--   Kit    o que a luta lê: já conferido, com todos os itens presentes
--
-- Refazer é grátis, então toda árvore dentro da lei vale. Por isso o aparelho pode
-- mandar o State inteiro e o servidor só precisa de `validate`.

export type Form = { name: string, ups: { string } } -- ups 2, 3 e 4
export type Item = {
	id: string, -- vai para o progresso salvo: nunca mude nem reaproveite
	name: string,
	kind: string, -- "habilidade" | "combo" | "passiva"
	path: string, -- quem vê: "todos" | "solista" | "regente"
	bar: number, -- barras que gasta; 0 no combo e nas passivas
	text: string, -- o que faz sem nenhum up
	ups: { string }, -- 4 textos; só o primeiro quando há formas; nenhum nas iniciais
	forms: { agudo: Form, grave: Form }?,
}
export type Path = {
	id: string,
	name: string,
	text: string,
	rule: string, -- regra grátis, vale assim que escolhe
	good: string, -- como vence o chefe
	bad: string,
	warn: string, -- mostrar antes de confirmar
}
export type Sheet = {
	path: string?, -- nil antes de escolher
	ups: { [string]: number }, -- id -> 1 a 4; sem ups, sem chave
	forms: { [string]: string }, -- id -> "agudo" | "grave"
}
export type State = {
	using: number,
	sheets: { Sheet }, -- sempre 3
	gift: boolean, -- o primeiro ponto já foi posto no Refrão
}
export type Kit = {
	path: string, -- "" | "solista" | "regente"
	bars: { string }, -- a habilidade de 1, 2 e 3 barras
	ups: { [string]: number }, -- TODOS os itens, 0 quando não tem
	forms: { [string]: string }, -- TODOS os itens, "" quando não tem
}
export type Row = {
	item: Item,
	ups: number,
	form: string?,
	built: number, -- até que up está pronto no jogo; esconda o resto
	can: boolean, -- dá para gastar 1 ponto aqui agora
	why: string?, -- quando não dá
	asks: boolean, -- o próximo toque tem que perguntar agudo ou grave
}
-- O que mostrar no treino, sem gastar ponto. O que faltar fica como está.
export type Trial = { path: string?, id: string?, ups: number?, form: string? }
type Built = { base: number, agudo: number, grave: number }

local SHEETS, MAX_UPS, LIMIT = 3, 4, 12
local PATH_LEVEL, LAST_LEVEL = 4, 20
local GIFT = "refrao"

-- O QUE JÁ EXISTE NA LUTA. Quem programa a luta muda aqui, e só aqui.
-- base: até que up do item (0 a 4; com formas, 0 ou 1). agudo e grave: até que up da
-- forma (0, 2, 3 ou 4). A escolha só abre com as DUAS formas prontas até o up 2.
local READY: { [string]: Built } = {
	refrao = { base = 0, agudo = 0, grave = 0 },
	diapasao = { base = 0, agudo = 0, grave = 0 },
	tambor = { base = 0, agudo = 0, grave = 0 },
	solo = { base = 0, agudo = 0, grave = 0 },
	orquestra = { base = 0, agudo = 0, grave = 0 },
	arco = { base = 0, agudo = 0, grave = 0 },
	passo = { base = 0, agudo = 0, grave = 0 },
	ouvido = { base = 0, agudo = 0, grave = 0 },
	compasso = { base = 0, agudo = 0, grave = 0 },
	bis = { base = 0, agudo = 0, grave = 0 },
}

-- Na ordem da tela.
local ITEMS: { Item } = {
	{
		id = "refrao",
		name = "Refrão",
		kind = "habilidade",
		path = "todos",
		bar = 1,
		text = "Repete os últimos golpes em quem tem notas",
		ups = { "Quem morre no eco passa as notas que sobraram ao vizinho" },
		forms = {
			agudo = {
				name = "Cânone",
				ups = {
					"O eco toca nos marcados e depois nos vizinhos deles",
					"A segunda volta deixa 1 nota em cada um",
					"Se a segunda volta pegar 3 ou mais, vem uma terceira",
				},
			},
			grave = {
				name = "Contratempo",
				ups = {
					"Espera 1 segundo e junta tudo num golpe que atordoa",
					"Se acertar durante o aviso de ataque, corta o ataque",
					"Com as notas cheias, devolve meia barra",
				},
			},
		},
	},
	{
		id = "diapasao",
		name = "Diapasão",
		kind = "habilidade",
		path = "solista",
		bar = 2,
		text = "Finca no alvo por 6 segundos: cada acerto nele soa de novo",
		ups = { "Enquanto está fincado, as notas não somem" },
		forms = {
			agudo = {
				name = "Vibrato",
				ups = {
					"O segundo som vai para quem está perto",
					"Se o alvo morre, o diapasão pula para outro",
					"No fim, estoura mais forte quanto mais acertos recebeu",
				},
			},
			grave = {
				name = "Pêndulo",
				ups = {
					"A cada 2 segundos o alvo perde o compasso e demora a atacar",
					"Corta o primeiro golpe pesado do alvo",
					"Com o golpe cortado, o alvo cai; o chefe fica aberto",
				},
			},
		},
	},
	{
		id = "tambor",
		name = "Tambor",
		kind = "habilidade",
		path = "regente",
		bar = 2,
		text = "Bate quando a Lia acerta e marca quem está perto",
		ups = { "Os monstros próximos preferem atacar o tambor" },
		forms = {
			agudo = {
				name = "Caixa",
				ups = {
					"Batida leve a cada acerto",
					"Pode ter 2 caixas",
					"Um fio de som liga as duas e marca quem cruza",
				},
			},
			grave = {
				name = "Bumbo",
				ups = {
					"Batida pesada a cada 4 acertos, que derruba",
					"A batida joga para cima, na mira do tiro no ar",
					"Se o bumbo quebrar, dá uma última batida enorme",
				},
			},
		},
	},
	{
		id = "solo",
		name = "Solo",
		kind = "habilidade",
		path = "solista",
		bar = 3,
		text = "Todas as notas da tela voam para um monstro",
		ups = { "As notas machucam quem está no caminho" },
		forms = {
			agudo = {
				name = "Cadência",
				ups = {
					"Por 3 segundos, cada toque no ataque solta uma nota",
					"Dá para andar e pular tocando",
					"Se ninguém acertar a Lia, termina numa onda",
				},
			},
			grave = {
				name = "Última Nota",
				ups = {
					"Espera 2 segundos: tudo que acertar entra num golpe só",
					"Se acabar com o alvo, a sobra vai para os marcados",
					"Se acabar com o alvo, devolve 1 barra",
				},
			},
		},
	},
	{
		id = "orquestra",
		name = "Orquestra",
		kind = "habilidade",
		path = "regente",
		bar = 3,
		text = "Por 8 segundos, flauta e sino tocam a cada acerto da Lia",
		ups = { "Começa com um tambor no chão" },
		forms = {
			agudo = {
				name = "Festa",
				ups = {
					"Tocam em roda, mais rápido enquanto ela não para de acertar",
					"A cada 10 acertos dura mais 1 segundo, até 4",
					"Termina com um Coro em todos os marcados",
				},
			},
			grave = {
				name = "Réquiem",
				ups = {
					"Tocam devagar, e todos demoram mais a atacar",
					"Quem morre vira mais uma voz e toca uma vez",
					"Ao acabar, todos os marcados caem",
				},
			},
		},
	},
	{
		id = "arco",
		name = "Arco",
		kind = "combo",
		path = "todos",
		bar = 0,
		text = "Os tiros, no chão e no ar",
		ups = { "O último tiro da sequência deixa 2 notas" },
		forms = {
			agudo = {
				name = "Flecha Aguda",
				ups = {
					"Uma nota pula para o vizinho",
					"O pulo alcança quem está em cima de plataforma",
					"O último tiro marca todos em volta do alvo",
				},
			},
			grave = {
				name = "Flecha Grave",
				ups = {
					"As notas pesam: com 3, o monstro demora mais a atacar",
					"Com 5 notas (3 na Regente), o tiro forte derruba até armadura",
					"Quem é derrubado derruba e marca quem encostar",
				},
			},
		},
	},
	{
		id = "passo",
		name = "Passo em Falso",
		kind = "combo",
		path = "todos",
		bar = 0,
		text = "O chute saindo da corrida",
		ups = {
			"O chute deixa uma cópia de som que atrai os monstros",
			"A cópia marca quem bate nela",
			"Esquivar de novo troca a Lia de lugar com a cópia",
			"A cópia atira junto enquanto dura",
		},
	},
	{
		id = "ouvido",
		name = "Ouvido",
		kind = "passiva",
		path = "todos",
		bar = 0,
		text = "Para quem desvia bem",
		ups = {
			"Depois da esquiva perfeita, 2 tiros saem afinados, não 1",
			"Quem errou o golpe ganha 2 notas",
			"Quem errou o golpe fica tonto; o chefe, não",
			"A esquiva perfeita toca um Refrão grátis em quem errou",
		},
	},
	{
		id = "compasso",
		name = "Compasso",
		kind = "passiva",
		path = "todos",
		bar = 0,
		text = "Para quem não para de atirar",
		ups = {
			"Todo 8º acerto seguido é um tempo forte: deixa 2 notas",
			"O tempo forte também empurra",
			"A sequência aguenta uma esquiva sem quebrar",
			"O 3º tempo forte seguido solta uma onda em volta dela",
		},
	},
	{
		id = "bis",
		name = "Bis",
		kind = "passiva",
		path = "todos",
		bar = 0,
		text = "Para quem cai bastante",
		ups = {
			"Ao cair, todas as notas da tela tocam",
			"Ao levantar, os tiros deixam 2 notas por 5 segundos",
			"Pegar poção marca todos em volta",
			"Uma vez por partida, um golpe fatal deixa 1 de vida",
		},
	},
}

-- As de 2 e 3 barras antes do caminho. Não têm ups nem são salvas.
local STARTERS: { Item } = {
	{
		id = "vaivolta",
		name = "Vai e Volta",
		kind = "habilidade",
		path = "todos",
		bar = 2,
		text = "A onda traz todas as notas para o monstro mais perto",
		ups = {},
	},
	{
		id = "coro",
		name = "Coro da Floresta",
		kind = "habilidade",
		path = "todos",
		bar = 3,
		text = "Cada monstro com notas solta uma onda",
		ups = {},
	},
}

local PATHS: { Path } = {
	{
		id = "solista",
		name = "Solista",
		text = "Tudo num alvo só",
		rule = "O alvo guarda até 8 notas; os outros, só 2",
		good = "Enche o chefe de notas e escolhe a hora do golpe",
		bad = "Sofre quando fica cercada",
		warn = "Você abre Solista. Regente fecha. Dá para trocar de graça no acampamento.",
	},
	{
		id = "regente",
		name = "Regente",
		text = "Meus instrumentos tocam comigo",
		rule = "Cada monstro guarda até 3 notas, mas os instrumentos também marcam",
		good = "Continua acertando o chefe enquanto desvia",
		bad = "Sofre sem os instrumentos ou se parar de acertar",
		warn = "Você abre Regente. Solista fecha. Dá para trocar de graça no acampamento.",
	},
}

local BY_ID: { [string]: Item } = {}
for _, item in ITEMS do
	BY_ID[item.id] = item
end

local Tree = {
	ITEMS = ITEMS,
	STARTERS = STARTERS,
	PATHS = PATHS,
	READY = READY,
	PATHS_READY = false, -- só com Solista E Regente jogáveis (passos 6 e 7 do plano)
	FORMS = {
		agudo = { name = "Agudo", text = "Espalha e acelera" },
		grave = { name = "Grave", text = "Concentra e segura" },
	},
	SHEETS = SHEETS,
	LIMIT = LIMIT,
	PATH_LEVEL = PATH_LEVEL,
}

local function isForm(form: unknown): boolean
	return form == "agudo" or form == "grave"
end

local function isPath(path: unknown): boolean
	return path == "solista" or path == "regente"
end

local function emptySheet(): Sheet
	return { path = nil, ups = {}, forms = {} }
end

-- Até que up este item existe no jogo, com esta forma. Sem forma escolhida, os pontos
-- que vieram do outro caminho ficam guardados até o tamanho da maior.
local function built(item: Item, form: string?): number
	local now = READY[item.id]
	if not now or (item.path ~= "todos" and not Tree.PATHS_READY) then
		return 0
	elseif not item.forms then
		return math.min(MAX_UPS, now.base)
	elseif now.base < 1 then
		return 0
	elseif now.agudo < 2 or now.grave < 2 then
		return 1
	elseif form == "agudo" then
		return now.agudo
	elseif form == "grave" then
		return now.grave
	end
	return math.max(now.agudo, now.grave)
end

-- Tem pontos do up 2 para cima, mas ainda não disse agudo ou grave.
local function isPending(sheet: Sheet, item: Item): boolean
	return item.forms ~= nil and (sheet.ups[item.id] or 0) >= 2 and not sheet.forms[item.id]
end

local function sees(sheet: Sheet, item: Item): boolean
	return item.path == "todos" or item.path == sheet.path
end

local function setUps(sheet: Sheet, id: string, ups: number)
	sheet.ups[id] = (if ups > 0 then ups else nil) :: any
	if ups < 2 then
		sheet.forms[id] = nil
	end
end

local function copy(sheet: Sheet): Sheet
	return {
		path = sheet.path,
		ups = table.clone(sheet.ups),
		forms = table.clone(sheet.forms),
	}
end

-- Os pontos de cada barra passam para a habilidade do outro lado, sem a forma.
local function movePath(sheet: Sheet, path: string)
	local byBar: { [number]: number } = {}
	for _, item in ITEMS do
		if item.path ~= "todos" then
			if item.path == sheet.path then
				byBar[item.bar] = sheet.ups[item.id] or 0
			end
			setUps(sheet, item.id, 0)
		end
	end
	sheet.path = path
	for _, item in ITEMS do
		if item.path == path then
			setUps(sheet, item.id, math.min(byBar[item.bar] or 0, built(item)))
		end
	end
end

------------------------------------------------------------------- pontos

-- Quantos pontos este nível dá ao todo: níveis 1 a 4 e, depois, os pares até o 20.
function Tree.points(level: number): number
	if not (level >= 1) then
		return 1
	end
	local at = math.min(math.floor(level), LAST_LEVEL)
	return if at <= 4 then at else 4 + (at - 4) // 2
end

-- O próximo nível que dá ponto; nil quando acabaram.
function Tree.nextPoint(level: number): number?
	for at = 1, LAST_LEVEL do
		if at > level and Tree.points(at) > Tree.points(level) then
			return at
		end
	end
	return nil
end

function Tree.spent(sheet: Sheet): number
	local n = 0
	for _, ups in sheet.ups do
		n += ups
	end
	return n
end

function Tree.left(level: number, sheet: Sheet): number
	return Tree.points(level) - Tree.spent(sheet)
end

-------------------------------------------------------------- composições

local function giveGift(state: State, level: number)
	local first = state.sheets[1]
	if state.gift or built(BY_ID[GIFT]) < 1 then
		return
	end
	state.gift = true
	if not first.ups[GIFT] and Tree.left(level, first) > 0 then
		setUps(first, GIFT, 1)
	end
end

function Tree.new(): State
	local state: State = { using = 1, sheets = {}, gift = false }
	for i = 1, SHEETS do
		state.sheets[i] = emptySheet()
	end
	giveGift(state, 1)
	return state
end

-- A composição em uso. É a própria: mexer nela muda o State.
function Tree.current(state: State): Sheet
	return state.sheets[state.using]
end

function Tree.use(state: State, index: number): boolean
	if not state.sheets[index] then
		return false
	end
	state.using = index
	return true
end

------------------------------------------------------------------- gastar

-- Dá para pôr 1 ponto neste item agora? Se não, o motivo, pronto para a tela.
function Tree.can(level: number, sheet: Sheet, id: string): (boolean, string?)
	local item = BY_ID[id]
	if not item then
		return false, "Não tem ups"
	elseif not sees(sheet, item) then
		return false, if sheet.path then "É do outro caminho" else "Escolha um caminho"
	end
	local ups = sheet.ups[id] or 0
	if isPending(sheet, item) then
		return false, "Escolha agudo ou grave"
	elseif ups >= MAX_UPS then
		return false, "No máximo"
	elseif ups >= built(item, sheet.forms[id]) then
		return false, "Em breve"
	elseif Tree.left(level, sheet) < 1 then
		local at = Tree.nextPoint(level)
		return false, if at then `Próximo ponto no nível {at}` else "Sem pontos livres"
	end
	return true, nil
end

-- Gasta 1 ponto. No up 2 de quem se transforma, `form` é obrigatória.
function Tree.spend(level: number, sheet: Sheet, id: string, form: string?): (boolean, string?)
	local ok, why = Tree.can(level, sheet, id)
	if not ok then
		return false, why
	end
	local ups = (sheet.ups[id] or 0) + 1
	if ups == 2 and BY_ID[id].forms then
		if not form or not isForm(form) then
			return false, "Escolha agudo ou grave"
		end
		sheet.forms[id] = form
	end
	setUps(sheet, id, ups)
	return true, nil
end

-- Agudo ou grave para quem já tem o up 2: depois de trocar de caminho, ou para mudar
-- de ideia. Os pontos ficam; se a outra forma ainda não vai tão longe, a sobra volta.
function Tree.choose(sheet: Sheet, id: string, form: string): boolean
	local item = BY_ID[id]
	local ups = sheet.ups[id] or 0
	if
		not item
		or not item.forms
		or not sees(sheet, item)
		or not isForm(form)
		or ups < 2
		or built(item, form) < 2
	then
		return false
	end
	sheet.forms[id] = form
	setUps(sheet, id, math.min(ups, built(item, form)))
	return true
end

-- Itens que esperam a escolha de agudo ou grave, na ordem da tela.
function Tree.pending(sheet: Sheet): { string }
	local out: { string } = {}
	for _, item in ITEMS do
		if isPending(sheet, item) then
			table.insert(out, item.id)
		end
	end
	return out
end

-- Devolve o último ponto deste item.
function Tree.undo(sheet: Sheet, id: string): boolean
	local ups = sheet.ups[id] or 0
	if ups < 1 then
		return false
	end
	setUps(sheet, id, ups - 1)
	return true
end

-- Devolve todos os pontos. O caminho fica: ele não custa ponto.
function Tree.reset(sheet: Sheet)
	table.clear(sheet.ups)
	table.clear(sheet.forms)
end

-- Escolhe ou troca o caminho. Só mexe nas de 2 e 3 barras; depois, Tree.pending diz
-- quais precisam escolher de novo agudo ou grave.
function Tree.setPath(level: number, sheet: Sheet, path: string): (boolean, string?)
	if not isPath(path) then
		return false, "Caminho desconhecido"
	elseif not Tree.PATHS_READY then
		return false, "Em breve"
	elseif not (level >= PATH_LEVEL) then
		return false, `Abre no nível {PATH_LEVEL}`
	elseif sheet.path ~= path then
		movePath(sheet, path)
	end
	return true, nil
end

--------------------------------------------------------------------- tela

-- O que esta composição mostra: as 3 habilidades sempre; do resto, só o que já existe.
function Tree.rows(level: number, sheet: Sheet): { Row }
	local out: { Row } = {}
	local function add(item: Item)
		local form = sheet.forms[item.id]
		local size = built(item, form)
		if item.kind ~= "habilidade" and size < 1 then
			return
		end
		local can, why = Tree.can(level, sheet, item.id)
		local ups = sheet.ups[item.id] or 0
		table.insert(out, {
			item = item,
			ups = ups,
			form = form,
			built = size,
			can = can,
			why = why,
			asks = isPending(sheet, item) or (can and ups == 1 and item.forms ~= nil),
		})
	end
	for _, item in ITEMS do
		if sees(sheet, item) then
			add(item)
		end
		if item.id == GIFT and not sheet.path then
			for _, one in STARTERS do
				add(one)
			end
		end
	end
	return out
end

-------------------------------------------------------------------- salvar

-- Aceita qualquer coisa e devolve um State novo e dentro da lei para este nível. Só
-- procura as chaves que conhece, então o tamanho do que chega não importa. Não muda
-- o original. Pontos demais: valem os primeiros, na ordem da tela.
function Tree.validate(level: number, raw: any): State
	local from: any = if type(raw) == "table" then raw else {}
	if type(from.sheets) ~= "table" then
		return Tree.new()
	end
	local state: State = { using = 1, sheets = {}, gift = from.gift == true }
	for i = 1, SHEETS do
		local sheet = emptySheet()
		state.sheets[i] = sheet
		local one: any = from.sheets[i]
		if type(one) ~= "table" then
			continue
		end
		if isPath(one.path) and Tree.PATHS_READY and level >= PATH_LEVEL then
			sheet.path = one.path
		end
		local ups: any = if type(one.ups) == "table" then one.ups else {}
		local forms: any = if type(one.forms) == "table" then one.forms else {}
		local left = Tree.points(level)
		for _, item in ITEMS do
			local id = item.id
			local n: any = ups[id]
			if
				sees(sheet, item)
				and type(n) == "number"
				and n >= 1
				and n <= MAX_UPS
				and n % 1 == 0
			then
				local form: string? = if item.forms and isForm(forms[id]) then forms[id] else nil
				local fits = math.min(n, left, built(item, form))
				if form then
					sheet.forms[id] = form
				end
				setUps(sheet, id, fits)
				left -= fits
			end
		end
	end
	if from.using == 2 or from.using == 3 then
		state.using = from.using
	end
	giveGift(state, level)
	return state
end

--------------------------------------------------------------------- luta

-- O que a luta lê. Sem composição: a Lia sem nenhum up. Quem ainda não escolheu agudo
-- ou grave joga com o up 1.
function Tree.kit(sheet: Sheet?): Kit
	local from = sheet or emptySheet()
	local kit: Kit = {
		path = from.path or "",
		bars = { GIFT, STARTERS[1].id, STARTERS[2].id },
		ups = {},
		forms = {},
	}
	for _, item in ITEMS do
		local id = item.id
		local seen = sees(from, item)
		local form = if seen then from.forms[id] else nil
		local ups = if seen then math.min(from.ups[id] or 0, built(item, form)) else 0
		if item.forms and not form then
			ups = math.min(ups, 1)
		end
		kit.ups[id] = ups
		kit.forms[id] = if form and ups >= 2 then form else ""
		if seen and item.bar > 0 then
			kit.bars[item.bar] = id
		end
	end
	return kit
end

-- Para o botão Experimentar: a composição com esta mudança, sem gastar ponto nem
-- olhar o nível, e sem alterar a composição. O que não está pronto não entra.
function Tree.trial(sheet: Sheet, want: Trial): Kit
	local try = copy(sheet)
	local item = if want.id then BY_ID[want.id] else nil
	local path = if item and item.path ~= "todos" then item.path else want.path
	if path and isPath(path) and Tree.PATHS_READY and path ~= try.path then
		movePath(try, path)
	end
	if item then
		if want.form and isForm(want.form) then
			try.forms[item.id] = want.form
		end
		setUps(
			try,
			item.id,
			want.ups or math.max(try.ups[item.id] or 0, if want.form then 2 else 0)
		)
	end
	return Tree.kit(try)
end

return Tree
