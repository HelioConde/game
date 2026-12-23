--!strict
-- Corpos, cabelos, fichas de personagem e guarda-roupa. Só dados e contas: não
-- usa nada do Roblox, então dá para testar fora do Studio.
--
-- * Dois corpos, feminino e masculino, com as MESMAS juntas: a pose é uma só, o
--   que muda são as medidas.
-- * O cabelo é separado do corpo e troca sozinho (espaço "cabelo").
-- * O personagem é uma ficha: corpo, cabelo, olhos, pele, detalhes e paleta.
-- * A peça nunca diz uma cor, diz um PAPEL ("primary", "metal"...). A paleta de
--   quem veste decide a cor: é assim que um conjunto serve em todos.
-- * A peça é desenhada uma vez, no corpo feminino; nos outros ela estica junto
--   com a parte do corpo que cobre.
--
-- Roupa nova: criar as peças em PIECES e juntar em SETS. Penteado novo: HAIRS.
-- Personagem novo: criar a ficha em CHARACTERS. Atributos ficam em Loot.luau.

export type Vec = { number } -- { x, y, z } em studs (ou graus, em `turn`)

export type Block = {
	joint: string,
	size: Vec,
	at: Vec,
	paint: string, -- papel da cor
	turn: Vec?,
	shade: number?, -- -1 escurece até preto, 1 clareia até branco
	tag: string?, -- nome para uma peça poder esconder (ex.: topo do cabelo no elmo)
}

export type Joint = { name: string, parent: string?, at: Vec }
-- `joints`: onde fica cada junta. `parts`: o bloco de pele de cada junta, que
-- também é a medida usada para ajustar as roupas.
export type Body = { joints: { [string]: Vec }, parts: { [string]: { size: Vec, at: Vec } } }
export type Palette = { primary: string, secondary: string, accent: string, metal: string }

export type Character = {
	name: string,
	body: string, -- "feminino" | "masculino"
	hair: string, -- penteado de sempre
	hairColor: string,
	eyes: string,
	skin: string,
	details: { Block },
	palette: Palette,
	set: string, -- conjunto inicial
}

export type Piece = {
	name: string,
	slot: string,
	blocks: { Block },
	hides: { [string]: boolean }?, -- mechas que somem ("topo", "tras") ou "cabelo" inteiro
	string: { top: Vec, bottom: Vec }?, -- arco: onde a corda prende, na junta "bow"
}

export type Outfit = {
	character: string,
	gear: { [string]: string }, -- espaço -> peça equipada (atributos)
	-- espaço -> peça só de aparência; "" esconde o espaço. look.cabelo é um penteado.
	look: { [string]: string },
}

-- Bloco pronto para desenhar, com a cor já decidida ({ r, g, b } de 0 a 255).
export type Painted = { joint: string, size: Vec, at: Vec, turn: Vec, color: Vec }

local SLOTS = { "elmo", "peito", "calca", "luvas", "botas", "capa", "arma" }
local ACCESSORIES = { "cabeca", "mascara", "costas" }
local ROLES = { "primary", "secondary", "accent", "metal" }

-- Ordem das juntas: pai sempre antes do filho; "bow" antes de "armR", porque a
-- mão direita procura a corda.
local SKELETON: { { name: string, parent: string? } } = {
	{ name = "hips" },
	{ name = "legR", parent = "hips" },
	{ name = "legL", parent = "hips" },
	{ name = "torso", parent = "hips" },
	{ name = "head", parent = "torso" },
	{ name = "hair", parent = "head" },
	{ name = "cape", parent = "torso" },
	{ name = "armL", parent = "torso" },
	{ name = "bow", parent = "armL" },
	{ name = "armR", parent = "torso" },
}

