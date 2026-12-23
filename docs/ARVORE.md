# Árvore de habilidades: estudo e proposta

**Situação: em análise pelo dono. Nada está decidido e nada vai para o código antes de ele dar a conclusão final.** Desenhos: docs/fotos/arvore-habilidades.png, arvore-combo.png, arvore-passivas.png e habilidades-previa.png.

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

## A árvore da Lia, versão 3 (pedido do dono: 4 ups em cada, limite e composições)
**Regras**
- São 18 itens: 9 habilidades, 4 golpes de combo e 5 passivas. **Cada um tem 4 ups.**
- Custo dos ups: 1, 1, 2 e 2 pontos (6 por item). Habilidade que não vem de graça custa mais 1 para abrir.
- Tudo custa **114**. O limite é **40** (2 por nível, até o nível 21): dá para levar ao máximo uns 6 dos 18.
- O **up 4 muda o jeito da habilidade**, não é só número.
- Leva 1 habilidade por barra para a luta. **3 composições salvas**, para trocar antes de entrar. Refazer é grátis.

### Habilidades
| Barra | Habilidade | Up 1 | Up 2 | Up 3 | Up 4 (virada) |
|---|---|---|---|---|---|
| 1 | **Refrão** (grátis) | mais dano | repete 1 golpe a mais | volta mais rápido | quem morre passa as notas ao vizinho |
| 1 | **Cânone** | mais dano | alcança mais longe | a 2ª repetição não enfraquece | 3ª repetição |
| 1 | **Contratempo** | mais dano por nota | quebra armadura | com 5 notas, atordoa | com 5 notas, devolve meia barra |
| 2 | **Vai e Volta** (grátis) | mais dano | onda alta, pega quem está no ar | traz também quem não tem nota | na volta, marca 2 |
| 2 | **Redemoinho** | segura mais tempo | puxa de mais longe | machuca enquanto gira | estoura no fim |
| 2 | **Ricochete** | mais dano | 1 batida a mais | mais rápida | cada batida marca |
| 3 | **Coro da Floresta** (grátis) | mais dano | ondas maiores | quem é tocado ganha nota | 2ª leva de ondas |
| 3 | **Solo** | mais dano | sai mais rápido | mais dano em quem tem pouca vida | o dano que sobra passa aos outros |
| 3 | **Silêncio** | dura mais | Lia corre mais durante | o chefe também fica lento | acaba num estrondo por nota |

### Combo
| Golpe | Up 1 | Up 2 | Up 3 | Up 4 (virada) |
|---|---|---|---|---|
| **Arco** | mais dano | 6º tiro | o último marca 2 | o último marca todos perto |
| **No ar** | mais 1 tiro | mais dano | o último empurra ela para cima | ao cair, solta onda no chão |
| **Correndo** | deixa uma cópia de som | a cópia dura mais | a cópia estoura | o estouro marca 2 |
| **De perto** | empurra mais | mais dano | a nota passa para quem encostar | quem bate na parede fica tonto |

### Passivas
| Passiva | Up 1 | Up 2 | Up 3 | Up 4 |
|---|---|---|---|---|
| **Fôlego** (mana) | +6% | +12% | +18% | +24% |
| **Pés Leves** (velocidade) | +3% | +6% | +9% | +12% |
| **Afinação** (notas) | +1 s | +2 s | +3 s | cabem 6 notas |
| **Ouvido Apurado** (esquiva) | mais fácil | mais fácil ainda | perfeita marca 3 | perfeita devolve meia barra |
| **Raiz Forte** (vida) | +4% | +8% | +12% | +16% |

### Composições de exemplo (40 pontos)
| Composição | Leva | Joga assim |
|---|---|---|
| **Maestrina** | Cânone, Redemoinho, Coro | junta todos e estoura o grupo |
| **Solista** | Contratempo, Ricochete, Solo | enche 5 notas num só; caça chefe |
| **Fantasma** | Refrão, Vai e Volta, Silêncio | esquiva muito e deixa o eco lutar |
| **Metrônomo** | Refrão, Ricochete, Coro, com combo e ar no máximo | atira sem parar e quase não usa especial |

Todos os valores são ponto de partida. O teste de equilíbrio compara as 4: nenhuma pode ser sempre a melhor.

## O que falta decidir ou testar
- As passivas não podem virar obrigação: se todo mundo pega a mesma, ela está forte demais.
- Se marcar e tocar é divertido: fazer primeiro as 3 de graça e testar antes dos ramos.
- Teste de equilíbrio: nenhum caminho pode ser sempre o melhor.
