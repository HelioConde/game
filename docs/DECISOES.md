# Decisões do dono do jogo

Vale sobre qualquer outro documento. O mais novo vence o mais antigo.

1. **Estilo:** RPG de ação de fase lateral 2D, inspirado em Grand Chase PC (Season 3). Não é jogo de luta 1x1.
2. **Câmera:** sempre 2D, de lado.
3. **Agora:** um jogador só, um mapa com 4 fases e um chefão, **um personagem: arqueira**.
4. **Prioridade:** primeiro tudo funcionando e gostoso ("é isso que eu queria"); arte e animação depois. Visual de referência: KurtzPel (anime, traço).
5. **A cada entrega:** mandar foto para dar opinião e fazer uma nova pesquisa.
6. **Dois corpos base, feminino e masculino**, usados por todos os personagens. O que muda depois é cabelo, cor e pequenos detalhes.
   **O cabelo é modelado separado do corpo**, para fazer e trocar penteados com facilidade.
7. **Uma armadura só serve em todos.** O mesmo conjunto veste qualquer personagem, trocando a cor. Trocar de roupa e acessório tem que ser fácil e aparecer no corpo na hora.

## Como 6 e 7 viram sistema

- **Dois corpos (`feminino`, `masculino`)** com as MESMAS juntas e nomes; só mudam medidas e silhueta. Animação feita uma vez serve nos dois.
- **Cabelo é um espaço próprio (`cabelo`)**, como uma peça: preso à cabeça, pintado pela cor de cabelo do personagem, trocável sozinho. O elmo pode escondê-lo por inteiro ou em parte.
- **Armadura serve nos dois corpos:** as peças se ajustam pelas medidas de cada corpo, sem fazer a peça duas vezes.
- **Personagem = ficha de aparência** (cabelo, cor do cabelo, olhos, pele, detalhes) + paleta (principal, secundária, destaque).
- **Peças pintam por papel, não por cor fixa:** a peça diz "principal", "metal", "destaque"; a paleta do personagem decide a cor. É assim que um conjunto serve em todos.
- **Espaços de armadura:** elmo, peito, calça, luvas, botas, capa e arma.
- **Espaços de acessório:** cabeça, máscara e costas (outros podem só dar atributo).
- **Duas camadas:** *equipamento* (dá atributos) e *visual* (só aparência, cobre o equipamento). A pessoa fica forte sem abrir mão do visual de que gosta.

## O que a pesquisa confirmou (23/12/2026)

