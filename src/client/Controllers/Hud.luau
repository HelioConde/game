--!strict
-- Tela de RPG de fase: ficha da heroína, caminho da masmorra, chefe, combo e toque.
-- Os grupos são medidos pela altura da tela, então não deformam no celular largo.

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
local Ui = require("./Ui")

local Hud = {}

local WHITE, INK = Ui.WHITE, Ui.INK
local SLATE = Color3.fromRGB(74, 70, 96)
local YELLOW = Color3.fromRGB(255, 214, 64)
local GREEN = Color3.fromRGB(80, 220, 120)
local ORANGE = Color3.fromRGB(255, 150, 50)
local RED = Color3.fromRGB(240, 72, 72)
local BLUE = Color3.fromRGB(64, 160, 255)
local HAIR = Color3.fromRGB(20, 128, 138)
local SKIN = Color3.fromRGB(255, 220, 190)
local frame, round, outline, label = Ui.frame, Ui.round, Ui.outline, Ui.label
local TOPBAR = 60 -- pixels ocupados pelos botões do próprio Roblox, no canto esquerdo
local MID = Ui.MID
local VEIL_Z = -5.1 -- atrás do chão e dos bonecos, na frente de portais e árvores
local HINT_H = 0.075 -- altura da faixa de dica, em alturas de tela
local NOTICE_TIME = 0.8
local IDLE = 0.5 -- transparência do botão de toque solto

type Bar = { back: Frame, fill: Frame, trail: Frame, shown: number }
type Group = { frame: Frame, w: number, h: number }
type Button = { frame: Frame, text: TextLabel }
-- Dica do Guide: teclas desenhadas (caps) e texto. id igual = mesma dica.
export type Hint = {
	id: string,
	caps: { string },
	text: string,
	button: string?, -- botão de toque que pisca ("stick" = direcional)
	good: boolean?, -- elogio, em verde
}
type Notice = { label: TextLabel, id: number, t: number }

local gui: Frame -- a tela toda; esconder isto esconde o HUD
local groups: { Group } = {}
local fitted = 0
local clock = 0

local layer: Frame -- números de dano, atrás do resto
local level: TextLabel
local lives: TextLabel
local hp: Bar
local hpText: TextLabel
local mana: { Frame } = {}
local manaText: { TextLabel } = {}
local xpFill: Frame
local nodes: { Frame } = {}
local links: { Frame } = {}
local room: TextLabel
local bossBox: Frame
local boss: Bar
local combo: Frame
local comboText: TextLabel
local comboFill: Frame
local comboSeen = 0
local comboPop = 0
local rank: Frame
local rankText: TextLabel
local rankFill: Frame
local rankSeen = 0
local rankPop = 0
local go: Frame
local veil: Part? = nil
local frozen: Color3? = nil
local charge: Frame
local chargeFill: { Frame } = {}
local chargeSlot: { Frame } = {}
local chargeText: TextLabel
local callout: TextLabel
local calloutTween: Tween?
local hintBox: Frame
local hintNow: Hint? = nil
local halos: { [string]: Frame } = {} -- brilho dos botões de toque, por ação
local notices: { Notice } = {}
local panel: Frame
local panelTitle: TextLabel
local panelBody: TextLabel
local panelMain: Frame
local panelButton: TextLabel
local extra: Frame
local extraText: TextLabel
local onExtra: (() -> ())? = nil
local touch: Frame?
local skills: { Button } = {}
local letGo: () -> () = function() end

-- Grupo invisível com largura e altura em alturas de tela.
local function group(parent: Instance, pos: UDim2, anchor: Vector2, w: number, h: number): Frame
	local f = frame(parent, pos, UDim2.fromScale(w, h), INK)
	f.AnchorPoint = anchor
	f.BackgroundTransparency = 1
	f.SizeConstraint = Enum.SizeConstraint.RelativeYY
	table.insert(groups, { frame = f, w = w, h = h })
	return f
end

local function circle(parent: Instance, x: number, y: number, size: number, color: Color3): Frame
	local f = frame(parent, UDim2.fromScale(x, y), UDim2.fromScale(size, size), color)
	f.AnchorPoint = MID
	f.SizeConstraint = Enum.SizeConstraint.RelativeYY
	round(f, 0.5)
	return f
