--!strict
-- Personagem + Inventário. A Lia de verdade aparece na janela da esquerda, pela
-- câmera do jogo, e troca de roupa na hora. A tela só mexe na mochila (Loot) e avisa
-- a roupa nova por onChange.
-- EQUIPAMENTO dá atributo. VISUAL só muda a aparência, por cima do equipamento.
-- Um toque escolhe e compara; outro toque no mesmo item equipa.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Controls = require("./Controls")
local Fx = require("./Fx")
local Hud = require("./Hud")
local Loot = require(ReplicatedStorage.Shared.Loot)
local Outfits = require(ReplicatedStorage.Shared.Outfits)
local Progress = require(ReplicatedStorage.Shared.Progress)
local Ui = require("./Ui")

local Wardrobe = {}

local WHITE, DIM, CYAN = Ui.WHITE, Ui.DIM, Ui.CYAN
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right

local RARITY: { [string]: { name: string, tile: Color3, line: Color3 } } = {
	comum = {
		name = "Comum",
		tile = Color3.fromRGB(104, 114, 138),
		line = Color3.fromRGB(184, 192, 212),
	},
	raro = {
		name = "Raro",
		tile = Color3.fromRGB(48, 104, 178),
		line = Color3.fromRGB(108, 184, 255),
	},
	epico = {
		name = "Épico",
		tile = Color3.fromRGB(120, 62, 162),
		line = Color3.fromRGB(212, 142, 255),
	},
	lendario = {
		name = "Lendário",
		tile = Color3.fromRGB(168, 120, 34),
		line = Color3.fromRGB(255, 208, 92),
	},
}
local SLOT_NAMES: { [string]: string } = {
	elmo = "Tiara",
	peito = "Peito",
	calca = "Calça",
	luvas = "Luvas",
	botas = "Botas",
	capa = "Capa",
	arma = "Arma",
	cabeca = "Cabeça",
	mascara = "Máscara",
	costas = "Costas",
}
local SET_NAMES: { [string]: string } = { guardia = "Guardiã" } -- os que têm acento
local GROUPS: { { name: string, icon: string, slots: { string } } } = {
	{ name = "Arma", icon = "arma", slots = { "arma" } },
	{
		name = "Armadura",
		icon = "armadura",
		slots = { "elmo", "peito", "calca", "luvas", "botas", "capa" },
	},
	{ name = "Acessório", icon = "acessorio", slots = { "cabeca", "mascara", "costas" } },
}
local COLUMNS = 7
local GAP = 5
local TILE_DETAIL = 16 -- blocos por desenho pequeno: até 56 deles na tela
local TOUCH = 44 -- menor alvo de toque, em pixels

type Tile = {
	box: Ui.Box,
	line: Frame,
	fill: Frame,
	art: Frame,
	drawn: string?, -- peça já desenhada aqui
	empty: Frame?, -- ícone do espaço vazio
	mark: Frame,
	better: Frame,
	level: TextLabel,
}
-- Medidas da tela aberta agora, em pixels.
type Layout = {
	compact: boolean, -- celular e tablet: dois painéis
	tile: number,
	top: number,
	bottom: number,
	window: { x: number, w: number }, -- a janela da Lia
	slots: { x: number, w: number },
	info: { x: number, y: number, w: number, h: number },
	bagX: number,
	bagW: number,
	rows: number,
}

local screen: ScreenGui? = nil
local root: Frame? = nil
local veil: Part? = nil
local at: Layout

local slotTiles: { [string]: Tile } = {}
local tiles: { Tile } = {}
local infoBox: Ui.Box
local slotsBox: Ui.Box
local pageText: TextLabel
local countText: TextLabel
local mainBox: Ui.Box
local mainText: TextLabel
local pickTab: (number) -> ()
local pickFilter: (number) -> ()

local changed: (Outfits.Outfit) -> () = function() end
local bag: Loot.Bag = Loot.newBag()
local who = ""
local save: Progress.Save? = nil
local look = false -- aba VISUAL
local filter = 1 -- 1 = tudo; depois, GROUPS
local only: string? = nil -- só um espaço, ao tocar nele
local page = 1
local entries: { Loot.Item } = {}
local chosen: Loot.Item? = nil

-- ------------------------------------------------------------------ dados

local function find(uid: number?): Loot.Item?
	for _, item in bag.items do
		if item.uid == uid then
			return item
		end
	end
	return nil
