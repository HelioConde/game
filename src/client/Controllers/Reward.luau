--!strict
-- Abertura do baú do chefe. Expectativa curta, uma peça de cada vez e uma reação
-- mais forte para épico e lendário. Qualquer toque adianta um passo; sozinha, dura
-- menos de 4 segundos. Nada aqui se compra.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local CameraRig = require("./CameraRig")
local Controls = require("./Controls")
local Fx = require("./Fx")
local Hud = require("./Hud")
local Loot = require(ReplicatedStorage.Shared.Loot)
local Outfits = require(ReplicatedStorage.Shared.Outfits)
local Ui = require("./Ui")
local Wardrobe = require("./Wardrobe")

local Reward = {}

-- better e equip ligam o "NOVO!" e o "EQUIPAR"; sem eles, a tela só mostra as peças.
export type Info = {
	missing: number,
	set: string,
	better: ((Loot.Item) -> boolean)?,
	equip: ((Loot.Item) -> ())?,
	character: string?, -- de quem são as cores do desenho da peça
}
type Card = {
	item: Loot.Item,
	holder: Frame,
	frame: Frame,
	rays: Frame,
	badge: Frame,
	button: Frame,
	buttonText: TextLabel,
	worn: boolean,
}

local WHITE, INK, SLATE, GREY = Ui.WHITE, Ui.INK, Ui.SLATE, Ui.GREY
local GREEN, ORANGE, YELLOW, GOLD = Ui.GREEN, Ui.ORANGE, Ui.YELLOW, Ui.GOLD
local WOOD = Color3.fromRGB(150, 92, 52)
local MID = Ui.MID
local frame, round, outline, label = Ui.frame, Ui.round, Ui.outline, Ui.label
local centered, tween = Ui.centered, Ui.tween

-- hold: quanto a peça fica sozinha em cena antes da próxima
local RARITY: { [string]: { name: string, color: Color3, power: number, hold: number } } = {
	comum = { name = "COMUM", color = Color3.fromRGB(205, 208, 220), power = 0, hold = 0.45 },
	raro = { name = "RARO", color = Color3.fromRGB(80, 170, 255), power = 0, hold = 0.5 },
	epico = { name = "ÉPICO", color = Color3.fromRGB(200, 120, 255), power = 1, hold = 0.75 },
	lendario = { name = "LENDÁRIO", color = Color3.fromRGB(255, 186, 50), power = 2, hold = 0.95 },
}
local WAIT = 0.7 -- baú tremendo
local GUARD = 0.4 -- quem está martelando o botão não fecha a tela sem ver
local CARD_W, CARD_H, PITCH = 0.42, 0.6, 0.46 -- em alturas de tela
local ADVANCE: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Z] = true,
	[Enum.KeyCode.J] = true,
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.Return] = true,
	[Enum.KeyCode.KeypadEnter] = true,
	[Enum.KeyCode.ButtonA] = true,
	[Enum.KeyCode.ButtonX] = true,
}

local screen: ScreenGui? = nil
local root: Frame? = nil -- existe só com a tela aberta
local flash: Frame
local chest: Frame
local lid: Frame
local footer: Frame
local cards: { Card } = {}
local info: Info
local finished: () -> () = function() end
local step = 0
local turn = 0 -- muda a cada passo: agendamento antigo não vale mais
local closeAt = 0

-- Só acontece se ninguém adiantou a tela até lá.
local function later(time: number, act: () -> ())
	local mine = turn
	task.delay(time, function()
		if root and turn == mine then
			act()
		end
	end)
end

-- ---------------------------------------------------------------- cartões

local function statText(item: Loot.Item): string
	local out: { string } = {}
	for _, one in
		{
			{ name = "vida", value = item.stats.hp },
			{ name = "força", value = math.round(item.stats.power * 100) },
			{ name = "mana", value = item.stats.mana },
		}
	do
		if one.value > 0 then
			table.insert(out, `+{one.value} {one.name}`)
		end
	end
	return table.concat(out, " · ")
end

