local R = require("@lune/roblox")
local luau = require("@lune/luau")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local ROOT = "../../src/" -- rode de dentro de ferramentas/simulador
local FROM, TO, OUT, SCRIPT, TOUCH = tonumber(process.args[1]), tonumber(process.args[2]), process.args[3], process.args[4] or "fight", process.args[5] == "touch"

local function intern(t) return setmetatable({}, { __index = function(self, k) local v = t[k]; rawset(self, k, v); return v end }) end
local Enum = setmetatable({}, { __index = function(self, k) local v = intern((R.Enum :: any)[k]); rawset(self, k, v); return v end })
local function signal()
	local s = { list = {} }
	function s:Connect(f) table.insert(s.list, f); return { Disconnect = function() end } end
	function s:Fire(...) for _, f in s.list do f(...) end end
	function s:Wait() end
	return s
end

local now, queue, tweens = 0, {}, {}
local task = {
	delay = function(t, f, ...) table.insert(queue, { t = now + t, f = f, a = { ... } }) end,
	defer = function(f, ...) f(...) end, spawn = function(f, ...) f(...) end,
}

local IS = { Part = { "BasePart", "Part" }, Folder = { "Folder" }, Highlight = { "Highlight" } }
local all = {}
local INST = {}
local VALID = {} -- propriedades conhecidas por classe, para acusar erro de digitação
local function set(l) local t = {} for w in string.gmatch(l, "%S+") do t[w] = true end return t end
local GUI = "Name Parent Position Size AnchorPoint BackgroundColor3 BackgroundTransparency BorderSizePixel Visible Active SizeConstraint ZIndex "
VALID.Part = set("Shape Name Parent Anchored CanCollide CanQuery CanTouch CastShadow Material TopSurface BottomSurface Size CFrame Color Transparency LocalTransparencyModifier")
VALID.Folder = set("Name Parent"); VALID.Model = set("Name Parent")
VALID.Highlight = set("Name Parent DepthMode FillColor FillTransparency OutlineColor OutlineTransparency Enabled")
VALID.Frame = set(GUI .. "Rotation ClipsDescendants LayoutOrder"); VALID.TextLabel = set(GUI .. "Rotation Font Text TextScaled TextColor3 TextTransparency TextXAlignment")
VALID.UIStroke = set("Name Parent Color Thickness"); VALID.UICorner = set("Name Parent CornerRadius")
VALID.ScreenGui = set("Name Parent IgnoreGuiInset ResetOnSpawn"); VALID.Sound = set("Name Parent SoundId Volume PlaybackSpeed TimePosition")
local function new(class)
	assert(VALID[class], "classe " .. class)
	local self = { class = class, kids = {}, props = { Name = class, Enabled = true, Visible = true, Transparency = 0, LocalTransparencyModifier = 0, BackgroundTransparency = 0, TextTransparency = 0 }, attrs = {}, InputBegan = signal() }
	if class == "Part" then self.props.CFrame = R.CFrame.new(); self.props.Size = R.Vector3.one end
	local px = {}
	local st = self
	local methods = {}
	function methods:GetChildren() return table.clone(self_kids(px)) end
	function methods:GetDescendants() local o = {} local function go(i) for _, k in INST[i].kids do table.insert(o, k); go(k) end end go(px); return o end
	function methods:IsA(c) return c == class or (IS[class] ~= nil and table.find(IS[class], c) ~= nil) end
	function methods:Destroy() px.Parent = nil end
	function methods:SetAttribute(k, v) st.attrs[k] = v end
	function methods:GetAttribute(k) return st.attrs[k] end
	function methods:WaitForChild() return px end
	function methods:Play() end
	INST[px] = self
	setmetatable(px, {
		__index = function(_, k)
			if methods[k] then return methods[k] end
			if k == "InputBegan" then return self.InputBegan end
			if k == "AbsoluteSize" then return R.Vector2.new(200, 200) end
			if k == "AbsolutePosition" then return R.Vector2.new(0, 0) end
			assert(VALID[class][k], `{class}.{k} não existe`)
			return self.props[k]
		end,
		__newindex = function(_, k, v)
			assert(VALID[class][k], `{class}.{k} não existe`)
			if k == "Parent" then
				if self.props.Parent and INST[self.props.Parent] then local ks = INST[self.props.Parent].kids; local i = table.find(ks, px); if i then table.remove(ks, i) end end
				if v then table.insert(INST[v].kids, px) end
			end
			self.props[k] = v
		end,
	})
	return px
end
function self_kids(px) return INST[px].kids end

