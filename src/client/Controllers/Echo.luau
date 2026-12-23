--!strict
-- O que se vê e se ouve do Eco da Lia: notas girando nos monstros marcados, anéis de
-- som e a onda que vai e volta. Só desenha; quem decide é Dungeon.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Dungeon = require(ReplicatedStorage.Shared.Dungeon)
local Audio = require("./Audio")
local Fx = require("./Fx")

local Echo = {}

type Ring =
	{ x: number, y: number, r: number, t: number, dur: number, wide: number, parts: { Part } }

local GOLD = Color3.fromRGB(255, 210, 74)
local TEAL = Color3.fromRGB(60, 224, 240)
local WHITE = Color3.new(1, 1, 1)
local Z = 2.6 -- à frente dos monstros
-- Bem abaixo da tela, e longe de -500: ali o Roblox começa a apagar peças.
local HIDDEN = CFrame.new(0, -200, 0)

-- Notas
local NOTE = Vector3.new(0.55, 0.55, 0.2)
local SPREAD, LIFT, SPIN = 0.95, 1.3, 2.4
-- Anéis
local SIDES = 14
local MAX_RINGS = 10
-- Onda: arco de blocos
local ARC, ARC_RADIUS, ARC_OPEN = 9, 4.2, 100

local notes: { Part } = {}
local rings: { Ring } = {}
local spare: { Ring } = {}
local arcs: { [number]: { Part } } = {}
local returned: { [number]: boolean } = {} -- ondas que já voltaram da parede
local freeArcs: { { Part } } = {}
local clock = 0
local parts: { BasePart } = {}
local frames: { CFrame } = {}

local function piece(size: Vector3, color: Color3): Part
	local p = Fx.block(size, color)
	p.CFrame = HIDDEN
	p.Parent = Workspace
	return p
end

-- O som é de Audio; fica aqui só para quem já chama.
function Echo.start() end

-- Anel de som crescendo até o raio `r`.
local function ring(x: number, y: number, r: number, dur: number, wide: number, color: Color3)
	local it: Ring
	local old = table.remove(spare)
	if old then
		it = old
	else
		if #rings >= MAX_RINGS then
			return
		end
		it = { x = 0, y = 0, r = 0, t = 0, dur = 1, wide = 0, parts = {} }
		for i = 1, SIDES do
			it.parts[i] = piece(Vector3.new(1, 0.2, 0.2), color)
		end
	end
	it.x, it.y, it.r, it.t, it.dur, it.wide = x, y, r, 0, dur, wide
	for _, p in it.parts do
		p.Color = color
	end
	table.insert(rings, it)
end

-- Uma flecha deixou nota: cada uma soa mais aguda que a anterior.
function Echo.note(count: number)
	Audio.play("tom", count)
end

-- Um golpe repetido pela floresta.
function Echo.pulse(at: Vector3, step: number)
	ring(at.X, at.Y, 2.4, 0.28, 0.24, TEAL)
	Audio.play("eco", step)
end

function Echo.chorus(at: Vector3, radius: number, order: number)
	ring(at.X, at.Y, radius, 0.5, 0.45, GOLD)
	ring(at.X, at.Y, radius * 0.6, 0.38, 0.3, TEAL)
	Audio.play("coro", (order - 1) % 5 + 1)
end

-- Lia toca a corda: anel pequeno na mão, antes do especial.
function Echo.pluck(at: Vector3)
	ring(at.X, at.Y, 3.2, 0.35, 0.3, WHITE)
	Audio.play("corda_forte")
end

local away: { [BasePart]: boolean } = {} -- já está guardada: não precisa mover de novo

local function put(part: BasePart, cf: CFrame)
	if cf == HIDDEN then
		if away[part] then
			return
		end
		away[part] = true
	else
		away[part] = nil
	end
	table.insert(parts, part)
	table.insert(frames, cf)
end

local function drawNotes(d: Dungeon.Dungeon)
	local used = 0
	for _, m in d.mobs do
		local count = m.notes
		if count > 0 and m.state ~= "dead" then
			local top = m.y + Config.MOBS[m.kind].height + LIFT
			-- prestes a sumir, as notas piscam
			local fading = m.noteT < 1.2 and math.sin(clock * 22) > 0.3
			for i = 1, count do
				used += 1
				local p = notes[used]
				if not p then
					p = piece(NOTE, GOLD)
					notes[used] = p
				end
				p.Color = if count >= 5 then WHITE else GOLD
				local x = m.x + (i - (count + 1) / 2) * SPREAD
				local y = top + math.sin(clock * 5 + i * 0.9) * 0.18
				put(
					p,
					if fading
						then HIDDEN
						else CFrame.new(x, y, Z) * CFrame.Angles(
							0,
							math.sin(clock * SPIN + i) * 0.6,
							math.pi / 4
						)
				)
			end
		end
	end
	for i = used + 1, #notes do
		put(notes[i], HIDDEN)
	end
