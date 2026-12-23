--!strict
-- O estilo de todas as telas (docs/TELAS.md): painéis azul-noite, cápsulas, abas em
-- pílula, losangos, hexágonos, teclas, ícones feitos de quadros e o desenho das peças
-- de roupa com os mesmos blocos que o boneco veste.
--
-- Telas novas usam Box: posições em pixels da tela atual, guardadas como proporção.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Outfits = require(ReplicatedStorage.Shared.Outfits)

local Ui = {
	WHITE = Color3.new(1, 1, 1),
	INK = Color3.fromRGB(28, 24, 40),
	SLATE = Color3.fromRGB(62, 58, 84),
	GREY = Color3.fromRGB(176, 172, 196),
	YELLOW = Color3.fromRGB(255, 214, 64),
	GREEN = Color3.fromRGB(70, 200, 110),
	ORANGE = Color3.fromRGB(240, 130, 40),
	BLUE = Color3.fromRGB(64, 160, 255),
	GOLD = Color3.fromRGB(255, 200, 70),
	MID = Vector2.new(0.5, 0.5),

	GAME_NAME = "AVENTURA", -- provisório: o dono ainda vai escolher

	-- estilo novo
	FONT = Enum.Font.GothamBold,
	NIGHT = Color3.fromRGB(12, 17, 34), -- fundo dos painéis
	STEEL = Color3.fromRGB(38, 47, 76), -- cabeçalho, campo vazio
	LINE = Color3.fromRGB(122, 138, 178), -- contornos e cantoneiras
	DIM = Color3.fromRGB(158, 168, 194), -- texto secundário
	VIVID = Color3.fromRGB(0, 146, 255), -- aba e botão principais
	CYAN = Color3.fromRGB(92, 196, 255), -- títulos
	LIME = Color3.fromRGB(122, 232, 92), -- bônus
	CORAL = Color3.fromRGB(255, 112, 104), -- perda
	MARK = Color3.fromRGB(255, 226, 44), -- "E" de equipado
}

-- Letra da nota, da pior para a melhor.
Ui.LETTERS = {
	F = { place = 1, color = Color3.fromRGB(170, 170, 185) },
	E = { place = 2, color = Color3.fromRGB(205, 205, 215) },
	D = { place = 3, color = Color3.fromRGB(150, 215, 170) },
	C = { place = 4, color = Color3.fromRGB(80, 220, 120) },
	B = { place = 5, color = Color3.fromRGB(64, 160, 255) },
	A = { place = 6, color = Color3.fromRGB(190, 110, 255) },
	S = { place = 7, color = Color3.fromRGB(255, 214, 64) },
	SS = { place = 8, color = Color3.fromRGB(255, 110, 60) },
} :: { [string]: { place: number, color: Color3 } }

-- Desafio da masmorra. `reward` é o texto do prêmio, já pronto.
export type Mission = {
	text: string,
	progress: string,
	done: boolean,
	claimed: boolean?,
	reward: string?,
}
-- Retângulo de um desenho; y cresce para baixo, em qualquer unidade.
export type Flat = {
	x: number,
	y: number,
	w: number,
	h: number,
	deg: number,
	color: Color3,
	round: number?, -- canto arredondado, 0 a 0.5
}
-- Quadro que sabe o próprio tamanho em pixels.
export type Box = { frame: Frame, w: number, h: number }

function Ui.frame(parent: Instance, pos: UDim2, size: UDim2, color: Color3): Frame
	local f = Instance.new("Frame")
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

function Ui.round(parent: Instance, scale: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale, 0)
	c.Parent = parent
end

