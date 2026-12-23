--!strict
-- Regras da luta. Não usa nada do Roblox: só recebe comandos e avança o tempo.
-- Por isso dá para testar fora do Studio e, no futuro, rodar igual no servidor
-- (que é onde o PvP precisa ser decidido).

local Config = require("./Config")
local Walls = require("./Walls")

export type Input = {
	mx: number, -- direção no mundo (3D)
	mz: number,
	side: number, -- esquerda/direita na parede (2D)
	attack: boolean,
	dodge: boolean,
	special: boolean,
}

export type State = "idle" | "attack" | "dodge" | "stun" | "launched" | "stuck" | "down" | "ko"

export type Fighter = {
	id: number,
	hp: number,
	maxHp: number,
	meter: number,
	power: number, -- multiplicador de dano
	speed: number, -- multiplicador de velocidade
	telegraph: number, -- atraso extra no 1º golpe e no arremesso (usado pelo bot)

	x: number,
	y: number,
	z: number,
	vx: number,
	vy: number,
	vz: number,
	dx: number,
	dz: number,

	u: number,
	v: number,
	vu: number,
	vv: number,
	dir: number,
	air: boolean,
	bounced: boolean,

	state: State,
	t: number,
	dur: number,
	atk: string?,
	hitDone: boolean,
	landed: boolean, -- o golpe atual acertou
	inv: number,
	dodgeCd: number,
	combo: number, -- golpes seguidos que este lutador tomou
	moving: boolean,

	bufA: number,
	bufD: number,
	bufS: number,
	aimX: number,
	aimZ: number,
	side: number,

	fromX: number,
	fromY: number,
	fromZ: number,
}

export type Phase = "arena" | "toWall" | "wall" | "toArena" | "over"

export type Event = {
	kind: string,
	id: number,
	x: number,
	y: number,
	z: number,
	amount: number,
	atk: string?,
}

export type Fight = {
	phase: Phase,
	phaseT: number,
	wall: number,
	wallTime: number,
	freeze: number,
	slow: number,
	time: number,
	winner: number,
	fighters: { Fighter },
	events: { Event },
}

local A = Config.ATTACKS
local LIMIT = Walls.HALF - 1.4
local WALL_OFF = 0.3

local Fight = {}

function Fight.noInput(): Input
	return { mx = 0, mz = 0, side = 0, attack = false, dodge = false, special = false }
end

local function newFighter(id: number, hp: number, maxHp: number, z: number): Fighter
	return {
		id = id,
		hp = hp,
		maxHp = maxHp,
		meter = 0,
		power = 1,
		speed = 1,
		telegraph = 0,
		x = 0,
		y = 0,
		z = z,
		vx = 0,
		vy = 0,
		vz = 0,
		dx = 0,
		dz = if z > 0 then -1 else 1,
		u = 0,
		v = 0,
		vu = 0,
		vv = 0,
		dir = 1,
		air = false,
		bounced = false,
		state = "idle",
		t = 0,
		dur = 0,
		atk = nil,
		hitDone = false,
		landed = false,
		inv = 0,
		dodgeCd = 0,
		combo = 0,
		moving = false,
		bufA = 0,
		bufD = 0,
		bufS = 0,
		aimX = 0,
		aimZ = 0,
		side = 0,
		fromX = 0,
		fromY = 0,
		fromZ = 0,
	}
end

function Fight.new(playerHp: number, playerMax: number, foeHp: number): Fight
	return {
		phase = "arena",
		phaseT = 0,
		wall = 1,
		wallTime = 0,
		freeze = 0,
		slow = 0,
		time = 0,
		winner = 0,
		fighters = {
			newFighter(1, playerHp, playerMax, 9),
			newFighter(2, foeHp, foeHp, -9),
		},
		events = {},
	}
end

local function emit(fight: Fight, kind: string, f: Fighter, amount: number?, atk: string?)
	table.insert(fight.events, {
		kind = kind,
		id = f.id,
		x = f.x,
		y = f.y + 3,
		z = f.z,
		amount = amount or 0,
		atk = atk,
	})
end

local function setState(f: Fighter, state: State, dur: number)
	f.state = state
	f.t = 0
	f.dur = dur
	if state ~= "attack" then
		f.atk = nil
	end
end

local function idle(f: Fighter)
	setState(f, "idle", 0)
	f.combo = 0
end