end

local function bar(parent: Instance, pos: UDim2, size: UDim2, color: Color3): Bar
	local back = frame(parent, pos, size, INK)
	round(back, 0.35)
	outline(back, INK, 2)
	local trail = frame(back, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), WHITE)
	round(trail, 0.35)
	local fill = frame(back, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), color)
	round(fill, 0.35)
	return { back = back, fill = fill, trail = trail, shown = 0 }
end

-- O rastro branco mostra quanto o último golpe tirou.
local function setBar(b: Bar, value: number, dt: number)
	value = math.clamp(value, 0, 1)
	b.fill.Size = UDim2.fromScale(value, 1)
	b.shown = math.max(value, b.shown + (value - b.shown) * (1 - math.exp(-3 * dt)))
	b.trail.Size = UDim2.fromScale(b.shown, 1)
end

local function buildHero()
	local box = group(gui, UDim2.new(0.02, 0, 0, TOPBAR), Vector2.zero, 0.52, 0.17)

	-- retrato em blocos, provisório como o boneco
	local face = frame(box, UDim2.fromScale(0, 0), UDim2.fromScale(0.86, 0.86), ORANGE)
	face.SizeConstraint = Enum.SizeConstraint.RelativeYY
	round(face, 0.2)
	outline(face, INK, 3)
	round(frame(face, UDim2.fromScale(0.14, 0.1), UDim2.fromScale(0.72, 0.8), HAIR), 0.3)
	round(frame(face, UDim2.fromScale(0.26, 0.32), UDim2.fromScale(0.48, 0.44), SKIN), 0.25)
	for _, x in { 0.35, 0.57 } do
		round(frame(face, UDim2.fromScale(x, 0.47), UDim2.fromScale(0.08, 0.17), INK), 0.4)
	end
	round(frame(face, UDim2.fromScale(0.22, 0.24), UDim2.fromScale(0.38, 0.14), HAIR), 0.4)

	local badge = frame(box, UDim2.fromScale(0.02, 0.72), UDim2.fromScale(0.24, 0.28), INK)
	round(badge, 0.4)
	level = label(badge, UDim2.fromScale(0.08, 0.1), UDim2.fromScale(0.84, 0.8), "", YELLOW)

	local name = label(
		box,
		UDim2.fromScale(0.32, 0.01),
		UDim2.fromScale(0.46, 0.22),
		"LIA · ARQUEIRA",
		WHITE
	)
	name.TextXAlignment = Enum.TextXAlignment.Left
	lives = label(box, UDim2.fromScale(0.8, 0.03), UDim2.fromScale(0.2, 0.18), "", YELLOW)
	lives.TextXAlignment = Enum.TextXAlignment.Right

	hp = bar(box, UDim2.fromScale(0.32, 0.29), UDim2.fromScale(0.68, 0.24), GREEN)
	hpText = label(hp.back, UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.84), "", WHITE)

	-- cada pedaço é um especial: 1, 2 ou 3 barras
	for i = 1, Config.BARS do
		local slot = frame(
			box,
			UDim2.fromScale(0.32 + (i - 1) * 0.231, 0.62),
			UDim2.fromScale(0.218, 0.17),
			INK
		)
		round(slot, 0.35)
		outline(slot, INK, 2)
		mana[i] = frame(slot, UDim2.fromScale(0, 0), UDim2.fromScale(0, 1), BLUE)
		round(mana[i], 0.35)
		manaText[i] =
			label(slot, UDim2.fromScale(0, 0.02), UDim2.fromScale(1, 0.96), tostring(i), WHITE)
	end

	local xp = frame(box, UDim2.fromScale(0.32, 0.88), UDim2.fromScale(0.68, 0.08), INK)
	round(xp, 0.5)
	outline(xp, INK, 2)
	xpFill = frame(xp, UDim2.fromScale(0, 0), UDim2.fromScale(0, 1), YELLOW)
	round(xpFill, 0.5)
end

