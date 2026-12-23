--!nocheck
-- Mede o que dá para medir da diversão (papel 07; leitura em docs/DIVERSAO.md).
-- IA não se diverte: isto conta tempo, uso e prêmio, não opinião.
--   lune run tests/diversao [campanhas] [partidas por campanha]
-- Os jogadores são os mesmos de tests/sim.luau, lidos de lá na hora.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Config = require("../src/shared/Config")
local Dungeon = require("../src/shared/Dungeon")
local Loot = require("../src/shared/Loot")
local Missions = require("../src/shared/Missions")
local Outfits = require("../src/shared/Outfits")
local Progress = require("../src/shared/Progress")
local Rank = require("../src/shared/Rank")
local Stage = require("../src/shared/Stage")

local STEP = Config.STEP
local ROOMS = Dungeon.ROOMS
local CATALOG = Loot.catalog(Outfits.PIECES, Outfits.SETS, "guardia")

local human, play
do
	local source = fs.readFile("tests/sim.luau")
	local a = string.find(source, "local function gauss()", 1, true)
	local b = string.find(source, "local function ok(n)", 1, true)
	assert(a and b, "tests/sim.luau mudou de formato")
	local env = setmetatable(
		{ Config = Config, Dungeon = Dungeon, STEP = STEP, random = math.random },
		{ __index = getfenv(0) }
	)
	human, play = luau.load(
		string.sub(source, a, b - 1) .. "\nreturn human, play",
		{ debugName = "jogadores", environment = env, injectGlobals = true }
	)()
end

