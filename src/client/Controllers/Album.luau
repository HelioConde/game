--!strict
-- Coleção e Títulos: as duas abas da tela da Personagem que cobrem o inventário. Só
-- mostram o que recebem; receber prêmio e escolher título são pedidos a quem abriu.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Collection = require(ReplicatedStorage.Shared.Collection)
local Fx = require("./Fx")
local Tile = require("./Tile")
local Titles = require(ReplicatedStorage.Shared.Titles)
local Ui = require("./Ui")

export type Data = { collection: Collection.Summary, titles: { Titles.Row } }
export type Actions = {
	collect: (set: string) -> (), -- "Receber" de um conjunto completo
	title: (id: string?) -> (), -- título à mostra; nil esconde
}

type Box = Ui.Box

local Album = {}

local WHITE, NIGHT, STEEL, LINE = Ui.WHITE, Ui.NIGHT, Ui.STEEL, Ui.LINE
local DIM, CYAN = Ui.DIM, Ui.CYAN
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local PIECES = 8 -- por linha
local pages = { colecao = 1, titulos = 1 }

-- Rodapé com as setas de página; some quando cabe tudo.
local function pager(
	parent: Box,
	y: number,
	h: number,
	page: number,
	count: number,
	turn: (number) -> ()
)
	if count < 2 then
		return
	end
	local w = h * 4
	local bar = Ui.box(parent, (parent.w - w) / 2, y, w, h, NIGHT)
	bar.frame.BackgroundTransparency = 0.4
	Ui.round(bar.frame, 0.5)
	Ui.write(bar, h, h * 0.3, w - h * 2, h * 0.4, `{page}/{count}`, DIM)
	for _, side in { -1, 1 } do
		local b = Ui.box(bar, if side < 0 then 0 else w - h, 0, h, h)
		Ui.icon(b, h / 2, h / 2, h * 0.4, if side < 0 then "antes" else "depois", WHITE)
		Ui.onTap(b, function()
			Fx.sound("clique")
			turn((page - 1 + side) % count + 1)
		end)
	end
end

type Shelf = { name: string, set: Collection.Set?, pieces: { Collection.Piece } }

