--!strict
-- Mapa e ficha da masmorra. À esquerda, o caminho das dificuldades; à direita, a ficha
-- da escolhida: chefe, história curta, recorde, missões, prêmios e "Iniciar".
-- Só mostra o que recebe; quem decide é quem abriu.
-- As peças de tela são criadas uma vez e reaproveitadas: abrir só troca textos.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Controls = require("./Controls")
local Fx = require("./Fx")
local Outfits = require(ReplicatedStorage.Shared.Outfits)
local Stage = require(ReplicatedStorage.Shared.Stage)
local Tile = require("./Tile")
local Ui = require("./Ui")

local Gate = {}

export type Info = {
	unlocked: number,
	selected: number,
	records: { [string]: { letter: string?, time: number? } }, -- dificuldade em texto
	missions: { Ui.Mission }, -- as da dificuldade escolhida ao abrir
	missionsFor: ((difficulty: number) -> { Ui.Mission })?, -- ao trocar de dificuldade
	drops: { string }?, -- ids de peças para mostrar; sem isto, a tela escolhe
	character: string?,
	note: string?, -- aviso curto, ex.: "Carregando seu progresso..."
}
export type Actions = {
	play: (difficulty: number) -> (),
	gear: () -> (),
	back: (() -> ())?, -- com ele aparece o X (volta ao acampamento)
}

type Box = Ui.Box
type Node = {
	box: Box,
	ring: { Frame },
	fill: { Frame },
	number: TextLabel,
	lock: Frame,
	letter: TextLabel,
	glow: Frame,
	level: number,
}
type Line = {
	box: Box,
	dot: Frame,
	text: TextLabel,
	reward: TextLabel,
	progress: TextLabel,
}

local WHITE, NIGHT, STEEL, LINE = Ui.WHITE, Ui.NIGHT, Ui.STEEL, Ui.LINE
local DIM, CYAN, VIVID = Ui.DIM, Ui.CYAN, Ui.VIVID
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local GUARD = 0.25 -- o botão que fechou a tela anterior não vale aqui
local NODES = 7 -- pontos no mapa por vez
local CARD_W, CARD_H = 560, 470 -- desenho da ficha, em unidades
local STORY = {
	"Dizem que a mata sussurra",
	"para quem sabe ouvir. No",
	"fundo dela, o Carvalhão",
	"Ancião guarda o caminho.",
}
-- lugar de cada ponto no mapa, em frações
local PATH = {
	{ 0.12, 0.8 },
	{ 0.33, 0.66 },
	{ 0.2, 0.46 },
	{ 0.44, 0.36 },
	{ 0.66, 0.5 },
	{ 0.86, 0.38 },
	{ 0.7, 0.2 },
}
local CHAMPION = { 0.4, 0.13 }
local TREES = {
	{ 0.05, 0.6, 1 },
	{ 0.3, 0.86, 1.2 },
	{ 0.5, 0.76, 0.9 },
	{ 0.56, 0.9, 1.1 },
	{ 0.08, 0.3, 1.1 },
	{ 0.3, 0.24, 0.8 },
	{ 0.56, 0.24, 1 },
	{ 0.5, 0.56, 1.1 },
	{ 0.82, 0.62, 1.2 },
	{ 0.9, 0.84, 1 },
	{ 0.74, 0.8, 0.8 },
	{ 0.92, 0.2, 0.9 },
}
local PLAY: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Z] = true,
	[Enum.KeyCode.J] = true,
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.Return] = true,
	[Enum.KeyCode.KeypadEnter] = true,
	[Enum.KeyCode.ButtonA] = true,
	[Enum.KeyCode.ButtonX] = true,
}
local STEP: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.Left] = -1,
	[Enum.KeyCode.A] = -1,
	[Enum.KeyCode.DPadLeft] = -1,
	[Enum.KeyCode.Right] = 1,
	[Enum.KeyCode.D] = 1,
	[Enum.KeyCode.DPadRight] = 1,
}

local screen: ScreenGui? = nil
local root: Frame? = nil -- fica guardada depois de fechar
local shown = false
local view = Vector2.zero
local info: Info
local on: Actions
local level = 1
local first = 1 -- dificuldade do primeiro ponto do mapa
local ready = 0 -- hora em que os botões passam a valer