function Ui.outline(parent: Instance, color: Color3, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Parent = parent
end

function Ui.label(parent: Instance, pos: UDim2, size: UDim2, text: string, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = Ui.FONT
	l.Text = text
	l.TextScaled = true
	l.TextColor3 = color
	Ui.outline(l, Ui.INK, 2)
	l.Parent = parent
	return l
end

-- Quadro centrado, medido em alturas de tela.
function Ui.centered(parent: Instance, y: number, w: number, h: number, color: Color3): Frame
	local f = Ui.frame(parent, UDim2.fromScale(0.5, y), UDim2.fromScale(w, h), color)
	f.AnchorPoint = Ui.MID
	f.SizeConstraint = Enum.SizeConstraint.RelativeYY
	return f
end

function Ui.isTap(input: InputObject): boolean
	local kind = input.UserInputType
	return (kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1)
		and input.UserInputState ~= Enum.UserInputState.Change -- dedo só passando por cima
end

function Ui.button(
	parent: Instance,
	pos: UDim2,
	size: UDim2,
	color: Color3,
	text: string,
	onTap: () -> ()
): (Frame, TextLabel)
	local b = Ui.frame(parent, pos, size, color)
	b.Active = true
	Ui.round(b, 0.25)
	Ui.outline(b, Ui.INK, 3)
	local l = Ui.label(b, UDim2.fromScale(0.06, 0.2), UDim2.fromScale(0.88, 0.6), text, Ui.WHITE)
	b.InputBegan:Connect(function(input: InputObject)
		if Ui.isTap(input) then
			onTap()
		end
	end)
	return b, l
end

function Ui.tween(
	what: Instance,
	time: number,
	style: Enum.EasingStyle,
	goal: { [string]: any }
): Tween
	local t = TweenService:Create(what, TweenInfo.new(time, style, Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

-- Tela cheia nova, por cima de tudo que já existe.
function Ui.screen(name: string): ScreenGui
	local s = Instance.new("ScreenGui")
	s.Name = name
	s.IgnoreGuiInset = true
	s.ResetOnSpawn = false
	s.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return s
end

-- Véu entre o cenário e os bonecos: escurece ou tinge o fundo, e quem está na frente
-- continua nítido.
local VEIL_Z = -5.1 -- atrás do chão e dos bonecos, na frente de portais e árvores
function Ui.veil(): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Size = Vector3.new(300, 200, 0.1)
	p.Transparency = 1
	p.Parent = Workspace
	return p
end

-- color nil tira o véu.
function Ui.showVeil(veil: Part, color: Color3?, clear: number)
	if color then
		local at = Workspace.CurrentCamera.CFrame.Position
		veil.CFrame = CFrame.new(at.X, at.Y, VEIL_Z)
		veil.Color = color
	end
	Ui.tween(veil, if color then 0.06 else 0.18, Enum.EasingStyle.Quad, {
		Transparency = if color then clear else 1,
	})
end

-- Telas cheias (ficha, mochila, menu...) avisam quando abrem e fecham; quem fica por
-- baixo (HUD, barra do acampamento) some enquanto houver alguma aberta.
local covers: { [string]: boolean? } = {}
local watchers: { (boolean) -> () } = {}
function Ui.cover(name: string, on: boolean)
	covers[name] = if on then true else nil
	local any = next(covers) ~= nil
	for _, act in watchers do
		act(any)
	end
end

function Ui.covered(): boolean
	return next(covers) ~= nil
end

function Ui.onCover(act: (boolean) -> ())
	table.insert(watchers, act)
end

-- Quanto encolher os grupos em tela quase quadrada (tablet).
function Ui.fit(): number
	local view = Workspace.CurrentCamera.ViewportSize
	return math.min(1, view.X / math.max(1, view.Y) / 1.75)
end

-- Fundo escuro e ficha central das telas de antes e depois da partida.
function Ui.sheet(screen: ScreenGui): (Frame, Frame)
	local back = Ui.frame(screen, UDim2.new(), UDim2.fromScale(1, 1), Ui.INK)
	back.BackgroundTransparency = 0.45
	back.Active = true
	local k = Ui.fit()
	local sheet = Ui.centered(back, 0.5, 1.66 * k, 0.94 * k, Ui.INK)
	sheet.BackgroundTransparency = 0.06
	Ui.round(sheet, 0.04)
	Ui.outline(sheet, Ui.ORANGE, 3)
	return back, sheet
end

function Ui.clock(t: number): string
	local s = math.floor(t)
	return string.format("%d:%02d", s // 60, s % 60)
end

-- ------------------------------------------------------------ medidas em px

function Ui.whole(parent: Frame): Box
	local view = Workspace.CurrentCamera.ViewportSize
	return { frame = parent, w = view.X, h = view.Y }
end

-- Sem cor, o quadro é só um lugar (invisível).
function Ui.box(parent: Box, x: number, y: number, w: number, h: number, color: Color3?): Box
	local f = Ui.frame(
		parent.frame,
		UDim2.fromScale(x / parent.w, y / parent.h),
		UDim2.fromScale(w / parent.w, h / parent.h),
		color or Ui.NIGHT
	)
	if not color then
		f.BackgroundTransparency = 1
	end
	return { frame = f, w = w, h = h }
end

-- Texto de painel, sem contorno. h é a altura da linha.
function Ui.write(
	parent: Box,
	x: number,
	y: number,
	w: number,
	h: number,
	text: string,
	color: Color3,
	align: Enum.TextXAlignment?
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromScale(x / parent.w, y / parent.h)
	l.Size = UDim2.fromScale(w / parent.w, h / parent.h)
	l.Font = Ui.FONT
	l.Text = text
	l.TextScaled = true
	l.TextColor3 = color
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.Parent = parent.frame
	return l
end

function Ui.onTap(box: Box, act: () -> ())
	box.frame.Active = true
	box.frame.InputBegan:Connect(function(input: InputObject)
		if Ui.isTap(input) then
			act()
		end
	end)
end

-- Quadrado virado, com o centro em x, y.
function Ui.diamond(parent: Box, x: number, y: number, size: number, color: Color3): Frame
	local side = size / math.sqrt(2)
	local d = Ui.box(parent, x - side / 2, y - side / 2, side, side, color)
	d.frame.Rotation = 45
	return d.frame
end

-- Hexágono de pé: três faixas cruzadas. r é a distância até a ponta.
function Ui.hexagon(parent: Box, x: number, y: number, r: number, color: Color3): { Frame }
	local long = r * math.sqrt(3)
	local bars: { Frame } = {}
	for _, deg in { 0, 60, 120 } do
		local bar = Ui.box(parent, x - long / 2, y - r / 2, long, r, color)
		bar.frame.Rotation = deg
		table.insert(bars, bar.frame)
	end
	return bars
end

-- Nível no hexágono de contorno claro.
function Ui.hexBadge(parent: Box, x: number, y: number, r: number, line: Color3, text: string)
	Ui.hexagon(parent, x, y, r, line)
	Ui.hexagon(parent, x, y, r * 0.88, Ui.NIGHT)
	Ui.write(parent, x - r * 0.7, y - r * 0.42, r * 1.4, r * 0.84, text, Ui.WHITE)
end

-- Painel azul-noite translúcido com cantoneiras finas.
function Ui.panel(parent: Box, x: number, y: number, w: number, h: number, clear: number?): Box
	local p = Ui.box(parent, x, y, w, h, Ui.NIGHT)
	p.frame.BackgroundTransparency = clear or 0.14
	Ui.brackets(p)
	return p
end

function Ui.brackets(p: Box)
	local long, thin, gap = 14, 1.5, 5
	for _, right in { false, true } do
		for _, low in { false, true } do
			local x = if right then p.w - gap - long else gap
			local y = if low then p.h - gap - thin else gap
			local side = if right then p.w - gap - thin else gap
			local up = if low then p.h - gap - long else gap
			Ui.box(p, x, y, long, thin, Ui.LINE).frame.BackgroundTransparency = 0.35
			Ui.box(p, side, up, thin, long, Ui.LINE).frame.BackgroundTransparency = 0.35
		end
	end
end

-- Losango com ícone e o nome da tela.
function Ui.heading(parent: Box, x: number, y: number, h: number, icon: string, title: string)
	Ui.diamond(parent, x + h / 2, y + h / 2, h, Ui.VIVID)
	Ui.diamond(parent, x + h / 2, y + h / 2, h * 0.86, Ui.STEEL)
	Ui.icon(parent, x + h / 2, y + h / 2, h * 0.46, icon, Ui.WHITE)
	Ui.write(
		parent,
		x + h * 1.2,
		y + h * 0.26,
		parent.w - x - h * 1.5,
		h * 0.48,
		title,
		Ui.WHITE,
		Enum.TextXAlignment.Left
	)
end

-- Título de bloco: losango claro, texto ciano e linha pontilhada.
function Ui.section(parent: Box, x: number, y: number, w: number, h: number, text: string)
	Ui.diamond(parent, x + h * 0.35, y + h / 2, h * 0.5, Ui.WHITE)
	Ui.write(parent, x + h * 0.9, y, w - h, h, text, Ui.CYAN, Enum.TextXAlignment.Left)
	local step = 7
	for i = 0, math.floor(w / step) - 1 do
		local dot = Ui.box(parent, x + i * step, y + h * 1.16, 2, 2, Ui.LINE)
		dot.frame.BackgroundTransparency = 0.45
	end
end

-- Título no meio de dois enfeites: linha com um losango em cada ponta.
function Ui.ornate(
	parent: Box,
	x: number,
	y: number,
	h: number,
	text: string,
	color: Color3,
	textW: number, -- largura reservada ao texto; os enfeites ficam fora dela
	arm: number
): TextLabel
	local l = Ui.write(parent, x - textW / 2, y - h / 2, textW, h, text, color)
	for _, side in { -1, 1 } do
		local near = x + side * (textW / 2 + h * 0.5)
		local far = near + side * arm
		Ui.box(parent, math.min(near, far), y - 0.75, arm, 1.5, Ui.LINE)
		Ui.diamond(parent, near, y, h * 0.34, Ui.WHITE)
		Ui.diamond(parent, near, y, h * 0.2, Ui.NIGHT)
		Ui.diamond(parent, far, y, h * 0.2, Ui.LINE)
	end
	return l
end

-- Botão em cápsula. main = azul vivo; sem isso, cinza com contorno claro.
function Ui.capsule(
	parent: Box,
	x: number,
	y: number,
	w: number,
	h: number,
	text: string,
	main: boolean,
	onTap: (() -> ())?
): Box
	local b = Ui.box(parent, x, y, w, h, if main then Ui.VIVID else Ui.STEEL)
	Ui.round(b.frame, 0.5)
	Ui.outline(b.frame, if main then Ui.CYAN else Ui.LINE, 1.5)
	local pad = math.min(h * 0.35, w * 0.1)
	Ui.write(b, pad, h * 0.29, w - pad * 2, h * 0.42, text, Ui.WHITE)
	if onTap then
		Ui.onTap(b, onTap)
	end
	return b
end

-- Fila de abas em pílula. Cada aba é um texto ou, com "#", um ícone ("#arma").
-- Devolve a função que acende uma delas.
function Ui.tabs(
	parent: Box,
	x: number,
	y: number,
	w: number,
	h: number,
	names: { string },
	onPick: (index: number) -> ()
): (index: number) -> ()
	local track = Ui.box(parent, x, y, w, h, Ui.NIGHT)
	track.frame.BackgroundTransparency = 0.35
	Ui.round(track.frame, 0.5)
	local each = w / #names
	local pills: { Box } = {}
	for i, name in names do
		local pill = Ui.box(track, (i - 1) * each, 0, each, h, Ui.VIVID)
		Ui.round(pill.frame, 0.5)
		if string.sub(name, 1, 1) == "#" then
			Ui.icon(pill, each / 2, h / 2, h * 0.56, string.sub(name, 2), Ui.WHITE)
		else
			Ui.write(pill, h * 0.3, h * 0.29, each - h * 0.6, h * 0.42, name, Ui.WHITE)
		end
		Ui.onTap(pill, function()
			onPick(i)
		end)
		pills[i] = pill
	end
	return function(index: number)
		for i, pill in pills do
			pill.frame.BackgroundTransparency = if i == index then 0 else 1
		end
	end
end

-- Tecla: quadradinho branco com a letra.
function Ui.key(parent: Box, x: number, y: number, h: number, letter: string): number
	local w = math.max(h, h * (0.5 + 0.42 * #letter))
	local k = Ui.box(parent, x, y, w, h, Ui.WHITE)
	Ui.round(k.frame, 0.16)
	Ui.write(k, h * 0.12, h * 0.2, w - h * 0.24, h * 0.6, letter, Ui.NIGHT)
	return w
end

-- Fechar: X dentro de um losango. O alvo do toque é o quadrado inteiro.
function Ui.close(parent: Box, x: number, y: number, size: number, onTap: () -> ())
	local b = Ui.box(parent, x, y, size, size)
	Ui.diamond(b, size / 2, size / 2, size * 0.8, Ui.LINE)
	Ui.diamond(b, size / 2, size / 2, size * 0.72, Ui.NIGHT)
	for _, deg in { 45, -45 } do
		local bar = Ui.box(b, size * 0.26, size * 0.47, size * 0.48, size * 0.06, Ui.WHITE)
		bar.frame.Rotation = deg
	end
	Ui.onTap(b, onTap)
end

-- ----------------------------------------------------------------- ícones

-- { x, y, largura, altura, giro, canto, anel } num quadrado de 100 por 100. Com
-- `anel`, é só o contorno, com essa grossura.
local ICONS: { [string]: { { number } } } = {
	arma = {
		{ 58, 42, 12, 78, 45 },
		{ 30, 70, 38, 10, 45 },
		{ 18, 82, 10, 24, 45 },
	},
	armadura = {
		{ 50, 56, 46, 60, 0, 0.12 },
		{ 24, 32, 26, 26, -18, 0.2 },
		{ 76, 32, 26, 26, 18, 0.2 },
	},
	acessorio = {
		{ 30, 34, 9, 52, -28 },
		{ 70, 34, 9, 52, 28 },
		{ 50, 72, 30, 30, 45 },
	},
	mochila = {
		{ 50, 22, 34, 14, 0, 0.4 },
		{ 50, 56, 66, 60, 0, 0.2 },
		{ 50, 92, 50, 8, 0 },
	},
	pessoa = {
		{ 50, 26, 36, 36, 0, 0.5 },
		{ 50, 74, 64, 44, 0, 0.35 },
	},
	missao = {
		{ 50, 40, 18, 62, 0, 0.3 },
		{ 50, 88, 18, 18, 0, 0.5 },
	},
	menu = {
		{ 50, 22, 76, 13, 0, 0.3 },
		{ 50, 50, 76, 13, 0, 0.3 },
		{ 50, 78, 76, 13, 0, 0.3 },
	},
	grade = {
		{ 28, 28, 34, 34, 0, 0.1 },
		{ 72, 28, 34, 34, 0, 0.1 },
		{ 28, 72, 34, 34, 0, 0.1 },
		{ 72, 72, 34, 34, 0, 0.1 },
	},
	sobe = { { 33, 42, 16, 56, 45 }, { 67, 42, 16, 56, -45 }, { 50, 66, 16, 60, 0 } },
	desce = { { 33, 58, 16, 56, -45 }, { 67, 58, 16, 56, 45 }, { 50, 34, 16, 60, 0 } },
	antes = { { 45, 34, 14, 50, 45 }, { 45, 66, 14, 50, -45 } },
	depois = { { 55, 34, 14, 50, -45 }, { 55, 66, 14, 50, 45 } },
	vida = {
		{ 34, 38, 38, 38, 0, 0.5 },
		{ 66, 38, 38, 38, 0, 0.5 },
		{ 50, 53, 42, 42, 45 },
	},
	corre = {
		{ 32, 34, 13, 44, -45 },
		{ 32, 62, 13, 44, 45 },
		{ 68, 34, 13, 44, -45 },
		{ 68, 62, 13, 44, 45 },
	},
	nota = { -- nota de música
		{ 34, 76, 34, 26, -18, 0.5 },
		{ 47, 44, 9, 68, 0 },
		{ 62, 22, 34, 11, 28 },
		{ 60, 38, 28, 9, 28 },
	},
	tranca = {
		{ 50, 34, 34, 40, 0, 0.5, 10 },
		{ 50, 66, 60, 46, 0, 0.14 },
	},
	bau = {
		{ 50, 34, 78, 30, 0, 0.25 },
		{ 50, 70, 78, 34, 0, 0.08 },
	},
	arvore = {
		{ 50, 88, 12, 22, 0 },
		{ 34, 60, 13, 56, 32 },
		{ 66, 60, 13, 56, -32 },
		{ 50, 62, 34, 36, 0 },
		{ 50, 36, 32, 32, 45 },
	},
	coroa = {
		{ 50, 76, 76, 18, 0 },
		{ 18, 48, 14, 44, -8 },
		{ 50, 44, 26, 26, 45 },
		{ 50, 58, 22, 30, 0 },
		{ 82, 48, 14, 44, 8 },
	},
	flecha = {
		{ 46, 54, 74, 9, -45 },
		{ 66, 20, 34, 11, 0 },
		{ 80, 34, 11, 34, 0 },
		{ 24, 63, 24, 9, 0 },
		{ 37, 76, 9, 24, 0 },
	},
	-- habilidades da Lia: sinal de repetir da música, onda que vai e volta, coro
	refrao = {
		{ 78, 50, 15, 84, 0 },
		{ 57, 50, 7, 84, 0 },
		{ 30, 34, 18, 18, 0, 0.5 },
		{ 30, 66, 18, 18, 0, 0.5 },
	},
	vaivolta = {
		{ 44, 30, 66, 11, 0 },
		{ 74, 21, 11, 32, -45 },
		{ 74, 39, 11, 32, 45 },
		{ 56, 70, 66, 11, 0 },
		{ 26, 61, 11, 32, 45 },
		{ 26, 79, 11, 32, -45 },
	},
	coro = {
		{ 50, 50, 20, 20, 0, 0.5 },
		{ 50, 50, 48, 48, 0, 0.5, 8 },
		{ 50, 50, 82, 82, 0, 0.5, 7 },
	},
	-- um por espaço de roupa, para o campo vazio
	elmo = {
		{ 50, 66, 80, 12, 0 },
		{ 50, 44, 26, 26, 45 },
		{ 18, 50, 10, 32, -16 },
		{ 82, 50, 10, 32, 16 },
	},
	calca = { { 50, 26, 58, 18, 0 }, { 34, 62, 24, 62, 4 }, { 66, 62, 24, 62, -4 } },
	luvas = { { 50, 60, 50, 52, 0, 0.2 }, { 50, 24, 44, 18, 0 }, { 80, 52, 14, 34, -25, 0.4 } },
	botas = { { 42, 40, 32, 62, 0 }, { 54, 80, 58, 22, 0, 0.2 } },
	capa = { { 50, 18, 46, 14, 0 }, { 36, 58, 28, 66, 8 }, { 64, 58, 28, 66, -8 } },
	mascara = { { 50, 46, 80, 34, 0, 0.4 }, { 50, 70, 26, 26, 45 } },
	costas = { { 28, 44, 20, 66, -32 }, { 72, 44, 20, 66, 32 }, { 50, 66, 14, 40, 0 } },
}
ICONS.peito = ICONS.armadura
ICONS.cabeca = ICONS.elmo

function Ui.icon(
	parent: Box,
	x: number,
	y: number,
	size: number,
	name: string,
	color: Color3
): Frame
	local at = Ui.box(parent, x - size / 2, y - size / 2, size, size)
	for _, p in ICONS[name] or ICONS.grade do
		local bit = Ui.box(
			{ frame = at.frame, w = 100, h = 100 },
			p[1] - p[3] / 2,
			p[2] - p[4] / 2,
			p[3],
			p[4],
			color
		)
		bit.frame.Rotation = p[5]
		if p[6] then
			Ui.round(bit.frame, p[6])
		end
		if p[7] then
			bit.frame.BackgroundTransparency = 1
			Ui.outline(bit.frame, color, p[7] * size / 100)
		end
	end
	return at.frame
end

-- ------------------------------------------------------- desenho de blocos

-- Desenha os retângulos na ordem dada, encaixados no quadro sem deformar. O quadro
-- precisa ser quadrado.
function Ui.draw(parent: Frame, flats: { Flat }, stroke: number)
	local x1, x2, y1, y2 = math.huge, -math.huge, math.huge, -math.huge
	for _, f in flats do
		local a = math.rad(f.deg)
		local c, s = math.abs(math.cos(a)), math.abs(math.sin(a))
		local w, h = (c * f.w + s * f.h) / 2, (s * f.w + c * f.h) / 2
		x1, x2 = math.min(x1, f.x - w), math.max(x2, f.x + w)
		y1, y2 = math.min(y1, f.y - h), math.max(y2, f.y + h)
	end
	local k = 1 / math.max(x2 - x1, y2 - y1)
	for _, f in flats do
		local x, y = 0.5 + (f.x - (x1 + x2) / 2) * k, 0.5 + (f.y - (y1 + y2) / 2) * k
		local b =
			Ui.frame(parent, UDim2.fromScale(x, y), UDim2.fromScale(f.w * k, f.h * k), f.color)
		b.AnchorPoint = Ui.MID
		b.Rotation = f.deg
		if stroke > 0 then
			Ui.outline(b, Ui.INK, stroke)
		end
	end
end

type Vec = { number }

-- Eixos de um bloco girado em graus, na ordem X, Y, Z (a mesma de CFrame.Angles).
local function axes(turn: Vec): (Vec, Vec, Vec)
	local a, b, c = math.rad(turn[1]), math.rad(turn[2]), math.rad(turn[3])
	local ca, sa = math.cos(a), math.sin(a)
	local cb, sb = math.cos(b), math.sin(b)
	local cc, sc = math.cos(c), math.sin(c)
	return { cb * cc, ca * sc + sa * sb * cc, sa * sc - ca * sb * cc }, {
		-cb * sc,
		ca * cc - sa * sb * sc,
		sa * cc + ca * sb * sc,
	}, { sb, -sa * cb, ca * cb }
end

local STILL = { 0, 0, 0 }
local WEDGE_STEPS = 3 -- a cunha vira degraus cada vez mais finos

local offsets: { [string]: Vec } = {}
for _, joint in Outfits.SLIM_JOINTS do
	local up = if joint.parent then offsets[joint.parent] else STILL
	offsets[joint.name] = { up[1] + joint.at[1], up[2] + joint.at[2], up[3] + joint.at[3] }
end

-- A peça como o boneco veste, achatada: de frente, e o arco de lado. detail é quantos
-- blocos, dos maiores, entram no desenho; stroke, o contorno em pixels.
function Ui.drawPiece(
	parent: Frame,
	id: string,
	character: string,
	detail: number?,
	stroke: number?,
	flat: Color3? -- tudo de uma cor só, para peça que ainda falta
)
	local piece = Outfits.PIECES[id]
	local sheet = Outfits.CHARACTERS[character]
	if not piece or not sheet then
		return
	end
	local bow = piece.slot == "arma"
	local flats: { Flat } = {}
	local depth: { [Flat]: number } = {}

	-- da posição no corpo para a tela; o terceiro valor é a distância de quem olha
	local function look(v: Vec): (number, number, number)
		if bow then
			return v[2], v[3], v[1]
		end
		return -v[1], -v[2], v[3]
	end
	local function add(at: Vec, size: Vec, ex: Vec, ey: Vec, ez: Vec, color: Color3)
		-- o retângulo é formado pelos dois lados que aparecem maiores
		local sides: { { x: number, y: number, long: number } } = {}
		for i, axis in { ex, ey, ez } do
			local x, y = look(axis)
			table.insert(sides, { x = x, y = y, long = math.sqrt(x * x + y * y) * size[i] })
		end
		table.sort(sides, function(a, b)
			return a.long > b.long
		end)
		local x, y, z = look(at)
		local f: Flat = {
			x = x,
			y = y,
			w = sides[1].long,
			h = math.max(sides[2].long, 0.04),
			deg = math.deg(math.atan2(sides[1].y, sides[1].x)),
			color = color,
		}
		depth[f] = z
		table.insert(flats, f)
	end

	for _, block in piece.slim do
		if not bow or block.joint == "bow" then
			local o, at, size = offsets[block.joint], block.at, block.size
			local center = { o[1] + at[1], o[2] + at[2], o[3] + at[3] }
			local ex, ey, ez = axes(block.turn or STILL)
			local rgb = Outfits.color(sheet, block.paint, block.shade)
			local color = flat or Color3.fromRGB(rgb[1], rgb[2], rgb[3])
			if block.shape == "wedge" then
				-- larga embaixo, reta no fundo (+Z) e fechando para cima
				for i = 1, WEDGE_STEPS do
					local up = (i - 0.5) / WEDGE_STEPS
					local y, z = (up - 0.5) * size[2], up / 2 * size[3]
					add({
						center[1] + ey[1] * y + ez[1] * z,
						center[2] + ey[2] * y + ez[2] * z,
						center[3] + ey[3] * y + ez[3] * z,
					}, { size[1], size[2] / WEDGE_STEPS, size[3] * (1 - up) }, ex, ey, ez, color)
				end
			else
				add(center, size, ex, ey, ez, color)
			end
		end
	end

	if detail and #flats > detail then
		table.sort(flats, function(a, b)
			return a.w * a.h > b.w * b.h
		end)
		for i = #flats, detail + 1, -1 do
			flats[i] = nil
		end
	end
	-- do fundo para a frente
	table.sort(flats, function(a, b)
		return depth[a] > depth[b]
	end)
	if #flats > 0 then
		Ui.draw(parent, flats, stroke or 1)
	end
end

return Ui
