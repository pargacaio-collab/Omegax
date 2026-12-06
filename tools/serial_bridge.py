"""Ponte serial -> HTTP para usar o Sun Time no PC (opcional).

Lê o ESP32 do UVWATCH pela porta serial e serve o último JSON válido em
http://127.0.0.1:8765/uv  (o app, na fonte "PC", consulta esse endereço a cada 2 s).

Uso:
  python tools/serial_bridge.py               # detecta CP210x / CH340 / FTDI / Espressif
  python tools/serial_bridge.py --porta COM5  # porta escolhida
  python tools/serial_bridge.py --simular     # leituras falsas, sem relógio
Requer: pip install pyserial  (não precisa no modo --simular)
"""
import argparse
import json
import math
import random
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VIDS = {0x10C4: "CP210x", 0x1A86: "CH340", 0x0403: "FTDI", 0x303A: "Espressif"}
INDICE_MAX = 30.0
TEMPO_VALIDO = 5.0

_ultima = {"dados": None, "t": 0.0}
_trava = threading.Lock()


def _numero(v):
    if isinstance(v, bool):
        return None
    if isinstance(v, (int, float)):
        return float(v)
    if isinstance(v, str):
        try:
            return float(v.strip())
        except ValueError:
            return None
    return None


def interpretar_linha(linha: str):
    """Mesmas regras do app (scripts/dados/serial_parser.gd). Retorna dict ou None."""
    s = "".join(c for c in linha if ord(c) >= 32 and ord(c) != 127 and c != "�").strip()
    if not s:
        return None
    indice = mw = bateria = None
    n = _numero(s)
    if n is not None:
        indice = n
    else:
        ini, fim = s.find("{"), s.rfind("}")
        if ini < 0 or fim <= ini:
            return None
        dados = None
        for a in (ini, s.rfind("{", 0, fim)):
            try:
                dados = json.loads(s[a:fim + 1])
                break
            except (ValueError, TypeError):
                continue
        if not isinstance(dados, dict) or "indice_uv" not in dados:
            return None
        indice = _numero(dados.get("indice_uv"))
        mw = _numero(dados.get("uv_mw_cm2"))
        bateria = _numero(dados.get("bateria"))
    if indice is None or math.isnan(indice) or indice < 0 or indice > INDICE_MAX:
        return None
    saida = {"indice_uv": indice}
    if mw is not None and mw >= 0 and not math.isnan(mw):
        saida["uv_mw_cm2"] = mw
    if bateria is not None and 0 <= bateria <= 100:
        saida["bateria"] = int(round(bateria))
    return saida


def _guardar(d):
    with _trava:
        _ultima["dados"] = d
        _ultima["t"] = time.time()
    print("leitura:", json.dumps(d), flush=True)


def detectar_porta():
    from serial.tools import list_ports
    for p in list_ports.comports():
        if p.vid in VIDS:
            print(f"Encontrado {VIDS[p.vid]} em {p.device}")
            return p.device
    return None


def ler_serial(porta, baud):
    import serial
    while True:
        alvo = porta or detectar_porta()
        if not alvo:
            print("Nenhum ESP32 encontrado. Tentando de novo em 3 s...")
            time.sleep(3)
            continue
        try:
            with serial.Serial(alvo, baud, timeout=1) as ser:
                print(f"Conectado em {alvo} ({baud} baud)")
                aberto = time.time()
                buffer = ""
                while True:
                    pedaco = ser.read(256).decode("utf-8", errors="replace")
                    if not pedaco:
                        continue
                    buffer += pedaco
                    while "\n" in buffer:
                        linha, buffer = buffer.split("\n", 1)
                        if time.time() - aberto < 2.0:
                            continue  # o ESP32 reinicia ao abrir a porta
                        d = interpretar_linha(linha)
                        if d:
                            _guardar(d)
                    if len(buffer) > 4096:
                        buffer = ""
        except Exception as e:  # porta sumiu, cabo solto...
            print("Desconectado:", e, "- tentando de novo em 3 s")
            time.sleep(3)


def simular():
    fase = random.random() * math.tau
    bateria = 90.0
    while True:
        fase += 2 / 180 * math.tau
        indice = max(0.0, min(12.0, 6 + 6.5 * math.sin(fase) + random.uniform(-0.4, 0.4)))
        bateria = max(15.0, bateria - 0.02)
        _guardar({"indice_uv": round(indice), "bateria": int(bateria)})
        time.sleep(2)


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.rstrip("/") != "/uv":
            self.send_error(404)
            return
        with _trava:
            d, t = _ultima["dados"], _ultima["t"]
        if d is None or time.time() - t > TEMPO_VALIDO:
            self.send_response(503)
            self.end_headers()
            return
        corpo = json.dumps(d).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(corpo)))
        self.end_headers()
        self.wfile.write(corpo)

    def log_message(self, *args):
        pass


def main():
    ap = argparse.ArgumentParser(description="Ponte serial -> HTTP do Sun Time")
    ap.add_argument("--porta", help="ex.: COM5 ou /dev/ttyUSB0 (padrão: detectar)")
    ap.add_argument("--baud", type=int, default=115200)
    ap.add_argument("--simular", action="store_true", help="gera leituras falsas")
    ap.add_argument("--http-porta", type=int, default=8765)
    a = ap.parse_args()
    alvo = simular if a.simular else (lambda: ler_serial(a.porta, a.baud))
    threading.Thread(target=alvo, daemon=True).start()
    srv = ThreadingHTTPServer(("127.0.0.1", a.http_porta), Handler)
    print(f"Servindo http://127.0.0.1:{a.http_porta}/uv  (Ctrl+C para sair)")
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