VALID.Workspace = set("Name Parent CurrentCamera"); VALID.PlayerGui = set("Name Parent"); VALID.SoundService = set("Name Parent")
local W, H = 1280, 720
local cam = { ViewportSize = R.Vector2.new(W, H), CFrame = R.CFrame.new(), FieldOfView = 70 }
function cam:WorldToViewportPoint(p)
	local l = cam.CFrame:PointToObjectSpace(p)
	local k = H / 2 / math.tan(math.rad(cam.FieldOfView / 2))
	return R.Vector3.new(W / 2 + l.X / -l.Z * k, H / 2 - l.Y / -l.Z * k, -l.Z), l.Z < 0
end
local workspace_ = new("Workspace"); workspace_.CurrentCamera = cam
local realIndex = getmetatable(workspace_).__index
getmetatable(workspace_).__index = function(t, k)
	if k == "BulkMoveTo" then return function(_, parts, frames) assert(#parts == #frames); for i, p in parts do p.CFrame = frames[i] end end end
	return realIndex(t, k)
end
local playerGui, sound = new("PlayerGui"), new("SoundService")
local keys, step = {}, nil
local UIS = { InputBegan = signal(), InputChanged = signal(), InputEnded = signal(), TouchEnabled = TOUCH, MouseEnabled = not TOUCH, WindowFocusReleased = signal(), TouchEnded = signal(), TouchStarted = signal(), IsKeyDown = function(_, k) return keys[k] == true end }
local shared_ = {}
local services = {
	Workspace = workspace_, SoundService = sound, UserInputService = UIS,
	Players = { LocalPlayer = { DisplayName = "Chaser", Name = "Chaser", WaitForChild = function() return playerGui end } },
	RunService = { BindToRenderStep = function(_, _, _, f) step = f end },
	ReplicatedStorage = { Shared = setmetatable({}, { __index = function(_, k) return "shared/" .. k end }) },
	TweenService = { Create = function(_, inst, info, goal)
		local tw = {}
		function tw:Cancel() tw.off = true end
		function tw:Play() local from = {} for k in goal do from[k] = inst[k] end; table.insert(tweens, { tw = tw, i = inst, from = from, goal = goal, t = 0, d = info.Time }) end
		return tw
	end },
}
local CF = setmetatable({ lookAt = function(p, t)
	local z = (p - t).Unit; local x = R.Vector3.new(0, 1, 0):Cross(z).Unit
	return R.CFrame.fromMatrix(p, x, z:Cross(x), z)
end }, { __index = R.CFrame })
local env
local CAP: any
local cache = {}
local function load(path)
	if cache[path] then return cache[path] end
	local src = fs.readFile(ROOT .. path .. ".luau")
	local dir = string.match(path, "^(.*)/")
	local e = table.clone(env)
	e.require = function(p) p = string.gsub(p, "^%./", dir .. "/"); return load(p) end
	cache[path] = luau.load(src, { debugName = path, environment = e })()
	if path == "shared/Dungeon" then
		local real = cache[path]
		local new = real.new
		real.new = function(...) CAP = new(...); return CAP end
	end
	return cache[path]
end
env = {
	game = { GetService = function(_, n) return assert(services[n], n) end },
	Instance = { new = new }, task = task, TweenInfo = { new = function(t) return { Time = t } end },
	Vector3 = R.Vector3, Vector2 = R.Vector2, CFrame = CF, Color3 = R.Color3, UDim2 = R.UDim2, UDim = R.UDim, Enum = Enum,
}
for _, n in { "math", "table", "string", "tostring", "tonumber", "assert", "setmetatable", "pairs", "ipairs", "type", "typeof", "print", "error", "os", "select", "next" } do env[n] = ({ math = math, table = table, string = string, tostring = tostring, tonumber = tonumber, assert = assert, setmetatable = setmetatable, pairs = pairs, ipairs = ipairs, type = type, typeof = typeof, print = print, error = error, os = { clock = function() return now end, time = os.time, date = os.date }, select = select, next = next })[n] end

math.randomseed(7)
-- servidor simulado: regras de verdade, 0,15 s de atraso de rede
env.warn = print; env.unpack = unpack
do
	local Rules = load("server/Systems/Rules")
	local net = game_net
	local p = Rules.newProfile()
	local S = {}
	local cb, run, runs, drops, gained = nil, nil, 0, {}, 0
	local function copy(v) if type(v) ~= "table" then return v end local o = {} for k, x in v do o[k] = copy(x) end return o end
	local function push() task.delay(0.15, function() local v = {  version = p.version, level = p.level, xp = p.xp, mission = p.mission, ranks = copy(p.ranks), bag = copy(p.bag), status = "salvo", runs = runs, drops = copy(drops), gained = gained }; if S.extra then for k, x in S.extra() do v[k] = x end end; cb(v) end) end
	function S.room() end
	function S.titles() return {} end
	function S.collection() return nil end
	function S.start(f) cb = f; push() end
	function S.runStart(m) run = Rules.canStart(m, p.mission) and { m = m, t = now } or nil; print("servidor: começou", m, run ~= nil) end
	function S.runEnd(q, sent)
		task.delay(0.15, function()
			local sum = Rules.readSummary(q.won, q.area, q.kills, q.letter)
			local cheat = SCRIPT == "gear"
			if cheat then sum.kills = 60 end
			local r, why = Rules.finish(p, run.m, sum, cheat and 999 or now - run.t, 4242)
			if r then runs += 1; drops, gained = r.drops, r.xp; S.done(q, sent) end
			print("servidor: fim", q.won, "sala", q.area, "mortes", q.kills, q.letter, r and `xp {r.xp} peças {#r.drops} nível {p.level}` or why)
			push()
		end)
	end
	local M = load("shared/Missions")
	local ms, completed, rec, state = {}, {}, { time = false, letter = false, first = false }, M.clean(nil, {})
	S.extra = function() local best = {} for m = 1, p.mission do best[tostring(m)] = M.best(state, m) end return { missions = M.active(state, 1), completed = completed, record = rec, records = best, challenges = state, titles = {}, newTitles = {} } end
	function S.missions(m) return M.active(state, m) end
	function S.claim(id) print("servidor: receber", id, M.claim(state, id) ~= nil); push() end
	S.done = function(q, sent) local c = M.cleanRun(sent, run.m); if not c then print("contagem recusada") return end c.won, c.letter = q.won, q.letter; completed = M.report(state, c); rec = M.record(state, c) end
	function S.equip(uid) print("servidor: equipar", uid, Rules.equip(p, uid)); push() end
	function S.setLook(slot, uid) print("servidor: visual", slot, uid, Rules.setLook(p, slot, uid)); push() end
	function S.status() return "salvo" end
	cache["client/Controllers/SaveClient"] = S
end
load("client/Controllers/Game").start()

local function down(name) if not keys[Enum.KeyCode[name]] then keys[Enum.KeyCode[name]] = true; UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode[name], UserInputType = Enum.UserInputType.Keyboard, Position = R.Vector3.new() }, false) end end
local function up(name) if keys[Enum.KeyCode[name]] then keys[Enum.KeyCode[name]] = nil; UIS.InputEnded:Fire({ KeyCode = Enum.KeyCode[name], UserInputType = Enum.UserInputType.Keyboard, Position = R.Vector3.new() }, false) end end
local function tap(name) down(name); up(name) end
local function walk(x) if x > 0 then up("Left"); down("Right") elseif x < 0 then up("Right"); down("Left") else up("Left"); up("Right") end end
local START = tonumber(process.args[6] or "1")
local ecoN, ecoT
local nextTap, started, holdUntil = 0.4, false, 0
local function click(text)
	local hit
	local function go(i) for _, k in INST[i].kids do local q = INST[k]; if q.props.Visible == false or q.props.Enabled == false then continue end if q.class == "TextLabel" and q.props.Text and string.find(q.props.Text, text, 1, true) then hit = k end go(k) end end
	go(playerGui)
	if not hit then print("sem botao", text) return end
	local at = hit
	while at and INST[at] do INST[at].InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.Unknown, Position = R.Vector3.new() }); at = INST[at].props.Parent end
