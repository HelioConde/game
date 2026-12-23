--!strict
-- Bonecos provisórios de blocos: heroína, monstros e chefe. São poses, não
-- animação: o bastante para ler o aviso, o golpe e o impacto de longe.
--
-- Cada boneco é uma árvore de juntas; as poses só mexem nas juntas, então
-- qualquer roupa de Outfits.luau se move igual. Ângulos em graus: num membro
-- caído, 0 é para baixo, 90 é para a frente e 180 é para cima; no tronco e na
-- cabeça, + inclina para trás.
--
-- Virada para a esquerda, a figura é espelhada: rosto, peito e arco ficam
-- sempre do lado da câmera e toda pose é lida igual nos dois sentidos.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Outfits = require(ReplicatedStorage.Shared.Outfits)

export type View = {
	x: number,
	y: number,
	dir: number,
	state: string,
	t: number,
	dur: number,
	atk: string?,
	move: string,
	air: boolean,
	moving: boolean,
	hp: number, -- 0..1
	charge: number,
	blink: boolean,
	aim: number?, -- Hero.aim (radianos, + = para cima); sem ele, usa o ângulo da pose
}

type Block = { part: Part, joint: number, size: Vector3, offset: CFrame, flipped: CFrame }
type Joint = {
	parent: number,
	pivot: CFrame,
	flipped: CFrame,
	leans: boolean, -- tronco: inclina primeiro e torce depois
	rot: Vector3,
	goal: Vector3,
	world: CFrame,
}
type Bar = { back: Part, fill: Part, parts: { BasePart }, frames: { CFrame }, hp: number }
-- Corda, flechas encaixadas e brilho da ponta. Ficam fora do contorno preto.
type Bow = {
	top: Vector3, -- onde a corda prende, na junta "bow"
	bottom: Vector3,
	cords: { Part },
	arrows: { Part },
	glow: Part,
	parts: { BasePart },
	frames: { CFrame },
	pull: number, -- 0 solta .. 1 toda puxada
	drawn: number, -- último `pull` desenhado
	count: number, -- flechas na corda
	level: number, -- barras carregadas; -1 sem brilho
	atk: string?, -- de onde vêm os ângulos das flechas
	shownCount: number,
	shownLevel: number,
}

export type Doll = {
	kind: string,
	root: Folder,
	model: Model,
	highlight: Highlight,
	joints: { Joint },
	index: { [string]: number },
	blocks: { Block },
	parts: { BasePart },
	frames: { CFrame },
	bar: Bar?,
	bow: Bow?,
	tall: number,
	depth: number, -- z: a heroína fica na frente e o chefe atrás, para ninguém se esconder
	-- valores suavizados do corpo inteiro
	side: number, -- -1 esquerda .. 1 direita
	turn: number, -- quanto vira para a câmera
	roll: number, -- gira no plano da tela
	shift: Vector3, -- x frente, y cima
	stretch: Vector3,
	applied: Vector3, -- escala que já está nos tamanhos
	-- alvos deste quadro
	rate: number,
	goalTurn: number,
	goalRoll: number,
	goalShift: Vector3,
	goalStretch: Vector3,
	clock: number,
	lastX: number,
	lastY: number,
	vx: number,
	vy: number,
	flash: number,
	ghost: boolean,
}

local Doll = {}

local INK = Color3.fromRGB(20, 16, 30)
local WHITE = Color3.new(1, 1, 1)
local DANGER = Color3.fromRGB(255, 30, 40)
local ONE = Vector3.one
local ZERO = Vector3.zero

local GLANCE = 22 -- a cabeça vira este tanto a mais que o corpo
local MAX_ARROWS = 5
local ARROW = 3.7 -- comprimento da flecha
local PULL = 1.35 -- quanto a corda recua
-- brilho da ponta: 0 = começando a carregar, depois um por barra cheia
local GLOW = {
	[0] = { size = 0.4, color = Color3.fromRGB(190, 240, 255) },
	{ size = 0.7, color = Color3.fromRGB(110, 225, 255) },
	{ size = 1.05, color = Color3.fromRGB(255, 220, 80) },
	{ size = 1.45, color = Color3.fromRGB(255, 120, 60) },
}

