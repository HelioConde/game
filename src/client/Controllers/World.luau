--!strict
-- Motor do cenário. Os desenhos ficam em Stages (masmorra), Camp (acampamento) e
-- Night (tela de entrada); aqui está como cada camada anda, muda de cor e some.
--
-- São seis planos, e cada um passa na tela numa velocidade: o céu fica parado, o
-- que está longe passa devagar, a fase é 100% e a frente, colada no monitor, passa
-- mais rápido. A câmera quase não tem perspectiva, então a velocidade vem de mover
-- as camadas, e não da distância delas.
-- z: fase de -10 a 5 · camadas de trás de -16 a -62 · frente em 14.

local Workspace = game:GetService("Workspace")

local Camp = require("./Camp")
local Night = require("./Night")
local Scenery = require("./Scenery")
local Stages = require("./Stages")

type Shape = Scenery.Shape
type Art = Scenery.Art
type Theme = Scenery.Theme
type Colors = Scenery.Colors
type Place = Scenery.Place

local BLEND = 16 -- as cores mudam ao longo desta distância da divisa entre temas
local FAR_SPEED, FAR_Z = 0.15, -51
local EDGE_SPEED, CROSS_SPEED = 1.45, 1.65
local EYE = 205 -- distância da câmera (muda pouco com o zoom)
local VIEW = 78 -- a câmera nunca mostra mais que isto de largura
local MIN_MOVE = 0.03 -- menos que isso não chega a um pixel
local SKY_BANDS = 9
local MOTES = 18
local MOTE_W, MOTE_H = 90, 34 -- área em volta da câmera em que eles dão a volta
local NEARBY = 46 -- o que se mexe sozinho fora disto fica parado
local AHEAD = 50 -- um trecho da fase entra no mundo a esta distância da câmera

type Slot = { index: number, parts: { Part }, art: Art, alpha: number, k: number }
type Lane = {
	kind: string, -- "map" | "light" | "top" | "bottom" | "cross"
	follow: number, -- 0 = presa ao mapa, 1 = presa à tela, negativo = corre na frente
	z: number,
	step: number,
	draw: { (number) -> Art },
	slots: { Slot },
	parts: { BasePart },
	frames: { CFrame },
}
type FarPart = { part: Part, shape: Shape, base: CFrame }
type FarSet = {
	folder: Folder,
	parts: { FarPart },
	list: { BasePart },
	frames: { CFrame },
	middle: number,
	shown: number,
}
type Scene = {
	place: Place,
	folder: Folder,
	length: number,
	far: { FarSet },
	farHome: Folder,
	map: { Lane },
	front: { Lane },
	sky: { Part },
	disc: { Part },
	motes: { Part },
	movers: { Scenery.Mover },
	zones: { Scenery.Zone },
	stageHome: Folder,
	panel: Part?,
	pictures: { { theme: number, label: ImageLabel } },
	mix: number,
	cam: number,
	colors: Colors,
}

local World = {}

local scenes: { [string]: Scene } = {}
local scene: Scene
local clock = 0
local drift, drifted = Vector3.zero, Vector3.zero
local moving: { BasePart } = {} -- ciscos, água e o que se mexe por perto
local movingTo: { CFrame } = {}
local groundShare = 0 -- parte da tela que é chão, com a câmera em repouso
local lastSeen = 0

local vary = Scenery.vary

-- Quanto uma camada em `z` acompanha a câmera para passar na velocidade pedida.
local function followFor(speed: number, z: number): number
	return 1 - speed * (EYE - z) / EYE
end

local function bulk(parts: { BasePart }, frames: { CFrame })
	Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

------------------------------------------------------------------- montar