end
local gearStep = 0
local entra
local function pilot(t)
	if SCRIPT == "gear" and CAP and started then
		local d = CAP
		for _, m in d.mobs do if m.kind == "chefe" and m.hp > 20 then m.hp = 20 end end
		if d.won then
			walk(0)
			if gearStep == 0 then gearStep = t end
			local e = t - gearStep
			if e > 5 and e < 5.2 and gearStep < 1000 then click("EQUIPAR") end
			if e > 6 and e < 6.8 and gearStep < 1000 then if math.floor(t * 10) % 3 == 0 then down("Z") else up("Z") end end
			if e > 7.5 and gearStep < 1000 then if process.args[7] == "GEARALL" then local L, O = cache["shared/Loot"], cache["shared/Outfits"]; local real = cache["client/Controllers/Wardrobe"].open; cache["client/Controllers/Wardrobe"].open = function(b, c) for i = 1, 9 do L.chest(b, L.catalog(O.PIECES, O.SETS, "guardia"), 1, "S", i * 77) end real(b, c) end end if process.args[7] == "STAY" then gearStep = 5000 else click("EQUIPAMENTO"); gearStep = 1000 + t end
			elseif gearStep >= 1000 and gearStep < 2000 and t - (gearStep - 1000) > 1 then click("EQUIPAR MELHOR"); gearStep = 2000 + t end
			return
		end
	end
	if SCRIPT == "title" then return end
	-- entrada, acampamento e mapa: a luta começa perto dos 5 s
	entra = entra or 1
	local plano = { { 1, function() click("Iniciar") end }, { 1.8, function() tap("M") end }, { 3, function() tap("Z") end }, { 5.2, function() end } }
	if plano[entra] then
		if t >= plano[entra][1] then plano[entra][2](); entra += 1 end
		return
	end
	local d = CAP
	if t < nextTap then return end
	if d == nil or not started or d.won or d.lost then nextTap = t + 0.3; tap("Z"); if t > 0.6 and not started then started = true; if START > 1 then d.area = START; d.hero.x = (START - 1) * 80 + 6; d.hero.mana = 300; d.mobs = {}; d.wave = 0; d.started = false; d.open = false end end return end
	if SCRIPT == "idle" then return end
	if SCRIPT == "eco" then
		-- mostra as tres habilidades, uma de cada vez, com notas acumuladas
		local h = d.hero; h.hp = h.maxHp; h.lives = 3
		local marked, near, best, full = 0, nil, 1e9, 0
		for _, m in d.mobs do
			if m.state ~= "dead" and m.state ~= "spawn" then
				if m.hp < m.maxHp * 0.5 and (ecoN or 1) <= 6 then m.hp = m.maxHp * 0.5 end
				if m.notes > 0 then marked += 1 end; full = math.max(full, m.notes)
				local q = math.abs(m.x - h.x); if q < best then near, best = m, q end
			end
		end
		ecoN = ecoN or 1; ecoT = ecoT or t
		h.mana = 300
		if not near then walk(1); return end
		if near.state == "windup" and near.t > near.dur - 0.2 and best < 12 then tap("LeftShift"); nextTap = t + 0.3; return end
		local want = ({ function() return full >= 5 end, function() return marked >= 2 end, function() return marked >= 3 end })[(ecoN - 1) % 3 + 1]
		if t - ecoT > 2.6 and want() then tap(({ "One", "Two", "Three" })[(ecoN - 1) % 3 + 1]); ecoN += 1; ecoT = t; nextTap = t + 1.6; walk(0); return end
		local target = near
		for _, m in d.mobs do if m.state ~= "dead" and m.state ~= "spawn" and (ecoN - 1) % 3 > 0 and m.notes < target.notes and math.abs(m.x - h.x) < 26 then target = m end end
		local s = if target.x >= h.x then 1 else -1
		if math.abs(target.x - h.x) > 20 then walk(s) elseif best < 7 then walk(if near.x > h.x then -1 else 1); nextTap = t + 0.2; return else walk(s) end
		tap("Z"); nextTap = t + 0.14
		return
	end
	local h, near, best = d.hero, nil, 1e9
	for _, m in d.mobs do
		if m.state ~= "dead" and m.state ~= "spawn" then local q = math.abs(m.x - h.x) + math.abs(m.y - h.y); if q < best then near, best = m, q end end
	end
	if holdUntil > t then return elseif holdUntil > 0 then up("Z"); holdUntil = 0 end
	if not near then walk(1); return end
	local dx = near.x - h.x
	local s = if dx >= 0 then 1 else -1
	if near.state == "windup" and near.t > near.dur - 0.2 and best < 14 then if near.move == "roots" then tap("Up") else tap("LeftShift") end nextTap = t + 0.25; return end
	if math.abs(dx) > 24 then walk(s) elseif math.abs(dx) < 9 and h.state == "idle" and math.random() < 0.5 then walk(-s); if math.random() < 0.3 then tap("Up") end nextTap = t + 0.2 return else walk(s) end
	if h.mana >= 100 and math.random() < 0.12 then tap(({ "One", "Two", "Three" })[math.random(1, math.floor(h.mana / 100))]); nextTap = t + 0.3; return end
	if h.mana >= 100 and math.random() < 0.04 then walk(0); down("Z"); holdUntil = t + 1; return end
	if near.y > h.y + 5 and math.random() < 0.4 then tap("Up") end
	tap("Z"); nextTap = t + 0.13
