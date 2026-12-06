"""Gera data/knowledge_base.json (base da Sunny). Fonte única: fatos oficiais do projeto.
Edite aqui e rode: python3 tools/gerar_knowledge_base.py
palavras_chave: "palavra" (peso 1) ou ["palavra ou frase", peso].
"""
import json
from pathlib import Path

E = []


def entrada(id_, pergunta, palavras, exemplos, respostas, pose, sugestoes):
    E.append({"id": id_, "pergunta": pergunta, "palavras_chave": palavras, "frases_exemplo": exemplos,
              "respostas": respostas, "pose": pose, "sugestoes": sugestoes})


entrada("saudacao", "Oi, Sunny!",
        ["oi", "ola", "oie", ["bom dia", 2], ["boa tarde", 2], ["boa noite", 2], "eai", "eae", "salve", "hey", "opa", ["tudo bem", 2]],
        ["oi sunny", "ola tudo bem", "bom dia sunny", "boa tarde", "boa noite"],
        ["{saudacao}! Eu sou a Sunny, a mascote do UVWATCH. Quer saber sobre a radiação UV ou sobre o relógio?",
         "{saudacao}! Que bom te ver por aqui. Posso te contar como o UVWATCH funciona!",
         "{saudacao}! Bora cuidar da pele hoje? Pergunta o que quiser sobre o UV!"],
        "sunny_falando", ["o_que_e_uvwatch", "radiacao_uv", "o_que_sabe"])

entrada("quem_e_voce", "Quem é você?",
        [["quem e voce", 3], ["quem e vc", 3], ["seu nome", 3], ["quem e a sunny", 3], ["te chama", 2], ["voce e quem", 3], ["sunny", 0.5], ["mascote", 2], ["assistente", 2]],
        ["quem e voce", "qual o seu nome", "quem e a sunny", "voce e uma ia"],
        ["Eu sou a Sunny, a mascote do Sun Time! Sou uma assistente simples: só respondo o que está programado em mim.",
         "Prazer, Sunny! Sou a mascote do app do UVWATCH. Não uso internet: minhas respostas já vêm salvas aqui."],
        "sunny_descolada", ["o_que_e_sun_time", "o_que_sabe", "o_que_e_uvwatch"])

entrada("o_que_e_uvwatch", "O que é o UVWATCH?",
        [["uvwatch", 3], ["relogio", 2], ["smartwatch", 2], ["relogio inteligente", 3], ["projeto", 1]],
        ["o que e o uvwatch", "oque e uvwatch", "me fala do relogio", "o que e esse relogio"],
        ["O UVWATCH é um relógio inteligente experimental, criado para monitorar a intensidade da radiação ultravioleta e alertar você sobre os níveis de exposição solar.",
         "É um relógio inteligente experimental! Ele monitora a radiação UV e usa a tecnologia para conscientizar e prevenir, mostrando quando você precisa se proteger do Sol."],
        "sunny_falando", ["como_funciona", "componentes", "objetivo"])

entrada("o_que_e_sun_time", "O que é o Sun Time?",
        [["sun time", 3], ["suntime", 3], ["aplicativo", 2], ["app", 2], ["esse app", 2]],
        ["o que e o sun time", "pra que serve esse app", "o que o aplicativo faz"],
        ["O Sun Time é o app do UVWATCH! Ele recebe os dados do ESP32 do relógio, mostra o índice UV, avisa quando o nível está alto, registra os dados e orienta a proteção.",
         "É o aplicativo do UVWATCH: recebe os dados do relógio, mostra o índice UV, avisa quando o nível está alto e guarda o histórico pra você."],
        "sunny_falando", ["app_mede", "conexao_usb", "aplicativo_alerta"])

