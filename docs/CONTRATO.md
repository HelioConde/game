# Contrato do projeto (Roblox, Luau `--!strict`)

RPG de ação de fase lateral 2D, um jogador, inspirado nas MECÂNICAS de Grand Chase
(personagens, nomes, monstros e arte são ORIGINAIS; nunca copiar os do jogo).
Heroína original e 1ª classe: **Lia, ARQUEIRA** (arco grande, aljava, cabelo azul-petróleo, roupa branca e laranja).
NÃO tem espada. Forte de longe, frágil de perto: a graça é manter distância, recuar atirando e usar o ar.
Direção visual: anime com traço preto (Highlight), mas ainda PROVISÓRIO, em blocos.
O dono do jogo pediu: primeiro tudo funcionando e gostoso, depois arte e animação.
Público: maioria no celular. Textos do jogo em português do Brasil.

Leia também `docs/DECISOES.md` (decisões do dono do jogo; vencem este arquivo).

## Regras
- Câmera SEMPRE 2D: de lado, reta, sem perspectiva perceptível. Nunca girar.
- Mundo: `Vector3.new(x, y, 0)`. Câmera em +Z olhando para -Z; +x é direita na tela.
- `src/shared/Dungeon.luau` decide tudo; o cliente só desenha e manda botões.
- Sem assets enviados: só Parts e sons `rbxasset://`. Partes ancoradas, CanCollide/CanQuery/CanTouch = false.
- Módulos vizinhos: `require("./X")`. Compartilhados: `require(ReplicatedStorage.Shared.X)`.
- Cada agente só edita os arquivos dele. Precisa de algo em outro arquivo? Relate, não edite.

## Interfaces (assinaturas exatas)
```lua
-- Doll.luau: bonecos. kind: "heroi" | "geleca" | "cogumelo" | "guaxinim" | "chefe"
export type View = { x: number, y: number, dir: number, state: string, t: number, dur: number,
  atk: string?, move: string, air: boolean, moving: boolean, hp: number, -- hp 0..1
  charge: number, blink: boolean }
Doll.new(kind: string): Doll
Doll.update(doll: Doll, view: View, dt: number)
Doll.flash(doll: Doll)          -- pisca branco (~0.07 s) ao apanhar
Doll.destroy(doll: Doll)
Doll.dress(doll: Doll, outfit: Outfits.Outfit) -- troca a roupa na hora, sem recriar o boneco
-- shared/Outfits.luau (do agente de personagens): fichas de personagem, conjuntos, acessórios
-- World.luau: cenário das 5 salas de Stage.luau, plataformas e fundo com paralaxe
World.build()
World.update(camX: number, dt: number)
-- CameraRig.luau
CameraRig.reset(x: number)
CameraRig.shake(amount: number) -- 0.3 leve, 2 enorme
CameraRig.update(x: number, y: number, left: number, right: number, dt: number): number -- devolve camX
-- Controls.luau
Controls.start()
Controls.press(action: string)   -- "attack" | "jump" | "dash" | "skill1" | "skill2" | "skill3"
Controls.release(action: string) -- só "attack" importa (segurar carrega)
Controls.stick(x: number, down: boolean) -- direcional do toque
Controls.read(): Dungeon.Input   -- consome os apertos
Controls.confirm(): boolean      -- apertou atacar/Enter/toque num painel; consome
Controls.clear()
-- Hud.luau: tela da luta
Hud.start()
Hud.update(d: Dungeon.Dungeon, save: Progress.Save, dt: number)
Hud.setVisible(on: boolean) -- false na entrada e no acampamento; com tela por cima some sozinho
Hud.onMenu(act: () -> ()) -- botão de menu da luta (Tab, LB ou o ícone)
Hud.callout(text: string, color: Color3?)
Hud.damage(at: Vector3, amount: number, style: string) -- "" | "big" | "echo" | "hurt" | "heal"
Hud.rank(letter: string, progress: number) -- nota ao vivo (F..SS), canto superior direito
Hud.freeze(color: Color3?) -- tinge o fundo no especial; nil tira
Hud.notice(id: number) -- "!" em cima do monstro
Hud.hint(hint: Hint?) -- usado pelo Guide
-- Guide.luau: dicas do primeiro minuto
Guide.start(done: { [string]: boolean })
Guide.update(d: Dungeon.Dungeon, input: Dungeon.Input, dt: number)
Guide.onLearned(fn: (id: string) -> ())
-- Telas cheias. Cada uma avisa Ui.cover, e HUD e CampBar somem por baixo. Nenhuma se
-- fecha sozinha: quem abriu chama close(). Os tipos Info e Actions estão no arquivo.
Entry.open(info, on) · Entry.update(dt) · Entry.close() · Entry.isOpen()
Menu.open({ settings }, { resume, camp?, change }) · Menu.close() · Menu.isOpen()
Gate.open(info, { play, gear, back? }) · Gate.close() · Gate.isOpen() -- mapa e ficha da masmorra
  -- info.missionsFor?(dificuldade) -> { Ui.Mission }: troca as missões ao mudar de ponto no mapa
Reward.open(items, info, onDone) · Reward.isOpen() -- esta fecha sozinha
Result.open(info, on) · Result.setMissions(list) · Result.close() · Result.isOpen()
  -- info aceita também damage?, hurts?, drops? (Loot.Item serve), titles? (nomes novos), character?
Result.framing(): (number, number, number) -- para CameraRig.portrait(true, ...)
-- Banner.luau: faixas curtas; somem sozinhas ou com um toque, e só então chamam onDone
Banner.ready(difficulty, onDone) · Banner.complete(onDone) · Banner.isOpen()
Gate.prepare() · Banner.prepare() · Result.prepare() -- montam sem mostrar; chame no carregamento
-- CampBar.luau: barra, missões e avisos do acampamento
CampBar.open(info, on) · CampBar.update(x, dt): string? · CampBar.say(text) · CampBar.close()
-- Wardrobe.luau: Personagem + Inventário
Wardrobe.start(onChange: (Outfits.Outfit) -> ())
Wardrobe.open(bag: Loot.Bag, character: string, save: Progress.Save?)
Wardrobe.album({ collection, titles }, { collect, title }) -- abas Coleção e Títulos (Album.luau); chame antes
  -- de abrir e de novo quando os dados mudarem
Wardrobe.framing(): (number, number, number) -- para CameraRig.portrait(true, ...)
Wardrobe.close()
Wardrobe.isOpen(): boolean
-- Ui.luau: estilo e peças de tela · Stick.luau: direcional do toque · Numbers.luau: números de dano ·
-- Tile.luau: quadradinho de item (inventário, coleção, recompensas)
```
`Game.luau` e `Fx.luau` são do coordenador e juntam tudo.

