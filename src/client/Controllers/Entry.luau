--!strict
-- Tela de entrada: nome do jogo, a Lia no centro (cena Night, pela câmera), a lista de
-- personagens à direita e "Iniciar". Só mostra; quem muda de cena é quem abriu.

local UserInputService = game:GetService("UserInputService")

local Controls = require("./Controls")
local Fx = require("./Fx")
local Ui = require("./Ui")

local Entry = {}

export type Info = {
	level: number?, -- nil enquanto o progresso carrega
	name: string?, -- nome da pessoa no Roblox
	title: string?, -- título escolhido
	loading: boolean,
	note: string?, -- aviso no lugar do botão de iniciar, ex.: "Sem resposta do servidor"
}
export type Actions = { start: () -> () }

local WHITE, DIM, CYAN, LINE = Ui.WHITE, Ui.DIM, Ui.CYAN, Ui.LINE
local LEFT = Enum.TextXAlignment.Left
local LOCKED = 3 -- lugares para personagens que ainda vêm
local STORY = { "Na cidade dos elfos, só ela", "carrega o poder da música." }
local GO: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Return] = true,
	[Enum.KeyCode.KeypadEnter] = true,
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.Z] = true,
	[Enum.KeyCode.ButtonA] = true,
	[Enum.KeyCode.ButtonX] = true,
}

local screen: ScreenGui? = nil
local root: Frame? = nil
local info: Info
local on: Actions
local ready = 0
local spinner: Frame? = nil

local function start()
	if root and not info.loading and os.clock() >= ready then
		ready = os.clock() + 1 -- toque duplo não vale por dois
		Fx.sound("caminho")
		on.start()
	end
end

local function row(panel: Ui.Box, x: number, y: number, w: number, h: number, open: boolean)
	local edge = Ui.box(panel, x, y, w, h, if open then Ui.VIVID else LINE)
	edge.frame.BackgroundTransparency = if open then 0 else 0.6
	local inside =
		Ui.box(edge, 2, 2, w - 4, h - 4, if open then Color3.fromRGB(24, 58, 112) else Ui.NIGHT)
	inside.frame.BackgroundTransparency = if open then 0 else 0.3
	if open then
		Ui.icon(inside, h * 0.52, h / 2 - 2, h * 0.5, "nota", CYAN)
		Ui.write(inside, h, h * 0.13, w - h * 1.2, h * 0.36, "Lia", WHITE, LEFT)
		Ui.write(inside, h, h * 0.53, w - h * 1.2, h * 0.25, "Arqueira do Eco", CYAN, LEFT)
	else
		Ui.icon(inside, w / 2, h / 2 - 2, h * 0.42, "tranca", LINE)
	end
end

local function build(target: ScreenGui)
	local back = Ui.frame(target, UDim2.new(), UDim2.fromScale(1, 1), Ui.NIGHT)
	back.BackgroundTransparency = 1
	back.Active = true
	root = back
	local all = Ui.whole(back)
	local W, H = all.w, all.h
	local k = math.min(W / 1280, H / 720)
	local small = H < 520
	if small then
		k = H / 480
	end

	-- nome do jogo, embaixo dos botões do Roblox no celular
	local tx, ty = 40 * k, if small then 62 else 52 * k
	local tw = math.min(330 * k, W * 0.36)
	local name = Ui.write(all, tx, ty, tw, 58 * k, Ui.GAME_NAME, WHITE, LEFT)
	Ui.outline(name, Color3.fromRGB(70, 48, 130), 2)
	Ui.diamond(all, tx + 6 * k, ty + 72 * k, 11 * k, CYAN)
	Ui.box(all, tx + 18 * k, ty + 71 * k, tw * 0.7, 2 * k, CYAN).frame.BackgroundTransparency = 0.4
	for i, line in STORY do
		Ui.write(all, tx, ty + (66 + i * 22) * k, tw, 17 * k, line, DIM, LEFT)
	end

	-- lista de personagens
	local pw = if small then 230 * k else 300 * k
	local panel = Ui.panel(all, W - pw, 0, pw, H, 0.3)
	local pad = 22 * k
	local inner = pw - pad * 2
	local y = 26 * k
	Ui.section(panel, pad, y, inner, 18 * k, "Personagens")
	y += 40 * k
	local r = 26 * k
	Ui.hexBadge(panel, pad + r, y + r, r, CYAN, if info.level then tostring(info.level) else "-")
	Ui.write(panel, pad + r * 2.4, y + 6 * k, inner - r * 2.4, 20 * k, info.name or "", WHITE, LEFT)
	Ui.write(
		panel,
		pad + r * 2.4,
		y + 30 * k,
		inner - r * 2.4,
		16 * k,
		info.title or (if info.level then `Nível {info.level}` else ""),
		CYAN,
		LEFT
	)
	y += r * 2 + 16 * k
	local h = 54 * k
	row(panel, pad, y, inner, h, true)
	y += h + 8 * k
	for _ = 1, LOCKED do
		row(panel, pad, y, inner, h * 0.8, false)
		y += h * 0.8 + 8 * k
	end
	Ui.write(panel, pad, y, inner, 14 * k, "Outros heróis em breve", DIM)

	-- iniciar, ou o que está acontecendo
	local bh = math.max(52 * k, 46)
	local by = H - bh - 28 * k
	spinner = nil
	if info.loading then
		spinner = Ui.diamond(panel, pw / 2, by - 6 * k, 24 * k, CYAN)
		Ui.write(panel, pad, by + 16 * k, inner, 18 * k, "Carregando...", WHITE)
	else
		if info.note then
			Ui.write(panel, pad, by - 26 * k, inner, 15 * k, info.note, Ui.MARK)
		end
		Ui.capsule(panel, pad, by, inner, bh, "Iniciar", true, start)
	end
end

-- Chamar de novo com a tela aberta atualiza (nível que chegou, fim do carregamento).
function Entry.open(newInfo: Info, actions: Actions)
	info, on = newInfo, actions
	local target = screen
	if not target then
		target = Ui.screen("Entry")
		screen = target
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if not processed and GO[input.KeyCode] then
				start()
			end
		end)
	end
	if root then
		root:Destroy()
	else
		ready = os.clock() + 0.3
		Ui.cover("Entry", true)
	end
	build(target :: ScreenGui)
end

-- Gira o losango do carregamento.
function Entry.update(dt: number)
	if spinner then
		spinner.Rotation += 140 * dt
	end
end

function Entry.close()
	if root then
		root:Destroy()
		root, spinner = nil, nil
		Ui.cover("Entry", false)
		Controls.clear()
	end
end

function Entry.isOpen(): boolean
	return root ~= nil
end

return Entry