local function buildPath()
	local box = group(gui, UDim2.fromScale(0.5, 0.015), Vector2.new(0.5, 0), 0.62, 0.125)
	local function at(i: number): number
		return 0.1 + 0.8 * (i - 1) / (Dungeon.ROOMS - 1)
	end
	for i = 1, Dungeon.ROOMS - 1 do
		local link =
			frame(box, UDim2.fromScale(at(i), 0.31), UDim2.fromScale(at(i + 1) - at(i), 0.1), INK)
		outline(link, INK, 2)
		links[i] = link
	end
	for i = 1, Dungeon.ROOMS do
		local node = circle(box, at(i), 0.36, 0.49, SLATE)
		outline(node, INK, 3)
		nodes[i] = node
		if i < Dungeon.ROOMS then
			label(node, UDim2.fromScale(0.1, 0.17), UDim2.fromScale(0.8, 0.66), tostring(i), WHITE)
		else
			-- o chefe é uma carranca: olhos e boca
			for _, x in { 0.2, 0.56 } do
				local eye = frame(node, UDim2.fromScale(x, 0.3), UDim2.fromScale(0.24, 0.2), YELLOW)
				round(eye, 0.5)
			end
			round(frame(node, UDim2.fromScale(0.25, 0.64), UDim2.fromScale(0.5, 0.13), INK), 0.4)
		end
	end
	-- uma linha só: em cima dela ficam os monstros das plataformas altas
	room = label(box, UDim2.fromScale(0, 0.7), UDim2.fromScale(1, 0.33), "", WHITE)

	-- embaixo e no centro: do lado da vida da Lia pareceria jogo de luta
	bossBox = group(gui, UDim2.fromScale(0.5, 0.975), Vector2.new(0.5, 1), 0.68, 0.09)
	label(bossBox, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.52), Stage.boss, WHITE)
	boss = bar(bossBox, UDim2.fromScale(0, 0.6), UDim2.fromScale(1, 0.36), RED)
	bossBox.Visible = false
end

local function buildAction()
	rank = group(gui, UDim2.fromScale(0.98, 0.015), Vector2.new(1, 0), 0.24, 0.125)
	label(rank, UDim2.fromScale(0, 0.4), UDim2.fromScale(0.42, 0.28), "RANK", WHITE)
	rankText = label(rank, UDim2.fromScale(0.72, 0.42), UDim2.fromScale(0.56, 0.84), "", WHITE)
	rankText.AnchorPoint = MID
	local track = frame(rank, UDim2.fromScale(0, 0.88), UDim2.fromScale(1, 0.09), INK)
	round(track, 0.5)
	outline(track, INK, 2)
	rankFill = frame(track, UDim2.fromScale(0, 0), UDim2.fromScale(0, 1), WHITE)
	round(rankFill, 0.5)
	rank.Visible = false

	combo = group(gui, UDim2.fromScale(0.98, 0.15), Vector2.new(1, 0), 0.34, 0.18)
	comboText = label(combo, UDim2.fromScale(1, 0.34), UDim2.fromScale(1, 0.66), "", WHITE)
	comboText.AnchorPoint = Vector2.new(1, 0.5)
	comboText.TextXAlignment = Enum.TextXAlignment.Right
	local word = label(combo, UDim2.fromScale(0, 0.66), UDim2.fromScale(1, 0.22), "COMBO", YELLOW)
	word.TextXAlignment = Enum.TextXAlignment.Right
	local left = frame(combo, UDim2.fromScale(0.5, 0.92), UDim2.fromScale(0.5, 0.06), INK)
	comboFill = frame(left, UDim2.fromScale(1, 0), UDim2.fromScale(1, 1), YELLOW)
	comboFill.AnchorPoint = Vector2.new(1, 0)
	combo.Visible = false

	go = group(gui, UDim2.fromScale(0.98, 0.38), Vector2.new(1, 0.5), 0.27, 0.1)
	label(go, UDim2.fromScale(0, 0.05), UDim2.fromScale(0.5, 0.9), "VÁ!", GREEN)
	-- duas setas: primeiro o contorno das quatro barras, depois a cor
	for _, layerOf in { { color = INK, grow = 0.012 }, { color = GREEN, grow = 0 } } do
		for _, x in { 0.63, 0.83 } do
			for _, side in { -1, 1 } do
				local bit = frame(
					go,
					UDim2.fromScale(x, 0.5 + side * 0.17),
					UDim2.fromScale((0.058 + layerOf.grow) / 0.27, (0.018 + layerOf.grow) / 0.1),
					layerOf.color
				)
				bit.AnchorPoint = MID
				bit.Rotation = -side * 45
			end
		end
	end
	go.Visible = false

	charge = group(gui, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 1), 0.2, 0.07)
	chargeText = label(charge, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.55), "", WHITE)
	for i = 1, Config.BARS do
		local slot =
			frame(charge, UDim2.fromScale((i - 1) * 0.345, 0.65), UDim2.fromScale(0.31, 0.35), INK)
		round(slot, 0.4)
		outline(slot, INK, 2)
		chargeSlot[i] = slot
		chargeFill[i] = frame(slot, UDim2.fromScale(0, 0), UDim2.fromScale(0, 1), BLUE)
		round(chargeFill[i], 0.4)
	end
	charge.Visible = false

	callout = label(gui, UDim2.fromScale(0.5, 0.33), UDim2.fromScale(0.5, 0.11), "", YELLOW)
	callout.AnchorPoint = MID
	callout.Visible = false

	hintBox = frame(gui, UDim2.new(), UDim2.new(), INK)
	hintBox.AnchorPoint = MID
	hintBox.BackgroundTransparency = 0.35
	hintBox.Visible = false
	round(hintBox, 0.3)