local function gain(f: Fighter, amount: number)
	f.meter = math.min(Config.METER_MAX, f.meter + amount)
end

local function faceFoe(f: Fighter, foe: Fighter)
	local dx, dz = foe.x - f.x, foe.z - f.z
	local len = math.sqrt(dx * dx + dz * dz)
	if len > 0.1 then
		f.dx, f.dz = dx / len, dz / len
	end
end

local function place(fight: Fight, f: Fighter)
	local w = Walls.list[fight.wall]
	f.x, f.y, f.z = Walls.point(w, f.u, f.v, WALL_OFF)
	f.dx, f.dz = w.tx * f.dir, w.tz * f.dir
end

local function startAttack(f: Fighter, name: string)
	local def = A[name]
	setState(f, "attack", def.startup + def.active + def.recover)
	f.atk = name
	f.hitDone = false
	f.landed = false
	f.bufA = 0
end

-- Atraso visível antes de golpes do bot, para o jogador poder reagir.
function Fight.windup(f: Fighter): number
	if f.atk == "a1" or f.atk == "a4" or f.atk == "s3" or f.atk == "w1" or f.atk == "ws" then
		return f.telegraph
	end
	return 0
end

local function finish(fight: Fight, loser: Fighter, u: number, v: number)
	fight.phase = "over"
	fight.phaseT = 0
	fight.winner = 3 - loser.id
	fight.freeze = 0.3
	loser.u, loser.v = u, math.clamp(v, 0.6, 12)
	place(fight, loser)
	setState(loser, "ko", 0)
	local winner = fight.fighters[fight.winner]
	idle(winner)
	winner.moving = false
	emit(fight, "ko", loser)
end

local function enterWall(fight: Fight, victim: Fighter, attacker: Fighter)
	local overX = math.abs(victim.x) >= math.abs(victim.z)
	for i, w in Walls.list do
		local hit = if overX then w.nx * victim.x < 0 else w.nz * victim.z < 0
		if hit then
			fight.wall = i
		end
	end
	local w = Walls.list[fight.wall]
	local vu = math.clamp(Walls.project(w, victim.x, victim.z), -18, 18)

	if victim.hp <= 0 then
		finish(fight, victim, vu, victim.y + 1)
		return
	end

	victim.hp = math.max(1, victim.hp - Config.SPLAT_DAMAGE)
	victim.u, victim.v, victim.vu, victim.vv = vu, math.max(victim.y, 3), 0, 0
	victim.air, victim.bounced = true, false
	setState(victim, "stuck", Config.TO_WALL)

	local au = Walls.project(w, attacker.x, attacker.z)
	local s = if vu >= au then 1 else -1
	if vu - s * 6 > Walls.EDGE_U or vu - s * 6 < -Walls.EDGE_U then
		s = -s
	end
	attacker.fromX, attacker.fromY, attacker.fromZ = attacker.x, attacker.y, attacker.z
	attacker.u, attacker.v, attacker.vu, attacker.vv = vu - s * 6, 0, 0, 0
	attacker.dir, victim.dir = s, -s
	attacker.air = false
	idle(attacker)
	place(fight, victim)

	fight.phase = "toWall"
	fight.phaseT = 0
	fight.wallTime = Config.WALL_TIME
	fight.freeze = 0.12
	emit(fight, "splat", victim, Config.SPLAT_DAMAGE)
end

local function leaveWall(fight: Fight, thrown: Fighter?)
	local w = Walls.list[fight.wall]
	local a, b = fight.fighters[1], fight.fighters[2]
	-- afasta os dois se estiverem grudados
	if math.abs(a.u - b.u) < 7 then
		local mid, s = (a.u + b.u) / 2, if a.u >= b.u then 1 else -1
		mid = math.clamp(mid, -16, 16)
		a.u, b.u = mid + 3.5 * s, mid - 3.5 * s
	end
	for _, f in fight.fighters do
		f.fromX, f.fromY, f.fromZ = f.x, f.y, f.z
		f.vu, f.vv, f.vx, f.vy, f.vz = 0, 0, 0, 0, 0
		f.inv = Config.TO_ARENA + 0.4
		idle(f)
		local off = if f == thrown then 16 else 7
		f.x, _, f.z = Walls.point(w, math.clamp(f.u, -20, 20), 0, off)
		f.y = 0
	end
	if thrown then
		setState(thrown, "down", Config.TO_ARENA + 0.45)
	end
	fight.phase = "toArena"
	fight.phaseT = 0
