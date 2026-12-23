--!strict
-- O acampamento: praça de pedra na beira da floresta, onde a Lia anda entre as
-- partidas. Chão em y = 0; a cena vai de x = 0 a LENGTH e a heroína anda de LEFT a
-- RIGHT. SPOTS diz onde fica cada objeto com que ela interage.

local Scenery = require("./Scenery")

type Art = Scenery.Art
type Pen = Scenery.Pen
type Mover = Scenery.Mover

local rgb = Color3.fromRGB
local vary, pen = Scenery.vary, Scenery.pen

local LENGTH = 80

local THEME: Scenery.Theme = {
	haze = rgb(170, 208, 222),
	sky = rgb(92, 160, 222),
	grass = rgb(116, 190, 78),
	sprig = rgb(178, 224, 92),
	dirt = rgb(104, 88, 92),
	leaf = rgb(82, 156, 90),
	wood = rgb(140, 98, 70),
	pale = rgb(238, 226, 204),
	stone = rgb(186, 180, 186),
	water = rgb(120, 214, 246),
	glow = rgb(255, 196, 92),
	sun = rgb(255, 234, 170),
	mote = rgb(255, 224, 150),
	cloth = rgb(46, 116, 158),
	disc = Vector3.new(-16, 21, 7),
	drift = Vector3.new(-1.2, -0.7, 1),
	beams = 1,
}

local function far(): Art -- montanhas, vila com torres e cachoeira
	local p = pen()
	p.set("stone", 0.84)
	Scenery.peak(p, -30, 3, 50, 24, 0.06)
	Scenery.peak(p, 30, 3, 60, 29, -0.06)
	p.set("light", 0.1, 0.05)
	Scenery.peak(p, 27.9, 23.3, 14.4, 7, -0.06)
	p.set("stone", 0.7, 0.1)
	p.box(-14, 8, 6, 14)
	p.box(-6, 6, 14, 8)
	p.box(2, 10, 5, 18)
	p.set("cloth", 0.6, 0.1)
	Scenery.peak(p, -14, 15, 8, 6)
	Scenery.peak(p, 2, 19, 7, 7)
	Scenery.peak(p, -6, 10, 15, 3.4)
	p.set("stone", 0.62, 0.1)
	p.box(27, 8, 12, 14)
	p.tri("◢", 18.5, 6, 5, 10)
	p.set("water", 0.2, 0.3)
	p.box(27, 8, 3.6, 14)
	p.set("light", 0, 0.4)
	for i, x in { 26, 27.4, 28.3 } do
		p.box(x, 14 - i, 0.45, 3).flow = 8
	end
	p.set("leaf", 0.72, 0.2)
	p.box(0, -16, 150, 40)
	return p.art
end

local function middle(n: number): Art -- floresta: pinheiros e copas claras
	local p = pen()
	local x, h = (vary(n + 5) - 0.5) * 5, 15 + vary(n + 23) * 8
	if n % 3 == 0 then
		p.set("pale", 0.6)
		p.box(x, h / 2, 1.3, h)
		p.set("leaf", 0.58, 0.1)
		Scenery.crown(p, x, h, 11, 6)
	else
		p.set("leaf", 0.64 + n % 2 * 0.05)
		for i = 0, 2 do
			Scenery.peak(p, x, 2 + i * h * 0.26, 10.5 - i * 2.4, h * 0.44)
		end
	end
	p.set("leaf", 0.6, 0.2)
	p.box(0, 2.6 + vary(n + 90) * 1.4 - 15, 15.1, 30)
	return p.art
end

local function near(n: number): Art -- pilares da praça com bandeiras, e bétulas
	local p = pen()
	if n % 2 == 0 then
		p.set("stone", 0.42)
		p.box(0, 8, 2.8, 16)
		p.box(0, 16.4, 4.6, 1.3)
		p.box(0, 1, 4.4, 2)
		p.set("cloth", 0.36, 0.2)
		p.box(2.9, 12.4, 2.8, 5)
		p.tri("◤", 3.6, 9.1, 1.4, 1.6)
		p.tri("◥", 2.2, 9.1, 1.4, 1.6)
	else
		Scenery.birch(p, 0, 20, 2, 44, 0.42, n, 2)
		p.set("leaf", 0.38, -0.2)
		Scenery.crown(p, 1, 23 + vary(n) * 3, 15, 7)
	end
	p.set("leaf", 0.4, 0.3)
	Scenery.bush(p, 8, 0, 8, 3 + vary(n + 4))
	return p.art