- **Espaços:** elmo, peito, pernas, luvas, sapatos, capa e arma, com acessórios à parte (cabeça, máscara, anel, colar, braço, pé). [Stats](https://grandchase.fandom.com/wiki/Stats)
- **Camada visual ("Coordi"/"Fusion"):** roupa que cobre o equipamento e mantém os atributos dele; fica num armário separado e sai quando quiser. [Fusion System](https://grandchase.fandom.com/wiki/Fusion_System) · [Coordishop](https://grandchase.fandom.com/wiki/Coordishop)
- **Conjuntos para todos:** existem conjuntos descritos como "para todos os personagens", com a arma variando por personagem ou classe. [12th Seal Breaker](https://grandchase.fandom.com/wiki/12th_Seal_Breaker_Gacha)
- **Bônus de conjunto:** 4 ou mais peças davam bônus, mas isso é de versão posterior (Season V), não da Season 3.

**Modelo compartilhado:** o dono do jogo conhece o Grand Chase e afirma que os personagens usam a mesma base (uma feminina e uma masculina), com cabelo separado. A busca não achou fonte escrita sobre isso; o pacote da Amy com corpo, rosto e cabelo em arquivos separados ([Models Resource](https://models.spriters-resource.com/pc_computer/grandchase/asset/290475/)) combina com o cabelo ser peça à parte. Vale a decisão 6.

**Regras do estudo do dono** (proporção, acessório de cabelo no lugar de elmo, cor-assinatura, mecânicas): ver [ESTUDO-GC.md](ESTUDO-GC.md). Em caso de conflito, vale o que ele disse por último.

## Aprovado pelo dono
- **A personagem é a Lia** (não trocar pela Sora).
- **Gostou do visual que o jogo está tomando** (blocos, contorno preto, cenário e proporção das fotos fase1 a chefao). Esse visual é o padrão; cópia em `versoes/visual-aprovado/`. Depois ele **autorizou trocar o visual se for para ficar melhor**: a mudança deve evoluir esse estilo, e só entra se for claramente melhor na comparação lado a lado.

## Cenário em camadas (parallax), pedido pelo dono
A velocidade de cada camada segue o movimento do personagem: **longe passa devagar, perto do monitor passa rápido**.

| Camada | O que tem | Velocidade em relação ao mapa |
|---|---|---|
| 1. Fundo | imagem parada da fase (céu, sol ou lua) | 0% (não se mexe) |
| 2. Longe | montanhas, nuvens, copas distantes | ~15% |
| 3. Meio | árvores e construções ao fundo | ~40% |
| 4. Perto do chão | detalhes logo atrás da luta | ~70% |
| 5. Fase | chão, plataformas, personagens, objetos | 100% |
| 6. Frente | sombras de árvores, galhos e folhas perto do monitor | ~140 a 170% |

A camada da frente nunca pode esconder inimigo, tiro, aviso de golpe ou botão. O fundo fica preparado para receber uma imagem desenhada no lugar dos blocos.

## Câmera e zoom, pedido pelo dono
- A câmera normal mostra mais cenário (31 studs de altura; antes 25).
- **Scroll do mouse** aproxima e afasta, de 0,7 a 1,25 vez o normal, sem passar da borda da sala.
- No celular não há zoom com dois dedos: um dedo anda e o outro atira, e o jogo confundiria com pinça.

## Menu e inventário, pedido pelo dono
- **Tudo baseado no KurtzPel.** As imagens chegaram; o plano de cada tela está em [TELAS.md](TELAS.md).
- Copiamos a organização e o clima (disposição, hierarquia, fluxo). Logotipo, ilustrações, ícones e textos são nossos.
- O que existe hoje (ficha da masmorra, equipamento, baú, resultado) é provisório no visual, mas a lógica já serve.

- **Lia nova (corpo `medio`, ~3,7 cabeças) entrou no jogo** com a autorização dele. Voltar: `body = "feminino"` na ficha da Lia em Outfits.luau. Comparação em docs/fotos/comparacao-lia.png.

- **O dono aprovou a Lia intermediária** (corpo `medio`): "está mais bonitinha". Os corpos `alto` e o antigo podem ser retirados do código.

- **Lia detalhada** (docs/fotos/lia-detalhada.png): o dono achou melhor que a atual, mas quer **melhorar mais** e vai mandar um novo prompt. Não refazer a Lia nem levar o detalhe para armaduras e monstros antes dele. O teste está em `versoes/lia-detalhada/`.

- O prompt chegou: é o do estúdio de 20 agentes (docs/ESTUDIO.md). O papel 02 melhora a Lia a partir do teste detalhado e mostra ao dono antes de trocar no jogo.

- **Lia versão 2 no jogo** (docs/fotos/lia-nova.png): peças em cunha dão mechas pontudas, queixo afinado e saia rodada; roupa inicial refeita; pés no macacão. A Guardiã também foi refeita (docs/fotos/guardia-nova.png). Falta levar o mesmo nível aos outros penteados e aos monstros.

## Habilidades, regra do dono
- **As habilidades não podem lembrar a personagem do jogo concorrente.** Leque, perfurante, chuva, "ataque duplo" e agarrar são provisórios e vão sair. Proposta em [HABILIDADES.md](HABILIDADES.md); nada novo nas habilidades antes de ele aprovar.

## Trabalho na personagem, regra do dono
- Aprovou o **movimento do cabelo** (corrente). O responsável (papel 02) continua vendo detalhes e melhorando sempre.
- **Fotos e vídeos do trabalho na personagem usam a Lia sem armadura**, para ver melhor os detalhes do modelo.
- Antes de mexer nas habilidades: entender a árvore da Season 3. Estudo e proposta em [ARVORE.md](ARVORE.md).
- **Tema aprovado: música** (Arqueira do Eco). O dono gostou da ideia. Passo 1 autorizado como protótipo para ver em vídeo: notas e as 3 habilidades grátis. A árvore completa (ups, limite, composições) espera a conclusão final dele.
- Pedido dele para a árvore: **4 ups em cada item, com limite de pontos** para pensar bem no que melhorar, e **composições diferentes**.

## História da Lia, contada pelo dono
- Mundo élfico que ama música; sem flechas numa caçada, puxou a corda vazia e a vibração virou uma flecha sonora; foi abençoada por um dos deuses da música. Texto e consequências em [HISTORIA.md](HISTORIA.md).
- **Povo: elfos.** Na cidade dos elfos, a Lia é a única que usa o poder da música hoje. O nome da deusa fica em aberto. Orelha pontuda liberada.

## Árvore de habilidades, pedidos do dono
- **Caminhos exclusivos:** seguir um fecha o outro (exemplo dele: a Ley do Grand Chase, invocadora ou lutadora).
- **Habilidade que se transforma** conforme o caminho (exemplo dele: em cima vira fogo, embaixo vira gelo). No nosso tema: som agudo ou grave.
- **Agente dedicado a árvores divertidas:** primeiro pesquisa, depois recebe a nossa, pesquisa de novo e melhora.

## Árvore de habilidades: versão 6 aprovada
O dono respondeu "Aprovado" à proposta de `docs/ARVORE-V6.md`, com as 7 decisões da seção 11:
- 8 itens por pessoa, 4 ups cada, 12 pontos; transformação no up 2; caminho no nível 4.
- Vai e Volta e Coro viram a habilidade do caminho escolhido.
- Vida, mana e velocidade ficam fora da árvore.
- **Vai e Volta traz as notas, não os monstros** (para não lembrar Grand Chase).
- A luta para uma vez, na primeira partida, para a primeira escolha.
`docs/ARVORE.md` (versões 1 a 5) fica só como histórico.