end

local function launch(victim: Fighter, dx: number, dz: number, speed: number)
	victim.vx, victim.vz, victim.vy = dx * speed, dz * speed, 14
	victim.dx, victim.dz = -dx, -dz
	victim.y = math.max(victim.y, 0.5)
	setState(victim, "launched", 0)
end

local function applyHit(fight: Fight, f: Fighter, foe: Fighter, name: string)
	local def = A[name]
	local scale = math.max(Config.COMBO_MIN, 1 - Config.COMBO_DECAY * foe.combo)
	local damage = math.max(1, math.floor(def.damage * scale * f.power + 0.5))
	foe.hp = math.max(0, foe.hp - damage)
	foe.combo += 1
	f.landed = true
	gain(f, Config.METER_HIT)
	gain(foe, Config.METER_HURT)
	fight.freeze = def.freeze
	emit(fight, "hit", foe, damage, name)

	if fight.phase == "arena" then
		local dx, dz = f.dx, f.dz
		if foe.hp <= 0 then
			launch(foe, dx, dz, Config.KO_LAUNCH)
			fight.slow = 0.5
			emit(fight, "launch", foe)
		elseif def.launch then
			-- segurando uma direção, você escolhe a parede
			if math.abs(f.aimX) + math.abs(f.aimZ) > 0.3 then
				dx, dz = f.aimX, f.aimZ
				f.dx, f.dz = dx, dz
			end
			launch(foe, dx, dz, def.launch)
			emit(fight, "launch", foe)
		else
			local push = def.push or 0
			foe.vx, foe.vz = dx * push, dz * push
			foe.dx, foe.dz = -f.dx, -f.dz
			setState(foe, "stun", def.stun * scale)
		end
		return
	end

	if foe.hp <= 0 then
		finish(fight, foe, foe.u, foe.v)
		return
	end
	if def.rip then
		emit(fight, "rip", foe)
		leaveWall(fight, foe)
		return
	end
	local kv = def.kv or 0
	foe.vu = f.dir * (def.ku or 0)
	foe.dir = -f.dir
	foe.bounced = false
	if kv ~= 0 or foe.air then
		foe.vv = if kv ~= 0 then kv else 12
		foe.air = true
	end
	setState(foe, "stun", def.stun * scale)
end

local function tryHit(fight: Fight, f: Fighter, foe: Fighter, name: string)
	local def = A[name]
	local reach: boolean
	if fight.phase == "arena" then
		local dx, dz = foe.x - f.x, foe.z - f.z
		local dist = math.sqrt(dx * dx + dz * dz)
		reach = dist <= def.range and (dist < 2.5 or (dx * f.dx + dz * f.dz) / dist > 0.35)
	else
		local du = (foe.u - f.u) * f.dir
		reach = du > -2.5 and du <= def.range and math.abs(foe.v - f.v) <= (def.height or 5)
	end
	if not reach then
		return
	end
	if foe.state == "dodge" and foe.inv > 0 then
		f.hitDone = true
		fight.slow = Config.PERFECT_SLOW
		gain(foe, Config.METER_PERFECT)
		foe.dodgeCd = 0
		foe.bufD = 0
		-- quem errou fica aberto: é a recompensa por esquivar na hora certa
		f.combo = 0
		f.vx, f.vz = 0, 0
		setState(f, "stun", Config.PERFECT_STUN)
		emit(fight, "perfect", foe)
		return
	end
	if
		foe.inv > 0
		or foe.state == "down"
		or foe.state == "launched"
		or foe.state == "stuck"
		or foe.state == "ko"
	then
		return
	end
	f.hitDone = true
	applyHit(fight, f, foe, name)
end

local function burst(fight: Fight, f: Fighter, foe: Fighter)
	f.meter -= Config.METER_COST
	f.bufS = 0
	idle(f)
	f.inv = 0.7
	foe.combo = 0
	if fight.phase == "wall" then
		local s = if foe.u >= f.u then 1 else -1
		foe.vu, foe.vv, foe.air, foe.bounced = s * 32, 24, true, false
	else
		faceFoe(f, foe)
		foe.vx, foe.vz = f.dx * 34, f.dz * 34
	end
	setState(foe, "stun", 0.6)
	fight.freeze = 0.16
	emit(fight, "burst", f)
end

