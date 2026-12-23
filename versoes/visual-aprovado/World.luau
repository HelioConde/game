--!strict
-- Cenário da floresta encantada, em blocos provisórios.
-- Perto (z de -5 a 5): chão e plataformas. Logo atrás (z -6 a -10): portais e
-- enfeites. Fundo (z -16 a -62): camadas que andam mais devagar que a câmera.
-- Quanto mais longe, mais a cor se mistura com a névoa da sala.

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
local MIN_MOVE = 0.03 -- menos que isso não chega a um pixel

type Theme = {
	haze: Color3, -- névoa perto do chão
	sky: Color3, -- cor lá em cima
	grass: Color3,
	dirt: Color3,
	leaf: Color3,
	wood: Color3,
	glow: Color3, -- flores, cogumelos e lanternas
}
type Layer = {
	follow: number, -- 0 = preso ao mapa, 1 = preso à tela
	parts: { BasePart },
	base: { CFrame },
	frames: { CFrame },
	dyes: { { kind: string, fade: number } }, -- cor de cada bloco e quanto de névoa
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
	},
	{ -- Clareira dos Cogumelos: lilás
		haze = rgb(184, 176, 216),
		sky = rgb(124, 128, 194),
		grass = rgb(96, 172, 122),
		dirt = rgb(98, 78, 88),
		leaf = rgb(96, 128, 156),
		wood = rgb(120, 98, 116),
		glow = rgb(232, 128, 152),
	},
	{ -- Galhos Altos: céu aberto
		haze = rgb(176, 214, 232),
		sky = rgb(96, 158, 212),
		grass = rgb(134, 190, 80),
		dirt = rgb(122, 92, 60),
		leaf = rgb(104, 164, 84),
		wood = rgb(138, 104, 74),
		glow = rgb(246, 186, 92),
	},
	{ -- Raízes Profundas: escuro, com brilho azul
		haze = rgb(102, 116, 152),
		sky = rgb(56, 62, 100),
		grass = rgb(74, 142, 124),
		dirt = rgb(72, 60, 72),
		leaf = rgb(58, 98, 108),
		wood = rgb(98, 78, 88),
		glow = rgb(116, 222, 226),
	},
	{ -- Coração da Floresta: entardecer
		haze = rgb(200, 162, 188),
		sky = rgb(118, 88, 148),
		grass = rgb(150, 164, 76),
		dirt = rgb(98, 68, 62),
		leaf = rgb(152, 94, 124),
		wood = rgb(108, 76, 88),
		glow = rgb(255, 204, 122),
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
		for n = 1, 2 do
			local x = (i - 1) * WIDTH + (n - 0.5) * WIDTH / 2 + (vary(i * 53 + n) - 0.5) * 12
			local w, y = 1 + vary(i * 11 + n) * 1.4, -2.4 - vary(i * 3 + n) * 1.2
			block(parent, Vector3.new(x, y, 4.8), Vector3.new(w, 0.6, 0.2), stone)
		end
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
				beam(parent, x, y - 3, x - side * 2.2, y - 1, -5.5, 0.5, post)
			end
		end
	end
end

--------------------------------------------------------------- divisas

-- Portal de duas árvores com copa: marca onde começa a próxima sala.
local function buildGate(parent: Instance, x: number, t: Theme, nextT: Theme)
	local wood = t.wood:Lerp(rgb(52, 36, 48), 0.3)
	local leaf = t.leaf:Lerp(nextT.leaf, 0.5)
	for _, side in { -1, 1 } do
		local tx = x + side * 5
		block(parent, Vector3.new(tx, 9, -7), Vector3.new(2.4, 19, 1.4), wood, side * -2)
		beam(parent, tx, 2.4, tx + side * 2.4, 0, -6.9, 1.1, wood)
		beam(parent, tx, 14, x + side * 0.6, 18.2, -7.1, 1.4, wood)
		local lamp = Vector3.new(tx - side * 2.2, 11.6, -6.4)
		block(parent, lamp + Vector3.new(0, 1.9, 0), Vector3.new(0.2, 2.6, 0.2), wood)
		block(parent, lamp, Vector3.new(1.1, 1.3, 0.8), if side < 0 then t.glow else nextT.glow)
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
		mushroom(parent, x0 + 40, 13, stem, rgb(134, 122, 204):Lerp(t.haze, 0.35))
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

local function buildBackground(parent: Instance)
	newLayer(parent, "Longe", 0.8, function(paint)
		each(0.8, 9, function(x, n)
			local size, y = 11 + vary(n) * 5, 5 + vary(n + 70) * 6
			-- quadrado girado: só a ponta aparece, como a copa de um pinheiro
			local at = Vector3.new(x, y, -52 + n % 2)
			paint(at, Vector3.new(size, size, 0.6), "leaf", 0.82, 45)
		end)
		floorStrip(paint, 0.8, -49, 4, 0.76)
	end)
	newLayer(parent, "Meio", 0.55, function(paint)
		each(0.55, 14, function(x, n)
			x += (vary(n + 5) - 0.5) * 6
			local w, h = 1.4 + vary(n + 11) * 1.4, 15 + vary(n + 23) * 7
			paint(Vector3.new(x, h / 2, -34), Vector3.new(w, h, 1), "wood", 0.72)
			local tilt = (vary(n + 3) - 0.5) * 24
			local crown = Vector3.new(8 + vary(n) * 4, 6, 1)
			paint(Vector3.new(x, h + 1, -33 + n % 2), crown, "leaf", 0.7, tilt)
		end)
		floorStrip(paint, 0.55, -31, 2.4, 0.64)
	end)
	newLayer(parent, "Perto", 0.3, function(paint)
		each(0.3, 23, function(x, n)
			x += (vary(n + 15) - 0.5) * 9
			local w, tilt = 2.4 + vary(n + 31) * 1.8, (vary(n + 8) - 0.5) * 20
			paint(Vector3.new(x, 20, -19), Vector3.new(w, 42, 1), "wood", 0.58)
			paint(
				Vector3.new(x + 3, 22.5, -17 + n % 2),
				Vector3.new(12, 5, 0.6),
				"leaf",
				0.55,
				tilt
			)
			paint(Vector3.new(x + 8, 1.4, -18), Vector3.new(5, 4, 0.6), "leaf", 0.55, 20 + tilt)
		end)
		floorStrip(paint, 0.3, -16, 0.9, 0.5)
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
	}
	for _, layer in layers do
		for i, dye in layer.dyes do
			layer.parts[i].Color = colors[dye.kind]:Lerp(haze, dye.fade)
		end
	end
end

-------------------------------------------------------------------- uso

function World.build()
	if root then
		root:Destroy()
	end
	table.clear(layers)
	lastCam, lastMix = math.huge, 0

	local world = Instance.new("Folder")
	world.Name = "Cenario"
	root = world
	buildBackground(world)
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

function World.update(camX: number, _dt: number)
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
end

return World
