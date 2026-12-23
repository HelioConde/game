--!strict
-- Tela da luta (docs/TELAS.md): tempo e caminho das salas em cima, nota à direita,
-- combo com dano total à esquerda, e vida, mana e habilidades embaixo, no centro.
-- No celular a vida sobe para a esquerda e as habilidades viram botões.
-- Tudo é medido em pixels da tela atual e refeito quando ela muda de tamanho.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Controls = require("./Controls")
local Dungeon = require(ReplicatedStorage.Shared.Dungeon)
local Numbers = require("./Numbers")
local Progress = require(ReplicatedStorage.Shared.Progress)
local Stage = require(ReplicatedStorage.Shared.Stage)
local Stick = require("./Stick")
local Ui = require("./Ui")

local Hud = {}

local WHITE, NIGHT, STEEL, LINE = Ui.WHITE, Ui.NIGHT, Ui.STEEL, Ui.LINE
local CYAN, VIVID, LIME = Ui.CYAN, Ui.VIVID, Ui.LIME
local YELLOW = Color3.fromRGB(255, 222, 58)
local GREEN = Color3.fromRGB(88, 214, 120)
local ORANGE = Color3.fromRGB(255, 160, 52)
local RED = Color3.fromRGB(238, 58, 62)
local CORAL = Ui.CORAL
local MANA = Color3.fromRGB(52, 150, 255)
local OFF = Color3.fromRGB(84, 94, 122) -- habilidade sem mana
local MID = Ui.MID
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local TOPBAR = 60 -- pixels ocupados pelos botões do próprio Roblox, no canto esquerdo
local IDLE = 0.4 -- transparência do botão de toque solto
local NOTICE_TIME = 0.8
local LINGER = 1.4 -- o combo que acabou fica na tela para dar tempo de ler
local SLANT = -6

local SKILLS = { "refrao", "vaivolta", "coro" } -- desenho de cada habilidade
local KEYS: { [string]: { string } } = { -- habilidades 1 a 3 e esquiva
	teclado = { "1", "2", "3", "Shift" },
	controle = { "Y", "RB", "RT", "B" },
}
local MOB_NAMES: { [string]: string } = {
	geleca = "Geleca",
	cogumelo = "Cogumelo",
	guaxinim = "Guaxinim",
}
-- golpes do chefe que pedem a faixa "Perigo"
local STRONG: { [string]: boolean } = { roots = true, charge = true, rain = true }

type Box = Ui.Box
type Bar = { box: Box, fill: Frame, trail: Frame? }
type Skill = { on: Frame, off: Frame, pips: { Frame }, key: TextLabel? }
type Notice = { label: TextLabel, id: number, t: number }
-- Dica do Guide: teclas desenhadas (caps) e texto. id igual = mesma dica.
export type Hint = {
	id: string,
	caps: { string },
	text: string,
	button: string?, -- botão de toque que pisca ("stick" = direcional)
	good: boolean?, -- elogio, em verde
}

local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local gui: Frame -- a tela toda; esconder isto esconde o HUD
local all: Box
local view = Vector2.zero -- tamanho para o qual a tela foi montada
local k = 1 -- escala do desenho
local U = 720 -- "altura" que mede os botões de toque
local clock = 0

local layer: Frame -- números de dano, atrás do resto
local timeText: TextLabel
local nodes: { Frame } = {}
local links: { Frame } = {}
local roomText: TextLabel
local bossBox: Box
local bossBar: Bar
local bossShown = 0
local level: TextLabel
local levelSeen = 0
local hpBar: Bar
local hpShown = 0
local hpText: TextLabel
local manaFill: { Frame } = {}
local xpFill: Frame
local hearts: { { on: Frame, off: Frame } } = {}
local skills: { Skill } = {}
local dashOn: Frame?
local dashOff: Frame?
local dashKey: TextLabel?
local deviceSeen = ""
local rankBox: Box
local rankText: TextLabel
local rankFill: Frame
local rankSeen = 0
local rankPop = 0
local comboBox: Box
local comboText: TextLabel
local comboFill: Frame
local totalText: TextLabel
local comboSeen = 0
local comboPop = 0
local comboRest = 0 -- quanto falta para o combo que acabou sumir
local total = 0
local fresh = true -- o próximo golpe começa uma conta nova
local mobName: TextLabel
local go: Box
local danger: Box
local charge: Box
local chargeFill: { Frame } = {}
local chargeText: TextLabel
local callout: TextLabel
local calloutTween: Tween?
local hintBox: Box?
local hintNow: Hint? = nil
local halos: { [string]: Frame } = {} -- brilho dos botões de toque, por ação
local notices: { Notice } = {}
local veil: Part? = nil
local frozen: Color3? = nil
local letGo: () -> () = function() end
local stick: Stick.Stick? = nil
local shown = true -- quem monta a cena quer o HUD?
local onMenu: (() -> ())? = nil

