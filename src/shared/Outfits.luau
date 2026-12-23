--!strict
-- Corpos, cabelos, fichas de personagem e guarda-roupa. Só dados e contas: não
-- usa nada do Roblox, então dá para testar fora do Studio.
--
-- * Dois corpos, "feminino" e "masculino", com as mesmas juntas e a mesma altura:
--   a pose é uma só. A roupa é desenhada uma vez, nas medidas de FITTED, e estica
--   junto com a parte do corpo que cobre.
-- * O cabelo é separado do corpo e troca sozinho (espaço "cabelo"). Peça de
--   cabeça é acessório de cabelo: nunca cobre o cabelo nem o rosto.
-- * A peça nunca diz uma cor, diz um PAPEL. Tecido ("primary", "secondary",
--   "accent") pega a cor-assinatura de quem veste; metal, couro e sola são
--   sempre iguais. É assim que um conjunto serve em todos.
--
-- Roupa nova: criar as peças em PIECES e juntar em SETS. Penteado novo: HAIRS.
-- Personagem novo: criar a ficha em CHARACTERS. Atributos ficam em Loot.luau.

local Wedge = require("./Wedge")

export type Vec = { number } -- { x, y, z } em studs (ou graus, em `turn`)

export type Block = {
	joint: string,
	size: Vec,
	at: Vec,
	paint: string, -- papel da cor
	turn: Vec?,
	shade: number?, -- -1 escurece até preto, 1 clareia até branco
	shape: string?, -- "wedge" (cunha); sem isto, bloco
	face: string?, -- só aparece nestas expressões (nomes de EXPRESSIONS, com espaço)
	glow: boolean?, -- luz própria
}

-- Mecha que balança: elos pendurados um no outro, da raiz à ponta (Doll.luau).
export type Link = {
	name: string, -- nome da junta
	at: Vec, -- onde prende no elo anterior
	rest: Vec, -- para onde cai parada: { para fora, para trás }, por stud de queda
	pull: number, -- força da volta ao descanso
}
export type Chain = { parent: string, links: { Link } }
export type Hair = { name: string, blocks: { Block }, chains: { Chain } }

export type Joint = { name: string, parent: string?, at: Vec }
export type Part = { size: Vec, at: Vec }
-- `joints`: onde fica cada junta. `parts`: a medida do corpo em cada junta, usada
-- para ajustar malha e roupas.
export type Body = {
	tall: number, -- altura total, em studs
	muzzle: number, -- altura da mão do arco no tiro reto: de onde a flecha deve sair
	joints: { [string]: Vec },
	parts: { [string]: Part },
}
export type Palette = { primary: string, secondary: string, accent: string }

export type Character = {
	name: string,
	body: string, -- chave de BODIES
	hair: string, -- penteado de sempre
	hairColor: string,
	eyes: string,
	eyesLight: string, -- parte de baixo da íris
	skin: string,
	ears: string?, -- chave de EARS; sem isto, orelha humana debaixo do cabelo
	details: { Block }, -- pintas, cicatrizes... o que for só deste personagem
	palette: Palette,
	set: string, -- conjunto inicial
}

-- Corda do arco-harpa: onde prende, na junta "bow", e quanto acompanha a mão
-- (1 = a que ela puxa).
export type Cord = { top: Vec, bottom: Vec, give: number }

export type Piece = {
	name: string,
	slot: string,
	slim: { Block },
	strings: { Cord }?, -- só nas armas; a primeira é a que ela puxa
}

export type Outfit = {
	character: string,
	gear: { [string]: string }, -- espaço -> peça equipada (atributos)
	-- espaço -> peça só de aparência; "" esconde o espaço. look.cabelo é um penteado.
	look: { [string]: string },
}

-- Bloco pronto para desenhar, com a cor já decidida ({ r, g, b } de 0 a 255).
export type Painted = {
	joint: string,
	size: Vec,
	at: Vec,
	turn: Vec,
	color: Vec,
	shape: string?,
	face: string?,
	glow: boolean?,
}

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

-- Pedaços de expressão. O boneco mostra vários de uma vez: olhos,
-- sobrancelha e boca.
local EXPRESSIONS = {
	"aberto", -- olhos abertos
	"pisca",
	"feliz", -- olhos sorrindo
	"dor", -- olhos apertados
	"serio", -- sobrancelha baixa, de luta
	"calmo", -- sobrancelha leve
	"firme", -- boca fechada, séria
	"sorriso",
	"alegre", -- boca aberta de alegria
	"grito",
	"eco", -- a marca da bênção acesa: corda puxada ou especial
}

