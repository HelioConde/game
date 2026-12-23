--!nocheck
-- Quanto trabalho o jogo dá ao aparelho, cena por cena, e se cabe no orçamento de
-- docs/DESEMPENHO.md. Usa o Roblox e a pessoa de mentira de tests/jogo.
--
--   lune run tests/desempenho            todas as cenas
--   lune run tests/desempenho chefe      uma cena
--   lune run tests/desempenho chefe quem    e de qual módulo vem cada conta
--
-- NÃO mede quadros por segundo: isso só num celular de verdade.
local R = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local Pessoa = require("./jogo/pessoa")

-- Contadores postos dentro do Roblox de mentira, sem mudar o arquivo dele.
local C -- contas do momento
local STAGE = "src/client/Controllers/"
local function who()
	for level = 3, 9 do
		local source = debug.info(level, "s")
		local name = source and string.match(source, STAGE .. "([%w]+)")
		if name then
			return name
		end
	end
	return "outros"
end
local function add(what, n, detail)
	C[what] = (C[what] or 0) + (n or 1)
	local key = `{what} · {who()}{if detail then "." .. detail else ""}`
	C.by[key] = (C.by[key] or 0) + (n or 1)
end
local function load()
	local source = fs.readFile("tests/jogo/roblox.luau")
	local function inject(before, after)
		local a, b = string.find(source, before, 1, true)
		assert(a, `tests/jogo/roblox.luau mudou: não achei "{before}"`)
		source = string.sub(source, 1, a - 1) .. after .. string.sub(source, b + 1)
	end
	inject(
		"\tlocal function put(s, key, value)\n",
		"\tlocal function put(s, key, value)\n\t\tif s.props[key] ~= value then COUNT('mudancas', 1, s.class.name .. '.' .. key) end\n"
	)
	inject(
		"\t\tW.instances += 1\n\t\treturn px",
		"\t\tW.instances += 1\n\t\tCOUNT('criadas', 1, name)\n\t\treturn px"
	)
	inject(
		"assert(#parts == #frames,",
		'COUNT("chamadas", 1) COUNT("movidas", #parts)\n\t\tassert(#parts == #frames,'
	)
	local env = setmetatable({ COUNT = add }, { __index = getfenv(0) })
	env.require = function(path)
		return require(path)
	end
	return luau.load(source, { debugName = "roblox", environment = env })()
end
local Roblox = load()

local only, detail = process.args[1], process.args[2] == "quem"

-- Orçamento por cena: [normal, pesado]. Ver docs/DESEMPENHO.md.
local LIMIT = {
	pecas = 1250,
	cenario = 400,
	efeitos = 300,
	naTela = 750,
	transparentes = 60,
	pintura = 2, -- telas inteiras de transparência, uma por cima da outra
	luzes = 0,
	contornos = 12,
	criadas = 8, -- por segundo
	movidas = 700, -- por quadro
	mudancas = 120,
}
local SPECIAL = {
	-- parada e sem luta: sobra para o reflexo no chão e o clarão atrás da Lia
	entrada = { transparentes = 100, pintura = 3 },
}
-- Passar destes reprova. Os outros são metas: hoje dependem dos bonecos e da tela.
local HARD = { cenario = true, efeitos = true, pintura = true, luzes = true }
local ORDER = {
	"pecas",
	"cenario",
	"efeitos",
	"naTela",
	"transparentes",
	"pintura",
	"luzes",
	"contornos",
	"criadas",
	"movidas",
	"mudancas",
}
local SCENES = { Cenario = true, Acampamento = true, Entrada = true }

local function fresh()
	C = { by = {} }
end
fresh()

