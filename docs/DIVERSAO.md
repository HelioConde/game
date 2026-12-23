# Diversão: primeira avaliação

23/12/2026 · papel 07 · regras do combate como estavam às 04:20 UTC; elas continuam sendo ajustadas

## Nota estimada: 5,2 de 10 (margem de mais ou menos 1)

**Ninguém de verdade jogou ainda.** Quem jogou foram robôs, e robô não se diverte. A nota junta medição, pesquisa e palpite meu, e muda com o primeiro teste com pessoas.

**Em uma frase:** a luta tem ritmo e boas bases, mas a segunda partida é quase igual à primeira.

- **Medido:** 432 partidas simuladas (3 tipos de jogador, 12 campanhas de 12 partidas cada). Repetir: `lune run tests/diversao 12 12`.
- **Pesquisado:** avaliações e fóruns, com link. São opiniões de outros jogos, muitas antigas.
- **Hipótese:** ideia minha, sem prova.

| Critério | Peso | Nota | Evidência | Tipo |
|---|---|---|---|---|
| Satisfação das ações | 20 | 6,0 | Resposta rápida: a flecha sai em 0,09 s, o botão apertado cedo vale por 0,2 s, e há crítico, pausa no impacto e esquiva perfeita. Mas o melhor jeito de atirar que testei rende só 26% mais que ficar parado apertando. Som ainda é o padrão do Roblox | medido; a sensação na mão é **não verificada** |
| Vontade de jogar de novo | 15 | 5,5 | Há nota, recorde e 3 desafios. Para quem só aperta botão, 1 em cada 3 partidas acaba sem nenhuma novidade | medido + hipótese |
| Variedade | 15 | 3,5 | 1 mapa, 12 ondas sempre iguais, 3 monstros com 1 golpe cada e 1 chefe. Fora do modo Campeão, a dificuldade não traz golpe novo, só mais vida, força e reforço | medido |
| Desafio e equilíbrio | 15 | 5,5 | Vitórias: 45% (só aperta), 88% (comum), 97% (bom). O comum vence com 1 vida em 56% das vezes: apertado, o que é bom. Mas 95% das derrotas são no chefe, e ele apanha umas 25 vezes por partida | medido |
| Recompensa | 10 | 6,0 | Comum: 1,7 peça nova na 1ª partida, 3 níveis e 2 desafios. O conjunto fecha perto da 6ª. Na 10ª à 12ª, só 0,2 a 0,8 peça nova por partida | medido |
| Liberdade de escolha | 10 | 4,0 | 1 classe. O especial de 2 barras quase nunca é a melhor escolha. Peça só muda número, não o jeito de jogar | medido |
| Ritmo | 10 | 7,0 | 64% do tempo atacando, 16% desviando ou no ar, 5% sem alvo por perto. Quase nunca passam 5 s sem acontecer algo. Falta um respiro: a intensidade é sempre igual | medido + hipótese |
| Surpresas | 5 | 2,5 | Depois da 1ª partida, só o baú surpreende. O chefe chama reforço sempre na metade da vida | medido |

## Onde bate com o que as pessoas dizem de outros jogos

