# Revisão — Omega X ALPHA 0.1.2 — Etapa 2 de 2

A atualização parte de `Omega-X-0.1.1` com o hotfix de HUD, sem recriar o jogo. A versão Android é 0.1.2 / código 18; o editor e a linguagem existentes foram mantidos.

## Alterações integradas

- Battle Royale solo com um humano e 25 bots; modos online utilizam a infraestrutura existente e controle autoritativo. Início com 100 HP, zero escudo, seis slots vazios e munição zero. As cinco skins existentes continuam selecionáveis e usadas por participantes e bots.
- Nave original, contagem de salto, queda, direção, planador gravitacional, abertura automática e pouso. Estados e relógio continuam com menus abertos. Não há renascimento em Battle Royale.
- Oceano além dos limites da ilha, contato fatal independente de vida/escudo, litoral e limites técnicos distantes; figueiras com cura, incêndio, dano e estado carbonizado. Malhas, shaders e áudios próprios com processamento limitado.
- Casas e carros preservados com desgaste adicional; terrenos e colisões principais preservados. Sons de rocha e seis rotas naturais de montanha usam o relevo existente. O pico central mais íngreme permanece sem subida comum, sem alterar o mapa para forçar uma rota adicional.
- 131 candidatos de baús validados no mapa real, incluindo 19 interiores e 42 pontos de floresta. Ativação aleatória por setores e casas, distância mínima e teto de 64 ativos; nos testes de integração foram observados 42–49 ativos. Não se trata de 131 baús simultâneos.
- Seleção primária de armas usa uma bolsa ponderada de 100: rifle 18, SMG 37, escopeta 39, sniper 3, metralhadora pesada 3. Todas as armas anteriores permanecem. Recursos e raridades anteriores continuam, com ferramenta corpo a corpo como possibilidade secundária no BR.
- Zumbi padrão com dez ondas, máximo de 18 inimigos simultâneos, intervalos, contador, munição finita entre ondas e reabastecimento limitado nas ondas 3/6/9. Duas oportunidades de renascer; após esgotá-las, derrota com resultado. Exploração preserva renascimento sem recarregar o mundo.
- Correção da causa da tela de morte: dimensionamento mínimo, quebra de texto e reflow dos Containers. RENASCER permanece dentro do botão e responde uma vez por ação.
- VICTORY X com arte procedural e som próprio, estatísticas, XP, progressão, Voltar ao Lobby e Jogar Novamente. Recibos persistentes impedem crédito duplicado. Recompensa base de vitória Zumbi 1.200 XP; BR 3.000 XP mais 1.000 pelo primeiro lugar, além dos bônus válidos. XP de eliminações já entregue é descontado do crédito final.
- Layout, editor, emotes, inventário, músicas, mapa/minimapa, escudo roxo e coluna azul foram preservados. A marcação continua compartilhada somente conforme as permissões da equipe. Horário manual exclusivo do Zumbi offline; outros modos usam horário automático e salas compartilham o ciclo da autoridade.

## Arquivos

`docs/ARQUIVOS_0.1.2.json` lista os arquivos adicionados/modificados em relação à 0.1.1. Os módulos novos incluem `battle_royale_rules_012.gd`, `battle_local_012.gd`, apresentação aérea/ambiente, regras de mundo, distribuição de loot, recompensas e resultados. Cenas e sistemas anteriores são reutilizados. Fontes de sons procedurais permanecem em `tools/`.

## Verificações executadas

| Grupo | Resultado observado |
| --- | --- |
| Integração da cena principal 0.1.2 | 28/28: morte/respawn, derrota Zumbi, vitória curta configurada, XP, BR vazio, coleta/equipar/tiro, menus, eliminação, replay e lobby |
| Regressão da integração 0.1.1 na cena atual | 43/43, incluindo anfitrião ENet e sistemas da Etapa 1 |
| Zumbis, recursos e recompensas | 94/94 em quatro suítes; inclui dez ondas com inventário e recargas reais, além da ponte ZombieWorld |
| Interface de resultados/morte | 112/112 e capturas OpenGL da cena atual em 960/1280 |
| Autoridade de rede 0.1.2 | 38/38, incluindo dano bloqueado após o término |
| Autoridade de rede 0.1.1 | 37/37 |
| Relógio e permissões por modo | 55/55 |
| ENet real, host + dois clientes, Etapa 1 | 52/52 |
| ENet real, host + dois clientes, Etapa 2 | 40/40: nave, planagem, marcador aliado, loot, dano, vitória, XP e bloqueio de respawn/reinício indevido |
| Godot ↔ backend Node em conexão real | 16/16, incluindo ausência de avatares duplicados e bloqueio de respawn BR |
| Backend Node | 83 verificações, incluindo WebSocket real e pouso no telhado exportado |
| Battle Royale / regras de domínio | 44/44 |
| Partida completa no mapa real | 6/6: 26 pousos, 25 eliminações por combate, último sobrevivente aos 1.428,3 segundos |
| Voo, mundo e rocha | 36/36; regressões de superfície 10/10 e construções 122/122 |
| Exportação Android | Política de exportação e validação Android padrão aprovadas; Gradle e SDK padrão preservados |

Os testes de vitória curta usam uma configuração explícita de uma onda para verificar o fluxo da cena. O orçamento das dez ondas padrão foi testado separadamente: 170 zumbis, 780 tiros de rifle no corpo e 930 munições garantidas (120 iniciais + nove reposições de 90), restando 150; baús e drops oferecem oportunidades adicionais. Isso demonstra suficiência finita de recursos, sem conceder munição infinita.

Capturas de VICTORY X são testes visuais com estado terminal produzido pela autoridade em cenário de teste; não representam uma vitória humana completa contra 25 bots. O registro separado da simulação de bots documenta uma partida completa: 26 pousos, 26 baús abertos (cinco internos), 68 coletas, 491 tiros e 25 eliminações reais, com último sobrevivente aos 1.428,3 segundos. Nenhuma eliminação foi forçada. Após a derrota do humano passivo do teste, a bancada continuou apenas a autoridade para observar os bots restantes; o jogo normal encerra a apresentação local no resultado do jogador. Isso não representa uma vitória humana completa.

## Limites da validação

Não houve instalação de APK nem medição de FPS no Samsung A07. Os testes OpenGL foram feitos em ambiente Linux com renderização por software; não equivalem a uma medição de desempenho no celular. O backend precisa ser atualizado pelo responsável antes de usar uma URL WebSocket hospedada. Esta entrega não publica servidores nem modifica serviços externos.

O pacote reduzido mantém todos os arquivos usados pelo jogo, sem redução de textura, áudio ou modelos. Apenas caches, capturas e fontes de autoria Blender ficam fora desse pacote; o pacote completo preserva as fontes. Extraia em pasta nova e mantenha pacote/assinatura para atualizar uma instalação existente.

Os logs finais e o resumo da partida real estão em `docs/validacao-012/`. Tentativas de diagnóstico anteriores que revelaram falhas de navegação foram corrigidas; o pacote contém a implementação da execução final aprovada.