end

local function beam(n: number): Art
	local p = pen()
	p.set("sun", 0)
	p.box((vary(n + 60) - 0.5) * 8, 16, 5 + vary(n + 61) * 5, 70, -28)
	return p.art
end

------------------------------------------------------------------ objetos

local function tent(p: Pen)
	p.set("pale", 0.12)
	Scenery.peak(p, 0, 0, 13, 9.4, -0.04)
	p.set("cloth", 0.05, 0.1)
	p.tri("◣", 4.4, 1.4, 3.6, 2.8)
	p.tri("◢", -4.6, 1.4, 3.4, 2.8)
	p.set("wood", 0.05, 0.2)
	Scenery.peak(p, -0.4, 0, 4.6, 6.2)
	p.line(-1, 8.8, 0.8, 11, 0.3)
end

-- Baú e bancada: o inventário.
local function bench(p: Pen)
	p.set("wood", 0.1)
	p.box(-3.6, 2.9, 7.4, 0.7)
	p.box(-6.6, 1.3, 0.7, 2.6)
	p.box(-0.8, 1.3, 0.7, 2.6)
	p.box(-3.6, 6.2, 0.4, 6)
	p.box(-3.6, 8, 5, 0.5)
	p.set("cloth", 0, 0.1) -- couro estendido e ferramentas
	p.box(-4.6, 3.5, 2.6, 0.5)
	p.set("stone", 0, 0.1)
	p.box(-2, 3.6, 1.2, 0.7)
	p.tri("◣", -5, 6.9, 0.7, 1.7)
	p.set("glow", 0.05, 0.1)
	p.box(-2.4, 7, 0.5, 1.6)
	p.set("wood", 0, 0.5)
	p.box(3.4, 1.1, 4.4, 2.2)
	p.box(3.4, 2.7, 3.2, 1.1)
	p.tri("◢", 1.5, 2.7, 0.6, 1.1)
	p.tri("◣", 5.3, 2.7, 0.6, 1.1)
	p.set("glow", 0, 0.8)
	p.box(3.4, 2.1, 4.5, 0.35)
	p.box(3.4, 1.7, 0.9, 1.1)
end

local function firePit(p: Pen)
	p.set("wood", 0.15, -0.6)
	p.box(-5, 0.7, 4, 1.4) -- troncos para sentar
	p.box(5, 0.7, 4, 1.4)
	p.set("pale", 0.1, -0.5)
	p.box(-7, 0.7, 0.3, 1.2)
	p.box(3, 0.7, 0.3, 1.2)
	p.set("stone", 0.2, 0.3)
	p.box(-1.5, 0.35, 1, 0.8)
	p.box(0, 0.3, 1.2, 0.7)
	p.box(1.5, 0.35, 1, 0.8)
	p.set("wood", 0, 0.1)
	p.box(0, 0.9, 3, 0.5, 24)
	p.box(0, 0.9, 3, 0.5, -24)
end

local function fountain(p: Pen)
	p.set("stone", 0.06)
	p.box(0, 1, 15, 2)
	p.box(0, 2.15, 16, 0.5)
	p.box(0, 3.6, 2.2, 3)
	p.box(0, 5.2, 7.4, 0.8)
	p.tri("◥", -4.3, 5.1, 1.4, 1)
	p.tri("◤", 4.3, 5.1, 1.4, 1)
	p.set("stone", 0.3, 0.1)
	for _, x in { -5, 0, 5 } do
		p.box(x, 1, 3, 1)
	end
	p.set("water", 0.1, 0.2)
	p.box(0, 2.6, 14.4, 0.5)
	for _, x in { -3.4, 3.4 } do
		p.box(x, 3.8, 0.9, 2.4).clear = 0.25
	end
end

