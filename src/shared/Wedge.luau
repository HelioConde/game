--!strict
-- Cunhas dos personagens: a peça triangular do Roblox, virada para onde se quer.
-- O nome diz para onde a ponta vai e de que lado fica a borda reta:
-- x = para os lados, z = para a frente (-) e para trás (+).

export type Vec = { number }

local Wedge = {}

-- eixos X, Y e Z da peça em cada direção
local WAYS: { [string]: { Vec } } = {
	["cima x+"] = { { 0, 0, -1 }, { 0, 1, 0 }, { 1, 0, 0 } },
	["cima x-"] = { { 0, 0, 1 }, { 0, 1, 0 }, { -1, 0, 0 } },
	["baixo x+"] = { { 0, 0, 1 }, { 0, -1, 0 }, { 1, 0, 0 } },
	["baixo x-"] = { { 0, 0, -1 }, { 0, -1, 0 }, { -1, 0, 0 } },
	["cima z+"] = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } },
	["cima z-"] = { { -1, 0, 0 }, { 0, 1, 0 }, { 0, 0, -1 } },
	["baixo z+"] = { { -1, 0, 0 }, { 0, -1, 0 }, { 0, 0, 1 } },
	["baixo z-"] = { { 1, 0, 0 }, { 0, -1, 0 }, { 0, 0, -1 } },
}

-- Medidas da peça, a partir de { largura, altura, profundidade } do desenho.
function Wedge.size(size: Vec, way: string): Vec
	if string.sub(way, -2, -2) == "x" then
		return { size[3], size[2], size[1] }
	end
	return size
end

-- Giro em graus, na ordem X, Y, Z. `lean` inclina para a frente ou para trás e
-- `tilt`, para os lados.
function Wedge.turn(way: string, tilt: number?, lean: number?): Vec
	local base = WAYS[way]
	assert(base, `direção de cunha desconhecida: {way}`)
	local a, l = math.rad(tilt or 0), math.rad(lean or 0)
	local function spin(v: Vec): Vec
		local y = v[2] * math.cos(l) - v[3] * math.sin(l)
		local z = v[2] * math.sin(l) + v[3] * math.cos(l)
		return { v[1] * math.cos(a) - y * math.sin(a), v[1] * math.sin(a) + y * math.cos(a), z }
	end
	local x, y, z = spin(base[1]), spin(base[2]), spin(base[3])
	local turn: Vec
	if math.abs(z[1]) > 0.9999 then
		turn = { math.atan2(y[3], y[2]), math.asin(math.clamp(z[1], -1, 1)), 0 }
	else
		turn = { math.atan2(-z[2], z[3]), math.asin(z[1]), math.atan2(-y[1], x[1]) }
	end
	return { math.deg(turn[1]), math.deg(turn[2]), math.deg(turn[3]) }
end

return Wedge