local function pct(list, p)
	if #list == 0 then
		return 0
	end
	table.sort(list)
	return list[math.max(1, math.ceil(#list * p))]
end

local NEWS = {} -- acontecimentos que quebram a mesmice na luta
for _, k in
	{
		"kill",
		"hurt",
		"perfect",
		"crit",
		"double",
		"grab",
		"skill",
		"area",
		"boss",
		"roar",
		"won",
		"lost",
	}
do
	NEWS[k] = true
end

-- Uma partida, medida passo a passo.
local function run(mission, save, bag, skill, seed, change)
	math.randomseed(seed)
	local d, p, r = Dungeon.new(mission, save, seed), human(skill), Rank.new()
	local plus, h = Loot.stats(bag), d.hero
	h.maxHp += plus.hp
	h.hp = h.maxHp
	h.power += plus.power
	h.mana = math.min(300, h.mana + plus.mana)
	local tally = Missions.newRun(mission)
	local m = {
		t = 0,
		share = {},
		gaps = {},
		gap = 0,
		damage = {},
		casts = {},
		levels = 0,
		rooms = {},
		calm = 0,
		low = 1,
		swings = {},
	}
	local banked, amount = 0, 0
	while not d.won and not d.lost do
		local frozen = d.freeze > 0
		local input = play(p, d)
		if change then
			change(input, d)
		end
		Dungeon.step(d, input, STEP)
		m.t += STEP
		m.gap += STEP
		m.rooms[d.area] = (m.rooms[d.area] or 0) + STEP
		assert(m.t < 900, "fase travou")
		for _, e in d.events do
			Rank.event(r, e.kind, e.tag, h.combo)
			Missions.event(tally, e.kind, e.tag)
			if e.kind == "hit" then
				amount = e.amount
			elseif e.kind == "impact" then
				m.damage[e.tag] = (m.damage[e.tag] or 0) + amount
			elseif e.kind == "skill" then
				m.casts[`s{e.amount}`] = (m.casts[`s{e.amount}`] or 0) + 1
			elseif
				e.kind == "crit"
				or e.kind == "double"
				or e.kind == "grab"
				or e.kind == "perfect"
			then
				m.casts[e.kind] = (m.casts[e.kind] or 0) + 1
			end
			if NEWS[e.kind] then
				table.insert(m.gaps, m.gap)
				m.gap = 0
			end
		end
		table.clear(d.events)
		if not frozen then
			Rank.update(r, STEP, not d.open and Dungeon.living(d) > 0)
		end

		local near = 1e9
		for _, mob in d.mobs do
			if mob.state ~= "dead" and mob.state ~= "spawn" then
				near = math.min(near, math.abs(mob.x - h.x))
			end
		end
		local what
		if frozen then
			what = "pausa (especial, impacto)"
		elseif h.state == "attack" then
			what = "atacando"
		elseif h.state == "dead" then
			what = "caída"
		elseif h.state == "hurt" then
			what = "apanhando"
		elseif h.state == "dash" or h.air then
			what = "desviando ou no ar"
		elseif near > 32 then
			what = "sem alvo ao alcance"
		elseif h.moving then
			what = "se posicionando"
		else
			what = "parada"
		end
		m.share[what] = (m.share[what] or 0) + STEP
		if h.state ~= "dead" and h.lives == 1 then
			m.low = math.min(m.low, h.hp / h.maxHp)
		end
		if d.xp > banked then
			local before = h.maxHp
			local ups = Progress.gain(save, d.xp - banked)
			if ups > 0 then
				m.levels += ups
				table.insert(m.gaps, m.gap)
				m.gap = 0
				h.maxHp, h.power = Progress.maxHp(save) + plus.hp, Progress.power(save) + plus.power
				if h.state ~= "dead" then
					h.hp = math.min(h.maxHp, h.hp + (h.maxHp - before) + math.floor(h.maxHp * 0.3))
				end
			end
			banked = d.xp
		end
	end
	tally.won, tally.time, tally.letter, tally.maxCombo = d.won, d.time, Rank.letter(r), h.maxCombo
	m.d, m.letter, m.run = d, tally.letter, tally
	for _, mob in d.mobs do
		if mob.kind == "chefe" and not d.won then
			m.bossLeft = mob.hp / mob.maxHp
		end
	end
	return m
end

local args = require("@lune/process").args
local C, K = tonumber(args[1] or "") or 4, tonumber(args[2] or "") or 8

for _, who in { { "só aperta botão", 0 }, { "comum", 0.5 }, { "bom", 0.9 } } do
	local share, total, gaps, long = {}, 0, {}, {}
	local damage, dealt, casts, runs = {}, 0, {}, 0
	local ends, lossBoss, lives, tight = {}, {}, {}, 0
	local wins, times, rooms = 0, {}, {}
	local per = {}
	for k = 1, K do
		per[k] =
			{ new = 0, better = 0, level = 0, done = 0, any = 0, set = 0, mission = 0, win = 0 }
	end
	for c = 1, C do
		local save, bag, state, mission, seen, set =
			Progress.new(), Loot.newBag(), Missions.new(), 1, {}, false
		for k = 1, K do
			local seed = c * 7919 + k * 101
			local m = run(mission, save, bag, who[2], seed)
			local d, line = m.d, per[k]
			runs += 1
			total += m.t
			for key, v in m.share do
				share[key] = (share[key] or 0) + v
			end
			for _, g in m.gaps do
				table.insert(gaps, g)
			end
			table.insert(long, pct(m.gaps, 1))
			for key, v in m.damage do
				damage[key] = (damage[key] or 0) + v
				dealt += v
			end
			for key, v in m.casts do
				casts[key] = (casts[key] or 0) + v
			end
			for room, v in m.rooms do
				rooms[room] = (rooms[room] or 0) + v
			end
			line.mission += mission / C
			line.level += m.levels / C
			local done = Missions.report(state, m.run)
			for _, x in done do
				Progress.gain(save, Missions.claim(state, x.id).xp)
			end
			line.done += #done / C
			local fresh, better = 0, 0
			if d.won then
				wins += 1
				line.win += 1 / C
				table.insert(times, m.t)
				lives[d.hero.lives] = (lives[d.hero.lives] or 0) + 1
				if d.hero.lives == 1 then
					tight += 1
				end
				for _, item in Loot.chest(bag, CATALOG, mission, m.letter, seed) do
					if not seen[item.piece] then
						seen[item.piece] = true
						fresh += 1
					end
					if Loot.better(bag, item) then
						better += 1
						Loot.equip(bag, item.uid)
					end
				end
				mission += 1
			else
				ends[d.area] = (ends[d.area] or 0) + 1
				if m.bossLeft then
					table.insert(lossBoss, m.bossLeft)
				end
			end
			local owned = 0
			for id in seen do
				owned += if string.find(id, "guardia_", 1, true) then 1 else 0
			end
			set = set or owned == 7
			line.set += if set then 1 / C else 0
			line.new += fresh / C
			line.better += better / C
			line.any += if fresh + better + #done > 0 then 1 / C else 0
		end
	end
	print(
		string.format(
			"\n== %s: %d partidas, vence %.0f%%, vitória mediana %.0f s ==",
			who[1],
			runs,
			wins / runs * 100,
			pct(times, 0.5)
		)
	)
	local list = {}
	for key, v in share do
		table.insert(list, { key, v / total * 100 })
	end
	table.sort(list, function(a, b)
		return a[2] > b[2]
	end)
	for i, x in list do
		list[i] = string.format("%s %.0f%%", x[1], x[2])
	end
	print("tempo: " .. table.concat(list, " · "))
	print(
		string.format(
			"sem acontecimento: mediana %.1f s, p90 %.1f s, p99 %.1f s; maior de cada partida, mediana %.1f s",
			pct(gaps, 0.5),
			pct(gaps, 0.9),
			pct(gaps, 0.99),
			pct(long, 0.5)
		)
	)
	list = {}
	for key, v in damage do
		table.insert(list, { key, v / dealt * 100 })
	end
	table.sort(list, function(a, b)
		return a[2] > b[2]
	end)
	for i, x in list do
		list[i] = string.format("%s %.0f%%", x[1], x[2])
	end
	print("dano por golpe: " .. table.concat(list, " · "))
	list = {}
	for _, key in { "s1", "s2", "s3", "crit", "double", "grab", "perfect" } do
		table.insert(list, string.format("%s %.1f", key, (casts[key] or 0) / runs))
	end
	print("usos por partida: " .. table.concat(list, " · "))
	list = {}
	for room = 1, ROOMS do
		table.insert(list, string.format("%d: %.0f s", room, (rooms[room] or 0) / runs))
	end
	print("tempo por sala: " .. table.concat(list, " · "))
	list = {}
	for room = 1, ROOMS do
		table.insert(list, `{room}: {ends[room] or 0}`)
	end
	print("derrotas por sala: " .. table.concat(list, " · "))
	print(
		string.format(
			"derrotas no chefe: vida que faltava, mediana %.0f%%; com menos de 25%%: %d de %d",
			pct(lossBoss, 0.5) * 100,
			(function()
				local n = 0
				for _, v in lossBoss do
					n += if v < 0.25 then 1 else 0
				end
				return n
			end)(),
			#lossBoss
		)
	)
	print(
		string.format(
			"vitórias com 3, 2 e 1 vida: %d, %d, %d",
			lives[3] or 0,
			lives[2] or 0,
			lives[1] or 0
		)
	)
	print(
		"partida  dific.  venceu  níveis  peça nova  peça melhor  desafios  com algum prêmio novo  conjunto fechado"
	)
	for k, x in per do
		print(
			string.format(
				"%7d %7.1f %6.0f%% %7.1f %10.1f %12.1f %9.1f %21.0f%% %16.0f%%",
				k,
				x.mission,
				x.win * 100,
				x.level,
				x.new,
				x.better,
				x.done,
				x.any * 100,
				x.set * 100
			)
		)
	end
end

-- Quanto rende cada jeito de jogar, sem depender das escolhas do robô: alvos com
-- vida infinita, parados, e a Lia sem apanhar.
print("\n== rendimento por jeito de jogar (força 1, alvos parados) ==")
local function bench(targets, seconds, act, mana)
	local d = Dungeon.new(1, Progress.new(), 9)
	Dungeon.step(d, Dungeon.noInput(), STEP)
	table.clear(d.mobs)
	d.events = {}
	d.started = true
	local proto = Dungeon.new(1, Progress.new(), 9)
	Dungeon.step(proto, Dungeon.noInput(), STEP)
	local base = proto.mobs[1]
	for i = 1, targets do
		local mob = table.clone(base)
		mob.id, mob.kind = 9000 + i, "cogumelo"
		table.insert(d.mobs, mob)
	end
	local h, sum, casts, t = d.hero, 0, 0, 0
	h.x, h.mana = 30, mana or 0
	local st = {}
	while t < seconds do
		for i, mob in d.mobs do
			mob.x, mob.y, mob.vx, mob.vy, mob.air = 38 + (i - 1) * 2.5, 0, 0, 0, false
			mob.state, mob.t, mob.dur, mob.hp, mob.maxHp = "rest", 0, 9, 1e9, 1e9
			mob.armor, mob.juggle = 0, 0
		end
		h.inv, h.hp = 1, h.maxHp
		h.x = 30 -- sem isto o recuo dos golpes a leva para fora do alcance
		if not mana then
			h.mana = 0
		end
		local inp = Dungeon.noInput()
		act(inp, d, st)
		Dungeon.step(d, inp, STEP)
		t += STEP
		for _, e in d.events do
			if e.kind == "hit" then
				sum += e.amount
			elseif e.kind == "skill" then
				casts += 1
			end
		end
		table.clear(d.events)
	end
	return sum, t, casts
end
local function tap(inp, st, period)
	st.n = (st.n or 0) + 1
	inp.attack = st.n % period == 0
end
-- corre para longe no meio do combo e ataca: crítico
local function dashShot(after)
	return function(inp, d, st)
		local h = d.hero
		tap(inp, st, 8)
		if h.state == "dash" then
			inp.attack, inp.x = h.t > 0.1, -1
		elseif h.atk == after and h.tick > 0 and h.dashCd <= 0 then
			inp.attack, inp.dash, inp.x = false, true, -1
		end
	end
end
local WAYS = {
	{
		"atirar no chão, 7 toques por segundo",
		function(inp, _, st)
			tap(inp, st, 8)
		end,
	},
	{
		"atirar no chão, 4 toques por segundo",
		function(inp, _, st)
			tap(inp, st, 15)
		end,
	},
	{
		"3 tiros por pulo, sem parar",
		function(inp, d, st)
			tap(inp, st, 8)
			inp.jump = not d.hero.air
			inp.attack = inp.attack and d.hero.air
		end,
	},
	{ "crítico depois do 1º tiro", dashShot("g1") },
	{ "crítico depois do 3º tiro", dashShot("g3") },
	{ "ataque duplo depois do 5º", dashShot("g5") },
}
for _, way in WAYS do
	local one, t = bench(1, 60, way[2])
	local three = bench(3, 60, way[2])
	print(way[1] .. string.format(": dano/s em 1 alvo %.0f, em 3 alvos %.0f", one / t, three / t))
end
for bars = 1, 3 do
	local line = `especial de {bars} barra(s): dano por barra em`
	for _, targets in { 1, 3, 5 } do
		local sum = bench(targets, 4, function(inp, _, st)
			st.n = (st.n or 0) + 1
			inp.skill = if st.n == 5 then bars else 0
		end, bars * 100)
		line ..= string.format(" %d alvo(s) %.0f;", targets, sum / bars)
	end
	print(line)
end

-- Vale guardar mana? O mesmo jogador comum, só mudando qual especial usa.
print("\n== mesmo jogador comum, dificuldades 1 a 4, trocando só o especial que usa ==")
for _, policy in { "nenhum", 1, 2, 3, "3 no bando, 1 no chefe" } do
	local won, secs, hurts, lost, count = 0, 0, 0, 0, 0
	for i = 1, C * 8 do
		local mission = (i - 1) % 4 + 1
		local save = Progress.new()
		save.level = 1 + (mission - 1) * 3
		local m = run(mission, save, Loot.newBag(), 0.5, i * 613, function(inp, d)
			local bars = math.floor(d.hero.mana / Config.BAR)
			local want = if type(policy) == "number"
				then policy
				elseif policy == "nenhum" then 9
				elseif d.area == ROOMS then 1
				else 3
			inp.skill = if bars >= want and inp.attack then want else 0
		end)
		count += 1
		won += if m.d.won then 1 else 0
		secs += m.t
		hurts += m.d.hero.hurts
		lost += Config.LIVES - m.d.hero.lives
	end
	print(
		string.format(
			"%s: vence %.0f%%, %.0f s, %.1f golpes levados, %.1f vidas perdidas",
			policy,
			won / count * 100,
			secs / count,
			hurts / count,
			lost / count
		)
	)
end

-- Quanto uma partida é igual à outra
local waves, spawns, kinds = 0, 0, {}
for _, room in Stage.rooms do
	for _, wave in room.waves do
		waves += 1
		for _, one in wave do
			spawns += 1
			kinds[one.kind] = (kinds[one.kind] or 0) + 1
		end
	end
end
local text = {}
for kind, count in kinds do
	table.insert(text, `{kind} {count}`)
end
table.sort(text)
print(
	`\nmapa: {ROOMS} salas, {waves} ondas fixas, {spawns} monstros fixos ({table.concat(text, ", ")}); reforço por onda: dificuldade - 1, até 4`
)
print("OK")
