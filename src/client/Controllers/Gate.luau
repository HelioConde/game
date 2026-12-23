--!strict
-- Ficha da masmorra, antes de entrar: chefe, dificuldade, recordes, o que pode cair
-- e as missões. Só mostra o que recebe; quem decide é quem abriu.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Controls = require("./Controls")
local Fx = require("./Fx")
local Hud = require("./Hud")
local Outfits = require(ReplicatedStorage.Shared.Outfits)
local Stage = require(ReplicatedStorage.Shared.Stage)
local Ui = require("./Ui")

local Gate = {}

export type Info = {
	unlocked: number,
	selected: number,
	records: { [string]: { letter: string?, time: number? } }, -- dificuldade em texto
	missions: { Ui.Mission },
	drops: { string }?, -- ids de peças para mostrar; sem isto, a tela escolhe
	character: string?,
	note: string?, -- aviso curto, ex.: "Carregando seu progresso..."
}
export type Actions = { play: (difficulty: number) -> (), gear: () -> () }

local WHITE, INK, SLATE, GREY = Ui.WHITE, Ui.INK, Ui.SLATE, Ui.GREY
local YELLOW, GREEN, ORANGE = Ui.YELLOW, Ui.GREEN, Ui.ORANGE
local LEFT = Enum.TextXAlignment.Left
local GUARD = 0.25 -- o botão que fechou a tela anterior não vale aqui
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
local root: Frame? = nil
local info: Info
local on: Actions
local level = 1
local ready = 0 -- hora em que os botões passam a valer
local number: TextLabel
local tip: TextLabel
local letter: TextLabel
local best: TextLabel
local dropTitle: TextLabel
local arrows: { [number]: Frame } = {}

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
	local first = Outfits.CHARACTERS[character].set
	local sets: { string } = {}
	for name in Outfits.SETS do
		if name ~= first then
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

local function refresh()
	number.Text = `DIFICULDADE {level}`
	tip.Text = if info.note
		then info.note
		elseif level < info.unlocked then "Peças mais fortes a cada nível"
		else `Vença para liberar a {level + 1}`
	for side, arrow in arrows do
		local open = level + side >= 1 and level + side <= info.unlocked
		arrow.BackgroundColor3 = if open then ORANGE else SLATE
		arrow.BackgroundTransparency = if open then 0 else 0.4
	end
	local record = info.records[tostring(level)]
	local got = record and record.letter
	local time = record and record.time
	letter.Text = got or "?"
	letter.TextColor3 = if got and Ui.LETTERS[got] then Ui.LETTERS[got].color else GREY
	best.Text = if time
		then `Melhor tempo  {Ui.clock(time)}`
		elseif got then "Sem tempo marcado"
		else "Você ainda não venceu esta"
	dropTitle.Text = `PODE CAIR · peças nível {level}`
end

local function active(): boolean
	return root ~= nil and os.clock() >= ready
end

local function change(side: number)
	local new = level + side
	if active() and new >= 1 and new <= info.unlocked then
		level = new
		Fx.sound("alert")
		refresh()
	end
end

local function play()
	if active() then
		ready = os.clock() + 0.5 -- toque duplo não começa duas vezes
		on.play(level)
	end
end

local function gear()
	if active() then
		ready = os.clock() + 0.5
		on.gear()
	end
end

