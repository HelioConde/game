--!strict
-- Fim de partida. Tudo já vem calculado: a tela só mostra. O botão principal vale
-- quase na hora, mesmo com as animações correndo: jogar de novo tem que ser rápido.

local UserInputService = game:GetService("UserInputService")

local CameraRig = require("./CameraRig")
local Controls = require("./Controls")
local Fx = require("./Fx")
local Hud = require("./Hud")
local Ui = require("./Ui")

local Result = {}

export type Info = {
	won: boolean,
	letter: string,
	time: number,
	best: number?, -- melhor tempo ANTES desta partida
	record: boolean, -- mostra "NOVO RECORDE"
	combo: number,
	xp: number, -- ganho nesta partida
	from: { level: number, progress: number }, -- progress: 0 a 1 dentro do nível
	to: { level: number, progress: number },
	missions: { Ui.Mission },
	main: string, -- "DIFICULDADE 3", "DE NOVO!"
	bossLeft: number?, -- derrota no chefe: % de vida que faltava
	reached: string?, -- derrota antes do chefe: nome da sala
	note: string?, -- aviso do salvamento
}
export type Actions = {
	main: () -> (),
	gear: () -> (),
	back: (() -> ())?, -- "ESCOLHER": volta para a ficha da masmorra
	claim: ((index: number) -> ())?,
}
type Row = { frame: Frame, button: Frame, text: TextLabel, asked: number }

local WHITE, INK, SLATE, GREY = Ui.WHITE, Ui.INK, Ui.SLATE, Ui.GREY
local YELLOW, GREEN, ORANGE = Ui.YELLOW, Ui.GREEN, Ui.ORANGE
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local GUARD = 0.4 -- quem ainda martela o ataque não pula o resultado sem querer
local ASK_AGAIN = 3 -- sem resposta do servidor, o RECEBER volta a valer
local STAMP, BADGE, FILL, FILL_TIME = 0.2, 0.55, 0.5, 0.9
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
local root: Frame? = nil
local sheet: Frame
local info: Info
local on: Actions
local ready = 0
local turn = 0 -- agendamento de uma tela já fechada não vale mais
local rows: { Row } = {}
local missions: { Ui.Mission } = {}
local levelText: TextLabel
local fill: Frame

local function later(time: number, act: () -> ())
	local mine = turn
	task.delay(time, function()
		if root and turn == mine then
			act()
		end
	end)
end

local function press(act: () -> ())
	if root and os.clock() >= ready then
		ready = os.clock() + 0.5 -- toque duplo não vale por dois
		act()
	end
end

-- Aparece grande e bate na ficha, como um carimbo.
local function stamp(what: Frame, delay: number, power: number)
	local size = what.Size
	what.Visible = false
	later(delay, function()
		what.Visible = true
		what.Size = UDim2.fromScale(size.X.Scale * 2.6, size.Y.Scale * 2.6)
		Ui.tween(what, 0.16, Enum.EasingStyle.Quad, { Size = size })
	end)
	later(delay + 0.14, function()
		Fx.sound(if power > 1 then "win" else "heavy")
		CameraRig.shake(power)
	end)
end