end

local function buildTouch(): Frame
	local root = frame(gui, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), INK)
	root.BackgroundTransparency = 1

	-- o direcional nasce onde o polegar encosta, em qualquer ponto desta área;
	-- parado é só uma sombra, para não esconder a fase
	local rest = UDim2.fromScale(0.34, 0.72)
	local zone = frame(root, UDim2.fromScale(0, 0.42), UDim2.fromScale(0.42, 0.58), INK)
	zone.BackgroundTransparency = 1
	zone.Active = true
	local base = circle(zone, 0, 0, 0.52, WHITE)
	base.Position = rest
	local knob = circle(base, 0.5, 0.5, 0.42, WHITE)
	local function fade(touched: boolean)
		base.BackgroundTransparency = if touched then 0.75 else 0.9
		knob.BackgroundTransparency = if touched then 0.3 else 0.75
	end
	fade(false)
	local function halo(action: string, on: Frame)
		halos[action] = circle(on, 0.5, 0.5, 1, WHITE)
		halos[action].Visible = false
	end
	halo("stick", base)

	local thumb: InputObject? = nil
	local center = Vector2.zero
	local function track(input: InputObject)
		local radius = math.max(1, base.AbsoluteSize.X / 2)
		local v = (Vector2.new(input.Position.X, input.Position.Y) - center) / radius
		if v.Magnitude > 1 then
			v = v.Unit
		end
		knob.Position = UDim2.fromScale(0.5 + v.X * 0.4, 0.5 + v.Y * 0.4)
		Controls.stick(v.X, v.Y > 0.6)
	end
	local function dropThumb()
		thumb = nil
		fade(false)
		base.Position = rest
		knob.Position = UDim2.fromScale(0.5, 0.5)
		Controls.stick(0, false)
	end
	zone.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch and not thumb then
			thumb = input
			fade(true)
			center = Vector2.new(input.Position.X, input.Position.Y)
			local at = center - zone.AbsolutePosition
			base.Position = UDim2.fromOffset(at.X, at.Y)
			track(input)
		end
	end)

	-- botões baixos, na faixa de terra, para não cobrir os monstros no chão;
	-- medidas em alturas de tela
	local W, H = 0.85, 0.27
	local pad = group(root, UDim2.fromScale(0.985, 0.975), Vector2.new(1, 1), W, H)
	local owner: { [InputObject]: Frame } = {}
	local shooter: InputObject? = nil
	local function button(
		right: number,
		up: number,
		size: number,
		text: string,
		action: string,
		color: Color3
	): Button
		local b = circle(pad, 1 - right / W, 1 - up / H, size / H, color)
		b.BackgroundTransparency = IDLE
		b.Active = true
		local l = label(b, UDim2.fromScale(0.12, 0.34), UDim2.fromScale(0.76, 0.32), text, WHITE)
		b.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch then
				owner[input] = b
				b.BackgroundTransparency = 0.1
				if action == "attack" then
					shooter = input
				end
				Controls.press(action)
			end
		end)
		halo(action, b)
		return { frame = b, text = l }
	end
	button(0.11, 0.122, 0.215, "ATIRAR", "attack", RED)
	button(0.317, 0.09, 0.17, "PULO", "jump", GREEN)
	button(0.49, 0.082, 0.15, "CORRE", "dash", ORANGE)
	for i, at in { Vector2.new(0.642, 0.205), Vector2.new(0.642, 0.065), Vector2.new(0.777, 0.135) } do
		skills[i] = button(at.X, at.Y, 0.125, tostring(i), `skill{i}`, BLUE)
		skills[i].text.Position = UDim2.fromScale(0.15, 0.2)
		skills[i].text.Size = UDim2.fromScale(0.7, 0.6)
	end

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
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input == thumb then
			track(input)
		end
	end)
	-- no serviço, e não no botão: vale mesmo se o dedo escorregar para fora
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input == thumb then
			dropThumb()
		end
		lift(input)
	end)
	letGo = function()
		dropThumb()
		for input in table.clone(owner) do
			lift(input)
		end
	end
	UserInputService.WindowFocusReleased:Connect(letGo)
	return root