local v3 = Vector3.new

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function newPart(parent: Instance, color: Color3, size: Vector3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.Color = color
	p.Parent = parent
	return p
end

-- Posição e giro (em graus) de um bloco, no lado certo e no espelhado.
local function place(at: Vector3, turn: Vector3): (CFrame, CFrame)
	local r = turn * math.rad(1)
	return CFrame.new(at) * CFrame.Angles(r.X, r.Y, r.Z),
		CFrame.new(-at.X, at.Y, at.Z) * CFrame.Angles(r.X, -r.Y, -r.Z)
end

-- ---------------------------------------------------------------- montagem

type Kit = {
	joint: (name: string, parent: string?, x: number, y: number, z: number) -> (),
	-- bloco numa junta: tamanho, posição, cor e giro opcional em graus
	block: (
		joint: string,
		size: Vector3,
		offset: Vector3,
		color: Color3,
		turn: Vector3?
	) -> Part,
}

-- O corpo jogável vem todo de Outfits.luau; os blocos entram em Doll.dress.
local function buildHero(k: Kit)
	for _, j in Outfits.JOINTS do
		k.joint(j.name, j.parent, j.at[1], j.at[2], j.at[3])
	end
end

local function buildSlime(k: Kit)
	local blue, light, dark = rgb(70, 190, 245), rgb(150, 226, 255), rgb(26, 34, 70)
	k.joint("hips", nil, 0, 0, 0)
	k.block("hips", v3(3.2, 1.5, 2.8), v3(0, 0.78, 0), blue)
	k.block("hips", v3(2.6, 2.3, 2.3), v3(0, 1.17, 0), blue)
	k.block("hips", v3(1.6, 0.3, 1.4), v3(0, 2.4, 0), light)
	k.block("hips", v3(0.5, 0.3, 0.1), v3(-0.8, 1.95, -1.16), WHITE)
	for _, s in { 1, -1 } do
		k.block("hips", v3(0.42, 0.72, 0.12), v3(0.62 * s, 1.2, -1.42), dark)
		k.block("hips", v3(0.7, 0.18, 0.14), v3(0.62 * s, 1.72, -1.2), dark, v3(0, 0, 18 * s))
	end
	k.block("hips", v3(0.7, 0.22, 0.12), v3(0, 0.55, -1.42), dark)
	k.joint("leaf", "hips", 0, 2.5, 0)
	k.block("leaf", v3(0.18, 0.6, 0.18), v3(0, 0.3, 0), rgb(70, 130, 50))
	k.block("leaf", v3(0.9, 0.18, 0.5), v3(0.4, 0.65, 0), rgb(150, 215, 70), v3(0, 0, 25))
	k.block("leaf", v3(0.9, 0.18, 0.5), v3(-0.4, 0.65, 0), rgb(150, 215, 70), v3(0, 0, -25))
end

local function buildMushroom(k: Kit)
	local cream, cap, capDark = rgb(250, 232, 200), rgb(150, 84, 205), rgb(108, 54, 160)
	local spot, dark = rgb(255, 240, 160), rgb(44, 28, 56)
	k.joint("hips", nil, 0, 0.8, 0)
	k.joint("torso", "hips", 0, 0, 0)
	k.block("torso", v3(1.9, 1.9, 1.6), v3(0, 0.9, 0), cream)
	k.block("torso", v3(0.6, 0.18, 0.12), v3(0, 0.45, -0.8), dark)
	for _, s in { 1, -1 } do
		local leg = if s > 0 then "legR" else "legL"
		k.joint(leg, "hips", 0.5 * s, 0, 0)
		k.block(leg, v3(0.75, 0.8, 1), v3(0, -0.4, -0.1), capDark)
		k.block("torso", v3(0.34, 0.6, 0.12), v3(0.45 * s, 0.98, -0.8), dark)
		k.block("torso", v3(0.6, 0.18, 0.16), v3(0.48 * s, 1.4, -0.82), dark, v3(0, 0, 20 * s))
		local arm = if s > 0 then "armR" else "armL"
		k.joint(arm, "torso", 1.1 * s, 1.2, 0)
		k.block(arm, v3(0.55, 1, 0.55), v3(0, -0.4, 0), cream)
		k.block(arm, v3(0.85, 0.7, 0.85), v3(0, -1.05, 0), cream)
	end
	k.joint("cap", "torso", 0, 1.8, 0)
	k.block("cap", v3(4, 0.7, 3.6), v3(0, 0.25, 0), cap)
	k.block("cap", v3(3.3, 0.8, 2.9), v3(0, 0.85, 0), cap)
	k.block("cap", v3(2, 0.5, 1.8), v3(0, 1.45, 0), cap)
	k.block("cap", v3(3.4, 0.2, 3), v3(0, -0.12, 0), capDark)
	k.block("cap", v3(0.9, 0.6, 0.2), v3(-0.9, 0.8, -1.42), spot)
	k.block("cap", v3(0.6, 0.45, 0.2), v3(0.9, 0.35, -1.76), spot)
	k.block("cap", v3(0.8, 0.2, 0.7), v3(0.2, 1.68, 0), spot)
	for _, s in { 1, -1 } do
		k.block("cap", v3(0.2, 0.6, 0.9), v3(1.62 * s, 0.85, 0.2), spot)
	end
end

local function buildRaccoon(k: Kit)
	local fur, light, dark = rgb(150, 146, 160), rgb(232, 226, 222), rgb(52, 46, 62)
	local wood, scarf = rgb(150, 92, 50), rgb(90, 190, 90)
	k.joint("hips", nil, 0, 1.1, 0)
	k.joint("tail", "hips", 0, 0.3, 0.55)
	k.block("tail", v3(0.7, 0.7, 0.9), v3(0, 0, 0.4), fur)
	k.block("tail", v3(0.9, 0.9, 0.55), v3(0, 0, 1.05), dark)
	k.joint("tip", "tail", 0, 0, 1.3)
	k.block("tip", v3(1, 1, 0.6), v3(0, 0, 0.25), fur)
	k.block("tip", v3(0.95, 0.95, 0.5), v3(0, 0, 0.8), dark)
	k.block("tip", v3(0.7, 0.7, 0.5), v3(0, 0, 1.25), fur)

	k.joint("torso", "hips", 0, 0, 0)
	k.block("torso", v3(1.4, 1.5, 1.1), v3(0, 0.75, 0), fur)
	k.block("torso", v3(0.9, 1.05, 0.1), v3(0, 0.65, -0.56), light)
	k.block("torso", v3(1.5, 0.35, 1.25), v3(0, 1.42, 0), scarf)

	k.joint("head", "torso", 0, 1.55, 0)
	k.block("head", v3(2.1, 1.45, 1.6), v3(0, 0.72, 0), fur)
	k.block("head", v3(2.16, 0.55, 0.9), v3(0, 0.78, -0.4), dark)
	k.block("head", v3(1.5, 0.22, 0.12), v3(0, 1.18, -0.82), light)
	k.block("head", v3(0.8, 0.5, 0.5), v3(0, 0.35, -0.98), light)
	k.block("head", v3(0.32, 0.24, 0.2), v3(0, 0.55, -1.25), dark)
	for _, s in { 1, -1 } do
		local leg = if s > 0 then "legR" else "legL"
		k.joint(leg, "hips", 0.42 * s, 0, 0)
		k.block(leg, v3(0.62, 0.8, 0.66), v3(0, -0.4, 0), fur)
		k.block(leg, v3(0.66, 0.34, 0.95), v3(0, -0.93, -0.12), dark)
		k.block("head", v3(0.34, 0.36, 0.1), v3(0.52 * s, 0.8, -0.87), WHITE)
		k.block("head", v3(0.16, 0.26, 0.1), v3(0.48 * s, 0.8, -0.92), dark)
		k.block("head", v3(0.6, 0.6, 0.4), v3(0.72 * s, 1.6, 0), fur, v3(0, 0, 45))
		local arm = if s > 0 then "armR" else "armL"
		k.joint(arm, "torso", 0.85 * s, 1.15, 0)
		k.block(arm, v3(0.5, 1, 0.52), v3(0, -0.35, 0), fur)
		k.block(arm, v3(0.6, 0.5, 0.62), v3(0, -1.05, 0), dark)
	end
	-- pedra na mão direita, estilingue na esquerda
	k.block("armR", v3(0.5, 0.5, 0.5), v3(0, -1.45, 0), rgb(255, 120, 90))
	k.joint("sling", "armL", 0, -1.15, 0)
	k.block("sling", v3(0.28, 1.1, 0.28), v3(0, 0, 0), wood)
	k.block("sling", v3(0.28, 0.28, 1.1), v3(0, 0.6, 0), wood)
	k.block("sling", v3(0.26, 0.8, 0.26), v3(0, 1, -0.45), wood)
	k.block("sling", v3(0.26, 0.8, 0.26), v3(0, 1, 0.45), wood)
	k.joint("band", "sling", 0, 1.2, 0)
	k.block("band", v3(0.16, 1.7, 0.22), v3(0, -0.85, 0), rgb(230, 80, 70))
end

local function buildBoss(k: Kit)
	local bark, barkDark, barkLight = rgb(134, 90, 58), rgb(84, 54, 40), rgb(168, 118, 78)
	local leaf, leafDark = rgb(214, 180, 58), rgb(168, 134, 40)
	local dark, amber = rgb(34, 20, 26), rgb(255, 214, 80)

	k.joint("hips", nil, 0, 2.2, 0)
	k.joint("torso", "hips", 0, 0, 0)
	k.block("torso", v3(4.8, 2.4, 3.6), v3(0, 0.8, 0), bark)
	k.block("torso", v3(4.2, 3.4, 3.2), v3(0, 3.4, 0), bark)
	k.block("torso", v3(0.5, 3.4, 0.3), v3(-1.8, 2.2, -1.72), barkDark)
	k.block("torso", v3(0.5, 2, 0.3), v3(1.9, 1.2, -1.72), barkDark)
	k.block("torso", v3(0.7, 1.2, 0.8), v3(0, 3, -1.85), barkLight) -- nariz
	k.block("torso", v3(2.5, 0.8, 0.3), v3(0, 1.9, -1.75), dark) -- boca
	k.block("torso", v3(2.8, 0.7, 0.6), v3(0, 1.2, -1.85), leafDark) -- barba
	k.block("torso", v3(1.6, 0.8, 0.5), v3(0, 0.6, -1.85), leaf)

	k.joint("top", "torso", 0, 4.9, 0)
	k.block("top", v3(6.6, 1.8, 4.6), v3(0, 0.9, 0.2), leaf)
	k.block("top", v3(5, 1.6, 3.8), v3(0.3, 2.3, 0.2), leaf)
	k.block("top", v3(2.8, 1.1, 2.4), v3(-0.3, 3.4, 0.2), leaf)
	k.block("top", v3(2.6, 1.4, 1.2), v3(-2, 0.7, -2), leafDark)
	k.block("top", v3(1.8, 1.1, 1.2), v3(1.9, 1.9, -1.7), leafDark)

	for _, s in { 1, -1 } do
		k.block("torso", v3(1.3, 1.05, 0.2), v3(1 * s, 3.7, -1.62), dark)
		local eye = k.block("torso", v3(0.7, 0.6, 0.2), v3(0.9 * s, 3.65, -1.74), amber)
		eye.Material = Enum.Material.Neon
		k.block("torso", v3(1.8, 0.5, 0.6), v3(1 * s, 4.4, -1.75), barkDark, v3(0, 0, 18 * s))
		k.block("torso", v3(0.4, 0.55, 0.2), v3(0.6 * s, 2.15, -1.95), barkLight) -- presas

		local leg = if s > 0 then "legR" else "legL"
		k.joint(leg, "hips", 1.35 * s, 0, 0)
		k.block(leg, v3(1.7, 1.7, 1.9), v3(0, -0.8, 0), barkDark)
		k.block(leg, v3(2.3, 0.75, 3), v3(0, -1.82, -0.3), bark)

		local arm = if s > 0 then "armR" else "armL"
		local fore = if s > 0 then "foreR" else "foreL"
		k.joint(arm, "torso", 2.7 * s, 4.1, 0)
		k.block(arm, v3(2.2, 1.3, 2.4), v3(0, 0.2, 0), leafDark)
		k.block(arm, v3(1.2, 3.4, 1.2), v3(0, -1.5, 0), bark)
		k.joint(fore, arm, 0, -3, 0)
		k.block(fore, v3(1.6, 3, 1.6), v3(0, -1.4, 0), bark)
		k.block(fore, v3(1.9, 0.6, 1.9), v3(0, -1.8, 0), leaf)
		k.block(fore, v3(2.2, 1.5, 2.2), v3(0, -3.3, 0), barkLight)
		for i = -1, 1 do
			local at = v3(0.65 * i, -4.4, -0.2)
			k.block(fore, v3(0.5, 1.2, 0.5), at, barkDark, v3(0, 0, 12 * i))
		end
	end
end

-- `turn`: graus que o corpo vira para a câmera, para o rosto aparecer
type Kind = { build: (Kit) -> (), tall: number, depth: number, turn: number, bar: boolean }
local KINDS: { [string]: Kind } = {
	heroi = { build = buildHero, tall = 5.6, depth = 1.5, turn = 28, bar = false },
	geleca = { build = buildSlime, tall = 3.8, depth = 0, turn = 40, bar = true },
	cogumelo = { build = buildMushroom, tall = 4.4, depth = 0, turn = 40, bar = true },
	guaxinim = { build = buildRaccoon, tall = 4.6, depth = 0, turn = 28, bar = true },
	chefe = { build = buildBoss, tall = 11, depth = -2.5, turn = 30, bar = false },
}

local BAR_W, BAR_H = 3, 0.42

local function newBow(hidden: (Color3, Vector3) -> Part): Bow
	local cream = rgb(255, 244, 200)
	local cords, arrows = {}, {}
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	for i = 1, 2 do
		cords[i] = hidden(rgb(250, 246, 235), ONE)
		cords[i].Transparency = 0
		table.insert(parts, cords[i])
	end
	for i = 1, MAX_ARROWS do
		arrows[i] = hidden(cream, v3(0.2, ARROW, 0.2))
		table.insert(parts, arrows[i])
	end
	local glow = hidden(WHITE, ONE)
	table.insert(parts, glow)
	for i = 1, #parts do
		frames[i] = CFrame.identity
	end
	return {
		top = ZERO,
		bottom = ZERO,
		cords = cords,
		arrows = arrows,
		glow = glow,
		parts = parts,
		frames = frames,
		pull = 0,
		drawn = -1,
		count = 0,
		level = -1,
		atk = nil,
		shownCount = 0,
		shownLevel = -1,
	}
end

function Doll.new(kind: string): Doll
	local def = KINDS[kind]
	assert(def, `boneco desconhecido: {kind}`)

	-- só o corpo fica no Model: barra, corda e flechas não ganham contorno nem tinta
	local root = Instance.new("Folder")
	root.Name = "Boneco"
	local model = Instance.new("Model")
	model.Name = kind
	model.Parent = root

	local joints: { Joint } = {}
	local index: { [string]: number } = {}
	local blocks: { Block } = {}
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}

	def.build({
		joint = function(name, parent, x, y, z)
			table.insert(joints, {
				parent = if parent then index[parent] else 0,
				pivot = CFrame.new(x, y, z),
				flipped = CFrame.new(-x, y, z),
				leans = name == "torso",
				rot = ZERO,
				goal = ZERO,
				world = CFrame.identity,
			})
			index[name] = #joints
		end,
		block = function(joint, size, at, color, turn)
			local part = newPart(model, color, size)
			local offset, flipped = place(at, turn or ZERO)
			table.insert(blocks, {
				part = part,
				joint = index[joint],
				size = size,
				offset = offset,
				flipped = flipped,
			})
			table.insert(parts, part)
			table.insert(frames, CFrame.identity)
			return part
		end,
	})

	local highlight = Instance.new("Highlight")
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = WHITE
	highlight.FillTransparency = 1
	highlight.OutlineColor = INK
	highlight.OutlineTransparency = 0
	highlight.Parent = model

	local function hidden(color: Color3, size: Vector3): Part
		local p = newPart(root, color, size)
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Transparency = 1
		return p
	end

	local bar: Bar? = nil
	if def.bar then
		local back = hidden(INK, v3(BAR_W + 0.24, BAR_H + 0.24, 0.1))
		local fill = hidden(rgb(255, 74, 84), v3(BAR_W, BAR_H, 0.1))
		bar = {
			back = back,
			fill = fill,
			parts = { back, fill },
			frames = { CFrame.identity, CFrame.identity },
			hp = 1,
		}
	end

	local doll: Doll = {
		kind = kind,
		root = root,
		model = model,
		highlight = highlight,
		joints = joints,
		index = index,
		blocks = blocks,
		parts = parts,
		frames = frames,
		bar = bar,
		bow = if index.bow then newBow(hidden) else nil,
		tall = def.tall,
		depth = def.depth,
		side = 0,
		turn = def.turn,
		roll = 0,
		shift = ZERO,
		stretch = ONE,
		applied = ONE,
		rate = 18,
		goalTurn = def.turn,
		goalRoll = 0,
		goalShift = ZERO,
		goalStretch = ONE,
		clock = math.random() * 10,
		lastX = 0,
		lastY = 0,
		vx = 0,
		vy = 0,
		flash = 0,
		ghost = false,
	}
	if kind == "heroi" then
		Doll.dress(doll, Outfits.new("lia"))
	end
	root.Parent = Workspace
	return doll