-- Lugar do cartão i dentro da fila; começa escondido.
local function place(row: Frame, i: number, count: number): Frame
	local width = PITCH * 3 -- largura da fila, em alturas de tela
	local f = frame(
		row,
		UDim2.fromScale(0.5 + (i - (count + 1) / 2) / 3, 0.5),
		UDim2.fromScale(CARD_W / width, 1),
		INK
	)
	f.AnchorPoint = MID
	f.BackgroundTransparency = 1
	f.Visible = false
	return f
end

local function buildCard(row: Frame, rays: Frame, item: Loot.Item, i: number, count: number): Card
	local rarity = RARITY[item.rarity]
	local holder = place(row, i, count)
	for n = 1, rarity.power * 4 do
		local ray =
			frame(rays, UDim2.fromScale(0.5, 0.45), UDim2.fromScale(0.09, 1.25), rarity.color)
		ray.AnchorPoint = MID
		ray.BackgroundTransparency = 0.6
		ray.Rotation = n * 180 / (rarity.power * 4)
	end

	local f = frame(holder, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1), SLATE)
	f.AnchorPoint = MID
	round(f, 0.08)
	outline(f, rarity.color, 4)
	local strip = frame(f, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.13), rarity.color)
	round(strip, 0.3)
	label(strip, UDim2.fromScale(0.05, 0.12), UDim2.fromScale(0.9, 0.76), rarity.name, WHITE)

	local icon = frame(f, UDim2.fromScale(0.5, 0.35), UDim2.fromScale(0.36, 0.36), SLATE)
	icon.AnchorPoint = MID
	icon.BackgroundTransparency = 1
	icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
	Ui.drawPiece(icon, item.piece, info.character or "lia")

	local piece = Outfits.PIECES[item.piece]
	local name = if piece then piece.name else item.piece
	label(f, UDim2.fromScale(0.05, 0.57), UDim2.fromScale(0.9, 0.1), name, WHITE)
	label(f, UDim2.fromScale(0.05, 0.68), UDim2.fromScale(0.9, 0.08), statText(item), YELLOW)

	local badge = frame(f, UDim2.fromScale(0.82, 0.21), UDim2.fromScale(0.42, 0.11), GREEN)
	badge.AnchorPoint = MID
	round(badge, 0.4)
	outline(badge, INK, 2)
	label(badge, UDim2.fromScale(0.08, 0.12), UDim2.fromScale(0.84, 0.76), "NOVO!", WHITE)

	local button = frame(f, UDim2.fromScale(0.07, 0.79), UDim2.fromScale(0.86, 0.18), ORANGE)
	round(button, 0.3)
	local buttonText =
		label(button, UDim2.fromScale(0.06, 0.2), UDim2.fromScale(0.88, 0.6), "", WHITE)
	return {
		item = item,
		holder = holder,
		frame = f,
		rays = rays,
		badge = badge,
		button = button,
		buttonText = buttonText,
		worn = false,
	}
end

local function isBetter(card: Card): boolean
	return not card.worn
		and info.equip ~= nil
		and info.better ~= nil
		and (info.better :: (Loot.Item) -> boolean)(card.item)
end

-- Equipar uma peça pode tirar o "NOVO!" de outra do mesmo espaço.
local function refresh()
	for _, card in cards do
		local better = isBetter(card)
		card.badge.Visible = better
		card.button.BackgroundColor3 = if better then ORANGE elseif card.worn then GREEN else SLATE
		card.buttonText.Text = if better
			then "EQUIPAR"
			elseif card.worn then "EQUIPADO"
			else "NA MOCHILA"
		card.buttonText.TextColor3 = if better or card.worn then WHITE else GREY
	end
end

local function equip(card: Card)
	if not isBetter(card) then
		return
	end
	for _, other in cards do
		if other.item.slot == card.item.slot then
			other.worn = false
		end
	end
	card.worn = true
	(info.equip :: (Loot.Item) -> ())(card.item)
	Fx.sound("good")
	refresh()
	card.frame.Size = UDim2.fromScale(1.1, 1.1)
	tween(card.frame, 0.2, Enum.EasingStyle.Back, { Size = UDim2.fromScale(1, 1) })
end

-- ---------------------------------------------------------------- passos