entrada("app_mede", "O app mede a radiação?",
        [["mede", 2], ["medir", 2], ["medicao", 2], ["celular mede", 3], ["app mede", 3], ["quem mede", 3], ["sensor do celular", 3]],
        ["o app mede o uv", "o celular mede a radiacao", "quem mede a radiacao"],
        ["Quem mede a radiação é o sensor UV do relógio! O app só recebe os dados do ESP32 e mostra tudo pra você.",
         "O app não mede UV. Quem detecta a radiação é o sensor UV do relógio, e o ESP32 manda os dados pro app."],
        "sunny_pensando", ["componentes", "conexao_usb", "como_funciona"])

entrada("radiacao_uv", "O que é radiação UV?",
        [["radiacao", 3], ["ultravioleta", 3], ["raios uv", 3], ["raio uv", 3], ["uv", 1], ["invisivel", 2]],
        ["o que e radiacao uv", "o que e ultravioleta", "o que sao raios uv"],
        ["A radiação UV é uma radiação eletromagnética emitida principalmente pelo Sol, que os nossos olhos não percebem!",
         "É a radiação ultravioleta: vem principalmente do Sol e é invisível pra gente. Em excesso, pode causar danos à pele e aos olhos."],
        "sunny_pensando", ["por_que_monitorar", "danos", "indice_uv"])

entrada("danos", "A radiação UV faz mal?",
        [["faz mal", 3], ["perigo", 2], ["perigosa", 2], ["danos", 2], ["dano", 2], ["pele", 2], ["olhos", 2], ["queimadura", 2], ["risco", 1]],
        ["a radiacao uv faz mal", "o sol faz mal pra pele", "uv e perigoso"],
        ["A exposição excessiva à radiação UV pode causar danos à pele e aos olhos. Por isso é importante acompanhar a intensidade!",
         "Em excesso, ela pode causar danos à pele e aos olhos. Acompanhar o índice UV ajuda você a saber quando se proteger."],
        "sunny_surpresa", ["dicas_gerais", "por_que_monitorar", "dica_oculos"])

entrada("por_que_monitorar", "Por que monitorar o UV?",
        [["monitorar", 3], ["por que", 1], ["porque", 1], ["nublado", 3], ["nublados", 3], ["nuvem", 2], ["calor", 2], ["ceu", 2], ["amena", 2], ["frio", 2]],
        ["por que monitorar o uv", "dia nublado tem uv", "se nao esta calor precisa de protetor"],
        ["O UV pode ficar alto mesmo em dias nublados ou com temperatura amena. Não dá pra avaliar o risco só pela sensação de calor ou pela aparência do céu!",
         "Porque o UV engana: pode estar alto mesmo com o céu nublado ou sem calor. Por isso vale acompanhar a medição."],
        "sunny_pensando", ["radiacao_uv", "indice_uv", "o_que_e_uvwatch"])

entrada("como_funciona", "Como o UVWATCH funciona?",
        [["funciona", 3], ["etapas", 3], ["etapa", 2], ["processo", 2], ["passo a passo", 3], ["detectar", 2], ["processar", 2]],
        ["como funciona o uvwatch", "como o relogio funciona", "quais sao as etapas"],
        ["São 5 etapas: 1 Detectar (o sensor UV capta a radiação solar), 2 Processar (o microcontrolador processa o sinal), 3 Exibir (o resultado aparece no display), 4 Notificar (o app avisa quando o nível estiver alto) e 5 Proteger (você toma as devidas precauções)!",
         "Funciona assim: o sensor UV detecta, o microcontrolador processa, o display exibe, o app notifica quando o nível está alto e você se protege!"],
        "sunny_falando", ["componentes", "aplicativo_alerta", "resultados"])

entrada("componentes", "Quais são os componentes?",
        [["componentes", 3], ["componente", 3], ["pecas", 2], ["sensor", 2], ["esp32", 3], ["microcontrolador", 3], ["display", 2], ["oled", 3], ["motor", 2], ["hardware", 2], ["feito", 1]],
        ["quais sao os componentes", "do que o relogio e feito", "que pecas ele tem"],
        ["Os componentes principais são: sensor UV, ESP32, display OLED e motor de vibração!",
         "Tem o sensor UV, o ESP32 (o microcontrolador), o display OLED e o motor de vibração."],
        "sunny_falando", ["como_funciona", "conexao_usb", "vibracao"])

