--!strict
-- Menu de pausa, na luta e no acampamento: continuar, configuração e voltar. Esc é do
-- próprio Roblox e o jogo não recebe: a tecla daqui é Tab (controle: LB).

local UserInputService = game:GetService("UserInputService")

local Controls = require("./Controls")
local Fx = require("./Fx")
local Ui = require("./Ui")

local Menu = {}

-- Tudo de 0 a 1. zoom: 0 = perto, 1 = longe.
export type Settings = { music: number, effects: number, zoom: number, shake: number }
export type Info = { settings: Settings }
export type Actions = {
	resume: () -> (),
	camp: (() -> ())?, -- só na luta: aparece "Voltar ao acampamento"
	change: (Settings) -> (), -- a cada mexida, com a tabela inteira
}

type Row = { key: string, name: string }
local ROWS: { Row } = {
	{ key = "music", name = "Música" },
	{ key = "effects", name = "Efeitos" },
	{ key = "zoom", name = "Distância da câmera" },
	{ key = "shake", name = "Tremor da tela" },
}
local STEPS = 10

local WHITE, DIM, CYAN = Ui.WHITE, Ui.DIM, Ui.CYAN
local LEFT = Enum.TextXAlignment.Left

local screen: ScreenGui? = nil
local root: Frame? = nil
local values: { [string]: number } = {}
local on: Actions
local page = "" -- "" | "config" | "sair"
local focus = 1 -- linha escolhida pelo teclado ou controle
local ready = 0

local draw: () -> ()

local function act(what: () -> ())
	if os.clock() >= ready then
		ready = os.clock() + 0.15
		Fx.sound("clique")
		what()
	end
end

local function set(key: string, value: number)
	local new = math.clamp(math.round(value * STEPS) / STEPS, 0, 1)
	if new ~= values[key] then
		values[key] = new
		on.change({
			music = values.music,
			effects = values.effects,
			zoom = values.zoom,
			shake = values.shake,
		})
		Fx.sound("clique")
		draw()
	end
end

local function options(): { { text: string, run: () -> () } }
	local list = {
		{
			text = "Continuar",
			run = function()
				on.resume()
			end,
		},
		{
			text = "Configuração",
			run = function()
				page = if page == "config" then "" else "config"
				focus = 1
				draw()
			end,
		},
	}
	if on.camp then
		table.insert(list, {
			text = "Voltar ao acampamento",
			run = function()
				page = "sair"
				focus = 2 -- o "Não" vem escolhido
				draw()
			end,
		})
	end
	return list
end

local function leave()
	if on.camp then
		on.camp()
	end
end

local function stay()
	page, focus = "", 1
	draw()
end

