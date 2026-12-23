--!strict
-- Cenário da floresta encantada, em blocos provisórios.
-- São seis planos, e cada um passa na tela numa velocidade (SPEED): o céu fica
-- parado, o que está longe passa devagar, a fase é 100% e a frente, colada no
-- monitor, passa mais rápido. A câmera quase não tem perspectiva, então a
-- velocidade vem de mover as camadas, e não da distância delas.
-- z: fase de -10 a 5 · camadas de trás de -16 a -62 · frente em 14.
-- Quanto mais longe, mais a cor se mistura com a névoa da sala.
--
-- Cada sala tem uma silhueta própria no fundo, para ser reconhecida de relance:
-- 1 sol e pinheiros · 2 cogumelos gigantes · 3 nuvens e copas douradas ·
-- 4 caverna de raízes e cristais · 5 lua, colunas e lanternas.
-- O que se mexe sozinho são MOTES ciscos no ar e as lanternas perto da câmera.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Stage = require(ReplicatedStorage.Shared.Stage)

local WIDTH = Stage.WIDTH
local ROOMS = #Stage.rooms
local LENGTH = WIDTH * ROOMS
local MARGIN = 60 -- cenário além das pontas, para telas muito largas
local LAYER_MARGIN = 50
local SKY_BANDS = 9
local BLEND = 16 -- a cor do fundo muda ao longo desta distância da divisa
local SPEED = { far = 0.15, middle = 0.4, near = 0.7, edge = 1.45, cross = 1.65 }
local EYE = 185 -- distância da câmera (muda pouco entre celular e computador)
local MIN_MOVE = 0.03 -- menos que isso não chega a um pixel
local MOTES = 18
local MOTE_W, MOTE_H = 90, 34 -- área em volta da câmera em que eles dão a volta

type Theme = {
	haze: Color3, -- névoa perto do chão
	sky: Color3, -- cor lá em cima
	grass: Color3,
	dirt: Color3,
	leaf: Color3,
	wood: Color3,
	glow: Color3, -- flores, cogumelos e lanternas
	disc: Vector3, -- sol ou lua: x e y na tela, z = tamanho
	mote: Color3, -- folhas, esporos e pétalas no ar
	drift: Vector3, -- para onde vão: x e y em studs por segundo, z = balanço
	-- Imagem de fundo da sala, "rbxassetid://...". Ainda não temos nenhuma: sem ela
	-- (ou enquanto carrega) aparece o céu de blocos.
	image: string?,
}
type Layer = {
	follow: number, -- 0 = preso ao mapa, 1 = preso à tela
	parts: { BasePart },
	base: { CFrame },
	frames: { CFrame },
	dyes: { { kind: string, fade: number } }, -- cor de cada bloco e quanto de névoa
}
type Swing = { part: Part, pivot: CFrame, arm: CFrame, x: number }
-- Bloco da frente, medido numa tela de 31 studs de altura; cresce com o zoom para
-- ter sempre o mesmo tamanho no monitor. `y` conta da beirada em que ele mora.
type Shape = { x: number, y: number, w: number, h: number, deg: number? }
type Slot = { index: number, parts: { Part }, shapes: { Shape }, alpha: number, k: number }
-- Poucas peças que dão a volta: a que sai de um lado da tela vira a próxima do outro.
type Lane = {
	follow: number,
	step: number, -- distância entre desenhos
	place: string, -- "top" | "bottom" | "cross"
	list: { (number) -> { Shape } }, -- um desenho por sala
	slots: { Slot },
}
type Paint = (at: Vector3, size: Vector3, kind: string, fade: number, degrees: number?) -> ()

local rgb = Color3.fromRGB

local THEMES: { Theme } = {
	{ -- Entrada da Mata: manhã clara
		haze = rgb(170, 212, 190),
		sky = rgb(112, 178, 190),
		grass = rgb(112, 186, 84),
		dirt = rgb(116, 84, 62),
		leaf = rgb(82, 154, 88),
		wood = rgb(124, 92, 70),
		glow = rgb(250, 214, 120),
		disc = Vector3.new(-13, 15, 7),
		mote = rgb(178, 214, 120),
		drift = Vector3.new(-1.6, -1.3, 1),
	},
	{ -- Clareira dos Cogumelos: lilás
		haze = rgb(184, 176, 216),
		sky = rgb(124, 128, 194),
		grass = rgb(96, 172, 122),
		dirt = rgb(98, 78, 88),
		leaf = rgb(96, 128, 156),
		wood = rgb(120, 98, 116),
		glow = rgb(232, 128, 152),
		disc = Vector3.new(12, 17, 5),
		mote = rgb(236, 206, 232),
		drift = Vector3.new(0.3, 1.1, 0.8),
	},
	{ -- Galhos Altos: céu aberto
		haze = rgb(186, 214, 230),
		sky = rgb(96, 158, 212),
		grass = rgb(172, 184, 78),
		dirt = rgb(122, 92, 60),
		leaf = rgb(206, 170, 92),
		wood = rgb(138, 104, 74),
		glow = rgb(246, 186, 92),
		disc = Vector3.new(2, 24, 5),
		mote = rgb(240, 208, 130),
		drift = Vector3.new(-4.5, -1.8, 1.6),
	},
	{ -- Raízes Profundas: escuro, com brilho azul
		haze = rgb(102, 116, 152),
		sky = rgb(56, 62, 100),
		grass = rgb(74, 142, 124),
		dirt = rgb(72, 60, 72),
		leaf = rgb(58, 98, 108),
		wood = rgb(98, 78, 88),
		glow = rgb(116, 222, 226),
		disc = Vector3.new(0, -12, 4),
		mote = rgb(120, 196, 206),
		drift = Vector3.new(0.2, 0.35, 0.5),
	},
	{ -- Coração da Floresta: entardecer
		haze = rgb(200, 162, 188),
		sky = rgb(118, 88, 148),
		grass = rgb(150, 164, 76),
		dirt = rgb(98, 68, 62),
		leaf = rgb(152, 94, 124),
		wood = rgb(108, 76, 88),
		glow = rgb(255, 204, 122),
		disc = Vector3.new(10, 14, 12),
		mote = rgb(238, 178, 196),
		drift = Vector3.new(-1.2, -1, 1.4),
	},
}

