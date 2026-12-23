--!strict
-- Resultado da partida. Tudo já vem calculado: a tela só mostra. À esquerda, nota e
-- tabela; à direita, nível, o que caiu e missões; no meio, a Lia no cenário.
-- O botão principal vale quase na hora, mesmo com as animações correndo.
-- As peças de tela são criadas uma vez e reaproveitadas: abrir só troca textos.

local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CameraRig = require("./CameraRig")
local Controls = require("./Controls")
local Fx = require("./Fx")
local Tile = require("./Tile")
local Ui = require("./Ui")

local Result = {}

export type Drop = { piece: string, rarity: string, level: number }
export type Info = {
	won: boolean,
	letter: string,
	time: number,
	best: number?, -- melhor tempo ANTES desta partida
	record: boolean, -- mostra "Novo recorde"
	combo: number,
	damage: number?, -- dano somado da partida
	hurts: number?, -- golpes levados
	xp: number, -- ganho nesta partida
	from: { level: number, progress: number }, -- progress: 0 a 1 dentro do nível
	to: { level: number, progress: number },
	drops: { Drop }?, -- o que caiu (Loot.Item serve)
	titles: { string }?, -- nomes dos títulos novos
	character: string?,
	missions: { Ui.Mission },
	main: string, -- "Dificuldade 3", "De novo!"
	bossLeft: number?, -- derrota no chefe: % de vida que faltava
	reached: string?, -- derrota antes do chefe: nome da sala
	note: string?, -- aviso do salvamento
}
export type Actions = {
	main: () -> (),
	gear: () -> (),
	back: (() -> ())?, -- "Acampamento"
	claim: ((index: number) -> ())?,
}
type Box = Ui.Box
type Row = {
	box: Box,
	dot: Frame,
	text: TextLabel,
	reward: TextLabel,
	button: Box,
	label: TextLabel,
	progress: TextLabel,
	asked: number,
}
type Cell = { head: TextLabel, value: TextLabel }

local WHITE, NIGHT, STEEL = Ui.WHITE, Ui.NIGHT, Ui.STEEL
local LINE, DIM, CYAN = Ui.LINE, Ui.DIM, Ui.CYAN
local YELLOW = Ui.YELLOW
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local GUARD = 0.4 -- quem ainda martela o ataque não pula o resultado sem querer
local ASK_AGAIN = 3 -- sem resposta do servidor, o "Receber" volta a valer
local STAMP, FILL, FILL_TIME = 0.15, 0.4, 0.9
local DROPS = 4
local MAIN: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Z] = true,
	[Enum.KeyCode.J] = true,
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.Return] = true,
	[Enum.KeyCode.KeypadEnter] = true,
	[Enum.KeyCode.ButtonA] = true,
	[Enum.KeyCode.ButtonX] = true,
}

local screen: ScreenGui? = nil
local root: Frame? = nil -- fica guardada depois de fechar
local shown = false
local view = Vector2.zero
local k = 1
local info: Info
local on: Actions
local ready = 0
local turn = 0 -- agendamento de uma abertura anterior não vale mais
local missions: { Ui.Mission } = {}

local stampBox: Frame
local stampSize = UDim2.new()
local ring: { Frame } = {}
local big: TextLabel
local title: TextLabel
local caption: TextLabel
local cells: { Cell } = {}
local recordBox: Frame
local noteText: TextLabel
local levelText: TextLabel
local xpText: TextLabel
local fill: Frame
local levelUp: TextLabel
local tiles: { Tile.Tile } = {}
local dropText: TextLabel
local titleText: TextLabel
local rows: { Row } = {}
local noMission: TextLabel
local backBox: Frame
local mainText: TextLabel

local function later(time: number, act: () -> ())
	local mine = turn
	task.delay(time, function()
		if shown and turn == mine then
			act()
		end
	end)
end

local function press(act: () -> ())
	if shown and os.clock() >= ready then
		ready = os.clock() + 0.5 -- toque duplo não vale por dois
		act()
	end
end

-- ------------------------------------------------------------------ textos

-- A nota aparece grande e bate na tela, como um carimbo.
local function stamp(power: number)
	stampBox.Visible = false
	later(STAMP, function()
		stampBox.Visible = true
		stampBox.Size = UDim2.fromScale(stampSize.X.Scale * 2.4, stampSize.Y.Scale * 2.4)
		Ui.tween(stampBox, 0.16, Enum.EasingStyle.Quad, { Size = stampSize })
	end)
	later(STAMP + 0.14, function()
		Fx.sound(if power > 1 then "raridade" else "heavy")
		CameraRig.shake(power)
	end)
end

