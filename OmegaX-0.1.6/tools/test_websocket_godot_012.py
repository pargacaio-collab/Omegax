#!/usr/bin/env python3
"""Starts the production Node service and a real Godot WebSocket client locally."""
from pathlib import Path
import json, os, shutil, socket, subprocess, tempfile, time, urllib.request
ROOT = Path(__file__).resolve().parents[1]
def main():
    output=Path(tempfile.mkdtemp(prefix='omega-websocket-godot-012-'))
    with socket.socket() as free:
        free.bind(('127.0.0.1',0));port=free.getsockname()[1]
    env=dict(os.environ,PORT=str(port),OMEGA_WS_URL=f'ws://127.0.0.1:{port}/play',XDG_DATA_HOME=str(output/'data'),XDG_CONFIG_HOME=str(output/'config'),XDG_CACHE_HOME=str(output/'cache'))
    binary=shutil.which('godot') or shutil.which('godot4')
    server_log=(output/'server.log').open('w');client_log=(output/'client.log').open('w');server=None
    try:
        server=subprocess.Popen(['node',str(ROOT/'server_backend/server.mjs')],cwd=ROOT/'server_backend',env=env,stdout=server_log,stderr=subprocess.STDOUT)
        until=time.monotonic()+10
        while time.monotonic()<until:
            if 'serviço WebSocket pronto' in (output/'server.log').read_text():break
            if server.poll() is not None:raise RuntimeError((output/'server.log').read_text())
            time.sleep(.05)
        with urllib.request.urlopen(f'http://127.0.0.1:{port}/health',timeout=3) as response:
            health=json.load(response)
        assert health['version']=='0.1.2' and health['features_012'] and 'battle_royale' in health['game_modes'],health
        client=subprocess.run([binary,'--headless','--audio-driver','Dummy','--path',str(ROOT),'--script','res://tests/websocket_012_client.gd'],env=env,stdout=client_log,stderr=subprocess.STDOUT,timeout=55)
        client_log.close();text=(output/'client.log').read_text();print(text);print('Logs:',output)
        return 0 if client.returncode==0 and 'ERROR:' not in text else 1
    finally:
        if server is not None and server.poll() is None:server.terminate();server.wait(timeout=8)
        server_log.close();client_log.close()
if __name__=='__main__':raise SystemExit(main())
