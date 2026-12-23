--!strict
-- Telas do acampamento: barra de ícones e JOGAR embaixo, missões à direita, nome e
-- título no alto à esquerda, e o aviso de interagir perto de cada objeto (Camp.SPOTS).
-- Só mostra e avisa: quem anda com a Lia e troca de cena é quem abriu.

local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Camp = require("./Camp")
local Controls = require("./Controls")
local Fx = require("./Fx")
local Stick = require("./Stick")
local Ui = require("./Ui")

local CampBar = {}

export type Info = {
	name: string, -- nome da pessoa
	title: string?, -- título escolhido
	level: number,
	place: string, -- de onde são as missões, ex.: "Floresta Sussurrante"
	missions: { Ui.Mission },
}
export type Actions = {
	character: () -> (), -- Personagem
	bag: () -> (), -- Inventário (e o baú do acampamento)
	skills: (() -> ())?, -- sem isto, "Em breve"
	menu: () -> (),
	play: () -> (), -- JOGAR e o portal
	claim: ((index: number) -> ())?,
}

type Box = Ui.Box
type Item = {
	name: string,
	icon: string,
	key: string,
	pad: string?, -- botão do controle
	code: Enum.KeyCode,
	run: () -> (),
}

local WHITE, NIGHT, DIM, CYAN, LINE = Ui.WHITE, Ui.NIGHT, Ui.DIM, Ui.CYAN, Ui.LINE
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local TOPBAR = 60 -- botões do próprio Roblox, no canto esquerdo
local ASK_AGAIN = 3 -- sem resposta do servidor, o RECEBER volta a valer
local SAY = 5 -- segundos de uma fala na tela

local SPOT_TEXT: { [string]: string } = {
	inventario = "Abrir o baú",
	fogueira = "Descansar",
	fonte = "Ouvir a fonte",
	missoes = "Ver missões",
	masmorra = "Entrar na floresta",
}
-- O que a Lia percebe. Só o que o dono já contou (docs/HISTORIA.md).
local TALES: { [string]: { string } } = {
	fogueira = {
		"Foi numa caçada que as flechas acabaram. Ela puxou a corda vazia... e o som virou flecha.",
		"A lenha estala no mesmo ritmo da corda do arco.",
	},
	fonte = {
		"A água canta baixinho. Será que a deusa da música escuta por aqui?",
		"Na cidade dos elfos, só ela carrega o poder da música.",
	},
}

local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local screen: ScreenGui? = nil
local root: Frame? = nil
local all: Box
local view = Vector2.zero
local k = 1
local info: Info
local on: Actions
local listOpen = not touch
local listBox: Box? = nil
local asked: { [number]: number } = {}
local near: string? = nil
local prompt: Box? = nil
local promptKey: TextLabel? = nil
local tale: { [string]: number } = {}
local saying: Box? = nil
local sayT = 0
local clock = 0
local stick: Stick.Stick? = nil

-- --------------------------------------------------------------- mensagem