local function burst(card: Card, color: Color3, count: number)
	for n = 1, count do
		local angle = n / count * math.pi * 2
		local bit = frame(
			card.holder,
			UDim2.fromScale(0.5, 0.45),
			UDim2.fromScale(0.06, 0.06),
			if n % 2 == 0 then WHITE else color
		)
		bit.AnchorPoint = MID
		bit.SizeConstraint = Enum.SizeConstraint.RelativeYY
		bit.Rotation = 45
		tween(bit, 0.7, Enum.EasingStyle.Quad, {
			Position = UDim2.fromScale(0.5 + math.cos(angle) * 1.1, 0.45 + math.sin(angle) * 0.8),
			Size = UDim2.fromScale(0, 0),
		})
	end
end

local function reveal(card: Card)
	local rarity = RARITY[card.item.rarity]
	local power = rarity.power
	card.holder.Visible, card.rays.Visible = true, true
	card.frame.Size = if power > 0 then UDim2.fromScale(1.6, 1.6) else UDim2.fromScale(0.5, 0.5)
	tween(
		card.frame,
		if power > 0 then 0.35 else 0.22,
		Enum.EasingStyle.Back,
		{ Size = UDim2.fromScale(1, 1) }
	)
	if power > 0 then
		flash.BackgroundColor3 = rarity.color
		flash.BackgroundTransparency = if power == 2 then 0.1 else 0.5
		tween(flash, 0.45, Enum.EasingStyle.Quad, { BackgroundTransparency = 1 })
		burst(card, rarity.color, power * 8)
		CameraRig.shake(power)
	end
	Fx.sound(if power == 2 then "win" elseif power == 1 then "heavy" else "good")
end

local function openChest()
	tween(lid, 0.18, Enum.EasingStyle.Back, { Position = UDim2.fromScale(0.5, -0.22) })
	tween(chest, 0.25, Enum.EasingStyle.Quad, {
		Position = UDim2.fromScale(0.5, 0.88),
		Size = UDim2.fromScale(0.2, 0.15),
		Rotation = 0,
	})
end

local function finish()
	local old = root
	root = nil
	turn += 1
	if old then
		old:Destroy()
	end
	table.clear(cards)
	Hud.setVisible(true)
	Controls.clear() -- o toque que fechou não vira tiro nem confirma o painel
	finished()
end

local function advance()
	if step > #cards then
		if os.clock() >= closeAt then
			finish()
		end
		return
	end
	step += 1
	turn += 1
	if step == 1 then
		openChest()
	end
	local card = cards[step]
	if card then
		reveal(card)
		later(RARITY[card.item.rarity].hold, advance)
	else
		chest.Visible = false
		footer.Visible = true
		closeAt = os.clock() + GUARD
	end
end

local function shiver()
	for n = 1, 6 do
		later(n * WAIT / 7, function()
			local side = if n % 2 == 0 then 1 else -1
			tween(chest, 0.08, Enum.EasingStyle.Quad, {
				Position = UDim2.fromScale(0.5 + side * 0.003 * n, 0.5),
				Rotation = side * n * 0.9,
			})
			if n % 2 == 0 then
				Fx.sound("alert")
			end
		end)
	end
end

local function inside(f: Frame, input: InputObject): boolean
	local corner, size = f.AbsolutePosition, f.AbsoluteSize
	local x, y = input.Position.X - corner.X, input.Position.Y - corner.Y
	return x >= 0 and y >= 0 and x <= size.X and y <= size.Y
end

local function onTap(input: InputObject)
	if not Ui.isTap(input) then
		return
	end
	for i, card in cards do
		if i <= step and isBetter(card) and inside(card.button, input) then
			equip(card)
			return
		end
	end
	advance()
end

-- -------------------------------------------------------------- construção