end

-- A roupa que a mochila dá. Espaço vazio usa o conjunto inicial: nunca fica sem roupa.
function Wardrobe.outfit(from: Loot.Bag, character: string): Outfits.Outfit
	local outfit = Outfits.new(character)
	for _, item in from.items do
		if from.equipped[item.slot] == item.uid then
			outfit.gear[item.slot] = item.piece
		end
		if from.look[item.slot] == item.uid then
			outfit.look[item.slot] = item.piece
		end
	end
	return outfit
end

local function setOf(piece: string): string?
	for name, pieces in Outfits.SETS do
		for _, id in pieces do
			if id == piece then
				return name
			end
		end
	end
	return nil
end

local function owned(set: string): (number, number)
	local pieces = {}
	for where, id in Outfits.SETS[set] do
		table.insert(pieces, { id = id, slot = where, set = set })
	end
	return #pieces - Loot.missing(bag, pieces), #pieces
end

-- Aceita a chave ("guardia") ou o nome pronto ("Guardiã").
function Wardrobe.setName(set: string): string
	return SET_NAMES[set] or string.upper(string.sub(set, 1, 1)) .. string.sub(set, 2)
end

local function hasBetter(where: string?): boolean
	for _, item in bag.items do
		if (where == nil or item.slot == where) and Loot.better(bag, item) then
			return true
		end
	end
	return false
end

local function stronger(a: Loot.Item, b: Loot.Item): boolean
	local one = Loot.newBag()
	one.items = { b }
	one.equipped[b.slot] = b.uid
	return Loot.better(one, a)
end

-- Está em uso na aba atual? No visual, qualquer cópia da mesma peça conta.
local function inUse(item: Loot.Item): boolean
	if not look then
		return bag.equipped[item.slot] == item.uid
	end
	local worn = find(bag.look[item.slot])
	return worn ~= nil and worn.piece == item.piece
end

local function accepts(slot: string): boolean
	if only then
		return slot == only
	elseif filter == 1 then
		return true
	end
	return table.find(GROUPS[filter - 1].slots, slot) ~= nil
end

local function slotOrder(slot: string): number
	local n = 0
	for _, group in GROUPS do
		for _, name in group.slots do
			n += 1
			if name == slot then
				return n
			end
		end
	end
	return n + 1
end

-- A ordem só é refeita ao abrir ou trocar o filtro: o item não foge do dedo.
local function sortEntries()
	entries = {}
	local shown: { [string]: boolean } = {}
	for _, item in bag.items do
		if accepts(item.slot) and not (look and shown[item.piece]) then
			shown[item.piece] = true -- no visual, peça repetida aparece uma vez só
			table.insert(entries, item)
		end
	end
	local using: { [Loot.Item]: boolean } = {}
	for _, item in entries do
		using[item] = inUse(item)
	end
	-- em uso primeiro; depois por espaço e, em cada um, da mais forte para a mais fraca
	table.sort(entries, function(a, b)
		if using[a] ~= using[b] then
			return using[a]
		elseif a.slot ~= b.slot then
			return slotOrder(a.slot) < slotOrder(b.slot)
		elseif stronger(a, b) or stronger(b, a) then
			return stronger(a, b)
		end
		return a.uid > b.uid
	end)
	page = 1
end

-- ------------------------------------------------------------------ medidas

