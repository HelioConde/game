--!strict
-- Peças de cenário usadas pela masmorra, pelo acampamento e pela tela de entrada.
-- Um desenho é uma lista de formas (blocos e triângulos) com a cor dita por um
-- papel ("leaf", "stone"...); o tema do lugar decide a cor de cada papel.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Wedge = require(ReplicatedStorage.Shared.Wedge)

export type Theme = {
	haze: Color3, -- névoa: tudo que está longe puxa para esta cor
	sky: Color3, -- cor lá em cima
	grass: Color3,
	sprig: Color3, -- pontas de capim, mais vivas que o chão
	dirt: Color3,
	leaf: Color3,
	wood: Color3,
	pale: Color3, -- tronco claro
	stone: Color3,
	water: Color3,
	glow: Color3, -- flores, cogumelos e lanternas
	sun: Color3, -- fachos de luz
	mote: Color3, -- folhas, esporos e pétalas no ar
	disc: Vector3, -- sol ou lua: x e y na tela, z = tamanho
	drift: Vector3, -- para onde os ciscos vão: studs por segundo, z = balanço
	cloth: Color3?, -- toldos e bandeiras; sem isto, usa glow
	beams: number, -- força dos fachos de luz, de 0 a 1
	paved: boolean?, -- chão de pedra no lugar de grama
	-- Imagem de fundo do lugar, "rbxassetid://...". Ainda não temos nenhuma: sem ela
	-- (ou enquanto carrega) aparece o céu de blocos.
	image: string?,
}

-- `tri` faz um triângulo reto com o desenho do próprio caractere: ◢ ◣ ◥ ◤.
export type Shape = {
	x: number, -- meio da forma
	y: number,
	w: number,
	h: number,
	kind: string, -- papel da cor
	fade: number, -- 0 = cor cheia, 1 = névoa
	tri: string?,
	deg: number?,
	z: number?, -- negativo vai para trás
	clear: number?, -- transparência
	glow: boolean?,
	flow: number?, -- água: desce esta altura e recomeça (só no fundo distante)
}
export type Art = { Shape }
export type Colors = { [string]: Color3 }

-- Peça que se mexe sozinha; `at` diz onde ela está em cada instante.
export type Mover = { part: Part, x: number, at: (clock: number) -> CFrame }
-- Camada que passa numa velocidade própria. Só existem as peças que cabem na tela:
-- a que sai de um lado vira a próxima do outro.
export type Layer = {
	name: string,
	speed: number, -- 1 = igual à fase
	z: number,
	step: number, -- distância entre desenhos
	pieces: number, -- formas de cada desenho, no máximo
	draw: { (n: number) -> Art }, -- um por tema
	light: boolean?, -- facho de luz: a força vem do tema
}
export type Zone = { folder: Folder, from: number, to: number }
export type Place = {
	name: string,
	themes: { Theme },
	room: number, -- largura de cada tema, em studs
	far: { () -> Art }, -- fundo distante, um por tema; x = 0 é o meio dele
	layers: { Layer },
	-- Colado no monitor (ver World): medidas numa tela de 31 studs de altura.
	tops: { (n: number) -> Art }?,
	bottoms: { (n: number) -> Art }?,
	cross: { (n: number) -> Art }?,
	-- Chão e objetos do plano da luta. Os trechos (zonas) longe da câmera saem do mundo.
	stage: (parent: Folder) -> ({ Mover }, { Zone }?),
	dust: number?, -- tamanho dos ciscos no ar; 1 é o normal
}

local Scenery = {}

local WHITE = Color3.new(1, 1, 1)
local SHADE = Color3.fromRGB(34, 34, 62)

local TRI: { [string]: { way: string, turn: CFrame } } = {}
local WAYS: { [string]: string } =
	{ ["◢"] = "cima x+", ["◣"] = "cima x-", ["◥"] = "baixo x+", ["◤"] = "baixo x-" }
for mark, way in WAYS do
	local t = Wedge.turn(way)
	TRI[mark] = {
		way = way,
		turn = CFrame.Angles(math.rad(t[1]), math.rad(t[2]), math.rad(t[3])),
	}
end

-- Sorteio fixo de 0 a 1: o cenário sai igual toda vez.
function Scenery.vary(n: number): number
	local v = math.sin(n * 12.9898) * 43758.5453
	return v - math.floor(v)
end
local vary = Scenery.vary