-- Enche até o fim em cada nível ganho e para no valor final.
local function fillXp()
	local ups = info.to.level - info.from.level
	local time = FILL_TIME / (ups + 1)
	for i = 0, ups do
		later(FILL + i * time, function()
			if i > 0 then
				fill.Size = UDim2.fromScale(0, 1)
				levelText.Text = `NÍVEL {info.from.level + i}!`
				levelText.TextColor3 = YELLOW
				Fx.sound("good")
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
	local waiting = os.clock() < row.asked + ASK_AGAIN
	local can = mission.done and not mission.claimed and on.claim ~= nil
	row.button.BackgroundColor3 = if can and not waiting
		then ORANGE
		elseif mission.claimed then GREEN
		else SLATE
	row.button.BackgroundTransparency = if can or mission.claimed then 0 else 1
	row.text.Text = if mission.claimed
		then "RECEBIDO"
		elseif can then (if waiting then "..." else "RECEBER")
		elseif mission.done then "FEITA"
		else mission.progress
	row.text.TextColor3 = if mission.done then WHITE else GREY
end

local function claim(i: number)
	local row, mission = rows[i], missions[i]
	local ask = on.claim
	if
		not ask
		or not mission.done
		or mission.claimed
		or os.clock() < math.max(ready, row.asked + ASK_AGAIN)
	then
		return
	end
	row.asked = os.clock()
	Fx.sound("good")
	drawRow(i)
	later(ASK_AGAIN + 0.05, function()
		if rows[i] == row then
			drawRow(i)
		end
	end)
	ask(i)
end

local function buildMissions()
	for _, row in rows do
		row.frame:Destroy()
	end
	table.clear(rows)
	for i, mission in missions do
		if i > 3 then
			break
		end
		local y = 0.43 + (i - 1) * 0.138
		local line = Ui.frame(sheet, UDim2.fromScale(0.41, y), UDim2.fromScale(0.57, 0.131), SLATE)
		Ui.round(line, 0.15)
		local text = Ui.label(
			line,
			UDim2.fromScale(0.03, if mission.reward then 0.08 else 0.25),
			UDim2.fromScale(0.63, 0.48),
			mission.text,
			WHITE
		)
		text.TextXAlignment = LEFT
		if mission.reward then
			local prize = Ui.label(
				line,
				UDim2.fromScale(0.03, 0.58),
				UDim2.fromScale(0.63, 0.36),
				mission.reward,
				YELLOW
			)
			prize.TextXAlignment = LEFT
		end
		local button, label = Ui.button(
			line,
			UDim2.fromScale(0.69, 0),
			UDim2.fromScale(0.31, 1),
			SLATE,
			"",
			function()
				claim(i)
			end
		)
		rows[i] = { frame = line, button = button, text = label, asked = -ASK_AGAIN }
		drawRow(i)
	end
end

-- Uma medida grande: nome pequeno em cima, valor embaixo.
local function stat(x: number, w: number, name: string, value: string, color: Color3): Frame
	local box = Ui.frame(sheet, UDim2.fromScale(x, 0.15), UDim2.fromScale(w, 0.15), SLATE)
	Ui.round(box, 0.12)
	Ui.label(box, UDim2.fromScale(0.05, 0.06), UDim2.fromScale(0.9, 0.3), name, GREY)
	Ui.label(box, UDim2.fromScale(0.05, 0.36), UDim2.fromScale(0.9, 0.58), value, color)
	return box
end

local function buildLeft()
	local den = Ui.frame(
		sheet,
		UDim2.fromScale(0.02, 0.15),
		UDim2.fromScale(0.37, 0.665),
		if info.won then Color3.fromRGB(74, 58, 92) else Color3.fromRGB(84, 50, 62)
	)
	Ui.round(den, 0.05)
	local left = info.bossLeft
	local head, big, foot = "SUA NOTA", info.letter, ""
	local color = (Ui.LETTERS[info.letter] or Ui.LETTERS.F).color
	if not info.won then
		color = YELLOW
		if left then
			local whole = math.max(1, math.ceil(left))
			head = if whole <= 30 then "FALTAVAM SÓ" else "FALTAVAM"
			big, foot = `{whole}%`, "da vida do chefe"
		else
			head, big = "VOCÊ CHEGOU EM", info.reached or ""
			foot = "O chefe espera por você!"
		end
	end
	Ui.label(den, UDim2.fromScale(0.06, 0.05), UDim2.fromScale(0.88, 0.1), head, WHITE)
	local mark = Ui.frame(den, UDim2.fromScale(0.5, 0.48), UDim2.fromScale(0.86, 0.66), INK)
	mark.AnchorPoint = Ui.MID
	mark.BackgroundTransparency = 1
	Ui.label(mark, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), big, color)
	stamp(
		mark,
		STAMP,
		if not info.won then 0.5 elseif info.letter == "S" or info.letter == "SS" then 2 else 1
	)
	Ui.label(den, UDim2.fromScale(0.06, 0.82), UDim2.fromScale(0.88, 0.11), foot, WHITE)
end

