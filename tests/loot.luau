--!nocheck
-- Confere Loot.luau e mostra as chances: lune run tests/loot [mochilas por rank]
local process = require("@lune/process")
local Loot = require("../src/shared/Loot")
local Outfits = require("../src/shared/Outfits")
local Progress = require("../src/shared/Progress")

local ARMOR = { "elmo", "peito", "calca", "luvas", "botas", "capa", "arma" }
local ORDER = { comum = 1, raro = 2, epico = 3, lendario = 4 }

local function setOf(name)
	local list = {}
	for _, slot in ARMOR do
		table.insert(list, { id = `{name}_{slot}`, slot = slot, set = name })
	end
	return list
end
local first, second = setOf("mata"), setOf("aco")
local pieces = {}
for _, list in { first, second } do
	table.move(list, 1, #list, #pieces + 1, pieces)
end
for _, slot in { "cabeca", "mascara", "costas" } do
	table.insert(pieces, { id = `solto_{slot}`, slot = slot })
end

local function has(bag, uid)
	for _, item in bag.items do
		if item.uid == uid then
			return true
		end
	end
	return false
end
local function same(a, b)
	return a.hp == b.hp and math.abs(a.power - b.power) < 1e-9 and a.mana == b.mana
end
local ZERO = { hp = 0, power = 0, mana = 0 }

-- Repetível: mesma mochila e mesma semente, mesmo resultado; lista vazia não quebra
do
	local a, b = Loot.newBag(), Loot.newBag()
	for seed = 1, 20 do
		local x, y = Loot.chest(a, pieces, 1, "B", seed), Loot.chest(b, pieces, 1, "B", seed)
		assert(#x == #y and #x >= 1 and #x <= 3)
		for i in x do
			assert(x[i].piece == y[i].piece and x[i].rarity == y[i].rarity, "sorteio não repetiu")
		end
	end
	assert(#Loot.chest(a, {}, 1, "S", 1) == 0)
	assert(#Loot.chest(a, { first[1] }, 1, "??", 1) == 1, "uma peça só e rank desconhecido")
end

-- Equipar e visual são separados
do
	local bag = Loot.newBag()
	for seed = 1, 40 do
		Loot.chest(bag, pieces, 1, "SS", seed)
	end
	local bySlot = {}
	for _, item in bag.items do
		bySlot[item.slot] = bySlot[item.slot] or {}
		table.insert(bySlot[item.slot], item)
	end
	local a = bySlot.peito[1]
	local b
	for _, item in bySlot.peito do
		if item.piece ~= a.piece then
			b = item
		end
	end
	assert(b, "teste precisa de dois peitos diferentes")

	assert(Loot.setLook(bag, "peito", b.uid) and same(Loot.stats(bag), ZERO), "visual deu atributo")
	assert(Loot.better(bag, a), "espaço vazio: qualquer peça é melhor")
	assert(Loot.equip(bag, a.uid) and same(Loot.stats(bag), a.stats), "equipar não somou")
	local gear, look = Loot.wear(bag)
	assert(gear.peito == a.piece and look.peito == b.piece, "as duas camadas se misturaram")
	assert(not Loot.better(bag, a), "a peça não é melhor que ela mesma")
	assert(not Loot.setLook(bag, "elmo", b.uid), "aceitou peito no lugar do elmo")
	assert(
		not Loot.equip(bag, 99999) and not Loot.setLook(bag, "peito", 99999),
		"uid que não existe"
	)
	assert(bag.look.peito == b.uid and same(Loot.stats(bag), a.stats))
	assert(Loot.setLook(bag, "peito", nil) and select(2, Loot.wear(bag)).peito == nil)
	Loot.equip(bag, b.uid)
	assert(same(Loot.stats(bag), b.stats), "trocar somou as duas peças")
end

-- Com o guarda-roupa de verdade: catálogo estável, veste e aparece no corpo
do
	local list = Loot.catalog(Outfits.PIECES, Outfits.SETS, "guardia")
	local total = 0
	for _ in Outfits.PIECES do
		total += 1
	end
	assert(#list == total and list[1].set == "guardia")
	for i, p in Loot.catalog(table.clone(Outfits.PIECES), Outfits.SETS, "guardia") do
		assert(p.id == list[i].id, "a ordem do catálogo mudou")
	end
	local set = {}
	for _, p in list do
		if p.set == "guardia" then
			table.insert(set, p)
		end
	end
	local bag, chests = Loot.newBag(), 0
	while Loot.missing(bag, set) > 0 do
		chests += 1
		assert(chests <= 7, "conjunto inicial demorou")
		for _, item in Loot.chest(bag, list, 1, "C", chests) do
			if Loot.better(bag, item) then
				Loot.equip(bag, item.uid)
			end
		end
	end
	local outfit = Outfits.new("lia")
	for slot, id in Loot.wear(bag) do
		outfit.gear[slot] = id
	end
	for slot, id in Outfits.resolve(outfit) do
		assert(id == outfit.gear[slot], "peça do baú não apareceu no corpo")
	end
	for _, item in bag.items do
		if string.sub(item.piece, 1, 9) == "aprendiz_" then
			Loot.setLook(bag, item.slot, item.uid)
			local _, look = Loot.wear(bag)
			outfit.look = look
			assert(Outfits.resolve(outfit)[item.slot] == item.piece, "visual não cobriu")
		end
	end
end

-- Mochila cheia: nunca passa do limite, nem perde o equipado, o visual, o que
-- acabou de cair ou a única cópia de uma peça
do
	local bag = Loot.newBag()
	local worn = Loot.chest(bag, pieces, 1, "F", 1)[1]
	local shown = Loot.chest(bag, pieces, 1, "F", 2)[1]
	Loot.equip(bag, worn.uid)
	Loot.setLook(bag, shown.slot, shown.uid)
	local owned = {}
	for seed = 3, 600 do
		local drops = Loot.chest(bag, pieces, 1 + seed // 30, "SS", seed)
		assert(#bag.items <= Loot.CAP, "mochila passou do limite")
		assert(has(bag, worn.uid) and has(bag, shown.uid), "perdeu peça em uso")
		for _, item in drops do
			assert(has(bag, item.uid), "peça nova sumiu")
			owned[item.piece] = true
		end
		local now = {}
		for _, item in bag.items do
			now[item.piece] = true
		end
		for id in owned do
			assert(now[id], `perdeu a única {id}`)
		end
	end
	assert(#bag.items == Loot.CAP)
	assert(Loot.missing(bag, first) == 0 and Loot.missing(bag, second) == 0)
end

-- Força das peças: raridade e nível sempre valem a pena, e o conjunto inicial
-- fica perto de 2 níveis de herói
do
	local seen = {}
	for seed = 1, 4000 do
		local mission = seed % 5 + 1
		for _, item in Loot.chest(Loot.newBag(), pieces, mission, "SS", seed) do
			assert(item.level == mission)
			seen[`{item.piece}/{item.rarity}/{mission}`] = item
		end
	end
	local hero, up = Progress.new(), Progress.new()
	up.level = 2
	local hpLevel = Progress.maxHp(up) - Progress.maxHp(hero)
	local powerLevel = Progress.power(up) - Progress.power(hero)
	for rarity, rank in ORDER do
		local line = `  conjunto {rarity}:`
		for _, mission in { 1, 5 } do
			local bag = Loot.newBag()
			for _, p in first do
				local item = seen[`{p.id}/{rarity}/{mission}`]
				table.insert(bag.items, item)
				item.uid = #bag.items
				Loot.equip(bag, item.uid)
				for other, higher in ORDER do
					local o = seen[`{p.id}/{other}/{mission}`]
					if higher > rank and o then
						assert(
							Loot.better(bag, o),
							`{other} não é melhor que {rarity} em {p.slot}`
						)
					end
				end
			end
			local s = Loot.stats(bag)
			local levels = (s.hp / hpLevel + s.power / powerLevel) / 2
			line ..= ` missão {mission} = +{s.hp} vida, +{math.round(s.power * 100)}% força, +{s.mana} mana (~{string.format(
				"%.1f",
				levels
			)} níveis);`
			if rarity == "comum" and mission == 1 then
				assert(math.abs(levels - 2) < 0.15, "conjunto inicial fora de 2 níveis")
			end
		end
		print(line)
	end
end

-- Falta quantas
do
	local bag, before = Loot.newBag(), 7
	assert(Loot.missing(bag, first) == 7)
	for seed = 1, 7 do
		Loot.chest(bag, pieces, 1, "F", seed)
		local now = math.min(Loot.missing(bag, first), Loot.missing(bag, second))
		assert(now < before or now == 0, "baú sem peça do conjunto inicial")
		before = now
	end
	assert(before == 0, "7 baús têm que fechar o primeiro conjunto")
end

-- Chances medidas, azar máximo e baús até fechar conjunto
local BAGS = tonumber(process.args[1]) or 3000
local previous = 0
-- 1 garantida + 2 extras com a chance de cada rank
local PER_CHEST = { F = 1.1, E = 1.16, D = 1.24, C = 1.4, B = 1.5, A = 1.64, S = 1.8, SS = 2 }
print(
	"rank  comum  raro  epico  lend.  peças/baú  baú c/ épico+ | 1º conjunto: média mín-máx | 2º: média  90% até"
)
for _, rank in { "F", "E", "D", "C", "B", "A", "S", "SS" } do
	local count, items, chests, rich = { 0, 0, 0, 0 }, 0, 0, 0
	local sum, low, high, later = 0, 99, 0, {}
	for n = 1, BAGS do
		local bag, dry, dryLegend, done, both = Loot.newBag(), 0, 0, nil, nil
		for k = 1, 60 do
			local best = 0
			local drops = Loot.chest(bag, pieces, 1, rank, n * 104729 + k * 31)
			local ids = {}
			for _, item in drops do
				assert(not ids[item.piece], "peça repetida no mesmo baú")
				ids[item.piece] = true
				local r = ORDER[item.rarity]
				best = math.max(best, r)
				count[r] += 1
				items += 1
			end
			chests += 1
			rich += if best >= 3 then 1 else 0
			dry = if best >= 3 then 0 else dry + 1
			dryLegend = if best == 4 then 0 else dryLegend + 1
			assert(dry < Loot.EPIC_EVERY, "azar de épico passou do limite")
			assert(dryLegend < Loot.LEGEND_AT, "azar de lendário passou do limite")
			assert(bag.pity == dryLegend)
			local a, b = Loot.missing(bag, first), Loot.missing(bag, second)
			if not done and math.min(a, b) == 0 then
				done = k
			end
			if not both and a + b == 0 then
				both = k
			end
		end
		sum += done
		low, high = math.min(low, done), math.max(high, done)
		table.insert(later, both or 61)
	end
	table.sort(later)
	local total2 = 0
	for _, k in later do
		total2 += k
	end
	assert(high <= 7, "primeiro conjunto demorou demais")
	assert(math.abs(items / chests - PER_CHEST[rank]) < 0.02, `{rank}: peças por baú viciadas`)
	local good = rich / chests -- baús com épico ou melhor
	assert(good > previous, "rank melhor tem que dar chance melhor")
	previous = good
	print(
		string.format(
			"%-4s %5.1f%% %5.1f%% %5.1f%% %5.1f%%   %.2f       %4.1f%%         | %.1f  %d-%d                   | %.1f   %d",
			rank,
			count[1] / items * 100,
			count[2] / items * 100,
			count[3] / items * 100,
			count[4] / items * 100,
			items / chests,
			good * 100,
			sum / BAGS,
			low,
			high,
			total2 / BAGS,
			later[math.ceil(BAGS * 0.9)]
		)
	)
end
print("tudo certo")