- **Grand Chase:** elogiam o combate rápido e de combos ([MMOHuts](https://mmohuts.com/review/grand-chase)); reclamam de repetir as mesmas fases ([MMOs.com](https://mmos.com/review/grand-chase)). É o nosso risco também.
- **KurtzPel:** 57% de avaliações positivas em inglês ([Steam](https://store.steampowered.com/app/844870/KurtzPel/)). Combate muito elogiado; contra monstros, há quem reclame de rodar "as mesmas 4 missões" e de progresso preso à sorte ([avaliações](https://steamcommunity.com/app/844870/reviews/?browsefilter=toprated)).
- **World // Zero:** há quem diga que, mundo após mundo, os golpes dos inimigos são os mesmos ([fórum](https://world-zero.fandom.com/f/p/4400000000000102945)).
- **Dungeon Quest:** reclamam que a dificuldade só aumenta a vida e que as salas se repetem ([fórum](https://dungeonquestroblox.fandom.com/f/p/4400000000000016770/r/4400000000000053193)).

**Lição:** combate bom segura no começo. O que cansa, em todos eles, é a repetição. São relatos soltos, não uma pesquisa com muita gente.

## Os 3 momentos mais chatos ou frustrantes

1. **Perder no chefe e refazer tudo.** 96 das 101 derrotas foram na sala dele. Para o jogador comum, são cerca de 2 min 40 s de salas já conhecidas até tentar de novo. Quem só aperta botão perde com, em geral, 37% da vida do chefe faltando. *(medido; a frustração é hipótese)*
2. **A segunda partida.** Os mesmos monstros, nos mesmos lugares, na mesma ordem. Em 3 a 4 minutos a pessoa já viu todos os golpes do jogo normal. *(medido)*
3. **Soltar o mesmo especial o tempo todo.** O robô solta o de 1 barra 33 vezes por partida, a cada 6 ou 7 segundos, e o mundo para 0,35 s em cada um. No total, 8% da partida é tela parada. O que impressiona na 1ª vez pode cansar na 30ª. *(contagem do robô, que gasta mana assim que pode; pessoas podem guardar mais. O cansaço é hipótese)*

## 5 propostas, por ganho esperado contra esforço

### 1. Continuar do chefe depois de perder (ganho alto, esforço pequeno)
Perdeu na sala do chefe? Botão **"Tentar o chefe de novo"**: vidas cheias, chefe com a vida cheia, de graça. A nota dessa partida fica no máximo em C, para continuar valendo a pena jogar inteiro.
**Testar:** no simulador, quanto sobe a vitória de quem só aperta botão (hoje 45%). Com pessoas, quantas tentam de novo em vez de sair; meta de 7 em 10.

### 2. Ondas sorteadas e uma surpresa por partida (ganho alto, esforço médio)
Cada onda sorteia 1 entre 3 formações. Em 1 a cada 3 partidas aparece algo raro: um monstro dourado que foge, uma onda dobrada com mais XP ou uma sala de descanso com poções.
**Cuidado:** o servidor confere as mortes por `Stage.luau`; as formações da mesma onda precisam ter a mesma quantidade de monstros, ou a conferência muda junto.
**Testar:** no simulador, a vitória não pode variar mais de 5 pontos entre formações. Com pessoas, depois de 3 partidas: "o que mudou de uma para outra?"

### 3. Golpes novos conforme a dificuldade (ganho alto, esforço médio)
Os golpes do modo Campeão já existem. Trazer aos poucos: esporos na 3, rajada de pedras na 5, investida do chefe na 7. Assim subir de dificuldade mostra coisa nova, e o Campeão continua sendo tudo junto e mais forte.
**Cuidado, já medido:** só os golpes, sem mais vida nem força, baixaram a vitória do comum na dificuldade 3 de 65% para 40% (sem armadura, 40 partidas; o robô não conhece todos esses golpes, então o número exagera). O aumento de vida e força tem que diminuir junto.
**Testar:** vitória do comum entre 75% e 90% nas dificuldades 1 a 6, com armadura. Com pessoas: "que golpe te pegou de surpresa?"

### 4. Dar uma função ao especial de 2 barras (ganho médio, esforço pequeno)
Hoje, por barra gasta, ele perde do de 1 em um alvo só (34 contra 78 de dano) e do de 3 em grupo (162 contra 411, com 5 alvos). **Só aumentar o dano não resolve:** quase triplicar (62 para 170) levou a vitória de quem só usa ele de 57% para 67%, ainda longe dos 81% e 88% dos outros. Precisa de um papel próprio: por exemplo, quebrar armadura e interromper o golpe do chefe. Dá uma decisão: guardar 2 barras para a hora certa.
**Testar:** a mesma comparação de "um especial só"; a diferença entre os três tem que cair para até 10 pontos.

### 5. Metas longas: títulos, coleção e peça garantida (ganho médio, esforço médio)
Já está encomendado. Cobre o vazio depois que o conjunto fecha, perto da 6ª partida.
**Testar:** no simulador, partidas 10 a 12 com alguma novidade em pelo menos 95% das vezes (hoje: 83% para o comum e 53% para quem só aperta).

**Se só uma puder ser feita agora, faça a 1.** A 2 e a 3 são as que mais devem subir a nota, porque atacam a variedade.

## O que esta avaliação NÃO sabe
- Se atirar é gostoso, se a câmera cansa, se dá para enxergar tudo no celular: nada disso roda no simulador.
- Como o som e as animações mudam a sensação.
- Se pessoas jogam como os robôs. Eles desviam por regra, gastam mana cedo, quase não usam o agarrão e não se irritam.
- A história e o acampamento, que ainda não existem.

## Próxima avaliação
Com as 10 pessoas do primeiro teste, sem ajudar: quantas partidas jogam por vontade própria, onde param, o que contam para um amigo. A nota só passa a valer de verdade aí.