-- Enche até o fim em cada nível ganho e para no valor final.
local function fillXp()
	local ups = math.max(0, info.to.level - info.from.level)
	local time = FILL_TIME / (ups + 1)
	levelText.Text = tostring(info.from.level)
	levelUp.Visible = false
	fill.Size = UDim2.fromScale(math.clamp(info.from.progress, 0, 1), 1)
	for i = 0, ups do
		later(FILL + i * time, function()
			if i > 0 then
				fill.Size = UDim2.fromScale(0, 1)
				levelText.Text = tostring(info.from.level + i)
				levelUp.Visible = true
				Fx.sound("nivel")
			end
			local goal = if i == ups then info.to.progress else 1
			Ui.tween(fill, time * 0.95, Enum.EasingStyle.Linear, {
				Size = UDim2.fromScale(math.clamp(goal, 0, 1), 1),
			})
		end)
	end
end

local function drawRow(i: number)
	local row, mission = rows[i], missions[i]
	row.box.frame.Visible = mission ~= nil
	if not mission then
		return
	end
	local waiting = os.clock() < row.asked + ASK_AGAIN
	local can = mission.done and not mission.claimed and on.claim ~= nil
	row.dot.BackgroundColor3 = if mission.done then Ui.LIME else STEEL
	row.text.Text = mission.text
	row.reward.Text = mission.reward or ""
	row.button.frame.Visible = can
	row.button.frame.BackgroundColor3 = if waiting then STEEL else Ui.VIVID
	row.label.Text = if waiting then "..." else "Receber"
	row.progress.Visible = not can
	row.progress.Text = if mission.claimed
		then "Recebido"
		elseif mission.done then "Pronta"
		else mission.progress
	row.progress.TextColor3 = if mission.done then Ui.LIME else DIM
end

local function claim(i: number)
	local row, mission = rows[i], missions[i]
	local ask = on.claim
	if not shown or not mission or not ask or not mission.done or mission.claimed then
		return
	elseif os.clock() < math.max(ready, row.asked + ASK_AGAIN) then
		return
	end
	row.asked = os.clock()
	Fx.sound("equipar")
	drawRow(i)
	later(ASK_AGAIN + 0.05, function()
		drawRow(i)
	end)
	ask(i)
end

local function drawMissions()
	for i in rows do
		drawRow(i)
	end
	noMission.Visible = #missions == 0
end

local function drawLeft()
	local color = (Ui.LETTERS[info.letter] or Ui.LETTERS.F).color
	title.Text = if info.won then "Missão completa" else "Quase!"
	title.TextColor3 = if info.won then CYAN else YELLOW
	local left = info.bossLeft
	if info.won then
		big.Text = info.letter
		caption.Text = if info.titles and #info.titles > 0
			then "Você ganhou um título!"
			else "Sua nota"
	elseif left then
		local whole = math.max(1, math.ceil(left))
		color = YELLOW
		big.Text = `{whole}%`
		caption.Text = if whole <= 30
			then "Faltava só isto da vida do chefe!"
			else "Faltava isto da vida do chefe"
	else
		color = YELLOW
		big.Text = "..."
		caption.Text = if info.reached then `Você chegou em: {info.reached}` else ""
	end
	big.TextColor3 = color
	for _, bar in ring do
		bar.BackgroundColor3 = color
	end

	local best = info.best
	local values = {
		{ "Tempo", Ui.clock(info.time), if info.record then YELLOW else WHITE },
		{ "Melhor tempo", if best then Ui.clock(best) else "-", WHITE },
		{ "Maior combo", tostring(info.combo), WHITE },
		{ "Dano", if info.damage then tostring(math.floor(info.damage)) else "-", WHITE },
		{ "Golpes levados", if info.hurts then tostring(info.hurts) else "-", WHITE },
	} :: { { any } }
	for i, cell in cells do
		cell.head.Text = values[i][1]
		cell.value.Text = values[i][2]
		cell.value.TextColor3 = values[i][3]
	end
	recordBox.Visible = info.record
	noteText.Text = info.note or ""
end

local function drawRight()
	xpText.Text = `+{info.xp} XP`
	local drops = info.drops or {}
	for i, tile in tiles do
		local drop = drops[i]
		tile.box.frame.Visible = drop ~= nil
		if drop then
			Tile.set(
				tile,
				{ piece = drop.piece, rarity = drop.rarity, level = drop.level },
				info.character or "lia"
			)
		end
	end
	dropText.Visible = #drops == 0
	dropText.Text = if info.won
		then "Nenhuma peça desta vez"
		else "Você não perde nada do que tem"
	local names = info.titles or {}
	titleText.Text = if #names == 0
		then ""
		elseif #names == 1 then `Título novo: {names[1]}`
		else `Títulos novos: {names[1]} e mais {#names - 1}`
end

-- -------------------------------------------------------------- construção