-- ------------------------------------------------------------------ peças

local function newBar(parent: Box, x: number, y: number, w: number, h: number, color: Color3): Bar
	local back = Ui.box(parent, x, y, w, h, NIGHT)
	Ui.outline(back.frame, LINE, 1)
	local trail = Ui.box(back, 0, 0, w, h, WHITE)
	local fill = Ui.box(back, 0, 0, w, h, color)
	return { box = back, fill = fill.frame, trail = trail.frame }
end

local function setWidth(f: Frame, part: number)
	f.Size = UDim2.fromScale(math.clamp(part, 0, 1), 1)
end

-- O rastro branco mostra quanto o último golpe tirou. Devolve o novo rastro.
local function setBar(b: Bar, value: number, shown: number, dt: number): number
	value = math.clamp(value, 0, 1)
	shown = math.max(value, shown + (value - shown) * (1 - math.exp(-3 * dt)))
	setWidth(b.fill, value)
	if b.trail then
		setWidth(b.trail, shown)
	end
	return shown
end

local function shadow(l: TextLabel, thickness: number): TextLabel
	Ui.outline(l, NIGHT, thickness)
	return l
end

-- Hexágono da habilidade i: aceso quando a mana dá, com uma barrinha por mana que
-- ela gasta. O que falta para acender é o que falta para encher as barrinhas.
local function newSkill(parent: Box, x: number, y: number, r: number, i: number): Skill
	local size = r * 2
	local function face(line: Color3, inside: Color3, ink: Color3): Frame
		local f = Ui.box(parent, x - r, y - r, size, size)
		Ui.hexagon(f, r, r, r, line)
		Ui.hexagon(f, r, r, r * 0.88, inside)
		Ui.icon(f, r, r, r * 0.92, SKILLS[i], ink)
		return f.frame
	end
	local off = face(OFF, NIGHT, OFF)
	local on = face(CYAN, Color3.fromRGB(22, 74, 128), WHITE)
	local pips: { Frame } = {}
	local w, gap = r * 0.42, r * 0.12
	local left = x - (i * w + (i - 1) * gap) / 2
	for n = 1, i do
		local pip = Ui.box(parent, left + (n - 1) * (w + gap), y + r * 1.08, w, r * 0.2, NIGHT)
		Ui.outline(pip.frame, LINE, 1)
		pips[n] = Ui.box(pip, 0, 0, w, r * 0.2, MANA).frame
	end
	return { on = on, off = off, pips = pips, key = nil }
end

-- Tecla branca; devolve o texto, que muda com o aparelho.
local function newKey(parent: Box, x: number, y: number, w: number, h: number): TextLabel
	local key = Ui.box(parent, x - w / 2, y - h / 2, w, h, WHITE)
	Ui.round(key.frame, 0.16)
	return Ui.write(key, w * 0.08, h * 0.17, w * 0.84, h * 0.66, "", NIGHT)
end

-- --------------------------------------------------------------- em cima

local function buildTop()
	local W = all.w
	-- ponta de seta escura com o tempo
	local half, tip, side = 104 * k, 42 * k, 16 * k
	local angle = math.atan2(tip - side, half)
	local long = half / math.cos(angle) + 6 * k
	for _, s in { -1, 1 } do
		for _, part in { { tall = 60 * k, color = NIGHT }, { tall = 1.5, color = LINE } } do
			-- o canto de baixo encosta na ponta e a faixa sobe para fora
			local cx = W / 2 + s * (long / 2 * math.cos(angle) - part.tall / 2 * math.sin(angle))
			local cy = tip - long / 2 * math.sin(angle) - part.tall / 2 * math.cos(angle)
			local f = Ui.box(all, cx - long / 2, cy - part.tall / 2, long, part.tall, part.color)
			f.frame.Rotation = -s * math.deg(angle)
		end
	end
	timeText = Ui.write(all, W / 2 - 50 * k, 5 * k, 100 * k, 25 * k, "", WHITE)

	-- caminho: losangos ligados; o do chefe é um hexágono
	local last = Dungeon.ROOMS
	local gap, y = 30 * k, 58 * k
	local x0 = W / 2 - gap * (last - 1) / 2
	for i = 1, last - 1 do
		links[i] = Ui.box(all, x0 + (i - 1) * gap, y - k, gap, 2 * k, LINE).frame
	end
	for i = 1, last do
		local size = (if i == last then 22 else 15) * k
		Ui.diamond(all, x0 + (i - 1) * gap, y, size + 4 * k, NIGHT)
		nodes[i] = Ui.diamond(all, x0 + (i - 1) * gap, y, size, LINE)
	end
	roomText = shadow(Ui.write(all, W / 2 - 150 * k, 71 * k, 300 * k, 17 * k, "", WHITE), 1.5)

	local bw = 420 * k
	bossBox = Ui.box(all, (W - bw) / 2, 92 * k, bw, 36 * k)
	shadow(Ui.write(bossBox, 0, 0, bw, 19 * k, Stage.boss, WHITE), 1.5)
	bossBar = newBar(bossBox, 0, 22 * k, bw, 12 * k, RED)
	bossBox.frame.Visible = false

	-- nota
	local r = 27 * k
	rankBox = Ui.box(all, W - r * 2 - 22 * k, 12 * k, r * 2, r * 2 + 14 * k)
	Ui.hexagon(rankBox, r, r, r, LINE)
	Ui.hexagon(rankBox, r, r, r * 0.9, NIGHT)
	rankText = Ui.write(rankBox, r * 0.2, r * 0.42, r * 1.6, r * 1.16, "", WHITE)
	rankText.AnchorPoint = MID
	rankText.Position = UDim2.fromScale(0.5, r / rankBox.h)
	local track = Ui.box(rankBox, 0, r * 2 + 7 * k, r * 2, 5 * k, NIGHT)
	rankFill = Ui.box(track, 0, 0, r * 2, 5 * k, WHITE).frame
	rankBox.frame.Visible = false

	local size = if touch then 44 else 34 * k
	local menu = Ui.box(all, W - size - 24 * k, 92 * k, size, size, NIGHT)
	menu.frame.BackgroundTransparency = 0.35
	Ui.round(menu.frame, 0.2)
	Ui.icon(menu, size / 2, size / 2, size * 0.5, "menu", WHITE)
	Ui.onTap(menu, function()
		if onMenu then
			onMenu()
		end
	end)
	if not touch then
		newKey(all, W - size - 48 * k, 92 * k + size / 2, 32 * k, 18 * k).Text = "Tab"
	end