end
local function press(name) UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode[name], UserInputType = Enum.UserInputType.Keyboard }, false) end
local function lerp(a, b, k) if type(a) == "number" then return a + (b - a) * k end return a:Lerp(b, k) end
local function hex(c) return { c.R, c.G, c.B } end
local function dump()
	local f = { cam = { cam.CFrame:GetComponents() }, fov = cam.FieldOfView, parts = {}, gui = {} }
	local function go(i, hl)
		local d = INST[i]
		for _, k in d.kids do if INST[k].class == "Highlight" and k.Enabled then hl = k end end
		if d.class == "Part" then
			local tr = math.max(d.props.Transparency, d.props.LocalTransparencyModifier)
			if tr < 1 then table.insert(f.parts, { c = { d.props.CFrame:GetComponents() }, s = { d.props.Size.X, d.props.Size.Y, d.props.Size.Z }, k = hex(d.props.Color), t = tr, sh = if d.props.Shape then d.props.Shape.Name else nil, n = tostring(d.props.Material):find("Neon") ~= nil, o = if hl then hex(hl.OutlineColor) else nil, f = if hl and hl.FillTransparency < 1 then { hl.FillColor.R, hl.FillColor.G, hl.FillColor.B, 1 - hl.FillTransparency } else nil }) end
		end
		for _, k in d.kids do go(k, hl) end
	end
	go(workspace_, nil)
	local function ui(i)
		local d, p = INST[i], INST[i].props
		local o = { kids = {}, cls = d.class }
		if d.class == "Frame" or d.class == "TextLabel" then
			if not p.Visible then return nil end
			local a = p.AnchorPoint or R.Vector2.new()
			o.p = { p.Position.X.Scale, p.Position.X.Offset, p.Position.Y.Scale, p.Position.Y.Offset, p.Size.X.Scale, p.Size.Y.Scale, a.X, a.Y }
			o.yy = p.SizeConstraint ~= nil and p.SizeConstraint.Name == "RelativeYY"; o.rot = p.Rotation
			if d.class == "Frame" then o.bg = hex(p.BackgroundColor3); o.ba = 1 - p.BackgroundTransparency
			else o.text = p.Text; o.color = hex(p.TextColor3); o.ta = 1 - p.TextTransparency; o.al = if p.TextXAlignment then p.TextXAlignment.Name else "Center" end
		end
		for _, k in d.kids do local kd = INST[k]; if kd.class == "UICorner" then o.r = kd.props.CornerRadius.Scale elseif kd.class ~= "UIStroke" then local x = ui(k); if x then table.insert(o.kids, x) end end end
		return o
	end
	f.gui = ui(playerGui)
	return f
