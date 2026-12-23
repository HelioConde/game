--!nocheck
-- Um Roblox de mentira, rigoroso, para rodar o cliente e o servidor DE VERDADE fora
-- do Studio. Não desenha: confere. Usa a tabela de classes do próprio Roblox (a que
-- vem no Lune), então classe, propriedade, tipo ou enum que não existe dá erro aqui
-- como daria lá. Também dão erro: usar peça destruída, escrever NaN, ler global que
-- não existe e mandar pela rede o que o Roblox não aceita.
--
-- O que NÃO é igual ao Roblox: física, som, aparência, letras que não cabem no
-- quadro, FPS e o painel de seleção do controle.
local R = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")

local Roblox = {}
local db = R.getReflectionDatabase()

-- Todo o código, lido de uma vez: ler arquivo no meio de um __index não é permitido.
local FILES, FOLDERS = {}, {}
local function readAll(dir)
	FOLDERS[dir] = true
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			readAll(path)
		elseif string.sub(name, -5) == ".luau" then
			FILES[string.sub(path, 1, -6)] = fs.readFile(path)
		end
	end
end
readAll("src")

local function has(set, k)
	return set[k] ~= nil
end
local function words(text)
	local out = {}
	for w in string.gmatch(text, "%S+") do
		out[w] = true
	end
	return out
end

-- Enums ---------------------------------------------------------------------
-- Cada item é sempre o mesmo valor, para servir de chave de tabela como no Roblox.
local ENUM_OF = {}
local Enums = setmetatable({}, {
	__index = function(self, name)
		local ok, real = pcall(function()
			return R.Enum[name]
		end)
		assert(ok, `Enum.{name} não existe`)
		local list = setmetatable({}, {
			__index = function(items, key)
				local found, item = pcall(function()
					return real[key]
				end)
				if not found then
					error(`Enum.{name}.{key} não existe`, 2)
				end
				ENUM_OF[item] = `Enum.{name}`
				rawset(items, key, item)
				return item
			end,
		})
		rawset(self, name, list)
		return list
	end,
})

-- Classes ---------------------------------------------------------------------
local EVENTS = {
	Instance = words("Destroying ChildAdded ChildRemoved"),
	GuiObject = words("InputBegan InputChanged InputEnded"),
	GuiButton = words("Activated"),
	Sound = words("Ended"),
	RemoteEvent = words("OnServerEvent OnClientEvent"),
	UserInputService = words(
		"InputBegan InputChanged InputEnded WindowFocusReleased WindowFocused TouchStarted TouchMoved TouchEnded LastInputTypeChanged"
	),
	RunService = words(
		"Heartbeat RenderStepped PreRender PreAnimation PreSimulation PostSimulation Stepped"
	),
	Players = words("PlayerAdded PlayerRemoving"),
	Player = words("CharacterAdded CharacterRemoving"),
}
-- Mudam o tamanho dos quadros e este mock não sabe fazer a conta: melhor acusar.
local UNKNOWN_LAYOUT = words(
	"UIListLayout UIGridLayout UITableLayout UIPageLayout UIPadding UIScale UISizeConstraint UIAspectRatioConstraint UITextSizeConstraint UIFlexItem ScrollingFrame CanvasGroup BillboardGui"
)
-- O padrão de Instance.new no Roblox de hoje, onde a tabela do Lune diz outra coisa.
local SIZE = R.Vector3.new(4, 1, 2)
local DEFAULTS = {
	Part = { Size = SIZE },
	WedgePart = { Size = SIZE },
	-- e o que a tabela do Lune não traz
	BasePart = {
		Material = Enums.Material.Plastic,
		TopSurface = Enums.SurfaceType.Smooth,
		BottomSurface = Enums.SurfaceType.Smooth,
	},
	GuiObject = {
		SizeConstraint = Enums.SizeConstraint.RelativeXY,
		AutomaticSize = Enums.AutomaticSize.None,
	},
	LayerCollector = { ZIndexBehavior = Enums.ZIndexBehavior.Global },
	ScreenGui = { IgnoreGuiInset = false },
	SurfaceGuiBase = { Face = Enums.NormalId.Front },
	ImageLabel = { Image = "" },
	Sound = { SoundId = "" },
}

local NUMBERS = words("Int32 Int64 Float32 Float64")
local TEXTS = words("String ContentId Content BinaryString")
local classes = {}
local function classOf(name)
	local known = classes[name]
	if known then
		return known
	end
	local info = db:GetClass(name)
	if not info then
		return nil
	end
	local c = { name = name, props = {}, isA = {}, events = {}, defaults = {}, tags = {} }
	for _, tag in info.Tags do
		c.tags[tag] = true
	end
	for key, value in info.DefaultProperties do
		if typeof(value) == "EnumItem" then
			value = Enums[string.gsub(tostring(value.EnumType), "^Enum%.", "")][value.Name]
		end
		c.defaults[key] = value
	end
	local at = info
	while at do
		c.isA[at.Name] = true
		for key, value in DEFAULTS[at.Name] or {} do
			if at == info or c.defaults[key] == nil then
				c.defaults[key] = value
			end
		end
		for key, p in at.Properties do
			if not c.props[key] and p.Scriptability ~= "None" then
				c.props[key] = { kind = p.Datatype, write = p.Scriptability ~= "Read" }
			end
		end
		for key in EVENTS[at.Name] or {} do
			c.events[key] = true
		end
		at = if at.Superclass then db:GetClass(at.Superclass) else nil
	end
	classes[name] = c
	return c
