--!nocheck
-- Confere Titles.luau, Collection.luau e Loot.grant: lune run tests/titulos
local Collection = require("../src/shared/Collection")
local Loot = require("../src/shared/Loot")
local Missions = require("../src/shared/Missions")
local Outfits = require("../src/shared/Outfits")
local Titles = require("../src/shared/Titles")

local CATALOG = Loot.catalog(Outfits.PIECES, Outfits.SETS)
local JUNK = { 0 / 0, math.huge, -1, 0.5, "x", true, {}, { { 1 } }, function() end }
local function count(t)
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- Títulos -------------------------------------------------------------------
do
	local ids, names = {}, {}
	for _, one in Titles.LIST do
		assert(not ids[one.id] and not names[one.name], "título repetido")
		ids[one.id], names[one.name] = true, true
		assert(utf8.len(one.name) <= 22 and utf8.len(one.hint) <= 30, `texto longo: {one.name}`)
	end
	local facts = { records = {}, sets = 0, legends = 0 }
	local s = Titles.new()
	assert(#Titles.award(s, facts) == 0 and not Titles.name(s.shown))
	Titles.win(s)
	local new = Titles.award(s, facts)
	assert(#new == 1 and new[1] == "v1" and Titles.name(s.shown) == "Pé na Mata")
	assert(#Titles.award(s, facts) == 0, "deu o mesmo título 2 vezes")
	for _ = 1, 59 do
		Titles.win(s)
	end
	assert(#Titles.award(s, facts) == 4 and s.shown == "v1", "título novo trocou o escolhido")
	facts.records =
		{ ["1"] = { letter = "S" }, ["2"] = { letter = "SS" }, ["3"] = { letter = "A", time = 9 } }
	new = Titles.award(s, facts)
	assert(
		#new == 4 and table.find(new, "ss1") and table.find(new, "d3") and not table.find(new, "s3")
	)
	for _ = 1, 3 do
		Titles.faster(s)
	end
	facts.sets, facts.legends = 1, 2
	assert(#Titles.award(s, facts) == 3)
	-- o que foi ganho fica, mesmo que o motivo suma
	facts = { records = {}, sets = 0, legends = 0 }
	Titles.award(s, facts)
	assert(count(s.owned) == 12)
	for _, row in Titles.rows(s, facts) do
		assert(
			row.progress >= 0
				and row.progress <= row.goal
				and (not row.owned or row.progress == row.goal)
		)
	end
	assert(
		Titles.show(s, "ss1")
			and s.shown == "ss1"
			and not Titles.show(s, "d10")
			and s.shown == "ss1"
	)
	assert(Titles.show(s, nil) and s.shown == nil)

	for _, bad in JUNK do
		local clean = Titles.clean(bad, {})
		assert(clean.wins == 0 and next(clean.owned) == nil)
		clean = Titles.clean({ owned = bad, shown = bad, wins = bad, broken = bad }, {})
		assert(
			clean.wins == 0 and clean.broken == 0 and not clean.shown and next(clean.owned) == nil
		)
	end
	local clean = Titles.clean(
		{ owned = { v1 = true, sumiu = true, v5 = "sim" }, shown = "v5", wins = 2 },
		{ ["1"] = {}, ["2"] = {}, ["3"] = {} }
	)
	assert(clean.wins == 3 and count(clean.owned) == 1 and clean.shown == nil)
end

-- Coleção -------------------------------------------------------------------
do
	local s = Collection.new()
	assert(
		Collection.add(s, "guardia_elmo", "comum")
			and not Collection.add(s, "guardia_elmo", "comum")
	)
	assert(Collection.add(s, "guardia_elmo", "lendario"), "raridade nova da mesma peça conta")
	assert(not Collection.add(s, "guardia_elmo", "??"))
	local all = Collection.summary(s, CATALOG)
	assert(all.found == 1 and all.total == #CATALOG and all.legends == 1 and all.complete == 0)
	for _, piece in all.pieces do
		if piece.id == "guardia_elmo" then
			assert(piece.best == "lendario" and piece.rarities.comum and not piece.rarities.raro)
		else
			assert(piece.best == nil and next(piece.rarities) == nil)
		end
	end
	for _, piece in Outfits.SETS.guardia do
		assert(Collection.claim(s, "guardia", CATALOG) == nil, "pagou antes de completar")
		Collection.add(s, piece, "raro")
	end
	assert(Collection.summary(s, CATALOG).complete == 1)
	assert(Collection.claim(s, "guardia", CATALOG) == Collection.SET_XP)
	assert(Collection.claim(s, "guardia", CATALOG) == nil, "pagou 2 vezes")
	assert(Collection.summary(s, CATALOG).percent < 100)
	for _, piece in CATALOG do
		Collection.add(s, piece.id, "comum")
	end
	assert(Collection.summary(s, CATALOG).percent == 100)
	assert(Collection.summary(s, {}).percent == 0)

	for _, bad in JUNK do
		assert(next(Collection.clean(bad).found) == nil or type(bad) == "table")
		local clean =
			Collection.clean({ found = { a = bad, [1] = 3 }, paid = { a = bad, [2] = true } })
		assert(next(clean.found) == nil and (next(clean.paid) == nil or bad == true))
	end
	assert(Collection.clean({ found = { a = 16, b = 15 } }).found.a == nil)

	-- o que saiu da mochila continua na coleção; o que está nela entra
	local bag = Loot.newBag()
	Loot.chest(bag, CATALOG, 1, "S", 3)
	local clean = Collection.clean({ found = { antiga = 2 } }, bag)
	assert(clean.found.antiga == 2 and count(clean.found) >= 2)
end

-- Peça garantida ------------------------------------------------------------
do
	local bag = Loot.newBag()
	bag.pity = 5
	local piece = CATALOG[1]
	assert(Loot.grant(bag, piece, "??", 1) == nil and #bag.items == 0)
	local item = Loot.grant(bag, piece, "epico", 3)
	assert(item.piece == piece.id and item.rarity == "epico" and item.level == 3)
	assert(bag.pity == 5 and Loot.equip(bag, item.uid))
	-- mochila cheia: sai outra, nunca a que acabou de chegar nem a equipada
	for i = 1, Loot.CAP + 20 do
		local new = Loot.grant(bag, CATALOG[i % #CATALOG + 1], "comum", 1)
		assert(#bag.items <= Loot.CAP and bag.items[#bag.items].uid == new.uid)
	end
	assert(Loot.equip(bag, item.uid), "jogou fora a peça equipada")

	-- desafios que dão peça: existe, vale uma vez só, e a mochila nunca passa disso
	local pieces, given = {}, 0
	for _, one in CATALOG do
		pieces[one.id] = true
	end
	for _, def in Missions.NORMAL do
		if def.item then
			given += 1
			assert(
				pieces[def.item] and table.find(Loot.RARITIES, def.rarity),
				`peça errada em {def.id}`
			)
			assert(def.rarity ~= "lendario", "lendário só no baú")
		end
	end
	assert(given >= 3 and given <= 5)
	for _, def in Missions.REPEAT do
		assert(not def.item, "desafio repetível não pode dar peça")
	end
end
print("OK")