-- Cápsula escura no alto, com texto. Some sozinha ou ao tocar.
function CampBar.say(text: string)
	if saying then
		saying.frame:Destroy()
		saying = nil
	end
	if not root then
		return
	end
	local h = 46 * k
	local w = math.min(all.w * 0.62, #text * h * 0.23 + h * 1.6)
	local box = Ui.box(all, (all.w - w) / 2, 14 * k, w, h, NIGHT)
	box.frame.BackgroundTransparency = 0.18
	Ui.round(box.frame, 0.5)
	Ui.outline(box.frame, LINE, 1)
	Ui.icon(box, h * 0.55, h / 2, h * 0.5, "nota", CYAN)
	Ui.write(box, h, h * 0.29, w - h * 1.5, h * 0.42, text, WHITE)
	Ui.onTap(box, function()
		sayT = 0
	end)
	saying, sayT = box, SAY
end

-- ---------------------------------------------------------------- missões

local buildList: () -> ()

local function toggleList()
	listOpen = not listOpen
	buildList()
end

local function claim(i: number)
	local mission, ask = info.missions[i], on.claim
	if not ask or not mission.done or mission.claimed then
		return
	elseif os.clock() < (asked[i] or -ASK_AGAIN) + ASK_AGAIN then
		return
	end
	asked[i] = os.clock()
	Fx.sound("equipar")
	ask(i)
	buildList()
	task.delay(ASK_AGAIN + 0.05, function()
		if root then
			buildList()
		end
	end)
end

function buildList()
	if listBox then
		listBox.frame:Destroy()
		listBox = nil
	end
	local W = all.w
	local tap = if touch then 44 else 34 * k
	local ready = 0
	for _, mission in info.missions do
		if mission.done and not mission.claimed then
			ready += 1
		end
	end
	local w = if listOpen then math.min(310 * k, W * 0.45) elseif touch then 164 else 150 * k
	local row = if touch then 50 else 46 * k
	local rows = math.min(3, #info.missions)
	local head = tap
	local h = head + (if listOpen then 30 * k + math.max(1, rows) * row + 8 * k else 0)
	local box = Ui.box(all, W - w, 84 * k, w, h)
	listBox = box

	-- cabeçalho azul: abre e fecha
	local bar = Ui.box(box, 0, 0, w, head, Ui.VIVID)
	bar.frame.BackgroundTransparency = 0.15
	Ui.icon(bar, head * 0.5, head / 2, head * 0.5, "missao", WHITE)
	Ui.write(bar, head * 0.95, head * 0.28, w - head * 1.9, head * 0.44, "Missões", WHITE, LEFT)
	if ready > 0 and not listOpen then
		local dot = Ui.box(bar, w - head * 0.85, head * 0.2, head * 0.6, head * 0.6, Ui.MARK)
		Ui.round(dot.frame, 0.5)
		Ui.write(dot, 0, head * 0.12, head * 0.6, head * 0.36, tostring(ready), NIGHT)
	elseif not touch then
		Ui.key(bar, w - head * 0.9, head * 0.22, head * 0.56, "Q")
	else
		Ui.icon(
			bar,
			w - head * 0.5,
			head / 2,
			head * 0.34,
			if listOpen then "depois" else "antes",
			WHITE
		)
	end
	Ui.onTap(bar, toggleList)
	if not listOpen then
		return
	end

	local body = Ui.box(box, 0, head, w, h - head, NIGHT)
	body.frame.BackgroundTransparency = 0.3
	Ui.diamond(body, 16 * k, 16 * k, 7 * k, DIM)
	Ui.write(body, 28 * k, 9 * k, w - 40 * k, 14 * k, info.place, DIM, LEFT)
	if rows == 0 then
		Ui.write(body, 16 * k, 36 * k, w - 32 * k, 15 * k, "Nenhuma missão agora", WHITE, LEFT)
	end
	for i = 1, rows do
		local mission = info.missions[i]
		local y = 28 * k + (i - 1) * row
		local waiting = asked[i] ~= nil and os.clock() < asked[i] + ASK_AGAIN
		local can = mission.done and not mission.claimed and on.claim ~= nil
		local side = if can then 92 * k else 58 * k
		Ui.diamond(body, 16 * k, y + row / 2, 10 * k, if mission.done then Ui.LIME else Ui.STEEL)
		local textY = if mission.reward then y + row * 0.18 else y + row * 0.32
		Ui.write(body, 30 * k, textY, w - side - 44 * k, row * 0.31, mission.text, WHITE, LEFT)
		if mission.reward then
			Ui.write(
				body,
				30 * k,
				y + row * 0.56,
				w - side - 44 * k,
				row * 0.28,
				mission.reward,
				Ui.GOLD,
				LEFT
			)
		end
		if can then
			local bh = if touch then 44 else row * 0.72
			Ui.capsule(
				body,
				w - side - 8 * k,
				y + (row - bh) / 2,
				side,
				bh,
				if waiting then "..." else "Receber",
				not waiting,
				function()
					claim(i)
				end
			)
		else
			Ui.write(
				body,
				w - side - 10 * k,
				y + row * 0.32,
				side,
				row * 0.36,
				if mission.claimed then "Feita" else mission.progress,
				if mission.claimed then Ui.LIME else DIM,
				RIGHT
			)
		end
	end
end

-- ------------------------------------------------------------------ barra

local ITEMS: { Item } = {
	{
		name = "Personagem",
		icon = "pessoa",
		key = "P",
		code = Enum.KeyCode.P,
		run = function()
			on.character()
		end,
	},
	{
		name = "Inventário",
		icon = "mochila",
		key = "I",
		code = Enum.KeyCode.I,
		run = function()
			on.bag()
		end,
	},
	{
		name = "Habilidades",
		icon = "nota",
		key = "K",
		code = Enum.KeyCode.K,
		run = function()
			if on.skills then
				on.skills()
			else
				CampBar.say("Habilidades: em breve!")
			end
		end,
	},
	{
		name = "Missões",
		icon = "missao",
		key = "Q",
		code = Enum.KeyCode.Q,
		run = function()
			toggleList()
		end,
	},
	{
		name = "Menu",
		icon = "menu",
		key = "Tab",
		code = Enum.KeyCode.Tab,
		run = function()
			on.menu()
		end,
	},
}

local function press(run: () -> ())
	if root and not Ui.covered() then
		Fx.sound("clique")
		run()
	end
end

local function buildBar()
	local W, H = all.w, all.h
	local each = if touch then math.max(66, 78 * k) else 82 * k
	local h = if touch then math.max(52, 62 * k) else 60 * k
	local playW = if touch then math.max(118, 170 * k) else 190 * k
	local total = each * #ITEMS + playW + 14 * k
	-- no celular o polegar esquerdo anda: a barra fica à direita
	local x = if touch then W - total - 14 else (W - total) / 2
	local y = H - h - (if touch then 14 else 16 * k)
	for i, item in ITEMS do
		local b = Ui.box(all, x + (i - 1) * each, y, each, h)
		Ui.icon(b, each / 2, h * 0.32, h * 0.46, item.icon, WHITE)
		if touch then
			Ui.write(b, 1, h * 0.7, each - 2, 13, item.name, WHITE) -- cabe o nome mais longo
		else
			local kh = 19 * k
			local kw = math.max(kh, kh * (0.5 + 0.42 * #item.key))
			Ui.key(b, (each - kw) / 2, h * 0.66, kh, item.key)
		end
		Ui.onTap(b, function()
			press(item.run)
		end)
	end
	local ph = h * (if touch then 0.94 else 0.86)
	local play = Ui.capsule(
		all,
		x + total - playW,
		y + (h - ph) / 2,
		playW,
		ph,
		"",
		true,
		function()
			press(on.play)
		end
	)
	Ui.icon(play, ph * 0.62, ph / 2, ph * 0.44, "flecha", WHITE)
	local textW = playW - ph * (if touch then 1.4 else 2)
	Ui.write(play, ph * 0.98, ph * 0.27, textW, ph * 0.46, "JOGAR", WHITE)
	if not touch then
		Ui.key(play, playW - ph * 0.88, ph * 0.26, ph * 0.48, "M")
	end
end

local function buildName()
	local r = 25 * k
	local x, y = if touch then 14 else 22 * k, TOPBAR
	Ui.hexBadge(all, x + r, y + r, r, CYAN, tostring(info.level))
	local name = Ui.write(all, x + r * 2.3, y + r * 0.35, 230 * k, r * 0.76, info.name, WHITE, LEFT)
	Ui.outline(name, NIGHT, 2)
	local title = info.title
	if title then
		local l = Ui.write(all, x + r * 2.3, y + r * 1.2, 230 * k, r * 0.6, title, CYAN, LEFT)
		Ui.outline(l, NIGHT, 2)
	end
end

local function interact()
	local spot = near
	if not spot then
		return
	end
	press(function()
		if spot == "inventario" then
			on.bag()
		elseif spot == "masmorra" then
			on.play()
		elseif spot == "missoes" then
			listOpen = true
			buildList()
		else
			local lines = TALES[spot]
			tale[spot] = (tale[spot] or 0) % #lines + 1
			CampBar.say(lines[tale[spot]])
		end
	end)
end

-- Aviso em cima do objeto: tecla e o que acontece. No toque, o aviso é o botão.
local function buildPrompt(spot: string)
	local h = if touch then 44 else 38 * k
	local text = SPOT_TEXT[spot]
	local textW = #text * h * 0.25
	local w = textW + h * (if touch then 1 else 1.7)
	local box = Ui.box(all, 0, 0, w, h, NIGHT)
	box.frame.AnchorPoint = Vector2.new(0.5, 1)
	box.frame.BackgroundTransparency = 0.15
	Ui.round(box.frame, 0.5)
	Ui.outline(box.frame, CYAN, 1.5)
	promptKey = nil
	if touch then
		Ui.write(box, h * 0.5, h * 0.29, textW, h * 0.42, text, WHITE)
	else
		local cap = Ui.box(box, h * 0.3, h * 0.2, h * 0.6, h * 0.6, WHITE)
		Ui.round(cap.frame, 0.16)
		promptKey = Ui.write(cap, 0, h * 0.11, h * 0.6, h * 0.38, "E", NIGHT)
		Ui.write(box, h * 1.15, h * 0.29, textW, h * 0.42, text, WHITE)
	end
	Ui.onTap(box, interact)
	prompt = box
end

-- ------------------------------------------------------------------ montar

local function showGui()
	local r = root
	if r then
		r.Visible = not Ui.covered()
		if not r.Visible and stick then
			stick.drop()
		end
	end
end

local function build()
	local target = screen
	if not target then
		return
	end
	if stick then
		stick.drop()
		stick = nil
	end
	if root then
		root:Destroy()
	end
	local back = Ui.frame(target, UDim2.new(), UDim2.fromScale(1, 1), NIGHT)
	back.BackgroundTransparency = 1
	root = back
	view = Workspace.CurrentCamera.ViewportSize
	all = Ui.whole(back)
	local unit = all.h * math.min(1, all.w / math.max(1, all.h) / 1.75)
	k = if touch then unit / 540 else math.min(all.w / 1280, all.h / 720)
	listBox, prompt, promptKey, near, saying = nil, nil, nil, nil, nil
	if touch then
		stick = Stick.build(all, unit)
	end
	buildName()
	buildList()
	buildBar()
	showGui()
end

-- --------------------------------------------------------------- interface

-- Chamar de novo com a tela aberta atualiza (nível, título, missões).
function CampBar.open(newInfo: Info, actions: Actions)
	info, on = newInfo, actions
	for i, mission in newInfo.missions do
		if mission.claimed or not mission.done then
			asked[i] = nil
		end
	end
	if not screen then
		screen = Ui.screen("CampBar")
		Ui.onCover(showGui)
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or not root or Ui.covered() then
				return
			end
			local key = input.KeyCode
			if key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonX then
				interact()
			elseif key == Enum.KeyCode.M or key == Enum.KeyCode.ButtonY then
				press(on.play)
			elseif key == Enum.KeyCode.ButtonL1 then
				press(on.menu)
			elseif key == Enum.KeyCode.ButtonR1 then
				press(on.character)
			else
				for _, item in ITEMS do
					if item.code == key then
						press(item.run)
						return
					end
				end
			end
		end)
	end
	build()
end

-- Todo quadro no acampamento, com a posição da Lia: mostra o aviso do objeto mais
-- perto. Devolve qual é (chave de Camp.SPOTS), ou nil.
function CampBar.update(x: number, dt: number): string?
	if not root then
		return nil
	end
	clock += dt
	if Workspace.CurrentCamera.ViewportSize ~= view then
		build()
	end
	local best: string?, distance = nil, Camp.REACH
	for name, at in Camp.SPOTS :: { [string]: number } do
		if math.abs(at - x) <= distance then
			best, distance = name, math.abs(at - x)
		end
	end
	if best ~= near then
		if prompt then
			prompt.frame:Destroy()
			prompt = nil
		end
		near = best
		if best then
			buildPrompt(best)
		end
	end
	if prompt and best then
		local spot = (Camp.SPOTS :: { [string]: number })[best]
		local at = Workspace.CurrentCamera:WorldToViewportPoint(Vector3.new(spot, 9.2, 0))
		prompt.frame.Position = UDim2.fromOffset(at.X, at.Y + 4 * k * math.sin(clock * 4))
		if promptKey then
			promptKey.Text = if Controls.device() == "controle" then "X" else "E"
		end
	end
	if saying then
		sayT -= dt
		if sayT <= 0 then
			saying.frame:Destroy()
			saying = nil
		end
	end
	return best
end

function CampBar.close()
	if root then
		if stick then
			stick.drop()
			stick = nil
		end
		root:Destroy()
		root = nil
		listBox, prompt, promptKey, near, saying = nil, nil, nil, nil, nil
	end
end

function CampBar.isOpen(): boolean
	return root ~= nil
end

return CampBar