local function build(target: ScreenGui)
	root, sheet = Ui.sheet(target)
	local note = info.note
	Ui.label(
		sheet,
		UDim2.fromScale(0.05, 0.025),
		UDim2.fromScale(0.9, if note then 0.075 else 0.105),
		if info.won then "MASMORRA COMPLETA!" else "QUASE!",
		YELLOW
	)
	if note then
		Ui.label(sheet, UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.9, 0.042), note, ORANGE)
	end
	buildLeft()

	local old = info.best
	stat(0.41, 0.18, "TEMPO", Ui.clock(info.time), if info.record then YELLOW else WHITE)
	stat(0.605, 0.18, "MELHOR TEMPO", if old then Ui.clock(old) else "-", WHITE)
	stat(0.8, 0.18, "MAIOR COMBO", tostring(info.combo), WHITE)
	if info.record then
		local badge =
			Ui.frame(sheet, UDim2.fromScale(0.5, 0.176), UDim2.fromScale(0.172, 0.05), GREEN)
		badge.AnchorPoint = Ui.MID
		Ui.round(badge, 0.4)
		Ui.outline(badge, INK, 2)
		Ui.label(
			badge,
			UDim2.fromScale(0.05, 0.12),
			UDim2.fromScale(0.9, 0.76),
			"NOVO RECORDE",
			WHITE
		)
		stamp(badge, BADGE, 0.5)
	end

	levelText = Ui.label(
		sheet,
		UDim2.fromScale(0.41, 0.31),
		UDim2.fromScale(0.2, 0.055),
		`NÍVEL {info.from.level}`,
		WHITE
	)
	levelText.TextXAlignment = LEFT
	local gain = Ui.label(
		sheet,
		UDim2.fromScale(0.62, 0.31),
		UDim2.fromScale(0.36, 0.055),
		if info.won then `+{info.xp} XP` else `+{info.xp} XP · você não perde nada`,
		YELLOW
	)
	gain.TextXAlignment = RIGHT
	local track = Ui.frame(sheet, UDim2.fromScale(0.41, 0.37), UDim2.fromScale(0.57, 0.04), SLATE)
	Ui.round(track, 0.5)
	Ui.outline(track, INK, 2)
	fill = Ui.frame(
		track,
		UDim2.fromScale(0, 0),
		UDim2.fromScale(math.clamp(info.from.progress, 0, 1), 1),
		YELLOW
	)
	Ui.round(fill, 0.5)

	missions = info.missions
	buildMissions()
	local back = on.back
	local wide = if back then 0.24 else 0.37
	Ui.button(
		sheet,
		UDim2.fromScale(0.02, 0.845),
		UDim2.fromScale(wide, 0.135),
		Ui.BLUE,
		"EQUIPAMENTO",
		function()
			press(on.gear)
		end
	)
	if back then
		Ui.button(
			sheet,
			UDim2.fromScale(0.28, 0.845),
			UDim2.fromScale(0.24, 0.135),
			SLATE,
			"ESCOLHER",
			function()
				press(back)
			end
		)
	end
	Ui.button(
		sheet,
		UDim2.fromScale(if back then 0.54 else 0.41, 0.845),
		UDim2.fromScale(if back then 0.44 else 0.57, 0.135),
		ORANGE,
		info.main,
		function()
			press(on.main)
		end
	)
	fillXp()
end

-- --------------------------------------------------------------- interface

function Result.open(newInfo: Info, actions: Actions)
	info, on = newInfo, actions
	turn += 1
	table.clear(rows)
	local target = screen
	if not target then
		target = Ui.screen("Result")
		screen = target
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or not root then
				return
			end
			local key = input.KeyCode
			if MAIN[key] then
				press(on.main)
			elseif key == Enum.KeyCode.I or key == Enum.KeyCode.ButtonY then
				press(on.gear)
			end
		end)
	end
	if root then
		root:Destroy()
	end
	ready = os.clock() + GUARD
	Hud.setVisible(false)
	build(target :: ScreenGui)
end

-- Resposta do servidor depois de um RECEBER (ou missão que mudou).
function Result.setMissions(list: { Ui.Mission })
	missions = list
	if root then
		buildMissions()
	end
end

function Result.close()
	if root then
		root:Destroy()
		root = nil
		turn += 1
		table.clear(rows)
		Hud.setVisible(true)
		Controls.clear() -- o toque que fechou não vira tiro
	end
end

function Result.isOpen(): boolean
	return root ~= nil
end

return Result