end

local function buildPanel()
	panel = group(gui, UDim2.fromScale(0.5, 0.56), MID, 1.12, 0.6)
	panel.BackgroundTransparency = 0.1
	panel.Active = true
	round(panel, 0.06)
	outline(panel, ORANGE, 3)
	panelTitle = label(panel, UDim2.fromScale(0.05, 0.07), UDim2.fromScale(0.9, 0.2), "", YELLOW)
	panelBody = label(panel, UDim2.fromScale(0.06, 0.32), UDim2.fromScale(0.88, 0.36), "", WHITE)
	local back = frame(panel, UDim2.fromScale(0.22, 0.74), UDim2.fromScale(0.56, 0.2), ORANGE)
	round(back, 0.4)
	outline(back, INK, 3)
	panelButton = label(back, UDim2.fromScale(0.05, 0.18), UDim2.fromScale(0.9, 0.64), "", WHITE)
	panelMain = back
	extra = frame(panel, UDim2.fromScale(0.05, 0.74), UDim2.fromScale(0.42, 0.2), BLUE)
	extra.Active = true
	round(extra, 0.4)
	outline(extra, INK, 3)
	extraText = label(extra, UDim2.fromScale(0.06, 0.18), UDim2.fromScale(0.88, 0.64), "", WHITE)

	panel.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType ~= Enum.UserInputType.Touch
			and input.UserInputType ~= Enum.UserInputType.MouseButton1
		then
			return
		end
		-- o painel também recebe o toque dado no segundo botão
		local corner, size = extra.AbsolutePosition, extra.AbsoluteSize
		local x, y = input.Position.X - corner.X, input.Position.Y - corner.Y
		if onExtra and x >= 0 and y >= 0 and x <= size.X and y <= size.Y then
			onExtra()
		else
			Controls.press("attack")
			Controls.release("attack") -- confirma sem começar a carregar
		end
	end)
	panel.Visible = false
end

function Hud.start()
	local screen = Ui.screen("Hud")
	gui = frame(screen, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), INK)
	gui.BackgroundTransparency = 1

	layer = frame(gui, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), INK)
	layer.BackgroundTransparency = 1
	Numbers.start(layer)
	buildHero()
	buildPath()
	buildAction()
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		touch = buildTouch()
		-- embaixo ficam os dedos: a vida do chefe sobe
		bossBox.Position = UDim2.fromScale(0.5, 0.155)
		bossBox.AnchorPoint = Vector2.new(0.5, 0)
		callout.Position = UDim2.fromScale(0.5, 0.37)
	end
	buildPanel()
end

-- Some com tudo (inclusive o painel) enquanto outra tela está aberta.
function Hud.setVisible(on: boolean)
	gui.Visible = on
	if not on then
		letGo()
	end
end