entrada("vibracao", "O relógio vibra?",
        [["vibra", 3], ["vibracao", 3], ["vibrar", 3], ["treme", 2]],
        ["o relogio vibra", "pra que serve o motor de vibracao"],
        ["Sim! O UVWATCH emite alerta por vibração quando a radiação atinge níveis que exigem atenção.",
         "O motor de vibração serve pra te avisar quando o nível de UV exige atenção!"],
        "sunny_surpresa", ["aplicativo_alerta", "componentes", "indice_uv"])

entrada("aplicativo_alerta", "Quando o app me avisa?",
        [["notificacao", 3], ["notifica", 3], ["notificar", 3], ["alerta", 2], ["alertas", 2], ["avisa", 3], ["aviso", 2], ["limite", 2]],
        ["quando o app me avisa", "como funciona o alerta", "o app manda notificacao"],
        ["O app recebe os dados do ESP32 e avisa sempre que o nível de radiação estiver acima do limite seguro. O padrão é a partir do índice 6 (Alto), e dá pra mudar na engrenagem!",
         "Quando o índice chega no limite (padrão: 6, nível Alto) ou sobe de nível, aparece o Alerta de Radiação e o celular vibra."],
        "sunny_surpresa", ["limitacoes", "indice_uv", "conexao_usb"])

entrada("limitacoes", "Funciona com o app fechado?",
        [["segundo plano", 3], ["fechado", 3], ["fechar", 2], ["background", 3], ["tela desligada", 3]],
        ["funciona com o app fechado", "o app avisa em segundo plano"],
        ["Neste protótipo o app só recebe os dados e alerta enquanto está aberto. Deixa ele aberto quando estiver no sol!",
         "Com o app fechado não dá: ele só recebe dados e avisa enquanto está aberto."],
        "sunny_pensando", ["aplicativo_alerta", "conexao_usb", "o_que_e_sun_time"])

entrada("conexao_usb", "Como o relógio se conecta ao app?",
        [["usb", 3], ["cabo", 3], ["otg", 3], ["conecta", 3], ["conectar", 3], ["conexao", 3], ["ligar", 2], ["bluetooth", 2], ["wifi", 2]],
        ["como conecto o relogio", "como o relogio manda os dados", "precisa de cabo"],
        ["Neste protótipo, o ESP32 envia os dados ao app por cabo USB (OTG). É só ligar o relógio no celular e escolher USB na engrenagem!",
         "É pelo cabo USB com adaptador OTG: o ESP32 manda uma leitura a cada 2 segundos pro app."],
        "sunny_falando", ["app_mede", "componentes", "aplicativo_alerta"])

entrada("indice_uv", "O que significa o índice UV?",
        [["indice", 3], ["tabela", 3], ["escala", 2], ["niveis", 3], ["nivel", 1], ["classificacao", 3]],
        ["o que e o indice uv", "quais sao os niveis", "me mostra a tabela"],
        ["O índice UV vai assim: 0 a 2 Baixo (sem risco), 3 a 5 Moderado (use protetor), 6 a 7 Alto (reforce a proteção), 8 a 10 Muito alto (evite o sol) e 11 ou mais Extremo (evite a exposição)!",
         "Baixo: 0 a 2. Moderado: 3 a 5. Alto: 6 a 7. Muito alto: 8 a 10. Extremo: 11 ou mais. A tabela completa está na aba Índice UV!"],
        "sunny_falando", ["nivel_atual", "nivel_alto", "dicas_gerais"])