-- bottom: onde começam os botões.
local function buildLeft(all: Box, w: number, bottom: number, touch: boolean)
	local x = 34 * k
	local y = if touch and all.h < 520 then 20 else 40 * k
	local r = 62 * k
	local mark = Ui.box(all, x, y, r * 2, r * 2)
	mark.frame.AnchorPoint = Ui.MID
	mark.frame.Position = UDim2.fromScale((x + r) / all.w, (y + r) / all.h)
	ring = Ui.hexagon(mark, r, r, r, WHITE)
	Ui.hexagon(mark, r, r, r * 0.9, NIGHT)
	big = Ui.write(mark, r * 0.35, r * 0.45, r * 1.3, r * 1.1, "", WHITE)
	stampBox, stampSize = mark.frame, mark.frame.Size

	local tx = x + r * 2 + 18 * k
	title = Ui.write(all, tx, y + 24 * k, w - tx, 44 * k, "", CYAN, LEFT)
	Ui.outline(title, NIGHT, 2)
	caption = Ui.write(all, tx, y + 76 * k, w - tx, 20 * k, "", WHITE, LEFT)
	Ui.outline(caption, NIGHT, 1.5)

	-- tabela logo acima dos botões: o rosto da Lia fica livre
	local ty = bottom - 102 * k
	local tw = w - x
	local head = Ui.box(all, x, ty, tw, 28 * k, STEEL)
	head.frame.BackgroundTransparency = 0.25
	local line = Ui.box(all, x, ty + 28 * k, tw, 40 * k, NIGHT)
	line.frame.BackgroundTransparency = 0.25
	Ui.box(all, x, ty + 28 * k - 1, tw, 1.5, LINE)
	local each = tw / 5
	for i = 1, 5 do
		cells[i] = {
			head = Ui.write(head, (i - 1) * each + 4 * k, 7 * k, each - 8 * k, 14 * k, "", DIM),
			value = Ui.write(line, (i - 1) * each + 4 * k, 9 * k, each - 8 * k, 22 * k, "", WHITE),
		}
	end
	local badge = Ui.box(all, x, ty - 32 * k, 132 * k, 24 * k, Ui.MARK)
	Ui.round(badge.frame, 0.25)
	Ui.write(badge, 8 * k, 5 * k, 116 * k, 14 * k, "Novo recorde!", NIGHT)
	recordBox = badge.frame
	noteText = Ui.write(all, x, ty + 76 * k, tw, 16 * k, "", Ui.MARK, LEFT)
	Ui.outline(noteText, NIGHT, 1.5)
end

local function buildRight(all: Box, x: number, w: number, touch: boolean)
	local panel = Ui.box(all, x, 0, w, all.h, NIGHT)
	panel.frame.BackgroundTransparency = 0.16
	local pad = 18 * k
	local inner = w - pad * 2
	-- nível
	local y = 16 * k
	Ui.section(panel, pad, y, inner, 17 * k, "Progresso")
	y += 32 * k
	local r = 34 * k
	Ui.hexagon(panel, pad + r, y + r, r, Ui.VIVID)
	Ui.hexagon(panel, pad + r, y + r, r * 0.88, NIGHT)
	levelText = Ui.write(panel, pad + r * 0.3, y + r * 0.55, r * 1.4, r * 0.9, "", CYAN)
	local bx = pad + r * 2.3
	local bw = w - bx - pad
	xpText = Ui.write(panel, bx, y + 8 * k, bw * 0.5, 20 * k, "", YELLOW, LEFT)
	levelUp = Ui.write(
		panel,
		bx + bw * 0.45,
		y + 10 * k,
		bw * 0.55,
		17 * k,
		"Subiu de nível!",
		Ui.LIME,
		RIGHT
	)
	local track = Ui.box(panel, bx, y + 36 * k, bw, 14 * k, STEEL)
	Ui.outline(track.frame, LINE, 1)
	fill = Ui.box(track, 0, 0, bw, 14 * k, Ui.VIVID).frame
	y += r * 2 + 10 * k

	-- recompensas
	Ui.section(panel, pad, y, inner, 17 * k, "Recompensas")
	y += 30 * k
	local size, gap = 58 * k, 8 * k
	for i = 1, DROPS do
		tiles[i] = Tile.new(panel, pad + (i - 1) * (size + gap), y, size)
	end
	dropText = Ui.write(panel, pad, y + size * 0.36, inner, 16 * k, "", DIM, LEFT)
	y += size + 6 * k
	titleText = Ui.write(panel, pad, y, inner, 17 * k, "", Ui.GOLD, LEFT)
	y += 25 * k

	-- missões
	Ui.section(panel, pad, y, inner, 17 * k, "Missões")
	y += 28 * k
	local step = math.max(50 * k, if touch then 46 else 0)
	noMission = Ui.write(panel, pad, y + 14 * k, inner, 15 * k, "Nenhuma missão agora", DIM, LEFT)
	for i = 1, 3 do
		local box = Ui.box(panel, pad, y + (i - 1) * step, inner, step)
		local side = 92 * k
		local textW = inner - side - 28 * k
		local button = Ui.capsule(
			box,
			inner - side,
			if touch then (step - 44) / 2 else 7 * k,
			side,
			if touch then 44 else step - 14 * k,
			"",
			true,
			function()
				claim(i)
			end
		)
		rows[i] = {
			box = box,
			dot = Ui.diamond(box, 8 * k, step / 2, 11 * k, STEEL),
			text = Ui.write(box, 22 * k, step / 2 - 18 * k, textW, 17 * k, "", WHITE, LEFT),
			reward = Ui.write(box, 22 * k, step / 2 + 2 * k, textW, 14 * k, "", Ui.GOLD, LEFT),
			button = button,
			label = Ui.write(
				button,
				8 * k,
				button.h * 0.3,
				side - 16 * k,
				button.h * 0.4,
				"",
				WHITE
			),
			progress = Ui.write(box, inner - side, step / 2 - 9 * k, side, 18 * k, "", DIM, RIGHT),
			asked = -ASK_AGAIN,
		}
	end
