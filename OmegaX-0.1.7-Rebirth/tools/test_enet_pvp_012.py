#!/usr/bin/env python3
"""Executa o protocolo real ENet com anfitrião e dois clientes locais.

Requer Godot 4 no PATH. Não acessa servidores públicos. Os arquivos de teste
ficam no diretório temporário impresso ao finalizar.
"""
from pathlib import Path
import json
import os
import shutil
import socket
import subprocess
import tempfile
import time


def main():
    root = Path(__file__).resolve().parents[1]
    executable = shutil.which("godot") or shutil.which("godot4")
    if not executable:
        raise SystemExit("Godot 4 não foi encontrado no PATH.")
    output = Path(tempfile.mkdtemp(prefix="omega-x-enet-pvp-012-"))
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as free_port:
        free_port.bind(("127.0.0.1", 0))
        port = free_port.getsockname()[1]
    processes = []
    for role in ["host", "alpha", "bravo"]:
        env = os.environ.copy()
        for variable, folder in [("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")]:
            env[variable] = str(output / role / folder)
        env["OMEGA_ENET_TEST_OUTPUT"] = str(output / f"{role}.json")
        log = (output / f"{role}.log").open("w", encoding="utf-8")
        process = subprocess.Popen([executable, "--headless", "--audio-driver", "Dummy", "--path", str(root),
                                    "--script", "res://tests/enet_pvp_012_client.gd", "--", role, str(port)],
                                   env=env, stdout=log, stderr=subprocess.STDOUT)
        processes.append((role, process, log))
        if role == "host":
            time.sleep(0.8)
    results = []
    for role, process, log in processes:
        try:
            code = process.wait(timeout=70)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
            code = 124
        log.close()
        content = (output / f"{role}.log").read_text(encoding="utf-8")
        path = output / f"{role}.json"
        result = json.loads(path.read_text()) if path.exists() else {"role": role, "missing_result": True}
        result["returncode"] = code
        result["errors"] = [line for line in content.splitlines() if "ERROR:" in line or "SCRIPT ERROR" in line]
        print(json.dumps(result, ensure_ascii=False), flush=True)
        if code or result["errors"]:
            print(content[-9000:], flush=True)
        results.append(result)
    (output / "results.json").write_text(json.dumps(results, indent=2), encoding="utf-8")
    print("Logs:", output)
    return 0 if all(r["returncode"] == 0 and not r["errors"] and r.get("failures") == 0 for r in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