local function drawSettings(all: Ui.Box, x: number, y: number, w: number, k: number, tap: number)
	local line = math.max(62 * k, tap + 10)
	local panel = Ui.panel(all, x, y, w, 56 * k + line * #ROWS + 12 * k)
	Ui.section(panel, 20 * k, 16 * k, w - 40 * k, 18 * k, "Configuração")
	for i, row in ROWS do
		local top = 52 * k + (i - 1) * line
		local picked = focus == i and Controls.device() ~= "toque"
		local value = values[row.key]
		local nameW = w * 0.34
		Ui.write(
			panel,
			20 * k,
			top + line * 0.33,
			nameW - 20 * k,
			line * 0.32,
			row.name,
			if picked then CYAN else WHITE,
			LEFT
		)
		for _, side in { -1, 1 } do
			local bx = if side < 0 then nameW else w - tap - 14 * k
			local b = Ui.box(panel, bx, top + (line - tap) / 2, tap, tap)
			Ui.icon(b, tap / 2, tap / 2, tap * 0.4, if side < 0 then "antes" else "depois", WHITE)
			Ui.onTap(b, function()
				set(row.key, value + side / STEPS)
			end)
		end
		-- dez degraus; tocar em um vai direto para ele
		local from, to = nameW + tap, w - tap - 14 * k
		local each = (to - from) / STEPS
		for step = 1, STEPS do
			local cell = Ui.box(panel, from + (step - 1) * each, top + (line - tap) / 2, each, tap)
			local lit = step <= math.round(value * STEPS)
			local mark = Ui.box(
				cell,
				each * 0.12,
				tap * 0.3,
				each * 0.76,
				tap * 0.4,
				if lit then Ui.VIVID else Ui.STEEL
			)
			mark.frame.BackgroundTransparency = if lit then 0 else 0.2
			Ui.onTap(cell, function()
				-- o primeiro degrau, já sozinho, apaga tudo
				set(row.key, if step == 1 and value <= 1 / STEPS then 0 else step / STEPS)
			end)
		end
	end
end

local function drawAsk(all: Ui.Box, k: number, tap: number)
	local shade = Ui.box(all, 0, 0, all.w, all.h, Ui.NIGHT)
	shade.frame.BackgroundTransparency = 0.25
	shade.frame.Active = true
	local w, h = 460 * k, 190 * k
	local box = Ui.panel(all, (all.w - w) / 2, (all.h - h) / 2, w, h, 0.05)
	Ui.write(box, 20 * k, 30 * k, w - 40 * k, 26 * k, "Voltar ao acampamento?", WHITE)
	Ui.write(box, 20 * k, 68 * k, w - 40 * k, 17 * k, "A partida atual termina aqui.", DIM)
	local bw, bh = w * 0.36, math.max(46 * k, tap)
	local by = h - bh - 22 * k
	for i, one in { { text = "Sim", run = leave }, { text = "Não", run = stay } } do
		local x = if i == 1 then w * 0.1 else w * 0.54
		Ui.capsule(box, x, by, bw, bh, one.text, focus == i, function()
			act(one.run)
		end)
	end
end

function draw()
	local target = screen
	if not target then
		return
	end
	if root then
		root:Destroy()
	end
	local back = Ui.frame(target, UDim2.new(), UDim2.fromScale(1, 1), Ui.NIGHT)
	back.BackgroundTransparency = 0.35
	back.Active = true
	root = back
	local all = Ui.whole(back)
	local W, H = all.w, all.h
	local small = H < 520
	local k = if small then H / 480 else math.min(W / 1280, H / 720)
	local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	local tap = if touch then 44 else 34 * k

	local x, y = 64 * k, if small then 62 else 90 * k
	Ui.write(all, x, y, 300 * k, 46 * k, Ui.GAME_NAME, WHITE, LEFT)
	y += 72 * k
	local list = options()
	local line = math.max(54 * k, tap)
	Ui.box(all, x + 7 * k, y, 2, line * #list, Ui.LINE).frame.BackgroundTransparency = 0.5
	for i, one in list do
		local b = Ui.box(all, x, y + (i - 1) * line, 300 * k, line)
		local picked = page == "" and focus == i or page == "config" and i == 2
		Ui.diamond(b, 8 * k, line / 2, 15 * k, if picked then CYAN else Ui.STEEL)
		local color = if picked then WHITE else DIM
		Ui.write(b, 32 * k, line / 2 - 11 * k, 268 * k, 22 * k, one.text, color, LEFT)
		Ui.onTap(b, function()
			act(one.run)
		end)
	end
	Ui.close(all, W - 60, 12, 48, function()
		act(on.resume)
	end)
	if page == "config" then
		local px = x + 310 * k
		local pw = math.min(620 * k, W - px - 16)
		drawSettings(all, px, if small then 66 else 150 * k, pw, k, tap)
	elseif page == "sair" then
		drawAsk(all, k, tap)
	end
end

local function onKey(key: Enum.KeyCode)
	local count = if page == "config" then #ROWS elseif page == "sair" then 2 else #options()
	local up = key == Enum.KeyCode.Up or key == Enum.KeyCode.W or key == Enum.KeyCode.DPadUp
	local down = key == Enum.KeyCode.Down or key == Enum.KeyCode.S or key == Enum.KeyCode.DPadDown
	local left = key == Enum.KeyCode.Left or key == Enum.KeyCode.A or key == Enum.KeyCode.DPadLeft
	local right = key == Enum.KeyCode.Right
		or key == Enum.KeyCode.D
		or key == Enum.KeyCode.DPadRight
	if page == "config" and (left or right) then
		local row = ROWS[focus]
		set(row.key, values[row.key] + (if right then 1 else -1) / STEPS)
	elseif up or down or (page == "sair" and (left or right)) then
		focus = (focus - 1 + (if up or left then -1 else 1)) % count + 1
		draw()
	elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.Z or key == Enum.KeyCode.ButtonA then
		if page == "" then
			act(options()[focus].run)
		elseif page == "sair" then
			act(if focus == 1 then leave else stay)
		end
	elseif
		key == Enum.KeyCode.Tab
		or key == Enum.KeyCode.Backspace
		or key == Enum.KeyCode.ButtonB
		or key == Enum.KeyCode.ButtonL1
	then
		if page == "" then
			act(on.resume)
		else
			act(stay)
		end
	end
end

function Menu.open(info: Info, actions: Actions)
	on = actions
	local s = info.settings
	values = { music = s.music, effects = s.effects, zoom = s.zoom, shake = s.shake }
	page, focus = "", 1
	ready = os.clock() + 0.2 -- a tecla que abriu não fecha
	if not screen then
		screen = Ui.screen("Menu")
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if root and not processed then
				onKey(input.KeyCode)
			end
		end)
	end
	Ui.cover("Menu", true)
	draw()
end

function Menu.close()
	if root then
		root:Destroy()
		root = nil
		Ui.cover("Menu", false)
		Controls.clear() -- o toque que fechou não vira tiro
	end
end

function Menu.isOpen(): boolean
	return root ~= nil
end

return Menu
