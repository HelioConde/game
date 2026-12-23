# Combate: o que cada inimigo faz e como responder

Números de `Config.luau` e `Dungeon.luau` em 23/12/2026. "Aviso" é o tempo entre o sinal e o golpe.
Todo golpe tem aviso e pelo menos uma saída: um robô que olha o futuro (`tests/fuga`) jogou sem levar nenhum.
**Ainda não verificado:** se uma pessoa de verdade, no celular, enxerga e reage a tempo.

## Regras que valem para todos
- **Percebem a Lia** a 30 passos (balão "!") ou quando apanham. Antes disso, andam devagar.
- **Vez de atacar:** no modo normal, só 2 investem e 1 atira ao mesmo tempo. Os outros esperam a vez.
- **Armadura:** depois de uns 7 golpes seguidos, o monstro para de cambalear por 1,5 s e avança. Resposta: parar de insistir e esquivar. Refrão e Vai e Volta não contam para isso; o Coro quebra a armadura.
- **Plataforma e pulo não são esconderijo:** eles sobem, descem e pulam atrás de quem fica no ar mais de 2,4 s.
- **Esquiva perfeita** (correr no instante do golpe): câmera lenta, 40 de mana, e a próxima flecha deixa 3 notas.

## Modo normal
| Inimigo | Golpe | Aviso | O que acontece | Resposta certa |
|---|---|---|---|---|
| **Geleca** | Bote | 0,5 s | Investe uns 11 passos; se a Lia está no ar, pula até ela | Pular por cima, correr por dentro ou já estar longe |
| **Cogumelo** | Cabeçada | 0,6 s | Investe uns 14 passos e bate forte. Flecha leve não interrompe | Não trocar golpe: sair do caminho e atirar no descanso. O 5º tiro e os chutes interrompem |
| **Guaxinim** | Pedra | 0,7 s | Pedra reta, mirada em onde a Lia estava | Andar, pular ou correr por dentro. Matar primeiro: atrapalha todo o resto |
| **Carvalhão** (chefe) | Patada dupla | 0,8 s | Dois golpes à frente, com 0,45 s entre eles | Correr para trás dele se está colada; para longe se está na ponta do alcance |
| | Frutas | 0,8 s | Duas frutas miradas, uma depois da outra | Continuar em movimento: a segunda mira de novo |
| | Raízes | 1 s | O chão inteiro pisca; prende por 1 s quem está no chão | Pular no fim do aviso, ou estar em plataforma |
| | Rugido (metade da vida) | – | Chama de 3 a 5 gelecas e passa a descansar menos | Marcar as gelecas: elas alimentam o Coro |

De longe, o chefe avança em dobro: ficar só atirando do canto não funciona.

## Modo campeão (tudo o que está acima, mais isto)
O bando se divide e ataca de um lado e depois do outro, com até 3 investindo e 2 atirando.

| Inimigo | Golpe novo | Aviso | O que acontece | Resposta certa |
|---|---|---|---|---|
| **Geleca** | Quique | 0,45 s (o segundo) | Depois do bote, vira e pula de novo | Não atacar logo após o primeiro bote; guardar a corrida para o segundo |
| **Cogumelo** | Esporos | 0,8 s | Três bolas em arco: uma na Lia, uma de cada lado | Um passo curto para o vão entre elas. Correr longe cai na bola do lado |
| **Guaxinim** | Leque de pedras | 0,9 s | Três pedras, a de baixo mirada | Não pular: as de cima pegam. Correr por dentro ou ficar bem perto dele |
| **Carvalhão** | Investida | 1 s | Corre até a parede | Pular ou correr por dentro. Depois ele descansa 1,3 s: é a hora do especial |
| | Chuva de frutas | 1 s | Três ondas em colunas a cada 10 passos | Ficar entre as colunas e dar um passo a cada onda |

Às vezes o chefe emenda outro golpe sem descansar, sempre com o aviso inteiro.

## O que falta para os avisos serem justos
Se o cliente ainda não desenha algum destes, a pessoa só ouve um som: esporos, sombra de onde a fruta vai cair, pose de investida e de chuva do chefe. **O modo campeão não deve ser liberado antes disso.**

## Dificuldade medida (jogadores simulados, não pessoas)
Chance de vencer na primeira tentativa, sem armadura. "Bom" reage em 0,22 s e erra pouco; "comum", em 0,27 s e deixa passar vários avisos.

@@TABELA@@
