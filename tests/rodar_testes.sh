#!/bin/sh
# Roda todos os testes e procura erros de script (precisa do "godot" no PATH).
# Uso: sh tests/rodar_testes.sh   (na raiz do projeto)
set -e
GODOT=${GODOT:-godot}
"$GODOT" --headless --import >/dev/null 2>&1 || true
falhou=0
for t in test_uv_levels test_parser test_brain test_alertas_registro test_instalador_usb; do
  if "$GODOT" --headless -s "res://tests/$t.gd" 2>&1 | grep -E "ok|FALHOU|SCRIPT ERROR"; then :; fi
  "$GODOT" --headless -s "res://tests/$t.gd" >/dev/null 2>&1 || { echo "!! $t falhou"; falhou=1; }
done
# Abre o app por alguns quadros e procura erros de script
if "$GODOT" --headless --quit-after 300 2>&1 | grep -E "SCRIPT ERROR|Parse Error"; then
  echo "!! erros de script ao abrir o app"; falhou=1
fi
[ $falhou -eq 0 ] && echo "TODOS OS TESTES OK"
exit $falhou