-- Quadro de avisos: as missões.
local function board(p: Pen)
	p.set("wood", 0.12)
	p.box(-3.6, 3.6, 0.7, 7.2)
	p.box(3.6, 3.6, 0.7, 7.2)
	p.box(0, 4.7, 7.8, 4.4)
	p.set("cloth", 0.05, 0.1)
	Scenery.peak(p, 0, 7, 10, 2)
	p.set("pale", 0, 0.3)
	p.box(-2.2, 5.4, 1.7, 2, 4)
	p.box(0.2, 5, 1.6, 2.4, -3)
	p.box(2.4, 5.6, 1.5, 1.6, 6)
	p.box(2.2, 3.6, 1.8, 1.4, -4)
	p.set("glow", 0, 0.5)
	p.box(-2.2, 6.2, 0.35, 0.35, 45)
	p.box(0.2, 6, 0.35, 0.35, 45)
	p.box(2.4, 6.2, 0.35, 0.35, 45)
end

-- Portal de pedra para a masmorra.
local function gate(p: Pen)
	p.set("stone", 0.04)
	for _, side in { -1, 1 } do
		p.box(side * 5, 6.6, 2.6, 13.2)
		p.box(side * 5, 0.8, 3.8, 1.6)
		p.box(side * 5, 12.8, 3.6, 0.9)
	end
	p.box(0, 14.4, 14.4, 2.4)
	p.tri("◥", -2.9, 12.2, 1.8, 2.2)
	p.tri("◤", 2.9, 12.2, 1.8, 2.2)
	Scenery.peak(p, 0, 15.6, 11, 3)
	p.box(0, 0.25, 9, 0.5)
	p.set("cloth", 0, 0.2)
	for _, side in { -1, 1 } do
		p.box(side * 5, 9, 1.6, 4.4)
		p.tri("◤", side * 5 + 0.4, 6.2, 0.8, 1.2)
		p.tri("◥", side * 5 - 0.4, 6.2, 0.8, 1.2)
	end
	p.set("glow", 0, 0.3)
	p.box(0, 14.4, 1.4, 1.4, 45)
	p.set("water", 0.1, -0.4)
	local light = p.box(0, 6.6, 7.6, 13)
	light.clear, light.glow = 0.35, true
end

------------------------------------------------------------------ montar

local Camp = {
	LENGTH = LENGTH,
	LEFT = 8,
	RIGHT = 73,
	START = 35, -- onde a Lia aparece
	REACH = 4, -- distância para interagir
	-- x de cada objeto; todos no chão, y = 0
	SPOTS = { inventario = 21, fogueira = 31, fonte = 44, missoes = 57, masmorra = 70 },
}

local function flames(parent: Folder, movers: { Mover }, colors: Scenery.Colors, x: number)
	local halo = pen()
	halo.set("glow", 0)
	Scenery.halo(halo, 0, 2.4, 9, 6)
	Scenery.draw(parent, halo.art, colors, x, 0, -7.2)
	local p = pen()
	p.set("glow", 0)
	for _, one in { { -0.55, 2.4, 1.2 }, { 0.5, 3.2, 1.3 }, { 0, 1.9, 1 } } do
		p.tri(if one[1] > 0 then "◣" else "◢", 0, 0, one[3], one[2]).glow = true
	end
	for i, part in Scenery.draw(parent, p.art, colors, x, 0, -6.2) do
		local s = p.art[i]
		local dx = ({ -0.55, 0.5, 0 })[i]
		if i == 3 then
			part.Color = rgb(255, 244, 190)
		end
		table.insert(movers, {
			part = part,
			x = x,
			at = function(clock: number): CFrame
				local wave = math.sin(clock * (7 + i * 2.3) + i)
				local base = CFrame.new(x + dx, 1 + s.h / 2 + wave * 0.14, 0)
					* CFrame.Angles(0, 0, wave * 0.13)
				local home = Scenery.frame(s, 0, 0, -6.2 + i * 0.1, 1)
				return base * home
			end,
		})
	end
end

