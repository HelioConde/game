# Telas do jogo, baseadas no KurtzPel

Referências do dono em `docs/referencias/kurtzpel/`. Copiamos **organização, fluxo e clima**.
Logotipo, brasões, ícones, ilustrações, nomes e textos são nossos.

## Fluxo
Entrada (01) → **Acampamento** (03) → Mapa → Ficha da masmorra (10) → Pronto (11) → Luta (05) → Vitória (07, 08) → Resultado → Acampamento

## Estilo comum
- **Painéis:** azul-marinho quase preto, translúcidos, com o cenário aparecendo atrás escurecido. Cantos quase retos, cantoneiras finas.
- **Destaque:** azul vivo (aba e botão principais), ciano (títulos), dourado (moeda), verde (bônus), amarelo com "E" preto (peça equipada).
- **Botões:** cápsula cinza-escura com contorno claro; o principal é uma cápsula azul. **Abas:** cápsula azul na escolhida, texto cinza nas outras.
- **Detalhes:** losangos nos títulos, linha pontilhada entre blocos, moldura hexagonal para nível e especiais, X dentro de um losango no canto superior direito.
- **Teclas:** quadradinho branco com a letra, ao lado do nome da ação. No celular elas somem e o botão inteiro é tocável.
- Letra sem serifa, reta e em negrito (sai a letra arredondada infantil).

## Telas
1. **Entrada (01):** fundo de noite estrelada com reflexo no chão, Lia grande no centro, título do jogo no alto à esquerda, lista à direita com nível e nome, botão "Iniciar". Só a Lia por enquanto; os outros lugares aparecem trancados.
2. **Acampamento (03):** a praça do jogo, em **2D de lado**, com a Lia andando. Embaixo, barra de ícones com tecla (Personagem P, Inventário I, Missões Q, Coleção C, Menu Esc) e o botão azul **Jogar M**. À direita, a lista de missões com losangos e 0/1. No alto à esquerda, o título do jogador.
3. **Personagem + Inventário (04, 02):** três painéis.
   - Esquerda "Gerenciar Personagem": abas **Equipamento** e **Visual**, Lia de corpo inteiro e os espaços em grupos: Arma, Armadura, Acessório.
   - Centro: atributos com total e, em verde, o que vem das peças.
   - Direita "Inventário": filtros por ícone, **grade de quadradinhos** com 7 colunas, fundo na cor da raridade, "E" nas equipadas, nível no canto e contagem (2/56).
   - Um toque escolhe e mostra a comparação; outro toque equipa. "Equipar melhor" continua.
4. **Mapa:** caminho com pontos ligados sobre o mapa da floresta; dificuldades e modo Campeão são pontos; os trancados mostram cadeado.
5. **Ficha da masmorra (10):** nome com losangos, imagem do chefe, texto curto da história, recordes, prêmios possíveis e "Iniciar".
6. **Pronto (11):** faixa escura no meio da tela com nome da fase e chefe, Lia e especiais embaixo. Curta: some sozinha.
7. **Luta (05):** HUD embaixo, no centro: vida grande, mana em 3 partes, especiais em hexágonos com tecla e recarga; esquiva em círculo. Nota, combo e caminho das salas continuam em cima.
8. **Fala (06):** cápsula escura no alto com retrato redondo e "Próximo"; serve para o mentor e o chefe.
9. **Vitória (07, 08):** tela escurece, "Vitória" entre ornamentos, pose da Lia, baú e resultado.
10. **Perfil (09):** abas Início, Coleção, Recordes; nível no hexágono, título e nota.

## Regras
- Câmera sempre 2D, mesmo no acampamento.
- Repetir a fase continua rápido: do resultado, um toque volta para a luta sem passar pelo acampamento.
- Tudo tem que funcionar no toque, com alvo mínimo de 44 px. No celular os três painéis do inventário viram dois.

## Segunda leva de imagens (13 a 26)
- **Luta (13 a 18):**
  - **Combo à esquerda:** número grande amarelo inclinado, "Combo", e embaixo "Dano total" em laranja.
  - **Tempo** no alto, no centro, dentro de uma ponta de seta escura.
  - **Dano:** números grandes, brancos, inclinados, com contorno preto grosso; crítico maior e colorido.
  - **Monstro:** nome e barra vermelha em cima; barra fina de armadura acima dela nos fortes; contorno **vermelho** enquanto apanha.
  - **Especiais:** o hexágono escurece e mostra os segundos que faltam; o principal mostra a carga na borda.
  - **Impacto forte:** clarão amarelo, riscos em arco e linhas de velocidade saindo do centro.
  - **Especial:** a Lia fica envolvida por um brilho claro.
- **Chefe (19 a 21):** entrada com a câmera mostrando ele inteiro e a Lia pequena; antes do golpe forte ele brilha em amarelo e aparece a faixa **"Perigo"**; na derrota, rachaduras de luz e o cenário desfoca.
- **Missão Completa (22):** texto branco grande entre ornamentos, fundo escurecido.
- **Resultado (23):** cenário desfocado com a Lia; à esquerda, tabela com dano, combo, golpes levados e tempo; à direita, nível no hexágono, barra de XP e a fila de quadradinhos do que caiu.
- **Menu Esc (24):** lista simples à esquerda (Continuar, Inventário, Missões, Configuração, Voltar ao acampamento) e confirmação "Deseja sair?" com Sim e Não.
- **Título (25):** ilustração ocupando a tela, nome do jogo no alto, "Carregando..." com brasão girando.
- **Jogar (26):** cartões verticais lado a lado: Treinamento, Floresta Sussurrante, Modo Campeão, e os futuros trancados.

## Clima do cenário (para o mundo)
Luz quente de sol cortando a cena, verde vivo na grama, sombras azuladas no fundo, cachoeira e pedras ao longe, árvores de tronco claro, folhas voando. A luta acontece sobre um caminho de pedra. O fundo fica mais claro e azulado quanto mais longe.