for id_, nome, faixa, alerta, acao, chave, pose in [
    ("nivel_baixo", "Baixo", "0 a 2", "Seguro", "Sem risco.", "baixo", "sunny_risada"),
    ("nivel_moderado", "Moderado", "3 a 5", "Atenção", "Use protetor.", "moderado", "sunny_dica_protetor"),
    ("nivel_alto", "Alto", "6 a 7", "Exposição alta", "Reforce a proteção.", "alto", "sunny_dica_reaplicar"),
    ("nivel_muito_alto", "Muito alto", "8 a 10", "Risco elevado", "Evite o sol.", "muito alto", "sunny_dica_horario"),
    ("nivel_extremo", "Extremo", "11 ou mais", "Risco extremo", "Evite a exposição.", "extremo", "sunny_brava"),
]:
    chaves = [[chave, 3 if " " in chave else 2], ["nivel " + chave, 3]]
    if id_ == "nivel_alto":
        chaves = [["alto", 2], ["nivel alto", 3]]
    entrada(id_, f"E o nível {nome}?", chaves,
            [f"o que e nivel {chave}", f"o que fazer no nivel {chave}", f"indice {chave}"],
            [f"Nível {nome}: índice {faixa}. Alerta: {alerta}. {acao}",
             f"O nível {nome} vai de {faixa}. {acao}"],
            pose, ["indice_uv", "dicas_gerais", "nivel_atual"])

entrada("nivel_atual", "Como está o UV agora?",
        [["agora", 2], ["nivel atual", 3], ["indice atual", 3], ["hoje", 1], ["como esta", 2], ["ta alto", 3], ["esta alto", 3]],
        ["como esta o uv agora", "qual o indice agora", "o uv ta alto"],
        ["{nivel_atual}", "{nivel_atual}"],
        "sunny_falando", ["indice_uv", "dicas_gerais", "exposicao"])

entrada("exposicao", "O que é o tempo de exposição?",
        [["exposicao", 3], ["tempo de exposicao", 3], ["quanto tempo", 2], ["tempo no sol", 3]],
        ["o que e o tempo de exposicao", "quanto tempo fiquei no sol"],
        ["O tempo de exposição soma o tempo com índice UV 1 ou mais enquanto o app recebe leituras. Ele zera à meia-noite. {exposicao}",
         "É quanto tempo você ficou com UV a partir de 1 hoje, enquanto o app recebia dados. {exposicao}"],
        "sunny_pensando", ["registro", "nivel_atual", "dicas_gerais"])

entrada("registro", "O app guarda os dados?",
        [["registro", 3], ["registra", 3], ["historico", 3], ["csv", 3], ["guarda", 2], ["salva", 2], ["dados", 1], ["grafico", 2]],
        ["o app guarda os dados", "onde vejo o historico", "como exporto os dados"],
        ["Sim! O app registra as leituras dos últimos 7 dias. Na aba Histórico tem o gráfico do dia, os alertas e o botão para exportar CSV.",
         "Tudo fica no Histórico: gráfico do dia, alertas disparados, tempo de exposição por nível e exportação em CSV."],
        "sunny_falando", ["exposicao", "aplicativo_alerta", "resultados"])

entrada("resultados", "Quais foram os resultados?",
        [["resultados", 3], ["resultado", 3], ["entrega", 2], ["prototipo", 2], ["funcionou", 2]],
        ["quais foram os resultados", "o que o prototipo entrega"],
        ["O protótipo mede o índice UV, mostra no display, emite alerta, registra os dados e orienta a proteção. Resultado geral: um protótipo funcional que informa o nível de radiação UV e incentiva a proteção solar!",
         "Resultado geral: protótipo funcional que informa o nível de radiação UV e incentiva a proteção solar!"],
        "sunny_risada", ["objetivo", "como_funciona", "componentes"])