end

-- ------------------------------------------------------ vida, mana e nível

local function buildVitals()
	local x, y, w, h, r
	if touch then
		-- embaixo ficam os dedos: a vida vai para a esquerda, depois dos botões do Roblox
		r = 24 * k
		x, y, w, h = 14 + r * 2 + 8 * k, TOPBAR, 250 * k, 20 * k
	else
		r = 27 * k
		w, h = 380 * k, 20 * k
		x, y = (all.w - w) / 2, all.h - 53 * k
	end
	hpBar = newBar(all, x, y, w, h, GREEN)
	hpText = shadow(Ui.write(hpBar.box, 0, h * 0.1, w, h * 0.84, "", WHITE), 1.5)
	local gap = 4 * k
	local each = (w - gap * (Config.BARS - 1)) / Config.BARS
	for i = 1, Config.BARS do
		local slot = newBar(all, x + (i - 1) * (each + gap), y + h + 6 * k, each, 9 * k, MANA)
		if slot.trail then
			slot.trail.Visible = false
		end
		manaFill[i] = slot.fill
	end
	local xp = Ui.box(all, x, y + h + 20 * k, w, 4 * k, NIGHT)
	xpFill = Ui.box(xp, 0, 0, w, 4 * k, YELLOW).frame

	local cx, cy = x - r - 8 * k, y + h * 0.5 + 8 * k
	Ui.hexagon(all, cx, cy, r, CYAN)
	Ui.hexagon(all, cx, cy, r * 0.88, NIGHT)
	level = Ui.write(all, cx - r * 0.7, cy - r * 0.42, r * 1.4, r * 0.84, "", WHITE)

	for i = 1, Config.LIVES do
		local size = 20 * k
		local hx = x + w + 18 * k + (i - 1) * (size + 3 * k)
		hearts[i] = {
			off = Ui.icon(all, hx, y + h / 2, size, "vida", NIGHT),
			on = Ui.icon(all, hx, y + h / 2, size, "vida", RED),
		}
	end

	if touch then
		return
	end
	-- habilidades em hexágonos, com a esquiva em círculo na frente
	local size, step = 26 * k, 66 * k
	local sy = y - 42 * k
	for i = 1, Config.BARS do
		local sx = all.w / 2 + (i - 1.5) * step
		skills[i] = newSkill(all, sx, sy, size, i)
		skills[i].key = newKey(all, sx - size * 0.86, sy + size * 0.62, 17 * k, 17 * k)
	end
	local dx, d = all.w / 2 - 1.5 * step, 21 * k
	for _, on in { false, true } do
		local c = Ui.box(all, dx - d, sy - d, d * 2, d * 2, if on then STEEL else NIGHT)
		Ui.round(c.frame, 0.5)
		Ui.outline(c.frame, if on then WHITE else OFF, 1.5)
		Ui.icon(c, d, d, d * 0.95, "corre", if on then WHITE else OFF)
		if on then
			dashOn = c.frame
		else
			dashOff = c.frame
		end
	end
	dashKey = newKey(all, dx, sy + d * 1.12, 34 * k, 16 * k)
end

