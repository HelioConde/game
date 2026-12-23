--!strict
-- Tela de trocar roupa. A personagem de verdade fica visível à esquerda e muda na
-- hora; a tela só mexe na mochila (Loot) e avisa a roupa nova por onChange.
-- EQUIPAMENTO dá atributo. VISUAL só muda a aparência, por cima do equipamento.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Controls = require("./Controls")
local Hud = require("./Hud")
local Loot = require(ReplicatedStorage.Shared.Loot)
local Outfits = require(ReplicatedStorage.Shared.Outfits)

local Wardrobe = {}

local WHITE = Color3.new(1, 1, 1)
local INK = Color3.fromRGB(28, 24, 40)
local SLATE = Color3.fromRGB(62, 58, 84)
local GREY = Color3.fromRGB(176, 172, 196)
local YELLOW = Color3.fromRGB(255, 214, 64)
local GREEN = Color3.fromRGB(96, 226, 130)
local WORN = Color3.fromRGB(38, 92, 74)
local ORANGE = Color3.fromRGB(240, 130, 40)
local RED = Color3.fromRGB(255, 104, 104)
local TITLE = Enum.Font.FredokaOne

local RARITY: { [string]: { name: string, color: Color3 } } = {
	comum = { name = "Comum", color = Color3.fromRGB(205, 208, 220) },
	raro = { name = "Raro", color = Color3.fromRGB(80, 170, 255) },
	epico = { name = "Épico", color = Color3.fromRGB(200, 120, 255) },
	lendario = { name = "Lendário", color = Color3.fromRGB(255, 186, 50) },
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
local ROWS, COLUMNS = 3, 2
local PAGE = ROWS * COLUMNS
local CHIPS = 3
local TOUCH = 0.127 -- altura de botão: 44 px num celular de 360 px de altura

type Entry = { item: Loot.Item? } -- sem item = voltar a mostrar o equipado
type Slot = { slot: string, frame: Frame, stripe: Frame, badge: Frame }
type Card = {
	frame: Frame,
	stripe: Frame,
	name: TextLabel,
	meta: TextLabel,
	stats: { TextLabel },
	note: TextLabel,
	center: TextLabel, -- cartões especiais: "igual ao equipado", "ver mais"
	tap: () -> (),
}
type Chip = { frame: Frame, text: TextLabel, set: string? }

local gui: Frame
local tabs: { [string]: Frame } = {}
local slotButtons: { Slot } = {}
local cards: { Card } = {}
local chips: { Chip } = {}
local empty: TextLabel
local total: TextLabel
local main: Frame
local mainText: TextLabel

local changed: (Outfits.Outfit) -> () = function() end
local bag: Loot.Bag = Loot.newBag()
local who = ""
local look = false -- aba VISUAL
local slot = Outfits.SLOTS[1]
local page = 1
local entries: { Entry } = {}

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

local function missing(set: string): number
	local pieces = {}
	for where, id in Outfits.SETS[set] do
		table.insert(pieces, { id = id, slot = where, set = set })
	end
	return Loot.missing(bag, pieces)
end

-- Aceita a chave ("guardia") ou o nome pronto ("Guardiã").
function Wardrobe.setName(set: string): string
	return SET_NAMES[set] or string.upper(string.sub(set, 1, 1)) .. string.sub(set, 2)
end

local function hasBetter(where: string): boolean
	for _, item in bag.items do
		if item.slot == where and Loot.better(bag, item) then
			return true
		end
	end
	return false
end

local function stronger(a: Loot.Item, b: Loot.Item): boolean
	local only = Loot.newBag()
	only.items = { b }
	only.equipped[b.slot] = b.uid
	return Loot.better(only, a)
end

-- A ordem só é refeita ao trocar de aba ou espaço: o cartão não foge do dedo.
local function sortEntries()
	table.clear(entries)
	local items: { Loot.Item } = {}
	local shown: { [string]: boolean } = {}
	local wearing = if look then bag.look[slot] else bag.equipped[slot]
	local worn = find(wearing)
	if look and worn then
		shown[worn.piece] = true -- no visual, peça repetida aparece uma vez só
		table.insert(items, worn)
	end
	for _, item in bag.items do
		if item.slot == slot and not (look and shown[item.piece]) then
			shown[item.piece] = true
			table.insert(items, item)
		end
	end
	-- em uso primeiro; depois a mais forte, pela mesma régua do "equipar melhor"
	table.sort(items, function(a, b)
		if a.uid == wearing or b.uid == wearing then
			return a.uid == wearing and b.uid ~= wearing
		end
		if stronger(a, b) or stronger(b, a) then
			return stronger(a, b)
		end
		return a.uid > b.uid
	end)
	if look and #items > 0 then
		table.insert(entries, {})
	end
	for _, item in items do
		table.insert(entries, { item = item })
	end
end

-- --------------------------------------------------------------- desenho

-- Quanto menos atributos, maior a letra de cada um.
local function spread(card: Card, count: number)
	-- com três, eles tomam a linha toda e o aviso do conjunto sai
	local w = (if count == 3 then 0.92 else 0.61) / count
	card.note.Visible = count < 3
	for i, text in card.stats do
		text.Position = UDim2.fromScale(0.065 + (i - 1) * w, 0.53)
		text.Size = UDim2.fromScale(w - 0.01, 0.4)
	end
end

local function drawStats(card: Card, item: Loot.Item, worn: Loot.Item?)
	local own = worn ~= nil and worn.uid == item.uid
	local base = if worn and not own then worn.stats else { hp = 0, power = 0, mana = 0 }
	local values: { { name: string, diff: number } } = {
		{ name = "vida", diff = item.stats.hp - base.hp },
		{ name = "força", diff = math.round((item.stats.power - base.power) * 100) },
		{ name = "mana", diff = item.stats.mana - base.mana },
	}
	local n = 0
	for _, value in values do
		local name, diff = value.name, value.diff
		if diff ~= 0 then
			n += 1
			local text = card.stats[n]
			text.Text = if own
				then `{diff} {name}`
				elseif diff > 0 then `+{diff} {name}` -- o sinal e a cor bastam
				else `{diff} {name}`
			text.TextColor3 = if own then WHITE elseif diff > 0 then GREEN else RED
		end
	end
	if n == 0 then
		card.stats[1].Text = "= igual"
		card.stats[1].TextColor3 = GREY
	end
	spread(card, math.max(1, n))
end

local function drawCard(card: Card, item: Loot.Item)
	local rarity = RARITY[item.rarity]
	local piece = Outfits.PIECES[item.piece]
	card.stripe.Visible = true
	card.stripe.BackgroundColor3 = rarity.color
	card.name.Text = if piece then piece.name else item.piece
	card.meta.TextColor3 = rarity.color

	local worn = find(if look then bag.look[slot] else bag.equipped[slot])
	local wearing = worn ~= nil
		and (if look then worn.piece == item.piece else worn.uid == item.uid)
	if wearing then
		card.frame.BackgroundColor3 = WORN
	end
	local set = setOf(item.piece)
	local lacking = if set then missing(set) else 0
	card.note.Text = if wearing
		then (if look then "EM USO" else "EQUIPADO")
		elseif not set then ""
		elseif lacking > 0 then `falta {lacking}`
		else "completo"
	card.note.TextColor3 = if wearing then GREEN elseif lacking > 0 then YELLOW else GREY
	if look then
		card.meta.Text = rarity.name
		card.stats[1].Text = if set then Wardrobe.setName(set) else "Acessório"
		card.stats[1].TextColor3 = GREY
		spread(card, 1)
	else
		card.meta.Text = `{rarity.name} Nv {item.level}`
		drawStats(card, item, worn)
	end
end

local refresh: () -> ()

local function apply()
	changed(Wardrobe.outfit(bag, who))
	refresh()
end

local function wear(item: Loot.Item)
	if not look then
		Loot.equip(bag, item.uid)
	else
		local worn = find(bag.look[slot])
		-- tocar de novo no que está em uso tira
		Loot.setLook(bag, slot, if worn and worn.piece == item.piece then nil else item.uid)
	end
	apply()
end

local function drawCards()
	local paged = #entries > PAGE
	local size = if paged then PAGE - 1 else PAGE -- o último cartão vira "ver mais"
	local pages = math.max(1, math.ceil(#entries / size))
	page = (page - 1) % pages + 1
	for i, card in cards do
		local entry = entries[(page - 1) * size + i]
		local more = paged and i == PAGE
		card.frame.Visible = more or (i <= size and entry ~= nil)
		card.frame.BackgroundColor3 = SLATE
		card.stripe.Visible = false
		card.center.Text, card.name.Text, card.meta.Text, card.note.Text = "", "", "", ""
		for _, text in card.stats do
			text.Text = ""
		end
		if more then
			card.center.Text = `Ver mais {page}/{pages} >`
			card.tap = function()
				page += 1
				refresh()
			end
		elseif entry then
			local item = entry.item
			if item then
				drawCard(card, item)
				card.tap = function()
					wear(item)
				end
			else
				card.center.Text = "Igual ao equipado"
				if bag.look[slot] == nil then
					card.frame.BackgroundColor3 = WORN
				end
				card.tap = function()
					Loot.setLook(bag, slot, nil)
					apply()
				end
			end
		end
	end
	empty.Visible = #entries == 0
end

local function drawChips()
	local names: { string } = {}
	for name in Outfits.SETS do
		table.insert(names, name)
	end
	-- mais completo primeiro; se um dia houver muitos, cabem os 3 mais adiantados
	table.sort(names, function(a, b)
		local x, y = missing(a), missing(b)
		return if x ~= y then x < y else a < b
	end)
	for i, chip in chips do
		local set = names[i]
		chip.set = set
		chip.frame.Visible = look and set ~= nil
		if set then
			local lacking = missing(set)
			chip.text.Text =
				`{Wardrobe.setName(set)}\n{if lacking > 0 then `falta {lacking}` else "completo"}`
			chip.text.TextColor3 = if lacking > 0 then WHITE else YELLOW
		end
	end
end

function refresh()
	tabs.gear.BackgroundColor3 = if look then SLATE else ORANGE
	tabs.look.BackgroundColor3 = if look then ORANGE else SLATE

	local upgrades = false
	for _, button in slotButtons do
		local worn = find(if look then bag.look[button.slot] else bag.equipped[button.slot])
		local better = not look and hasBetter(button.slot)
		upgrades = upgrades or better
		button.frame.BackgroundColor3 = if button.slot == slot then ORANGE else SLATE
		button.stripe.Visible = worn ~= nil
		if worn then
			button.stripe.BackgroundColor3 = RARITY[worn.rarity].color
		end
		button.badge.Visible = better
	end
	drawCards()
	drawChips()

	local stats = Loot.stats(bag)
	total.Visible = not look
	total.Text = `+{stats.hp} vida · +{math.round(stats.power * 100)} força · +{stats.mana} mana`
	local dressed = next(bag.look) ~= nil
	mainText.Text = if look
		then "TIRAR VISUAL"
		elseif upgrades then "EQUIPAR MELHOR"
		else "TUDO NO MELHOR"
	main.BackgroundColor3 = if (look and dressed) or (not look and upgrades) then ORANGE else SLATE
end

-- ------------------------------------------------------------------ ações

local function show(inLook: boolean, where: string)
	look, slot, page = inLook, where, 1
	sortEntries()
	refresh()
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
	apply()
end

-- -------------------------------------------------------------- construção

local function frame(parent: Instance, pos: UDim2, size: UDim2, color: Color3): Frame
	local f = Instance.new("Frame")
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function round(parent: Instance, scale: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale, 0)
	c.Parent = parent
end

local function label(parent: Instance, x: number, y: number, w: number, h: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromScale(x, y)
	l.Size = UDim2.fromScale(w, h)
	l.Font = TITLE
	l.Text = ""
	l.TextScaled = true
	l.TextColor3 = WHITE
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = 1.5
	stroke.Parent = l
	l.Parent = parent
	return l
end

local function button(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	onTap: () -> ()
): Frame
	local b = frame(parent, UDim2.fromScale(x, y), UDim2.fromScale(w, h), SLATE)
	b.Active = true
	round(b, 0.2)
	b.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if
			(kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1)
			and input.UserInputState ~= Enum.UserInputState.Change -- dedo só passando por cima
		then
			onTap()
		end
	end)
	return b
end

-- Triângulo para cima, em degraus: a fonte do jogo não tem esse símbolo.
local function arrowUp(parent: Frame): Frame
	local box = frame(parent, UDim2.fromScale(0.97, 0.06), UDim2.fromScale(0.34, 0.34), INK)
	box.AnchorPoint = Vector2.new(1, 0)
	box.SizeConstraint = Enum.SizeConstraint.RelativeYY
	round(box, 0.3)
	for i, w in { 0.2, 0.46, 0.72 } do
		local size = UDim2.fromScale(w, 0.21)
		frame(box, UDim2.fromScale(0.5 - w / 2, 0.18 + (i - 1) * 0.2), size, GREEN)
	end
	return box
end

local function buildCard(panel: Frame, i: number)
	local column, row = (i - 1) % COLUMNS, (i - 1) // COLUMNS
	local card: Card
	local f = button(panel, 0.02 + column * 0.49, 0.433 + row * 0.142, 0.47, 0.13, function()
		card.tap()
	end)
	local stripe = frame(f, UDim2.fromScale(0.015, 0.1), UDim2.fromScale(0.025, 0.8), WHITE)
	round(stripe, 0.5)
	local name = label(f, 0.065, 0.08, 0.55, 0.42)
	local meta = label(f, 0.63, 0.1, 0.34, 0.38)
	local note = label(f, 0.69, 0.54, 0.28, 0.36)
	local center = label(f, 0.08, 0.25, 0.84, 0.5)
	name.TextXAlignment = Enum.TextXAlignment.Left
	meta.TextXAlignment = Enum.TextXAlignment.Right
	note.TextXAlignment = Enum.TextXAlignment.Right
	local stats: { TextLabel } = {}
	for n = 1, 3 do
		stats[n] = label(f, 0.065, 0.53, 0.2, 0.4)
		stats[n].TextXAlignment = Enum.TextXAlignment.Left
	end
	card = {
		frame = f,
		stripe = stripe,
		name = name,
		meta = meta,
		stats = stats,
		note = note,
		center = center,
		tap = function() end,
	}
	cards[i] = card
end

local function build()
	-- a esquerda fica livre para a personagem
	local panel = frame(gui, UDim2.fromScale(0.39, 0.015), UDim2.fromScale(0.595, 0.97), INK)
	panel.BackgroundTransparency = 0.08
	panel.Active = true
	round(panel, 0.03)

	for i, name in { "gear", "look" } do
		local tab = button(panel, 0.02 + (i - 1) * 0.405, 0.014, 0.395, TOUCH, function()
			show(name == "look", slot)
		end)
		label(tab, 0.06, 0.22, 0.88, 0.56).Text = if i == 1 then "EQUIPAMENTO" else "VISUAL"
		tabs[name] = tab
	end
	local close = button(panel, 0.84, 0.014, 0.14, TOUCH, Wardrobe.close)
	close.BackgroundColor3 = RED
	label(close, 0.1, 0.18, 0.8, 0.64).Text = "X"

	local all: { string } = {}
	for _, list in { Outfits.SLOTS, Outfits.ACCESSORIES } do
		for _, name in list do
			table.insert(all, name)
		end
	end
	for i, name in all do
		local column, row = (i - 1) % 5, (i - 1) // 5
		local b = button(panel, 0.02 + column * 0.194, 0.153 + row * 0.139, 0.184, TOUCH, function()
			show(look, name)
		end)
		local stripe = frame(b, UDim2.fromScale(0.12, 0.8), UDim2.fromScale(0.76, 0.1), WHITE)
		round(stripe, 0.5)
		label(b, 0.08, 0.2, 0.84, 0.5).Text = SLOT_NAMES[name] or name
		local badge = arrowUp(b)
		slotButtons[i] = { slot = name, frame = b, stripe = stripe, badge = badge }
	end

	for i = 1, PAGE do
		buildCard(panel, i)
	end
	empty = label(panel, 0.1, 0.52, 0.8, 0.16)
	empty.Text = "Nenhuma peça aqui ainda.\nVença o chefe para ganhar!"
	empty.TextColor3 = GREY

	total = label(panel, 0.03, 0.895, 0.52, 0.06)
	total.TextXAlignment = Enum.TextXAlignment.Left
	for i = 1, CHIPS do
		local chip: Chip
		local b = button(panel, 0.02 + (i - 1) * 0.185, 0.859, 0.175, TOUCH, function()
			if chip.set then
				wearSet(chip.set)
			end
		end)
		chip = { frame = b, text = label(b, 0.06, 0.12, 0.88, 0.76), set = nil }
		chips[i] = chip
	end
	main = button(panel, 0.58, 0.859, 0.4, TOUCH, mainAction)
	mainText = label(main, 0.06, 0.25, 0.88, 0.5)
end

-- --------------------------------------------------------------- interface

function Wardrobe.start(onChange: (Outfits.Outfit) -> ())
	changed = onChange
	local screen = Instance.new("ScreenGui")
	screen.Name = "Wardrobe"
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	gui = frame(screen, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), INK)
	gui.BackgroundTransparency = 1
	gui.Visible = false
	build()
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local key = input.KeyCode
		if
			gui.Visible
			and not processed
			and (key == Enum.KeyCode.Backspace or key == Enum.KeyCode.ButtonB)
		then
			Wardrobe.close()
		end
	end)
end

function Wardrobe.open(newBag: Loot.Bag, character: string)
	bag, who = newBag, character
	Hud.setVisible(false)
	gui.Visible = true
	-- abre onde há algo melhor para vestir
	local first = Outfits.SLOTS[1]
	for i = #slotButtons, 1, -1 do
		if hasBetter(slotButtons[i].slot) then
			first = slotButtons[i].slot
		end
	end
	show(false, first)
	changed(Wardrobe.outfit(bag, who))
end

function Wardrobe.close()
	if gui.Visible then
		gui.Visible = false
		Hud.setVisible(true)
		Controls.clear() -- o toque que fechou não vira tiro
	end
end

function Wardrobe.isOpen(): boolean
	return gui.Visible
end

return Wardrobe
