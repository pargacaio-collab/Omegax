#!/usr/bin/env python3
"""Omega X 0.1.7 Rebirth — teste de rede com dois processos Godot reais.

Um proxy UDP entre convidado e anfitrião injeta latência de ida e volta,
jitter e perda de pacotes (equivalente a netem, sem privilégios de root).

    python3 tools/rebirth/test_net_017.py [--rtt 100] [--jitter 20] [--loss 0.02] [--mode explore]

Requer `godot` (4.7.x) no PATH. Não acessa a internet.
"""
import argparse, json, os, random, shutil, socket, subprocess, tempfile, threading, time, heapq
from pathlib import Path


class LossyProxy(threading.Thread):
    """Encaminha UDP cliente<->servidor com atraso unidirecional rtt/2 ± jitter e perda."""

    def __init__(self, listen_port, server_port, rtt_ms, jitter_ms, loss):
        super().__init__(daemon=True)
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.bind(("127.0.0.1", listen_port))
        self.sock.settimeout(0.002)
        self.upstream = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.upstream.bind(("127.0.0.1", 0))
        self.upstream.settimeout(0.002)
        self.server = ("127.0.0.1", server_port)
        self.client = None
        self.delay = rtt_ms / 2000.0
        self.jitter = jitter_ms / 1000.0
        self.loss = loss
        self.queue = []
        self.counter = 0
        self.stats = {"forwarded": 0, "dropped": 0}
        self.running = True

    def _schedule(self, data, target, via):
        if random.random() < self.loss:
            self.stats["dropped"] += 1
            return
        # Jitter sem reordenar demais: atraso base + variação aleatória.
        at = time.monotonic() + max(0.0, self.delay + random.uniform(-self.jitter, self.jitter))
        self.counter += 1
        heapq.heappush(self.queue, (at, self.counter, data, target, via))

    def run(self):
        while self.running:
            try:
                data, address = self.sock.recvfrom(65535)
                self.client = address
                self._schedule(data, self.server, self.upstream)
            except socket.timeout:
                pass
            try:
                data, _ = self.upstream.recvfrom(65535)
                if self.client:
                    self._schedule(data, self.client, self.sock)
            except socket.timeout:
                pass
            now = time.monotonic()
            while self.queue and self.queue[0][0] <= now:
                _, _, data, target, via = heapq.heappop(self.queue)
                via.sendto(data, target)
                self.stats["forwarded"] += 1


def free_port():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--rtt", type=float, default=0)
    parser.add_argument("--jitter", type=float, default=0)
    parser.add_argument("--loss", type=float, default=0)
    parser.add_argument("--mode", default="explore")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    godot = shutil.which("godot") or shutil.which("godot4")
    output = Path(tempfile.mkdtemp(prefix="omega-net017-"))
    host_port, proxy_port = free_port(), free_port()
    proxy = LossyProxy(proxy_port, host_port, args.rtt, args.jitter, args.loss)
    proxy.start()
    processes = []
    for role in ["host", "guest"]:
        env = os.environ.copy()
        for variable, folder in [("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")]:
            env[variable] = str(output / role / folder)
        log = (output / f"{role}.log").open("w", encoding="utf-8")
        command = [godot, "--headless", "--audio-driver", "Dummy", "--path", str(root), "--script",
                   "res://tests/rebirth_net_017_client.gd", "--", role, str(host_port), args.mode,
                   str(output / f"{role}.json"), str(proxy_port)]
        processes.append((role, subprocess.Popen(command, env=env, stdout=log, stderr=subprocess.STDOUT), log))
        time.sleep(1.0)
    ok = True
    report = {"rtt_ms": args.rtt, "jitter_ms": args.jitter, "loss": args.loss, "mode": args.mode}
    for role, process, log in processes:
        try:
            code = process.wait(timeout=240)
        except subprocess.TimeoutExpired:
            process.kill(); process.wait(); code = 124
        log.close()
        text = (output / f"{role}.log").read_text(encoding="utf-8", errors="replace")
        path = output / f"{role}.json"
        result = json.loads(path.read_text()) if path.exists() else {"missing": True}
        result["returncode"] = code
        result["errors"] = [l for l in text.splitlines() if "ERROR" in l][:12]
        report[role] = result
        ok = ok and code == 0 and result.get("failures", 1) == 0
    proxy.running = False
    report["proxy"] = proxy.stats
    print(json.dumps(report, ensure_ascii=False, indent=1))
    print("Logs:", output)
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