local function buildChest(parent: Frame, color: Color3)
	chest = centered(parent, 0.5, 0.4, 0.3, WOOD)
	chest.BackgroundTransparency = 1
	chest.Rotation = 0
	-- a luz que escapa já dá a dica da melhor raridade
	local glow = frame(chest, UDim2.fromScale(0.5, 0.42), UDim2.fromScale(0.84, 0.2), color)
	glow.AnchorPoint = MID
	local body = frame(chest, UDim2.fromScale(0.05, 0.45), UDim2.fromScale(0.9, 0.55), WOOD)
	round(body, 0.1)
	outline(body, INK, 4)
	lid = frame(
		chest,
		UDim2.fromScale(0.5, 0.05),
		UDim2.fromScale(0.98, 0.36),
		WOOD:Lerp(WHITE, 0.14)
	)
	lid.AnchorPoint = Vector2.new(0.5, 0)
	round(lid, 0.3)
	outline(lid, INK, 4)
	for _, x in { 0.1, 0.78 } do
		frame(body, UDim2.fromScale(x, 0), UDim2.fromScale(0.12, 1), GOLD)
		frame(lid, UDim2.fromScale(x, 0), UDim2.fromScale(0.12, 1), GOLD)
	end
	local lock = frame(body, UDim2.fromScale(0.5, 0.05), UDim2.fromScale(0.16, 0.42), GOLD)
	lock.AnchorPoint = Vector2.new(0.5, 0)
	round(lock, 0.3)
	outline(lock, INK, 3)
end

local function build(items: { Loot.Item })
	if not screen then
		screen = Ui.screen("Reward")
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if not root or processed then
				return
			end
			if ADVANCE[input.KeyCode] then
				advance()
			elseif input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonY then
				for i, card in cards do
					if i <= step and isBetter(card) then
						equip(card)
						return
					end
				end
			end
		end)
	end

	local back = frame(screen :: ScreenGui, UDim2.new(), UDim2.fromScale(1, 1), INK)
	back.BackgroundTransparency = 0.25
	back.Active = true
	back.InputBegan:Connect(onTap)
	root = back

	local k = Ui.fit()
	local title = centered(back, 0.075, 1, 0.09, INK)
	title.BackgroundTransparency = 1
	label(title, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), "BAÚ DO CHEFE", YELLOW)

	local best = items[1]
	for _, item in items do
		if RARITY[item.rarity].hold > RARITY[best.rarity].hold then
			best = item
		end
	end
	buildChest(back, RARITY[best.rarity].color)

	local row = centered(back, 0.44, PITCH * 3 * k, CARD_H * k, INK)
	row.BackgroundTransparency = 1
	-- os raios de todas ficam atrás de todos os cartões
	local rays: { Frame } = {}
	for i in items do
		rays[i] = place(row, i, #items)
	end
	for i, item in items do
		cards[i] = buildCard(row, rays[i], item, i, #items)
	end
	refresh()

	footer = centered(back, 0.875, 1.3 * k, 0.21, INK)
	footer.BackgroundTransparency = 1
	footer.Visible = false
	local n, set = info.missing, Wardrobe.setName(info.set)
	label(
		footer,
		UDim2.fromScale(0, 0),
		UDim2.fromScale(1, 0.34),
		if set == ""
			then "" -- só caiu acessório solto
			elseif n <= 0 then `Conjunto {set} completo!`
			elseif n == 1 then `Falta só 1 peça para o conjunto {set}!`
			else `Faltam {n} peças para o conjunto {set}`,
		if n <= 1 then YELLOW else WHITE
	)
	local button = frame(footer, UDim2.fromScale(0.5, 0.42), UDim2.fromScale(0.42, 0.58), ORANGE)
	button.AnchorPoint = Vector2.new(0.5, 0)
	round(button, 0.35)
	outline(button, INK, 3)
	label(button, UDim2.fromScale(0.08, 0.2), UDim2.fromScale(0.84, 0.6), "CONTINUAR", WHITE)

	flash = frame(back, UDim2.new(), UDim2.fromScale(1, 1), WHITE)
	flash.BackgroundTransparency = 1
end

-- --------------------------------------------------------------- interface

function Reward.open(items: { Loot.Item }, newInfo: Info, onDone: () -> ())
	if root then
		return
	end
	if #items == 0 then
		onDone()
		return
	end
	info, finished = newInfo, onDone
	step = 0
	turn += 1
	Hud.setVisible(false)
	build(items)
	shiver()
	later(WAIT, advance)
end

function Reward.isOpen(): boolean
	return root ~= nil
end

return Reward