local function build(target: ScreenGui)
	local character = info.character or "lia"
	local back, sheet = Ui.sheet(target)
	root = back
	Ui.label(
		sheet,
		UDim2.fromScale(0.05, 0.025),
		UDim2.fromScale(0.9, 0.105),
		string.upper(Stage.name),
		YELLOW
	)

	-- esquerda: o chefe e o que ele deixa cair
	local den = Ui.frame(
		sheet,
		UDim2.fromScale(0.02, 0.15),
		UDim2.fromScale(0.37, 0.43),
		Color3.fromRGB(74, 58, 92)
	)
	Ui.round(den, 0.05)
	local art = Ui.frame(den, UDim2.fromScale(0.5, 0.41), UDim2.fromScale(0.78, 0.78), INK)
	art.AnchorPoint = Ui.MID
	art.BackgroundTransparency = 1
	art.SizeConstraint = Enum.SizeConstraint.RelativeYY
	Ui.draw(art, bossFlats(), 1.5)
	Ui.label(den, UDim2.fromScale(0.04, 0.82), UDim2.fromScale(0.92, 0.16), Stage.boss, WHITE)

	dropTitle =
		Ui.label(sheet, UDim2.fromScale(0.02, 0.6), UDim2.fromScale(0.37, 0.045), "", YELLOW)
	for i, id in info.drops or previewDrops(character) do
		if i > 4 then
			break
		end
		local tile = Ui.frame(
			sheet,
			UDim2.fromScale(0.02 + (i - 1) * 0.0945, 0.665),
			UDim2.fromScale(0.0865, 0.145),
			SLATE
		)
		Ui.round(tile, 0.12)
		Ui.outline(tile, Ui.GOLD, 2)
		local icon = Ui.frame(tile, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.8, 0.8), SLATE)
		icon.AnchorPoint = Ui.MID
		icon.BackgroundTransparency = 1
		icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
		Ui.drawPiece(icon, id, character)
	end

	-- direita: dificuldade, recordes e missões
	for _, side in { -1, 1 } do
		local arrow = Ui.button(
			sheet,
			UDim2.fromScale(if side < 0 then 0.41 else 0.88, 0.15),
			UDim2.fromScale(0.1, 0.14),
			ORANGE,
			if side < 0 then "<" else ">",
			function()
				change(side)
			end
		)
		arrows[side] = arrow
	end
	number = Ui.label(sheet, UDim2.fromScale(0.525, 0.155), UDim2.fromScale(0.34, 0.08), "", WHITE)
	tip = Ui.label(sheet, UDim2.fromScale(0.525, 0.24), UDim2.fromScale(0.34, 0.045), "", GREY)

	local record = Ui.frame(sheet, UDim2.fromScale(0.41, 0.315), UDim2.fromScale(0.57, 0.15), SLATE)
	Ui.round(record, 0.15)
	Ui.label(record, UDim2.fromScale(0.03, 0.2), UDim2.fromScale(0.2, 0.6), "RECORDE", WHITE)
	letter = Ui.label(record, UDim2.fromScale(0.25, 0.04), UDim2.fromScale(0.15, 0.92), "", WHITE)
	best = Ui.label(record, UDim2.fromScale(0.42, 0.22), UDim2.fromScale(0.55, 0.56), "", WHITE)

	Ui.label(
		sheet,
		UDim2.fromScale(0.41, 0.485),
		UDim2.fromScale(0.57, 0.05),
		if #info.missions > 0 then "MISSÕES" else "",
		YELLOW
	).TextXAlignment =
		LEFT
	for i, mission in info.missions do
		if i <= 3 then
			Gate.missionLine(sheet, 0.545 + (i - 1) * 0.09, mission)
		end
	end

	Ui.button(
		sheet,
		UDim2.fromScale(0.02, 0.835),
		UDim2.fromScale(0.37, 0.14),
		Ui.BLUE,
		"EQUIPAMENTO",
		gear
	)
	Ui.button(
		sheet,
		UDim2.fromScale(0.41, 0.835),
		UDim2.fromScale(0.57, 0.14),
		ORANGE,
		"JOGAR",
		play
	)
	refresh()
end

-- Uma linha de missão, sem botão.
function Gate.missionLine(sheet: Frame, y: number, mission: Ui.Mission)
	local line = Ui.frame(sheet, UDim2.fromScale(0.41, y), UDim2.fromScale(0.57, 0.08), SLATE)
	Ui.round(line, 0.2)
	local dot = Ui.frame(
		line,
		UDim2.fromScale(0.035, 0.5),
		UDim2.fromScale(0.5, 0.5),
		if mission.done then GREEN else INK
	)
	dot.AnchorPoint = Ui.MID
	dot.SizeConstraint = Enum.SizeConstraint.RelativeYY
	Ui.round(dot, 0.5)
	Ui.label(line, UDim2.fromScale(0.07, 0.14), UDim2.fromScale(0.68, 0.72), mission.text, WHITE).TextXAlignment =
		LEFT
	Ui.label(
		line,
		UDim2.fromScale(0.77, 0.14),
		UDim2.fromScale(0.21, 0.72),
		if mission.done then "FEITA" else mission.progress,
		if mission.done then GREEN else GREY
	).TextXAlignment =
		Enum.TextXAlignment.Right
end

-- Chamar de novo com a tela aberta atualiza tudo.
function Gate.open(newInfo: Info, actions: Actions)
	info, on = newInfo, actions
	level = math.clamp(newInfo.selected, 1, math.max(1, newInfo.unlocked))
	local target = screen
	if not target then
		target = Ui.screen("Gate")
		screen = target
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed then
				return
			end
			local key = input.KeyCode
			if PLAY[key] then
				play()
			elseif STEP[key] then
				change(STEP[key])
			elseif key == Enum.KeyCode.I or key == Enum.KeyCode.ButtonY then
				gear()
			end
		end)
	end
	if root then
		root:Destroy()
	else
		ready = os.clock() + GUARD
	end
	Hud.setVisible(false)
	build(target :: ScreenGui)
end

function Gate.close()
	if root then
		root:Destroy()
		root = nil
		Hud.setVisible(true)
		Controls.clear() -- o toque que fechou não vira tiro
	end
end

function Gate.isOpen(): boolean
	return root ~= nil
end

return Gate
