--!strict
-- Quadradinho de item: cor da raridade, desenho da peça, "E" de equipado, seta de
-- melhor e nível. Só redesenha a peça quando ela muda.

local Ui = require("./Ui")

export type Tile = {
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
export type Look = {
	piece: string,
	rarity: string?, -- nil = ainda não achada: aparece apagada
	level: number?,
	marked: boolean?, -- "E"
	better: boolean?, -- seta verde
}

local Tile = {}

Tile.RARITY = {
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
} :: { [string]: { name: string, tile: Color3, line: Color3 } }

local DETAIL = 16 -- blocos por desenho: até 56 quadradinhos na tela

function Tile.new(parent: Ui.Box, x: number, y: number, size: number, icon: string?): Tile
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
	local level = Ui.write(
		box,
		size * 0.42,
		size * 0.72,
		size * 0.52,
		size * 0.24,
		"",
		Ui.WHITE,
		Enum.TextXAlignment.Right
	)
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

-- look nil = vazio. character: de quem são as cores.
function Tile.set(tile: Tile, look: Look?, character: string, picked: boolean?)
	local rarity = if look and look.rarity then Tile.RARITY[look.rarity] else nil
	tile.fill.BackgroundColor3 = if rarity then rarity.tile else Ui.STEEL
	tile.fill.BackgroundTransparency = if rarity then 0.05 else 0.35
	tile.line.BackgroundColor3 = if picked then Ui.WHITE elseif rarity then rarity.line else Ui.LINE
	tile.line.BackgroundTransparency = if picked or rarity then 0 else 0.6
	tile.mark.Visible = look ~= nil and look.marked == true
	tile.better.Visible = look ~= nil and look.better == true
	tile.level.Text = if look and look.level then tostring(look.level) else ""
	if tile.empty then
		tile.empty.Visible = look == nil
	end
	-- peça que falta aparece só como sombra
	local key = if look then look.piece .. (if rarity then "" else "?") else nil
	if tile.drawn ~= key then
		tile.drawn = key
		for _, child in tile.art:GetChildren() do
			child:Destroy()
		end
		if look then
			local shade = if rarity then nil else Color3.fromRGB(70, 80, 112)
			Ui.drawPiece(tile.art, look.piece, character, DETAIL, 0, shade)
		end
	end
end

return Tile