end

local frames, nextPress, log = {}, 0.3, {}
local DT = 1 / 30
local lastCall = ""
local WHEEL = tonumber(process.args[8] or "0") -- ZOOMTEST: cliques da rodinha
for _ = 1, math.abs(WHEEL) do UIS.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseWheel, KeyCode = Enum.KeyCode.Unknown, Position = R.Vector3.new(0, 0, math.sign(WHEEL)) }, false) end
while now < TO do
	now += DT
	for i = #queue, 1, -1 do if queue[i].t <= now then local q = table.remove(queue, i); q.f(table.unpack(q.a)) end end
	for i = #tweens, 1, -1 do local w = tweens[i]; w.t += DT; local k = math.min(1, w.t / w.d); if not w.tw.off then for p, g in w.goal do w.i[p] = lerp(w.from[p], g, 1 - (1 - k) ^ 2) end end; if k >= 1 or w.tw.off then table.remove(tweens, i) end end
	pilot(now)
	step(DT)
	local function scan(i) for _, k in INST[i].kids do local d = INST[k]; if d.class == "TextLabel" and d.props.Visible and d.props.Text ~= "" and d.props.TextColor3 then if string.match(d.props.Text, "[!%?]$") or string.match(d.props.Text, "COMPLETA") or string.match(d.props.Text, "XP") or string.match(d.props.Text, "Faltavam") then local vis, q = true, k while q and INST[q] do if INST[q].props.Visible == false then vis = false end q = INST[q].props.Parent end if vis and lastCall ~= d.props.Text and not log[d.props.Text .. math.floor(now)] then log[d.props.Text .. math.floor(now)] = true; lastCall = d.props.Text; print(string.format("%.1f", now), d.props.Text) end end end scan(k) end end
	scan(playerGui)
	if now >= FROM then table.insert(frames, dump()) end
end
fs.writeFile(OUT, serde.encode("json", frames))
print("frames", #frames)
