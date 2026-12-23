--!nocheck
-- Confere o guarda-roupa sem abrir o Studio: lune run tests/outfits
local Outfits = require("../src/shared/Outfits")

local function setOf(list)
	local out = {}
	for _, v in list do
		assert(not out[v], `repetido: {v}`)
		out[v] = true
	end
	return out
end

local slots, accessories, roles =
	setOf(Outfits.SLOTS), setOf(Outfits.ACCESSORIES), setOf(Outfits.ROLES)
local function jointSet(list)
	local out = {}
	for _, j in list do
		assert(not j.parent or out[j.parent], `{j.name}: o pai tem que vir antes`)
		out[j.name] = true
	end
	return out
end
local joints = jointSet(Outfits.SLIM_JOINTS)
-- com as juntas das mechas de cada penteado
local hairJoints = {}
for id in Outfits.HAIRS do
	local all = Outfits.joints({ character = "lia", gear = {}, look = { cabelo = id } })
	hairJoints[id] = jointSet(all)
end

local function vec(v, where)
	assert(#v == 3, `{where}: vetor precisa de 3 números`)
	for _, n in v do
		assert(
			type(n) == "number" and n == n and math.abs(n) < 100 or math.abs(n) <= 180,
			`{where}: número ruim`
		)
	end
end

local expressions = setOf(Outfits.EXPRESSIONS)
local function check(list, allowed, where, known)
	known = known or joints
	assert(#list > 0, `{where}: sem blocos`)
	for i, block in list do
		local at = `{where} bloco {i}`
		assert(known[block.joint], `{at}: junta "{block.joint}" não existe`)
		assert(allowed[block.paint], `{at}: papel "{block.paint}" não vale aqui`)
		vec(block.size, at)
		vec(block.at, at)
		if block.turn then
			vec(block.turn, at)
		end
		for _, n in block.size do
			assert(n > 0, `{at}: sem tamanho`)
		end
		assert(math.abs(block.shade or 0) <= 1, `{at}: shade`)
		for _, face in string.split(block.face or "aberto", " ") do
			assert(expressions[face], `{at}: expressão "{face}" não existe`)
		end
	end
end

-- Corpos: mesmas juntas, mesmas partes e a mesma altura; só a silhueta muda
do
	local base = Outfits.BODIES.feminino
	for id, body in Outfits.BODIES do
		for name in joints do
			assert(body.joints[name], `{id}: falta a junta {name}`)
			vec(body.joints[name], id)
		end
		for name in body.joints do
			assert(joints[name], `{id}: junta a mais {name}`)
		end
		for name, part in body.parts do
			assert(joints[name] and base.parts[name], `{id}: parte {name}`)
			vec(part.size, id)
			vec(part.at, id)
		end
		for name in base.parts do
			assert(body.parts[name], `{id}: falta a parte {name}`)
		end
		assert(
			body.tall == base.tall
				and body.joints.hips[2] == base.joints.hips[2]
				and body.joints.head[2] == base.joints.head[2],
			`{id}: altura diferente`
		)
		assert(
			body == base or body.parts.torso.size[1] > base.parts.torso.size[1] * 1.2,
			`{id}: silhueta igual`
		)
		-- cabeças de altura, do queixo ao topo do crânio
		local head = body.parts.head.at[2] + body.parts.head.size[2] / 2
		local heads = (body.joints.hips[2] + body.joints.head[2] + head) / head
		assert(heads > 3.4 and heads < 4, `{id}: {heads} cabeças`)
	end
	assert(Outfits.BODIES.masculino, "faltou o corpo masculino")
end

-- rosto e cabelo também podem usar as cores da ficha; peças, só paleta e materiais
local bodyRoles = table.clone(roles)
for _, r in { "skin", "hair", "eyes", "eyesLight", "ink", "white", "blush", "suit" } do
	bodyRoles[r] = true
end
check(Outfits.BODY, bodyRoles, "corpo")
check(Outfits.FACE, bodyRoles, "rosto")
for id, ears in Outfits.EARS do
	check(ears, bodyRoles, `orelha {id}`)
end
-- cada expressão usada pelo boneco tem o que mostrar
do
	local used = {}
	for _, list in { Outfits.BODY, Outfits.FACE } do
		for _, block in list do
			for _, face in string.split(block.face or "", " ") do
				used[face] = true
			end
		end
	end
	for face in expressions do
		assert(used[face], `expressão "{face}" sem nenhum bloco`)
	end
end
-- penteado: cor do cabelo (laço pode ser de tecido), preso na cabeça ou numa mecha
local hairRoles = { hair = true, primary = true, secondary = true, accent = true }
local styles = 0
for id, hair in Outfits.HAIRS do
	styles += 1
	assert(hair.name ~= "", `penteado {id} sem nome`)
	check(hair.blocks, hairRoles, `cabelo {id}`, hairJoints[id])
	for _, block in hair.blocks do
		local held = block.joint == "head" or block.joint == "hair" or not joints[block.joint]
		assert(held, `cabelo {id}: tem que prender na cabeça`)
	end
	for _, chain in hair.chains do
		assert(joints[chain.parent] and #chain.links >= 2, `cabelo {id}: mecha solta`)
		for _, link in chain.links do
			assert(not joints[link.name], `cabelo {id}: {link.name} já existe no corpo`)
			assert(link.pull > 0 and #link.rest == 2)
			vec(link.at, id)
		end
	end
end
assert(styles >= 3, "poucos penteados")
assert(not slots.cabelo and not accessories.cabelo, "cabelo não é peça: não pode cair no baú")

-- Peça de cabeça é acessório: não cobre o rosto e não vira capacete
local function hairpiece(list, head, where)
	local front = head.at[3] - head.size[3] / 2
	for i, block in list do
		if block.joint == "head" then
			local w, h, z = block.size[1], block.size[2], block.size[3]
			assert(
				block.at[3] - z / 2 > front + 0.1
					or block.at[2] - h / 2 > head.at[2] + head.size[2] * 0.2
					or math.abs(block.at[1]) > head.size[1] / 2,
				`{where} bloco {i}: cobre o rosto`
			)
			assert(not (w > 1 and z > 1) or h <= 0.3, `{where} bloco {i}: cobre o cabelo`)
		end
	end
end

local pieces = 0
for id, piece in Outfits.PIECES do
	pieces += 1
	assert(slots[piece.slot] or accessories[piece.slot], `{id}: espaço "{piece.slot}" não existe`)
	assert(piece.name ~= "", `{id}: sem nome`)
	check(piece.slim, roles, id)
	if piece.slot == "elmo" or piece.slot == "cabeca" then
		hairpiece(piece.slim, Outfits.FITTED.parts.head, id)
	end
	assert(piece.stats == nil, `{id}: atributo é só no Loot.luau`)
	assert(
		(piece.slot == "arma") == (piece.strings ~= nil),
		`{id}: toda arma (e só ela) tem cordas`
	)
	for i, cord in piece.strings or {} do
		vec(cord.top, id)
		vec(cord.bottom, id)
		assert(i <= 3 and cord.give > 0 and (i > 1 or cord.give == 1), `{id}: corda {i}`)
	end
	for _, block in piece.slim do
		-- as flechas dela são de som: arma nenhuma carrega aljava
		assert(piece.slot ~= "arma" or block.joint == "bow", `{id}: arma fora da mão`)
	end
end

local function find(outfit, want)
	local n = 0
	for _, block in Outfits.blocks(outfit) do
		if table.concat(block.color, ",") == table.concat(want, ",") then
			n += 1
		end
	end
	return n
end

-- fichas só de teste: uma por corpo, com outra paleta, nas mesmas roupas
for body in Outfits.BODIES do
	local other = table.clone(Outfits.CHARACTERS.lia)
	other.body, other.hair = body, "curto"
	other.palette = { primary = "102030", secondary = "405060", accent = "708090" }
	Outfits.CHARACTERS["teste_" .. body] = other
end

for who, sheet in Outfits.CHARACTERS do
	assert(Outfits.BODIES[sheet.body], `{who}: corpo não existe`)
	assert(Outfits.HAIRS[sheet.hair], `{who}: cabelo não existe`)
	assert(not sheet.ears or Outfits.EARS[sheet.ears], `{who}: orelha não existe`)
	assert(Outfits.SETS[sheet.set], `{who}: conjunto inicial não existe`)
	if #sheet.details > 0 then
		check(sheet.details, bodyRoles, `detalhes de {who}`)
	end
	for _, role in Outfits.ROLES do
		Outfits.color(sheet, role)
	end
	for set, list in Outfits.SETS do
		local outfit = Outfits.new(who, set)
		local worn = Outfits.resolve(outfit)
		for _, slot in Outfits.SLOTS do
			assert(worn[slot] == list[slot] and worn[slot], `{set} não preenche {slot} em {who}`)
		end
		print(who, sheet.body, set, #Outfits.blocks(outfit) .. " blocos")
	end
end

-- Tecido muda com quem veste; metal, couro e sola nunca mudam
for set in Outfits.SETS do
	for body in Outfits.BODIES do
		local outfit = Outfits.new("teste_" .. body, set)
		assert(find(outfit, { 16, 32, 48 }) > 0, `{set} não pegou a paleta`)
		assert(
			find(outfit, Outfits.color(Outfits.CHARACTERS.lia, "metal")) > 0,
			`{set}: o metal mudou de cor`
		)
	end
	assert(find(Outfits.new("lia", set), { 16, 32, 48 }) == 0)
end
for role in Outfits.MATERIALS do
	assert(
		table.concat(Outfits.color(Outfits.CHARACTERS.lia, role))
			== table.concat(Outfits.color(Outfits.CHARACTERS.teste_masculino, role))
	)
end

-- Roupa ajustada: não estica no corpo em que foi desenhada, cobre os outros
do
	local function near(a, b)
		return math.abs(a - b) < 1e-9
	end
	for body, shape in Outfits.BODIES do
		assert(near(Outfits.fit(body, "bow")[1], 1), "o arco não muda de tamanho")
		local part, covered = shape.parts.torso, false
		local blocks = Outfits.blocks(Outfits.new("teste_" .. body))
		for i, block in blocks do
			if
				i > #Outfits.BODY
				and block.joint == "torso"
				and block.size[1] > part.size[1]
				and block.size[1] < part.size[1] * 1.3
				and block.size[2] > part.size[2] * 0.8
				and block.size[3] > part.size[3]
			then
				covered = true
			end
		end
		assert(covered, `colete não cobre o tronco de {body}`)
		-- sem roupa nenhuma continua de malha: quadril e pernas nunca são pele
		local bare = { character = "teste_" .. body, gear = {}, look = {} }
		for i, block in Outfits.blocks(bare) do
			for _, n in block.size do
				assert(n >= 0.05, `{body} bloco {i}: fino demais para o Roblox`)
			end
			local limb = string.match(block.joint, "^leg") or string.match(block.joint, "^shin")
			if limb or block.joint == "hips" then
				assert(
					table.concat(block.color)
						~= table.concat(Outfits.color(Outfits.CHARACTERS.lia, "skin")),
					`{body} sem malha`
				)
			end
		end
	end
end
for body in Outfits.BODIES do
	Outfits.CHARACTERS["teste_" .. body] = nil
end

-- Cabelo troca sozinho, e nenhuma peça de cabeça tira uma mecha dele
do
	local o = Outfits.new("lia")
	o.gear.elmo = nil
	local function strands()
		return find(o, Outfits.color(Outfits.CHARACTERS.lia, "hair"))
	end
	local base = strands()
	for id in Outfits.HAIRS do
		o.look.cabelo = id
		assert(Outfits.hair(o) == id and strands() > 0)
	end
	o.look.cabelo = "nao_existe"
	assert(Outfits.hair(o) == "rabo" and strands() == base)
	o.look.cabelo = nil
	o.gear.elmo = "guardia_elmo"
	assert(strands() == base, "o acessório escondeu cabelo")
end

-- Visual cobre o equipamento
local o = Outfits.new("lia")
o.look.peito = "guardia_peito"
assert(Outfits.piece(o, "peito") == "guardia_peito" and o.gear.peito == "aprendiz_peito")
o.look.peito = "guardia_botas" -- espaço errado
assert(Outfits.piece(o, "peito") == "aprendiz_peito", "aceitou peça de outro espaço")
o.look.peito = "nao_existe"
assert(Outfits.piece(o, "peito") == "aprendiz_peito", "aceitou peça que não existe")
o.look.peito = ""
assert(Outfits.piece(o, "peito") == nil, '"" deveria esconder')
assert(Outfits.piece(o, "costas") == nil)
o.gear.costas = "asas_folha"
assert(Outfits.resolve(o).costas == "asas_folha", "acessório não resolveu")
assert(
	Outfits.SETS.aprendiz.costas == nil and Outfits.SETS.aprendiz.peito == "aprendiz_peito",
	"a roupa alterou o conjunto original"
)

print(`{pieces} peças e {styles} penteados OK`)
