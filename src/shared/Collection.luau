--!strict
-- Coleção: tudo o que a pessoa JÁ achou, mesmo que tenha saído da mochila. Só
-- regras: não usa nada do Roblox. O estado pode ser guardado como está.
--
-- A lista de peças que existem vem de fora (Loot.catalog), como em Loot.luau.
-- Nada daqui se perde: peça achada fica achada, e prêmio recebido não volta.

local Loot = require("./Loot")

export type State = {
	found: { [string]: number }, -- peça -> raridades achadas (1, 2, 4 e 8 somados)
	paid: { [string]: boolean }, -- conjuntos com prêmio já recebido
}
export type Piece = {
	id: string,
	slot: string,
	set: string?,
	rarities: { [string]: boolean }, -- as que já foram achadas; vazio = falta
	best: string?, -- a melhor raridade achada
}
export type Set = {
	id: string,
	have: number,
	total: number,
	missing: { string }, -- ids que faltam
	ready: boolean, -- completo, com prêmio esperando
	claimed: boolean,
	xp: number,
}
export type Summary = {
	found: number,
	total: number,
	percent: number, -- 0 a 100; só chega a 100 com tudo
	legends: number, -- peças já achadas na raridade lendária
	complete: number, -- conjuntos completos
	sets: { Set },
	pieces: { Piece },
}

local SET_XP = 80 -- perto de um quarto de uma partida na dificuldade 1

local BIT: { [string]: number } = {}
local ALL = 0
for i, rarity in Loot.RARITIES do
	BIT[rarity] = 2 ^ (i - 1)
	ALL += BIT[rarity]
end

local Collection = { SET_XP = SET_XP }

function Collection.new(): State
	return { found = {}, paid = {} }
end

-- Anota uma peça achada. true: peça ou raridade inédita.
function Collection.add(state: State, piece: string, rarity: string): boolean
	local bit = BIT[rarity]
	if not bit then
		return false
	end
	local before = state.found[piece] or 0
	local after = bit32.bor(before, bit)
	state.found[piece] = after
	return after ~= before
end

-- `catalog` é uma lista de Loot.Piece; é `any` pelo mesmo motivo de Loot.chest.
function Collection.summary(state: State, catalog: { any }): Summary
	local list: { Loot.Piece } = catalog
	local out: Summary = {
		found = 0,
		total = #list,
		percent = 0,
		legends = 0,
		complete = 0,
		sets = {},
		pieces = {},
	}
	local byName: { [string]: Set } = {}
	for _, p in list do
		local mask = state.found[p.id] or 0
		local piece: Piece = { id = p.id, slot = p.slot, set = p.set, rarities = {}, best = nil }
		for _, rarity in Loot.RARITIES do
			if bit32.btest(mask, BIT[rarity]) then
				piece.rarities[rarity] = true
				piece.best = rarity
			end
		end
		table.insert(out.pieces, piece)
		out.found += if piece.best then 1 else 0
		out.legends += if piece.rarities.lendario then 1 else 0

		local name = p.set
		if name then
			local set = byName[name]
			if not set then
				local new: Set = {
					id = name,
					have = 0,
					total = 0,
					missing = {},
					ready = false,
					claimed = state.paid[name] == true,
					xp = SET_XP,
				}
				set = new
				byName[name] = new
				table.insert(out.sets, new)
			end
			set.total += 1
			if piece.best then
				set.have += 1
			else
				table.insert(set.missing, p.id)
			end
		end
	end
	for _, set in out.sets do
		local full = set.have == set.total
		set.ready = full and not set.claimed
		out.complete += if full then 1 else 0
	end
	out.percent = if out.total > 0 then math.floor(out.found / out.total * 100) else 0
	return out
end

-- Recebe o prêmio de um conjunto completo: XP, uma vez só. nil: não está pronto.
function Collection.claim(state: State, id: unknown, catalog: { any }): number?
	for _, set in Collection.summary(state, catalog).sets do
		if set.id == id and set.ready then
			state.paid[set.id] = true
			return set.xp
		end
	end
	return nil
end

-- Aceita qualquer coisa e devolve um estado válido e novo. O que está na mochila
-- foi achado, então entra junto: serve para fichas de antes da coleção. Peça que
-- saiu do jogo continua anotada, para o caso de voltar.
function Collection.clean(raw: any, bag: Loot.Bag?): State
	local state = Collection.new()
	local from: any = if type(raw) == "table" then raw else {}
	if type(from.found) == "table" then
		for id, mask in from.found do
			if
				type(id) == "string"
				and #id <= 60
				and type(mask) == "number"
				and mask >= 1
				and mask <= ALL
				and mask % 1 == 0
			then
				state.found[id] = mask
			end
		end
	end
	if type(from.paid) == "table" then
		for id, paid in from.paid do
			if type(id) == "string" and #id <= 60 and paid == true then
				state.paid[id] = true
			end
		end
	end
	if bag then
		for _, item in bag.items do
			Collection.add(state, item.piece, item.rarity)
		end
	end
	return state
end

return Collection
