--!strict
-- Baú do chefe e mochila. Só regras: não usa nada do Roblox nem desenha nada.
-- Tudo aqui se ganha jogando; não existe sorteio pago.
--
-- Equipado dá atributo. Visual (look) só muda a aparência, por cima do equipado.
-- As peças que existem vêm de fora (Outfits.luau), como parâmetro.

export type Stats = { hp: number, power: number, mana: number }
export type Item = {
	uid: number,
	piece: string, -- id da peça
	slot: string,
	rarity: string, -- comum | raro | epico | lendario
	level: number, -- missão em que caiu
	stats: Stats,
}
export type Bag = {
	items: { Item },
	equipped: { [string]: number }, -- espaço -> uid
	look: { [string]: number }, -- espaço -> uid
	nextUid: number,
	pity: number, -- baús abertos desde o último lendário
}
-- `set` junta as peças de um conjunto; acessório solto fica sem.
export type Piece = { id: string, slot: string, set: string? }

local Loot = {
	CAP = 60, -- lugares na mochila
	EPIC_EVERY = 8, -- no pior azar, um épico ou melhor a cada tantos baús
	LEGEND_AT = 30, -- no pior azar, um lendário neste baú
	RARITIES = { "comum", "raro", "epico", "lendario" },
}

-- Chance de cada raridade (%) e chance de cada uma das 2 peças extras, por rank.
local ODDS: { [string]: { number } } = {
	F = { 74, 21, 4.5, 0.5 },
	E = { 72, 22, 5.2, 0.8 },
	D = { 70, 23, 6, 1 },
	C = { 66, 25, 7.5, 1.5 },
	B = { 61, 27, 10, 2 },
	A = { 55, 30, 12, 3 },
	S = { 48, 33, 15, 4 },
	SS = { 40, 36, 18, 6 },
}
local EXTRA: { [string]: number } = {
	F = 0.05,
	E = 0.08,
	D = 0.12,
	C = 0.2,
	B = 0.25,
	A = 0.32,
	S = 0.4,
	SS = 0.5,
}
local WANTED = 0.35 -- fora da garantia, chance de vir peça que falta no conjunto

-- Atributos de uma peça comum de nível 1. As 7 de armadura somam 24 de vida e
-- 0,2 de força: o mesmo que subir 2 níveis em Progress.luau.
local BASE: { [string]: Stats } = {
	elmo = { hp = 5, power = 0, mana = 0 },
	peito = { hp = 8, power = 0, mana = 0 },
	calca = { hp = 6, power = 0, mana = 0 },
	luvas = { hp = 0, power = 0.05, mana = 0 },
	botas = { hp = 3, power = 0, mana = 5 },
	capa = { hp = 2, power = 0.03, mana = 5 },
	arma = { hp = 0, power = 0.12, mana = 0 },
	cabeca = { hp = 3, power = 0, mana = 0 },
	mascara = { hp = 0, power = 0.01, mana = 0 },
	costas = { hp = 0, power = 0, mana = 4 },
}
local OTHER: Stats = { hp = 2, power = 0, mana = 0 } -- espaço que ainda não existe aqui
local RARITY = { 1, 1.3, 1.65, 2 }
local PER_LEVEL = 0.15 -- cada missão a mais

-- a * b em 32 bits, sem perder os dígitos de baixo
local function mul(a: number, b: number): number
	local high = (math.floor(a / 65536) * b) % 65536
	return (high * 65536 + (a % 65536) * b) % 4294967296
end

-- Sorteio de 0 a 1 (mulberry32). Uma conta mais simples fazia sementes vizinhas
-- darem baús parecidos, e as chances reais saíam diferentes das tabelas.
local function roller(seed: number, salt: number): () -> number
	local state = (math.floor(math.abs(seed)) + salt * 2654435761) % 4294967296
	return function()
		state = (state + 1831565813) % 4294967296
		local t = mul(bit32.bxor(state, bit32.rshift(state, 15)), bit32.bor(state, 1))
		local more = mul(bit32.bxor(t, bit32.rshift(t, 7)), bit32.bor(t, 61))
		t = bit32.bxor(t, (t + more) % 4294967296)
		return bit32.bxor(t, bit32.rshift(t, 14)) / 4294967296
	end
end

local function find(bag: Bag, uid: number?): Item?
	for _, item in bag.items do
		if item.uid == uid then
			return item
		end
	end
	return nil
end

local function makeStats(slot: string, rarity: number, level: number): Stats
	local base = BASE[slot] or OTHER
	local k = RARITY[rarity] * (1 + PER_LEVEL * (level - 1))
	return {
		hp = math.round(base.hp * k),
		power = math.round(base.power * k * 1000) / 1000,
		mana = math.round(base.mana * k),
	}