local function measure(): Layout
	local view = Workspace.CurrentCamera.ViewportSize
	local W, H = view.X, view.Y
	local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	if touch or H < 520 or W < 1000 then
		local m = 8
		local head = TOUCH
		local top, bottom = m + head + 6, H - m
		-- cabe na largura e deixa pelo menos 5 linhas
		local tile = math.floor(
			math.clamp(
				math.min((W * 0.44 - 16) / COLUMNS, (bottom - top - TOUCH - 10) / 5) - GAP,
				TOUCH,
				64
			)
		)
		local bagW = COLUMNS * (tile + GAP) - GAP + 16
		local slotsW = 3 * (tile + GAP) - GAP + 16
		local slotsX = W - m - bagW - 6 - slotsW
		local slotsBoxInfo = { x = slotsX, w = slotsW }
		return {
			compact = true,
			tile = tile,
			top = m,
			bottom = bottom,
			window = { x = m, w = slotsX - m },
			slots = slotsBoxInfo,
			info = { x = slotsX, y = top, w = slotsW, h = bottom - top },
			bagX = W - m - bagW,
			bagW = bagW,
			rows = math.floor((bottom - top - TOUCH - 10) / (tile + GAP)),
		}
	end
	local k = math.min(W / 1280, H / 720)
	local m, gap = 16 * k, 8 * k
	local tile = 54 * k
	local bagW = COLUMNS * (tile + GAP) - GAP + 32 * k
	local infoW = 272 * k
	local slotsW = 3 * (tile + GAP) - GAP + 24 * k
	local top, bottom = 18 * k, H - 18 * k
	local bagX = W - m - bagW
	local infoX = bagX - gap - infoW
	local slotsX = infoX - gap - slotsW
	return {
		compact = false,
		tile = tile,
		top = top,
		bottom = bottom,
		window = { x = m, w = slotsX - m },
		slots = { x = slotsX, w = slotsW },
		info = { x = infoX, y = top, w = infoW, h = bottom - top },
		bagX = bagX,
		bagW = bagW,
		rows = math.floor((bottom - top - 190 * k) / (tile + GAP)),
	}
end

-- Enquadramento da Lia para CameraRig.portrait, nesta tela: em que fração da largura
-- ela fica, quantos studs de altura aparecem e a altura do centro acima dos pés.
function Wardrobe.framing(): (number, number, number)
	local view = Workspace.CurrentCamera.ViewportSize
	local m = measure()
	local center = (m.window.x + m.window.w / 2) / view.X
	-- com o arco na mão ela ocupa uns 5,4 studs de largura
	local high = math.max(if m.compact then 10 else 11.6, 5.4 * view.Y / m.window.w)
	return center, high, high * (if m.compact then 0.44 else 0.39)
end

-- ---------------------------------------------------------------- quadradinho

local function newTile(parent: Ui.Box, x: number, y: number, size: number, icon: string?): Tile
	local box = Ui.box(parent, x, y, size, size)
	local line = Ui.box(box, 0, 0, size, size, Ui.LINE)
	local edge = math.max(1.5, size * 0.04)
	local fill = Ui.box(box, edge, edge, size - edge * 2, size - edge * 2, Ui.STEEL)
	local art = Ui.box(box, size * 0.13, size * 0.1, size * 0.74, size * 0.74)
	local empty = if icon then Ui.icon(box, size / 2, size / 2, size * 0.46, icon, Ui.LINE) else nil

	local mark = Ui.box(box, 0, size * 0.7, size * 0.3, size * 0.3, Ui.MARK)
	Ui.write(mark, 0, size * 0.02, size * 0.3, size * 0.26, "E", Ui.NIGHT)
	local better = Ui.box(box, size * 0.7, size * 0.03, size * 0.27, size * 0.27)
	Ui.icon(better, size * 0.135, size * 0.135, size * 0.24, "sobe", Ui.LIME)
	local level =
		Ui.write(box, size * 0.42, size * 0.72, size * 0.52, size * 0.24, "", WHITE, RIGHT)
	Ui.outline(level, Ui.NIGHT, 1.5)
	return {
		box = box,
		line = line.frame,
		fill = fill.frame,
		art = art.frame,
		drawn = nil,
		empty = empty,
		mark = mark.frame,
		better = better.frame,
		level = level,
	}
end

local function setTile(
	tile: Tile,
	item: Loot.Item?,
	marked: boolean,
	better: boolean,
	picked: boolean
)
	local rarity = if item then RARITY[item.rarity] else nil
	tile.fill.BackgroundColor3 = if rarity then rarity.tile else Ui.STEEL
	tile.fill.BackgroundTransparency = if rarity then 0.05 else 0.35
	tile.line.BackgroundColor3 = if picked then WHITE elseif rarity then rarity.line else Ui.LINE
	tile.line.BackgroundTransparency = if picked or rarity then 0 else 0.6
	tile.mark.Visible = marked
	tile.better.Visible = better
	tile.level.Text = if item and not look then tostring(item.level) else ""
	if tile.empty then
		tile.empty.Visible = item == nil
	end
	local piece = if item then item.piece else nil
	if tile.drawn ~= piece then
		tile.drawn = piece
		for _, child in tile.art:GetChildren() do
			child:Destroy()
		end
		if piece then
			Ui.drawPiece(tile.art, piece, who, TILE_DETAIL, 0)
		end
	end
end

-- ------------------------------------------------------------------ ações

