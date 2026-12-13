#!/usr/bin/env python3
"""Real WebSocket loopback test: Node service, six Godot clients, seventh rejection and PvP."""
from pathlib import Path
import json
import os
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def main():
    binary = shutil.which("godot") or shutil.which("godot4")
    if not binary:
        raise SystemExit("Godot 4 não encontrado no PATH.")
    children = []
    logs = []
    with tempfile.TemporaryDirectory(prefix="omega-wss-") as directory:
        temp = Path(directory)
        env = dict(os.environ)
        env.update(XDG_DATA_HOME=str(temp / "data"), XDG_CONFIG_HOME=str(temp / "config"), XDG_CACHE_HOME=str(temp / "cache"))
        port = 17980
        env["OMEGA_WS_URL"] = "ws://127.0.0.1:17980/play"
        env["PORT"] = str(port)

        def spawn(name, args):
            log = (temp / (name + ".log")).open("w+")
            logs.append(log)
            process = subprocess.Popen([binary, "--headless", "--path", str(ROOT), "--log-file", str(temp / (name + "-engine.log")), *args], stdout=log, stderr=log, env=env)
            children.append(process)
            return process

        def read(name):
            try:
                return json.loads((temp / (name + ".json")).read_text())
            except (FileNotFoundError, json.JSONDecodeError):
                return {}

        def wait(predicate, message, seconds=8):
            deadline = time.monotonic() + seconds
            while time.monotonic() < deadline:
                if predicate():
                    print("PASS:", message, flush=True)
                    return
                time.sleep(0.04)
            raise AssertionError(message)

        def client(name, role="create", room=""):
            return spawn(name, ["--script", "res://tests/network_client.gd", "--", "--role=" + role, "--room=" + room,
                                "--state=" + str(temp / (name + ".json")), "--command=" + str(temp / (name + "-command.json"))])

        def command(name, value):
            (temp / (name + "-command.json")).write_text(json.dumps(value))

        try:
            server_log = (temp / "server.log").open("w+")
            logs.append(server_log)
            server = subprocess.Popen(["node", str(ROOT / "server_backend" / "server.mjs")], stdout=server_log, stderr=server_log, env=env)
            children.append(server)
            wait(lambda: "serviço WebSocket pronto" in (temp / "server.log").read_text(), "servidor dedicado inicia", 10)
            client("creator")
            wait(lambda: read("creator").get("status") == "joined", "criação automática de sala por WebSocket")
            code = read("creator")["code"]
            assert len(code) == 6
            for number in range(1, 6):
                client("member" + str(number), "join", code)
            wait(lambda: read("creator").get("count") == 6 and all(read("member" + str(n)).get("count") == 6 for n in range(1, 6)), "seis clientes recebem somente a sala correta")
            client("seventh", "join", code)
            # 0.1.8: a sala de exploração aceita até MAX_PLAYERS=32 (era 6 até a 0.0.x); a recusa de sala
            # cheia é coberta em server_backend/features009.test.mjs e game.test.mjs.
            wait(lambda: read("seventh").get("count") == 7 and read("creator").get("count") == 7, "sétimo jogador entra (capacidade 32)")
            command("seventh", {"serial": 1, "op": "leave"})
            wait(lambda: read("creator").get("count") == 6, "sétimo jogador sai e a sala volta a seis")
            client("other")
            wait(lambda: read("other").get("count") == 1 and read("other").get("code") != code, "outra sala permanece isolada")
            # 0.1.8: combate só vale com a partida iniciada e todos com o mapa confirmado (barreira 0.1.6).
            command("creator", {"serial": 10, "op": "start"})
            ready = lambda name: read(name).get("started") and read(name).get("loading") is False
            wait(lambda: ready("creator") and all(ready("member" + str(n)) for n in range(1, 6)),
                 "barreira de carregamento libera a partida para todos", 20)
            victim = str(read("member1")["id"])
            protected_until = time.monotonic() + 1.6
            wait(lambda: time.monotonic() >= protected_until, "proteção inicial de spawn expira", 3)
            command("creator", {"serial": 1, "op": "shoot", "target": int(victim), "shots": 4})
            wait(lambda: read("member1").get("players", {}).get(victim, {}).get("health") == 0, "quatro tiros causam morte validada pelo servidor")
            assert all(p["health"] == 100 for p in read("other")["players"].values())
            # Desde a 0.0.9 o respawn espera o clique; o teste toca de novo até a espera acabar.
            tap = {"serial": 0, "at": 0.0}

            def respawned():
                if time.monotonic() >= tap["at"]:
                    tap["serial"] += 1
                    tap["at"] = time.monotonic() + 0.6
                    command("member1", {"serial": tap["serial"], "op": "respawn"})
                state = read("member1").get("players", {}).get(victim, {})
                return state.get("generation") == 1 and state.get("health") == 100
            wait(respawned, "respawn restaura vida sem trocar a conexão", 12)
            command("member5", {"serial": 1, "op": "leave"})
            wait(lambda: read("creator").get("count") == 5, "saída atualiza contagem dos amigos")
            server.terminate()
            server.wait(timeout=3)
            wait(lambda: read("creator").get("status") == "left", "perda do servidor é tratada no cliente", 9)
            print("Integração WebSocket: PASS", flush=True)
        except Exception:
            for log in logs:
                log.flush()
                log.seek(0)
                print("\n" + log.name + "\n" + log.read()[-6500:], flush=True)
            raise
        finally:
            for child in children:
                if child.poll() is None:
                    child.terminate()
            for child in children:
                try:
                    child.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    child.kill()
            for log in logs:
                log.close()


if __name__ == "__main__":
    started = time.monotonic()
    main()