end

local function build(target: ScreenGui)
	if root then
		root:Destroy()
	end
	view = Workspace.CurrentCamera.ViewportSize
	local back = Ui.frame(target, UDim2.new(), UDim2.fromScale(1, 1), NIGHT)
	back.BackgroundTransparency = 0.45
	back.Active = true
	back.Visible = false
	root = back
	local all = Ui.whole(back)
	local W, H = all.w, all.h
	local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	k = math.min(W / 1160, H / 530)
	local rightW = 380 * k
	-- botões embaixo, à esquerda
	local h = math.max(54 * k, if touch then 46 else 0)
	local y = H - h - 20 * k
	buildLeft(all, W - rightW - 24 * k, y, touch)
	buildRight(all, W - rightW, rightW, touch)
	local x = 34 * k
	local free = W - rightW - 24 * k - x
	local small = math.min(190 * k, free * 0.27)
	Ui.capsule(all, x, y, small, h, "Equipamento", false, function()
		press(on.gear)
	end)
	backBox = Ui.capsule(all, x + small + 10 * k, y, small, h, "Acampamento", false, function()
		if on.back then
			press(on.back)
		end
	end).frame
	local mainX = x + (small + 10 * k) * 2
	local main = Ui.capsule(all, mainX, y, x + free - mainX, h, "", true, function()
		press(on.main)
	end)
	mainText = Ui.write(main, h * 0.35, h * 0.26, main.w - h * 0.7, h * 0.48, "", WHITE)
end

-- Monta a tela sem mostrar. Chame durante o carregamento: depois, abrir é na hora.
function Result.prepare()
	local target = screen
	if not target then
		target = Ui.screen("Result")
		screen = target
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or not shown then
				return
			end
			local key = input.KeyCode
			if MAIN[key] then
				press(on.main)
			elseif key == Enum.KeyCode.I or key == Enum.KeyCode.ButtonY then
				press(on.gear)
			elseif key == Enum.KeyCode.Backspace or key == Enum.KeyCode.ButtonB then
				if on.back then
					press(on.back)
				end
			end
		end)
	end
	if not root or view ~= Workspace.CurrentCamera.ViewportSize then
		build(target :: ScreenGui)
	end
end

-- --------------------------------------------------------------- interface

function Result.open(newInfo: Info, actions: Actions)
	info, on = newInfo, actions
	Result.prepare()
	turn += 1
	shown = true
	missions = newInfo.missions
	for _, row in rows do
		row.asked = -ASK_AGAIN
	end
	ready = os.clock() + GUARD
	drawLeft()
	drawRight()
	drawMissions()
	backBox.Visible = actions.back ~= nil
	mainText.Text = newInfo.main
	if root then
		root.Visible = true
	end
	Ui.cover("Result", true)
	local great = newInfo.letter == "S" or newInfo.letter == "SS"
	stamp(if not newInfo.won then 0.5 elseif great then 2 else 1)
	fillXp()
end

-- Resposta do servidor depois de um "Receber" (ou missão que mudou).
function Result.setMissions(list: { Ui.Mission })
	missions = list
	if shown then
		for i, row in rows do
			if list[i] and list[i].claimed then
				row.asked = -ASK_AGAIN
			end
		end
		drawMissions()
	end
end

-- Enquadramento da Lia para CameraRig.portrait: ela fica entre a tabela e os botões.
function Result.framing(): (number, number, number)
	return 0.33, 17, 3.4
end

function Result.close()
	if shown then
		shown = false
		turn += 1
		if root then
			root.Visible = false
		end
		Ui.cover("Result", false)
		Controls.clear() -- o toque que fechou não vira tiro
	end
end

function Result.isOpen(): boolean
	return shown
end

return Result
