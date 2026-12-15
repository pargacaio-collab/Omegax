#!/bin/bash
# Testes de rede de dois processos (anfitrião + convidado), 0.1.8.
# Cada processo recebe sua própria pasta user:// (XDG_DATA_HOME): na mesma pasta
# os dois leriam o mesmo perfil e o mesmo apelido, e a sala recusa apelido repetido.
#
# Uso: tests/run_pair_016.sh <online_room_wire|launcher_online_flow|loading_barrier|loading_barrier_leave|online_room_wire_lan>
set -u
cd "$(dirname "$0")/.."
case "${1:-}" in
  online_room_wire)     test=online_room_wire_016_test.gd;  host_args="--host"; guest_args="" ;;
  online_room_wire_lan) test=online_room_wire_016_test.gd;  host_args="--host --lan"; guest_args="--lan" ;;
  launcher_online_flow) test=launcher_online_flow_016_test.gd; host_args=""; guest_args="--guest" ;;
  loading_barrier)      test=loading_barrier_hotfix3_016_test.gd; host_args=""; guest_args="--guest" ;;
  loading_barrier_leave) test=loading_barrier_hotfix3_016_test.gd; host_args="--leave"; guest_args="--guest --leave" ;;
  *) echo "uso: $0 online_room_wire|online_room_wire_lan|launcher_online_flow|loading_barrier|loading_barrier_leave"; exit 2 ;;
esac
base=$(mktemp -d /tmp/omega-pair-XXXXXX)
mkdir -p "$base/host" "$base/guest" "$base/fixture"
export OMEGA016_WIRE_DIR="$base/fixture"
XDG_DATA_HOME="$base/host" timeout 240 godot --headless --script "res://tests/$test" -- $host_args > "$base/host.log" 2>&1 &
host_pid=$!
sleep 3
XDG_DATA_HOME="$base/guest" timeout 240 godot --headless --script "res://tests/$test" -- $guest_args > "$base/guest.log" 2>&1
guest_rc=$?
wait $host_pid
host_rc=$?
grep -aE "^(PASS|FAIL)|_016|ROOM_WIRE|LOADING|READY" "$base/host.log" | sed 's/^/[anfitrião] /'
grep -aE "^(PASS|FAIL)|_016|ROOM_WIRE|LOADING|READY" "$base/guest.log" | sed 's/^/[convidado] /'
echo "anfitrião rc=$host_rc convidado rc=$guest_rc (logs em $base)"
[ $host_rc -eq 0 ] && [ $guest_rc -eq 0 ]