-- ------------------------------------------------------- combo e avisos

local function buildCombo()
	local y = if touch then TOPBAR + 58 * k else all.h * 0.34
	comboBox = Ui.box(all, if touch then 16 else 28 * k, y, 260 * k, 128 * k)
	comboText = shadow(Ui.write(comboBox, 0, 0, 112 * k, 64 * k, "", YELLOW, RIGHT), 3)
	comboText.AnchorPoint = Vector2.new(1, 0.5)
	comboText.Position = UDim2.fromScale(112 / 260, 32 / 128)
	comboText.Rotation = SLANT
	local word = Ui.write(comboBox, 120 * k, 22 * k, 120 * k, 30 * k, "Combo", WHITE, LEFT)
	shadow(word, 2).Rotation = SLANT
	shadow(Ui.write(comboBox, 8 * k, 70 * k, 160 * k, 17 * k, "Dano total", WHITE, LEFT), 1.5)
	totalText = shadow(Ui.write(comboBox, 8 * k, 87 * k, 180 * k, 28 * k, "", ORANGE, LEFT), 2)
	local track = Ui.box(comboBox, 8 * k, 119 * k, 130 * k, 4 * k, NIGHT)
	comboFill = Ui.box(track, 0, 0, 130 * k, 4 * k, YELLOW).frame
	comboBox.frame.Visible = false
end

-- Faixa escura que some nas pontas, para um aviso no meio da tela.
local function newBand(y: number, w: number, h: number): Box
	local band = Ui.box(all, (all.w - w) / 2, y, w, h)
	local steps = 14
	local core = 0.5 -- parte cheia da faixa
	Ui.box(band, w * (1 - core) / 2, 0, w * core, h, NIGHT).frame.BackgroundTransparency = 0.4
	local each = w * (1 - core) / 2 / steps
	for i = 1, steps do
		for _, side in { 0, 1 } do
			local x = if side == 0 then (steps - i) * each else w - (steps - i + 1) * each
			local f = Ui.box(band, x, 0, each, h, NIGHT)
			f.frame.BackgroundTransparency = 0.4 + 0.6 * i / (steps + 1)
		end
	end
	return band
end

local function buildNotes()
	mobName = shadow(Ui.write(all, 0, 0, 220 * k, 18 * k, "", CORAL), 2)
	mobName.AnchorPoint = Vector2.new(0.5, 1)
	mobName.Visible = false

	-- "VÁ!" com duas setas
	go = Ui.box(all, 0, 0, 170 * k, 58 * k)
	shadow(Ui.write(go, 0, 6 * k, 84 * k, 46 * k, "VÁ!", LIME), 3)
	for _, coat in { { color = NIGHT, grow = 6 * k }, { color = LIME, grow = 0 } } do
		for _, x in { 108, 138 } do
			for _, side in { -1, 1 } do
				local w, h = 33 * k + coat.grow, 10 * k + coat.grow
				local cy = 29 * k + side * 10 * k
				local bit = Ui.box(go, x * k - w / 2, cy - h / 2, w, h, coat.color)
				bit.frame.Rotation = -side * 45
			end
		end
	end
	go.frame.Visible = false

	local dh = 62 * k
	danger = newBand(all.h * 0.25, math.min(all.w * 0.7, 760 * k), dh)
	shadow(Ui.write(danger, 0, dh * 0.12, danger.w, dh * 0.76, "Perigo!", CORAL), 2).Rotation = SLANT
		/ 2
	danger.frame.Visible = false

	local cw, slot = 132 * k, 40 * k
	charge = Ui.box(all, 0, 0, cw, 42 * k)
	charge.frame.AnchorPoint = Vector2.new(0.5, 1)
	chargeText = shadow(Ui.write(charge, 0, 0, cw, 24 * k, "", WHITE), 2)
	for i = 1, Config.BARS do
		local b = newBar(charge, (i - 1) * (slot + 6 * k), 28 * k, slot, 11 * k, MANA)
		if b.trail then
			b.trail.Visible = false
		end
		chargeFill[i] = b.fill
	end
	charge.frame.Visible = false

	callout = shadow(Ui.write(all, 0, 0, all.w * 0.5, 62 * k, "", YELLOW), 3)
	callout.AnchorPoint = MID
	callout.Position = UDim2.fromScale(0.5, if touch then 0.38 else 0.33)
	callout.Rotation = SLANT / 2
	callout.Visible = false
end

-- ------------------------------------------------------------------ toque

local owner: { [InputObject]: Frame } = {}
local shooter: InputObject? = nil

local function lift(input: InputObject)
	local b = owner[input]
	if b then
		b.BackgroundTransparency = IDLE
		owner[input] = nil
	end
	if input == shooter then
		shooter = nil
		Controls.release("attack")
	end
end