local refresh: () -> ()

local function apply()
	changed(Wardrobe.outfit(bag, who))
	refresh()
end

-- Equipa, ou põe e tira o visual.
local function use(item: Loot.Item)
	if not look then
		if inUse(item) then
			return
		end
		Loot.equip(bag, item.uid)
	else
		Loot.setLook(bag, item.slot, if inUse(item) then nil else item.uid)
	end
	Fx.sound("good")
	apply()
end

local function choose(item: Loot.Item)
	if chosen == item then
		use(item)
	else
		chosen = item
		refresh()
	end
end

local function mainAction()
	if look then
		table.clear(bag.look)
	else
		-- cada troca sobe a régua, então no fim fica a melhor de cada espaço
		for _, item in bag.items do
			if Loot.better(bag, item) then
				Loot.equip(bag, item.uid)
			end
		end
	end
	Fx.sound("good")
	apply()
end

-- Veste no visual todas as peças que você tem do conjunto.
local function wearSet(set: string)
	for where, id in Outfits.SETS[set] do
		for _, item in bag.items do
			if item.piece == id then
				Loot.setLook(bag, where, item.uid)
			end
		end
	end
	Fx.sound("good")
	apply()
end

local function show(inLook: boolean, newFilter: number, slot: string?)
	look, filter, only = inLook, newFilter, slot
	chosen = nil
	sortEntries()
	pickTab(if look then 2 else 1)
	pickFilter(if slot then 0 else filter)
	refresh()
end