## Arqueira (decisão do dono do jogo; vale sobre qualquer texto antigo que fale em espada)
Poses em `Config.Attack.pose`: `shoot` (tiro reto) · `shootUp` · `shootDown` (tiro no ar, diagonal para baixo) ·
`strong` (puxa muito a corda, tiro final) · `kick` (chute de perto / chute deslizante da corrida) ·
`fan` (leque) · `pierce` (flecha carregada) · `rain` (atira para o céu).
- `g1..g3`: flechas rápidas; `g4`: duas flechas; `g5`: flecha forte que derruba. Monstro colado nela: vira chute que afasta.
- `a1..a3`: tiros no ar para baixo, que seguram Lia um pouco no ar.
- `d1`: corrida + ataque = chute deslizante que joga para cima.
- `s1` leque de flechas · `s2` flecha perfurante · `s3` tempestade de flechas na tela.
- `Shot` ganha `vy: number` e `kind: "arrow" | "strong" | "pierce" | "rain" | "stone" | "fruit"`.

## Controles
Setas ou A/D andam · Z, J ou clique bate (segurar carrega, soltar solta o especial) ·
↑, W ou Espaço pula (2x = pulo duplo) · ↓/S + pulo desce da plataforma ·
dois toques para o lado, Shift ou K = corrida/esquiva · 1, 2, 3 = especiais ·
controle: X bate, A pula, B corre, Y especial 1, RB 2, RT 3 · toque: direcional + botões.

## Verificar
```sh
T=/tmp/claude-0/s/438925368409/scratchpad/tools
$T/stylua/stylua <arquivo>
$T/rojo/rojo sourcemap default.project.json -o /tmp/claude-0/s/438925368409/scratchpad/<seu-nome>.json
$T/lsp/luau-lsp analyze --sourcemap=<esse json> --definitions=$T/types.d.luau src
$T/lune/lune run tests/sim 0.5
```
Não existe Roblox Studio aqui: nunca afirme que testou no Studio.
Referência de código que já funcionou: `versao1-luta/src/client/Controllers/`.