-- O que está na tela agora, medido pela câmera.
local function look(W, prop, owners)
	local workspace = W.workspace
	local cam = prop(workspace, "CurrentCamera")
	local at = prop(cam, "CFrame").Position
	local view = prop(cam, "ViewportSize")
	local half = math.tan(math.rad(prop(cam, "FieldOfView") / 2))
	local out = {
		pecas = 0,
		cenario = 0,
		efeitos = 0,
		naTela = 0,
		transparentes = 0,
		pintura = 0,
		luzes = 0,
		contornos = 0,
	}
	for _, px in workspace:GetDescendants() do
		if px:IsA("Light") then
			out.luzes += 1
		elseif px:IsA("Highlight") then
			out.contornos += 1
		elseif px:IsA("BasePart") then
			out.pecas += 1
			local top, sub = px, nil
			while prop(top, "Parent") ~= workspace do
				top, sub = prop(top, "Parent"), top
			end
			local name = if owners
				then prop(top, "Name") .. (if sub
						and prop(top, "Name") ~= "Boneco"
						and #sub:GetChildren() > 0
					then "/" .. prop(sub, "Name")
					elseif sub and prop(top, "Name") == "Boneco" then "/" .. (if sub:IsA(
							"Model"
						)
						then prop(sub, "Name")
						else "arco e barra")
					else "")
				else ""
			local first = prop(top, "Name")
			if SCENES[first] then
				out.cenario += 1
			elseif first ~= "Boneco" then
				out.efeitos += 1
			end
			local own = owners and (owners[name] or { 0, 0, 0 }) or { 0, 0, 0 }
			if owners then
				owners[name] = own
			end
			own[1] += 1
			local t = prop(px, "Transparency")
			if t < 1 then
				local cf, size = prop(px, "CFrame"), prop(px, "Size")
				local p = cf.Position
				local h = (at.Z - p.Z) * half
				local w = h * view.X / view.Y
				-- meia largura e meia altura vistas de frente
				local a, b, c =
					cf.RightVector * size.X / 2,
					cf.UpVector * size.Y / 2,
					cf.LookVector * size.Z / 2
				local rx = math.abs(a.X) + math.abs(b.X) + math.abs(c.X)
				local ry = math.abs(a.Y) + math.abs(b.Y) + math.abs(c.Y)
				local dx, dy = math.abs(p.X - at.X), math.abs(p.Y - at.Y)
				if h > 0 and dx < w + rx and dy < h + ry then
					out.naTela += 1
					own[2] += 1
					if t > 0 then
						out.transparentes += 1
						own[3] += 1
						-- área do retângulo, limitada ao que cabe na tela
						local area = size.X * size.Y
						local clip = math.min(
							1,
							(math.min(w, p.X - at.X + rx) - math.max(-w, p.X - at.X - rx))
								/ (2 * rx)
						) * math.min(
							1,
							(math.min(h, p.Y - at.Y + ry) - math.max(-h, p.Y - at.Y - ry))
								/ (2 * ry)
						)
						out.pintura += area * math.max(0, clip) / (4 * w * h)
					end
				end
			end
		end
	end
	return out
end

local function jump(P, area)
	local d = P.dungeon
	d.area, d.wave, d.started, d.open = area, 0, false, false
	d.hero.x = (area - 1) * 80 + 6
	table.clear(d.mobs)
	table.clear(d.shots)
	table.clear(d.potions)
end

local function start(device)
	math.randomseed(5)
	local W = Roblox.new({
		db = {},
		view = if device == "toque" then R.Vector2.new(844, 390) else R.Vector2.new(1280, 720),
		touch = device == "toque",
		userId = 77,
	})
	local P = Pessoa.new(W, device, 999)
	P.hitch = 0
	W.onLoad["src/shared/Dungeon"] = function(Dungeon)
		local real = Dungeon.new
		Dungeon.new = function(...)
			P.dungeon = real(...)
			return P.dungeon
		end
	end
	W.join(77, 0)
	return P, W
end

local function measure(P, W, seconds, act)
	fresh()
	local peak, owners = {}, nil
	local t0, frames, every = W.now, W.frames, 0
	while W.now - t0 < seconds do
		act()
		every += 1
		if every % 10 == 0 then
			local before = C
			C = { by = {} }
			local mine = {}
			for k, v in look(W, W.prop, if detail then mine else nil) do
				if k == "naTela" and v > (peak[k] or 0) then
					owners = mine
				end
				peak[k] = math.max(peak[k] or 0, v)
			end
			C = before
		end
	end
	local n, sec = W.frames - frames, W.now - t0
	peak.criadas = (C.criadas or 0) / sec
	peak.movidas = (C.movidas or 0) / n
	peak.mudancas = (C.mudancas or 0) / n
	local by = {}
	for key, v in C.by do
		table.insert(by, { key, if string.find(key, "criadas", 1, true) then v / sec else v / n })
	end
	table.sort(by, function(a, b)
		return a[2] > b[2]
	end)
	return peak, by, owners