end

-- Troca a roupa na hora, no meio de qualquer pose: as juntas continuam onde
-- estão, os Parts que já existem são reaproveitados e os que sobram, destruídos.
function Doll.dress(d: Doll, outfit: Outfits.Outfit)
	assert(d.kind == "heroi", "só o corpo jogável troca de roupa")
	-- outro corpo só muda a posição das juntas; as poses são as mesmas
	for _, j in Outfits.joints(outfit) do
		local joint = d.joints[d.index[j.name]]
		joint.pivot = CFrame.new(j.at[1], j.at[2], j.at[3])
		joint.flipped = CFrame.new(-j.at[1], j.at[2], j.at[3])
	end
	local list = Outfits.blocks(outfit)
	for i, item in list do
		local size = v3(item.size[1], item.size[2], item.size[3])
		local offset, flipped = place(
			v3(item.at[1], item.at[2], item.at[3]),
			v3(item.turn[1], item.turn[2], item.turn[3])
		)
		local color = Color3.fromRGB(item.color[1], item.color[2], item.color[3])
		local joint = d.index[item.joint]
		local old = d.blocks[i]
		local part: Part
		if old then
			part = old.part
			part.Color = color
			part.Size = size * d.applied
		else
			part = newPart(d.model, color, size * d.applied)
			part.Transparency = if d.ghost then 0.7 else 0
			d.parts[i] = part
		end
		-- já nasce no lugar, sem piscar na origem do mapa
		d.frames[i] = d.joints[joint].world * (if d.side < 0 then flipped else offset)
		part.CFrame = d.frames[i]
		d.blocks[i] =
			{ part = part, joint = joint, size = size, offset = offset, flipped = flipped }
	end
	for i = #d.blocks, #list + 1, -1 do
		d.blocks[i].part:Destroy()
		d.blocks[i], d.parts[i], d.frames[i] = nil, nil, nil
	end

	local bow = d.bow
	local weapon = Outfits.piece(outfit, "arma")
	local cord = if weapon then Outfits.PIECES[weapon].string else nil
	if bow then
		bow.drawn = -1 -- refaz a corda no próximo quadro
		for _, part in bow.cords do
			part.Transparency = if cord then 0 else 1
		end
		if cord then
			bow.top = v3(cord.top[1], cord.top[2], cord.top[3])
			bow.bottom = v3(cord.bottom[1], cord.bottom[2], cord.bottom[3])
		end
	end
