# Omega X 0.1.5 — segunda atualização corretiva

Versão exibida: **0.1.5**. Android: código **29**. Rede: **0.1.5-p2**; atualize também anfitriões e o backend incluído. O arquivo continua sendo um projeto Godot, sem APK/IPA.

1. Nave: emissores locais fixos nos motores, energia roxa por shader/partículas leves e orientação nivelada.
2. Planador: corrigidos os encaixes dos ombros e a articulação dos braços nas cinco skins.
3. Cura: novas sequências de uso, mãos/itens alinhados e frascos roxos originais com símbolo X, sem marca de refrigerante.
4. Tempestade: formação inicial de 65s, ciclos mais rápidos, primeira zona revelada somente após a formação; máscara e borda geradas pelo mesmo círculo analítico.
5. Lobby/Armário: cinco poses próprias com respiração, postura e movimentos discretos.
6. Armas: canos encaixados no receptor, câmaras contínuas e geometria compartilhada entre mãos, bots, loot e ícones.
7. Baús: lançamento dos itens com arco, energia roxa e som sincronizado, sem gerar outro conjunto de loot.
8. Inventário: ícones maiores e centralizados, respeitando as proporções e as dimensões atuais dos slots.
9. Mapa/bússola: seta orientada pela câmera, inclusive na nave; marcador da nave acompanha sua posição e direção reais.
10. Distribuição: 28 baús fixos, um por casa e 19 externos estratégicos. Conteúdo permanece aleatório.
11. Pulo: preparação, subida, queda e contato refeitos; física real de aproximadamente 1,44m e 0,8s no ar.
12. Eliminações: caveira original, nickname e feedback sonoro novo, com variações de headshot e sequência; confirmações autoritativas únicas, sem notificações por zumbi.
13. Espectador no Battle Royale e PvP: HUD normal em modo somente leitura, com vida, escudo, seis slots e munição reais do alvo aprovado pela autoridade; preservados mapa, bússola e transições.

Causas corrigidas: havia até 10,5cm de vão entre cano e receptor; a escala da propulsão usava o centro da nave; a máscara do mapa usava 40 faixas retangulares separadas da borda; o relógio visual adiantado fazia o loot pular a animação; a orientação antiga da seta seguia o corpo, não a câmera. Também foram corrigidos o sentido da inclinação dos frascos em primeira pessoa e a liberação do áudio de eliminação.

Preservados mapas, armas/atributos, 25 bots, modos, inventário, raridades, XP, personalizações e salvamentos. O loot próprio dos zumbis permanece intacto. As evidências de validação e capturas estão em `docs/validacao-015-p2/`. Verificação com Godot 4.7.2/OpenGL Compatibility; sem medição ou teste em aparelho Android/iOS.

Para uma pasta nova, extraia `OmegaX-015-Patch2-Jogo.zip` e abra `project.godot`. A atualização menor deve ser extraída na pasta da 0.1.5 que já contém esse arquivo, permitindo substituir/mesclar. Preserve o pacote, a assinatura e os dados ao exportar Android. Fontes Blender editáveis estão no ZIP opcional Fontes-Completas.
