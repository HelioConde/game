--!strict
-- Fundo da tela de entrada: noite estrelada e chão que espelha. A Lia fica parada em
-- (X, 0); o reflexo dela é World.mirror. Enquadre com CameraRig.focus(X, Y, HEIGHT).

local Scenery = require("./Scenery")

type Art = Scenery.Art
type Mover = Scenery.Mover

local rgb = Color3.fromRGB
local vary, pen = Scenery.vary, Scenery.pen

local X = 40

local THEME: Scenery.Theme = {
	haze = rgb(84, 62, 138),
	sky = rgb(16, 14, 44),
	grass = rgb(40, 40, 84),
	sprig = rgb(70, 76, 140),
	dirt = rgb(18, 16, 42),
	leaf = rgb(26, 24, 60),
	wood = rgb(30, 26, 58),
	pale = rgb(214, 206, 255),
	stone = rgb(46, 42, 92),
	water = rgb(120, 190, 255),
	glow = rgb(255, 226, 168),
	sun = rgb(150, 130, 230),
	mote = rgb(190, 180, 255),
	disc = Vector3.new(0, -30, 1),
	drift = Vector3.new(0.3, 0.35, 0.6),
	beams = 0,
}

local function far(): Art -- via láctea e colinas
	local p = pen()
	p.set("sun", 0.3)
	for i = 1, 6 do
		p.box(3, 15, 100, i * 2.6, 24).clear = 0.945
	end
	p.set("leaf", 0.35, 0.3)
	Scenery.peak(p, -26, 0, 46, 6, 0.1)
	Scenery.peak(p, 24, 0, 54, 7.4, -0.1)
	p.set("leaf", 0.1, 0.4)
	for i = 1, 9 do
		local x = -34 + i * 7 + vary(i) * 3
		if math.abs(x) > 6 then -- o meio fica limpo, atrás da Lia
			Scenery.peak(p, x, 0, 3.4, 4 + vary(i + 20) * 3.4)
		end
	end
	p.box(0, -9.4, 150, 20)
	return p.art
end

local function build(parent: Folder): { Mover }
	local movers: { Mover } = {}
	local colors = Scenery.colors(THEME, THEME, 0)

	-- chão liso: escuro perto, cor do horizonte ao fundo
	Scenery.slab(parent, X, -20, 240, 40, 1, THEME.dirt)
	for i = 0, 5 do
		local strip = Scenery.part(parent)
		strip.Size = Vector3.new(240, 0.1, 9)
		strip.CFrame = CFrame.new(X, -0.05, -5 - i * 9)
		strip.Color = THEME.dirt:Lerp(THEME.haze, 0.12 + i * 0.13)
	end
	-- o espelho perde força para baixo
	local veil = pen()
	veil.set("dirt", 0)
	-- faixas lado a lado, e não uma por cima da outra: transparência empilhada pesa
	for i = 1, 3 do
		local tall = if i < 3 then 0.9 else 18
		veil.box(0, -0.4 - i * 0.9 - tall / 2, 240, tall).clear = 0.72 ^ i
	end
	Scenery.draw(parent, veil.art, colors, X, 0, 6)

	-- clarão atrás da Lia, para o contorno dela destacar
	local halo = pen()
	halo.set("sun", 0.2)
	Scenery.halo(halo, 0, 3.4, 12, 8)
	Scenery.draw(parent, halo.art, colors, X, 0, -7)

	-- estrelas: losangos finos que giram, e por isso piscam
	local sky = pen()
	for i = 1, 90 do
		local wide = if i % 3 ~= 0 then 12 else 34
		sky.set(if i % 5 == 0 then "glow" elseif i % 7 == 0 then "water" else "pale", 0)
		local size = 0.12 + vary(i + 9) ^ 4 * 0.36
		local s = sky.box(
			(vary(i) - 0.5) * 2 * wide,
			2.4 + vary(i + 100) * (if i % 3 ~= 0 then 13 else 30),
			size,
			size,
			45
		)
		s.glow = true
	end
	for i, part in Scenery.draw(parent, sky.art, colors, X, 0, -44) do
		local s = sky.art[i]
		local home = Scenery.frame(s, X, 0, -44, 1)
		part.Size = Vector3.new(s.w, s.h, 0.05)
		if i % 2 == 0 then
			table.insert(movers, {
				part = part,
				x = X,
				at = function(clock: number): CFrame
					local turn = math.sin(clock * (0.5 + vary(i) * 0.9) + i) * 1.1
					return home * CFrame.Angles(turn, turn, 0)
				end,
			})
		end
	end

	-- estrela cadente, a cada 9 segundos
	local streak = pen()
	streak.set("pale", 0)
	streak.box(0, 0, 3.6, 0.09, 24).glow = true
	local comet = Scenery.draw(parent, streak.art, colors, X, 0, -43)[1]
	table.insert(movers, {
		part = comet,
		x = X,
		at = function(clock: number): CFrame
			local t = clock % 9
			if t > 0.8 then
				return CFrame.new(X, -30, -43)
			end
			return CFrame.new(X + 14 - t * 30, 15 - t * 13.4, -43)
				* CFrame.Angles(0, 0, math.rad(24))
		end,
	})
	return movers
end

local Night = {
	X = X,
	Y = 2.9, -- meio da tela
	HEIGHT = 11, -- altura vista
}
local place: Scenery.Place = {
	name = "Entrada",
	themes = { THEME },
	room = 80,
	far = { far },
	layers = {},
	stage = build,
	dust = 0.35,
}
Night.place = place

return Night