end

-- Quanto a peça vale, medido em "níveis de herói".
local function worth(item: Item): number
	return item.stats.hp / 12 + item.stats.power / 0.1 + item.stats.mana / 50
end

-- Peça que falta no conjunto mais adiantado; sem conjunto, qualquer peça nova.
-- O segundo valor diz se algum conjunto já foi completado.
local function wantedPieces(bag: Bag, pieces: { Piece }): ({ Piece }, boolean)
	local owned: { [string]: boolean } = {}
	for _, item in bag.items do
		owned[item.piece] = true
	end
	local lacking: { [string]: { Piece } } = {}
	local have: { [string]: number } = {}
	local order: { string } = {}
	local new: { Piece } = {}
	for _, p in pieces do
		local set = p.set
		if set and not lacking[set] then
			lacking[set], have[set] = {}, 0
			table.insert(order, set)
		end
		if owned[p.id] then
			if set then
				have[set] += 1
			end
		else
			table.insert(new, p)
			if set then
				table.insert(lacking[set], p)
			end
		end
	end
	local best: string?, complete = nil, false
	for _, set in order do
		if #lacking[set] == 0 then
			complete = true
		elseif not best or have[set] > have[best] then
			best = set
		end
	end
	if best then
		return lacking[best], complete
	end
	return new, complete
end

-- Mochila cheia: sai primeiro a peça repetida mais fraca, depois a mais fraca de
-- todas (empate: a mais velha). Nunca sai o que está equipado, no visual ou
-- acabou de cair.
local function trim(bag: Bag, firstNew: number)
	while #bag.items > Loot.CAP do
		local keep: { [number]: boolean } = {}
		for _, uid in bag.equipped do
			keep[uid] = true
		end
		for _, uid in bag.look do
			keep[uid] = true
		end
		local copies: { [string]: number } = {}
		for _, item in bag.items do
			copies[item.piece] = (copies[item.piece] or 0) + 1
		end
		local out: number?, outScore = nil, math.huge
		for i, item in bag.items do
			if not keep[item.uid] and item.uid < firstNew then
				local score = worth(item) + (if copies[item.piece] > 1 then 0 else 1e6)
				if score < outScore then
					out, outScore = i, score
				end
			end
		end
		if not out then
			return
		end
		table.remove(bag.items, out)
	end
end

function Loot.newBag(): Bag
	return { items = {}, equipped = {}, look = {}, nextUid = 1, pity = 0 }
end

-- Lista de peças para o baú, a partir de Outfits.PIECES e Outfits.SETS.
-- `first` é o conjunto que o jogador deve fechar primeiro. A ordem é sempre a
-- mesma, para a mesma semente dar o mesmo baú.
function Loot.catalog(
	pieces: { [string]: any },
	sets: { [string]: { [string]: string } }, -- conjunto -> espaço -> id
	first: string?
): { Piece }
	local owner: { [string]: string } = {}
	for name, ids in sets do
		for _, id in ids do
			owner[id] = name
		end
	end
	local out: { Piece } = {}
	for id, piece in pieces do
		table.insert(out, { id = id, slot = piece.slot, set = owner[id] })
	end
	local function order(p: Piece): string
		return (if p.set == first then "0" elseif p.set then "1" .. p.set else "2") .. "/" .. p.id
	end
	table.sort(out, function(a, b)
		return order(a) < order(b)
	end)
	return out
end

