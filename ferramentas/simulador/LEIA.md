# Simulador: fotos e vídeos do jogo sem o Roblox

Roda o cliente de verdade (`src/`) num Roblox de mentira e desenha os quadros com o Chromium. **Não tem som, não mede FPS e não prova que o Studio se comporta igual.**

Antes: `bash ferramentas/instalar.sh`. É preciso ter Node, Playwright com Chromium e ffmpeg. Rode tudo **de dentro desta pasta**.

| Roteiro | Mostra | Exemplo |
|---|---|---|
| `fluxo.luau` | entrada, acampamento, mapa, luta | `lune run fluxo.luau 0.1 12 fluxo.json fluxo` |
| `partida.luau` | um robô lutando | `lune run partida.luau 5 12 partida.json play` |
| `demo.luau` | correr, pular e lutar | `lune run demo.luau 5 12 demo.json demo` |
| `cena.luau` | uma habilidade isolada; o último número é 1, 2 ou 3 | `lune run cena.luau 6 11.5 cena.json cena key 2 x 4 2` |
| `eco.luau` | robô usando as 3 habilidades na sala 2 | `lune run eco.luau 5 14 eco.json play key 2` |
| `bonecos.luau` | Lia sem armadura, com a inicial e com a Guardiã | `lune run bonecos.luau 0 0.2 bonecos.json idle` |

`lune` é `../../.ferramentas/lune`. Argumentos: início e fim em segundos, arquivo de saída, roteiro, `key` ou `touch`, sala inicial.

- **Foto:** `node shoot.js cena.json quadros/ 60,90 2` (quadros escolhidos; o 2 é a nitidez).
- **Vídeo:** `bash par.sh cena.json quadros/ 1 160 4` e depois `ffmpeg -framerate 30 -pattern_type glob -i 'quadros/*.png' -c:v libx264 -crf 20 -pix_fmt yuv420p -movflags +faststart saida.mp4`.
- **De perto:** `python3 closeup.py demo.json perto.json 9` faz a câmera seguir a heroína. `shoott.js` tira com fundo transparente.
- `arvore-desenho.js` desenha as imagens da árvore de habilidades (recebe o caminho de uma fonte Montserrat).