end

local over, failed = {}, false
print(
	string.format(
		"%-14s %7s %7s %7s %8s %6s %7s %8s %8s %8s %8s",
		"cena",
		"peças",
		"na tela",
		"transp.",
		"pintura",
		"luzes",
		"contor.",
		"criadas/s",
		"movidas",
		"chamadas",
		"mudanças"
	)
)
local function report(name, peak, by, owners)
	local cells = {}
	for _, k in ORDER do
		table.insert(cells, string.format("%8.1f", peak[k]))
		local limit = SPECIAL[name] and SPECIAL[name][k] or LIMIT[k]
		if peak[k] > limit then
			failed = failed or HARD[k] == true
			table.insert(
				over,
				`{name}: {k} {string.format("%.1f", peak[k])}, o orçamento é {limit}`
			)
		end
	end
	print(string.format("%-14s", name) .. table.concat(cells, " "))
	if detail then
		local list = {}
		for key, v in owners do
			table.insert(list, { key, v })
		end
		table.sort(list, function(a, b)
			return a[2][2] > b[2][2]
		end)
		print("      no momento mais cheio: peças / na tela / transparentes")
		for _, one in list do
			print(string.format("      %5d %5d %5d  %s", one[2][1], one[2][2], one[2][3], one[1]))
		end
		for i = 1, math.min(28, #by) do
			print(string.format("      %7.1f  %s", by[i][2], by[i][1]))
		end
	end
end

local P, W = start("toque")
local function wants(name)
	return not only or only == name
end
P.waitFor("a entrada", 10, function()
	return P.find("Iniciar", true)
end)
P.wait(1)
if wants("entrada") then
	report("entrada", measure(P, W, 4, P.step))
end
P.press("Iniciar", true)
P.see("JOGAR")
P.wait(2)
if wants("acampamento") then
	report(
		"acampamento",
		measure(P, W, 6, function()
			P.walk(if W.now % 6 < 3 then 1 else -1)
			P.step()
		end)
	)
	P.release()
end
P.wait(0.3)
P.press("JOGAR", true)
P.waitFor("a ficha", 3, function()
	return W.client("Gate").isOpen()
end)
P.wait(0.5)
P.press("Iniciar", true)
P.waitFor("a luta", 5, function()
	return P.dungeon and P.dungeon.time > 0.3
end)
P.god = function(h, d)
	h.hp = h.maxHp -- não morre; a força é a normal, para a luta encher
	h.mana = math.max(h.mana, 150)
	d.mission = 6 -- o maior bando possível
end
for area = 1, 5 do
	local name = if area == 5 then "chefe" else `fase {area}`
	if wants(name) then
		jump(P, area)
		P.wait(1)
		report(
			name,
			measure(P, W, 16, function()
				if P.dungeon.area ~= area or P.dungeon.open or P.dungeon.won then
					jump(P, area)
					P.dungeon.won = false
				end
				P.fight()
			end)
		)
	end
end
-- trocar de cena várias vezes não pode deixar nada para trás
if not only then
	local World = W.client("World")
	W.run("client", function()
		for _ = 1, 3 do
			for _, name in { "acampamento", "entrada", "masmorra" } do
				World.show(name)
			end
		end
	end)
	local before = W.count("BasePart")
	W.run("client", function()
		for _ = 1, 5 do
			for _, name in { "acampamento", "entrada", "masmorra" } do
				World.show(name)
			end
		end
	end)
	assert(W.count("BasePart") == before, "trocar de cena deixou peças para trás")
	print("troca de cena: nada fica para trás")
end
if #over > 0 then
	print("\nACIMA DO ORÇAMENTO:")
	for _, line in over do
		print("  " .. line)
	end
	process.exit(1)
end
print("tudo dentro do orçamento")
