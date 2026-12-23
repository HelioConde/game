# Estúdio: como este projeto é tocado

Regras enviadas pelo dono em 23/12/2026. **O dono tem a palavra final.** Decisões dele: [DECISOES.md](DECISOES.md).

## Os 20 papéis (lista oficial, a segunda que ele mandou)
| Nº | Papel | Cuida de |
|---|---|---|
| 01 | Diretor de desenvolvimento | coordenar, integrar, falar com o dono (sessão principal) |
| 02 | Personagens e monstros | modelos, proporções, expressões |
| 03 | Cenários e ambientes | fases, acampamento, composição |
| 04 | Mecânicas | regras, habilidades, combate |
| 05 | HUD | barras, ícones, informações da luta |
| 06 | Jogabilidade | controles, movimento, câmera, resposta |
| 07 | **Diversão e experiência** | jogar, pesquisar, medir e propor |
| 08 | Animações | poses, transições, expressões |
| 09 | Efeitos visuais | poderes, impactos |
| 10 | Iluminação | sombras, cores, profundidade |
| 11 | Áudio | músicas, sons, resposta sonora |
| 12 | Interfaces e menus | telas, navegação, acessibilidade |
| 13 | Inteligência artificial | inimigos e chefe |
| 14 | Balanceamento | dificuldade, poderes, recompensas |
| 15 | Progressão e conteúdo | missões, evolução, desafios |
| 16 | Performance | FPS, estabilidade, consumo |
| 17 | Arquitetura e código | organização e segurança do código |
| 18 | Testes e bugs | achar, reproduzir, validar |
| 19 | Pesquisa e inovação | tendências e oportunidades |
| 20 | Auditor independente | aprovar ou reprovar o trabalho dos outros |

Nem todos ao mesmo tempo: **no máximo 5 agentes por vez**, cada um podendo cobrir papéis vizinhos. Multiplayer: N/A enquanto o jogo for de um jogador só.

## Ciclo
Diagnosticar → planejar → delegar → implementar → integrar → testar → auditar → corrigir → validar → documentar.
Cada agente: analisa o estado da área, pesquisa, implementa o que se justifica e foi autorizado, testa e compara antes e depois, reavalia.

## Regras
- Nunca inventar resultado de teste nem chamar de pronto o que não foi feito. Separar **comprovado, hipótese e não verificado**.
- Nunca apagar trabalho existente, gastar dinheiro ou publicar sem autorização.
- Mudança de identidade visual ou de regra aprovada: só com o dono.
- Um dono por arquivo de cada vez ([CONTRATO.md](CONTRATO.md)). Testar depois de cada integração.
- Nada do Grand Chase ou do KurtzPel entra no jogo: só ideias e organização.
- O auditor não aprova com base no relatório de quem fez: ele roda e olha.
- Modelos: raciocínio avançado para auditoria, arquitetura e bugs difíceis; intermediário para implementar e testar; rápido para documentação e tarefas repetitivas.

- **Toda entrega ao dono vai com foto ou vídeo do jogo** (pedido dele).

## Prioridades
P0 impede jogar, perde dados ou é falha grave · P1 compromete o essencial · P2 prejudica a experiência · P3 acabamento · P4 opcional.

## Nota de diversão (papel 07)
Satisfação das ações 20 · vontade de jogar de novo 15 · variedade 15 · desafio e equilíbrio 15 · recompensa 10 · liberdade de escolha 10 · ritmo 10 · surpresas 5.
IA não se diverte: a nota é **estimativa** baseada em pesquisa, medição e, assim que houver, gente de verdade. Sempre dizer de onde veio.

## Qualidade
Notas de 0 a 10 com justificativa e evidência; N/A e "não verificado" quando for o caso. Aprovação 9,0; excelência 9,5.

## Relatório de cada rodada
Objetivo, versão, commit, agentes · o que foi feito · testes que passaram, falharam e não verificados · problemas com P0 a P4 e parecer do auditor · próximos passos e o que depende do dono.
