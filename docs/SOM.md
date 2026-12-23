# Som do jogo

Todo o som é **original**: foi calculado por um programa (`assets/audio/gerar.py`), sem gravação e sem melodia de outra pessoa. Por isso a licença é nossa.

**Situação:** os arquivos estão prontos, mas o jogo ainda toca os sons padrão do Roblox e **não tem música**. Isso muda quando os 5 arquivos forem enviados ao Roblox com a conta do dono.

**Não verificado:** quem fez não consegue ouvir. Volume, afinação e emenda foram medidos por números. Se é bonito, só o dono pode dizer.

## Ouvir antes de enviar
Em `docs/som/`, com o nome de cada som na tela:
| Vídeo | O que tem |
|---|---|
| `0-demo-curta.mp4` | 1 minuto: uma luta e um pedaço de cada música |
| `1-luta-completa.mp4` | a luta, do combo à vitória |
| `2-musicas.mp4` | as 4 músicas, com aviso na hora em que recomeçam |
| `3-sons-da-lia.mp4` | tiros, notas, especiais, pulo, dor |
| `4-monstros-e-chefe.mp4` | monstros e chefe |
| `5-telas-e-premios.mp4` | botões, baú, nível, vitória |

**O que me dizer:** o nome que aparece na tela e "gostei", "não gostei", "alto demais" ou "baixo demais".

## Enviar ao Roblox (depois de aprovar)
São **5 arquivos**, na pasta `assets/audio/`. Enviar é grátis: o limite é de 100 áudios a cada 30 dias, ou 2.000 com documento verificado.

1. Entre em [create.roblox.com/dashboard/creations](https://create.roblox.com/dashboard/creations) com **a mesma conta dona do jogo**.
2. Abra **Development Items** (Itens de desenvolvimento) e depois **Audio**.
3. Clique em **Upload Asset** e escolha o arquivo. Preencha nome e descrição.
4. Faça isso para os 5. Cada um passa por uma análise do Roblox antes de tocar.
5. Abra cada áudio e copie o **número** dele (Asset ID).
6. Mande os 5 números, dizendo qual é de qual:

| Arquivo | Vai em `SoundIds.luau` | O que é |
|---|---|---|
| `efeitos.ogg` | `efeitos` | todos os 40 efeitos, num arquivo só |
| `entrada.ogg` | `entrada` | música da tela de entrada |
| `acampamento.ogg` | `acampamento` | música do acampamento |
| `fase.ogg` | `fase` | música das fases |
| `chefe.ogg` | `chefe` | música do chefe |

Se o jogo for de um **grupo**, envie os sons pelo grupo também. Senão o Roblox pode bloquear.

**Cuidado:** não use número de som de outra pessoa.

## Como foi feito
- **Uma escala só:** ré, mi, fá#, lá e si. As notas do combo da Lia são essas cinco, então combinam com qualquer ponto de qualquer música. O programa recusa nota fora disso (só o sol entra, e só no baixo).
- **Chefe:** as mesmas cinco notas, com centro em si. Soa mais tenso sem brigar com a Lia.
- **Tema da Lia:** a nota que sobe e vira flecha, como na [história](HISTORIA.md). Aparece nas músicas da entrada, do acampamento e das fases.

| Música | Duração até recomeçar | Batidas por minuto |
|---|---|---|
| Entrada | 48 s | 60 |
| Acampamento | 43,6 s | 88 |
| Fases | 45,7 s | 126 |
| Chefe | 40 s | 144 |

## Para quem mexe no código
- `Audio.luau` toca tudo; `SoundIds.luau` guarda os números; `SoundMap.luau` é feito pelo programa.
- **Trocar um efeito só:** envie o arquivo da pasta `assets/audio/efeitos/` e ponha o número em `avulsos`, por exemplo `avulsos = { pulo = "123456" }`.
- **Refazer:** `pip install numpy scipy`, depois `python3 assets/audio/gerar.py`, `medir.py` e `demos.py`. Se os efeitos mudarem, `efeitos.ogg` precisa ser enviado de novo, porque os trechos mudam de lugar.
- **Teste:** `lune run tests/som`.