local nodes: { Node } = {}
local links: { { Frame } } = {}
local pager: { [number]: Frame } = {}
local closeBox: Frame
local subtitle: TextLabel
local letterText: TextLabel
local bestText: TextLabel
local lines: { Line } = {}
local noMission: TextLabel
local prizes: { Tile.Tile } = {}
local prizeText: TextLabel
local noteText: TextLabel

-- O chefe de braços erguidos. y para cima, em studs, com o chão em 0.
local function bossFlats(): { Ui.Flat }
	local rgb = Color3.fromRGB
	local bark, barkDark, barkLight = rgb(134, 90, 58), rgb(84, 54, 40), rgb(168, 118, 78)
	local leaf, leafDark = rgb(214, 180, 58), rgb(168, 134, 40)
	local dark, amber = rgb(34, 20, 26), rgb(255, 214, 80)
	local out: { Ui.Flat } = {}
	local function add(x: number, y: number, w: number, h: number, color: Color3, deg: number?)
		table.insert(out, { x = x, y = -y, w = w, h = h, deg = deg or 0, color = color })
	end
	local function both(x: number, y: number, w: number, h: number, color: Color3, deg: number?)
		add(x, y, w, h, color, deg)
		add(-x, y, w, h, color, -(deg or 0))
	end
	both(1.35, 1.4, 1.7, 1.7, barkDark)
	both(1.35, 0.4, 2.3, 0.8, bark)
	both(3.6, 6.4, 1.2, 3, bark, 45)
	both(4.8, 8.6, 1.6, 2.8, bark, 12)
	for _, x in { 4.5, 5.2, 5.9 } do
		both(x, 11.3, 0.45, 1.1, barkDark, (x - 5.2) * 24)
	end
	both(5.2, 10.2, 2.2, 1.5, barkLight, 6)
	both(4.8, 8.8, 1.9, 0.6, leaf, 12)
	add(0, 3, 4.8, 2.4, bark)
	add(0, 5.5, 4.2, 3.6, bark)
	both(1.85, 3.6, 0.5, 2.4, barkDark)
	both(2.6, 6.6, 2.2, 1.3, leafDark, 10)
	add(0, 8, 6.6, 1.8, leaf)
	add(0.3, 9.4, 5, 1.6, leaf)
	add(-0.3, 10.5, 2.8, 1.1, leaf)
	add(-2, 7.7, 2.6, 1.3, leafDark)
	add(1.9, 8.9, 1.8, 1.1, leafDark)
	both(1, 5.9, 1.3, 1.05, dark)
	both(0.9, 5.85, 0.75, 0.6, amber)
	both(1, 6.6, 1.9, 0.5, barkDark, -18)
	add(0, 5.1, 0.7, 1.2, barkLight)
	add(0, 4.1, 2.6, 0.9, dark)
	both(0.7, 4.3, 0.4, 0.55, barkLight)
	add(0, 3.3, 2.8, 0.7, leafDark)
	add(0, 2.7, 1.6, 0.8, leaf)
	return out
end

-- Quatro peças que a pessoa ainda não começa usando.
local function previewDrops(character: string): { string }
	local starter = Outfits.CHARACTERS[character].set
	local sets: { string } = {}
	for name in Outfits.SETS do
		if name ~= starter then
			table.insert(sets, name)
		end
	end
	table.sort(sets)
	local out: { string } = {}
	for _, name in sets do
		for _, slot in { "arma", "peito", "elmo" } do
			if #out < 3 then
				table.insert(out, Outfits.SETS[name][slot])
			end
		end
	end
	local extras: { string } = {}
	for id, piece in Outfits.PIECES do
		if table.find(Outfits.ACCESSORIES, piece.slot) then
			table.insert(extras, id)
		end
	end
	table.sort(extras)
	table.insert(out, extras[1])
	return out
end

-- ------------------------------------------------------------------ textos

local function paint(bars: { Frame }, color: Color3)
	for _, bar in bars do
		bar.BackgroundColor3 = color
	end
end