local function newHalo(action: string, on: Box, x: number, y: number, size: number)
	local h = Ui.box(on, x - size / 2, y - size / 2, size, size, WHITE)
	Ui.round(h.frame, 0.5)
	h.frame.Visible = false
	halos[action] = h.frame
end

-- Botões baixos, na faixa de terra, para não cobrir os monstros no chão. right e up
-- são a distância do canto de baixo, em alturas de tela.
local function buildButtons()
	local cornerX, cornerY = all.w * 0.985, all.h * 0.975
	local function button(right: number, up: number, size: number, action: string): Box
		local d = size * U
		local b = Ui.box(all, cornerX - right * U - d / 2, cornerY - up * U - d / 2, d, d, NIGHT)
		Ui.round(b.frame, 0.5)
		b.frame.Active = true
		b.frame.BackgroundTransparency = IDLE
		b.frame.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch then
				owner[input] = b.frame
				b.frame.BackgroundTransparency = 0
				if action == "attack" then
					shooter = input
				end
				Controls.press(action)
			end
		end)
		return b
	end
	local function named(b: Box, icon: string, text: string, line: Color3)
		Ui.outline(b.frame, line, 1.5)
		Ui.icon(b, b.w / 2, b.h * 0.36, b.w * 0.34, icon, WHITE)
		Ui.write(b, b.w * 0.12, b.h * 0.6, b.w * 0.76, b.h * 0.19, text, WHITE)
	end
	local shoot = button(0.11, 0.122, 0.215, "attack")
	shoot.frame.BackgroundColor3 = VIVID
	named(shoot, "flecha", "ATIRAR", CYAN)
	newHalo("attack", shoot, shoot.w / 2, shoot.h / 2, shoot.w)
	local jump = button(0.317, 0.09, 0.17, "jump")
	named(jump, "sobe", "PULO", LINE)
	newHalo("jump", jump, jump.w / 2, jump.h / 2, jump.w)
	local dash = button(0.49, 0.082, 0.15, "dash")
	named(dash, "corre", "CORRE", LINE)
	newHalo("dash", dash, dash.w / 2, dash.h / 2, dash.w)

	local spots =
		{ Vector2.new(0.642, 0.215), Vector2.new(0.642, 0.072), Vector2.new(0.782, 0.143) }
	for i, at in spots do
		-- o alvo é o quadrado inteiro; o desenho cabe dentro
		local b = button(at.X, at.Y, 0.128, `skill{i}`)
		b.frame.BackgroundTransparency = 1
		skills[i] = newSkill(b, b.w / 2, b.h * 0.44, b.w * 0.43, i)
	end
end

-- ------------------------------------------------------------------ montar

local drawHint: () -> ()

local function build()
	letGo()
	for _, child in gui:GetChildren() do
		child:Destroy()
	end
	view = Workspace.CurrentCamera.ViewportSize
	all = Ui.whole(gui)
	-- quase quadrada (tablet), os botões encolhem para não se encostarem
	U = all.h * math.min(1, all.w / math.max(1, all.h) / 1.75)
	k = if touch then U / 540 else math.min(all.w / 1280, all.h / 720)
	for _, list in { nodes, links, manaFill, hearts, skills, chargeFill, notices, halos } :: { any } do
		table.clear(list)
	end
	hintBox, deviceSeen, levelSeen = nil, "", 0

	layer = Ui.box(all, 0, 0, all.w, all.h).frame
	Numbers.start(layer)
	buildNotes()
	buildTop()
	buildVitals()
	buildCombo()
	if touch then
		local new = Stick.build(all, U)
		stick, halos.stick = new, new.halo
		buildButtons()
	end
	drawHint()
end

local function showGui()
	gui.Visible = shown and not Ui.covered()
	if not gui.Visible then
		letGo()
	end
end

function Hud.start()
	local screen = Ui.screen("Hud")
	gui = Ui.frame(screen, UDim2.new(), UDim2.fromScale(1, 1), NIGHT)
	gui.BackgroundTransparency = 1
	if touch then
		-- no serviço, e não no botão: vale mesmo se o dedo escorregar para fora
		UserInputService.InputEnded:Connect(function(input: InputObject)
			lift(input)
		end)
		letGo = function()
			if stick then
				stick.drop()
			end
			for input in table.clone(owner) do
				lift(input)
			end
		end
		UserInputService.WindowFocusReleased:Connect(function()
			letGo()
		end)
	end
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if gui.Visible and not processed and onMenu then
			if input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.ButtonL1 then
				onMenu()
			end
		end
	end)
	Ui.onCover(showGui)
	build()
end

-- Fora da luta (entrada, acampamento), false. Com outra tela aberta por cima ele já
-- some sozinho.
function Hud.setVisible(on: boolean)
	shown = on
	showGui()
end

-- O que o botão de menu faz (celular: ícone embaixo da nota; teclado: Tab).
function Hud.onMenu(act: () -> ())
	onMenu = act
