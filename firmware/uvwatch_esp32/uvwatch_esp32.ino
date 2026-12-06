/*
  UVWATCH - EXEMPLO MÍNIMO de firmware para o ESP32 (Sun Time)

  Envia UMA linha JSON por leitura, a cada ~2 s, pela serial USB (115200 8N1):
    {"indice_uv": 7, "uv_mw_cm2": 8.5, "bateria": 80}
  Só "indice_uv" é obrigatório. O app também aceita uma linha só com o número (ex.: 7).
  O índice UV deve sair PRONTO do ESP32: o app não converte mW/cm² em índice.

  ATENÇÃO: este arquivo é só um exemplo de formato. A leitura do sensor e a
  calibração (conversão do sinal do sensor em índice UV) são por conta da equipe.
*/

const unsigned long INTERVALO_MS = 2000;
const int PINO_SENSOR_UV = 34;      // TODO: ajuste para o pino do seu sensor UV
const int PINO_MOTOR = 25;          // TODO: ajuste para o pino do motor de vibração

unsigned long ultimoEnvio = 0;

void setup() {
  Serial.begin(115200);
  pinMode(PINO_MOTOR, OUTPUT);
  digitalWrite(PINO_MOTOR, LOW);
}

// TODO: ler o sensor UV e converter para índice UV (calibração da equipe).
// Enquanto isso, devolve -1 (sem leitura) ou um valor de teste.
float lerIndiceUV() {
  // int bruto = analogRead(PINO_SENSOR_UV);
  // return calibrar(bruto);   // TODO
  return 7;  // valor fixo SÓ para testar a comunicação com o app
}

// TODO (opcional): intensidade em mW/cm², se o sensor fornecer. Retorne -1 se não tiver.
float lerMwCm2() {
  return -1;
}

// TODO: vibrar o motor conforme o nível (ex.: Alto 1 pulso, Muito alto 2, Extremo 3).
void vibrarConformeNivel(int indice) {
  (void)indice;
}

void loop() {
  unsigned long agora = millis();
  if (agora - ultimoEnvio < INTERVALO_MS) return;
  ultimoEnvio = agora;

  float indice = lerIndiceUV();
  if (indice < 0) return;  // sem leitura válida: não envia nada
  float mw = lerMwCm2();

  Serial.print("{\"indice_uv\": ");
  Serial.print((int)(indice + 0.5f));
  if (mw >= 0) {
    Serial.print(", \"uv_mw_cm2\": ");
    Serial.print(mw, 1);
  }
  // Se tiver medição de bateria, envie também: Serial.print(", \"bateria\": 80");
  Serial.println("}");

  vibrarConformeNivel((int)(indice + 0.5f));
}