-- extraButton é um segundo botão opcional (ex.: "EQUIPAMENTO"); não confirma o painel.
function Hud.panel(
	title: string,
	body: string,
	button: string,
	extraButton: string?,
	onTap: (() -> ())?
)
	onExtra = onTap
	extra.Visible = onTap ~= nil
	extraText.Text = extraButton or ""
	panelMain.Position = UDim2.fromScale(if onTap then 0.53 else 0.22, 0.74)
	panelMain.Size = UDim2.fromScale(if onTap then 0.42 else 0.56, 0.2)
	panelTitle.Text = title
	panelBody.Text = body
	panelButton.Text = button
	panel.Visible = true
	callout.Visible = false
	if touch then
		letGo()
		touch.Visible = false
	end
end

function Hud.hidePanel()
	panel.Visible = false
	if touch then
		touch.Visible = true
	end
end

-- Pode chamar todo quadro: só pula quando a letra sobe.
function Hud.rank(letter: string, progress: number)
	local def = Ui.LETTERS[letter] or Ui.LETTERS.F
	if rankSeen > 0 and def.place > rankSeen then
		rankPop = 1
	end
	rankSeen = def.place
	rank.Visible = true
	rankText.Text = letter
	rankText.TextColor3 = def.color
	rankFill.BackgroundColor3 = def.color
	rankFill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
end

local function newVeil(): Part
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

-- Especial congelando a luta: um véu colorido entre o cenário e os bonecos, que
-- ficam nítidos. nil tira. Pode chamar todo quadro: só age quando a cor muda.
function Hud.freeze(color: Color3?)
	if color == frozen then
		return
	end
	frozen = color
	local p = veil or newVeil()
	veil = p
	if color then
		local at = Workspace.CurrentCamera.CFrame.Position
		p.CFrame = CFrame.new(at.X, at.Y, VEIL_Z)
		p.Color = color:Lerp(INK, 0.55)
	end
	Ui.tween(p, if color then 0.06 else 0.18, Enum.EasingStyle.Quad, {
		Transparency = if color then 0.2 else 1,
	})
end

function Hud.callout(text: string, color: Color3?)
	if calloutTween then
		calloutTween:Cancel()
	end
	callout.Text = text
	callout.TextColor3 = color or YELLOW
	callout.Visible = true
	callout.Size = UDim2.fromScale(0.7, 0.17)
	local info = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local tween = TweenService:Create(callout, info, { Size = UDim2.fromScale(0.5, 0.11) })
	calloutTween = tween
	tween:Play()
	task.delay(1, function()
		if calloutTween == tween then
			callout.Visible = false
		end
	end)
end

function Hud.damage(at: Vector3, amount: number, style: string)
	local point, visible = Workspace.CurrentCamera:WorldToViewportPoint(at)
	if not visible then
		return
	end
	local size, color, text = 0.055, WHITE, tostring(amount)
	if style == "big" then
		size, color = 0.09, YELLOW
	elseif style == "hurt" then
		size, color, text = 0.07, RED, `-{amount}`
	elseif style == "heal" then
		size, color, text = 0.07, GREEN, `+{amount}`
	end
	Numbers.show(point - Vector3.new(0, 20, 0), text, size, color)
end

local function freeNotice(id: number): Notice
	for _, n in notices do
		if n.id == id or n.id == 0 then
			return n
		end
	end
	local l = label(layer, UDim2.new(), UDim2.new(), "!", YELLOW)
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
				local top = Vector3.new(mob.x, mob.y + Config.MOBS[mob.kind].height + 3, 0)
				local at = Workspace.CurrentCamera:WorldToViewportPoint(top)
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

-- Onde cabe a dica no toque: na terra, entre o direcional e os botões.
local function touchGap(): (number, number)
	local view = Workspace.CurrentCamera.ViewportSize
	local tall = view.Y / math.max(1, view.X)
	return 0.143 + 0.155 * tall, 0.98 - 0.85 * tall * fitted
end

