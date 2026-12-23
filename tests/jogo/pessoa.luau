--!nocheck
-- Uma pessoa de mentira: olha os textos que estão na tela, aperta os botões onde eles
-- aparecem e luta. Só usa entradas (tecla, dedo, controle), nunca chama uma tela por
-- dentro. As mensagens de erro dizem o que ela via.
local Pessoa = {}

local KEYS = {
	teclado = {
		attack = "Z",
		jump = "Up",
		dash = "LeftShift",
		skill1 = "One",
		skill2 = "Two",
		skill3 = "Three",
		left = "Left",
		right = "Right",
		ok = "Return",
		back = "Backspace",
		menu = "Tab",
		play = "M",
		bag = "I",
		person = "P",
		skills = "K",
		list = "Q",
		gear = "I",
		worn = "E",
		up = "Up",
		down = "Down",
	},
	controle = {
		attack = "ButtonX",
		jump = "ButtonA",
		dash = "ButtonB",
		skill1 = "ButtonY",
		skill2 = "ButtonR1",
		skill3 = "ButtonR2",
		left = "DPadLeft",
		right = "DPadRight",
		ok = "ButtonA",
		back = "ButtonB",
		menu = "ButtonL1",
		play = "ButtonY",
		bag = "ButtonR1",
		person = "ButtonR1",
		gear = "ButtonY",
		worn = "ButtonY",
		up = "DPadUp",
		down = "DPadDown",
	},
}
local TOUCH_TEXT = { attack = "ATIRAR", jump = "PULO", dash = "CORRE" }
-- texto que nunca deveria aparecer para alguém
local GARBAGE = { "nil", "nan", "inf", "table:", "function:", "%{", "%}", "Enum%." }