function Scenery.part(parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Dá à peça a forma e o tamanho; `k` aumenta tudo. A posição vem de frame().
function Scenery.shape(p: Part, s: Shape, k: number, depth: number)
	local tri = if s.tri then TRI[s.tri] else nil
	p.Shape = if tri then Enum.PartType.Wedge else Enum.PartType.Block
	p.Material = if s.glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
	if tri then
		local size = Wedge.size({ s.w * k, s.h * k, depth }, tri.way)
		p.Size = Vector3.new(size[1], size[2], size[3])
	else
		p.Size = Vector3.new(s.w * k, s.h * k, depth)
	end
end

function Scenery.frame(s: Shape, x: number, y: number, z: number, k: number): CFrame
	local cf = CFrame.new(x + s.x * k, y + s.y * k, z + (s.z or 0))
	if s.deg then
		cf *= CFrame.Angles(0, 0, math.rad(s.deg))
	end
	return if s.tri then cf * TRI[s.tri].turn else cf
end

-- Cores de cada papel, no meio do caminho entre dois temas.
function Scenery.colors(a: Theme, b: Theme, m: number): Colors
	local haze = a.haze:Lerp(b.haze, m)
	return {
		haze = haze,
		sky = a.sky:Lerp(b.sky, m),
		grass = a.grass:Lerp(b.grass, m),
		sprig = a.sprig:Lerp(b.sprig, m),
		dirt = a.dirt:Lerp(b.dirt, m),
		leaf = a.leaf:Lerp(b.leaf, m),
		wood = a.wood:Lerp(b.wood, m),
		pale = a.pale:Lerp(b.pale, m),
		stone = a.stone:Lerp(b.stone, m),
		water = a.water:Lerp(b.water, m),
		glow = a.glow:Lerp(b.glow, m),
		sun = a.sun:Lerp(b.sun, m),
		mote = a.mote:Lerp(b.mote, m),
		cloth = (a.cloth or a.glow):Lerp(b.cloth or b.glow, m),
		light = haze:Lerp(WHITE, 0.4),
		shade = a.leaf:Lerp(b.leaf, m):Lerp(SHADE, 0.75), -- silhuetas da frente
	}
end

function Scenery.tint(colors: Colors, s: Shape): Color3
	return colors[s.kind]:Lerp(colors.haze, s.fade)
end

-- Desenho parado, uma peça por forma.
function Scenery.draw(
	parent: Instance,
	art: Art,
	colors: Colors,
	x: number,
	y: number,
	z: number
): { Part }
	local parts: { Part } = {}
	for i, s in art do
		local p = Scenery.part(parent)
		Scenery.shape(p, s, 1, 0.8)
		p.CFrame = Scenery.frame(s, x, y, z + i * 0.02, 1)
		p.Color = Scenery.tint(colors, s)
		p.Transparency = s.clear or 0
		parts[i] = p
	end
	return parts
end

------------------------------------------------------------------- formas

-- Papel e névoa valem para tudo que o lápis desenhar até trocar.
export type Pen = {
	art: Art,
	set: (kind: string, fade: number, z: number?) -> (),
	box: (x: number, y: number, w: number, h: number, deg: number?) -> Shape,
	tri: (mark: string, x: number, y: number, w: number, h: number, deg: number?) -> Shape,
	line: (x1: number, y1: number, x2: number, y2: number, thick: number) -> Shape,
}

function Scenery.pen(): Pen
	local art: Art = {}
	local kind, fade, z = "haze", 0, 0
	local function add(s: Shape): Shape
		table.insert(art, s)
		return s
	end
	local function box(x: number, y: number, w: number, h: number, deg: number?): Shape
		return add({ x = x, y = y, w = w, h = h, deg = deg, kind = kind, fade = fade, z = z })
	end
	return {
		art = art,
		set = function(newKind, newFade, newZ)
			kind, fade, z = newKind, newFade, newZ or 0
		end,
		box = box,
		tri = function(mark, x, y, w, h, deg)
			local s = box(x, y, w, h, deg)
			s.tri = mark
			return s
		end,
		line = function(x1, y1, x2, y2, thick)
			local dx, dy = x2 - x1, y2 - y1
			local long = math.sqrt(dx * dx + dy * dy) + thick * 0.5
			return box((x1 + x2) / 2, (y1 + y2) / 2, long, thick, math.deg(math.atan2(dy, dx)))
		end,
	}
end

-- Copa redonda: dois blocos em cruz e os quatro cantos cortados. 6 formas.
function Scenery.crown(p: Pen, x: number, y: number, w: number, h: number)
	local side, corner = w * 0.2, h * 0.32
	p.box(x, y, w, h - corner * 2 + 0.05)
	p.box(x, y, w - side * 2 + 0.05, h)
	for _, s in { -1, 1 } do
		local cx = x + s * (w - side) / 2
		p.tri(if s < 0 then "◢" else "◣", cx, y + (h - corner) / 2, side, corner)
		p.tri(if s < 0 then "◥" else "◤", cx, y - (h - corner) / 2, side, corner)
	end
end

-- Clarão macio: quadrados girados, um dentro do outro, bem transparentes.
function Scenery.halo(p: Pen, x: number, y: number, size: number, layers: number)
	for i = 1, layers do
		local s = p.box(x, y, size * i / layers, size * i / layers, i * 26)
		s.clear, s.glow = 0.94, true
	end
end

-- Ponta para cima (pinheiro, telhado, montanha). 2 formas.
function Scenery.peak(p: Pen, x: number, base: number, w: number, h: number, lean: number?)
	local left = w * (0.5 + (lean or 0))
	p.tri("◢", x - w / 2 + left / 2, base + h / 2, left, h)
	p.tri("◣", x + w / 2 - (w - left) / 2, base + h / 2, w - left, h)
end

-- Ponta para baixo (teto de caverna, bandeira). 2 formas.
function Scenery.fang(p: Pen, x: number, top: number, w: number, h: number)
	p.tri("◥", x - w / 4, top - h / 2, w / 2, h)
	p.tri("◤", x + w / 4, top - h / 2, w / 2, h)
end

-- Pedra. 3 formas.
function Scenery.rock(p: Pen, x: number, base: number, w: number, h: number)
	p.box(x, base + h / 2, w * 0.46, h)
	p.tri("◢", x - w * 0.36, base + h * 0.4, w * 0.28, h * 0.8)
	p.tri("◣", x + w * 0.38, base + h * 0.33, w * 0.32, h * 0.66)
end

-- Capim: folhas finas em leque. 3 formas.
function Scenery.tuft(p: Pen, x: number, base: number, h: number)
	p.tri("◢", x - h * 0.3, base + h * 0.4, h * 0.3, h, 24)
	p.tri("◣", x + h * 0.02, base + h * 0.55, h * 0.3, h * 1.25, 2)
	p.tri("◣", x + h * 0.36, base + h * 0.36, h * 0.3, h * 0.9, -26)
end

-- Moita: copa cortada rente ao chão. 3 formas.
function Scenery.bush(p: Pen, x: number, base: number, w: number, h: number)
	p.box(x, base + h / 2, w * 0.5, h)
	p.tri("◢", x - w * 0.37, base + h * 0.42, w * 0.26, h * 0.84)
	p.tri("◣", x + w * 0.37, base + h * 0.38, w * 0.26, h * 0.76)
end

-- Chapéu de cogumelo: aba reta e cúpula inclinada. 4 formas.
function Scenery.cap(p: Pen, x: number, y: number, w: number, h: number)
	p.box(x, y, w, h * 0.4)
	p.box(x, y + h * 0.5, w * 0.5, h * 0.62)
	p.tri("◢", x - w * 0.36, y + h * 0.5, w * 0.25, h * 0.6)
	p.tri("◣", x + w * 0.36, y + h * 0.5, w * 0.25, h * 0.6)
end

-- Tronco de bétula: claro, com riscos escuros. 1 + `marks` formas.
function Scenery.birch(
	p: Pen,
	x: number,
	y: number,
	w: number,
	h: number,
	fade: number,
	n: number,
	marks: number
)
	p.set("pale", fade)
	p.box(x, y, w, h)
	p.set("wood", fade * 0.8, 0.1)
	for i = 1, marks do
		local side = if (n + i) % 2 == 0 then 1 else -1
		local at = 4 + (i - 1) * 6.2 + vary(n * 7 + i) * 3
		p.box(x + side * w * 0.24, at, w * 0.52, 0.45)
	end
end

-- Beira de um chão de pedra: lajes de dois tamanhos e capim nas juntas. Até 5 formas.
Scenery.PAVING = 10 -- distância entre desenhos
function Scenery.paving(n: number): Art
	local p = Scenery.pen()
	local w = 3.4 + vary(n + 31) * 1.6
	p.set("stone", 0.1)
	p.box(-Scenery.PAVING / 2 + w / 2 + 0.1, -0.62, w, 1.1)
	p.set("stone", 0.28)
	p.box(w / 2 + 0.1, -0.68, Scenery.PAVING - w - 0.3, 1.2)
	p.set("sprig", 0, 0.05)
	if n % 2 == 0 then
		Scenery.tuft(p, -Scenery.PAVING / 2 + w + 0.1, -0.4, 0.9)
	end
	return p.art
end

-- Chão comprido, visto de frente.
function Scenery.slab(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	depth: number,
	color: Color3
)
	local p = Scenery.part(parent)
	p.Size = Vector3.new(w, h, depth)
	p.CFrame = CFrame.new(x, y, 0)
	p.Color = color
end

-- Lanterna pendurada que balança. `y` é onde o fio prende.
function Scenery.hang(
	parent: Instance,
	movers: { Mover },
	colors: Colors,
	x: number,
	y: number,
	z: number,
	long: number,
	fade: number
)
	local p = Scenery.pen()
	p.set("wood", fade)
	p.box(0, 0, 0.2, long)
	p.set("glow", fade)
	p.box(0, 0, 1.1, 1.3)
	for i, part in Scenery.draw(parent, p.art, colors, x, y, z) do
		local arm = CFrame.new(0, if i == 1 then -long / 2 else -long, i * 0.05)
		table.insert(movers, {
			part = part,
			x = x,
			at = function(clock: number): CFrame
				local angle = math.sin(clock * 1.3 + x) * 0.09
				return CFrame.new(x, y, z) * CFrame.Angles(0, 0, angle) * arm
			end,
		})
	end
end

return Scenery