local function drawMap()
	for i, node in nodes do
		local n = first + i - 1
		local open = n <= info.unlocked
		local record = info.records[tostring(n)]
		local letter = record and record.letter
		local picked = n == level
		node.level = n
		node.number.Text = tostring(n)
		node.number.Visible = open
		node.lock.Visible = not open
		node.glow.Visible = picked
		paint(
			node.ring,
			if picked then WHITE elseif letter then Ui.LIME elseif open then CYAN else LINE
		)
		paint(node.fill, if picked then VIVID elseif open then STEEL else NIGHT)
		node.letter.Text = letter or ""
		if letter and Ui.LETTERS[letter] then
			node.letter.TextColor3 = Ui.LETTERS[letter].color
		end
		local path = links[i] -- o último ponto não tem caminho adiante
		if path then
			for _, dot in path do
				dot.BackgroundColor3 = if n < info.unlocked then CYAN else LINE
				dot.BackgroundTransparency = if n < info.unlocked then 0 else 0.5
			end
		end
	end
	pager[-1].Visible = first > 1
	pager[1].Visible = first + NODES - 1 <= info.unlocked
end

local function drawMissions(list: { Ui.Mission })
	for i, line in lines do
		local mission = list[i]
		line.box.frame.Visible = mission ~= nil
		if mission then
			line.dot.BackgroundColor3 = if mission.done then Ui.LIME else STEEL
			line.text.Text = mission.text
			line.reward.Text = mission.reward or ""
			line.progress.Text = if mission.done then "Pronta" else mission.progress
			line.progress.TextColor3 = if mission.done then Ui.LIME else DIM
		end
	end
	noMission.Visible = #list == 0
end

local function drawCard()
	local character = info.character or "lia"
	subtitle.Text = `Dificuldade {level}`
	local record = info.records[tostring(level)]
	local letter = record and record.letter
	local time = record and record.time
	letterText.Text = letter or "?"
	letterText.TextColor3 = if letter and Ui.LETTERS[letter] then Ui.LETTERS[letter].color else DIM
	bestText.Text = if time
		then Ui.clock(time)
		elseif letter then "Sem tempo"
		else "Ainda não vencida"
	local drops = info.drops or previewDrops(character)
	for i, tile in prizes do
		local id = drops[i]
		Tile.set(tile, if id then { piece = id, rarity = "lendario" } else nil, character)
	end
	prizeText.Text = `Peças de nível {level}`
	noteText.Text = info.note
		or (if level == info.unlocked then `Vença para liberar a {level + 1}` else "")
	noteText.TextColor3 = if info.note then Ui.MARK else DIM
end

-- ------------------------------------------------------------------ ações

local function active(): boolean
	return shown and os.clock() >= ready
end