-- Ordem das juntas: pai sempre antes do filho; "bow" antes de "armR", porque a
-- mão direita procura a corda.
type Bone = { name: string, parent: string? }
local SKELETON: { Bone } = {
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

-- `long` estica pernas, tronco e braços; `head` é a escala da cabeça.
-- O masculino tem a mesma altura e as mesmas juntas, com ombros mais largos.
local function newBody(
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
	}
end

-- Os corpos olham para -Z, com os pés em y = 0. A cabeça é igual nos dois: todo
-- penteado e todo acessório servem sem ajuste.
local BODIES: { [string]: Body } = {
	feminino = newBody(0.84, 1.18, 6.6, 4.1),
	masculino = newBody(0.84, 1.18, 6.6, 4.1, true),
}
-- medidas em que as roupas e os penteados foram desenhados
local FITTED = newBody(1, 1, 7.1, 4.8)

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

-- Cunha com medidas na ordem de sempre (largura, altura, profundidade). `lean`
-- inclina para a frente ou para trás e `tilt` para os lados, em graus.
local function wedge(
	joint: string,
	size: Vec,
	at: Vec,
	paint: string,
	shade: number?,
	way: string,
	tilt: number?,
	lean: number?
): Block
	return {
		joint = joint,
		size = Wedge.size(size, way),
		at = at,
		paint = paint,
		shade = shade,
		turn = Wedge.turn(way, tilt, lean),
		shape = "wedge",
	}
end

-- Mecha: um bloco e uma ponta em cunha, presa pela raiz em `at`.
-- edge: lado da borda reta ("x+", "x-", "z+" ou "z-").
local function lock(
	joint: string,
	size: Vec,
	at: Vec,
	edge: string,
	shade: number?,
	tilt: number?,
	lean: number?,
	tip: number?
): { Block }
	local a, l = math.rad(tilt or 0), math.rad(lean or 0)
	local long = size[2]
	local point = long * (tip or 0.55)
	local solid = long - point
	local function along(n: number): Vec
		local y, z = -n * math.cos(l), -n * math.sin(l)
		return { at[1] - y * math.sin(a), at[2] + y * math.cos(a), at[3] + z }
	end
	return {
		b(
			joint,
			{ size[1], solid + 0.02, size[3] },
			along(solid / 2),
			"hair",
			shade,
			{ lean or 0, 0, tilt or 0 }
		),
		wedge(
			joint,
			{ size[1], point, size[3] },
			along(solid + point / 2),
			"hair",
			shade,
			"baixo " .. edge,
			tilt,
			lean
		),
	}
end

local function both(list: { Block }): { Block }
	local out: { Block } = {}
	for _, item in list do
		table.insert(out, item)
		local t = item.turn or { 0, 0, 0 }
		table.insert(out, {
			joint = (string.gsub(item.joint, "R(%d*)$", "L%1")), -- legR, pigR2...
			size = item.size,
			at = { -item.at[1], item.at[2], item.at[3] },
			paint = item.paint,
			shade = item.shade,
			turn = { t[1], -t[2], -t[3] },
			shape = item.shape,
			face = item.face,
		})
	end
	return out
end

-- Blocos que só aparecem em certas expressões.
local function on(face: string, list: { Block }): { Block }
	for _, item in list do
		item.face = face
	end
	return list
end

local function oval(at: Vec, size: Vec, paint: string, shade: number?, tilt: number?): Block
	return b("head", { size[1], size[2], 0.06 }, at, paint, shade, { 0, 0, tilt or 0 })
end

local FACE = join(
	{
		-- queixo: afina para baixo e sobe em direção à nuca
		b("head", { 0.66, 0.44, 0.74 }, { 0, 0.2, -0.29 }, "skin"),
		wedge("head", { 0.9, 0.4, 0.5 }, { 0, 0.22, 0.32 }, "skin", -0.1, "baixo z-"),
		b("head", { 0.06, 0.08, 0.06 }, { 0, 0.42, -0.68 }, "skin", -0.2),
	},
	on("aberto", {
		oval({ 0.42, 0.82, -0.765 }, { 0.13, 0.17 }, "white"),
		oval({ -0.24, 0.82, -0.765 }, { 0.13, 0.17 }, "white"),
		oval({ 0.24, 0.56, -0.765 }, { 0.07, 0.08 }, "white"),
		oval({ -0.42, 0.56, -0.765 }, { 0.07, 0.08 }, "white"),
	}),
	-- bocas
	on("sorriso", {
		oval({ 0, 0.2, -0.665 }, { 0.16, 0.06 }, "ink"),
		oval({ 0.105, 0.22, -0.665 }, { 0.07, 0.06 }, "ink", nil, 34),
		oval({ -0.105, 0.22, -0.665 }, { 0.07, 0.06 }, "ink", nil, -34),
	}),
	on("firme", { oval({ 0, 0.2, -0.665 }, { 0.17, 0.055 }, "ink") }),
	on("alegre", {
		oval({ 0, 0.19, -0.665 }, { 0.32, 0.2 }, "ink"),
		oval({ 0, 0.13, -0.68 }, { 0.2, 0.09 }, "blush", -0.15),
		oval({ 0, 0.265, -0.68 }, { 0.26, 0.05 }, "white"),
	}),
	on("grito", {
		oval({ 0, 0.18, -0.665 }, { 0.2, 0.2 }, "ink"),
		oval({ 0, 0.13, -0.68 }, { 0.12, 0.08 }, "blush", -0.15),
	}),
	both({
		wedge("head", { 0.36, 0.42, 0.74 }, { 0.51, 0.21, -0.29 }, "skin", nil, "baixo x-"),
		oval({ 0.5, 0.33, -0.672 }, { 0.2, 0.06 }, "blush"),
	}),
	-- olho aberto: branco, íris em três tons, pupila
	both(on("aberto", {
		oval({ 0.36, 0.68, -0.67 }, { 0.46, 0.56 }, "white"),
		oval({ 0.33, 0.68, -0.69 }, { 0.36, 0.56 }, "eyes", -0.45),
		oval({ 0.33, 0.66, -0.705 }, { 0.3, 0.44 }, "eyes"),
		oval({ 0.33, 0.52, -0.72 }, { 0.3, 0.2 }, "eyesLight"),
		oval({ 0.33, 0.445, -0.73 }, { 0.18, 0.07 }, "eyesLight", 0.5),
		oval({ 0.33, 0.7, -0.735 }, { 0.14, 0.26 }, "ink"),
		oval({ 0.585, 0.87, -0.69 }, { 0.06, 0.2 }, "ink"),
		oval({ 0.38, 0.39, -0.69 }, { 0.24, 0.06 }, "ink", 0.3),
	})),
	-- cílio e sobrancelha: leves fora da luta, baixos e inclinados na luta
	both(on("calmo", {
		oval({ 0.36, 0.98, -0.74 }, { 0.44, 0.1 }, "ink", nil, -4),
		wedge("head", { 0.2, 0.2, 0.06 }, { 0.64, 1.0, -0.74 }, "ink", nil, "cima x-", 24),
		oval({ 0.37, 1.15, -0.69 }, { 0.34, 0.06 }, "hair", -0.5, -8),
	})),
	both(on("serio", {
		oval({ 0.35, 0.91, -0.79 }, { 0.52, 0.17 }, "ink", nil, 12),
		wedge("head", { 0.2, 0.2, 0.06 }, { 0.66, 1.0, -0.79 }, "ink", nil, "cima x-", 30),
		oval({ 0.36, 1.07, -0.745 }, { 0.42, 0.085 }, "hair", -0.6, 17),
	})),
	-- olhos fechados
	both(on("pisca", {
		oval({ 0.36, 0.62, -0.7 }, { 0.46, 0.09 }, "ink"),
		oval({ 0.6, 0.66, -0.7 }, { 0.12, 0.08 }, "ink", nil, 32),
		oval({ 0.36, 1.02, -0.72 }, { 0.42, 0.09 }, "hair", -0.55, 4),
	})),
	both(on("feliz", {
		oval({ 0.23, 0.7, -0.7 }, { 0.27, 0.1 }, "ink", nil, 40),
		oval({ 0.44, 0.7, -0.7 }, { 0.27, 0.1 }, "ink", nil, -40),
		oval({ 0.36, 1.12, -0.69 }, { 0.34, 0.06 }, "hair", -0.5, -10),
	})),
	both(on("dor", {
		oval({ 0.35, 0.79, -0.7 }, { 0.4, 0.1 }, "ink", nil, 30),
		oval({ 0.35, 0.6, -0.7 }, { 0.4, 0.1 }, "ink", nil, -30),
		oval({ 0.36, 1.06, -0.69 }, { 0.36, 0.07 }, "hair", -0.5, -18),
	}))
)

-- Penteados. Primeiro as formas grandes, depois poucas mechas largas, por último o
-- detalhe (docs/PESQUISA.md, rodada 3). O que pende entra numa corrente.
local DOME = join(
	{
		b("head", { 1.7, 0.66, 1.62 }, { 0, 1.38, 0.08 }, "hair"),
		b("head", { 1.12, 0.26, 1.1 }, { 0, 1.83, 0.08 }, "hair"),
		wedge("head", { 1.12, 0.26, 0.26 }, { 0, 1.83, -0.6 }, "hair", 0.1, "cima z+"),
		wedge("head", { 1.12, 0.26, 0.26 }, { 0, 1.83, 0.76 }, "hair", -0.12, "cima z-"),
		-- mais um degrau: a cabeça fica redonda
		b("head", { 0.66, 0.12, 0.66 }, { 0, 2, 0.08 }, "hair", 0.05),
		wedge("head", { 0.66, 0.12, 0.2 }, { 0, 2, -0.35 }, "hair", 0.16, "cima z+"),
		wedge("head", { 0.66, 0.12, 0.2 }, { 0, 2, 0.51 }, "hair", -0.08, "cima z-"),
		-- brilho: faixa que quebra em três
		b("head", { 0.42, 0.07, 0.05 }, { -0.42, 1.68, -0.735 }, "hair", 0.3, { 0, 0, 5 }),
		b("head", { 0.26, 0.07, 0.05 }, { 0, 1.7, -0.735 }, "hair", 0.4),
		b("head", { 0.12, 0.06, 0.05 }, { 0.24, 1.69, -0.735 }, "hair", 0.3),
	},
	both({
		wedge("head", { 0.29, 0.26, 1.1 }, { 0.705, 1.83, 0.08 }, "hair", -0.05, "cima x-"),
		wedge("head", { 0.2, 0.12, 0.66 }, { 0.43, 2, 0.08 }, "hair", nil, "cima x-"),
	})
)
-- nuca e laterais puxadas para trás
local PULLED = join(
	{
		b("head", { 1.6, 0.72, 0.44 }, { 0, 0.94, 0.68 }, "hair", -0.06),
		wedge("head", { 1.36, 0.56, 0.5 }, { 0, 0.32, 0.62 }, "hair", -0.18, "baixo z-"),
		-- mechas da nuca subindo até o laço
		b("head", { 0.06, 0.8, 0.05 }, { 0.34, 0.94, 0.9 }, "hair", -0.25, { 0, 0, 24 }),
		b("head", { 0.06, 0.8, 0.05 }, { -0.34, 0.94, 0.9 }, "hair", -0.25, { 0, 0, -24 }),
	},
	both({
		-- cobre a orelha: só a bochecha aparece entre esta parte e a mecha do rosto
		b("head", { 0.16, 1, 1.2 }, { 0.8, 1, 0.24 }, "hair", -0.04),
		wedge("head", { 0.16, 0.34, 0.9 }, { 0.79, 0.34, 0.39 }, "hair", -0.12, "baixo z+"),
		b("head", { 0.06, 0.06, 1.05 }, { 0.875, 1.16, 0.26 }, "hair", 0.22, { 10, 0, 0 }),
		b("head", { 0.06, 0.06, 0.9 }, { 0.87, 0.96, 0.32 }, "hair", -0.3, { 18, 0, 0 }),
	})
)

-- Uma mecha comprida em quatro elos, cada um cobrindo a emenda do seguinte.
local function braid(link: string, k: number): { Block }
	local function n(i: number): string
		return link .. i
	end
	return {
		b(n(1), { 0.56 * k, 0.74, 0.56 * k }, { 0, -0.28, 0 }, "hair", 0.03),
		b(n(1), { 0.16 * k, 0.7, 0.08 }, { -0.1 * k, -0.3, 0.29 * k }, "hair", 0.26),
		b(n(2), { 0.7 * k, 0.78, 0.62 * k }, { 0, -0.31, 0 }, "hair"),
		b(n(2), { 0.18 * k, 0.78, 0.08 }, { -0.14 * k, -0.31, 0.32 * k }, "hair", 0.22),
		b(n(2), { 0.08, 0.7, 0.5 * k }, { 0.36 * k, -0.36, -0.02 }, "hair", -0.16),
		b(n(2), { 0.08, 0.7, 0.5 * k }, { -0.36 * k, -0.36, -0.02 }, "hair", -0.16),
		b(n(3), { 0.6 * k, 0.74, 0.54 * k }, { 0, -0.29, 0 }, "hair", -0.05),
		b(n(3), { 0.16 * k, 0.7, 0.08 }, { -0.12 * k, -0.29, 0.28 * k }, "hair", 0.18),
		wedge(n(3), { 0.12, 0.8, 0.44 * k }, { 0.32 * k, -0.42, -0.02 }, "hair", -0.18, "baixo z-"),
		wedge(
			n(3),
			{ 0.12, 0.8, 0.44 * k },
			{ -0.32 * k, -0.42, -0.02 },
			"hair",
			-0.18,
			"baixo z-"
		),
		wedge(
			n(4),
			{ 0.27 * k, 0.86, 0.44 * k },
			{ 0.135 * k, -0.4, 0 },
			"hair",
			-0.08,
			"baixo x-"
		),
		wedge(
			n(4),
			{ 0.27 * k, 0.86, 0.44 * k },
			{ -0.135 * k, -0.4, 0 },
			"hair",
			-0.08,
			"baixo x+"
		),
	}
end

local function chain(parent: string, link: string, root: Vec, out: number, long: number): Chain
	return {
		parent = parent,
		links = {
			{ name = link .. 1, at = root, rest = { out, 1.9 }, pull = 260 },
			{
				name = link .. 2,
				at = { 0, -0.6 * long, 0 },
				rest = { out * 0.5, 1.05 },
				pull = 170,
			},
			{
				name = link .. 3,
				at = { 0, -0.62 * long, 0 },
				rest = { out * 0.2, 0.5 },
				pull = 120,
			},
			{ name = link .. 4, at = { 0, -0.58 * long, 0 }, rest = { 0, 0.2 }, pull = 90 },
		},
	}
end

-- maria-chiquinha: cai mais para o lado que para trás
local function pigtail(side: number, link: string): Chain
	local out = chain("head", link, { 0.86 * side, 1.5, 0.36 }, 1.5 * side, 1)
	for i, back in { 0.7, 0.55, 0.35, 0.15 } do
		out.links[i].rest[2] = back
	end
	return out
end

local HAIRS: { [string]: Hair } = {
	rabo = {
		name = "Rabo de cavalo",
		blocks = join(
			DOME,
			PULLED,
			-- fio rebelde
			{ wedge("head", { 0.16, 0.46, 0.12 }, { 0.08, 2.2, 0 }, "hair", 0.12, "cima x+", -32) },
			-- franja: nasce da cúpula e cai em mechas de tamanhos diferentes
			{ wedge("head", { 1.5, 0.14, 0.12 }, { 0, 1.6, -0.79 }, "hair", 0.03, "cima z+") },
			lock("head", { 0.56, 0.84, 0.16 }, { -0.52, 1.54, -0.78 }, "x-", -0.06, -7),
			lock("head", { 0.46, 0.72, 0.19 }, { -0.08, 1.54, -0.8 }, "x+", 0.07, -4),
			lock("head", { 0.46, 0.5, 0.16 }, { 0.3, 1.54, -0.78 }, "x+", -0.04, 6),
			lock("head", { 0.5, 0.74, 0.17 }, { 0.6, 1.54, -0.77 }, "x+", 0.03, 10),
			-- mecha do rosto em duas camadas, a de dentro mais curta e escura
			both(
				join(
					lock("head", { 0.24, 1.5, 0.26 }, { 0.78, 1.46, -0.58 }, "x+", 0.03, 3, 3, 0.6),
					lock(
						"head",
						{ 0.18, 1.06, 0.22 },
						{ 0.77, 1.4, -0.36 },
						"z-",
						-0.14,
						2,
						-4,
						0.55
					)
				)
			),
			braid("tail", 1)
		),
		chains = { chain("hair", "tail", { 0, 0.04, 0.14 }, 0, 1) },
	},
	-- curto repicado: volume atrás, pontas viradas para fora e topo arrepiado
	curto = {
		name = "Curto repicado",
		blocks = join(
			DOME,
			{
				b("head", { 1.64, 0.9, 0.5 }, { 0, 1, 0.7 }, "hair", -0.06),
				b("head", { 0.06, 0.5, 0.06 }, { 0.3, 1.1, 0.96 }, "hair", 0.2, { 0, 0, 8 }),
				-- topo: três mechas para trás, da maior para a menor
				wedge(
					"head",
					{ 0.5, 0.62, 0.5 },
					{ -0.3, 2.1, -0.12 },
					"hair",
					0.1,
					"cima z+",
					14,
					30
				),
				wedge(
					"head",
					{ 0.46, 0.54, 0.46 },
					{ 0.22, 2.06, 0.12 },
					"hair",
					-0.04,
					"cima z+",
					-16,
					38
				),
				wedge(
					"head",
					{ 0.4, 0.46, 0.4 },
					{ -0.12, 1.98, 0.56 },
					"hair",
					-0.12,
					"cima z+",
					4,
					52
				),
			},
			-- franja jogada para um lado só
			lock("head", { 0.62, 0.9, 0.17 }, { 0.5, 1.56, -0.79 }, "x-", 0.08, 16),
			lock("head", { 0.6, 0.66, 0.19 }, { 0.02, 1.56, -0.81 }, "x-", -0.03, 20),
			lock("head", { 0.5, 0.42, 0.17 }, { -0.42, 1.56, -0.78 }, "x-", 0.05, 22),
			both(join(
				{ b("head", { 0.17, 0.98, 1.2 }, { 0.79, 1, 0.22 }, "hair", -0.1) },
				-- costeleta e duas camadas de pontas na nuca
				lock("head", { 0.2, 0.86, 0.3 }, { 0.8, 1.3, -0.52 }, "x+", 0.05, 3),
				lock("head", { 0.2, 0.86, 0.46 }, { 0.8, 1, 0.1 }, "z-", -0.08, 5, -8),
				lock("head", { 0.22, 0.98, 0.5 }, { 0.78, 1, 0.52 }, "z-", 0.03, 9, -16),
				lock("head", { 0.5, 1, 0.24 }, { 0.5, 0.86, 0.86 }, "x-", -0.14, 7, -16),
				lock("head", { 0.42, 0.8, 0.22 }, { 0.16, 0.8, 0.9 }, "x+", 0.02, 2, -20)
			))
		),
		chains = {},
	},
	-- maria-chiquinha: dois rabos altos, cada um com a sua corrente
	marias = {
		name = "Maria-chiquinha",
		blocks = join(
			DOME,
			PULLED,
			-- franja repartida no meio
			both(
				join(
					lock("head", { 0.34, 0.52, 0.18 }, { 0.17, 1.54, -0.8 }, "x+", 0.06, 6),
					lock("head", { 0.42, 0.74, 0.17 }, { 0.5, 1.54, -0.78 }, "x+", -0.05, 8),
					lock("head", { 0.24, 1.2, 0.28 }, { 0.78, 1.42, -0.56 }, "x+", 0.04, 3, 0, 0.6),
					{
						-- coque e laço de onde sai o rabo
						b("head", { 0.3, 0.46, 0.5 }, { 0.92, 1.5, 0.36 }, "hair", 0.06),
						b(
							"head",
							{ 0.16, 0.42, 0.44 },
							{ 1.08, 1.5, 0.38 },
							"secondary",
							nil,
							{ 0, 0, -16 }
						),
						wedge(
							"head",
							{ 0.12, 0.4, 0.34 },
							{ 1.1, 1.7, 0.2 },
							"secondary",
							0.12,
							"baixo z-",
							0,
							24
						),
						wedge(
							"head",
							{ 0.12, 0.4, 0.34 },
							{ 1.1, 1.7, 0.56 },
							"secondary",
							-0.1,
							"baixo z+",
							0,
							-24
						),
					}
				)
			),
			both(braid("pigR", 0.82))
		),
		chains = { pigtail(1, "pigR"), pigtail(-1, "pigL") },
	},
}

-- Roupa de aprendiz
local FINE_ELMO = {
	b("head", { 1.8, 0.13, 1.7 }, { 0, 1.47, 0.08 }, "secondary"),
	b("head", { 1.56, 0.13, 0.06 }, { 0, 1.47, -0.885 }, "secondary"),
	b("hair", { 0.24, 0.26, 0.24 }, { 0, 0.12, 0.42 }, "metal"),
	b("head", { 0.14, 0.24, 0.24 }, { 0.92, 1.44, 0 }, "metal", nil, { 45, 0, 0 }),
	b("head", { 0.06, 0.13, 0.13 }, { 1, 1.44, 0 }, "accent", 0.3, { 45, 0, 0 }),
	wedge("head", { 0.1, 1.15, 0.3 }, { 0.98, 1.86, 0.34 }, "accent", nil, "cima z+", -8, 34),
	wedge("head", { 0.08, 0.8, 0.22 }, { 0.97, 1.66, 0.52 }, "accent", 0.35, "cima z-", -8, 52),
}
local FINE_PEITO = join(
	{
		b("torso", { 1.1, 0.9, 0.66 }, { 0, 1.33, 0 }, "primary"),
		b("torso", { 0.78, 0.62, 0.52 }, { 0, 0.66, 0 }, "primary", -0.1),
		b("torso", { 0.28, 0.86, 0.06 }, { 0, 1.33, -0.34 }, "secondary"),
		b("torso", { 0.06, 0.86, 0.06 }, { 0.155, 1.33, -0.36 }, "metal"),
		b("torso", { 0.06, 0.86, 0.06 }, { -0.155, 1.33, -0.36 }, "metal"),
		b("torso", { 0.09, 0.09, 0.06 }, { 0, 1.42, -0.38 }, "metal", nil, { 0, 0, 45 }),
		b("torso", { 0.09, 0.09, 0.06 }, { 0, 1.2, -0.38 }, "metal", nil, { 0, 0, 45 }),
		b("torso", { 0.09, 0.09, 0.06 }, { 0, 0.98, -0.38 }, "metal", nil, { 0, 0, 45 }),
		b("torso", { 0.86, 0.5, 0.56 }, { 0, 0.62, 0.02 }, "leather", -0.1),
		b("torso", { 0.06, 0.42, 0.06 }, { 0.12, 0.62, -0.28 }, "metal"),
		b("torso", { 0.06, 0.42, 0.06 }, { -0.12, 0.62, -0.28 }, "metal"),
	},
	both({
		wedge("torso", { 0.34, 0.34, 0.06 }, { 0.32, 1.6, -0.355 }, "primary", 0.12, "baixo x-"),
		b("armR", { 0.5, 0.42, 0.52 }, { 0.02, -0.1, 0 }, "primary"),
		wedge("armR", { 0.12, 0.42, 0.5 }, { 0.32, -0.1, 0 }, "primary", -0.06, "cima x-"),
		b("armR", { 0.56, 0.12, 0.54 }, { 0.05, -0.36, 0 }, "secondary"),
		b("armR", { 0.58, 0.06, 0.56 }, { 0.05, -0.31, 0 }, "metal"),
	})
)
local FINE_CALCA = join(
	{
		b("hips", { 1.02, 0.18, 0.66 }, { 0, 0.3, 0 }, "accent", -0.45),
		b("hips", { 0.26, 0.26, 0.06 }, { 0, 0.3, -0.34 }, "metal"),
		b("hips", { 0.13, 0.13, 0.07 }, { 0, 0.3, -0.35 }, "leather", -0.4),
		b("hips", { 0.26, 0.3, 0.2 }, { -0.44, 0.1, -0.36 }, "leather"),
		b("hips", { 0.29, 0.12, 0.23 }, { -0.44, 0.22, -0.36 }, "leather", -0.3),
		b("hips", { 0.07, 0.07, 0.06 }, { -0.44, 0.15, -0.485 }, "metal"),
		b("hips", { 0.98, 0.72, 0.64 }, { 0, -0.12, 0 }, "secondary", -0.1),
		wedge("hips", { 0.98, 0.68, 0.24 }, { 0, -0.12, -0.42 }, "secondary", 0.02, "cima z+"),
		wedge("hips", { 0.98, 0.68, 0.24 }, { 0, -0.12, 0.42 }, "secondary", -0.18, "cima z-"),
		b("hips", { 1.42, 0.1, 1.08 }, { 0, -0.5, 0 }, "primary"),
		b("hips", { 1.45, 0.06, 1.11 }, { 0, -0.43, 0 }, "metal"),
	},
	both({
		wedge("hips", { 0.24, 0.68, 0.62 }, { 0.6, -0.12, 0 }, "secondary", -0.04, "cima x-"),
		b("hips", { 0.06, 0.6, 0.06 }, { 0.16, -0.14, -0.46 }, "secondary", -0.35, { 19, 0, 0 }),
		b("hips", { 0.06, 0.6, 0.06 }, { 0.36, -0.14, -0.46 }, "secondary", -0.35, { 19, 0, 0 }),
	})
)
local FINE_LUVAS = both({
	b("foreR", { 0.38, 0.42, 0.4 }, { 0, -0.52, 0 }, "secondary"),
	b("foreR", { 0.46, 0.13, 0.48 }, { 0, -0.28, 0 }, "primary"),
	b("foreR", { 0.4, 0.06, 0.42 }, { 0, -0.62, 0 }, "metal"),
	b("foreR", { 0.25, 0.24, 0.39 }, { 0.02, -0.82, 0 }, "leather"),
	b("foreR", { 0.27, 0.05, 0.41 }, { 0.02, -0.93, 0 }, "leather", -0.25),
})
local FINE_BOTAS = both({
	b("shinR", { 0.46, 0.9, 0.5 }, { 0, -0.92, 0 }, "primary"),
	b("shinR", { 0.56, 0.2, 0.6 }, { 0, -0.42, 0 }, "secondary"),
	b("shinR", { 0.6, 0.06, 0.64 }, { 0, -0.33, 0 }, "metal"),
	b("shinR", { 0.28, 0.06, 0.06 }, { 0, -0.8, -0.265 }, "leather", nil, { 0, 0, 17 }),
	b("shinR", { 0.28, 0.06, 0.06 }, { 0, -0.92, -0.265 }, "leather", nil, { 0, 0, -17 }),
	b("shinR", { 0.28, 0.06, 0.06 }, { 0, -1.04, -0.265 }, "leather", nil, { 0, 0, 17 }),
	b("shinR", { 0.5, 0.11, 0.54 }, { 0, -1.24, 0 }, "leather"),
	b("shinR", { 0.15, 0.15, 0.06 }, { 0, -1.24, -0.29 }, "metal"),
	b("shinR", { 0.48, 0.32, 0.58 }, { 0, -1.46, 0 }, "primary"),
	b("shinR", { 0.48, 0.14, 0.36 }, { 0, -1.56, -0.46 }, "secondary"),
	wedge("shinR", { 0.48, 0.2, 0.36 }, { 0, -1.4, -0.46 }, "secondary", 0.1, "cima z+"),
	b("shinR", { 0.52, 0.09, 0.98 }, { 0, -1.67, -0.17 }, "sole"),
	b("shinR", { 0.5, 0.1, 0.3 }, { 0, -1.74, 0.16 }, "sole", -0.2),
})
local FINE_CAPA = {
	b("torso", { 0.94, 0.24, 0.82 }, { 0, 1.84, 0 }, "accent"),
	b("torso", { 0.8, 0.14, 0.7 }, { 0, 1.99, 0 }, "accent", 0.18),
	b("torso", { 0.26, 0.24, 0.16 }, { 0.3, 1.78, -0.38 }, "accent", -0.15, { 0, 0, 12 }),
	wedge("cape", { 0.34, 1.5, 0.1 }, { -0.24, -0.75, 0.12 }, "accent", -0.06, "baixo x-", -6, 8),
	wedge("cape", { 0.3, 1.15, 0.1 }, { 0.1, -0.6, 0.16 }, "accent", -0.2, "baixo x+", 5, 10),
}
-- Guardiã: placas com bordas em ponta, asas no diadema e capa longa
local GUARD_ELMO = join(
	{
		b("head", { 1.8, 0.14, 1.7 }, { 0, 1.47, 0.08 }, "metal"),
		b("head", { 1.56, 0.14, 0.07 }, { 0, 1.47, -0.885 }, "metal"),
		-- crista central em ponta, com a pedra
		b("head", { 0.3, 0.3, 0.08 }, { 0, 1.5, -0.95 }, "metal", -0.15, { 0, 0, 45 }),
		b("head", { 0.2, 0.2, 0.1 }, { 0, 1.5, -0.98 }, "accent", 0.1, { 0, 0, 45 }),
		b("hair", { 0.3, 0.3, 0.26 }, { 0, 0.12, 0.42 }, "metal"),
		b("hair", { 0.16, 0.16, 0.3 }, { 0, 0.12, 0.44 }, "accent", nil, { 0, 0, 45 }),
	},
	both({
		wedge("head", { 0.13, 0.56, 0.08 }, { 0.065, 1.86, -0.93 }, "metal", 0.1, "cima x-"),
		wedge("head", { 0.12, 0.34, 0.07 }, { 0.3, 1.7, -0.92 }, "metal", nil, "cima x-", -12),
		-- asas: três penas de cada lado, abrindo para trás
		b("head", { 0.12, 0.3, 0.3 }, { 0.95, 1.47, 0.02 }, "metal", -0.1, { 45, 0, 0 }),
		wedge("head", { 0.09, 1.2, 0.32 }, { 1, 1.98, 0.3 }, "metal", 0.1, "cima z+", -10, 28),
		wedge(
			"head",
			{ 0.08, 0.98, 0.28 },
			{ 1.03, 1.78, 0.5 },
			"primary",
			nil,
			"cima z+",
			-10,
			48
		),
		wedge(
			"head",
			{ 0.08, 0.72, 0.24 },
			{ 1.02, 1.56, 0.54 },
			"accent",
			nil,
			"cima z+",
			-10,
			68
		),
	})
)
local GUARD_PEITO = join(
	{
		b("torso", { 1.12, 0.82, 0.68 }, { 0, 1.38, 0 }, "primary"),
		-- peitoral de duas faces com friso
		b("torso", { 1.16, 0.09, 0.74 }, { 0, 1.02, 0 }, "metal"),
		b("torso", { 0.09, 0.72, 0.1 }, { 0, 1.4, -0.36 }, "metal"),
		b("torso", { 0.3, 0.3, 0.09 }, { 0, 1.52, -0.39 }, "metal", -0.15, { 0, 0, 45 }),
		b("torso", { 0.2, 0.2, 0.1 }, { 0, 1.52, -0.42 }, "accent", 0.15, { 0, 0, 45 }),
		b("torso", { 0.8, 0.52, 0.54 }, { 0, 0.72, 0 }, "secondary", -0.05),
		b("torso", { 0.84, 0.07, 0.58 }, { 0, 0.86, 0 }, "metal"),
		b("torso", { 0.82, 0.07, 0.56 }, { 0, 0.68, 0 }, "metal"),
		-- gola alta
		b("torso", { 0.72, 0.2, 0.66 }, { 0, 1.88, 0.02 }, "metal"),
		b("torso", { 0.78, 0.07, 0.72 }, { 0, 1.98, 0.02 }, "secondary"),
	},
	both({
		wedge("torso", { 0.42, 0.42, 0.08 }, { 0.27, 1.22, -0.36 }, "primary", 0.12, "baixo x-"),
		wedge("torso", { 0.5, 0.26, 0.08 }, { 0.3, 1.7, -0.36 }, "metal", nil, "baixo x+"),
		-- ombreira: duas placas sobrepostas com a ponta para fora
		b("armR", { 0.62, 0.34, 0.76 }, { 0.12, 0.16, 0 }, "metal", nil, { 0, 0, -14 }),
		wedge("armR", { 0.34, 0.34, 0.74 }, { 0.56, 0.05, 0 }, "metal", 0.12, "cima x-", -14),
		b("armR", { 0.66, 0.08, 0.8 }, { 0.12, 0, 0 }, "secondary", nil, { 0, 0, -14 }),
		b("armR", { 0.54, 0.3, 0.64 }, { 0.1, -0.16, 0 }, "primary", nil, { 0, 0, -8 }),
		wedge("armR", { 0.22, 0.3, 0.62 }, { 0.46, -0.21, 0 }, "primary", 0.08, "cima x-", -8),
		b("armR", { 0.2, 0.2, 0.08 }, { 0.2, 0.17, -0.4 }, "accent", nil, { 0, 0, 45 }),
		wedge("armR", { 0.12, 0.62, 0.3 }, { 0.42, 0.52, 0.1 }, "metal", 0.15, "cima z+", -24, 20),
		b("armR", { 0.4, 0.5, 0.42 }, { 0, -0.5, 0 }, "primary", -0.12),
		b("armR", { 0.44, 0.08, 0.46 }, { 0, -0.7, 0 }, "metal"),
	})
)
local GUARD_CALCA = join(
	{
		b("hips", { 1.06, 0.2, 0.7 }, { 0, 0.28, 0 }, "metal"),
		b("hips", { 0.34, 0.34, 0.1 }, { 0, 0.26, -0.37 }, "metal", -0.15, { 0, 0, 45 }),
		b("hips", { 0.2, 0.2, 0.12 }, { 0, 0.26, -0.4 }, "accent", 0.1, { 0, 0, 45 }),
		b("hips", { 0.98, 0.5, 0.64 }, { 0, 0, 0 }, "secondary", -0.2),
		-- faixa da frente terminando em ponta
		b("hips", { 0.42, 0.72, 0.08 }, { 0, -0.2, -0.4 }, "secondary", nil, { 8, 0, 0 }),
		b("hips", { 1.02, 0.9, 0.1 }, { 0, -0.32, 0.38 }, "secondary", -0.18, { -12, 0, 0 }),
		b("hips", { 1.06, 0.08, 0.12 }, { 0, -0.76, 0.48 }, "metal", nil, { -12, 0, 0 }),
	},
	both({
		wedge(
			"hips",
			{ 0.21, 0.42, 0.08 },
			{ 0.105, -0.76, -0.48 },
			"secondary",
			nil,
			"baixo x-",
			0,
			8
		),
		b("hips", { 0.06, 0.72, 0.1 }, { 0.2, -0.2, -0.41 }, "metal", nil, { 8, 0, 0 }),
		-- placas dos lados, em duas camadas
		b("hips", { 0.3, 0.44, 0.74 }, { 0.5, -0.04, 0 }, "metal", nil, { 0, 0, 12 }),
		wedge("hips", { 0.12, 0.7, 0.7 }, { 0.68, -0.42, 0 }, "primary", nil, "baixo z+", 12),
		b("hips", { 0.34, 0.07, 0.78 }, { 0.54, -0.25, 0 }, "secondary", nil, { 0, 0, 12 }),
	})
)
local GUARD_LUVAS = both({
	b("foreR", { 0.42, 0.5, 0.44 }, { 0, -0.46, 0 }, "metal"),
	wedge("foreR", { 0.18, 0.46, 0.44 }, { 0.28, -0.3, 0 }, "metal", 0.15, "cima x-"),
	b("foreR", { 0.46, 0.08, 0.48 }, { 0, -0.22, 0 }, "secondary"),
	b("foreR", { 0.44, 0.06, 0.46 }, { 0, -0.66, 0 }, "secondary"),
	b("foreR", { 0.18, 0.18, 0.06 }, { 0, -0.44, -0.24 }, "accent", nil, { 0, 0, 45 }),
	b("foreR", { 0.34, 0.22, 0.4 }, { 0, -0.82, 0 }, "metal", -0.2),
	b("foreR", { 0.3, 0.22, 0.11 }, { 0, -1.01, -0.12 }, "leather"),
	b("foreR", { 0.3, 0.22, 0.11 }, { 0, -1.015, 0 }, "leather", -0.15),
	b("foreR", { 0.3, 0.21, 0.11 }, { 0, -1.005, 0.12 }, "leather"),
	b("foreR", { 0.14, 0.24, 0.13 }, { -0.16, -0.84, -0.23 }, "leather"),
})
local GUARD_BOTAS = both({
	b("shinR", { 0.48, 0.86, 0.52 }, { 0, -0.86, 0 }, "primary"),
	b("shinR", { 0.3, 0.86, 0.1 }, { 0, -0.86, -0.28 }, "metal"),
	b("shinR", { 0.56, 0.16, 0.6 }, { 0, -0.42, 0 }, "metal"),
	-- joelheira com asa
	b("shinR", { 0.34, 0.34, 0.12 }, { 0, -0.2, -0.28 }, "metal", nil, { 0, 0, 45 }),
	b("shinR", { 0.18, 0.18, 0.13 }, { 0, -0.2, -0.31 }, "accent", 0.1, { 0, 0, 45 }),
	wedge("shinR", { 0.08, 0.56, 0.24 }, { 0.32, -0.28, 0.1 }, "metal", 0.15, "cima z+", -10, 26),
	b("shinR", { 0.54, 0.08, 0.58 }, { 0, -1.02, 0 }, "secondary"),
	b("shinR", { 0.54, 0.12, 0.58 }, { 0, -1.28, 0 }, "metal"),
	b("shinR", { 0.48, 0.3, 0.58 }, { 0, -1.47, 0 }, "primary"),
	b("shinR", { 0.48, 0.14, 0.4 }, { 0, -1.56, -0.48 }, "metal"),
	wedge("shinR", { 0.48, 0.24, 0.4 }, { 0, -1.38, -0.48 }, "metal", 0.12, "cima z+"),
	b("shinR", { 0.52, 0.09, 1 }, { 0, -1.67, -0.18 }, "sole"),
	b("shinR", { 0.5, 0.1, 0.3 }, { 0, -1.74, 0.16 }, "sole", -0.2),
})
local GUARD_CAPA = join(
	{
		b("cape", { 1.24, 1.5, 0.1 }, { 0, -0.7, 0.06 }, "secondary"),
		b("cape", { 0.09, 1.5, 0.12 }, { 0, -0.7, 0.1 }, "secondary", -0.3),
		b("cape", { 1.46, 0.9, 0.1 }, { 0, -1.8, 0.1 }, "secondary", -0.1),
		b("cape", { 1.3, 0.12, 0.14 }, { 0, 0.02, 0.05 }, "metal"),
	},
	both({
		-- barra em bicos
		wedge("cape", { 0.38, 0.62, 0.1 }, { 0.54, -2.54, 0.1 }, "secondary", -0.1, "baixo x+"),
		wedge("cape", { 0.36, 0.46, 0.1 }, { 0.18, -2.46, 0.1 }, "secondary", -0.16, "baixo x-"),
		b("cape", { 0.07, 2.2, 0.13 }, { 0.64, -1.14, 0.09 }, "metal", nil, { 0, 0, 3 }),
		b("cape", { 0.24, 0.24, 0.12 }, { 0.52, 0.02, 0 }, "accent", nil, { 0, 0, 45 }),
	})
)
-- lâminas do arco: saem da curva apontando para fora
local GUARD_BLADES: { Block } = {
	wedge("bow", { 0.12, 0.62, 1.25 }, { 0, -0.2, -1.4 }, "metal", 0.2, "baixo z+", 0, 14),
	wedge("bow", { 0.12, 0.62, 1.25 }, { 0, -0.2, 1.4 }, "metal", 0.2, "baixo z-", 0, -14),
	b("bow", { 0.36, 0.46, 0.9 }, { 0, 0, 0 }, "secondary", -0.35),
	b("bow", { 0.4, 0.52, 0.12 }, { 0, 0, -0.46 }, "metal"),
	b("bow", { 0.4, 0.52, 0.12 }, { 0, 0, 0.46 }, "metal"),
	b("bow", { 0.42, 0.34, 0.34 }, { 0, -0.24, 0 }, "accent", 0.1, { 45, 0, 0 }),
}

-- Corpo de malha. `parts` só dá as medidas; a forma está aqui: caixa torácica que
-- afina na cintura, quadril, músculos em volta dos ossos e um miolo girado em cada
-- dobra, para cotovelo e joelho não abrirem buraco.
-- Marca da bênção, no dorso da mão que puxa a corda: uma nota de luz. Fica apagada
-- como tatuagem e acende quando a corda vibra.
local function blessing(face: string?, paint: string, shade: number, lift: number): { Block }
	local list = {
		b("foreR", { 0.05, 0.13, 0.13 }, { lift, -0.88, 0.05 }, paint, shade, { 45, 0, 0 }),
		b("foreR", { 0.05, 0.26, 0.035 }, { lift, -0.74, -0.03 }, paint, shade),
		b("foreR", { 0.05, 0.05, 0.12 }, { lift, -0.63, 0.02 }, paint, shade, { -24, 0, 0 }),
	}
	for _, item in list do
		item.face = face
		item.glow = face ~= nil
	end
	return list
end

-- Orelhas: são da ficha, não do corpo, porque nem todo personagem é elfo.
local EARS: { [string]: { Block } } = {
	-- comprida e pontuda, saindo entre a mecha do rosto e o cabelo do lado
	elfo = both({
		b("head", { 0.16, 0.3, 0.26 }, { 0.88, 0.66, -0.16 }, "skin", 0.03, { 18, 0, -8 }),
		wedge("head", { 0.13, 1.02, 0.32 }, { 1.08, 0.92, 0.2 }, "skin", 0.05, "cima z+", -30, 54),
		wedge("head", { 0.06, 0.66, 0.16 }, { 1.13, 0.85, 0.1 }, "blush", 0.1, "cima z+", -30, 54),
		wedge("head", { 0.13, 0.2, 0.2 }, { 0.87, 0.46, -0.16 }, "skin", -0.06, "baixo z-"),
	}),
}

local BODY = join(
	blessing(nil, "accent", -0.1, 0.15),
	blessing("eco", "accent", 0.55, 0.19),
	{
		-- pescoço e gola alta
		b("torso", { 0.3, 0.44, 0.3 }, { 0, 1.92, 0.03 }, "skin", -0.12),
		b("torso", { 0.44, 0.15, 0.44 }, { 0, 1.79, 0.02 }, "suit", 0.06),
		b("torso", { 0.46, 0.045, 0.46 }, { 0, 1.87, 0.02 }, "accent", -0.25),
		-- tronco
		b("torso", { 0.74, 0.9, 0.5 }, { 0, 1.3, 0 }, "suit"),
		wedge("torso", { 0.74, 0.34, 0.08 }, { 0, 1.52, -0.285 }, "suit", 0.09, "cima z+"),
		wedge("torso", { 0.74, 0.3, 0.08 }, { 0, 1.2, -0.285 }, "suit", 0.02, "baixo z+"),
		b("torso", { 0.62, 0.62, 0.42 }, { 0, 0.66, 0 }, "suit", -0.06),
		b("torso", { 0.6, 0.4, 0.4 }, { 0, 0.24, 0 }, "suit", -0.1),
		-- fecho da gola à cintura
		b("torso", { 0.035, 0.98, 0.04 }, { 0, 0.72, -0.215 }, "suit", -0.4),
		b("torso", { 0.07, 0.1, 0.05 }, { 0, 1.71, -0.265 }, "accent", 0.1),
		-- costas
		b("torso", { 0.05, 1.1, 0.04 }, { 0, 1.16, 0.255 }, "suit", -0.3),
		-- quadril
		b("hips", { 0.8, 0.44, 0.52 }, { 0, 0.02, 0 }, "suit", -0.04),
		b("hips", { 0.74, 0.07, 0.5 }, { 0, 0.25, 0 }, "accent", -0.4),
		wedge("hips", { 0.76, 0.34, 0.12 }, { 0, 0.02, 0.31 }, "suit", -0.14, "cima z-"),
	},
	both({
		-- ombro descendo do pescoço; lado do tronco largo em cima, fino embaixo
		wedge("torso", { 0.34, 0.16, 0.4 }, { 0.33, 1.8, 0.01 }, "suit", 0.05, "cima x-"),
		b("torso", { 0.16, 0.44, 0.48 }, { 0.44, 1.5, 0 }, "suit", -0.05),
		wedge("torso", { 0.16, 0.52, 0.46 }, { 0.44, 1.02, 0 }, "suit", -0.12, "baixo x-"),
		wedge("torso", { 0.07, 0.4, 0.38 }, { 0.335, 0.52, 0 }, "suit", -0.14, "cima x-"),
		-- costura lateral, do braço à cintura
		b("torso", { 0.035, 0.62, 0.04 }, { 0.3, 1.02, -0.245 }, "accent", -0.35, { 0, 0, -9 }),
		wedge("hips", { 0.12, 0.44, 0.5 }, { 0.46, 0.04, 0 }, "suit", -0.1, "cima x-"),
		-- braço: manga curta com friso, músculo, cotovelo
		b("armR", { 0.36, 0.3, 0.38 }, { 0, -0.02, 0 }, "suit", 0.04),
		wedge("armR", { 0.2, 0.12, 0.36 }, { 0.08, 0.19, 0 }, "suit", 0.1, "cima x-"),
		b("armR", { 0.34, 0.2, 0.36 }, { 0, -0.24, 0 }, "suit", -0.04),
		b("armR", { 0.36, 0.045, 0.38 }, { 0, -0.35, 0 }, "accent", -0.25),
		b("armR", { 0.29, 0.46, 0.31 }, { 0, -0.58, 0 }, "skin"),
		b("foreR", { 0.255, 0.2, 0.2 }, { 0, 0, 0 }, "skin", -0.07, { 45, 0, 0 }),
		b("foreR", { 0.27, 0.36, 0.29 }, { 0, -0.24, 0 }, "skin"),
		b("foreR", { 0.225, 0.36, 0.24 }, { 0, -0.56, 0 }, "skin", -0.03),
		-- mão fechada em volta do arco: palma, quatro dedos em duas partes, polegar
		b("foreR", { 0.17, 0.27, 0.34 }, { 0.03, -0.83, 0 }, "skin", 0.05),
		b("foreR", { 0.12, 0.13, 0.075 }, { 0.06, -1, -0.125 }, "skin"),
		b("foreR", { 0.12, 0.15, 0.075 }, { 0.06, -1.01, -0.042 }, "skin", 0.04),
		b("foreR", { 0.12, 0.14, 0.075 }, { 0.06, -1.005, 0.042 }, "skin"),
		b("foreR", { 0.12, 0.11, 0.07 }, { 0.06, -0.99, 0.122 }, "skin", 0.04),
		b("foreR", { 0.15, 0.08, 0.075 }, { -0.04, -1.04, -0.125 }, "skin", -0.08),
		b("foreR", { 0.15, 0.08, 0.075 }, { -0.04, -1.055, -0.042 }, "skin", -0.05),
		b("foreR", { 0.15, 0.08, 0.075 }, { -0.04, -1.05, 0.042 }, "skin", -0.08),
		b("foreR", { 0.14, 0.075, 0.07 }, { -0.04, -1.02, 0.122 }, "skin", -0.05),
		b("foreR", { 0.11, 0.22, 0.11 }, { -0.06, -0.87, -0.2 }, "skin", 0.02, { 24, 0, 16 }),
		-- coxa: cheia em cima, com friso por fora
		b("legR", { 0.44, 0.62, 0.48 }, { 0, -0.28, 0 }, "suit"),
		b("legR", { 0.38, 0.62, 0.42 }, { 0, -0.86, 0 }, "suit", -0.03),
		wedge("legR", { 0.07, 1.1, 0.42 }, { 0.225, -0.75, 0 }, "suit", -0.12, "baixo x-"),
		b("legR", { 0.36, 0.46, 0.38 }, { 0, -1.36, 0 }, "suit", -0.05),
		b("legR", { 0.035, 1.3, 0.05 }, { 0.215, -0.8, -0.12 }, "accent", -0.35, { 0, 0, -3 }),
		-- joelho e canela, com a panturrilha atrás
		b("shinR", { 0.345, 0.27, 0.27 }, { 0, 0, 0 }, "suit", -0.12, { 45, 0, 0 }),
		b("shinR", { 0.24, 0.26, 0.08 }, { 0, -0.02, -0.19 }, "suit", 0.12),
		b("shinR", { 0.34, 0.6, 0.34 }, { 0, -0.36, 0 }, "suit"),
		wedge("shinR", { 0.3, 0.26, 0.11 }, { 0, -0.26, 0.215 }, "suit", -0.06, "cima z-"),
		wedge("shinR", { 0.3, 0.52, 0.11 }, { 0, -0.65, 0.215 }, "suit", -0.14, "baixo z-"),
		b("shinR", { 0.28, 0.72, 0.3 }, { 0, -0.98, 0 }, "suit", -0.05),
		-- sapatilha: cano, calcanhar, peito do pé, ponta e sola
		b("shinR", { 0.32, 0.05, 0.34 }, { 0, -1.3, 0 }, "accent", -0.25),
		b("shinR", { 0.31, 0.3, 0.36 }, { 0, -1.46, 0.02 }, "suit", -0.3),
		b("shinR", { 0.34, 0.16, 0.44 }, { 0, -1.62, 0.04 }, "suit", -0.3),
		wedge("shinR", { 0.32, 0.26, 0.36 }, { 0, -1.55, -0.34 }, "suit", -0.22, "cima z+"),
		b("shinR", { 0.35, 0.09, 0.32 }, { 0, -1.65, -0.4 }, "suit", -0.3),
		b("shinR", { 0.37, 0.07, 0.86 }, { 0, -1.715, -0.15 }, "accent", -0.55),
	})
)

-- Arco: uma linha de pontos { y, z } da mão até a ponta. `side`: -1 só em cima, 1 só
-- embaixo; sem isto, igual nos dois.
local function limbs(
	points: { Vec },
	thick: Vec,
	paint: string,
	shade: number?,
	side: number?
): { Block }
	local sides: { number } = if side then { side } else { 1, -1 }
	local out: { Block } = {}
	for i = 1, #points - 1 do
		local from, to = points[i], points[i + 1]
		local dy, dz = to[1] - from[1], to[2] - from[2]
		local long = math.sqrt(dy * dy + dz * dz) + 0.08
		local deep = thick[2] * (1 - 0.12 * (i - 1)) -- afina até a ponta
		for _, s in sides do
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

-- Peças que fazem do arco uma harpa: voluta em cima, gancho embaixo e cravelhas.
local function harp(tip: Vec, paint: string): { Block }
	local y, z = tip[1], tip[2]
	return join(
		limbs({
			{ y, z },
			{ y + 0.02, z + 0.34 },
			{ y - 0.24, z + 0.58 },
			{ y - 0.56, z + 0.5 },
			{ y - 0.62, z + 0.2 },
			{ y - 0.4, z + 0.12 },
		}, { 0.3, 0.27, 0 }, paint, nil, -1),
		limbs({
			{ y, z },
			{ y + 0.04, z + 0.28 },
			{ y - 0.16, z + 0.46 },
			{ y - 0.38, z + 0.36 },
		}, { 0.28, 0.25, 0 }, paint, nil, 1)
	)
end

-- Três cordas paralelas, cada vez mais curtas para dentro.
local function strings(y: number, z: number): { Cord }
	return {
		{ top = { 0, y, -z }, bottom = { 0, y, z }, give = 1 },
		{ top = { 0, y - 0.32, -z + 0.42 }, bottom = { 0, y - 0.32, z - 0.42 }, give = 0.62 },
		{ top = { 0, y - 0.62, -z + 0.84 }, bottom = { 0, y - 0.62, z - 0.84 }, give = 0.3 },
	}
end

local CHARACTERS: { [string]: Character } = {
	lia = {
		name = "Lia",
		body = "feminino",
		hair = "rabo",
		hairColor = "22849A",
		eyes = "1C5A70",
		eyesLight = "46CBDA",
		skin = "FFDAB6",
		ears = "elfo",
		details = {},
		palette = { primary = "FAF8F4", secondary = "FF8A28", accent = "2FB4C2" },
		set = "aprendiz",
	},
}

-- ------------------------------------------------------------------- peças

local PIECES: { [string]: Piece } = {
	-- Aprendiz: leve, pano e couro
	aprendiz_elmo = {
		name = "Faixa de Aprendiz",
		slot = "elmo",
		slim = FINE_ELMO,
	},
	aprendiz_peito = {
		name = "Colete de Aprendiz",
		slot = "peito",
		slim = FINE_PEITO,
	},
	aprendiz_calca = {
		name = "Saia de Aprendiz",
		slot = "calca",
		slim = FINE_CALCA,
	},
	aprendiz_luvas = {
		name = "Luvas de Aprendiz",
		slot = "luvas",
		slim = FINE_LUVAS,
	},
	aprendiz_botas = {
		name = "Botas de Aprendiz",
		slot = "botas",
		slim = FINE_BOTAS,
	},
	aprendiz_capa = {
		name = "Cachecol de Aprendiz",
		slot = "capa",
		slim = FINE_CAPA,
	},
	aprendiz_arma = {
		name = "Arco de Aprendiz",
		slot = "arma",
		-- ela não carrega flechas: a corda vibra e a flecha nasce (docs/HISTORIA.md)
		slim = join(
			limbs(
				{ { 0, 0.4 }, { 0.12, 1 }, { 0.5, 1.75 }, { 1.12, 2.4 } },
				{ 0.26, 0.38, 0 },
				"secondary"
			),
			-- friso claro na face de dentro
			limbs({ { 0.2, 0.6 }, { 0.34, 1.05 }, { 0.68, 1.68 } }, { 0.12, 0.1, 0 }, "metal"),
			harp({ 1.12, 2.4 }, "metal"),
			{
				b("bow", { 0.32, 0.42, 0.9 }, { 0, 0, 0 }, "accent", -0.4),
				b("bow", { 0.34, 0.46, 0.14 }, { 0, 0, -0.45 }, "metal"),
				b("bow", { 0.34, 0.46, 0.14 }, { 0, 0, 0.45 }, "metal"),
				-- cravelhas de afinar
				b("bow", { 0.5, 0.13, 0.13 }, { 0, 0.98, -2.24 }, "metal", 0.2),
				b("bow", { 0.5, 0.13, 0.13 }, { 0, 0.7, -1.94 }, "metal", 0.2),
				b("bow", { 0.5, 0.13, 0.13 }, { 0, 0.45, -1.6 }, "metal", 0.2),
			}
		),
		strings = strings(1.2, 2.5),
	},

	-- Guardiã: placas largas, diadema com asas, capa comprida e arco de lâminas
	guardia_elmo = {
		name = "Diadema da Guardiã",
		slot = "elmo",
		slim = GUARD_ELMO,
	},
	guardia_peito = {
		name = "Couraça da Guardiã",
		slot = "peito",
		slim = GUARD_PEITO,
	},
	guardia_calca = {
		name = "Saiote da Guardiã",
		slot = "calca",
		slim = GUARD_CALCA,
	},
	guardia_luvas = {
		name = "Manoplas da Guardiã",
		slot = "luvas",
		slim = GUARD_LUVAS,
	},
	guardia_botas = {
		name = "Grevas da Guardiã",
		slot = "botas",
		slim = GUARD_BOTAS,
	},
	guardia_capa = {
		name = "Manto da Guardiã",
		slot = "capa",
		slim = GUARD_CAPA,
	},
	guardia_arma = {
		name = "Arco da Guardiã",
		slot = "arma",
		slim = join(
			limbs(
				{ { 0, 0.45 }, { 0.1, 1.15 }, { 0.5, 2 }, { 1.05, 2.6 } },
				{ 0.28, 0.5, 0 },
				"metal"
			),
			harp({ 1.05, 2.6 }, "primary"),
			GUARD_BLADES,
			{
				b("bow", { 0.52, 0.14, 0.14 }, { 0, 0.94, -2.44 }, "accent", 0.15),
				b("bow", { 0.52, 0.14, 0.14 }, { 0, 0.7, -2.14 }, "accent", 0.15),
				b("bow", { 0.52, 0.14, 0.14 }, { 0, 0.46, -1.8 }, "accent", 0.15),
			}
		),
		strings = strings(1.15, 2.7),
	},

	-- Acessórios
	asas_folha = {
		name = "Asas de Folha",
		slot = "costas",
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
	SLIM_JOINTS = skeleton(FITTED), -- juntas em que as peças foram desenhadas
	BODIES = BODIES,
	FITTED = FITTED,
	BODY = BODY,
	EARS = EARS,
	FACE = FACE,
	EXPRESSIONS = EXPRESSIONS,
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

-- Juntas do corpo de quem veste mais as do cabelo, na ordem de montar.
function Outfits.joints(outfit: Outfit): { Joint }
	local body = BODIES[CHARACTERS[outfit.character].body]
	local out = skeleton(body)
	local k = body.parts.head.size[1] / FITTED.parts.head.size[1]
	for _, strand in HAIRS[Outfits.hair(outfit)].chains do
		local parent = strand.parent
		for _, link in strand.links do
			table.insert(out, {
				name = link.name,
				parent = parent,
				at = { link.at[1] * k, link.at[2] * k, link.at[3] * k },
			})
			parent = link.name
		end
	end
	return out
end

-- As mechas que balançam no penteado que aparece.
function Outfits.chains(outfit: Outfit): { Chain }
	return HAIRS[Outfits.hair(outfit)].chains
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

-- As cordas do arco que aparece; nenhuma sem arma.
function Outfits.strings(outfit: Outfit): { Cord }
	local id = Outfits.piece(outfit, "arma")
	return if id then PIECES[id].strings or {} else {}
end

-- Quanto uma roupa estica, em cada eixo, para cobrir esta parte do corpo.
local FOLLOWS: { [string]: string } = { cape = "torso", hair = "head" }
for _, hair in HAIRS do
	for _, strand in hair.chains do
		for _, link in strand.links do
			FOLLOWS[link.name] = "head"
		end
	end
end
function Outfits.fit(body: string, joint: string): Vec
	local part = FOLLOWS[joint] or joint
	local from, to = FITTED.parts[part], BODIES[body].parts[part]
	if not from or not to then
		return { 1, 1, 1 } -- o arco tem tamanho próprio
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
	local function add(joint: string, part: Part, turn: Vec, color: Vec, from: Block?)
		table.insert(out, {
			joint = joint,
			-- 0,05 é o menor lado que o Roblox aceita
			size = {
				math.max(0.05, part.size[1]),
				math.max(0.05, part.size[2]),
				math.max(0.05, part.size[3]),
			},
			at = part.at,
			turn = turn,
			color = color,
			shape = if from then from.shape else nil,
			face = if from then from.face else nil,
			glow = if from then from.glow else nil,
		})
	end

	local still = { 0, 0, 0 }
	add("head", BODIES[sheet.body].parts.head, still, Outfits.color(sheet, "skin"))

	-- debaixo da roupa há sempre a malha: tirar uma peça nunca despe ninguém
	local lists: { { Block } } = { BODY, FACE, sheet.details, HAIRS[Outfits.hair(outfit)].blocks }
	if sheet.ears then
		table.insert(lists, EARS[sheet.ears])
	end
	for _, id in Outfits.resolve(outfit) do
		table.insert(lists, PIECES[id].slim)
	end
	for _, list in lists do
		for _, block in list do
			local k = Outfits.fit(sheet.body, block.joint)
			local size, at = block.size, block.at
			add(block.joint, {
				size = { size[1] * k[1], size[2] * k[2], size[3] * k[3] },
				at = { at[1] * k[1], at[2] * k[2], at[3] * k[3] },
			}, block.turn or still, Outfits.color(sheet, block.paint, block.shade), block)
		end
	end
	return out
end

return Outfits