end

-- ------------------------------------------------------------------- poses

local function set(d: Doll, name: string, x: number, y: number?, z: number?)
	d.joints[d.index[name]].goal = v3(x, y or 0, z or 0)
end

local function ramp(t: number, from: number, to: number): number
	return math.clamp((t - from) / math.max(0.001, to - from), 0, 1)
end

local function heroRun(d: Doll, speed: number, stride: number): number
	local s = math.sin(d.clock * speed)
	d.goalShift = v3(0, math.abs(math.cos(d.clock * speed)) * 0.3 - 0.1, 0)
	set(d, "legR", -s * stride)
	set(d, "legL", s * stride)
	return s
end

local function heroStance(d: Doll, v: View)
	if v.air then
		if d.vy > 4 then
			set(d, "torso", -12, -20)
			set(d, "head", 14, 20)
			set(d, "armL", 120, 0, -12)
			set(d, "bow", -30)
			set(d, "armR", -40, 0, 20)
			set(d, "legR", 75)
			set(d, "legL", -35)
			set(d, "hair", 10)
		else
			set(d, "torso", -4, -20)
			set(d, "head", -8, 20)
			set(d, "armL", 100, 0, -40)
			set(d, "bow", -10)
			set(d, "armR", 130, 0, 45)
			set(d, "legR", 35)
			set(d, "legL", -20)
			set(d, "hair", -120)
		end
	elseif v.moving then
		local s = heroRun(d, 17, 62)
		set(d, "torso", -22, -s * 10)
		set(d, "head", 14, s * 10)
		set(d, "armL", 38 - s * 14, 0, -14) -- arco deitado ao lado do corpo
		set(d, "bow", -8)
		set(d, "armR", -s * 60, 0, 8)
		set(d, "hair", -60 - s * 10)
	else
		-- pronta para atirar: arco em pé na frente, a outra mão perto da corda
		local s = math.sin(d.clock * 4)
		d.goalShift = v3(0, -0.06 + s * 0.05, 0)
		set(d, "torso", -3 + s * 1.5, -28)
		set(d, "head", 2, 26)
		set(d, "armL", 66 + s * 3, 25, -6)
		set(d, "bow", 54)
		set(d, "armR", 34 - s * 4, 40, 0)
		set(d, "legR", -18, 0, 5)
		set(d, "legL", 20, 0, -5)
		set(d, "hair", -22 - s * 5)
	end