-- Os corpos olham para -Z, com os pés em y = 0. A cabeça é igual nos dois: todo
-- penteado e todo elmo servem sem ajuste.
local BODIES: { [string]: Body } = {
	feminino = {
		joints = {
			hips = { 0, 1.7, 0 },
			legR = { 0.42, 0, 0 },
			legL = { -0.42, 0, 0 },
			torso = { 0, 0, 0 },
			head = { 0, 1.75, 0 },
			hair = { 0, 1.55, 1.05 },
			cape = { 0, 1.55, 0.5 },
			armL = { -0.9, 1.4, 0 },
			bow = { 0, -1.4, 0 },
			armR = { 0.9, 1.4, 0 },
		},
		parts = {
			hips = { size = { 1.3, 0.5, 0.85 }, at = { 0, 0.05, 0 } },
			torso = { size = { 1.25, 1.45, 0.8 }, at = { 0, 0.95, 0 } },
			head = { size = { 1.8, 1.55, 1.6 }, at = { 0, 0.82, 0 } },
			armR = { size = { 0.5, 1.5, 0.54 }, at = { 0, -0.65, 0 } },
			armL = { size = { 0.5, 1.5, 0.54 }, at = { 0, -0.65, 0 } },
			legR = { size = { 0.56, 1.6, 0.6 }, at = { 0, -0.85, 0 } },
			legL = { size = { 0.56, 1.6, 0.6 }, at = { 0, -0.85, 0 } },
		},
	},
	-- mais alto, de ombros largos e quadril estreito
	masculino = {
		joints = {
			hips = { 0, 1.9, 0 },
			legR = { 0.42, 0, 0 },
			legL = { -0.42, 0, 0 },
			torso = { 0, 0, 0 },
			head = { 0, 1.95, 0 },
			hair = { 0, 1.55, 1.05 },
			cape = { 0, 1.72, 0.58 },
			armL = { -1.18, 1.58, 0 },
			bow = { 0, -1.55, 0 },
			armR = { 1.18, 1.58, 0 },
		},
		parts = {
			hips = { size = { 1.2, 0.55, 0.88 }, at = { 0, 0.05, 0 } },
			torso = { size = { 1.68, 1.62, 0.94 }, at = { 0, 1.06, 0 } },
			head = { size = { 1.8, 1.55, 1.6 }, at = { 0, 0.82, 0 } },
			armR = { size = { 0.64, 1.66, 0.68 }, at = { 0, -0.72, 0 } },
			armL = { size = { 0.64, 1.66, 0.68 }, at = { 0, -0.72, 0 } },
			legR = { size = { 0.62, 1.79, 0.67 }, at = { 0, -0.95, 0 } },
			legL = { size = { 0.62, 1.79, 0.67 }, at = { 0, -0.95, 0 } },
		},
	},
}
local FITTED = BODIES.feminino -- o corpo em que as peças foram desenhadas

local function skeleton(body: Body): { Joint }
	local out: { Joint } = {}
	for _, j in SKELETON do
		table.insert(out, { name = j.name, parent = j.parent, at = body.joints[j.name] })
	end
	return out
end

local function b(
	joint: string,
	size: Vec,
	at: Vec,
	paint: string,
	shade: number?,
	turn: Vec?,
	tag: string?
): Block
	return {
		joint = joint,
		size = size,
		at = at,
		paint = paint,
		shade = shade,
		turn = turn,
		tag = tag,
	}
end

-- Junta listas; `pair` espelha um bloco para os dois lados. "arm" e "leg" viram
-- armR/armL e legR/legL; qualquer outra junta recebe os dois blocos.
local function pair(
	joint: string,
	size: Vec,
	at: Vec,
	paint: string,
	shade: number?,
	turn: Vec?,
	tag: string?
): { Block }
	local limb = joint == "arm" or joint == "leg"
	local t = turn or { 0, 0, 0 }
	return {
		b(if limb then joint .. "R" else joint, size, at, paint, shade, t, tag),
		b(
			if limb then joint .. "L" else joint,
			size,
			{ -at[1], at[2], at[3] },
			paint,
			shade,
			{ t[1], -t[2], -t[3] },
			tag
		),
	}
end

local function join(...: { Block }): { Block }
	local out: { Block } = {}
	for _, list in { ... } do
		for _, block in list do
			table.insert(out, block)
		end
	end
	return out
end

-- --------------------------------------------------------- rosto e penteados

local FACE = join(
	{ b("head", { 0.3, 0.09, 0.1 }, { 0, 0.26, -0.79 }, "ink") },
	pair("head", { 0.36, 0.6, 0.1 }, { 0.4, 0.72, -0.79 }, "eyes"),
	pair("head", { 0.36, 0.2, 0.12 }, { 0.4, 0.98, -0.8 }, "ink"),
	{
		b("head", { 0.15, 0.2, 0.1 }, { 0.47, 0.84, -0.84 }, "white"),
		b("head", { 0.15, 0.2, 0.1 }, { -0.33, 0.84, -0.84 }, "white"),
	}
)

