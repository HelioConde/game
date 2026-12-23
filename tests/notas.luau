--!nocheck
-- Qual especial do Eco vale mais em cada situação? Para o jogo do jogador bom em
-- vários momentos, copia a masmorra (ela é determinística) e joga os próximos
-- segundos quatro vezes: sem especial, com Refrão, Vai e Volta e Coro. O ganho é
-- a vida tirada a mais, por barra gasta.
--   lune run tests/notas [partidas] [segundos olhados]
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Config = require("../src/shared/Config")
local Dungeon = require("../src/shared/Dungeon")
local Progress = require("../src/shared/Progress")

local STEP = Config.STEP
local args = require("@lune/process").args
local N, AHEAD = tonumber(args[1] or "") or 12, tonumber(args[2] or "") or 3.5

-- os jogadores são os mesmos de tests/sim.luau
local human, play
do
	local source = fs.readFile("tests/sim.luau")
	local a = string.find(source, "local function gauss()", 1, true)
	local b = string.find(source, "local function ok(n)", 1, true)
	local env = setmetatable(
		{ Config = Config, Dungeon = Dungeon, STEP = STEP, random = math.random },
		{ __index = getfenv(0) }
	)
	human, play = luau.load(
		string.sub(source, a, b - 1) .. "\nreturn human, play",
		{ debugName = "jogadores", environment = env, injectGlobals = true }
	)()
end

local function clone(v)
	if type(v) ~= "table" then
		return v
	end
	local new = {}
	for k, x in v do
		new[k] = if k == "platforms" then x elseif k == "events" then {} else clone(x)
	end
	return new
end

local function life(d)
	local total = 0
	for _, m in d.mobs do
		if m.state ~= "dead" then
			total += m.hp
		end
	end
	return total
end

-- Vida tirada nos próximos segundos se ela usar `level` agora e só atirar depois.
local function value(d, level)
	local c = clone(d)
	c.hero.mana = 300
	c.hero.bufS, c.hero.bufA = 0, 0
	local before, wave, room = life(c), c.wave, c.area
	for i = 1, math.floor(AHEAD / STEP) do
		local inp, near = Dungeon.noInput(), nil
		for _, m in c.mobs do
			if
				m.state ~= "dead"
				and (not near or math.abs(m.x - c.hero.x) < math.abs(near.x - c.hero.x))
			then
				near = m
			end
		end
		c.hero.inv = 1 -- mede o golpe, não a esquiva
		inp.skill = if i == 1 then level else 0
		inp.attack = i > 1 and i % 10 == 0
		inp.x = if near then math.sign(near.x - c.hero.x) * 0.01 else 0
		Dungeon.step(c, inp, STEP)
		table.clear(c.events)
		if c.wave ~= wave or c.area ~= room or c.won then
			return before -- limpou tudo: vale o que havia
		end
	end
	return before - life(c)
end

local NAMES = { "Refrão", "Vai e Volta", "Coro" }
local groups, order =
	{}, { "chefe sozinho", "chefe e ajudantes", "1 monstro", "2 ou 3", "4 ou mais" }
for _, name in order do
	groups[name] = { n = 0, best = { 0, 0, 0 }, gain = { 0, 0, 0 }, used = { 0, 0, 0 } }
end
for n = 1, N do
	math.randomseed(n * 71)
	local mission = (n - 1) % 4 + 1
	local save = Progress.new()
	save.level = 1 + (mission - 1) * 3
	local d, p, t = Dungeon.new(mission, save, n * 7919), human(0.9), 0
	while not d.won and not d.lost and t < 600 do
		t += 1
		local function group()
			local count, boss = 0, false
			for _, m in d.mobs do
				if
					m.state ~= "dead"
					and m.state ~= "spawn"
					and math.abs(m.x - d.hero.x) < Config.NOTES.SIGHT
				then
					count += 1
					boss = boss or m.kind == "chefe"
				end
			end
			return if count == 0
				then nil
				elseif boss then (if count == 1 then order[1] else order[2])
				elseif count == 1 then order[3]
				elseif count <= 3 then order[4]
				else order[5]
		end
		for i = 1, 60 do
			-- olha só quando ela poderia mesmo soltar: livre e com alguma nota no ar
			if i % 30 == 0 and d.hero.state == "idle" and d.freeze <= 0 then
				local name, marks = group(), 0
				for _, m in d.mobs do
					marks += m.notes
				end
				if name and marks > 0 then
					local g, none = groups[name], value(d, 0)
					local top, best = 0, nil
					for level = 1, 3 do
						local gain = (value(d, level) - none) / level
						g.gain[level] += gain
						if gain > top then
							top, best = gain, level
						end
					end
					g.n += 1
					if best then
						g.best[best] += 1
					end
				end
			end
			Dungeon.step(d, play(p, d), STEP)
			for _, e in d.events do
				if e.kind == "skill" then
					local name = group()
					if name then
						groups[name].used[e.amount] += 1
					end
				end
			end
			table.clear(d.events)
		end
	end
end

print("Melhor por barra em cada momento | ganho médio por barra | o que o jogador bom usou")
local all, times = { 0, 0, 0 }, 0
for _, name in order do
	local g = groups[name]
	local a, b, c = {}, {}, {}
	for i = 1, 3 do
		a[i] = string.format("%s %.0f%%", NAMES[i], g.best[i] / math.max(1, g.n) * 100)
		b[i] = string.format("%.0f", g.gain[i] / math.max(1, g.n))
		c[i] = tostring(g.used[i])
		all[i] += g.best[i]
	end
	times += g.n
	print(
		`{name} ({g.n} momentos): {table.concat(a, ", ")} | {table.concat(b, " / ")} | {table.concat(
			c,
			" / "
		)}`
	)
end
for i = 1, 3 do
	local share = all[i] / times
	print(string.format("%s é a melhor em %.0f%% dos momentos", NAMES[i], share * 100))
	if N >= 12 then
		assert(share > 0.1 and share < 0.65, `{NAMES[i]} está fraca ou forte demais`)
	end
end
print("OK")
