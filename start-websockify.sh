#!/bin/bash
# start-websockify.sh
# ------------------------------------------------------------------
# Exposes each DV-Campus VM's VNC console as a browser (noVNC) URL, so
# WorkAdventure workstations can open them in an iframe.
#
# Run this AFTER build-dv-campus.sh, on the same host as the VMs.
# Requires websockify-go (SUASecLab/websockify) built as ./websockify-go
# with noVNC assets at ./novnc/dist  (see that repo's README to build it).
#
# Browser port -> VM VNC port  (VNC ports are set by build-dv-campus.sh):
#   6081 -> 5901  opensis      (Stage 1 web)
#   6082 -> 5902  privesc      (Stage 2)
#   6083 -> 5903  examserver   (Stage 3)
#   6084 -> 5904  chatbot      (Stage 4)
#   6085 -> 5905  kali         (attacker box)
# ------------------------------------------------------------------
set -euo pipefail

WS="./websockify-go"
WEB="./novnc/dist"

# browser_port:vnc_port:label
BRIDGES=(
  "6081:5901:opensis"
  "6082:5902:privesc"
  "6083:5903:examserver"
  "6084:5904:chatbot"
  "6085:5905:kali"
)

if [[ "${1:-}" == "--stop" ]]; then
  echo "[ws] stopping all websockify bridges..."
  pkill -f "$WS" 2>/dev/null || true
  exit 0
fi

[[ -x "$WS" ]] || { echo "ERROR: $WS not found/executable. Build SUASecLab/websockify first."; exit 1; }
mkdir -p logs

for b in "${BRIDGES[@]}"; do
  IFS=':' read -r web vnc label <<< "$b"
  echo "[ws] ${label}: browser :${web}  ->  VNC 127.0.0.1:${vnc}"
  nohup "$WS" -l "$web" -t "127.0.0.1:${vnc}" --web "$WEB" > "logs/websockify-${label}.log" 2>&1 &
done

echo ""
echo "[ws] All bridges started (logs in ./logs/)."
echo "[ws] Console URLs (open from the host's browser):"
for b in "${BRIDGES[@]}"; do
  IFS=':' read -r web vnc label <<< "$b"
  echo "       ${label}:  http://localhost:${web}/?path=websockify&autoconnect=1"
done
echo "[ws] Stop them with: ./start-websockify.sh --stop"