local function stepAttack(fight: Fight, f: Fighter, foe: Fighter, dt: number)
	local name = f.atk :: string
	local def = A[name]
	local wall = fight.phase == "wall"
	-- o atraso do bot entra antes do golpe começar de fato
	local t = f.t - Fight.windup(f)

	local lunge = 0
	if t >= 0 and t <= def.startup + def.active and not f.hitDone then
		local dist = if wall
			then (foe.u - f.u) * f.dir
			else math.sqrt((foe.x - f.x) ^ 2 + (foe.z - f.z) ^ 2)
		if dist > 3.6 then
			lunge = def.lunge
		end
	end
	if wall then
		f.vu = f.dir * lunge
		if f.air and t < def.startup + def.active then
			-- segura no ar e acompanha a altura do inimigo
			f.vv = math.clamp((foe.v - f.v) * 8, -20, 30)
		end
	else
		f.vx, f.vz = f.dx * lunge, f.dz * lunge
	end

	if t >= def.startup and t <= def.startup + def.active and not f.hitDone then
		tryHit(fight, f, foe, name)
		if fight.phase ~= "arena" and fight.phase ~= "wall" then
			return
		end
	end

	if f.state ~= "attack" then
		return
	end
	if t > def.startup + def.active or f.hitDone then
		local nextName = def.next
		if f.bufA > 0 and nextName and t > def.startup + 0.05 then
			if nextName == "j1" and not f.air then
				if not f.landed then
					return
				end
				f.vv, f.air = Config.SUPER_JUMP, true
				emit(fight, "jump", f)
			end
			if not wall then
				faceFoe(f, foe)
			elseif foe.u ~= f.u then
				f.dir = if foe.u > f.u then 1 else -1
			end
			startAttack(f, nextName)
			return
		end
		if f.bufD > 0 and f.dodgeCd <= 0 then
			idle(f)
			return
		end
	end
	if t >= def.startup + def.active + def.recover then
		idle(f)
	end
end

local function act(fight: Fight, f: Fighter, foe: Fighter)
	local wall = fight.phase == "wall"
	if f.bufS > 0 and f.meter >= Config.METER_COST then
		f.bufS = 0
		f.meter -= Config.METER_COST
		if wall then
			f.dir = if foe.u >= f.u then 1 else -1
			startAttack(f, "ws")
		else
			faceFoe(f, foe)
			startAttack(f, "s3")
		end
		emit(fight, "special", f)
		return
	end
	if f.bufA > 0 then
		if wall then
			f.dir = if foe.u >= f.u then 1 else -1
			startAttack(f, if f.air then "j1" else "w1")
		else
			faceFoe(f, foe)
			startAttack(f, "a1")
		end
		emit(fight, if f.telegraph > 0 then "telegraph" else "swing", f)
		return
	end
	if f.bufD > 0 then
		if wall then
			if not f.air then
				f.bufD = 0
				f.air, f.vv = true, Config.JUMP
				emit(fight, "jump", f)
			end
		elseif f.dodgeCd <= 0 then
			f.bufD = 0
			if math.abs(f.aimX) + math.abs(f.aimZ) > 0.3 then
				f.dx, f.dz = f.aimX, f.aimZ
			else
				faceFoe(f, foe)
				f.dx, f.dz = -f.dx, -f.dz
			end
			setState(f, "dodge", Config.DODGE_TIME)
			f.inv = Config.DODGE_INV
			f.dodgeCd = Config.DODGE_TIME + Config.DODGE_CD
			emit(fight, "dodge", f)
		end
	end
end

