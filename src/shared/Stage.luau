--!strict
-- O mapa: 4 fases e a sala do chefe. Para criar fase nova, é só mexer aqui.
-- x é medido a partir do começo da fase; y é a altura.

export type Platform = { x1: number, x2: number, y: number }
export type Spawn = { kind: string, x: number, y: number }
export type Room = { name: string, platforms: { Platform }, waves: { { Spawn } } }

local function s(kind: string, x: number, y: number?): Spawn
	return { kind = kind, x = x, y = y or 0 }
end
local G, C, R = "geleca", "cogumelo", "guaxinim"

-- Algumas ondas nascem também na ponta esquerda: cercada, a arqueira tem que se mexer.
local rooms: { Room } = {
	{
		name = "Entrada da Mata",
		platforms = { { x1 = 44, x2 = 58, y = 8 } },
		waves = {
			{ s(G, 28), s(G, 36), s(G, 44) },
			{ s(G, 6), s(G, 48), s(G, 56), s(C, 64) },
		},
	},
	{
		name = "Clareira dos Cogumelos",
		platforms = { { x1 = 18, x2 = 32, y = 8 }, { x1 = 50, x2 = 64, y = 8 } },
		waves = {
			{ s(C, 32), s(C, 42), s(G, 50) },
			{ s(G, 6), s(C, 40), s(G, 48), s(R, 57, 8) },
			{ s(C, 6), s(C, 40), s(C, 54), s(G, 64) },
		},
	},
	{
		name = "Galhos Altos",
		platforms = {
			{ x1 = 14, x2 = 27, y = 8 },
			{ x1 = 33, x2 = 48, y = 13 },
			{ x1 = 54, x2 = 67, y = 8 },
		},
		waves = {
			{ s(R, 40, 13), s(C, 40), s(G, 50) },
			{ s(R, 20, 8), s(R, 60, 8), s(C, 6), s(C, 46) },
			{ s(R, 40, 13), s(R, 70), s(G, 6), s(G, 14), s(C, 50) },
		},
	},
	{
		name = "Raízes Profundas",
		platforms = {
			{ x1 = 12, x2 = 24, y = 8 },
			{ x1 = 34, x2 = 46, y = 8 },
			{ x1 = 56, x2 = 68, y = 13 },
		},
		waves = {
			{ s(G, 26), s(G, 34), s(G, 42), s(G, 50), s(G, 58) },
			{ s(C, 6), s(C, 40), s(C, 52), s(R, 62, 13) },
			{ s(R, 18, 8), s(R, 62, 13), s(C, 6), s(C, 46), s(G, 12), s(G, 54) },
		},
	},
	{
		name = "Coração da Floresta",
		platforms = { { x1 = 12, x2 = 24, y = 9 }, { x1 = 56, x2 = 68, y = 9 } },
		waves = { { s("chefe", 56) } },
	},
}

return {
	name = "Floresta Sussurrante",
	boss = "Carvalhão Ancião",
	WIDTH = 80,
	rooms = rooms,
}