end

local function nan(v)
	local kind = typeof(v)
	if kind == "number" then
		return v ~= v
	elseif kind == "Vector3" then
		return v.X ~= v.X or v.Y ~= v.Y or v.Z ~= v.Z
	elseif kind == "CFrame" then
		local x, y, z, a, b, c = v:GetComponents()
		return x ~= x or y ~= y or z ~= z or a ~= a or b ~= b or c ~= c
	elseif kind == "UDim2" then
		local x, y = v.X, v.Y
		return x.Scale ~= x.Scale
			or y.Scale ~= y.Scale
			or x.Offset ~= x.Offset
			or y.Offset ~= y.Offset
	elseif kind == "Vector2" then
		return v.X ~= v.X or v.Y ~= v.Y
	end
	return false
end

-- Um mundo: um servidor, uma pessoa, um relógio -------------------------------
export type Options = {
	db: { [string]: string }?, -- o banco; passe o mesmo para "sair e voltar"
	view: Vector2?,
	touch: boolean?,
	lifo: boolean?, -- quem conectou por último recebe primeiro
	userId: number?,
}

function Roblox.new(options)
	local W = {
		now = 0,
		frames = 0,
		db = options.db or {},
		silent = false, -- a rede engole tudo
		dbDown = false,
		latency = 0.12,
		sent = {}, -- medições que saíram
		warnings = {},
		instances = 0,
		failure = nil,
	}
	local st = setmetatable({}, { __mode = "k" }) -- instância -> estado
	local side = "server" -- quem está rodando agora
	local queue, renders, tweens = {}, {}, {}

	-- Linhas de execução ---------------------------------------------------------
	local sideOf = setmetatable({}, { __mode = "k" })
	local function resume(co, ...)
		local before = side
		side = sideOf[co]
		local ok, problem = coroutine.resume(co, ...)
		side = before
		if not ok and not W.failure then
			W.failure = `{problem}\n{debug.traceback(co)}`
		end
	end
	local function thread(f, where)
		if type(f) == "thread" then
			return f
		end
		assert(type(f) == "function", `esperava uma função, veio {typeof(f)}`)
		local co = coroutine.create(f)
		sideOf[co] = where or side
		return co
	end
	local function schedule(delay, co, ...)
		local job = { at = W.now + math.max(0, delay), co = co, args = table.pack(...) }
		table.insert(queue, job)
		return co
	end
	local task = {
		spawn = function(f, ...)
			local co = thread(f)
			resume(co, ...)
			return co
		end,
		defer = function(f, ...)
			return schedule(0, thread(f), ...)
		end,
		delay = function(t, f, ...)
			assert(type(t) == "number" and t == t, "task.delay sem tempo")
			return schedule(t, thread(f), ...)
		end,
		wait = function(t)
			local start = W.now
			schedule(math.max(t or 0, 1e-4), coroutine.running())
			coroutine.yield()
			return W.now - start
		end,
		cancel = function(co)
			for i = #queue, 1, -1 do
				if queue[i].co == co then
					table.remove(queue, i)
				end
			end
		end,
	}
	W.run = function(where, f, ...)
		resume(thread(f, where), ...)
	end

	local function signal(name)
		local list = {}
		local s = {}
		function s.Connect(_, f)
			assert(type(f) == "function", `{name}:Connect sem função`)
			local c = { Connected = true, f = f, side = side }
			function c.Disconnect()
				c.Connected = false
				local i = table.find(list, c)
				if i then
					table.remove(list, i)
				end
			end
			table.insert(list, c)
			if s.waiting then
				local old = s.waiting
				s.waiting = nil
				for _, args in old do
					s.fire(table.unpack(args, 1, args.n))
				end
			end
			return c
		end
		function s.Once(_, f)
			local c
			c = s:Connect(function(...)
				c.Disconnect()
				f(...)
			end)
			return c
		end
		function s.Wait()
			local co = coroutine.running()
			s:Once(function(...)
				resume(co, ...)
			end)
			return coroutine.yield()
		end
		function s.fire(...)
			local copy = table.clone(list)
			for i = 1, #copy do
				local c = copy[if options.lifo then #copy - i + 1 else i]
				if c.Connected then
					resume(thread(c.f, c.side), ...)
				end
			end
		end
		function s.count()
			return #list
		end
		return s
	end

	-- Instâncias ------------------------------------------------------------------
	local methods = {}
	local META = {}
	local function describe(px)
		local s = st[px]
		return `{s.class.name} "{s.props.Name}"`
	end
	local function alive(px, what)
		local s = st[px]
		if s.dead then
			error(`{what} em {describe(px)}, que já foi destruído`, 3)
		end
		return s
	end
	local function event(px, s, name)
		local e = s.signals[name]
		if not e then
			e = signal(`{s.class.name}.{name}`)
			s.signals[name] = e
		end
		return e
	end
	local function detach(px, s)
		local parent = s.props.Parent
		if parent then
			local kids = st[parent].kids
			local i = table.find(kids, px)
			if i then
				table.remove(kids, i)
			end
		end
	end
	local function setParent(px, s, parent)
		if s.props.Parent == parent then
			return
		end
		if parent ~= nil then
			assert(st[parent], `Parent de {describe(px)} não é uma instância`)
			alive(parent, `pôr {describe(px)}`)
			local up = parent
			while up do
				assert(up ~= px, `{describe(px)} não pode ficar dentro de si mesmo`)
				up = st[up].props.Parent
			end
		end
		detach(px, s)
		s.props.Parent = parent
		if parent then
			table.insert(st[parent].kids, px)
			local e = st[parent].signals.ChildAdded
			if e then
				e.fire(px)
			end
		end
	end
	local function check(px, s, key, value)
		local p = s.class.props[key]
		if not p then
			error(`{s.class.name}.{key} não existe`, 3)
		elseif not p.write then
			error(`{s.class.name}.{key} é só de leitura`, 3)
		end
		local kind, got = p.kind, typeof(value)
		local ok
		if st[value] then
			ok = kind == "Ref"
		elseif value == nil then
			ok = kind == "Ref"
		elseif has(NUMBERS, kind) then
			ok = got == "number"
		elseif has(TEXTS, kind) then
			ok = got == "string" or got == "number"
		elseif kind == "Bool" then
			ok = got == "boolean"
		elseif got == "EnumItem" then
			ok = ENUM_OF[value] == kind
		else
			ok = got == kind
		end
		if not ok then
			error(
				`{s.class.name}.{key} quer {kind}, veio {if got == "EnumItem"
					then ENUM_OF[value]
					else got} ({value})`,
				3
			)
		end
		if nan(value) then
			error(`{s.class.name}.{key} recebeu um número inválido (NaN)`, 3)
		end
	end
	local function put(s, key, value)
		if has(TEXTS, s.class.props[key].kind) then
			value = tostring(value)
		end
		s.props[key] = value
		local changed = s.changed and s.changed[key]
		if changed then
			changed.fire()
		end
	end
	local absolute
	META.__index = function(px, key)
		local s = st[px]
		if key == "AbsoluteSize" or key == "AbsolutePosition" then
			assert(s.class.props[key], `{s.class.name}.{key} não existe`)
			local x, y, w, h = absolute(px)
			return if key == "AbsoluteSize" then R.Vector2.new(w, h) else R.Vector2.new(x, y)
		end
		local p = s.class.props[key]
		if p then
			return s.props[key]
		end
		if s.class.events[key] then
			return event(px, s, key)
		end
		local list = methods[key]
		if list then
			for name, f in list do
				if s.class.isA[name] then
					return f
				end
			end
		end
		if s.extra and s.extra[key] ~= nil then
			return s.extra[key]
		end
		for _, kid in s.kids do
			if st[kid].props.Name == key then
				return kid
			end
		end
		error(`{s.class.name} não tem "{key}" (ou o Roblox de mentira ainda não sabe disso)`, 2)
	end
	META.__newindex = function(px, key, value)
		local s = alive(px, `mudar {key}`)
		if key == "Parent" then
			setParent(px, s, value)
			return
		end
		check(px, s, key, value)
		put(s, key, value)
	end
	META.__tostring = function(px)
		return st[px].props.Name
	end

	local function make(name, force)
		local class = classOf(name)
		assert(class, `a classe {name} não existe`)
		if not force then
			assert(not class.tags.NotCreatable, `Instance.new("{name}") não é permitido`)
			assert(
				not UNKNOWN_LAYOUT[name],
				`o Roblox de mentira não sabe medir {name}: ensine em tests/jogo/roblox.luau`
			)
		end
		local px = {}
		local s = {
			class = class,
			props = table.clone(class.defaults),
			kids = {},
			signals = {},
			attrs = {},
		}
		s.props.Name = name
		s.props.Parent = nil
		st[px] = s
		setmetatable(px, META)
		W.instances += 1
		return px
	end
	local function service(name, props, extra)
		local px = make(name, true)
		for key, value in props or {} do
			assert(classOf(name).props[key], `{name}.{key} não existe`)
			st[px].props[key] = value
		end
		st[px].extra = extra
		return px
	end

	local function method(class, name, f)
		methods[name] = methods[name] or {}
		methods[name][class] = f
	end
	method("Instance", "GetChildren", function(px)
		return table.clone(st[px].kids)
	end)
	local function descend(px, out)
		for _, kid in st[px].kids do
			table.insert(out, kid)
			descend(kid, out)
		end
		return out
	end
	method("Instance", "GetDescendants", function(px)
		return descend(px, {})
	end)
	method("Instance", "IsA", function(px, class)
		assert(classOf(class), `IsA("{class}"): essa classe não existe`)
		return st[px].class.isA[class] == true
	end)
	local function child(px, name)
		for _, kid in st[px].kids do
			if st[kid].props.Name == name then
				return kid
			end
		end
		return nil
	end
	method("Instance", "FindFirstChild", function(px, name, deep)
		if deep then
			for _, kid in descend(px, {}) do
				if st[kid].props.Name == name then
					return kid
				end
			end
			return nil
		end
		return child(px, name)
	end)
	method("Instance", "FindFirstChildOfClass", function(px, class)
		for _, kid in st[px].kids do
			if st[kid].class.name == class then
				return kid
			end
		end
		return nil
	end)
	method("Instance", "WaitForChild", function(px, name, limit)
		local start = W.now
		while true do
			local kid = child(px, name)
			if kid then
				return kid
			end
			if limit and W.now - start >= limit then
				return nil
			end
			assert(W.now - start < 30, `espera sem fim: {describe(px)}:WaitForChild("{name}")`)
			task.wait(0.05)
		end
	end)
	method("Instance", "GetFullName", function(px)
		local up = st[px].props.Parent
		return (if up then up:GetFullName() .. "." else "") .. st[px].props.Name
	end)
	method("Instance", "IsDescendantOf", function(px, other)
		local up = st[px].props.Parent
		while up do
			if up == other then
				return true
			end
			up = st[up].props.Parent
		end
		return false
	end)
	method("Instance", "SetAttribute", function(px, key, value)
		alive(px, `SetAttribute`).attrs[key] = value
	end)
	method("Instance", "GetAttribute", function(px, key)
		return st[px].attrs[key]
	end)
	method("Instance", "GetPropertyChangedSignal", function(px, key)
		local s = st[px]
		assert(s.class.props[key], `{s.class.name}.{key} não existe`)
		s.changed = s.changed or {}
		s.changed[key] = s.changed[key] or signal(`{s.class.name}.{key} mudou`)
		return s.changed[key]
	end)
	local function destroy(px)
		local s = st[px]
		if s.dead then
			return -- no Roblox, destruir de novo não faz nada
		end
		if s.signals.Destroying then
			s.signals.Destroying.fire()
		end
		detach(px, s)
		s.props.Parent = nil
		s.dead = true
		W.instances -= 1
		for _, kid in table.clone(s.kids) do
			destroy(kid)
		end
		table.clear(s.signals)
	end
	method("Instance", "Destroy", destroy)
	method("Instance", "ClearAllChildren", function(px)
		for _, kid in table.clone(st[px].kids) do
			destroy(kid)
		end
	end)
	for _, name in { "Play", "Stop", "Pause", "Resume" } do
		method("Sound", name, function(px)
			local s = alive(px, `tocar`)
			s.playing = name == "Play" or name == "Resume"
			s.props.Playing = s.playing
			if name == "Play" then
				assert(s.props.Parent, `{describe(px)} tocou sem Parent`)
				W.sounds = (W.sounds or 0) + 1
			end
		end)
	end

	-- Tela --------------------------------------------------------------------------
	local view = options.view or R.Vector2.new(1280, 720)
	local camera = service("Camera", { ViewportSize = view, FieldOfView = 70 })
	local workspace = service("Workspace", { Name = "Workspace", CurrentCamera = camera })
	st[camera].props.Parent = workspace
	W.workspace, W.camera = workspace, camera
	method("Camera", "WorldToViewportPoint", function(px, p)
		assert(typeof(p) == "Vector3", "WorldToViewportPoint quer Vector3")
		local s = st[px].props
		local at = s.CFrame:PointToObjectSpace(p)
		local size = s.ViewportSize
		local k = size.Y / 2 / math.tan(math.rad(s.FieldOfView / 2))
		local depth = -at.Z
		local x, y = size.X / 2 + at.X / depth * k, size.Y / 2 - at.Y / depth * k
		return R.Vector3.new(x, y, depth),
			depth > 0 and x >= 0 and y >= 0 and x <= size.X and y <= size.Y
	end)
	method("Workspace", "BulkMoveTo", function(_, parts, frames, how)
		assert(#parts == #frames, `BulkMoveTo: {#parts} peças e {#frames} posições`)
		assert(how == nil or ENUM_OF[how] == "Enum.BulkMoveMode", "BulkMoveTo: modo errado")
		for i, part in parts do
			local s = st[part]
			if s.dead then
				error(`BulkMoveTo com {describe(part)}, que já foi destruído`, 2)
			end
			assert(typeof(frames[i]) == "CFrame", "BulkMoveTo quer CFrame")
			-- conferir tudo em todo quadro custa caro: um em cada oito já pega o erro
			if (i + W.frames) % 8 == 0 and nan(frames[i]) then
				error(`BulkMoveTo: posição inválida (NaN) em {describe(part)}`, 2)
			end
			s.props.CFrame = frames[i]
		end
	end)

	absolute = function(px)
		local s = st[px]
		if s.class.isA.LayerCollector then
			local size = st[camera].props.ViewportSize
			if s.class.name == "SurfaceGui" then
				local canvas = s.props.CanvasSize
				return 0, 0, canvas.X, canvas.Y
			end
			return 0, 0, size.X, size.Y
		elseif not s.class.isA.GuiObject then
			local size = st[camera].props.ViewportSize
			return 0, 0, size.X, size.Y
		end
		local p = s.props
		if not p.Parent then
			return 0, 0, p.Size.X.Offset, p.Size.Y.Offset
		end
		local x, y, w, h = absolute(p.Parent)
		local rule = p.SizeConstraint.Name
		local wide = (if rule == "RelativeYY" then h else w) * p.Size.X.Scale + p.Size.X.Offset
		local tall = (if rule == "RelativeXX" then w else h) * p.Size.Y.Scale + p.Size.Y.Offset
		local a = p.AnchorPoint
		return x + w * p.Position.X.Scale + p.Position.X.Offset - a.X * wide,
			y + h * p.Position.Y.Scale + p.Position.Y.Offset - a.Y * tall,
			wide,
			tall
	end
	W.rect = absolute

	-- Quadros visíveis, de trás para a frente.
	local function shownGuis()
		local screens = {}
		for i, gui in st[W.playerGui].kids do
			local s = st[gui]
			if s.class.name == "ScreenGui" and s.props.Enabled then
				table.insert(screens, { gui = gui, order = s.props.DisplayOrder * 1000 + i })
			end
		end
		table.sort(screens, function(a, b)
			return a.order < b.order
		end)
		local out = {}
		for n, one in screens do
			local list = {}
			local function go(px)
				for _, kid in st[px].kids do
					local s = st[kid]
					if s.class.isA.GuiObject then
						if s.props.Visible then
							table.insert(list, { px = kid, z = s.props.ZIndex, i = #list })
							go(kid)
						end
					end
				end
			end
			go(one.gui)
			if st[one.gui].props.ZIndexBehavior.Name == "Global" then
				table.sort(list, function(a, b)
					return if a.z ~= b.z then a.z < b.z else a.i < b.i
				end)
			end
			for _, item in list do
				table.insert(out, item.px)
			end
		end
		return out
	end

	-- Textos na tela: { text, x, y, w, h, px }, de trás para a frente.
	function W.texts()
		local out = {}
		for _, px in shownGuis() do
			local s = st[px]
			if s.class.name == "TextLabel" or s.class.name == "TextButton" then
				if s.props.Text ~= "" and s.props.TextTransparency < 1 then
					local x, y, w, h = absolute(px)
					table.insert(out, { text = s.props.Text, x = x, y = y, w = w, h = h, px = px })
				end
			end
		end
		return out
	end
	function W.activeFrames(screen)
		local out = {}
		for _, px in shownGuis() do
			if
				st[px].props.Active
				and (not screen or px:IsDescendantOf(child(W.playerGui, screen)))
			then
				local x, y, w, h = absolute(px)
				table.insert(out, { px = px, x = x, y = y, w = w, h = h })
			end
		end
		return out
	end
	function W.count(class)
		local n = 0
		for _, px in descend(workspace, {}) do
			n += if st[px].class.isA[class] then 1 else 0
		end
		return n
	end

	-- Entradas ----------------------------------------------------------------------
	local touch = options.touch == true
	local uis = service("UserInputService", {
		TouchEnabled = touch,
		MouseEnabled = not touch,
		KeyboardEnabled = not touch,
		GamepadEnabled = false,
	})
	method("UserInputService", "IsKeyDown", function()
		return false
	end)
	local function input(kind, key, x, y)
		local px = service("InputObject", {
			UserInputType = Enums.UserInputType[kind],
			KeyCode = Enums.KeyCode[key or "Unknown"],
			UserInputState = Enums.UserInputState.Begin,
			Position = R.Vector3.new(x or 0, y or 0, 0),
			Delta = R.Vector3.zero,
		})
		W.instances -= 1
		return px
	end
	local function uisFire(name, ...)
		event(uis, st[uis], name).fire(...)
	end
	local keys, stick = {}, nil
	function W.keyDown(key, kind)
		if not keys[key] then
			keys[key] = input(kind or "Keyboard", key)
			uisFire("InputBegan", keys[key], false)
		end
	end
	function W.keyUp(key)
		local i = keys[key]
		if i then
			keys[key] = nil
			st[i].props.UserInputState = Enums.UserInputState.End
			uisFire("InputEnded", i, false)
		end
	end
	function W.thumb(x, y)
		stick = stick or input("Gamepad1", "Thumbstick1")
		st[stick].props.Position = R.Vector3.new(x, y, 0)
		st[stick].props.UserInputState = Enums.UserInputState.Change
		uisFire("InputChanged", stick, false)
	end
	function W.wheel(z)
		local i = input("MouseWheel")
		st[i].props.Position = R.Vector3.new(0, 0, z)
		uisFire("InputChanged", i, false)
	end
	local held = {}
	-- Encosta o dedo (ou o mouse). O quadro ativo da frente segura o toque: o que está
	-- atrás dele não recebe nada, como no Roblox.
	function W.pointDown(x, y)
		local i = input(if touch then "Touch" else "MouseButton1", nil, x, y)
		local list, sunk = shownGuis(), false
		local got = {}
		for n = #list, 1, -1 do
			local px = list[n]
			local ax, ay, w, h = absolute(px)
			if x >= ax and y >= ay and x <= ax + w and y <= ay + h then
				table.insert(got, px)
				if st[px].props.Active then
					sunk = true
					break
				end
			end
		end
		held[i] = { got = got, sunk = sunk }
		for _, px in got do
			local e = st[px].signals.InputBegan
			if e and not st[px].dead then
				e.fire(i)
			end
		end
		uisFire("InputBegan", i, sunk)
		return i, got
	end
	function W.pointMove(i, x, y)
		local s = st[i].props
		s.Position = R.Vector3.new(x, y, 0)
		s.UserInputState = Enums.UserInputState.Change
		uisFire("InputChanged", i, held[i].sunk)
	end
	function W.pointUp(i)
		st[i].props.UserInputState = Enums.UserInputState.End
		for _, px in held[i].got do
			local e = st[px].signals.InputEnded
			if e and not st[px].dead then
				e.fire(i)
			end
		end
		uisFire("InputEnded", i, held[i].sunk)
		held[i] = nil
	end
	function W.focusLost()
		table.clear(keys) -- o Roblox não avisa as teclas soltas com a janela fora de foco
		uisFire("WindowFocusReleased")
	end

	-- Serviços ----------------------------------------------------------------------
	local run = service("RunService")
	method("RunService", "IsStudio", function()
		return false
	end)
	method("RunService", "IsClient", function()
		return side == "client"
	end)
	method("RunService", "IsServer", function()
		return side == "server"
	end)
	method("RunService", "BindToRenderStep", function(_, name, order, f)
		assert(side == "client", "BindToRenderStep só existe no aparelho")
		assert(type(name) == "string" and type(order) == "number" and type(f) == "function")
		table.insert(renders, { name = name, order = order, f = f })
		table.sort(renders, function(a, b)
			return a.order < b.order
		end)
	end)

	local tweenService = service("TweenService")
	local EASE = {
		Linear = function(k)
			return k
		end,
		Back = function(k)
			local q = k - 1
			return 1 + q * q * (2.70158 * q + 1.70158)
		end,
	}
	local owner = setmetatable({}, { __mode = "k" })
	method("TweenService", "Create", function(_, px, info, goal)
		assert(st[px], "TweenService:Create sem instância")
		local s = alive(px, "criar tween")
		assert(info.isTweenInfo, "TweenService:Create quer TweenInfo")
		for key, value in goal do
			check(px, s, key, value)
		end
		local t = { Completed = signal("Tween.Completed") }
		function t.Play()
			alive(px, "tocar tween")
			t.from, t.k = {}, -info.delay
			for key in goal do
				t.from[key] = s.props[key]
				owner[px] = owner[px] or {}
				owner[px][key] = t -- o mais novo manda na propriedade
			end
			if not table.find(tweens, t) then
				table.insert(tweens, t)
			end
		end
		function t.Cancel()
			local i = table.find(tweens, t)
			if i then
				table.remove(tweens, i)
				t.Completed.fire(Enums.PlaybackState.Cancelled)
			end
		end
		function t.step(dt)
			t.k += dt
			if s.dead then
				return true
			end
			local k = if info.time <= 0 then 1 else math.clamp(t.k / info.time, 0, 1)
			local e = if k >= 1
				then 1
				else (EASE[info.style] or function(q)
					return 1 - (1 - q) ^ 2
				end)(k)
			for key, value in goal do
				if owner[px][key] == t then
					local a = t.from[key]
					local now = if k >= 1
						then value
						elseif type(a) == "number" then a + (value - a) * e
						else a:Lerp(value, e)
					put(s, key, now)
				end
			end
			return k >= 1
		end
		return t
	end)

	local guid = 0
	method("HttpService", "GenerateGUID", function()
		guid += 1
		return `visita-{options.userId or 1}-{W.start}-{guid}`
	end)
	method("StarterGui", "SetCoreGuiEnabled", function(_, kind, on)
		assert(ENUM_OF[kind] == "Enum.CoreGuiType" and type(on) == "boolean", "SetCoreGuiEnabled")
	end)
	local function measure(kind)
		return function(_, player, ...)
			assert(side == "server", "medição só sai do servidor")
			assert(st[player], "medição sem jogador")
			table.insert(W.sent, { kind = kind, ... })
		end
	end
	method("AnalyticsService", "LogCustomEvent", measure("evento"))
	method("AnalyticsService", "LogOnboardingFunnelStepEvent", measure("funil"))
	method("DataStoreService", "GetDataStore", function(_, name)
		assert(side == "server", "DataStore só existe no servidor")
		return {
			UpdateAsync = function(_, key, change)
				task.wait(0.08)
				assert(not W.dbDown, "502: DataStore fora do ar")
				local id = `{name}/{key}`
				local new = change(if W.db[id] then serde.decode("json", W.db[id]) else nil)
				if new ~= nil then
					W.db[id] = serde.encode("json", new)
				end
				return new
			end,
		}
	end)

	-- Rede: cópia do que passa, com atraso, na ordem.
	local function pack(value, where)
		local kind = typeof(value)
		if type(value) ~= "table" or st[value] then
			assert(
				kind ~= "function" and kind ~= "thread",
				`{where}: função não passa pela rede`
			)
			assert(value == value, `{where}: NaN na rede`)
			return value
		end
		assert(
			getmetatable(value) == nil,
			`{where}: tabela com metatable perde os métodos na rede`
		)
		local out, n, total = {}, #value, 0
		for key, v in value do
			total += 1
			if n > 0 then
				assert(
					type(key) == "number",
					`{where}: lista misturada com a chave "{key}" chega sem ela`
				)
			else
				assert(
					type(key) == "string",
					`{where}: a chave {key} ({typeof(key)}) vira texto na rede`
				)
			end
			out[key] = pack(v, `{where}.{key}`)
		end
		assert(n == 0 or total == n, `{where}: lista com buraco chega cortada`)
		return out
	end
	local lastArrival = 0
	local function travel(act)
		if W.silent then
			return
		end
		lastArrival = math.max(lastArrival, W.now + W.latency)
		schedule(lastArrival - W.now, thread(act, "rede"))
	end
	method("RemoteEvent", "FireServer", function(px, ...)
		assert(side == "client", "FireServer chamado no servidor")
		local s, args = st[px], table.pack(...)
		for i = 1, args.n do
			args[i] = pack(args[i], `{s.props.Name}({i})`)
		end
		travel(function()
			local e = event(px, s, "OnServerEvent")
			assert(e.count() > 0, `ninguém no servidor escuta {s.props.Name}`)
			if W.player and not st[W.player].dead then
				e.fire(W.player, table.unpack(args, 1, args.n))
			end
		end)
	end)
	method("RemoteEvent", "FireClient", function(px, player, ...)
		assert(side == "server", "FireClient chamado no aparelho")
		assert(st[player] and st[player].class.name == "Player", "FireClient sem jogador")
		local s, args = st[px], table.pack(...)
		for i = 1, args.n do
			args[i] = pack(args[i], `{s.props.Name}({i})`)
		end
		travel(function()
			local e = event(px, s, "OnClientEvent")
			if e.count() == 0 then
				e.waiting = e.waiting or {}
				table.insert(e.waiting, args) -- espera alguém escutar, como no Roblox
			else
				e.fire(table.unpack(args, 1, args.n))
			end
		end)
	end)

	local players = service("Players")
	method("Players", "GetPlayers", function()
		return if W.player and not st[W.player].dead then { W.player } else {}
	end)
	local storage = service("ReplicatedStorage")
	local services = {
		Workspace = workspace,
		Players = players,
		ReplicatedStorage = storage,
		RunService = run,
		TweenService = tweenService,
		UserInputService = uis,
		SoundService = service("SoundService"),
		StarterGui = service("StarterGui"),
		HttpService = service("HttpService"),
		DataStoreService = service("DataStoreService"),
		AnalyticsService = service("AnalyticsService"),
		Lighting = service("Lighting"),
	}
	local closing = {}
	local game = setmetatable({}, {
		__index = function(_, key)
			if key == "GetService" then
				return function(_, name)
					local s = services[name]
					if not s then
						error(
							`serviço {name}: não existe, ou o Roblox de mentira ainda não sabe dele`,
							2
						)
					end
					return s
				end
			elseif key == "IsLoaded" then
				return function()
					return true
				end
			elseif key == "BindToClose" then
				return function(_, f)
					table.insert(closing, thread(f, "server"))
				end
			end
			error(`game.{key} não é usado assim`, 2)
		end,
	})

	-- Módulos -----------------------------------------------------------------------
	local ROOTS = { client = "src/client", server = "src/server", shared = "src/shared" }
	local refs = {}
	local function ref(path)
		if not refs[path] then
			refs[path] = setmetatable({}, {
				__index = function(_, key)
					local next_ = `{path}/{key}`
					if not FILES[next_] and not FOLDERS[next_] then
						error(`{next_} não existe`, 2)
					end
					return ref(next_)
				end,
			})
			refs[refs[path]] = path
		end
		return refs[path]
	end
	st[storage].extra = { Shared = ref(ROOTS.shared) }

	W.modules = { client = {}, server = {} }
	W.onLoad = {} -- caminho -> função que recebe o módulo carregado no aparelho
	local function environment(path, where)
		local folder = string.match(path, "^(.*)/")
		local e = {
			game = game,
			workspace = workspace,
			script = ref(if string.find(path, "/init%.") then folder else path),
			task = task,
			Enum = Enums,
			Instance = {
				new = function(class, parent)
					assert(
						parent == nil,
						"Instance.new com Parent é lento: ponha o Parent por último"
					)
					return make(class)
				end,
			},
			TweenInfo = {
				new = function(time, style, direction, times, reverses, delay)
					assert(type(time) == "number", "TweenInfo sem tempo")
					assert(
						style == nil or ENUM_OF[style] == "Enum.EasingStyle",
						"TweenInfo: estilo errado"
					)
					assert(
						direction == nil or ENUM_OF[direction] == "Enum.EasingDirection",
						"TweenInfo: direção errada"
					)
					assert(not times or times == 0, "tween que repete: ensine o Roblox de mentira")
					return {
						isTweenInfo = true,
						time = time,
						style = style and style.Name or "Quad",
						delay = delay or 0,
					}
				end,
			},
			Random = {
				new = function()
					return {
						NextInteger = function(_, a, b)
							return math.random(a, b)
						end,
						NextNumber = function(_, a, b)
							return (a or 0) + math.random() * ((b or 1) - (a or 0))
						end,
					}
				end,
			},
			os = {
				clock = function()
					return W.now
				end,
				time = function()
					return math.floor(1.7e9 + W.start + W.now)
				end,
				date = os.date,
			},
			warn = function(...)
				local parts = {}
				for _, v in { ... } do
					table.insert(parts, tostring(v))
				end
				table.insert(W.warnings, table.concat(parts, " "))
			end,
			typeof = function(v)
				return if st[v] then "Instance" else typeof(v)
			end,
			require = function(target)
				local to = if type(target) == "string"
					then string.gsub(target, "^%./", folder .. "/")
					else refs[target]
				assert(to, `require de algo que não é módulo: {target}`)
				return W.load(to, where)
			end,
		}
		for _, name in
			{
				"Vector3",
				"Vector2",
				"CFrame",
				"Color3",
				"UDim2",
				"UDim",
				"NumberRange",
				"NumberSequence",
				"ColorSequence",
				"Rect",
				"Region3",
			}
		do
			e[name] = R[name]
		end
		for _, name in
			{
				"math",
				"table",
				"string",
				"buffer",
				"bit32",
				"utf8",
				"coroutine",
				"debug",
				"tostring",
				"tonumber",
				"assert",
				"error",
				"pcall",
				"xpcall",
				"select",
				"next",
				"pairs",
				"ipairs",
				"type",
				"print",
				"unpack",
				"setmetatable",
				"getmetatable",
				"rawget",
				"rawset",
				"rawequal",
				"rawlen",
			}
		do
			e[name] = getfenv(0)[name]
		end
		return setmetatable(e, {
			__index = function(_, key)
				error(`o nome "{key}" não existe em {path}`, 2)
			end,
		})
	end
	local LOADING = {}
	function W.load(path, where)
		local cache = W.modules[where]
		if cache[path] == LOADING then
			error(`módulos que se chamam em círculo: {path}`)
		elseif cache[path] == nil then
			cache[path] = LOADING
			local module = luau.load(assert(FILES[path], `{path} não existe`), {
				debugName = path,
				environment = environment(path, where),
				injectGlobals = false,
				codegenEnabled = true,
			})()
			cache[path] = module
			local act = W.onLoad[path]
			if act and where == "client" then
				act(module)
			end
		end
		return cache[path]
	end
	-- Roda um trecho como se fosse do aparelho; devolve o erro, ou nil.
	function W.try(code)
		local ok, problem = pcall(luau.load(code, {
			debugName = "trecho",
			environment = environment("src/client/Controllers/trecho", "client"),
			injectGlobals = false,
		}))
		return if ok then nil else tostring(problem)
	end
	function W.client(name)
		return W.modules.client[`src/client/Controllers/{name}`]
	end
	function W.server(name)
		return W.modules.server[`src/server/Systems/{name}`]
	end
	function W.shared(name)
		return W.modules.client[`src/shared/{name}`]
	end

	-- Começo, passo e fim -------------------------------------------------------------
	W.start = 0
	local function raise()
		if W.failure then
			error(W.failure, 0)
		end
	end
	function W.join(userId, start)
		W.start = start or 0
		W.run("server", function()
			W.load("src/server/init.server", "server")
		end)
		raise()
		local player =
			service("Player", { Name = "Pessoa", DisplayName = "Ana", UserId = userId or 1 })
		W.player = player
		st[player].props.Parent = players
		table.insert(st[players].kids, player)
		W.playerGui = make("PlayerGui", true)
		st[W.playerGui].props.Parent = player
		table.insert(st[player].kids, W.playerGui)
		st[players].props.LocalPlayer = player
		event(players, st[players], "PlayerAdded").fire(player)
		raise()
		W.run("client", function()
			W.load("src/client/init.client", "client")
		end)
		raise()
	end
	function W.step(dt)
		W.now += dt
		W.frames += 1
		-- quem está na hora, na ordem em que foi marcado
		local due = {}
		for i = #queue, 1, -1 do
			if queue[i].at <= W.now then
				table.insert(due, 1, table.remove(queue, i))
			end
		end
		table.sort(due, function(a, b)
			return a.at < b.at
		end)
		for _, job in due do
			resume(job.co, table.unpack(job.args, 1, job.args.n))
		end
		for i = #tweens, 1, -1 do
			local t = tweens[i]
			if t and t.step(dt) then
				table.remove(tweens, i)
				t.Completed.fire(Enums.PlaybackState.Completed)
			end
		end
		for _, r in renders do
			resume(thread(r.f, "client"), dt)
		end
		for _, name in { "Heartbeat", "RenderStepped" } do
			local e = st[run].signals[name]
			if e then
				e.fire(dt)
			end
		end
		raise()
	end
	function W.leave()
		event(players, st[players], "PlayerRemoving").fire(W.player)
		renders = {}
		for _ = 1, 200 do
			W.step(1 / 20)
		end
	end
	function W.dead(px)
		return st[px].dead == true
	end
	W.prop = function(px, key)
		return st[px].props[key]
	end
	return W
end

return Roblox
