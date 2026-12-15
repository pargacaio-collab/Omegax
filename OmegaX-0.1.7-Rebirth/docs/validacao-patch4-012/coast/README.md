# Litoral — Patch4

As rochas grandes eram incentivadas pelo próprio gerador em coordenadas de borda >232m, com validação somente da normal central. Treze rochas e76arbustos costeiros inadequados foram removidos depois do sorteio, antes de criar colisores; nenhum objeto interior foi reposicionado. Restam353props (284arbustos,18carros,51rochas). A comparação com o Patch3 prova que são um subconjunto exato dos objetos anteriores.

O terreno esculpido e o plano do oceano ocupavam quase a mesma profundidade perto da praia; diagnostico-profundidade.json mede essa separação. Os shaders agora compartilham uma função analítica imutável que atribui cada fragmento costeiro exclusivamente à terra ou ao mar. Ondulação de normais e espuma continuam; a posição física da costa e todos os16641valores de terreno foram preservados.

Testes: mundo48/48, costa9/9 e validação nova6/6. Exportaçõesworld.json/chest_points_012.json iguais nos101candidatos,6figueiras e750árvores conservadas.

Seis capturas reais da cena principal, em1280×720/Mesa llvmpipe, mostram praia/enseada de dia e noite e após deslocar/girar a câmera. Câmera e horários são fixtures; não representam uma partida humana completa. Não houve medição deFPS noA07. Log sem erros de shader/script; somente aviso deVSync não suportado pelo renderizador de software.
