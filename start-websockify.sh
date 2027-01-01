#!/bin/bash
# start-websockify.sh
# ------------------------------------------------------------------
# Exposes each DV-Campus VM's VNC console as a browser (noVNC) URL.
#
# Uses the standard, public 'websockify' + 'novnc' packages (installed by
# run.sh via apt) instead of a private gateway, so this works on any host.
#
# Run this AFTER build-dv-campus.sh, on the same host as the VMs.
#
# Browser port -> VM VNC port  (VNC ports are set by build-dv-campus.sh):
#   6081 -> 5901  opensis      (Stage 1 web)
#   6082 -> 5902  privesc      (Stage 2)
#   6083 -> 5903  examserver   (Stage 3)
#   6084 -> 5904  chatbot      (Stage 4)
#   6085 -> 5905  kali         (attacker box)
# ------------------------------------------------------------------
set -euo pipefail

VNC_PASS="${VNC_PASS:-dvcampus}"

# noVNC web assets (path differs across distros)
WEB="/usr/share/novnc"
[[ -d "$WEB" ]] || WEB="/usr/share/webapps/novnc"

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
  pkill -f "websockify --web" 2>/dev/null || true
  exit 0
fi

command -v websockify >/dev/null 2>&1 || {
  echo "ERROR: websockify not found. Install it with:  apt-get install -y novnc websockify"
  exit 1
}
[[ -d "$WEB" ]] || { echo "ERROR: noVNC web assets not found. Install the 'novnc' package."; exit 1; }
mkdir -p logs

IP=$(hostname -I | awk '{print $1}')

for b in "${BRIDGES[@]}"; do
  IFS=':' read -r web vnc label <<< "$b"
  echo "[ws] ${label}: browser :${web}  ->  VNC 127.0.0.1:${vnc}"
  nohup websockify --web "$WEB" "$web" "127.0.0.1:${vnc}" \
        > "logs/websockify-${label}.log" 2>&1 &
done

echo ""
echo "[ws] All bridges started (logs in ./logs/)."
echo "[ws] Console URLs (open from a browser):"
for b in "${BRIDGES[@]}"; do
  IFS=':' read -r web vnc label <<< "$b"
  echo "       ${label}:  http://${IP}:${web}/vnc.html?host=${IP}&port=${web}&autoconnect=true&password=${VNC_PASS}"
done
echo "[ws] Stop them with: ./start-websockify.sh --stop"