end

-- ------------------------------------------------------------------ avisos

-- Pode chamar todo quadro: só pula quando a letra sobe.
function Hud.rank(letter: string, progress: number)
	local def = Ui.LETTERS[letter] or Ui.LETTERS.F
	if rankSeen > 0 and def.place > rankSeen then
		rankPop = 1
	end
	rankSeen = def.place
	rankBox.frame.Visible = true
	rankText.Text = letter
	rankText.TextColor3 = def.color
	rankFill.BackgroundColor3 = def.color
	setWidth(rankFill, progress)
end

-- Especial congelando a luta: um véu colorido entre o cenário e os bonecos, que
-- ficam nítidos. nil tira. Pode chamar todo quadro: só age quando a cor muda.
function Hud.freeze(color: Color3?)
	if color == frozen then
		return
	end
	frozen = color
	local p = veil or Ui.veil()
	veil = p
	Ui.showVeil(p, if color then color:Lerp(NIGHT, 0.55) else nil, 0.2)
end

function Hud.callout(text: string, color: Color3?)
	if calloutTween then
		calloutTween:Cancel()
	end
	callout.Text = text
	callout.TextColor3 = color or YELLOW
	callout.Visible = true
	local h = 62 * k / all.h
	callout.Size = UDim2.fromScale(0.7, h * 1.5)
	local info = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local tween = TweenService:Create(callout, info, { Size = UDim2.fromScale(0.5, h) })
	calloutTween = tween
	tween:Play()
	task.delay(1, function()
		if calloutTween == tween then
			callout.Visible = false
		end
	end)
end

-- style: "" | "big" | "echo" (dano da Lia, soma no total do combo) | "hurt" | "heal"
function Hud.damage(at: Vector3, amount: number, style: string)
	if style ~= "hurt" and style ~= "heal" then
		if fresh then
			fresh, total = false, 0
		end
		total += amount
	end
	local point, visible = Workspace.CurrentCamera:WorldToViewportPoint(at)
	if not visible then
		return
	end
	local size, color, text = 0.06, WHITE, tostring(amount)
	if style == "big" then
		size, color = 0.095, ORANGE
	elseif style == "echo" then
		size, color = 0.065, CYAN
	elseif style == "hurt" then
		size, color, text = 0.07, CORAL, `-{amount}`
	elseif style == "heal" then
		size, color, text = 0.07, LIME, `+{amount}`
	end
	Numbers.show(point - Vector3.new(0, 20, 0), text, size, color)
end

local function freeNotice(id: number): Notice
	for _, n in notices do
		if n.id == id or n.id == 0 then
			return n
		end
	end
	local l = shadow(Ui.write(all, 0, 0, 0, 0, "!", YELLOW), 3)
	l.AnchorPoint = MID
	l.SizeConstraint = Enum.SizeConstraint.RelativeYY
	local new = { label = l, id = 0, t = 0 }
	table.insert(notices, new)
	return new
end

-- "!" em cima do monstro que acabou de perceber a heroína (evento "notice").
function Hud.notice(id: number)
	local n = freeNotice(id)
	n.id, n.t = id, 0
end

local function above(m: Dungeon.Mob, extra: number): Vector3
	local top = Vector3.new(m.x, m.y + Config.MOBS[m.kind].height + extra, 0)
	return (Workspace.CurrentCamera:WorldToViewportPoint(top))
end

local function updateNotices(d: Dungeon.Dungeon, dt: number)
	for _, n in notices do
		if n.id ~= 0 then
			n.t += dt
			local mob: Dungeon.Mob? = nil
			for _, m in d.mobs do
				if m.id == n.id and m.state ~= "dead" then
					mob = m
				end
			end
			if mob and n.t < NOTICE_TIME then
				-- acima da barra de vida do monstro
				local at = above(mob, 3.4)
				local size = 0.085 * (1 + 0.8 * math.max(0, 1 - n.t / 0.12))
				n.label.Position = UDim2.fromOffset(at.X, at.Y)
				n.label.Size = UDim2.fromScale(size, size)
			else
				n.id = 0
			end
			n.label.Visible = n.id ~= 0
		end
	end
end

-- ------------------------------------------------------------------- dica

-- Mostra a dica (nil esconde). Pode chamar todo quadro: só refaz quando o id muda.
function Hud.hint(new: Hint?)
	local old = hintNow
	hintNow = new
	if (old and old.id) ~= (new and new.id) then
		drawHint()
	end
end

-- Quebra no espaço mais perto do meio: no celular a letra sai com o dobro do tamanho.
local function twoLines(text: string): string
	if #text < 20 then
		return text
	end
	local cut, middle = nil :: number?, #text / 2
	for i = 1, #text do
		if string.sub(text, i, i) == " " then
			if not cut or math.abs(i - middle) < math.abs(cut - middle) then
				cut = i
			end
		end
	end
	return if cut then `{string.sub(text, 1, cut - 1)}\n{string.sub(text, cut + 1)}` else text