local function select(n: number)
	if not active() or n < 1 or n > info.unlocked or n == level then
		return
	end
	level = n
	if n < first or n > first + NODES - 1 then
		first = math.max(1, n - NODES // 2)
	end
	Fx.sound("clique")
	drawMap()
	drawCard()
	if info.missionsFor then
		drawMissions(info.missionsFor(level))
	end
end

local function turn(side: number)
	if active() then
		first = math.max(1, first + side * (NODES - 2))
		Fx.sound("clique")
		drawMap()
	end
end

local function once(act: () -> ())
	if active() then
		ready = os.clock() + 0.5 -- toque duplo não vale por dois
		act()
	end
end

local function play()
	once(function()
		on.play(level)
	end)
end

local function gear()
	once(on.gear)
end

local function leave()
	local back = on.back
	if back then
		once(back)
	end
end

-- -------------------------------------------------------------- construção

local function buildMap(map: Box, k: number, touch: boolean)
	for _, tree in TREES do
		local size = 58 * k * tree[3]
		Ui.icon(map, map.w * tree[1], map.h * tree[2], size, "arvore", Color3.fromRGB(30, 66, 74))
	end
	local r = math.max(30 * k, if touch then 23 else 0)
	-- o caminho pontilhado fica por baixo dos pontos
	for i = 1, NODES - 1 do
		local a, b = PATH[i], PATH[i + 1]
		local dots: { Frame } = {}
		local dx, dy = (b[1] - a[1]) * map.w, (b[2] - a[2]) * map.h
		local count = math.floor(math.sqrt(dx * dx + dy * dy) / (15 * k))
		for step = 1, count - 1 do
			local t = step / count
			local x, y = a[1] * map.w + dx * t, a[2] * map.h + dy * t
			local dot = Ui.box(map, x - 2.5 * k, y - 2.5 * k, 5 * k, 5 * k, LINE)
			Ui.round(dot.frame, 0.5)
			table.insert(dots, dot.frame)
		end
		links[i] = dots
	end
	for i = 1, NODES do
		local size = r * 2
		local box = Ui.box(map, PATH[i][1] * map.w - r, PATH[i][2] * map.h - r, size, size)
		local glow = Ui.box(box, -r * 0.35, -r * 0.35, size + r * 0.7, size + r * 0.7, VIVID)
		glow.frame.BackgroundTransparency = 0.7
		Ui.round(glow.frame, 0.5)
		local ring = Ui.hexagon(box, r, r, r, LINE)
		local fill = Ui.hexagon(box, r, r, r * 0.86, STEEL)
		local number = Ui.write(box, r * 0.4, r * 0.56, r * 1.2, r * 0.88, "", WHITE)
		local lock = Ui.icon(box, r, r, r * 0.9, "tranca", LINE)
		local letter = Ui.write(box, r * 1.3, r * 1.25, r * 0.9, r * 0.8, "", WHITE)
		Ui.outline(letter, NIGHT, 2)
		local node: Node = {
			box = box,
			ring = ring,
			fill = fill,
			number = number,
			lock = lock,
			letter = letter,
			glow = glow.frame,
			level = i,
		}
		nodes[i] = node
		Ui.onTap(box, function()
			select(node.level)
		end)
	end
	-- modo Campeão, ainda por vir
	local cx, cy = CHAMPION[1] * map.w, CHAMPION[2] * map.h
	Ui.hexagon(map, cx, cy, r, LINE)
	Ui.hexagon(map, cx, cy, r * 0.86, NIGHT)
	Ui.icon(map, cx, cy, r * 0.95, "coroa", LINE)
	Ui.write(map, cx - 80 * k, cy + r * 1.08, 160 * k, 15 * k, "Campeão: em breve", DIM)

	local tap = math.max(40 * k, if touch then 44 else 0)
	for _, side in { -1, 1 } do
		local x = map.w * 0.5 + (if side < 0 then -tap - 4 else 4)
		local b = Ui.box(map, x, map.h - tap - 4, tap, tap, STEEL)
		Ui.round(b.frame, 0.5)
		Ui.icon(b, tap / 2, tap / 2, tap * 0.45, if side < 0 then "antes" else "depois", WHITE)
		Ui.onTap(b, function()
			turn(side)
		end)
		pager[side] = b.frame
	end
end

local function buildCard(card: Box, c: number)
	local function u(n: number): number
		return n * c
	end
	Ui.ornate(card, card.w / 2, u(28), u(26), Stage.name, CYAN, u(280), u(48))
	subtitle = Ui.write(card, u(130), u(46), u(300), u(17), "", WHITE)

	-- retrato do chefe
	local art = Ui.box(card, u(20), u(74), u(214), u(142), Color3.fromRGB(70, 52, 92))
	Ui.outline(art.frame, LINE, 1)
	local size = u(118)
	local spot = Ui.box(art, (art.w - size) / 2, u(24), size, size)
	Ui.draw(spot.frame, bossFlats(), 1)
	local strip = Ui.box(art, 0, 0, art.w, u(22), NIGHT)
	strip.frame.BackgroundTransparency = 0.35
	Ui.write(strip, 0, u(3), art.w, u(16), Stage.boss, CYAN)

	for i, line in STORY do
		Ui.write(card, u(252), u(56 + i * 20), u(290), u(17), line, WHITE, LEFT)
	end
	local record = Ui.box(card, u(252), u(164), u(288), u(52), STEEL)
	record.frame.BackgroundTransparency = 0.35
	Ui.write(record, u(12), u(8), u(130), u(14), "Seu recorde", DIM, LEFT)
	bestText = Ui.write(record, u(12), u(25), u(190), u(19), "", WHITE, LEFT)
	letterText = Ui.write(record, u(212), u(4), u(66), u(44), "", WHITE)

	-- missões e prêmios, separados por uma linha pontilhada
	Ui.section(card, u(20), u(230), u(326), u(17), "Missões")
	for i = 1, 3 do
		local box = Ui.box(card, u(20), u(258 + (i - 1) * 38), u(326), u(36))
		local dot = Ui.diamond(box, u(8), u(18), u(11), STEEL)
		local text = Ui.write(box, u(22), u(3), u(232), u(16), "", WHITE, LEFT)
		local reward = Ui.write(box, u(22), u(20), u(232), u(13), "", Ui.GOLD, LEFT)
		local progress = Ui.write(box, u(256), u(10), u(68), u(16), "", DIM, RIGHT)
		lines[i] = { box = box, dot = dot, text = text, reward = reward, progress = progress }
	end
	noMission = Ui.write(card, u(20), u(290), u(326), u(15), "Nenhuma missão agora", DIM)
	for i = 0, 17 do
		local dot = Ui.box(card, u(361), u(232 + i * 8), 2, 2, LINE)
		dot.frame.BackgroundTransparency = 0.4
	end
	Ui.section(card, u(376), u(230), u(164), u(17), "Pode cair")
	for i = 1, 4 do
		local column, row = (i - 1) % 2, (i - 1) // 2
		prizes[i] = Tile.new(card, u(392 + column * 62), u(256 + row * 58), u(54))
	end
	prizeText = Ui.write(card, u(376), u(371), u(164), u(13), "", DIM)

	noteText = Ui.write(card, u(20), u(377), u(330), u(14), "", DIM)
	Ui.capsule(card, u(20), u(398), u(176), u(60), "Equipamento", false, gear)
	Ui.capsule(card, u(208), u(398), u(332), u(60), "Iniciar", true, play)
end

local function build(target: ScreenGui)
	if root then
		root:Destroy()
	end
	view = Workspace.CurrentCamera.ViewportSize
	local back = Ui.frame(target, UDim2.new(), UDim2.fromScale(1, 1), NIGHT)
	back.BackgroundTransparency = 0.2
	back.Active = true
	back.Visible = false
	root = back
	table.clear(links)
	local all = Ui.whole(back)
	local W, H = all.w, all.h
	local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	local c = math.min(H * 0.96 / CARD_H, W * 0.53 / CARD_W)
	local cw, ch = CARD_W * c, CARD_H * c
	local edge = math.min(16, W * 0.015)
	local card = Ui.panel(all, W - cw - edge, (H - ch) / 2, cw, ch, 0.1)

	-- no celular, os botões do Roblox ocupam o alto à esquerda
	local top = if H < 520 then 58 else H * 0.03
	local map = Ui.box(all, edge, top, W - cw - edge * 3, H - top - H * 0.03)
	buildMap(map, math.min(map.w / 560, map.h / 560), touch)
	buildCard(card, c)

	local size = 46
	Ui.close(card, cw - size - 2, 2, size, leave)
	closeBox = card.frame:GetChildren()[#card.frame:GetChildren()] :: Frame
end

-- Monta a tela sem mostrar. Chame durante o carregamento: depois, abrir é na hora.
function Gate.prepare()
	local target = screen
	if not target then
		target = Ui.screen("Gate")
		screen = target
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or not shown then
				return
			end
			local key = input.KeyCode
			if PLAY[key] then
				play()
			elseif STEP[key] then
				select(level + STEP[key])
			elseif key == Enum.KeyCode.Backspace or key == Enum.KeyCode.ButtonB then
				leave()
			elseif key == Enum.KeyCode.I or key == Enum.KeyCode.ButtonY then
				gear()
			end
		end)
	end
	if not root or view ~= Workspace.CurrentCamera.ViewportSize then
		build(target :: ScreenGui)
	end
end

-- --------------------------------------------------------------- interface

-- Chamar de novo com a tela aberta atualiza tudo.
function Gate.open(newInfo: Info, actions: Actions)
	info, on = newInfo, actions
	level = math.clamp(newInfo.selected, 1, math.max(1, newInfo.unlocked))
	first = math.max(1, level - NODES // 2)
	Gate.prepare()
	if not shown then
		ready = os.clock() + GUARD
	end
	shown = true
	closeBox.Visible = actions.back ~= nil
	drawMap()
	drawCard()
	drawMissions(newInfo.missions)
	if root then
		root.Visible = true
	end
	Ui.cover("Gate", true)
end

function Gate.close()
	if shown then
		shown = false
		if root then
			root.Visible = false
		end
		Ui.cover("Gate", false)
		Controls.clear() -- o toque que fechou não vira tiro
	end
end

function Gate.isOpen(): boolean
	return shown
end

return Gate