-- Abre o baú do chefe: põe na mochila e devolve o que caiu (1 a 3 peças).
-- A mesma mochila com a mesma semente dá sempre o mesmo resultado.
-- catalog é uma lista de Piece; é `any` porque o Luau recusa listas cujas peças
-- têm campos a mais (cores, blocos), e Outfits.luau tem.
function Loot.chest(
	bag: Bag,
	catalog: { any },
	mission: number,
	rankLetter: string,
	seed: number
): { Item }
	local pieces: { Piece } = catalog
	local drops: { Item } = {}
	if #pieces == 0 then
		return drops
	end
	local roll = roller(seed, bag.nextUid)

	local odds = ODDS[rankLetter] or ODDS.F
	local extra = EXTRA[rankLetter] or EXTRA.F
	local count = 1
	for _ = 1, 2 do
		if roll() < extra then
			count += 1
		end
	end

	local firstNew = bag.nextUid
	local level = math.max(1, math.floor(mission))
	local opened = bag.pity + 1
	local floor = if opened >= Loot.LEGEND_AT
		then 4
		elseif opened % Loot.EPIC_EVERY == 0 then 3
		else 1
	local legend = false

	for n = 1, count do
		-- raridade: a garantia vale para a primeira peça
		local lowest = if n == 1 then floor else 1
		local total = 0
		for r = lowest, 4 do
			total += odds[r]
		end
		local pick, rarity = roll() * total, 4
		for r = lowest, 4 do
			pick -= odds[r]
			if pick < 0 then
				rarity = r
				break
			end
		end
		legend = legend or rarity == 4

		-- peça: até fechar o primeiro conjunto, a primeira do baú sempre serve
		local wanted, complete = wantedPieces(bag, pieces)
		local sure = n == 1 and not complete
		local from = pieces
		local lucky = roll() < WANTED
		if #wanted > 0 and (sure or lucky) then
			from = wanted
		end
		local options: { Piece } = {}
		for _, p in from do
			local repeated = false
			for _, d in drops do
				repeated = repeated or d.piece == p.id
			end
			if not repeated then
				table.insert(options, p)
			end
		end
		if #options == 0 then
			break
		end
		local p = options[math.min(#options, math.floor(roll() * #options) + 1)]
		local item: Item = {
			uid = bag.nextUid,
			piece = p.id,
			slot = p.slot,
			rarity = Loot.RARITIES[rarity],
			level = level,
			stats = makeStats(p.slot, rarity, level),
		}
		bag.nextUid += 1
		table.insert(bag.items, item)
		table.insert(drops, item)
	end

	bag.pity = if legend then 0 else opened
	trim(bag, firstNew)
	return drops
end

-- Põe na mochila uma peça certa e conhecida, como prêmio de desafio. Não mexe na
-- garantia do baú. nil: raridade que não existe.
function Loot.grant(bag: Bag, piece: Piece, rarity: string, mission: number): Item?
	local rank = table.find(Loot.RARITIES, rarity)
	if not rank then
		return nil
	end
	local level = math.max(1, math.floor(mission))
	local item: Item = {
		uid = bag.nextUid,
		piece = piece.id,
		slot = piece.slot,
		rarity = rarity,
		level = level,
		stats = makeStats(piece.slot, rank, level),
	}
	bag.nextUid += 1
	table.insert(bag.items, item)
	trim(bag, item.uid)
	return item
end

-- Devolve false se a peça não está na mochila.
function Loot.equip(bag: Bag, uid: number): boolean
	local item = find(bag, uid)
	if not item then
		return false
	end
	bag.equipped[item.slot] = uid
	return true
end

-- uid nil tira o visual e volta a mostrar o que está equipado.
function Loot.setLook(bag: Bag, slot: string, uid: number?): boolean
	if uid == nil then
		bag.look[slot] = nil
		return true
	end
	local item = find(bag, uid)
	if not item or item.slot ~= slot then
		return false
	end
	bag.look[slot] = uid
	return true
end

-- Soma só do que está equipado. power soma em Progress.power; mana é a mais no
-- começo da fase.
function Loot.stats(bag: Bag): Stats
	local total: Stats = { hp = 0, power = 0, mana = 0 }
	for _, uid in bag.equipped do
		local item = find(bag, uid)
		if item then
			total.hp += item.stats.hp
			total.power += item.stats.power
			total.mana += item.stats.mana
		end
	end
	total.power = math.round(total.power * 1000) / 1000
	return total
end

-- Mochila -> roupa de Outfits.luau (espaço -> id da peça):
--   outfit.gear, outfit.look = Loot.wear(bag)
function Loot.wear(bag: Bag): ({ [string]: string }, { [string]: string })
	local function ids(layer: { [string]: number }): { [string]: string }
		local out: { [string]: string } = {}
		for slot, uid in layer do
			local item = find(bag, uid)
			if item then
				out[slot] = item.piece
			end
		end
		return out
	end
	return ids(bag.equipped), ids(bag.look)
end

-- É melhor do que o que está equipado no mesmo espaço?
function Loot.better(bag: Bag, item: Item): boolean
	local current = find(bag, bag.equipped[item.slot])
	return current == nil or worth(item) > worth(current) + 1e-6
end

-- Quantas peças deste conjunto faltam, para "falta 1 peça".
function Loot.missing(bag: Bag, setPieces: { any }): number
	local list: { Piece } = setPieces
	local n = 0
	for _, p in list do
		local owned = false
		for _, item in bag.items do
			owned = owned or item.piece == p.id
		end
		if not owned then
			n += 1
		end
	end
	return n
end

return Loot