-- Mostra a dica (nil esconde). Pode chamar todo quadro: só refaz quando o id muda.
function Hud.hint(new: Hint?)
	local old = hintNow
	hintNow = new
	if (old and old.id) == (new and new.id) then
		return
	end
	for _, halo in halos do
		halo.Visible = false
	end
	if not new then
		return
	end
	for _, child in hintBox:GetChildren() do
		if child:IsA("Frame") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local color = if new.good then GREEN else WHITE
	if touch and #new.caps == 0 then
		local left, right = touchGap()
		hintBox.SizeConstraint = Enum.SizeConstraint.RelativeXY
		hintBox.Position = UDim2.fromScale((left + right) / 2, 0.86)
		hintBox.Size = UDim2.fromScale(right - left, 0.15)
		label(hintBox, UDim2.fromScale(0.04, 0.12), UDim2.fromScale(0.92, 0.76), new.text, color)
		return
	end
	-- teclas e texto lado a lado; larguras em alturas da faixa
	local parts: { { text: string, w: number, cap: boolean } } = {}
	local total = 0.5
	for _, cap in new.caps do
		local w = math.max(0.8, 0.4 + #cap * 0.32)
		table.insert(parts, { text = cap, w = w, cap = true })
		total += w + 0.2
	end
	local w = #new.text * 0.29 + 0.2
	table.insert(parts, { text = new.text, w = w, cap = false })
	total += w
	hintBox.SizeConstraint = Enum.SizeConstraint.RelativeYY
	hintBox.Size = UDim2.fromScale(total * HINT_H, HINT_H)
	local x = 0.25
	for _, part in parts do
		local at, size = UDim2.fromScale(x / total, 0.12), UDim2.fromScale(part.w / total, 0.76)
		if part.cap then
			local key = frame(hintBox, at, size, SLATE)
			round(key, 0.2)
			outline(key, WHITE, 2)
			label(key, UDim2.fromScale(0.1, 0.14), UDim2.fromScale(0.8, 0.72), part.text, WHITE)
			x += part.w + 0.2
		else
			label(
				hintBox,
				at + UDim2.fromScale(0, 0.06),
				size - UDim2.fromScale(0, 0.12),
				part.text,
				color
			)
		end
	end
end

local function updateHint()
	local now = hintNow
	hintBox.Visible = now ~= nil and not panel.Visible
	if not now then
		return
	end
	if hintBox.SizeConstraint == Enum.SizeConstraint.RelativeYY then
		-- na terra; com o chefe, a vida dele usa esse lugar e a dica sobe
		hintBox.Position = if bossBox.Visible and not touch
			then UDim2.fromScale(0.6, 0.2)
			else UDim2.fromScale(0.5, 0.93)
	end
	local halo = if now.button then halos[now.button] else nil
	if halo then
		halo.Visible = true
		halo.BackgroundTransparency = 0.6 + 0.35 * math.sin(clock * 7)
	end
end

-- Saída aberta: fora da tela, seta na beirada; na tela, em cima do portal.
local function updateExit(d: Dungeon.Dungeon)
	go.Visible = d.open and not d.won
	if not go.Visible then
		return
	end
	local camera = Workspace.CurrentCamera
	local exit = Vector3.new(d.area * Stage.WIDTH, 9, 0)
	local at = camera:WorldToViewportPoint(exit)
	local beat = 0.012 * math.abs(math.sin(clock * 5))
	if at.X > camera.ViewportSize.X * 0.86 then
		go.AnchorPoint = Vector2.new(1, 0.5)
		go.Position = UDim2.fromScale(0.97 + beat, 0.4)
	else
		go.AnchorPoint = MID
		go.Position = UDim2.fromScale(beat, 0) + UDim2.fromOffset(at.X, at.Y)
	end
end

-- Inclui quem ainda vai aparecer (e o reforço das missões difíceis).
local function remaining(d: Dungeon.Dungeon): number
	local n = Dungeon.living(d)
	local waves = Stage.rooms[d.area].waves
	for i = d.wave + 1, #waves do
		n += #waves[i] + math.min(4, d.mission - 1)
	end
	return n
end

local function updatePath(d: Dungeon.Dungeon, dt: number)
	local last = Dungeon.ROOMS
	for i, node in nodes do
		local here = i == d.area and not d.won
		local size = (if i == last then 0.6 else 0.49)
			+ (if here then 0.09 + 0.04 * math.sin(clock * 5) else 0)
		node.Size = UDim2.fromScale(size, size)
		node.BackgroundColor3 = if i < d.area
				or d.won
				or (here and d.open)
			then GREEN
			elseif i == last then RED
			elseif here then ORANGE
			else SLATE
		if links[i] then
			links[i].BackgroundColor3 = if i < d.area then GREEN else SLATE
		end
	end

	local foe: Dungeon.Mob? = nil
	for _, m in d.mobs do
		if m.kind == "chefe" then
			foe = m
		end
	end
	bossBox.Visible = foe ~= nil
	if foe then
		setBar(boss, foe.hp / foe.maxHp, dt)
	else
		boss.shown = 0
	end

	local n = remaining(d)
	local name = Stage.rooms[d.area].name
	room.Text = if d.won
		then "Masmorra completa!"
		elseif d.open then `{name} · Caminho livre!`
		elseif d.area == last then name
		elseif n == 1 then `{name} · Falta 1`
		else `{name} · Faltam {n}`
	room.TextColor3 = if d.won or d.open then GREEN else WHITE
end

local function updateCharge(h: Dungeon.Hero)
	charge.Visible = h.state == "charge"
	if not charge.Visible then
		return
	end
	local point = Workspace.CurrentCamera:WorldToViewportPoint(Vector3.new(h.x, h.y + 8, 0))
	charge.Position = UDim2.fromOffset(point.X, point.Y)
	local ready = math.floor(h.charge)
	for i, fill in chargeFill do
		fill.Size = UDim2.fromScale(math.clamp(h.charge - i + 1, 0, 1), 1)
		fill.BackgroundColor3 = if i <= ready then YELLOW else BLUE
		-- sem mana para esta barra
		chargeSlot[i].BackgroundTransparency = if h.mana >= i * Config.BAR then 0 else 0.7
	end
	chargeText.Text = if ready > 0 then `SOLTE! {ready}` else "CARREGANDO"
	chargeText.TextColor3 = if ready > 0 then YELLOW else WHITE
end

-- Em tela quase quadrada (tablet) os grupos encolhem para não se encostarem.
local function fit()
	local view = Workspace.CurrentCamera.ViewportSize
	local k = math.min(1, view.X / math.max(1, view.Y) / 1.75)
	if k ~= fitted then
		fitted = k
		for _, g in groups do
			g.frame.Size = UDim2.fromScale(g.w * k, g.h * k)
		end
	end
end

function Hud.update(d: Dungeon.Dungeon, save: Progress.Save, dt: number)
	local h = d.hero
	clock += dt
	fit()

	local health = h.hp / h.maxHp
	setBar(hp, health, dt)
	hp.fill.BackgroundColor3 = if health > 0.5 then GREEN elseif health > 0.25 then ORANGE else RED
	hpText.Text = `{math.ceil(h.hp)}/{h.maxHp}`
	level.Text = `Nv {save.level}`
	lives.Text = `VIDAS {math.max(0, h.lives)}`
	xpFill.Size = UDim2.fromScale(math.clamp(save.xp / Progress.need(save), 0, 1), 1)
	for i, fill in mana do
		local part = math.clamp(h.mana / Config.BAR - i + 1, 0, 1)
		fill.Size = UDim2.fromScale(part, 1)
		fill.BackgroundTransparency = if part >= 1 then 0 else 0.45
		manaText[i].Visible = part >= 1
	end
	for i, s in skills do
		local ready = h.mana >= i * Config.BAR
		s.frame.BackgroundColor3 = if ready then BLUE else SLATE
		s.text.TextTransparency = if ready then 0 else 0.55
	end

	updatePath(d, dt)

	if h.combo > comboSeen then
		comboPop = 1
	end
	comboSeen = h.combo
	comboPop *= math.exp(-12 * dt)
	combo.Visible = h.combo >= 2
	comboText.Text = tostring(h.combo)
	comboText.TextColor3 = if h.combo >= 40 then RED elseif h.combo >= 15 then ORANGE else WHITE
	comboText.Size = UDim2.fromScale(1, 0.66 + 0.3 * comboPop)
	comboFill.Size = UDim2.fromScale(math.clamp(h.comboT / Config.COMBO_TIME, 0, 1), 1)

	rankPop *= math.exp(-6 * dt)
	rankText.Size = UDim2.fromScale(0.56 * (1 + 0.7 * rankPop), 0.84 * (1 + 0.7 * rankPop))

	updateExit(d)
	updateCharge(h)
	updateHint()
	updateNotices(d, dt)
	Numbers.update(dt)
end

return Hud