entrada("objetivo", "Qual é o objetivo do projeto?",
        [["objetivo", 3], ["objetivos", 3], ["proposito", 3], ["pra que serve", 2], ["para que serve", 2], ["ideia", 1], ["ciencia", 2]],
        ["qual o objetivo do projeto", "pra que serve o uvwatch"],
        ["O objetivo é unir ciência, eletrônica e programação para transformar dados de uma radiação invisível em informação acessível, incentivando a prevenção e o cuidado com a saúde!",
         "Transformar dados de uma radiação invisível em informação acessível, unindo ciência, eletrônica e programação!"],
        "sunny_descolada", ["resultados", "o_que_e_uvwatch", "radiacao_uv"])

entrada("dica_protetor", "Preciso de protetor solar?",
        [["protetor", 3], ["protetor solar", 3], ["filtro solar", 3], ["filtro", 2], ["fps", 2]],
        ["preciso usar protetor solar", "devo passar protetor"],
        ["Não se esqueça do protetor solar! A partir do nível Moderado, use protetor.",
         "Protetor solar sempre! E lembre de reaplicar a cada 2 horas."],
        "sunny_dica_protetor", ["dica_reaplicar", "dica_oculos", "dicas_gerais"])

entrada("dica_reaplicar", "De quanto em quanto tempo reaplico?",
        [["reaplicar", 3], ["reaplica", 3], ["reaplico", 3], ["cada 2 horas", 3], ["quantas vezes", 2], ["de quanto em quanto", 3], ["passar de novo", 3]],
        ["de quanto em quanto tempo reaplico o protetor", "quantas vezes passo protetor"],
        ["Aplique o protetor a cada 2 horas!", "Reaplique o protetor a cada 2 horas, combinado?"],
        "sunny_dica_reaplicar", ["dica_protetor", "dica_hidratar", "dica_horario"])

entrada("dica_oculos", "Preciso de óculos de sol?",
        [["oculos", 3], ["oculos de sol", 3], ["vista", 2]],
        ["preciso de oculos de sol", "oculos protege"],
        ["Use óculos de sol! A radiação UV em excesso pode causar danos aos olhos.", "Óculos de sol são seus aliados! Protegem os olhos da radiação."],
        "sunny_dica_oculos", ["dica_chapeu", "danos", "dicas_gerais"])

entrada("dica_hidratar", "Preciso beber água?",
        [["agua", 3], ["hidratar", 3], ["hidrate", 3], ["hidratacao", 3], ["beber", 2], ["sede", 2]],
        ["preciso beber agua", "tenho que me hidratar"],
        ["Se hidrate também! Leve sua garrafinha de água.", "Água é essencial! Se hidrate também."],
        "sunny_dica_hidratar", ["dica_horario", "dica_protetor", "dicas_gerais"])

entrada("dica_horario", "Qual horário evitar o sol?",
        [["horario", 3], ["horarios", 3], ["10h", 3], ["16h", 3], ["que horas", 3], ["pegar sol", 3], ["melhor hora", 3]],
        ["qual horario devo evitar o sol", "que horas posso pegar sol"],
        ["Evite a exposição solar entre 10h e 16h!", "Entre 10h e 16h, melhor ficar na sombra!"],
        "sunny_dica_horario", ["dica_chapeu", "nivel_atual", "dicas_gerais"])

entrada("dica_chapeu", "Chapéu ajuda?",
        [["chapeu", 3], ["bone", 3], ["sombra", 2], ["sombrinha", 2], ["guarda sol", 2]],
        ["chapeu ajuda", "devo usar bone"],
        ["Use chapéu! E cuide-se sempre.", "Chapéu ajuda muito! Cuide-se sempre."],
        "sunny_dica_chapeu", ["dica_oculos", "dica_horario", "dicas_gerais"])