-- Mechas com tag "topo" somem debaixo de elmo; "tras" é o que balança atrás.
local CROWN = {
	b("head", { 2.06, 0.7, 1.96 }, { 0, 1.62, 0.06 }, "hair", nil, nil, "topo"),
	b("head", { 2.06, 1.5, 0.6 }, { 0, 0.95, 0.78 }, "hair"),
}
local HAIRS: { [string]: { Block } } = {
	-- rabo de cavalo
	rabo = join(
		CROWN,
		{
			b("hair", { 0.8, 1.3, 0.65 }, { 0, -0.75, 0 }, "hair", nil, nil, "tras"),
			b("hair", { 0.5, 0.9, 0.45 }, { 0, -1.7, 0 }, "hair", -0.25, nil, "tras"),
		},
		pair("head", { 0.26, 1.15, 1 }, { 0.95, 1, 0.3 }, "hair"),
		pair("head", { 0.3, 1.25, 0.34 }, { 0.92, 0.75, -0.66 }, "hair", -0.2),
		pair("head", { 0.7, 0.5, 0.26 }, { 0.56, 1.36, -0.82 }, "hair", nil, { 0, 0, 18 })
	),
	-- curto e arrepiado
	curto = join(
		CROWN,
		{
			b("head", { 0.6, 0.9, 0.6 }, { 0.1, 2.05, -0.3 }, "hair", nil, { -30, 0, 10 }, "topo"),
			b("head", { 0.6, 0.9, 0.6 }, { -0.5, 2, 0.3 }, "hair", nil, { 20, 0, 30 }, "topo"),
			b("head", { 0.6, 0.9, 0.6 }, { 0.55, 1.95, 0.45 }, "hair", nil, { 35, 0, -30 }, "topo"),
			b("head", { 1.3, 0.5, 0.26 }, { 0.3, 1.38, -0.84 }, "hair", nil, { 0, 0, -16 }),
			b("head", { 0.7, 0.45, 0.26 }, { -0.65, 1.38, -0.82 }, "hair", -0.2, { 0, 0, 24 }),
		},
		pair("head", { 0.26, 0.75, 1 }, { 0.95, 1.2, 0.3 }, "hair"),
		pair("head", { 0.5, 0.6, 0.6 }, { 0.75, 0.55, 1.05 }, "hair", -0.2, { 40, 0, 0 })
	),
	-- maria-chiquinha comprida
	marias = join(
		CROWN,
		{ b("head", { 1.7, 0.4, 0.26 }, { 0, 1.4, -0.84 }, "hair") },
		pair("head", { 0.26, 0.9, 1 }, { 0.95, 1.1, 0.3 }, "hair"),
		pair("head", { 0.26, 0.8, 0.3 }, { 0.92, 1, -0.68 }, "hair", -0.2),
		pair("hair", { 0.7, 1.7, 0.7 }, { 1.3, -0.7, -0.75 }, "hair", nil, { 0, 0, 14 }, "tras"),
		pair("hair", { 0.5, 1.1, 0.5 }, { 1.55, -2, -0.75 }, "hair", -0.25, { 0, 0, 6 }, "tras")
	),
}

local CHARACTERS: { [string]: Character } = {
	lia = {
		name = "Lia",
		body = "feminino",
		hair = "rabo",
		hairColor = "22849A",
		eyes = "1C5A70",
		skin = "FFDAB6",
		details = pair("head", { 0.3, 0.12, 0.08 }, { 0.62, 0.42, -0.79 }, "skin", -0.18),
		palette = { primary = "FAF8F4", secondary = "FF8A28", accent = "2FB4C2", metal = "FFC846" },
		set = "aprendiz",
	},
}

-- ------------------------------------------------------------------- peças