local function stepArena(fight: Fight, f: Fighter, foe: Fighter, dt: number)
	f.moving = false
	if f.state == "idle" then
		act(fight, f, foe)
		if f.state == "idle" then
			local speed = Config.RUN_3D * f.speed
			f.vx, f.vz = f.aimX * speed, f.aimZ * speed
			f.moving = math.abs(f.aimX) + math.abs(f.aimZ) > 0.15
			if f.moving then
				local len = math.sqrt(f.aimX * f.aimX + f.aimZ * f.aimZ)
				f.dx, f.dz = f.aimX / len, f.aimZ / len
			else
				faceFoe(f, foe)
			end
		end
	elseif f.state == "attack" then
		stepAttack(fight, f, foe, dt)
	elseif f.state == "dodge" then
		f.vx, f.vz = f.dx * Config.DODGE_SPEED, f.dz * Config.DODGE_SPEED
		if f.t >= f.dur then
			idle(f)
		end
	elseif f.state == "stun" then
		local drag = math.exp(-5 * dt)
		f.vx *= drag
		f.vz *= drag
		if f.bufS > 0 and f.meter >= Config.METER_COST and f.hp > 0 then
			burst(fight, f, foe)
		elseif f.t >= f.dur then
			idle(f)
		end
	elseif f.state == "launched" then
		f.vy -= Config.GRAVITY_3D * dt
		f.y += f.vy * dt
		if f.hp <= 0 then
			f.y = math.max(f.y, 1) -- nocauteado sempre chega na parede
		elseif f.y <= 0 then
			f.y, f.vy, f.vx, f.vz = 0, 0, f.vx * 0.25, f.vz * 0.25
			setState(f, "down", 0.45)
			emit(fight, "land", f)
		end
	elseif f.state == "down" then
		local drag = math.exp(-6 * dt)
		f.vx *= drag
		f.vz *= drag
		if f.t >= f.dur then
			idle(f)
			f.inv = math.max(f.inv, 0.45)
		end
	end
	if fight.phase ~= "arena" then
		return
	end

	f.x += f.vx * dt
	f.z += f.vz * dt
	if f.state == "launched" and (math.abs(f.x) > LIMIT or math.abs(f.z) > LIMIT) then
		f.x, f.z = math.clamp(f.x, -LIMIT, LIMIT), math.clamp(f.z, -LIMIT, LIMIT)
		enterWall(fight, f, foe)
		return
	end
	f.x, f.z = math.clamp(f.x, -LIMIT, LIMIT), math.clamp(f.z, -LIMIT, LIMIT)
end

local function stepWall(fight: Fight, f: Fighter, foe: Fighter, dt: number)
	f.moving = false
	if f.state == "idle" then
		act(fight, f, foe)
		if f.state == "idle" then
			f.vu = f.side * Config.RUN_2D * f.speed
			f.moving = math.abs(f.side) > 0.15
			if f.moving then
				f.dir = if f.side > 0 then 1 else -1
			end
		end
	elseif f.state == "attack" then
		stepAttack(fight, f, foe, dt)
	elseif f.state == "stun" then
		if not f.air then
			f.vu *= math.exp(-6 * dt)
		end
		if f.bufS > 0 and f.meter >= Config.METER_COST then
			burst(fight, f, foe)
		elseif f.t >= f.dur then
			idle(f)
		end
	elseif f.state == "down" then
		f.vu = 0
		if f.t >= f.dur then
			idle(f)
			f.inv = math.max(f.inv, 0.35)
		end
	end
	if fight.phase ~= "wall" then
		return
	end

	f.u += f.vu * dt
	if math.abs(f.u) > Walls.EDGE_U then
		f.u = math.clamp(f.u, -Walls.EDGE_U, Walls.EDGE_U)
		if f.state == "stun" then
			f.vu *= -0.6
		end
	end
	if f.air then
		local g = if f.state == "stun" then Config.GRAVITY_STUN else Config.GRAVITY_2D
		f.vv -= g * dt
		f.v += f.vv * dt
		if f.v > Walls.CEILING then
			f.v, f.vv = Walls.CEILING, math.min(f.vv, 0)
		end
		if f.v <= 0 then
			f.v = 0
			if f.state == "stun" then
				if f.vv < -50 and not f.bounced then
					f.vv, f.bounced = 26, true
					emit(fight, "bounce", f)
				else
					f.air, f.vv, f.vu = false, 0, 0
					setState(f, "down", 0.35)
					emit(fight, "land", f)
				end
			else
				f.air, f.vv = false, 0
				if f.state == "attack" then
					idle(f)
				end
			end
		end
	end
	place(fight, f)
end

local function separate(fight: Fight)
	local a, b = fight.fighters[1], fight.fighters[2]
	local function solid(f: Fighter): boolean
		return f.state == "idle" or f.state == "attack" or f.state == "stun"
	end
	if not solid(a) or not solid(b) then
		return
	end
	if fight.phase == "arena" then
		local dx, dz = b.x - a.x, b.z - a.z
		local d = math.sqrt(dx * dx + dz * dz)
		if d < 3.4 then
			if d < 0.01 then
				dx, dz, d = 1, 0, 1
			end
			local push = (3.4 - d) / 2
			a.x -= dx / d * push
			a.z -= dz / d * push
			b.x += dx / d * push
			b.z += dz / d * push
		end
	elseif fight.phase == "wall" and math.abs(a.v - b.v) < 4 then
		local du = b.u - a.u
		if math.abs(du) < 3 then
			local s = if du >= 0 then 1 else -1
			local push = (3 - math.abs(du)) / 2
			a.u -= s * push
			b.u += s * push
			place(fight, a)
			place(fight, b)
		end
	end