function Pessoa.new(W, device, seed)
	local P = {
		W = W,
		device = device,
		dungeon = nil,
		god = nil,
		hitch = 0,
		rate = 1 / 30,
		steps = {},
		seen = {},
	}
	local random = seed
	-- sorteio próprio: não mexe no do jogo
	local function chance()
		random = (random * 48271) % 2147483647
		return random / 2147483647
	end
	P.chance = chance
	local keys = KEYS[device]

	-- Tempo -----------------------------------------------------------------------
	local function screenText()
		local list, seen = {}, {}
		for _, t in W.texts() do
			if not seen[t.text] then
				seen[t.text] = true
				table.insert(list, t.text)
			end
		end
		return if #list == 0 then "(nenhum texto)" else table.concat(list, " | ")
	end
	P.screenText = screenText
	local function fail(what)
		error(`{what}\n  aos {string.format("%.1f", W.now)} s, na tela: {screenText()}`, 0)
	end
	P.fail = fail

	local function inspect()
		local look = W.prop(W.camera, "CFrame")
		if math.abs(look.LookVector.Z + 1) > 1e-3 or math.abs(look.UpVector.Y - 1) > 0.05 then
			fail(`a câmera saiu do 2D: olhando para {look.LookVector}`)
		end
		local view = W.prop(W.camera, "ViewportSize")
		for _, t in W.texts() do
			P.seen[t.text] = true
			local plain = string.lower(t.text)
			for _, bad in GARBAGE do
				if
					string.find(` {plain} `, `[^%a]{string.lower(bad)}[^%a]`)
					or string.find(t.text, "[{}]")
				then
					fail(`texto quebrado na tela: "{t.text}"`)
				end
			end
		end
		return view
	end

	local since = 0
	function P.step()
		-- quadros irregulares, como num celular, e um engasgo de vez em quando
		local dt = P.rate * (0.7 + chance() * 0.6)
		if P.hitch > 0 and chance() < P.hitch then
			dt = 0.1 + chance() * 0.4
		end
		if P.god and P.dungeon then
			P.god(P.dungeon.hero, P.dungeon)
		end
		W.step(dt)
		since += dt
		if since > 0.25 then
			since = 0
			inspect()
		end
		return dt
	end
	function P.wait(seconds)
		local stop = W.now + seconds
		while W.now < stop do
			P.step()
		end
	end
	function P.waitFor(what, seconds, ready)
		local stop = W.now + seconds
		local before = P.rate
		if seconds >= 15 then
			P.rate = 1 / 12 -- espera longa: menos quadros
		end
		while true do
			local value = ready()
			if value then
				P.rate = before
				return value
			end
			if W.now >= stop then
				fail(`esperei {seconds} s por: {what}`)
			end
			P.step()
		end
	end

	-- Ver ---------------------------------------------------------------------------
	-- O texto da frente que combina. `exact` pede o texto inteiro.
	function P.find(text, exact)
		local list = W.texts()
		for i = #list, 1, -1 do
			local t = list[i]
			if
				if exact
					then t.text == text
					else string.find(string.lower(t.text), string.lower(text), 1, true)
			then
				return t
			end
		end
		return nil
	end
	function P.see(text, seconds)
		return P.waitFor(`ver "{text}"`, seconds or 3, function()
			return P.find(text)
		end)
	end
	function P.gone(text, seconds)
		P.waitFor(`"{text}" sair da tela`, seconds or 3, function()
			return not P.find(text)
		end)
	end

	-- Apertar -------------------------------------------------------------------------
	local function clickAt(x, y, what, want)
		local view = W.prop(W.camera, "ViewportSize")
		if x < 0 or y < 0 or x > view.X or y > view.Y then
			fail(`{what} está fora da tela ({math.floor(x)}, {math.floor(y)})`)
		end
		local input, got = W.pointDown(x, y)
		if want then
			local hit = false
			for _, px in got do
				hit = hit or px == want
			end
			if not hit then
				local top = got[1]
				fail(`{what} está coberto por {if top then top:GetFullName() else "nada"}`)
			end
		end
		P.wait(0.06)
		W.pointUp(input)
		P.step()
	end
	-- Aperta o botão com este texto, com o dedo ou o mouse, no lugar em que ele está.
	function P.press(text, exact)
		P.wait(0.25) -- ninguém aperta no mesmo instante em que o botão aparece
		local t = P.waitFor(`o botão "{text}"`, 4, function()
			return P.find(text, exact)
		end)
		local button = t.px
		while button and not (button:IsA("GuiObject") and button.Active) do
			button = button.Parent
			if not button or not button:IsA("GuiObject") then
				fail(`"{text}" não é um botão: nada em volta recebe toque`)
			end
		end
		clickAt(t.x + t.w / 2, t.y + t.h / 2, `o botão "{text}"`, button)
	end
	P.clickAt = clickAt
	-- Aperta uma ação pelo jeito do aparelho.
	function P.tap(action)
		P.wait(0.1)
		local key = assert(keys[action], `não há tecla para {action} em {device}`)
		local kind = if device == "controle" then "Gamepad1" else nil
		W.keyDown(key, kind)
		P.wait(0.05)
		W.keyUp(key)
		P.step()
	end

	-- Lutar -----------------------------------------------------------------------------
	local thumb, walking, zone = nil, 0, nil
	function P.walk(side)
		if side == walking then
			return
		end
		walking = side
		if device == "teclado" then
			W.keyUp(keys.left)
			W.keyUp(keys.right)
			if side ~= 0 then
				W.keyDown(if side < 0 then keys.left else keys.right)
			end
		elseif device == "controle" then
			W.thumb(side * 0.95, 0.1)
		else
			local view = W.prop(W.camera, "ViewportSize")
			zone = { x = view.X * 0.16, y = view.Y * 0.8 }
			if side == 0 then
				if thumb then
					W.pointUp(thumb)
					thumb = nil
				end
				return
			end
			if not thumb then
				thumb = W.pointDown(zone.x, zone.y)
			end
			W.pointMove(thumb, zone.x + side * 70, zone.y + 4)
		end
	end
	local finger = nil
	function P.action(name)
		if device ~= "toque" then
			W.keyDown(keys[name], if device == "controle" then "Gamepad1" else nil)
			P.step()
			W.keyUp(keys[name])
			return
		end
		local x, y
		if TOUCH_TEXT[name] then
			local t = P.find(TOUCH_TEXT[name], true)
			if not t then
				fail(`o botão {TOUCH_TEXT[name]} sumiu no meio da luta`)
			end
			x, y = t.x + t.w / 2, t.y + t.h / 2
		else
			-- os especiais não têm texto: são os três quadros ativos menores, à direita
			local view, list = W.prop(W.camera, "ViewportSize"), {}
			for _, f in W.activeFrames("Hud") do
				if f.x > view.X * 0.4 and f.y > view.Y * 0.4 then
					table.insert(list, f)
				end
			end
			table.sort(list, function(a, b)
				return a.w < b.w
			end)
			local f = list[tonumber(string.sub(name, 6)) or 1]
			if not f then
				fail(`não achei o botão do especial {name}`)
			end
			x, y = f.x + f.w / 2, f.y + f.h / 2
		end
		finger = W.pointDown(x, y)
		P.step()
		W.pointUp(finger)
		finger = nil
	end
	function P.release()
		P.walk(0)
	end

	-- Um passo de luta: chega perto, atira, desvia às vezes. Não é um bom jogador; é
	-- para isso que existe P.god.
	local pressAt = 0
	function P.fight()
		local d = P.dungeon
		local h, near, best = d.hero, nil, 1e9
		for _, m in d.mobs do
			if m.state ~= "dead" and m.state ~= "spawn" then
				local far = math.abs(m.x - h.x) + math.abs(m.y - h.y)
				if far < best then
					near, best = m, far
				end
			end
		end
		if not near then
			P.walk(1)
		else
			local dx = near.x - h.x
			local side = if dx >= 0 then 1 else -1
			P.walk(
				if math.abs(dx) > 20
					then side
					elseif math.abs(dx) < 5 then -side
					elseif h.dir ~= side then side
					else 0
			)
			if W.now >= pressAt then
				pressAt = W.now + 0.14
				local luck = chance()
				if near.y > h.y + 4 and luck < 0.35 then
					P.action("jump")
				elseif luck < 0.06 then
					P.action("dash")
				elseif h.mana >= 100 and luck < 0.2 then
					P.action(`skill{1 + math.floor(chance() * math.floor(h.mana / 100) * 0.999)}`)
				else
					P.action("attack")
				end
			end
		end
		P.step()
	end
	-- Luta até ganhar ou perder.
	function P.fightUntilEnd(limit)
		local d = P.dungeon
		local stop = W.now + (limit or 240)
		P.rate = 1 / 18 -- lutas longas em menos quadros, como num celular lento
		while not d.won and not d.lost do
			if W.now > stop then
				fail(
					`a partida não acabou em {limit or 240} s (sala {d.area}, {#d.mobs} monstros)`
				)
			end
			P.fight()
		end
		P.rate = 1 / 30
		P.release()
		return d.won
	end

	-- Relatório curto do que já deu certo, para saber onde parou.
	function P.did(what)
		table.insert(P.steps, `{string.format("%5.1f", W.now)} s  {what}`)
	end
	return P
end

return Pessoa