local PIECES: { [string]: Piece } = {
	-- Aprendiz: leve, pano e couro
	aprendiz_elmo = {
		name = "Faixa de Aprendiz",
		slot = "elmo",
		blocks = {
			b("head", { 2.16, 0.24, 2.06 }, { 0, 1.42, 0.03 }, "secondary"),
			b("hair", { 1.1, 0.36, 0.5 }, { 0, 0, 0 }, "secondary"),
			b("head", { 0.16, 1, 0.36 }, { 1.1, 1.95, 0.2 }, "accent", nil, { 25, 0, -8 }),
		},
	},
	aprendiz_peito = {
		name = "Colete de Aprendiz",
		slot = "peito",
		blocks = join({
			b("torso", { 1.36, 1.3, 0.92 }, { 0, 0.98, 0 }, "primary"),
			b("torso", { 0.34, 1.1, 0.1 }, { 0, 1, -0.47 }, "secondary"),
			b("torso", { 1.42, 0.28, 0.98 }, { 0, 0.36, 0 }, "accent", -0.5),
			b("torso", { 0.36, 0.34, 0.1 }, { 0, 0.36, -0.5 }, "metal"),
		}, pair("arm", { 0.62, 0.7, 0.66 }, { 0, -0.22, 0 }, "primary")),
	},
	aprendiz_calca = {
		name = "Saia de Aprendiz",
		slot = "calca",
		blocks = {
			b("hips", { 1.6, 0.4, 1.12 }, { 0, 0.05, 0 }, "secondary"),
			b("hips", { 1.8, 0.24, 1.3 }, { 0, -0.24, 0 }, "primary"),
		},
	},
	aprendiz_luvas = {
		name = "Luvas de Aprendiz",
		slot = "luvas",
		blocks = pair("arm", { 0.62, 0.62, 0.66 }, { 0, -1.15, 0 }, "secondary"),
	},
	aprendiz_botas = {
		name = "Botas de Aprendiz",
		slot = "botas",
		blocks = join(
			pair("leg", { 0.7, 0.8, 0.74 }, { 0, -1.05, 0 }, "primary"),
			pair("leg", { 0.76, 0.3, 1.05 }, { 0, -1.55, -0.12 }, "secondary")
		),
	},
	aprendiz_capa = {
		name = "Cachecol de Aprendiz",
		slot = "capa",
		blocks = {
			b("torso", { 1.3, 0.36, 1.12 }, { 0, 1.66, 0 }, "accent"),
			b("cape", { 0.5, 1.2, 0.16 }, { -0.3, -0.5, 0.1 }, "accent", -0.15),
		},
	},
	aprendiz_arma = {
		name = "Arco de Aprendiz",
		slot = "arma",
		blocks = {
			-- a curva abre para longe da corda; -Z é a ponta de cima
			b("bow", { 0.34, 0.4, 1 }, { 0, 0, 0 }, "accent", -0.4),
			b("bow", { 0.3, 0.38, 1.15 }, { 0, 0.14, -0.95 }, "secondary", nil, { 18, 0, 0 }),
			b("bow", { 0.3, 0.38, 1.15 }, { 0, 0.14, 0.95 }, "secondary", nil, { -18, 0, 0 }),
			b("bow", { 0.28, 0.34, 1.2 }, { 0, 0.68, -1.88 }, "secondary", nil, { 42, 0, 0 }),
			b("bow", { 0.28, 0.34, 1.2 }, { 0, 0.68, 1.88 }, "secondary", nil, { -42, 0, 0 }),
			b("bow", { 0.36, 0.42, 0.42 }, { 0, 1.06, -2.3 }, "metal", nil, { 42, 0, 0 }),
			b("bow", { 0.36, 0.42, 0.42 }, { 0, 1.06, 2.3 }, "metal", nil, { -42, 0, 0 }),
			-- aljava
			b("torso", { 0.62, 1.8, 0.62 }, { 0.4, 0.95, 0.95 }, "secondary", -0.35, { 28, 0, 0 }),
			b("torso", { 0.7, 0.26, 0.7 }, { 0.4, 1.68, 1.34 }, "metal", nil, { 28, 0, 0 }),
			b("torso", { 0.24, 0.8, 0.24 }, { 0.28, 2.12, 1.45 }, "accent", nil, { 28, 0, 0 }),
			b("torso", { 0.24, 0.8, 0.24 }, { 0.52, 2.02, 1.68 }, "primary", nil, { 28, 0, 0 }),
		},
		string = { top = { 0, 1.15, -2.4 }, bottom = { 0, 1.15, 2.4 } },
	},

	-- Guardiã: placas largas, elmo com abas, capa comprida e arco de lâminas
	guardia_elmo = {
		name = "Elmo da Guardiã",
		slot = "elmo",
		hides = { topo = true },
		blocks = join(
			{
				b("head", { 2.2, 0.95, 2.1 }, { 0, 1.62, 0.06 }, "metal"),
				b("head", { 2.3, 0.26, 2.2 }, { 0, 1.2, 0.06 }, "secondary"),
				b("head", { 0.34, 0.7, 2.3 }, { 0, 2.2, 0.15 }, "secondary"),
				b("head", { 0.5, 0.6, 0.16 }, { 0, 1.5, -1.05 }, "accent", nil, { 0, 0, 45 }),
			},
			pair("head", { 0.26, 1.5, 0.75 }, { 1.36, 1.95, 0.3 }, "primary", nil, { 30, 0, -28 }),
			pair("head", { 0.26, 0.9, 0.55 }, { 1.24, 1.1, 0.35 }, "metal", -0.15, { 0, 0, -8 })
		),
	},
	guardia_peito = {
		name = "Couraça da Guardiã",
		slot = "peito",
		blocks = join(
			{
				b("torso", { 1.6, 1.05, 1.15 }, { 0, 1.2, 0 }, "primary"),
				b("torso", { 1.4, 0.6, 1 }, { 0, 0.5, 0 }, "secondary"),
				b("torso", { 0.56, 0.56, 0.16 }, { 0, 1.22, -0.6 }, "accent", nil, { 0, 0, 45 }),
				b("torso", { 1.7, 0.24, 1.25 }, { 0, 0.72, 0 }, "metal"),
			},
			-- ombreiras enormes: é o que muda a silhueta
			pair("arm", { 1.25, 0.7, 1.35 }, { 0.28, 0.12, 0 }, "metal", nil, { 0, 0, -14 }),
			pair("arm", { 1.35, 0.26, 1.45 }, { 0.3, -0.26, 0 }, "secondary", nil, { 0, 0, -14 }),
			pair("arm", { 0.3, 0.8, 0.5 }, { 0.75, 0.55, 0 }, "primary", nil, { 0, 0, -24 })
		),
	},
	guardia_calca = {
		name = "Saiote da Guardiã",
		slot = "calca",
		blocks = join(
			{
				b("hips", { 1.55, 0.36, 1.15 }, { 0, 0.12, 0 }, "metal"),
				b("hips", { 0.7, 1.15, 0.14 }, { 0, -0.4, -0.66 }, "secondary", nil, { 10, 0, 0 }),
			},
			pair("hips", { 0.24, 1, 1.15 }, { 0.92, -0.32, 0 }, "primary", nil, { 0, 0, 20 }),
			pair("leg", { 0.64, 0.7, 0.68 }, { 0, -0.4, 0 }, "secondary", -0.4)
		),
	},
	guardia_luvas = {
		name = "Manoplas da Guardiã",
		slot = "luvas",
		blocks = join(
			pair("arm", { 0.86, 0.75, 0.9 }, { 0, -0.95, 0 }, "metal"),
			pair("arm", { 0.66, 0.4, 0.7 }, { 0, -1.4, 0 }, "secondary", -0.4)
		),
	},
	guardia_botas = {
		name = "Grevas da Guardiã",
		slot = "botas",
		blocks = join(
			pair("leg", { 0.86, 0.85, 0.92 }, { 0, -1.05, 0 }, "metal"),
			pair("leg", { 0.5, 0.5, 0.2 }, { 0, -0.66, -0.5 }, "accent", nil, { 0, 0, 45 }),
			pair("leg", { 0.92, 0.34, 1.3 }, { 0, -1.53, -0.16 }, "primary")
		),
	},
	guardia_capa = {
		name = "Manto da Guardiã",
		slot = "capa",
		blocks = {
			b("torso", { 1.5, 0.34, 1.2 }, { 0, 1.72, 0 }, "metal"),
			b("cape", { 1.9, 1.5, 0.18 }, { 0, -0.7, 0.12 }, "secondary"),
			b("cape", { 2.3, 1.2, 0.18 }, { 0, -1.95, 0.16 }, "secondary", -0.15),
			b("cape", { 2.36, 0.24, 0.24 }, { 0, -2.6, 0.16 }, "metal"),
		},
	},
	guardia_arma = {
		name = "Arco da Guardiã",
		slot = "arma",
		blocks = {
			b("bow", { 0.4, 0.5, 1.1 }, { 0, 0, 0 }, "secondary", -0.4),
			b("bow", { 0.5, 0.6, 0.6 }, { 0, -0.3, 0 }, "accent", nil, { 45, 0, 0 }),
			b("bow", { 0.32, 0.6, 1.4 }, { 0, 0.05, -1.1 }, "metal", nil, { 12, 0, 0 }),
			b("bow", { 0.32, 0.6, 1.4 }, { 0, 0.05, 1.1 }, "metal", nil, { -12, 0, 0 }),
			b("bow", { 0.28, 0.5, 1.3 }, { 0, 0.55, -2.05 }, "primary", nil, { 38, 0, 0 }),
			b("bow", { 0.28, 0.5, 1.3 }, { 0, 0.55, 2.05 }, "primary", nil, { -38, 0, 0 }),
			b("bow", { 0.24, 0.3, 1 }, { 0, -0.3, -1.9 }, "metal", nil, { -30, 0, 0 }),
			b("bow", { 0.24, 0.3, 1 }, { 0, -0.3, 1.9 }, "metal", nil, { 30, 0, 0 }),
			b("torso", { 0.76, 1.9, 0.72 }, { 0.5, 1, 1.15 }, "primary", -0.12, { 28, 0, 0 }),
			b("torso", { 0.86, 0.3, 0.82 }, { 0.5, 1.8, 1.58 }, "metal", nil, { 28, 0, 0 }),
			b("torso", { 0.28, 0.9, 0.28 }, { 0.34, 2.3, 1.7 }, "accent", nil, { 28, 0, 0 }),
			b("torso", { 0.28, 0.9, 0.28 }, { 0.66, 2.18, 1.96 }, "secondary", nil, { 28, 0, 0 }),
		},
		string = { top = { 0, 1, -2.5 }, bottom = { 0, 1, 2.5 } },
	},

	-- Acessórios
	asas_folha = {
		name = "Asas de Folha",
		slot = "costas",
		blocks = join(
			pair("torso", { 2.2, 0.8, 0.16 }, { 0.95, 1.95, 1.45 }, "accent", nil, { 0, -62, 32 }),
			pair("torso", { 1.7, 0.65, 0.16 }, { 0.9, 1.05, 1.3 }, "accent", 0.35, { 0, -62, -8 })
		),
	},
}

