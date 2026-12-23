--!nocheck
-- Confere Audio.luau com um Roblox de mentira: lune run tests/som
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local FILES = {
	["volume_slider.ogg"] = true,
	["action_jump_land.mp3"] = true,
	["impact_explosion_03.mp3"] = true,
	["impact_water.mp3"] = true,
	["action_jump.mp3"] = true,
}
local SEMITONES = { 0, 2, 4, 7, 9, 12 }

local function world(ids)
	local w = { now = 0, sounds = {}, later = {}, plays = 0 }
	local env = {
		game = {
			GetService = function(_, name)
				if name == "TweenService" then
					return {
						Create = function(_, s, info, goal)
							return {
								Play = function(t)
									if not t.off then
										s.Volume = goal.Volume
									end
								end,
								Cancel = function(t)
									t.off = true
								end,
							}
						end,
					}
				end
				return {}
			end,
		},
		Instance = {
			new = function(class)
				assert(class == "Sound")
				local s = { playing = false }
				function s:Play()
					s.playing = true
					w.plays += 1
					w.last = s
				end
				function s:Stop()
					s.playing = false
				end
				table.insert(w.sounds, s)
				return s
			end,
		},
		NumberRange = {
			new = function(a, b)
				assert(a < b)
				return { Min = a, Max = b }
			end,
		},
		TweenInfo = {
			new = function()
				return {}
			end,
		},
		task = {
			delay = function(t, f, ...)
				table.insert(w.later, { at = w.now + t, f = f, a = { ... } })
			end,
		},
		os = {
			clock = function()
				return w.now
			end,
		},
	}
	local function load(name)
		local e = setmetatable(table.clone(env), { __index = getfenv(0) })
		e.require = function(p)
			return load(string.sub(p, 3))
		end
		local result = luau.load(
			fs.readFile(`src/client/Controllers/{name}.luau`),
			{ debugName = name, environment = e }
		)()
		if name == "SoundIds" then
			for k, v in ids do
				result[k] = v
			end
		end
		w[name] = result
		return result
	end
	w.audio = load("Audio")
	w.audio.start()
	function w.pass(t)
		w.now += t
		for i = #w.later, 1, -1 do
			if w.later[i].at <= w.now then
				local x = table.remove(w.later, i)
				x.f(table.unpack(x.a))
			end
		end
	end
	return w
end

local function near(a, b)
	return math.abs(a - b) < 1e-6
end

-- Sem ids: sons do Roblox, sem música, e só arquivos que existem
do
	local w = world({})
	for name in w.audio.EFFECTS do
		assert(w.SoundMap.effects[name], `{name} não está em efeitos.ogg`)
		w.pass(1)
		local before = w.plays
		w.audio.play(name, 3)
		assert(w.plays > before, `{name} ficou mudo`)
	end
	for name in w.SoundMap.effects do
		assert(w.audio.EFFECTS[name], `{name} está em efeitos.ogg e ninguém toca`)
	end
	w.pass(5)
	for _, s in w.sounds do
		assert(FILES[string.match(s.SoundId, "rbxasset://sounds/(.+)")], s.SoundId)
	end
	w.audio.music("fase")
	w.audio.play("não existe")
end

-- Com ids: trecho certo, afinação, vozes limitadas, troca de música e volume
do
	local w = world({
		efeitos = "111",
		fase = "rbxassetid://222",
		chefe = "333",
		avulsos = { pulo = "444" },
	})
	for step, semi in SEMITONES do
		w.pass(1)
		w.audio.play("tom", step)
		assert(near(w.last.PlaybackSpeed, 2 ^ (semi / 12)), "nota desafinada")
		assert(
			w.last.SoundId == "rbxassetid://111"
				and w.last.PlaybackRegion.Min == w.SoundMap.effects.tom[1]
		)
	end
	w.pass(1)
	w.audio.play("pulo")
	assert(w.last.SoundId == "rbxassetid://444" and not w.last.PlaybackRegionsEnabled)
	-- dez acertos no mesmo instante: um som; luta longa: poucas vozes
	w.pass(1)
	local before = w.plays
	for _ = 1, 10 do
		w.audio.play("hit")
	end
	assert(w.plays == before + 1, "acertos juntos viraram barulho")
	local count = #w.sounds
	for _ = 1, 2000 do
		w.pass(0.1)
		w.audio.play("hit")
		w.audio.play("tom", math.random(1, 6))
		w.audio.play("shoot", 2)
	end
	assert(#w.sounds - count <= 12, "criou sons sem parar")

	local function track(id)
		for _, s in w.sounds do
			if s.SoundId == id and s.Looped then
				return s
			end
		end
	end
	local fase, chefe = track("rbxassetid://222"), track("rbxassetid://333")
	local loop = w.SoundMap.loops.fase
	assert(
		near(fase.LoopRegion.Max - fase.LoopRegion.Min, loop[2] - loop[1])
			and fase.PlaybackRegion.Max > fase.LoopRegion.Max
	)
	w.audio.music("fase")
	assert(fase.playing and fase.Volume > 0)
	w.audio.music("chefe")
	assert(chefe.playing and chefe.Volume > 0 and fase.Volume == 0 and fase.playing)
	w.pass(2)
	assert(not fase.playing, "a música antiga ficou tocando muda")
	-- vai e volta rápido: a que voltou não pode ser parada pelo relógio antigo
	w.audio.music("fase")
	w.pass(0.3)
	w.audio.music("chefe")
	w.pass(3)
	assert(chefe.playing and chefe.Volume > 0 and not fase.playing)
	w.audio.setVolumes(0, 0.8)
	assert(chefe.Volume == 0)
	w.audio.setVolumes(2, 0.8)
	assert(near(chefe.Volume, 0.75))
	w.audio.setVolumes(0.6, 0)
	w.audio.setVolumes(0.6, 0.5)
	for _, s in w.sounds do
		assert(s.Looped or near(s.Volume, 0.5))
	end
	w.audio.music(nil)
	w.pass(2)
	assert(not chefe.playing)
end
print("tudo certo")
