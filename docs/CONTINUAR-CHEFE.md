# Tentar o chefe de novo: projeto do lado do servidor

**Situação: só projeto. Nada foi construído.** Espera o sim do dono e o combate ficar livre. Vem da proposta 1 de [DIVERSAO.md](DIVERSAO.md).

## Para quem joga
Perdeu as 3 vidas na sala do chefe? Aparece **"Tentar o chefe de novo"**. Volta direto para a sala dele com 3 vidas, vida cheia e 1 barra de mana; o chefe volta com a vida cheia. De graça e quantas vezes quiser.

## Como o servidor sabe que a pessoa chegou lá
Hoje ele já confere a derrota (`Rules.finish`): sala 5, tempo mínimo e mortes suficientes para passar das 4 salas. **Só uma derrota aceita na sala 5 abre a nova tentativa.**

1. `FimPartida` aceito, com derrota na sala do chefe: o servidor guarda na visita `retry = { mission, tries = 0 }`. Não vai para a ficha salva: sair do jogo perde a vez.
2. Mensagem nova, `TentarChefe`, sem nenhum dado: o servidor usa a dificuldade que ele mesmo guardou. Sem `retry`, ignora.
3. Ele abre uma partida marcada: `run = { mission, at, room = 5, retry = true }`.
4. `FimPartida` dessa partida passa por outra conferência, `Rules.finishRetry`.
5. Vitória, partida nova do começo ou outra dificuldade: apaga `retry`. Outra derrota: a vez continua.

## O que confere na nova tentativa
| Item | Regra |
|---|---|
| Sala | tem que ser a 5 |
| Tempo mínimo | vitória: a medir com o robô forte demais, só na sala do chefe, com folga de 40%. Derrota: os 8 s de hoje |
| Mortes | vitória: pelo menos o chefe. Contam no máximo o chefe e os que ele chama |

## O que paga
| | Primeira derrota | Nova tentativa, perdeu | Nova tentativa, venceu |
|---|---|---|---|
| XP | como hoje, das 4 salas | **nenhum** | só o do chefe e dos chamados |
| Baú | não | não | sim, com a sorte da nota C ou menor |
| Próxima dificuldade | não | não | abre |

O XP das salas já foi pago na derrota, então não paga de novo. Perder de novo não dá nada para ninguém ficar repetindo derrota por XP.

## Nota, recorde, desafios e títulos
- **Nota:** no máximo **C**. O servidor corta (`letter = min(letter, "C")`), sem confiar no aparelho. A tela avisa antes de começar.
- **Recorde de tempo:** não conta. Seria o tempo de uma sala só.
- **Melhor nota:** pode gravar C se não havia nenhuma, como qualquer vitória.
- **Desafios:** contam só os que somam (vencer o chefe, monstros). Os de "numa partida" (sem perder vida, combo, tempo, nota) não contam: a pessoa já perdeu 3 vidas.
- **Títulos:** conta como vitória. Modo Campeão: **não** abre por aqui, porque pede nota A.
- **Medições:** eventos `tentou_o_chefe_de_novo` e o resultado. É assim que se vê se a ideia funcionou (meta: 7 em 10 tentam).

## Contra um jogo alterado
O servidor não vê a luta, então quem altera o próprio jogo já consegue mentir que venceu. A regra é **a nova tentativa nunca render mais que a partida normal**:
- Não dá para pedir sem uma derrota aceita na sala 5, que custa o tempo mínimo das 4 salas.
- Uma tentativa vale um fim. O limite de pedidos é o mesmo dos outros.
- A cada vitória o `retry` some; para outra, é preciso perder de novo depois de atravessar tudo.
- Mentir na derrota e na vitória dá, no melhor caso, o XP de uma partida e um baú pior, no mesmo tempo mínimo ou mais. Pela partida normal a mentira rende mais.
- Continua valendo o limite de hoje: sem troca, placar ou luta entre jogadores enquanto a luta não rodar no servidor.

## O que muda em cada arquivo
- `Remotes`: `TentarChefe`. `Saves`: `retry` na visita. `Rules`: `finishRetry` e o corte da nota.
- `Dungeon` (dono: combate): começar direto na sala 5, por exemplo `Dungeon.new(..., { room = 5 })`.
- `Missions`: aceitar partida marcada como `retry`, que só soma. `Game` e `Result`: o botão e o aviso da nota.
- Ficha salva: **nada muda**.

## Testes antes de aprovar
1. Pedir sem ter perdido, na sala errada, duas vezes, ou depois de vencer: ignorado.
2. Nota S mentida na nova tentativa: vira C. Recorde de tempo não muda.
3. Perder 20 vezes seguidas: XP zero depois da primeira.
4. Partida de robô de verdade só na sala do chefe: sempre aceita.
5. No simulador: quanto sobe a vitória de quem só aperta botão, e se a dificuldade seguinte não chega cedo demais para essa pessoa.

## Dúvidas para o dono
- A nova tentativa dá baú? A proposta diz que sim, com sorte menor. Sem baú, a pessoa vence e sai de mãos vazias.
- Sem limite de tentativas, ou no máximo 3? A proposta é sem limite: é de graça e já paga menos.