-- Conjuntos completos: um atalho para vestir tudo de uma vez.
local SETS: { [string]: { [string]: string } } = {
	aprendiz = {
		elmo = "aprendiz_elmo",
		peito = "aprendiz_peito",
		calca = "aprendiz_calca",
		luvas = "aprendiz_luvas",
		botas = "aprendiz_botas",
		capa = "aprendiz_capa",
		arma = "aprendiz_arma",
	},
	guardia = {
		elmo = "guardia_elmo",
		peito = "guardia_peito",
		calca = "guardia_calca",
		luvas = "guardia_luvas",
		botas = "guardia_botas",
		capa = "guardia_capa",
		arma = "guardia_arma",
	},
}

local Outfits = {
	SLOTS = SLOTS,
	ACCESSORIES = ACCESSORIES,
	ROLES = ROLES,
	HAIR_SLOT = "cabelo",
	SKELETON = SKELETON,
	JOINTS = skeleton(FITTED), -- juntas do corpo em que as peças foram desenhadas
	BODIES = BODIES,
	FACE = FACE,
	HAIRS = HAIRS,
	CHARACTERS = CHARACTERS,
	PIECES = PIECES,
	SETS = SETS,
}

-- Roupa nova com um conjunto inteiro; sem `set`, usa o inicial do personagem.
function Outfits.new(character: string, set: string?): Outfit
	local sheet = CHARACTERS[character]
	assert(sheet, `personagem desconhecido: {character}`)
	local pieces = SETS[set or sheet.set]
	assert(pieces, `conjunto desconhecido: {set}`)
	return { character = character, gear = table.clone(pieces), look = {} }