local function shelves(data: Collection.Summary, setName: (string) -> string): { Shelf }
	local out: { Shelf } = {}
	local bySet: { [string]: Shelf } = {}
	for _, set in data.sets do
		local shelf: Shelf = { name = `Conjunto {setName(set.id)}`, set = set, pieces = {} }
		bySet[set.id] = shelf
		table.insert(out, shelf)
	end
	local loose: Shelf = { name = "Acessórios", set = nil, pieces = {} }
	for _, piece in data.pieces do
		local shelf = if piece.set then bySet[piece.set] else nil
		local list = (shelf or loose).pieces
		table.insert(list, piece)
	end
	-- acessórios podem passar de uma linha
	for i = 1, #loose.pieces, PIECES do
		table.insert(out, {
			name = loose.name,
			set = nil,
			pieces = table.move(loose.pieces, i, math.min(#loose.pieces, i + PIECES - 1), 1, {}),
		})
	end
	return out
end

-- parent: área livre do painel, já sem o cabeçalho. k: escala; tap: menor alvo.
function Album.collection(
	parent: Box,
	k: number,
	tap: number,
	data: Data,
	on: Actions,
	character: string,
	setName: (string) -> string,
	redraw: () -> ()
)
	local all = data.collection
	-- quanto já achou
	local barH = 12 * k
	Ui.write(parent, 0, 0, parent.w * 0.6, 17 * k, `{all.found} de {all.total} peças`, WHITE, LEFT)
	Ui.write(parent, parent.w * 0.6, 0, parent.w * 0.4, 17 * k, `{all.percent}%`, CYAN, RIGHT)
	local track = Ui.box(parent, 0, 22 * k, parent.w, barH, STEEL)
	Ui.outline(track.frame, LINE, 1)
	Ui.box(track, 0, 0, parent.w * all.found / math.max(1, all.total), barH, Ui.VIVID)

	local list = shelves(all, setName)
	local size = math.min(56 * k, (parent.w - (PIECES - 1) * 6) / PIECES)
	local top = 46 * k
	local footer = math.max(36 * k, tap)
	local headH = math.max(34 * k, tap)
	if tap > 0 then -- celular: dois conjuntos por página
		size = math.max(40, math.min(size, (parent.h - top - footer) // 2 - headH - 18 * k))
	end
	local row = headH + size + 18 * k
	local fit = math.max(1, (parent.h - top) // row)
	if #list > fit then
		fit = math.max(1, (parent.h - top - footer) // row)
	end
	local count = math.ceil(#list / fit)
	local page = math.min(pages.colecao, math.max(1, count))
	for i = 1, fit do
		local shelf = list[(page - 1) * fit + i]
		if not shelf then
			break
		end
		local y = top + (i - 1) * row
		local head = headH
		Ui.diamond(parent, 7 * k, y + head / 2, 9 * k, WHITE)
		local nameW = parent.w * 0.55
		Ui.write(parent, 18 * k, y + head / 2 - 9 * k, nameW, 18 * k, shelf.name, CYAN, LEFT)
		local set = shelf.set
		if set and set.ready then
			local w = math.min(parent.w * 0.36, 190 * k)
			local h = math.max(32 * k, tap)
			Ui.capsule(
				parent,
				parent.w - w,
				y + (head - h) / 2,
				w,
				h,
				`Receber +{set.xp} XP`,
				true,
				function()
					Fx.sound("equipar")
					on.collect(set.id)
				end
			)
		elseif set then
			local done = set.claimed
			Ui.write(
				parent,
				parent.w * 0.6,
				y + head / 2 - 8 * k,
				parent.w * 0.4,
				16 * k,
				if done then "Prêmio recebido" else `{set.have}/{set.total}  ·  +{set.xp} XP`,
				if done then Ui.LIME else DIM,
				RIGHT
			)
		end
		for n, piece in shelf.pieces do
			if n > PIECES then
				break
			end
			local x = (n - 1) * (size + 6)
			local tile = Tile.new(parent, x, y + head, size)
			Tile.set(tile, { piece = piece.id, rarity = piece.best }, character)
			-- raridades já achadas desta peça
			local pip = size / 4
			for r, name in { "comum", "raro", "epico", "lendario" } do
				local mark = Ui.box(
					parent,
					x + (r - 1) * pip + 1,
					y + head + size + 3 * k,
					pip - 2,
					4 * k,
					if piece.rarities[name] then Tile.RARITY[name].line else STEEL
				)
				mark.frame.BackgroundTransparency = if piece.rarities[name] then 0 else 0.4
			end
		end
	end
	pager(parent, parent.h - footer, footer, page, count, function(new)
		pages.colecao = new
		redraw()
	end)
end

function Album.titles(
	parent: Box,
	k: number,
	tap: number,
	data: Data,
	on: Actions,
	redraw: () -> ()
)
	-- o que a pessoa tem vem primeiro
	local list: { Titles.Row } = {}
	for _, mine in { true, false } do
		for _, row in data.titles do
			if row.owned == mine then
				table.insert(list, row)
			end
		end
	end
	local owned = 0
	for _, row in list do
		owned += if row.owned then 1 else 0
	end
	Ui.write(parent, 0, 0, parent.w * 0.4, 17 * k, `{owned} de {#data.titles}`, WHITE, LEFT)
	local tip = "Toque em um título para usar"
	Ui.write(parent, parent.w * 0.4, 1 * k, parent.w * 0.6, 15 * k, tip, DIM, RIGHT)

	local top, gap = 26 * k, 6 * k
	local h = math.max(52 * k, tap)
	local footer = math.max(36 * k, tap)
	local w = (parent.w - gap) / 2
	local rows = math.max(1, (parent.h - top) // (h + gap))
	if #data.titles > rows * 2 then
		rows = math.max(1, (parent.h - top - footer) // (h + gap))
	end
	local count = math.ceil(#data.titles / (rows * 2))
	local page = math.min(pages.titulos, math.max(1, count))
	for i = 1, rows * 2 do
		local title = list[(page - 1) * rows * 2 + i]
		if not title then
			break
		end
		local x = (i - 1) % 2 * (w + gap)
		local y = top + (i - 1) // 2 * (h + gap)
		local color = if title.shown then Ui.VIVID else STEEL
		local box = Ui.box(parent, x, y, w, h, color)
		box.frame.BackgroundTransparency = if title.shown
			then 0.1
			elseif title.owned then 0.2
			else 0.6
		if title.owned then
			Ui.outline(box.frame, if title.shown then CYAN else LINE, 1)
		end
		local icon = h * 0.42
		Ui.icon(
			box,
			h * 0.38,
			h / 2,
			icon,
			if title.owned then "coroa" else "tranca",
			if title.owned then Ui.GOLD else LINE
		)
		local tx = h * 0.74
		local side = if title.owned then 0 else w * 0.17
		local textW = w - tx - side - h * 0.14
		local ink = if title.owned then WHITE else DIM
		Ui.write(box, tx, h * 0.15, textW, h * 0.36, title.name, ink, LEFT)
		local under = if title.shown then "À mostra" else title.hint
		Ui.write(
			box,
			tx,
			h * 0.57,
			textW,
			h * 0.27,
			under,
			if title.shown then WHITE else DIM,
			LEFT
		)
		if title.owned then
			Ui.onTap(box, function()
				Fx.sound("clique")
				on.title(if title.shown then nil else title.id)
			end)
		else
			local progress = `{title.progress}/{title.goal}`
			Ui.write(box, w - side - h * 0.12, h * 0.34, side, h * 0.32, progress, CYAN, RIGHT)
		end
	end
	pager(parent, parent.h - footer, footer, page, count, function(new)
		pages.titulos = new
		redraw()
	end)
end

return Album