entrada("dicas_gerais", "Como me proteger do sol?",
        [["dicas", 3], ["dica", 3], ["proteger", 3], ["protecao", 3], ["cuidados", 3], ["cuidar", 2], ["precaucoes", 3]],
        ["como me proteger do sol", "me da uma dica", "quais cuidados devo ter"],
        ["Minhas dicas: use protetor solar e reaplique a cada 2 horas, use óculos de sol e chapéu, se hidrate e evite o sol entre 10h e 16h. Cuide-se sempre!",
         "Protetor solar a cada 2 horas, óculos de sol, chapéu, água e nada de sol entre 10h e 16h. Cuide-se sempre!"],
        "sunny_dica_chapeu", ["dica_protetor", "dica_horario", "nivel_atual"])

entrada("agradecimento", "Obrigado!",
        [["obrigado", 3], ["obrigada", 3], ["brigado", 3], ["valeu", 3], ["vlw", 3], ["agradeco", 3], ["muito obrigado", 3], ["thanks", 2]],
        ["obrigado sunny", "valeu", "muito obrigada"],
        ["De nada! Fico feliz em ajudar!", "Imagina! Conta comigo!", "Por nada! Cuide-se sempre!"],
        "sunny_risada", ["dicas_gerais", "nivel_atual", "o_que_sabe"])

entrada("despedida", "Tchau, Sunny!",
        [["tchau", 3], ["ate mais", 3], ["ate logo", 3], ["ate depois", 3], ["adeus", 3], ["flw", 3], ["fui", 2], ["xau", 3]],
        ["tchau sunny", "ate mais", "ate logo"],
        ["Tchau! Cuide-se sempre e não esqueça o protetor!", "Até mais! Use chapéu e se hidrate!"],
        "sunny_dica_chapeu", ["dicas_gerais", "o_que_sabe", "nivel_atual"])

entrada("o_que_sabe", "O que você sabe responder?",
        [["sabe responder", 3], ["o que voce sabe", 3], ["oque voce sabe", 3], ["ajuda", 2], ["help", 2], ["posso perguntar", 3], ["perguntas", 2], ["assuntos", 2], ["temas", 2]],
        ["o que voce sabe responder", "o que posso perguntar", "me ajuda"],
        ["Eu sei falar sobre o UVWATCH, a radiação UV, o índice UV e seus níveis, como o relógio funciona, os componentes, o app e dicas de proteção solar!",
         "Pergunte sobre: UVWATCH, radiação UV, índice UV, alertas, conexão USB, histórico ou dicas de proteção!"],
        "sunny_descolada", ["o_que_e_uvwatch", "indice_uv", "dicas_gerais"])

kb = {
    "versao": 1,
    "limiar": 2,
    "fallback": {
        "respostas": [
            "Hmm, essa eu ainda não sei! Pergunta outra coisa pra mim?",
            "Ops, isso não está programado em mim. Tenta outra pergunta?",
            "Essa eu não sei responder... Que tal perguntar sobre o UV?",
            "Não sei essa! Eu só sei o que está programado em mim. Tenta uma das sugestões!",
            "Hmm... não aprendi isso ainda. Pergunta outra coisa?",
        ],
        "pose": "sunny_pensando",
        "sugestoes": ["o_que_e_uvwatch", "radiacao_uv", "indice_uv", "dicas_gerais", "como_funciona", "o_que_sabe", "componentes"],
    },
    "reacoes_nivel": [
        {"pose": "sunny_risada", "texto": "Índice baixo: sem risco!"},
        {"pose": "sunny_dica_protetor", "texto": "Use protetor solar!"},
        {"pose": "sunny_dica_reaplicar", "texto": "Reforce a proteção e reaplique o protetor a cada 2 horas!"},
        {"pose": "sunny_dica_horario", "texto": "Evite o sol, principalmente entre 10h e 16h!"},
        {"pose": "sunny_brava", "texto": "Risco extremo! Evite a exposição!"},
    ],
    "entradas": E,
}
destino = Path(__file__).resolve().parent.parent / "data" / "knowledge_base.json"
destino.write_text(json.dumps(kb, ensure_ascii=False, indent=1), encoding="utf-8")
print(len(E), "entradas em", destino)