end

local function smooth(k: number): number
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end

-- Lugar onde o lutador deve ser desenhado (nas transições ele viaja).
function Fight.drawPos(fight: Fight, f: Fighter): (number, number, number)
	local travel, hop = 1, 0
	if fight.phase == "toWall" and f.state ~= "stuck" then
		travel, hop = smooth(fight.phaseT / Config.TO_WALL), 5
		local x, y, z = Walls.point(Walls.list[fight.wall], f.u, f.v, WALL_OFF)
		local arc = math.sin(travel * math.pi) * hop
		return f.fromX + (x - f.fromX) * travel,
			f.fromY + (y - f.fromY) * travel + arc,
			f.fromZ + (z - f.fromZ) * travel
	elseif fight.phase == "toArena" then
		travel, hop = smooth(fight.phaseT / Config.TO_ARENA), 4
		local arc = math.sin(travel * math.pi) * hop
		return f.fromX + (f.x - f.fromX) * travel,
			f.fromY + (f.y - f.fromY) * travel + arc,
			f.fromZ + (f.z - f.fromZ) * travel
	end
	return f.x, f.y, f.z
end

function Fight.step(fight: Fight, inputs: { Input }, realDt: number)
	for i, f in fight.fighters do
		local inp = inputs[i]
		local len = math.sqrt(inp.mx * inp.mx + inp.mz * inp.mz)
		local k = if len > 1 then 1 / len else 1
		f.aimX, f.aimZ = inp.mx * k, inp.mz * k
		f.side = math.clamp(inp.side, -1, 1)
		f.bufA = if inp.attack then Config.BUFFER else f.bufA - realDt
		f.bufD = if inp.dodge then Config.BUFFER else f.bufD - realDt
		f.bufS = if inp.special then Config.BUFFER else f.bufS - realDt
	end

	if fight.freeze > 0 then
		fight.freeze -= realDt
		return
	end
	local dt = realDt
	if fight.slow > 0 then
		fight.slow -= realDt
		dt *= Config.SLOW_SCALE
	end
	fight.time += dt
	fight.phaseT += dt
	if fight.phase == "over" then
		-- o vencedor termina de cair
		local w = fight.fighters[fight.winner]
		w.t += dt
		if w.air then
			w.vv -= Config.GRAVITY_2D * dt
			w.v = math.max(0, w.v + w.vv * dt)
			w.air = w.v > 0
			place(fight, w)
		end
		return
	end

	local a, b = fight.fighters[1], fight.fighters[2]
	for _, f in fight.fighters do
		f.t += dt
		f.inv = math.max(0, f.inv - dt)
		f.dodgeCd = math.max(0, f.dodgeCd - dt)
	end

	if fight.phase == "arena" then
		stepArena(fight, a, b, dt)
		if fight.phase == "arena" then
			stepArena(fight, b, a, dt)
		end
	elseif fight.phase == "wall" then
		stepWall(fight, a, b, dt)
		if fight.phase == "wall" then
			stepWall(fight, b, a, dt)
		end
		if fight.phase == "wall" then
			fight.wallTime -= dt
			-- espera o combo terminar antes de descolar
			local busy = (a.state == "stun" or b.state == "stun") and fight.wallTime > -1.5
			if fight.wallTime <= 0 and not busy then
				emit(fight, "peel", a)
				leaveWall(fight, nil)
			end
		end
	elseif fight.phase == "toWall" then
		if fight.phaseT >= Config.TO_WALL then
			fight.phase = "wall"
			for _, f in fight.fighters do
				if f.state == "stuck" then
					setState(f, "stun", 0.75)
				end
				place(fight, f)
			end
			emit(fight, "wallstart", a)
		end
	elseif fight.phase == "toArena" then
		if fight.phaseT >= Config.TO_ARENA then
			fight.phase = "arena"
			for _, f in fight.fighters do
				if f.state == "idle" then
					faceFoe(f, if f == a then b else a)
				end
			end
		end
	end
	separate(fight)
end

return Fight
