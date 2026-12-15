#!/usr/bin/env python3
"""Real LAN discovery + Godot ENet integration, with actual UDP and real processes.

Run on a machine where UDP sockets are allowed:
    python3 tests/test_lan_integration.py
No external Render service is contacted. This cannot pass using mocked transport.
Exit77 means local sockets are denied; it is a SKIP, never a successful network test.
"""
from pathlib import Path
import json
import os
import shutil
import socket
import subprocess
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]


def preflight():
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(("127.0.0.1", 0))
    except OSError as error:
        print(f"SKIP: UDP local indisponível: {error}", flush=True)
        raise SystemExit(77) from error


def main():
    binary = shutil.which("godot") or shutil.which("godot4")
    if not binary:
        raise SystemExit("Godot4 não foi encontrado no PATH.")
    preflight()
    processes = []
    handles = []
    room_name = "TesteLAN-" + uuid.uuid4().hex[:8]
    with tempfile.TemporaryDirectory(prefix="omega-lan-real-") as directory:
        temp = Path(directory)

        def read(name):
            try:
                return json.loads((temp / (name + ".json")).read_text())
            except (FileNotFoundError, json.JSONDecodeError):
                return {}

        def wait(predicate, description, seconds=12):
            deadline = time.monotonic() + seconds
            while time.monotonic() < deadline:
                if predicate():
                    print("PASS:", description, flush=True)
                    return
                time.sleep(0.04)
            raise AssertionError(description)

        def spawn(name, role):
            env = dict(os.environ)
            for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")):
                env[variable] = str(temp / name / suffix)
            handle = (temp / (name + ".log")).open("w+")
            handles.append(handle)
            process = subprocess.Popen([
                binary, "--headless", "--path", str(ROOT),
                "--script", "res://tests/lan_network_client.gd", "--",
                "--role=" + role, "--room-name=" + room_name,
                "--state=" + str(temp / (name + ".json")),
                "--command=" + str(temp / (name + "-command.json")),
            ], env=env, stdout=handle, stderr=handle)
            processes.append(process)
            return process

        def command(name, payload):
            path = temp / (name + "-command.json")
            temporary = path.with_suffix(".tmp")
            temporary.write_text(json.dumps(payload))
            temporary.replace(path)

        try:
            spawn("host", "host")
            wait(lambda: read("host").get("status") == "joined", "host LAN abre e configura o mapa real")
            assert read("host")["id"] == 1
            for index in range(1, 6):
                spawn("member" + str(index), "browse")
            wait(lambda: read("host").get("count") == 6 and all(read("member" + str(n)).get("count") == 6 for n in range(1, 6)),
                 "cinco convidados descobrem a sala automaticamente e entram por ENet", 18)
            for index in range(1, 6):
                wait(lambda: bool(read("member" + str(index)).get("selected_server")), "convidado %d registra o servidor escolhido" % index, 3)
                chosen = read("member" + str(index))["selected_server"]
                assert chosen["name"] == room_name and chosen["ip"] and 1 <= int(chosen["port"]) <= 65535
            spawn("overflow", "browse")
            # 0.1.8: a sala LAN aceita até Rules.MAX_PLAYERS=32 (era 6); recusa de sala cheia por modo fica
            # coberta em tests/direct_peer_test.gd e no servidor Node.
            wait(lambda: read("overflow").get("count") == 7 and read("host").get("count") == 7, "sétimo jogador entra (capacidade 32)", 18)
            command("overflow", {"serial": 1, "op": "leave"})
            wait(lambda: read("host").get("count") == 6, "sétimo jogador sai e a sala volta a seis")

            # 0.1.8: movimento/combate só valem com a partida iniciada e todos com o mapa carregado.
            command("host", {"serial": 10, "op": "start"})
            ready = lambda name: read(name).get("started") and read(name).get("loading") is False
            wait(lambda: ready("host") and all(ready("member" + str(n)) for n in range(1, 6)),
                 "barreira de carregamento libera a partida para host e convidados", 30)
            moving = read("member2")
            moving_id = str(moving["id"])
            before_x = moving["players"][moving_id]["position"][0]
            # 0.1.8: o passo vai por canal não confiável e só sai quando o cliente já tem o próprio estado;
            # reenvia (novo serial) a cada 0,6 s até o host observar, como a entrada contínua do jogo faria.
            resend = {"serial": 0, "at": 0.0}

            def moved():
                if time.monotonic() >= resend["at"]:
                    resend["serial"] += 1
                    resend["at"] = time.monotonic() + 0.6
                    command("member2", {"serial": resend["serial"], "op": "move", "dx": 0.3})
                return read("host").get("players", {}).get(moving_id, {}).get("position", [before_x])[0] > before_x + 0.20
            wait(moved, "movimento de cliente percorre UDP e aparece no host")

            victim = str(read("member1")["id"])
            protection_deadline = time.monotonic() + 1.7
            wait(lambda: time.monotonic() >= protection_deadline, "proteção de entrada expira", 3)
            command("host", {"serial": 2, "op": "shoot", "target": int(victim), "shots": 4})
            wait(lambda: read("member1").get("players", {}).get(victim, {}).get("health") == 0,
                 "quatro tiros do host causam morte autoritativa observada pelo cliente", 5)
            # 0.1.8: desde a 0.0.9 o respawn espera o clique do jogador (sem renascer sozinho).
            # O botão só aparece após a espera de respawn; o teste toca de novo a cada 0,6 s.
            tap = {"serial": 0, "at": 0.0}

            def respawned():
                if time.monotonic() >= tap["at"]:
                    tap["serial"] += 1
                    tap["at"] = time.monotonic() + 0.6
                    command("member1", {"serial": tap["serial"], "op": "respawn"})
                state = read("member1").get("players", {}).get(victim, {})
                return state.get("generation") == 1 and state.get("health") == 100
            wait(respawned, "cliente pede respawn e o observa na mesma conexão", 12)
            command("member5", {"serial": 3, "op": "leave"})
            wait(lambda: read("host").get("count") == 5, "saída do convidado libera vaga")
            command("host", {"serial": 4, "op": "leave"})
            wait(lambda: read("member1").get("status") == "left", "encerrar host desconecta os convidados", 9)
            print("Integração REAL LAN/ENet: PASS", flush=True)
        except Exception:
            for handle in handles:
                handle.flush()
                handle.seek(0)
                print("\n" + handle.name + "\n" + handle.read()[-4500:], flush=True)
            raise
        finally:
            for process in processes:
                if process.poll() is None:
                    process.terminate()
            for process in processes:
                try:
                    process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    process.kill()
            for handle in handles:
                handle.close()


if __name__ == "__main__":
    main()