local World = {}

-- Sala nova em Stage.luau sem visual próprio repete os visuais daqui.
local function themeOf(room: number): Theme
	return THEMES[(room - 1) % #THEMES + 1]
end

local root: Folder? = nil
local layers: { Layer } = {}
local lastCam = math.huge
local lastMix = 0
local disc: { Part } = {}
local discAt = Vector3.zero
local motes: { Part } = {}
local moving: { BasePart } = {} -- os ciscos e, depois deles, as lanternas à vista
local movingTo: { CFrame } = {}
local swings: { Swing } = {}
local drift, drifted = Vector3.zero, Vector3.zero
local clock = 0
local lanes: { Lane } = {}
local frontParts: { BasePart } = {}
local frontFrames: { CFrame } = {}
local groundShare = 0 -- parte da tela que é chão, com a câmera em repouso
local lastSeen = 0
local backdrop: Part? = nil
local pictures: { { room: number, label: ImageLabel } } = {}

-- Quanto uma camada em `z` acompanha a câmera para passar na velocidade pedida.
-- 0 = presa ao mapa, 1 = presa à tela, negativo = corre na frente.
local function followFor(speed: number, z: number): number
	return 1 - speed * (EYE - z) / EYE
end

local function block(
	parent: Instance,
	at: Vector3,
	size: Vector3,
	color: Color3,
	degrees: number?,
	glow: boolean?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = if glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(degrees or 0))
	p.Color = color
	p.Parent = parent
	return p
end

-- Tira de um ponto a outro (galhos e raízes).
local function beam(
	parent: Instance,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	z: number,
	thick: number,
	color: Color3
)
	local dx, dy = x2 - x1, y2 - y1
	local size = Vector3.new(math.sqrt(dx * dx + dy * dy) + thick * 0.6, thick, 1)
	local at = Vector3.new((x1 + x2) / 2, (y1 + y2) / 2, z)
	block(parent, at, size, color, math.deg(math.atan2(dy, dx)))
end

-- Pendura um bloco num fio: os dois balançam juntos a partir do alto.
local function hang(parent: Instance, top: Vector3, length: number, cord: Color3, lamp: Color3)
	local pivot = CFrame.new(top)
	local a = block(parent, top, Vector3.new(0.2, length, 0.2), cord)
	local b = block(parent, top, Vector3.new(1.1, 1.3, 0.8), lamp)
	for part, down in { [a] = length / 2, [b] = length } do
		local arm = CFrame.new(0, -down, 0)
		part.CFrame = pivot * arm
		table.insert(swings, { part = part, pivot = pivot, arm = arm, x = top.X })
	end
end

-- Sorteio fixo de 0 a 1: o cenário sai igual toda vez.
local function vary(n: number): number
	local v = math.sin(n * 12.9898) * 43758.5453
	return v - math.floor(v)
end

--------------------------------------------------------------------- chão

local function buildGround(parent: Instance)
	for i = 1, ROOMS do
		local t = themeOf(i)
		local x1 = if i == 1 then -MARGIN else (i - 1) * WIDTH
		local x2 = if i == ROOMS then LENGTH + MARGIN else i * WIDTH
		local mid, size = (x1 + x2) / 2, x2 - x1
		block(parent, Vector3.new(mid, -20.4, 0), Vector3.new(size, 39.2, 9.6), t.dirt)
		block(parent, Vector3.new(mid, -0.45, 0), Vector3.new(size, 0.9, 10), t.grass)
		-- brilho fino na beirada: mostra onde é o pé do herói
		local light = t.grass:Lerp(rgb(255, 255, 210), 0.35)
		block(parent, Vector3.new(mid, -0.12, 5), Vector3.new(size, 0.24, 0.2), light)
		for n = 1, 4 do
			local x = (i - 1) * WIDTH + (n - 0.5) * WIDTH / 4 + (vary(i * 31 + n) - 0.5) * 6
			local w, h = 1.6 + vary(i * 7 + n) * 3, 0.5 + vary(i * 17 + n) * 0.7
			block(parent, Vector3.new(x, -0.8 - h / 2, 4.9), Vector3.new(w, h, 0.2), t.grass)
		end
		local stone = t.dirt:Lerp(t.haze, 0.22)
		local x = (i - 0.5) * WIDTH + (vary(i * 53 + 1) - 0.5) * 30
		local w = 1 + vary(i * 11 + 1) * 1.4
		block(parent, Vector3.new(x, -2.8, 4.8), Vector3.new(w, 0.6, 0.2), stone)
	end
end

-- Plataforma: tampo claro e fino em p.y, tábua embaixo e apoios apagados atrás,
-- para ficar claro que dá para passar por baixo e subir.
local function buildPlatforms(parent: Instance)
	for i, room in Stage.rooms do
		local t = themeOf(i)
		local x0 = (i - 1) * WIDTH
		local top = t.grass:Lerp(rgb(255, 255, 200), 0.3)
		local plank = t.wood:Lerp(rgb(236, 178, 116), 0.4)
		local post = t.wood:Lerp(t.haze, 0.5)
		for n, p in room.platforms do
			local w, mid, y = p.x2 - p.x1, x0 + (p.x1 + p.x2) / 2, p.y
			block(parent, Vector3.new(mid, y - 0.2, 0), Vector3.new(w + 0.8, 0.4, 7), top)
			block(parent, Vector3.new(mid, y - 0.75, 0), Vector3.new(w, 0.7, 6.4), plank)
			for k = -1, 1 do
				local h = 0.4 + vary(i * 13 + n * 5 + k) * 0.6
				local at = Vector3.new(mid + k * w * 0.33 + 0.5, y - 0.4 - h / 2, 3.35)
				block(parent, at, Vector3.new(1.5, h, 0.2), top)
			end
			for _, side in { -1, 1 } do
				local x = mid + side * (w / 2 - 1.6)
				block(parent, Vector3.new(x, y / 2 - 0.6, -5.6), Vector3.new(0.8, y - 1, 0.8), post)
			end
		end
	end
end

--------------------------------------------------------------- divisas

-- Portal de duas árvores com copa: marca onde começa a próxima sala.
local function buildGate(parent: Instance, x: number, t: Theme, nextT: Theme)
	local wood = t.wood:Lerp(rgb(52, 36, 48), 0.3)
	local leaf = t.leaf:Lerp(nextT.leaf, 0.5):Lerp(rgb(40, 44, 60), 0.15)
	for _, side in { -1, 1 } do
		local tx = x + side * 5
		block(parent, Vector3.new(tx, 9, -7), Vector3.new(2.4, 19, 1.4), wood, side * -2)
		beam(parent, tx, 2.4, tx + side * 2.4, 0, -6.9, 1.1, wood)
		beam(parent, tx, 14, x + side * 0.6, 18.2, -7.1, 1.4, wood)
		local glow = if side < 0 then t.glow else nextT.glow
		hang(parent, Vector3.new(tx - side * 2.2, 15.2, -6.4), 3.6, wood, glow)
		block(parent, Vector3.new(x + side * 6, 20.6, -6.7), Vector3.new(6, 5, 1), leaf, side * 14)
	end
	local light = leaf:Lerp(rgb(255, 255, 210), 0.14)
	block(parent, Vector3.new(x, 21.6, -6.5), Vector3.new(8.5, 5.4, 1), light)
end

-------------------------------------------------------------- enfeites

local function bush(parent: Instance, x: number, size: number, color: Color3)
	block(parent, Vector3.new(x, size * 0.3, -8), Vector3.new(size * 1.7, size, 1), color, 6)
	local light = color:Lerp(rgb(255, 255, 220), 0.12)
	block(
		parent,
		Vector3.new(x + size * 0.35, size * 0.55, -7.7),
		Vector3.new(size, size, 0.4),
		light,
		38
	)
end

local function mushroom(parent: Instance, x: number, h: number, stem: Color3, cap: Color3)
	local w = h * 0.95
	block(parent, Vector3.new(x, h * 0.42, -8), Vector3.new(h * 0.2, h * 0.86, 1), stem)
	block(parent, Vector3.new(x, h * 0.84, -7.7), Vector3.new(w, h * 0.2, 1.2), cap)
	block(parent, Vector3.new(x, h * 1.0, -7.8), Vector3.new(w * 0.66, h * 0.16, 1), cap)
	local spot = cap:Lerp(rgb(255, 255, 255), 0.4)
	block(
		parent,
		Vector3.new(x - w * 0.24, h * 0.85, -7),
		Vector3.new(h * 0.12, h * 0.1, 0.2),
		spot
	)
	block(
		parent,
		Vector3.new(x + w * 0.16, h * 0.96, -7),
		Vector3.new(h * 0.15, h * 0.11, 0.2),
		spot
	)
end

local function flower(parent: Instance, x: number, h: number, stem: Color3, color: Color3)
	block(parent, Vector3.new(x, h / 2, -6.4), Vector3.new(0.18, h, 0.2), stem)
	block(parent, Vector3.new(x, h, -6.2), Vector3.new(0.7, 0.7, 0.2), color, 45)
end

local PROPS: { (Folder, number, Theme) -> () } = {
	function(parent, x0, t) -- cerca, moitas e flores
		local wood, leaf = t.wood:Lerp(t.haze, 0.45), t.leaf:Lerp(t.haze, 0.35)
		for n = 0, 3 do
			block(parent, Vector3.new(x0 + 11 + n * 4, 1.6, -7), Vector3.new(0.8, 3.4, 0.6), wood)
		end
		block(parent, Vector3.new(x0 + 17, 2.4, -7.2), Vector3.new(15, 0.5, 0.4), wood)
		block(parent, Vector3.new(x0 + 17, 1.2, -7.2), Vector3.new(15, 0.5, 0.4), wood)
		bush(parent, x0 + 3, 4, leaf)
		bush(parent, x0 + 33, 3, leaf)
		bush(parent, x0 + 66, 3.6, leaf)
		for n, x in { 28, 38, 61, 70 } do
			flower(parent, x0 + x, 1.3 + n % 2 * 0.6, leaf, t.glow:Lerp(t.haze, 0.25))
		end
	end,
	function(parent, x0, t) -- cogumelos gigantes
		local stem = rgb(232, 220, 214):Lerp(t.haze, 0.4)
		local cap = t.glow:Lerp(t.haze, 0.4)
		mushroom(parent, x0 + 11, 10, stem, cap)
		mushroom(parent, x0 + 40, 13, stem, rgb(150, 150, 200):Lerp(t.haze, 0.35))
		mushroom(parent, x0 + 70, 8, stem, cap)
		mushroom(parent, x0 + 35, 4, stem, cap)
		mushroom(parent, x0 + 46, 3, stem, cap)
	end,
	function(parent, x0, t) -- troncos altos com galhos
		local wood, leaf = t.wood:Lerp(t.haze, 0.42), t.leaf:Lerp(t.haze, 0.35)
		for n, x in { 30, 51, 71 } do
			local side = if n % 2 == 0 then -1 else 1
			block(parent, Vector3.new(x0 + x, 20, -9), Vector3.new(3, 42, 1), wood)
			beam(parent, x0 + x, 10, x0 + x + side * 8, 15, -8.8, 1, wood)
			beam(parent, x0 + x, 15, x0 + x - side * 6, 18.5, -8.8, 0.8, wood)
			block(
				parent,
				Vector3.new(x0 + x + side * 9, 16, -8.4),
				Vector3.new(5, 3, 0.6),
				leaf,
				12
			)
			block(
				parent,
				Vector3.new(x0 + x - side * 7, 19.4, -8.4),
				Vector3.new(6, 3.4, 0.6),
				leaf,
				-10
			)
		end
		bush(parent, x0 + 10, 3, leaf)
		bush(parent, x0 + 42, 2.6, leaf)
	end,
	function(parent, x0, t) -- arcos de raiz e cristais
		local wood = t.wood:Lerp(t.haze, 0.35)
		for n, x in { 14, 40, 63 } do
			local w, h = 9 + n % 2 * 2, 9 + n % 2 * 3
			local cx = x0 + x
			beam(parent, cx - w, -0.5, cx - w * 0.6, h * 0.7, -8, 2, wood)
			beam(parent, cx - w * 0.6, h * 0.7, cx + w * 0.1, h, -8, 1.8, wood)
			beam(parent, cx + w * 0.1, h, cx + w * 0.75, h * 0.62, -8, 1.6, wood)
			beam(parent, cx + w * 0.75, h * 0.62, cx + w, -0.5, -8, 1.3, wood)
		end
		local crystal = t.glow:Lerp(t.haze, 0.3)
		for n, x in { 27, 29, 52, 70 } do
			local h = 2.2 + vary(n + 40) * 2
			local tilt = (vary(n + 60) - 0.5) * 40
			block(
				parent,
				Vector3.new(x0 + x, h * 0.4, -6.6),
				Vector3.new(0.9, h, 0.6),
				crystal,
				tilt
			)
		end
	end,
	function(parent, x0, t) -- árvore anciã ao fundo e pedras em volta
		local wood, leaf = t.wood:Lerp(t.haze, 0.5), t.leaf:Lerp(t.haze, 0.45)
		local cx = x0 + 40
		block(parent, Vector3.new(cx, 10, -10), Vector3.new(9, 22, 1), wood)
		for _, side in { -1, 1 } do
			beam(parent, cx + side * 4, 5, cx + side * 9, -0.5, -9.9, 2.6, wood)
			beam(parent, cx + side * 3, 13, cx + side * 14, 18, -9.9, 2, wood)
			block(
				parent,
				Vector3.new(cx + side * 14, 20, -9.4),
				Vector3.new(12, 6, 0.6),
				leaf,
				side * 8
			)
		end
		block(parent, Vector3.new(cx, 22, -9.2), Vector3.new(20, 7, 0.6), leaf)
		block(
			parent,
			Vector3.new(cx, 9, -9.3),
			Vector3.new(3.4, 5, 0.3),
			wood:Lerp(rgb(40, 24, 40), 0.35)
		)
		block(
			parent,
			Vector3.new(cx, 8.6, -9.1),
			Vector3.new(1.6, 3, 0.2),
			t.glow:Lerp(t.haze, 0.2)
		)
		for _, x in { 25, 32, 48, 55 } do
			local top = Vector3.new(x0 + x, 19, -8.6)
			hang(parent, top, 3 + vary(x) * 3, wood, t.glow:Lerp(t.haze, 0.3))
		end
		local stone = rgb(134, 122, 142):Lerp(t.haze, 0.35)
		for n, x in { 8, 27, 53, 72 } do
			local h = 4 + n % 2 * 1.6
			local at = Vector3.new(x0 + x, h / 2 - 0.3, -7)
			block(parent, at, Vector3.new(2.4, h, 0.8), stone, (vary(n + 9) - 0.5) * 14)
			local mark = Vector3.new(x0 + x, h * 0.6, -6.5)
			block(parent, mark, Vector3.new(0.6, 0.6, 0.1), t.glow:Lerp(t.haze, 0.2), 45)
		end
	end,
}

--------------------------------------------------------- fundo e paralaxe

-- Percorre uma camada inteira, com sobra nas pontas para telas largas.
local function each(follow: number, step: number, draw: (number, number) -> ())
	local n = 0
	for x = -LAYER_MARGIN, LENGTH * (1 - follow) + LAYER_MARGIN, step do
		n += 1
		draw(x, n)
	end
end

local function newLayer(parent: Instance, name: string, follow: number, draw: (Paint) -> ())
	local folder = Instance.new("Folder")
	folder.Name = name
	local layer: Layer = { follow = follow, parts = {}, base = {}, frames = {}, dyes = {} }
	draw(function(at, size, kind, fade, degrees)
		local p = block(folder, at, size, THEMES[1].haze, degrees)
		table.insert(layer.parts, p)
		table.insert(layer.base, p.CFrame)
		table.insert(layer.frames, p.CFrame)
		table.insert(layer.dyes, { kind = kind, fade = fade })
	end)
	folder.Parent = parent
	table.insert(layers, layer)
end

local function floorStrip(paint: Paint, follow: number, z: number, top: number, fade: number)
	each(follow, 30, function(x, n)
		local h = top + vary(n + z) * 1.6
		paint(Vector3.new(x, h - 15, z), Vector3.new(30.1, 30, 1), "leaf", fade)
	end)
end

-- Silhuetas da camada do meio: dois blocos para cada, conforme a sala.
local MIDDLE: { (Paint, number, number) -> () } = {
	function(paint, x, n) -- árvores com copa
		local w, h = 1.4 + vary(n + 11) * 1.4, 15 + vary(n + 23) * 7
		paint(Vector3.new(x, h / 2, -34), Vector3.new(w, h, 1), "wood", 0.72)
		local crown = Vector3.new(8 + vary(n) * 4, 6, 1)
		paint(Vector3.new(x, h + 1, -33 + n % 2), crown, "leaf", 0.7, (vary(n + 3) - 0.5) * 24)
	end,
	function(paint, x, n) -- cogumelos
		local h, w = 7 + vary(n + 23) * 9, 7 + vary(n) * 5
		paint(Vector3.new(x, h / 2, -34), Vector3.new(1.6, h, 1), "light", 0.6)
		paint(Vector3.new(x, h, -33 + n % 2), Vector3.new(w, 2.6, 1), "glow", 0.68)
	end,
	function(paint, x, n) -- troncos sem fim com um galho carregado
		local y = 9 + vary(n + 23) * 11
		paint(Vector3.new(x, 20, -34), Vector3.new(2 + vary(n + 11), 46, 1), "wood", 0.72)
		paint(Vector3.new(x + 2.5, y, -33 + n % 2), Vector3.new(9, 2.6, 1), "leaf", 0.6, 6)
	end,
	function(paint, x, n) -- raízes que descem do teto
		local y = 7 + vary(n + 23) * 9
		paint(Vector3.new(x, y + 20, -34), Vector3.new(2.4, 32, 1), "wood", 0.62, 4)
		paint(Vector3.new(x - 1, y + 3, -33.4), Vector3.new(1, 8, 1), "wood", 0.62, 10)
	end,
	function(paint, x, n) -- colunas de um templo antigo
		local h = 6 + vary(n + 23) * 9
		paint(Vector3.new(x, h / 2, -34), Vector3.new(2.6, h, 1), "wood", 0.66)
		paint(Vector3.new(x, h, -33 + n % 2), Vector3.new(4.6, 1.4, 1), "wood", 0.6)
	end,
}

-- Camada de perto: um desenho por sala. `cx` é o meio da sala nesta camada.
local NEAR: { (Paint, number) -> () } = {
	function(paint, cx)
		for n, dx in { -21, -3, 17 } do
			paint(Vector3.new(cx + dx, 20, -19), Vector3.new(3, 42, 1), "wood", 0.58)
			local tilt = (vary(n + 8) - 0.5) * 20
			paint(Vector3.new(cx + dx + 2, 22.5, -18), Vector3.new(13, 5, 0.6), "leaf", 0.5, tilt)
			paint(Vector3.new(cx + dx + 9, 1.4, -18), Vector3.new(6, 4, 0.6), "leaf", 0.5, 24)
		end
	end,
	function(paint, cx)
		for n, dx in { -23, -6, 15 } do
			local h = 13 + n % 2 * 5
			paint(Vector3.new(cx + dx, h / 2, -19), Vector3.new(2.8, h, 1), "light", 0.45)
			paint(Vector3.new(cx + dx, h, -18), Vector3.new(15, 3, 0.8), "glow", 0.56)
			paint(Vector3.new(cx + dx, h + 2.4, -18.4), Vector3.new(9.5, 2.4, 0.8), "glow", 0.5)
		end
	end,
	function(paint, cx)
		for n, dx in { -20, 14 } do
			paint(Vector3.new(cx + dx, 20, -19), Vector3.new(4.6, 46, 1), "wood", 0.55)
			local at = Vector3.new(cx + dx + 5, 21 - n, -18)
			paint(at, Vector3.new(17, 5, 0.6), "leaf", 0.4, 5)
		end
		for n, dx in { -8, 4, 24 } do -- nuvens
			local y = 9 + n * 2.6
			paint(Vector3.new(cx + dx, y, -20), Vector3.new(11, 2, 0.6), "light", 0.1)
			paint(Vector3.new(cx + dx + 1, y + 1.4, -20.4), Vector3.new(6, 2, 0.6), "light", 0.1)
		end
	end,
	function(paint, cx)
		for n = 0, 4 do -- teto irregular
			local y = 19 + vary(n + 50) * 4
			paint(
				Vector3.new(cx - 30 + n * 15, y + 12, -18),
				Vector3.new(15.6, 24, 1),
				"wood",
				0.22
			)
		end
		for n, dx in { -16, 5, 20 } do -- cristais grandes
			local at, size = Vector3.new(cx + dx, 2.5, -17.6), Vector3.new(2, 9, 0.6)
			paint(at, size, "glow", 0.56, 14)
			paint(at + Vector3.new(2, -1, 0.4), size * 0.7, "glow", 0.48, -18)
			paint(Vector3.new(cx + dx - 6, 15, -18.6), Vector3.new(1.4, 14, 1), "wood", 0.3, n * 4)
		end
	end,
	function(paint, cx)
		for _, dx in { -23, 21 } do -- portais de pedra
			for _, side in { -1, 1 } do
				local at = Vector3.new(cx + dx + side * 5, 7, -19)
				paint(at, Vector3.new(2.6, 15, 1), "wood", 0.5)
			end
			paint(Vector3.new(cx + dx, 15, -18.6), Vector3.new(15, 2.4, 1), "wood", 0.45)
			paint(Vector3.new(cx + dx, 17, -18.8), Vector3.new(8, 2, 1), "wood", 0.5)
		end
	end,
}

local function buildBackground(parent: Instance)
	local far = followFor(SPEED.far, -51)
	newLayer(parent, "Longe", far, function(paint)
		each(far, 9, function(x, n)
			local size, y = 11 + vary(n) * 5, 4 + vary(n + 70) * 5
			-- quadrado girado: só a ponta aparece, como a copa de um pinheiro
			local at = Vector3.new(x, y, -52 + n % 2)
			paint(at, Vector3.new(size, size, 0.6), "leaf", 0.82, 45)
		end)
		floorStrip(paint, far, -49, 4, 0.76)
	end)
	local middle = followFor(SPEED.middle, -33)
	newLayer(parent, "Meio", middle, function(paint)
		each(middle, 15, function(x, n)
			local room = math.clamp(math.floor(x / (WIDTH * (1 - middle))) + 1, 1, ROOMS)
			MIDDLE[(room - 1) % #MIDDLE + 1](paint, x + (vary(n + 5) - 0.5) * 6, n)
		end)
		floorStrip(paint, middle, -31, 2.4, 0.64)
	end)
	local near = followFor(SPEED.near, -18)
	newLayer(parent, "Perto", near, function(paint)
		for room = 1, ROOMS do
			NEAR[(room - 1) % #NEAR + 1](paint, (room - 0.5) * WIDTH * (1 - near))
		end
		floorStrip(paint, near, -16, 0.9, 0.5)
	end)
	-- céu em faixas, preso à tela, do tom da névoa até a cor lá de cima
	newLayer(parent, "Céu", 1, function(paint)
		local y = -40
		for n = 1, SKY_BANDS do
			local h = if n == 1 then 46 elseif n == SKY_BANDS then 120 else 3.6
			local fade = 1 - (n - 1) / (SKY_BANDS - 1)
			paint(Vector3.new(0, y + h / 2, -62), Vector3.new(260, h, 1), "sky", fade)
			y += h
		end
	end)
	for i = 1, 2 do
		disc[i] = block(parent, Vector3.zero, Vector3.one, THEMES[1].haze)
	end
end

------------------------------------------------------------------ frente

-- Regra: a frente nunca esconde a luta. A copa fica acima das cabeças, o mato fica
-- na faixa de terra, e só o que cruza a tela passa pelo meio: fino, bem
-- transparente e quase invisível perto de quem está em `avoid`.
local FRONT_Z = 14
local EDGE_CLEAR, CROSS_CLEAR, GHOST = 0.3, 0.68, 0.94
local AVOID = 4 -- studs de folga em volta de cada um
local HEADS = 19.5 -- altura da cabeça de quem está na plataforma mais alta
local PIECES = 3 -- blocos por desenho

-- Penduradas na beirada de cima. Todas passam da tela, para não parecerem soltas.
local TOPS: { (number) -> { Shape } } = {
	function(n) -- pontas de folha
		local s = 5 + vary(n) * 2
		return {
			{ x = 0, y = 0, w = s, h = s, deg = 45 },
			{ x = s * 0.85, y = 0.7, w = s * 0.8, h = s * 0.8, deg = 38 },
			{ x = -s * 0.8, y = 0.9, w = s * 0.7, h = s * 0.7, deg = 52 },
		}
	end,
	function(n) -- cipós
		return {
			{ x = -2.5, y = 0, w = 0.5, h = 5 + vary(n) * 3, deg = 3 },
			{ x = 0, y = 0, w = 0.6, h = 8 + vary(n + 2) * 2, deg = -2 },
			{ x = 3, y = 0, w = 0.5, h = 3 + vary(n + 4) * 3, deg = 4 },
		}
	end,
	function(n) -- galho com folhas
		return {
			{ x = -1, y = 0.4, w = 18, h = 0.9, deg = 14 + vary(n) * 6 },
			{ x = -7, y = -1.2, w = 3, h = 3, deg = 50 },
			{ x = -3, y = -0.4, w = 3.6, h = 3.6, deg = 40 },
		}
	end,
	function(n) -- raízes
		return {
			{ x = -3, y = 1, w = 1.3, h = 8 + vary(n) * 3, deg = 12 },
			{ x = 0, y = 1, w = 1.7, h = 10 + vary(n + 2) * 2, deg = -5 },
			{ x = 3.4, y = 1, w = 1, h = 7 + vary(n + 4) * 3, deg = -16 },
		}
	end,
	function(n) -- hera
		return {
			{ x = -2, y = 0, w = 0.5, h = 6 + vary(n) * 3, deg = 2 },
			{ x = 1, y = 0, w = 4, h = 4, deg = 45 },
			{ x = 4.4, y = 0.4, w = 3, h = 3, deg = 45 },
		}
	end,
}

-- Nascem da beirada de baixo. `y` = 0 na beirada; a altura visível é ajustada para
-- caber na faixa de terra.
local BOTTOMS: { (number) -> { Shape } } = {
	function(n) -- capim
		return {
			{ x = -1.2, y = 0, w = 0.6, h = 6.4, deg = 26 },
			{ x = 0, y = 0, w = 0.7, h = 7 + vary(n), deg = -4 },
			{ x = 1.2, y = 0, w = 0.6, h = 6, deg = -32 },
		}
	end,
	function(n) -- cogumelos
		local h = 4 + vary(n) * 2
		return {
			{ x = 0, y = 0, w = 1.1, h = h },
			{ x = 0, y = h / 2, w = 4.6, h = 1.2 },
			{ x = 3.4, y = 0.6, w = 2.8, h = 1 },
		}
	end,
	function(n) -- folhas largas
		return {
			{ x = -2.4, y = -0.6, w = 3.6, h = 3.6, deg = 45 },
			{ x = 1, y = -0.4, w = 4 + vary(n), h = 4, deg = 45 },
			{ x = 4, y = -1, w = 3, h = 3, deg = 45 },
		}
	end,
	function(n) -- raízes
		return {
			{ x = -2, y = 0, w = 1.2, h = 7, deg = -52 },
			{ x = 1.6, y = 0, w = 1.5, h = 8, deg = 46 + vary(n) * 8 },
			{ x = 4.6, y = 0, w = 0.9, h = 5, deg = 20 },
		}
	end,
	function(n) -- pedras e capim
		return {
			{ x = -1.6, y = 0, w = 3, h = 4.6 + vary(n), deg = 8 },
			{ x = 1.6, y = 0, w = 2.4, h = 3.4, deg = -12 },
			{ x = 3.8, y = 0, w = 0.8, h = 6, deg = -26 },
		}
	end,
}

-- O que cruza a tela inteira; `y` conta do meio dela.
local CROSS: { (number) -> { Shape } } = {
	function() -- tronco com um galho
		return {
			{ x = 0, y = 0, w = 2.6, h = 46, deg = 2 },
			{ x = 3.6, y = 11, w = 8, h = 1, deg = 32 },
		}
	end,
	function() -- pé e chapéu de cogumelo gigante
		return {
			{ x = 0, y = 0, w = 2.8, h = 46, deg = -2 },
			{ x = -0.5, y = 14.5, w = 13, h = 3 },
		}
	end,
	function() -- galhos finos
		return {
			{ x = 0, y = 0, w = 1.3, h = 50, deg = -14 },
			{ x = 5, y = 8, w = 0.8, h = 14, deg = -46 },
		}
	end,
	function() -- raízes que se cruzam
		return {
			{ x = 0, y = 0, w = 1.8, h = 48, deg = 9 },
			{ x = 0, y = 0, w = 1, h = 48, deg = -7 },
		}
	end,
	function() -- coluna
		return {
			{ x = 0, y = 0, w = 3, h = 46 },
			{ x = 0, y = 14, w = 4.6, h = 1.4 },
		}
	end,
}

local function newLane(
	parent: Instance,
	place: string,
	speed: number,
	step: number,
	count: number,
	pieces: number,
	list: { (number) -> { Shape } }
)
	local lane: Lane =
		{ follow = followFor(speed, FRONT_Z), step = step, place = place, list = list, slots = {} }
	for i = 1, count do
		local parts: { Part } = {}
		for n = 1, pieces do
			local p = block(parent, Vector3.zero, Vector3.one, Color3.new())
			p.Transparency = 1
			parts[n] = p
			table.insert(frontParts, p)
			table.insert(frontFrames, CFrame.identity)
		end
		lane.slots[i] = { index = math.huge, parts = parts, shapes = {}, alpha = 0, k = 0 }
	end
	table.insert(lanes, lane)
end

local function buildFront(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Frente"
	newLane(folder, "top", SPEED.edge, 23, 4, PIECES, TOPS)
	newLane(folder, "bottom", SPEED.edge, 23, 4, PIECES, BOTTOMS)
	newLane(folder, "cross", SPEED.cross, 62, 2, 2, CROSS)
	folder.Parent = parent
end

-- Um desenho novo entrou pela beirada da tela: veste as peças que tinham saído.
local function dressSlot(lane: Lane, slot: Slot, index: number)
	slot.index = index
	slot.k = 0 -- refaz os tamanhos
	local seenAt = index * lane.step / (1 - lane.follow) -- ponto do mapa
	local room = math.clamp(math.floor(seenAt / WIDTH) + 1, 1, ROOMS)
	local t = themeOf(room)
	slot.shapes = lane.list[(room - 1) % #lane.list + 1](index)
	local color = (if lane.place == "cross" then t.wood else t.leaf):Lerp(rgb(20, 18, 34), 0.72)
	for _, part in slot.parts do
		part.Color = color
	end
end

local function moveFront(camX: number, dt: number, avoid: { number }?)
	local camera = Workspace.CurrentCamera
	local at = camera.CFrame.Position
	if at.Z < FRONT_Z * 2 then
		return -- a câmera ainda não foi para o lugar
	end
	local seen = 2 * at.Z * math.tan(math.rad(camera.FieldOfView / 2))
	local scale = at.Z / math.max(1, at.Z - FRONT_Z) -- a frente aparece um tico maior
	local tall = seen / scale -- altura da tela no plano da frente
	local k = tall / 31
	local show = math.clamp((seen - 14) / 6, 0, 1) -- some na tela de armadura
	local bottom = at.Y - seen / 2
	if show == 1 and math.abs(seen - lastSeen) < 0.01 then -- fora do vaivém do zoom
		groundShare = math.max(groundShare, -bottom / seen)
	end
	lastSeen = seen
	local rise = math.max(0, bottom + groundShare * seen) -- a câmera sobe com a heroína no alto
	-- de perto não sobra tela acima das cabeças: a copa some
	local roof = math.clamp((seen * (1 - groundShare) - HEADS) / 3, 0, 1)
		* (1 - 0.8 * math.clamp(rise / 3, 0, 1))
	-- faixa de terra no plano da frente, com folga abaixo do pé
	local soil = math.max(0.1, (groundShare * seen - 1.1) / scale)
	local ease = 1 - math.exp(-9 * dt)

	local count = 0
	for _, lane in lanes do
		local place = lane.place
		local base = if place == "top"
			then at.Y + tall / 2
			elseif place == "bottom" then at.Y - rise * scale - tall / 2
			else at.Y
		local clear = if place == "cross"
			then CROSS_CLEAR
			elseif place == "top" then 1 - (1 - EDGE_CLEAR) * roof
			else EDGE_CLEAR
		local middle = camX * (1 - lane.follow) -- o que está no meio da tela
		local first = math.ceil(middle / lane.step - #lane.slots / 2)
		for index = first, first + #lane.slots - 1 do
			local slot = lane.slots[index % #lane.slots + 1]
			local fresh = slot.index ~= index
			if fresh then
				dressSlot(lane, slot, index)
			end
			local x = index * lane.step + camX * lane.follow
			local want = clear
			if place == "cross" then
				local onMap = camX + (x - camX) * scale
				local reach = slot.shapes[1].w * k / 2 + AVOID
				if not avoid then
					want = GHOST
				else
					for _, other in avoid do
						if math.abs(other - onMap) < reach then
							want = GHOST
						end
					end
				end
			end
			local alpha = (1 - want) * show
			slot.alpha = if fresh then alpha else slot.alpha + (alpha - slot.alpha) * ease
			-- o mato encolhe para caber na terra: 4 studs é o mais alto dos desenhos
			local size = if place == "bottom" then math.min(k, soil / 4) else k
			local resize = math.abs(slot.k - size) > 0.01
			if resize then
				slot.k = size
			end
			for i, part in slot.parts do
				local shape = slot.shapes[i]
				count += 1
				if resize then
					part.Size = Vector3.new(shape.w * size, shape.h * size, 0.2)
				end
				frontParts[count] = part
				frontFrames[count] = CFrame.new(
					x + shape.x * size,
					base + shape.y * size,
					FRONT_Z + i * 0.3
				) * CFrame.Angles(0, 0, math.rad(shape.deg or 0))
				local transparency = 1 - slot.alpha
				if math.abs(part.Transparency - transparency) > 0.01 then
					part.Transparency = transparency
				end
			end
		end
	end
	Workspace:BulkMoveTo(frontParts, frontFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

--------------------------------------------------------- imagem de fundo

-- Um painel parado na tela, com uma imagem por sala que tiver. Só é criado quando
-- existe alguma em THEMES; o céu de blocos continua atrás.
local function buildBackdrop(parent: Instance)
	local found = false
	for room = 1, ROOMS do
		found = found or themeOf(room).image ~= nil
	end
	if not found then
		return
	end
	local panel = block(parent, Vector3.zero, Vector3.one, Color3.new())
	panel.Transparency = 1
	backdrop = panel
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Back -- o lado virado para a câmera
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 20
	surface.LightInfluence = 0 -- cores iguais às do desenho
	surface.Parent = panel
	for room = 1, ROOMS do
		local id = themeOf(room).image
		if id then
			local label = Instance.new("ImageLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.ScaleType = Enum.ScaleType.Crop
			label.ImageTransparency = 1
			label.Image = id
			label.Parent = surface
			table.insert(pictures, { room = room, label = label })
		end
	end
end

local function moveBackdrop()
	local panel = backdrop
	if not panel then
		return
	end
	local camera = Workspace.CurrentCamera
	local at, view = camera.CFrame.Position, camera.ViewportSize
	local tall = 2 * (at.Z + 60) * math.tan(math.rad(camera.FieldOfView / 2)) * 1.04
	local size = Vector3.new(tall * math.max(1, view.X / math.max(1, view.Y)), tall, 0.1)
	if (panel.Size - size).Magnitude > 0.1 then
		panel.Size = size
	end
	panel.CFrame = CFrame.new(at.X, at.Y, -60)
end

local function buildMotes(parent: Instance)
	for i = 1, MOTES do
		local size = 0.28 + vary(i + 200) * 0.3
		motes[i] = block(parent, Vector3.zero, Vector3.new(size * 1.5, size, 0.1), Color3.new())
		moving[i], movingTo[i] = motes[i], CFrame.identity
	end
end

-- Tudo que se mexe sozinho: umas 25 peças numa chamada só.
local function moveAmbient(camX: number, dt: number)
	clock += dt
	drifted += drift * dt
	for i = 1, MOTES do
		local depth = 0.75 + vary(i) * 0.4 -- cada um numa velocidade: dá profundidade
		local sway = math.sin(clock * (0.6 + vary(i + 40)) + i) * drift.Z
		local x = vary(i + 80) * MOTE_W + drifted.X * depth + sway - camX * (1 - 0.15 * depth)
		local y = vary(i + 120) * MOTE_H + drifted.Y * depth
		movingTo[i] = CFrame.new(camX + x % MOTE_W - MOTE_W / 2, y % MOTE_H, -5.8 - i * 0.02)
			* CFrame.Angles(0, 0, sway + i)
	end
	local count = MOTES
	for _, s in swings do
		if math.abs(s.x - camX) < 36 then
			count += 1
			local angle = math.sin(clock * 1.3 + s.x) * 0.09
			moving[count] = s.part
			movingTo[count] = s.pivot * CFrame.Angles(0, 0, angle) * s.arm
		end
	end
	for i = #moving, count + 1, -1 do
		moving[i], movingTo[i] = nil, nil
	end
	Workspace:BulkMoveTo(moving, movingTo, Enum.BulkMoveMode.FireCFrameChanged)
end

-- O fundo inteiro tem a cor da sala em que a câmera está e troca perto da divisa.
local function dyeBackground(x: number)
	local boundary = math.clamp(math.round(x / WIDTH), 1, ROOMS - 1)
	local k = math.clamp((x - boundary * WIDTH) / (BLEND * 2) + 0.5, 0, 1)
	local mix = boundary + k * k * (3 - 2 * k)
	if mix == lastMix then
		return
	end
	lastMix = mix
	local a, b, m = themeOf(boundary), themeOf(boundary + 1), mix - boundary
	local haze = a.haze:Lerp(b.haze, m)
	local colors = {
		sky = a.sky:Lerp(b.sky, m),
		leaf = a.leaf:Lerp(b.leaf, m),
		wood = a.wood:Lerp(b.wood, m),
		glow = a.glow:Lerp(b.glow, m),
		light = haze:Lerp(rgb(255, 255, 255), 0.4),
	}
	for _, layer in layers do
		for i, dye in layer.dyes do
			layer.parts[i].Color = colors[dye.kind]:Lerp(haze, dye.fade)
		end
	end
	discAt = a.disc:Lerp(b.disc, m)
	for _, part in disc do
		part.Color = colors.light:Lerp(colors.glow, 0.12)
		part.Size = Vector3.new(discAt.Z, discAt.Z, 0.4)
	end
	local covered = 0 -- quanto a imagem já tampa o céu de blocos
	for _, picture in pictures do
		local shown = if picture.room == boundary
			then 1 - m
			elseif picture.room == boundary + 1 then m
			else 0
		picture.label.ImageTransparency = 1 - shown
		covered += shown
	end
	for _, part in disc do
		part.Transparency = covered
	end
	drift = a.drift:Lerp(b.drift, m)
	local moteColor = a.mote:Lerp(b.mote, m):Lerp(haze, 0.15)
	for _, part in motes do
		part.Color = moteColor
	end
end

-------------------------------------------------------------------- uso

function World.build()
	if root then
		root:Destroy()
	end
	table.clear(layers)
	table.clear(disc)
	table.clear(swings)
	table.clear(motes)
	table.clear(moving)
	table.clear(movingTo)
	table.clear(lanes)
	table.clear(frontParts)
	table.clear(frontFrames)
	table.clear(pictures)
	backdrop = nil
	groundShare = 0
	lastCam, lastMix = math.huge, 0

	local world = Instance.new("Folder")
	world.Name = "Cenario"
	root = world
	buildBackground(world)
	buildBackdrop(world)
	buildMotes(world)
	buildFront(world)
	buildGround(world)
	buildPlatforms(world)
	for i = 1, ROOMS do
		local t = themeOf(i)
		PROPS[(i - 1) % #PROPS + 1](world, (i - 1) * WIDTH, t)
		if i < ROOMS then
			buildGate(world, i * WIDTH, t, themeOf(i + 1))
		end
	end
	world.Parent = Workspace
	World.update(WIDTH / 4, 0)
end

-- avoid: x da heroína, dos monstros vivos e dos tiros inimigos. O que passa na
-- frente da câmera quase some perto deles; sem a lista, fica sempre quase invisível.
function World.update(camX: number, dt: number, avoid: { number }?)
	moveAmbient(camX, dt)
	moveFront(camX, dt, avoid)
	moveBackdrop()
	if math.abs(camX - lastCam) < MIN_MOVE then
		return
	end
	lastCam = camX
	for _, layer in layers do
		local offset = Vector3.new(camX * layer.follow, 0, 0)
		for i, cf in layer.base do
			layer.frames[i] = cf + offset
		end
		Workspace:BulkMoveTo(layer.parts, layer.frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	dyeBackground(camX)
	-- dois quadrados cruzados fazem o disco do sol e da lua
	for i, part in disc do
		part.CFrame = CFrame.new(camX + discAt.X, discAt.Y, -58 + i * 0.1)
			* CFrame.Angles(0, 0, i * math.pi / 4)
	end
end

return World