end

local function valid(slot: string, id: string?): string?
	local piece = if id then PIECES[id] else nil
	return if piece and piece.slot == slot then id else nil
end

-- A peça que aparece num espaço: o visual cobre o equipamento. Visual que não
-- existe (ou é de outro espaço) é ignorado, para um save velho não quebrar nada.
function Outfits.piece(outfit: Outfit, slot: string): string?
	local look = outfit.look[slot]
	if look == "" then
		return nil
	end
	return valid(slot, look) or valid(slot, outfit.gear[slot])
end

-- espaço -> peça visível, só com os espaços ocupados
function Outfits.resolve(outfit: Outfit): { [string]: string }
	local out: { [string]: string } = {}
	for _, list in { SLOTS, ACCESSORIES } do
		for _, slot in list do
			local id = Outfits.piece(outfit, slot)
			if id then
				out[slot] = id
			end
		end
	end
	return out
end

-- Penteado que aparece: o escolhido em look.cabelo ou o de sempre da ficha.
function Outfits.hair(outfit: Outfit): string
	local id = outfit.look.cabelo
	return if id and HAIRS[id] then id else CHARACTERS[outfit.character].hair
end

-- Juntas do corpo de quem veste, na ordem de montar.
function Outfits.joints(outfit: Outfit): { Joint }
	return skeleton(BODIES[CHARACTERS[outfit.character].body])
