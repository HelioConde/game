--!strict
-- Corpos, cabelos, fichas de personagem e guarda-roupa. Só dados e contas: não
-- usa nada do Roblox, então dá para testar fora do Studio.
--
-- * O corpo é escolhido em UMA linha: `body` na ficha do personagem.
--   "feminino" e "masculino" são o corpo compacto que o dono aprovou primeiro;
--   "medio" e "alto" são a Lia nova, com joelhos e cotovelos.
-- * Existem dois cortes de roupa: `blocks` veste o corpo compacto e `slim`, o
--   novo. Dentro de um corte a peça é desenhada uma vez e estica junto com a
--   parte do corpo que cobre. Escolhido o corpo, o outro corte pode ser apagado.
-- * O cabelo é separado do corpo e troca sozinho (espaço "cabelo"). Peça de
--   cabeça é acessório de cabelo: nunca cobre o cabelo nem o rosto.
-- * A peça nunca diz uma cor, diz um PAPEL. Tecido ("primary", "secondary",
--   "accent") pega a cor-assinatura de quem veste; metal, couro e sola são
--   sempre iguais. É assim que um conjunto serve em todos.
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
}

export type Joint = { name: string, parent: string?, at: Vec }
export type Part = { size: Vec, at: Vec }
-- `joints`: onde fica cada junta. `parts`: o bloco do corpo em cada junta, que
-- também é a medida usada para ajustar as roupas. `waist` afina o tronco.
export type Body = {
	slim: boolean, -- qual corte de roupa veste
	tall: number, -- altura total, em studs
	muzzle: number, -- altura da mão do arco no tiro reto: de onde a flecha deve sair
	joints: { [string]: Vec },
	parts: { [string]: Part },
	waist: Part?,
}
export type Palette = { primary: string, secondary: string, accent: string }

export type Character = {
	name: string,
	body: string, -- chave de BODIES
	hair: string, -- penteado de sempre
	hairColor: string,
	eyes: string,
	eyesLight: string, -- parte de baixo da íris, no corpo novo
	skin: string,
	details: { Block },
	palette: Palette,
	set: string, -- conjunto inicial
}

-- Arco: onde a corda prende, na junta "bow".
export type Cord = { top: Vec, bottom: Vec }