end

-- Corpo de lado, braço do arco esticado na mira. `aim` em graus, + para cima.
local function heroAim(d: Doll, aim: number, lean: number, twist: number)
	d.goalTurn = 16
	set(d, "torso", lean, -twist)
	set(d, "head", -lean + aim * 0.5, twist * 0.75)
	set(d, "armL", 90 + aim - lean, twist, 0)
	set(d, "bow", 0)
	set(d, "hair", -45)
end

local function heroLegs(d: Doll, v: View, wide: number)
	if v.air then
		set(d, "legR", 60)
		set(d, "legL", -30)
	elseif math.abs(d.vx) > 3 and math.abs(d.vx) < 14 then
		heroRun(d, 12, 42) -- anda enquanto atira
	else
		d.goalShift = v3(0, -0.006 * wide, 0)
		set(d, "legR", -wide)
		set(d, "legL", wide)
	end
end

local AIMS =
	{ shoot = 0, shootUp = 35, shootDown = -35, strong = 0, fan = 4, pierce = 0, rain = 72 }

local function heroShoot(d: Doll, v: View, bow: Bow, name: string, def: Config.Attack)
	local pose = def.pose
	local aim = AIMS[pose] or 0
	if v.aim and v.t >= def.startup and pose ~= "rain" then
		aim = math.deg(v.aim)
	end
	local heavy = pose == "strong" or pose == "pierce"
	local released = v.t >= def.startup

	-- a corda acompanha o tempo do golpe: chega no fim exatamente ao soltar
	local pull = if released then 0 else ramp(v.t, 0, def.startup * 0.8)
	if def.ticks and released and v.t < def.startup + def.active then
		pull = (v.t - def.startup) / def.active * def.ticks % 1 -- uma puxada por onda
	end
	bow.pull = pull * (if heavy then 1.25 else 1)
	bow.count = if pull > 0 then math.min(MAX_ARROWS, #(def.arrows or {})) else 0
	bow.atk = name
	if name == "s2" or name == "s3" then
		bow.level = if pull > 0 then (if name == "s2" then 2 else 3) else -1
	elseif heavy then
		bow.level = if pull > 0 then 0 else -1
	end

	-- pose e pernas
	local lean, twist = -4, 58
	if heavy then
		lean = if released then -12 else 14
		twist = if released then 40 else 72
	elseif pose == "rain" then
		lean = 18
	elseif pose == "shootDown" then
		lean = -16
	elseif pose == "shootUp" then
		lean = 10
	elseif pose == "fan" then
		lean = if released then -14 else 8
	end
	heroLegs(d, v, if heavy then 44 elseif pose == "fan" then 36 else 24)
	if heavy and not v.air then
		-- tranco do tiro forte: agacha para puxar, desliza para trás ao soltar
		d.goalShift += v3(if released then -0.35 else 0.15, -0.1, 0)
	end
	heroAim(d, aim + (if released and pull == 0 then 6 else 0), lean, twist)
	if released and pull == 0 then
		-- a mão que soltou a corda abre para trás
		set(d, "armR", if heavy then -100 else -70, 0, 35)
		set(d, "hair", -85)
	end
end

local function heroKick(d: Doll, v: View, name: string, def: Config.Attack)
	local out = v.t >= def.startup * 0.7
	set(d, "armL", -30, 0, -45)
	set(d, "bow", 40)
	set(d, "hair", -80)
	if name == "d1" then
		-- chute deslizante: quase deitada, uma perna esticada rente ao chão
		d.goalRoll = 46
		d.goalShift = v3(0.7, -0.5, 0)
		set(d, "torso", -6, -12)
		set(d, "head", -22, 12)
		set(d, "armR", 70, 0, 50)
		set(d, "legR", 46)
		set(d, "legL", 24)
	elseif out then
		d.goalRoll = 28
		d.goalShift = v3(1, 0.1, 0)
		set(d, "torso", 8, 10)
		set(d, "head", -20, -10)
		set(d, "armR", -70, 0, 40)
		set(d, "legR", 78)
		set(d, "legL", -26)
	else
		d.goalShift = v3(-0.2, -0.2, 0)
		set(d, "torso", 6)
		set(d, "armR", 40, 0, 30)
		set(d, "legR", -50)
		set(d, "legL", 10)
	end
end

local function poseHero(d: Doll, v: View)
	local bow = d.bow :: Bow
	bow.pull, bow.count, bow.level, bow.atk = 0, 0, -1, nil
	local state = v.state
	local def = if state == "attack" and v.atk then Config.ATTACKS[v.atk] else nil
	if def then
		if v.t > def.startup + def.active + def.recover * 0.6 then
			heroStance(d, v) -- já volta para a guarda: mostra que dá para agir
			return
		end
		d.rate = 55
		if def.pose == "kick" then
			heroKick(d, v, v.atk :: string, def)
		else
			heroShoot(d, v, bow, v.atk :: string, def)
		end
	elseif state == "charge" then
		-- arco todo puxado; a ponta da flecha cresce a cada barra
		local level = math.clamp(math.floor(v.charge), 0, 3)
		local shake = math.sin(d.clock * 60) * (0.4 + level * 0.5)
		d.rate = 24
		heroAim(d, 4 + shake, 10, 70)
		heroLegs(d, v, 40 + level * 2)
		set(d, "hair", -35 + shake * 4)
		bow.pull = ramp(v.t, 0, 0.18) * 1.2
		bow.count = 1
		bow.level = level
	elseif state == "dash" then
		d.rate = 40
		d.goalShift = v3(0, -0.5, 0)
		set(d, "torso", -58)
		set(d, "head", 45)
		set(d, "armL", -45, 0, -10)
		set(d, "bow", 100)
		set(d, "armR", -55, 0, 10)
		set(d, "legR", 50)
		set(d, "legL", -65)
		set(d, "hair", -40)
	elseif state == "hurt" then
		d.rate = 40
		d.goalRoll = 22
		set(d, "torso", 16)
		set(d, "head", 18)
		set(d, "armL", 80, 0, -45)
		set(d, "bow", 40)
		set(d, "armR", 70, 0, 45)
		set(d, "legR", 45)
		set(d, "legL", 10)
	elseif state == "dead" then
		-- cai de costas
		d.rate = 14
		d.goalRoll = 88
		d.goalShift = v3(0, -1.75, 0)
		set(d, "head", 8, 25)
		set(d, "armL", 150, 0, -20)
		set(d, "bow", 90, 0, 0)
		set(d, "armR", 25, 0, 35)
		set(d, "legR", 22)
		set(d, "legL", -4)
	else
		heroStance(d, v)
	end
end

local function poseSlime(d: Doll, v: View)
	d.rate = 26
	if v.state == "windup" then
		-- achata como mola antes do bote
		local p = ramp(v.t, 0, v.dur * 0.5)
		d.goalStretch = v3(1 + 0.35 * p, 1 - 0.5 * p, 1 + 0.35 * p)
		d.goalShift = v3(-0.5 * p + math.sin(d.clock * 55) * 0.12, 0, 0)
		set(d, "leaf", 30)
	elseif v.state == "strike" then
		d.rate = 60
		d.goalStretch = v3(0.8, 1.05, 1.45)
		d.goalShift = v3(0.5, 0.7, 0)
		d.goalRoll = -14
		set(d, "leaf", 70)
	elseif v.state == "stun" then
		d.goalStretch = if v.air then v3(0.85, 1.2, 0.85) else v3(1.2, 0.72, 1.2)
		set(d, "leaf", 45 * math.sin(d.clock * 25))
	elseif v.moving then
		local s = math.abs(math.sin(d.clock * 8))
		d.goalShift = v3(0, s * 0.9, 0)
		d.goalStretch = v3(1.14 - s * 0.24, 0.8 + s * 0.38, 1.14 - s * 0.24)
		set(d, "leaf", 30 - s * 50)
	else
		local s = math.sin(d.clock * 5)
		d.goalStretch = v3(1 - s * 0.05, 1 + s * 0.06, 1 - s * 0.05)
		set(d, "leaf", s * 10)
	end
end

local function poseMushroom(d: Doll, v: View)
	if v.state == "windup" then
		-- arma a cabeçada: corpo todo para trás, braços abertos
		d.rate = 14
		d.goalRoll = 26 + math.sin(d.clock * 55) * 3
		d.goalShift = v3(-0.5, 0, 0)
		set(d, "torso", 12)
		set(d, "cap", 14)
		set(d, "armR", -40, 0, 70)
		set(d, "armL", -40, 0, -70)
		set(d, "legR", 45)
	elseif v.state == "strike" then
		d.rate = 70
		d.goalRoll = -42
		d.goalShift = v3(0.4, 0.2, 0)
		set(d, "torso", -28)
		set(d, "cap", -12)
		set(d, "armR", -90, 0, 25)
		set(d, "armL", -90, 0, -25)
		set(d, "legR", -10)
		set(d, "legL", -45)
	elseif v.state == "stun" then
		local s = math.sin(d.clock * 30) * 15
		d.rate = 36
		set(d, "cap", 14 + s * 0.4, 0, s * 0.5)
		set(d, "armR", 90 + s, 0, 40)
		set(d, "armL", 90 - s, 0, -40)
		set(d, "legR", 40)
		set(d, "legL", 10)
	elseif v.moving then
		local s = math.sin(d.clock * 13)
		d.goalRoll = s * 5
		d.goalShift = v3(0, math.abs(s) * 0.25, 0)
		set(d, "torso", -8)
		set(d, "cap", 0, 0, -s * 7)
		set(d, "armR", s * 45, 0, 18)
		set(d, "armL", -s * 45, 0, -18)
		set(d, "legR", -s * 50)
		set(d, "legL", s * 50)
	else
		local s = math.sin(d.clock * 4)
		set(d, "cap", s * 3)
		set(d, "armR", 15, 0, 22 + s * 4)
		set(d, "armL", 15, 0, -22 - s * 4)
	end
end

local function poseRaccoon(d: Doll, v: View)
	local wag = math.sin(d.clock * 5) * 10
	set(d, "tail", -25 - wag * 0.4, wag)
	set(d, "tip", -45, wag)
	if v.state == "windup" then
		-- mira: braço da frente esticado, o outro puxa o elástico
		local p = ramp(v.t, 0, v.dur * 0.6)
		d.rate = 22
		d.goalRoll = 8 * p + math.sin(d.clock * 55) * 1.2 * p
		set(d, "torso", 0, -30)
		set(d, "head", 0, 30)
		set(d, "armL", 92, 30, 0)
		set(d, "sling", -92)
		set(d, "band", -90)
		set(d, "armR", 95 - 160 * p, 10, 10)
		set(d, "legR", -25)
		set(d, "legL", 25)
		set(d, "tail", -50)
	elseif v.state == "strike" then
		d.rate = 70
		d.goalRoll = -8
		set(d, "torso", -10, 14)
		set(d, "head", 5, -14)
		set(d, "armL", 105, 0, 0)
		set(d, "sling", -105)
		set(d, "band", 95)
		set(d, "armR", 75, 0, 10)
		set(d, "legR", -30)
		set(d, "legL", 30)
	elseif v.state == "stun" then
		local s = math.sin(d.clock * 30) * 15
		d.rate = 36
		set(d, "head", 16)
		set(d, "armR", 110 + s, 0, 35)
		set(d, "armL", 110 - s, 0, -35)
		set(d, "legR", 45)
		set(d, "legL", 15)
		set(d, "tail", 30)
	elseif v.moving then
		local s = math.sin(d.clock * 15)
		d.goalShift = v3(0, math.abs(s) * 0.2, 0)
		set(d, "torso", -14)
		set(d, "head", 10)
		set(d, "armR", s * 50, 0, 8)
		set(d, "armL", 30 - s * 20, 0, -8)
		set(d, "legR", -s * 55)
		set(d, "legL", s * 55)
	else
		local s = math.sin(d.clock * 4)
		set(d, "torso", -3 + s * 2)
		set(d, "armR", 10 + s * 4, 0, 10)
		set(d, "armL", 45, 0, -8)
		set(d, "sling", -45)
	end
end

local function poseBoss(d: Doll, v: View)
	local s = math.sin(d.clock * 2.2)
	if v.state == "windup" then
		local p = ramp(v.t, 0, v.dur * 0.6)
		local shake = math.sin(d.clock * 50) * 1.6 * p
		d.rate = 12
		if v.move == "roots" then
			-- os dois braços lá no alto
			set(d, "torso", 10 + shake)
			set(d, "armR", 165, 0, 14)
			set(d, "armL", 165, 0, -14)
			set(d, "foreR", 15 + shake)
			set(d, "foreL", 15 - shake)
		elseif v.move == "fruit" then
			-- encolhe com os braços para trás e balança a copa
			d.goalShift = v3(-0.5, -0.4, 0)
			d.goalRoll = 8
			set(d, "torso", 14)
			set(d, "top", shake * 3, 0, shake * 5)
			set(d, "armR", -70, 0, 16)
			set(d, "armL", -70, 0, -16)
			set(d, "foreR", -25)
			set(d, "foreL", -25)
		else
			-- patada: um braço bem atrás e acima da cabeça
			d.goalShift = v3(-0.6, 0, 0)
			d.goalRoll = 7
			set(d, "torso", 10, -16)
			set(d, "armR", 200 + shake, 0, 10)
			set(d, "foreR", 20)
			set(d, "armL", 55, 0, -14)
			set(d, "foreL", 45)
			set(d, "legR", -12)
			set(d, "legL", 16)
		end
	elseif v.state == "strike" then
		d.rate = 45
		if v.move == "roots" then
			d.goalShift = v3(0.4, -0.3, 0)
			d.goalRoll = -10
			set(d, "torso", -26)
			set(d, "armR", 62, 0, 4)
			set(d, "armL", 62, 0, -4)
			set(d, "foreR", 8)
			set(d, "foreL", 8)
		else
			-- patada ou fruta: dois golpes, em t = 0 e t = 0.45 (Dungeon.stepBoss)
			local fruit = v.move == "fruit"
			local hit = if fruit then 105 else 66
			local second = v.t >= 0.41
			local raise = v.t > 0.16
			d.goalShift = v3(0.7, -0.2, 0)
			d.goalRoll = if fruit then -4 else -10
			set(d, "torso", if fruit then -10 else -20, if second then -16 else 16)
			set(d, "armR", if second then 10 else hit, 0, 4)
			set(d, "foreR", if second then 20 else 0)
			set(d, "armL", if second then hit elseif raise then 200 else 40, 0, -4)
			set(d, "foreL", if raise and not second then 20 else 0)
			set(d, "legR", if second then -14 else 14)
			set(d, "legL", if second then 14 else -14)
		end
	elseif v.state == "rest" then
		-- cansado: é a hora de bater
		d.rate = 8
		set(d, "torso", -16 + s * 3)
		set(d, "top", -4)
		set(d, "armR", 26 + s * 3, 0, 5)
		set(d, "armL", 26 - s * 3, 0, -5)
	elseif v.moving then
		local w = math.sin(d.clock * 6)
		d.goalRoll = w * 3
		d.goalShift = v3(0, math.abs(w) * 0.25, 0)
		set(d, "torso", -6)
		set(d, "top", 0, 0, -w * 3)
		set(d, "armR", 15 + w * 28, 0, 10)
		set(d, "armL", 15 - w * 28, 0, -10)
		set(d, "foreR", 25)
		set(d, "foreL", 25)
		set(d, "legR", -w * 30)
		set(d, "legL", w * 30)
	else
		set(d, "torso", s * 2)
		set(d, "top", 0, 0, s * 2)
		set(d, "armR", 20 + s * 4, 0, 14)
		set(d, "armL", 20 - s * 4, 0, -14)
		set(d, "foreR", 30)
		set(d, "foreL", 30)
	end
end

local POSES: { [string]: (Doll, View) -> () } = {
	heroi = poseHero,
	geleca = poseSlime,
	cogumelo = poseMushroom,
	guaxinim = poseRaccoon,
	chefe = poseBoss,
}

-- ----------------------------------------------------------------- desenho

-- Ponto (na junta "bow") onde os dedos seguram a corda.
local function nock(bow: Bow): Vector3
	return v3(0, (bow.top.Y + bow.bottom.Y) / 2 + bow.pull * PULL, 0)
end

-- Gira o braço direito para a mão alcançar a corda puxada.
local function reach(d: Doll, bow: Bow, shoulder: CFrame): CFrame
	local hand = d.joints[d.index.bow].world * nock(bow)
	local to = shoulder:PointToObjectSpace(hand).Unit
	return shoulder
		* CFrame.Angles(math.atan2(-to.Z, -to.Y), 0, 0)
		* CFrame.Angles(0, 0, math.asin(math.clamp(to.X, -1, 1)))
end

local function drawBow(d: Doll, bow: Bow)
	local at = d.joints[d.index.bow].world
	local pin = nock(bow)
	local stale = math.abs(bow.pull - bow.drawn) > 0.01
	for i, cord in bow.cords do
		local from = if i == 1 then bow.top else bow.bottom
		local line = pin - from
		if stale then
			cord.Size = v3(0.12, 0.12, line.Magnitude)
		end
		bow.frames[i] = at
			* CFrame.new(from + line / 2)
			* CFrame.Angles(math.atan2(-line.Y, line.Z), 0, 0)
	end
	if stale then
		bow.drawn = bow.pull
	end

	-- ângulo e altura de cada flecha vêm do próprio golpe (leque, tiro duplo...)
	local def = if bow.atk then Config.ATTACKS[bow.atk] else nil
	local list = if def then def.arrows else nil
	for i, arrow in bow.arrows do
		local shown = i <= bow.count
		if shown then
			local shot = if list then list[i] else nil
			local tilt = if shot then math.rad(shot.angle) else 0
			local high = if shot then shot.high * 0.5 else 0
			bow.frames[2 + i] = at
				* CFrame.new(0, pin.Y, -high)
				* CFrame.Angles(tilt, 0, 0)
				* CFrame.new(0, -ARROW / 2, 0)
		end
		if shown ~= (i <= bow.shownCount) then
			arrow.Transparency = if shown then 0 else 1
		end
	end
	bow.shownCount = bow.count

	if bow.level ~= bow.shownLevel then
		bow.shownLevel = bow.level
		local look = GLOW[bow.level]
		bow.glow.Transparency = if look then 0.15 else 1
		if look then
			bow.glow.Size = ONE * look.size
			bow.glow.Color = look.color
		end
	end
	if bow.level >= 0 then
		-- cubo de quina, girando no plano da tela
		bow.frames[#bow.frames] = CFrame.new((at * CFrame.new(0, pin.Y - ARROW, 0)).Position)
			* CFrame.Angles(0, 0, d.clock * 9)
	end
	Workspace:BulkMoveTo(bow.parts, bow.frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function drawBar(d: Doll, bar: Bar, v: View)
	local show = v.hp < 1 and v.hp > 0 and v.state ~= "dead"
	local tr = if show then 0 else 1
	if bar.back.Transparency ~= tr then
		bar.back.Transparency = tr
		bar.fill.Transparency = tr
	end
	if not show then
		return
	end
	if bar.hp ~= v.hp then
		bar.hp = v.hp
		bar.fill.Size = v3(math.max(0.06, BAR_W * v.hp), BAR_H, 0.1)
	end
	local at = v3(v.x, v.y + d.tall + 0.9, d.depth + 2.5)
	bar.frames[1] = CFrame.new(at)
	bar.frames[2] = CFrame.new(at + v3(-BAR_W * (1 - v.hp) / 2, 0, 0.15))
	Workspace:BulkMoveTo(bar.parts, bar.frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function drawTint(d: Doll, v: View)
	local fill = d.highlight
	if d.flash > 0 then
		fill.FillColor = WHITE
		fill.FillTransparency = 0.1
	elseif v.state == "windup" then
		-- vermelho pulsando, cada vez mais forte até o golpe sair
		fill.FillColor = DANGER
		fill.FillTransparency = 0.6 - 0.3 * ramp(v.t, 0, v.dur) + 0.12 * math.sin(v.t * 30)
	elseif v.state == "strike" then
		fill.FillColor = DANGER
		fill.FillTransparency = 0.65
	else
		fill.FillTransparency = 1
	end

	local ghost = v.blink and v.state ~= "dead" and math.floor(d.clock * 24) % 2 == 0
	if ghost ~= d.ghost then
		d.ghost = ghost
		for _, p in d.parts do
			p.Transparency = if ghost then 0.7 else 0
		end
		fill.OutlineTransparency = if ghost then 0.6 else 0
	end
end

function Doll.update(d: Doll, v: View, dt: number)
	d.clock += dt
	d.flash = math.max(0, d.flash - dt)
	if d.side == 0 then -- primeiro quadro: nasce já virado
		d.side, d.lastX, d.lastY = v.dir, v.x, v.y
	end
	if dt > 0 then
		d.vx, d.vy = (v.x - d.lastX) / dt, (v.y - d.lastY) / dt
		d.lastX, d.lastY = v.x, v.y
	end

	d.rate, d.goalTurn, d.goalRoll = 18, KINDS[d.kind].turn, 0
	d.goalShift, d.goalStretch = ZERO, ONE
	for _, j in d.joints do
		j.goal = ZERO
	end

	local hero, boss = d.kind == "heroi", d.kind == "chefe"
	local size, spin = 1, 0
	if v.state == "dead" and not hero then
		local p = ramp(v.t, 0, v.dur)
		if boss then
			-- tomba devagar e some no fim
			spin = 85 * p * p + math.sin(d.clock * 60) * 2 * (1 - p)
			size = 1 - ramp(p, 0.7, 1)
			set(d, "armR", 120, 0, 40)
			set(d, "armL", 120, 0, -40)
		else
			spin = 540 * p
			size = 1 - p * p
		end
	else
		POSES[d.kind](d, v)
		if v.state == "spawn" and boss then
			-- brota do chão
			d.goalShift = v3(0, -d.tall * (1 - ramp(v.t, 0, v.dur * 0.8)), 0)
			d.shift = d.goalShift
		elseif v.state == "spawn" then
			size = ramp(v.t, 0, 0.25)
		elseif v.state == "stun" then
			d.goalRoll = if v.air then 55 else 18
		end
	end
	size = math.max(0.05, size)
	local head = d.index.head
	if head and v.state ~= "dead" then
		d.joints[head].goal += v3(0, -GLANCE, 0)
	end
	if hero then
		-- capa acompanha o cabelo, sem entrar nas pernas
		set(d, "cape", math.min(-8, d.joints[d.index.hair].goal.X * 0.7))
	end

	local k = 1 - math.exp(-d.rate * dt)
	d.side += (v.dir - d.side) * (1 - math.exp(-(if boss then 9 else 30) * dt))
	d.turn += (d.goalTurn - d.turn) * k
	d.roll += (d.goalRoll - d.roll) * k
	d.shift += (d.goalShift - d.shift) * k
	d.stretch += (d.goalStretch - d.stretch) * k

	-- a virada passa pela frente da câmera; o tombo é no plano da tela, em volta
	-- da cintura quando voa ou cai e dos pés quando só inclina
	local tumbles = v.state == "dead" and not boss or v.state == "stun" and v.air
	local middle = if tumbles then d.tall * 0.45 else 0
	local base = CFrame.new(v.x + d.shift.X * d.side, v.y + d.shift.Y + middle, d.depth)
		* CFrame.Angles(0, 0, math.rad((d.roll + spin) * d.side))
		* CFrame.new(0, -middle, 0)
		* CFrame.Angles(0, math.rad(180 + (90 - d.turn) * d.side), 0)

	-- juntas ainda sem escala; a escala entra só na hora de posicionar os blocos
	local mirror = d.side < 0
	local flip = if mirror then -1 else 1
	local bow = d.bow
	for i, j in d.joints do
		j.rot += (j.goal - j.rot) * k
		local here = if mirror then j.flipped else j.pivot
		if j.parent > 0 then
			here = d.joints[j.parent].world * here
		end
		if bow and bow.count > 0 and i == d.index.armR then
			j.world = reach(d, bow, here)
			continue
		end
		local x, y, z = math.rad(j.rot.X), math.rad(j.rot.Y) * flip, math.rad(j.rot.Z) * flip
		j.world = here
			* (
				if j.leans
					then CFrame.Angles(x, y, z)
					else CFrame.Angles(0, y, 0) * CFrame.Angles(x, 0, z)
			)
	end

	local scale = d.stretch * size
	local resize = (scale - d.applied).Magnitude > 0.015
	if resize then
		d.applied = scale
	else
		scale = d.applied
	end
	-- ao morrer girando, encolhe em direção à cintura e não aos pés
	local lift = v3(0, if v.state == "dead" then middle * (1 - size) else 0, 0)
	for i, b in d.blocks do
		local cf = d.joints[b.joint].world * (if mirror then b.flipped else b.offset)
		if scale ~= ONE then
			cf = cf.Rotation + cf.Position * scale + lift
		end
		if resize then
			b.part.Size = b.size * scale
		end
		d.frames[i] = base * cf
	end
	Workspace:BulkMoveTo(d.parts, d.frames, Enum.BulkMoveMode.FireCFrameChanged)

	for _, j in d.joints do
		j.world = base * j.world
	end
	if bow then
		drawBow(d, bow)
	end
	if d.bar then
		drawBar(d, d.bar, v)
	end
	drawTint(d, v)
end

function Doll.flash(d: Doll)
	d.flash = 0.07
end

function Doll.destroy(d: Doll)
	d.root:Destroy()
end

return Doll