end

local function hex(text: string): Vec
	local n = tonumber(text, 16)
	assert(n and #text == 6, `cor inválida: {text}`)
	return { n // 65536, n // 256 % 256, n % 256 }
end

-- Papel -> cor de quem veste, em { r, g, b } de 0 a 255.
function Outfits.color(sheet: Character, paint: string, shade: number?): Vec
	local fixed: { [string]: string } = {
		skin = sheet.skin,
		hair = sheet.hairColor,
		eyes = sheet.eyes,
		ink = "2C283E",
		white = "FFFFFF",
	}
	local text = fixed[paint] or (sheet.palette :: any)[paint]
	assert(text, `papel de cor desconhecido: {paint}`)
	local color = hex(text)
	local k = shade or 0
	local goal = if k > 0 then 255 else 0
	for i, c in color do
		color[i] = math.floor(c + (goal - c) * math.abs(k) + 0.5)
	end
	return color
end

-- Quanto uma roupa estica, em cada eixo, para cobrir esta parte do corpo.
function Outfits.fit(body: string, joint: string): Vec
	local from, to = FITTED.parts[joint], BODIES[body].parts[joint]
	if joint == "cape" then
		from, to = FITTED.parts.torso, BODIES[body].parts.torso
	end
	if not from or not to then
		return { 1, 1, 1 } -- arco e cabelo têm tamanho próprio
	end
	return {
		to.size[1] / from.size[1],
		to.size[2] / from.size[2],
		to.size[3] / from.size[3],
	}
end

-- Tudo que o boneco precisa desenhar: corpo, rosto, cabelo, detalhes e peças.
function Outfits.blocks(outfit: Outfit): { Painted }
	local sheet = CHARACTERS[outfit.character]
	assert(sheet, `personagem desconhecido: {outfit.character}`)
	local out: { Painted } = {}
	local skin = Outfits.color(sheet, "skin")
	for _, j in SKELETON do
		local part = BODIES[sheet.body].parts[j.name]
		if part then
			table.insert(out, {
				joint = j.name,
				size = part.size,
				at = part.at,
				turn = { 0, 0, 0 },
				color = skin,
			})
		end
	end

	local lists = { FACE, sheet.details }
	local hidden: { [string]: boolean } = {}
	for _, id in Outfits.resolve(outfit) do
		local piece = PIECES[id]
		table.insert(lists, piece.blocks)
		if piece.hides then
			for tag in piece.hides do
				hidden[tag] = true
			end
		end
	end
	if not hidden.cabelo then
		table.insert(lists, HAIRS[Outfits.hair(outfit)])
	end

	for _, list in lists do
		for _, block in list do
			if not (block.tag and hidden[block.tag]) then
				local k = Outfits.fit(sheet.body, block.joint)
				local size, at = block.size, block.at
				table.insert(out, {
					joint = block.joint,
					size = { size[1] * k[1], size[2] * k[2], size[3] * k[3] },
					at = { at[1] * k[1], at[2] * k[2], at[3] * k[3] },
					turn = block.turn or { 0, 0, 0 },
					color = Outfits.color(sheet, block.paint, block.shade),
				})
			end
		end
	end
	return out
end

return Outfits
