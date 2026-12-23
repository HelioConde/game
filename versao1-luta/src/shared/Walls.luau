--!strict
-- Geometria da arena. Cada parede tem um centro, uma normal (para dentro da
-- arena) e uma tangente que aponta para a direita de quem olha a parede.

export type Wall = {
	name: string,
	cx: number,
	cz: number,
	nx: number,
	nz: number,
	tx: number,
	tz: number,
}

local HALF = 26

local function wall(name: string, nx: number, nz: number): Wall
	return {
		name = name,
		cx = -nx * HALF,
		cz = -nz * HALF,
		nx = nx,
		nz = nz,
		tx = nz,
		tz = -nx,
	}
end

local list: { Wall } = {
	wall("Grafite", 0, 1),
	wall("Azulejo", -1, 0),
	wall("Fliperama", 0, -1),
	wall("Cordel", 1, 0),
}

local Walls = {
	HALF = HALF,
	HEIGHT = 24,
	EDGE_U = 23, -- limite lateral da luta em 2D
	CEILING = 16, -- teto da luta em 2D, para ninguém sair da tela
	list = list,
}

-- Posição no mundo de um ponto (u, v) da parede.
function Walls.point(w: Wall, u: number, v: number, off: number): (number, number, number)
	return w.cx + w.tx * u + w.nx * off, v, w.cz + w.tz * u + w.nz * off
end

function Walls.project(w: Wall, x: number, z: number): number
	return (x - w.cx) * w.tx + (z - w.cz) * w.tz
end

return Walls
