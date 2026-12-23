# Árvore de habilidades: estudo e proposta

**Situação: em análise pelo dono. Nada está decidido e nada vai para o código antes de ele dar a conclusão final.** Desenhos: docs/fotos/arvore-previa.png e habilidades-previa.png.

## Como funciona no Grand Chase
Fontes: dados da arqueira no estudo do dono (versão Classic) e [wiki](https://grandchase.fandom.com/wiki/Skill_Tree). **Não confirmado:** se os números eram estes exatos na Season 3. Um [guia brasileiro de 2010](http://chaos-grandchase.blogspot.com/2010/12/guia-skill-tree-jin.html) já descreve o mesmo sistema, com 35 pontos por classe.

1. **2 pontos por nível.** Limite de uns 35 por classe.
2. **Não dá para ter tudo:** a árvore da arqueira custa 53 pontos. Escolher é o jogo.
3. **Cada espaço já vem com uma habilidade de graça** (golpe, pulo, corrida, 1, 2 e 3 barras). Ninguém começa sem nada.
4. **As outras são alternativas para o mesmo espaço:** aprende várias, mas **leva só uma por barra** para a luta.
5. **Ramos:** cada barra abre em 3 caminhos a partir da básica. O nível II pede o nível I, mais nível de personagem e custa mais (1, depois 2, depois 3 pontos).
6. **Duas partes:** golpes comuns (combo, pulo, corrida, crítico, perto) e especiais (1, 2 e 3 barras). Há bônus que valem para todas as classes.
7. **Desfazer custava cartão pago.** Não vamos copiar isso.

## O que aproveitamos e o que mudamos
| Do Grand Chase | No nosso |
|---|---|
| 2 pontos por nível, sem poder ter tudo | Igual |
| Básica de graça em cada espaço | Igual |
| Uma por barra na luta | Igual, com troca na tela de personagem |
| Ramos com nível I e II | Igual, menor: 2 alternativas por barra |
| Up de combo e de passiva | Igual, em abas próprias |
| Refazer pago | **Sempre grátis**, para a pessoa experimentar |
| Habilidades deles | **Todas originais**, sobre o Eco ([HABILIDADES.md](HABILIDADES.md)) |

## A árvore da Lia: três abas (custo em pontos; nível mínimo)
O dono lembrou que a árvore tinha **up de habilidade, up de combo e up de passiva**. Os dados confirmam: combo, pulo, corrida e golpe de perto têm níveis, e há passivas de velocidade, mana e dano (esta em 3 níveis, custando 1, 2 e 3).

### Aba 1: Habilidades (leva uma por barra)
| Barra | De graça | Caminho A | Caminho B |
|---|---|---|---|
| 1 | **Refrão**: repete os últimos golpes em quem tem notas | **Cânone** (1, nv 4) → II (2, nv 10): repete duas vezes, mais fraco | **Contratempo** (1, nv 6) → II (2, nv 12): junta todas as notas num golpe só |
| 2 | **Vai e Volta**: onda que vai e traz os marcados | **Redemoinho** (1, nv 5) → II (2, nv 11): para no meio e segura todos | **Ricochete** (1, nv 7) → II (2, nv 13): bate nas paredes e volta mais forte |
| 3 | **Coro da Floresta**: cada marcado solta uma onda | **Solo** (2, nv 9) → II (3, nv 16): todas as vozes num monstro só | **Silêncio** (2, nv 9) → II (3, nv 16): por 3 s ninguém ataca e todo golpe marca |

### Aba 2: Combo (melhora o que ela já faz)
| Golpe | De graça | Nível I | Nível II |
|---|---|---|---|
| Arco | 5 tiros | **Sexta Nota** (1, nv 3): mais um tiro, que marca 2 | **Compasso Cheio** (2, nv 9): o último vira um acorde e marca todos perto |
| No ar | 3 tiros | **Quarto Tempo** (1, nv 5): mais um tiro | **Nota Suspensa** (2, nv 11): o último empurra ela para cima |
| Correndo | Chute deslizante | **Passo em Falso** (1, nv 6): deixa uma cópia de som que chama os monstros | **Estalo** (2, nv 12): a cópia estoura e marca |
| De perto | Chute | **Golpe de Arco** (1, nv 4): bate com o arco e empurra | **Vibração** (2, nv 10): quem é empurrado passa a nota ao encostar em outro |

### Aba 3: Passivas (sempre ligadas; níveis I, II e III custam 1, 2 e 3)
| Passiva | I | II | III |
|---|---|---|---|
| **Fôlego** | mana enche 8% mais rápido | 16% | 24% |
| **Pés Leves** | corre 4% mais rápido | 8% | 12% |
| **Afinação** | notas duram mais 1 s | mais 2 s | cabem 6 notas |
| **Ouvido Apurado** | esquiva perfeita um pouco mais fácil | e marca 3 | e devolve meia barra |
| **Raiz Forte** | 5% mais vida | 10% | 15% |

### Pontos
Habilidades 22 + combo 12 + passivas 30 = **64**. Limite de **35**, com 2 por nível, chega no nível 19. A proporção é parecida com a do Grand Chase (53 para 35), então também obriga a escolher.
Refazer é sempre grátis. Os valores são ponto de partida e mudam com os testes.

## O que falta decidir ou testar
- As passivas não podem virar obrigação: se todo mundo pega a mesma, ela está forte demais.
- Se marcar e tocar é divertido: fazer primeiro as 3 de graça e testar antes dos ramos.
- Teste de equilíbrio: nenhum caminho pode ser sempre o melhor.
