--!strict
-- Desenho das 5 salas da masmorra. Cada uma tem uma silhueta própria, para ser
-- reconhecida de relance: 1 bétulas, sol e cachoeira · 2 cogumelos gigantes ·
-- 3 copas douradas sobre as nuvens · 4 caverna de raízes e cristais · 5 ruínas.
-- Como as camadas andam e mudam de cor está em World.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Scenery = require("./Scenery")
local Stage = require(ReplicatedStorage.Shared.Stage)

type Art = Scenery.Art
type Theme = Scenery.Theme
type Pen = Scenery.Pen

local rgb = Color3.fromRGB
local vary, pen = Scenery.vary, Scenery.pen

local THEMES: { Theme } = {
	{ -- Entrada da Mata: manhã de sol
		haze = rgb(160, 206, 214),
		sky = rgb(88, 158, 214),
		grass = rgb(112, 192, 74),
		sprig = rgb(172, 226, 88),
		dirt = rgb(120, 86, 60),
		leaf = rgb(74, 158, 82),
		wood = rgb(116, 86, 70),
		pale = rgb(230, 224, 206),
		stone = rgb(146, 156, 166),
		water = rgb(190, 236, 248),
		glow = rgb(255, 220, 120),
		sun = rgb(255, 238, 170),
		mote = rgb(196, 224, 120),
		disc = Vector3.new(-14, 19, 7),
		drift = Vector3.new(-1.6, -1.3, 1),
		beams = 1,
	},
	{ -- Clareira dos Cogumelos: lilás
		haze = rgb(178, 178, 222),
		sky = rgb(112, 122, 200),
		grass = rgb(96, 178, 124),
		sprig = rgb(150, 222, 160),
		dirt = rgb(98, 78, 92),
		leaf = rgb(92, 128, 164),
		wood = rgb(120, 98, 122),
		pale = rgb(226, 214, 226),
		stone = rgb(142, 138, 176),
		water = rgb(190, 214, 248),
		glow = rgb(236, 128, 156),
		sun = rgb(255, 214, 236),
		mote = rgb(240, 210, 236),
		disc = Vector3.new(13, 21, 5),
		drift = Vector3.new(0.3, 1.1, 0.8),
		beams = 0.6,
	},
	{ -- Galhos Altos: acima das nuvens
		haze = rgb(188, 214, 236),
		sky = rgb(78, 146, 220),
		grass = rgb(176, 190, 74),
		sprig = rgb(232, 218, 96),
		dirt = rgb(124, 94, 62),
		leaf = rgb(222, 174, 80),
		wood = rgb(138, 104, 76),
		pale = rgb(236, 224, 204),
		stone = rgb(150, 160, 178),
		water = rgb(200, 236, 250),
		glow = rgb(250, 188, 92),
		sun = rgb(255, 228, 150),
		mote = rgb(248, 212, 120),
		disc = Vector3.new(4, 25, 6),
		drift = Vector3.new(-4.5, -1.8, 1.6),
		beams = 1,
	},
	{ -- Raízes Profundas: escuro, com brilho azul
		haze = rgb(92, 112, 156),
		sky = rgb(48, 56, 98),
		grass = rgb(70, 144, 128),
		sprig = rgb(112, 206, 172),
		dirt = rgb(70, 60, 76),
		leaf = rgb(56, 98, 112),
		wood = rgb(96, 78, 92),
		pale = rgb(150, 150, 176),
		stone = rgb(86, 92, 124),
		water = rgb(120, 206, 230),
		glow = rgb(116, 222, 226),
		sun = rgb(140, 226, 240),
		mote = rgb(120, 206, 216),
		disc = Vector3.new(0, -12, 4),
		drift = Vector3.new(0.2, 0.35, 0.5),
		beams = 0.45,
	},
	{ -- Coração da Floresta: ruínas no fim da tarde
		haze = rgb(208, 174, 192),
		sky = rgb(120, 94, 164),
		grass = rgb(146, 166, 80),
		sprig = rgb(206, 206, 100),
		dirt = rgb(98, 72, 72),
		leaf = rgb(156, 96, 126),
		wood = rgb(110, 78, 92),
		pale = rgb(222, 200, 200),
		stone = rgb(172, 156, 168),
		water = rgb(236, 206, 220),
		glow = rgb(255, 206, 122),
		sun = rgb(255, 206, 140),
		mote = rgb(244, 184, 198),
		disc = Vector3.new(11, 17, 12),
		drift = Vector3.new(-1.2, -1, 1.4),
		beams = 0.9,
		paved = true,
	},
}