local function pages(): number
	return math.max(1, math.ceil(#entries / (at.rows * COLUMNS)))
end

local function turn(side: number)
	page = (page - 1 + side) % pages() + 1
	refresh()
end

-- ------------------------------------------------------------ coluna do meio

type Stat = { name: string, unit: string, of: (Loot.Stats) -> number }
local STATS: { Stat } = {
	{
		name = "Vida",
		unit = "",
		of = function(s)
			return s.hp
		end,
	},
	{
		name = "Força",
		unit = "%",
		of = function(s)
			return math.round(s.power * 100)
		end,
	},
	{
		name = "Mana inicial",
		unit = "",
		of = function(s)
			return s.mana
		end,
	},
}

-- Quanto a personagem tem sem armadura; nil se quem abriu não disse o nível.
local function bare(index: number): number?
	local s = save
	if not s then
		return nil
	end
	return if index == 1
		then Progress.maxHp(s)
		elseif index == 2 then math.round(Progress.power(s) * 100)
		else Config.BAR
end

local function drawStats(box: Ui.Box, x: number, y: number, w: number, h: number)
	local stats = Loot.stats(bag)
	for i, stat in STATS do
		local row = y + (i - 1) * h
		local base, extra = bare(i), stat.of(stats)
		Ui.write(box, x, row + h * 0.2, w * 0.46, h * 0.62, stat.name, DIM, LEFT)
		if base then
			Ui.write(
				box,
				x + w * 0.44,
				row + h * 0.2,
				w * 0.27,
				h * 0.62,
				`{base + extra}{stat.unit}`,
				WHITE,
				RIGHT
			)
		end
		Ui.write(
			box,
			x + w * 0.73,
			row + h * 0.2,
			w * 0.27,
			h * 0.62,
			if extra > 0 then `+{extra}{stat.unit}` else "-",
			if extra > 0 then Ui.LIME else DIM,
			RIGHT
		)
	end
end

local function drawSets(box: Ui.Box, x: number, y: number, w: number, h: number)
	local names: { string } = {}
	for name in Outfits.SETS do
		table.insert(names, name)
	end
	table.sort(names)
	for i, name in names do
		local row = y + (i - 1) * h
		local have, all = owned(name)
		if look and have > 0 then
			-- o conjunto inteiro é o botão
			Ui.capsule(
				box,
				x,
				row + h * 0.06,
				w,
				h * 0.88,
				`Vestir {Wardrobe.setName(name)} {have}/{all}`,
				false,
				function()
					wearSet(name)
				end
			)
		else
			Ui.write(box, x, row + h * 0.24, w * 0.6, h * 0.52, Wardrobe.setName(name), DIM, LEFT)
			Ui.write(
				box,
				x + w * 0.6,
				row + h * 0.24,
				w * 0.4,
				h * 0.52,
				if have == all then "Completo" else `Faltam {all - have}`,
				if have == all then Ui.LIME else WHITE,
				RIGHT
			)
		end
	end
end

-- Celular: os conjuntos que você tem, lado a lado, com altura de dedo.
local function drawSetButtons(box: Ui.Box)
	local names: { string } = {}
	for name in Outfits.SETS do
		if owned(name) > 0 then
			table.insert(names, name)
		end
	end
	table.sort(names)
	local shown = math.min(2, #names)
	if shown == 0 then
		return
	end
	Ui.write(box, 0, 0, box.w, 13, "Vestir conjunto", CYAN, LEFT)
	local w = (box.w - 6) / 2
	for i = 1, shown do
		local name = names[i]
		Ui.capsule(box, (i - 1) * (w + 6), 18, w, TOUCH, Wardrobe.setName(name), false, function()
			wearSet(name)
		end)
	end
end

-- Item escolhido contra o que está equipado no mesmo espaço.
local function drawCompare(box: Ui.Box, x: number, y: number, w: number, item: Loot.Item, k: number)
	local rarity = RARITY[item.rarity]
	local piece = Outfits.PIECES[item.piece]
	local set = setOf(item.piece)
	local detail = SLOT_NAMES[item.slot]
	if set then
		local have, all = owned(set)
		detail = `{detail} · {Wardrobe.setName(set)} {have}/{all}`
	end
	local name = if piece then piece.name else item.piece
	local size = (if at.compact then 58 else 74) * k
	local tile = newTile(box, x, y, size)
	setTile(tile, item, inUse(item), false, false)
	local tx, tw = x + size + 10 * k, w - size - 10 * k
	local row = y + size + 10 * k
	if at.compact then
		-- coluna estreita: o nome usa a largura toda, embaixo do desenho
		Ui.write(box, tx, y + 8 * k, tw, 17 * k, rarity.name, rarity.line, LEFT)
		if not look then
			Ui.write(box, tx, y + 32 * k, tw, 16 * k, `Nível {item.level}`, WHITE, LEFT)
		end
		Ui.write(box, x, row - 4 * k, w, 19 * k, name, WHITE, LEFT)
		Ui.write(box, x, row + 17 * k, w, 14 * k, detail, DIM, LEFT)
		row += 40 * k
	else
		local line = if look then rarity.name else `{rarity.name} · Nível {item.level}`
		Ui.write(box, tx, y + 2 * k, tw, 18 * k, name, WHITE, LEFT)
		Ui.write(box, tx, y + 25 * k, tw, 15 * k, line, rarity.line, LEFT)
		Ui.write(box, tx, y + 46 * k, tw, 14 * k, detail, DIM, LEFT)
	end

	if look then
		Ui.write(box, x, row, w, 15 * k, "Só muda a aparência", DIM, LEFT)
		row += 24 * k
	else
		local worn = find(bag.equipped[item.slot])
		for _, stat in STATS do
			local new = stat.of(item.stats)
			local old = if worn then stat.of(worn.stats) else 0
			if new ~= 0 or old ~= 0 then
				local diff = new - old
				local color = if diff > 0 then Ui.LIME elseif diff < 0 then Ui.CORAL else DIM
				Ui.write(box, x, row, w * 0.34, 16 * k, stat.name, DIM, LEFT)
				Ui.write(
					box,
					x + w * 0.34,
					row,
					w * 0.39,
					16 * k,
					if inUse(item)
						then `{new}{stat.unit}`
						else `{old}{stat.unit} > {new}{stat.unit}`,
					WHITE,
					RIGHT
				)
				if diff ~= 0 then
					Ui.icon(
						box,
						x + w * 0.79,
						row + 8 * k,
						12 * k,
						if diff > 0 then "sobe" else "desce",
						color
					)
				end
				if not inUse(item) then
					Ui.write(
						box,
						x + w * 0.82,
						row,
						w * 0.18,
						16 * k,
						if diff > 0 then `+{diff}` elseif diff < 0 then tostring(diff) else "=",
						color,
						RIGHT
					)
				end
				row += 22 * k
			end
		end
	end

	local using = inUse(item)
	local text = if look
		then (if using then "Tirar visual" else "Usar visual")
		elseif using then "Equipado"
		else "Equipar"
	Ui.capsule(
		box,
		x,
		row + 6 * k,
		w,
		if at.compact then math.max(TOUCH, 40 * k) else 40 * k,
		text,
		not using or look,
		function()
			use(item)
		end
	)
end

local function clear(box: Ui.Box)
	for _, child in box.frame:GetChildren() do
		child:Destroy()
	end
end

local function drawInfo()
	clear(infoBox)
	local w, h = infoBox.w, infoBox.h
	if at.compact then
		-- no celular a comparação cobre os espaços; sem item escolhido, some
		infoBox.frame.Visible = chosen ~= nil
		if not chosen then
			return
		end
		local back = Ui.panel(infoBox, 0, 0, w, h, 0.04)
		drawCompare(back, 9, 12, w - 18, chosen, w / 178)
		Ui.capsule(back, 9, h - TOUCH - 9, w - 18, TOUCH, "Voltar", false, function()
			chosen = nil
			refresh()
		end)
		return
	end
	local k = w / 272
	local panel = Ui.panel(infoBox, 0, 0, w, h)
	local x, inner = 16 * k, w - 32 * k
	Ui.section(panel, x, 18 * k, inner, 18 * k, "Atributos")
	Ui.write(panel, x + inner * 0.44, 48 * k, inner * 0.27, 13 * k, "Total", DIM, RIGHT)
	Ui.write(panel, x + inner * 0.73, 48 * k, inner * 0.27, 13 * k, "Armadura", DIM, RIGHT)
	drawStats(panel, x, 64 * k, inner, 27 * k)
	Ui.section(panel, x, 166 * k, inner, 18 * k, "Conjuntos")
	drawSets(panel, x, 196 * k, inner, 36 * k)
	Ui.section(panel, x, 326 * k, inner, 18 * k, "Item escolhido")
	if chosen then
		drawCompare(panel, x, 360 * k, inner, chosen, k)
	else
		Ui.write(panel, x, 420 * k, inner, 16 * k, "Toque em uma peça", DIM)
		Ui.write(panel, x, 442 * k, inner, 16 * k, "para comparar", DIM)
	end
end

-- ---------------------------------------------------------------- desenho

local function drawSlots()
	for slot, tile in slotTiles do
		local item = find(if look then bag.look[slot] else bag.equipped[slot])
		setTile(tile, item, false, not look and hasBetter(slot), only == slot)
	end
end

local totals: Ui.Box? = nil -- celular: atributos embaixo dos espaços

function refresh()
	if not root then
		return
	end
	drawSlots()
	local size = at.rows * COLUMNS
	page = math.min(page, pages())
	for i, tile in tiles do
		local item = entries[(page - 1) * size + i]
		local using = item ~= nil and inUse(item)
		local better = item ~= nil and not look and Loot.better(bag, item)
		setTile(tile, item, using, better, item ~= nil and item == chosen)
	end
	countText.Text = `{#bag.items}/{Loot.CAP}`
	pageText.Text = `{page}/{pages()}`

	local useful = if look then next(bag.look) ~= nil else hasBetter(nil)
	mainBox.frame.BackgroundColor3 = if useful then Ui.VIVID else Ui.STEEL
	mainText.Text = if look
		then "Tirar visual"
		elseif useful then "Equipar melhor"
		else "Tudo no melhor"

	local small = totals
	if small then
		clear(small)
		if look then
			drawSetButtons(small)
		else
			drawStats(small, 0, 0, small.w, small.h / 3)
		end
	end
	drawInfo()
end

-- -------------------------------------------------------------- construção

local function buildSlots(all: Ui.Box, y: number, title: number, space: number)
	local s = at.slots
	slotsBox = Ui.panel(all, s.x, y, s.w, at.bottom - y)
	local pad = (s.w - 3 * (at.tile + GAP) + GAP) / 2
	local row = space
	table.clear(slotTiles)
	for _, group in GROUPS do
		Ui.write(slotsBox, pad, row, s.w - pad * 2, title, group.name, CYAN, LEFT)
		row += title + space * 0.5
		for i, slot in group.slots do
			local column, line = (i - 1) % 3, (i - 1) // 3
			local tile = newTile(
				slotsBox,
				pad + column * (at.tile + GAP),
				row + line * (at.tile + GAP),
				at.tile,
				slot
			)
			Ui.onTap(tile.box, function()
				-- tocar de novo no mesmo espaço volta a mostrar tudo
				show(look, 1, if only == slot then nil else slot)
			end)
			slotTiles[slot] = tile
		end
		row += math.ceil(#group.slots / 3) * (at.tile + GAP) - GAP + space
	end
	totals = nil
	if at.compact then
		local left = slotsBox.h - row - 4
		if left > 36 then
			totals = Ui.box(slotsBox, pad, row, s.w - pad * 2, math.min(left, 100))
		end
	end
end

local function buildBag(all: Ui.Box, headY: number, gridY: number, barH: number, k: number)
	local h = at.bottom - at.top
	local panel = Ui.panel(all, at.bagX, at.top, at.bagW, h)
	local pad = (at.bagW - COLUMNS * (at.tile + GAP) + GAP) / 2
	local closeSize = math.max(TOUCH, 46 * k)
	if not at.compact then
		Ui.heading(panel, pad, 12 * k, 46 * k, "mochila", "Inventário")
	end
	local filterW = if at.compact then at.bagW - closeSize - 6 else at.bagW - pad * 2
	local names = { "Tudo" }
	for _, group in GROUPS do
		table.insert(names, "#" .. group.icon)
	end
	pickFilter = Ui.tabs(
		panel,
		if at.compact then 0 else pad,
		headY,
		filterW,
		if at.compact then TOUCH else 38 * k,
		names,
		function(i)
			show(look, i, nil)
		end
	)
	Ui.close(
		panel,
		at.bagW - closeSize - (if at.compact then 0 else 8 * k),
		if at.compact then 0 else 12 * k,
		closeSize,
		Wardrobe.close
	)

	table.clear(tiles)
	for i = 1, at.rows * COLUMNS do
		local column, line = (i - 1) % COLUMNS, (i - 1) // COLUMNS
		local tile =
			newTile(panel, pad + column * (at.tile + GAP), gridY + line * (at.tile + GAP), at.tile)
		tiles[i] = tile
		Ui.onTap(tile.box, function()
			local item = entries[(page - 1) * at.rows * COLUMNS + i]
			if item then
				choose(item)
			end
		end)
	end

	local bar = Ui.box(panel, pad, h - barH - pad * 0.6, at.bagW - pad * 2, barH, Ui.NIGHT)
	bar.frame.BackgroundTransparency = 0.4
	Ui.round(bar.frame, 0.5)
	local countX = barH * 0.35
	if not at.compact then
		Ui.icon(bar, barH * 0.5, barH / 2, barH * 0.4, "grade", DIM)
		countX = barH * 0.85
	end
	countText = Ui.write(bar, countX, barH * 0.3, bar.w * 0.15, barH * 0.4, "", WHITE, LEFT)
	local mainW = bar.w * (if at.compact then 0.4 else 0.42)
	mainBox = Ui.capsule(bar, bar.w - mainW, 0, mainW, barH, "", true, mainAction)
	mainText =
		Ui.write(mainBox, barH * 0.3, barH * 0.29, mainW - barH * 0.6, barH * 0.42, "", WHITE)
	local x = bar.w - mainW - barH * 2 - bar.w * 0.12
	for _, side in { -1, 1 } do
		local arrow = Ui.box(bar, if side < 0 then x else bar.w - mainW - barH, 0, barH, barH)
		Ui.icon(
			arrow,
			barH / 2,
			barH / 2,
			barH * 0.4,
			if side < 0 then "antes" else "depois",
			WHITE
		)
		Ui.onTap(arrow, function()
			turn(side)
		end)
	end
	pageText = Ui.write(bar, x + barH, barH * 0.3, bar.w * 0.12, barH * 0.4, "", DIM)
end

local function build(target: ScreenGui)
	at = measure()
	local back = Ui.frame(target, UDim2.new(), UDim2.fromScale(1, 1), Ui.NIGHT)
	back.BackgroundTransparency = 1
	back.Active = true
	root = back
	local all = Ui.whole(back)
	local leftW = at.slots.x + at.slots.w - at.window.x
	local names = { "Equipamento", "Visual" }
	local function onTab(i: number)
		show(i == 2, filter, only)
	end

	if at.compact then
		local y = at.top + TOUCH + 6
		pickTab = Ui.tabs(all, at.window.x, at.top, leftW, TOUCH, names, onTab)
		buildSlots(all, y, 13, 6)
		buildBag(all, 0, y - at.top, TOUCH, 1)
	else
		local k = at.tile / 54
		local head = Ui.panel(all, at.window.x, at.top, leftW, 112 * k)
		Ui.heading(head, 14 * k, 10 * k, 46 * k, "pessoa", "Personagem")
		pickTab = Ui.tabs(head, 14 * k, 64 * k, leftW - 28 * k, 38 * k, names, onTab)
		buildSlots(all, at.top + 120 * k, 16 * k, 14 * k)
		buildBag(all, 70 * k, 120 * k, 44 * k, k)
	end

	-- janela da Lia: só a moldura, para ela ficar limpa
	local y = if at.compact then at.top + TOUCH + 6 else at.top + 120 * (at.tile / 54)
	local window = Ui.box(all, at.window.x, y, at.window.w - 6, at.bottom - y)
	Ui.brackets(window)
	local r = if at.compact then 20 else 28 * (at.tile / 54)
	local plate = Ui.box(window, 10, window.h - r * 2 - 10, window.w - 20, r * 2)
	local s = save
	if s then
		Ui.hexBadge(plate, r, r, r, CYAN, tostring(s.level))
	end
	local nameX = if s then r * 2.2 else 0
	local sheet = Outfits.CHARACTERS[who]
	local name = Ui.write(
		plate,
		nameX,
		r * 0.42,
		plate.w - nameX,
		r * 0.62,
		if sheet then sheet.name else "",
		WHITE,
		LEFT
	)
	local class = Ui.write(plate, nameX, r * 1.1, plate.w - nameX, r * 0.46, "Arqueira", CYAN, LEFT)
	Ui.outline(name, Ui.NIGHT, 2)
	Ui.outline(class, Ui.NIGHT, 2)

	infoBox = Ui.box(all, at.info.x, at.info.y, at.info.w, at.info.h)
end

-- --------------------------------------------------------------- interface

-- Teclado e controle: setas escolhem, Z ou A equipa, B ou Backspace fecha.
local MOVES: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.Left] = -1,
	[Enum.KeyCode.DPadLeft] = -1,
	[Enum.KeyCode.Right] = 1,
	[Enum.KeyCode.DPadRight] = 1,
	[Enum.KeyCode.Up] = -COLUMNS,
	[Enum.KeyCode.DPadUp] = -COLUMNS,
	[Enum.KeyCode.Down] = COLUMNS,
	[Enum.KeyCode.DPadDown] = COLUMNS,
}

local function move(by: number)
	if #entries == 0 then
		return
	end
	local from = if chosen then table.find(entries, chosen) else nil
	local index = if from then math.clamp(from + by, 1, #entries) else 1
	chosen = entries[index]
	page = (index - 1) // (at.rows * COLUMNS) + 1
	refresh()
end

local function onKey(key: Enum.KeyCode)
	if key == Enum.KeyCode.Backspace or key == Enum.KeyCode.ButtonB then
		Wardrobe.close()
	elseif MOVES[key] then
		move(MOVES[key])
	elseif key == Enum.KeyCode.ButtonL1 or key == Enum.KeyCode.ButtonR1 then
		show(not look, filter, only)
	elseif key == Enum.KeyCode.ButtonY then
		mainAction()
	elseif key == Enum.KeyCode.Z or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA then
		if chosen then
			use(chosen)
		end
	end
end

function Wardrobe.start(onChange: (Outfits.Outfit) -> ())
	changed = onChange
	screen = Ui.screen("Wardrobe")
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if root and not processed then
			onKey(input.KeyCode)
		end
	end)
end

-- newSave é opcional: com ele aparecem o nível e o total de cada atributo.
function Wardrobe.open(newBag: Loot.Bag, character: string, newSave: Progress.Save?)
	assert(screen, "Wardrobe.start vem antes")
	bag, who, save = newBag, character, newSave
	Hud.setVisible(false)
	if root then
		root:Destroy()
	end
	build(screen)
	-- escurece só o cenário: a Lia fica na frente, nítida
	local p = veil or Ui.veil()
	veil = p
	Ui.showVeil(p, Ui.NIGHT, 0.3)
	show(false, 1, nil)
	changed(Wardrobe.outfit(bag, who))
end

function Wardrobe.close()
	if root then
		root:Destroy()
		root = nil
		if veil then
			Ui.showVeil(veil, nil, 0)
		end
		Hud.setVisible(true)
		Controls.clear() -- o toque que fechou não vira tiro
	end
end

function Wardrobe.isOpen(): boolean
	return root ~= nil
end

return Wardrobe