export type Piece = {
	name: string,
	slot: string,
	blocks: { Block },
	slim: { Block },
	string: Cord?,
	slimString: Cord?,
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
local CLOTH = { "primary", "secondary", "accent" } -- cor de quem veste
local MATERIALS: { [string]: string } = { -- iguais em todo mundo
	metal = "FFC846",
	blush = "F2A38E",
	leather = "A65A1A",
	sole = "4A3440",
}
local ROLES = { "primary", "secondary", "accent", "metal", "leather", "sole" }

-- Ordem das juntas: pai sempre antes do filho; "bow" antes de "armR", porque a
-- mão direita procura a corda.
type Bone = { name: string, parent: string? }
local SKELETON: { Bone } = {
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

-- O corpo novo tem as mesmas juntas e mais joelhos ("shin") e cotovelos ("fore").
local SLIM_SKELETON: { Bone } = {
	{ name = "hips" },
	{ name = "legR", parent = "hips" },
	{ name = "shinR", parent = "legR" },
	{ name = "legL", parent = "hips" },
	{ name = "shinL", parent = "legL" },
	{ name = "torso", parent = "hips" },
	{ name = "head", parent = "torso" },
	{ name = "hair", parent = "head" },
	{ name = "cape", parent = "torso" },
	{ name = "armL", parent = "torso" },
	{ name = "foreL", parent = "armL" },
	{ name = "bow", parent = "foreL" },
	{ name = "armR", parent = "torso" },
	{ name = "foreR", parent = "armR" },
}

-- Corpo novo. `long` estica pernas, tronco e braços; `head` é a escala da cabeça.
-- O masculino tem a mesma altura e as mesmas juntas, com ombros mais largos.
local function slimBody(
	long: number,
	head: number,
	tall: number,
	muzzle: number,
	male: boolean?
): Body
	local wide = if male then 1.36 else 1 -- ombros e peito
	local thick = if male then 1.18 else 1 -- braços e pernas
	local shoulder = if male then 0.9 else 0.67
	local function y(n: number): Vec
		return { 0, n * long, 0 }
	end
	local function part(w: number, h: number, z: number, at: number): Part
		return { size = { w, h * long, z }, at = y(at) }
	end
	local thigh = part(0.44 * thick, 1.65, 0.48 * thick, -0.8)
	local shin = part(0.36 * thick, 1.7, 0.4 * thick, -0.85)
	local arm = part(0.32 * thick, 0.95, 0.34 * thick, -0.42)
	local fore = part(0.28 * thick, 0.95, 0.3 * thick, -0.45)
	return {
		slim = true,
		tall = tall,
		muzzle = muzzle,
		joints = {
			hips = y(3.35),
			legR = { 0.29, 0, 0 },
			shinR = y(-1.6),
			legL = { -0.29, 0, 0 },
			shinL = y(-1.6),
			torso = { 0, 0, 0 },
			head = y(2.05),
			hair = { 0, 1.2 * head, 0.82 * head },
			cape = { 0, 1.72 * long, 0.36 },
			armL = { -shoulder, 1.62 * long, 0 },
			foreL = y(-0.85),
			bow = y(-0.9),
			armR = { shoulder, 1.62 * long, 0 },
			foreR = y(-0.85),
		},
		parts = {
			hips = part(1, 0.5, 0.58, 0.05),
			torso = part(1.02 * wide, 0.86, 0.58 * thick, 1.32),
			head = {
				size = { 1.4 * head, 1.1 * head, 1.35 * head },
				at = { 0, 0.95 * head, 0 },
			},
			legR = thigh,
			legL = thigh,
			shinR = shin,
			shinL = shin,
			armR = arm,
			armL = arm,
			foreR = fore,
			foreL = fore,
		},
		waist = part(0.68 * wide, 0.7, 0.44 * thick, 0.62),
	}
end

-- Os corpos olham para -Z, com os pés em y = 0. A cabeça é igual nos dois: todo
-- penteado e todo elmo servem sem ajuste.
local BODIES: { [string]: Body } = {
	feminino = {
		slim = false,
		tall = 5.6,
		muzzle = 2.9,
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
	-- mesma altura e mesmas juntas; ombros largos, quadril estreito
	masculino = {
		slim = false,
		tall = 5.6,
		muzzle = 2.9,
		joints = {
			hips = { 0, 1.7, 0 },
			legR = { 0.42, 0, 0 },
			legL = { -0.42, 0, 0 },
			torso = { 0, 0, 0 },
			head = { 0, 1.75, 0 },
			hair = { 0, 1.55, 1.05 },
			cape = { 0, 1.55, 0.58 },
			armL = { -1.16, 1.4, 0 },
			bow = { 0, -1.4, 0 },
			armR = { 1.16, 1.4, 0 },
		},
		parts = {
			hips = { size = { 1.2, 0.5, 0.88 }, at = { 0, 0.05, 0 } },
			torso = { size = { 1.65, 1.45, 0.94 }, at = { 0, 0.95, 0 } },
			head = { size = { 1.8, 1.55, 1.6 }, at = { 0, 0.82, 0 } },
			armR = { size = { 0.64, 1.5, 0.68 }, at = { 0, -0.65, 0 } },
			armL = { size = { 0.64, 1.5, 0.68 }, at = { 0, -0.65, 0 } },
			legR = { size = { 0.62, 1.6, 0.67 }, at = { 0, -0.85, 0 } },
			legL = { size = { 0.62, 1.6, 0.67 }, at = { 0, -0.85, 0 } },
		},
	},
	-- candidatas a novo corpo da Lia: cerca de 3,5 e 4,5 cabeças
	medio = slimBody(0.84, 1.18, 6.6, 4.1),
	alto = slimBody(1, 1, 7.1, 4.8),
	masculino_medio = slimBody(0.84, 1.18, 6.6, 4.1, true),
	masculino_alto = slimBody(1, 1, 7.1, 4.8, true),
}
-- os corpos em que cada corte foi desenhado
local FITTED, SLIM_FITTED = BODIES.feminino, BODIES.alto

local function skeleton(body: Body): { Joint }
	local out: { Joint } = {}
	local bones: { Bone } = if body.slim then SLIM_SKELETON else SKELETON
	for _, j in bones do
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
	turn: Vec?
): Block
	return {
		joint = joint,
		size = size,
		at = at,
		paint = paint,
		shade = shade,
		turn = turn,
	}
end

-- `pair` espelha um bloco para os dois lados: "leg" vira legR e legL (idem arm,
-- shin e fore); qualquer outra junta recebe os dois blocos.
local LIMBS: { [string]: boolean } = { leg = true, shin = true, arm = true, fore = true }
local function pair(
	joint: string,
	size: Vec,
	at: Vec,
	paint: string,
	shade: number?,
	turn: Vec?
): { Block }
	local limb = LIMBS[joint]
	local t = turn or { 0, 0, 0 }
	return {
		b(if limb then joint .. "R" else joint, size, at, paint, shade, t),
		b(
			if limb then joint .. "L" else joint,
			size,
			{ -at[1], at[2], at[3] },
			paint,
			shade,
			{ t[1], -t[2], -t[3] }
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

local CROWN = {
	b("head", { 2.06, 0.7, 1.96 }, { 0, 1.62, 0.06 }, "hair"),
	b("head", { 2.06, 1.5, 0.6 }, { 0, 0.95, 0.78 }, "hair"),
}
local HAIRS: { [string]: { Block } } = {
	-- rabo de cavalo
	rabo = join(
		CROWN,
		{
			b("hair", { 0.8, 1.3, 0.65 }, { 0, -0.75, 0 }, "hair"),
			b("hair", { 0.5, 0.9, 0.45 }, { 0, -1.7, 0 }, "hair", -0.25, nil),
		},
		pair("head", { 0.26, 1.15, 1 }, { 0.95, 1, 0.3 }, "hair"),
		pair("head", { 0.3, 1.25, 0.34 }, { 0.92, 0.75, -0.66 }, "hair", -0.2),
		pair("head", { 0.7, 0.5, 0.26 }, { 0.56, 1.36, -0.82 }, "hair", nil, { 0, 0, 18 })
	),
	-- curto e arrepiado
	curto = join(
		CROWN,
		{
			b("head", { 0.6, 0.9, 0.6 }, { 0.1, 2.05, -0.3 }, "hair", nil, { -30, 0, 10 }),
			b("head", { 0.6, 0.9, 0.6 }, { -0.5, 2, 0.3 }, "hair", nil, { 20, 0, 30 }),
			b("head", { 0.6, 0.9, 0.6 }, { 0.55, 1.95, 0.45 }, "hair", nil, { 35, 0, -30 }),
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
		pair("hair", { 0.7, 1.7, 0.7 }, { 1.3, -0.7, -0.75 }, "hair", nil, { 0, 0, 14 }),
		pair("hair", { 0.5, 1.1, 0.5 }, { 1.55, -2, -0.75 }, "hair", -0.25, { 0, 0, 6 })
	),
}

-- Corpo novo: olhos maiores, com brilho, e rosto afinando no queixo.
local SLIM_FACE = join(
	{
		b("head", { 1.12, 0.5, 1.2 }, { 0, 0.27, -0.05 }, "skin"),
		b("head", { 0.2, 0.07, 0.06 }, { 0, 0.16, -0.65 }, "ink"),
		b("torso", { 0.36, 0.4, 0.36 }, { 0, 1.92, 0 }, "skin"),
	},
	pair("head", { 0.48, 0.58, 0.06 }, { 0.36, 0.64, -0.67 }, "white"),
	pair("head", { 0.33, 0.56, 0.06 }, { 0.32, 0.63, -0.7 }, "eyes"),
	pair("head", { 0.33, 0.2, 0.06 }, { 0.32, 0.46, -0.72 }, "eyesLight"),
	pair("head", { 0.17, 0.26, 0.06 }, { 0.32, 0.62, -0.74 }, "ink"),
	pair("head", { 0.54, 0.13, 0.08 }, { 0.37, 0.96, -0.71 }, "ink", nil, { 0, 0, -6 }),
	pair("head", { 0.24, 0.08, 0.05 }, { 0.44, 0.27, -0.64 }, "skin", -0.14),
	{
		b("head", { 0.15, 0.19, 0.06 }, { 0.39, 0.79, -0.76 }, "white"),
		b("head", { 0.15, 0.19, 0.06 }, { -0.25, 0.79, -0.76 }, "white"),
	}
)

-- Volume em camadas: base escura atrás, massa principal e uma faixa de brilho.
local SLIM_CROWN = join({
	b("head", { 1.7, 0.62, 1.64 }, { 0, 1.46, 0.08 }, "hair"),
	b("head", { 1.3, 0.3, 1.2 }, { 0, 1.84, 0.1 }, "hair"),
	b("head", { 1.72, 1.35, 0.56 }, { 0, 0.88, 0.66 }, "hair", -0.12),
	b("head", { 1.5, 0.12, 0.06 }, { 0.05, 1.62, -0.76 }, "hair", 0.25),
}, pair("head", { 0.5, 0.6, 0.4 }, { 0.6, 0.3, 0.85 }, "hair", -0.28, { 22, 0, 14 }))
local SLIM_HAIRS: { [string]: { Block } } = {
	rabo = join(
		SLIM_CROWN,
		{
			-- franja em mechas de tamanhos diferentes
			b("head", { 0.5, 0.52, 0.2 }, { 0.08, 1.24, -0.77 }, "hair", nil, { 0, 0, -8 }),
			b("head", { 0.44, 0.44, 0.2 }, { -0.36, 1.27, -0.76 }, "hair", nil, { 0, 0, -26 }),
			b("head", { 0.44, 0.5, 0.2 }, { 0.54, 1.24, -0.75 }, "hair", nil, { 0, 0, 22 }),
			-- rabo em três partes, afinando
			b("hair", { 0.74, 1.05, 0.64 }, { 0, -0.5, 0.06 }, "hair"),
			b("hair", { 0.62, 1.05, 0.54 }, { 0, -1.4, 0.02 }, "hair", -0.12, { 6, 0, 0 }),
			b("hair", { 0.4, 0.9, 0.34 }, { 0, -2.2, 0.08 }, "hair", -0.28, { -10, 0, 0 }),
			b("hair", { 0.26, 1.5, 0.1 }, { 0.1, -0.95, 0.36 }, "hair", 0.3, { 3, 0, 0 }),
		},
		pair("head", { 0.22, 1, 0.8 }, { 0.8, 0.95, 0.26 }, "hair"),
		pair("head", { 0.22, 1.05, 0.28 }, { 0.8, 0.72, -0.5 }, "hair", nil, { 0, 0, -5 }),
		pair("head", { 0.16, 0.7, 0.2 }, { 0.8, 0.1, -0.5 }, "hair", -0.28, { 0, 0, 8 })
	),
	curto = join(
		SLIM_CROWN,
		{
			b("head", { 0.5, 0.75, 0.5 }, { 0.1, 1.95, -0.3 }, "hair", nil, { -30, 0, 10 }),
			b("head", { 0.5, 0.75, 0.5 }, { -0.45, 1.85, 0.2 }, "hair", nil, { 20, 0, 30 }),
			b("head", { 0.5, 0.75, 0.5 }, { 0.48, 1.8, 0.35 }, "hair", nil, { 35, 0, -30 }),
			b("head", { 0.9, 0.44, 0.2 }, { 0.3, 1.27, -0.76 }, "hair", nil, { 0, 0, -16 }),
			b("head", { 0.5, 0.4, 0.2 }, { -0.5, 1.28, -0.75 }, "hair", -0.12, { 0, 0, 24 }),
		},
		pair("head", { 0.22, 0.7, 0.8 }, { 0.8, 1.1, 0.26 }, "hair"),
		pair("head", { 0.2, 0.5, 0.26 }, { 0.78, 0.95, -0.52 }, "hair", -0.12)
	),
	marias = join(
		SLIM_CROWN,
		{
			b("head", { 0.62, 0.42, 0.2 }, { -0.34, 1.27, -0.76 }, "hair", nil, { 0, 0, -10 }),
			b("head", { 0.62, 0.42, 0.2 }, { 0.34, 1.27, -0.76 }, "hair", nil, { 0, 0, 10 }),
		},
		pair("head", { 0.22, 0.85, 0.8 }, { 0.8, 1.02, 0.26 }, "hair"),
		pair("head", { 0.2, 0.8, 0.26 }, { 0.8, 0.8, -0.52 }, "hair", -0.12),
		pair("hair", { 0.62, 1.1, 0.62 }, { 1.06, -0.45, -0.6 }, "hair", nil, { 0, 0, 16 }),
		pair("hair", { 0.54, 1.1, 0.54 }, { 1.26, -1.35, -0.6 }, "hair", -0.12, { 0, 0, 8 }),
		pair("hair", { 0.34, 0.9, 0.34 }, { 1.34, -2.2, -0.6 }, "hair", -0.28)
	),
}

-- Arco: uma linha de pontos { y, z } da mão até a ponta, igual em cima e embaixo.
local function limbs(points: { Vec }, thick: Vec, paint: string, shade: number?): { Block }
	local out: { Block } = {}
	for i = 1, #points - 1 do
		local from, to = points[i], points[i + 1]
		local dy, dz = to[1] - from[1], to[2] - from[2]
		local long = math.sqrt(dy * dy + dz * dz) + 0.08
		local deep = thick[2] * (1 - 0.12 * (i - 1)) -- afina até a ponta
		for _, s in { 1, -1 } do
			table.insert(
				out,
				b(
					"bow",
					{ thick[1], deep, long },
					{ 0, (from[1] + to[1]) / 2, (from[2] + to[2]) / 2 * s },
					paint,
					shade,
					{ -math.deg(math.atan2(dy, dz)) * s, 0, 0 }
				)
			)
		end
	end
	return out
end


-- mecha que afina: vários blocos em sequência, da raiz até a ponta
local function lock(joint: string, x: number, y: number, z: number, w: number, d: number, long: number, tilt: number, bend: number, shade: number, n: number?): { Block }
	local out, steps = {}, n or 3
	local px, py = x, y
	for i = 1, steps do
		local a = tilt + bend * (i - 1)
		local h = long / steps
		local r = math.rad(a)
		local k = 1 - (i - 1) / steps * 0.62
		table.insert(out, b(joint, { w * k, h * 1.18, d * (1 - (i - 1) * 0.1) }, { px + math.sin(r) * h / 2, py - math.cos(r) * h / 2, z }, "hair", shade - (i - 1) * 0.07, { 0, 0, a }))
		px += math.sin(r) * h
		py -= math.cos(r) * h
	end
	return out
end
local FINE_FACE = join(
	{
		b("head", { 1.2, 0.34, 1.22 }, { 0, 0.36, -0.04 }, "skin"),
		b("head", { 0.94, 0.24, 1.06 }, { 0, 0.13, -0.08 }, "skin"),
		b("head", { 0.5, 0.12, 0.7 }, { 0, 0, -0.22 }, "skin", -0.05),
		b("head", { 0.07, 0.07, 0.07 }, { 0, 0.37, -0.68 }, "skin", -0.16), -- nariz
		b("head", { 0.17, 0.045, 0.05 }, { 0, 0.17, -0.63 }, "ink"),
		b("head", { 0.08, 0.045, 0.05 }, { 0.115, 0.19, -0.63 }, "ink", nil, { 0, 0, 32 }),
		b("head", { 0.08, 0.045, 0.05 }, { -0.115, 0.19, -0.63 }, "ink", nil, { 0, 0, -32 }),
		b("torso", { 0.34, 0.4, 0.34 }, { 0, 1.92, 0 }, "skin", -0.08),
	},
	pair("head", { 0.46, 0.54, 0.05 }, { 0.35, 0.68, -0.665 }, "white"),
	pair("head", { 0.35, 0.54, 0.05 }, { 0.325, 0.68, -0.69 }, "eyes", -0.25),
	pair("head", { 0.29, 0.46, 0.05 }, { 0.325, 0.67, -0.705 }, "eyes"),
	pair("head", { 0.29, 0.17, 0.05 }, { 0.325, 0.52, -0.72 }, "eyesLight"),
	pair("head", { 0.17, 0.07, 0.05 }, { 0.325, 0.44, -0.73 }, "eyesLight", 0.45),
	pair("head", { 0.14, 0.24, 0.05 }, { 0.325, 0.68, -0.735 }, "ink"),
	pair("head", { 0.5, 0.085, 0.08 }, { 0.36, 0.965, -0.7 }, "ink", nil, { 0, 0, -5 }),
	pair("head", { 0.16, 0.07, 0.07 }, { 0.63, 0.99, -0.69 }, "ink", nil, { 0, 0, 34 }),
	pair("head", { 0.09, 0.16, 0.05 }, { 0.585, 0.88, -0.69 }, "ink"),
	pair("head", { 0.26, 0.04, 0.05 }, { 0.37, 0.4, -0.69 }, "ink", 0.25),
	pair("head", { 0.36, 0.055, 0.05 }, { 0.36, 1.13, -0.69 }, "hair", -0.45, { 0, 0, 7 }),
	pair("head", { 0.2, 0.06, 0.03 }, { 0.47, 0.31, -0.64 }, "blush", 0),
	{
		b("head", { 0.14, 0.16, 0.05 }, { 0.41, 0.81, -0.76 }, "white"),
		b("head", { 0.14, 0.16, 0.05 }, { -0.24, 0.81, -0.76 }, "white"),
		b("head", { 0.07, 0.08, 0.05 }, { 0.25, 0.56, -0.76 }, "white"),
		b("head", { 0.07, 0.08, 0.05 }, { -0.4, 0.56, -0.76 }, "white"),
	}
)
local FINE_HAIR = join(
	{
		b("head", { 1.62, 0.5, 1.56 }, { 0, 1.34, 0.08 }, "hair", -0.06),
		b("head", { 1.48, 0.26, 1.42 }, { 0, 1.66, 0.08 }, "hair"),
		b("head", { 1.2, 0.2, 1.14 }, { 0, 1.84, 0.1 }, "hair", 0.05),
		b("head", { 0.78, 0.14, 0.74 }, { 0, 1.97, 0.12 }, "hair", 0.1),
		b("head", { 1.5, 1.2, 0.4 }, { 0, 0.86, 0.68 }, "hair", -0.3),
		-- brilho quebrado em pedaços
		b("head", { 0.42, 0.09, 0.05 }, { -0.42, 1.6, -0.655 }, "hair", 0.42, { 0, 0, 4 }),
		b("head", { 0.34, 0.09, 0.05 }, { 0.08, 1.64, -0.655 }, "hair", 0.5),
		b("head", { 0.2, 0.09, 0.05 }, { 0.46, 1.61, -0.655 }, "hair", 0.42, { 0, 0, -5 }),
	},
	-- fios soltos no topo
	lock("head", 0.02, 1.95, 0.05, 0.16, 0.16, -0.36, 24, 18, 0.12, 3),
	lock("head", -0.12, 1.94, 0.15, 0.13, 0.14, -0.26, -26, -16, 0, 2),
	-- franja: sete mechas de comprimentos diferentes
	lock("head", -0.62, 1.5, -0.72, 0.34, 0.16, 0.66, -10, -5, -0.04),
	lock("head", -0.38, 1.54, -0.77, 0.36, 0.16, 0.6, -10, -4, 0.05),
	lock("head", -0.13, 1.55, -0.8, 0.34, 0.16, 0.72, -4, 5, 0.0),
	lock("head", 0.12, 1.55, -0.78, 0.34, 0.16, 0.58, 8, 6, 0.07),
	lock("head", 0.36, 1.54, -0.77, 0.36, 0.16, 0.62, 12, 4, -0.02),
	lock("head", 0.6, 1.5, -0.72, 0.34, 0.16, 0.7, 10, 6, 0.04),
	-- mechas dos lados do rosto
	lock("head", 0.8, 1.42, -0.52, 0.24, 0.32, 1.5, 3, -5, 0.02, 4),
	lock("head", -0.8, 1.42, -0.52, 0.24, 0.32, 1.5, -3, 5, 0.02, 4),
	lock("head", 0.84, 1.4, -0.16, 0.2, 0.4, 1.1, 4, -3, -0.12, 3),
	lock("head", -0.84, 1.4, -0.16, 0.2, 0.4, 1.1, -4, 3, -0.12, 3),
	lock("head", 0.82, 1.4, 0.26, 0.22, 0.46, 1.35, 5, -4, -0.05, 3),
	lock("head", -0.82, 1.4, 0.26, 0.22, 0.46, 1.35, -5, 4, -0.05, 3),
	-- nuca
	lock("head", -0.52, 1.1, 0.88, 0.42, 0.24, 1.35, -10, 6, -0.16, 3),
	lock("head", 0.52, 1.1, 0.88, 0.42, 0.24, 1.35, 10, -6, -0.16, 3),
	lock("head", 0, 1.1, 0.92, 0.5, 0.22, 1.2, 0, 0, -0.24, 3),
	-- rabo de cavalo em cinco mechas
	lock("hair", 0, 0.1, 0.1, 0.62, 0.5, 2.7, 0, 3, 0, 5),
	lock("hair", 0.24, 0.02, 0.16, 0.34, 0.4, 2.3, 12, -5, 0.1, 5),
	lock("hair", -0.24, 0.02, 0.16, 0.34, 0.4, 2.1, -13, 6, -0.1, 5),
	lock("hair", 0.1, 0, 0.38, 0.3, 0.2, 2.4, 5, -3, 0.24, 5),
	lock("hair", -0.12, 0, 0.36, 0.24, 0.2, 1.9, -5, 2, -0.02, 4)
)
local FINE_CLOTHES = join(
	{
		-- laço do rabo de cavalo
		b("hair", { 0.5, 0.3, 0.14 }, { 0.36, 0.16, 0.42 }, "secondary", 0.08, { 0, 0, 24 }),
		b("hair", { 0.5, 0.3, 0.14 }, { -0.36, 0.16, 0.42 }, "secondary", 0.08, { 0, 0, -24 }),
		b("hair", { 0.2, 0.24, 0.2 }, { 0, 0.08, 0.44 }, "metal"),
		-- colete: gola, costuras, botões e bolso
		b("torso", { 0.3, 0.32, 0.07 }, { 0.24, 1.68, -0.35 }, "primary", 0.1, { 0, 0, 24 }),
		b("torso", { 0.3, 0.32, 0.07 }, { -0.24, 1.68, -0.35 }, "primary", 0.1, { 0, 0, -24 }),
		b("torso", { 0.03, 0.84, 0.03 }, { 0.15, 1.33, -0.375 }, "metal"),
		b("torso", { 0.03, 0.84, 0.03 }, { -0.15, 1.33, -0.375 }, "metal"),
		b("torso", { 0.09, 0.09, 0.05 }, { 0, 1.5, -0.385 }, "metal", nil, { 0, 0, 45 }),
		b("torso", { 0.09, 0.09, 0.05 }, { 0, 1.28, -0.385 }, "metal", nil, { 0, 0, 45 }),
		b("torso", { 0.09, 0.09, 0.05 }, { 0, 1.06, -0.385 }, "metal", nil, { 0, 0, 45 }),
		b("torso", { 1.12, 0.07, 0.68 }, { 0, 0.92, 0 }, "secondary", -0.12),
		b("torso", { 0.28, 0.26, 0.05 }, { -0.36, 1.14, -0.345 }, "primary", -0.14),
		b("torso", { 0.3, 0.07, 0.07 }, { -0.36, 1.27, -0.35 }, "secondary"),
		-- cinto com fivela vazada e bolsinhas
		b("torso", { 0.14, 0.16, 0.04 }, { 0, 0.42, -0.37 }, "leather", -0.3),
		b("torso", { 0.24, 0.3, 0.26 }, { 0.42, 0.34, -0.24 }, "leather"),
		b("torso", { 0.27, 0.11, 0.29 }, { 0.42, 0.45, -0.24 }, "leather", -0.3),
		b("torso", { 0.07, 0.07, 0.05 }, { 0.42, 0.38, -0.39 }, "metal"),
	},
	-- saia de pregas
	pair("hips", { 0.2, 0.44, 0.08 }, { 0.12, -0.26, -0.44 }, "secondary", 0.1, { -9, 0, 0 }),
	pair("hips", { 0.2, 0.44, 0.08 }, { 0.36, -0.26, -0.43 }, "secondary", -0.14, { -9, 0, 4 }),
	pair("hips", { 0.16, 0.44, 0.08 }, { 0.56, -0.26, -0.4 }, "secondary", 0.06, { -9, 0, 8 }),
	pair("hips", { 0.08, 0.44, 0.24 }, { 0.64, -0.26, -0.18 }, "secondary", -0.12, { 0, 0, 8 }),
	pair("hips", { 0.08, 0.44, 0.24 }, { 0.65, -0.26, 0.12 }, "secondary", 0.08, { 0, 0, 8 }),
	{ b("hips", { 1.36, 0.04, 0.98 }, { 0, -0.44, 0 }, "metal") },
	-- mangas, luvas e dedos
	pair("arm", { 0.54, 0.035, 0.56 }, { 0.02, -0.4, 0 }, "metal"),
	pair("arm", { 0.3, 0.1, 0.56 }, { 0.12, 0.1, 0 }, "secondary", nil, { 0, 0, -16 }),
	pair("fore", { 0.42, 0.05, 0.44 }, { 0, -0.62, 0 }, "metal"),
	pair("fore", { 0.09, 0.2, 0.1 }, { -0.17, -1.02, -0.13 }, "skin"),
	pair("fore", { 0.09, 0.2, 0.1 }, { -0.17, -1.03, 0 }, "skin"),
	pair("fore", { 0.09, 0.2, 0.1 }, { -0.17, -1.01, 0.13 }, "skin"),
	-- botas: cadarço, fivela e biqueira
	pair("shin", { 0.3, 0.045, 0.04 }, { 0, -0.7, -0.285 }, "leather", nil, { 0, 0, 16 }),
	pair("shin", { 0.3, 0.045, 0.04 }, { 0, -0.82, -0.285 }, "leather", nil, { 0, 0, -16 }),
	pair("shin", { 0.3, 0.045, 0.04 }, { 0, -0.94, -0.285 }, "leather", nil, { 0, 0, 16 }),
	pair("shin", { 0.3, 0.045, 0.04 }, { 0, -1.06, -0.285 }, "leather", nil, { 0, 0, -16 }),
	pair("shin", { 0.18, 0.16, 0.05 }, { 0, -1.24, -0.31 }, "metal"),
	pair("shin", { 0.56, 0.07, 0.1 }, { 0, -1.6, -0.66 }, "metal"),
	pair("shin", { 0.66, 0.06, 0.7 }, { 0, -0.32, 0 }, "primary")
)

local CHARACTERS: { [string]: Character } = {
	lia = {
		name = "Lia",
		body = "medio", -- trocar por "medio" ou "alto" muda a Lia inteira
		hair = "rabo",
		hairColor = "22849A",
		eyes = "1C5A70",
		eyesLight = "46CBDA",
		skin = "FFDAB6",
		details = pair("head", { 0.3, 0.12, 0.08 }, { 0.62, 0.42, -0.79 }, "skin", -0.18),
		palette = { primary = "FAF8F4", secondary = "FF8A28", accent = "2FB4C2" },
		set = "aprendiz",
	},
	liaD = { name = "Lia", body = "medio", hair = "rabo", hairColor = "22849A", eyes = "1C5A70", eyesLight = "46CBDA", skin = "FFDAB6", details = {},
		palette = { primary = "FAF8F4", secondary = "FF8A28", accent = "2FB4C2" }, set = "aprendiz" },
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
		slim = {
			b("head", { 1.78, 0.14, 1.74 }, { 0, 1.42, 0.06 }, "secondary"),
			b("hair", { 0.98, 0.3, 0.8 }, { 0, 0.02, 0.05 }, "secondary"),
			b("head", { 0.12, 1.05, 0.3 }, { 0.98, 1.62, 0.5 }, "accent", nil, { 58, 0, -8 }),
			b("head", { 0.14, 0.24, 0.24 }, { 0.94, 1.42, 0 }, "metal", nil, { 45, 0, 0 }),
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
		slim = join(
			{
				b("torso", { 1.1, 0.9, 0.66 }, { 0, 1.33, 0 }, "primary"),
				b("torso", { 0.76, 0.66, 0.52 }, { 0, 0.66, 0 }, "primary", -0.08),
				b("torso", { 0.26, 0.84, 0.06 }, { 0, 1.33, -0.34 }, "secondary"),
				b("torso", { 0.84, 0.2, 0.6 }, { 0, 0.42, 0 }, "accent", -0.5),
				b("torso", { 0.24, 0.26, 0.08 }, { 0, 0.42, -0.32 }, "metal"),
				b("torso", { 0.15, 1.3, 0.06 }, { 0, 1.28, -0.37 }, "leather", nil, { 0, 0, 40 }),
			},
			pair("arm", { 0.5, 0.56, 0.52 }, { 0.02, -0.14, 0 }, "primary"),
			pair("arm", { 0.52, 0.13, 0.54 }, { 0.02, -0.46, 0 }, "secondary")
		),
	},
	aprendiz_calca = {
		name = "Saia de Aprendiz",
		slot = "calca",
		blocks = {
			b("hips", { 1.6, 0.4, 1.12 }, { 0, 0.05, 0 }, "secondary"),
			b("hips", { 1.8, 0.24, 1.3 }, { 0, -0.24, 0 }, "primary"),
		},
		slim = join({
			b("hips", { 1.06, 0.42, 0.68 }, { 0, 0.12, 0 }, "secondary"),
			b("hips", { 1.24, 0.42, 0.86 }, { 0, -0.24, 0 }, "secondary"),
			b("hips", { 1.34, 0.16, 0.96 }, { 0, -0.5, 0 }, "primary"),
		}),
	},
	aprendiz_luvas = {
		name = "Luvas de Aprendiz",
		slot = "luvas",
		blocks = pair("arm", { 0.62, 0.62, 0.66 }, { 0, -1.15, 0 }, "secondary"),
		slim = join(
			pair("fore", { 0.4, 0.5, 0.42 }, { 0, -0.5, 0 }, "secondary"),
			pair("fore", { 0.46, 0.14, 0.48 }, { 0, -0.24, 0 }, "primary"),
			-- mão fechada, com polegar
			pair("fore", { 0.36, 0.34, 0.4 }, { 0, -0.9, 0 }, "leather"),
			pair("fore", { 0.16, 0.24, 0.16 }, { -0.16, -0.82, -0.22 }, "leather")
		),
	},
	aprendiz_botas = {
		name = "Botas de Aprendiz",
		slot = "botas",
		blocks = join(
			pair("leg", { 0.7, 0.8, 0.74 }, { 0, -1.05, 0 }, "primary"),
			pair("leg", { 0.76, 0.3, 1.05 }, { 0, -1.55, -0.12 }, "secondary"),
			pair("leg", { 0.78, 0.09, 1.08 }, { 0, -1.66, -0.12 }, "sole")
		),
		slim = join(
			pair("shin", { 0.5, 0.95, 0.54 }, { 0, -0.95, 0 }, "primary"),
			pair("shin", { 0.62, 0.26, 0.66 }, { 0, -0.42, 0 }, "secondary"),
			pair("shin", { 0.54, 0.12, 0.58 }, { 0, -1.24, 0 }, "leather"),
			pair("shin", { 0.52, 0.28, 0.66 }, { 0, -1.5, -0.04 }, "primary"),
			pair("shin", { 0.54, 0.24, 0.42 }, { 0, -1.53, -0.46 }, "secondary"),
			pair("shin", { 0.56, 0.12, 0.96 }, { 0, -1.69, -0.18 }, "sole")
		),
	},
	aprendiz_capa = {
		name = "Cachecol de Aprendiz",
		slot = "capa",
		blocks = {
			b("torso", { 1.3, 0.36, 1.12 }, { 0, 1.66, 0 }, "accent"),
			b("cape", { 0.5, 1.2, 0.16 }, { -0.3, -0.5, 0.1 }, "accent", -0.15),
		},
		slim = {
			b("torso", { 0.9, 0.3, 0.8 }, { 0, 1.82, 0 }, "accent"),
			b("cape", { 0.4, 0.8, 0.1 }, { -0.2, -0.35, 0.06 }, "accent"),
			b("cape", { 0.46, 0.75, 0.1 }, { -0.2, -1.05, 0.08 }, "accent", -0.18),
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
			b("torso", { 0.62, 1.8, 0.62 }, { 0.4, 0.95, 0.95 }, "leather", nil, { 28, 0, 0 }),
			b("torso", { 0.7, 0.26, 0.7 }, { 0.4, 1.68, 1.34 }, "metal", nil, { 28, 0, 0 }),
			b("torso", { 0.24, 0.8, 0.24 }, { 0.28, 2.12, 1.45 }, "accent", nil, { 28, 0, 0 }),
			b("torso", { 0.24, 0.8, 0.24 }, { 0.52, 2.02, 1.68 }, "primary", nil, { 28, 0, 0 }),
		},
		string = { top = { 0, 1.15, -2.4 }, bottom = { 0, 1.15, 2.4 } },
		slim = join(
			limbs(
				{ { 0, 0.4 }, { 0.12, 1 }, { 0.5, 1.75 }, { 1.12, 2.4 } },
				{ 0.26, 0.38, 0 },
				"secondary"
			),
			limbs({ { 1.12, 2.4 }, { 1.14, 2.78 } }, { 0.3, 0.32, 0 }, "metal"),
			{
				b("bow", { 0.32, 0.42, 0.9 }, { 0, 0, 0 }, "accent", -0.4),
				b("bow", { 0.34, 0.46, 0.14 }, { 0, 0, -0.45 }, "metal"),
				b("bow", { 0.34, 0.46, 0.14 }, { 0, 0, 0.45 }, "metal"),
				b("torso", { 0.48, 1.5, 0.46 }, { 0.3, 0.98, 0.68 }, "leather", nil, { 24, 0, 0 }),
				b("torso", { 0.56, 0.2, 0.54 }, { 0.3, 1.62, 0.96 }, "metal", nil, { 24, 0, 0 }),
				b("torso", { 0.2, 0.62, 0.2 }, { 0.18, 1.98, 1.02 }, "accent", nil, { 24, 0, 0 }),
				b("torso", { 0.2, 0.62, 0.2 }, { 0.42, 1.9, 1.18 }, "primary", nil, { 24, 0, 0 }),
			}
		),
		slimString = { top = { 0, 1.2, -2.6 }, bottom = { 0, 1.2, 2.6 } },
	},

	-- Guardiã: placas largas, diadema com asas, capa comprida e arco de lâminas
	guardia_elmo = {
		name = "Diadema da Guardiã",
		slot = "elmo",
		blocks = join(
			{
				b("head", { 2.14, 0.17, 2.04 }, { 0, 1.44, 0.05 }, "metal"),
				b("head", { 0.26, 0.6, 0.12 }, { 0, 1.72, -1.02 }, "metal"),
				b("head", { 0.32, 0.32, 0.12 }, { 0, 1.48, -1.08 }, "accent", nil, { 0, 0, 45 }),
			},
			pair("head", { 0.14, 1.05, 0.48 }, { 1.14, 1.9, 0.05 }, "metal", nil, { 35, 0, -16 }),
			pair("head", { 0.14, 0.7, 0.34 }, { 1.14, 1.6, 0.4 }, "primary", nil, { 52, 0, -12 })
		),
		slim = join(
			{
				b("head", { 1.78, 0.13, 1.74 }, { 0, 1.42, 0.06 }, "metal"),
				b("head", { 0.22, 0.52, 0.1 }, { 0, 1.66, -0.86 }, "metal"),
				b("head", { 0.27, 0.27, 0.1 }, { 0, 1.45, -0.92 }, "accent", nil, { 0, 0, 45 }),
			},
			pair("head", { 0.12, 0.9, 0.4 }, { 0.96, 1.75, 0.05 }, "metal", nil, { 35, 0, -16 }),
			pair("head", { 0.12, 0.6, 0.28 }, { 0.96, 1.5, 0.34 }, "primary", nil, { 52, 0, -12 })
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
		slim = join(
			{
				b("torso", { 1.18, 0.78, 0.76 }, { 0, 1.42, 0 }, "primary"),
				b("torso", { 1.22, 0.14, 0.8 }, { 0, 1.06, 0 }, "metal"),
				b("torso", { 0.8, 0.56, 0.56 }, { 0, 0.74, 0 }, "secondary"),
				b("torso", { 0.9, 0.2, 0.66 }, { 0, 0.42, 0 }, "metal"),
				b("torso", { 0.34, 0.34, 0.1 }, { 0, 1.42, -0.4 }, "accent", nil, { 0, 0, 45 }),
				b("torso", { 0.8, 0.22, 0.72 }, { 0, 1.86, 0 }, "metal"),
			},
			pair("arm", { 0.86, 0.42, 0.98 }, { 0.18, 0.14, 0 }, "metal", nil, { 0, 0, -16 }),
			pair("arm", { 0.92, 0.17, 1.04 }, { 0.2, -0.14, 0 }, "secondary", nil, { 0, 0, -16 }),
			pair("arm", { 0.18, 0.56, 0.4 }, { 0.54, 0.44, 0 }, "primary", nil, { 0, 0, -26 }),
			pair("arm", { 0.42, 0.7, 0.44 }, { 0, -0.4, 0 }, "primary")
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
		slim = join({
			b("hips", { 1.08, 0.34, 0.7 }, { 0, 0.14, 0 }, "metal"),
			b("hips", { 0.5, 1.15, 0.1 }, { 0, -0.42, -0.42 }, "secondary", nil, { 8, 0, 0 }),
			b("hips", { 1.04, 0.85, 0.1 }, { 0, -0.32, 0.38 }, "secondary", -0.15, { -10, 0, 0 }),
		}, pair("hips", { 0.12, 0.85, 0.74 }, { 0.63, -0.28, 0 }, "primary", nil, { 0, 0, 14 })),
	},
	guardia_luvas = {
		name = "Manoplas da Guardiã",
		slot = "luvas",
		blocks = join(
			pair("arm", { 0.86, 0.75, 0.9 }, { 0, -0.95, 0 }, "metal"),
			pair("arm", { 0.66, 0.4, 0.7 }, { 0, -1.4, 0 }, "secondary", -0.4)
		),
		slim = join(
			pair("fore", { 0.54, 0.56, 0.58 }, { 0, -0.4, 0 }, "metal"),
			pair("fore", { 0.38, 0.36, 0.42 }, { 0, -0.88, 0 }, "leather"),
			pair("fore", { 0.16, 0.24, 0.16 }, { -0.17, -0.8, -0.24 }, "leather")
		),
	},
	guardia_botas = {
		name = "Grevas da Guardiã",
		slot = "botas",
		blocks = join(
			pair("leg", { 0.86, 0.85, 0.92 }, { 0, -1.05, 0 }, "metal"),
			pair("leg", { 0.5, 0.5, 0.2 }, { 0, -0.66, -0.5 }, "accent", nil, { 0, 0, 45 }),
			pair("leg", { 0.92, 0.34, 1.3 }, { 0, -1.53, -0.16 }, "primary"),
			pair("leg", { 0.94, 0.1, 1.33 }, { 0, -1.66, -0.16 }, "sole")
		),
		slim = join(
			pair("shin", { 0.56, 1.05, 0.6 }, { 0, -0.88, 0 }, "metal"),
			pair("shin", { 0.36, 0.36, 0.14 }, { 0, -0.2, -0.3 }, "accent", nil, { 0, 0, 45 }),
			pair("shin", { 0.6, 0.14, 0.64 }, { 0, -1.28, 0 }, "secondary"),
			pair("shin", { 0.56, 0.3, 0.94 }, { 0, -1.5, -0.16 }, "primary"),
			pair("shin", { 0.6, 0.12, 1 }, { 0, -1.69, -0.18 }, "sole")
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
		slim = {
			b("cape", { 1.2, 1.4, 0.12 }, { 0, -0.65, 0.05 }, "secondary"),
			b("cape", { 1.5, 1.5, 0.12 }, { 0, -2, 0.08 }, "secondary", -0.12),
			b("cape", { 1.54, 0.18, 0.16 }, { 0, -2.8, 0.08 }, "metal"),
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
		slim = join(
			limbs(
				{ { 0, 0.45 }, { 0.1, 1.15 }, { 0.5, 2 }, { 1.05, 2.6 } },
				{ 0.28, 0.54, 0 },
				"metal"
			),
			limbs({ { 1.05, 2.6 }, { 1.1, 3 } }, { 0.3, 0.4, 0 }, "primary"),
			limbs({ { -0.1, 1.2 }, { -0.62, 2.05 } }, { 0.2, 0.3, 0 }, "primary"),
			{
				b("bow", { 0.34, 0.44, 1 }, { 0, 0, 0 }, "secondary", -0.4),
				b("bow", { 0.4, 0.5, 0.5 }, { 0, -0.26, 0 }, "accent", nil, { 45, 0, 0 }),
				b("torso", { 0.56, 1.6, 0.52 }, { 0.34, 1, 0.82 }, "primary", -0.1, { 24, 0, 0 }),
				b("torso", { 0.64, 0.22, 0.6 }, { 0.34, 1.7, 1.12 }, "metal", nil, { 24, 0, 0 }),
				b("torso", { 0.22, 0.7, 0.22 }, { 0.2, 2.1, 1.2 }, "accent", nil, { 24, 0, 0 }),
				b("torso", { 0.22, 0.7, 0.22 }, { 0.48, 2, 1.38 }, "secondary", nil, { 24, 0, 0 }),
			}
		),
		slimString = { top = { 0, 1.15, -2.8 }, bottom = { 0, 1.15, 2.8 } },
	},

	-- Acessórios
	asas_folha = {
		name = "Asas de Folha",
		slot = "costas",
		blocks = join(
			pair("torso", { 2.2, 0.8, 0.16 }, { 0.95, 1.95, 1.45 }, "accent", nil, { 0, -62, 32 }),
			pair("torso", { 1.7, 0.65, 0.16 }, { 0.9, 1.05, 1.3 }, "accent", 0.35, { 0, -62, -8 })
		),
		slim = join(
			pair("torso", { 2, 0.7, 0.12 }, { 0.72, 1.85, 1.1 }, "accent", nil, { 0, -62, 32 }),
			pair("torso", { 1.5, 0.55, 0.12 }, { 0.68, 1.05, 0.95 }, "accent", 0.35, { 0, -62, -8 })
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
	CLOTH = CLOTH,
	MATERIALS = MATERIALS,
	ROLES = ROLES,
	HAIR_SLOT = "cabelo",
	JOINTS = skeleton(FITTED), -- juntas do corpo compacto, onde `blocks` foi desenhado
	SLIM_JOINTS = skeleton(SLIM_FITTED), -- idem para `slim`
	BODIES = BODIES,
	FACE = FACE,
	SLIM_FACE = SLIM_FACE,
	HAIRS = HAIRS,
	SLIM_HAIRS = SLIM_HAIRS,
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
		eyesLight = sheet.eyesLight,
		ink = "2C283E",
		suit = "3B3A56", -- malha que todo corpo usa por baixo da roupa
		white = "FFFFFF",
	}
	local text = fixed[paint] or MATERIALS[paint] or (sheet.palette :: any)[paint]
	assert(text, `papel de cor desconhecido: {paint}`)
	local color = hex(text)
	local k = shade or 0
	local goal = if k > 0 then 255 else 0
	for i, c in color do
		color[i] = math.floor(c + (goal - c) * math.abs(k) + 0.5)
	end
	return color
end

-- Corpo de quem veste.
function Outfits.body(outfit: Outfit): Body
	return BODIES[CHARACTERS[outfit.character].body]
end

-- Onde a corda prende no arco que aparece; nil sem arma.
function Outfits.cord(outfit: Outfit): Cord?
	local id = Outfits.piece(outfit, "arma")
	if not id then
		return nil
	end
	return if Outfits.body(outfit).slim then PIECES[id].slimString else PIECES[id].string
end

-- Quanto uma roupa estica, em cada eixo, para cobrir esta parte do corpo.
local FOLLOWS: { [string]: string } = { cape = "torso", hair = "head" }
function Outfits.fit(body: string, joint: string): Vec
	local shape = BODIES[body]
	local part = FOLLOWS[joint] or joint
	local from = (if shape.slim then SLIM_FITTED else FITTED).parts[part]
	local to = shape.parts[part]
	if not from or not to then
		return { 1, 1, 1 } -- o arco tem tamanho próprio
	end
	return {
		to.size[1] / from.size[1],
		to.size[2] / from.size[2],
		to.size[3] / from.size[3],
	}
end

local SKIN: { [string]: boolean } = {
	head = true,
	armR = true,
	armL = true,
	foreR = true,
	foreL = true,
	legR = true,
	legL = true,
}

-- Tudo que o boneco precisa desenhar: corpo, rosto, cabelo, detalhes e peças.
function Outfits.blocks(outfit: Outfit): { Painted }
	local sheet = CHARACTERS[outfit.character]
	assert(sheet, `personagem desconhecido: {outfit.character}`)
	local shape = BODIES[sheet.body]
	local out: { Painted } = {}
	local function add(joint: string, part: Part, turn: Vec, color: Vec)
		table.insert(
			out,
			{ joint = joint, size = part.size, at = part.at, turn = turn, color = color }
		)
	end

	-- debaixo da roupa há sempre uma malha: tirar uma peça nunca despe ninguém
	local skin, suit = Outfits.color(sheet, "skin"), Outfits.color(sheet, "suit")
	local still = { 0, 0, 0 }
	for _, j in skeleton(shape) do
		local part = shape.parts[j.name]
		if part then
			local bare = SKIN[j.name] and not (shape.slim and string.sub(j.name, 1, 3) == "leg")
			add(j.name, part, still, if bare then skin else suit)
		end
	end
	if shape.waist then
		add("torso", shape.waist, still, suit)
	end

	local hair = Outfits.hair(outfit)
	local lists: { { Block } } = if shape.slim
		then { SLIM_FACE, SLIM_HAIRS[hair] }
		else { FACE, sheet.details, HAIRS[hair] }
	if outfit.character == "liaD" then
		lists = { FINE_FACE, FINE_HAIR, FINE_CLOTHES }
	end
	for _, id in Outfits.resolve(outfit) do
		table.insert(lists, if shape.slim then PIECES[id].slim else PIECES[id].blocks)
	end
	for _, list in lists do
		for _, block in list do
			local k = Outfits.fit(sheet.body, block.joint)
			local size, at = block.size, block.at
			add(block.joint, {
				size = { size[1] * k[1], size[2] * k[2], size[3] * k[3] },
				at = { at[1] * k[1], at[2] * k[2], at[3] * k[3] },
			}, block.turn or still, Outfits.color(sheet, block.paint, block.shade))
		end
	end
	return out
end

return Outfits