end

function drawHint()
	if hintBox then
		hintBox.frame:Destroy()
		hintBox = nil
	end
	for _, halo in halos do
		halo.Visible = false
	end
	local new = hintNow
	if not new then
		return
	end
	local color = if new.good then LIME else WHITE
	if touch then
		-- na terra, entre o direcional e os botões; sem espaço ali, embaixo do caminho
		local left = all.w * 0.143 + U * 0.18
		local w = all.w * 0.985 - U * 0.9 - left
		local h, y = 0.15 * all.h, all.h * 0.785
		if w < U * 0.42 then
			w = all.w * 0.42
			left, y, h = (all.w - w) / 2, all.h * 0.2, all.h * 0.12
		end
		local box = Ui.box(all, left, y, w, h, NIGHT)
		box.frame.BackgroundTransparency = 0.25
		Ui.round(box.frame, 0.12)
		-- com teclas (controle ligado no celular), o nome delas vem no texto
		local text = if #new.caps > 0 then `{table.concat(new.caps, " ")}: {new.text}` else new.text
		Ui.write(box, w * 0.05, h * 0.12, w * 0.9, h * 0.76, twoLines(text), color)
		hintBox = box
		return
	end
	-- teclas e texto lado a lado, embaixo do caminho das salas
	local h, x = 40 * k, 14 * k
	local cap = h * 0.62
	local widths: { number } = {}
	for i, letter in new.caps do
		widths[i] = math.max(cap, cap * (0.5 + 0.46 * #letter))
		x += widths[i] + 6 * k
	end
	local textW = #new.text * h * 0.25 + 8 * k
	local w = x + textW + 14 * k
	local box = Ui.box(all, (all.w - w) / 2, 136 * k, w, h, NIGHT)
	box.frame.BackgroundTransparency = 0.25
	Ui.round(box.frame, 0.5)
	x = 14 * k
	for i, letter in new.caps do
		local text = newKey(box, x + widths[i] / 2, h / 2, widths[i], cap)
		text.Text = letter
		x += widths[i] + 6 * k
	end
	Ui.write(box, x + 4 * k, h * 0.28, textW, h * 0.44, new.text, color)
	hintBox = box
end

local function updateHint()
	local now = hintNow
	local halo = if now and now.button then halos[now.button] else nil
	if halo then
		halo.Visible = true
		halo.BackgroundTransparency = 0.6 + 0.35 * math.sin(clock * 7)
	end
end

-- --------------------------------------------------------------- por quadro

-- Inclui quem ainda vai aparecer (e o reforço das missões difíceis).
local function remaining(d: Dungeon.Dungeon): number
	local n = Dungeon.living(d)
	local waves = Stage.rooms[d.area].waves
	for i = d.wave + 1, #waves do
		n += #waves[i] + math.min(4, d.mission - 1)
	end
	return n
end

local function updateTop(d: Dungeon.Dungeon, dt: number)
	timeText.Text = Ui.clock(d.time)
	local last = Dungeon.ROOMS
	for i, node in nodes do
		local here = i == d.area and not d.won
		node.BackgroundColor3 = if i < d.area
				or d.won
				or (here and d.open)
			then LIME
			elseif here then CYAN:Lerp(WHITE, 0.5 + 0.5 * math.sin(clock * 5))
			elseif i == last then RED
			else STEEL
		if links[i] then
			links[i].BackgroundColor3 = if i < d.area then LIME else LINE
		end
	end

	local n = remaining(d)
	local name = Stage.rooms[d.area].name
	roomText.Text = if d.won
		then "Masmorra completa!"
		elseif d.open then `{name} · Caminho livre!`
		elseif d.area == last then name
		elseif n == 1 then `{name} · Falta 1`
		else `{name} · Faltam {n}`
	roomText.TextColor3 = if d.won or d.open then LIME else WHITE
end

-- Vida do chefe, faixa de perigo e o nome de quem apanhou por último.
local function updateFoes(d: Dungeon.Dungeon, dt: number)
	local foe: Dungeon.Mob? = nil
	local last: Dungeon.Mob? = nil
	for _, m in d.mobs do
		if m.kind == "chefe" then
			foe = m
		elseif m.state ~= "dead" and m.hp < m.maxHp and m.calm < 1.5 then
			if not last or m.calm < last.calm then
				last = m
			end
		end
	end
	bossBox.frame.Visible = foe ~= nil
	if foe then
		bossShown = setBar(bossBar, foe.hp / foe.maxHp, bossShown, dt)
	else
		bossShown = 0
	end
	danger.frame.Visible = foe ~= nil and foe.state == "windup" and STRONG[foe.move] == true
	if last then
		local at = above(last, 2.3)
		mobName.Position = UDim2.fromOffset(at.X, at.Y)
		mobName.Text = MOB_NAMES[last.kind] or last.kind
	end
	mobName.Visible = last ~= nil
end

local function updateHero(h: Dungeon.Hero, save: Progress.Save, dt: number)
	local health = h.hp / h.maxHp
	hpShown = setBar(hpBar, health, hpShown, dt)
	hpBar.fill.BackgroundColor3 = if health > 0.5
		then GREEN
		elseif health > 0.25 then ORANGE
		else RED
	hpText.Text = `{math.ceil(h.hp)} / {h.maxHp}`
	if save.level ~= levelSeen then
		levelSeen = save.level
		level.Text = tostring(save.level)
	end
	setWidth(xpFill, save.xp / Progress.need(save))
	for i, heart in hearts do
		heart.on.Visible = i <= h.lives
	end

	local bars = h.mana / Config.BAR
	for i, fill in manaFill do
		local part = math.clamp(bars - i + 1, 0, 1)
		setWidth(fill, part)
		fill.BackgroundTransparency = if part >= 1 then 0 else 0.4
	end
	for i, s in skills do
		local ready = bars >= i
		s.on.Visible, s.off.Visible = ready, not ready
		for n, pip in s.pips do
			setWidth(pip, bars - n + 1)
		end
	end
	if dashOn and dashOff then
		dashOn.Visible = h.dashCd <= 0
		dashOff.Visible = not dashOn.Visible
	end

	local device = Controls.device()
	if device ~= deviceSeen then
		deviceSeen = device
		local names = KEYS[device] or KEYS.teclado
		for i, s in skills do
			if s.key then
				s.key.Text = names[i]
			end
		end
		if dashKey then
			dashKey.Text = names[4]
		end
	end
end

local function updateCombo(h: Dungeon.Hero, dt: number)
	if h.combo > comboSeen then
		comboPop = 1
	end
	if h.combo > 0 then
		comboText.Text = tostring(h.combo)
		totalText.Text = tostring(total)
		comboRest = if h.combo >= 2 then LINGER else comboRest
	else
		fresh = true
		comboRest -= dt
	end
	comboSeen = h.combo
	comboPop *= math.exp(-12 * dt)
	comboBox.frame.Visible = comboRest > 0 and h.combo ~= 1
	comboText.TextColor3 = if h.combo >= 40 then CORAL elseif h.combo >= 15 then ORANGE else YELLOW
	local grow = 1 + 0.35 * comboPop
	comboText.Size = UDim2.fromScale(112 / 260 * grow, 0.5 * grow)
	setWidth(comboFill, h.comboT / Config.COMBO_TIME)

	rankPop *= math.exp(-6 * dt)
	local pop = 1 + 0.8 * rankPop
	local r = rankBox.w / 2
	rankText.Size = UDim2.fromScale(0.8 * pop, r * 1.16 / rankBox.h * pop)
end

local function updateCharge(h: Dungeon.Hero)
	charge.frame.Visible = h.state == "charge"
	if not charge.frame.Visible then
		return
	end
	local camera = Workspace.CurrentCamera
	local point = camera:WorldToViewportPoint(Vector3.new(h.x, h.y + 8.4, 0))
	charge.frame.Position = UDim2.fromOffset(point.X, point.Y)
	local ready = math.floor(h.charge)
	for i, fill in chargeFill do
		setWidth(fill, h.charge - i + 1)
		fill.BackgroundColor3 = if i <= ready then YELLOW else MANA
	end
	chargeText.Text = if ready > 0 then `Solte! {ready}` else "Carregando"
	chargeText.TextColor3 = if ready > 0 then YELLOW else WHITE
end

-- Saída aberta: fora da tela, seta na beirada; na tela, em cima do portal.
local function updateExit(d: Dungeon.Dungeon)
	go.frame.Visible = d.open and not d.won
	if not go.frame.Visible then
		return
	end
	local camera = Workspace.CurrentCamera
	local at = camera:WorldToViewportPoint(Vector3.new(d.area * Stage.WIDTH, 9, 0))
	local beat = 16 * k * math.abs(math.sin(clock * 5))
	local edge = all.w - go.w - 28 * k
	local x = math.min(at.X - go.w / 2, edge)
	local y = if x == edge then all.h * 0.4 else at.Y
	go.frame.Position = UDim2.fromOffset(x + beat, y)
end

function Hud.update(d: Dungeon.Dungeon, save: Progress.Save, dt: number)
	clock += dt
	if Workspace.CurrentCamera.ViewportSize ~= view then
		build()
	end
	updateTop(d, dt)
	updateFoes(d, dt)
	updateHero(d.hero, save, dt)
	updateCombo(d.hero, dt)
	updateCharge(d.hero)
	updateExit(d)
	updateHint()
	updateNotices(d, dt)
	Numbers.update(dt)
end

return Hud