local function crystal(parent: Folder, movers: { Mover }, colors: Scenery.Colors, x: number)
	local p = pen()
	p.set("water", 0)
	Scenery.peak(p, 0, 0, 2.6, 4, 0.08)
	Scenery.fang(p, 0, 0, 2.6, 2.2)
	for i, s in p.art do
		s.glow = i % 2 == 0 -- uma face acesa, outra na sombra: parece lapidado
	end
	p.set("light", 0)
	for _ = 1, 4 do
		p.box(0, 0, 0.45, 0.45, 45).glow = true
	end
	for i, part in Scenery.draw(parent, p.art, colors, x, 0, -8) do
		local s = p.art[i]
		table.insert(movers, {
			part = part,
			x = x,
			at = function(clock: number): CFrame
				local y = 9.6 + math.sin(clock * 1.2) * 0.4
				if i <= 4 then
					return Scenery.frame(s, x, y, -8 + i * 0.02, 1)
				end
				local a = clock * 0.9 + i * math.pi / 2 -- faíscas em volta
				return Scenery.frame(
					s,
					x + math.cos(a) * 3,
					y + 1 + math.sin(a) * 1.1,
					-8 + math.sin(a),
					1
				)
			end,
		})
	end
end

local function build(parent: Folder): { Mover }
	local movers: { Mover } = {}
	local colors = Scenery.colors(THEME, THEME, 0)
	Scenery.slab(parent, LENGTH / 2, -20.4, 240, 39.2, 9.4, THEME.dirt)
	Scenery.slab(parent, LENGTH / 2, -0.45, 240, 0.9, 9.7, THEME.stone:Lerp(THEME.dirt, 0.3))
	Scenery.slab(
		parent,
		LENGTH / 2,
		-0.12,
		240,
		0.24,
		10.1,
		THEME.stone:Lerp(rgb(255, 250, 225), 0.5)
	)

	for x, draw in
		{
			[9] = tent,
			[Camp.SPOTS.inventario] = bench,
			[Camp.SPOTS.fogueira] = firePit,
			[Camp.SPOTS.fonte] = fountain,
			[Camp.SPOTS.missoes] = board,
			[Camp.SPOTS.masmorra] = gate,
		} :: { [number]: (Pen) -> () }
	do
		local p = pen()
		draw(p)
		Scenery.draw(parent, p.art, colors, x, 0, -8.4)
	end
	flames(parent, movers, colors, Camp.SPOTS.fogueira)
	crystal(parent, movers, colors, Camp.SPOTS.fonte)

	-- lanternas num fio, da barraca ao portal
	local rope = pen()
	rope.set("wood", 0.2)
	local posts = { 15, 37, 51, 64 }
	for i, x in posts do
		rope.box(x, 6.6, 0.6, 13.2)
		local next = posts[i + 1]
		if next then
			rope.line(x, 13, (x + next) / 2, 11.6, 0.16)
			rope.line((x + next) / 2, 11.6, next, 13, 0.16)
			Scenery.hang(parent, movers, colors, (x + next) / 2, 11.6, -8.8, 1.6, 0.05)
		end
	end
	Scenery.draw(parent, rope.art, colors, 0, 0, -9.4)
	return movers
end

local place: Scenery.Place = {
	name = "Acampamento",
	themes = { THEME },
	room = LENGTH,
	far = { far },
	layers = {
		{ name = "Meio", speed = 0.4, z = -33, step = 15, pieces = 8, draw = { middle } },
		{ name = "Perto", speed = 0.7, z = -18, step = 20, pieces = 12, draw = { near } },
		{
			name = "Luz",
			speed = 0.3,
			z = -10.4,
			step = 26,
			pieces = 1,
			draw = { beam },
			light = true,
		},
		{
			name = "Beira",
			speed = 1,
			z = 4.95,
			step = Scenery.PAVING,
			pieces = 5,
			draw = { Scenery.paving },
		},
	},
	tops = {
		function(n)
			local p, s = pen(), 5 + vary(n) * 2
			p.set("shade", 0)
			p.box(0, 0.4, s, s, 45)
			p.box(s * 0.85, 1, s * 0.8, s * 0.8, 38)
			p.box(-s * 0.8, 1.2, s * 0.7, s * 0.7, 52)
			return p.art
		end,
	},
	stage = build,
}
Camp.place = place

return Camp