end

local function drawRings(dt: number)
	for i = #rings, 1, -1 do
		local it = rings[i]
		it.t += dt
		local k = it.t / it.dur
		if k >= 1 then
			table.remove(rings, i)
			table.insert(spare, it)
			for _, p in it.parts do
				put(p, HIDDEN)
			end
			continue
		end
		local r = it.r * (1 - (1 - k) ^ 2)
		local side = 2 * r * math.tan(math.pi / SIDES) + 0.05
		local size = Vector3.new(side, it.wide * (1 - k * 0.7), 0.2)
		for n, p in it.parts do
			local a = n / SIDES * 2 * math.pi
			p.Size = size
			put(p, CFrame.new(it.x, it.y, Z) * CFrame.Angles(0, 0, a) * CFrame.new(0, r, 0))
		end
	end
end

-- A flecha é som: três riscos em pé atrás da ponta, vibrando.
local RIBS, RIB_GAP = 3, 0.75
local ribs: { Part } = {}

local function drawArrows(d: Dungeon.Dungeon, lift: (Dungeon.Shot) -> number)
	local used = 0
	for _, s in d.shots do
		if s.friendly and s.kind ~= "wave" then
			local angle = math.atan2(s.vy, s.vx)
			local strong = s.kind ~= "arrow"
			local at = CFrame.new(s.x, s.y + lift(s), 1.6) * CFrame.Angles(0, 0, angle)
			for i = 1, RIBS do
				used += 1
				local p = ribs[used]
				if not p then
					p = piece(Vector3.one, TEAL)
					ribs[used] = p
				end
				local tall = (if strong then 2.2 else 1.3) * (1 - (i - 1) * 0.24)
				tall *= 1 + math.sin(clock * 40 + i * 2) * 0.22
				p.Size = Vector3.new(0.16, tall, 0.16)
				p.Color = if strong then GOLD else TEAL
				put(p, at * CFrame.new(-i * RIB_GAP, 0, 0))
			end
		end
	end
	for i = used + 1, #ribs do
		put(ribs[i], HIDDEN)
	end
end

local seen: { [number]: boolean } = {}

local function arcOf(id: number): { Part }
	local known: { Part }? = arcs[id]
	if known then
		return known
	end
	local set = table.remove(freeArcs) or {}
	for i = #set + 1, ARC do
		set[i] = piece(Vector3.new(0.9, 0.4, 0.3), TEAL)
	end
	arcs[id] = set
	return set
end

local function drawWaves(d: Dungeon.Dungeon)
	table.clear(seen)
	for _, s in d.shots do
		if s.kind == "wave" then
			seen[s.id] = true
			if not arcs[s.id] then
				Audio.play("onda_vai")
			elseif s.back and not returned[s.id] then
				returned[s.id] = true
				Audio.play("onda_volta")
			end
			local dir = if s.vx < 0 then -1 else 1
			local color = if s.back then GOLD else TEAL
			for i, p in arcOf(s.id) do
				local a = math.rad((i - (ARC + 1) / 2) / (ARC - 1) * ARC_OPEN)
				local grow = 1 + math.sin(clock * 18) * 0.05
				p.Color = color
				-- o arco fica com o meio na posição da onda
				local x = s.x + (math.cos(a) - 1) * ARC_RADIUS * dir * grow
				local y = s.y + math.sin(a) * ARC_RADIUS * grow
				put(p, CFrame.new(x, y, Z) * CFrame.Angles(0, 0, a * dir + math.pi / 2))
			end
		end
	end
	for id, set in arcs do
		if not seen[id] then
			for _, p in set do
				put(p, HIDDEN)
			end
			table.insert(freeArcs, set)
			arcs[id], returned[id] = nil, nil
		end
	end
end

-- `lift`: quanto a flecha é desenhada acima da altura das regras (ver Game.luau).
function Echo.update(d: Dungeon.Dungeon, dt: number, lift: (Dungeon.Shot) -> number)
	clock += dt
	table.clear(parts)
	table.clear(frames)
	drawNotes(d)
	drawRings(dt)
	drawWaves(d)
	drawArrows(d, lift)
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return Echo