local function newFolder(parent: Instance, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function newLane(
	parent: Instance,
	kind: string,
	speed: number,
	z: number,
	step: number,
	pieces: number,
	draw: { (number) -> Art }
): Lane
	local lane: Lane = {
		kind = kind,
		follow = if speed == 1 then 0 else followFor(speed, z),
		z = z,
		step = step,
		draw = draw,
		slots = {},
		parts = {},
		frames = {},
	}
	-- o bastante para cobrir a tela mais larga, com folga para o tamanho do desenho
	local count = math.ceil((VIEW * (EYE - z) / EYE + 14) / step)
	for i = 1, count do
		local parts: { Part } = {}
		for n = 1, pieces do
			local p = Scenery.part(parent)
			p.Transparency = 1
			parts[n] = p
			table.insert(lane.parts, p)
			table.insert(lane.frames, CFrame.identity)
		end
		lane.slots[i] = { index = math.huge, parts = parts, art = {}, alpha = 0, k = 0 }
	end
	return lane
end

-- Um painel parado na tela, com uma imagem por tema que tiver. Só é criado quando
-- existe alguma; o céu de blocos continua atrás.
local function buildPictures(new: Scene)
	local surface: SurfaceGui
	for i, theme in new.place.themes do
		if theme.image then
			if not new.panel then
				local panel = Scenery.part(new.folder)
				panel.Transparency = 1
				new.panel = panel
				surface = Instance.new("SurfaceGui")
				surface.Face = Enum.NormalId.Back -- o lado virado para a câmera
				surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				surface.PixelsPerStud = 20
				surface.LightInfluence = 0 -- cores iguais às do desenho
				surface.Parent = panel
			end
			local label = Instance.new("ImageLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.ScaleType = Enum.ScaleType.Crop
			label.ImageTransparency = 1
			label.Image = theme.image
			label.Parent = surface
			table.insert(new.pictures, { theme = i, label = label })
		end
	end
end

local function build(place: Place): Scene
	local folder = Instance.new("Folder")
	folder.Name = place.name
	local first = place.themes[1]
	local new: Scene = {
		place = place,
		folder = folder,
		length = place.room * #place.themes,
		far = {},
		farHome = newFolder(folder, "Longe"),
		map = {},
		front = {},
		sky = {},
		disc = {},
		motes = {},
		movers = {},
		zones = {},
		stageHome = newFolder(folder, "Fase"),
		panel = nil,
		pictures = {},
		mix = 0,
		cam = math.huge,
		colors = Scenery.colors(first, first, 0),
	}

	local sky = newFolder(folder, "Céu")
	for i = 1, SKY_BANDS do
		new.sky[i] = Scenery.part(sky)
		new.sky[i].Size =
			Vector3.new(260, if i == 1 then 46 elseif i == SKY_BANDS then 120 else 3.6, 1)
	end
	for i = 1, 2 do
		new.disc[i] = Scenery.part(sky)
	end
	buildPictures(new)

	local far = new.farHome
	for i, draw in place.far do
		local set: FarSet = {
			folder = newFolder(far, `{i}`),
			parts = {},
			list = {},
			frames = {},
			middle = (i - 0.5) * place.room,
			shown = -1,
		}
		for n, s in draw() do
			local p = Scenery.part(set.folder)
			Scenery.shape(p, s, 1, 0.6)
			p.Transparency = 1
			table.insert(set.parts, {
				part = p,
				shape = s,
				base = Scenery.frame(s, 0, 0, FAR_Z + i * 0.7 + n * 0.02, 1),
			})
			table.insert(set.list, p)
			table.insert(set.frames, CFrame.identity)
		end
		new.far[i] = set
	end

	for _, l in place.layers do
		local kind = if l.light then "light" else "map"
		local lane =
			newLane(newFolder(folder, l.name), kind, l.speed, l.z, l.step, l.pieces, l.draw)
		table.insert(new.map, lane)
	end
	local front = newFolder(folder, "Frente")
	if place.tops then
		table.insert(new.front, newLane(front, "top", EDGE_SPEED, 14, 23, 3, place.tops))
	end
	if place.bottoms then
		table.insert(new.front, newLane(front, "bottom", EDGE_SPEED, 14, 23, 3, place.bottoms))
	end
	if place.cross then
		table.insert(new.front, newLane(front, "cross", CROSS_SPEED, 14, 62, 2, place.cross))
	end

	local air = newFolder(folder, "Ar")
	for i = 1, MOTES do
		local p = Scenery.part(air)
		local size = (0.28 + vary(i + 200) * 0.3) * (place.dust or 1)
		p.Size = Vector3.new(size * 1.5, size, 0.1)
		new.motes[i] = p
	end
	local movers, zones = place.stage(new.stageHome)
	new.movers, new.zones = movers, zones or {}
	return new
end

--------------------------------------------------------------------- cor

-- Os dois temas por perto e quanto do segundo já aparece.
local function mixAt(x: number): (number, number, number)
	local themes = #scene.place.themes
	if themes == 1 then
		return 1, 1, 0
	end
	local room = scene.place.room
	local edge = math.clamp(math.round(x / room), 1, themes - 1)
	local k = math.clamp((x - edge * room) / (BLEND * 2) + 0.5, 0, 1)
	return edge, edge + 1, k * k * (3 - 2 * k)
end

local function dye(slot: Slot)
	for i, p in slot.parts do
		local s = slot.art[i]
		if s then
			p.Color = Scenery.tint(scene.colors, s)
		end
	end
end

local function dyeAll(x: number)
	local i, j, m = mixAt(x)
	if scene.mix == i + m then
		return
	end
	scene.mix = i + m
	local a, b = scene.place.themes[i], scene.place.themes[j]
	local colors = Scenery.colors(a, b, m)
	scene.colors = colors

	for n, band in scene.sky do
		band.Color = colors.haze:Lerp(colors.sky, (n - 1) / (SKY_BANDS - 1))
	end
	local longe = scene.farHome
	for n, set in scene.far do
		local shown = if n == i then 1 - m elseif n == j then m else 0
		for _, one in set.parts do
			one.part.Color = Scenery.tint(colors, one.shape)
			if set.shown ~= shown then
				one.part.Transparency = 1 - (1 - (one.shape.clear or 0)) * shown
			end
		end
		set.shown = shown
		-- o fundo de outra fase sai do mundo em vez de ficar invisível
		local home = if shown > 0 then longe else nil
		if set.folder.Parent ~= home then
			set.folder.Parent = home
		end
	end
	for _, lane in scene.map do
		local power = a.beams + (b.beams - a.beams) * m
		for _, slot in lane.slots do
			dye(slot)
			if lane.kind == "light" then
				for _, p in slot.parts do
					p.Transparency = 1 - 0.2 * power
				end
			end
		end
	end

	local covered = 0 -- quanto a imagem já tampa o céu de blocos
	for _, picture in scene.pictures do
		local shown = if picture.theme == i then 1 - m elseif picture.theme == j then m else 0
		picture.label.ImageTransparency = 1 - shown
		covered += shown
	end
	local disc = a.disc:Lerp(b.disc, m)
	for _, p in scene.disc do
		p.Color = colors.light:Lerp(colors.glow, 0.12)
		p.Size = Vector3.new(disc.Z, disc.Z, 0.4)
		p.Transparency = covered
	end
	drift = a.drift:Lerp(b.drift, m)
	for _, p in scene.motes do
		p.Color = colors.mote:Lerp(colors.haze, 0.15)
	end
end

------------------------------------------------------------------- mover

-- Um desenho novo entrou pela beirada da tela: veste as peças que tinham saído.
local function dressSlot(lane: Lane, slot: Slot, index: number)
	slot.index = index
	slot.k = 0
	local seenAt = index * lane.step / (1 - lane.follow) -- ponto do mapa
	local theme = math.clamp(math.floor(seenAt / scene.place.room) + 1, 1, #scene.place.themes)
	slot.art = lane.draw[(theme - 1) % #lane.draw + 1](index)
	if lane.kind == "map" or lane.kind == "light" then
		for i, p in slot.parts do
			local s = slot.art[i]
			if s then
				Scenery.shape(p, s, 1, 0.8)
			end
			if lane.kind == "map" then
				p.Transparency = if s then s.clear or 0 else 1
			end
		end
		dye(slot)
	else
		-- silhueta: a cor é a do lugar dela, e não muda com a câmera
		local t = scene.place.themes[theme]
		local colors = Scenery.colors(t, t, 0)
		for i, p in slot.parts do
			local s = slot.art[i]
			if s then
				p.Color = Scenery.tint(colors, s)
			end
		end
	end
end

local function moveMap(camX: number)
	for _, lane in scene.map do
		local first = math.ceil(camX * (1 - lane.follow) / lane.step - #lane.slots / 2)
		local changed = lane.follow ~= 0
		if not changed and lane.slots[first % #lane.slots + 1].index == first then
			local last = first + #lane.slots - 1
			if lane.slots[last % #lane.slots + 1].index == last then
				continue -- presa ao mapa e com todos os desenhos no lugar
			end
		end
		local count = 0
		for index = first, first + #lane.slots - 1 do
			local slot = lane.slots[index % #lane.slots + 1]
			if slot.index ~= index then
				dressSlot(lane, slot, index)
				changed = true
			end
			local x = index * lane.step + camX * lane.follow
			for i, p in slot.parts do
				count += 1
				local s = slot.art[i]
				lane.parts[count] = p
				lane.frames[count] = if s
					then Scenery.frame(s, x, 0, lane.z + i * 0.02, 1)
					else CFrame.new(x, -60, lane.z)
			end
		end
		if changed then
			bulk(lane.parts, lane.frames)
		end
	end
end

-- Só o trecho da fase perto da câmera fica no mundo.
local function moveZones(camX: number)
	for _, zone in scene.zones do
		local near = camX > zone.from - AHEAD and camX < zone.to + AHEAD
		local home = if near then scene.stageHome else nil
		if zone.folder.Parent ~= home then
			zone.folder.Parent = home
		end
	end
end

local FAR_RATE = 1 - followFor(FAR_SPEED, FAR_Z)

local function moveFar(camX: number)
	for _, set in scene.far do
		if set.shown > 0 then
			local offset = Vector3.new(camX - (camX - set.middle) * FAR_RATE, 0, 0)
			for i, one in set.parts do
				set.frames[i] = one.base + offset
			end
			bulk(set.list, set.frames)
		end
	end
end

-- Tudo que se mexe sozinho, numa chamada só.
local function moveAmbient(camX: number, dt: number)
	clock += dt
	drifted += drift * dt
	local count = 0
	local function put(part: BasePart, cf: CFrame)
		count += 1
		moving[count], movingTo[count] = part, cf
	end
	for i, p in scene.motes do
		local depth = 0.75 + vary(i) * 0.4 -- cada um numa velocidade: dá profundidade
		local sway = math.sin(clock * (0.6 + vary(i + 40)) + i) * drift.Z
		local x = vary(i + 80) * MOTE_W + drifted.X * depth + sway - camX * (1 - 0.15 * depth)
		local y = vary(i + 120) * MOTE_H + drifted.Y * depth
		local at = CFrame.new(camX + x % MOTE_W - MOTE_W / 2, y % MOTE_H, -5.8 - i * 0.02)
		put(p, at * CFrame.Angles(0, 0, sway + i))
	end
	for _, set in scene.far do
		if set.shown > 0 then
			local x = camX - (camX - set.middle) * FAR_RATE
			for i, one in set.parts do
				local flow = one.shape.flow
				if flow then
					put(one.part, one.base + Vector3.new(x, -((clock * 7 + i * 3.3) % flow), 0))
				end
			end
		end
	end
	for _, m in scene.movers do
		if math.abs(m.x - camX) < NEARBY then
			put(m.part, m.at(clock))
		end
	end
	for i = #moving, count + 1, -1 do
		moving[i], movingTo[i] = nil, nil
	end
	bulk(moving, movingTo)
end

------------------------------------------------------------------ frente

-- Regra: a frente nunca esconde a luta. A copa fica acima das cabeças, o mato fica
-- na faixa de terra, e só o que cruza a tela passa pelo meio: fino, bem
-- transparente e quase invisível perto de quem está em `avoid`.
local EDGE_CLEAR, CROSS_CLEAR, GHOST = 0.3, 0.68, 0.94
local AVOID = 4 -- studs de folga em volta de cada um
local HEADS = 19.5 -- altura da cabeça de quem está na plataforma mais alta

local function moveFront(camX: number, dt: number, avoid: { number }?)
	local camera = Workspace.CurrentCamera
	local at = camera.CFrame.Position
	if at.Z < 28 then
		return -- a câmera ainda não foi para o lugar
	end
	local seen = 2 * at.Z * math.tan(math.rad(camera.FieldOfView / 2))
	local show = math.clamp((seen - 14) / 6, 0, 1) -- some na tela de armadura
	local bottom = at.Y - seen / 2
	if show == 1 and math.abs(seen - lastSeen) < 0.01 then -- fora do vaivém do zoom
		groundShare = math.max(groundShare, -bottom / seen)
	end
	lastSeen = seen
	local rise = math.max(0, bottom + groundShare * seen) -- a câmera sobe com a heroína no alto
	-- de perto não sobra tela acima das cabeças: a copa some
	local roof = math.clamp((seen * (1 - groundShare) - HEADS) / 3, 0, 1)
		* (1 - 0.8 * math.clamp(rise / 3, 0, 1))
	local ease = 1 - math.exp(-9 * dt)

	for _, lane in scene.front do
		local scale = at.Z / (at.Z - lane.z) -- a frente aparece um tico maior
		local tall = seen / scale -- altura da tela no plano da frente
		local kind = lane.kind
		local k = tall / 31
		local base, clear = at.Y, CROSS_CLEAR
		if kind == "top" then
			base, clear = at.Y + tall / 2, 1 - (1 - EDGE_CLEAR) * roof
		elseif kind == "bottom" then
			base, clear = at.Y - rise * scale - tall / 2, EDGE_CLEAR
			-- o mato encolhe para caber na terra: 4 studs é o mais alto dos desenhos
			k = math.min(k, math.max(0.1, (groundShare * seen - 1.1) / scale) / 4)
		end
		local first = math.ceil(camX * (1 - lane.follow) / lane.step - #lane.slots / 2)
		local count = 0
		for index = first, first + #lane.slots - 1 do
			local slot = lane.slots[index % #lane.slots + 1]
			local fresh = slot.index ~= index
			if fresh then
				dressSlot(lane, slot, index)
			end
			local x = index * lane.step + camX * lane.follow
			local want = clear
			if kind == "cross" then
				local onMap = camX + (x - camX) * scale
				local reach = slot.art[1].w * k / 2 + AVOID
				if not avoid then
					want = GHOST
				else
					for _, other in avoid do
						if math.abs(other - onMap) < reach then
							want = GHOST
						end
					end
				end
			end
			local alpha = (1 - want) * show
			slot.alpha = if fresh then alpha else slot.alpha + (alpha - slot.alpha) * ease
			local resize = math.abs(slot.k - k) > 0.01
			if resize then
				slot.k = k
			end
			for i, p in slot.parts do
				local s = slot.art[i]
				count += 1
				lane.parts[count] = p
				if resize then
					Scenery.shape(p, s, k, 0.2)
				end
				lane.frames[count] = Scenery.frame(s, x, base, lane.z + i * 0.3, k)
				local transparency = 1 - slot.alpha
				if math.abs(p.Transparency - transparency) > 0.01 then
					p.Transparency = transparency
				end
			end
		end
		bulk(lane.parts, lane.frames)
	end
end

local function movePanel()
	local panel = scene.panel
	if not panel then
		return
	end
	local camera = Workspace.CurrentCamera
	local at, view = camera.CFrame.Position, camera.ViewportSize
	local tall = 2 * (at.Z + 60) * math.tan(math.rad(camera.FieldOfView / 2)) * 1.04
	local size = Vector3.new(tall * math.max(1, view.X / math.max(1, view.Y)), tall, 0.1)
	if (panel.Size - size).Magnitude > 0.1 then
		panel.Size = size
	end
	panel.CFrame = CFrame.new(at.X, at.Y, -60)
end

local function moveSky(camX: number)
	local y = -40
	for _, band in scene.sky do
		local h = band.Size.Y
		band.CFrame = CFrame.new(camX, y + h / 2, -62)
		y += h
	end
	local i, j, m = mixAt(camX)
	local disc = scene.place.themes[i].disc:Lerp(scene.place.themes[j].disc, m)
	-- dois quadrados cruzados fazem o disco do sol e da lua
	for n, p in scene.disc do
		p.CFrame = CFrame.new(camX + disc.X, disc.Y, -58 + n * 0.1)
			* CFrame.Angles(0, 0, n * math.pi / 4)
	end
end

---------------------------------------------------------------- reflexo

-- Cópia de cabeça para baixo de um boneco, para o chão espelhado da entrada. Bloco
-- e cunha são iguais dos dois lados em X, então basta espelhar os eixos.
-- Só ganha cópia a peça cujo reflexo cabe na tela: as pernas, e não o corpo todo.
local RECHECK = 0.5 -- segundos entre uma conferida e outra se o boneco trocou de roupa
local reflected: Model? = nil
local originals: { Part } = {}
local copies: { [number]: Part } = {}
local reflecting: { BasePart } = {}
local copyFrames: { CFrame } = {}
local checkIn = 0

local function clearMirror()
	for _, p in copies do
		p:Destroy()
	end
	table.clear(copies)
	table.clear(originals)
	checkIn = 0
end

local function findOriginals(model: Model)
	local count, same = 0, true
	local kids = model:GetChildren()
	for _, p in kids do
		if p:IsA("Part") then
			count += 1
			same = same and originals[count] == p
		end
	end
	if same and count == #originals then
		return
	end
	clearMirror() -- trocou de roupa
	for _, p in kids do
		if p:IsA("Part") then
			table.insert(originals, p)
		end
	end
end

local function moveMirror(dt: number)
	local model = reflected
	if not model then
		return
	end
	checkIn -= dt
	if checkIn <= 0 then
		findOriginals(model)
		checkIn = RECHECK
	end
	local camera = Workspace.CurrentCamera
	local eye = camera.CFrame.Position
	local bottom = eye.Y - eye.Z * math.tan(math.rad(camera.FieldOfView / 2))
	table.clear(reflecting)
	table.clear(copyFrames)
	for i, p in originals do
		local cf, size = p.CFrame, p.Size
		local at = cf.Position
		if -at.Y + size.Magnitude / 2 < bottom - 0.5 then
			continue -- abaixo da tela
		end
		local known: Part? = copies[i]
		local copy = known or Scenery.part(scene.folder)
		if not known then
			copy.Transparency = 0.72
			copy.Shape = p.Shape
			copies[i] = copy
		end
		if copy.Size ~= size then
			copy.Size = size
		end
		if copy.Color ~= p.Color then
			copy.Color = p.Color
		end
		local right, up = cf.RightVector, cf.UpVector
		table.insert(reflecting, copy)
		table.insert(
			copyFrames,
			CFrame.fromMatrix(
				Vector3.new(at.X, -at.Y, at.Z),
				Vector3.new(-right.X, right.Y, -right.Z),
				Vector3.new(up.X, -up.Y, up.Z)
			)
		)
	end
	if #reflecting > 0 then
		bulk(reflecting, copyFrames)
	end
end

-------------------------------------------------------------------- uso

-- "masmorra" | "acampamento" | "entrada". Monta na primeira vez e guarda.
function World.show(name: string)
	local known: Scene? = scenes[name]
	if known and known == scene then
		return
	end
	if scene then
		scene.folder.Parent = nil
	end
	local place = if name == "acampamento"
		then Camp.place
		elseif name == "entrada" then Night.place
		else Stages
	scene = known or build(place)
	scenes[name] = scene
	scene.mix, scene.cam = 0, math.huge
	groundShare, lastSeen = 0, 0
	drifted = Vector3.zero
	World.mirror(nil)
	scene.folder.Parent = Workspace
	World.update(scene.length / 2, 0)
end

function World.build()
	World.show("masmorra")
end

-- Reflete no chão o modelo dado (só para a tela de entrada); nil tira.
function World.mirror(model: Model?)
	reflected = model
	if not model then
		clearMirror()
	end
end

-- avoid: x da heroína, dos monstros vivos e dos tiros inimigos. O que passa na
-- frente da câmera quase some perto deles; sem a lista, fica sempre quase invisível.
function World.update(camX: number, dt: number, avoid: { number }?)
	if math.abs(camX - scene.cam) >= MIN_MOVE then
		scene.cam = camX
		dyeAll(camX)
		moveSky(camX)
		moveFar(camX)
		moveMap(camX)
		moveZones(camX)
	end
	moveAmbient(camX, dt)
	moveFront(camX, dt, avoid)
	movePanel()
	moveMirror(dt)
end

return World