local WIDTH = Stage.WIDTH
local ROOMS = #Stage.rooms
local LENGTH = WIDTH * ROOMS
local MARGIN = 60 -- chão além das pontas, para telas muito largas

-- Sala nova em Stage.luau sem visual próprio repete os visuais daqui.
local function pick<T>(list: { T }, room: number): T
	return list[(room - 1) % #list + 1]
end

------------------------------------------------------------- fundo distante

local function land(p: Pen, kind: string, top: number)
	p.set(kind, 0.74, 0.3)
	p.box(0, top - 20, 150, 40)
end

local FAR: { () -> Art } = {
	function() -- montanhas, paredão com cachoeira e lago
		local p = pen()
		p.set("stone", 0.84)
		Scenery.peak(p, -34, 3, 46, 25, -0.08)
		Scenery.peak(p, 40, 3, 52, 20, 0.1)
		p.set("stone", 0.6, 0.1)
		p.box(6, 9, 15, 18)
		p.tri("◢", -5, 7.5, 7, 15)
		p.tri("◣", 17.5, 8.4, 8, 16.8)
		p.box(27, 5, 14, 9)
		p.set("leaf", 0.55, 0.2)
		p.box(1, 18.4, 7, 1.4)
		p.box(12, 17.6, 6, 1.4)
		p.set("water", 0, 0.3)
		p.box(6.5, 9.6, 4.4, 17.6)
		p.set("light", 0, 0.4)
		for i, x in { 5.2, 6.8, 8 } do
			local s = p.box(x, 16 - i, 0.5, 3.4)
			s.flow = 11
		end
		p.box(6.5, 4.4, 8.5, 1.6)
		p.set("leaf", 0.7, 0.2)
		Scenery.peak(p, -16, 2, 9, 13)
		Scenery.peak(p, -24, 2, 8, 10)
		land(p, "leaf", 4)
		return p.art
	end,
	function() -- chapéus enormes na névoa
		local p = pen()
		p.set("stone", 0.86)
		Scenery.peak(p, 4, 3, 70, 16)
		p.set("glow", 0.8, 0.1)
		Scenery.cap(p, -26, 18, 26, 7)
		Scenery.cap(p, 20, 23, 30, 8)
		p.set("light", 0.45)
		p.box(-26, 9, 4, 17)
		p.box(20, 11, 5, 23)
		land(p, "leaf", 5)
		return p.art
	end,
	function() -- mar de nuvens com picos
		local p = pen()
		p.set("stone", 0.72)
		Scenery.peak(p, -30, 0, 34, 23, 0.06)
		Scenery.peak(p, 2, 0, 28, 16, -0.1)
		Scenery.peak(p, 34, 0, 40, 27, 0.04)
		p.set("light", 0, 0.2)
		Scenery.peak(p, -27.9, 16, 10.4, 7, 0.06)
		Scenery.peak(p, 35.6, 18.2, 13, 8.8, 0.04)
		for i, x in { -42, -14, 14, 44 } do
			p.box(x, 5 + i % 2 * 1.6, 27, 4)
			p.box(x + 3, 8 + i % 2 * 1.6, 14, 3)
		end
		p.set("light", 0.35, 0.3)
		p.box(0, -16, 150, 40)
		return p.art
	end,
	function() -- salão da caverna
		local p = pen()
		p.set("stone", 0.62)
		for i, x in { -44, -26, -6, 16, 38 } do
			Scenery.fang(p, x, 34, 20, 12 + vary(i + 3) * 12)
		end
		p.set("glow", 0.66, 0.1)
		Scenery.peak(p, -16, 4, 5, 11, -0.2)
		Scenery.peak(p, -11, 4, 4, 7, 0.2)
		Scenery.peak(p, 27, 4, 6, 14, 0.15)
		p.set("water", 0.35, 0.1)
		p.box(8, 4.6, 30, 1)
		land(p, "stone", 4.4)
		return p.art
	end,
	function() -- castelo em ruínas contra a lua
		local p = pen()
		p.set("stone", 0.76)
		p.box(-20, 12, 8, 24)
		p.box(-2, 9, 28, 14)
		p.box(16, 14, 9, 28)
		p.box(34, 7, 7, 14)
		p.set("leaf", 0.7, 0.1)
		Scenery.peak(p, -20, 24, 11, 9)
		Scenery.peak(p, 34, 14, 10, 7)
		p.set("stone", 0.76)
		p.tri("◣", 16, 30, 9, 4)
		p.set("glow", 0.35, 0.2)
		p.box(-20, 16, 1.2, 2.4)
		p.box(16, 20, 1.2, 2.4)
		p.set("haze", 0, 0.2)
		p.box(-2, 6, 5, 9)
		land(p, "leaf", 4)
		return p.art
	end,
}

------------------------------------------------------------- camada do meio

local function floor(p: Pen, step: number, n: number, top: number, fade: number)
	p.set("leaf", fade, 0.2)
	p.box(0, top + vary(n + 90) * 1.6 - 15, step + 0.1, 30)
end

local MIDDLE_STEP, NEAR_STEP = 15, 20

local MIDDLE: { (number) -> Art } = {
	function(n) -- pinheiros
		local p = pen()
		local x, h = (vary(n + 5) - 0.5) * 6, 17 + vary(n + 23) * 9
		p.set("wood", 0.7)
		p.box(x, 4, 1.4, 8)
		p.set("leaf", 0.66 + n % 2 * 0.06)
		for i = 0, 2 do
			Scenery.peak(p, x, 4 + i * h * 0.24, 10.5 - i * 2.4, h * 0.42)
		end
		floor(p, MIDDLE_STEP, n, 2.4, 0.62)
		return p.art
	end,
	function(n) -- cogumelos
		local p = pen()
		local x, h = (vary(n + 5) - 0.5) * 6, 8 + vary(n + 23) * 10
		p.set("light", 0.6)
		p.box(x, h / 2, 1.7, h)
		p.box(x + 5, 2.5, 0.8, 5)
		p.set("glow", 0.66, 0.1)
		Scenery.cap(p, x, h, 9 + vary(n) * 4, 4)
		p.box(x + 5, 5, 4, 1.4)
		floor(p, MIDDLE_STEP, n, 2.4, 0.62)
		return p.art
	end,
	function(n) -- troncos sem fim, copas em alturas diferentes
		local p = pen()
		local x = (vary(n + 5) - 0.5) * 6
		p.set("wood", 0.72)
		p.box(x, 16, 2 + vary(n + 11), 60)
		p.set("leaf", 0.6, 0.1)
		Scenery.crown(p, x + 1, 13 + vary(n + 23) * 14, 11, 5)
		return p.art
	end,
	function(n) -- raízes do teto e cristais
		local p = pen()
		local x = (vary(n + 5) - 0.5) * 6
		p.set("wood", 0.56)
		Scenery.fang(p, x, 42, 5, 26 + vary(n + 23) * 8)
		Scenery.fang(p, x + 5, 42, 3, 18 + vary(n + 3) * 9)
		p.set("glow", 0.58, 0.1)
		Scenery.peak(p, x - 4, 1.5, 2.6, 5 + vary(n) * 4, 0.2)
		floor(p, MIDDLE_STEP, n, 2.2, 0.55)
		return p.art
	end,
	function(n) -- colunas quebradas
		local p = pen()
		local h = 8 + vary(n + 23) * 11
		p.set("stone", 0.58)
		p.box(0, h / 2, 2.6, h)
		if n % 2 == 0 then
			p.box(0, h, 4.6, 1.3)
			p.box(0, 2.6, 4, 1.4)
		else
			p.tri(if n % 4 == 1 then "◢" else "◣", 0, h + 0.9, 2.6, 1.8)
			Scenery.rock(p, 5, 2, 4, 2.6)
		end
		floor(p, MIDDLE_STEP, n, 2.4, 0.62)
		return p.art
	end,
}

--------------------------------------------------------------- camada perto

local NEAR: { (number) -> Art } = {
	function(n) -- bétulas com sol na copa
		local p = pen()
		local x = (vary(n + 15) - 0.5) * 7
		Scenery.birch(p, x, 20, 1.9 + vary(n) * 0.7, 44, 0.42, n, 3)
		p.set("leaf", 0.4, -0.2)
		Scenery.crown(p, x + 1, 23 + vary(n + 2) * 3, 14, 6.5)
		p.set("leaf", 0.36, 0.2)
		Scenery.bush(p, x + 8, 0, 7, 3.4 + vary(n + 4) * 2)
		return p.art
	end,
	function(n) -- cogumelos gigantes
		local p = pen()
		local x, h = (vary(n + 15) - 0.5) * 6, 13 + n % 2 * 6 + vary(n) * 2
		p.set("light", 0.42)
		p.box(x, h / 2, 2.7, h)
		p.set("glow", 0.5, 0.1)
		Scenery.cap(p, x, h, 15, 5)
		p.set("light", 0.35, 0.3)
		p.box(x - 3, h + 2, 1.6, 1.1)
		p.box(x + 2, h + 3, 1.3, 0.9)
		p.set("leaf", 0.42, 0.2)
		Scenery.bush(p, x + 9, 0, 6, 3)
		return p.art
	end,
	function(n) -- troncos grossos com copa dourada
		local p = pen()
		local x = (vary(n + 15) - 0.5) * 6
		p.set("wood", 0.52)
		p.box(x, 18, 4, 60)
		p.line(x, 14, x + 8, 19, 1.2)
		p.set("leaf", 0.36, 0.1)
		Scenery.crown(p, x + 8, 21 + vary(n) * 3, 14, 6)
		p.set("light", 0.05, -0.4) -- nuvem
		p.box(x - 9, 7 + vary(n + 7) * 6, 9, 1.8)
		p.box(x - 8, 8.4 + vary(n + 7) * 6, 5, 1.6)
		return p.art
	end,
	function(n) -- teto baixo e cristais grandes
		local p = pen()
		p.set("wood", 0.26)
		p.box(0, 34, NEAR_STEP + 0.2, 20 + vary(n + 50) * 6)
		Scenery.fang(p, -4, 24, 6, 6 + vary(n) * 5)
		Scenery.fang(p, 5, 24, 4, 4 + vary(n + 4) * 7)
		p.set("glow", 0.48, 0.1)
		Scenery.peak(p, -3, 0, 3, 8 + vary(n + 8) * 3, 0.22)
		Scenery.peak(p, 0.4, 0, 2.4, 5, -0.2)
		return p.art
	end,
	function(n) -- arcos de pedra e hera
		local p = pen()
		p.set("stone", 0.42)
		p.box(-5, 8, 2.6, 16)
		if n % 2 == 0 then
			p.box(5, 8, 2.6, 16)
			p.box(0, 16.6, 14.5, 2.2)
			p.tri("◥", -2.4, 14.4, 2.6, 2.6)
			p.tri("◤", 2.4, 14.4, 2.6, 2.6)
		else
			p.tri("◣", -5, 17.2, 2.6, 2.4)
			Scenery.rock(p, 4, 0, 6, 4)
		end
		p.set("leaf", 0.36, 0.2)
		p.box(-5.6, 13.5, 1.6, 5)
		Scenery.bush(p, 9, 0, 6, 2.6)
		return p.art
	end,
}

------------------------------------------------------------- beira do chão

-- Capim na frente dos pés: baixo e espaçado, para não tapar ninguém nem o aviso
-- das raízes. Na sala do chefe, lajes de pedra.
local FRINGE_STEP = Scenery.PAVING

local function meadow(n: number): Art
	local p = pen()
	local x = (vary(n + 31) - 0.5) * 4
	p.set("sprig", 0)
	Scenery.tuft(p, x - 2.4, -0.35, 1.05 + vary(n + 8) * 0.4)
	p.set("sprig", 0.12, 0.05)
	Scenery.tuft(p, x + 1.6 + vary(n) * 2, -0.35, 0.75 + vary(n + 5) * 0.3)
	p.set("grass", 0)
	p.tri("◥", x + 0.4, -1.1, 1.8 + vary(n) * 2, 0.7 + vary(n + 17) * 0.7)
	p.tri("◤", x - 2.8, -1.05, 1.4 + vary(n + 2) * 2, 0.6 + vary(n + 19) * 0.6)
	return p.art
end

local FRINGE = { meadow, meadow, meadow, meadow, Scenery.paving }

local function beam(n: number): Art
	local p = pen()
	p.set("sun", 0)
	p.box((vary(n + 60) - 0.5) * 10, 16, 4 + vary(n + 61) * 5, 70, -28)
	return p.art
end

------------------------------------------------------ colado no monitor

local function shade(): Pen
	local p = pen()
	p.set("shade", 0)
	return p
end

-- Penduradas na beirada de cima. Todas passam da tela, para não parecerem soltas.
local TOPS: { (number) -> Art } = {
	function(n) -- pontas de folha
		local p, s = shade(), 5 + vary(n) * 2
		p.box(0, 0, s, s, 45)
		p.box(s * 0.85, 0.7, s * 0.8, s * 0.8, 38)
		p.box(-s * 0.8, 0.9, s * 0.7, s * 0.7, 52)
		return p.art
	end,
	function(n) -- cipós
		local p = shade()
		p.box(-2.5, 0, 0.5, 5 + vary(n) * 3, 3)
		p.box(0, 0, 0.6, 8 + vary(n + 2) * 2, -2)
		p.box(3, 0, 0.5, 3 + vary(n + 4) * 3, 4)
		return p.art
	end,
	function(n) -- galho com folhas
		local p = shade()
		p.box(-1, 0.4, 18, 0.9, 14 + vary(n) * 6)
		p.box(-7, -1.2, 3, 3, 50)
		p.box(-3, -0.4, 3.6, 3.6, 40)
		return p.art
	end,
	function(n) -- pontas de pedra
		local p = shade()
		p.tri("◥", -1.6, -0.6, 3.2, 7 + vary(n) * 2)
		p.tri("◤", 1.4, -0.2, 2.8, 7.8 + vary(n) * 2)
		p.tri("◤", 5.4, 0.8, 2, 5 + vary(n + 4) * 2)
		return p.art
	end,
	function(n) -- hera
		local p = shade()
		p.box(-2, 0, 0.5, 6 + vary(n) * 3, 2)
		p.box(1, 0, 4, 4, 45)
		p.box(4.4, 0.4, 3, 3, 45)
		return p.art
	end,
}

-- Nascem da beirada de baixo, na faixa de terra.
local BOTTOMS: { (number) -> Art } = {
	function(n) -- capim
		local p = shade()
		p.tri("◢", -1.3, 0, 1, 6.4, 24)
		p.tri("◣", 0.1, 0, 1.1, 7 + vary(n), -3)
		p.tri("◣", 1.6, 0, 1, 6, -30)
		return p.art
	end,
	function(n) -- cogumelos
		local p, h = shade(), 4 + vary(n) * 2
		p.box(0, 0, 1.1, h)
		p.box(0, h / 2, 4.6, 1.2)
		p.box(3.4, 0.6, 2.8, 1)
		return p.art
	end,
	function(n) -- folhas largas
		local p = shade()
		p.box(-2.4, -0.6, 3.6, 3.6, 45)
		p.box(1, -0.4, 4 + vary(n), 4, 45)
		p.box(4, -1, 3, 3, 45)
		return p.art
	end,
	function(n) -- cristais
		local p = shade()
		p.tri("◢", -1.4, 0, 1.6, 6.4 + vary(n), 14)
		p.tri("◣", 0.4, 0, 1.6, 7.4, -4)
		p.tri("◣", 2.6, 0, 1.4, 5, -22)
		return p.art
	end,
	function(n) -- pedras e capim
		local p = shade()
		p.box(-1.6, 0, 3, 4.6 + vary(n), 8)
		p.box(1.6, 0, 2.4, 3.4, -12)
		p.tri("◣", 3.8, 0, 1, 6, -26)
		return p.art
	end,
}

-- O que cruza a tela inteira; y conta do meio dela.
local CROSS: { (number) -> Art } = {
	function() -- tronco com um galho
		local p = shade()
		p.box(0, 0, 2.6, 46, 2)
		p.box(3.6, 11, 8, 1, 32)
		return p.art
	end,
	function() -- pé e chapéu de cogumelo gigante
		local p = shade()
		p.box(0, 0, 2.8, 46, -2)
		p.box(-0.5, 14.5, 13, 3)
		return p.art
	end,
	function() -- galhos finos
		local p = shade()
		p.box(0, 0, 1.3, 50, -14)
		p.box(5, 8, 0.8, 14, -46)
		return p.art
	end,
	function() -- raízes que se cruzam
		local p = shade()
		p.box(0, 0, 1.8, 48, 9)
		p.box(0, 0, 1, 48, -7)
		return p.art
	end,
	function() -- coluna
		local p = shade()
		p.box(0, 0, 3, 46)
		p.box(0, 14, 4.6, 1.4)
		return p.art
	end,
}

---------------------------------------------------------------- plano da luta

local slab, hang = Scenery.slab, Scenery.hang

local function buildGround(homes: { Folder })
	for i, parent in homes do
		local t = pick(THEMES, i)
		local x1 = if i == 1 then -MARGIN else (i - 1) * WIDTH
		local x2 = if i == ROOMS then LENGTH + MARGIN else i * WIDTH
		local mid, size = (x1 + x2) / 2, x2 - x1
		local top = if t.paved then t.stone:Lerp(t.dirt, 0.35) else t.grass
		slab(parent, mid, -20.4, size, 39.2, 9.4, t.dirt)
		slab(parent, mid, -0.45, size, 0.9, 9.7, top)
		-- brilho fino na beirada: mostra onde é o pé da heroína
		slab(parent, mid, -0.12, size, 0.24, 10.1, top:Lerp(rgb(255, 255, 210), 0.4))
	end
end

-- Plataforma: tampo claro e fino em p.y, tábua embaixo e apoios apagados atrás,
-- para ficar claro que dá para passar por baixo e subir.
local function buildPlatforms(homes: { Folder })
	for i, room in Stage.rooms do
		local parent = homes[i]
		local t = pick(THEMES, i)
		local x0 = (i - 1) * WIDTH
		local colors = Scenery.colors(t, t, 0)
		for n, one in room.platforms do
			local w, x, y = one.x2 - one.x1, x0 + (one.x1 + one.x2) / 2, one.y
			slab(parent, x, y - 0.2, w + 0.8, 0.4, 7, t.sprig:Lerp(t.grass, 0.35))
			slab(parent, x, y - 0.75, w, 0.7, 6.4, t.wood:Lerp(rgb(240, 180, 116), 0.45))
			local p = pen()
			p.set("grass", 0)
			p.tri("◤", -w * 0.3, -0.95, 3, 1.1 + vary(n + i) * 0.5)
			p.tri("◥", w * 0.28, -0.95, 3.4, 1.2)
			Scenery.draw(parent, p.art, colors, x, y, 3.4)
			local back = pen()
			back.set("wood", 0.5)
			for _, side in { -1, 1 } do
				back.box(side * (w / 2 - 1.6), -y / 2 - 0.6, 0.9, y - 1)
			end
			Scenery.draw(parent, back.art, colors, x, y, -5.7)
		end
	end
end

local GATE_HALF = 12 -- quanto o portal entra na sala seguinte

-- Portal de duas árvores com copa: marca onde começa a próxima sala.
local function buildGate(parent: Instance, movers: { Scenery.Mover }, x: number, a: Theme, b: Theme)
	local colors = Scenery.colors(a, b, 0.5)
	local dark = rgb(48, 38, 58)
	colors.wood, colors.leaf = colors.wood:Lerp(dark, 0.4), colors.leaf:Lerp(dark, 0.22)
	local p = pen()
	p.set("wood", 0)
	for _, side in { -1, 1 } do
		p.box(side * 5, 9, 2.4, 19, side * -2)
		p.line(side * 5, 14, side * 0.6, 18.2, 1.4)
		p.tri(if side < 0 then "◢" else "◣", side * 6.9, 1, 1.8, 2.2)
	end
	p.set("leaf", 0, 0.2)
	Scenery.crown(p, 0, 21.6, 20, 7)
	p.set("leaf", 0.14, 0.4)
	p.box(1, 23, 8, 2.6)
	Scenery.draw(parent, p.art, colors, x, 0, -7.4)
	hang(parent, movers, Scenery.colors(a, a, 0), x - 2.8, 16.4, -6.4, 4.6, 0)
	hang(parent, movers, Scenery.colors(b, b, 0), x + 2.8, 16.4, -6.4, 4.6, 0)
end

local PROPS: { (Pen) -> () } = {
	function(p) -- cerca, moitas, pedras e flores
		p.set("wood", 0.38)
		for n = 0, 3 do
			p.box(11 + n * 4, 1.6, 0.8, 3.4, (n % 2 - 0.5) * 8)
		end
		p.box(17, 2.5, 15, 0.5, 1)
		p.box(17, 1.3, 15, 0.5, -1)
		p.set("leaf", 0.3)
		Scenery.bush(p, 3, 0, 7, 4)
		Scenery.bush(p, 68, 0, 7, 3.6)
		p.set("stone", 0.3)
		Scenery.rock(p, 36, 0, 7, 3.6)
		Scenery.rock(p, 40.5, 0, 4, 2)
		p.set("glow", 0.15, 0.3)
		for _, x in { 28, 47, 61 } do
			p.box(x, 1.5, 0.7, 0.7, 45)
		end
	end,
	function(p) -- cogumelos do tamanho de casas
		for _, one in { { 11, 10 }, { 41, 13 }, { 71, 8 }, { 35, 4 } } do
			local x, h = one[1], one[2]
			p.set("pale", 0.4)
			p.box(x, h * 0.42, h * 0.18, h * 0.86)
			p.set("glow", if x == 41 then 0.62 else 0.36, 0.2)
			Scenery.cap(p, x, h * 0.86, h * 0.95, h * 0.36)
		end
	end,
	function(p) -- troncos altos com galhos
		for n, x in { 30, 51, 71 } do
			local side = if n % 2 == 0 then -1 else 1
			p.set("wood", 0.4)
			p.box(x, 20, 3, 42)
			p.line(x, 10, x + side * 8, 15, 1)
			p.set("leaf", 0.3, 0.3)
			Scenery.bush(p, x + side * 9, 14.6, 7, 3)
		end
		p.set("leaf", 0.3)
		Scenery.bush(p, 10, 0, 6, 3)
	end,
	function(p) -- arcos de raiz e cristais
		for n, x in { 14, 40, 63 } do
			local w, h = 9 + n % 2 * 2, 9 + n % 2 * 3
			p.set("wood", 0.32)
			p.line(x - w, -0.5, x - w * 0.6, h * 0.7, 2)
			p.line(x - w * 0.6, h * 0.7, x + w * 0.1, h, 1.8)
			p.line(x + w * 0.1, h, x + w * 0.75, h * 0.62, 1.6)
			p.line(x + w * 0.75, h * 0.62, x + w, -0.5, 1.3)
		end
		p.set("glow", 0.26, 0.4)
		Scenery.peak(p, 27, -0.2, 1.5, 4.4, 0.2)
		Scenery.peak(p, 28.6, -0.2, 1.2, 2.8, -0.2)
		Scenery.peak(p, 52, -0.2, 1.5, 3.6, 0.2)
		Scenery.peak(p, 71, -0.2, 1.6, 4.8, -0.2)
	end,
	function(p) -- árvore anciã e pedras de pé
		p.set("wood", 0.48, -1)
		p.box(40, 11, 9, 24)
		for _, side in { -1, 1 } do
			p.tri(if side < 0 then "◢" else "◣", 40 + side * 6.6, 3, 4.4, 7)
			p.line(40 + side * 3, 13, 40 + side * 14, 18.5, 2)
		end
		p.set("leaf", 0.42, -0.5)
		Scenery.crown(p, 40, 23, 34, 9)
		p.set("wood", 0.1, -0.2)
		p.box(40, 9, 3.4, 5)
		p.set("glow", 0.2)
		p.box(40, 8.6, 1.6, 3)
		for n, x in { 8, 27, 53, 72 } do
			local h = 4 + n % 2 * 1.6
			p.set("stone", 0.3)
			p.box(x, h / 2 - 0.3, 2.4, h, (vary(n + 9) - 0.5) * 14)
			p.set("glow", 0.15, 0.4)
			p.box(x, h * 0.6, 0.6, 0.6, 45)
		end
	end,
}

-- Cada sala numa pasta: World deixa no mundo só as que estão perto da câmera.
local function build(stage: Folder): ({ Scenery.Mover }, { Scenery.Zone })
	local movers: { Scenery.Mover } = {}
	local homes: { Folder } = {}
	local zones: { Scenery.Zone } = {}
	for i = 1, ROOMS do
		local home = Instance.new("Folder")
		home.Name = `Sala{i}`
		home.Parent = stage
		homes[i] = home
		zones[i] = {
			folder = home,
			from = if i == 1 then -math.huge else (i - 1) * WIDTH,
			to = if i == ROOMS then math.huge else i * WIDTH + GATE_HALF,
		}
	end
	buildGround(homes)
	buildPlatforms(homes)
	for i, parent in homes do
		local t = pick(THEMES, i)
		local colors = Scenery.colors(t, t, 0)
		local x0 = (i - 1) * WIDTH
		local p = pen()
		pick(PROPS, i)(p)
		Scenery.draw(parent, p.art, colors, x0, 0, -8.6)
		if t.paved then
			for _, x in { 25, 32, 48, 55 } do
				hang(parent, movers, colors, x0 + x, 19.6, -7.6, 3 + vary(x) * 3, 0.25)
			end
		end
		if i < ROOMS then
			buildGate(parent, movers, i * WIDTH, t, pick(THEMES, i + 1))
		end
	end
	return movers, zones
end

-- Um item por sala, mesmo que Stage tenha mais salas que visuais.
local function perRoom<T>(list: { T }): { T }
	local out: { T } = {}
	for i = 1, ROOMS do
		out[i] = pick(list, i)
	end
	return out
end

local Stages: Scenery.Place = {
	name = "Cenario",
	themes = perRoom(THEMES),
	room = WIDTH,
	far = perRoom(FAR),
	layers = {
		{
			name = "Meio",
			speed = 0.4,
			z = -33,
			step = MIDDLE_STEP,
			pieces = 8,
			draw = perRoom(MIDDLE),
		},
		{
			name = "Perto",
			speed = 0.7,
			z = -18,
			step = NEAR_STEP,
			pieces = 13,
			draw = perRoom(NEAR),
		},
		{
			name = "Luz",
			speed = 0.3,
			z = -5.5,
			step = 26,
			pieces = 1,
			draw = { beam },
			light = true,
		},
		{
			name = "Beira",
			speed = 1,
			z = 4.95,
			step = FRINGE_STEP,
			pieces = 8,
			draw = perRoom(FRINGE),
		},
	},
	tops = perRoom(TOPS),
	bottoms = perRoom(BOTTOMS),
	cross = perRoom(CROSS),
	stage = build,
}

return Stages
